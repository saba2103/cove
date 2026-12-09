import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/cove_currency_formatter.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../add/v3_inline_mono_text.dart';
import '../charts/v3_tick_bar.dart';
import '../home/home_headline.dart';
import '../money/money_maths.dart';
import '../money/money_providers.dart';
import '../money/money_sources.dart';
import '../reports/report_data.dart';
import '../../core/shape/cove_shape.dart';
import '../savings/saving_maths.dart' show V3ComingUpSipItem;
import '../savings/saving_models.dart' show ResolvedSavingSip;
import '../savings/saving_providers.dart'
    show v3ComingUpSummaryProvider, v3SavingSipsProvider;
import '../savings/v3_did_you_put_it_in_sheet.dart' show skipSavingInstalment;
import '../spends/v3_budget_setup_sheet.dart';
import '../spends/spend_maths.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'income_data.dart';
import 'income_sheet_helpers.dart' show formatIncomeOrdinal;

/// Destination target option in [V3GiveItAJobSheet] (`Figma 486:12770`).
@immutable
class GiveItAJobTarget {
  /// Stable key (`goal.id` for a savings goal, or [loansFasterKey] for loans).
  final String key;

  /// Human-readable chip & toast label (`"Emergency fund"`, `"Pay loans faster"`).
  final String label;

  /// Non-null when this target is a household savings goal from
  /// [v3SavingsGoalsProvider]; `null` for `"Pay loans faster"`.
  final MoneyGoalSummary? goal;

  static const String loansFasterKey = '__pay_loans_faster__';

  GiveItAJobTarget.goal(MoneyGoalSummary summary)
      : key = summary.id,
        label = summary.name,
        goal = summary;

  const GiveItAJobTarget.loansFaster()
      : key = loansFasterKey,
        label = 'Pay loans faster',
        goal = null;

  bool get isLoansFaster => key == loansFasterKey;
}

/// Numbered breakdown row (`01..04`) on [V3GiveItAJobSheet] (`Figma 486:12744`).
@immutable
class GiveItAJobBreakdownRow {
  final String stepNumber;
  final String title;
  final String subtitle;
  final double amount;

  const GiveItAJobBreakdownRow({
    required this.stepNumber,
    required this.title,
    required this.subtitle,
    required this.amount,
  });
}

/// Computes up to three monthly allocation preset chips (`₹25K`, `₹50K`, `₹1L`
/// when `noJobYet >= ₹1L`) from [noJobYet], strictly capped so no chip ever
/// exceeds [noJobYet] (`V3.3h` Part 1).
List<double> computeGiveItAJobAmountPresets(double noJobYet) {
  final freePaise = moneyAmountInPaise(noJobYet);
  if (freePaise <= 0) return const <double>[];
  final free = paiseToRupees(freePaise);

  const canonical = <double>[25000.0, 50000.0, 100000.0];
  if (freePaise >= moneyAmountInPaise(100000.0)) {
    return canonical;
  }

  const ladder = <double>[
    1000.0,
    2500.0,
    5000.0,
    10000.0,
    25000.0,
    50000.0,
    100000.0,
  ];
  final below = <double>[
    for (final step in ladder)
      if (moneyAmountInPaise(step) < freePaise) step,
  ];

  final selectedSteps = below.length <= 2
      ? below
      : below.sublist(below.length - 2);
  final result = <double>[
    ...selectedSteps,
    free,
  ];
  return List<double>.unmodifiable(result);
}

/// Selects the default monthly chip amount from [presets] (`₹50K` when present,
/// else the middle/last preset `<= noJobYet`).
double defaultGiveItAJobAmount(List<double> presets) {
  if (presets.isEmpty) return 0.0;
  for (final p in presets) {
    if (areSameMoneyAmounts(p, 50000.0)) return p;
  }
  return presets[presets.length ~/ 2];
}

/// Formats a preset chip label (`₹25K`, `₹50K`, `₹1L`, or exact Indian-grouped
/// rupees when below `₹1,000`).
String formatGiveItAJobChipAmount(double amount) {
  final paise = moneyAmountInPaise(amount);
  if (paise >= 1000 * 100) {
    return formatCoveCurrency(amount, '₹', compact: true);
  }
  return formatCoveCurrency(amount, '₹', compact: false);
}

