import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable, listEquals;

import '../../core/utils/cove_currency_formatter.dart';
import '../../sync/db/app_database.dart';
import '../charts/v3_split_bars.dart';
import '../income/income_data.dart';
import '../spends/spend_maths.dart';
import '../theme/v3_tokens.dart';
import '../view/partner_words.dart';

/// Converts [amount] to integer paise using half-up rounding (`0.5 -> 1`) so
/// sums, differences, and comparisons never suffer IEEE-754 floating-point drift.
int moneyAmountInPaise(num amount) {
  final val = amount.toDouble();
  if (!val.isFinite || val == 0.0) return 0;
  final mag = (val.abs() * 100.0 + 0.5 + 1e-11).floor();
  return val < 0 ? -mag : mag;
}

/// Converts integer [paise] back to a rupee `double`.
double paiseToRupees(int paise) => paise / 100.0;

/// Returns `true` when [a] and [b] represent the exact same rupee-and-paise amount.
bool areSameMoneyAmounts(num a, num b) =>
    moneyAmountInPaise(a) == moneyAmountInPaise(b);

/// Resolves whether [income] belongs to the current viewer (`true`) vs the
/// other household member (`false`).
bool isIncomeEarnedByViewer(
  LocalIncome income, {
  required String? currentUserId,
  String? partnerUserId,
  String? viewerProfileName,
  String? partnerProfileName,
  bool hasPartner = true,
}) {
  final rawWho = income.whoUserId.trim();
  final lowerWho = rawWho.toLowerCase();

  if (lowerWho == 'you' || lowerWho == 'me') {
    return true;
  }
  if (lowerWho == 'partner') {
    return false;
  }
  if (currentUserId != null &&
      currentUserId.isNotEmpty &&
      rawWho == currentUserId) {
    return true;
  }
  if (partnerUserId != null &&
      partnerUserId.isNotEmpty &&
      rawWho == partnerUserId) {
    return false;
  }
  final cleanViewer = viewerProfileName?.trim().toLowerCase();
  if (cleanViewer != null && cleanViewer.isNotEmpty && lowerWho == cleanViewer) {
    return true;
  }
  final cleanPartner = partnerProfileName?.trim().toLowerCase();
  if (cleanPartner != null &&
      cleanPartner.isNotEmpty &&
      lowerWho == cleanPartner) {
    return false;
  }
  if (!hasPartner) {
    return true;
  }
  if (currentUserId != null && currentUserId.isNotEmpty) {
    return false;
  }
  return true;
}

String _formatIncomeDateLabel(String? dateKey) {
  if (dateKey == null || !isValidIncomeDateKey(dateKey)) {
    return '';
  }
  final dt = parseIncomeDateKey(dateKey);
  return '${dt.day} ${shortSpendMonthName(dt.month)}';
}

// =============================================================================
// 2. INCOME FIGURES FOR A MONTH & WHO EARNS WHAT (`V3.3b` item 2)
// =============================================================================

/// View model for a single active income row in a queried month (`486:12890`
/// `"WHERE IT CAME FROM"`, respecting `visibility == 'total'` from `V3.3a`).
@immutable
class IncomeMonthItem {
  final LocalIncome income;
  final IncomeMonthResolution resolution;

  /// `true` when earned by the local viewer (`You`), `false` when earned by the
  /// other person (`<Partner>`).
  final bool isViewer;

  /// Display owner label (`'You'` or `<partnerName>`).
  final String ownerLabel;

  /// Row title (`'Salary · You'`, `'Logo for Ria’s café · You'`).
  final String titleLabel;

  /// Row subtitle (`'1 Oct · Studio Nine · Every month'`,
  /// `'1 Oct · Every month'`, `'21 Oct · Freelance · One-time'`).
  final String subtitleLabel;

  /// `true` when `!isViewer && income.visibility == 'total'`: the other person's
  /// rupee amount is withheld in [visibleAmount] (`null`), while household
  /// totals (`incomeThisMonth`, `regularPay`) are never hidden or reduced.
  final bool isAmountWithheld;

  /// Effective rupee amount for this row, or **`null`** when [isAmountWithheld]
  /// is `true`.
  final double? visibleAmount;

  /// Largest-remainder percentage share (`0..100`) of the month's landed total
  /// (`0` when not landed or total is `0`).
  final int landedSharePercent;

  const IncomeMonthItem({
    required this.income,
    required this.resolution,
    required this.isViewer,
    required this.ownerLabel,
    required this.titleLabel,
    required this.subtitleLabel,
    required this.isAmountWithheld,
    required this.visibleAmount,
    required this.landedSharePercent,
  });

  bool get isMonthly => income.kind == IncomeKind.monthly.wireValue;
  bool get isOneTime => income.kind == IncomeKind.oneTime.wireValue;
  bool get isLanded => resolution.isLanded;
  bool get isExpected => resolution.isExpected;

  /// Share-only display form (`'35%'`) used by `V3.3d` when [isAmountWithheld]
  /// is `true`.
  String get shareOnlyLabel => '$landedSharePercent%';

  /// `'Paid for the month after'` when this monthly income's credit counts for
  /// the month after it arrives (`V3.10c`), else `null`. NO-FRAME wording.
  String? get paidForLabel =>
      incomePaidForInMonth(income: income, month: resolution.month) ==
              IncomePaidFor.nextMonth
          ? 'Paid for the month after'
          : null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is IncomeMonthItem &&
          income.id == other.income.id &&
          resolution == other.resolution &&
          isViewer == other.isViewer &&
          ownerLabel == other.ownerLabel &&
          titleLabel == other.titleLabel &&
          subtitleLabel == other.subtitleLabel &&
          isAmountWithheld == other.isAmountWithheld &&
          (visibleAmount == null
              ? other.visibleAmount == null
              : (other.visibleAmount != null &&
                  areSameMoneyAmounts(visibleAmount!, other.visibleAmount!))) &&
          landedSharePercent == other.landedSharePercent;

  @override
  int get hashCode => Object.hash(
        income.id,
        resolution,
        isViewer,
        ownerLabel,
        titleLabel,
        subtitleLabel,
        isAmountWithheld,
        visibleAmount == null ? null : moneyAmountInPaise(visibleAmount!),
        landedSharePercent,
      );
}

/// Per-person earnings view model inside [WhoEarnsWhat] (`V3.3b` item 2).
@immutable
class PersonEarnings {
  final String? userId;
  final String label;
  final bool isViewer;

  /// `true` when `!isViewer` and at least one active income of this person in
  /// the month has `visibility == 'total'`. When `true`, [visibleLandedAmount]
  /// and [visibleRegularPay] are withheld (`null`).
  final bool isAmountWithheld;

  /// Landed income for this person in the month, or `null` when [isAmountWithheld].
  final double? visibleLandedAmount;

  /// Regular monthly pay for this person in the month, or `null` when
  /// [isAmountWithheld].
  final double? visibleRegularPay;

  /// Largest-remainder percentage share (`0..100`) of household landed income,
  /// or `null` when [isPartnerShareHidden] is `true`.
  final int? visibleLandedSharePercent;

  /// Largest-remainder percentage share (`0..100`) of household regular pay,
  /// or `null` when [isPartnerShareHidden] is `true`.
  final int? visibleRegularPaySharePercent;

  /// Count of landed incomes earned by this person in the month.
  final int landedCount;

  /// Count of active monthly salaries earned by this person in the month.
  final int monthlyCount;

  const PersonEarnings({
    required this.userId,
    required this.label,
    required this.isViewer,
    required this.isAmountWithheld,
    required this.visibleLandedAmount,
    required this.visibleRegularPay,
    required this.visibleLandedSharePercent,
    required this.visibleRegularPaySharePercent,
    required this.landedCount,
    required this.monthlyCount,
  });

