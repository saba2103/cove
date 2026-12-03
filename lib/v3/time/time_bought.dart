import 'package:flutter/foundation.dart' show immutable;

import '../../core/utils/cove_currency_formatter.dart';
import '../../features/subscriptions/commitment_models.dart';
import '../../sync/db/app_database.dart';

/// Time bought (`V3.7b` item 5): the hours a person typed on bills that buy
/// time, and the money behind them. Every figure is an estimate, so the
/// copy says "about".

/// A bill that buys time, as plain values.
@immutable
class TimeBoughtBill {
  final String id;
  final String name;

  /// What it costs a month.
  final double monthlyAmount;

  /// Typed minutes a month; null when nobody has typed any.
  final int? minutesPerMonth;

  const TimeBoughtBill({
    required this.id,
    required this.name,
    required this.monthlyAmount,
    this.minutesPerMonth,
  });

  /// An active bill with typed hours, or null.
  static TimeBoughtBill? fromRow(LocalSubscription s) {
    final minutes = s.timeBoughtMinutesPerMonth;
    if (!s.isActive || s.closedAt != null || minutes == null || minutes <= 0) {
      return null;
    }
    return TimeBoughtBill(
      id: s.id,
      name: s.name,
      monthlyAmount: s.amount / getBillingCycleMonths(s.billingCycle),
      minutesPerMonth: minutes,
    );
  }

  /// Whole hours, rounded.
  int get hours => ((minutesPerMonth ?? 0) / 60).round();

  /// `About 22 hours a month`.
  String get aboutLine => aboutHoursLine(hours);
}

/// `About 22 hours a month` (`About 1 hour a month`).
String aboutHoursLine(int hours) =>
    'About $hours ${hours == 1 ? 'hour' : 'hours'} a month';

/// The sum across bills.
@immutable
class TimeBought {
  final List<TimeBoughtBill> bills;

  const TimeBought(this.bills);

  /// Only bills with typed hours count.
  factory TimeBought.of(Iterable<TimeBoughtBill> bills) => TimeBought(
    bills.where((b) => (b.minutesPerMonth ?? 0) > 0).toList(growable: false),
  );

  bool get isEmpty => bills.isEmpty;

  int get totalMinutes =>
      bills.fold<int>(0, (sum, b) => sum + (b.minutesPerMonth ?? 0));

  /// Whole hours, rounded from the summed minutes.
  int get totalHours => (totalMinutes / 60).round();

  double get totalMonthlyAmount =>
      bills.fold<double>(0, (sum, b) => sum + b.monthlyAmount);

  /// `₹16,500` (the full form, as the frames show it).
  String get amountLabel => formatCoveAmount(totalMonthlyAmount, symbol: '₹');

  /// `40h`.
  String get hoursLabel => '${totalHours}h';

  /// `for ₹16,500 a month`.
  String get forAmountLine => 'for $amountLabel a month';

  /// `₹16,500 buys you 40 hours`.
  String get buysLine =>
      '$amountLabel buys you $totalHours ${totalHours == 1 ? 'hour' : 'hours'}';
}
