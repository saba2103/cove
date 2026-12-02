import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../features/app_shell.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../accounts/account_maths.dart';
import '../accounts/account_providers.dart';
import '../accounts/v3_accounts_and_cards_page.dart';
import '../add/v3_add.dart';
import '../bills/v3_bill_pickers.dart'
    show V3BillRemindMeSheet, V3BillWhoPaysSheet;
import '../charts/v3_chart_motion.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_data.dart';
import '../commitments/commitment_due_maths.dart';
import '../commitments/commitment_providers.dart';
import '../commitments/loans_maths.dart';
import '../commitments/v3_did_you_pay_sheet.dart';
import '../home/home_headline.dart';
import '../home/v3_home_actions.dart';
import '../home/v3_home_data.dart';
import '../shell/v3_shell.dart';
import '../spends/spend_providers.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'loan_page_helpers.dart';
import 'v3_close_early_page.dart';
import 'v3_loan_detail_sheets.dart';
import 'v3_loan_sheet.dart';

/// Cove v3 Loan detail page (`V3.4g`; Figma `486:19272` `Car loan (auto-debit)`,
/// `486:18995` `Wedding loan (by you)`, `486:19145` `iPhone EMI (card EMI)`,
/// `486:21219` `Wedding loan, missed`, and
/// `docs/cove-v2-handoff/03-prototype/src/money.js` `SCREENS.emi`):
///
/// One layout supporting all three payment styles ([V3LoanPaymentStyle.bankAutoDebit],
/// [V3LoanPaymentStyle.paidByYou], [V3LoanPaymentStyle.cardEmi]), missed-EMI
/// recovery, last-EMI / no-first-EMI loans, and read-only closed loans:
///
/// 1. **Header**: `<` back button, `"Edit"` white pill (opens edit sheet from
///    `V3.4h`, omitted on closed loans), loan name ([V3Text.pageTitle]),
///    `"<Lender> · <Kind>"` subtitle, `"EVERY MONTH"` with `"15 OF 60 PAID"`,
///    full Indian-grouped hero EMI ([CoveAmount]), style line (`"On the 10th. Cove marks it paid that day."`,
///    `"On the 25th. You pay it, then tick it."`, `"On your Amex bill, every 18th. You pay it, then tick it."`,
///    or green `"Closed · paid off"` / `"Closed · closed early"`), `28dp`
///    EMI tick-bar (`AUG 2025` .. `JUL 2030`, with `good` paid, `burnt` missed,
///    `ghost` remaining), and `"LEFT TO PAY"` + `"Paid so far"` stats.
/// 2. **`"Next EMI"`**: `"In 20 days"`, due date (`"Tue 10 Nov"`),
///    `"Reminder on Sun 8 Nov"`, style reminder line (`"Keep it in Bank ··7781 by then."`
///    for linked auto-debit loans; `"Pay your Amex bill by then."` for Card EMIs),
///    and quiet `"Paid already? Mark it paid →"` (`V3.4i` sheet callback, or
///    direct `V3.4a` mark-paid + `3.2 s` `Undo` toast).
/// 3. **`"Paid"` (`Newest first`)**: up to 3 rows (`"10 Oct"` + green `"Paid"`
///    or burnt `"Missed"`), and `"All 15 EMIs →"` opening [V3LoanAllEmisPage].
/// 4. **`"Details"` (`Edit anytime`)**:
///    - Bank / Merchant: `Lender`, `Pays from` (`"Bank ··7781, auto-debit"` /
///      `"Bank ··7781, by you"` when linked; `"Auto-debit"` / `"By you"` when
///      unlinked), `Who pays`, `Remind me`, `Loan account` (`••3391` / `Add`),
///      `Loan amount` (`Add`), `Interest rate` (`Add`).
///    - Card EMI: `Card` (`"HDFC Regalia ··4521"` when linked; `"Amex card"`
///      when unlinked), `Pays from` (`"Card bill, by you"`), `Who pays`,
///      `Remind me`, `Bought for`, `Interest` (`"No-cost"`), `Order number`.
///    Each row opens a picker or text sheet and writes through
///    [CommitmentsController.editCommitment] with sync + `Undo`; `"Close it early →"`
///    at the foot pre-selects this loan in [v3CloseEarlyPickedIdsProvider] and
///    opens `V3.4j`.
class V3LoanPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_loan_page');
  static const ValueKey<String> backButtonKey =
      ValueKey<String>('v3_loan_back_button');
  static const ValueKey<String> editButtonKey =
      ValueKey<String>('v3_loan_edit_button');
  static const ValueKey<String> subtitleKey =
      ValueKey<String>('v3_loan_subtitle');
  static const ValueKey<String> missedCardKey =
      ValueKey<String>('v3_loan_missed_card');
  static const ValueKey<String> missedMarkPaidButtonKey =
      ValueKey<String>('v3_loan_missed_mark_paid');
  static const ValueKey<String> missedRemindTonightButtonKey =
      ValueKey<String>('v3_loan_missed_remind_tonight');
  static const ValueKey<String> heroSectionKey =
      ValueKey<String>('v3_loan_hero_section');
  static const ValueKey<String> paidProgressCapsKey =
      ValueKey<String>('v3_loan_paid_progress_caps');
  static const ValueKey<String> heroAmountKey =
      ValueKey<String>('v3_loan_hero_amount');
  static const ValueKey<String> heroSublineKey =
      ValueKey<String>('v3_loan_hero_subline');
  static const ValueKey<String> tickBarKey =
      ValueKey<String>('v3_loan_tick_bar');
  static const ValueKey<String> startMonthLabelKey =
      ValueKey<String>('v3_loan_start_month');
  static const ValueKey<String> endMonthLabelKey =
      ValueKey<String>('v3_loan_end_month');
  static const ValueKey<String> statLeftToPayKey =
      ValueKey<String>('v3_loan_stat_left_to_pay');
  static const ValueKey<String> statPaidSoFarKey =
      ValueKey<String>('v3_loan_stat_paid_so_far');
  static const ValueKey<String> nextEmiSectionKey =
      ValueKey<String>('v3_loan_next_emi_section');
  static const ValueKey<String> nextEmiCountdownKey =
      ValueKey<String>('v3_loan_next_emi_countdown');
  static const ValueKey<String> nextEmiDateKey =
      ValueKey<String>('v3_loan_next_emi_date');
  static const ValueKey<String> nextEmiReminderKey =
      ValueKey<String>('v3_loan_next_emi_reminder');
  static const ValueKey<String> nextEmiStyleLineKey =
      ValueKey<String>('v3_loan_next_emi_style_line');
  static const ValueKey<String> markPaidEarlyLinkKey =
      ValueKey<String>('v3_loan_mark_paid_early_link');
  static const ValueKey<String> paidSectionKey =
      ValueKey<String>('v3_loan_paid_section');
  static const ValueKey<String> allEmisLinkKey =
      ValueKey<String>('v3_loan_all_emis_link');
  static const ValueKey<String> detailsSectionKey =
      ValueKey<String>('v3_loan_details_section');
  static const ValueKey<String> closeEarlyLinkKey =
      ValueKey<String>('v3_loan_close_early_link');
  static const ValueKey<String> reopenButtonKey =
      ValueKey<String>('v3_loan_reopen_button');
  static const ValueKey<String> editLoanDebugStubSheetKey =
      ValueKey<String>('v3_loan_edit_stub_sheet');
  static const ValueKey<String> closeEarlyDebugStubSheetKey =
      ValueKey<String>('v3_loan_close_early_stub_sheet');

  static ValueKey<String> historyRowKey(String dueOn) =>
      ValueKey<String>('v3_loan_history_row_$dueOn');

  static ValueKey<String> detailRowKey(V3LoanDetailRowId id) =>
      ValueKey<String>('v3_loan_detail_row_${id.name}');

  final String subscriptionId;
  final LocalSubscription? fallbackSubscription;
  final ScrollController? scrollController;
  final bool hasBottomNav;
  final bool? isDebugBuildOverride;
  final ValueChanged<LoanSummaryItem>? onOpenEditLoan;
  final Future<void> Function(LoanSummaryItem loan, String dueOn)?
      onOpenDidYouPay;
  final ValueChanged<LoanSummaryItem>? onOpenCloseEarly;
  final ValueChanged<CommitmentEvaluatedItem>? onRemindMissedTonight;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3LoanPage({
    super.key,
    required this.subscriptionId,
    this.fallbackSubscription,
    this.scrollController,
    this.hasBottomNav = true,
    this.isDebugBuildOverride,
    this.onOpenEditLoan,
    this.onOpenDidYouPay,
    this.onOpenCloseEarly,
    this.onRemindMissedTonight,
    this.onSelectNavPlace,
  });

  /// Pushes [V3LoanPage] via [CupertinoPageRoute] so `<` back, Android/system
  /// Back, horizontal edge swipe-back, and [V3Nav] tab transitions all work.
  static Future<void> push(
    BuildContext context, {
    required String subscriptionId,
    LocalSubscription? fallbackSubscription,
    String? routeName,
    bool hasBottomNav = true,
    bool? isDebugBuildOverride,
    ValueChanged<LoanSummaryItem>? onOpenEditLoan,
    Future<void> Function(LoanSummaryItem loan, String dueOn)? onOpenDidYouPay,
    ValueChanged<LoanSummaryItem>? onOpenCloseEarly,
    ValueChanged<CommitmentEvaluatedItem>? onRemindMissedTonight,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) {
    return Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        settings: routeName == null ? null : RouteSettings(name: routeName),
        builder: (_) => V3LoanPage(
          subscriptionId: subscriptionId,
          fallbackSubscription: fallbackSubscription,
          hasBottomNav: hasBottomNav,
          isDebugBuildOverride: isDebugBuildOverride,
          onOpenEditLoan: onOpenEditLoan,
          onOpenDidYouPay: onOpenDidYouPay,
          onOpenCloseEarly: onOpenCloseEarly,
          onRemindMissedTonight: onRemindMissedTonight,
          onSelectNavPlace: onSelectNavPlace,
        ),
      ),
    );
  }

  @override
  ConsumerState<V3LoanPage> createState() => _V3LoanPageState();
}

