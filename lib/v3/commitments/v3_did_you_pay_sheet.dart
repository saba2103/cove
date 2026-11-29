import 'dart:async';
import 'dart:math' as math;

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/notifications/notification_controller.dart';
import '../../features/notifications/notification_copy.dart';
import '../../features/profile/preferences_controller.dart';
import '../../features/subscriptions/commitment_models.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../add/v3_add_sheet_frame.dart' show V3DiscardConfirmSheet;
import '../add/v3_inline_mono_text.dart';
import '../bills/bill_sheet_helpers.dart';
import '../bills/v3_all_bills_paid_celebration.dart';
import '../home/home_headline.dart';
import '../home/v3_home_actions.dart';
import '../home/v3_home_data.dart';
import '../income/income_data.dart';
import '../income/v3_income_pickers.dart' show V3IncomeAmountField;
import '../loans/v3_loan_celebrations.dart';
import '../money/money_maths.dart';
import '../money/money_providers.dart';
import '../spends/budget_months.dart';
import '../spends/spend_maths.dart';
import '../spends/spend_providers.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'bills_celebration_maths.dart';
import 'bills_maths.dart';
import 'commitment_backfill.dart';
import 'commitment_data.dart';
import 'commitment_due_maths.dart';
import 'commitment_providers.dart';
import 'commitment_sources.dart';
import 'loans_maths.dart';

/// Visual state of each month slot in `"LAST 6 EMIS"` (`486:21179`).
enum V3DidYouPayMonthState {
  /// Paid prior EMI month (`32×32dp` green `good` circle + white tick, `graphite` caps).
  paid,

  /// The EMI month currently being confirmed (`32×32dp` `1.5dp` dashed `burnt` circle, `burnt` caps).
  target,

  /// An earlier unpaid missed EMI month (`32×32dp` `1.5dp` dashed `burnt` circle, `graphite` caps).
  missed,

  /// Calendar month prior to `firstEmiMonth` (when a loan is `< 6` months old).
  unscheduled,
}

/// One column inside `"LAST 6 EMIS"` (`486:21180` .. `486:21200`).
@immutable
class V3DidYouPayMonthSlot {
  /// Canonical `'YYYY-MM'` month key (`'2026-05'`).
  final String monthKey;

  /// Uppercase 3-letter month code (`'MAY'`, `'OCT'`).
  final String monthCaps;

  final V3DidYouPayMonthState state;

