import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;

import '../../sync/db/app_database.dart';
import '../home/v3_home_data.dart';
import '../income/income_data.dart';
import '../money/money_maths.dart';
import '../money/money_sources.dart';
import 'bills_maths.dart';
import 'commitment_backfill.dart';
import 'commitment_due_maths.dart';
import 'loans_maths.dart';
import 'view_share.dart';

/// Phase 4 (`V3.4b` item 1) implementation of [MoneyBillsSource] reading
/// schema-v17 `LocalSubscriptions` and `LocalCommitmentPayments`.
///
/// - Keeps [MoneyBillsSource] and [MoneyBillsSnapshot] interfaces unchanged.
/// - Excludes savings commitments (`resolveEffectiveCommitmentKind == null`) and
///   loans (`kind == 'loan'`).
/// - Shares the exact [computeBillsOverview] engine with Home's Bills widget
///   ([computeV3HomeBillsFromV17]) and the Bills page (`V3.4c`).
@immutable
class V3CommitmentsBillsSource implements MoneyBillsSource {
  final List<LocalSubscription> subscriptions;
  final List<LocalCommitmentPayment> payments;
  final String? homeCreatorId;

  /// One person's view (`V3.15d`); null counts everything.
  final V3CommitmentShare? share;

  V3CommitmentsBillsSource({
    required Iterable<LocalSubscription> subscriptions,
    Iterable<LocalCommitmentPayment> payments =
        const <LocalCommitmentPayment>[],
    this.homeCreatorId,
    this.share,
  })  : subscriptions = List<LocalSubscription>.unmodifiable(subscriptions),
        payments = List<LocalCommitmentPayment>.unmodifiable(payments);

  @override
  MoneyBillsSnapshot billsForMonth({
    required String month,
    required DateTime now,
  }) {
    parseIncomeMonthKey(month);
    final currentMonthKey = formatIncomeMonthKey(now);
    final parsed = parseCommitmentMonthKey(month);
    final nextMonthStart = DateTime(parsed.year, parsed.month + 1, 1);

    // For completed past months, exclude bills created strictly after `month`.
    final eligibleSubs = month.compareTo(currentMonthKey) < 0
        ? subscriptions
            .where((s) => s.createdAt.toLocal().isBefore(nextMonthStart))
            .toList(growable: false)
        : subscriptions;

    final overview = computeBillsOverview(
      subscriptions: eligibleSubs,
      payments: payments,
      month: month,
      now: now,
      tab: BillsTabFilter.all,
      homeCreatorId: homeCreatorId,
      share: share,
    );

    final activeBillCount = overview.tabCounts.all + overview.tabCounts.yearlyBills;
    if (activeBillCount == 0 && overview.scheduledCount == 0) {
      return MoneyBillsSnapshot.empty(month: month);
    }

    // In completed past months without explicit unpaid rows, historical v2/v3
    // cycles are settled (`left == 0`).
    final isPastMonth = month.compareTo(currentMonthKey) < 0;
    final effectiveLeft = isPastMonth ? 0.0 : overview.leftThisMonth;

    MoneyNextBill? nextBill;
    if (!isPastMonth && overview.nextBill != null) {
      final nb = overview.nextBill!;
      final rawCat = nb.subscription.category?.trim();
      nextBill = MoneyNextBill(
        id: nb.subscription.id,
        name: nb.subscription.name,
        amount: nb.amount,
        dueDate: nb.dueDate,
        category: (rawCat != null && rawCat.isNotEmpty) ? rawCat : null,
        subscription: nb.subscription,
      );
    }

    return MoneyBillsSnapshot(
      month: month,
      total: overview.totalThisMonth,
      left: effectiveLeft,
      nextBill: nextBill,
      billCount: activeBillCount,
      nextUpcomingDueDate: !isPastMonth && moneyAmountInPaise(effectiveLeft) == 0
          ? overview.nextUpcomingDueDate
          : null,
    );
  }
}

