import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/services.dart' show TextEditingValue;

import '../../core/utils/cove_currency_formatter.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_data.dart';
import '../income/income_sheet_helpers.dart' show V3IndianAmountInputFormatter;
import '../money/money_maths.dart';
import '../spends/spend_maths.dart';

const List<String> _kShortWeekdays = <String>[
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

/// Canonical 3-letter month labels (`'Jan'..'Dec'`) used on `How often?`
/// (`486:16577`).
const List<String> kV3BillShortMonths = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Formats a numeric or string rupee value for prefilling a
/// [V3IndianAmountInputFormatter]-backed input field.
String formatBillPrefillAmount(String raw) {
  const formatter = V3IndianAmountInputFormatter();
  return formatter
      .formatEditUpdate(
        TextEditingValue.empty,
        TextEditingValue(text: raw),
      )
      .text;
}

/// Formats a rupee `double` cleanly (`1500.0 -> '1,500'`, `1499.5 -> '1,499.5'`)
/// for prefilling a [V3IndianAmountInputFormatter]-backed input field.
String formatBillAmountForField(double amount) {
  if (!amount.isFinite || amount <= 0) return '';
  return formatCoveAmount(amount);
}

/// Billing cadence options shown in the `How often?` sheet (`486:16577`,
/// `money.js:332`).
enum V3BillCycle {
  monthly(wireValue: 'monthly', cycleMonths: 1, label: 'Every month'),
  quarterly(wireValue: 'quarterly', cycleMonths: 3, label: 'Every 3 months'),
  biannual(wireValue: 'biannual', cycleMonths: 6, label: 'Every 6 months'),
  annual(wireValue: 'annual', cycleMonths: 12, label: 'Every year');

  final String wireValue;
  final int cycleMonths;
  final String label;

  const V3BillCycle({
    required this.wireValue,
    required this.cycleMonths,
    required this.label,
  });

  bool get isAnnual => this == V3BillCycle.annual;

  static V3BillCycle fromWire(String? raw) {
    final months = parseCommitmentCycleMonths(raw ?? 'monthly');
    return switch (months) {
      12 => V3BillCycle.annual,
      6 => V3BillCycle.biannual,
      3 => V3BillCycle.quarterly,
      _ => V3BillCycle.monthly,
    };
  }
}

/// Formats `1..31` as an English ordinal (`'1st'`, `'2nd'`, `'3rd'`, `'5th'`),
/// or `'Last day'` when [lastDay] is `true` (`486:16415`, `486:21617`).
String formatBillOrdinal(int dayOfMonth, {bool lastDay = false}) {
  if (lastDay) return 'Last day';
  final d = dayOfMonth.clamp(1, 31);
  final mod100 = d % 100;
  if (mod100 >= 11 && mod100 <= 13) {
    return '${d}th';
  }
  return switch (d % 10) {
    1 => '${d}st',
    2 => '${d}nd',
    3 => '${d}rd',
    _ => '${d}th',
  };
}

/// Formats a calendar date as `'Thu 5 Nov'`, appending the 4-digit year when
/// [includeYear] is `true` (`'Mon 15 Mar 2027'`, `486:16719`).
String formatBillShortWeekdayDate(
  DateTime date, {
  bool includeYear = false,
}) {
  final wd = _kShortWeekdays[(date.weekday - 1).clamp(0, 6)];
  final mon = shortSpendMonthName(date.month);
  if (includeYear) {
    return '$wd ${date.day} $mon ${date.year}';
  }
  return '$wd ${date.day} $mon';
}

/// Maximum selectable day (`29`, `30`, or `31`) for [annualMonth] (`1..12`),
/// using a leap-safe reference year so `29 Feb` can be chosen when desired.
int maxSelectableDaysInAnnualMonth(int annualMonth) {
  return resolveCommitmentDueDay(
    year: 2028,
    month: annualMonth.clamp(1, 12),
    dueDay: 31,
    lastDay: true,
  );
}

/// Formats the `Due on` row readout (`486:16415` `"5th"`, `486:16670` `"15 Mar"`).
String formatBillDueOnValue({
  required V3BillCycle cycle,
  required int dueDay,
  bool lastDay = false,
  required int annualMonth,
}) {
  if (cycle.isAnnual) {
    final m = annualMonth.clamp(1, 12);
    final mon = shortSpendMonthName(m);
    if (lastDay) {
      return 'Last day · $mon';
    }
    final clampedDay = dueDay.clamp(1, maxSelectableDaysInAnnualMonth(m));
    return '$clampedDay $mon';
  }
  return formatBillOrdinal(dueDay, lastDay: lastDay);
}

/// Computes the rounded monthly set-aside for a yearly commitment
/// (`(yearlyAmount / 12).round()`, matching Figma `486:16630` & `486:16577`
/// where `₹1,499 / 12 -> ₹125`, and `money.js:568`).
double computeYearlyMonthlySetAside(double yearlyAmount) {
  if (!yearlyAmount.isFinite || yearlyAmount <= 0) return 0.0;
  return (yearlyAmount / 12.0).roundToDouble();
}

/// Helper line rendered above the primary Save button on the Add / Edit sheet
/// (`486:16471`, `486:16570`, `486:16719`):
/// - Monthly / quarterly / biannual:
///   `"First due Thu 5 Nov. Paid early? Mark it paid anytime."` (or `"Next due ..."`
///   on Edit).
/// - Yearly (`486:16719`):
///   `"Renews Mon 15 Mar 2027. Put aside ₹125 a month and it’s ready."`
String formatBillScheduleHelperLine({
  required V3BillCycle cycle,
  required int dueDay,
  bool lastDay = false,
  required int annualMonth,
  required double amount,
  required DateTime today,
  bool isEdit = false,
  String currencySymbol = '₹',
}) {
  final nextDue = CommitmentsController.computeInitialNextBillingDate(
    anchorLocal: today,
    dueDay: dueDay.clamp(1, 31),
    billingCycle: cycle.wireValue,
    annualMonth: cycle.isAnnual ? annualMonth.clamp(1, 12) : null,
    lastDay: lastDay,
  );

  if (cycle.isAnnual) {
    final dateStr = formatBillShortWeekdayDate(nextDue, includeYear: true);
    final setAside = computeYearlyMonthlySetAside(amount);
    if (setAside > 0) {
      return 'Renews $dateStr. '
          'Put aside $currencySymbol${formatCoveAmount(setAside)} a month and it’s ready.';
    }
    return 'Renews $dateStr.';
  }

  final monthsAway =
      (nextDue.year - today.year) * 12 + (nextDue.month - today.month);
  final dateStr = formatBillShortWeekdayDate(
    nextDue,
    includeYear: monthsAway >= 12,
  );
  final prefix = isEdit ? 'Next due' : 'First due';
  return '$prefix $dateStr. Paid early? Mark it paid anytime.';
}

/// Live helper line inside the `How often?` sheet (`486:16625`) when `Every year`
/// is selected:
/// `"Every year on 15 Mar. Put aside ₹125 a month and it’s ready."`
String formatHowOftenYearlyHelperLine({
  required int dueDay,
  bool lastDay = false,
  required int annualMonth,
  required double amount,
  String currencySymbol = '₹',
}) {
  final m = annualMonth.clamp(1, 12);
  final mon = shortSpendMonthName(m);
  final datePart = lastDay
      ? 'on the last day of $mon'
      : 'on ${dueDay.clamp(1, maxSelectableDaysInAnnualMonth(m))} $mon';
  final setAside = computeYearlyMonthlySetAside(amount);
  if (setAside > 0) {
    return 'Every year $datePart. '
        'Put aside $currencySymbol${formatCoveAmount(setAside)} a month and it’s ready.';
  }
  return 'Every year $datePart.';
}

/// Live helper line inside `Which day of the month?` (`486:21617`):
/// `"Repeats on the 10th. Next one is Tue 10 Nov."`
String formatBillDueDayPickerCaption({
  required V3BillCycle cycle,
  required int dueDay,
  required bool lastDay,
  required int annualMonth,
  required DateTime today,
}) {
  final nextDue = CommitmentsController.computeInitialNextBillingDate(
    anchorLocal: today,
    dueDay: dueDay.clamp(1, 31),
    billingCycle: cycle.wireValue,
    annualMonth: cycle.isAnnual ? annualMonth.clamp(1, 12) : null,
    lastDay: lastDay,
  );

  if (cycle.isAnnual) {
    final m = annualMonth.clamp(1, 12);
    final mon = shortSpendMonthName(m);
    final dayPhrase = lastDay
        ? 'the last day of $mon'
        : '${dueDay.clamp(1, maxSelectableDaysInAnnualMonth(m))} $mon';
    final nextStr = formatBillShortWeekdayDate(nextDue, includeYear: true);
    return 'Every year on $dayPhrase. Next one is $nextStr.';
  }

  final ordPhrase =
      lastDay ? 'the last day' : 'the ${formatBillOrdinal(dueDay)}';
  final nextStr = formatBillShortWeekdayDate(nextDue);
  return 'Repeats on $ordPhrase. Next one is $nextStr.';
}

/// Formats `remindDaysBefore` (`0..7`) for the `Remind me` row and picker
/// (`486:16466` `"2 days before"`, `486:16714` `"1 week before"`).
String formatBillRemindMeLabel(int daysBefore) {
  final d = daysBefore.clamp(0, 7);
  return switch (d) {
    0 => 'On the day',
    1 => '1 day before',
    7 => '1 week before',
    _ => '$d days before',
  };
}

/// Formats the `Who pays` row readout (`486:16455` `"Both, ₹750 each"`,
/// `"You"`, `"<Partner>"`, or custom split `"You ₹900 · Ancy ₹600"`).
String formatBillWhoPaysValue({
  required CommitmentWhoPays whoPays,
  required String partnerName,
  required double? amount,
  CommitmentCustomSplit? customSplit,
  bool hasPartner = true,
  String currencySymbol = '₹',
}) {
  final cleanPartner =
      partnerName.trim().isNotEmpty ? partnerName.trim() : 'Partner';
  if (!hasPartner) {
    return 'You';
  }
  switch (whoPays) {
    case CommitmentWhoPays.you:
      return 'You';
    case CommitmentWhoPays.ancy:
      return cleanPartner;
    case CommitmentWhoPays.both:
      if (customSplit != null &&
          customSplit.youAmount >= 0 &&
          customSplit.ancyAmount >= 0 &&
          (customSplit.youAmount > 0 || customSplit.ancyAmount > 0)) {
        final youStr =
            '$currencySymbol${formatCoveAmount(customSplit.youAmount)}';
        final partnerStr =
            '$currencySymbol${formatCoveAmount(customSplit.ancyAmount)}';
        return 'You $youStr · $cleanPartner $partnerStr';
      }
      if (amount != null && amount.isFinite && amount > 0) {
        final halfPaise = (moneyAmountInPaise(amount) / 2.0).round();
        final eachStr =
            '$currencySymbol${formatCoveAmount(paiseToRupees(halfPaise))}';
        return 'Both, $eachStr each';
      }
      return 'Both';
  }
}

/// Toast copy after saving a new or edited bill/subscription (`money.js:316,578`).
String formatBillSavedToastMessage({
  required CommitmentKind kind,
  required V3BillCycle cycle,
  required int dueDay,
  required bool lastDay,
  required int annualMonth,
  required bool isEdit,
}) {
  if (isEdit) {
    return 'Changes saved';
  }
  if (kind == CommitmentKind.subscription && cycle.isAnnual) {
    final dueLabel = formatBillDueOnValue(
      cycle: cycle,
      dueDay: dueDay,
      lastDay: lastDay,
      annualMonth: annualMonth,
    );
    return 'Saved. Renews $dueLabel';
  }
  return kind == CommitmentKind.subscription
      ? 'Subscription saved'
      : 'Bill saved';
}

/// Toast copy after tapping `"Mark it paid"` on the Edit sheet (`V3.4d` item 4 &
/// `05-copy.md:20`: `"Saved. ₹X left this month · Undo"`).
String formatBillMarkPaidToastMessage({
  required double leftThisMonth,
  String currencySymbol = '₹',
}) {
  final formatted = formatCoveCurrency(
    leftThisMonth,
    currencySymbol,
    compact: false,
  );
  return 'Saved. $formatted left this month';
}

/// Validation result for the Bill / Subscription add & edit sheet (`V3.4d` item 5).
@immutable
class V3BillFormValidation {
  final double? parsedAmount;
  final String resolvedName;
  final int clampedDueDay;
  final int clampedRemindDays;
  final CommitmentCustomSplit? validCustomSplit;
  final bool hasCustomSplitMismatch;

  const V3BillFormValidation({
    required this.parsedAmount,
    required this.resolvedName,
    required this.clampedDueDay,
    required this.clampedRemindDays,
    required this.validCustomSplit,
    required this.hasCustomSplitMismatch,
  });

  bool get isValid =>
      parsedAmount != null &&
      parsedAmount! > 0 &&
      resolvedName.isNotEmpty &&
      clampedDueDay >= 1 &&
      clampedDueDay <= 31 &&
      !hasCustomSplitMismatch;
}

/// Pure validator (`V3.4d` item 5: amount `> 0`; optional name defaults to
/// category; due day `1..31`; custom split sums to total when enabled).
V3BillFormValidation validateV3BillForm({
  required String rawAmount,
  required String rawName,
  required String selectedCategory,
  required int dueDay,
  required int remindDaysBefore,
  required CommitmentWhoPays whoPays,
  required bool isCustomSplit,
  String rawYouSplit = '',
  String rawPartnerSplit = '',
}) {
  final cleanedAmt = rawAmount.replaceAll(',', '').replaceAll('₹', '').trim();
  final parsed = double.tryParse(cleanedAmt);
  final validAmount =
      (parsed != null && parsed.isFinite && parsed > 0) ? parsed : null;

  final trimmedCat =
      selectedCategory.trim().isNotEmpty ? selectedCategory.trim() : 'Home';
  final trimmedName = rawName.trim();
  final resolvedName = trimmedName.isNotEmpty ? trimmedName : trimmedCat;

  final validDueDay = dueDay.clamp(1, 31);
  final validRemind = remindDaysBefore.clamp(0, 7);

  CommitmentCustomSplit? split;
  var splitMismatch = false;
  if (whoPays == CommitmentWhoPays.both && isCustomSplit) {
    final youVal = double.tryParse(
      rawYouSplit.replaceAll(',', '').replaceAll('₹', '').trim(),
    );
    final partnerVal = double.tryParse(
      rawPartnerSplit.replaceAll(',', '').replaceAll('₹', '').trim(),
    );
    if (validAmount == null ||
        youVal == null ||
        partnerVal == null ||
        !youVal.isFinite ||
        !partnerVal.isFinite ||
        youVal < 0 ||
        partnerVal < 0) {
      splitMismatch = true;
    } else {
      final sumPaise =
          moneyAmountInPaise(youVal) + moneyAmountInPaise(partnerVal);
      final totalPaise = moneyAmountInPaise(validAmount);
      if (sumPaise != totalPaise) {
        splitMismatch = true;
      } else {
        split = CommitmentCustomSplit(
          youAmount: youVal,
          ancyAmount: partnerVal,
        );
      }
    }
  }

  return V3BillFormValidation(
    parsedAmount: validAmount,
    resolvedName: resolvedName,
    clampedDueDay: validDueDay,
    clampedRemindDays: validRemind,
    validCustomSplit: split,
    hasCustomSplitMismatch: splitMismatch,
  );
}