/// Computes the real-data completion line below the amount chips
/// (`Figma 486:12786`, `wave1.js:413`):
/// - For a goal: `"Emergency fund is done in about 2 months."`
/// - For loans: `"Loan-free in about N months."` (or extra EMI fallback).
String computeGiveItAJobProjectionLine({
  required GiveItAJobTarget target,
  required double selectedAmount,
  required MoneyLoansSnapshot loansSnapshot,
}) {
  final goal = target.goal;
  if (goal != null) {
    final remaining = math.max(0.0, goal.targetAmount - goal.savedAmount);
    if (moneyAmountInPaise(remaining) <= 0) {
      return '${goal.name} is at its goal.';
    }
    final monthlyRate = goal.monthlySip + math.max(0.0, selectedAmount);
    if (moneyAmountInPaise(monthlyRate) <= 0) {
      return '${goal.name} has ${formatCoveCurrency(remaining, '₹', compact: true)} to go.';
    }
    final months = math.max(1, (remaining / monthlyRate).ceil());
    final unit = months == 1 ? 'month' : 'months';
    return '${goal.name} is done in about $months $unit.';
  }

  final monthlyExtra = math.max(0.0, selectedAmount);
  final totalPace = loansSnapshot.emisPerMonth + monthlyExtra;
  if (moneyAmountInPaise(loansSnapshot.remainingBalance) > 0 &&
      moneyAmountInPaise(totalPace) > 0) {
    final months =
        math.max(1, (loansSnapshot.remainingBalance / totalPace).ceil());
    final unit = months == 1 ? 'month' : 'months';
    return 'Loans finish in about $months $unit at this pace.';
  }
  return '${formatCoveCurrency(monthlyExtra, '₹', compact: true)} extra goes to loans every month.';
}

/// `"SIPs on the 25th"` when every active SIP scheduled in [month] falls on one
/// day (`486:12744`), else `"SIPs this month"` (`V3.6i`).
String formatGiveItAJobSavingsSubline({
  required String month,
  required Iterable<ResolvedSavingSip> sips,
}) {
  final days = <int>{
    for (final sip in sips)
      if (sip.isActive && sip.isScheduledInMonth(month)) sip.dueDay,
  };
  if (days.length == 1) {
    return 'SIPs on the ${formatIncomeOrdinal(days.single)}';
  }
  return 'SIPs this month';
}

/// Builds the numbered pay-breakdown rows (`Figma 486:12744..12765`):
/// - `Savings` shows only when the home has savings records
///   (`savingsSnapshot.hasData == true`, `V3.6i`), and the visible rows are
///   numbered sequentially (`01..03` without savings, `01..04` with them).
List<GiveItAJobBreakdownRow> buildGiveItAJobBreakdownRows({
  required String month,
  required PayPlan payPlan,
  required MoneySavingsSnapshot savingsSnapshot,
  required MoneyLoansSnapshot loansSnapshot,
  required MoneyBillsSnapshot billsSnapshot,
  String? savingsSublineOverride,
}) {
  final rows = <({String title, String subtitle, double amount})>[];

  if (savingsSnapshot.hasData) {
    rows.add((
      title: 'Savings',
      subtitle: savingsSublineOverride ?? 'SIPs this month',
      amount: savingsSnapshot.savedThisMonth,
    ));
  }

  final emiCount = loansSnapshot.activeLoanCount;
  final loansSubtitle = emiCount == 0
      ? 'No EMIs'
      : '$emiCount ${emiCount == 1 ? 'EMI' : 'EMIs'}';
  rows.add((
    title: 'Loans',
    subtitle: loansSubtitle,
    amount: payPlan.loans,
  ));

  final billCount = billsSnapshot.billCount;
  final billsSubtitle = billCount == 0
      ? 'No bills'
      : '$billCount ${billCount == 1 ? 'bill' : 'bills'}';
  rows.add((
    title: 'Bills',
    subtitle: billsSubtitle,
    amount: payPlan.bills,
  ));

  final parsedMonth = parseIncomeMonthKey(month);
  final daysInMonth = math.max(
    1,
    DateTime(parsedMonth.year, parsedMonth.month + 1, 0).day,
  );
  final spendSubtitle = moneyAmountInPaise(payPlan.spendBudget) <= 0
      ? 'No budget set'
      : '${formatCoveCurrency(payPlan.spendBudget / daysInMonth, '₹', compact: true)} a day';
  rows.add((
    title: 'Spend budget',
    subtitle: spendSubtitle,
    amount: payPlan.spendBudget,
  ));

  return List<GiveItAJobBreakdownRow>.unmodifiable([
    for (var i = 0; i < rows.length; i++)
      GiveItAJobBreakdownRow(
        stepNumber: (i + 1).toString().padLeft(2, '0'),
        title: rows[i].title,
        subtitle: rows[i].subtitle,
        amount: rows[i].amount,
      ),
  ]);
}