  bool get isPartnerShareHidden => isAmountWithheld;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PersonEarnings &&
          userId == other.userId &&
          label == other.label &&
          isViewer == other.isViewer &&
          isAmountWithheld == other.isAmountWithheld &&
          (visibleLandedAmount == null
              ? other.visibleLandedAmount == null
              : (other.visibleLandedAmount != null &&
                  areSameMoneyAmounts(
                    visibleLandedAmount!,
                    other.visibleLandedAmount!,
                  ))) &&
          (visibleRegularPay == null
              ? other.visibleRegularPay == null
              : (other.visibleRegularPay != null &&
                  areSameMoneyAmounts(
                    visibleRegularPay!,
                    other.visibleRegularPay!,
                  ))) &&
          visibleLandedSharePercent == other.visibleLandedSharePercent &&
          visibleRegularPaySharePercent ==
              other.visibleRegularPaySharePercent &&
          landedCount == other.landedCount &&
          monthlyCount == other.monthlyCount;

  @override
  int get hashCode => Object.hash(
        userId,
        label,
        isViewer,
        isAmountWithheld,
        visibleLandedAmount == null
            ? null
            : moneyAmountInPaise(visibleLandedAmount!),
        visibleRegularPay == null
            ? null
            : moneyAmountInPaise(visibleRegularPay!),
        visibleLandedSharePercent,
        visibleRegularPaySharePercent,
        landedCount,
        monthlyCount,
      );
}

/// Household per-person earnings breakdown (`V3.3b` item 2).
///
/// Respects `LocalIncomes.visibility` (`'amount' | 'total'`):
/// - Household [totalLanded] and [totalRegularPay] are **never** hidden or reduced.
/// - The viewer's own [viewer] amounts are always visible to the viewer.
/// - When the other person has an active income with `visibility == 'total'`,
///   their rupee amounts and share of the total are withheld (`null`) in
///   [partner] (`partner.isAmountWithheld == true`,
///   `partner.visibleLandedAmount == null`, `partner.visibleRegularPay == null`,
///   `partner.visibleLandedSharePercent == null`,
///   `partner.visibleRegularPaySharePercent == null`), so only their share of
///   the total is hidden — never [totalLanded] or [totalRegularPay].
@immutable
class WhoEarnsWhat {
  /// Full household landed income for the month (**never** hidden).
  final double totalLanded;

  /// Full household regular monthly pay for the month (**never** hidden).
  final double totalRegularPay;

  /// `true` when the other person has at least one active income in the month
  /// marked `visibility == 'total'`.
  final bool hasWithheldPartnerAmount;

  final PersonEarnings viewer;
  final PersonEarnings? partner;