/// Computes Home's [V3BillsWidgetData] directly from [computeBillsOverview] so
/// Home, Money ([V3CommitmentsBillsSource]), and the Bills page agree on every
/// number (`V3.4b` item 1).
V3BillsWidgetData computeV3HomeBillsFromV17({
  required Iterable<LocalSubscription> subscriptions,
  Iterable<LocalCommitmentPayment> payments = const <LocalCommitmentPayment>[],
  required DateTime now,
  Duration? timeZoneOffset,
  String? homeCreatorId,
}) {
  final today = resolveCommitmentToday(now, timeZoneOffset: timeZoneOffset);
  final currentMonth = formatCommitmentMonthKey(today);
  final overview = computeBillsOverview(
    subscriptions: subscriptions,
    payments: payments,
    month: currentMonth,
    now: now,
    tab: BillsTabFilter.all,
    timeZoneOffset: timeZoneOffset,
    homeCreatorId: homeCreatorId,
  );

  final totalActiveBills = overview.tabCounts.all + overview.tabCounts.yearlyBills;
  if (totalActiveBills == 0 && overview.scheduledCount == 0) {
    return V3BillsWidgetData.empty(monthName: overview.monthName);
  }

  if (overview.nextBill != null) {
    return V3BillsWidgetData(
      state: V3BillsState.toPay,
      leftAmount: overview.leftThisMonth,
      totalMonthAmount: overview.totalThisMonth,
      monthName: overview.monthName,
      nextCommitment: overview.nextBill!.subscription,
      dueDate: overview.nextBill!.dueDate,
    );
  }

  if (moneyAmountInPaise(overview.paidSoFarThisMonth) <= 0) {
    return V3BillsWidgetData(
      state: V3BillsState.nothingDue,
      leftAmount: 0.0,
      totalMonthAmount: 0.0,
      monthName: overview.monthName,
      dueDate: overview.nextUpcomingDueDate,
    );
  }

  // Four days before the next month, with everything paid, Home previews
  // what the next month will need: `"Upcoming bills"` (Figma `486:11243`,
  // `charts.js:528`: `toNext <= 4`, "what they'll need and when they start").
  final nextUpcomingDue = overview.nextUpcomingDueDate;
  final daysToNextMonth =
      daysInCommitmentCalendarMonth(today.year, today.month) - today.day + 1;
  if (nextUpcomingDue != null && daysToNextMonth <= 4) {
    final nextMonth = addCommitmentMonths(currentMonth, 1);
    if (formatCommitmentMonthKey(nextUpcomingDue) == nextMonth) {
      final nextOverview = computeBillsOverview(
        subscriptions: subscriptions,
        payments: payments,
        month: nextMonth,
        now: now,
        tab: BillsTabFilter.all,
        timeZoneOffset: timeZoneOffset,
        homeCreatorId: homeCreatorId,
      );
      final firstItem = nextOverview.stillToGoGroups.firstOrNull?.items.firstOrNull;
      if (nextOverview.scheduledCount > 0 && firstItem != null) {
        return V3BillsWidgetData(
          state: V3BillsState.upcoming,
          leftAmount: 0.0,
          totalMonthAmount: nextOverview.totalThisMonth,
          monthName: nextOverview.monthName,
          dueDate: nextUpcomingDue,
          upcomingBillCount: nextOverview.scheduledCount,
          firstUpcomingBillName: firstItem.subscription.name,
        );
      }
    }
  }

  return V3BillsWidgetData(
    state: V3BillsState.allPaid,
    leftAmount: 0.0,
    totalMonthAmount: overview.paidSoFarThisMonth,
    monthName: overview.monthName,
    dueDate: overview.nextUpcomingDueDate,
  );
}

/// Phase 4 (`V3.4b` item 1) implementation of [MoneyLoansSource] reading
/// schema-v17 `LocalSubscriptions` and `LocalCommitmentPayments`.
///
/// - Keeps [MoneyLoansSource] and [MoneyLoansSnapshot] interfaces unchanged.
/// - Excludes savings commitments and bills/subscriptions.
/// - Shares the exact [computeLoansOverview] engine with Home's Loan-free widget
///   ([computeV3HomeLoanFreeFromV17]) and the Loans pages (`V3.4e`–`V3.4j`).
@immutable
class V3CommitmentsLoansSource implements MoneyLoansSource {
  final List<LocalSubscription> subscriptions;
  final List<LocalCommitmentPayment> payments;
  final String? homeCreatorId;

  /// One person's view (`V3.15d`): their loans and their part of the joint
  /// ones, so the loan-free date is that person's. Null counts everything.
  final V3CommitmentShare? share;

  V3CommitmentsLoansSource({
    required Iterable<LocalSubscription> subscriptions,
    Iterable<LocalCommitmentPayment> payments =
        const <LocalCommitmentPayment>[],
    this.homeCreatorId,
    this.share,
  })  : subscriptions = List<LocalSubscription>.unmodifiable(subscriptions),
        payments = List<LocalCommitmentPayment>.unmodifiable(payments);

