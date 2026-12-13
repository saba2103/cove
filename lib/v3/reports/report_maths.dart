import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable, listEquals, mapEquals;
import 'package:flutter/widgets.dart' show Color;

import '../../core/utils/cove_currency_formatter.dart';
import '../../sync/db/app_database.dart';
import '../commitments/commitment_sources.dart';
import '../income/income_data.dart';
import '../money/money_maths.dart';
import '../money/money_sources.dart';
import '../spends/budget_months.dart';
import '../spends/spend_maths.dart';
import '../view/partner_words.dart';

///Threshold ratio (`1.25`) above which an over-budget category becomes eligible
/// for the inferred next-month category budget suggestion (`PROMPTS-V3-PHASE3.md`
/// Phase 3 Decisions: *"pick the category with the highest spend-to-budget ratio
/// over 1.25, suggest the average of its budget and its spend rounded to the
/// nearest ₹500 ... Mark this rule as inferred in the report."*).
const double kInferredSuggestionMinRatio = 1.25;

/// Rounding step (`₹500`) for the inferred next-month category budget suggestion.
const int kInferredSuggestionRoundStepRupees = 500;

/// Returns the `'YYYY-MM'` month key immediately preceding [month].
String previousReportMonthKey(String month) {
  final parsed = parseSpendMonthKey(month);
  final prev = DateTime.utc(parsed.year, parsed.month - 1, 1);
  return formatBudgetMonthKey(prev);
}

/// Returns the `'YYYY-MM'` month key immediately following [month].
String nextReportMonthKey(String month) {
  final parsed = parseSpendMonthKey(month);
  final next = DateTime.utc(parsed.year, parsed.month + 1, 1);
  return formatBudgetMonthKey(next);
}

DateTime _resolveReportZonedNow(DateTime now, {Duration? timeZoneOffset}) {
  if (timeZoneOffset != null && now.isUtc) {
    return now.add(timeZoneOffset);
  }
  return now;
}

DateTime _alignReportDate(
  DateTime dt, {
  required DateTime referenceNow,
  Duration? timeZoneOffset,
}) {
  if (timeZoneOffset != null) {
    return dt.toUtc().add(timeZoneOffset);
  }
  return referenceNow.isUtc ? dt.toUtc() : dt.toLocal();
}

bool _isReportSpendPaidByViewer(
  LocalExpense exp, {
  required String? currentUserId,
  String? viewerProfileName,
}) {
  final rawPaidBy = exp.paidBy.trim();
  if (currentUserId != null &&
      currentUserId.isNotEmpty &&
      rawPaidBy == currentUserId) {
    return true;
  }
  final lower = rawPaidBy.toLowerCase();
  if (lower == 'me' || lower == 'you') return true;
  if (currentUserId == null && lower == 'user_alex') return true;
  if (viewerProfileName != null &&
      viewerProfileName.trim().isNotEmpty &&
      lower == viewerProfileName.trim().toLowerCase()) {
    return true;
  }
  return false;
}

// =============================================================================
// 1. HEADER (`V3.3f` item 2: month, spent, budget, over/under, prev diff, bar)
// =============================================================================

/// Direction of spending change relative to the previous calendar month.
enum ReportComparisonDirection {
  more,
  less,
  same,
}

/// Two-segment horizontal budget-bar split in the report header (`486:14738` &
/// `486:15058`, `spends.js:385`):
/// - When over budget (`spent > budget`): `baseFraction = budget / spent` (`mid`),
///   `tailFraction = (spent - budget) / spent` (`burnt`).
/// - When held (`spent <= budget`): `baseFraction = spent / budget` (`mid`),
///   `tailFraction = (budget - spent) / budget` (`good`).
@immutable
class ReportBudgetBarSplit {
  final double baseFraction;
  final double tailFraction;
  final bool isOverBudget;

