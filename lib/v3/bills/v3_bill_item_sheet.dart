import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/cove_currency_formatter.dart';
import '../../features/profile/preferences_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../accounts/account_label_format.dart';
import '../accounts/account_providers.dart';
import '../add/v3_inline_mono_text.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_data.dart';
import '../commitments/commitment_due_maths.dart';
import '../commitments/commitment_providers.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../money/money_maths.dart';
import '../spends/budget_months.dart';
import '../spends/spend_maths.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../time/routines/v3_routines_page.dart';
import '../time/time_bought/time_bought_providers.dart';
import '../time/time_bought/time_bought_words.dart';
import '../time/time_bought/v3_time_bought_card.dart';
import '../widgets/v3_widgets.dart';
import 'bill_sheet_helpers.dart';
import 'v3_bill_sheets.dart';
import '../view/partner_words.dart';

/// A bill or subscription as an item sheet (V3.14d, changes 21, 27, 44;
/// Figma `692:39607` "Bill · Cook (time bought)", `692:20199` "Bill ·
/// Laundry (missed, Mon 26 Oct)", `692:20082` Edit bill; prototype
/// `wave6.js` the `subSheet` override, `wave8.js` `ivTopRow`).
///
/// - **View** (short, read only): the bill's icon, pencil and close on top;
///   the name, "Category · every month on the 7th. Paid by hand, then
///   ticked.", the amount and its split, the month's row, Paid from, Who
///   pays, Remind me, "Either of you can change it with Edit.", the TIME
///   BOUGHT card, then **Mark as paid** and **Skip this month** while the
///   month is unpaid (`V3.16a`), or **Close** once it is paid or skipped.
/// - **Pencil:** the same sheet becomes Edit bill / Edit subscription
///   ([V3BillSheet] with `form:`), Stop this bill / Cancel this subscription
///   and Delete this bill at its end.
abstract final class V3BillItem {
  static const ValueKey<String> viewKey = ValueKey<String>('v3_bill_view');
  static const ValueKey<String> titleKey = ValueKey<String>(
    'v3_bill_view_title',
  );
  static const ValueKey<String> lineKey = ValueKey<String>('v3_bill_view_line');
  static const ValueKey<String> amountKey = ValueKey<String>(
    'v3_bill_view_amount',
  );
  static const ValueKey<String> splitKey = ValueKey<String>(
    'v3_bill_view_split',
  );
  static const ValueKey<String> monthRowKey = ValueKey<String>(
    'v3_bill_view_month_row',
  );
  static const ValueKey<String> markPaidKey = ValueKey<String>(
    'v3_bill_view_mark_paid',
  );
  static const ValueKey<String> closeButtonKey = ValueKey<String>(
    'v3_bill_view_close',
  );

  /// Skip this month (`V3.16a`, change 21).
  static const ValueKey<String> skipKey = ValueKey<String>('v3_bill_view_skip');

  /// The pencil.
  static const ValueKey<String> editKey = ValueKey<String>('v3_bill_view_edit');

  static String _id(String subscriptionId) => 'bill:$subscriptionId';

  /// The bill as a sheet page; [subscription] names it until the live row
  /// loads.
  static V3ItemPage page(LocalSubscription subscription, {bool? isSub}) {
    final sub = isSub ?? _isSubscription(subscription, null);
    return V3ItemPage(
      id: _id(subscription.id),
      name: subscription.name.trim().isEmpty
          ? (sub ? 'Subscription' : 'Bill')
          : subscription.name.trim(),
      editTitle: sub ? 'Edit subscription' : 'Edit bill',
      editKey: editKey,
      leading: V3PrimaryIcon(
        icon: sub ? V3PrimaryIconKey.subscription : V3PrimaryIconKey.bill,
        size: V3Size.primaryIcon,
        excludeFromSemantics: true,
      ),
      view: (_) =>
          V3BillView(subscriptionId: subscription.id, fallback: subscription),
      edit: (_, form) => _V3BillEditForm(
        subscriptionId: subscription.id,
        fallback: subscription,
        form: form,
      ),
    );
  }

