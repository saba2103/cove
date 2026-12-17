import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/cove_reflow_row.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/pending_delete_service.dart';
import '../add/v3_add.dart';
import '../bills/v3_bill_item_sheet.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_providers.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../income/income_data.dart';
import '../loans/v3_loan_view.dart';
import '../savings/v3_saving_detail_sheet.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'account_data.dart';
import 'account_maths.dart';
import 'account_page_helpers.dart';
import 'account_providers.dart';
import 'account_sheet_helpers.dart';
import 'v3_account_pickers.dart';
import 'v3_account_item_sheet.dart';
import '../view/partner_words.dart';

/// A bank account as a tall item sheet (V3.14e, changes 27 and 44; Figma
/// `692:45081` "More · Bank ••7781 · sheet", `692:32767` Edit account,
/// `692:32876` a stopped account; prototype `wave8.js` `IV`, `wave6.js`
/// `SHEETS.editFields`). Was the Bank account page (`V3.5e`).
///
/// - **Header**: the account label (`"Bank ··7781"`) and the income line
///   (`"Yours · salary lands here on the 1st"`). The ‹ back row and the Edit
///   pill are gone: the sheet's pencil and close sit above (44).
/// - **`"KEEP IN HERE"` + day-dot calendar**, or the stopped card with
///   `"Start tracking again"` (read only, no pencil).
/// - **`"Auto-debits"`**: a bill, a loan or a SIP opens its own sheet (in
///   place when it is an item sheet).
/// - **Footer**: `"Cove can’t see the balance. It reminds you to top up on
///   the 28th."`
/// The frame's words for an account nothing leaves on its own (692:45081).
const String kNoAutoDebitsLine =
    'Nothing leaves this account on its own. Pick it when you add a bill, '
    'an EMI or a SIP, and it shows up here.';

class V3BankAccountView extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>(
    'v3_bank_account_page',
  );

  /// The pencil (was the Edit pill).
  static const ValueKey<String> editButtonKey = ValueKey<String>(
    'v3_bank_edit_button',
  );
  static const ValueKey<String> titleKey = ValueKey<String>('v3_bank_title');
  static const ValueKey<String> subtitleKey = ValueKey<String>(
    'v3_bank_subtitle',
  );
  static const ValueKey<String> keepInHereSectionKey = ValueKey<String>(
    'v3_bank_keep_in_here_section',
  );
  static const ValueKey<String> byDateCapsKey = ValueKey<String>(
    'v3_bank_by_date_caps',
  );
  static const ValueKey<String> heroAmountKey = ValueKey<String>(
    'v3_bank_hero_amount',
  );
  static const ValueKey<String> heroSublineKey = ValueKey<String>(
    'v3_bank_hero_subline',
  );
  static const ValueKey<String> calendarKey = ValueKey<String>(
    'v3_bank_day_dot_calendar',
  );
  static const ValueKey<String> calendarCaptionKey = ValueKey<String>(
    'v3_bank_calendar_caption',
  );
  static const ValueKey<String> stoppedCardKey = ValueKey<String>(
    'v3_bank_stopped_card',
  );
  static const ValueKey<String> startTrackingAgainButtonKey = ValueKey<String>(
    'v3_bank_start_tracking_again',
  );
  static const ValueKey<String> stoppedCapsKey = ValueKey<String>(
    'v3_bank_stopped_caps',
  );
  static const ValueKey<String> stoppedHistoryKey = ValueKey<String>(
    'v3_bank_stopped_history',
  );
  static const ValueKey<String> stoppedLineKey = ValueKey<String>(
    'v3_bank_stopped_line',
  );
  static ValueKey<String> stoppedHistoryRowKey(String id) =>
      ValueKey<String>('v3_bank_stopped_history_row_$id');
  static const ValueKey<String> autoDebitsSectionKey = ValueKey<String>(
    'v3_bank_auto_debits_section',
  );
  static const ValueKey<String> autoDebitsTotalKey = ValueKey<String>(
    'v3_bank_auto_debits_total',
  );
  static const ValueKey<String> emptyAutoDebitsKey = ValueKey<String>(
    'v3_bank_empty_auto_debits',
  );
  static const ValueKey<String> footerKey = ValueKey<String>('v3_bank_footer');

  static ValueKey<String> calendarDayKey(int day) =>
      ValueKey<String>('v3_bank_cal_day_$day');

  static ValueKey<String> autoDebitRowKey(String subscriptionId) =>
      ValueKey<String>('v3_bank_auto_debit_row_$subscriptionId');

  final String accountId;
  final LocalAccount? fallbackAccount;

  /// Test hook; `null` opens the row's own sheet.
  final ValueChanged<BankAutoDebitItem>? onOpenAutoDebit;

  const V3BankAccountView({
    super.key,
    required this.accountId,
    this.fallbackAccount,
    this.onOpenAutoDebit,
  });

  @override
  ConsumerState<V3BankAccountView> createState() => _V3BankAccountViewState();
}