/// Resolves the `"PAYDAY · 1 NOV"` date stamp (`Figma 486:12741`) for [month]
/// from active monthly salaries in the household, falling back to [now].
String formatGiveItAJobPaydayStamp({
  required String month,
  required DateTime now,
  required Iterable<LocalIncome> incomes,
}) {
  final parsed = parseIncomeMonthKey(month);
  final year = parsed.year;
  final monthNum = parsed.month;
  final maxDay = DateTime(year, monthNum + 1, 0).day;

  // V3.10c: the stamp is the credit date of the salary that counts for
  // [month], which is in the month before for a `next_month` salary.
  DateTime? earliest;
  for (final income in incomes) {
    if (income.kind != IncomeKind.monthly.wireValue) continue;
    final creditMonth = incomeCreditMonthFor(income: income, month: month);
    final startsOn = income.startsOn;
    if (startsOn != null &&
        startsOn.length >= 7 &&
        startsOn.substring(0, 7).compareTo(creditMonth) > 0) {
      continue;
    }
    final stoppedOn = income.stoppedOn;
    if (stoppedOn != null &&
        stoppedOn.length >= 7 &&
        stoppedOn.substring(0, 7).compareTo(creditMonth) < 0) {
      continue;
    }
    final credit = parseIncomeMonthKey(creditMonth);
    final day = resolveMonthlyPaydayDay(
      year: credit.year,
      month: credit.month,
      dayOfMonth: (income.dayOfMonth ?? 1).clamp(1, 31),
    );
    final date = DateTime(credit.year, credit.month, day);
    if (earliest == null || date.isBefore(earliest)) earliest = date;
  }

  final stampDate = earliest ??
      DateTime(
        year,
        monthNum,
        now.year == year && now.month == monthNum ? now.day.clamp(1, maxDay) : 1,
      );
  final shortMonth = shortSpendMonthName(stampDate.month).toUpperCase();
  return 'PAYDAY · ${stampDate.day} $shortMonth';
}

/// Payday `"Give it a job"` bottom sheet (`V3.3h` Part 1; Figma `486:12632`
/// `Cove · Income · Payday, give it a job (Sun 1 Nov)` & `wave1.js:407-429`).
///
/// Gated behind [v3HasSavingsGoalsProvider]: entry points
/// (`V3GiveItAJobSheet.show`, `V3IncomePage`, Home's payday card, and payday
/// notifications) open it only when at least one savings goal exists.
class V3GiveItAJobSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_give_it_a_job_sheet');
  static const ValueKey<String> stampKey =
      ValueKey<String>('v3_give_it_a_job_stamp');
  static const ValueKey<String> subtitleKey =
      ValueKey<String>('v3_give_it_a_job_subtitle');
  static const ValueKey<String> heroAmountKey =
      ValueKey<String>('v3_give_it_a_job_hero_amount');
  static const ValueKey<String> shareOfPayKey =
      ValueKey<String>('v3_give_it_a_job_share_of_pay');
  static const ValueKey<String> tickBarKey =
      ValueKey<String>('v3_give_it_a_job_tick_bar');
  static const ValueKey<String> splitCaptionKey =
      ValueKey<String>('v3_give_it_a_job_split_caption');
  static const ValueKey<String> projectionLineKey =
      ValueKey<String>('v3_give_it_a_job_projection_line');
  static const ValueKey<String> primaryButtonKey =
      ValueKey<String>('v3_give_it_a_job_primary_button');
  static const ValueKey<String> notNowButtonKey =
      ValueKey<String>('v3_give_it_a_job_not_now_button');

  /// The Over by card and its two buttons (`V3.16f`, 692:32570).
  static const ValueKey<String> overCardKey =
      ValueKey<String>('v3_plan_it_over_card');
  static const ValueKey<String> skipASipButtonKey =
      ValueKey<String>('v3_plan_it_skip_a_sip');
  static const ValueKey<String> trimBudgetButtonKey =
      ValueKey<String>('v3_plan_it_trim_budget');

  static ValueKey<String> breakdownRowKey(String title) =>
      ValueKey<String>('v3_give_it_a_job_row_$title');

  static ValueKey<String> targetChipKey(String key) =>
      ValueKey<String>('v3_give_it_a_job_target_$key');

  static ValueKey<String> amountChipKey(int rupees) =>
      ValueKey<String>('v3_give_it_a_job_amount_$rupees');

  /// Optional `'YYYY-MM'` month override (defaults to the current Home clock
  /// month).
  final String? monthOverride;

  /// Optional scroll controller forwarded to [V3Sheet].
  final ScrollController? scrollController;

  /// Dismiss callback when closed via grabber, scrim, `"Not now"`, or save.
  final VoidCallback? onDismiss;

  /// Optional host [V3ToastHostState] above the modal route so the `3.2 s` Undo
  /// toast survives sheet dismissal.
  final V3ToastHostState? toastHost;

  /// Optional override for the savings subline (defaults to
  /// [formatGiveItAJobSavingsSubline]).
  final String? savingsSublineOverride;

  const V3GiveItAJobSheet({
    super.key,
    this.monthOverride,
    this.scrollController,
    this.onDismiss,
    this.toastHost,
    this.savingsSublineOverride,
  });

  /// Opens [V3GiveItAJobSheet] inside [V3Sheet.show] **only** when
  /// [v3HasSavingsGoalsProvider] is `true` and the target month has unplanned
  /// regular pay (`noJobYet > 0`). Returns `true` if presented, `false` when
  /// gated off (no savings goal yet, or no unplanned pay).
  static Future<bool> show({
    required BuildContext context,
    String? monthOverride,
    ScrollController? scrollController,
    V3ToastHostState? toastHost,
  }) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final now = container.homeNow();
    final month = monthOverride ?? formatIncomeMonthKey(now);
    final payPlan = container.read(v3PayPlanForMonthProvider(month));
    // V3.16f: a plan over the pay always opens, to show Over by.
    if (!payPlan.isOverPay) {
      if (!container.read(v3HasSavingsGoalsProvider)) return false;
      if (!payPlan.hasUnplannedPay) return false;
    }

    final resolvedToastHost = toastHost ?? V3ToastHost.maybeOf(context);
    await V3Sheet.show<void>(
      context: context,
      // PROPOSED (V3.16j): screen-reader words, no frame.
      barrierLabel: 'Close Plan it',
      builder: (dialogContext) => V3GiveItAJobSheet(
        monthOverride: month,
        scrollController: scrollController,
        toastHost: resolvedToastHost,
        onDismiss: () => Navigator.of(dialogContext).pop(),
      ),
    );
    return true;
  }

  @override
  ConsumerState<V3GiveItAJobSheet> createState() => _V3GiveItAJobSheetState();
}