  @override
  MoneyLoansSnapshot loansForMonth({
    required String month,
    required DateTime now,
  }) {
    final parsed = parseIncomeMonthKey(month);
    final currentMonthKey = formatIncomeMonthKey(now);
    final eligibleSubs = month.compareTo(currentMonthKey) < 0
        ? () {
            final nextMonthStart = DateTime(parsed.year, parsed.month + 1, 1);
            return subscriptions
                .where((s) => s.createdAt.toLocal().isBefore(nextMonthStart))
                .toList(growable: false);
          }()
        : subscriptions;
    final viewSubs = share == null
        ? eligibleSubs
        : eligibleSubs
            .where((s) => share!(s, s.amount).shows)
            .toList(growable: false);

    final overview = computeLoansOverview(
      subscriptions: viewSubs,
      payments: payments,
      now: now,
      homeCreatorId: homeCreatorId,
    );

    if (!overview.hasRunningLoans) {
      return MoneyLoansSnapshot.empty(month: month);
    }

    final part = share;
    if (part == null) {
      return MoneyLoansSnapshot(
        month: month,
        emisPerMonth: overview.monthlyEmis,
        emisLeft: overview.maxEmisLeft,
        loanFreeDate: overview.loanFreeDate,
        activeLoanCount: overview.activeLoanCount,
        remainingBalance: overview.leftToPay,
        totalBalance: overview.totalPayable,
      );
    }
    var emiPaise = 0;
    var leftPaise = 0;
    var totalPaise = 0;
    for (final loan in overview.runningLoans) {
      final sub = loan.subscription;
      emiPaise += moneyAmountInPaise(part(sub, loan.monthlyEmi).amount);
      leftPaise += moneyAmountInPaise(part(sub, loan.leftToPay).amount);
      totalPaise += moneyAmountInPaise(part(sub, loan.totalPayable).amount);
    }
    return MoneyLoansSnapshot(
      month: month,
      emisPerMonth: paiseToRupees(emiPaise),
      emisLeft: overview.maxEmisLeft,
      loanFreeDate: overview.loanFreeDate,
      activeLoanCount: overview.activeLoanCount,
      remainingBalance: paiseToRupees(leftPaise),
      totalBalance: paiseToRupees(totalPaise),
    );
  }
}

/// Computes Home's [V3LoanFreeWidgetData] directly from [computeLoansOverview]
/// so Home, Money ([V3CommitmentsLoansSource]), and Loans overview agree on
/// every figure (`remainingAmount`, `totalAmount`, and `loanFreeDate` /
/// `lastInstalmentMonth`, `V3.4b` item 1).
V3LoanFreeWidgetData? computeV3HomeLoanFreeFromV17({
  required Iterable<LocalSubscription> subscriptions,
  Iterable<LocalCommitmentPayment> payments = const <LocalCommitmentPayment>[],
  required DateTime now,
  Duration? timeZoneOffset,
  String? homeCreatorId,
}) {
  final overview = computeLoansOverview(
    subscriptions: subscriptions,
    payments: payments,
    now: now,
    timeZoneOffset: timeZoneOffset,
    homeCreatorId: homeCreatorId,
  );
  if (!overview.hasRunningLoans || overview.loanFreeDate == null) {
    return null;
  }

  // Build descending candle periods from the v17 running loans (`V3.1d`
  // `V3Candles.onBurnt` 12-candle bucketing over `paidInstallments` and
  // `leftInstallments`).
  var maxRemMonths = 0;
  var maxPaidMonths = 0;
  for (final loan in overview.runningLoans) {
    final paidMonths = loan.paidInstallments * loan.cycleMonths;
    final remMonths = loan.leftInstallments * loan.cycleMonths;
    if (remMonths > maxRemMonths ||
        (remMonths == maxRemMonths && paidMonths > maxPaidMonths)) {
      maxRemMonths = remMonths;
      maxPaidMonths = paidMonths;
    }
  }

  final spanMonths = math.max(1, maxPaidMonths + maxRemMonths);
  final stepMonths = math.max(1, (spanMonths / 12).ceil());
  final periodCount = math.max(2, (spanMonths / stepMonths).ceil());
  final paidCandles = (maxPaidMonths ~/ stepMonths).clamp(0, periodCount - 1);

  final counts = List<num>.generate(periodCount, (i) {
    final monthOffset = i * stepMonths - maxPaidMonths;
    var balance = 0.0;
    for (final loan in overview.runningLoans) {
      final instOffset = monthOffset / loan.cycleMonths;
      final remAtStep = (loan.leftInstallments - instOffset)
          .clamp(0.0, loan.totalInstallments.toDouble());
      balance += loan.installmentAmount * remAtStep;
    }
    return balance;
  });

  return V3LoanFreeWidgetData(
    remainingAmount: overview.leftToPay,
    totalAmount: overview.totalPayable,
    lastInstalmentMonth: overview.loanFreeDate!,
    candleCounts: counts,
    paidCandleCount: paidCandles,
  );
}
