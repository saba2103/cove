import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/cove_currency_formatter.dart';
import '../../sync/db/app_database.dart';
import '../../sync/pending_delete_service.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../accounts/account_label_format.dart';
import '../accounts/account_providers.dart';
import '../add/v3_inline_mono_text.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../money/money_maths.dart';
import '../spends/spend_maths.dart' show fullSpendMonthName;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'income_data.dart';
import 'income_sheet_helpers.dart';
import 'v3_income_pickers.dart' show showV3IncomeToast;
import 'v3_income_sheets.dart';
import '../view/partner_words.dart';

/// An income as an item sheet (V3.14d, changes 27, 44; Figma `692:14909`
/// "Cove · Income · Salary (view, Edit opens Edit salary)", `692:14232` Edit
/// salary, `692:14862` Edit a one-time income; prototype `wave6.js`
/// `SHEETS.incomeView`).
///
/// - **View** (short, read only, new in change 27): the income icon, pencil
///   and close; the name, "Salary · every month on the 1st", the amount,
///   "Yours · from Studio Nine", then Goes into, Who earns it, Comes in,
///   "Either of you can change it with Edit." and Close.
/// - **Pencil:** Edit salary ([V3EditSalarySheet]) or Edit income
///   ([V3EditOneTimeIncomeSheet]) in the same sheet, Delete this income at
///   its end.
abstract final class V3IncomeItem {
  static const ValueKey<String> viewKey = ValueKey<String>('v3_income_view');
  static const ValueKey<String> titleKey =
      ValueKey<String>('v3_income_view_title');
  static const ValueKey<String> lineKey =
      ValueKey<String>('v3_income_view_line');
  static const ValueKey<String> amountKey =
      ValueKey<String>('v3_income_view_amount');
  static const ValueKey<String> metaKey =
      ValueKey<String>('v3_income_view_meta');
  static const ValueKey<String> closeButtonKey =
      ValueKey<String>('v3_income_view_close');

  /// The pencil.
  static const ValueKey<String> editKey =
      ValueKey<String>('v3_income_view_edit');

  /// Skip this month on a salary (`V3.16f`, 692:15076, PROPOSED as bills).
  static const ValueKey<String> skipKey =
      ValueKey<String>('v3_income_view_skip');

  /// "Got it" while the money is on the way (`V3.16f`; prototype
  /// `wave1.js` `oneLanded`).
  static const ValueKey<String> cameInKey =
      ValueKey<String>('v3_income_view_came_in');

  static bool _isOneTime(LocalIncome i) =>
      i.kind == IncomeKind.oneTime.wireValue;

  /// The income as a sheet page; [income] names it until the live row loads.
  static V3ItemPage page(LocalIncome income) {
    final oneTime = _isOneTime(income);
    return V3ItemPage(
      id: 'income:${income.id}',
      name: income.name.trim().isEmpty ? 'Income' : income.name.trim(),
      // Figma 692:14232 "Edit salary"; 692:14862 "Edit income".
      editTitle: oneTime ? 'Edit income' : 'Edit salary',
      editKey: editKey,
      leading: const V3PrimaryIcon(
        icon: V3PrimaryIconKey.income,
        size: V3Size.primaryIcon,
        excludeFromSemantics: true,
      ),
      view: (_) => V3IncomeView(incomeId: income.id, fallback: income),
      edit: (_, form) => _V3IncomeEditForm(
        incomeId: income.id,
        fallback: income,
        form: form,
      ),
    );
  }

  /// Opens the income over the page [context] is on (PROPOSED 1).
  static Future<void> open(
    BuildContext context,
    String incomeId, {
    LocalIncome? fallback,
  }) async {
    var target = fallback;
    if (target == null) {
      final container = ProviderScope.containerOf(context, listen: false);
      for (final i in container.read(activeHomeIncomesProvider).value ??
          const <LocalIncome>[]) {
        if (i.id == incomeId) target = i;
      }
      if (target == null) {
        try {
          target = await container.read(appDatabaseProvider).getIncome(incomeId);
        } catch (_) {
          // Provider-override fixtures without an open database.
        }
      }
    }
    if (target == null || !context.mounted) return;
    await V3ItemSheet.open(context, page(target));
  }
}

LocalIncome? _watchIncome(WidgetRef ref, String id, LocalIncome? fallback) {
  final pending =
      ref.watch(pendingDeleteIdsProvider(PendingDeleteKind.income));
  if (pending.contains(id)) return null;
  final incomes = ref.watch(activeHomeIncomesProvider).value;
  if (incomes == null) return fallback;
  for (final i in incomes) {
    if (i.id == id) return i;
  }
  return incomes.isEmpty ? fallback : null;
}

List<LocalIncomeAmount> _watchAmounts(WidgetRef ref, String id) =>
    (ref.watch(activeHomeIncomeAmountsProvider).value ??
            const <LocalIncomeAmount>[])
        .where((a) => a.incomeId == id)
        .toList(growable: false);