  const V3DidYouPayMonthSlot({
    required this.monthKey,
    required this.monthCaps,
    required this.state,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3DidYouPayMonthSlot &&
          monthKey == other.monthKey &&
          monthCaps == other.monthCaps &&
          state == other.state;

  @override
  int get hashCode => Object.hash(monthKey, monthCaps, state);
}

/// Worked-out view data for [V3DidYouPaySheet] (`V3.4i` item 1, Figma `486:21167`,
/// prototype `money.js:232-240` `SHEETS.didPay`).
@immutable
class V3DidYouPaySheetData {
  final LocalSubscription subscription;
  final CommitmentKind kind;
  final String name;
  final String currencySymbol;

  /// Scheduled amount of the commitment (`₹25,201`).
  final double scheduledAmount;

  /// Formatted scheduled amount (`'₹25,201'`).
  final String formattedAmount;

  /// Canonical `'YYYY-MM-DD'` due date key being marked.
  final String dueOn;

  /// Calendar due date at midnight.
  final DateTime dueDate;

  /// `true` when `dueDate` is strictly before `today` (`"was due Sun 25 Oct"`).
  final bool isMissed;

  /// `"Wedding loan · was due Sun 25 Oct"` (missed) or `"Wedding loan · due Tue 10 Nov"` (upcoming/today).
  final String subtitle;

  /// `"LAST 6 EMIS"` (`null` for non-loan bills/subscriptions).
  final String? stripHeaderCaps;

  /// Six month columns ending at `dueOn`'s month (empty for non-loan bills/subscriptions).
  final List<V3DidYouPayMonthSlot> monthSlots;

  /// `"14 of 48 paid. This one makes it 15."` (`null` for non-loan bills/subscriptions).
  final String? progressLine;

  final int? paidBefore;
  final int? paidAfter;
  final int? totalInstallments;

  V3DidYouPaySheetData({
    required this.subscription,
    required this.kind,
    required this.name,
    required this.currencySymbol,
    required this.scheduledAmount,
    required this.formattedAmount,
    required this.dueOn,
    required this.dueDate,
    required this.isMissed,
    required this.subtitle,
    this.stripHeaderCaps,
    List<V3DidYouPayMonthSlot> monthSlots = const <V3DidYouPayMonthSlot>[],
    this.progressLine,
    this.paidBefore,
    this.paidAfter,
    this.totalInstallments,
  }) : monthSlots = List<V3DidYouPayMonthSlot>.unmodifiable(monthSlots);

  bool get isLoan => kind == CommitmentKind.loan;
}

/// Outcome returned when [V3DidYouPaySheet] closes.
enum V3DidYouPayOutcome {
  /// User tapped `"Yes, I paid it"` — payment record written with Undo toast.
  markedPaid,

  /// User tapped `"Not yet"` — missed card kept and tonight reminder scheduled once.
  notYet,

  /// User dismissed via scrim, grabber drag, or system Back without answering.
  dismissed,
}

/// Pure computation of [V3DidYouPaySheetData] (`V3.4i` item 1).
V3DidYouPaySheetData computeDidYouPaySheetData({
  required LocalSubscription subscription,
  Iterable<LocalCommitmentPayment> payments = const <LocalCommitmentPayment>[],
  required DateTime now,
  String? dueOnOverride,
  Duration? timeZoneOffset,
  String? homeCreatorId,
  String currencySymbol = '₹',
}) {
  final today = resolveCommitmentToday(now, timeZoneOffset: timeZoneOffset);
  final kind = resolveEffectiveCommitmentKind(
        subscription,
        homeCreatorId: homeCreatorId,
      ) ??
      (subscription.isEmi ? CommitmentKind.loan : CommitmentKind.bill);

  final subPayments = payments
      .where((p) => p.subscriptionId == subscription.id)
      .toList(growable: false);

  // Resolve target `dueOn` (`dueOnOverride` -> oldest missed -> soonest upcoming -> `nextBillingDate`).
  String resolvedDueOn;
  if (dueOnOverride != null && isValidCommitmentDateKey(dueOnOverride)) {
    resolvedDueOn = dueOnOverride;
  } else {
    final evaluated = evaluateSingleCommitmentDue(
      subscription: subscription,
      now: now,
      payments: subPayments,
      timeZoneOffset: timeZoneOffset,
      homeCreatorId: homeCreatorId,
    );
    final oldestMissed = evaluated.where((i) => i.isMissed).firstOrNull;
    final nextUnpaid = evaluated.firstOrNull;
    if (oldestMissed != null) {
      resolvedDueOn = oldestMissed.dueOn;
    } else if (nextUnpaid != null) {
      resolvedDueOn = nextUnpaid.dueOn;
    } else {
      final alignedNext = alignCommitmentDateZone(
        subscription.nextBillingDate,
        now: now,
        timeZoneOffset: timeZoneOffset,
      );
      resolvedDueOn = formatCommitmentDateKey(
        DateTime(alignedNext.year, alignedNext.month, alignedNext.day),
      );
    }
  }

  final dueDate = parseCommitmentDateKey(resolvedDueOn);
  final isMissed = dueDate.isBefore(today);
  final cleanSymbol = currencySymbol.isNotEmpty ? currencySymbol : '₹';
  final cleanAmount = paiseToRupees(moneyAmountInPaise(subscription.amount));
  final formattedAmt = formatCoveCurrency(
    cleanAmount,
    cleanSymbol,
    compact: false,
  );
  final weekdayDate =
      '${shortCommitmentWeekday(dueDate)} ${dueDate.day} ${shortSpendMonthName(dueDate.month)}';
  final subtitle = isMissed
      ? '${subscription.name} · was due $weekdayDate'
      : '${subscription.name} · due $weekdayDate';

  if (kind != CommitmentKind.loan) {
    return V3DidYouPaySheetData(
      subscription: subscription,
      kind: kind,
      name: subscription.name,
      currencySymbol: cleanSymbol,
      scheduledAmount: cleanAmount,
      formattedAmount: formattedAmt,
      dueOn: resolvedDueOn,
      dueDate: dueDate,
      isMissed: isMissed,
      subtitle: subtitle,
    );
  }

  final loanSummary = computeLoanSummaryItem(
    subscription: subscription,
    payments: subPayments,
    now: now,
    timeZoneOffset: timeZoneOffset,
    homeCreatorId: homeCreatorId,
  );

  final total = math.max(
    1,
    loanSummary?.totalInstallments ?? subscription.totalInstallments ?? 12,
  );
  final paidBefore =
      (loanSummary?.paidInstallments ?? subscription.paidInstallments ?? 0)
          .clamp(0, total);
  final paidAfter = math.min(total, paidBefore + 1);
  final progressLine =
      '$paidBefore of $total paid. This one makes it $paidAfter.';

  final effPayments = effectivePaymentsForLoan(
    subscription: subscription,
    explicitPayments: subPayments,
    now: now,
    timeZoneOffset: timeZoneOffset,
  );
  final firstEmiMonth = loanSummary?.firstEmiMonth ??
      subscription.firstEmiMonth ??
      formatCommitmentMonthKey(dueDate);
  final targetMonthKey = resolvedDueOn.substring(0, 7);

  final slots = <V3DidYouPayMonthSlot>[];
  for (var offset = -5; offset <= 0; offset++) {
    final mKey = addCommitmentMonths(targetMonthKey, offset);
    final parsed = parseCommitmentMonthKey(mKey);
    final mCaps = shortSpendMonthName(parsed.month).toUpperCase();

    final V3DidYouPayMonthState slotState;
    if (mKey == targetMonthKey) {
      slotState = V3DidYouPayMonthState.target;
    } else if (mKey.compareTo(firstEmiMonth) < 0) {
      slotState = V3DidYouPayMonthState.unscheduled;
    } else {
      final res = resolveCommitmentPaymentForMonth(
        subscription: subscription,
        month: mKey,
        today: today,
        payments: effPayments,
        homeCreatorId: homeCreatorId,
      );
      if (res.isPaid) {
        slotState = V3DidYouPayMonthState.paid;
      } else if (res.isMissed) {
        slotState = V3DidYouPayMonthState.missed;
      } else {
        slotState = V3DidYouPayMonthState.unscheduled;
      }
    }

    slots.add(
      V3DidYouPayMonthSlot(
        monthKey: mKey,
        monthCaps: mCaps,
        state: slotState,
      ),
    );
  }

  return V3DidYouPaySheetData(
    subscription: subscription,
    kind: kind,
    name: subscription.name,
    currencySymbol: cleanSymbol,
    scheduledAmount: cleanAmount,
    formattedAmount: formattedAmt,
    dueOn: resolvedDueOn,
    dueDate: dueDate,
    isMissed: isMissed,
    subtitle: subtitle,
    stripHeaderCaps: 'LAST 6 EMIS',
    monthSlots: slots,
    progressLine: progressLine,
    paidBefore: paidBefore,
    paidAfter: paidAfter,
    totalInstallments: total,
  );
}

/// Computes the post-mark `"Saved. ..."` toast message (`05-copy.md:20`,
/// `V3.4d` item 4, `V3.4i` item 1) from freshly updated records so it is
/// immediately exact on the frame the sheet closes:
/// - When household income has landed this month (`incomeThisMonth > 0`):
///   `"Saved. ₹X left this month"` (or `"Saved. ₹0 left this month"`).
/// - When no household income is recorded yet:
///   - For bills/subscriptions: `"Saved. ₹X left this month"` (remaining bills this month).
///   - For loans: `"Saved. 15 of 48 paid"`.
Future<String> computePostMarkCommitmentToastMessage({
  required WidgetRef ref,
  required DateTime now,
  required Duration? timeZoneOffset,
  required LocalSubscription markedSubscription,
  required CommitmentMutationResult mutation,
  required double paidAmount,
  required String currencySymbol,
}) async {
  final zonedNow =
      (timeZoneOffset != null && now.isUtc) ? now.add(timeZoneOffset) : now;
  final currentMonthKey = formatIncomeMonthKey(zonedNow);
  final cleanSymbol = currencySymbol.isNotEmpty ? currencySymbol : '₹';
  final homeCreatorId = ref.read(v3SafeActiveHomeCreatorIdProvider);

  // Read fresh subscriptions & payments from SQLite (or fall back to provider
  // snapshots patched with the newly written payment row in Fake-DB tests).
  List<LocalSubscription> subs;
  List<LocalCommitmentPayment> payments;
  try {
    final db = ref.read(appDatabaseProvider);
    final homeId = ref.read(activeHomeIdProvider) ?? markedSubscription.homeId;
    final userId = ref.read(authProvider).value?.id;
    subs = await db.getSubscriptions(homeId, currentUserId: userId);
    payments = await db.getCommitmentPaymentsForHome(
      homeId,
      currentUserId: userId,
    );
  } catch (_) {
    final cachedSubs = ref.read(v3FilteredSubscriptionsProvider);
    final cachedPayments = ref.read(v3FilteredCommitmentPaymentsProvider);
    final dueOn = mutation.dueOn ??
        formatCommitmentDateKey(markedSubscription.nextBillingDate.toLocal());
    final isEmi = markedSubscription.kind == CommitmentKind.loan.wireValue ||
        markedSubscription.isEmi;
    subs = cachedSubs.map((s) {
      if (s.id != markedSubscription.id) return s;
      final nextPaid =
          isEmi ? ((s.paidInstallments ?? 0) + 1) : s.paidInstallments;
      return s.copyWith(
        nextBillingDate: CommitmentsController.advanceNextBillingDate(
          currentNextBillingDate: s.nextBillingDate,
          billingCycle: s.billingCycle,
          dueDay: s.dueDay,
        ),
        paidInstallments:
            nextPaid != null ? Value(nextPaid) : const Value.absent(),
      );
    }).toList(growable: false);
    payments = <LocalCommitmentPayment>[
      ...cachedPayments.where(
        (p) =>
            !(p.subscriptionId == markedSubscription.id && p.dueOn == dueOn),
      ),
      LocalCommitmentPayment(
        id: mutation.paymentId ?? 'temp_paid_${markedSubscription.id}',
        subscriptionId: markedSubscription.id,
        dueOn: dueOn,
        state: CommitmentPaymentState.paid.wireValue,
        paidOn: formatCommitmentDateKey(zonedNow),
        amount: paidAmount,
        source: CommitmentPaymentSource.exact.wireValue,
        markedAt: now.toUtc(),
      ),
    ];
  }

  final incomeFigures =
      ref.read(v3IncomeFiguresForMonthProvider(currentMonthKey));
  if (moneyAmountInPaise(incomeFigures.incomeThisMonth) > 0) {
    final billsSnap = V3CommitmentsBillsSource(
      subscriptions: subs,
      payments: payments,
      homeCreatorId: homeCreatorId,
    ).billsForMonth(month: currentMonthKey, now: now);
    final loansSnap = V3CommitmentsLoansSource(
      subscriptions: subs,
      payments: payments,
      homeCreatorId: homeCreatorId,
    ).loansForMonth(month: currentMonthKey, now: now);
    final savingsSnap = ref.read(v3MoneySavingsForMonthProvider(currentMonthKey));
    final spendsThisMonth = ref
        .read(v3AllDayToDaySpendsProvider)
        .where(
          (e) =>
              formatBudgetMonthKey(
                alignCommitmentDateZone(
                  e.expenseDate,
                  now: now,
                  timeZoneOffset: timeZoneOffset,
                ),
              ) ==
              currentMonthKey,
        )
        .fold<double>(0.0, (sum, e) => sum + e.amount);

    final left = computeMoneyLeft(
      incomeLanded: incomeFigures.incomeThisMonth,
      bills: billsSnap.total,
      emis: loansSnap.emisPerMonth,
      savings: savingsSnap.savedThisMonth,
      spendsSoFar: spendsThisMonth,
    );
    return formatBillMarkPaidToastMessage(
      leftThisMonth: left,
      currencySymbol: cleanSymbol,
    );
  }

  final kind = resolveEffectiveCommitmentKind(
        markedSubscription,
        homeCreatorId: homeCreatorId,
      ) ??
      (markedSubscription.isEmi ? CommitmentKind.loan : CommitmentKind.bill);

  if (kind == CommitmentKind.loan) {
    final updatedSub = subs
            .where((s) => s.id == markedSubscription.id)
            .firstOrNull ??
        markedSubscription;
    final loanSummary = computeLoanSummaryItem(
      subscription: updatedSub,
      payments: payments,
      now: now,
      timeZoneOffset: timeZoneOffset,
      homeCreatorId: homeCreatorId,
    );
    if (loanSummary != null) {
      return 'Saved. ${loanSummary.paidInstallments} of ${loanSummary.totalInstallments} paid';
    }
  }

  final billsOverview = computeBillsOverview(
    subscriptions: subs,
    payments: payments,
    month: currentMonthKey,
    now: now,
    timeZoneOffset: timeZoneOffset,
    homeCreatorId: homeCreatorId,
  );
  return formatBillMarkPaidToastMessage(
    leftThisMonth: billsOverview.leftThisMonth,
    currencySymbol: cleanSymbol,
  );
}

/// Opens the Cove v3 `"Did you pay ₹X?"` bottom sheet (`V3.4i` items 1 & 2;
/// Figma `486:21167`).
///
/// Wired across:
/// - Home's `V3MissedPaymentCard` (`486:11689`)
/// - `V3LoansPage`'s missed-EMI card (`486:21381`)
/// - `V3LoanPage`'s missed card, `"Paid already? Mark it paid"`, and `"Missed"` rows (`486:21219`)
/// - `V3BillsPage`'s missed-bill card
Future<V3DidYouPayOutcome> openDidYouPaySheet(
  BuildContext context, {
  required LocalSubscription subscription,
  String? dueOn,
  int additionalMissedCount = 0,
  V3ToastHostState? toastHost,
}) async {
  final resolvedHost = toastHost ?? V3ToastHost.maybeOf(context);
  final result = await V3Sheet.show<V3DidYouPayOutcome>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Close Did you pay sheet',
    builder: (dialogContext) => _DidYouPayBackdrop(
      dialogContext: dialogContext,
      sheet: V3DidYouPaySheet(
        subscription: subscription,
        dueOnOverride: dueOn,
        additionalMissedCount: additionalMissedCount,
        toastHost: resolvedHost,
        onCompleted: (outcome) => Navigator.of(dialogContext).pop(outcome),
      ),
    ),
  );
  return result ?? V3DidYouPayOutcome.dismissed;
}

class _DidYouPayBackdrop extends StatelessWidget {
  final BuildContext dialogContext;
  final Widget sheet;