class _V3GiveItAJobSheetState extends ConsumerState<V3GiveItAJobSheet> {
  static const int _kTickBarCount = 88;

  String? _selectedTargetKey;
  double? _selectedAmount;
  bool _saving = false;

  final GlobalKey<V3DiscardGuardState> _guard =
      GlobalKey<V3DiscardGuardState>();

  void _close() {
    if (!mounted) return;
    if (widget.onDismiss != null) {
      widget.onDismiss!();
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  /// `"Not now"`, the grabber and the dim: `"Discard this?"` once a choice
  /// was tapped (change 49).
  Future<void> _requestClose() async {
    final guard = _guard.currentState;
    if (guard == null) return _close();
    await guard.requestClose<void>();
  }

  List<GiveItAJobTarget> _buildTargets(
    List<MoneyGoalSummary> goals,
    MoneyLoansSnapshot loansSnapshot,
  ) {
    if (goals.isEmpty) return const <GiveItAJobTarget>[];
    return <GiveItAJobTarget>[
      for (final g in goals) GiveItAJobTarget.goal(g),
      if (loansSnapshot.activeLoanCount > 0)
        const GiveItAJobTarget.loansFaster(),
    ];
  }

  GiveItAJobTarget? _resolveSelectedTarget(List<GiveItAJobTarget> targets) {
    if (targets.isEmpty) return null;
    if (_selectedTargetKey != null) {
      for (final t in targets) {
        if (t.key == _selectedTargetKey) return t;
      }
    }
    return targets.first;
  }

  double _resolveSelectedAmount(List<double> presets, double noJobYet) {
    if (presets.isEmpty) return 0.0;
    final freePaise = moneyAmountInPaise(noJobYet);
    final chosen = _selectedAmount;
    if (chosen != null) {
      final chosenPaise = moneyAmountInPaise(chosen);
      if (chosenPaise > 0 && chosenPaise <= freePaise) {
        for (final p in presets) {
          if (areSameMoneyAmounts(p, chosen)) return p;
        }
      }
    }
    return defaultGiveItAJobAmount(presets);
  }

  Future<void> _handleSaveAllocation({
    required String month,
    required GiveItAJobTarget target,
    required double amount,
  }) async {
    if (_saving || moneyAmountInPaise(amount) <= 0) return;
    final activeHomeId = ref.read(activeHomeIdProvider);
    if (activeHomeId == null || activeHomeId.isEmpty) return;

    setState(() => _saving = true);
    try {
      final controller = ref.read(payAllocationsControllerProvider);
      final result = await controller.addAllocation(
        month: month,
        label: target.label,
        amountPerMonth: amount,
        goalRef: target.goal?.id,
      );
      if (!mounted) return;

      final compactAmt = formatCoveCurrency(amount, '₹', compact: true);
      final message =
          '$compactAmt a month goes to ${target.label} from the 1st';
      final host = widget.toastHost ?? V3ToastHost.maybeOf(context);

      _close();

      if (host != null) {
        host.show(
          CoveToastEntry(
            message: message,
            undoLabel: 'Undo',
            onUndo: () {
              unawaited(result.undo());
            },
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  /// This plan month's SIPs not put in or skipped yet (`V3.16f`).
  List<V3ComingUpSipItem> _sipsToSkip(String month) {
    final summary = ref.watch(v3ComingUpSummaryProvider);
    final List<V3ComingUpSipItem> items;
    if (month == summary.thisMonthKey) {
      items = [...summary.missedThisMonthItems, ...summary.thisMonthItems];
    } else if (month == summary.nextMonthKey) {
      items = summary.nextMonthItems;
    } else {
      items = const <V3ComingUpSipItem>[];
    }
    return [
      for (final i in items)
        if (!i.isPutIn && !i.isSkipped) i,
    ];
  }

  /// Skip a SIP: skips the picked SIP for this month only, with the savings
  /// skip and its toast (`V3.16f`, as Skip this month on Savings).
  Future<void> _skipASip(V3ComingUpSipItem item) async {
    await skipSavingInstalment(
      ref: ref,
      context: context,
      item: item,
      toastHost: widget.toastHost ?? V3ToastHost.maybeOf(context),
    );
  }

  /// Trim the budget: Budget setup with the month's budget less the overshoot
  /// filled in; it saves with its own toast and Undo (`V3.16f`).
  Future<void> _trimBudget(String month, double budget, double over) async {
    final trimmed = math.max(0.0, budget - over);
    await V3BudgetSetupSheet.show(
      context: context,
      monthOverride: month,
      initialTotalOverride: trimmed > 0 ? trimmed : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(homeClockNowProvider);
    final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
    final zonedNow = (tzOffset != null && now.isUtc) ? now.add(tzOffset) : now;
    final month = widget.monthOverride ?? formatIncomeMonthKey(zonedNow);

    final incomes = ref.watch(v3FilteredIncomesProvider);
    final incomeFigures = ref.watch(v3IncomeFiguresForMonthProvider(month));
    final payPlan = ref.watch(v3PayPlanForMonthProvider(month));
    final savingsSnapshot = ref.watch(v3MoneySavingsForMonthProvider(month));
    final loansSnapshot = ref.watch(v3MoneyLoansForMonthProvider(month));
    final billsSnapshot = ref.watch(v3MoneyBillsForMonthProvider(month));
    final goals = ref.watch(v3SavingsGoalsProvider);

    final stamp = formatGiveItAJobPaydayStamp(
      month: month,
      now: zonedNow,
      incomes: incomes,
    );
    final cameInAmount = moneyAmountInPaise(payPlan.regularPay) > 0
        ? payPlan.regularPay
        : incomeFigures.incomeThisMonth;
    final subtitleText =
        '${formatCoveCurrency(cameInAmount, '₹', compact: true)} came in. Savings go first, then the rest.';

    final breakdownRows = buildGiveItAJobBreakdownRows(
      month: month,
      payPlan: payPlan,
      savingsSnapshot: savingsSnapshot,
      loansSnapshot: loansSnapshot,
      billsSnapshot: billsSnapshot,
      savingsSublineOverride: widget.savingsSublineOverride ??
          formatGiveItAJobSavingsSubline(
            month: month,
            sips: ref.watch(v3SavingSipsProvider),
          ),
    );

    final targets = _buildTargets(goals, loansSnapshot);
    final selectedTarget = _resolveSelectedTarget(targets);
    final presets = computeGiveItAJobAmountPresets(payPlan.noJobYet);
    final selectedAmount = _resolveSelectedAmount(presets, payPlan.noJobYet);

    final noJobYetPaise = moneyAmountInPaise(payPlan.noJobYet);
    final selectedPaise = moneyAmountInPaise(selectedAmount);
    final remainingBufferPaise = math.max(0, noJobYetPaise - selectedPaise);
    final remainingBuffer = paiseToRupees(remainingBufferPaise);
    final filledShare = (targets.isNotEmpty && noJobYetPaise > 0)
        ? (selectedPaise / noJobYetPaise).clamp(0.0, 1.0)
        : 0.0;

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final boldText = MediaQuery.boldTextOf(context);

    final topBar = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const V3PrimaryIcon(
          icon: V3PrimaryIconKey.income,
          size: V3Size.primaryIcon,
          excludeFromSemantics: true,
        ),
        const Spacer(),
        V3InlineMonoText(
          key: V3GiveItAJobSheet.stampKey,
          text: stamp,
          proseStyle: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoCaps.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
      ],
    );

    return V3DiscardGuard(
      key: _guard,
      isChanged: () => _selectedTargetKey != null || _selectedAmount != null,
      onClose: _close,
      child: V3Sheet(
        key: V3GiveItAJobSheet.sheetKey,
        scrollController: widget.scrollController,
        onDismiss: _requestClose,
        topBar: topBar,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Plan it',
                style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
              ),
            ),
            const SizedBox(height: V3Space.navPadding),
            V3InlineMonoText(
              key: V3GiveItAJobSheet.subtitleKey,
              text: subtitleText,
              proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
              monoStyle: V3Text.monoAmount.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.graphite,
              ),
            ),
            const SizedBox(height: V3Space.lg),
            for (var i = 0; i < breakdownRows.length; i++) ...[
              _GiveItAJobBreakdownRowWidget(
                key: V3GiveItAJobSheet.breakdownRowKey(breakdownRows[i].title),
                row: breakdownRows[i],
              ),
              if (i < breakdownRows.length - 1)
                const ColoredBox(
                  color: V3Colors.line,
                  child: SizedBox(
                    height: V3Size.hairline,
                    width: double.infinity,
                  ),
                ),
            ],
            if (payPlan.isOverPay) ...[
              const SizedBox(height: V3Space.pageMargin),
              _PlanOverCard(
                key: V3GiveItAJobSheet.overCardKey,
                over: payPlan.overshoot,
                monthName: fullSpendMonthName(parseIncomeMonthKey(month).month),
                sips: _sipsToSkip(month),
                onSkip: (item) => unawaited(_skipASip(item)),
                onTrim: () => unawaited(
                  _trimBudget(month, payPlan.spendBudget, payPlan.overshoot),
                ),
              ),
            ],
            const SizedBox(height: V3Space.pageMargin),
            CoveReflowRow(
              allowStack: textScale > 1.35,
              stackGap: V3Space.xxs,
              trailingGap: V3Space.sm,
              body: Text(
                'UNPLANNED',
                style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
              ),
              trailing: V3InlineMonoText(
                key: V3GiveItAJobSheet.shareOfPayKey,
                text: '${payPlan.noJobYetSharePercent}% OF PAY',
                proseStyle: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
                monoStyle: V3Text.monoCaps.copyWith(
                  fontWeight: FontWeight.w400,
                  color: V3Colors.graphite,
                ),
              ),
            ),
            const SizedBox(height: V3Space.sheetTopPadding),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: V3MonoFloorBox.figureOnly(
                child: CoveAmount(
                  key: V3GiveItAJobSheet.heroAmountKey,
                  amount: payPlan.noJobYet,
                  compact: false,
                  style: V3Text.monoHero.copyWith(fontWeight: FontWeight.w400),
                  color: V3Colors.ink,
                ),
              ),
            ),
            if (selectedTarget != null && presets.isNotEmpty) ...[
              const SizedBox(height: V3Space.md),
              V3TickBar(
                key: V3GiveItAJobSheet.tickBarKey,
                count: _kTickBarCount,
                filledShare: filledShare,
                color: V3Colors.good,
                unfilledColor: V3Colors.ghost,
                height: V3Size.fabIcon,
                expand: true,
                semanticLabel:
                    '${formatCoveCurrency(selectedAmount, '₹', compact: true)} to ${selectedTarget.label}, '
                    '${remainingBufferPaise > 0 ? '${formatCoveCurrency(remainingBuffer, '₹', compact: true)} stays as a buffer' : 'nothing left unplanned'}',
              ),
              const SizedBox(height: V3Space.navPadding),
              CoveReflowRow(
                key: V3GiveItAJobSheet.splitCaptionKey,
                allowStack: textScale > 1.25,
                stackGap: V3Space.xxs,
                trailingGap: V3Space.sm,
                body: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: formatCoveCurrency(
                          selectedAmount,
                          '₹',
                          compact: true,
                        ),
                        style: V3Text.monoSmall
                            .copyWith(
                              fontWeight: FontWeight.w400,
                              color: V3Colors.goodTextOnBg,
                            )
                            .withBoldText(boldText),
                      ),
                      TextSpan(
                        text: ' to ${selectedTarget.label}',
                        style: V3Text.small
                            .copyWith(color: V3Colors.graphite)
                            .withBoldText(boldText),
                      ),
                    ],
                  ),
                ),
                trailing: remainingBufferPaise > 0
                    ? Text.rich(
                        textAlign: TextAlign.right,
                        TextSpan(
                          children: [
                            TextSpan(
                              text: formatCoveCurrency(
                                remainingBuffer,
                                '₹',
                                compact: true,
                              ),
                              style: V3Text.monoSmall
                                  .copyWith(
                                    fontWeight: FontWeight.w400,
                                    color: V3Colors.ink,
                                  )
                                  .withBoldText(boldText),
                            ),
                            TextSpan(
                              text: ' stays as a buffer',
                              style: V3Text.small
                                  .copyWith(color: V3Colors.graphite)
                                  .withBoldText(boldText),
                            ),
                          ],
                        ),
                      )
                    : Text(
                        'Nothing left unplanned',
                        textAlign: TextAlign.right,
                        style: V3Text.small.copyWith(color: V3Colors.graphite),
                      ),
              ),
              const SizedBox(height: V3Space.pageMargin),
              Text(
                'GIVE SOME OF IT TO',
                style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
              ),
              const SizedBox(height: V3Space.sm),
              Wrap(
                spacing: V3Space.sm,
                runSpacing: V3Space.xs,
                children: [
                  for (final target in targets)
                    V3Chip(
                      key: V3GiveItAJobSheet.targetChipKey(target.key),
                      label: target.label,
                      selected: target.key == selectedTarget.key,
                      onSelected: (_) {
                        setState(() => _selectedTargetKey = target.key);
                      },
                    ),
                ],
              ),
              const SizedBox(height: V3Space.pageMargin),
              Text(
                'HOW MUCH, EVERY MONTH',
                style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
              ),
              const SizedBox(height: V3Space.sm),
              Wrap(
                spacing: V3Space.sm,
                runSpacing: V3Space.xs,
                children: [
                  for (final preset in presets)
                    V3Chip(
                      key: V3GiveItAJobSheet.amountChipKey(preset.round()),
                      label: formatGiveItAJobChipAmount(preset),
                      monoFigures: true,
                      selected: areSameMoneyAmounts(preset, selectedAmount),
                      onSelected: (_) {
                        setState(() => _selectedAmount = preset);
                      },
                    ),
                ],
              ),
              const SizedBox(height: V3Space.sheetTopPadding),
              V3InlineMonoText(
                key: V3GiveItAJobSheet.projectionLineKey,
                text: computeGiveItAJobProjectionLine(
                  target: selectedTarget,
                  selectedAmount: selectedAmount,
                  loansSnapshot: loansSnapshot,
                ),
                proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
                monoStyle: V3Text.monoSmall.copyWith(
                  fontWeight: FontWeight.w400,
                  color: V3Colors.graphite,
                ),
              ),
              const SizedBox(height: V3Space.lg),
              V3Button.primary(
                key: V3GiveItAJobSheet.primaryButtonKey,
                expand: true,
                monoFigures: true,
                label:
                    'Give ${formatGiveItAJobChipAmount(selectedAmount)} a job',
                onPressed: _saving
                    ? null
                    : () => unawaited(
                          _handleSaveAllocation(
                            month: month,
                            target: selectedTarget,
                            amount: selectedAmount,
                          ),
                        ),
              ),
              const SizedBox(height: V3Space.xs),
            ] else
              const SizedBox(height: V3Space.lg),
            V3Button.quiet(
              key: V3GiveItAJobSheet.notNowButtonKey,
              expand: true,
              label: 'Not now',
              foregroundColor: V3Colors.ink,
              onPressed: _requestClose,
            ),
          ],
        ),
      ),
    );
  }
}

