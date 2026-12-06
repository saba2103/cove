import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/cove_currency_formatter.dart';
import '../money/money_maths.dart';
import '../money/money_providers.dart';

// Data for the Home Money left widget (`V3.12p`, Figma `Widget/Money left`
// 692:12914 inside 692:12858). The figure is the Add keypad's Money left
// (`v3KeypadMoneyLeftPairProvider` with nothing typed), so the two agree to
// the rupee.

/// The Money left widget: this month's Money left, the payday count and the
/// Expenses / Saved / Left shares of the income.
@immutable
class V3MoneyLeftWidgetData {
  /// Money left this month: income landed minus bills, EMIs, savings and
  /// spends so far. Negative when more went out than came in.
  final double left;

  /// `true` once income has landed this month (the keypad's rule). Without
  /// it the widget is not offered in Add a widget and shows its day-one state.
  final bool hasIncome;

  /// Spends + bills + EMIs this month (Money's `Expenses`).
  final double expenses;

  /// Saved this month.
  final double saved;

  /// Calendar days to the next salary, or `null` without a salary date.
  final int? daysToPayday;

  const V3MoneyLeftWidgetData({
    required this.left,
    required this.hasIncome,
    this.expenses = 0,
    this.saved = 0,
    this.daysToPayday,
  });

  /// Day one: no income yet.
  const V3MoneyLeftWidgetData.empty()
    : left = 0,
      hasIncome = false,
      expenses = 0,
      saved = 0,
      daysToPayday = null;

  /// The figure shown: Money left, or `0` before any income lands (as the
  /// Spent widget shows `₹0` with no data).
  double get shownAmount => hasIncome ? left : 0;

  bool get isNegative => hasIncome && moneyAmountInPaise(left) < 0;

  /// `[Expenses, Saved, Left]` percent of the income, largest remainder so
  /// they sum to 100 (rule 3). Left counts as `0` when negative.
  List<int> get shares => largestRemainderShares(<num>[
    moneyAmountInPaise(expenses),
    moneyAmountInPaise(saved),
    moneyAmountInPaise(left) < 0 ? 0 : moneyAmountInPaise(left),
  ]);

  /// `"Payday today"` / `"11 days to payday"` (prototype `home.js`
  /// `homeWidget('moneyLeft')`), or `null` without a salary date.
  String? get paydayLine {
    final d = daysToPayday;
    if (d == null || d < 0) return null;
    if (d == 0) return 'Payday today';
    return '$d ${d == 1 ? 'day' : 'days'} to payday';
  }

  /// "Money left, ₹2,07,363"; negative: "Money left, minus ₹2,340".
  String get semanticLabel {
    final abs = formatCoveCurrency(shownAmount.abs(), '₹');
    return isNegative ? 'Money left, minus $abs' : 'Money left, $abs';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3MoneyLeftWidgetData &&
          areSameMoneyAmounts(left, other.left) &&
          hasIncome == other.hasIncome &&
          areSameMoneyAmounts(expenses, other.expenses) &&
          areSameMoneyAmounts(saved, other.saved) &&
          daysToPayday == other.daysToPayday;

  @override
  int get hashCode => Object.hash(
    moneyAmountInPaise(left),
    hasIncome,
    moneyAmountInPaise(expenses),
    moneyAmountInPaise(saved),
    daysToPayday,
  );
}

bool _isSalaryPayday(PaydaySummary p) =>
    p.hasDate &&
    (p.kind == PaydayStatusKind.bothSameDay ||
        p.kind == PaydayStatusKind.viewerNext ||
        p.kind == PaydayStatusKind.partnerNext);

/// Live Money left widget data for the current month.
final v3MoneyLeftWidgetDataProvider = Provider<V3MoneyLeftWidgetData>((ref) {
  final pair = ref.watch(v3KeypadMoneyLeftPairProvider(0));
  final split = ref.watch(v3CurrentMonthOverviewSplitProvider);
  final payday = ref.watch(v3PaydayProvider);
  return V3MoneyLeftWidgetData(
    left: pair.before,
    hasIncome: pair.hasIncome,
    expenses: split.expenses,
    saved: split.saved,
    daysToPayday: _isSalaryPayday(payday) ? payday.days : null,
  );
});