  const _DidYouPayBackdrop({
    required this.dialogContext,
    required this.sheet,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          key: V3DidYouPaySheet.scrimKey,
          behavior: HitTestBehavior.opaque,
          onTap: () {
            final state = dialogContext.findDidYouPayState();
            if (state != null) {
              state.requestDismiss();
            } else {
              Navigator.of(dialogContext).pop(V3DidYouPayOutcome.dismissed);
            }
          },
          child: const SizedBox.expand(),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: sheet,
        ),
      ],
    );
  }
}

extension _FindDidYouPayState on BuildContext {
  _V3DidYouPaySheetState? findDidYouPayState() {
    _V3DidYouPaySheetState? found;
    void visit(Element el) {
      if (found != null) return;
      if (el is StatefulElement && el.state is _V3DidYouPaySheetState) {
        found = el.state as _V3DidYouPaySheetState;
        return;
      }
      el.visitChildren(visit);
    }

    visitChildElements(visit);
    return found;
  }
}

/// Cove v3 `"Did you pay ₹25,201?"` bottom sheet (`V3.4i` item 1; Figma `486:21167`).
class V3DidYouPaySheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_did_you_pay_sheet');
  static const ValueKey<String> scrimKey =
      ValueKey<String>('v3_did_you_pay_scrim');
  static const ValueKey<String> titleKey =
      ValueKey<String>('v3_did_you_pay_title');
  static const ValueKey<String> subtitleKey =
      ValueKey<String>('v3_did_you_pay_subtitle');
  static const ValueKey<String> last6HeaderKey =
      ValueKey<String>('v3_did_you_pay_last6_header');
  static const ValueKey<String> monthsRowKey =
      ValueKey<String>('v3_did_you_pay_months_row');
  static const ValueKey<String> progressLineKey =
      ValueKey<String>('v3_did_you_pay_progress_line');
  static const ValueKey<String> yesButtonKey =
      ValueKey<String>('v3_did_you_pay_yes_button');
  static const ValueKey<String> notYetButtonKey =
      ValueKey<String>('v3_did_you_pay_not_yet_button');
  static const ValueKey<String> notYetHelperKey =
      ValueKey<String>('v3_did_you_pay_not_yet_helper');
  static const ValueKey<String> differentAmountLinkKey =
      ValueKey<String>('v3_did_you_pay_different_amount_link');
  static const ValueKey<String> differentAmountInputKey =
      ValueKey<String>('v3_did_you_pay_different_amount_input');

  static ValueKey<String> monthSlotKey(String monthKey) =>
      ValueKey<String>('v3_did_you_pay_month_$monthKey');

  final LocalSubscription subscription;
  final String? dueOnOverride;
  final int additionalMissedCount;
  final bool initialDifferentAmountExpanded;
  final String? initialCustomAmountText;
  final V3ToastHostState? toastHost;
  final ValueChanged<V3DidYouPayOutcome>? onCompleted;

  const V3DidYouPaySheet({
    super.key,
    required this.subscription,
    this.dueOnOverride,
    this.additionalMissedCount = 0,
    this.initialDifferentAmountExpanded = false,
    this.initialCustomAmountText,
    this.toastHost,
    this.onCompleted,
  });

  @override
  ConsumerState<V3DidYouPaySheet> createState() => _V3DidYouPaySheetState();
}