class _GiveItAJobBreakdownRowWidget extends StatelessWidget {
  final GiveItAJobBreakdownRow row;

  const _GiveItAJobBreakdownRowWidget({
    super.key,
    required this.row,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final spokenAmount = formatCoveCurrency(row.amount, '₹', compact: false);

    final indexBadge = Text(
      row.stepNumber,
      style: V3Text.monoRow.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
    );

    final labelColumn = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          row.title,
          style: V3Text.cardTitle.copyWith(color: V3Colors.ink),
        ),
        const SizedBox(height: V3Space.xxs),
        V3InlineMonoText(
          text: row.subtitle,
          proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoSmall.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
      ],
    );

    final amountWidget = CoveAmount(
      amount: row.amount,
      compact: false,
      style: V3Text.monoAmount,
      color: V3Colors.ink,
    );

    return Semantics(
      container: true,
      label: '${row.stepNumber}, ${row.title}, ${row.subtitle}, $spokenAmount',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: V3Space.cardPadding),
        child: CoveReflowRow(
          allowStack: textScale > 1.35,
          stackGap: V3Space.xs,
          trailingGap: V3Space.gridGap,
          body: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              indexBadge,
              const SizedBox(width: V3Space.cardPadding),
              Expanded(child: labelColumn),
            ],
          ),
          trailing: amountWidget,
        ),
      ),
    );
  }
}