/// The amount in force on [today]: the newest amount row that has started,
/// or the first one.
double? currentIncomeAmount(
  List<LocalIncomeAmount> amounts,
  DateTime today,
) {
  if (amounts.isEmpty) return null;
  final sorted = [...amounts]
    ..sort((a, b) => a.effectiveFrom.compareTo(b.effectiveFrom));
  final key = formatIncomeDateKey(today);
  LocalIncomeAmount? current;
  for (final a in sorted) {
    if (a.effectiveFrom.compareTo(key) <= 0) current = a;
  }
  return (current ?? sorted.first).amount;
}

/// The read-only income view (692:14909).
class V3IncomeView extends ConsumerWidget {
  final String incomeId;
  final LocalIncome? fallback;

  const V3IncomeView({super.key, required this.incomeId, this.fallback});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final income = _watchIncome(ref, incomeId, fallback);
    if (income == null) {
      return Column(
        key: V3IncomeItem.viewKey,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Deleted',
              style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          const SizedBox(height: V3Space.sm),
          // NO-FRAME: an income deleted while open; words follow the loan
          // page's "This loan is gone.".
          Text(
            'This income is gone.',
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.pageMargin),
        ],
      );
    }

    final now = ref.watch(homeClockNowProvider);
    final header = ref.watch(v3HomeHeaderProvider);
    final hasPartner =
        ref.watch(activeHomeHasPartnerProvider) || header.partner != null;
    final partnerName = header.partner?.name.trim().isNotEmpty == true
        ? header.partner!.name.trim()
        : kYourPartner;
    final byViewer = isIncomeEarnedByViewer(
      income,
      currentUserId: header.currentUserId,
      partnerUserId: header.partnerUserId,
      viewerProfileName: header.viewer.name,
      partnerProfileName: partnerName,
      hasPartner: hasPartner,
    );
    final oneTime = V3IncomeItem._isOneTime(income);
    final amount = currentIncomeAmount(_watchAmounts(ref, income.id), now);

    final category = income.category.trim();
    final received = income.receivedOn == null
        ? null
        : parseIncomeDateKey(income.receivedOn!);
    final day = income.dayOfMonth ?? 1;
    // "Salary · every month on the 1st" / "Freelance · on 21 Oct"
    // (prototype `SHEETS.incomeView`).
    final when = oneTime
        ? (received == null
            ? null
            : 'on ${formatIncomeDayMon(received, referenceYear: now.year)}')
        : 'every month on the ${formatIncomeOrdinal(day)}';
    final line = [
      if (category.isNotEmpty) category,
      ?when,
    ].join(' · ');

    // "Yours · from Studio Nine" / "Ancy’s · from …".
    final source = income.source.trim();
    final meta = [
      byViewer ? 'Yours' : '$partnerName’s',
      if (source.isNotEmpty) 'from $source',
    ].join(' · ');

    final accRef = income.accountRef?.trim();
    final account = accRef == null || accRef.isEmpty
        ? null
        : ref.watch(v3RawAccountByIdProvider(accRef));
    final goesInto = account == null
        ? null
        : formatAccountDisplayLabel(
            nickname: account.nickname,
            last4: account.last4,
          );
    final person = byViewer ? header.viewer : header.partner;

    final sheet = V3ItemSheet.maybeOf(context);
    void close() {
      if (sheet != null) {
        unawaited(sheet.close());
      } else {
        Navigator.of(context).maybePop();
      }
    }

    // This month's state (`V3.16f`): on the way shows Got it; a salary
    // not skipped shows Skip this month.
    final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
    final zonedNow = (tzOffset != null && now.isUtc) ? now.add(tzOffset) : now;
    final monthKey = formatIncomeMonthKey(zonedNow);
    IncomeMonthResolution? res;
    for (final r in ref.watch(v3IncomeResolutionsForMonthProvider(monthKey))) {
      if (r.incomeId == income.id) res = r;
    }
    final monthName = fullSpendMonthName(zonedNow.month);
    final canLand = res != null && res.isExpected;
    final canSkip = !oneTime && res != null && !res.isSkipped;
    V3ToastHostState? toasts() =>
        sheet?.widget.pageToastHost ?? V3ToastHost.maybeOf(context);

    Future<void> markCameIn() async {
      final r = res!;
      final host = toasts();
      final result = await ref.read(incomeControllerProvider).markIncomeLanded(
            incomeId: income.id,
            month: r.creditMonth,
            nowOverride: ref.homeNow(),
          );
      close();
      final amt = r.effectiveAmount ?? amount ?? 0;
      showV3IncomeToast(
        context: null,
        toastHost: host,
        message: '₹${formatCoveAmount(amt)} is in',
        onUndo: () => unawaited(result.undo()),
      );
    }

    Future<void> skipMonth() async {
      final r = res!;
      final host = toasts();
      final result = await ref.read(incomeControllerProvider).markIncomeSkipped(
            incomeId: income.id,
            month: r.creditMonth,
            nowOverride: ref.homeNow(),
          );
      close();
      showV3IncomeToast(
        context: null,
        toastHost: host,
        message: 'Skipped for $monthName',
        onUndo: () => unawaited(result.undo()),
      );
    }

    final closeButton = V3Button.secondary(
      key: V3IncomeItem.closeButtonKey,
      label: 'Close',
      expand: true,
      onPressed: close,
    );
    final skipButton = V3Button.secondary(
      key: V3IncomeItem.skipKey,
      label: 'Skip this month',
      semanticLabel: 'Skip ${income.name} for $monthName',
      expand: true,
      onPressed: () => unawaited(skipMonth()),
    );
    final Widget actions;
    if (canLand) {
      actions = _IncomeActionPair(
        first: V3Button.primary(
          key: V3IncomeItem.cameInKey,
          // NO-FRAME: the prompt's "Got it" (rule 1 bans "came in", so the
          // prototype's "It came in" is not used).
          label: 'Got it',
          expand: true,
          onPressed: () => unawaited(markCameIn()),
        ),
        second: canSkip ? skipButton : closeButton,
      );
    } else if (canSkip) {
      actions = _IncomeActionPair(first: skipButton, second: closeButton);
    } else {
      actions = closeButton;
    }

    return Column(
      key: V3IncomeItem.viewKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: V3InlineMonoText(
            key: V3IncomeItem.titleKey,
            text: income.name,
            proseStyle: V3Text.pageTitle.copyWith(color: V3Colors.ink),
            monoStyle: V3Text.monoWidget.copyWith(
              fontWeight: FontWeight.w700,
              color: V3Colors.ink,
            ),
          ),
        ),
        if (line.isNotEmpty) ...[
          const SizedBox(height: V3Space.xs),
          V3InlineMonoText(
            key: V3IncomeItem.lineKey,
            text: line,
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.secondary.copyWith(
              fontFamily: V3Text.monoFamily,
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
        ],
        const SizedBox(height: V3Space.xl),
        Semantics(
          container: true,
          label: amount == null
              ? meta
              : '₹${formatCoveAmount(amount)}. $meta',
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (amount != null)
                V3MonoFloorBox.figureOnly(
                  child: CoveAmount(
                    key: V3IncomeItem.amountKey,
                    amount: amount,
                    compact: false,
                    style: V3Text.monoHero,
                    color: V3Colors.ink,
                  ),
                ),
              const SizedBox(height: V3Space.xxs),
              Text(
                meta,
                key: V3IncomeItem.metaKey,
                style: V3Text.small.copyWith(
                  fontWeight: FontWeight.w500,
                  color: V3Colors.graphite,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: V3Space.md),
        V3ViewRow(label: 'Goes into', value: goesInto, mono: true),
        V3ViewRow(
          label: 'Who earns it',
          value: byViewer ? 'You' : partnerName,
          valueLeading: person == null
              ? null
              : V3AvatarStack(people: [person], size: V3AvatarSize.s20),
          last: oneTime,
        ),
        // Monthly: "Comes in" (692:14909). One-time: its date is already in
        // the line ("on 21 Oct"), so no row.
        if (!oneTime)
          V3ViewRow(
            label: 'Comes in',
            value: formatIncomeComesInOnLabel(day),
            last: true,
          ),
        const SizedBox(height: V3Space.sm),
        Text(
          'Either of you can change it with Edit.',
          style: V3Text.small.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.pageMargin),
        actions,
        const SizedBox(height: V3Space.pageMargin),
      ],
    );
  }
}