class _V3DidYouPaySheetState extends ConsumerState<V3DidYouPaySheet> {
  late bool _differentAmountExpanded;
  late String _initialScheduledText;
  late final TextEditingController _amountController;
  late final FocusNode _amountFocusNode;
  bool _busy = false;
  bool _discardPromptOpen = false;

  @override
  void initState() {
    super.initState();
    _differentAmountExpanded = widget.initialDifferentAmountExpanded;
    _initialScheduledText =
        formatBillAmountForField(widget.subscription.amount);
    _amountController = TextEditingController(
      text: widget.initialCustomAmountText ?? _initialScheduledText,
    );
    _amountFocusNode = FocusNode()..addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _amountController.dispose();
    _amountFocusNode
      ..removeListener(_onFocusChange)
      ..dispose();
    super.dispose();
  }

  double? get _parsedCustomAmount {
    final cleaned =
        _amountController.text.replaceAll(',', '').replaceAll('₹', '').trim();
    if (cleaned.isEmpty) return null;
    final parsed = double.tryParse(cleaned);
    if (parsed == null || !parsed.isFinite || parsed <= 0) return null;
    return parsed;
  }

  bool get _hasDirtyDifferentAmount =>
      _differentAmountExpanded &&
      _amountController.text.trim() != _initialScheduledText;