/// "Over by ₹12,000" (`V3.16f`; Figma 692:32570, entry 53; prototype
/// `wave9.js` `dv-over`): a white card with a 1.5 burnt edge above
/// Unplanned, when the parts add up to more than the pay. The amount is
/// said in words too, so the warning is not colour only.
class _PlanOverCard extends StatelessWidget {
  final double over;
  final String monthName;
  final List<V3ComingUpSipItem> sips;
  final ValueChanged<V3ComingUpSipItem> onSkip;
  final VoidCallback onTrim;

  const _PlanOverCard({
    super.key,
    required this.over,
    required this.monthName,
    required this.sips,
    required this.onSkip,
    required this.onTrim,
  });

  Future<void> _pickSip(BuildContext context) async {
    final picked = await V3Picker.show<V3ComingUpSipItem>(
      context,
      builder: (popContext) => V3Picker(
        // NO-FRAME: the pick behind Skip a SIP; words PROPOSED.
        label: 'Skip a SIP',
        line: 'It skips $monthName only.',
        chooser: V3PickerRows<V3ComingUpSipItem>(
          options: [
            for (final i in sips)
              V3PickerOption<V3ComingUpSipItem>(
                i,
                i.goalName ?? i.kindLabel,
                '₹${formatCoveAmount(i.amountPaise / 100)} · ${i.formattedDate}',
              ),
          ],
          isPicked: (_) => false,
          onPick: (v) => Navigator.of(popContext).pop(V3Picked(v)),
        ),
      ),
    );
    if (picked == null) return;
    onSkip(picked.value);
  }