class _V3BankAccountViewState extends ConsumerState<V3BankAccountView> {
  /// The sheet's own toast host (a resume toast shows over the view).
  V3ToastHostState? _toastHost(BuildContext context) =>
      V3ItemSheet.maybeOf(context)?.toastHost ?? V3ToastHost.maybeOf(context);

  Future<void> _handleResumeTracking(
    BuildContext context,
    LocalAccount account,
  ) async {
    final now = ref.homeNow();
    final result = await ref
        .read(accountsControllerProvider)
        .resumeTrackingAccount(id: account.id, nowOverride: now);
    if (!context.mounted) return;
    showV3AccountToast(
      context: context,
      toastHost: _toastHost(context),
      message: formatAccountResumedToastMessage(account),
      onUndo: () => unawaited(result.undo()),
    );
  }

  Future<void> _handleTapAutoDebit(
    BuildContext context,
    BankAutoDebitItem item,
  ) async {
    if (widget.onOpenAutoDebit != null) {
      widget.onOpenAutoDebit!(item);
      return;
    }
    if (item.isSip) {
      // A SIP opens its detail with Edit and Delete (`V3.10e`).
      await openSavingDetail(
        context,
        item.subscription.id,
        toastHost:
            V3ItemSheet.maybeOf(context)?.widget.pageToastHost ??
            V3ToastHost.maybeOf(context),
      );
      return;
    }
    if (item.kind == CommitmentKind.loan) {
      await V3LoanItem.open(
        context,
        item.subscription.id,
        fallback: item.subscription,
      );
      return;
    }
    // V3.14d: the bill's sheet over this account (PROPOSED 1).
    await V3BillItem.open(
      context,
      item.subscription.id,
      fallback: item.subscription,
    );
  }

  Widget _sorted(double order, Widget child) => Semantics(
    sortKey: OrdinalSortKey(order),
    container: true,
    explicitChildNodes: true,
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final rawAccount = ref.watch(v3RawAccountByIdProvider(widget.accountId));
    final summaryFromProvider = ref.watch(
      v3BankAutoDebitsProvider(widget.accountId),
    );
    final rawIncomes =
        ref.watch(activeHomeIncomesProvider).value ?? const <LocalIncome>[];
    final pendingIncomeDeletes = ref.watch(
      pendingDeleteIdsProvider(PendingDeleteKind.income),
    );
    final activeIncomes = pendingIncomeDeletes.isEmpty
        ? rawIncomes
        : rawIncomes
              .where((i) => !pendingIncomeDeletes.contains(i.id))
              .toList(growable: false);
    final now = ref.watch(homeClockNowProvider);
    final partnerProfile = ref.watch(partnerProfileProvider);
    final currentUserId = ref.watch(authProvider.select((a) => a.value?.id));
    final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);
    final partnerName = partnerProfile.displayName.trim().isNotEmpty
        ? partnerProfile.displayName.trim()
        : kYourPartner;

    final account = resolveAccountForView(rawAccount, widget.fallbackAccount);

    if (account == null || account.kind != AccountKind.bank.wireValue) {
      return V3AccountGoneView(
        key: V3BankAccountView.pageKey,
        line: 'This account is gone.',
      );
    }

    final isStopped = account.closedAt != null;
    final displayLabel = formatAccountDisplayLabel(
      nickname: account.nickname,
      last4: account.last4,
    );

    final fallbackMonth = formatAccountMonthKey(now);
    final resolvedSummary =
        summaryFromProvider ??
        computeBankAutoDebitsForMonth(
          account: account,
          month: fallbackMonth,
          subscriptions: const <LocalSubscription>[],
          today: now,
        );