  /// Opens the bill over the page [context] is on (PROPOSED 1), or in place
  /// inside an item sheet. Resolves the row by [subscriptionId] when
  /// [fallback] is not given.
  static Future<void> open(
    BuildContext context,
    String subscriptionId, {
    LocalSubscription? fallback,
  }) async {
    final target =
        fallback ?? await resolveCommitmentForSheet(context, subscriptionId);
    if (target == null || !context.mounted) return;
    final container = ProviderScope.containerOf(context, listen: false);
    final isSub = _isSubscription(
      target,
      container.read(v3SafeActiveHomeCreatorIdProvider),
    );
    await V3ItemSheet.open(context, page(target, isSub: isSub));
  }
}

bool _isSubscription(LocalSubscription s, String? homeCreatorId) =>
    resolveEffectiveCommitmentKind(s, homeCreatorId: homeCreatorId) ==
    CommitmentKind.subscription;

/// Finds a bill, subscription or loan row by id: the filtered list, then the
/// live stream, then the database (shared by the bill and loan sheets).
Future<LocalSubscription?> resolveCommitmentForSheet(
  BuildContext context,
  String id,
) async {
  final container = ProviderScope.containerOf(context, listen: false);
  for (final item in container.read(v3FilteredSubscriptionsProvider)) {
    if (item.id == id) return item;
  }
  final streamSubs = container.read(activeHomeSubscriptionsProvider).value;
  if (streamSubs != null) {
    for (final item in streamSubs) {
      if (item.id == id) return item;
    }
  }
  try {
    return await container.read(appDatabaseProvider).getSubscriptionById(id);
  } catch (_) {
    // Provider-override fixtures without an open database.
    return null;
  }
}

LocalSubscription? _watchSub(
  WidgetRef ref,
  String id,
  LocalSubscription? fallback,
) {
  final subs = ref.watch(v3FilteredSubscriptionsProvider);
  for (final s in subs) {
    if (s.id == id) return s;
  }
  // Gone from the list (deleted): only fall back before the list loads.
  return subs.isEmpty ? fallback : null;
}

/// The bill's month state, in the view's words (change 21): "Paid 7 Oct",
/// "Missed · due Tue 20 Oct", "Skipped", "Due Sat 7 Nov"; `null` when the
/// bill is not due this month.
@immutable
class V3BillMonthLine {
  final String label;
  final String value;
  final bool missed;
  final bool unpaid;

  const V3BillMonthLine({
    required this.label,
    required this.value,
    required this.missed,
    required this.unpaid,
  });
}

V3BillMonthLine? computeBillMonthLine({
  required LocalSubscription subscription,
  required DateTime today,
  required Iterable<LocalCommitmentPayment> payments,
  String? homeCreatorId,
}) {
  final res = resolveCommitmentPaymentForMonth(
    subscription: subscription,
    month: formatBudgetMonthKey(today),
    today: today,
    payments: payments,
    homeCreatorId: homeCreatorId,
  );
  if (!res.isActive) return null;
  final label = fullSpendMonthName(today.month);
  DateTime? parse(String? key) =>
      key == null ? null : parseCommitmentDateKey(key);
  if (res.isPaid) {
    final on = parse(res.paidOn) ?? parse(res.dueOn);
    return V3BillMonthLine(
      label: label,
      value: on == null
          ? 'Paid'
          : 'Paid ${on.day} ${shortSpendMonthName(on.month)}',
      missed: false,
      unpaid: false,
    );
  }
  if (res.isSkipped) {
    return V3BillMonthLine(
      label: label,
      value: 'Skipped',
      missed: false,
      unpaid: false,
    );
  }
  final due = parse(res.dueOn);
  final dueText = due == null ? '' : formatBillShortWeekdayDate(due);
  if (res.isMissed) {
    return V3BillMonthLine(
      label: label,
      value: 'Missed · due $dueText',
      missed: true,
      unpaid: true,
    );
  }
  return V3BillMonthLine(
    label: label,
    value: 'Due $dueText',
    missed: false,
    unpaid: true,
  );
}