  const ReportBudgetBarSplit({
    required this.baseFraction,
    required this.tailFraction,
    required this.isOverBudget,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReportBudgetBarSplit &&
          (baseFraction - other.baseFraction).abs() < 1e-9 &&
          (tailFraction - other.tailFraction).abs() < 1e-9 &&
          isOverBudget == other.isOverBudget;

  @override
  int get hashCode => Object.hash(
        (baseFraction * 1e6).round(),
        (tailFraction * 1e6).round(),
        isOverBudget,
      );
}

/// Header block of a monthly report (`486:14738` & `486:15058`).
@immutable
class ReportHeader {
  final String month;
  final int year;
  final int monthNumber;
  final String monthName;
  final String monthShort;
  final int daysInMonth;

  /// `"October report"` (`486:14738`) / `"September report"` (`486:15058`).
  final String title;

  /// 1st day of the following calendar month (`1 Nov 2026` for October).
  final DateTime stampDate;

  /// Uppercase stamp readout (`"1 NOV 2026"` for October, `"1 OCT 2026"` for September).
  final String stampLabel;

  /// `"SPENT IN OCTOBER"` (`486:14738`).
  final String spentEyebrow;

  /// `"BUDGET ₹50,000"` when [budget] is set, or `null` when unbudgeted.
  final String? budgetLabel;

  /// Exact sum of day-to-day spends in [month].
  final double spent;

  /// Count of day-to-day spends in [month].
  final int spendCount;

  /// Positive monthly spend budget resolved via `V3.2a`, or `null` when unset.
  final double? budget;

  final bool isOverBudget;
  final bool isBudgetHeld;

  /// Positive amount over budget (`spent − budget`) when [isOverBudget], else `0.0`.
  final double overBudgetBy;

  /// Positive amount under budget (`budget − spent`) when [isBudgetHeld], else `0.0`.
  final double underBudgetBy;

  /// `"₹2,340 over budget"` (`burnt`) or `"₹3,820 under budget"` (`good`), or
  /// `null` when [budget] is unset.
  final String? budgetStatusLine;

  /// `true` when the household has a real previous month to compare against.
  final bool hasPreviousMonth;

  final String? previousMonth;
  final String? previousMonthName;
  final double? previousMonthSpent;

  /// Signed `spent − previousMonthSpent` when [hasPreviousMonth], else `null`.
  final double? differenceFromPreviousMonth;

  final ReportComparisonDirection? comparisonDirection;

  /// `"₹6,160 more than September"` / `"₹5,020 less than August"`, or `null`
  /// when there is no previous month (or exact `₹0` difference).
  final String? previousMonthComparisonLine;

  /// Two-segment header budget bar, or `null` when [budget] is unset.
  final ReportBudgetBarSplit? budgetBar;

  const ReportHeader({
    required this.month,
    required this.year,
    required this.monthNumber,
    required this.monthName,
    required this.monthShort,
    required this.daysInMonth,
    required this.title,
    required this.stampDate,
    required this.stampLabel,
    required this.spentEyebrow,
    required this.budgetLabel,
    required this.spent,
    required this.spendCount,
    required this.budget,
    required this.isOverBudget,
    required this.isBudgetHeld,
    required this.overBudgetBy,
    required this.underBudgetBy,
    required this.budgetStatusLine,
    required this.hasPreviousMonth,
    required this.previousMonth,
    required this.previousMonthName,
    required this.previousMonthSpent,
    required this.differenceFromPreviousMonth,
    required this.comparisonDirection,
    required this.previousMonthComparisonLine,
    required this.budgetBar,
  });

  bool get hasBudget => budget != null && spendAmountInPaise(budget!) > 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReportHeader &&
          month == other.month &&
          daysInMonth == other.daysInMonth &&
          title == other.title &&
          stampLabel == other.stampLabel &&
          spendAmountInPaise(spent) == spendAmountInPaise(other.spent) &&
          spendCount == other.spendCount &&
          (budget == null
              ? other.budget == null
              : (other.budget != null &&
                  spendAmountInPaise(budget!) ==
                      spendAmountInPaise(other.budget!))) &&
          isOverBudget == other.isOverBudget &&
          isBudgetHeld == other.isBudgetHeld &&
          spendAmountInPaise(overBudgetBy) ==
              spendAmountInPaise(other.overBudgetBy) &&
          spendAmountInPaise(underBudgetBy) ==
              spendAmountInPaise(other.underBudgetBy) &&
          budgetStatusLine == other.budgetStatusLine &&
          hasPreviousMonth == other.hasPreviousMonth &&
          previousMonthComparisonLine == other.previousMonthComparisonLine &&
          budgetBar == other.budgetBar;

  @override
  int get hashCode => Object.hashAll(<Object?>[
        month,
        daysInMonth,
        title,
        stampLabel,
        spendAmountInPaise(spent),
        spendCount,
        budget == null ? null : spendAmountInPaise(budget!),
        isOverBudget,
        isBudgetHeld,
        budgetStatusLine,
        hasPreviousMonth,
        previousMonthComparisonLine,
        budgetBar,
      ]);
}

// =============================================================================
// 2. "WHAT MOVED" (`V3.3f` item 2; `486:14738`, `486:15058`, `wave1.js:446-449`)
// =============================================================================

/// Arrow direction for a metric in `"What moved"`.
enum ReportChangeArrow {
  up,
  down,
  none,
}

/// One of the three `"What moved"` columns (`LOANS LEFT`, `SAVED`, `SPENT`).
///
/// Sign & colour rules (`V3.3f` item 2):
/// - **Loans left**: down is good (`▼`, green `isGood == true`); up is bad (`▲`, `isGood == false`).
/// - **Saved**: up is good (`▲`, green `isGood == true`); down is bad (`▼`, `isGood == false`).
/// - **Spent**: direction and goodness depend on the budget (`▲ ₹2,340 over` in
///   `burnt` when `spent > budget`; `▼ ₹3,820 under` in `good` when `spent <= budget`).
///   When no budget is set and a previous month exists, falls back to the
///   month-over-month spend change (`▼` good when lower, `▲` not-good when higher).
@immutable
class ReportWhatMovedItem {
  final String label;
  final double amount;

  /// Compact display string via `V3.0b` (`₹23.3L`, `₹6.49L`, `₹52.3K`, `₹0`).
  final String formattedAmount;

  /// Previous month's corresponding value when `hasPreviousMonth`, else `null`.
  final double? previousAmount;

  /// Signed month-over-month change `amount − previousAmount` when
  /// [previousAmount] is non-null, else `null`.
  final double? changeFromPreviousMonth;

  /// Unsigned delta amount displayed next to [arrow] (`₹1.39L`, `₹47,500`,
  /// `₹2,340`), or `null` when [arrow] is [ReportChangeArrow.none].
  final double? deltaAmount;

  final ReportChangeArrow arrow;

  /// `true` -> `good` green; `false` -> `burnt` warning; `null` when [arrow] is
  /// [ReportChangeArrow.none].
  final bool? isGood;

  /// Text next to the arrow (`"₹1.39L"`, `"₹47.5K"`, `"₹2,340 over"`,
  /// `"₹3,820 under"`), or `null` when no delta tag should be rendered.
  final String? deltaLabel;

  /// `false` on `SAVED` while Phase 3 `MoneySavingsSource` returns `"no data"`.
  final bool hasData;

  const ReportWhatMovedItem({
    required this.label,
    required this.amount,
    required this.formattedAmount,
    required this.previousAmount,
    required this.changeFromPreviousMonth,
    required this.deltaAmount,
    required this.arrow,
    required this.isGood,
    required this.deltaLabel,
    this.hasData = true,
  });

  bool get hasDelta => arrow != ReportChangeArrow.none && deltaLabel != null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReportWhatMovedItem &&
          label == other.label &&
          moneyAmountInPaise(amount) == moneyAmountInPaise(other.amount) &&
          formattedAmount == other.formattedAmount &&
          (previousAmount == null
              ? other.previousAmount == null
              : (other.previousAmount != null &&
                  moneyAmountInPaise(previousAmount!) ==
                      moneyAmountInPaise(other.previousAmount!))) &&
          arrow == other.arrow &&
          isGood == other.isGood &&
          deltaLabel == other.deltaLabel &&
          hasData == other.hasData;

  @override
  int get hashCode => Object.hash(
        label,
        moneyAmountInPaise(amount),
        formattedAmount,
        previousAmount == null ? null : moneyAmountInPaise(previousAmount!),
        arrow,
        isGood,
        deltaLabel,
        hasData,
      );
}

/// Three-column `"What moved"` section (`486:14738` & `486:15058`).
@immutable
class ReportWhatMoved {
  final ReportWhatMovedItem loansLeft;
  final ReportWhatMovedItem saved;
  final ReportWhatMovedItem spent;

  const ReportWhatMoved({
    required this.loansLeft,
    required this.saved,
    required this.spent,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReportWhatMoved &&
          loansLeft == other.loansLeft &&
          saved == other.saved &&
          spent == other.spent;

  @override
  int get hashCode => Object.hash(loansLeft, saved, spent);
}

// =============================================================================
// 3. INCOME AND EXPENSES (`V3.3f` item 2; `486:14738`, `486:15058`, `spends.js:387-391`)
// =============================================================================

/// `"Income and expenses"` section with the 3-part bar (`Expenses`, `Saved`,
/// `Left`) and largest-remainder percentages summing to `100%`.
@immutable
class ReportIncomeAndExpenses {
  /// Landed household income in the month (`₹5,50,000` in Oct, `₹5,10,000` in Sep).
  final double income;

  /// Income count subtitle (`"2 salaries · 1 freelance job"`, `"2 salaries"`).
  final String incomeSubtitle;

  /// `spends + bills + loans` (`₹3,37,557` in Oct, `₹3,31,397` in Sep).
  final double expenses;

  /// `"Spends, bills and loans"`.
  final String expensesSubtitle;

  final double spends;
  final double bills;
  final double loans;

  /// Saved in the month (`₹19,000` in Figma; from the savings source, `₹0` with no savings).
  final double saved;

  final bool hasSavedData;

  /// `income − expenses − saved` (`₹1,93,443` in Oct, `₹1,59,603` in Sep;
  /// negative allowed when expenses + saved exceed landed income).
  final double left;

  /// Largest-remainder share (`0..100`) for `Expenses` (`61%` in Oct, `65%` in Sep).
  final int expensesPercent;

  /// Largest-remainder share (`0..100`) for `Saved` (`4%` in Oct & Sep; `0%` in Phase 3).
  final int savedPercent;

  /// Largest-remainder share (`0..100`) for positive `Left` (`35%` in Oct, `31%` in Sep).
  final int leftPercent;

  /// `"Expenses 61%"`.
  final String expensesLegendLabel;

  /// `"Saved 4%"`.
  final String savedLegendLabel;

  /// `"Left ₹1,93,443 · 35%"` (`U+2212` `−` when negative: `"Left −₹2,23,637 · 0%"`).
  final String leftLegendLabel;

  const ReportIncomeAndExpenses({
    required this.income,
    required this.incomeSubtitle,
    required this.expenses,
    required this.expensesSubtitle,
    required this.spends,
    required this.bills,
    required this.loans,
    required this.saved,
    required this.hasSavedData,
    required this.left,
    required this.expensesPercent,
    required this.savedPercent,
    required this.leftPercent,
    required this.expensesLegendLabel,
    required this.savedLegendLabel,
    required this.leftLegendLabel,
  });

  bool get isLeftNegative => moneyAmountInPaise(left) < 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReportIncomeAndExpenses &&
          areSameMoneyAmounts(income, other.income) &&
          incomeSubtitle == other.incomeSubtitle &&
          areSameMoneyAmounts(expenses, other.expenses) &&
          areSameMoneyAmounts(saved, other.saved) &&
          hasSavedData == other.hasSavedData &&
          areSameMoneyAmounts(left, other.left) &&
          expensesPercent == other.expensesPercent &&
          savedPercent == other.savedPercent &&
          leftPercent == other.leftPercent &&
          leftLegendLabel == other.leftLegendLabel;

  @override
  int get hashCode => Object.hash(
        moneyAmountInPaise(income),
        incomeSubtitle,
        moneyAmountInPaise(expenses),
        moneyAmountInPaise(saved),
        hasSavedData,
        moneyAmountInPaise(left),
        expensesPercent,
        savedPercent,
        leftPercent,
        leftLegendLabel,
      );
}

// =============================================================================
// 4. WHERE IT WENT (`V3.3f` item 2; `486:14738`, `486:15058`)
// =============================================================================

/// Extracts the merchant or lead title from a spend [rawTitle] (`"Blinkit, fruits"`
/// -> `"Blinkit"`, `"Namdhari's, the big run"` -> `"Namdhari's"`).
String extractReportMerchantOrTitle(String rawTitle) {
  final beforeComma = rawTitle.split(',').first.trim();
  return beforeComma.replaceAll(RegExp(r'\s+'), ' ');
}

String _normalizeTitleKey(String value) {
  return value
      .toLowerCase()
      .replaceAll(RegExp(r"[’‘`]"), "'")
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// Computes up to two merchants/titles that repeat (`count >= 2`) inside a
/// category's spends, ordered by appearance count descending (ties broken by
/// total spend descending, then alphabetical).
///
/// Returns an empty list when **no** merchant/title appears at least twice so
/// the `"<A> and <B> most"` phrase is omitted cleanly (`V3.3f` item 2).
List<String> computeTopRepeatedCategoryTitles({
  required Iterable<LocalExpense> categorySpends,
  required String categoryLabel,
}) {
  final normCategory = _normalizeTitleKey(categoryLabel);
  final buckets = <String, ({String display, int count, int totalPaise})>{};

  for (final exp in categorySpends) {
    final extracted = extractReportMerchantOrTitle(exp.title);
    if (extracted.isEmpty) continue;
    final key = _normalizeTitleKey(extracted);
    if (key.isEmpty || key == normCategory) continue;
    final paise = spendAmountInPaise(exp.amount);
    final prev = buckets[key];
    if (prev == null) {
      buckets[key] = (display: extracted, count: 1, totalPaise: paise);
    } else {
      buckets[key] = (
        display: prev.display,
        count: prev.count + 1,
        totalPaise: prev.totalPaise + paise,
      );
    }
  }

  final repeated = buckets.entries
      .where((e) => e.value.count >= 2)
      .toList(growable: false)
    ..sort((a, b) {
      final countCmp = b.value.count.compareTo(a.value.count);
      if (countCmp != 0) return countCmp;
      final totalCmp = b.value.totalPaise.compareTo(a.value.totalPaise);
      if (totalCmp != 0) return totalCmp;
      return a.key.compareTo(b.key);
    });

  return List<String>.unmodifiable(
    repeated.take(2).map((e) => e.value.display),
  );
}

/// Single category entry in [ReportWhereItWent], sorted strictly by amount
/// descending (reports never reorder canonical-8 ahead of custom/v2 categories).
@immutable
class ReportCategoryEntry {
  final CategorySpendRow row;

  /// Ratio `row.total / topCategory.total` (`1.0` on [topCategory], `0..1` on
  /// `"THEN"` bars in `486:14738` & `486:15058`).
  final double barFractionOfTop;

  /// Up to two repeating merchants/titles (`count >= 2`), populated on the
  /// biggest category (`empty` when no title repeats).
  final List<String> topRepeatedTitles;

  /// `"Namdhari's and Blinkit most"` / `"Namdhari's most"`, or `null` when no
  /// title repeats.
  final String? mostPhrase;

  /// Complete subtitle for the biggest category (`"22% · 14 spends · ... most"`,
  /// or `"22% · 14 spends"` when [mostPhrase] is `null`).
  final String subtitle;

  ReportCategoryEntry({
    required this.row,
    required this.barFractionOfTop,
    List<String> topRepeatedTitles = const <String>[],
    this.mostPhrase,
    required this.subtitle,
  }) : topRepeatedTitles = List<String>.unmodifiable(topRepeatedTitles);

  String get label => row.label;
  double get total => row.total;
  int get spendCount => row.spendCount;
  int get sharePercent => row.sharePercent;
  Color get color => row.color;
  Color get markColor => row.markColor;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReportCategoryEntry &&
          row == other.row &&
          (barFractionOfTop - other.barFractionOfTop).abs() < 1e-9 &&
          listEquals(topRepeatedTitles, other.topRepeatedTitles) &&
          mostPhrase == other.mostPhrase &&
          subtitle == other.subtitle;

  @override
  int get hashCode => Object.hash(
        row,
        (barFractionOfTop * 1e6).round(),
        Object.hashAll(topRepeatedTitles),
        mostPhrase,
        subtitle,
      );
}

/// `"Where it went"` section (`486:14738` & `486:15058`).
@immutable
class ReportWhereItWent {
  final int categoryCount;

  /// `"8 categories"` / `"1 category"` / `"0 categories"`.
  final String countLabel;

  /// Biggest category (`MOST WENT TO`), or `null` when the month has no spends.
  final ReportCategoryEntry? topCategory;

  /// Remaining categories (`THEN`), sorted strictly by amount descending.
  final List<ReportCategoryEntry> restCategories;

  /// All categories in strict amount-descending report order.
  final List<ReportCategoryEntry> allCategories;

  ReportWhereItWent({
    required this.categoryCount,
    required this.countLabel,
    required this.topCategory,
    required List<ReportCategoryEntry> restCategories,
    required List<ReportCategoryEntry> allCategories,
  })  : restCategories = List<ReportCategoryEntry>.unmodifiable(restCategories),
        allCategories = List<ReportCategoryEntry>.unmodifiable(allCategories);

  bool get hasSpends => categoryCount > 0 && topCategory != null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReportWhereItWent &&
          categoryCount == other.categoryCount &&
          countLabel == other.countLabel &&
          topCategory == other.topCategory &&
          listEquals(restCategories, other.restCategories) &&
          listEquals(allCategories, other.allCategories);

  @override
  int get hashCode => Object.hash(
        categoryCount,
        countLabel,
        topCategory,
        Object.hashAll(restCategories),
      );
}

/// Computes [ReportWhereItWent] sorted strictly by category amount descending
/// (unlike the Spends `Categories` tab, canonical-8 never jumps ahead of a
/// higher-total legacy or custom category; ties break by `spendCount` desc,
/// then `label` case-insensitively).
ReportWhereItWent computeReportWhereItWent({
  required Iterable<LocalExpense> monthSpends,
  required MonthBudget monthBudget,
  Set<String> deletedIds = const <String>{},
}) {
  final buckets = <String, ({
    V3SpendCategory? category,
    String label,
    List<LocalExpense> spends,
    int totalPaise,
  })>{};

  for (final exp in monthSpends) {
    if (deletedIds.contains(exp.id) || !isDayToDaySpend(exp)) continue;
    final canonical = resolveV3SpendCategory(exp.category);
    final label = resolveSpendCategoryLabel(exp.category);
    final key = canonical != null
        ? 'canonical:${canonical.id}'
        : 'legacy:${label.toLowerCase()}';
    final paise = spendAmountInPaise(exp.amount);
    final existing = buckets[key];
    if (existing == null) {
      buckets[key] = (
        category: canonical,
        label: label,
        spends: <LocalExpense>[exp],
        totalPaise: paise,
      );
    } else {
      existing.spends.add(exp);
      buckets[key] = (
        category: existing.category,
        label: existing.label,
        spends: existing.spends,
        totalPaise: existing.totalPaise + paise,
      );
    }
  }

  if (buckets.isEmpty) {
    return ReportWhereItWent(
      categoryCount: 0,
      countLabel: '0 categories',
      topCategory: null,
      restCategories: const <ReportCategoryEntry>[],
      allCategories: const <ReportCategoryEntry>[],
    );
  }

  final sorted = buckets.values.toList()
    ..sort((a, b) {
      final amtCmp = b.totalPaise.compareTo(a.totalPaise);
      if (amtCmp != 0) return amtCmp;
      final cntCmp = b.spends.length.compareTo(a.spends.length);
      if (cntCmp != 0) return cntCmp;
      final lowerCmp = a.label.toLowerCase().compareTo(b.label.toLowerCase());
      if (lowerCmp != 0) return lowerCmp;
      return a.label.compareTo(b.label);
    });

  final shares = largestRemainderShares(
    sorted.map((b) => b.totalPaise).toList(growable: false),
  );
  final topPaise = sorted.first.totalPaise;

  final entries = <ReportCategoryEntry>[];
  for (var i = 0; i < sorted.length; i++) {
    final item = sorted[i];
    final totalRupees = item.totalPaise / 100.0;
    final catBudget = lookupCategoryBudget(
      monthBudget,
      category: item.category,
      rawLabel: item.label,
    );
    double? left;
    double? overAmount;
    var isOver = false;
    if (catBudget != null && catBudget > 0.0) {
      final leftPaise = spendAmountInPaise(catBudget) - item.totalPaise;
      left = leftPaise / 100.0;
      isOver = leftPaise < 0;
      overAmount = isOver ? (-leftPaise) / 100.0 : null;
    }

    final row = CategorySpendRow(
      category: item.category,
      label: item.label,
      spendCount: item.spends.length,
      total: totalRupees,
      sharePercent: shares[i],
      budget: catBudget,
      left: left,
      overAmount: overAmount,
      isOverBudget: isOver,
    );

    final repeated = i == 0
        ? computeTopRepeatedCategoryTitles(
            categorySpends: item.spends,
            categoryLabel: item.label,
          )
        : const <String>[];
    final String? mostPhrase;
    if (repeated.length >= 2) {
      mostPhrase = '${repeated[0]} and ${repeated[1]} most';
    } else if (repeated.length == 1) {
      mostPhrase = '${repeated[0]} most';
    } else {
      mostPhrase = null;
    }

    final countText =
        '${row.spendCount} ${row.spendCount == 1 ? 'spend' : 'spends'}';
    final sub = mostPhrase != null
        ? '${row.sharePercent}% · $countText · $mostPhrase'
        : '${row.sharePercent}% · $countText';
    final barFrac = topPaise > 0
        ? (item.totalPaise / topPaise).clamp(0.0, 1.0)
        : 0.0;

    entries.add(
      ReportCategoryEntry(
        row: row,
        barFractionOfTop: barFrac,
        topRepeatedTitles: repeated,
        mostPhrase: mostPhrase,
        subtitle: sub,
      ),
    );
  }

  final n = entries.length;
  return ReportWhereItWent(
    categoryCount: n,
    countLabel: '$n ${n == 1 ? 'category' : 'categories'}',
    topCategory: entries.first,
    restCategories: entries.skip(1).toList(growable: false),
    allCategories: entries,
  );
}

// =============================================================================
// 5. BIGGEST SPENDS (`V3.3f` item 2 & POA decision 9: top 3, NO "Worth it?")
// =============================================================================

/// Single numbered item (`01`, `02`, `03`) in [ReportBiggestSpends].
///
/// Per POA decision 9 (`PROMPTS-V3-PHASE3.md` line 23 & `V3.3f` item 2), reports
/// drop `"Worth it? / Not really"` chips and the `"Next month's budget idea uses
/// your answers."` line completely.
@immutable
class ReportBiggestSpendItem {
  final int rank;
  final String rankLabel;
  final LocalExpense expense;
  final String title;
  final double amount;
  final String categoryLabel;
  final Color categoryColor;
  final Color categoryMarkColor;
  final String dateLabel;
  final String whoLabel;

  const ReportBiggestSpendItem({
    required this.rank,
    required this.rankLabel,
    required this.expense,
    required this.title,
    required this.amount,
    required this.categoryLabel,
    required this.categoryColor,
    required this.categoryMarkColor,
    required this.dateLabel,
    required this.whoLabel,
  });

  String get subtitle => '$categoryLabel · $dateLabel · $whoLabel';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReportBiggestSpendItem &&
          rank == other.rank &&
          expense.id == other.expense.id &&
          title == other.title &&
          spendAmountInPaise(amount) == spendAmountInPaise(other.amount) &&
          categoryLabel == other.categoryLabel &&
          dateLabel == other.dateLabel &&
          whoLabel == other.whoLabel;

  @override
  int get hashCode => Object.hash(
        rank,
        expense.id,
        title,
        spendAmountInPaise(amount),
        categoryLabel,
        dateLabel,
        whoLabel,
      );
}

/// Top-three spends section for a monthly report (`V3.3f` item 2).
@immutable
class ReportBiggestSpends {
  final List<ReportBiggestSpendItem> items;
  final double topThreeTotal;
  final double monthTotal;
  final int topThreeSharePercent;
  final String shareLabel;

  ReportBiggestSpends({
    required List<ReportBiggestSpendItem> items,
    required this.topThreeTotal,
    required this.monthTotal,
    required this.topThreeSharePercent,
    required this.shareLabel,
  }) : items = List<ReportBiggestSpendItem>.unmodifiable(items);

  bool get isEmpty => items.isEmpty;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReportBiggestSpends &&
          listEquals(items, other.items) &&
          spendAmountInPaise(topThreeTotal) ==
              spendAmountInPaise(other.topThreeTotal) &&
          spendAmountInPaise(monthTotal) ==
              spendAmountInPaise(other.monthTotal) &&
          topThreeSharePercent == other.topThreeSharePercent;

  @override
  int get hashCode => Object.hash(
        Object.hashAll(items),
        spendAmountInPaise(topThreeTotal),
        spendAmountInPaise(monthTotal),
        topThreeSharePercent,
      );
}

// =============================================================================
// 6. OVER BUDGET / BUDGETS HELD (`V3.3f` item 2; `486:14738`, `486:15058`)
// =============================================================================

/// Display mode of [ReportCategoryBudgetsSection].
enum ReportCategoryBudgetsKind {
  none,
  overBudget,
  budgetsHeld,
}

/// Single category budget status row in `Over budget` (`486:14738`) or
/// `Budgets` (`All N held`, `486:15058`).
@immutable
class ReportCategoryBudgetItem {
  final V3SpendCategory? category;
  final String label;
  final double spent;
  final double budget;
  final bool isOverBudget;

  /// Positive `spent − budget` when [isOverBudget], else `0.0`.
  final double overBy;

  /// Non-negative `budget − spent` when `!isOverBudget`, else `0.0`.
  final double left;

  /// `"₹3,850 over"` (`burnt`) or `"₹100 left"` (`good`).
  final String statusLabel;

  /// `"₹7,850 of ₹4,000"` (`486:14738`) or `"₹5,900 of ₹6,000"` (`486:15058`).
  final String progressLabel;

  /// Left (`mid`) segment width fraction (`budget / spent` when over,
  /// `spent / budget` when held).
  final double baseBarFraction;

  /// Right (`burnt` when over, `good` when held) segment width fraction.
  final double tailBarFraction;

  const ReportCategoryBudgetItem({
    required this.category,
    required this.label,
    required this.spent,
    required this.budget,
    required this.isOverBudget,
    required this.overBy,
    required this.left,
    required this.statusLabel,
    required this.progressLabel,
    required this.baseBarFraction,
    required this.tailBarFraction,
  });

  double get spendToBudgetRatio =>
      spendAmountInPaise(budget) > 0
          ? spendAmountInPaise(spent) / spendAmountInPaise(budget)
          : 0.0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReportCategoryBudgetItem &&
          category == other.category &&
          label == other.label &&
          spendAmountInPaise(spent) == spendAmountInPaise(other.spent) &&
          spendAmountInPaise(budget) == spendAmountInPaise(other.budget) &&
          isOverBudget == other.isOverBudget &&
          statusLabel == other.statusLabel &&
          progressLabel == other.progressLabel;

  @override
  int get hashCode => Object.hash(
        category,
        label,
        spendAmountInPaise(spent),
        spendAmountInPaise(budget),
        isOverBudget,
        statusLabel,
        progressLabel,
      );
}

/// `"Over budget"` (`486:14738`) or `"Budgets"` (`"All 5 held"`, `486:15058`)
/// section on a monthly report.
@immutable
class ReportCategoryBudgetsSection {
  final ReportCategoryBudgetsKind kind;

  /// `"Over budget"`, `"Budgets"`, or `""` when [ReportCategoryBudgetsKind.none].
  final String title;

  /// `"3 categories"` / `"1 category"` when [ReportCategoryBudgetsKind.overBudget];
  /// `"All 5 held"` / `"1 held"` when [ReportCategoryBudgetsKind.budgetsHeld].
  final String countLabel;

  /// Displayed rows: all over-budget categories (sorted by `overBy` desc) when
  /// [ReportCategoryBudgetsKind.overBudget], or up to the 3 closest-to-limit
  /// held categories (sorted by `left` asc, matching `486:15058` & `spends.js:376`)
  /// when [ReportCategoryBudgetsKind.budgetsHeld].
  final List<ReportCategoryBudgetItem> rows;

  /// Full list of all budgeted category items (over + held) for callers/tests.
  final List<ReportCategoryBudgetItem> allBudgetedItems;

  ReportCategoryBudgetsSection({
    required this.kind,
    required this.title,
    required this.countLabel,
    required List<ReportCategoryBudgetItem> rows,
    required List<ReportCategoryBudgetItem> allBudgetedItems,
  })  : rows = List<ReportCategoryBudgetItem>.unmodifiable(rows),
        allBudgetedItems =
            List<ReportCategoryBudgetItem>.unmodifiable(allBudgetedItems);

  bool get hasSection => kind != ReportCategoryBudgetsKind.none && rows.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReportCategoryBudgetsSection &&
          kind == other.kind &&
          title == other.title &&
          countLabel == other.countLabel &&
          listEquals(rows, other.rows) &&
          listEquals(allBudgetedItems, other.allBudgetedItems);

  @override
  int get hashCode => Object.hash(
        kind,
        title,
        countLabel,
        Object.hashAll(rows),
        Object.hashAll(allBudgetedItems),
      );
}

// =============================================================================
// 7. NEXT-MONTH SUGGESTION & LEFT-OVER CARD (`V3.3f` item 2)
// =============================================================================

/// Next-month category budget suggestion card (`486:14738` `"FOR NOVEMBER"`).
///
/// Computed from the **inferred** Phase 3 decision rule (`PROMPTS-V3-PHASE3.md`
/// line 24):
/// - Pick the budgeted category with the highest `spent / budget` ratio strictly
///   above `1.25`.
/// - Suggest `roundHalfUp(((budget + spent) / 2) / 500) * 500` (`7,850` and
///   `4,000` -> `5,925` -> `₹6,000`).
@immutable
class ReportNextMonthSuggestion {
  final String targetMonth;
  final String targetMonthName;
  final V3SpendCategory? category;
  final String categoryLabel;
  final double currentCategoryBudget;
  final double categorySpent;
  final double spendToBudgetRatio;
  final double suggestedCategoryBudget;

  /// Suggested overall monthly budget when raising only [categoryLabel] and
  /// keeping everything else as is (`currentTotalBudget + delta`), or `null`
  /// when no overall monthly total budget was set.
  final double? suggestedTotalBudget;

  /// Updated per-category budget map for [targetMonth] with [categoryLabel] set
  /// to [suggestedCategoryBudget].
  final Map<String, double> suggestedCategories;

  /// `"FOR NOVEMBER"`.
  final String eyebrow;

  /// `"Eating out was nearly twice its budget."` (`1.8 < ratio < 2.25`) or
  /// `"<Category> was over its budget."` (`spends.js:401`).
  final String headline;

  /// `"Cove suggests ₹6,000 for it in November. Everything else can stay as it is."`.
  final String body;

  /// `"Set November budget"`.
  final String primaryCtaLabel;

  /// `"Keep it as is"`.
  final String secondaryCtaLabel;

  /// Always `true` (`PROMPTS-V3-PHASE3.md` line 24 & `V3.3f` item 2: rule was
  /// inferred because `01-spec/` has no formula and `spends.js:401`'s `0.76 * sp`
  /// demo expression suggests below the existing budget whenever `sp/cb < 1.316`).
  final bool isRuleInferred;

  ReportNextMonthSuggestion({
    required this.targetMonth,
    required this.targetMonthName,
    required this.category,
    required this.categoryLabel,
    required this.currentCategoryBudget,
    required this.categorySpent,
    required this.spendToBudgetRatio,
    required this.suggestedCategoryBudget,
    required this.suggestedTotalBudget,
    required Map<String, double> suggestedCategories,
    required this.eyebrow,
    required this.headline,
    required this.body,
    required this.primaryCtaLabel,
    required this.secondaryCtaLabel,
    this.isRuleInferred = true,
  }) : suggestedCategories =
            Map<String, double>.unmodifiable(suggestedCategories);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReportNextMonthSuggestion &&
          targetMonth == other.targetMonth &&
          category == other.category &&
          categoryLabel == other.categoryLabel &&
          spendAmountInPaise(currentCategoryBudget) ==
              spendAmountInPaise(other.currentCategoryBudget) &&
          spendAmountInPaise(categorySpent) ==
              spendAmountInPaise(other.categorySpent) &&
          spendAmountInPaise(suggestedCategoryBudget) ==
              spendAmountInPaise(other.suggestedCategoryBudget) &&
          (suggestedTotalBudget == null
              ? other.suggestedTotalBudget == null
              : (other.suggestedTotalBudget != null &&
                  spendAmountInPaise(suggestedTotalBudget!) ==
                      spendAmountInPaise(other.suggestedTotalBudget!))) &&
          mapEquals(suggestedCategories, other.suggestedCategories) &&
          eyebrow == other.eyebrow &&
          headline == other.headline &&
          body == other.body &&
          isRuleInferred == other.isRuleInferred;

  @override
  int get hashCode => Object.hash(
        targetMonth,
        category,
        categoryLabel,
        spendAmountInPaise(currentCategoryBudget),
        spendAmountInPaise(categorySpent),
        spendAmountInPaise(suggestedCategoryBudget),
        eyebrow,
        headline,
        body,
        isRuleInferred,
      );
}

/// Left-over budget card model (`486:15058` `"FROM SEPTEMBER · ₹3,820 left over."`).
///
/// Per `V3.3f` item 2, the report model always computes and returns [amount];
/// [isVisible] is `true` only when at least one savings goal exists (`V3.6i`
/// item 3). [body] names the first goal; the report sheet re-words it with
/// [bodyForGoal] for the goal the person picks (emergency fund first).
@immutable
class ReportLeftOverCardData {
  final double amount;
  final String eyebrow;
  final String title;
  final String body;
  final String primaryCtaLabel;
  final String secondaryCtaLabel;
  final bool isVisible;

  const ReportLeftOverCardData({
    required this.amount,
    required this.eyebrow,
    required this.title,
    required this.body,
    required this.primaryCtaLabel,
    required this.secondaryCtaLabel,
    required this.isVisible,
  });

  /// `"Put it into <goal> before it blends into the next month."` (`486:15058`).
  static String bodyForGoal(String goalName) =>
      'Put it into ${goalName.trim()} before it blends into the next month.';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReportLeftOverCardData &&
          spendAmountInPaise(amount) == spendAmountInPaise(other.amount) &&
          eyebrow == other.eyebrow &&
          title == other.title &&
          body == other.body &&
          isVisible == other.isVisible;

  @override
  int get hashCode => Object.hash(
        spendAmountInPaise(amount),
        eyebrow,
        title,
        body,
        isVisible,
      );
}

// =============================================================================
// 8. MONEY DATE (`V3.3f` item 2; `486:14738`, `486:15058`, `wave1.js:460-462`)
// =============================================================================

/// Per-person seen status in the `"Money date"` section.
@immutable
class ReportMoneyDatePerson {
  final String? userId;
  final String label;
  final bool isViewer;
  final bool hasSeen;
  final DateTime? seenAt;

  /// Inline badge text next to the person's name (`"Seen"` when [hasSeen];
  /// `null` for an unseen viewer above the `"Mark as seen"` button, and
  /// `"Not yet"` for an unseen partner — matching `486:14738` & `wave1.js:461`).
  final String? badgeLabel;

  /// Combined status phrase (`"You"` / `"You: Seen"`, `"Ancy: Not yet"` / `"Ancy: Seen"`).
  final String summaryLabel;

  const ReportMoneyDatePerson({
    required this.userId,
    required this.label,
    required this.isViewer,
    required this.hasSeen,
    required this.seenAt,
    required this.badgeLabel,
    required this.summaryLabel,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReportMoneyDatePerson &&
          userId == other.userId &&
          label == other.label &&
          isViewer == other.isViewer &&
          hasSeen == other.hasSeen &&
          badgeLabel == other.badgeLabel &&
          summaryLabel == other.summaryLabel;

  @override
  int get hashCode => Object.hash(
        userId,
        label,
        isViewer,
        hasSeen,
        badgeLabel,
        summaryLabel,
      );
}

/// `"Money date"` section at the foot of a monthly report (`486:14738` & `486:15058`).
@immutable
class ReportMoneyDateStatus {
  final String title;
  final String subtitle;
  final ReportMoneyDatePerson viewer;
  final ReportMoneyDatePerson? partner;
  final bool canViewerMarkSeen;
  final bool bothSeen;
  final String ctaLabel;
  final String? afterViewerSeenFootnote;

  const ReportMoneyDateStatus({
    required this.title,
    required this.subtitle,
    required this.viewer,
    required this.partner,
    required this.canViewerMarkSeen,
    required this.bothSeen,
    required this.ctaLabel,
    required this.afterViewerSeenFootnote,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReportMoneyDateStatus &&
          title == other.title &&
          subtitle == other.subtitle &&
          viewer == other.viewer &&
          partner == other.partner &&
          canViewerMarkSeen == other.canViewerMarkSeen &&
          bothSeen == other.bothSeen &&
          afterViewerSeenFootnote == other.afterViewerSeenFootnote;

  @override
  int get hashCode => Object.hash(
        title,
        subtitle,
        viewer,
        partner,
        canViewerMarkSeen,
        bothSeen,
        afterViewerSeenFootnote,
      );
}

// =============================================================================
// 9. COMPLETE MONTHLY REPORT MODEL & `reportFor(month)` (`V3.3f` item 2)
// =============================================================================

/// Complete computed model for a `'YYYY-MM'` monthly report (`V3.3f` item 2).
///
/// Never stored in SQLite — always derived purely from `V3.2b` spend maths,
/// `V3.3b` income/overview/pay-plan maths, `V3.2a` `LocalBudgetMonths`, and
/// `LocalMoneyDateMarks`.
@immutable
class MonthReport {
  final String month;
  final ReportHeader header;
  final ReportWhatMoved whatMoved;
  final ReportIncomeAndExpenses incomeAndExpenses;
  final WhoSpentSummary whoSpent;
  final ReportWhereItWent whereItWent;
  final ReportBiggestSpends biggestSpends;
  final ReportCategoryBudgetsSection categoryBudgets;
  final ReportNextMonthSuggestion? nextMonthSuggestion;

  /// Non-negative left-over rupee amount `max(0, budget − spent)` when the
  /// month held its budget (`₹3,820` in September `486:15058`; `0.0` otherwise).
  final double leftOverAmount;

  /// Optional goals-gated `"₹X left over."` card (`isVisible == hasGoals`).
  final ReportLeftOverCardData? leftOverCard;

  final ReportMoneyDateStatus moneyDate;

  const MonthReport({
    required this.month,
    required this.header,
    required this.whatMoved,
    required this.incomeAndExpenses,
    required this.whoSpent,
    required this.whereItWent,
    required this.biggestSpends,
    required this.categoryBudgets,
    required this.nextMonthSuggestion,
    required this.leftOverAmount,
    required this.leftOverCard,
    required this.moneyDate,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MonthReport &&
          month == other.month &&
          header == other.header &&
          whatMoved == other.whatMoved &&
          incomeAndExpenses == other.incomeAndExpenses &&
          whoSpent == other.whoSpent &&
          whereItWent == other.whereItWent &&
          biggestSpends == other.biggestSpends &&
          categoryBudgets == other.categoryBudgets &&
          nextMonthSuggestion == other.nextMonthSuggestion &&
          spendAmountInPaise(leftOverAmount) ==
              spendAmountInPaise(other.leftOverAmount) &&
          leftOverCard == other.leftOverCard &&
          moneyDate == other.moneyDate;

  @override
  int get hashCode => Object.hashAll(<Object?>[
        month,
        header,
        whatMoved,
        incomeAndExpenses,
        whoSpent,
        whereItWent,
        biggestSpends,
        categoryBudgets,
        nextMonthSuggestion,
        spendAmountInPaise(leftOverAmount),
        leftOverCard,
        moneyDate,
      ]);
}

bool _doesMonthHaveHouseholdData({
  required String month,
  required DateTime now,
  required List<LocalExpense> allExpenses,
  required List<LocalBudgetMonth> budgetRows,
  required List<LocalIncome> incomes,
  required List<LocalIncomeAmount> incomeAmounts,
  required List<LocalIncomeReceipt> incomeReceipts,
  required List<LocalSubscription> subscriptions,
  DateTime? homeCreatedAt,
  Duration? timeZoneOffset,
  Set<String> deletedExpenseIds = const <String>{},
}) {
  final spends = filterMonthDayToDaySpends(
    expenses: allExpenses,
    month: month,
    now: now,
    timeZoneOffset: timeZoneOffset,
    deletedIds: deletedExpenseIds,
  );
  if (spends.isNotEmpty) return true;

  final hasExplicitBudgetOnOrBefore = budgetRows.any(
    (r) =>
        isValidBudgetMonthKey(r.month) &&
        r.month.compareTo(month) <= 0 &&
        (normalizeBudgetTotal(r.total) != null ||
            decodeBudgetCategoryMap(r.categoryJson).isNotEmpty),
  );
  if (hasExplicitBudgetOnOrBefore) return true;

  for (final inc in incomes) {
    final res = resolveIncomeStatusForMonth(
      income: inc,
      month: month,
      today: now,
      amounts: incomeAmounts,
      receipts: incomeReceipts,
    );
    if (res.isActive && !res.isSkipped) return true;
  }

  if (subscriptions.isNotEmpty) {
    final parsed = parseSpendMonthKey(month);
    final nextMonthStart = DateTime(parsed.year, parsed.month + 1, 1);
    final hasSubBeforeMonthEnd = subscriptions.any(
      (s) => s.isActive && s.createdAt.toLocal().isBefore(nextMonthStart),
    );
    if (hasSubBeforeMonthEnd) {
      if (homeCreatedAt == null) return true;
      final createdZoned = _alignReportDate(
        homeCreatedAt,
        referenceNow: now,
        timeZoneOffset: timeZoneOffset,
      );
      final createdMonthKey = formatBudgetMonthKey(createdZoned);
      if (createdMonthKey.compareTo(month) <= 0) {
        return true;
      }
    }
  }

  return false;
}

ReportCategoryBudgetsSection _computeReportCategoryBudgets({
  required MonthBudget monthBudget,
  required Iterable<LocalExpense> monthSpends,
  Set<String> deletedIds = const <String>{},
}) {
  if (monthBudget.categories.isEmpty) {
    return ReportCategoryBudgetsSection(
      kind: ReportCategoryBudgetsKind.none,
      title: '',
      countLabel: '',
      rows: const <ReportCategoryBudgetItem>[],
      allBudgetedItems: const <ReportCategoryBudgetItem>[],
    );
  }

  // Sum spends by canonical/cleaned category key.
  final spendPaiseByBucket = <String, int>{};
  for (final exp in monthSpends) {
    if (deletedIds.contains(exp.id) || !isDayToDaySpend(exp)) continue;
    final canonical = resolveV3SpendCategory(exp.category);
    final label = resolveSpendCategoryLabel(exp.category);
    final key = canonical != null
        ? 'canonical:${canonical.id}'
        : 'legacy:${label.toLowerCase()}';
    spendPaiseByBucket[key] =
        (spendPaiseByBucket[key] ?? 0) + spendAmountInPaise(exp.amount);
  }

  final budgetedByBucket = <String, ({
    V3SpendCategory? category,
    String label,
    int budgetPaise,
  })>{};

  for (final entry in monthBudget.categories.entries) {
    final bPaise = spendAmountInPaise(entry.value);
    if (bPaise <= 0) continue;
    final canonical = resolveV3SpendCategory(entry.key);
    final label = canonical?.label ?? resolveSpendCategoryLabel(entry.key);
    final key = canonical != null
        ? 'canonical:${canonical.id}'
        : 'legacy:${label.toLowerCase()}';
    budgetedByBucket[key] = (
      category: canonical,
      label: label,
      budgetPaise: bPaise,
    );
  }

  if (budgetedByBucket.isEmpty) {
    return ReportCategoryBudgetsSection(
      kind: ReportCategoryBudgetsKind.none,
      title: '',
      countLabel: '',
      rows: const <ReportCategoryBudgetItem>[],
      allBudgetedItems: const <ReportCategoryBudgetItem>[],
    );
  }

  final overItems = <ReportCategoryBudgetItem>[];
  final heldItems = <ReportCategoryBudgetItem>[];

  for (final entry in budgetedByBucket.entries) {
    final info = entry.value;
    final spentPaise = spendPaiseByBucket[entry.key] ?? 0;
    final budgetPaise = info.budgetPaise;
    final spentRupees = spentPaise / 100.0;
    final budgetRupees = budgetPaise / 100.0;

    if (spentPaise > budgetPaise) {
      final overPaise = spentPaise - budgetPaise;
      final overRupees = overPaise / 100.0;
      final baseFrac = (budgetPaise / spentPaise).clamp(0.0, 1.0);
      overItems.add(
        ReportCategoryBudgetItem(
          category: info.category,
          label: info.label,
          spent: spentRupees,
          budget: budgetRupees,
          isOverBudget: true,
          overBy: overRupees,
          left: 0.0,
          statusLabel: '₹${formatCoveAmount(overRupees)} over',
          progressLabel:
              '₹${formatCoveAmount(spentRupees)} of ₹${formatCoveAmount(budgetRupees)}',
          baseBarFraction: baseFrac,
          tailBarFraction: (1.0 - baseFrac).clamp(0.0, 1.0),
        ),
      );
    } else {
      final leftPaise = budgetPaise - spentPaise;
      final leftRupees = leftPaise / 100.0;
      final baseFrac = (spentPaise / budgetPaise).clamp(0.0, 1.0);
      heldItems.add(
        ReportCategoryBudgetItem(
          category: info.category,
          label: info.label,
          spent: spentRupees,
          budget: budgetRupees,
          isOverBudget: false,
          overBy: 0.0,
          left: leftRupees,
          statusLabel: '₹${formatCoveAmount(leftRupees)} left',
          progressLabel:
              '₹${formatCoveAmount(spentRupees)} of ₹${formatCoveAmount(budgetRupees)}',
          baseBarFraction: baseFrac,
          tailBarFraction: (1.0 - baseFrac).clamp(0.0, 1.0),
        ),
      );
    }
  }

  overItems.sort((a, b) {
    final overCmp =
        spendAmountInPaise(b.overBy).compareTo(spendAmountInPaise(a.overBy));
    if (overCmp != 0) return overCmp;
    final spCmp =
        spendAmountInPaise(b.spent).compareTo(spendAmountInPaise(a.spent));
    if (spCmp != 0) return spCmp;
    return a.label.toLowerCase().compareTo(b.label.toLowerCase());
  });

  heldItems.sort((a, b) {
    final leftCmp =
        spendAmountInPaise(a.left).compareTo(spendAmountInPaise(b.left));
    if (leftCmp != 0) return leftCmp;
    final spCmp =
        spendAmountInPaise(b.spent).compareTo(spendAmountInPaise(a.spent));
    if (spCmp != 0) return spCmp;
    return a.label.toLowerCase().compareTo(b.label.toLowerCase());
  });

  final allBudgeted = <ReportCategoryBudgetItem>[...overItems, ...heldItems];

  if (overItems.isNotEmpty) {
    final n = overItems.length;
    return ReportCategoryBudgetsSection(
      kind: ReportCategoryBudgetsKind.overBudget,
      title: 'Over budget',
      countLabel: '$n ${n == 1 ? 'category' : 'categories'}',
      rows: overItems,
      allBudgetedItems: allBudgeted,
    );
  }

  final totalHeld = heldItems.length;
  return ReportCategoryBudgetsSection(
    kind: ReportCategoryBudgetsKind.budgetsHeld,
    title: 'Budgets',
    countLabel: totalHeld == 1 ? '1 held' : 'All $totalHeld held',
    rows: heldItems.take(3).toList(growable: false),
    allBudgetedItems: allBudgeted,
  );
}

ReportNextMonthSuggestion? _computeInferredNextMonthSuggestion({
  required String month,
  required MonthBudget monthBudget,
  required bool isMonthBudgetHeld,
  required List<ReportCategoryBudgetItem> allBudgetedItems,
}) {
  // When the month held its overall budget (e.g. September `486:15058`), the
  // end-of-report slot belongs to the left-over summary rather than an
  // over-budget adjustment card.
  if (isMonthBudgetHeld || allBudgetedItems.isEmpty) {
    return null;
  }

  // Filter strictly to `spent / budget > 1.25` (`spentPaise * 4 > budgetPaise * 5`).
  final candidates = allBudgetedItems.where((item) {
    final spPaise = spendAmountInPaise(item.spent);
    final cbPaise = spendAmountInPaise(item.budget);
    return cbPaise > 0 && spPaise * 4 > cbPaise * 5;
  }).toList(growable: false);

  if (candidates.isEmpty) {
    return null;
  }

  candidates.sort((a, b) {
    final aSp = spendAmountInPaise(a.spent);
    final aCb = spendAmountInPaise(a.budget);
    final bSp = spendAmountInPaise(b.spent);
    final bCb = spendAmountInPaise(b.budget);
    // Exact rational comparison of `bSp / bCb` vs `aSp / aCb`.
    final ratioCmp = (bSp * aCb).compareTo(aSp * bCb);
    if (ratioCmp != 0) return ratioCmp;
    final overCmp = (bSp - bCb).compareTo(aSp - aCb);
    if (overCmp != 0) return overCmp;
    final spCmp = bSp.compareTo(aSp);
    if (spCmp != 0) return spCmp;
    return a.label.toLowerCase().compareTo(b.label.toLowerCase());
  });

  final winner = candidates.first;
  final spPaise = spendAmountInPaise(winner.spent);
  final cbPaise = spendAmountInPaise(winner.budget);
  final ratio = spPaise / cbPaise;
  final avgRupees = (cbPaise + spPaise) / 200.0;
  final roundedSteps = math.max(
    1,
    roundSpendHalfUp(avgRupees / kInferredSuggestionRoundStepRupees),
  );
  final suggestedCatBudget =
      (roundedSteps * kInferredSuggestionRoundStepRupees).toDouble();

  final nextMonth = nextReportMonthKey(month);
  final nextMonthName = fullSpendMonthName(parseSpendMonthKey(nextMonth).month);

  final currentTotal = monthBudget.effectiveTotal;
  final double? suggestedTotal;
  if (currentTotal != null) {
    final deltaPaise =
        spendAmountInPaise(suggestedCatBudget) - spendAmountInPaise(winner.budget);
    suggestedTotal =
        math.max(0, spendAmountInPaise(currentTotal) + deltaPaise) / 100.0;
  } else {
    suggestedTotal = null;
  }

  final updatedCats = <String, double>{...monthBudget.categories};
  String? matchedKey;
  for (final k in updatedCats.keys) {
    if ((winner.category != null &&
            resolveV3SpendCategory(k) == winner.category) ||
        k.trim().toLowerCase() == winner.label.toLowerCase()) {
      matchedKey = k;
      break;
    }
  }
  updatedCats[matchedKey ?? (winner.category?.label ?? winner.label)] =
      suggestedCatBudget;

  final isNearlyTwice = ratio > 1.8 && ratio < 2.25;
  final headline = isNearlyTwice
      ? '${winner.label} was nearly twice its budget.'
      : '${winner.label} was over its budget.';

  return ReportNextMonthSuggestion(
    targetMonth: nextMonth,
    targetMonthName: nextMonthName,
    category: winner.category,
    categoryLabel: winner.label,
    currentCategoryBudget: winner.budget,
    categorySpent: winner.spent,
    spendToBudgetRatio: ratio,
    suggestedCategoryBudget: suggestedCatBudget,
    suggestedTotalBudget: suggestedTotal,
    suggestedCategories: encodeBudgetCategoryMap(updatedCats) == '{}'
        ? const <String, double>{}
        : decodeBudgetCategoryMap(encodeBudgetCategoryMap(updatedCats)),
    eyebrow: 'FOR ${nextMonthName.toUpperCase()}',
    headline: headline,
    body:
        'Cove suggests ₹${formatCoveAmount(suggestedCatBudget)} for it in '
        '$nextMonthName. Everything else can stay as it is.',
    primaryCtaLabel: 'Set $nextMonthName budget',
    secondaryCtaLabel: 'Keep it as is',
    isRuleInferred: true,
  );
}

ReportMoneyDateStatus _computeMoneyDateStatus({
  required String month,
  required Iterable<LocalMoneyDateMark> marks,
  required String? currentUserId,
  required String? partnerUserId,
  required String viewerLabel,
  required String partnerLabel,
  required bool hasPartner,
}) {
  final cleanPartnerLabel =
      partnerLabel.trim().isNotEmpty ? partnerLabel.trim() : kYourPartner;

  LocalMoneyDateMark? viewerMark;
  LocalMoneyDateMark? partnerMark;

  for (final m in marks) {
    if (m.month != month) continue;
    final uid = m.userId.trim();
    if (uid.isEmpty) continue;
    final isViewerMatch = (currentUserId != null &&
            currentUserId.isNotEmpty &&
            uid == currentUserId) ||
        (currentUserId == null &&
            (uid == 'local_user' || uid.toLowerCase() == 'you'));
    if (isViewerMatch) {
      if (viewerMark == null || m.seenAt.isAfter(viewerMark.seenAt)) {
        viewerMark = m;
      }
    } else if (partnerUserId != null && partnerUserId.isNotEmpty) {
      if (uid == partnerUserId &&
          (partnerMark == null || m.seenAt.isAfter(partnerMark.seenAt))) {
        partnerMark = m;
      }
    } else if (partnerMark == null || m.seenAt.isAfter(partnerMark.seenAt)) {
      partnerMark = m;
    }
  }

  final viewerSeen = viewerMark != null;
  final viewerPerson = ReportMoneyDatePerson(
    userId: currentUserId,
    label: viewerLabel,
    isViewer: true,
    hasSeen: viewerSeen,
    seenAt: viewerMark?.seenAt,
    badgeLabel: viewerSeen ? 'Seen' : null,
    summaryLabel: viewerSeen ? '$viewerLabel: Seen' : viewerLabel,
  );

  final showPartner = hasPartner || partnerMark != null;
  final partnerSeen = partnerMark != null;
  final partnerPerson = showPartner
      ? ReportMoneyDatePerson(
          userId: partnerUserId ?? partnerMark?.userId,
          label: cleanPartnerLabel,
          isViewer: false,
          hasSeen: partnerSeen,
          seenAt: partnerMark?.seenAt,
          badgeLabel: partnerSeen ? 'Seen' : 'Not yet',
          summaryLabel: partnerSeen
              ? '$cleanPartnerLabel: Seen'
              : '$cleanPartnerLabel: Not yet',
        )
      : null;

  final bothSeen = viewerSeen && (partnerPerson == null || partnerPerson.hasSeen);

  // For October report (`2026-10`, opened on `1 Nov`), the next money date is
  // `1 Dec` (`month + 2` calendar months, `wave1.js:462`).
  final parsed = parseSpendMonthKey(month);
  final nextMoneyDate = DateTime.utc(parsed.year, parsed.month + 2, 1);
  final nextMoneyDateStr =
      '1 ${shortSpendMonthName(nextMoneyDate.month)}';

  String? footnote;
  if (viewerSeen) {
    if (partnerPerson != null && !partnerPerson.hasSeen) {
      footnote =
          'Cove nudges $cleanPartnerLabel tonight. Next money date: $nextMoneyDateStr.';
    } else {
      footnote = 'Next money date: $nextMoneyDateStr.';
    }
  }

  return ReportMoneyDateStatus(
    title: 'Money date',
    subtitle: 'Ten minutes, both of you',
    viewer: viewerPerson,
    partner: partnerPerson,
    canViewerMarkSeen: !viewerSeen,
    bothSeen: bothSeen,
    ctaLabel: 'Mark as seen',
    afterViewerSeenFootnote: footnote,
  );
}

/// Pure monthly report computation (`V3.3f` item 2): returns everything the
/// report sheet renders for `'YYYY-MM'` [month], derived from `V3.2b`, `V3.3b`,
/// `LocalBudgetMonths`, and `LocalMoneyDateMarks` (never stored).
MonthReport reportFor({
  required String month,
  required DateTime now,
  Iterable<LocalExpense> expenses = const <LocalExpense>[],
  Iterable<LocalBudgetMonth> budgetRows = const <LocalBudgetMonth>[],
  double? legacyMonthlyBudget,
  Iterable<LocalIncome> incomes = const <LocalIncome>[],
  Iterable<LocalIncomeAmount> incomeAmounts = const <LocalIncomeAmount>[],
  Iterable<LocalIncomeReceipt> incomeReceipts = const <LocalIncomeReceipt>[],
  MoneyBillsSource? billsSource,
  MoneyLoansSource? loansSource,
  MoneySavingsSource savingsSource = const ZeroMoneySavingsSource(),
  Iterable<LocalSubscription> subscriptions = const <LocalSubscription>[],
  Iterable<LocalMoneyDateMark> moneyDateMarks = const <LocalMoneyDateMark>[],
  Iterable<MoneyGoalSummary> goals = const <MoneyGoalSummary>[],
  String? currentUserId,
  String? partnerUserId,
  String viewerLabel = 'You',
  String partnerLabel = 'Ancy',
  String? viewerProfileName,
  String? partnerProfileName,
  bool hasPartner = true,
  DateTime? homeCreatedAt,
  bool? hasPreviousMonthOverride,
  Duration? timeZoneOffset,
  Set<String> deletedExpenseIds = const <String>{},
}) {
  final parsed = parseSpendMonthKey(month);
  final cleanPartnerLabel =
      partnerLabel.trim().isNotEmpty ? partnerLabel.trim() : kYourPartner;

  final expenseList = expenses.toList(growable: false);
  final budgetRowList = budgetRows.toList(growable: false);
  final incomeList = incomes.toList(growable: false);
  final amountList = incomeAmounts.toList(growable: false);
  final receiptList = incomeReceipts.toList(growable: false);
  final subList = subscriptions.toList(growable: false);

  final effectiveBillsSource =
      billsSource ?? V3CommitmentsBillsSource(subscriptions: subList);
  final effectiveLoansSource =
      loansSource ?? V3CommitmentsLoansSource(subscriptions: subList);

  final monthBudget = resolveBudgetForMonth(
    month: month,
    rows: budgetRowList,
    legacyMonthlyBudget: legacyMonthlyBudget,
  );
  final spendTotals = computeMonthSpendTotals(
    month: month,
    expenses: expenseList,
    monthBudget: monthBudget,
    now: now,
    timeZoneOffset: timeZoneOffset,
    deletedIds: deletedExpenseIds,
  );
  final monthSpends = filterMonthDayToDaySpends(
    expenses: expenseList,
    month: month,
    now: now,
    timeZoneOffset: timeZoneOffset,
    deletedIds: deletedExpenseIds,
  );

  final prevMonth = previousReportMonthKey(month);
  final prevParsed = parseSpendMonthKey(prevMonth);
  final prevMonthName = fullSpendMonthName(prevParsed.month);
  final hasPreviousMonth = hasPreviousMonthOverride ??
      _doesMonthHaveHouseholdData(
        month: prevMonth,
        now: now,
        allExpenses: expenseList,
        budgetRows: budgetRowList,
        incomes: incomeList,
        incomeAmounts: amountList,
        incomeReceipts: receiptList,
        subscriptions: subList,
        homeCreatedAt: homeCreatedAt,
        timeZoneOffset: timeZoneOffset,
        deletedExpenseIds: deletedExpenseIds,
      );

  // --- 1. HEADER ---
  final spentPaise = spendAmountInPaise(spendTotals.spent);
  final budgetVal = monthBudget.effectiveTotal;
  final budgetPaise = budgetVal != null ? spendAmountInPaise(budgetVal) : 0;
  final hasBudget = budgetVal != null && budgetPaise > 0;
  final isOverBudget = hasBudget && spentPaise > budgetPaise;
  final isBudgetHeld = hasBudget && spentPaise <= budgetPaise;
  final overByRupees =
      isOverBudget ? (spentPaise - budgetPaise) / 100.0 : 0.0;
  final underByRupees =
      isBudgetHeld ? (budgetPaise - spentPaise) / 100.0 : 0.0;

  String? budgetStatusLine;
  ReportBudgetBarSplit? budgetBar;
  if (hasBudget) {
    if (isOverBudget) {
      budgetStatusLine = '₹${formatCoveAmount(overByRupees)} over budget';
      final base = (budgetPaise / spentPaise).clamp(0.0, 1.0);
      budgetBar = ReportBudgetBarSplit(
        baseFraction: base,
        tailFraction: (1.0 - base).clamp(0.0, 1.0),
        isOverBudget: true,
      );
    } else {
      budgetStatusLine = '₹${formatCoveAmount(underByRupees)} under budget';
      final base = (spentPaise / budgetPaise).clamp(0.0, 1.0);
      budgetBar = ReportBudgetBarSplit(
        baseFraction: base,
        tailFraction: (1.0 - base).clamp(0.0, 1.0),
        isOverBudget: false,
      );
    }
  }

  double? prevSpentRupees;
  double? diffFromPrevRupees;
  ReportComparisonDirection? cmpDir;
  String? prevComparisonLine;

  if (hasPreviousMonth) {
    final prevBudget = resolveBudgetForMonth(
      month: prevMonth,
      rows: budgetRowList,
      legacyMonthlyBudget: legacyMonthlyBudget,
    );
    final prevTotals = computeMonthSpendTotals(
      month: prevMonth,
      expenses: expenseList,
      monthBudget: prevBudget,
      now: now,
      timeZoneOffset: timeZoneOffset,
      deletedIds: deletedExpenseIds,
    );
    final prevSpentPaise = spendAmountInPaise(prevTotals.spent);
    final diffPaise = spentPaise - prevSpentPaise;
    prevSpentRupees = prevSpentPaise / 100.0;
    diffFromPrevRupees = diffPaise / 100.0;
    if (diffPaise > 0) {
      cmpDir = ReportComparisonDirection.more;
      prevComparisonLine =
          '₹${formatCoveAmount(diffPaise / 100.0)} more than $prevMonthName';
    } else if (diffPaise < 0) {
      cmpDir = ReportComparisonDirection.less;
      prevComparisonLine =
          '₹${formatCoveAmount((-diffPaise) / 100.0)} less than $prevMonthName';
    } else {
      cmpDir = ReportComparisonDirection.same;
      prevComparisonLine = null;
    }
  }

  final stampDate = DateTime.utc(parsed.year, parsed.month + 1, 1);
  final stampLabel =
      '1 ${shortSpendMonthName(stampDate.month).toUpperCase()} ${stampDate.year}';

  final header = ReportHeader(
    month: month,
    year: parsed.year,
    monthNumber: parsed.month,
    monthName: spendTotals.monthName,
    monthShort: spendTotals.monthShort,
    daysInMonth: spendTotals.daysInMonth,
    title: '${spendTotals.monthName} report',
    stampDate: stampDate,
    stampLabel: stampLabel,
    spentEyebrow: 'SPENT IN ${spendTotals.monthName.toUpperCase()}',
    budgetLabel:
        hasBudget ? 'BUDGET ₹${formatCoveAmount(budgetVal)}' : null,
    spent: spendTotals.spent,
    spendCount: spendTotals.spendCount,
    budget: hasBudget ? budgetVal : null,
    isOverBudget: isOverBudget,
    isBudgetHeld: isBudgetHeld,
    overBudgetBy: overByRupees,
    underBudgetBy: underByRupees,
    budgetStatusLine: budgetStatusLine,
    hasPreviousMonth: hasPreviousMonth,
    previousMonth: hasPreviousMonth ? prevMonth : null,
    previousMonthName: hasPreviousMonth ? prevMonthName : null,
    previousMonthSpent: prevSpentRupees,
    differenceFromPreviousMonth: diffFromPrevRupees,
    comparisonDirection: cmpDir,
    previousMonthComparisonLine: prevComparisonLine,
    budgetBar: budgetBar,
  );

  // --- 2. SOURCES, INCOME & EXPENSES, AND "WHAT MOVED" ---
  // For a completed report month, evaluate income landing at the end of that
  // month (or `now` if later) so all auto incomes in the completed month count
  // as landed.
  final monthEndUtc =
      DateTime.utc(parsed.year, parsed.month, spendTotals.daysInMonth);
  final zonedNow = _resolveReportZonedNow(now, timeZoneOffset: timeZoneOffset);
  final nowUtcDate = DateTime.utc(zonedNow.year, zonedNow.month, zonedNow.day);
  final effectiveIncomeEvalDate =
      nowUtcDate.isAfter(monthEndUtc) ? nowUtcDate : monthEndUtc;

  final incomeFigures = computeMonthIncomeFigures(
    month: month,
    today: effectiveIncomeEvalDate,
    incomes: incomeList,
    amounts: amountList,
    receipts: receiptList,
    currentUserId: currentUserId,
    partnerUserId: partnerUserId,
    viewerLabel: viewerLabel,
    partnerLabel: cleanPartnerLabel,
    viewerProfileName: viewerProfileName,
    partnerProfileName: partnerProfileName,
    hasPartner: hasPartner,
  );

  final billsSnap = effectiveBillsSource.billsForMonth(month: month, now: now);
  final loansSnap = effectiveLoansSource.loansForMonth(month: month, now: now);
  final savingsSnap = savingsSource.savingsForMonth(month: month, now: now);

  final overviewSplit = computeMoneyOverviewSplit(
    incomeLanded: incomeFigures.incomeThisMonth,
    saved: savingsSnap.savedThisMonth,
    others: spendTotals.spent,
    loans: loansSnap.emisPerMonth,
    bills: billsSnap.total,
    hasSavedData: savingsSnap.hasData,
  );

  // Three-part bar (`Expenses`, `Saved`, `Left`) using `largestRemainderShares`
  // so sibling percentages sum to `100` whenever `expenses + saved + max(0, left) > 0`.
  final expPaise = math.max(0, moneyAmountInPaise(overviewSplit.expenses));
  final savMonthPaise = math.max(0, moneyAmountInPaise(overviewSplit.saved));
  final leftPaise = moneyAmountInPaise(overviewSplit.left);
  final positiveLeftPaise = math.max(0, leftPaise);
  final barShares = largestRemainderShares(<num>[
    expPaise,
    savMonthPaise,
    positiveLeftPaise,
  ]);
  final leftFormattedFull = formatCoveCurrency(
    overviewSplit.left,
    '₹',
    compact: false,
  );

  final incomeAndExpenses = ReportIncomeAndExpenses(
    income: overviewSplit.incomeLanded,
    incomeSubtitle: incomeFigures.countLine,
    expenses: overviewSplit.expenses,
    expensesSubtitle: 'Spends, bills and loans',
    spends: overviewSplit.others,
    bills: overviewSplit.bills,
    loans: overviewSplit.loans,
    saved: overviewSplit.saved,
    hasSavedData: savingsSnap.hasData,
    left: overviewSplit.left,
    expensesPercent: barShares[0],
    savedPercent: barShares[1],
    leftPercent: barShares[2],
    expensesLegendLabel: 'Expenses ${barShares[0]}%',
    savedLegendLabel: 'Saved ${barShares[1]}%',
    leftLegendLabel: 'Left $leftFormattedFull · ${barShares[2]}%',
  );

  // What moved: Loans left
  final curLoansBal = loansSnap.remainingBalance;
  double? prevLoansBal;
  double? loansChange;
  var loansArrow = ReportChangeArrow.none;
  bool? loansGood;
  double? loansDeltaAmt;
  String? loansDeltaLabel;

  if (hasPreviousMonth) {
    final prevLoansSnap =
        effectiveLoansSource.loansForMonth(month: prevMonth, now: now);
    prevLoansBal = prevLoansSnap.remainingBalance;
    final diffPaise =
        moneyAmountInPaise(curLoansBal) - moneyAmountInPaise(prevLoansBal);
    loansChange = paiseToRupees(diffPaise);
    if (diffPaise < 0) {
      loansArrow = ReportChangeArrow.down;
      loansGood = true;
      loansDeltaAmt = paiseToRupees(-diffPaise);
      loansDeltaLabel = formatCoveCurrency(loansDeltaAmt, '₹', compact: true);
    } else if (diffPaise > 0) {
      loansArrow = ReportChangeArrow.up;
      loansGood = false;
      loansDeltaAmt = paiseToRupees(diffPaise);
      loansDeltaLabel = formatCoveCurrency(loansDeltaAmt, '₹', compact: true);
    }
  }

  final loansMovedItem = ReportWhatMovedItem(
    label: 'LOANS LEFT',
    amount: curLoansBal,
    formattedAmount: formatCoveCurrency(curLoansBal, '₹', compact: true),
    previousAmount: prevLoansBal,
    changeFromPreviousMonth: loansChange,
    deltaAmount: loansDeltaAmt,
    arrow: loansArrow,
    isGood: loansGood,
    deltaLabel: loansDeltaLabel,
    hasData: loansSnap.hasData,
  );

  // What moved: Saved
  final curSavedSoFar = savingsSnap.savedSoFar;
  double? prevSavedSoFar;
  double? savedChange;
  var savedArrow = ReportChangeArrow.none;
  bool? savedGood;
  double? savedDeltaAmt;
  String? savedDeltaLabel;

  if (hasPreviousMonth) {
    final prevSavSnap =
        savingsSource.savingsForMonth(month: prevMonth, now: now);
    if (savingsSnap.hasData || prevSavSnap.hasData) {
      prevSavedSoFar = prevSavSnap.savedSoFar;
      final diffPaise = moneyAmountInPaise(curSavedSoFar) -
          moneyAmountInPaise(prevSavedSoFar);
      savedChange = paiseToRupees(diffPaise);
      if (diffPaise > 0) {
        savedArrow = ReportChangeArrow.up;
        savedGood = true;
        savedDeltaAmt = paiseToRupees(diffPaise);
        savedDeltaLabel =
            formatCoveCurrency(savedDeltaAmt, '₹', compact: true);
      } else if (diffPaise < 0) {
        savedArrow = ReportChangeArrow.down;
        savedGood = false;
        savedDeltaAmt = paiseToRupees(-diffPaise);
        savedDeltaLabel =
            formatCoveCurrency(savedDeltaAmt, '₹', compact: true);
      }
    }
  }

  final savedMovedItem = ReportWhatMovedItem(
    label: 'SAVED',
    amount: curSavedSoFar,
    formattedAmount: formatCoveCurrency(curSavedSoFar, '₹', compact: true),
    previousAmount: prevSavedSoFar,
    changeFromPreviousMonth: savedChange,
    deltaAmount: savedDeltaAmt,
    arrow: savedArrow,
    isGood: savedGood,
    deltaLabel: savedDeltaLabel,
    hasData: savingsSnap.hasData,
  );

  // What moved: Spent (budget-relative in Figma `486:14738` & `486:15058` and
  // `wave1.js:449`; falls back to month-over-month change when no budget is set).
  var spentArrow = ReportChangeArrow.none;
  bool? spentGood;
  double? spentDeltaAmt;
  String? spentDeltaLabel;

  if (hasBudget) {
    if (isOverBudget) {
      spentArrow = ReportChangeArrow.up;
      spentGood = false;
      spentDeltaAmt = overByRupees;
      spentDeltaLabel = '₹${formatCoveAmount(overByRupees)} over';
    } else {
      spentArrow = ReportChangeArrow.down;
      spentGood = true;
      spentDeltaAmt = underByRupees;
      spentDeltaLabel = '₹${formatCoveAmount(underByRupees)} under';
    }
  } else if (hasPreviousMonth && diffFromPrevRupees != null) {
    final dPaise = spendAmountInPaise(diffFromPrevRupees);
    if (dPaise < 0) {
      spentArrow = ReportChangeArrow.down;
      spentGood = true;
      spentDeltaAmt = (-dPaise) / 100.0;
      spentDeltaLabel = formatCoveCurrency(spentDeltaAmt, '₹', compact: true);
    } else if (dPaise > 0) {
      spentArrow = ReportChangeArrow.up;
      spentGood = false;
      spentDeltaAmt = dPaise / 100.0;
      spentDeltaLabel = formatCoveCurrency(spentDeltaAmt, '₹', compact: true);
    }
  }

  final spentMovedItem = ReportWhatMovedItem(
    label: 'SPENT',
    amount: spendTotals.spent,
    formattedAmount: formatCoveCurrency(spendTotals.spent, '₹', compact: true),
    previousAmount: prevSpentRupees,
    changeFromPreviousMonth: diffFromPrevRupees,
    deltaAmount: spentDeltaAmt,
    arrow: spentArrow,
    isGood: spentGood,
    deltaLabel: spentDeltaLabel,
  );

  final whatMoved = ReportWhatMoved(
    loansLeft: loansMovedItem,
    saved: savedMovedItem,
    spent: spentMovedItem,
  );

  // --- 3. WHO SPENT (`V3.2b`) ---
  final whoSpent = computeWhoSpent(
    monthSpends: monthSpends,
    currentUserId: currentUserId,
    viewerLabel: viewerLabel,
    partnerLabel: cleanPartnerLabel,
    viewerProfileName: viewerProfileName,
    deletedIds: deletedExpenseIds,
  );

  // --- 4. WHERE IT WENT (amount-sorted) ---
  final whereItWent = computeReportWhereItWent(
    monthSpends: monthSpends,
    monthBudget: monthBudget,
    deletedIds: deletedExpenseIds,
  );

  // --- 5. BIGGEST SPENDS (`V3.2b`, top 3, no "Worth it?") ---
  final biggestSummary = computeBiggestSpends(
    monthSpends: monthSpends,
    deletedIds: deletedExpenseIds,
  );
  final biggestItems = <ReportBiggestSpendItem>[];
  for (var i = 0; i < biggestSummary.topThree.length; i++) {
    final exp = biggestSummary.topThree[i];
    final zoned = _alignReportDate(
      exp.expenseDate,
      referenceNow: now,
      timeZoneOffset: timeZoneOffset,
    );
    final byViewer = _isReportSpendPaidByViewer(
      exp,
      currentUserId: currentUserId,
      viewerProfileName: viewerProfileName,
    );
    final rank = i + 1;
    biggestItems.add(
      ReportBiggestSpendItem(
        rank: rank,
        rankLabel: rank.toString().padLeft(2, '0'),
        expense: exp,
        title: exp.title,
        amount: spendAmountInPaise(exp.amount) / 100.0,
        categoryLabel: resolveSpendCategoryLabel(exp.category),
        categoryColor: resolveV3SpendCategoryColor(exp.category),
        categoryMarkColor: resolveV3SpendCategoryMarkColor(exp.category),
        dateLabel: '${zoned.day} ${shortSpendMonthName(zoned.month)}',
        whoLabel: byViewer ? viewerLabel : cleanPartnerLabel,
      ),
    );
  }
  final biggestSpends = ReportBiggestSpends(
    items: biggestItems,
    topThreeTotal: biggestSummary.topThreeTotal,
    monthTotal: biggestSummary.monthTotal,
    topThreeSharePercent: biggestSummary.topThreeSharePercent,
    shareLabel: biggestSummary.shareLabel,
  );

  // --- 6. CATEGORY BUDGETS (Over budget / Budgets held) ---
  final categoryBudgets = _computeReportCategoryBudgets(
    monthBudget: monthBudget,
    monthSpends: monthSpends,
    deletedIds: deletedExpenseIds,
  );

  // --- 7. NEXT-MONTH SUGGESTION (inferred rule) ---
  final nextMonthSuggestion = _computeInferredNextMonthSuggestion(
    month: month,
    monthBudget: monthBudget,
    isMonthBudgetHeld: isBudgetHeld,
    allBudgetedItems: categoryBudgets.allBudgetedItems,
  );

  // --- 8. LEFT-OVER CARD (shown only when savings goals exist, `V3.6i`) ---
  final leftOverAmount = isBudgetHeld ? underByRupees : 0.0;
  final hasGoals = goals.isNotEmpty;
  final ReportLeftOverCardData? leftOverCard;
  if (isBudgetHeld && spendAmountInPaise(leftOverAmount) > 0) {
    leftOverCard = ReportLeftOverCardData(
      amount: leftOverAmount,
      eyebrow: 'FROM ${spendTotals.monthName.toUpperCase()}',
      title: '₹${formatCoveAmount(leftOverAmount)} left over.',
      body: ReportLeftOverCardData.bodyForGoal(
        hasGoals ? goals.first.name : 'Emergency fund',
      ),
      primaryCtaLabel: 'Put it in',
      secondaryCtaLabel: 'Not now',
      isVisible: hasGoals,
    );
  } else {
    leftOverCard = null;
  }

  // --- 9. MONEY DATE ---
  final moneyDate = _computeMoneyDateStatus(
    month: month,
    marks: moneyDateMarks,
    currentUserId: currentUserId,
    partnerUserId: partnerUserId,
    viewerLabel: viewerLabel,
    partnerLabel: cleanPartnerLabel,
    hasPartner: hasPartner,
  );

  return MonthReport(
    month: month,
    header: header,
    whatMoved: whatMoved,
    incomeAndExpenses: incomeAndExpenses,
    whoSpent: whoSpent,
    whereItWent: whereItWent,
    biggestSpends: biggestSpends,
    categoryBudgets: categoryBudgets,
    nextMonthSuggestion: nextMonthSuggestion,
    leftOverAmount: leftOverAmount,
    leftOverCard: leftOverCard,
    moneyDate: moneyDate,
  );
}

// =============================================================================
// 10. WHICH MONTH'S REPORT OPENS ONCE (`V3.3f` item 3)
// =============================================================================

/// Pure function returning the `'YYYY-MM'` month whose report should auto-open
/// **once** on or after the 1st (`V3.3f` item 3), or `null` when none should
/// auto-open:
/// - Evaluates strictly the calendar month that **just ended**
///   (`previousReportMonthKey(currentMonth)`), so on or after the 1st of
///   November (`1 Nov`, `3 Nov`, `12 Nov`, ...) the candidate is `'2026-10'`.
/// - **Per person** (`[userId]`): returns `null` as soon as that person has
///   either marked `endedMonth` seen in [moneyDateMarks] OR dismissed it
///   without marking (`"Later"` in [dismissedLaterMonths]). Another person in
///   the same home who has not yet marked or dismissed `endedMonth` still
///   receives `endedMonth`.
/// - Never auto-opens for a pre-signup / empty Day-one month with zero
///   household records.
/// - Older completed months (`<= currentMonth − 2`) never auto-open; all
///   completed months remain reachable from the month picker via
///   [reachableReportMonths].
String? reportToOpenOnce({
  required DateTime now,
  required String userId,
  Iterable<LocalMoneyDateMark> moneyDateMarks = const <LocalMoneyDateMark>[],
  Set<String> dismissedLaterMonths = const <String>{},
  Iterable<LocalExpense> expenses = const <LocalExpense>[],
  Iterable<LocalBudgetMonth> budgetRows = const <LocalBudgetMonth>[],
  Iterable<LocalIncome> incomes = const <LocalIncome>[],
  Iterable<LocalIncomeAmount> incomeAmounts = const <LocalIncomeAmount>[],
  Iterable<LocalIncomeReceipt> incomeReceipts = const <LocalIncomeReceipt>[],
  Iterable<LocalSubscription> subscriptions = const <LocalSubscription>[],
  DateTime? homeCreatedAt,
  Duration? timeZoneOffset,
  Set<String> deletedExpenseIds = const <String>{},
}) {
  final zonedNow = _resolveReportZonedNow(now, timeZoneOffset: timeZoneOffset);
  final currentMonth = formatBudgetMonthKey(zonedNow);
  final endedMonth = previousReportMonthKey(currentMonth);

  if (dismissedLaterMonths.contains(endedMonth)) {
    return null;
  }

  final cleanUser = userId.trim();
  final hasMarkedSeen = moneyDateMarks.any((m) {
    if (m.month != endedMonth) return false;
    final mUser = m.userId.trim();
    if (cleanUser.isNotEmpty && mUser == cleanUser) return true;
    return false;
  });
  if (hasMarkedSeen) {
    return null;
  }

  final expenseList = expenses.toList(growable: false);
  final budgetRowList = budgetRows.toList(growable: false);
  final incomeList = incomes.toList(growable: false);
  final amountList = incomeAmounts.toList(growable: false);
  final receiptList = incomeReceipts.toList(growable: false);
  final subList = subscriptions.toList(growable: false);

  final hadActivity = _doesMonthHaveHouseholdData(
    month: endedMonth,
    now: now,
    allExpenses: expenseList,
    budgetRows: budgetRowList,
    incomes: incomeList,
    incomeAmounts: amountList,
    incomeReceipts: receiptList,
    subscriptions: subList,
    homeCreatedAt: homeCreatedAt,
    timeZoneOffset: timeZoneOffset,
    deletedExpenseIds: deletedExpenseIds,
  );
  if (!hadActivity) {
    return null;
  }

  // Guard against pre-home-creation months when zero spends and zero exact
  // month budget/receipt rows exist in `endedMonth`.
  if (homeCreatedAt != null) {
    final createdZoned = _alignReportDate(
      homeCreatedAt,
      referenceNow: now,
      timeZoneOffset: timeZoneOffset,
    );
    final createdMonth = formatBudgetMonthKey(createdZoned);
    if (createdMonth.compareTo(endedMonth) > 0) {
      final hasEndedMonthSpends = filterMonthDayToDaySpends(
        expenses: expenseList,
        month: endedMonth,
        now: now,
        timeZoneOffset: timeZoneOffset,
        deletedIds: deletedExpenseIds,
      ).isNotEmpty;
      final hasExactEndedBudget =
          budgetRowList.any((r) => r.month == endedMonth);
      if (!hasEndedMonthSpends && !hasExactEndedBudget) {
        return null;
      }
    }
  }

  return endedMonth;
}

/// Pure function returning all completed `'YYYY-MM'` months (`< currentMonth`,
/// newest first) whose reports remain reachable from the month picker
/// (`V3.3f` item 3), regardless of whether marked seen or dismissed as `"Later"`.
List<String> reachableReportMonths({
  required DateTime now,
  Iterable<LocalExpense> expenses = const <LocalExpense>[],
  Iterable<LocalBudgetMonth> budgetRows = const <LocalBudgetMonth>[],
  Iterable<LocalIncome> incomes = const <LocalIncome>[],
  Iterable<LocalIncomeAmount> incomeAmounts = const <LocalIncomeAmount>[],
  Iterable<LocalIncomeReceipt> incomeReceipts = const <LocalIncomeReceipt>[],
  Iterable<LocalMoneyDateMark> moneyDateMarks = const <LocalMoneyDateMark>[],
  Duration? timeZoneOffset,
  Set<String> deletedExpenseIds = const <String>{},
}) {
  final zonedNow = _resolveReportZonedNow(now, timeZoneOffset: timeZoneOffset);
  final currentMonth = formatBudgetMonthKey(zonedNow);
  final candidates = <String>{};

  for (final exp in expenses) {
    if (deletedExpenseIds.contains(exp.id) || !isDayToDaySpend(exp)) continue;
    final zoned = _alignReportDate(
      exp.expenseDate,
      referenceNow: now,
      timeZoneOffset: timeZoneOffset,
    );
    final m = formatBudgetMonthKey(zoned);
    if (m.compareTo(currentMonth) < 0) {
      candidates.add(m);
    }
  }

  String? earliestSeedMonth;
  void considerSeed(String m) {
    if (!isValidBudgetMonthKey(m)) return;
    if (m.compareTo(currentMonth) >= 0) return;
    if (earliestSeedMonth == null || m.compareTo(earliestSeedMonth!) < 0) {
      earliestSeedMonth = m;
    }
  }

  for (final row in budgetRows) {
    if (normalizeBudgetTotal(row.total) != null ||
        decodeBudgetCategoryMap(row.categoryJson).isNotEmpty) {
      considerSeed(row.month);
    }
  }

  for (final inc in incomes) {
    if (inc.kind == IncomeKind.monthly.wireValue &&
        inc.startsOn != null &&
        isValidIncomeDateKey(inc.startsOn!)) {
      considerSeed(inc.startsOn!.substring(0, 7));
    } else if (inc.kind == IncomeKind.oneTime.wireValue &&
        inc.receivedOn != null &&
        isValidIncomeDateKey(inc.receivedOn!)) {
      final m = inc.receivedOn!.substring(0, 7);
      if (m.compareTo(currentMonth) < 0) {
        candidates.add(m);
      }
    }
  }

  for (final mark in moneyDateMarks) {
    if (isValidBudgetMonthKey(mark.month) &&
        mark.month.compareTo(currentMonth) < 0) {
      candidates.add(mark.month);
    }
  }

  // Expand monthly continuity from `earliestSeedMonth` up to `endedMonth` when
  // either budgets carry forward or an income is active in that completed month.
  if (earliestSeedMonth != null) {
    final startParsed = parseSpendMonthKey(earliestSeedMonth!);
    final curParsed = parseSpendMonthKey(currentMonth);
    final incomeList = incomes.toList(growable: false);
    final amountList = incomeAmounts.toList(growable: false);
    final receiptList = incomeReceipts.toList(growable: false);
    final rowList = budgetRows.toList(growable: false);

    var probe = DateTime.utc(startParsed.year, startParsed.month, 1);
    final endExclusive = DateTime.utc(curParsed.year, curParsed.month, 1);
    var guard = 0;
    while (probe.isBefore(endExclusive) && guard < 240) {
      guard++;
      final m = formatBudgetMonthKey(probe);
      final bud = resolveBudgetForMonth(month: m, rows: rowList);
      final hasBud = bud.hasTotal || bud.categories.isNotEmpty;
      final hasInc = incomeList.any(
        (inc) => resolveIncomeStatusForMonth(
          income: inc,
          month: m,
          today: now,
          amounts: amountList,
          receipts: receiptList,
        ).isActive,
      );
      if (hasBud || hasInc) {
        candidates.add(m);
      }
      probe = DateTime.utc(probe.year, probe.month + 1, 1);
    }
  }

  final sorted = candidates.toList()..sort((a, b) => b.compareTo(a));
  return List<String>.unmodifiable(sorted);
}
