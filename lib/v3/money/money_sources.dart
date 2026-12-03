import 'package:flutter/foundation.dart' show immutable;

import '../../sync/db/app_database.dart';
import '../income/income_data.dart';

int _sourcePaise(num amount) {
  final val = amount.toDouble();
  if (!val.isFinite || val == 0.0) return 0;
  final mag = (val.abs() * 100.0 + 0.5 + 1e-11).floor();
  return val < 0 ? -mag : mag;
}

// =============================================================================
// 1. BILLS SOURCE (`V3.3b` item 1 — swapped out in Phase 4)
// =============================================================================

/// Next unpaid bill commitment surfaced by [MoneyBillsSource].
@immutable
class MoneyNextBill {
  final String id;
  final String name;
  final double amount;
  final DateTime dueDate;
  final String? category;

  /// Optional underlying v2 commitment record while Phase 3 reads
  /// `LocalSubscriptions` (becomes `null` once Phase 4 swaps the source).
  final LocalSubscription? subscription;

  const MoneyNextBill({
    required this.id,
    required this.name,
    required this.amount,
    required this.dueDate,
    this.category,
    this.subscription,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MoneyNextBill &&
          id == other.id &&
          name == other.name &&
          _sourcePaise(amount) == _sourcePaise(other.amount) &&
          dueDate == other.dueDate &&
          category == other.category;

  @override
  int get hashCode => Object.hash(
        id,
        name,
        _sourcePaise(amount),
        dueDate,
        category,
      );
}

/// Monthly bills snapshot returned by [MoneyBillsSource] (`V3.3b` item 1).
@immutable
class MoneyBillsSnapshot {
  /// Canonical `'YYYY-MM'` month key.
  final String month;

  /// Total bills amount for [month] (`₹1,45,907` in Figma `486:12083`).
  final double total;

  /// Remaining unpaid bills amount in [month] (`₹3,600` in Figma `486:12083`).
  final double left;

  /// Soonest unpaid bill due in [month], or `null` when all paid / none due.
  final MoneyNextBill? nextBill;

  /// Count of active bill commitments (`22` in `"22 bills"` on `486:12632`).
  final int billCount;

  /// Next upcoming bill date when all bills in [month] are paid (`2 Nov`).
  final DateTime? nextUpcomingDueDate;

  const MoneyBillsSnapshot({
    required this.month,
    required this.total,
    required this.left,
    this.nextBill,
    this.billCount = 0,
    this.nextUpcomingDueDate,
  });

  const MoneyBillsSnapshot.empty({required this.month})
      : total = 0.0,
        left = 0.0,
        nextBill = null,
        billCount = 0,
        nextUpcomingDueDate = null;

  bool get isAllPaid =>
      billCount > 0 && _sourcePaise(left) == 0 && _sourcePaise(total) > 0;

  bool get hasData =>
      billCount > 0 ||
      _sourcePaise(total) > 0 ||
      _sourcePaise(left) > 0 ||
      nextBill != null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MoneyBillsSnapshot &&
          month == other.month &&
          _sourcePaise(total) == _sourcePaise(other.total) &&
          _sourcePaise(left) == _sourcePaise(other.left) &&
          nextBill == other.nextBill &&
          billCount == other.billCount &&
          nextUpcomingDueDate == other.nextUpcomingDueDate;

  @override
  int get hashCode => Object.hash(
        month,
        _sourcePaise(total),
        _sourcePaise(left),
        nextBill,
        billCount,
        nextUpcomingDueDate,
      );
}

/// Abstract bills source (`V3.3b` item 1) so Phase 4 can swap `LocalSubscriptions`
/// for dedicated Bill + BillPayment records without touching Money or Pay-plan maths.
abstract interface class MoneyBillsSource {
  MoneyBillsSnapshot billsForMonth({
    required String month,
    required DateTime now,
  });
}

// =============================================================================
// 2. LOANS SOURCE (`V3.3b` item 1 — swapped out in Phase 4)
// =============================================================================

/// Monthly loans / EMIs snapshot returned by [MoneyLoansSource] (`V3.3b` item 1).
@immutable
class MoneyLoansSnapshot {
  /// Canonical `'YYYY-MM'` month key.
  final String month;

  /// Sum of monthly EMIs (`₹1,39,310` in Figma `486:12083` & `486:12632`).
  final double emisPerMonth;

  /// Remaining instalments until loan-free (`34` in `"34 EMIs to go"` on `486:12083`).
  final int emisLeft;

  /// Month and year of the household's loan-free readout (`Aug 2029` on `486:12083`,
  /// matching Home's `V3LoanFreeWidget`).
  final DateTime? loanFreeDate;

  /// Count of active loans (`19` in `"19 EMIs"` on `486:12632`).
  final int activeLoanCount;

  /// Remaining balance across all active loans (`₹23.3L`).
  final double remainingBalance;

  /// Original total EMI commitment across active loans (`₹43.9L`).
  final double totalBalance;

  const MoneyLoansSnapshot({
    required this.month,
    required this.emisPerMonth,
    required this.emisLeft,
    this.loanFreeDate,
    this.activeLoanCount = 0,
    this.remainingBalance = 0.0,
    this.totalBalance = 0.0,
  });

  const MoneyLoansSnapshot.empty({required this.month})
      : emisPerMonth = 0.0,
        emisLeft = 0,
        loanFreeDate = null,
        activeLoanCount = 0,
        remainingBalance = 0.0,
        totalBalance = 0.0;

  bool get hasData =>
      activeLoanCount > 0 ||
      _sourcePaise(emisPerMonth) > 0 ||
      emisLeft > 0 ||
      loanFreeDate != null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MoneyLoansSnapshot &&
          month == other.month &&
          _sourcePaise(emisPerMonth) == _sourcePaise(other.emisPerMonth) &&
          emisLeft == other.emisLeft &&
          loanFreeDate == other.loanFreeDate &&
          activeLoanCount == other.activeLoanCount &&
          _sourcePaise(remainingBalance) ==
              _sourcePaise(other.remainingBalance) &&
          _sourcePaise(totalBalance) == _sourcePaise(other.totalBalance);

  @override
  int get hashCode => Object.hash(
        month,
        _sourcePaise(emisPerMonth),
        emisLeft,
        loanFreeDate,
        activeLoanCount,
        _sourcePaise(remainingBalance),
        _sourcePaise(totalBalance),
      );
}

/// Abstract loans source (`V3.3b` item 1) so Phase 4 can swap `LocalSubscriptions`
/// for dedicated Loan + LoanPayment records without touching Money or Pay-plan maths.
abstract interface class MoneyLoansSource {
  MoneyLoansSnapshot loansForMonth({
    required String month,
    required DateTime now,
  });
}

// =============================================================================
// 3. SAVINGS SOURCE (`V3.3b` item 1; the live source is `V3SavingsMoneySource`)
// =============================================================================

/// Monthly and cumulative savings snapshot returned by [MoneySavingsSource]
/// (`V3.3b` item 1).
///
/// The live source is `V3SavingsMoneySource` (`V3.6a`/`V3.6b`, wired in
/// `money_providers.dart`). For a home with no savings records it, like
/// [ZeroMoneySavingsSource], returns [MoneySavingsSnapshot.noData] (`savedThisMonth == 0`, `savedSoFar == 0`,
/// `hasData == false`) so Money overview, Income, and Give it a job omit the
/// `Saved` / `Savings` rows and `Saved so far` card cleanly rather than faking data.
@immutable
class MoneySavingsSnapshot {
  /// Amount saved in the queried month (`₹19,000` in Figma `486:12083`, `₹0` in Phase 3).
  final double savedThisMonth;

  /// Total portfolio / goals worth so far (`₹6,48,500` / `₹6.49L` in Figma `486:12083`, `₹0` in Phase 3).
  final double savedSoFar;

  /// `false` (`"no data"`) when the home has no savings records.
  final bool hasData;

  const MoneySavingsSnapshot({
    required this.savedThisMonth,
    required this.savedSoFar,
    this.hasData = true,
  });

  const MoneySavingsSnapshot.noData()
      : savedThisMonth = 0.0,
        savedSoFar = 0.0,
        hasData = false;

  bool get isNoData => !hasData;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MoneySavingsSnapshot &&
          _sourcePaise(savedThisMonth) == _sourcePaise(other.savedThisMonth) &&
          _sourcePaise(savedSoFar) == _sourcePaise(other.savedSoFar) &&
          hasData == other.hasData;

  @override
  int get hashCode => Object.hash(
        _sourcePaise(savedThisMonth),
        _sourcePaise(savedSoFar),
        hasData,
      );
}

/// Abstract savings source (`V3.3b` item 1) so the savings tables (`V3.6a`)
/// replace the Phase 3 zero-and-no-data stub without touching Money, Pay-plan, or Add-keypad maths.
abstract interface class MoneySavingsSource {
  MoneySavingsSnapshot savingsForMonth({
    required String month,
    required DateTime now,
  });
}

/// Default Phase 3 [MoneySavingsSource] returning `0` and `"no data"`
/// (`hasData == false`).
@immutable
class ZeroMoneySavingsSource implements MoneySavingsSource {
  const ZeroMoneySavingsSource();

  @override
  MoneySavingsSnapshot savingsForMonth({
    required String month,
    required DateTime now,
  }) {
    parseIncomeMonthKey(month);
    return const MoneySavingsSnapshot.noData();
  }
}

// =============================================================================
// 4. SAVINGS GOAL SUMMARY (`V3.3d` item 4 & `V3.3h`; fed by `V3.6a` goals)
// =============================================================================

/// Lightweight savings-goal summary used to gate `"Give it a job"` on the
/// Income page (`V3.3d` item 4), Home payday card, and `V3GiveItAJobSheet`
/// (`V3.3h`). Built from the `LocalSavingGoals` read models (`V3.6a`).
@immutable
class MoneyGoalSummary {
  final String id;
  final String name;
  final double targetAmount;
  final double savedAmount;
  final double monthlySip;

  const MoneyGoalSummary({
    required this.id,
    required this.name,
    required this.targetAmount,
    this.savedAmount = 0.0,
    this.monthlySip = 0.0,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MoneyGoalSummary &&
          id == other.id &&
          name == other.name &&
          _sourcePaise(targetAmount) == _sourcePaise(other.targetAmount) &&
          _sourcePaise(savedAmount) == _sourcePaise(other.savedAmount) &&
          _sourcePaise(monthlySip) == _sourcePaise(other.monthlySip);

  @override
  int get hashCode => Object.hash(
        id,
        name,
        _sourcePaise(targetAmount),
        _sourcePaise(savedAmount),
        _sourcePaise(monthlySip),
      );
}