    final partnerOwned = isPartnerOwnedAccount(
      account: account,
      currentUserId: currentUserId,
      partnerUserId: partnerProfile.userId,
      homeCreatorId: homeCreatorId,
    );
    final resolvedEntry = V3AccountListEntry(
      account: account,
      kind: AccountKind.bank,
      displayLabel: displayLabel,
      isPartnerOwned: partnerOwned,
      ownerBadgeLabel: partnerOwned ? "$partnerName's" : 'You',
      linkCounts: AccountLinkCounts.zero,
      bankPlanningMonth: resolvedSummary.month,
      bankAutoDebits: resolvedSummary,
    );

    // V3.19e: the page carries the type. With no salary or income going in
    // it reads "Yours · Savings" (PROPOSED, Pays from's Salary/Savings rule).
    // V3.21r: the stored Type, Joint and Note join the line.
    final hasPartner = ref.watch(v3HomeHeaderProvider).partner != null;
    final subtitle = V3AccountPageHelpers.bankPageSubtitleWithFields(
      incomeSubtitle: V3AccountPageHelpers.formatBankPageIncomeSubtitle(
        entry: resolvedEntry,
        allActiveIncomes: activeIncomes,
      ),
      ownerWord: resolvedEntry.ownerBadgeLabel == 'You'
          ? 'Yours'
          : resolvedEntry.ownerBadgeLabel,
      storedType: account.accountType,
      joint: hasPartner && account.isJoint == true,
      note: account.accountNote,
    );
    final autoDebits = resolvedSummary.autoDebits;

    // V3.16g (692:32876): a stopped account is read only. Its page keeps
    // what left it till it stopped, and Track it again.
    if (isStopped) {
      final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
      final closed = account.closedAt!;
      final stoppedOn = tzOffset != null
          ? closed.toUtc().add(tzOffset)
          : closed.toLocal();
      return _sorted(
        1.0,
        _V3StoppedAccountView(
          key: V3BankAccountView.pageKey,
          title: displayLabel,
          stoppedOn: stoppedOn,
          rows: buildStoppedAccountHistory(
            autoDebits: autoDebits,
            stoppedOn: stoppedOn,
          ),
          onTrackAgain: () => _handleResumeTracking(context, account),
        ),
      );
    }