/// Two buttons side by side, or stacked at large text (as Bills, V3.16a).
class _IncomeActionPair extends StatelessWidget {
  final Widget first;
  final Widget second;

  const _IncomeActionPair({required this.first, required this.second});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.textScalerOf(context).scale(1.0) > 1.35) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [first, const SizedBox(height: V3Space.sm), second],
      );
    }
    return Row(
      children: [
        Expanded(child: first),
        const SizedBox(width: V3Space.sm),
        Expanded(child: second),
      ],
    );
  }
}

/// Edit salary / Edit income inside the income's sheet.
class _V3IncomeEditForm extends ConsumerWidget {
  final String incomeId;
  final LocalIncome fallback;
  final V3ItemForm form;

  const _V3IncomeEditForm({
    required this.incomeId,
    required this.fallback,
    required this.form,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final income = _watchIncome(ref, incomeId, fallback);
    if (income == null) return const SizedBox.shrink();
    final amounts = _watchAmounts(ref, incomeId);
    // The raise card's SIP sheet opens over the item sheet once saved.
    final host = V3ItemSheet.maybeOf(context)?.context;
    if (V3IncomeItem._isOneTime(income)) {
      return V3EditOneTimeIncomeSheet(
        income: income,
        existingAmounts: amounts,
        hostContext: host,
        toastHost: form.pageToastHost,
        form: form,
      );
    }
    return V3EditSalarySheet(
      income: income,
      existingAmounts: amounts,
      hostContext: host,
      toastHost: form.pageToastHost,
      form: form,
    );
  }
}