class _V3LoanPageState extends ConsumerState<V3LoanPage> {
  static const double _kTopBarHitOverhang =
      (V3Size.minTapTarget - V3Size.chipHeight) / 2;
  static const double _kLinkHitOverhang =
      (V3Size.minTapTarget - V3Space.pickerGap) / 2;

  final GlobalKey<V3ToastHostState> _localToastHostKey =
      GlobalKey<V3ToastHostState>();
  final ScrollController _fallbackScrollController = ScrollController();
  bool _deletedInSession = false;

  ScrollController get _effectiveScrollController =>
      widget.scrollController ?? _fallbackScrollController;

  @override
  void dispose() {
    _fallbackScrollController.dispose();
    super.dispose();
  }

  void _scrollToTop(BuildContext context) {
    final controller = _effectiveScrollController;
    if (!controller.hasClients || controller.offset <= 0.0) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      controller.jumpTo(0.0);
    } else {
      controller.animateTo(
        0.0,
        duration: V3Motion.quick,
        curve: V3Motion.easing,
      );
    }
  }

  void _handleNavSelect(BuildContext context, V3NavPlace place) {
    if (place == V3NavPlace.money) {
      ref.read(v3SelectedSpendMonthProvider.notifier).resetToCurrentMonth();
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      } else {
        _scrollToTop(context);
        widget.onSelectNavPlace?.call(place);
      }
      return;
    }
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
    if (widget.onSelectNavPlace != null) {
      widget.onSelectNavPlace!(place);
      return;
    }
    switch (place) {
      case V3NavPlace.home:
        AppShell.maybeNavigateTo(context, 'home');
      case V3NavPlace.money:
        AppShell.maybeNavigateTo(context, 'money');
      case V3NavPlace.time:
        AppShell.maybeNavigateTo(context, 'day');
      case V3NavPlace.more:
        AppShell.maybeNavigateTo(context, 'more');
    }
  }

  Future<void> _handleNavAdd(BuildContext context) async {
    final now = ref.read(homeClockNowProvider);
    await V3AddFlow.show(context, anchor: now);
  }

  void _showToast(
    BuildContext context, {
    required String message,
    FutureOr<void> Function()? onUndo,
  }) {
    final host =
        V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState;
    if (host != null) {
      host.show(
        CoveToastEntry(
          message: message,
          undoLabel: 'Undo',
          onUndo: onUndo == null
              ? null
              : () {
                  unawaited(Future<void>.sync(onUndo));
                },
        ),
      );
      return;
    }
    showV3OrLegacyUndoToast(
      context,
      message: message,
      onUndo: onUndo,
    );
  }

  Future<void> _handleOpenEdit(
    BuildContext context,
    LoanSummaryItem loan,
  ) async {
    if (widget.onOpenEditLoan != null) {
      widget.onOpenEditLoan!(loan);
      return;
    }
    final toastHost =
        V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState;
    await openEditLoan(
      context,
      loan.subscription.id,
      toastHost: toastHost,
      isDebugBuildOverride: widget.isDebugBuildOverride,
      onOpenCloseEarly: (_) {
        if (context.mounted) {
          unawaited(_handleOpenCloseEarly(context, loan));
        }
      },
      onDeleted: () {
        if (mounted) {
          setState(() => _deletedInSession = true);
        }
      },
    );
  }

  Future<void> _handleMarkPaid(
    BuildContext context, {
    required LoanSummaryItem loan,
    required String dueOn,
  }) async {
    if (widget.onOpenDidYouPay != null) {
      await widget.onOpenDidYouPay!(loan, dueOn);
      return;
    }
    final toastHost =
        V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState;
    await openDidYouPaySheet(
      context,
      subscription: loan.subscription,
      dueOn: dueOn,
      toastHost: toastHost,
    );
  }

  Future<void> _handleRemindMissedTonight(
    BuildContext context, {
    required CommitmentEvaluatedItem missedItem,
    required int additionalCount,
  }) async {
    if (widget.onRemindMissedTonight != null) {
      widget.onRemindMissedTonight!(missedItem);
      return;
    }
    await remindV3MissedPaymentTonight(
      context,
      ref,
      missedItem.subscription,
      additionalCount: additionalCount,
    );
  }

  Future<void> _handleOpenAllEmis(
    BuildContext context,
    V3LoanPageViewData data,
  ) async {
    await V3LoanAllEmisPage.push(
      context,
      subscriptionId: data.loan.subscription.id,
      hasBottomNav: widget.hasBottomNav,
      onSelectNavPlace: widget.onSelectNavPlace,
      onTapMissedRow: data.isClosed
          ? null
          : (row) {
              unawaited(
                _handleMarkPaid(
                  context,
                  loan: data.loan,
                  dueOn: row.dueOn,
                ),
              );
            },
    );
  }

  Future<void> _handleOpenCloseEarly(
    BuildContext context,
    LoanSummaryItem loan,
  ) async {
    ref
        .read(v3CloseEarlyPickedIdsProvider.notifier)
        .setPicked(<String>[loan.subscription.id]);
    if (widget.onOpenCloseEarly != null) {
      widget.onOpenCloseEarly!(loan);
      return;
    }
    final toastHost =
        V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState;
    await V3CloseEarlyPage.push(
      context,
      initialPickedIds: <String>{loan.subscription.id},
      hasBottomNav: widget.hasBottomNav,
      toastHost: toastHost,
      onSelectNavPlace: widget.onSelectNavPlace,
    );
  }

  Future<void> _handleReopenClosedLoan(
    BuildContext context,
    LocalSubscription sub,
  ) async {
    final now = ref.read(homeClockNowProvider);
    final controller = ref.read(commitmentsControllerProvider);
    final mut = await controller.reopenClosedLoan(
      id: sub.id,
      nowOverride: now,
    );
    await ref
        .read(v3LoanEarlyPayoffAmountsProvider.notifier)
        .removeIds(<String>[sub.id]);
    ref
        .read(v3JustClosedLoansNoticeProvider.notifier)
        .clearIfLoanReopened(sub.id);
    if (!context.mounted) return;
    _showToast(
      context,
      message: 'Reopened ${sub.name}',
      onUndo: mut.undo,
    );
  }

  Future<void> _handleTapDetailRow(
    BuildContext context, {
    required V3LoanPageViewData data,
    required V3LoanDetailRowSpec row,
    required String partnerName,
    required bool hasPartner,
  }) async {
    if (row.isReadOnly || data.isClosed) return;

    final sub = data.loan.subscription;
    final controller = ref.read(commitmentsControllerProvider);
    final now = ref.read(homeClockNowProvider);

    switch (row.id) {
      case V3LoanDetailRowId.lender:
        final res = await V3LoanTextFieldSheet.show(
          context: context,
          title: 'Lender',
          capsLabel: 'LENDER',
          initialValue: data.loan.lender,
          hintText: 'SBI',
        );
        if (res == null || !context.mounted) return;
        final nextVal = res.value?.trim();
        if ((nextVal ?? '') == (data.loan.lender ?? '')) return;
        final mut = await controller.editCommitment(
          id: sub.id,
          lender: nextVal,
          clearLender: nextVal == null || nextVal.isEmpty,
          nowOverride: now,
        );
        if (!context.mounted) return;
        _showToast(context, message: 'Changes saved', onUndo: mut.undo);

      case V3LoanDetailRowId.card:
        final toastHost =
            V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState;
        final res = await V3LoanTextFieldSheet.showCardPicker(
          context: context,
          initialLender: data.loan.lender,
          initialAccountRef: sub.accountRef,
          toastHost: toastHost,
        );
        if (res == null || !context.mounted) return;
        final nextLender = res.value.text?.trim();
        final nextAccRef = res.value.accountRef?.trim();
        final curAccRef = sub.accountRef?.trim();
        final lenderSame = (nextLender ?? '') == (data.loan.lender ?? '');
        final accSame = (nextAccRef ?? '') == (curAccRef ?? '');
        if (lenderSame && accSame) return;
        final mut = await controller.editCommitment(
          id: sub.id,
          lender: nextLender,
          clearLender: nextLender == null || nextLender.isEmpty,
          accountRef: nextAccRef,
          clearAccountRef:
              (nextAccRef == null || nextAccRef.isEmpty) &&
              curAccRef != null &&
              curAccRef.isNotEmpty,
          nowOverride: now,
        );
        if (!context.mounted) return;
        _showToast(context, message: 'Changes saved', onUndo: mut.undo);

      case V3LoanDetailRowId.paysFrom:
        final toastHost =
            V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState;
        final picked = await V3LoanHowPaidSheet.showWithAccount(
          context: context,
          loanType: data.loan.loanType,
          initialMarkedHow: data.loan.markedHow,
          initialAccountRef: sub.accountRef,
          dueDay: data.loan.dueDay,
          lender: data.loan.lender,
          toastHost: toastHost,
        );
        if (picked == null || !context.mounted) return;
        final nextAccRef = picked.accountRef?.trim();
        final curAccRef = sub.accountRef?.trim();
        if (picked.markedHow == data.loan.markedHow &&
            (nextAccRef ?? '') == (curAccRef ?? '')) {
          return;
        }
        final mut = await controller.editCommitment(
          id: sub.id,
          markedHow: picked.markedHow,
          accountRef: nextAccRef,
          clearAccountRef:
              (nextAccRef == null || nextAccRef.isEmpty) &&
              curAccRef != null &&
              curAccRef.isNotEmpty,
          nowOverride: now,
        );
        if (!context.mounted) return;
        _showToast(context, message: 'Changes saved', onUndo: mut.undo);

      case V3LoanDetailRowId.whoPays:
        final currentSplit = CommitmentCustomSplit.tryDecode(sub.splitJson);
        final picked = await V3BillWhoPaysSheet.show(
          context: context,
          initialWhoPays: data.loan.whoPays,
          initialCustomSplit: currentSplit,
          partnerName: partnerName,
          hasPartner: hasPartner,
          billAmount: data.loan.installmentAmount,
          currencySymbol: data.currencySymbol,
        );
        if (picked == null || !context.mounted) return;
        if (picked.whoPays == data.loan.whoPays &&
            picked.customSplit == currentSplit) {
          return;
        }
        final mut = await controller.editCommitment(
          id: sub.id,
          whoPays: picked.whoPays,
          customSplit: picked.customSplit,
          clearCustomSplit: picked.customSplit == null,
          nowOverride: now,
        );
        if (!context.mounted) return;
        _showToast(context, message: 'Changes saved', onUndo: mut.undo);

      case V3LoanDetailRowId.remindMe:
        final curRemind = (sub.remindDaysBefore ?? 2).clamp(0, 7);
        final pickedRemind = await V3BillRemindMeSheet.show(
          context: context,
          initialDaysBefore: curRemind,
        );
        if (pickedRemind == null ||
            pickedRemind == curRemind ||
            !context.mounted) {
          return;
        }
        final mut = await controller.editCommitment(
          id: sub.id,
          remindDaysBefore: pickedRemind,
          nowOverride: now,
        );
        if (!context.mounted) return;
        _showToast(context, message: 'Changes saved', onUndo: mut.undo);

      case V3LoanDetailRowId.loanAccount:
        final res = await V3LoanTextFieldSheet.show(
          context: context,
          title: 'Loan account',
          capsLabel: 'LAST 4 DIGITS',
          initialValue: sub.loanAccountLast4,
          hintText: '3391',
          helperNote: 'No account numbers. Ever.',
          last4DigitsOnly: true,
          monoInput: true,
        );
        if (res == null || !context.mounted) return;
        final nextLast4 = res.value?.trim();
        if ((nextLast4 ?? '') == (sub.loanAccountLast4?.trim() ?? '')) return;
        final mut = await controller.editCommitment(
          id: sub.id,
          loanAccountLast4: nextLast4,
          clearLoanAccountLast4: nextLast4 == null || nextLast4.isEmpty,
          nowOverride: now,
        );
        if (!context.mounted) return;
        _showToast(context, message: 'Changes saved', onUndo: mut.undo);

      case V3LoanDetailRowId.loanAmount:
        final res = await V3LoanAmountFieldSheet.show(
          context: context,
          title: 'Loan amount',
          capsLabel: 'LOAN AMOUNT',
          initialAmount: sub.loanAmount,
        );
        if (res == null || !context.mounted) return;
        final nextAmt = res.value;
        if (nextAmt == sub.loanAmount) return;
        final mut = await controller.editCommitment(
          id: sub.id,
          loanAmount: nextAmt,
          clearLoanAmount: nextAmt == null,
          nowOverride: now,
        );
        if (!context.mounted) return;
        _showToast(context, message: 'Changes saved', onUndo: mut.undo);

      case V3LoanDetailRowId.boughtFor:
        final res = await V3LoanAmountFieldSheet.show(
          context: context,
          title: 'Bought for',
          capsLabel: 'BOUGHT FOR',
          initialAmount: sub.boughtFor,
        );
        if (res == null || !context.mounted) return;
        final nextAmt = res.value;
        if (nextAmt == sub.boughtFor) return;
        final mut = await controller.editCommitment(
          id: sub.id,
          boughtFor: nextAmt,
          clearBoughtFor: nextAmt == null,
          nowOverride: now,
        );
        if (!context.mounted) return;
        _showToast(context, message: 'Changes saved', onUndo: mut.undo);

      case V3LoanDetailRowId.interestRate:
      case V3LoanDetailRowId.interest:
        final curKind = CommitmentInterestKind.tryFromWire(sub.interestKind);
        final res = await V3LoanInterestSheet.show(
          context: context,
          title: row.label,
          initialKind: curKind,
          initialRate: sub.interestRate,
        );
        if (res == null || !context.mounted) return;
        final sel = res.value;
        if (sel.interestKind == curKind &&
            sel.interestRate == sub.interestRate) {
          return;
        }
        final mut = await controller.editCommitment(
          id: sub.id,
          interestKind: sel.interestKind,
          clearInterestKind: sel.interestKind == null,
          interestRate: sel.interestRate,
          clearInterestRate: sel.interestRate == null,
          nowOverride: now,
        );
        if (!context.mounted) return;
        _showToast(context, message: 'Changes saved', onUndo: mut.undo);

      case V3LoanDetailRowId.orderNumber:
        final res = await V3LoanTextFieldSheet.show(
          context: context,
          title: 'Order number',
          capsLabel: 'ORDER NUMBER',
          initialValue: sub.orderNumber,
          hintText: '402-1193842',
          monoInput: true,
        );
        if (res == null || !context.mounted) return;
        final nextOrder = res.value?.trim();
        if ((nextOrder ?? '') == (sub.orderNumber?.trim() ?? '')) return;
        final mut = await controller.editCommitment(
          id: sub.id,
          orderNumber: nextOrder,
          clearOrderNumber: nextOrder == null || nextOrder.isEmpty,
          nowOverride: now,
        );
        if (!context.mounted) return;
        _showToast(context, message: 'Changes saved', onUndo: mut.undo);
    }
  }

  Widget _buildDetailRow({
    required BuildContext context,
    required V3LoanPageViewData data,
    required V3LoanDetailRowSpec spec,
    required bool showSeparator,
    required String partnerName,
    required bool hasPartner,
  }) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final hasValue = spec.hasValue;
    final displayValue = spec.displayValue;

    final Widget valueWidget;
    if (hasValue && spec.useInlineMono) {
      valueWidget = V3InlineMonoText(
        text: displayValue,
        proseStyle: V3Text.cardTitle.copyWith(
          fontWeight: FontWeight.w500,
          color: V3Colors.graphite,
        ),
        monoStyle: V3Text.monoAmount.copyWith(color: V3Colors.graphite),
        textAlign: textScale > 1.0 ? TextAlign.left : TextAlign.right,
      );
    } else {
      valueWidget = Text(
        displayValue,
        textAlign: textScale > 1.0 ? TextAlign.left : TextAlign.right,
        style: V3Text.cardTitle.copyWith(
          fontWeight: FontWeight.w500,
          color: hasValue ? V3Colors.graphite : V3Colors.midText,
        ),
      );
    }

    final Widget trailingWidget = spec.isReadOnly
        ? valueWidget
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: valueWidget),
              const SizedBox(width: V3Space.sheetTopPadding),
              const V3Icon(
                icon: V3IconKey.chevronRight,
                size: V3Size.addHeaderChevron,
                color: V3Colors.midMark,
                excludeFromSemantics: true,
              ),
            ],
          );

    final isScaled = textScale > 1.0;
    final titleLabelWidget = Text(
      spec.label,
      style: V3Text.cardTitle.copyWith(
        fontWeight: FontWeight.w500,
        color: V3Colors.ink,
      ),
    );

    final Widget rowLayout = isScaled
        ? CoveReflowRow(
            trailingGap: V3Space.gridGap,
            stackGap: V3Space.xs,
            allowStack: true,
            body: titleLabelWidget,
            trailing: trailingWidget,
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: titleLabelWidget),
              const SizedBox(width: V3Space.gridGap),
              trailingWidget,
            ],
          );

    final rowContent = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.keypadKeyHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: V3Space.cardPadding),
            child: Align(
              alignment: Alignment.centerLeft,
              child: rowLayout,
            ),
          ),
        ),
        if (showSeparator)
          Container(
            height: V3Size.hairline,
            color: V3Colors.line,
          ),
      ],
    );

    if (spec.isReadOnly) {
      final canOpenLinkedAccountOnClosed = data.isClosed &&
          data.linkedAccount != null &&
          (spec.id == V3LoanDetailRowId.paysFrom ||
              spec.id == V3LoanDetailRowId.card);
      if (canOpenLinkedAccountOnClosed) {
        final linked = data.linkedAccount!;
        void openLinked() {
          unawaited(
            openAccountPage(
              context,
              linked.id,
              fallbackKind: AccountKind.tryFromWire(linked.kind),
              fallbackAccount: linked,
              hasBottomNav: widget.hasBottomNav,
              onSelectNavPlace: widget.onSelectNavPlace,
            ),
          );
        }

        return Semantics(
          key: V3LoanPage.detailRowKey(spec.id),
          container: true,
          button: true,
          enabled: true,
          onTap: openLinked,
          label: '${spec.label}, $displayValue',
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: openLinked,
            child: rowContent,
          ),
        );
      }

      return Semantics(
        key: V3LoanPage.detailRowKey(spec.id),
        container: true,
        label: '${spec.label}, $displayValue',
        excludeSemantics: true,
        child: rowContent,
      );
    }

    VoidCallback handleTap() => () => _handleTapDetailRow(
          context,
          data: data,
          row: spec,
          partnerName: partnerName,
          hasPartner: hasPartner,
        );

    return Semantics(
      key: V3LoanPage.detailRowKey(spec.id),
      container: true,
      button: true,
      enabled: true,
      onTap: handleTap(),
      label: '${spec.label}, $displayValue',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: handleTap(),
        child: rowContent,
      ),
    );
  }

  Widget _buildScaffold(BuildContext hostContext) {
    final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
    final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
    final accounts = ref.watch(v3FilteredAccountsProvider);
    final now = ref.watch(homeClockNowProvider);
    final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
    final viewerRole = ref.watch(v3ViewerCommitmentRoleProvider);
    final header = ref.watch(v3HomeHeaderProvider);
    final hasPartner =
        ref.watch(activeHomeHasPartnerProvider) || header.partner != null;
    final partnerName = header.partner?.name.trim().isNotEmpty == true
        ? header.partner!.name.trim()
        : 'Ancy';
    final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);

    LocalSubscription? resolvedSub;
    for (final s in subscriptions) {
      if (s.id == widget.subscriptionId) {
        resolvedSub = s;
        break;
      }
    }
    if (resolvedSub != null) {
      _deletedInSession = false;
    } else if (!_deletedInSession) {
      resolvedSub = widget.fallbackSubscription;
    }

    final topInset = MediaQuery.paddingOf(hostContext).top;
    final topPad = math.max(
      V3Space.headerTop - _kTopBarHitOverhang,
      topInset + V3Space.md,
    );

    final insideShell =
        hostContext.findAncestorWidgetOfExactType<V3Shell>() != null;
    final showStandaloneBottomNav = widget.hasBottomNav && !insideShell;
    final Widget? bottomBar = showStandaloneBottomNav
        ? Semantics(
            sortKey: const OrdinalSortKey(20.0),
            container: true,
            explicitChildNodes: true,
            child: RepaintBoundary(
              child: Builder(
                builder: (navContext) => V3Nav(
                  selected: V3NavPlace.money,
                  onSelect: (place) => _handleNavSelect(navContext, place),
                  onAdd: () => _handleNavAdd(navContext),
                ),
              ),
            ),
          )
        : null;

    if (resolvedSub == null) {
      return V3Scaffold(
        key: V3LoanPage.pageKey,
        controller: _effectiveScrollController,
        hasBottomNav: widget.hasBottomNav,
        topPadding: topPad,
        headerGap: V3Space.md,
        bottomBar: bottomBar,
        header: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _V3LoanBackButton(
              onTap: () => Navigator.of(hostContext).maybePop(),
            ),
            const SizedBox(height: V3Space.gridGap),
            Semantics(
              header: true,
              child: Text(
                'Deleted',
                style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
              ),
            ),
          ],
        ),
        body: Text(
          'This loan is gone.',
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
      );
    }

    final data = computeLoanPageViewData(
      subscription: resolvedSub,
      payments: payments,
      accounts: accounts,
      now: now,
      viewerRole: viewerRole,
      partnerName: partnerName,
      hasPartner: hasPartner,
      timeZoneOffset: tzOffset,
      homeCreatorId: homeCreatorId,
    );

    if (data == null) {
      return V3Scaffold(
        key: V3LoanPage.pageKey,
        controller: _effectiveScrollController,
        hasBottomNav: widget.hasBottomNav,
        topPadding: topPad,
        headerGap: V3Space.md,
        bottomBar: bottomBar,
        header: _V3LoanBackButton(
          onTap: () => Navigator.of(hostContext).maybePop(),
        ),
        body: const SizedBox.shrink(),
      );
    }

    final headerGap = data.hasMissedCard
        ? V3Space.pageMargin
        : V3Space.pickerSectionTop;

    return V3Scaffold(
      key: V3LoanPage.pageKey,
      controller: _effectiveScrollController,
      hasBottomNav: widget.hasBottomNav,
      topPadding: topPad,
      headerGap: headerGap,
      bottomBar: bottomBar,
      header: Semantics(
        sortKey: const OrdinalSortKey(1.0),
        container: true,
        explicitChildNodes: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _V3LoanBackButton(
                  onTap: () => Navigator.of(hostContext).maybePop(),
                ),
                if (!data.isClosed)
                  V3Button.secondary(
                    key: V3LoanPage.editButtonKey,
                    label: 'Edit',
                    size: V3ButtonSize.small,
                    onPressed: () => _handleOpenEdit(hostContext, data.loan),
                  ),
              ],
            ),
            const SizedBox(height: V3Space.pageMargin - _kTopBarHitOverhang),
            Semantics(
              header: true,
              child: V3InlineMonoText(
                text: data.loan.subscription.name,
                proseStyle: V3Text.pageTitle.copyWith(color: V3Colors.ink),
                monoStyle: V3Text.monoWidget.copyWith(
                  fontWeight: FontWeight.w700,
                  color: V3Colors.ink,
                ),
              ),
            ),
            const SizedBox(height: V3Space.navPadding),
            V3InlineMonoText(
              key: V3LoanPage.subtitleKey,
              text: data.headerSubtitle,
              proseStyle: V3Text.cardTitle.copyWith(
                fontWeight: FontWeight.w500,
                color: V3Colors.graphite,
              ),
              monoStyle: V3Text.monoAmount.copyWith(color: V3Colors.graphite),
            ),
          ],
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (data.hasMissedCard && data.missedItem != null) ...[
            Semantics(
              sortKey: const OrdinalSortKey(2.0),
              container: true,
              explicitChildNodes: true,
              child: RepaintBoundary(
                child: _V3LoanMissedCard(
                  key: V3LoanPage.missedCardKey,
                  title: data.missedCardTitle!,
                  subline: data.missedCardSubline!,
                  additionalCount: data.additionalMissedCount,
                  loanName: data.loan.subscription.name,
                  onMarkPaid: () => _handleMarkPaid(
                    hostContext,
                    loan: data.loan,
                    dueOn: data.missedItem!.dueOn,
                  ),
                  onRemindTonight: () => _handleRemindMissedTonight(
                    hostContext,
                    missedItem: data.missedItem!,
                    additionalCount: data.additionalMissedCount,
                  ),
                ),
              ),
            ),
            const SizedBox(height: V3Space.pickerSectionTop),
          ],
          Semantics(
            sortKey: const OrdinalSortKey(3.0),
            container: true,
            explicitChildNodes: true,
            child: RepaintBoundary(
              child: _V3LoanHeroBlock(
                key: V3LoanPage.heroSectionKey,
                data: data,
              ),
            ),
          ),
          if (!data.isClosed && data.nextEmi != null) ...[
            const SizedBox(height: V3Space.xl + V3Space.xs),
            Semantics(
              sortKey: const OrdinalSortKey(4.0),
              container: true,
              explicitChildNodes: true,
              child: RepaintBoundary(
                child: _V3LoanNextEmiSection(
                  key: V3LoanPage.nextEmiSectionKey,
                  nextEmi: data.nextEmi!,
                  onMarkPaidEarly: () => _handleMarkPaid(
                    hostContext,
                    loan: data.loan,
                    dueOn: data.missedItem?.dueOn ?? data.nextEmi!.dueOn,
                  ),
                ),
              ),
            ),
            const SizedBox(
              height: V3Space.xl + V3Space.xs - _kLinkHitOverhang,
            ),
          ] else
            const SizedBox(height: V3Space.xl + V3Space.xs),
          Semantics(
            sortKey: const OrdinalSortKey(5.0),
            container: true,
            explicitChildNodes: true,
            child: RepaintBoundary(
              child: _V3LoanPaidSection(
                key: V3LoanPage.paidSectionKey,
                data: data,
                onTapAllEmis: data.allEmisLinkLabel == null
                    ? null
                    : () => _handleOpenAllEmis(hostContext, data),
                onTapMissedRow: data.isClosed
                    ? null
                    : (row) => _handleMarkPaid(
                          hostContext,
                          loan: data.loan,
                          dueOn: row.dueOn,
                        ),
              ),
            ),
          ),
          SizedBox(
            height: data.allEmisLinkLabel != null
                ? V3Space.xl + V3Space.xs - _kLinkHitOverhang
                : V3Space.xl + V3Space.xs,
          ),
          Semantics(
            sortKey: const OrdinalSortKey(6.0),
            container: true,
            explicitChildNodes: true,
            child: Column(
              key: V3LoanPage.detailsSectionKey,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                V3Section(
                  label: 'Details',
                  trailing: data.isClosed
                      ? null
                      : Text(
                          'Edit anytime',
                          style: V3Text.small.copyWith(color: V3Colors.graphite),
                        ),
                ),
                for (var i = 0; i < data.detailRows.length; i++)
                  _buildDetailRow(
                    context: hostContext,
                    data: data,
                    spec: data.detailRows[i],
                    showSeparator: i < data.detailRows.length - 1,
                    partnerName: partnerName,
                    hasPartner: hasPartner,
                  ),
                if (!data.isClosed) ...[
                  Align(
                    alignment: Alignment.centerRight,
                    child: _V3LoanQuietArrowLink(
                      key: V3LoanPage.closeEarlyLinkKey,
                      label: 'Close it early',
                      monoFigures: false,
                      onTap: () => _handleOpenCloseEarly(hostContext, data.loan),
                    ),
                  ),
                ] else if (canReopenLoanClosedEarlyOnSameDay(
                  subscription: resolvedSub,
                  now: now,
                  timeZoneOffset: tzOffset,
                )) ...[
                  Align(
                    alignment: Alignment.centerRight,
                    child: _V3LoanQuietArrowLink(
                      key: V3LoanPage.reopenButtonKey,
                      label: 'Reopen',
                      monoFigures: false,
                      onTap: () => _handleReopenClosedLoan(
                        hostContext,
                        resolvedSub!,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final child = Builder(
      builder: (hostContext) => RepaintBoundary(
        child: _buildScaffold(hostContext),
      ),
    );
    if (V3ToastHost.maybeOf(context) != null) {
      return child;
    }
    return V3ToastHost(
      key: _localToastHostKey,
      aboveNavBar: widget.hasBottomNav,
      child: child,
    );
  }
}

// =============================================================================
// 1. HEADER BACK BUTTON (`486:19274`)
// =============================================================================

class _V3LoanBackButton extends StatelessWidget {
  final VoidCallback onTap;

  const _V3LoanBackButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );

    return Align(
      alignment: Alignment.centerLeft,
      child: Transform.translate(
        offset: const Offset(-V3Space.sm, 0),
        child: Semantics(
          button: true,
          enabled: true,
          onTap: onTap,
          label: 'Back',
          excludeSemantics: true,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: V3LoanPage.backButtonKey,
              customBorder: shape,
              onTap: onTap,
              child: SizedBox(
                width: V3Size.minTapTarget,
                height: V3Size.minTapTarget,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: V3Space.sm),
                    child: V3Icons.of(
                      V3IconKey.chevronLeft,
                      size: V3Size.fabIcon,
                      color: V3Colors.ink,
                      excludeFromSemantics: true,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// 2. MISSED-EMI CARD ON TOP (`486:21230`, `V3.4g` item 5)
// =============================================================================

class _V3LoanMissedCard extends StatelessWidget {
  static const double _kButtonHitOverhang =
      (V3Size.minTapTarget - V3Size.buttonSmallHeight) / 2;

  final String title;
  final String subline;
  final int additionalCount;
  final String loanName;
  final VoidCallback onMarkPaid;
  final VoidCallback onRemindTonight;

  const _V3LoanMissedCard({
    super.key,
    required this.title,
    required this.subline,
    required this.additionalCount,
    required this.loanName,
    required this.onMarkPaid,
    required this.onRemindTonight,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final boldText = MediaQuery.boldTextOf(context);
    final indentButtons = textScale <= 1.2 && viewportWidth >= 360.0;

    final fullTitle =
        additionalCount > 0 ? '$title · +$additionalCount more' : title;

    return DecoratedBox(
      decoration: CoveShape.decoration(
        V3Radius.card,
        color: V3Colors.paper,
        smoothing: V3Radius.smoothing,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          V3Space.md,
          V3Space.md,
          V3Space.md,
          V3Space.md - _kButtonHitOverhang,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              container: true,
              label: '$fullTitle. $subline',
              excludeSemantics: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: V3Space.xxs),
                    child: CustomPaint(
                      size: Size.square(V3Size.avatarSmall),
                      painter: _DashedBurntCirclePainter(),
                    ),
                  ),
                  const SizedBox(width: V3Space.gridGap),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        V3InlineMonoText(
                          text: fullTitle,
                          proseStyle: V3Text.rowTitle
                              .copyWith(color: V3Colors.ink)
                              .withBoldText(boldText),
                          monoStyle: V3Text.monoAmount
                              .copyWith(color: V3Colors.ink)
                              .withBoldText(boldText),
                        ),
                        const SizedBox(height: V3Space.xxs),
                        V3InlineMonoText(
                          text: subline,
                          proseStyle: V3Text.secondary.copyWith(
                            color: V3Colors.graphite,
                          ),
                          monoStyle: V3Text.secondary.copyWith(
                            fontFamily: V3Text.monoFamily,
                            fontWeight: FontWeight.w400,
                            color: V3Colors.graphite,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: V3Space.cardPadding - _kButtonHitOverhang),
            Padding(
              padding: EdgeInsets.only(
                left: indentButtons
                    ? V3Size.avatarSmall + V3Space.gridGap
                    : 0.0,
              ),
              child: Wrap(
                spacing: V3Space.sm,
                runSpacing: V3Space.xxs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  V3Button.primary(
                    key: V3LoanPage.missedMarkPaidButtonKey,
                    label: 'Mark it paid',
                    semanticLabel: 'Mark $loanName paid',
                    size: V3ButtonSize.small,
                    onPressed: onMarkPaid,
                  ),
                  V3Button.secondary(
                    key: V3LoanPage.missedRemindTonightButtonKey,
                    label: 'Remind me tonight',
                    semanticLabel: 'Remind me tonight about $loanName',
                    size: V3ButtonSize.small,
                    outlined: true,
                    onPressed: onRemindTonight,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashedBurntCirclePainter extends CustomPainter {
  const _DashedBurntCirclePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final radius = (math.min(size.width, size.height) - V3Size.iconStroke) / 2;
    if (radius <= 0) return;
    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..color = V3Colors.burnt
      ..style = PaintingStyle.stroke
      ..strokeWidth = V3Size.iconStroke
      ..strokeCap = StrokeCap.round;

    const segments = 12;
    const sweep = (2 * math.pi / segments) * 0.52;
    final step = 2 * math.pi / segments;
    final rect = Rect.fromCircle(center: center, radius: radius);
    for (var i = 0; i < segments; i++) {
      canvas.drawArc(rect, i * step, sweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBurntCirclePainter oldDelegate) => false;
}

// =============================================================================
// 3. HERO EMI BLOCK & PROGRESS BAR (`486:19282` .. `486:19366`)
// =============================================================================

class _V3LoanHeroBlock extends StatelessWidget {
  final V3LoanPageViewData data;

  const _V3LoanHeroBlock({
    super.key,
    required this.data,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final boldText = MediaQuery.boldTextOf(context);
    final capsStyle =
        V3Text.widgetCaps.copyWith(color: V3Colors.graphite).withBoldText(boldText);
    final monoCapsNumStyle = V3Text.monoCaps
        .copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite)
        .withBoldText(boldText);

    final paidProgressWidget = Text.rich(
      key: V3LoanPage.paidProgressCapsKey,
      TextSpan(
        children: [
          TextSpan(text: '${data.loan.paidInstallments}', style: monoCapsNumStyle),
          TextSpan(text: ' OF ', style: capsStyle),
          TextSpan(text: '${data.loan.totalInstallments}', style: monoCapsNumStyle),
          TextSpan(text: ' PAID', style: capsStyle),
        ],
      ),
    );

    final Widget sublineWidget;
    if (data.isClosed) {
      sublineWidget = Row(
        key: V3LoanPage.heroSublineKey,
        mainAxisSize: MainAxisSize.min,
        children: [
          V3Icons.of(
            V3IconKey.tick,
            size: V3Size.chevron,
            color: V3Colors.goodTextOnBg,
            excludeFromSemantics: true,
          ),
          const SizedBox(width: V3Space.navPadding),
          Flexible(
            child: Text(
              data.heroSubline,
              style: V3Text.cardTitle.copyWith(
                fontWeight: FontWeight.w600,
                color: V3Colors.goodTextOnBg,
              ),
            ),
          ),
        ],
      );
    } else {
      sublineWidget = V3InlineMonoText(
        key: V3LoanPage.heroSublineKey,
        text: data.heroSubline,
        proseStyle: V3Text.cardTitle.copyWith(
          fontWeight: FontWeight.w500,
          color: V3Colors.graphite,
        ),
        monoStyle: V3Text.monoAmount.copyWith(color: V3Colors.graphite),
      );
    }

    final emiSpoken = formatCoveCurrency(
      data.loan.installmentAmount,
      data.currencySymbol,
      compact: false,
    );
    final heroSummaryLabel =
        'Every month $emiSpoken, ${data.loan.paidInstallments} of '
        '${data.loan.totalInstallments} paid. ${data.heroSubline}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          label: heroSummaryLabel,
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CoveReflowRow(
                allowStack: textScale > 1.35,
                trailingGap: V3Space.sm,
                stackGap: V3Space.xxs,
                body: Text('EVERY MONTH', style: capsStyle),
                trailing: paidProgressWidget,
              ),
              const SizedBox(height: V3Space.sheetTopPadding),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: V3MonoFloorBox.figureOnly(
                  child: CoveAmount(
                    key: V3LoanPage.heroAmountKey,
                    amount: data.loan.installmentAmount,
                    symbol: data.currencySymbol,
                    compact: false,
                    style: V3Text.monoAmountInput,
                    color: V3Colors.ink,
                  ),
                ),
              ),
              const SizedBox(height: V3Space.navPadding),
              sublineWidget,
            ],
          ),
        ),
        const SizedBox(height: V3Space.lg),
        V3LoanEmiTickBar(
          key: V3LoanPage.tickBarKey,
          totalCount: data.totalTicks,
          paidCount: data.paidTicks,
          missedCount: data.missedTicks,
          startLabel: data.startMonthCaps,
          endLabel: data.endMonthCaps,
        ),
        const SizedBox(height: V3Space.sm),
        CoveReflowRow(
          allowStack: textScale > 1.35,
          trailingGap: V3Space.sm,
          stackGap: V3Space.xxs,
          body: Text(
            data.startMonthCaps,
            key: V3LoanPage.startMonthLabelKey,
            style: V3Text.monoSmall.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
          trailing: Text(
            data.endMonthCaps,
            key: V3LoanPage.endMonthLabelKey,
            style: V3Text.monoSmall.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.ink,
            ),
          ),
        ),
        const SizedBox(height: V3Space.lg),
        LayoutBuilder(
          builder: (context, constraints) {
            final stackStats = textScale > 1.3 || constraints.maxWidth < 280.0;
            final leftStat = _V3LoanDebtStatTile(
              key: V3LoanPage.statLeftToPayKey,
              label: 'LEFT TO PAY',
              uppercaseLabel: true,
              amount: data.loan.leftToPay,
              currencySymbol: data.currencySymbol,
            );
            final paidStat = _V3LoanDebtStatTile(
              key: V3LoanPage.statPaidSoFarKey,
              label: 'Paid so far',
              uppercaseLabel: false,
              amount: data.loan.paidSoFar,
              currencySymbol: data.currencySymbol,
            );
            if (stackStats) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  leftStat,
                  const SizedBox(height: V3Space.gridGap),
                  paidStat,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: leftStat),
                const SizedBox(width: V3Space.gridGap),
                Expanded(child: paidStat),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _V3LoanDebtStatTile extends StatelessWidget {
  final String label;
  final bool uppercaseLabel;
  final double amount;
  final String currencySymbol;

  const _V3LoanDebtStatTile({
    super.key,
    required this.label,
    required this.uppercaseLabel,
    required this.amount,
    required this.currencySymbol,
  });

  @override
  Widget build(BuildContext context) {
    final spokenAmount = formatCoveCurrency(
      amount,
      currencySymbol,
      compact: false,
    );
    final labelStyle = uppercaseLabel
        ? V3Text.widgetCaps.copyWith(color: V3Colors.graphite)
        : V3Text.small.copyWith(
            fontWeight: FontWeight.w700,
            color: V3Colors.graphite,
          );

    return Semantics(
      container: true,
      label: '$label $spokenAmount',
      excludeSemantics: true,
      child: Container(
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: V3Colors.line, width: V3Size.hairline),
          ),
        ),
        padding: const EdgeInsets.only(top: V3Space.gridGap),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: labelStyle),
            const SizedBox(height: V3Space.xs),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: CoveAmount(
                amount: amount,
                symbol: currencySymbol,
                compact: false,
                style: V3Text.monoAmount,
                color: V3Colors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// `28dp` full-width one-line-per-EMI progress bar (`486:19291`, `486:21250`):
/// - Paid ticks in [V3Colors.good] (`#56933A`).
/// - Missed ticks in [V3Colors.burnt] (`#B3430F`).
/// - Remaining ticks in [V3Colors.ghost] (`#BEBEBB`).
class V3LoanEmiTickBar extends StatelessWidget {
  final int totalCount;
  final int paidCount;
  final int missedCount;
  final String startLabel;
  final String endLabel;

  const V3LoanEmiTickBar({
    super.key,
    required this.totalCount,
    required this.paidCount,
    required this.missedCount,
    required this.startLabel,
    required this.endLabel,
  });

  @override
  Widget build(BuildContext context) {
    final safeTotal = math.max(1, totalCount);
    final safePaid = paidCount.clamp(0, safeTotal);
    final safeMissed = missedCount.clamp(0, safeTotal - safePaid);
    final leftCount = safeTotal - safePaid - safeMissed;
    final targetShare = safePaid / safeTotal;

    final missedPhrase = safeMissed > 0 ? ', $safeMissed missed' : '';
    final semanticSummary =
        '$safePaid of $safeTotal EMIs paid$missedPhrase, $leftCount left, '
        'from $startLabel to $endLabel';

    return Semantics(
      container: true,
      label: semanticSummary,
      excludeSemantics: true,
      child: V3ChartTween(
        target: targetShare,
        builder: (context, animatedShare) {
          return LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : V3Size.contentDesignWidth;
              // Keep at least `2.5dp` clear gap between `1.5dp` strokes so
              // long 180-360 month tenures never merge into a solid block,
              // while `<= 88` EMIs (`24`, `48`, `60`) draw 1-line-per-EMI.
              final maxReadable = math.max(
                12,
                ((width + 2.5) / (V3Size.iconStroke + 2.5)).floor(),
              );
              final displayTotal = math.min(safeTotal, maxReadable);
              final int displayPaid;
              final int displayMissed;
              if (displayTotal == safeTotal) {
                displayPaid = safePaid;
                displayMissed = safeMissed;
              } else {
                displayPaid = (displayTotal * (safePaid / safeTotal)).round();
                displayMissed = safeMissed > 0
                    ? math
                        .max(
                          1,
                          (displayTotal * (safeMissed / safeTotal)).round(),
                        )
                        .clamp(0, math.max(0, displayTotal - displayPaid))
                    : 0;
              }

              return CustomPaint(
                size: Size(width, V3Size.avatar),
                painter: _V3LoanEmiTickBarPainter(
                  totalTicks: displayTotal,
                  paidTicks: displayPaid,
                  missedTicks: displayMissed,
                  animatedPaidShare: animatedShare,
                  targetPaidShare: targetShare,
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _V3LoanEmiTickBarPainter extends CustomPainter {
  final int totalTicks;
  final int paidTicks;
  final int missedTicks;
  final double animatedPaidShare;
  final double targetPaidShare;

  const _V3LoanEmiTickBarPainter({
    required this.totalTicks,
    required this.paidTicks,
    required this.missedTicks,
    required this.animatedPaidShare,
    required this.targetPaidShare,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (totalTicks <= 0 || size.width <= 0 || size.height <= 0) return;

    const strokeW = V3Size.iconStroke;
    final pitch = totalTicks > 1
        ? (size.width - strokeW) / (totalTicks - 1)
        : 0.0;

    final paidPaint = Paint()
      ..color = V3Colors.good
      ..strokeWidth = strokeW
      ..style = PaintingStyle.stroke;
    final missedPaint = Paint()
      ..color = V3Colors.burnt
      ..strokeWidth = strokeW
      ..style = PaintingStyle.stroke;
    final leftPaint = Paint()
      ..color = V3Colors.ghost
      ..strokeWidth = strokeW
      ..style = PaintingStyle.stroke;

    final isSettled = (animatedPaidShare - targetPaidShare).abs() < 1e-4;
    final animPaidCount = isSettled
        ? paidTicks
        : (totalTicks * animatedPaidShare).round().clamp(0, paidTicks);

    for (var i = 0; i < totalTicks; i++) {
      final x = totalTicks == 1 ? size.width / 2 : strokeW / 2 + i * pitch;
      final Paint paint;
      if (i < animPaidCount) {
        paint = paidPaint;
      } else if (i >= paidTicks && i < paidTicks + missedTicks) {
        paint = missedPaint;
      } else {
        paint = leftPaint;
      }
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _V3LoanEmiTickBarPainter oldDelegate) {
    return oldDelegate.totalTicks != totalTicks ||
        oldDelegate.paidTicks != paidTicks ||
        oldDelegate.missedTicks != missedTicks ||
        oldDelegate.animatedPaidShare != animatedPaidShare ||
        oldDelegate.targetPaidShare != targetPaidShare;
  }
}

// =============================================================================
// 4. NEXT EMI SECTION (`486:19367`, `V3.4g` item 2)
// =============================================================================

class _V3LoanNextEmiSection extends StatelessWidget {
  final V3LoanNextEmiData nextEmi;
  final VoidCallback onMarkPaidEarly;

  const _V3LoanNextEmiSection({
    super.key,
    required this.nextEmi,
    required this.onMarkPaidEarly,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        V3Section(
          label: 'Next EMI',
          trailing: V3InlineMonoText(
            key: V3LoanPage.nextEmiCountdownKey,
            text: nextEmi.countdownLabel,
            proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoSmall.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
        ),
        const SizedBox(height: V3Space.xxs),
        Semantics(
          container: true,
          label: '${nextEmi.dateLabel}. ${nextEmi.reminderLabel}',
          excludeSemantics: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: V3Space.cardPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                V3InlineMonoText(
                  key: V3LoanPage.nextEmiDateKey,
                  text: nextEmi.dateLabel,
                  proseStyle: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                  monoStyle: V3Text.monoAmount.copyWith(color: V3Colors.ink),
                ),
                const SizedBox(height: V3Space.xxs),
                V3InlineMonoText(
                  key: V3LoanPage.nextEmiReminderKey,
                  text: nextEmi.reminderLabel,
                  proseStyle: V3Text.secondary.copyWith(
                    color: V3Colors.graphite,
                  ),
                  monoStyle: V3Text.secondary.copyWith(
                    fontFamily: V3Text.monoFamily,
                    fontWeight: FontWeight.w400,
                    color: V3Colors.graphite,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (nextEmi.styleLine != null) ...[
          V3InlineMonoText(
            key: V3LoanPage.nextEmiStyleLineKey,
            text: nextEmi.styleLine!,
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.secondary.copyWith(
              fontFamily: V3Text.monoFamily,
              fontWeight: FontWeight.w400,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: V3Colors.graphite,
            ),
          ),
        ],
        Align(
          alignment: Alignment.centerRight,
          child: _V3LoanQuietArrowLink(
            key: V3LoanPage.markPaidEarlyLinkKey,
            label: 'Paid already? Mark it paid',
            monoFigures: false,
            onTap: onMarkPaidEarly,
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// 5. PAID SECTION (`486:19378`, `486:21324`, `V3.4g` items 3 & 5)
// =============================================================================

class _V3LoanPaidSection extends StatelessWidget {
  final V3LoanPageViewData data;
  final VoidCallback? onTapAllEmis;
  final ValueChanged<V3LoanHistoryRow>? onTapMissedRow;

  const _V3LoanPaidSection({
    super.key,
    required this.data,
    required this.onTapAllEmis,
    required this.onTapMissedRow,
  });

  @override
  Widget build(BuildContext context) {
    final rows = data.previewHistoryRows;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        V3Section(
          label: 'Paid',
          trailing: Text(
            'Newest first',
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
        ),
        const SizedBox(height: V3Space.xxs),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: V3Space.cardPadding),
            child: Text(
              'No EMIs paid yet.',
              style: V3Text.secondary.copyWith(color: V3Colors.midText),
            ),
          )
        else
          for (var i = 0; i < rows.length; i++)
            _buildHistoryRow(context, rows[i], isLast: i == rows.length - 1),
        if (data.allEmisLinkLabel != null && onTapAllEmis != null)
          Align(
            alignment: Alignment.centerRight,
            child: _V3LoanQuietArrowLink(
              key: V3LoanPage.allEmisLinkKey,
              label: data.allEmisLinkLabel!,
              monoFigures: true,
              onTap: onTapAllEmis!,
            ),
          ),
      ],
    );
  }

  Widget _buildHistoryRow(
    BuildContext context,
    V3LoanHistoryRow row, {
    required bool isLast,
  }) {
    final isScaled = MediaQuery.textScalerOf(context).scale(1.0) > 1.0;
    final dateLabel = row.formatDateLabel();
    final statusColor = row.isMissed ? V3Colors.burnt : V3Colors.goodTextOnBg;
    final tapCallback = (row.isMissed && onTapMissedRow != null)
        ? () => onTapMissedRow!(row)
        : null;

    final leftWidget = V3InlineMonoText(
      text: dateLabel,
      proseStyle: V3Text.rowTitle.copyWith(color: V3Colors.ink),
      monoStyle: V3Text.monoAmount.copyWith(color: V3Colors.ink),
    );
    final rightWidget = Text(
      row.statusLabel,
      style: V3Text.secondary.copyWith(color: statusColor),
    );

    final rowLayout = isScaled
        ? CoveReflowRow(
            trailingGap: V3Space.gridGap,
            stackGap: V3Space.xs,
            allowStack: true,
            body: leftWidget,
            trailing: rightWidget,
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: leftWidget),
              const SizedBox(width: V3Space.gridGap),
              rightWidget,
            ],
          );

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
            child: Align(
              alignment: Alignment.centerLeft,
              child: rowLayout,
            ),
          ),
        ),
        if (!isLast)
          Container(
            height: V3Size.hairline,
            color: V3Colors.line,
          ),
      ],
    );

    if (tapCallback == null) {
      return Semantics(
        key: V3LoanPage.historyRowKey(row.dueOn),
        container: true,
        label: '$dateLabel, ${row.statusLabel}',
        excludeSemantics: true,
        child: content,
      );
    }

    return Semantics(
      key: V3LoanPage.historyRowKey(row.dueOn),
      container: true,
      button: true,
      enabled: true,
      onTap: tapCallback,
      label: '$dateLabel, ${row.statusLabel}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: tapCallback,
        child: content,
      ),
    );
  }
}

// =============================================================================
// 6. QUIET IN-APP ARROW LINK (`486:8135` `CTA / Link`)
// =============================================================================

class _V3LoanQuietArrowLink extends StatelessWidget {
  final String label;
  final bool monoFigures;
  final VoidCallback onTap;

  const _V3LoanQuietArrowLink({
    super.key,
    required this.label,
    required this.monoFigures,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );
    final textStyle = V3Text.pill.copyWith(color: V3Colors.midText);

    return Transform.translate(
      offset: const Offset(V3Space.xs, 0),
      child: Semantics(
        container: true,
        button: true,
        enabled: true,
        label: label,
        onTap: onTap,
        excludeSemantics: true,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            customBorder: shape,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: V3Size.minTapTarget,
                minHeight: V3Size.minTapTarget,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: V3Space.xs),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: monoFigures
                          ? V3InlineMonoText(
                              text: label,
                              proseStyle: textStyle,
                              monoStyle: textStyle.copyWith(
                                fontFamily: V3Text.monoFamily,
                                fontWeight: FontWeight.w400,
                              ),
                            )
                          : Text(label, style: textStyle),
                    ),
                    const SizedBox(width: V3Space.xs),
                    V3Icons.of(
                      V3IconKey.arrowRight,
                      size: V3Size.linkArrow,
                      color: V3Colors.midText,
                      excludeFromSemantics: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