  Future<void> requestDismiss() async {
    if (_busy || _discardPromptOpen) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (_hasDirtyDifferentAmount) {
      _discardPromptOpen = true;
      final discard = await V3DiscardConfirmSheet.show(context);
      _discardPromptOpen = false;
      if (!discard || !mounted) return;
    }
    _finish(V3DidYouPayOutcome.dismissed);
  }

  void _finish(V3DidYouPayOutcome outcome) {
    if (widget.onCompleted != null) {
      widget.onCompleted!(outcome);
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(outcome);
    }
  }

  void _openDifferentAmountField() {
    if (_busy || _differentAmountExpanded) return;
    setState(() {
      _differentAmountExpanded = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _amountFocusNode.requestFocus();
      }
    });
  }

  void _showToast({
    required String message,
    FutureOr<void> Function()? onUndo,
  }) {
    final host = widget.toastHost ?? V3ToastHost.maybeOf(context);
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
    if (!mounted) return;
    showV3OrLegacyUndoToast(
      context,
      message: message,
      onUndo: onUndo,
    );
  }

  Future<void> _handleYesPaid(V3DidYouPaySheetData data) async {
    if (_busy) return;
    final effectiveAmount = _differentAmountExpanded
        ? _parsedCustomAmount
        : data.scheduledAmount;
    if (effectiveAmount == null || effectiveAmount <= 0) return;

    setState(() => _busy = true);
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      final now = ref.read(homeClockNowProvider);
      final tzOffset = ref.read(homeTimeZoneOffsetProvider);
      final controller = ref.read(commitmentsControllerProvider);

      final mutation = await controller.markCommitmentPaid(
        id: data.subscription.id,
        dueOn: data.dueOn,
        amount: effectiveAmount,
        nowOverride: now,
      );

      try {
        await ref
            .read(notificationServiceProvider)
            .cancelCommitmentRemindersForCycle(
              subscriptionId: data.subscription.id,
              dueOn: data.dueOn,
            );
      } catch (_) {}

      final toastMessage = await computePostMarkCommitmentToastMessage(
        ref: ref,
        now: now,
        timeZoneOffset: tzOffset,
        markedSubscription: data.subscription,
        mutation: mutation,
        paidAmount: effectiveAmount,
        currencySymbol: data.currencySymbol,
      );

      if (!mounted) return;
      final didFinishLoan =
          data.isLoan && (data.paidAfter ?? 0) >= (data.totalInstallments ?? 1);
      final container = ProviderScope.containerOf(context, listen: false);
      final rootContext = Navigator.of(context).context;
      final resolvedHost = widget.toastHost ?? V3ToastHost.maybeOf(context);

      if (!didFinishLoan) {
        _showToast(
          message: toastMessage,
          onUndo: mutation.undo,
        );
      }
      _finish(V3DidYouPayOutcome.markedPaid);

      // The month's last bill: the silent "Every bill is paid" page, once, one
      // celebration at a time (`V3.4k` item 1). Loan EMIs never trigger it.
      // The Saved toast was hidden behind the page, so it is shown again (with
      // its Undo) once the page is dismissed.
      if (!data.isLoan && rootContext.mounted) {
        unawaited(() async {
          final celebrated =
              await V3BillsCelebrationPresenter.presentAfterBillsPaid(
            context: rootContext,
            container: container,
            marks: <BillPaidMark>[
              (
                subscriptionId: data.subscription.id,
                dueOn: mutation.dueOn ?? data.dueOn,
              ),
            ],
          );
          if (!celebrated) return;
          if (resolvedHost != null && resolvedHost.mounted) {
            resolvedHost.show(
              CoveToastEntry(
                message: toastMessage,
                undoLabel: 'Undo',
                onUndo: () {
                  unawaited(mutation.undo());
                },
              ),
            );
          } else if (rootContext.mounted) {
            showV3OrLegacyUndoToast(
              rootContext,
              message: toastMessage,
              onUndo: mutation.undo,
            );
          }
        }());
      }

      if (didFinishLoan) {
        final rolledBefore = container.read(v3LoanPlanRolledClosedEmiProvider);
        if (rootContext.mounted) {
          await V3LoanCelebrationPresenter.presentAfterLoanClose(
            context: rootContext,
            container: container,
            closedLoanIds: <String>[data.subscription.id],
            toastHost: resolvedHost,
          );
        }
        final rolledAfter = container.read(v3LoanPlanRolledClosedEmiProvider);
        final showedPlanToast = rolledAfter > rolledBefore + 1e-6;
        if (!showedPlanToast) {
          if (resolvedHost != null && resolvedHost.mounted) {
            resolvedHost.show(
              CoveToastEntry(
                message: toastMessage,
                undoLabel: 'Undo',
                onUndo: () {
                  unawaited(mutation.undo());
                },
              ),
            );
          } else if (rootContext.mounted) {
            showV3OrLegacyUndoToast(
              rootContext,
              message: toastMessage,
              onUndo: mutation.undo,
            );
          }
        }
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _handleNotYet(V3DidYouPaySheetData data) async {
    if (_busy) return;
    setState(() => _busy = true);
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      final now = ref.read(homeClockNowProvider);
      final homeId = ref.read(activeHomeIdProvider) ?? data.subscription.homeId;
      await ref.read(notificationServiceProvider).scheduleMissedPaymentTonightReminder(
            subscriptionId: data.subscription.id,
            name: data.subscription.name,
            amount: data.scheduledAmount,
            homeId: homeId,
            currencySymbol: data.currencySymbol,
            additionalCount: widget.additionalMissedCount,
            now: now,
          );

      if (!mounted) return;
      _showToast(message: composeMissedPaymentTonightToastMessage());
      _finish(V3DidYouPayOutcome.notYet);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(homeClockNowProvider);
    final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
    final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
    final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);
    final currencySymbol = ref.watch(currencyPreferenceProvider).symbol;
    final boldText = MediaQuery.boldTextOf(context);

    // Prefer live subscription row if present in provider stream, falling back to `widget.subscription`.
    final liveSubs = ref.watch(v3FilteredSubscriptionsProvider);
    final activeSub = liveSubs
            .where((s) => s.id == widget.subscription.id)
            .firstOrNull ??
        widget.subscription;

    final data = computeDidYouPaySheetData(
      subscription: activeSub,
      payments: payments,
      now: now,
      dueOnOverride: widget.dueOnOverride,
      timeZoneOffset: tzOffset,
      homeCreatorId: homeCreatorId,
      currencySymbol: currencySymbol,
    );

    final canConfirmYes = !_busy &&
        (!_differentAmountExpanded || _parsedCustomAmount != null);

    final sheet = V3Sheet(
      key: V3DidYouPaySheet.sheetKey,
      onDismiss: requestDismiss,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            key: V3DidYouPaySheet.titleKey,
            header: true,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'Did you pay ',
                    style: V3Text.sheetTitle
                        .copyWith(color: V3Colors.ink)
                        .withBoldText(boldText),
                  ),
                  TextSpan(
                    text: data.formattedAmount,
                    style: V3Text.monoCard
                        .copyWith(color: V3Colors.ink)
                        .withBoldText(boldText),
                  ),
                  TextSpan(
                    text: '?',
                    style: V3Text.sheetTitle
                        .copyWith(color: V3Colors.ink)
                        .withBoldText(boldText),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: V3Space.xxs),
          V3InlineMonoText(
            key: V3DidYouPaySheet.subtitleKey,
            text: data.subtitle,
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.secondary.copyWith(
              fontFamily: V3Text.monoFamily,
              fontWeight: FontWeight.w400,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: V3Colors.graphite,
            ),
          ),
          if (data.isLoan &&
              data.stripHeaderCaps != null &&
              data.monthSlots.isNotEmpty) ...[
            const SizedBox(height: V3Space.xl + V3Space.xs),
            V3InlineMonoText(
              key: V3DidYouPaySheet.last6HeaderKey,
              text: data.stripHeaderCaps!,
              proseStyle: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
              monoStyle: V3Text.monoCaps.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.graphite,
              ),
            ),
            const SizedBox(height: V3Space.sheetTopPadding),
            _V3DidYouPayMonthsStrip(
              key: V3DidYouPaySheet.monthsRowKey,
              slots: data.monthSlots,
            ),
            if (data.progressLine != null) ...[
              const SizedBox(height: V3Space.sheetTopPadding),
              V3InlineMonoText(
                key: V3DidYouPaySheet.progressLineKey,
                text: data.progressLine!,
                proseStyle:
                    V3Text.small.copyWith(color: V3Colors.goodTextOnBg),
                monoStyle: V3Text.monoSmall.copyWith(
                  fontWeight: FontWeight.w400,
                  color: V3Colors.goodTextOnBg,
                ),
              ),
            ],
            const SizedBox(height: V3Space.pageMargin),
          ] else
            const SizedBox(height: V3Space.lg),
          if (_differentAmountExpanded) ...[
            V3IncomeAmountField(
              fieldKey: V3DidYouPaySheet.differentAmountInputKey,
              capsLabel: 'WHAT YOU PAID',
              semanticLabel: 'Amount actually paid in rupees',
              controller: _amountController,
              focusNode: _amountFocusNode,
              largeFigure: false,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: V3Space.pageMargin),
          ],
          V3Button.primary(
            key: V3DidYouPaySheet.yesButtonKey,
            label: 'Yes, I paid it',
            expand: true,
            onPressed: canConfirmYes ? () => _handleYesPaid(data) : null,
          ),
          const SizedBox(height: V3Space.sheetTopPadding),
          V3Button.secondary(
            key: V3DidYouPaySheet.notYetButtonKey,
            label: 'Not yet',
            expand: true,
            onPressed: _busy ? null : () => _handleNotYet(data),
          ),
          const SizedBox(height: V3Space.sm),
          Text(
            'Not yet keeps it on top and reminds you tonight.',
            key: V3DidYouPaySheet.notYetHelperKey,
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
          if (!_differentAmountExpanded) ...[
            const SizedBox(height: V3Space.xxs),
            Center(
              child: _V3DifferentAmountLink(
                key: V3DidYouPaySheet.differentAmountLinkKey,
                onTap: _openDifferentAmountField,
              ),
            ),
          ],
        ],
      ),
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        requestDismiss();
      },
      child: sheet,
    );
  }
}