/// "Home · every month on the 7th. Paid by hand, then ticked." (change 21).
String formatBillViewLine({
  required LocalSubscription subscription,
  required CommitmentMarkedHow markedHow,
}) {
  final cycle = V3BillCycle.fromWire(subscription.billingCycle);
  const lastDay = false;
  final next = subscription.nextBillingDate.toLocal();
  final day = (subscription.dueDay ?? next.day).clamp(1, 31);
  final String when;
  if (cycle.isAnnual) {
    when =
        'every year on ${formatBillDueOnValue(cycle: cycle, dueDay: day, lastDay: lastDay, annualMonth: next.month)}';
  } else {
    final on = 'the ${formatBillOrdinal(day)}';
    when = '${cycle.label.toLowerCase()} on $on';
  }
  final how = markedHow == CommitmentMarkedHow.auto
      ? 'Autopay. Cove marks it paid that day.'
      : 'Paid by hand, then ticked.';
  final cat = subscription.category?.trim() ?? '';
  return cat.isEmpty
      ? '${when[0].toUpperCase()}${when.substring(1)}. $how'
      : '$cat · $when. $how';
}

/// The read-only bill view (692:39607, 692:20199).
class V3BillView extends ConsumerWidget {
  final String subscriptionId;
  final LocalSubscription? fallback;

