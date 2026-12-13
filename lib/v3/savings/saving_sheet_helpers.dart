import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/services.dart' show TextEditingValue;

import '../../core/utils/cove_currency_formatter.dart';
import '../../sync/db/app_database.dart';
import '../accounts/account_label_format.dart';
import '../commitments/commitment_backfill.dart';
import '../home/v3_home_data.dart';
import '../income/income_sheet_helpers.dart' show V3IndianAmountInputFormatter;
import '../spends/spend_maths.dart';
import 'saving_models.dart';
import '../view/partner_words.dart';

/// Default SIP due day of month (`25`, matching Figma `486:25574`
/// `"25th of every month"` and `money.js:446`).
const int kDefaultSipDueDay = 25;

/// Default SIP reminder lead time (`1` -> `"1 day before"`, Figma `486:25666`).
const int kDefaultSipRemindDaysBefore = 1;

const List<String> _kSavingShortWeekdays = <String>[
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

const List<String> kV3SavingShortMonths = <String>[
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

/// Top-right tab on `V3SavingSheet` (`486:25583` & `486:25724`: `"SIP / One-time"`).
enum V3SavingTab {
  sip('SIP'),
  oneTime('One-time');

  final String label;
  const V3SavingTab(this.label);
}

/// Optional pre-populated draft for `V3SavingSheet` in Add mode (`V3.6c` item 1).
@immutable
class V3AddSavingDraft {
  final String? kindKey;
  final String heldWith;
  final String rawAmount;
  final int dueDay;
  final bool lastDay;
  final SavingHowItGoesIn howItGoesIn;
  final String? accountRef;
  final bool paidViaUpi;
  final SavingPutInBy? whoPutsIn;
  final String? startsOn;
  final int? remindDaysBefore;
  final String? onDate;
  final String? goalId;
  final String fundName;
  final String rawWorthNow;
  final String folio;
  final String? maturesOn;
  final String note;

  const V3AddSavingDraft({
    this.kindKey,
    this.heldWith = '',
    this.rawAmount = '',
    this.dueDay = kDefaultSipDueDay,
    this.lastDay = false,
    this.howItGoesIn = SavingHowItGoesIn.auto,
    this.accountRef,
    this.paidViaUpi = false,
    this.whoPutsIn,
    this.startsOn,
    this.remindDaysBefore = kDefaultSipRemindDaysBefore,
    this.onDate,
    this.goalId,
    this.fundName = '',
    this.rawWorthNow = '',
    this.folio = '',
    this.maturesOn,
    this.note = '',
  });
}

/// Optional pre-populated draft for `V3GoalSheet` in Add mode (`V3.6c` item 2).
@immutable
class V3AddGoalDraft {
  final String name;
  final String rawAmount;
  final String? targetMonth;
  final bool clearTargetMonth;
  final SavingPutInBy? whoPutsIn;
  final bool isEmergencyFund;
  final String rawAlreadySaved;
  final String note;

  const V3AddGoalDraft({
    this.name = '',
    this.rawAmount = '',
    this.targetMonth,
    this.clearTargetMonth = false,
    this.whoPutsIn,
    this.isEmergencyFund = false,
    this.rawAlreadySaved = '',
    this.note = '',
  });
}

/// Formats a raw numeric or comma-grouped rupee string for prefilling a
/// [V3IndianAmountInputFormatter]-backed input field.
String formatSavingPrefillAmount(String raw) {
  final clean = raw.trim();
  if (clean.isEmpty) return '';
  const formatter = V3IndianAmountInputFormatter();
  return formatter
      .formatEditUpdate(
        TextEditingValue.empty,
        TextEditingValue(text: clean),
      )
      .text;
}

/// Formats a positive rupee `double` (`10000.0 -> '10,000'`, `12500.5 -> '12,500.5'`)
/// for prefilling a [V3IndianAmountInputFormatter]-backed input field.
String formatSavingAmountForField(double amount) {
  if (!amount.isFinite || amount <= 0) return '';
  return formatCoveAmount(amount);
}

/// Parses a formatted rupee field string (`'10,000'`, `'₹25,000'`) into a positive
/// paise-clean rupee `double`, or `null` when empty / `<= 0` / malformed.
double? parsePositiveSavingFieldAmount(String raw) {
  final cleaned = raw.replaceAll(',', '').replaceAll('₹', '').trim();
  if (cleaned.isEmpty) return null;
  final parsed = double.tryParse(cleaned);
  if (parsed == null || !parsed.isFinite) return null;
  final paise = savingAmountInPaise(parsed);
  if (paise <= 0) return null;
  return paiseToSavingRupees(paise);
}

/// Placeholder hint for the `HELD WITH` field per saving `kindKey` (`486:25574`
/// `"Groww"`, `486:25715` `"SBI"`).
String savingHeldWithHintForKind(String? kindKey) {
  return switch (kindKey) {
    'fixed_deposit' || 'ppf' => 'SBI',
    'indian_stocks' || 'international_stocks' => 'Zerodha',
    'gold' || 'silver' => 'Digital gold',
    'crypto' => 'CoinDCX',
    'nps' => 'NPS Trust',
    _ => 'Groww',
  };
}

/// Formats `1..31` as an English ordinal (`'1st'`, `'2nd'`, `'3rd'`, `'25th'`),
/// or `'Last day'` when [lastDay] is `true`.
String formatSavingDayOrdinal(int dayOfMonth, {bool lastDay = false}) {
  if (lastDay) return 'Last day';
  final d = dayOfMonth.clamp(1, 31);
  final mod100 = d % 100;
  if (mod100 >= 11 && mod100 <= 13) return '${d}th';
  return switch (d % 10) {
    1 => '${d}st',
    2 => '${d}nd',
    3 => '${d}rd',
    _ => '${d}th',
  };
}

/// Formats the SIP `Due on` row readout (`486:25635` `"25th of every month"`,
/// or `"Last day of every month"`).
String formatSavingDueOnEveryMonthValue(
  int dueDay, {
  bool lastDay = false,
}) {
  if (lastDay) return 'Last day of every month';
  return '${formatSavingDayOrdinal(dueDay)} of every month';
}

/// Computes the default SIP `startsOn` (`'YYYY-MM-DD'`) for [dueDay] relative
/// to [today]: returns this month's [dueDay] when on or after [today], or next
/// month's [dueDay] when this month's [dueDay] has already passed.
String computeDefaultSipStartsOnDateKey({
  required int dueDay,
  bool lastDay = false,
  required DateTime today,
}) {
  final d = DateTime(today.year, today.month, today.day);
  final thisMonthKey = formatSavingMonthKey(d);
  final effectiveDay = lastDay ? kCommitmentLastDayOfMonth : dueDay.clamp(1, 31);
  final thisMonthDue = resolveCommitmentDueDate(
    month: thisMonthKey,
    dueDay: effectiveDay,
    lastDay: lastDay,
  );
  if (!thisMonthDue.isBefore(d)) {
    return formatSavingDateKey(thisMonthDue);
  }
  final nextMonthKey = addCommitmentMonths(thisMonthKey, 1);
  final nextMonthDue = resolveCommitmentDueDate(
    month: nextMonthKey,
    dueDay: effectiveDay,
    lastDay: lastDay,
  );
  return formatSavingDateKey(nextMonthDue);
}

/// Formats a calendar date as `'Wed 25 Nov'` (or `'Wed 25 Nov 2027'` when the
/// year differs from [referenceYear], `486:25662`).
String formatSavingShortWeekdayDate(
  DateTime date, {
  int? referenceYear,
}) {
  final wd = _kSavingShortWeekdays[(date.weekday - 1).clamp(0, 6)];
  final mon = shortSpendMonthName(date.month);
  if (referenceYear != null && date.year != referenceYear) {
    return '$wd ${date.day} $mon ${date.year}';
  }
  return '$wd ${date.day} $mon';
}

/// Formats `'YYYY-MM-DD'` [dateKey] for the One-time `On` row (`486:25774`
/// `"Today, 21 Oct"`, `"Yesterday, 20 Oct"`, or `"Wed 14 Oct"`).
String formatSavingOnDateValue({
  required String dateKey,
  required DateTime today,
}) {
  if (!isValidSavingDateKey(dateKey)) return dateKey;
  final date = parseCommitmentDateKey(dateKey);
  final todayDate = DateTime(today.year, today.month, today.day);
  final yesterdayUtc = DateTime.utc(
    todayDate.year,
    todayDate.month,
    todayDate.day - 1,
  );
  final yesterdayDate = DateTime(
    yesterdayUtc.year,
    yesterdayUtc.month,
    yesterdayUtc.day,
  );
  final mon = shortSpendMonthName(date.month);
  if (date == todayDate) {
    return 'Today, ${date.day} $mon';
  }
  if (date == yesterdayDate) {
    return 'Yesterday, ${date.day} $mon';
  }
  return formatSavingShortWeekdayDate(date, referenceYear: todayDate.year);
}

/// Formats optional `'YYYY-MM-DD'` [maturesOn] (`'15 Oct 2027'` or `'Add'`).
String formatSavingMaturesOnValue(String? maturesOn) {
  if (maturesOn == null || !isValidSavingDateKey(maturesOn)) {
    return 'Add';
  }
  final date = parseCommitmentDateKey(maturesOn);
  return '${date.day} ${shortSpendMonthName(date.month)} ${date.year}';
}

/// Formats `'YYYY-MM'` [monthKey] as `'Dec 2027'` (`486:25861`).
String formatSavingGoalByWhenValue(String? monthKey) {
  if (monthKey == null || !isValidSavingMonthKey(monthKey)) {
    return 'No date';
  }
  final parsed = parseCommitmentMonthKey(monthKey);
  return '${shortSpendMonthName(parsed.month)} ${parsed.year}';
}

/// Formats the `Who puts in` row readout on SIP & One-time (`486:25658`
/// `"Both, ₹5,000 each"`, `486:25791` `"Both, ₹12,500 each"`, `"You"`, `"<Partner>"`).
String formatSavingWhoPutsInValue({
  required SavingPutInBy whoPutsIn,
  required String partnerName,
  required double? amount,
  bool hasPartner = true,
  String currencySymbol = '₹',
}) {
  final cleanPartner =
      partnerName.trim().isNotEmpty ? partnerName.trim() : kYourPartner;
  if (!hasPartner) {
    return 'You';
  }
  switch (whoPutsIn) {
    case SavingPutInBy.you:
      return 'You';
    case SavingPutInBy.ancy:
      return cleanPartner;
    case SavingPutInBy.both:
      if (amount != null && amount.isFinite && amount > 0) {
        final halfPaise = (savingAmountInPaise(amount) / 2.0).round();
        final eachStr =
            '$currencySymbol${formatCoveAmount(paiseToSavingRupees(halfPaise))}';
        return 'Both, $eachStr each';
      }
      return 'Both';
  }
}

/// Formats the `Who puts in` row readout on `New goal` (`486:25867` `"Both of you"`,
/// `"You"`, `"<Partner>"`).
String formatGoalWhoPutsInValue({
  required SavingPutInBy whoPutsIn,
  required String partnerName,
  bool hasPartner = true,
}) {
  final cleanPartner =
      partnerName.trim().isNotEmpty ? partnerName.trim() : kYourPartner;
  if (!hasPartner) {
    return 'You';
  }
  return switch (whoPutsIn) {
    SavingPutInBy.both => 'Both of you',
    SavingPutInBy.you => 'You',
    SavingPutInBy.ancy => cleanPartner,
  };
}

/// Formats optional `remindDaysBefore` (`null`, `0..7`) for the SIP `Remind me`
/// row and picker (`486:25666` `"1 day before"`).
String formatSavingRemindMeLabel(int? daysBefore) {
  if (daysBefore == null) return 'No reminder';
  final d = daysBefore.clamp(0, 7);
  return switch (d) {
    0 => 'On the day',
    1 => '1 day before',
    7 => '1 week before',
    _ => '$d days before',
  };
}

/// Helper line directly below `Remind me` on the SIP sheet (`486:25669` &
/// `V3.6c` item 1):
/// - `SavingHowItGoesIn.auto`: `"Auto-debit, so Cove marks it saved that day."`
/// - `SavingHowItGoesIn.byYou`: `"You tick it each month."`
String formatSavingHowItGoesInLine(SavingHowItGoesIn howItGoesIn) {
  return howItGoesIn == SavingHowItGoesIn.auto
      ? 'Auto-debit, so Cove marks it saved that day.'
      : 'You tick it each month.';
}

/// Helper line beneath `Goal · optional` on the One-time saving sheet (`486:25809`).
const String kOneTimeGoalOptionalHelperLine =
    'Counts in Savings. Pick a goal to count it there too.';

/// Toast messages (`3.2 s`, Undo per Rule 6).
String formatSavingSavedToastMessage({
  required V3SavingTab tab,
  required bool isEdit,
}) {
  if (isEdit) return 'Changes saved';
  return tab == V3SavingTab.sip ? 'SIP saved' : 'Saving saved';
}

const String kGoalSavedToastMessage = 'Goal saved';
const String kGoalEditedToastMessage = 'Changes saved';

/// V3.14e: Save in an item sheet's form lands on the view with this (44).
const String kSavedChangesToastMessage = 'Saved changes';
const String kSipStoppedToastMessage = 'SIP stopped';
const String kSipDeletedToastMessage = 'SIP deleted';
const String kSavingDeletedToastMessage = 'Saving deleted';
const String kGoalDeletedToastMessage = 'Goal deleted';

/// Formats the `+` picker `"Add again"` subtitle for a repeatable one-time saving
/// (`486:11897` `"Savings · both of you · Bank ··7781"`).
String formatV3SavingRepeatMeta(
  LocalSavingEntry entry, {
  required V3HomeHeaderData header,
  required Map<String, LocalAccount> accountsById,
  CommitmentWhoPays viewerRole = CommitmentWhoPays.you,
}) {
  final hasPartner = header.partner != null;
  final partnerName = header.partner?.name.trim().isNotEmpty == true
      ? header.partner!.name.trim()
      : kYourPartner;
  final putInBy = savingPutInByForViewerRole(
    SavingPutInBy.fromWire(entry.putInBy),
    viewerRole,
  );
  final whoPart = !hasPartner
      ? 'you'
      : switch (putInBy) {
          SavingPutInBy.both => 'both of you',
          SavingPutInBy.you => 'you',
          SavingPutInBy.ancy => partnerMidSentence(partnerName),
        };

  final account =
      entry.accountRef != null ? accountsById[entry.accountRef!] : null;
  if (account != null) {
    final accLabel = formatAccountDisplayLabel(
      nickname: account.nickname,
      last4: account.last4,
    );
    return 'Savings · $whoPart · $accLabel';
  }
  return 'Savings · $whoPart';
}

// =============================================================================
// VALIDATION RULES (`V3.6c` items 1, 2, 3 & 8; Rule 7)
// =============================================================================

final RegExp _asciiDigitsOnlyFolio = RegExp(r'^\d+$');

/// Validation result for the optional `Folio number` field (`V3.6c` items 1 & 8).
@immutable
class SavingFolioFieldEvaluation {
  final String? sanitizedLast4;
  final bool isValid;
  final String? errorText;
  final bool showImmediately;

  const SavingFolioFieldEvaluation({
    required this.sanitizedLast4,
    required this.isValid,
    this.errorText,
    this.showImmediately = false,
  });
}

/// Pure validation rule for optional `Folio number` (`V3.6a` item 1 & `V3.6c`
/// items 1 & 8: *"Folio number: last four digits only"*):
/// - Blank / `null` is valid (`sanitizedLast4 == null`).
/// - Rejects anything longer than 4 digits immediately without truncating and
///   explains why (`"Last 4 digits only. Cove never stores full folio or account numbers."`).
/// - Rejects non-ASCII-digit characters immediately (`"Last 4 digits must be numbers only, 0 to 9."`).
/// - Rejects `1..3` digits (`"Enter all 4 digits."`, shown on blur/submit).
/// - Accepts strictly 4 ASCII digits (`0000`..`9999`).
SavingFolioFieldEvaluation evaluateSavingFolioField(String? raw) {
  final trimmed = (raw ?? '').trim();
  if (trimmed.isEmpty) {
    return const SavingFolioFieldEvaluation(
      sanitizedLast4: null,
      isValid: true,
    );
  }

  final strippedSeparators = trimmed.replaceAll(RegExp(r'[\s\-·•*\/]'), '');
  if (strippedSeparators.length > 4 &&
      _asciiDigitsOnlyFolio.hasMatch(strippedSeparators)) {
    return const SavingFolioFieldEvaluation(
      sanitizedLast4: null,
      isValid: false,
      errorText:
          'Last 4 digits only. Cove never stores full folio or account numbers.',
      showImmediately: true,
    );
  }

  if (!_asciiDigitsOnlyFolio.hasMatch(trimmed)) {
    return const SavingFolioFieldEvaluation(
      sanitizedLast4: null,
      isValid: false,
      errorText: 'Last 4 digits must be numbers only, 0 to 9.',
      showImmediately: true,
    );
  }

  if (trimmed.length > 4) {
    return const SavingFolioFieldEvaluation(
      sanitizedLast4: null,
      isValid: false,
      errorText:
          'Last 4 digits only. Cove never stores full folio or account numbers.',
      showImmediately: true,
    );
  }

  if (trimmed.length < 4) {
    return const SavingFolioFieldEvaluation(
      sanitizedLast4: null,
      isValid: false,
      errorText: 'Enter all 4 digits.',
      showImmediately: false,
    );
  }

  return SavingFolioFieldEvaluation(
    sanitizedLast4: trimmed,
    isValid: true,
  );
}

/// Validation snapshot for `V3SavingSheet` (`SIP` and `One-time`).
@immutable
class V3SavingFormValidation {
  final String? cleanKindKey;
  final double? parsedAmount;
  final double? parsedWorthNow;
  final SavingFolioFieldEvaluation folioEval;
  final String? categoryError;
  final String? amountError;
  final String? dateError;
  final String? maturesOnError;
  final String? worthNowError;
  final bool isValid;

  const V3SavingFormValidation({
    required this.cleanKindKey,
    required this.parsedAmount,
    required this.parsedWorthNow,
    required this.folioEval,
    this.categoryError,
    this.amountError,
    this.dateError,
    this.maturesOnError,
    this.worthNowError,
    required this.isValid,
  });
}

/// Evaluates all fields of `V3SavingSheet` (`SIP` or `One-time`).
V3SavingFormValidation evaluateSavingForm({
  required V3SavingTab tab,
  required String? selectedKindKey,
  required String rawAmount,
  required int dueDay,
  required String startsOn,
  required String onDate,
  required String? maturesOn,
  required String rawWorthNow,
  required String rawFolio,
  required DateTime today,
  bool isEdit = false,
}) {
  final cleanKind = selectedKindKey?.trim();
  final hasValidKind = cleanKind != null &&
      cleanKind.isNotEmpty &&
      cleanKind != kUnsetSavingKindKey;
  final categoryError = hasValidKind ? null : 'Pick a category.';

  final parsedAmount = parsePositiveSavingFieldAmount(rawAmount);
  final amountError = parsedAmount != null ? null : 'Add the amount.';

  final trimmedWorth = rawWorthNow.replaceAll(',', '').replaceAll('₹', '').trim();
  double? parsedWorth;
  String? worthError;
  if (trimmedWorth.isNotEmpty) {
    parsedWorth = parsePositiveSavingFieldAmount(rawWorthNow);
    if (parsedWorth == null) {
      worthError = 'Worth now must be above zero.';
    }
  }

  final folioEval = tab == V3SavingTab.sip
      ? evaluateSavingFolioField(rawFolio)
      : const SavingFolioFieldEvaluation(sanitizedLast4: null, isValid: true);

  String? dateError;
  String? maturesError;
  final todayKey = formatSavingDateKey(
    DateTime(today.year, today.month, today.day),
  );

  if (tab == V3SavingTab.sip) {
    if (!isValidCommitmentDueDay(dueDay)) {
      dateError = 'Pick a valid day of the month.';
    } else if (!isValidSavingDateKey(startsOn.trim())) {
      dateError = 'Pick a valid start date.';
    }
  } else {
    final cleanOn = onDate.trim();
    if (!isValidSavingDateKey(cleanOn)) {
      dateError = 'Pick a valid date.';
    } else if (!isEdit && cleanOn.compareTo(todayKey) > 0) {
      dateError = 'Pick today or an earlier date.';
    }

    final cleanMatures = maturesOn?.trim();
    if (cleanMatures != null && cleanMatures.isNotEmpty) {
      if (!isValidSavingDateKey(cleanMatures)) {
        maturesError = 'Pick a valid maturity date.';
      } else if (isValidSavingDateKey(cleanOn) &&
          cleanMatures.compareTo(cleanOn) < 0) {
        maturesError = 'Maturity date must be on or after the saving date.';
      }
    }
  }

  final valid = categoryError == null &&
      amountError == null &&
      worthError == null &&
      dateError == null &&
      maturesError == null &&
      folioEval.isValid;

  return V3SavingFormValidation(
    cleanKindKey: hasValidKind ? cleanKind : null,
    parsedAmount: parsedAmount,
    parsedWorthNow: parsedWorth,
    folioEval: folioEval,
    categoryError: categoryError,
    amountError: amountError,
    dateError: dateError,
    maturesOnError: maturesError,
    worthNowError: worthError,
    isValid: valid,
  );
}

/// Validation snapshot for `V3GoalSheet` (`New goal` and `Edit goal`).
@immutable
class V3GoalFormValidation {
  final String cleanName;
  final double? parsedTargetAmount;
  final double? parsedAlreadySaved;
  final String? cleanTargetMonth;
  final String? nameError;
  final String? amountError;
  final String? targetMonthError;
  final String? alreadySavedError;
  final bool isValid;

  const V3GoalFormValidation({
    required this.cleanName,
    required this.parsedTargetAmount,
    required this.parsedAlreadySaved,
    required this.cleanTargetMonth,
    this.nameError,
    this.amountError,
    this.targetMonthError,
    this.alreadySavedError,
    required this.isValid,
  });
}

/// Evaluates all fields of `V3GoalSheet`.
V3GoalFormValidation evaluateGoalForm({
  required String rawName,
  required String rawTargetAmount,
  required String? targetMonth,
  required String rawAlreadySaved,
  required DateTime today,
  bool isEdit = false,
  String? existingTargetMonth,
}) {
  final cleanName = rawName.trim().replaceAll(RegExp(r'\s+'), ' ');
  final nameError = cleanName.isEmpty ? 'Give it a name.' : null;

  final parsedTarget = parsePositiveSavingFieldAmount(rawTargetAmount);
  final amountError = parsedTarget != null ? null : 'Add how much.';

  final trimmedSaved =
      rawAlreadySaved.replaceAll(',', '').replaceAll('₹', '').trim();
  double? parsedSaved;
  String? alreadySavedError;
  if (trimmedSaved.isNotEmpty) {
    parsedSaved = parsePositiveSavingFieldAmount(rawAlreadySaved);
    if (parsedSaved == null) {
      alreadySavedError = 'Amount saved must be above zero.';
    }
  }

  final cleanMonth = targetMonth?.trim();
  String? effectiveMonth;
  String? targetMonthError;
  if (cleanMonth != null && cleanMonth.isNotEmpty) {
    if (!isValidSavingMonthKey(cleanMonth)) {
      targetMonthError = 'Pick a valid month.';
    } else {
      final todayMonth = formatSavingMonthKey(
        DateTime(today.year, today.month, today.day),
      );
      final allowUnchangedExisting =
          isEdit && existingTargetMonth != null && cleanMonth == existingTargetMonth;
      if (!allowUnchangedExisting && cleanMonth.compareTo(todayMonth) < 0) {
        targetMonthError = 'Pick this month or a future month.';
      } else {
        effectiveMonth = cleanMonth;
      }
    }
  }

  final valid = nameError == null &&
      amountError == null &&
      targetMonthError == null &&
      alreadySavedError == null;

  return V3GoalFormValidation(
    cleanName: cleanName,
    parsedTargetAmount: parsedTarget,
    parsedAlreadySaved: parsedSaved,
    cleanTargetMonth: effectiveMonth,
    nameError: nameError,
    amountError: amountError,
    targetMonthError: targetMonthError,
    alreadySavedError: alreadySavedError,
    isValid: valid,
  );
}

/// Validation snapshot for `V3NewSavingKindSheet` (`+ New` kind, `V3.6c` item 3).
@immutable
class V3NewKindFormValidation {
  final String cleanName;
  final double? parsedRatePct;
  final String? nameError;
  final String? rateError;
  final bool isValid;

  const V3NewKindFormValidation({
    required this.cleanName,
    required this.parsedRatePct,
    this.nameError,
    this.rateError,
    required this.isValid,
  });
}

/// Evaluates `V3NewSavingKindSheet` (`name` required; optional `ratePct` in
/// `(0, 100]` when typed).
V3NewKindFormValidation evaluateNewSavingKindForm({
  required String rawName,
  required String rawRatePct,
}) {
  final cleanName = rawName.trim().replaceAll(RegExp(r'\s+'), ' ');
  final nameError = cleanName.isEmpty ? 'Give it a name.' : null;

  final trimmedRate = rawRatePct.replaceAll('%', '').trim();
  double? parsedRate;
  String? rateError;
  if (trimmedRate.isNotEmpty) {
    final val = double.tryParse(trimmedRate);
    if (val == null || !val.isFinite || val <= 0.0 || val > 100.0) {
      rateError = 'Enter a rate between 0.1% and 100%.';
    } else {
      parsedRate = sanitizeSavingRatePct(val);
    }
  }

  return V3NewKindFormValidation(
    cleanName: cleanName,
    parsedRatePct: parsedRate,
    nameError: nameError,
    rateError: rateError,
    isValid: nameError == null && rateError == null,
  );
}