  const WhoEarnsWhat({
    required this.totalLanded,
    required this.totalRegularPay,
    required this.hasWithheldPartnerAmount,
    required this.viewer,
    this.partner,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WhoEarnsWhat &&
          areSameMoneyAmounts(totalLanded, other.totalLanded) &&
          areSameMoneyAmounts(totalRegularPay, other.totalRegularPay) &&
          hasWithheldPartnerAmount == other.hasWithheldPartnerAmount &&
          viewer == other.viewer &&
          partner == other.partner;

  @override
  int get hashCode => Object.hash(
        moneyAmountInPaise(totalLanded),
        moneyAmountInPaise(totalRegularPay),
        hasWithheldPartnerAmount,
        viewer,
        partner,
      );
}

/// Builds the income count summary line (`"2 salaries · 1 freelance job"`,
/// `"2 salaries"`, `"1 salary"`, `"1 on the way"`, `"Nothing in yet"`, matching
/// Figma `486:12083`, `486:12890`, and `spends.js:52`).
String formatIncomeCountLine({
  required int landedSalaryCount,
  required List<String> landedOneTimeCategories,
  required int expectedCount,
}) {
  final parts = <String>[];
  if (landedSalaryCount > 0) {
    parts.add(
      '$landedSalaryCount ${landedSalaryCount == 1 ? 'salary' : 'salaries'}',
    );
  }
  if (landedOneTimeCategories.isNotEmpty) {
    final normalized = landedOneTimeCategories
        .map((c) => normalizeIncomeCategory(c, fallbackKind: IncomeKind.oneTime))
        .toList(growable: false);
    final n = normalized.length;
    final allSame = normalized.every(
      (c) => c.toLowerCase() == normalized.first.toLowerCase(),
    );
    if (allSame) {
      final lower = normalized.first.toLowerCase();
      if (lower == 'freelance') {
        parts.add('$n freelance ${n == 1 ? 'job' : 'jobs'}');
      } else if (lower == 'bonus') {
        parts.add('$n ${n == 1 ? 'bonus' : 'bonuses'}');
      } else if (lower == 'gift') {
        parts.add('$n ${n == 1 ? 'gift' : 'gifts'}');
      } else {
        parts.add('$n one-time');
      }
    } else {
      parts.add('$n one-time');
    }
  }
  if (expectedCount > 0) {
    parts.add('$expectedCount on the way');
  }
  if (parts.isEmpty) {
    return 'Nothing in yet';
  }
  return parts.join(' · ');
}

/// Complete monthly income summary (`V3.3b` item 2).
@immutable
class MonthIncomeFigures {
  final String month;
  final String monthName;
  final String monthShort;

  /// Sum of **landed** incomes in [month] (`₹5,50,000` in Figma `486:12083` &
  /// `486:12890`). Expected and skipped incomes do not count until they land.
  final double incomeThisMonth;

  /// Sum of **expected** (not yet landed) incomes in [month].
  final double expectedThisMonth;

  /// Sum of active monthly salaries / recurring monthly pay in [month]
  /// (`₹5,10,000` -> `"₹5.1L salaries a month"` in Figma `486:12890`).
  final double regularPay;

  /// Count line (`"2 salaries · 1 freelance job"`, `"Nothing in yet"`, ...).
  final String countLine;

  /// Landed income rows in [month] (`"WHERE IT CAME FROM"`).
  final List<IncomeMonthItem> landedItems;

  /// Expected income rows in [month] (`"ON THE WAY"`).
  final List<IncomeMonthItem> expectedItems;

  /// Monthly incomes skipped for [month] (`V3.16f`, `"Skipped in <Month>"`).
  final List<IncomeMonthItem> skippedItems;

  /// Per-person earnings respecting `visibility == 'total'`.
  final WhoEarnsWhat whoEarnsWhat;

  MonthIncomeFigures({
    required this.month,
    required this.monthName,
    required this.monthShort,
    required this.incomeThisMonth,
    required this.expectedThisMonth,
    required this.regularPay,
    required this.countLine,
    required List<IncomeMonthItem> landedItems,
    required List<IncomeMonthItem> expectedItems,
    List<IncomeMonthItem> skippedItems = const <IncomeMonthItem>[],
    required this.whoEarnsWhat,
  })  : landedItems = List<IncomeMonthItem>.unmodifiable(landedItems),
        expectedItems = List<IncomeMonthItem>.unmodifiable(expectedItems),
        skippedItems = List<IncomeMonthItem>.unmodifiable(skippedItems);

  bool get hasLandedIncome => moneyAmountInPaise(incomeThisMonth) > 0;
  bool get hasRegularPay => moneyAmountInPaise(regularPay) > 0;
  bool get hasAnyActiveIncome =>
      landedItems.isNotEmpty || expectedItems.isNotEmpty || hasRegularPay;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MonthIncomeFigures &&
          month == other.month &&
          areSameMoneyAmounts(incomeThisMonth, other.incomeThisMonth) &&
          areSameMoneyAmounts(expectedThisMonth, other.expectedThisMonth) &&
          areSameMoneyAmounts(regularPay, other.regularPay) &&
          countLine == other.countLine &&
          listEquals(landedItems, other.landedItems) &&
          listEquals(expectedItems, other.expectedItems) &&
          listEquals(skippedItems, other.skippedItems) &&
          whoEarnsWhat == other.whoEarnsWhat;

  @override
  int get hashCode => Object.hash(
        month,
        moneyAmountInPaise(incomeThisMonth),
        moneyAmountInPaise(expectedThisMonth),
        moneyAmountInPaise(regularPay),
        countLine,
        Object.hashAll(landedItems),
        Object.hashAll(expectedItems),
        Object.hashAll(skippedItems),
        whoEarnsWhat,
      );
}

/// Pure calculation of [MonthIncomeFigures] (including [WhoEarnsWhat]) for
/// `'YYYY-MM'` [month] as of [today] (`V3.3b` item 2).
MonthIncomeFigures computeMonthIncomeFigures({
  required String month,
  required DateTime today,
  required Iterable<LocalIncome> incomes,
  required Iterable<LocalIncomeAmount> amounts,
  Iterable<LocalIncomeReceipt> receipts = const <LocalIncomeReceipt>[],
  String? currentUserId,
  String? partnerUserId,
  String viewerLabel = 'You',
  String partnerLabel = kYourPartner,
  String? viewerProfileName,
  String? partnerProfileName,
  bool hasPartner = true,
}) {
  final parsed = parseIncomeMonthKey(month);
  final monthName = fullSpendMonthName(parsed.month);
  final monthShort = shortSpendMonthName(parsed.month);
  final cleanPartnerLabel =
      partnerLabel.trim().isNotEmpty ? partnerLabel.trim() : kYourPartner;

  var landedTotalPaise = 0;
  var expectedTotalPaise = 0;
  var regularPayPaise = 0;

  var viewerLandedPaise = 0;
  var partnerLandedPaise = 0;
  var viewerRegularPaise = 0;
  var partnerRegularPaise = 0;

  var viewerLandedCount = 0;
  var partnerLandedCount = 0;
  var viewerMonthlyCount = 0;
  var partnerMonthlyCount = 0;

  var partnerHasWithheld = false;
  var landedSalaryCount = 0;
  final landedOneTimeCategories = <String>[];
  var expectedCount = 0;

  final rawLandedEntries = <({
    LocalIncome income,
    IncomeMonthResolution resolution,
    bool isViewer,
    bool isWithheld,
    int amountPaise,
  })>[];
  final expectedItems = <IncomeMonthItem>[];
  final skippedItems = <IncomeMonthItem>[];

  for (final income in incomes) {
    final res = resolveIncomeStatusForMonth(
      income: income,
      month: month,
      today: today,
      amounts: amounts,
      receipts: receipts,
    );
    if (!res.isActive) continue;

    final isViewer = isIncomeEarnedByViewer(
      income,
      currentUserId: currentUserId,
      partnerUserId: partnerUserId,
      viewerProfileName: viewerProfileName,
      partnerProfileName: partnerProfileName,
      hasPartner: hasPartner,
    );
    final isWithheld = !isViewer &&
        IncomeVisibility.fromWire(income.visibility) == IncomeVisibility.total;
    final ownerText = isViewer ? viewerLabel : cleanPartnerLabel;

    // Contractual regular pay: active non-skipped monthly incomes in `month`.
    if (income.kind == IncomeKind.monthly.wireValue &&
        !res.isSkipped &&
        isMonthlyIncomeActiveInMonth(income: income, month: res.creditMonth)) {
      final schedPaise = moneyAmountInPaise(res.scheduledAmount ?? 0.0);
      if (schedPaise > 0) {
        regularPayPaise += schedPaise;
        if (isViewer) {
          viewerRegularPaise += schedPaise;
          viewerMonthlyCount += 1;
        } else {
          partnerRegularPaise += schedPaise;
          partnerMonthlyCount += 1;
          if (isWithheld) {
            partnerHasWithheld = true;
          }
        }
      }
    }

    if (res.isLanded) {
      final effPaise = moneyAmountInPaise(res.effectiveAmount ?? 0.0);
      if (effPaise <= 0) continue;

      landedTotalPaise += effPaise;
      if (isViewer) {
        viewerLandedPaise += effPaise;
        viewerLandedCount += 1;
      } else {
        partnerLandedPaise += effPaise;
        partnerLandedCount += 1;
        if (isWithheld) {
          partnerHasWithheld = true;
        }
      }

      if (income.kind == IncomeKind.monthly.wireValue) {
        landedSalaryCount += 1;
      } else {
        landedOneTimeCategories.add(income.category);
      }

      rawLandedEntries.add((
        income: income,
        resolution: res,
        isViewer: isViewer,
        isWithheld: isWithheld,
        amountPaise: effPaise,
      ));
    } else if (res.isSkipped) {
      final skipPaise = moneyAmountInPaise(res.scheduledAmount ?? 0.0);
      if (skipPaise <= 0) continue;
      final source = income.source.trim();
      skippedItems.add(
        IncomeMonthItem(
          income: income,
          resolution: res,
          isViewer: isViewer,
          ownerLabel: ownerText,
          titleLabel: '${income.name} · $ownerText',
          subtitleLabel: [
            if (source.isNotEmpty) source,
            'Every month',
          ].join(' · '),
          isAmountWithheld: isWithheld,
          visibleAmount: isWithheld ? null : paiseToRupees(skipPaise),
          landedSharePercent: 0,
        ),
      );
    } else if (res.isExpected) {
      final expPaise = moneyAmountInPaise(res.effectiveAmount ?? 0.0);
      if (expPaise <= 0) continue;

      expectedTotalPaise += expPaise;
      expectedCount += 1;
      if (!isViewer && isWithheld) {
        partnerHasWithheld = true;
      }

      final dateStr = _formatIncomeDateLabel(res.scheduledDate);
      final isMonthly = income.kind == IncomeKind.monthly.wireValue;
      final subParts = <String>[
        if (dateStr.isNotEmpty) 'Expected $dateStr',
        if (isMonthly && income.source.trim().isNotEmpty) income.source.trim(),
        if (!isMonthly)
          normalizeIncomeCategory(
            income.category,
            fallbackKind: IncomeKind.oneTime,
          ),
      ];
      expectedItems.add(
        IncomeMonthItem(
          income: income,
          resolution: res,
          isViewer: isViewer,
          ownerLabel: ownerText,
          titleLabel: '${income.name} · $ownerText',
          subtitleLabel: subParts.join(' · '),
          isAmountWithheld: isWithheld,
          visibleAmount: isWithheld ? null : paiseToRupees(expPaise),
          landedSharePercent: 0,
        ),
      );
    }
  }

  // Sort landed rows chronologically by landed/scheduled date ascending, then
  // monthly before one-time, then amount descending (matching 486:12890:
  // Salary · You 1 Oct, Salary · Ancy 1 Oct, Logo for Ria's café 21 Oct).
  rawLandedEntries.sort((a, b) {
    final dateA = a.resolution.landedOn ?? a.resolution.scheduledDate ?? '';
    final dateB = b.resolution.landedOn ?? b.resolution.scheduledDate ?? '';
    final dateCmp = dateA.compareTo(dateB);
    if (dateCmp != 0) return dateCmp;
    final kindA = a.income.kind == IncomeKind.monthly.wireValue ? 0 : 1;
    final kindB = b.income.kind == IncomeKind.monthly.wireValue ? 0 : 1;
    if (kindA != kindB) return kindA.compareTo(kindB);
    if (a.isViewer != b.isViewer) return a.isViewer ? -1 : 1;
    final amtCmp = b.amountPaise.compareTo(a.amountPaise);
    if (amtCmp != 0) return amtCmp;
    return a.income.id.compareTo(b.income.id);
  });

  expectedItems.sort((a, b) {
    final dateA = a.resolution.scheduledDate ?? '';
    final dateB = b.resolution.scheduledDate ?? '';
    final cmp = dateA.compareTo(dateB);
    return cmp != 0 ? cmp : a.income.id.compareTo(b.income.id);
  });

  final rowShares = largestRemainderShares(
    rawLandedEntries.map((e) => e.amountPaise).toList(growable: false),
  );

  final landedItems = <IncomeMonthItem>[];
  for (var i = 0; i < rawLandedEntries.length; i++) {
    final entry = rawLandedEntries[i];
    final income = entry.income;
    final ownerText = entry.isViewer ? viewerLabel : cleanPartnerLabel;
    final dateStr = _formatIncomeDateLabel(
      entry.resolution.landedOn ?? entry.resolution.scheduledDate,
    );
    final isMonthly = income.kind == IncomeKind.monthly.wireValue;
    final subParts = <String>[
      if (dateStr.isNotEmpty) dateStr,
      if (isMonthly && income.source.trim().isNotEmpty) income.source.trim(),
      if (!isMonthly)
        normalizeIncomeCategory(
          income.category,
          fallbackKind: IncomeKind.oneTime,
        ),
      isMonthly ? 'Every month' : 'One-time',
    ];

    landedItems.add(
      IncomeMonthItem(
        income: income,
        resolution: entry.resolution,
        isViewer: entry.isViewer,
        ownerLabel: ownerText,
        titleLabel: '${income.name} · $ownerText',
        subtitleLabel: subParts.join(' · '),
        isAmountWithheld: entry.isWithheld,
        visibleAmount:
            entry.isWithheld ? null : paiseToRupees(entry.amountPaise),
        landedSharePercent: rowShares[i],
      ),
    );
  }

  final personLandedShares = largestRemainderShares(<num>[
    viewerLandedPaise,
    partnerLandedPaise,
  ]);
  final personRegularShares = largestRemainderShares(<num>[
    viewerRegularPaise,
    partnerRegularPaise,
  ]);

  final viewerEarnings = PersonEarnings(
    userId: currentUserId,
    label: viewerLabel,
    isViewer: true,
    isAmountWithheld: false,
    visibleLandedAmount: paiseToRupees(viewerLandedPaise),
    visibleRegularPay: paiseToRupees(viewerRegularPaise),
    visibleLandedSharePercent: personLandedShares[0],
    visibleRegularPaySharePercent: personRegularShares[0],
    landedCount: viewerLandedCount,
    monthlyCount: viewerMonthlyCount,
  );

  final includePartner = hasPartner ||
      partnerLandedPaise > 0 ||
      partnerRegularPaise > 0 ||
      partnerHasWithheld;
  final partnerEarnings = includePartner
      ? PersonEarnings(
          userId: partnerUserId,
          label: cleanPartnerLabel,
          isViewer: false,
          isAmountWithheld: partnerHasWithheld,
          visibleLandedAmount: partnerHasWithheld
              ? null
              : paiseToRupees(partnerLandedPaise),
          visibleRegularPay: partnerHasWithheld
              ? null
              : paiseToRupees(partnerRegularPaise),
          visibleLandedSharePercent:
              partnerHasWithheld ? null : personLandedShares[1],
          visibleRegularPaySharePercent:
              partnerHasWithheld ? null : personRegularShares[1],
          landedCount: partnerLandedCount,
          monthlyCount: partnerMonthlyCount,
        )
      : null;

  final whoEarns = WhoEarnsWhat(
    totalLanded: paiseToRupees(landedTotalPaise),
    totalRegularPay: paiseToRupees(regularPayPaise),
    hasWithheldPartnerAmount: partnerHasWithheld,
    viewer: viewerEarnings,
    partner: partnerEarnings,
  );

  final countLine = formatIncomeCountLine(
    landedSalaryCount: landedSalaryCount,
    landedOneTimeCategories: landedOneTimeCategories,
    expectedCount: expectedCount,
  );

  return MonthIncomeFigures(
    month: month,
    monthName: monthName,
    monthShort: monthShort,
    incomeThisMonth: paiseToRupees(landedTotalPaise),
    expectedThisMonth: paiseToRupees(expectedTotalPaise),
    regularPay: paiseToRupees(regularPayPaise),
    countLine: countLine,
    landedItems: landedItems,
    expectedItems: expectedItems,
    skippedItems: skippedItems,
    whoEarnsWhat: whoEarns,
  );
}

// =============================================================================
// 3. PAYDAY (`V3.3b` item 3; `03-rules-and-maths.md` § Money and income)
// =============================================================================

/// Wording branch resolved by [computePayday] (`V3.3b` item 3).
enum PaydayStatusKind {
  /// Both people have a monthly salary landing on the same next date: `"Payday in"`.
  bothSameDay,

  /// Next salary date belongs to the viewer: `"Your pay in"`.
  viewerNext,

  /// Next salary date belongs to the partner: `"<Name>’s pay in"`.
  partnerNext,

  /// No monthly salary; next expected money has a date: `"Expected in"`.
  expectedMoney,

  /// No monthly salary and no upcoming expected money: `"Next money · Add a date"`.
  noDate,
}

/// Computed payday countdown & wording (`V3.3b` item 3; `486:12083`, `486:12890`,
/// `wave1.js:301-308`).
@immutable
class PaydaySummary {
  final PaydayStatusKind kind;

  /// Header label (`'Payday in'`, `'Your pay in'`, `'Ancy’s pay in'`,
  /// `'Expected in'`, or `'Next money'`).
  final String label;

  /// Calendar days from `today` to [nextDate] (`0` when today, `null` when
  /// [PaydayStatusKind.noDate]).
  final int? days;

  /// Resolved UTC calendar date of the next payday / expected money (`29..31`
  /// clamped to the month's real last day, e.g. `28 Feb` or `29 Feb`), or `null`
  /// when [PaydayStatusKind.noDate].
  final DateTime? nextDate;

  /// Value readout (`'11 days'`, `'1 day'`, `'Today'`, or `'Add a date'`).
  final String valueLabel;

  /// Single-line combined phrase (`'Payday in 11 days'`, `'Your pay in 5 days'`,
  /// `'Ancy’s pay in 3 days'`, `'Expected in 7 days'`, `'Next money · Add a date'`).
  final String fullLabel;

  /// Budget month (`'YYYY-MM'`) the soonest salary on [nextDate] counts for
  /// (`V3.10c`): the month after [nextDate] for a `next_month` salary,
  /// otherwise [nextDate]'s own month. `null` without a salary date.
  final String? countsForMonth;

  const PaydaySummary({
    required this.kind,
    required this.label,
    required this.days,
    required this.nextDate,
    required this.valueLabel,
    required this.fullLabel,
    this.countsForMonth,
  });

  bool get hasDate => nextDate != null && days != null;
  bool get isToday => days == 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PaydaySummary &&
          kind == other.kind &&
          label == other.label &&
          days == other.days &&
          nextDate == other.nextDate &&
          valueLabel == other.valueLabel &&
          fullLabel == other.fullLabel &&
          countsForMonth == other.countsForMonth;

  @override
  int get hashCode => Object.hash(
        kind,
        label,
        days,
        nextDate,
        valueLabel,
        fullLabel,
        countsForMonth,
      );
}

DateTime? _resolveNextMonthlyPaydayOnOrAfter({
  required LocalIncome income,
  required DateTime todayUtc,
  required Iterable<LocalIncomeAmount> amounts,
  required Iterable<LocalIncomeReceipt> receipts,
}) {
  if (income.kind != IncomeKind.monthly.wireValue) return null;
  final rawDay = income.dayOfMonth;
  if (rawDay == null || !isValidIncomeDayOfMonth(rawDay)) return null;

  // Scan up to 24 calendar months starting from `todayUtc`'s month.
  for (var offset = 0; offset < 24; offset++) {
    final probeMonthStart =
        DateTime.utc(todayUtc.year, todayUtc.month + offset, 1);
    final monthKey = formatIncomeMonthKey(probeMonthStart);
    if (!isMonthlyIncomeActiveInMonth(income: income, month: monthKey)) {
      continue;
    }

    // Pay days are credit dates (`V3.10c`): read the calendar month as-is.
    final res = resolveIncomeStatusForCreditMonth(
      income: income,
      month: monthKey,
      today: todayUtc,
      amounts: amounts,
      receipts: receipts,
    );
    if (!res.isActive || res.isSkipped) continue;

    final effectiveDay = resolveMonthlyPaydayDay(
      year: probeMonthStart.year,
      month: probeMonthStart.month,
      dayOfMonth: rawDay,
    );
    final paydayUtc = DateTime.utc(
      probeMonthStart.year,
      probeMonthStart.month,
      effectiveDay,
    );
    if (!paydayUtc.isBefore(todayUtc)) {
      return paydayUtc;
    }
  }
  return null;
}

String _formatPaydayDaysValue(int days) {
  if (days <= 0) return 'Today';
  return '$days ${days == 1 ? 'day' : 'days'}';
}

/// Pure calculation of [PaydaySummary] as of [today] (`V3.3b` item 3):
/// - Both people on the same soonest salary date -> `"Payday in"`.
/// - Otherwise -> `"Your pay in"` or `"<Name>’s pay in"`.
/// - No active upcoming salary -> `"Expected in"` the next expected money, else
///   `"Next money · Add a date"`.
/// - Clamps `dayOfMonth` `29..31` to real month ends (`28`/`29` Feb, `30` Apr).
PaydaySummary computePayday({
  required DateTime today,
  required Iterable<LocalIncome> incomes,
  required Iterable<LocalIncomeAmount> amounts,
  Iterable<LocalIncomeReceipt> receipts = const <LocalIncomeReceipt>[],
  String? currentUserId,
  String? partnerUserId,
  String partnerLabel = kYourPartner,
  String? viewerProfileName,
  String? partnerProfileName,
  bool hasPartner = true,
}) {
  final todayUtc = DateTime.utc(today.year, today.month, today.day);
  final todayKey = formatIncomeDateKey(todayUtc);
  final cleanPartner =
      partnerLabel.trim().isNotEmpty ? partnerLabel.trim() : kYourPartner;

  final salaryCandidates = <({
    LocalIncome income,
    DateTime paydayUtc,
    int days,
    bool isViewer,
  })>[];

  for (final income in incomes) {
    if (income.kind != IncomeKind.monthly.wireValue) continue;
    final nextPayday = _resolveNextMonthlyPaydayOnOrAfter(
      income: income,
      todayUtc: todayUtc,
      amounts: amounts,
      receipts: receipts,
    );
    if (nextPayday == null) continue;
    final isViewer = isIncomeEarnedByViewer(
      income,
      currentUserId: currentUserId,
      partnerUserId: partnerUserId,
      viewerProfileName: viewerProfileName,
      partnerProfileName: partnerProfileName,
      hasPartner: hasPartner,
    );
    salaryCandidates.add((
      income: income,
      paydayUtc: nextPayday,
      days: nextPayday.difference(todayUtc).inDays,
      isViewer: isViewer,
    ));
  }

  if (salaryCandidates.isNotEmpty) {
    salaryCandidates.sort((a, b) {
      final dCmp = a.days.compareTo(b.days);
      if (dCmp != 0) return dCmp;
      if (a.isViewer != b.isViewer) return a.isViewer ? -1 : 1;
      return a.income.id.compareTo(b.income.id);
    });

    final soonestDays = salaryCandidates.first.days;
    final soonestDate = salaryCandidates.first.paydayUtc;
    final onSoonestDay = salaryCandidates
        .where((c) => c.days == soonestDays)
        .toList(growable: false);
    final hasViewer = onSoonestDay.any((c) => c.isViewer);
    final hasPartnerOnDay = onSoonestDay.any((c) => !c.isViewer);

    final PaydayStatusKind kind;
    final String label;
    if (hasViewer && hasPartnerOnDay) {
      kind = PaydayStatusKind.bothSameDay;
      label = 'Payday in';
    } else if (hasViewer) {
      kind = PaydayStatusKind.viewerNext;
      label = 'Your pay in';
    } else {
      kind = PaydayStatusKind.partnerNext;
      label = '$cleanPartner’s pay in';
    }

    final valLabel = _formatPaydayDaysValue(soonestDays);
    final full = soonestDays == 0 ? '$label · Today' : '$label $valLabel';

    return PaydaySummary(
      kind: kind,
      label: label,
      days: soonestDays,
      nextDate: soonestDate,
      valueLabel: valLabel,
      fullLabel: full,
      countsForMonth: incomeCountsForMonth(
        income: salaryCandidates.first.income,
        creditMonth: formatIncomeMonthKey(soonestDate),
      ),
    );
  }

  // No active monthly salary -> find the soonest upcoming expected money.
  final expectedDates = <DateTime>[];
  for (final income in incomes) {
    if (income.kind != IncomeKind.oneTime.wireValue) continue;
    final receivedOn = income.receivedOn;
    if (receivedOn == null || !isValidIncomeDateKey(receivedOn)) continue;
    if (receivedOn.compareTo(todayKey) < 0) continue;

    final monthKey = receivedOn.substring(0, 7);
    final res = resolveIncomeStatusForMonth(
      income: income,
      month: monthKey,
      today: todayUtc,
      amounts: amounts,
      receipts: receipts,
    );
    if (res.isExpected && moneyAmountInPaise(res.effectiveAmount ?? 0.0) > 0) {
      expectedDates.add(parseIncomeDateKey(receivedOn));
    }
  }

  if (expectedDates.isNotEmpty) {
    expectedDates.sort();
    final nextDate = expectedDates.first;
    final days = nextDate.difference(todayUtc).inDays;
    final valLabel = _formatPaydayDaysValue(days);
    final full = days == 0 ? 'Expected in · Today' : 'Expected in $valLabel';

    return PaydaySummary(
      kind: PaydayStatusKind.expectedMoney,
      label: 'Expected in',
      days: days,
      nextDate: nextDate,
      valueLabel: valLabel,
      fullLabel: full,
    );
  }

  return const PaydaySummary(
    kind: PaydayStatusKind.noDate,
    label: 'Next money',
    days: null,
    nextDate: null,
    valueLabel: 'Add a date',
    fullLabel: 'Next money · Add a date',
  );
}

// =============================================================================
// 4. MONEY OVERVIEW SPLIT (`V3.3b` item 4; Figma `486:12083`)
// =============================================================================

/// Ordered slice identifier in [MoneyOverviewSplit] (`Left`, `Saved`, `Spends`,
/// `Loans`, `Bills` from left to right / top to bottom in `486:12083`).
///
/// [label] is display only (never stored, sorted or exported). The enum name
/// `others` stays as it is; change 26 renamed only the words on screen.
enum MoneyOverviewSliceKind {
  left('Left'),
  saved('Saved'),
  others('Spends'),
  loans('Loans'),
  bills('Bills');

  final String label;
  const MoneyOverviewSliceKind(this.label);
}

/// Single slice in [MoneyOverviewSplit] (`486:12096`).
@immutable
class MoneyOverviewSlice {
  final MoneyOverviewSliceKind kind;
  final double amount;

  const MoneyOverviewSlice({
    required this.kind,
    required this.amount,
  });

  String get label => kind.label;

  /// Compact chart label formatted through `V3.0b` (`₹2.07L`, `−₹2.24L`, `₹38.4K`).
  String formattedCompact({String symbol = '₹'}) =>
      formatCoveCurrency(amount, symbol, compact: true);

  /// Converts this slice to a [V3SplitBarItem] using WCAG-passing [V3Colors] tokens.
  V3SplitBarItem toSplitBarItem() {
    switch (kind) {
      case MoneyOverviewSliceKind.left:
        return V3SplitBarItem(
          label: kind.label,
          amount: amount,
          barColor: V3Colors.burnt,
          ruleColor: V3Colors.burnt,
          amountColor: V3Colors.burnt,
        );
      case MoneyOverviewSliceKind.saved:
        return V3SplitBarItem(
          label: kind.label,
          amount: amount,
          barColor: V3Colors.good,
          ruleColor: V3Colors.good,
          amountColor: V3Colors.goodTextOnBg,
        );
      case MoneyOverviewSliceKind.others:
        return V3SplitBarItem(
          label: kind.label,
          amount: amount,
          barColor: V3Colors.ink,
          ruleColor: V3Colors.ink,
          amountColor: V3Colors.ink,
        );
      case MoneyOverviewSliceKind.loans:
        return V3SplitBarItem(
          label: kind.label,
          amount: amount,
          barColor: V3Colors.midMark,
          ruleColor: V3Colors.midMark,
          amountColor: V3Colors.graphite,
        );
      case MoneyOverviewSliceKind.bills:
        return V3SplitBarItem(
          label: kind.label,
          amount: amount,
          barColor: V3Colors.billsFillMark,
          ruleColor: V3Colors.billsFillMark,
          amountColor: V3Colors.billsText,
        );
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MoneyOverviewSlice &&
          kind == other.kind &&
          areSameMoneyAmounts(amount, other.amount);

  @override
  int get hashCode => Object.hash(kind, moneyAmountInPaise(amount));
}

/// Computed actuals split and expense breakdown for the Money overview page
/// (`V3.3b` item 4; Figma `486:12083`).
@immutable
class MoneyOverviewSplit {
  final double incomeLanded;

  /// `incomeLanded − saved − others − loans − bills` (negative allowed and
  /// formatted with `U+2212` `−` via `formatCoveAmount` / `CoveAmount`).
  final double left;

  final double saved;

  /// Day-to-day spends so far in the month (`Spends` in `486:12083`).
  final double others;

  final double loans;
  final double bills;

  /// `others + loans + bills` (savings are **not** expenses).
  final double expenses;

  /// Largest-remainder share (`0..100`) of [expenses] for `Bills` (`45%` in `486:12083`).
  final int billsSharePercent;

  /// Largest-remainder share (`0..100`) of [expenses] for `Loans` (`43%` in `486:12083`).
  final int loansSharePercent;

  /// Largest-remainder share (`0..100`) of [expenses] for `Other` (`12%` in `486:12083`).
  final int otherSharePercent;

  /// `false` when `MoneySavingsSource` has no savings records (so `V3.3e`
  /// omits the `Saved` row and closes up the staircase).
  final bool hasSavedData;

  /// All five staircase slices in exact left-to-right frame order:
  /// `[Left, Saved, Spends, Loans, Bills]`.
  final List<MoneyOverviewSlice> allSlices;

  /// Staircase slices visible on screen (`Saved` omitted when `!hasSavedData`).
  final List<MoneyOverviewSlice> visibleSlices;

  MoneyOverviewSplit({
    required this.incomeLanded,
    required this.left,
    required this.saved,
    required this.others,
    required this.loans,
    required this.bills,
    required this.expenses,
    required this.billsSharePercent,
    required this.loansSharePercent,
    required this.otherSharePercent,
    required this.hasSavedData,
    required List<MoneyOverviewSlice> allSlices,
    required List<MoneyOverviewSlice> visibleSlices,
  })  : allSlices = List<MoneyOverviewSlice>.unmodifiable(allSlices),
        visibleSlices = List<MoneyOverviewSlice>.unmodifiable(visibleSlices);

  bool get isLeftNegative => moneyAmountInPaise(left) < 0;

  /// Compact `Left` readout (`₹2.07L` or `−₹2.24L`).
  String formattedLeftCompact({String symbol = '₹'}) =>
      formatCoveCurrency(left, symbol, compact: true);

  /// Full `Left` readout (`₹2,07,363` or `−₹2,23,637`).
  String formattedLeftFull({String symbol = '₹'}) =>
      formatCoveCurrency(left, symbol, compact: false);

  /// Full `Expenses` hero readout (`₹3,23,637`).
  String formattedExpensesFull({String symbol = '₹'}) =>
      formatCoveCurrency(expenses, symbol, compact: false);

  List<V3SplitBarItem> toVisibleSplitBarItems() =>
      visibleSlices.map((s) => s.toSplitBarItem()).toList(growable: false);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MoneyOverviewSplit &&
          areSameMoneyAmounts(incomeLanded, other.incomeLanded) &&
          areSameMoneyAmounts(left, other.left) &&
          areSameMoneyAmounts(saved, other.saved) &&
          areSameMoneyAmounts(others, other.others) &&
          areSameMoneyAmounts(loans, other.loans) &&
          areSameMoneyAmounts(bills, other.bills) &&
          areSameMoneyAmounts(expenses, other.expenses) &&
          billsSharePercent == other.billsSharePercent &&
          loansSharePercent == other.loansSharePercent &&
          otherSharePercent == other.otherSharePercent &&
          hasSavedData == other.hasSavedData &&
          listEquals(allSlices, other.allSlices) &&
          listEquals(visibleSlices, other.visibleSlices);

  @override
  int get hashCode => Object.hash(
        moneyAmountInPaise(incomeLanded),
        moneyAmountInPaise(left),
        moneyAmountInPaise(saved),
        moneyAmountInPaise(others),
        moneyAmountInPaise(loans),
        moneyAmountInPaise(bills),
        moneyAmountInPaise(expenses),
        billsSharePercent,
        loansSharePercent,
        otherSharePercent,
        hasSavedData,
      );
}

/// Pure calculation of [MoneyOverviewSplit] (`V3.3b` item 4).
MoneyOverviewSplit computeMoneyOverviewSplit({
  required double incomeLanded,
  required double saved,
  required double others,
  required double loans,
  required double bills,
  bool hasSavedData = false,
}) {
  final incomePaise = math.max(0, moneyAmountInPaise(incomeLanded));
  final savedPaise = math.max(0, moneyAmountInPaise(saved));
  final othersPaise = math.max(0, moneyAmountInPaise(others));
  final loansPaise = math.max(0, moneyAmountInPaise(loans));
  final billsPaise = math.max(0, moneyAmountInPaise(bills));

  final leftPaise =
      incomePaise - savedPaise - othersPaise - loansPaise - billsPaise;
  final expensesPaise = othersPaise + loansPaise + billsPaise;

  final shares = largestRemainderShares(<num>[
    billsPaise,
    loansPaise,
    othersPaise,
  ]);

  final leftRupees = paiseToRupees(leftPaise);
  final savedRupees = paiseToRupees(savedPaise);
  final othersRupees = paiseToRupees(othersPaise);
  final loansRupees = paiseToRupees(loansPaise);
  final billsRupees = paiseToRupees(billsPaise);

  final all = <MoneyOverviewSlice>[
    MoneyOverviewSlice(kind: MoneyOverviewSliceKind.left, amount: leftRupees),
    MoneyOverviewSlice(kind: MoneyOverviewSliceKind.saved, amount: savedRupees),
    MoneyOverviewSlice(
      kind: MoneyOverviewSliceKind.others,
      amount: othersRupees,
    ),
    MoneyOverviewSlice(kind: MoneyOverviewSliceKind.loans, amount: loansRupees),
    MoneyOverviewSlice(kind: MoneyOverviewSliceKind.bills, amount: billsRupees),
  ];

  final visible = <MoneyOverviewSlice>[
    all[0],
    if (hasSavedData) all[1],
    all[2],
    all[3],
    all[4],
  ];

  return MoneyOverviewSplit(
    incomeLanded: paiseToRupees(incomePaise),
    left: leftRupees,
    saved: savedRupees,
    others: othersRupees,
    loans: loansRupees,
    bills: billsRupees,
    expenses: paiseToRupees(expensesPaise),
    billsSharePercent: shares[0],
    loansSharePercent: shares[1],
    otherSharePercent: shares[2],
    hasSavedData: hasSavedData,
    allSlices: all,
    visibleSlices: visible,
  );
}

// =============================================================================
// 5. PAY PLAN (`V3.3b` item 5; Figma `486:12890` & `486:12632`)
// =============================================================================

/// Ordered slice identifier in [PayPlan] (`No job yet`, `Savings`,
/// `Spend budget`, `Loans`, `Bills` in `486:12890`).
enum PayPlanSliceKind {
  noJobYet('Unplanned'),
  savings('Savings'),
  spendBudget('Spend budget'),
  loans('Loans'),
  bills('Bills');

  final String label;
  const PayPlanSliceKind(this.label);
}

/// Single slice in [PayPlan] (`486:12890` `"WHERE THE PAY GOES"`).
@immutable
class PayPlanSlice {
  final PayPlanSliceKind kind;
  final double amount;
  final int shareOfPayPercent;

  const PayPlanSlice({
    required this.kind,
    required this.amount,
    required this.shareOfPayPercent,
  });

  String get label => kind.label;

  V3SplitBarItem toSplitBarItem() {
    switch (kind) {
      case PayPlanSliceKind.noJobYet:
        return V3SplitBarItem(
          label: kind.label,
          amount: amount,
          barColor: V3Colors.burnt,
          ruleColor: V3Colors.burnt,
          amountColor: V3Colors.burnt,
        );
      case PayPlanSliceKind.savings:
        return V3SplitBarItem(
          label: kind.label,
          amount: amount,
          barColor: V3Colors.good,
          ruleColor: V3Colors.good,
          amountColor: V3Colors.goodTextOnBg,
        );
      case PayPlanSliceKind.spendBudget:
        return V3SplitBarItem(
          label: kind.label,
          amount: amount,
          barColor: V3Colors.ink,
          ruleColor: V3Colors.ink,
          amountColor: V3Colors.ink,
        );
      case PayPlanSliceKind.loans:
        return V3SplitBarItem(
          label: kind.label,
          amount: amount,
          barColor: V3Colors.midMark,
          ruleColor: V3Colors.midMark,
          amountColor: V3Colors.graphite,
        );
      case PayPlanSliceKind.bills:
        return V3SplitBarItem(
          label: kind.label,
          amount: amount,
          barColor: V3Colors.billsFillMark,
          ruleColor: V3Colors.billsFillMark,
          amountColor: V3Colors.billsText,
        );
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PayPlanSlice &&
          kind == other.kind &&
          areSameMoneyAmounts(amount, other.amount) &&
          shareOfPayPercent == other.shareOfPayPercent;

  @override
  int get hashCode =>
      Object.hash(kind, moneyAmountInPaise(amount), shareOfPayPercent);
}

/// Computed monthly pay plan for `Income` (`486:12890`) and `Give it a job`
/// (`486:12632`) (`V3.3b` item 5).
@immutable
class PayPlan {
  final double regularPay;
  final double bills;
  final double loans;
  final double spendBudget;
  final double savings;
  final double extraAllocatedPerMonth;

  /// Total committed across `bills + loans + spendBudget + savings + extraAllocatedPerMonth`.
  final double plannedTotal;

  /// `max(0, regularPay − plannedTotal)` (**never** below zero).
  final double noJobYet;

  /// Positive overshoot `plannedTotal − regularPay` when `plannedTotal > regularPay`
  /// (`0.0` when within [regularPay]).
  final double overshoot;

  /// Share of [regularPay] with no job yet (`30` in `"30% of pay"` on `486:12632`).
  final int noJobYetSharePercent;
  final int savingsSharePercent;
  final int spendBudgetSharePercent;
  final int loansSharePercent;
  final int billsSharePercent;

  /// `false` when `MoneySavingsSource` has no savings records (so `V3.3d` and
  /// `V3.3h` omit the `Savings` row cleanly).
  final bool hasSavingsData;

  final List<PayPlanSlice> allSlices;
  final List<PayPlanSlice> visibleSlices;

  PayPlan({
    required this.regularPay,
    required this.bills,
    required this.loans,
    required this.spendBudget,
    required this.savings,
    this.extraAllocatedPerMonth = 0.0,
    required this.plannedTotal,
    required this.noJobYet,
    required this.overshoot,
    required this.noJobYetSharePercent,
    required this.savingsSharePercent,
    required this.spendBudgetSharePercent,
    required this.loansSharePercent,
    required this.billsSharePercent,
    required this.hasSavingsData,
    required List<PayPlanSlice> allSlices,
    required List<PayPlanSlice> visibleSlices,
  })  : allSlices = List<PayPlanSlice>.unmodifiable(allSlices),
        visibleSlices = List<PayPlanSlice>.unmodifiable(visibleSlices);

  bool get hasRegularPay => moneyAmountInPaise(regularPay) > 0;
  bool get isOverPay => moneyAmountInPaise(overshoot) > 0;
  bool get hasUnplannedPay => moneyAmountInPaise(noJobYet) > 0;

  /// `"30% of pay"` label for `Give it a job` (`486:12632`).
  String get noJobYetShareLabel => '$noJobYetSharePercent% of pay';

  List<V3SplitBarItem> toVisibleSplitBarItems() =>
      visibleSlices.map((s) => s.toSplitBarItem()).toList(growable: false);

  /// Staircase items for the Income page's `"WHERE THE PAY GOES"` chart
  /// (`V3.3d` items 4, 5 & 7):
  /// - Omits `Savings` while `!hasSavingsData` so the staircase closes up.
  /// - When [isOverPay] (`overshoot > 0`), `"No job yet"` displays the negative
  ///   overshoot (`−₹25.2K` via `U+2212`) in [V3Colors.burnt].
  List<V3SplitBarItem> toIncomePageSplitBarItems() {
    if (!isOverPay) {
      return toVisibleSplitBarItems();
    }
    return visibleSlices.map((slice) {
      if (slice.kind == PayPlanSliceKind.noJobYet) {
        return V3SplitBarItem(
          label: slice.label,
          amount: -overshoot,
          barColor: V3Colors.burnt,
          ruleColor: V3Colors.burnt,
          amountColor: V3Colors.burnt,
        );
      }
      return slice.toSplitBarItem();
    }).toList(growable: false);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PayPlan &&
          areSameMoneyAmounts(regularPay, other.regularPay) &&
          areSameMoneyAmounts(bills, other.bills) &&
          areSameMoneyAmounts(loans, other.loans) &&
          areSameMoneyAmounts(spendBudget, other.spendBudget) &&
          areSameMoneyAmounts(savings, other.savings) &&
          areSameMoneyAmounts(
            extraAllocatedPerMonth,
            other.extraAllocatedPerMonth,
          ) &&
          areSameMoneyAmounts(plannedTotal, other.plannedTotal) &&
          areSameMoneyAmounts(noJobYet, other.noJobYet) &&
          areSameMoneyAmounts(overshoot, other.overshoot) &&
          noJobYetSharePercent == other.noJobYetSharePercent &&
          savingsSharePercent == other.savingsSharePercent &&
          spendBudgetSharePercent == other.spendBudgetSharePercent &&
          loansSharePercent == other.loansSharePercent &&
          billsSharePercent == other.billsSharePercent &&
          hasSavingsData == other.hasSavingsData &&
          listEquals(allSlices, other.allSlices) &&
          listEquals(visibleSlices, other.visibleSlices);

  @override
  int get hashCode => Object.hashAll(<Object?>[
        moneyAmountInPaise(regularPay),
        moneyAmountInPaise(bills),
        moneyAmountInPaise(loans),
        moneyAmountInPaise(spendBudget),
        moneyAmountInPaise(savings),
        moneyAmountInPaise(extraAllocatedPerMonth),
        moneyAmountInPaise(plannedTotal),
        moneyAmountInPaise(noJobYet),
        moneyAmountInPaise(overshoot),
        noJobYetSharePercent,
        savingsSharePercent,
        spendBudgetSharePercent,
        loansSharePercent,
        billsSharePercent,
        hasSavingsData,
      ]);
}

/// Pure calculation of [PayPlan] (`V3.3b` item 5).
PayPlan computePayPlan({
  required double regularPay,
  required double bills,
  required double loans,
  required double? spendBudget,
  required double savings,
  double extraAllocatedPerMonth = 0.0,
  bool hasSavingsData = false,
}) {
  final payPaise = math.max(0, moneyAmountInPaise(regularPay));
  final billsPaise = math.max(0, moneyAmountInPaise(bills));
  final loansPaise = math.max(0, moneyAmountInPaise(loans));
  final budgetPaise = math.max(0, moneyAmountInPaise(spendBudget ?? 0.0));
  final savingsPaise = math.max(0, moneyAmountInPaise(savings));
  final extraPaise = math.max(0, moneyAmountInPaise(extraAllocatedPerMonth));

  final effectiveSavingsPaise = savingsPaise + extraPaise;
  final plannedPaise =
      billsPaise + loansPaise + budgetPaise + effectiveSavingsPaise;
  final deltaPaise = payPaise - plannedPaise;
  final noJobYetPaise = math.max(0, deltaPaise);
  final overshootPaise = math.max(0, -deltaPaise);

  final List<int> shares;
  if (payPaise > 0 && overshootPaise == 0) {
    // Largest-remainder shares of regularPay summing to 100% (`wave1.js:411`
    // and Figma `486:12632`: 29% Bills + 27% Loans + 10% Spend budget +
    // 4% Savings + 30% No job yet = 100%).
    shares = largestRemainderShares(<num>[
      noJobYetPaise,
      effectiveSavingsPaise,
      budgetPaise,
      loansPaise,
      billsPaise,
    ]);
  } else if (plannedPaise > 0) {
    final overShares = largestRemainderShares(<num>[
      effectiveSavingsPaise,
      budgetPaise,
      loansPaise,
      billsPaise,
    ]);
    shares = <int>[0, ...overShares];
  } else {
    shares = const <int>[0, 0, 0, 0, 0];
  }

  final noJobYetRupees = paiseToRupees(noJobYetPaise);
  final effectiveSavingsRupees = paiseToRupees(effectiveSavingsPaise);
  final budgetRupees = paiseToRupees(budgetPaise);
  final loansRupees = paiseToRupees(loansPaise);
  final billsRupees = paiseToRupees(billsPaise);

  final all = <PayPlanSlice>[
    PayPlanSlice(
      kind: PayPlanSliceKind.noJobYet,
      amount: noJobYetRupees,
      shareOfPayPercent: shares[0],
    ),
    PayPlanSlice(
      kind: PayPlanSliceKind.savings,
      amount: effectiveSavingsRupees,
      shareOfPayPercent: shares[1],
    ),
    PayPlanSlice(
      kind: PayPlanSliceKind.spendBudget,
      amount: budgetRupees,
      shareOfPayPercent: shares[2],
    ),
    PayPlanSlice(
      kind: PayPlanSliceKind.loans,
      amount: loansRupees,
      shareOfPayPercent: shares[3],
    ),
    PayPlanSlice(
      kind: PayPlanSliceKind.bills,
      amount: billsRupees,
      shareOfPayPercent: shares[4],
    ),
  ];

  final showSavingsSlice = hasSavingsData || effectiveSavingsPaise > 0;
  final visible = <PayPlanSlice>[
    all[0],
    if (showSavingsSlice) all[1],
    all[2],
    all[3],
    all[4],
  ];

  return PayPlan(
    regularPay: paiseToRupees(payPaise),
    bills: billsRupees,
    loans: loansRupees,
    spendBudget: budgetRupees,
    savings: paiseToRupees(savingsPaise),
    extraAllocatedPerMonth: paiseToRupees(extraPaise),
    plannedTotal: paiseToRupees(plannedPaise),
    noJobYet: noJobYetRupees,
    overshoot: paiseToRupees(overshootPaise),
    noJobYetSharePercent: shares[0],
    savingsSharePercent: shares[1],
    spendBudgetSharePercent: shares[2],
    loansSharePercent: shares[3],
    billsSharePercent: shares[4],
    hasSavingsData: showSavingsSlice,
    allSlices: all,
    visibleSlices: visible,
  );
}

// =============================================================================
// 6. MONEY LEFT FOR THE ADD KEYPAD (`V3.3b` item 6; Figma `486:15469`)
// =============================================================================

/// Computed `"before → after"` Money left pair for the Add spend keypad
/// (`V3.3b` item 6; Figma `486:15469`, unused in UI until `V3.3h` switches it on).
@immutable
class KeypadMoneyLeftPair {
  /// `true` when `incomeLanded > 0` (row stays hidden when `false`).
  final bool hasIncome;

  /// Money left before [pendingAmount] (`₹2,07,363` in `486:15469`).
  final double before;

  /// Money left after subtracting [pendingAmount] (`₹2,06,521` for `₹842` in
  /// `486:15469`).
  final double after;

  /// Pending spend amount typed on the keypad (`>= 0`).
  final double pendingAmount;

  const KeypadMoneyLeftPair({
    required this.hasIncome,
    required this.before,
    required this.after,
    required this.pendingAmount,
  });

  bool get hasPendingAmount => moneyAmountInPaise(pendingAmount) > 0;
  bool get isBeforeNegative => moneyAmountInPaise(before) < 0;
  bool get isAfterNegative => moneyAmountInPaise(after) < 0;

  String formattedBefore({String symbol = '₹'}) =>
      formatCoveCurrency(before, symbol);

  String formattedAfter({String symbol = '₹'}) =>
      formatCoveCurrency(after, symbol);

  /// Formatted readout (`"₹2,07,363 → ₹2,06,521"` when [hasPendingAmount], or
  /// `"₹2,07,363"` when `pendingAmount == 0`).
  String formattedPair({String symbol = '₹'}) {
    final beforeStr = formattedBefore(symbol: symbol);
    if (!hasPendingAmount) return beforeStr;
    return '$beforeStr → ${formattedAfter(symbol: symbol)}';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is KeypadMoneyLeftPair &&
          hasIncome == other.hasIncome &&
          areSameMoneyAmounts(before, other.before) &&
          areSameMoneyAmounts(after, other.after) &&
          areSameMoneyAmounts(pendingAmount, other.pendingAmount);

  @override
  int get hashCode => Object.hash(
        hasIncome,
        moneyAmountInPaise(before),
        moneyAmountInPaise(after),
        moneyAmountInPaise(pendingAmount),
      );
}

/// Pure calculation of Money left (`incomeLanded − bills − emis − savings − spendsSoFar`)
/// (`V3.3b` item 6).
double computeMoneyLeft({
  required double incomeLanded,
  required double bills,
  required double emis,
  required double savings,
  required double spendsSoFar,
}) {
  final inPaise = math.max(0, moneyAmountInPaise(incomeLanded));
  final billsPaise = math.max(0, moneyAmountInPaise(bills));
  final emisPaise = math.max(0, moneyAmountInPaise(emis));
  final savingsPaise = math.max(0, moneyAmountInPaise(savings));
  final spendsPaise = math.max(0, moneyAmountInPaise(spendsSoFar));

  return paiseToRupees(
    inPaise - billsPaise - emisPaise - savingsPaise - spendsPaise,
  );
}

/// Pure calculation of the `"before → after"` Money left pair for a pending
/// keypad spend amount (`V3.3b` item 6; remains unused in UI until `V3.3h`).
KeypadMoneyLeftPair computePendingMoneyLeftPair({
  required double incomeLanded,
  required double bills,
  required double emis,
  required double savings,
  required double spendsSoFar,
  required double pendingAmount,
}) {
  final inPaise = math.max(0, moneyAmountInPaise(incomeLanded));
  final before = computeMoneyLeft(
    incomeLanded: incomeLanded,
    bills: bills,
    emis: emis,
    savings: savings,
    spendsSoFar: spendsSoFar,
  );
  final beforePaise = moneyAmountInPaise(before);
  final pendingPaise = math.max(0, moneyAmountInPaise(pendingAmount));
  final afterPaise = beforePaise - pendingPaise;

  return KeypadMoneyLeftPair(
    hasIncome: inPaise > 0,
    before: before,
    after: paiseToRupees(afterPaise),
    pendingAmount: paiseToRupees(pendingPaise),
  );
}