    // V3.19e (change 09, 692:45081): an account with no auto-debits says
    // so in the frame's words, with no keep-in-here or calendar.
    if (autoDebits.isEmpty) {
      return Column(
        key: V3BankAccountView.pageKey,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sorted(1.0, _V3BankHeader(title: displayLabel, subtitle: subtitle)),
          const SizedBox(height: V3Space.pageMargin + V3Space.xxs),
          _sorted(
            2.0,
            V3Section(
              key: V3BankAccountView.autoDebitsSectionKey,
              label: 'Auto-debits',
              readout: 'None',
            ),
          ),
          Padding(
            key: V3BankAccountView.emptyAutoDebitsKey,
            padding: const EdgeInsets.only(
              top: V3Space.gridGap,
              bottom: V3Space.pageMargin,
            ),
            child: Text(
              kNoAutoDebitsLine,
              style: V3Text.secondary.copyWith(color: V3Colors.graphite),
            ),
          ),
        ],
      );
    }

    return Column(
      key: V3BankAccountView.pageKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sorted(1.0, _V3BankHeader(title: displayLabel, subtitle: subtitle)),
        const SizedBox(height: V3Space.pageMargin + V3Space.xxs),

        // 1. "KEEP IN HERE" + day-dot calendar
        _sorted(2.0, _V3BankKeepInHereAndCalendar(summary: resolvedSummary)),
        const SizedBox(height: V3Space.lg + V3Space.xxs),

        // 2. "Auto-debits" section header
        _sorted(
          3.0,
          V3Section(
            key: V3BankAccountView.autoDebitsSectionKey,
            label: 'Auto-debits',
            trailing: isStopped
                ? null
                : CoveAmount(
                    key: V3BankAccountView.autoDebitsTotalKey,
                    amount: resolvedSummary.keepInHere,
                    compact: false,
                    style: V3Text.monoSmall.copyWith(
                      fontWeight: FontWeight.w400,
                    ),
                    color: V3Colors.graphite,
                  ),
          ),
        ),

        // 3. The month's auto-debits (short; no lazy list inside the sheet)
        for (var index = 0; index < autoDebits.length; index++)
          Builder(
            builder: (itemContext) {
              final item = autoDebits[index];
              return _V3BankAutoDebitRow(
                key: V3BankAccountView.autoDebitRowKey(item.subscription.id),
                item: item,
                isStopped: isStopped,
                showSeparator: index < autoDebits.length - 1,
                onTap: isStopped
                    ? null
                    : () => _handleTapAutoDebit(itemContext, item),
              );
            },
          ),

        // 4. Footer
        Padding(
          padding: const EdgeInsets.only(
            top: V3Space.cardPadding,
            bottom: V3Space.pageMargin,
          ),
          child: Semantics(
            sortKey: const OrdinalSortKey(5.0),
            child: V3InlineMonoText(
              key: V3BankAccountView.footerKey,
              text: V3AccountPageHelpers.formatBankFooterLine(account.topUpDay),
              proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
              monoStyle: V3Text.monoRow.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.graphite,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _V3BankHeader extends StatelessWidget {
  final String title;
  final String? subtitle;

  const _V3BankHeader({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: V3InlineMonoText(
            key: V3BankAccountView.titleKey,
            text: title,
            proseStyle: V3Text.pageTitle.copyWith(color: V3Colors.ink),
            monoStyle: V3Text.monoWidget.copyWith(
              fontWeight: FontWeight.w700,
              color: V3Colors.ink,
            ),
          ),
        ),
        if (subtitle != null && subtitle!.isNotEmpty) ...[
          const SizedBox(height: V3Space.xs),
          V3InlineMonoText(
            key: V3BankAccountView.subtitleKey,
            text: subtitle!,
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoRow.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
        ],
      ],
    );
  }
}

class _V3BankKeepInHereAndCalendar extends StatelessWidget {
  final BankMonthAutoDebitsSummary summary;

  const _V3BankKeepInHereAndCalendar({required this.summary});

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final byLabel =
        (summary.byFirstAutoDebitLabel ?? 'For ${summary.monthName}')
            .toUpperCase();

    final leftCaps = Text(
      'KEEP IN HERE',
      style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
    );
    final rightCaps = V3InlineMonoText(
      key: V3BankAccountView.byDateCapsKey,
      text: byLabel,
      proseStyle: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
      monoStyle: V3Text.monoCaps.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
    );

    final Widget capsRow = textScale > 1.35
        ? Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: V3Space.sm,
            runSpacing: V3Space.xxs,
            children: [leftCaps, rightCaps],
          )
        : Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(child: leftCaps),
              const SizedBox(width: V3Space.sm),
              rightCaps,
            ],
          );

    return Column(
      key: V3BankAccountView.keepInHereSectionKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        capsRow,
        const SizedBox(height: V3Space.xs),
        CoveAmount(
          key: V3BankAccountView.heroAmountKey,
          amount: summary.keepInHere,
          compact: false,
          style: V3Text.monoHero.copyWith(fontWeight: FontWeight.w400),
          color: V3Colors.ink,
        ),
        const SizedBox(height: V3Space.navPadding),
        V3InlineMonoText(
          key: V3BankAccountView.heroSublineKey,
          text: V3AccountPageHelpers.formatBankKeepInHereSubline(summary),
          proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoRow.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
        const SizedBox(height: V3Space.pickerGap),
        RepaintBoundary(
          child: _V3BankDayDotCalendar(
            key: V3BankAccountView.calendarKey,
            summary: summary,
          ),
        ),
        const SizedBox(height: V3Space.sm),
        Text(
          'Dark days: money leaves this account.',
          key: V3BankAccountView.calendarCaptionKey,
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
      ],
    );
  }
}

/// Monday-first (`M T W T F S S`) day-dot calendar (`486:34214`..`486:34267`):
/// - `26dp` ([V3Radius.navIndicator]) solid [V3Colors.ink] circle with white
///   date number for dark days (`day.isDarkDay == true`).
/// - `6dp` ([V3Space.navPadding]) solid [V3Colors.ghost] dot for non-dark days.
class _V3BankDayDotCalendar extends StatelessWidget {
  static const List<String> _kWeekdayInitials = <String>[
    'M',
    'T',
    'W',
    'T',
    'F',
    'S',
    'S',
  ];

  final BankMonthAutoDebitsSummary summary;