class _V3DidYouPayMonthsStrip extends StatelessWidget {
  final List<V3DidYouPayMonthSlot> slots;

  const _V3DidYouPayMonthsStrip({
    super.key,
    required this.slots,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final useWrap = textScale > 1.35 || viewportWidth < 340.0;

    final children = <Widget>[
      for (final slot in slots)
        _V3DidYouPayMonthCell(
          key: V3DidYouPaySheet.monthSlotKey(slot.monthKey),
          slot: slot,
        ),
    ];

    if (useWrap) {
      return Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: V3Space.sm,
        runSpacing: V3Space.sm,
        children: children,
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }
}

class _V3DidYouPayMonthCell extends StatelessWidget {
  final V3DidYouPayMonthSlot slot;

  const _V3DidYouPayMonthCell({
    super.key,
    required this.slot,
  });

  @override
  Widget build(BuildContext context) {
    final boldText = MediaQuery.boldTextOf(context);

    final Color labelColor = switch (slot.state) {
      V3DidYouPayMonthState.target => V3Colors.burnt,
      V3DidYouPayMonthState.unscheduled => V3Colors.midText,
      V3DidYouPayMonthState.paid || V3DidYouPayMonthState.missed =>
        V3Colors.graphite,
    };

    final String stateWord = switch (slot.state) {
      V3DidYouPayMonthState.paid => 'paid',
      V3DidYouPayMonthState.target => 'this EMI, unpaid',
      V3DidYouPayMonthState.missed => 'missed',
      V3DidYouPayMonthState.unscheduled => 'not scheduled',
    };

    final Widget circle = switch (slot.state) {
      V3DidYouPayMonthState.paid => Container(
          width: V3Size.avatarMedium,
          height: V3Size.avatarMedium,
          decoration: const ShapeDecoration(
            color: V3Colors.good,
            shape: CircleBorder(),
          ),
          alignment: Alignment.center,
          child: V3Icons.of(
            V3IconKey.tick,
            size: V3Size.chevron,
            color: V3Colors.paper,
            excludeFromSemantics: true,
          ),
        ),
      V3DidYouPayMonthState.target || V3DidYouPayMonthState.missed =>
        const SizedBox(
          width: V3Size.avatarMedium,
          height: V3Size.avatarMedium,
          child: CustomPaint(
            painter: _DashedBurntCircle32Painter(),
          ),
        ),
      V3DidYouPayMonthState.unscheduled => Container(
          width: V3Size.avatarMedium,
          height: V3Size.avatarMedium,
          decoration: const ShapeDecoration(
            shape: CircleBorder(
              side: BorderSide(color: V3Colors.midMark, width: V3Size.hairline),
            ),
          ),
        ),
    };

    return Semantics(
      container: true,
      label: '${slot.monthCaps}: $stateWord',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          circle,
          const SizedBox(height: V3Space.navPadding),
          Text(
            slot.monthCaps,
            style: V3Text.monoCaps
                .copyWith(
                  fontWeight: FontWeight.w400,
                  letterSpacing: 0.0,
                  color: labelColor,
                )
                .withBoldText(boldText),
          ),
        ],
      ),
    );
  }
}