  const V3BillView({super.key, required this.subscriptionId, this.fallback});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sub = _watchSub(ref, subscriptionId, fallback);
    if (sub == null) {
      return Column(
        key: V3BillItem.viewKey,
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
          // NO-FRAME: a bill deleted on the other phone while open; words
          // follow the loan page's "This loan is gone.".
          Text(
            'This bill is gone.',
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.pageMargin),
        ],
      );
    }

    final now = ref.watch(homeClockNowProvider);
    final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
    final today = resolveCommitmentToday(now, timeZoneOffset: tzOffset);
    final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);
    final header = ref.watch(v3HomeHeaderProvider);
    final hasPartner =
        ref.watch(activeHomeHasPartnerProvider) || header.partner != null;
    final partnerName = header.partner?.name.trim().isNotEmpty == true
        ? header.partner!.name.trim()
        : kYourPartner;
    final currencySymbol = ref.watch(currencyPreferenceProvider).symbol;
    final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);

    final markedHow = resolveEffectiveMarkedHow(sub);
    // From the viewer's side (`V3.15a`): "You" only on the payer's phone.
    final viewerRole = ref.watch(v3ViewerCommitmentRoleProvider);
    final whoPays = hasPartner
        ? whoPaysForViewerRole(
            resolveEffectiveWhoPays(sub, homeCreatorId: homeCreatorId),
            viewerRole,
          )
        : CommitmentWhoPays.you;
    final split = customSplitForViewerRole(
      CommitmentCustomSplit.tryDecode(sub.splitJson),
      viewerRole,
    );
    final month = sub.isActive
        ? computeBillMonthLine(
            subscription: sub,
            today: today,
            payments: payments,
            homeCreatorId: homeCreatorId,
          )
        : null;

    // The amount's split (change 21): "You ₹3,750 · Ancy ₹3,750", or
    // "You pay all of it".
    final String splitLine;
    switch (whoPays) {
      case CommitmentWhoPays.both:
        final double you;
        final double them;
        if (split != null) {
          you = split.youAmount;
          them = split.ancyAmount;
        } else {
          final halfPaise = (moneyAmountInPaise(sub.amount) / 2.0).round();
          you = paiseToRupees(halfPaise);
          them = paiseToRupees(moneyAmountInPaise(sub.amount) - halfPaise);
        }
        splitLine =
            'You $currencySymbol${formatCoveAmount(you)} · '
            '$partnerName $currencySymbol${formatCoveAmount(them)}';
      case CommitmentWhoPays.you:
        splitLine = 'You pay all of it';
      case CommitmentWhoPays.ancy:
        splitLine = '$partnerName pays all of it';
    }

    // Who pays: photos and "Both, half each" / "You" / "Ancy".
    final String whoValue;
    final List<V3AvatarPerson> whoPeople;
    switch (whoPays) {
      case CommitmentWhoPays.both:
        whoValue = split == null
            ? 'Both, half each'
            : formatBillWhoPaysValue(
                whoPays: whoPays,
                partnerName: partnerName,
                amount: sub.amount,
                customSplit: split,
                currencySymbol: currencySymbol,
              );
        whoPeople = [
          header.viewer,
          if (header.partner != null) header.partner!,
        ];
      case CommitmentWhoPays.you:
        whoValue = 'You';
        whoPeople = [header.viewer];
      case CommitmentWhoPays.ancy:
        whoValue = partnerName;
        whoPeople = [if (header.partner != null) header.partner!];
    }

    // Paid from: "By hand · UPI" (692:39607); an autopay bill reads
    // "Autopay · Bank ··7781" (PROPOSED, no frame shows one).
    final accRef = sub.accountRef?.trim();
    final account = accRef == null || accRef.isEmpty
        ? null
        : ref.watch(v3RawAccountByIdProvider(accRef));
    final accountLabel = account == null
        ? null
        : formatAccountDisplayLabel(
            nickname: account.nickname,
            last4: account.last4,
          );
    final how = markedHow == CommitmentMarkedHow.auto ? 'Autopay' : 'By hand';
    final paidFrom = accountLabel == null ? how : '$how · $accountLabel';

    final timeCard = timeBoughtCardWords(
      bill: sub,
      all: ref.watch(v3TimeBoughtProvider),
      homeCreatorId: homeCreatorId,
    );

    final sheet = V3ItemSheet.maybeOf(context);
    void close() {
      if (sheet != null) {
        unawaited(sheet.close());
      } else {
        Navigator.of(context).maybePop();
      }
    }

    final unpaid = month?.unpaid ?? false;
    final actionDueOn = unpaid
        ? resolveBillActionDueOn(ref, subscription: sub, now: now)
        : null;
    final skipMonth = actionDueOn == null
        ? month?.label
        : fullSpendMonthName(parseCommitmentDateKey(actionDueOn).month);

    return Column(
      key: V3BillItem.viewKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: V3InlineMonoText(
            key: V3BillItem.titleKey,
            text: sub.name,
            proseStyle: V3Text.pageTitle.copyWith(color: V3Colors.ink),
            monoStyle: V3Text.monoWidget.copyWith(
              fontWeight: FontWeight.w700,
              color: V3Colors.ink,
            ),
          ),
        ),
        const SizedBox(height: V3Space.xs),
        V3InlineMonoText(
          key: V3BillItem.lineKey,
          text: formatBillViewLine(subscription: sub, markedHow: markedHow),
          proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.secondary.copyWith(
            fontFamily: V3Text.monoFamily,
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
        const SizedBox(height: V3Space.lg),
        Semantics(
          container: true,
          label: '$currencySymbol${formatCoveAmount(sub.amount)}. $splitLine',
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              V3MonoFloorBox.figureOnly(
                child: CoveAmount(
                  key: V3BillItem.amountKey,
                  amount: sub.amount,
                  compact: false,
                  style: V3Text.monoHero,
                  color: V3Colors.ink,
                ),
              ),
              const SizedBox(height: V3Space.xxs),
              V3InlineMonoText(
                key: V3BillItem.splitKey,
                text: splitLine,
                proseStyle: V3Text.small.copyWith(
                  fontWeight: FontWeight.w500,
                  color: V3Colors.graphite,
                ),
                monoStyle: V3Text.small.copyWith(
                  fontFamily: V3Text.monoFamily,
                  fontWeight: FontWeight.w400,
                  color: V3Colors.graphite,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: V3Space.md),
        if (month != null)
          V3ViewRow(
            key: V3BillItem.monthRowKey,
            label: month.label,
            value: month.value,
            mono: true,
            valueColor: month.missed ? V3Colors.burnt : null,
          ),
        V3ViewRow(label: 'Paid from', value: paidFrom, mono: true),
        V3ViewRow(
          label: 'Who pays',
          value: whoValue,
          mono: true,
          valueLeading: whoPeople.isEmpty
              ? null
              : V3AvatarStack(people: whoPeople, size: V3AvatarSize.s20),
        ),
        V3ViewRow(
          label: 'Remind me',
          value: formatBillRemindMeLabel(
            (sub.remindDaysBefore ?? 2).clamp(0, 7),
          ),
        ),
        const SizedBox(height: V3Space.sm),
        Text(
          'Either of you can change it with Edit.',
          style: V3Text.small.copyWith(color: V3Colors.graphite),
        ),
        if (timeCard != null) ...[
          const SizedBox(height: V3Space.md),
          V3TimeBoughtCard(
            words: timeCard,
            onTap: () => unawaited(V3RoutinesPage.push(context)),
          ),
        ],
        const SizedBox(height: V3Space.pageMargin),
        if (unpaid)
          // Side by side, or one under the other at large text so "Skip
          // this month" never breaks mid-word (as Did you put it in, V3.6j).
          _BillActionPair(
            markPaid: V3Button.primary(
              key: V3BillItem.markPaidKey,
              label: 'Mark as paid',
              semanticLabel: 'Mark ${sub.name} as paid',
              expand: true,
              onPressed: () => unawaited(
                markBillPaidWithToast(
                  context,
                  ref,
                  subscription: sub,
                  now: now,
                  timeZoneOffset: tzOffset,
                  currencySymbol: currencySymbol,
                  toastHost:
                      sheet?.widget.pageToastHost ??
                      V3ToastHost.maybeOf(context),
                  close: close,
                ),
              ),
            ),
            skip: V3Button.secondary(
              key: V3BillItem.skipKey,
              label: 'Skip this month',
              semanticLabel: 'Skip ${sub.name} for $skipMonth',
              expand: true,
              onPressed: () => unawaited(
                skipBillMonthWithToast(
                  context,
                  ref,
                  subscription: sub,
                  now: now,
                  dueOn: actionDueOn,
                  toastHost:
                      sheet?.widget.pageToastHost ??
                      V3ToastHost.maybeOf(context),
                  close: close,
                ),
              ),
            ),
          )
        else
          V3Button.secondary(
            key: V3BillItem.closeButtonKey,
            label: 'Close',
            expand: true,
            onPressed: close,
          ),
        const SizedBox(height: V3Space.pageMargin),
      ],
    );
  }
}

class _BillActionPair extends StatelessWidget {
  final Widget markPaid;
  final Widget skip;

  const _BillActionPair({required this.markPaid, required this.skip});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.textScalerOf(context).scale(1.0) > 1.35) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [markPaid, const SizedBox(height: V3Space.sm), skip],
      );
    }
    return Row(
      children: [
        Expanded(child: markPaid),
        const SizedBox(width: V3Space.sm),
        Expanded(child: skip),
      ],
    );
  }
}

/// Edit bill / Edit subscription inside the bill's sheet.
class _V3BillEditForm extends ConsumerWidget {
  final String subscriptionId;
  final LocalSubscription? fallback;
  final V3ItemForm form;

  const _V3BillEditForm({
    required this.subscriptionId,
    required this.fallback,
    required this.form,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sub = _watchSub(ref, subscriptionId, fallback);
    if (sub == null) return const SizedBox.shrink();
    return V3BillSheet(
      existingSubscription: sub,
      isPrivate: sub.isPrivate,
      toastHost: form.pageToastHost,
      form: form,
    );
  }
}