  const _V3BankDayDotCalendar({super.key, required this.summary});

  @override
  Widget build(BuildContext context) {
    final cal = summary.calendar;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final darkDiameter = math.max(
      V3Radius.navIndicator,
      (V3Text.monoSmall.fontSize! * textScale * 1.65).ceilToDouble(),
    );
    final rowHeight = math.max(
      V3Size.freeStripHeight,
      darkDiameter + V3Space.sm,
    );

    final totalCells = cal.leadingEmptyCells + cal.daysInMonth;
    final rowCount = (totalCells / 7).ceil();

    final darkCount = summary.darkDays.length;
    final darkDaysJoined = summary.darkDays.isEmpty
        ? 'none'
        : summary.darkDays.join(', ');
    final semanticSummary =
        '${summary.monthName} auto-debit calendar, '
        '$darkCount dark ${darkCount == 1 ? 'day' : 'days'}: $darkDaysJoined';

    return Semantics(
      container: true,
      label: semanticSummary,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (final wd in _kWeekdayInitials)
                Expanded(
                  child: Center(
                    child: Text(
                      wd,
                      style: V3Text.widgetCaps.copyWith(
                        color: V3Colors.graphite,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: V3Space.xs),
          for (var r = 0; r < rowCount; r++)
            SizedBox(
              height: rowHeight,
              child: Row(
                children: [
                  for (var c = 0; c < 7; c++)
                    Expanded(
                      child: _buildDayCell(
                        cellIndex: r * 7 + c,
                        calendar: cal,
                        darkDiameter: darkDiameter,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDayCell({
    required int cellIndex,
    required BankCalendarMonthData calendar,
    required double darkDiameter,
  }) {
    final dayIndex = cellIndex - calendar.leadingEmptyCells;
    if (dayIndex < 0 || dayIndex >= calendar.days.length) {
      return const SizedBox.shrink();
    }
    final day = calendar.days[dayIndex];
    if (!day.isDarkDay) {
      return Center(
        key: V3BankAccountView.calendarDayKey(day.day),
        child: Container(
          width: V3Space.navPadding,
          height: V3Space.navPadding,
          decoration: const ShapeDecoration(
            color: V3Colors.ghost,
            shape: CircleBorder(),
          ),
        ),
      );
    }

    return Center(
      key: V3BankAccountView.calendarDayKey(day.day),
      child: Container(
        width: darkDiameter,
        height: darkDiameter,
        decoration: const ShapeDecoration(
          color: V3Colors.ink,
          shape: CircleBorder(),
        ),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: V3Space.xxs),
              child: Text(
                '${day.day}',
                style: V3Text.monoSmall.copyWith(
                  fontWeight: FontWeight.w400,
                  color: V3Colors.paper,
                  letterSpacing: 0,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _V3BankAutoDebitRow extends StatelessWidget {
  final BankAutoDebitItem item;
  final bool isStopped;
  final bool showSeparator;
  final VoidCallback? onTap;

  const _V3BankAutoDebitRow({
    super.key,
    required this.item,
    required this.isStopped,
    required this.showSeparator,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final isScaled = textScale > 1.35;
    final titleColor = isStopped ? V3Colors.midText : V3Colors.ink;
    final subColor = isStopped ? V3Colors.midText : V3Colors.graphite;
    final monthShort = shortAccountMonthName(item.dueDate.month);

    final dateColumn = ConstrainedBox(
      constraints: const BoxConstraints(minWidth: V3Size.flameGlyph),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${item.dayOfMonth}',
            style: V3Text.monoAmount.copyWith(color: titleColor),
          ),
          const SizedBox(height: V3Space.xxs),
          Text(
            monthShort.toUpperCase(),
            style: V3Text.monoCaps.copyWith(color: subColor),
          ),
        ],
      ),
    );

    final bodyColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        V3InlineMonoText(
          text: item.title,
          proseStyle: V3Text.rowTitle.copyWith(color: titleColor),
          monoStyle: V3Text.monoAmount.copyWith(
            fontWeight: FontWeight.w600,
            color: titleColor,
          ),
        ),
        const SizedBox(height: V3Space.xxs),
        V3InlineMonoText(
          text: item.subtitle,
          proseStyle: V3Text.secondary.copyWith(color: subColor),
          monoStyle: V3Text.monoRow.copyWith(
            fontWeight: FontWeight.w400,
            color: subColor,
          ),
        ),
      ],
    );

    final amountWidget = CoveAmount(
      amount: item.amount,
      compact: false,
      style: V3Text.monoAmount,
      color: titleColor,
    );

    final Widget rowLayout = isScaled
        ? CoveReflowRow(
            leading: dateColumn,
            leadingGap: V3Space.gridGap,
            trailingGap: V3Space.gridGap,
            stackGap: V3Space.xs,
            allowStack: true,
            body: bodyColumn,
            trailing: amountWidget,
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              dateColumn,
              const SizedBox(width: V3Space.gridGap),
              Expanded(child: bodyColumn),
              const SizedBox(width: V3Space.gridGap),
              amountWidget,
            ],
          );

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.rowHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
            child: Align(alignment: Alignment.centerLeft, child: rowLayout),
          ),
        ),
        if (showSeparator)
          Container(height: V3Size.hairline, color: V3Colors.line),
      ],
    );

    final semanticText =
        '${item.dayOfMonth} $monthShort, ${item.title}, '
        '${item.subtitle}, ${formatAccountRupees(item.amount, compact: false)}';

    if (onTap == null) {
      return Semantics(
        container: true,
        label: semanticText,
        excludeSemantics: true,
        child: content,
      );
    }

    return Semantics(
      container: true,
      button: true,
      enabled: true,
      onTap: onTap,
      label: semanticText,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: content,
      ),
    );
  }
}

/// A stopped account, read only (V3.16g, entry 53, Figma `692:32876`):
/// the label, "Stopped tracking on 5 Dec 2026", STOPPED · READ ONLY, "What
/// left it, till then" with each auto-debit's last date, the line, and a
/// white **Track it again**.
class _V3StoppedAccountView extends StatelessWidget {
  final String title;
  final DateTime stoppedOn;
  final List<StoppedAccountHistoryRow> rows;
  final VoidCallback onTrackAgain;

  const _V3StoppedAccountView({
    super.key,
    required this.title,
    required this.stoppedOn,
    required this.rows,
    required this.onTrackAgain,
  });

  @override
  Widget build(BuildContext context) {
    final graphiteMono = V3Text.monoRow.copyWith(
      fontWeight: FontWeight.w400,
      color: V3Colors.graphite,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _V3BankHeader(
          title: title,
          subtitle: formatStoppedTrackingOn(stoppedOn),
        ),
        const SizedBox(height: V3Space.md),
        Text(
          'STOPPED · READ ONLY',
          key: V3BankAccountView.stoppedCapsKey,
          style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.xs),
        // NO-FRAME (empty case): with nothing linked the list is left out.
        if (rows.isNotEmpty) ...[
          V3Section(
            key: V3BankAccountView.stoppedHistoryKey,
            label: 'What left it, till then',
          ),
          for (var i = 0; i < rows.length; i++)
            Semantics(
              key: V3BankAccountView.stoppedHistoryRowKey(rows[i].id),
              container: true,
              label: '${rows[i].title}, ${rows[i].value}',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: V3Size.rowHeight,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: V3Space.gridGap,
                      ),
                      child: CoveReflowRow(
                        allowStack:
                            MediaQuery.textScalerOf(context).scale(1.0) > 1.35,
                        trailingGap: V3Space.gridGap,
                        stackGap: V3Space.xxs,
                        body: Text(
                          rows[i].title,
                          style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                        ),
                        trailing: V3InlineMonoText(
                          text: rows[i].value,
                          proseStyle: V3Text.secondary.copyWith(
                            color: V3Colors.graphite,
                          ),
                          monoStyle: graphiteMono,
                        ),
                      ),
                    ),
                  ),
                  if (i < rows.length - 1)
                    Container(height: V3Size.hairline, color: V3Colors.line),
                ],
              ),
            ),
          const SizedBox(height: V3Space.sm),
        ],
        Text(
          'Nothing is added here anymore. History stays so your months '
          'still add up.',
          key: V3BankAccountView.stoppedLineKey,
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.md),
        V3Button.secondary(
          key: V3BankAccountView.startTrackingAgainButtonKey,
          label: 'Track it again',
          expand: true,
          onPressed: onTrackAgain,
        ),
        const SizedBox(height: V3Space.pageMargin),
      ],
    );
  }
}