  @override
  Widget build(BuildContext context) {
    final amount = '₹${formatCoveAmount(over)}';
    final scaled = MediaQuery.textScalerOf(context).scale(1.0) > 1.35;
    final buttons = <Widget>[
      if (sips.isNotEmpty)
        V3Button.secondary(
          key: V3GiveItAJobSheet.skipASipButtonKey,
          size: V3ButtonSize.small,
          outlined: true,
          label: 'Skip a SIP',
          expand: scaled,
          onPressed: () => unawaited(_pickSip(context)),
        ),
      V3Button.secondary(
        key: V3GiveItAJobSheet.trimBudgetButtonKey,
        size: V3ButtonSize.small,
        outlined: true,
        label: 'Trim the budget',
        expand: scaled,
        onPressed: onTrim,
      ),
    ];
    return DecoratedBox(
      decoration: CoveShape.decoration(
        V3Radius.card,
        color: V3Colors.paper,
        side: const BorderSide(color: V3Colors.burnt, width: V3Size.iconStroke),
        smoothing: V3Radius.smoothing,
      ),
      child: Padding(
        padding: const EdgeInsets.all(V3Space.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              label: 'Over by $amount',
              excludeSemantics: true,
              child: Row(
                children: [
                  V3Icons.of(
                    V3IconKey.warning,
                    size: V3Size.chevron,
                    color: V3Colors.burnt,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(width: V3Space.xs),
                  Flexible(
                    child: V3InlineMonoText(
                      text: 'OVER BY $amount',
                      proseStyle:
                          V3Text.tinyCaps.copyWith(color: V3Colors.burnt),
                      monoStyle: V3Text.monoCaps.copyWith(
                        fontWeight: FontWeight.w400,
                        color: V3Colors.burnt,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: V3Space.xs),
            V3InlineMonoText(
              text: 'The plan is $amount more than the pay.',
              proseStyle: V3Text.rowTitle.copyWith(color: V3Colors.ink),
              monoStyle: V3Text.monoAmount.copyWith(
                fontWeight: FontWeight.w600,
                color: V3Colors.ink,
              ),
            ),
            const SizedBox(height: V3Space.xxs),
            Text(
              'Trim a part, or let a SIP skip $monthName. Nothing moves till '
              'you pick.',
              style: V3Text.small.copyWith(color: V3Colors.graphite),
            ),
            const SizedBox(height: V3Space.gridGap),
            if (scaled)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < buttons.length; i++) ...[
                    if (i > 0) const SizedBox(height: V3Space.sm),
                    buttons[i],
                  ],
                ],
              )
            else
              Wrap(
                spacing: V3Space.sm,
                runSpacing: V3Space.xs,
                children: buttons,
              ),
          ],
        ),
      ),
    );
  }
}
