import 'package:flutter/services.dart';

import '../../core/utils/cove_currency_formatter.dart';
import '../../sync/db/app_database.dart';
import '../money/money_maths.dart';
import '../spends/spend_maths.dart';
import 'income_data.dart';

const List<String> _kShortWeekdays = <String>[
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

/// Formats rupee input with live Indian grouping (`320000 -> '3,20,000'`,
/// `320000.5 -> '3,20,000.5'`) while allowing up to 2 decimal digits (`paise`).
class V3IndianAmountInputFormatter extends TextInputFormatter {
  const V3IndianAmountInputFormatter();

  static const int _kMaxIntegerDigits = 9;
  static const int _kMaxDecimalDigits = 2;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text;
    if (raw.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    final bufInt = StringBuffer();
    final bufDec = StringBuffer();
    var seenDot = false;
    for (var i = 0; i < raw.length; i++) {
      final ch = raw[i];
      final cu = ch.codeUnitAt(0);
      if (cu >= 0x30 && cu <= 0x39) {
        if (!seenDot) {
          bufInt.write(ch);
        } else if (bufDec.length < _kMaxDecimalDigits) {
          bufDec.write(ch);
        }
      } else if (ch == '.' && !seenDot) {
        seenDot = true;
      }
    }

    var intDigits = bufInt.toString();
    if (intDigits.isEmpty && !seenDot) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }
    if (intDigits.isEmpty && seenDot) {
      intDigits = '0';
    } else {
      intDigits = intDigits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    }
    if (intDigits.length > _kMaxIntegerDigits) {
      intDigits = intDigits.substring(0, _kMaxIntegerDigits);
    }

    final parsedInt = int.tryParse(intDigits);
    if (parsedInt == null) return oldValue;

    final formattedInt = parsedInt == 0 ? '0' : formatCoveAmount(parsedInt);
    final formatted =
        seenDot ? '$formattedInt.${bufDec.toString()}' : formattedInt;

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

/// Parses a formatted Indian currency input string (`'3,20,000'`, `'40,000.50'`)
/// into a rupee `double` (`0.0` when empty or invalid).
double parseV3IncomeInputAmount(String raw) {
  final cleaned = raw.replaceAll(RegExp(r'[^0-9.]'), '');
  if (cleaned.isEmpty || cleaned == '.') return 0.0;
  final parsed = double.tryParse(cleaned);
  if (parsed == null || !parsed.isFinite || parsed <= 0.0) return 0.0;
  return paiseToRupees(moneyAmountInPaise(parsed));
}

/// Formats an initial [amount] for an income input field (`320000 -> '3,20,000'`,
/// `''` when `null` or `<= 0`).
String formatV3IncomeInitialAmount(double? amount) {
  if (amount == null || !amount.isFinite || moneyAmountInPaise(amount) <= 0) {
    return '';
  }
  return formatCoveAmount(amount);
}

/// Formats [dayOfMonth] (`1..31`) as an English ordinal (`'1st'`, `'2nd'`,
/// `'3rd'`, `'4th'`, `'21st'`, `'22nd'`, `'23rd'`, `'31st'`).
String formatIncomeOrdinal(int dayOfMonth) {
  final rem100 = dayOfMonth.abs() % 100;
  if (rem100 >= 11 && rem100 <= 13) {
    return '${dayOfMonth}th';
  }
  return switch (dayOfMonth.abs() % 10) {
    1 => '${dayOfMonth}st',
    2 => '${dayOfMonth}nd',
    3 => '${dayOfMonth}rd',
    _ => '${dayOfMonth}th',
  };
}

/// Formats [dayOfMonth] for the `"Comes in on"` row (`"1st of every month"`,
/// Figma `486:12369` & `486:12574`).
String formatIncomeComesInOnLabel(int dayOfMonth) =>
    '${formatIncomeOrdinal(dayOfMonth)} of every month';

/// Strips time-of-day into a UTC midnight calendar [DateTime].
DateTime incomeCalendarDateUtc(DateTime dt) =>
    DateTime.utc(dt.year, dt.month, dt.day);

/// Computes the next calendar payday on or after [today] for [dayOfMonth]
/// (`1..31`, clamping `29..31` to the real last day of shorter months).
///
/// Used as the default `"Starts"` date on New income (`486:12394`: on
/// `Wed 21 Oct 2026` with `dayOfMonth == 1`, resolves to `Sun 1 Nov 2026`).
DateTime computeNextPaydayOnOrAfterToday({
  required DateTime today,
  required int dayOfMonth,
}) {
  final clampedDay = dayOfMonth.clamp(1, 31);
  final todayDate = incomeCalendarDateUtc(today);
  final thisMonthDay = resolveMonthlyPaydayDay(
    year: todayDate.year,
    month: todayDate.month,
    dayOfMonth: clampedDay,
  );
  final thisMonthPayday = DateTime.utc(
    todayDate.year,
    todayDate.month,
    thisMonthDay,
  );
  if (!thisMonthPayday.isBefore(todayDate)) {
    return thisMonthPayday;
  }
  final nextYear = todayDate.month == 12 ? todayDate.year + 1 : todayDate.year;
  final nextMonth = todayDate.month == 12 ? 1 : todayDate.month + 1;
  final nextMonthDay = resolveMonthlyPaydayDay(
    year: nextYear,
    month: nextMonth,
    dayOfMonth: clampedDay,
  );
  return DateTime.utc(nextYear, nextMonth, nextMonthDay);
}

/// Advances [monthAnchor] by one month and resolves [dayOfMonth] inside it.
DateTime _nextFollowingPayday(DateTime payday, int dayOfMonth) {
  final clampedDay = dayOfMonth.clamp(1, 31);
  final nextYear = payday.month == 12 ? payday.year + 1 : payday.year;
  final nextMonth = payday.month == 12 ? 1 : payday.month + 1;
  final resolvedDay = resolveMonthlyPaydayDay(
    year: nextYear,
    month: nextMonth,
    dayOfMonth: clampedDay,
  );
  return DateTime.utc(nextYear, nextMonth, resolvedDay);
}

/// Computes the earliest valid `"New amount from"` date so a monthly raise
/// always creates a new dated [LocalIncomeAmounts] row after the original
/// baseline row rather than overwriting past months (`V3.3a` item 3).
DateTime? computeEarliestNewAmountFromDate(
  Iterable<LocalIncomeAmount> existingAmounts,
) {
  String? earliestKey;
  for (final row in existingAmounts) {
    if (!isValidIncomeDateKey(row.effectiveFrom)) continue;
    if (earliestKey == null || row.effectiveFrom.compareTo(earliestKey) < 0) {
      earliestKey = row.effectiveFrom;
    }
  }
  if (earliestKey == null) return null;
  final earliest = parseIncomeDateKey(earliestKey);
  return DateTime.utc(earliest.year, earliest.month, earliest.day + 1);
}

/// Computes the default `"New amount from"` payday on `Edit salary` (`V3.3c`
/// item 3; Figma `486:12599` `"Sun 1 Nov · next payday"`):
/// - Picks the next upcoming payday strictly after `today` when this month's
///   payday has already arrived (`<= today`), or this month's payday when it is
///   still ahead (`> today`).
/// - Ensures the chosen date is strictly after the earliest existing
///   [LocalIncomeAmount] row so past months keep their income untouched.
DateTime computeDefaultNewAmountFromDate({
  required DateTime today,
  required int dayOfMonth,
  required Iterable<LocalIncomeAmount> existingAmounts,
}) {
  final clampedDay = dayOfMonth.clamp(1, 31);
  final todayDate = incomeCalendarDateUtc(today);
  final thisMonthDay = resolveMonthlyPaydayDay(
    year: todayDate.year,
    month: todayDate.month,
    dayOfMonth: clampedDay,
  );
  final thisMonthPayday = DateTime.utc(
    todayDate.year,
    todayDate.month,
    thisMonthDay,
  );

  var candidate = thisMonthPayday.isAfter(todayDate)
      ? thisMonthPayday
      : _nextFollowingPayday(thisMonthPayday, clampedDay);

  final minAllowed = computeEarliestNewAmountFromDate(existingAmounts);
  if (minAllowed != null) {
    var guard = 0;
    while (candidate.isBefore(minAllowed) && guard < 24) {
      candidate = _nextFollowingPayday(candidate, clampedDay);
      guard += 1;
    }
    if (candidate.isBefore(minAllowed)) {
      candidate = minAllowed;
    }
  }
  return candidate;
}

/// Computes the `"stoppedOn"` date when stopping a monthly salary on [today]:
/// stops from the next upcoming payday so all already-landed months stay intact
/// (`spends.js:523` `"Salary stopped from November"`).
DateTime computeDefaultStopSalaryDate({
  required LocalIncome income,
  required DateTime today,
}) {
  final dayOfMonth = (income.dayOfMonth ?? 1).clamp(1, 31);
  final todayDate = incomeCalendarDateUtc(today);
  final thisMonthDay = resolveMonthlyPaydayDay(
    year: todayDate.year,
    month: todayDate.month,
    dayOfMonth: dayOfMonth,
  );
  final thisMonthPayday = DateTime.utc(
    todayDate.year,
    todayDate.month,
    thisMonthDay,
  );
  if (thisMonthPayday.isAfter(todayDate)) {
    return thisMonthPayday;
  }
  return _nextFollowingPayday(thisMonthPayday, dayOfMonth);
}

/// Formats [date] as `"d Mon"` (or `"d Mon yyyy"` when `date.year != referenceYear`).
String formatIncomeDayMon(DateTime date, {int? referenceYear}) {
  final base = '${date.day} ${shortSpendMonthName(date.month)}';
  if (referenceYear != null && date.year != referenceYear) {
    return '$base ${date.year}';
  }
  return base;
}

/// Formats [date] as `"EEE d Mon"` (e.g. `"Sun 1 Nov"` in `486:12394`, or
/// `"Sun 1 Nov 2027"` when outside [referenceYear]).
String formatIncomeShortWeekdayDate(
  DateTime date, {
  required int referenceYear,
}) {
  final dow = _kShortWeekdays[date.weekday - 1];
  return '$dow ${formatIncomeDayMon(date, referenceYear: referenceYear)}';
}

/// Formats `"New amount from"` on `Edit salary` (`486:12599`):
/// `"Sun 1 Nov · next payday"` when [selectedDate] matches [defaultNextPayday],
/// otherwise `"EEE d Mon"`.
String formatIncomeNewAmountFromLabel({
  required DateTime selectedDate,
  required DateTime defaultNextPayday,
  required int referenceYear,
}) {
  final cleanSelected = incomeCalendarDateUtc(selectedDate);
  final cleanDefault = incomeCalendarDateUtc(defaultNextPayday);
  final datePart = formatIncomeShortWeekdayDate(
    cleanSelected,
    referenceYear: referenceYear,
  );
  if (cleanSelected == cleanDefault) {
    return '$datePart · next payday';
  }
  return datePart;
}

/// Formats the date readout on **Add one-time income** (`486:12471`:
/// `"Today, 21 Oct"`, `"Yesterday, 20 Oct"`, or `"EEE d Mon"`).
String formatAddOneTimeDateLabel({
  required DateTime selectedDate,
  required DateTime today,
}) {
  final cleanSelected = incomeCalendarDateUtc(selectedDate);
  final cleanToday = incomeCalendarDateUtc(today);
  final yesterday = DateTime.utc(
    cleanToday.year,
    cleanToday.month,
    cleanToday.day - 1,
  );
  final dayMon = formatIncomeDayMon(
    cleanSelected,
    referenceYear: cleanToday.year,
  );
  if (cleanSelected == cleanToday) {
    return 'Today, $dayMon';
  }
  if (cleanSelected == yesterday) {
    return 'Yesterday, $dayMon';
  }
  return formatIncomeShortWeekdayDate(
    cleanSelected,
    referenceYear: cleanToday.year,
  );
}

/// Formats the row label on **Add one-time income**: `"Came in on"` when
/// [selectedDate] is on or before [today] (Figma `486:12470`), or `"Comes in on"`
/// when [selectedDate] is in the future (expected money).
String resolveAddOneTimeDateRowTitle({
  required DateTime selectedDate,
  required DateTime today,
}) {
  final cleanSelected = incomeCalendarDateUtc(selectedDate);
  final cleanToday = incomeCalendarDateUtc(today);
  return cleanSelected.isAfter(cleanToday) ? 'Comes in on' : 'Came in on';
}

/// Formats the top-right metadata caption on **Edit a one-time income**
/// (`486:13204`: `"YOU · 21 OCT"`).
String formatEditOneTimeTopRightMeta({
  required String ownerLabel,
  required DateTime receivedDate,
  required int referenceYear,
}) {
  final cleanOwner = ownerLabel.trim().isNotEmpty ? ownerLabel.trim() : 'You';
  final dateStr = formatIncomeDayMon(
    receivedDate,
    referenceYear: referenceYear,
  );
  return '$cleanOwner · $dateStr'.toUpperCase();
}

/// Builds the real-data subtitle on **Edit a one-time income** (`V3.3c` item 4;
/// Figma `486:13208` & `wave1.js:392`):
/// `"Freelance from Ria’s café. Change it, or delete it if it didn’t come in."`
String formatEditOneTimeSubtitle({
  required String category,
  required String source,
}) {
  final cleanCategory = normalizeIncomeCategory(
    category,
    fallbackKind: IncomeKind.oneTime,
  );
  final cleanSource = source.trim();
  final hasDistinctSource = cleanSource.isNotEmpty &&
      cleanSource.toLowerCase() != cleanCategory.toLowerCase();
  final lead =
      hasDistinctSource ? '$cleanCategory from $cleanSource' : cleanCategory;
  return '$lead. Change it, or delete it if it didn’t come in.';
}

/// Builds the helper line below `"<Partner> sees"` on **New monthly income**
/// (`V3.3c` item 1; Figma `486:12401`).
String formatNewMonthlyHelperLine({
  required IncomeMarkedHow markedHow,
  required int dayOfMonth,
  required IncomeVisibility visibility,
  required String otherPersonName,
}) {
  final ordinal = formatIncomeOrdinal(dayOfMonth.clamp(1, 31));
  final cleanOther = otherPersonName.trim().isNotEmpty
      ? otherPersonName.trim()
      : 'Partner';

  final markedPart = markedHow == IncomeMarkedHow.auto
      ? 'Auto, so Cove marks it in on the $ordinal. Change it if it comes late or different.'
      : 'On the $ordinal. Cove waits for you to tick it.';

  final visibilityPart = visibility == IncomeVisibility.amount
      ? '$cleanOther can see only the total, if you prefer.'
      : '$cleanOther sees only the total.';

  return '$markedPart $visibilityPart';
}

/// Builds the helper line below `"<Partner> sees"` on **Edit salary** (`V3.3c`
/// item 3; Figma `486:12606` & `486:13187`):
/// `"October stays ₹3.2L. Past months keep their income."` computed from the
/// real previous month and its scheduled amount.
String formatEditSalaryPastMonthsLine({
  required LocalIncome income,
  required Iterable<LocalIncomeAmount> existingAmounts,
  required DateTime newAmountFrom,
  required DateTime today,
}) {
  final cleanFrom = incomeCalendarDateUtc(newAmountFrom);
  final dayOfMonth = (income.dayOfMonth ?? 1).clamp(1, 31);
  final fromMonthPaydayDay = resolveMonthlyPaydayDay(
    year: cleanFrom.year,
    month: cleanFrom.month,
    dayOfMonth: dayOfMonth,
  );

  // If `newAmountFrom` is strictly after `cleanFrom.month`'s payday, then
  // `cleanFrom.month` itself keeps its prior amount; otherwise the immediately
  // preceding calendar month is the latest unaffected month.
  final int refYear;
  final int refMonth;
  if (cleanFrom.day > fromMonthPaydayDay) {
    refYear = cleanFrom.year;
    refMonth = cleanFrom.month;
  } else if (cleanFrom.month == 1) {
    refYear = cleanFrom.year - 1;
    refMonth = 12;
  } else {
    refYear = cleanFrom.year;
    refMonth = cleanFrom.month - 1;
  }

  final refMonthKey =
      '${refYear.toString().padLeft(4, '0')}-${refMonth.toString().padLeft(2, '0')}';
  final refMonthName = fullSpendMonthName(refMonth);

  var previousAmount = resolveIncomeAmountForMonth(
    income: income,
    month: refMonthKey,
    amounts: existingAmounts,
  );

  if (previousAmount == null) {
    final fromDateKey = formatIncomeDateKey(cleanFrom);
    LocalIncomeAmount? latestPrior;
    for (final row in existingAmounts) {
      if (row.incomeId != income.id) continue;
      if (row.effectiveFrom.compareTo(fromDateKey) < 0) {
        if (latestPrior == null ||
            row.effectiveFrom.compareTo(latestPrior.effectiveFrom) >= 0) {
          latestPrior = row;
        }
      }
    }
    latestPrior ??= existingAmounts.lastOrNull;
    previousAmount = latestPrior?.amount ?? 0.0;
  }

  final compactPrev = formatCoveAmount(
    previousAmount,
    compact: true,
    symbol: '₹',
  );
  return '$refMonthName stays $compactPrev. Past months keep their income.';
}

/// Builds the helper caption inside `V3IncomeDayOfMonthPickerSheet`
/// (`money.js:326`: `"Repeats on the 1st. Next one is 1 Nov."`).
String formatDayOfMonthPickerCaption({
  required int dayOfMonth,
  required DateTime today,
}) {
  final clamped = dayOfMonth.clamp(1, 31);
  final nextPayday = computeNextPaydayOnOrAfterToday(
    today: today,
    dayOfMonth: clamped,
  );
  final nextLabel = formatIncomeDayMon(
    nextPayday,
    referenceYear: today.year,
  );
  return 'Repeats on the ${formatIncomeOrdinal(clamped)}. Next one is $nextLabel.';
}

/// Helper line under the `"Paid for"` row (`V3.10c`, NO-FRAME wording for
/// Ancy): `"Pay day 28 Nov, paid for December."` for the [payday] credit.
/// A December credit paid for the month after names January.
String formatPaidForHelperLine({
  required DateTime payday,
  required IncomePaidFor paidFor,
}) {
  final forMonth = paidFor == IncomePaidFor.nextMonth
      ? DateTime.utc(payday.year, payday.month + 1, 1).month
      : payday.month;
  return 'Pay day ${payday.day} ${shortSpendMonthName(payday.month)}, '
      'paid for ${fullSpendMonthName(forMonth)}.';
}

/// `V3.11b` (finding 19, PROPOSED wording for Ancy): the line on **Edit
/// salary** when the edit would hide [hiddenMonths] (from
/// [monthsHiddenByMonthlyIncomeEdit]). Save stays off while it shows.
///
/// - Day of month moved before the start: `"With pay on the 1st, December
///   would no longer count. Pick the 20th or later."`
/// - Anything else: `"December would no longer count, so this can’t be
///   saved."`
String? formatIncomeEditHiddenLine({
  required List<String> hiddenMonths,
  required LocalIncome income,
  required int dayOfMonth,
  required int referenceYear,
}) {
  if (hiddenMonths.isEmpty) return null;
  final names = <String>[
    for (final m in hiddenMonths)
      () {
        final p = parseIncomeMonthKey(m);
        final name = fullSpendMonthName(p.month);
        return p.year == referenceYear ? name : '$name ${p.year}';
      }(),
  ];
  final joined = names.length == 1
      ? names.first
      : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
  final startsOn = income.startsOn;
  final dayCause = startsOn != null &&
      isValidIncomeDateKey(startsOn) &&
      hiddenMonths.contains(startsOn.substring(0, 7)) &&
      dayOfMonth != (income.dayOfMonth ?? 1);
  if (dayCause) {
    final minDay = parseIncomeDateKey(startsOn).day;
    return 'With pay on the ${formatIncomeOrdinal(dayOfMonth)}, $joined '
        'would no longer count. Pick the ${formatIncomeOrdinal(minDay)} or later.';
  }
  return '$joined would no longer count, so this can’t be saved.';
}

/// `V3.11c`: budget months as words. One month `"May"`, two `"May and June"`,
/// three or more in a row `"May to August"`. A month outside
/// [referenceYear] carries its year (`"November 2025"`).
String formatIncomeMonthList(List<String> months, {required int referenceYear}) {
  String name(String m) {
    final p = parseIncomeMonthKey(m);
    final n = fullSpendMonthName(p.month);
    return p.year == referenceYear ? n : '$n ${p.year}';
  }

  if (months.isEmpty) return '';
  if (months.length == 1) return name(months.first);
  if (months.length == 2) return '${name(months[0])} and ${name(months[1])}';
  var contiguous = true;
  for (var i = 1; i < months.length; i++) {
    if (shiftIncomeMonthKey(months[i - 1], 1) != months[i]) contiguous = false;
  }
  if (contiguous) return '${name(months.first)} to ${name(months.last)}';
  return '${months.sublist(0, months.length - 1).map(name).join(', ')} '
      'and ${name(months.last)}';
}

/// `V3.11c` (finding 18, PROPOSED wording for Ancy): the line under
/// `"Starts"` on Edit salary saying which months a new start date changes.
/// - `"May and June will no longer count."`
/// - `"April will start to count at ₹85K."`
/// - `"No month changes."` when the months that count stay the same.
String formatIncomeStartChangeLine(
  IncomeStartChange change, {
  required int referenceYear,
}) {
  if (change.isEmpty) return 'No month changes.';
  final parts = <String>[];
  if (change.addedMonths.isNotEmpty) {
    final names =
        formatIncomeMonthList(change.addedMonths, referenceYear: referenceYear);
    final amt = change.addedAmount;
    parts.add(
      amt != null && amt > 0
          ? '$names will start to count at '
              '${formatCoveAmount(amt, compact: true, symbol: '₹')}.'
          : '$names will start to count.',
    );
  }
  if (change.removedMonths.isNotEmpty) {
    final names = formatIncomeMonthList(
      change.removedMonths,
      referenceYear: referenceYear,
    );
    parts.add('$names will no longer count.');
  }
  return parts.join(' ');
}

/// `V3.11c` (PROPOSED wording for Ancy): the line when the picked start is
/// on or after the day the income stopped. Save stays off.
String formatIncomeStartAfterStopLine({
  required String stoppedOn,
  required int referenceYear,
}) {
  final d = parseIncomeDateKey(stoppedOn);
  return 'It stopped on ${formatIncomeDayMon(d, referenceYear: referenceYear)}, '
      'so it has to start before that.';
}

/// `V3.11c` (rule 6, PROPOSED wording for Ancy): the body of the confirm
/// shown before a start-date change removes marked months.
String formatIncomeStartMarksConfirmBody(
  List<LocalIncomeReceipt> receipts, {
  required LocalIncome income,
  required int referenceYear,
}) {
  final months = <String>{
    for (final r in receipts)
      incomeCountsForMonth(income: income, creditMonth: r.month),
  }.toList()
    ..sort();
  final names = formatIncomeMonthList(months, referenceYear: referenceYear);
  final verb = months.length == 1 ? 'has a mark' : 'have marks';
  return '$names $verb that will be removed with the month. '
      'You can undo right after.';
}

/// `V3.11c` (finding 20): `"salary"` for a salary, `"income"` otherwise.
String incomeDeleteNoun(LocalIncome income) =>
    income.category.trim().toLowerCase() ==
            V3IncomeCategory.salary.label.toLowerCase()
        ? 'salary'
        : 'income';

/// `V3.11c` (rule 6, PROPOSED wording for Ancy): the body of the confirm
/// before a monthly income is deleted completely.
String formatDeleteMonthlyIncomeBody(LocalIncome income) {
  final name = income.name.trim().isNotEmpty ? income.name.trim() : 'It';
  return '$name and all its past records go from Money, reports and both '
      'phones. The months it counted in will change. '
      'You can undo right after.';
}