class _V3DifferentAmountLink extends StatelessWidget {
  final VoidCallback onTap;

  const _V3DifferentAmountLink({
    super.key,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final boldText = MediaQuery.boldTextOf(context);
    final shape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      container: true,
      button: true,
      enabled: true,
      onTap: onTap,
      label: 'Paid a different amount',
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
              padding: const EdgeInsets.symmetric(horizontal: V3Space.sm),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      'Paid a different amount',
                      textAlign: TextAlign.center,
                      style: V3Text.small
                          .copyWith(
                            fontWeight: FontWeight.w600,
                            color: V3Colors.midText,
                          )
                          .withBoldText(boldText),
                    ),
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
    );
  }
}

class _DashedBurntCircle32Painter extends CustomPainter {
  const _DashedBurntCircle32Painter();

  @override
  void paint(Canvas canvas, Size size) {
    final shortest = math.min(size.width, size.height);
    if (shortest <= 0) return;

    const strokeW = V3Size.iconStroke;
    final radius = (shortest - strokeW) / 2.0;
    if (radius <= 0) return;

    final rect = Rect.fromCircle(
      center: Offset(size.width / 2.0, size.height / 2.0),
      radius: radius,
    );

    final paint = Paint()
      ..color = V3Colors.burnt
      ..strokeWidth = strokeW
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const dashCount = 16;
    const stepAngle = (2.0 * math.pi) / dashCount;
    const dashSweep = stepAngle * 0.48;

    for (var i = 0; i < dashCount; i++) {
      final startAngle = -math.pi / 2.0 + i * stepAngle;
      canvas.drawArc(rect, startAngle, dashSweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBurntCircle32Painter oldDelegate) =>
      false;
}
