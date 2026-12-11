import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable, listEquals;

import '../../core/utils/cove_currency_formatter.dart';
import '../../features/expenses/expense_controller.dart';
import '../../sync/db/app_database.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_data.dart';
import '../commitments/commitment_due_maths.dart';
import '../income/income_data.dart';
import '../money/money_maths.dart';
import '../savings/saving_models.dart' show resolveSavingSip;
import 'account_label_format.dart';

export 'account_label_format.dart';

/// Canonical `statementDay` value (`0`) representing `"Last day"` of every
/// month (`28` or `29` in February, `30` in 30-day months, `31` in 31-day
/// months; `V3.5a` item 1).
const int kCardStatementLastDay = 0;

/// Default bank top-up reminder day of month (`28`, `V3.5a` item 1 & `486:34200`).
const int kDefaultBankTopUpDay = 28;

/// Default payment due-date offset (`20` calendar days after `statementDate`)
/// when a card's optional `dueDay` is unset (`PROMPTS-V3-PHASE5.md` decision 2:
/// inferred from `486:34073`'s `12 Nov` statement -> `2 Dec` pay-by date).
const int kInferredCardDueOffsetDays = 20;

const List<String> _kMonthsShort = <String>[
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

const List<String> _kMonthsFull = <String>[
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

final RegExp _exactFourDigitsPattern = RegExp(r'^\d{4}$');
final RegExp _accountDateKeyPattern =
    RegExp(r'^(\d{4})-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])$');
final RegExp _accountMonthKeyPattern = RegExp(r'^(\d{4})-(0[1-9]|1[0-2])$');

/// Statement reconciliation outcome stored in `LocalStatementChecks.result`
/// (`V3.5a` item 1).
enum StatementCheckResult {
  matches('matches'),
  off('off');

  final String wireValue;
  const StatementCheckResult(this.wireValue);

  static StatementCheckResult? tryFromWire(String? raw) {
    for (final r in StatementCheckResult.values) {
      if (r.wireValue == raw) return r;
    }
    return null;
  }
}

/// Prefix carried on `LocalStatementChecks.id` whenever a statement check went
/// through `'off'` before being fixed and confirmed as `'matches'` (`V3.5f`
/// items 2 & 3: `"12 Oct statement checked · something was off, fixed"`),
/// preserving the flag across SQLite, two-device sync, `.covebackup`, and
/// fixtures without altering schema v18.
const String kStatementCheckOffFixedIdPrefix = 'off_';

/// Returns `true` when [checkId] carries [kStatementCheckOffFixedIdPrefix].
bool isStatementCheckOffFixedId(String? checkId) =>
    checkId != null && checkId.startsWith(kStatementCheckOffFixedIdPrefix);

/// Strips [kStatementCheckOffFixedIdPrefix] from [checkId] if present.
String stripStatementCheckOffFixedIdPrefix(String checkId) =>
    checkId.startsWith(kStatementCheckOffFixedIdPrefix)
        ? checkId.substring(kStatementCheckOffFixedIdPrefix.length)
        : checkId;

/// Returns `true` when [check] is a `'matches'` record that replaced a prior
/// `'off'` check after the user added missing spend(s) (`V3.5f` items 2 & 3).
bool isStatementCheckOffFixed(LocalStatementCheck check) =>
    check.result == StatementCheckResult.matches.wireValue &&
    isStatementCheckOffFixedId(check.id);

/// UI chip context determining which account kinds are eligible (`V3.5a` item 6
/// & `V3.5b`–`V3.5d`).
enum AccountChipPlace {
  /// Spends (`Add a spend`, `Edit spend`, `Filter`): cards and bank accounts.
  spend,

  /// Auto-pay bill or subscription (`Pays from`): bank accounts only.
  autoBill,

  /// Manual ("I pay it") bill or subscription (`Paid with`): cards and banks.
  manualBill,

  /// Bank loan or merchant EMI (`Paid from`): bank accounts only.
  bankLoan,

  /// Card EMI (`Card`): cards only.
  cardEmi,

  /// Monthly or one-time income (`Goes into`): bank accounts only.
  income,

  /// SIP or one-time saving (`Paid from`): bank accounts followed by cards.
  saving;

  bool get acceptsBanks => switch (this) {
        AccountChipPlace.spend ||
        AccountChipPlace.autoBill ||
        AccountChipPlace.manualBill ||
        AccountChipPlace.bankLoan ||
        AccountChipPlace.income ||
        AccountChipPlace.saving =>
          true,
        AccountChipPlace.cardEmi => false,
      };

  bool get acceptsCards => switch (this) {
        AccountChipPlace.spend ||
        AccountChipPlace.manualBill ||
        AccountChipPlace.cardEmi ||
        AccountChipPlace.saving =>
          true,
        AccountChipPlace.autoBill ||
        AccountChipPlace.bankLoan ||
        AccountChipPlace.income =>
          false,
      };

  bool acceptsKind(AccountKind kind) =>
      kind == AccountKind.bank ? acceptsBanks : acceptsCards;
}

// =============================================================================
// VALIDATION & FORMATTING HELPERS (`V3.5a` items 1 & 2)
// =============================================================================

/// Returns `true` when [raw] is strictly four ASCII digits (`0000`..`9999`),
/// rejecting shorter, longer, masked, or non-numeric strings (`Rule 7` &
/// `V3.5a` item 1).
bool isValidAccountLast4(String? raw) {
  if (raw == null) return false;
  return _exactFourDigitsPattern.hasMatch(raw.trim());
}

/// Validates and returns the trimmed 4-digit `last4` string, throwing an
/// [ArgumentError] on anything shorter, longer, or non-numeric.
String validateAccountLast4(String? raw) {
  final trimmed = raw?.trim() ?? '';
  if (!_exactFourDigitsPattern.hasMatch(trimmed)) {
    // V3.19j: the value is never put in the error, so a full card or
    // account number typed by mistake cannot reach a log or a crash report.
    throw ArgumentError(
      'Last 4 digits must be exactly four digits (0-9). Cove never stores full card or account numbers.',
    );
  }
  return trimmed;
}

/// Returns `true` when [statementDay] is valid for a card (`1..31`, or `0` for
/// `"Last day"`).
bool isValidCardStatementDay(int? statementDay) =>
    statementDay != null && statementDay >= 0 && statementDay <= 31;

/// Returns `true` when optional [dueDay] is valid for a card (`null`, `1..31`,
/// or `0` for `"Last day"`).
bool isValidCardDueDay(int? dueDay) =>
    dueDay == null || (dueDay >= 0 && dueDay <= 31);

/// Returns `true` when [topUpDay] is valid for a bank account (`1..31`).
bool isValidBankTopUpDay(int? topUpDay) =>
    topUpDay != null && topUpDay >= 1 && topUpDay <= 31;

/// Returns the number of calendar days (`28`, `29`, `30`, or `31`) in
/// `(year, month)`.
int daysInAccountCalendarMonth(int year, int month) =>
    DateTime.utc(year, month + 1, 0).day;

/// Returns `true` when [dateKey] is a valid real calendar date `'YYYY-MM-DD'`.
bool isValidAccountDateKey(String? dateKey) {
  if (dateKey == null) return false;
  final match = _accountDateKeyPattern.firstMatch(dateKey);
  if (match == null) return false;
  final y = int.parse(match.group(1)!);
  final m = int.parse(match.group(2)!);
  final d = int.parse(match.group(3)!);
  return d <= daysInAccountCalendarMonth(y, m);
}

/// Returns `true` when [monthKey] is a canonical `'YYYY-MM'` month key.
bool isValidAccountMonthKey(String? monthKey) =>
    monthKey != null && _accountMonthKeyPattern.hasMatch(monthKey);

/// Formats [date] as a canonical `'YYYY-MM-DD'` calendar key.
String formatAccountDateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// Parses a validated `'YYYY-MM-DD'` [dateKey] into `DateTime(y, m, d)`.
DateTime parseAccountDateKey(String dateKey) {
  if (!isValidAccountDateKey(dateKey)) {
    throw ArgumentError.value(
      dateKey,
      'dateKey',
      'Expected valid calendar date in YYYY-MM-DD format.',
    );
  }
  final parts = dateKey.split('-');
  return DateTime(
    int.parse(parts[0]),
    int.parse(parts[1]),
    int.parse(parts[2]),
  );
}

/// Formats [date] as a canonical `'YYYY-MM'` month key.
String formatAccountMonthKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}';

/// Parses a validated `'YYYY-MM'` [monthKey] into `(year, month)`.
({int year, int month}) parseAccountMonthKey(String monthKey) {
  if (!isValidAccountMonthKey(monthKey)) {
    throw ArgumentError.value(
      monthKey,
      'monthKey',
      'Expected canonical YYYY-MM month key.',
    );
  }
  final parts = monthKey.split('-');
  return (year: int.parse(parts[0]), month: int.parse(parts[1]));
}

/// Adds [deltaMonths] to `'YYYY-MM'` [monthKey].
String addAccountMonths(String monthKey, int deltaMonths) {
  final parsed = parseAccountMonthKey(monthKey);
  final anchor = DateTime.utc(parsed.year, parsed.month + deltaMonths, 1);
  return formatAccountMonthKey(anchor);
}

/// Short 3-letter month name (`'Jan'..'Dec'`).
String shortAccountMonthName(int month) =>
    _kMonthsShort[(month - 1).clamp(0, 11)];

/// Full English month name (`'January'..'December'`).
String fullAccountMonthName(int month) =>
    _kMonthsFull[(month - 1).clamp(0, 11)];

/// English ordinal for day of month (`1 -> '1st'`, `2 -> '2nd'`, `12 -> '12th'`,
/// `22 -> '22nd'`).
String formatAccountDayOrdinal(int day) {
  final mod100 = day % 100;
  if (mod100 >= 11 && mod100 <= 13) return '${day}th';
  return switch (day % 10) {
    1 => '${day}st',
    2 => '${day}nd',
    3 => '${day}rd',
    _ => '${day}th',
  };
}

// =============================================================================
// 1. CARD CYCLE, NEXT STATEMENT, PAY-BY & STATEMENT-IN MATHS (`V3.5a` item 2)
// =============================================================================

/// Resolves the effective calendar statement day (`1..31`) in `(year, month)`
/// for [statementDay]:
/// - `statementDay == 0` (`"Last day"`): returns the last day of `(year, month)`
///   (`28`, `29`, `30`, or `31`).
/// - `statementDay` in `1..31`: clamps `29..31` to the last day of shorter
///   months (`31 -> 28` in Feb 2026, `29` in Feb 2028, `30` in Apr/Jun/Sep/Nov).
int resolveCardStatementDayInMonth({
  required int year,
  required int month,
  required int statementDay,
}) {
  if (!isValidCardStatementDay(statementDay)) {
    throw ArgumentError.value(
      statementDay,
      'statementDay',
      'Card statementDay must be 0 (last day) or between 1 and 31.',
    );
  }
  final dim = daysInAccountCalendarMonth(year, month);
  if (statementDay == kCardStatementLastDay) {
    return dim;
  }
  return math.min(statementDay, dim);
}

/// Resolves the calendar statement [DateTime] in `(year, month)` for
/// [statementDay].
DateTime resolveCardStatementDateInMonth({
  required int year,
  required int month,
  required int statementDay,
}) {
  final day = resolveCardStatementDayInMonth(
    year: year,
    month: month,
    statementDay: statementDay,
  );
  return DateTime(year, month, day);
}

/// Inclusive `[cycleFrom .. cycleTo]` statement cycle window for a card
/// (`V3.5a` item 2: statement day `12` means `13 Sep` to `12 Oct`).
@immutable
class CardCycleWindow {
  final DateTime cycleFrom;
  final DateTime cycleTo;

  const CardCycleWindow({
    required this.cycleFrom,
    required this.cycleTo,
  });

  /// The statement closing date of this cycle (`== cycleTo`).
  DateTime get statementOn => cycleTo;

  String get cycleFromKey => formatAccountDateKey(cycleFrom);
  String get cycleToKey => formatAccountDateKey(cycleTo);
  String get statementOnKey => cycleToKey;

  /// Human-readable range (`'13 Sep to 12 Oct'` in `486:34128`).
  String get rangeLabel {
    if (cycleFrom.year != cycleTo.year &&
        !(cycleFrom.month == 12 &&
            cycleTo.month == 1 &&
            cycleTo.year == cycleFrom.year + 1)) {
      return '${cycleFrom.day} ${shortAccountMonthName(cycleFrom.month)} ${cycleFrom.year} '
          'to ${cycleTo.day} ${shortAccountMonthName(cycleTo.month)} ${cycleTo.year}';
    }
    return '${cycleFrom.day} ${shortAccountMonthName(cycleFrom.month)} '
        'to ${cycleTo.day} ${shortAccountMonthName(cycleTo.month)}';
  }

  /// Short statement date label (`'12 Oct'`, `'12 Nov'`).
  String get statementDateLabel =>
      '${cycleTo.day} ${shortAccountMonthName(cycleTo.month)}';

  /// Returns `true` when calendar [date] falls inside `[cycleFrom .. cycleTo]`
  /// (inclusive).
  bool containsDate(DateTime date) {
    final key = formatAccountDateKey(date);
    return key.compareTo(cycleFromKey) >= 0 && key.compareTo(cycleToKey) <= 0;
  }

  /// Returns `true` when `'YYYY-MM-DD'` [dateKey] falls inside
  /// `[cycleFromKey .. cycleToKey]` (inclusive).
  bool containsDateKey(String dateKey) =>
      dateKey.compareTo(cycleFromKey) >= 0 &&
      dateKey.compareTo(cycleToKey) <= 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CardCycleWindow &&
          cycleFromKey == other.cycleFromKey &&
          cycleToKey == other.cycleToKey;

  @override
  int get hashCode => Object.hash(cycleFromKey, cycleToKey);

  @override
  String toString() => 'CardCycleWindow($cycleFromKey .. $cycleToKey)';
}

/// Pure reading rule (`V3.5a` item 2): returns the inclusive [CardCycleWindow]
/// a card with [statementDay] (`1..31`, or `0` for last day) is in on [date].
///
/// - When `date <= statementDate(date.year, date.month)`: the cycle runs from
///   `prevMonthStatementDate + 1 day` through `thisMonthStatementDate`
///   (e.g. for `statementDay == 12` on `12 Oct` or `5 Oct`, `13 Sep` to `12 Oct`;
///   for `statementDay == 31` or `0` in Feb 2026, `1 Feb` to `28 Feb`).
/// - When `date > statementDate(date.year, date.month)`: the cycle runs from
///   `thisMonthStatementDate + 1 day` through `nextMonthStatementDate`
///   (e.g. for `statementDay == 12` on `21 Oct`, `13 Oct` to `12 Nov`).
///
/// Every calendar day belongs to strictly one cycle with zero gaps or overlaps.
CardCycleWindow computeCardCycleForDate({
  required int statementDay,
  required DateTime date,
}) {
  final d = DateTime(date.year, date.month, date.day);
  final thisMonthStmt = resolveCardStatementDateInMonth(
    year: d.year,
    month: d.month,
    statementDay: statementDay,
  );

  if (!d.isAfter(thisMonthStmt)) {
    final prevMonthAnchor = DateTime.utc(d.year, d.month - 1, 1);
    final prevStmt = resolveCardStatementDateInMonth(
      year: prevMonthAnchor.year,
      month: prevMonthAnchor.month,
      statementDay: statementDay,
    );
    final fromUtc = DateTime.utc(prevStmt.year, prevStmt.month, prevStmt.day + 1);
    return CardCycleWindow(
      cycleFrom: DateTime(fromUtc.year, fromUtc.month, fromUtc.day),
      cycleTo: thisMonthStmt,
    );
  }

  final fromUtc = DateTime.utc(
    thisMonthStmt.year,
    thisMonthStmt.month,
    thisMonthStmt.day + 1,
  );
  final nextMonthAnchor = DateTime.utc(d.year, d.month + 1, 1);
  final nextStmt = resolveCardStatementDateInMonth(
    year: nextMonthAnchor.year,
    month: nextMonthAnchor.month,
    statementDay: statementDay,
  );
  return CardCycleWindow(
    cycleFrom: DateTime(fromUtc.year, fromUtc.month, fromUtc.day),
    cycleTo: nextStmt,
  );
}

/// Returns the most recently completed [CardCycleWindow] whose `statementOn` is
/// strictly before [today] (`statementOn < today`).
CardCycleWindow computeLastPassedCardCycle({
  required int statementDay,
  required DateTime today,
}) {
  final d = DateTime(today.year, today.month, today.day);
  final current = computeCardCycleForDate(statementDay: statementDay, date: d);
  final prevEndUtc = DateTime.utc(
    current.cycleFrom.year,
    current.cycleFrom.month,
    current.cycleFrom.day - 1,
  );
  return computeCardCycleForDate(
    statementDay: statementDay,
    date: DateTime(prevEndUtc.year, prevEndUtc.month, prevEndUtc.day),
  );
}

/// Resolved pay-by date for a card statement (`V3.5a` item 2 & Phase 5 decision 2).
@immutable
class CardPayByResolution {
  final DateTime payByDate;

  /// `true` when `card.dueDay` was `null` and [payByDate] was inferred as
  /// `statementDate + 20 days` (`486:34073`: `12 Nov` -> `2 Dec`).
  final bool isDueDayInferred;

  const CardPayByResolution({
    required this.payByDate,
    required this.isDueDayInferred,
  });

  String get payByDateKey => formatAccountDateKey(payByDate);

  /// Short date (`'2 Dec'`, `'26 Nov'`).
  String get shortDateLabel =>
      '${payByDate.day} ${shortAccountMonthName(payByDate.month)}';

  /// Header label (`'Pay by 2 Dec'`).
  String get payByLabel => 'Pay by $shortDateLabel';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CardPayByResolution &&
          payByDateKey == other.payByDateKey &&
          isDueDayInferred == other.isDueDayInferred;

  @override
  int get hashCode => Object.hash(payByDateKey, isDueDayInferred);
}

/// Pure reading rule (`V3.5a` item 2): computes the pay-by date for a card's
/// [statementDate]:
/// - When [dueDay] is set (`1..31`, or `0` for last day): if the effective due
///   day in `statementDate`'s month falls strictly after `statementDate.day`
///   (e.g. `stmt 8 Nov`, `dueDay 26` -> `26 Nov`), returns that date in the
///   same month; otherwise returns the clamped due day in the following month
///   (e.g. `stmt 12 Nov`, `dueDay 2` -> `2 Dec`).
/// - When [dueDay] is `null`: defaults to `statementDate + 20 days` (`12 Nov`
///   -> `2 Dec`) with `isDueDayInferred == true`.
CardPayByResolution computeCardPayByDate({
  required DateTime statementDate,
  int? dueDay,
}) {
  if (!isValidCardDueDay(dueDay)) {
    throw ArgumentError.value(
      dueDay,
      'dueDay',
      'Card dueDay must be null, 0 (last day), or between 1 and 31.',
    );
  }
  final stmt = DateTime(
    statementDate.year,
    statementDate.month,
    statementDate.day,
  );
  if (dueDay == null) {
    final inferredUtc = DateTime.utc(
      stmt.year,
      stmt.month,
      stmt.day + kInferredCardDueOffsetDays,
    );
    return CardPayByResolution(
      payByDate: DateTime(inferredUtc.year, inferredUtc.month, inferredUtc.day),
      isDueDayInferred: true,
    );
  }

  final sameMonthDue = resolveCardStatementDayInMonth(
    year: stmt.year,
    month: stmt.month,
    statementDay: dueDay,
  );
  if (sameMonthDue > stmt.day) {
    return CardPayByResolution(
      payByDate: DateTime(stmt.year, stmt.month, sameMonthDue),
      isDueDayInferred: false,
    );
  }

  final nextAnchor = DateTime.utc(stmt.year, stmt.month + 1, 1);
  final nextMonthDue = resolveCardStatementDayInMonth(
    year: nextAnchor.year,
    month: nextAnchor.month,
    statementDay: dueDay,
  );
  return CardPayByResolution(
    payByDate: DateTime(nextAnchor.year, nextAnchor.month, nextMonthDue),
    isDueDayInferred: false,
  );
}

/// Next statement date, day countdown (`"In 22 days."`), and pay-by date for a
/// card (`V3.5a` item 2 & `486:34073`).
@immutable
class CardNextStatementSchedule {
  final CardCycleWindow currentCycle;
  final DateTime nextStatementDate;
  final int daysUntil;

  /// Countdown sentence (`'In 22 days.'`, `'In 1 day.'`, or `'Today.'`).
  final String countdownLabel;

  final CardPayByResolution payBy;

  const CardNextStatementSchedule({
    required this.currentCycle,
    required this.nextStatementDate,
    required this.daysUntil,
    required this.countdownLabel,
    required this.payBy,
  });

  String get nextStatementDateKey => formatAccountDateKey(nextStatementDate);

  /// `'12 Nov'` (`486:34073` big mono readout).
  String get nextStatementShortLabel =>
      '${nextStatementDate.day} ${shortAccountMonthName(nextStatementDate.month)}';

  /// `'Statement 12 Nov'` (`486:33983` list subtitle).
  String get listRowStatementLabel => 'Statement $nextStatementShortLabel';

  DateTime get payByDate => payBy.payByDate;
  String get payByLabel => payBy.payByLabel;
  bool get isDueDayInferred => payBy.isDueDayInferred;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CardNextStatementSchedule &&
          currentCycle == other.currentCycle &&
          nextStatementDateKey == other.nextStatementDateKey &&
          daysUntil == other.daysUntil &&
          countdownLabel == other.countdownLabel &&
          payBy == other.payBy;

  @override
  int get hashCode => Object.hash(
        currentCycle,
        nextStatementDateKey,
        daysUntil,
        countdownLabel,
        payBy,
      );
}

/// Pure reading rule (`V3.5a` item 2): computes the card's current cycle,
/// next statement date, `"In N days."` countdown, and pay-by date as of [today].
CardNextStatementSchedule computeCardNextStatement({
  required int statementDay,
  int? dueDay,
  required DateTime today,
}) {
  final todayDate = DateTime(today.year, today.month, today.day);
  final currentCycle = computeCardCycleForDate(
    statementDay: statementDay,
    date: todayDate,
  );
  final nextStmt = currentCycle.statementOn;
  final daysUntil = DateTime.utc(nextStmt.year, nextStmt.month, nextStmt.day)
      .difference(DateTime.utc(todayDate.year, todayDate.month, todayDate.day))
      .inDays;
  final countdown = daysUntil <= 0
      ? 'Today.'
      : (daysUntil == 1 ? 'In 1 day.' : 'In $daysUntil days.');
  final payBy = computeCardPayByDate(
    statementDate: nextStmt,
    dueDay: dueDay,
  );
  return CardNextStatementSchedule(
    currentCycle: currentCycle,
    nextStatementDate: nextStmt,
    daysUntil: daysUntil,
    countdownLabel: countdown,
    payBy: payBy,
  );
}

/// Evaluation of whether a card's most recent past statement is `"in"` and
/// awaiting reconciliation (`V3.5a` item 2 & `V3.5f` items 1–3).
@immutable
class CardStatementInStatus {
  /// `true` when the card's last statement date has strictly passed (`< today`),
  /// the card existed on or before that statement date (or has activity in that
  /// cycle), and no settled check is recorded for it.
  final bool isIn;

  /// Most recent completed statement cycle whose `statementOn < today` (`null`
  /// for bank accounts or stopped cards).
  final CardCycleWindow? statementCycle;

  /// Recorded [LocalStatementCheck] for `statementCycle.statementOnKey`, if any.
  final LocalStatementCheck? existingCheck;

  /// `true` when a prior `'off'` check exists and a newer linked spend was
  /// added in `statementCycle` after `existingCheck.checkedAt` (`V3.5f` item 2).
  final bool reopenedAfterOffFix;

  const CardStatementInStatus({
    required this.isIn,
    this.statementCycle,
    this.existingCheck,
    this.reopenedAfterOffFix = false,
  });

  static const CardStatementInStatus notApplicable =
      CardStatementInStatus(isIn: false);

  DateTime? get statementOn => statementCycle?.statementOn;
  String? get statementOnKey => statementCycle?.statementOnKey;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CardStatementInStatus &&
          isIn == other.isIn &&
          statementCycle == other.statementCycle &&
          existingCheck == other.existingCheck &&
          reopenedAfterOffFix == other.reopenedAfterOffFix;

  @override
  int get hashCode => Object.hash(
        isIn,
        statementCycle,
        existingCheck,
        reopenedAfterOffFix,
      );
}

/// Pure reading rule (`V3.5a` item 2): determines whether a card's statement is
/// `"in"` as of [today].
///
/// - A statement is `"in"` only on active (`closedAt == null`) cards whose most
///   recent statement date (`statementOn < today`) has strictly passed and falls
///   on or after the card's creation date (unless [expenses] or [subscriptions]
///   already carry linked items in that cycle), and has no check recorded for
///   `(card.id, statementOn)`.
/// - When an `'off'` check was recorded and the user subsequently saved a new
///   linked spend inside that cycle (`spend.createdAt > check.checkedAt`), the
///   statement becomes `"in"` again (`reopenedAfterOffFix == true`) so the user
///   can re-confirm the updated total (`V3.5f` item 2).
CardStatementInStatus evaluateCardStatementIn({
  required LocalAccount card,
  required DateTime today,
  required Iterable<LocalStatementCheck> checks,
  Iterable<LocalExpense>? expenses,
  Iterable<LocalSubscription>? subscriptions,
  Iterable<LocalCommitmentPayment> payments = const <LocalCommitmentPayment>[],
  Duration? timeZoneOffset,
}) {
  if (card.kind != AccountKind.card.wireValue ||
      card.closedAt != null ||
      card.statementDay == null ||
      !isValidCardStatementDay(card.statementDay)) {
    return CardStatementInStatus.notApplicable;
  }

  final todayDate = resolveCommitmentToday(
    today,
    timeZoneOffset: timeZoneOffset,
  );
  final lastCycle = computeLastPassedCardCycle(
    statementDay: card.statementDay!,
    today: todayDate,
  );

  final alignedCreated = alignCommitmentDateZone(
    card.createdAt,
    now: today,
    timeZoneOffset: timeZoneOffset,
  );
  final createdDate = DateTime(
    alignedCreated.year,
    alignedCreated.month,
    alignedCreated.day,
  );

  var hasActivityInCycle = false;
  if (expenses != null) {
    for (final exp in expenses) {
      if (exp.isTransfer || exp.accountRef != card.id) continue;
      final alignedExp = alignCommitmentDateZone(
        exp.expenseDate,
        now: today,
        timeZoneOffset: timeZoneOffset,
      );
      if (lastCycle.containsDate(alignedExp)) {
        hasActivityInCycle = true;
        break;
      }
    }
  }
  if (!hasActivityInCycle && subscriptions != null) {
    final cycleSummary = computeCardCycleSummary(
      card: card,
      cycle: lastCycle,
      expenses: const <LocalExpense>[],
      subscriptions: subscriptions,
      payments: payments,
      today: todayDate,
      timeZoneOffset: timeZoneOffset,
    );
    hasActivityInCycle = cycleSummary.emiCount > 0;
  }

  if (createdDate.isAfter(lastCycle.statementOn) && !hasActivityInCycle) {
    return CardStatementInStatus(
      isIn: false,
      statementCycle: lastCycle,
    );
  }

  LocalStatementCheck? matchingCheck;
  for (final check in checks) {
    if (check.accountId != card.id ||
        check.statementOn != lastCycle.statementOnKey) {
      continue;
    }
    if (matchingCheck == null ||
        check.checkedAt.toUtc().isAfter(matchingCheck.checkedAt.toUtc())) {
      matchingCheck = check;
    }
  }

  if (matchingCheck == null) {
    return CardStatementInStatus(
      isIn: true,
      statementCycle: lastCycle,
    );
  }

  if (matchingCheck.result == StatementCheckResult.off.wireValue &&
      expenses != null) {
    final checkedUtc = matchingCheck.checkedAt.toUtc();
    var cycleSpendCount = 0;
    var hasNewerSpend = false;
    for (final exp in expenses) {
      if (exp.isTransfer || exp.accountRef != card.id) continue;
      if (moneyAmountInPaise(exp.amount) <= 0) continue;
      final alignedExp = alignCommitmentDateZone(
        exp.expenseDate,
        now: today,
        timeZoneOffset: timeZoneOffset,
      );
      if (!lastCycle.containsDate(alignedExp)) continue;
      cycleSpendCount++;
      if (exp.createdAt.toUtc().isAfter(checkedUtc)) {
        hasNewerSpend = true;
      }
    }
    if (hasNewerSpend || cycleSpendCount != matchingCheck.spendCount) {
      return CardStatementInStatus(
        isIn: true,
        statementCycle: lastCycle,
        existingCheck: matchingCheck,
        reopenedAfterOffFix: true,
      );
    }
  }

  return CardStatementInStatus(
    isIn: false,
    statementCycle: lastCycle,
    existingCheck: matchingCheck,
  );
}

/// Convenience boolean wrapper around [evaluateCardStatementIn].
bool isCardStatementIn({
  required LocalAccount card,
  required DateTime today,
  required Iterable<LocalStatementCheck> checks,
  Iterable<LocalExpense>? expenses,
  Iterable<LocalSubscription>? subscriptions,
  Iterable<LocalCommitmentPayment> payments = const <LocalCommitmentPayment>[],
  Duration? timeZoneOffset,
}) =>
    evaluateCardStatementIn(
      card: card,
      today: today,
      checks: checks,
      expenses: expenses,
      subscriptions: subscriptions,
      payments: payments,
      timeZoneOffset: timeZoneOffset,
    ).isIn;

// =============================================================================
// 2. CARD CYCLE TOTAL, LINKED SPENDS & LINKED CARD EMIs (`V3.5a` item 2)
// =============================================================================

/// Single linked spend inside a card's statement cycle (`486:34073` `"On it so far"`).
@immutable
class CardCycleSpendItem {
  final LocalExpense expense;
  final DateTime localDate;
  final String dateKey;
  final String cleanCategory;
  final int amountPaise;

  const CardCycleSpendItem({
    required this.expense,
    required this.localDate,
    required this.dateKey,
    required this.cleanCategory,
    required this.amountPaise,
  });

  double get amount => paiseToRupees(amountPaise);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CardCycleSpendItem &&
          expense.id == other.expense.id &&
          dateKey == other.dateKey &&
          cleanCategory == other.cleanCategory &&
          amountPaise == other.amountPaise;

  @override
  int get hashCode => Object.hash(
        expense.id,
        dateKey,
        cleanCategory,
        amountPaise,
      );
}

/// Single linked card EMI falling due inside a card's statement cycle
/// (`486:34073`: `"Fridge EMI"`, `"EMI · 6 left"`, `"₹4,999"`).
@immutable
class CardCycleEmiItem {
  final LocalSubscription subscription;
  final String dueOn;
  final DateTime dueDate;
  final int amountPaise;
  final int leftInstallments;

  const CardCycleEmiItem({
    required this.subscription,
    required this.dueOn,
    required this.dueDate,
    required this.amountPaise,
    required this.leftInstallments,
  });

  double get amount => paiseToRupees(amountPaise);

  /// Subtitle on the card page (`"EMI · 6 left"`).
  String get subtitleLabel => 'EMI · $leftInstallments left';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CardCycleEmiItem &&
          subscription.id == other.subscription.id &&
          dueOn == other.dueOn &&
          amountPaise == other.amountPaise &&
          leftInstallments == other.leftInstallments;

  @override
  int get hashCode => Object.hash(
        subscription.id,
        dueOn,
        amountPaise,
        leftInstallments,
      );
}

/// Complete paise-safe summary of a card's statement cycle (`V3.5a` item 2).
@immutable
class CardCycleSummary {
  final String accountId;
  final CardCycleWindow cycle;
  final List<CardCycleSpendItem> spends;
  final List<CardCycleEmiItem> emis;
  final int spendTotalPaise;
  final int emiTotalPaise;
  final int totalPaise;

  CardCycleSummary({
    required this.accountId,
    required this.cycle,
    required List<CardCycleSpendItem> spends,
    required List<CardCycleEmiItem> emis,
    required this.spendTotalPaise,
    required this.emiTotalPaise,
    required this.totalPaise,
  })  : spends = List<CardCycleSpendItem>.unmodifiable(spends),
        emis = List<CardCycleEmiItem>.unmodifiable(emis);

  int get spendCount => spends.length;
  int get emiCount => emis.length;

  double get spendTotal => paiseToRupees(spendTotalPaise);
  double get emiTotal => paiseToRupees(emiTotalPaise);
  double get total => paiseToRupees(totalPaise);

  /// `true` when the cycle has zero linked spends and zero linked card EMIs
  /// (`486:33983`: `"Nothing yet"`).
  bool get isNothingYet =>
      spendCount == 0 && emiCount == 0 && totalPaise == 0;

  /// Formatted counts line (`486:34128`: `"11 spends and 2 EMIs."`).
  String get countsLabel => formatCardCycleCountsLabel(
        spendCount: spendCount,
        emiCount: emiCount,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CardCycleSummary &&
          accountId == other.accountId &&
          cycle == other.cycle &&
          spendTotalPaise == other.spendTotalPaise &&
          emiTotalPaise == other.emiTotalPaise &&
          totalPaise == other.totalPaise &&
          listEquals(spends, other.spends) &&
          listEquals(emis, other.emis);

  @override
  int get hashCode => Object.hash(
        accountId,
        cycle,
        spendTotalPaise,
        emiTotalPaise,
        totalPaise,
        Object.hashAll(spends),
        Object.hashAll(emis),
      );
}

/// Formats the statement-check / card-cycle counts sentence (`V3.5a` item 2 &
/// `486:34128`: `"11 spends and 2 EMIs."`).
String formatCardCycleCountsLabel({
  required int spendCount,
  required int emiCount,
}) {
  if (spendCount <= 0 && emiCount <= 0) {
    return 'Nothing yet.';
  }
  final spendsPart =
      '$spendCount ${spendCount == 1 ? 'spend' : 'spends'}';
  final emisPart = '$emiCount ${emiCount == 1 ? 'EMI' : 'EMIs'}';
  if (spendCount > 0 && emiCount > 0) {
    return '$spendsPart and $emisPart.';
  }
  return spendCount > 0 ? '$spendsPart.' : '$emisPart.';
}

/// Pure reading rule (`V3.5a` item 2): computes a card's cycle total in integer
/// paise from its linked spends (`LocalExpenses.accountRef == card.id`,
/// non-transfer) plus its linked card EMIs (`LocalSubscriptions.accountRef == card.id`,
/// `kind == 'loan'`, `loanType == 'card_emi'`) falling due inside [cycle].
CardCycleSummary computeCardCycleSummary({
  required LocalAccount card,
  required CardCycleWindow cycle,
  required Iterable<LocalExpense> expenses,
  required Iterable<LocalSubscription> subscriptions,
  Iterable<LocalCommitmentPayment> payments = const <LocalCommitmentPayment>[],
  required DateTime today,
  Duration? timeZoneOffset,
  String? homeCreatorId,
}) {
  final todayDate = resolveCommitmentToday(
    today,
    timeZoneOffset: timeZoneOffset,
  );
  final paymentList = payments is List<LocalCommitmentPayment>
      ? payments
      : payments.toList(growable: false);
  final paymentsBySubId = <String, List<LocalCommitmentPayment>>{};
  for (final p in paymentList) {
    (paymentsBySubId[p.subscriptionId] ??= <LocalCommitmentPayment>[]).add(p);
  }

  // 1. Linked spends inside `[cycle.cycleFrom .. cycle.cycleTo]`, newest first.
  final matchedSpends = <({CardCycleSpendItem item, DateTime zonedTimestamp})>[];
  var spendSumPaise = 0;

  for (final exp in expenses) {
    if (exp.isTransfer || exp.accountRef != card.id) continue;
    final zoned = alignCommitmentDateZone(
      exp.expenseDate,
      now: today,
      timeZoneOffset: timeZoneOffset,
    );
    final localDay = DateTime(zoned.year, zoned.month, zoned.day);
    final dateKey = formatAccountDateKey(localDay);
    if (!cycle.containsDateKey(dateKey)) continue;

    final paise = moneyAmountInPaise(exp.amount);
    if (paise <= 0) continue;
    spendSumPaise += paise;
    matchedSpends.add((
      item: CardCycleSpendItem(
        expense: exp,
        localDate: localDay,
        dateKey: dateKey,
        cleanCategory: cleanExpenseCategoryName(exp.category),
        amountPaise: paise,
      ),
      zonedTimestamp: zoned,
    ));
  }

  matchedSpends.sort((a, b) {
    final dayCmp = b.item.dateKey.compareTo(a.item.dateKey);
    if (dayCmp != 0) return dayCmp;
    final timeCmp = b.zonedTimestamp.compareTo(a.zonedTimestamp);
    if (timeCmp != 0) return timeCmp;
    final createdCmp =
        b.item.expense.createdAt.compareTo(a.item.expense.createdAt);
    if (createdCmp != 0) return createdCmp;
    return a.item.expense.id.compareTo(b.item.expense.id);
  });

  // 2. Linked card EMIs whose scheduled due date falls in `[cycleFrom .. cycleTo]`.
  final startMonth = formatAccountMonthKey(cycle.cycleFrom);
  final endMonth = formatAccountMonthKey(cycle.cycleTo);
  final candidateMonths = <String>[];
  for (var m = startMonth;
      m.compareTo(endMonth) <= 0;
      m = addAccountMonths(m, 1)) {
    candidateMonths.add(m);
  }

  final matchedEmis = <CardCycleEmiItem>[];
  var emiSumPaise = 0;

  for (final sub in subscriptions) {
    if (sub.accountRef != card.id) continue;
    final kind = resolveEffectiveCommitmentKind(
      sub,
      homeCreatorId: homeCreatorId,
    );
    if (kind != CommitmentKind.loan) continue;
    final loanType = resolveEffectiveLoanType(sub);
    if (loanType != CommitmentLoanType.cardEmi) continue;

    final subExplicitPayments =
        paymentsBySubId[sub.id] ?? const <LocalCommitmentPayment>[];
    final effectiveSubPayments = effectivePaymentsForLoan(
      subscription: sub,
      explicitPayments: subExplicitPayments,
      now: today,
      timeZoneOffset: timeZoneOffset,
    );
    final schedule = resolveSubscriptionLoanSchedule(
      sub,
      today: todayDate,
      payments: effectiveSubPayments,
    );
    final leftCount = schedule?.leftInstallments ?? 0;

    for (final m in candidateMonths) {
      final res = resolveCommitmentPaymentForMonth(
        subscription: sub,
        month: m,
        today: todayDate,
        payments: effectiveSubPayments,
        homeCreatorId: homeCreatorId,
      );
      if (!res.isActive || res.isSkipped || res.dueOn == null) continue;
      if (!cycle.containsDateKey(res.dueOn!)) continue;

      final rawAmount = res.paidAmount ?? res.scheduledAmount ?? sub.amount;
      final paise = moneyAmountInPaise(rawAmount);
      if (paise <= 0) continue;

      emiSumPaise += paise;
      matchedEmis.add(
        CardCycleEmiItem(
          subscription: sub,
          dueOn: res.dueOn!,
          dueDate: parseAccountDateKey(res.dueOn!),
          amountPaise: paise,
          leftInstallments: leftCount,
        ),
      );
    }
  }

  matchedEmis.sort((a, b) {
    final amtCmp = b.amountPaise.compareTo(a.amountPaise);
    if (amtCmp != 0) return amtCmp;
    final dueCmp = a.dueOn.compareTo(b.dueOn);
    if (dueCmp != 0) return dueCmp;
    return a.subscription.id.compareTo(b.subscription.id);
  });

  return CardCycleSummary(
    accountId: card.id,
    cycle: cycle,
    spends: matchedSpends.map((e) => e.item).toList(growable: false),
    emis: matchedEmis,
    spendTotalPaise: spendSumPaise,
    emiTotalPaise: emiSumPaise,
    totalPaise: spendSumPaise + emiSumPaise,
  );
}

// =============================================================================
// 3. BANK ACCOUNT "KEEP IN HERE", AUTO-DEBITS, DARK DAYS & COVERED (`V3.5a` item 2)
// =============================================================================

/// Single auto-debit entry on a bank account for a month (`486:34200`).
@immutable
class BankAutoDebitItem {
  final LocalSubscription subscription;

  /// The bill, subscription or loan kind; `null` for a SIP ([isSip]).
  final CommitmentKind? kind;
  final String dueOn;
  final DateTime dueDate;
  final int dayOfMonth;

  /// Row subtitle (`'Bill'`, `'Subscription'`, or the loan's lender text such
  /// as `'HDFC'` / `'Bajaj Finance'` per `486:34200`).
  final String subtitle;

  final int amountPaise;

  /// Row title: the commitment name, or for a SIP its goal's name when it has
  /// one (`"Emergency fund"`, `486:34200`).
  final String title;

  /// The SIP's goal id, when it has one (`V3.6i`).
  final String? goalRef;

  BankAutoDebitItem({
    required this.subscription,
    required this.kind,
    required this.dueOn,
    required this.dueDate,
    required this.dayOfMonth,
    required this.subtitle,
    required this.amountPaise,
    String? title,
    this.goalRef,
  }) : title = title ?? subscription.name;

  double get amount => paiseToRupees(amountPaise);

  /// `true` for a savings commitment (SIP) that leaves this account by
  /// auto-debit (`V3.6i` item 6).
  bool get isSip => kind == null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BankAutoDebitItem &&
          subscription.id == other.subscription.id &&
          kind == other.kind &&
          dueOn == other.dueOn &&
          dayOfMonth == other.dayOfMonth &&
          subtitle == other.subtitle &&
          amountPaise == other.amountPaise &&
          title == other.title &&
          goalRef == other.goalRef;

  @override
  int get hashCode => Object.hash(
        subscription.id,
        kind,
        dueOn,
        dayOfMonth,
        subtitle,
        amountPaise,
        title,
        goalRef,
      );
}

/// One day cell (`1..daysInMonth`) in [BankCalendarMonthData] (`486:34200`
/// `"Dark days: money leaves this account."`).
@immutable
class BankCalendarDay {
  final int day;
  final bool isDarkDay;
  final int totalPaise;
  final int autoDebitCount;

  const BankCalendarDay({
    required this.day,
    required this.isDarkDay,
    required this.totalPaise,
    required this.autoDebitCount,
  });

  double get total => paiseToRupees(totalPaise);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BankCalendarDay &&
          day == other.day &&
          isDarkDay == other.isDarkDay &&
          totalPaise == other.totalPaise &&
          autoDebitCount == other.autoDebitCount;

  @override
  int get hashCode => Object.hash(day, isDarkDay, totalPaise, autoDebitCount);
}

/// Monday-first (`M T W T F S S`) day-dot calendar data for a bank account
/// (`486:34200`).
@immutable
class BankCalendarMonthData {
  final String month;
  final int year;
  final int monthNumber;
  final int daysInMonth;

  /// Number of leading empty cells (`0` for Monday .. `6` for Sunday).
  final int leadingEmptyCells;

  final List<BankCalendarDay> days;

  BankCalendarMonthData({
    required this.month,
    required this.year,
    required this.monthNumber,
    required this.daysInMonth,
    required this.leadingEmptyCells,
    required List<BankCalendarDay> days,
  }) : days = List<BankCalendarDay>.unmodifiable(days);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BankCalendarMonthData &&
          month == other.month &&
          daysInMonth == other.daysInMonth &&
          leadingEmptyCells == other.leadingEmptyCells &&
          listEquals(days, other.days);

  @override
  int get hashCode => Object.hash(
        month,
        daysInMonth,
        leadingEmptyCells,
        Object.hashAll(days),
      );
}

/// Resolved income landing into a bank account in a queried month (`V3.5a` item 2).
@immutable
class BankLandingIncomeItem {
  final LocalIncome income;
  final String landingDateKey;
  final DateTime landingDate;
  final int? amountPaise;

  const BankLandingIncomeItem({
    required this.income,
    required this.landingDateKey,
    required this.landingDate,
    this.amountPaise,
  });

  double? get amount =>
      amountPaise == null ? null : paiseToRupees(amountPaise!);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BankLandingIncomeItem &&
          income.id == other.income.id &&
          landingDateKey == other.landingDateKey &&
          amountPaise == other.amountPaise;

  @override
  int get hashCode => Object.hash(income.id, landingDateKey, amountPaise);
}

/// Complete `"Keep in here"` summary for a bank account in `'YYYY-MM'` [month]
/// (`V3.5a` item 2 & `486:33983` / `486:34200`).
@immutable
class BankMonthAutoDebitsSummary {
  final String accountId;
  final String month;
  final int keepInHerePaise;
  final List<BankAutoDebitItem> autoDebits;
  final List<int> darkDays;
  final BankCalendarMonthData calendar;
  final List<BankLandingIncomeItem> landingIncomes;
  final bool isCovered;

  BankMonthAutoDebitsSummary({
    required this.accountId,
    required this.month,
    required this.keepInHerePaise,
    required List<BankAutoDebitItem> autoDebits,
    required List<int> darkDays,
    required this.calendar,
    required List<BankLandingIncomeItem> landingIncomes,
    required this.isCovered,
  })  : autoDebits = List<BankAutoDebitItem>.unmodifiable(autoDebits),
        darkDays = List<int>.unmodifiable(darkDays),
        landingIncomes =
            List<BankLandingIncomeItem>.unmodifiable(landingIncomes);

  double get keepInHere => paiseToRupees(keepInHerePaise);
  int get autoDebitCount => autoDebits.length;
  bool get hasAutoDebits => autoDebits.isNotEmpty;

  DateTime? get firstAutoDebitDate =>
      autoDebits.isEmpty ? null : autoDebits.first.dueDate;

  String? get firstAutoDebitDateKey =>
      autoDebits.isEmpty ? null : autoDebits.first.dueOn;

  /// `'By 1 Nov'` (`486:34200`).
  String? get byFirstAutoDebitLabel {
    final first = firstAutoDebitDate;
    if (first == null) return null;
    return 'By ${first.day} ${shortAccountMonthName(first.month)}';
  }

  /// Earliest income landing into this account on or before [firstAutoDebitDateKey],
  /// when [isCovered] is `true`.
  BankLandingIncomeItem? get firstCoveringIncome {
    final firstDebitKey = firstAutoDebitDateKey;
    if (firstDebitKey == null) return null;
    for (final item in landingIncomes) {
      if (item.landingDateKey.compareTo(firstDebitKey) <= 0) {
        return item;
      }
    }
    return null;
  }

  /// Full month name (`'November'`).
  String get monthName =>
      fullAccountMonthName(parseAccountMonthKey(month).month);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BankMonthAutoDebitsSummary &&
          accountId == other.accountId &&
          month == other.month &&
          keepInHerePaise == other.keepInHerePaise &&
          isCovered == other.isCovered &&
          listEquals(autoDebits, other.autoDebits) &&
          listEquals(darkDays, other.darkDays) &&
          calendar == other.calendar &&
          listEquals(landingIncomes, other.landingIncomes);

  @override
  int get hashCode => Object.hash(
        accountId,
        month,
        keepInHerePaise,
        isCovered,
        Object.hashAll(autoDebits),
        Object.hashAll(darkDays),
        calendar,
        Object.hashAll(landingIncomes),
      );
}

/// Pure reading rule (`V3.5a` item 2): computes a bank account's `"Keep in here"`
/// total, date-ordered auto-debits list, calendar dark days, and `"covered"`
/// flag for `'YYYY-MM'` [month]:
///
/// - Sums only `'auto'` bills, `'auto'` subscriptions, and `'auto'` bank/merchant
///   EMIs linked to `account.id` that fall due (and are not skipped) in [month].
/// - Also sums auto-debit SIPs (savings commitments, `V3.6i` item 6; frame
///   `486:34200` "Emergency fund · SIP"), read through `resolveSavingSip` with
///   their [savingPlans] row (how it goes in, starts on, goal). Legacy SIPs with
///   no plan use the commitment's `markedHow`. They respect the start date,
///   skipped months and stopped SIPs, and are titled by [savingGoalNames]
///   (goal id to name) when they have a goal. SIPs are never bills or loans.
/// - Excludes manual ("by-you") bills/loans/SIPs and card EMIs.
/// - Orders auto-debits by calendar `dueOn` ascending (breaking same-day ties by
///   amount descending, then name/id, matching `486:34200`).
/// - Marks `isCovered == true` when at least one active non-skipped income with
///   `income.accountRef == account.id` lands on or before the first auto-debit's
///   due date in [month].
BankMonthAutoDebitsSummary computeBankAutoDebitsForMonth({
  required LocalAccount account,
  required String month,
  required Iterable<LocalSubscription> subscriptions,
  Iterable<LocalCommitmentPayment> payments = const <LocalCommitmentPayment>[],
  Iterable<LocalIncome> incomes = const <LocalIncome>[],
  Iterable<LocalIncomeAmount>? incomeAmounts,
  Iterable<LocalIncomeReceipt> incomeReceipts = const <LocalIncomeReceipt>[],
  required DateTime today,
  Duration? timeZoneOffset,
  String? homeCreatorId,
  Iterable<LocalSavingPlan> savingPlans = const <LocalSavingPlan>[],
  Map<String, String> savingGoalNames = const <String, String>{},
}) {
  final parsedMonth = parseAccountMonthKey(month);
  final plansBySubId = <String, LocalSavingPlan>{
    for (final p in savingPlans) p.subscriptionId: p,
  };
  final todayDate = resolveCommitmentToday(
    today,
    timeZoneOffset: timeZoneOffset,
  );
  final paymentList = payments is List<LocalCommitmentPayment>
      ? payments
      : payments.toList(growable: false);
  final paymentsBySubId = <String, List<LocalCommitmentPayment>>{};
  for (final p in paymentList) {
    (paymentsBySubId[p.subscriptionId] ??= <LocalCommitmentPayment>[]).add(p);
  }

  final items = <BankAutoDebitItem>[];
  var keepSumPaise = 0;

  for (final sub in subscriptions) {
    if (sub.accountRef != account.id) continue;

    final kind = resolveEffectiveCommitmentKind(
      sub,
      homeCreatorId: homeCreatorId,
    );
    if (kind == null) {
      // Savings commitments (SIPs): only auto-debit ones leave this account.
      final sip = resolveSavingSip(
        subscription: sub,
        plan: plansBySubId[sub.id],
        homeCreatorId: homeCreatorId,
      );
      if (sip == null || !sip.isAutoDebit || !sip.isScheduledInMonth(month)) {
        continue;
      }
      final dueOn =
          resolveCommitmentDueDateKey(month: month, dueDay: sip.dueDay);
      LocalCommitmentPayment? payment;
      for (final p in paymentsBySubId[sub.id] ??
          const <LocalCommitmentPayment>[]) {
        if (p.dueOn == dueOn) payment = p;
      }
      if (payment?.state == CommitmentPaymentState.skipped.wireValue) {
        continue;
      }
      final paid = payment?.state == CommitmentPaymentState.paid.wireValue
          ? payment?.amount
          : null;
      final sipPaise = moneyAmountInPaise(paid ?? sub.amount);
      if (sipPaise <= 0) continue;
      final dueDate = parseAccountDateKey(dueOn);
      final goalName = sip.goalRef == null
          ? null
          : savingGoalNames[sip.goalRef!]?.trim();
      keepSumPaise += sipPaise;
      items.add(
        BankAutoDebitItem(
          subscription: sub,
          kind: null,
          dueOn: dueOn,
          dueDate: dueDate,
          dayOfMonth: dueDate.day,
          subtitle: 'SIP',
          amountPaise: sipPaise,
          title: (goalName != null && goalName.isNotEmpty) ? goalName : null,
          goalRef: sip.goalRef,
        ),
      );
      continue;
    }

    final markedHow = resolveEffectiveMarkedHow(sub);
    if (markedHow != CommitmentMarkedHow.auto) continue;

    if (kind == CommitmentKind.loan) {
      final loanType = resolveEffectiveLoanType(sub);
      if (loanType == CommitmentLoanType.cardEmi) continue;
    }

    final subExplicitPayments =
        paymentsBySubId[sub.id] ?? const <LocalCommitmentPayment>[];
    final effectiveSubPayments = kind == CommitmentKind.loan
        ? effectivePaymentsForLoan(
            subscription: sub,
            explicitPayments: subExplicitPayments,
            now: today,
            timeZoneOffset: timeZoneOffset,
          )
        : subExplicitPayments;

    final res = resolveCommitmentPaymentForMonth(
      subscription: sub,
      month: month,
      today: todayDate,
      payments: effectiveSubPayments,
      homeCreatorId: homeCreatorId,
    );
    if (!res.isActive || res.isSkipped || res.dueOn == null) continue;

    final rawAmt = res.paidAmount ?? res.scheduledAmount ?? sub.amount;
    final paise = moneyAmountInPaise(rawAmt);
    if (paise <= 0) continue;

    final dueDate = parseAccountDateKey(res.dueOn!);
    final String subtitle;
    if (kind == CommitmentKind.bill) {
      subtitle = 'Bill';
    } else if (kind == CommitmentKind.subscription) {
      subtitle = 'Subscription';
    } else {
      final lender = (sub.lender ?? sub.financedThrough ?? '').trim();
      subtitle = lender.isNotEmpty ? lender : 'Loan';
    }

    keepSumPaise += paise;
    items.add(
      BankAutoDebitItem(
        subscription: sub,
        kind: kind,
        dueOn: res.dueOn!,
        dueDate: dueDate,
        dayOfMonth: dueDate.day,
        subtitle: subtitle,
        amountPaise: paise,
      ),
    );
  }

  items.sort((a, b) {
    final dueCmp = a.dueOn.compareTo(b.dueOn);
    if (dueCmp != 0) return dueCmp;
    final amtCmp = b.amountPaise.compareTo(a.amountPaise);
    if (amtCmp != 0) return amtCmp;
    final nameCmp = a.title.compareTo(b.title);
    if (nameCmp != 0) return nameCmp;
    return a.subscription.id.compareTo(b.subscription.id);
  });

  // Build dark days & Monday-first calendar grid:
  final paiseByDay = <int, int>{};
  final countByDay = <int, int>{};
  for (final item in items) {
    paiseByDay[item.dayOfMonth] =
        (paiseByDay[item.dayOfMonth] ?? 0) + item.amountPaise;
    countByDay[item.dayOfMonth] = (countByDay[item.dayOfMonth] ?? 0) + 1;
  }
  final darkDays = paiseByDay.keys.toList()..sort();

  final dim = daysInAccountCalendarMonth(parsedMonth.year, parsedMonth.month);
  final firstWeekday =
      DateTime.utc(parsedMonth.year, parsedMonth.month, 1).weekday; // 1=Mon..7=Sun
  final calendarDays = List<BankCalendarDay>.generate(dim, (i) {
    final day = i + 1;
    final dayPaise = paiseByDay[day] ?? 0;
    final dayCount = countByDay[day] ?? 0;
    return BankCalendarDay(
      day: day,
      isDarkDay: dayCount > 0,
      totalPaise: dayPaise,
      autoDebitCount: dayCount,
    );
  }, growable: false);

  final calendar = BankCalendarMonthData(
    month: month,
    year: parsedMonth.year,
    monthNumber: parsedMonth.month,
    daysInMonth: dim,
    leadingEmptyCells: firstWeekday - 1,
    days: calendarDays,
  );

  // Evaluate incomes going into this bank account in `month`:
  final landingIncomes = <BankLandingIncomeItem>[];
  for (final inc in incomes) {
    if (inc.accountRef != account.id) continue;

    if (incomeAmounts != null) {
      // Money lands on the day it arrives (`V3.10c`): calendar month as-is.
      final res = resolveIncomeStatusForCreditMonth(
        income: inc,
        month: month,
        today: todayDate,
        amounts: incomeAmounts,
        receipts: incomeReceipts,
      );
      if (!res.isActive || res.isSkipped) continue;
      final effAmt = res.effectiveAmount ?? res.scheduledAmount;
      if (effAmt == null || moneyAmountInPaise(effAmt) <= 0) continue;
      final dateKey = res.landedOn ?? res.scheduledDate;
      if (dateKey == null || !isValidAccountDateKey(dateKey)) continue;
      landingIncomes.add(
        BankLandingIncomeItem(
          income: inc,
          landingDateKey: dateKey,
          landingDate: parseAccountDateKey(dateKey),
          amountPaise: moneyAmountInPaise(effAmt),
        ),
      );
    } else {
      // Pure evaluation when callers omit `incomeAmounts`: check active schedule
      // and receipt state directly.
      LocalIncomeReceipt? matchingReceipt;
      for (final r in incomeReceipts) {
        if (r.incomeId == inc.id && r.month == month) {
          matchingReceipt = r;
          break;
        }
      }
      if (matchingReceipt?.state == IncomeReceiptState.skipped.wireValue) {
        continue;
      }
      if (!isIncomeActiveInMonth(
        income: inc,
        month: month,
        receipt: matchingReceipt,
      )) {
        continue;
      }
      String? dateKey = matchingReceipt?.landedOn;
      if (dateKey == null || !isValidAccountDateKey(dateKey)) {
        if (inc.kind == IncomeKind.monthly.wireValue) {
          dateKey = resolveMonthlyPaydayDateKey(
            month: month,
            dayOfMonth: (inc.dayOfMonth ?? 1).clamp(1, 31),
          );
        } else {
          dateKey = inc.receivedOn;
        }
      }
      if (dateKey == null || !isValidAccountDateKey(dateKey)) continue;
      landingIncomes.add(
        BankLandingIncomeItem(
          income: inc,
          landingDateKey: dateKey,
          landingDate: parseAccountDateKey(dateKey),
        ),
      );
    }
  }

  landingIncomes.sort((a, b) {
    final dateCmp = a.landingDateKey.compareTo(b.landingDateKey);
    if (dateCmp != 0) return dateCmp;
    final amtCmp = (b.amountPaise ?? 0).compareTo(a.amountPaise ?? 0);
    if (amtCmp != 0) return amtCmp;
    return a.income.id.compareTo(b.income.id);
  });

  final firstDebitKey = items.isEmpty ? null : items.first.dueOn;
  final isCovered = firstDebitKey != null &&
      landingIncomes.any(
        (inc) => inc.landingDateKey.compareTo(firstDebitKey) <= 0,
      );

  return BankMonthAutoDebitsSummary(
    accountId: account.id,
    month: month,
    keepInHerePaise: keepSumPaise,
    autoDebits: items,
    darkDays: darkDays,
    calendar: calendar,
    landingIncomes: landingIncomes,
    isCovered: isCovered,
  );
}

/// Resolves the upcoming planning `'YYYY-MM'` month shown on `"Keep in Bank ··7781"`
/// (`486:33983` & `486:34200`):
/// - When the current calendar month has auto-debits whose first due date is on
///   or after [today] (e.g. `1 Nov` on `1 Nov`), returns the current month.
/// - Once the current month's first auto-debit has passed (e.g. `21 Oct` or
///   `28 Oct` top-up day after `1 Oct`), returns the next calendar month
///   (`'2026-11'`, `"FOR NOVEMBER"` / `"BY 1 NOV"`).
String resolveBankPlanningMonth({
  required LocalAccount account,
  required Iterable<LocalSubscription> subscriptions,
  Iterable<LocalCommitmentPayment> payments = const <LocalCommitmentPayment>[],
  required DateTime today,
  Duration? timeZoneOffset,
  String? homeCreatorId,
  Iterable<LocalSavingPlan> savingPlans = const <LocalSavingPlan>[],
}) {
  final todayDate = resolveCommitmentToday(
    today,
    timeZoneOffset: timeZoneOffset,
  );
  final currentMonth = formatAccountMonthKey(todayDate);
  final todayKey = formatAccountDateKey(todayDate);

  final currentSummary = computeBankAutoDebitsForMonth(
    account: account,
    month: currentMonth,
    subscriptions: subscriptions,
    payments: payments,
    today: todayDate,
    timeZoneOffset: timeZoneOffset,
    homeCreatorId: homeCreatorId,
    savingPlans: savingPlans,
  );

  final firstThisMonthKey = currentSummary.firstAutoDebitDateKey;
  if (firstThisMonthKey != null && todayKey.compareTo(firstThisMonthKey) <= 0) {
    return currentMonth;
  }

  final nextMonth = addAccountMonths(currentMonth, 1);
  if (firstThisMonthKey != null) {
    return nextMonth;
  }

  final nextSummary = computeBankAutoDebitsForMonth(
    account: account,
    month: nextMonth,
    subscriptions: subscriptions,
    payments: payments,
    today: todayDate,
    timeZoneOffset: timeZoneOffset,
    homeCreatorId: homeCreatorId,
    savingPlans: savingPlans,
  );
  return nextSummary.hasAutoDebits ? nextMonth : currentMonth;
}

// =============================================================================
// 4. INFERRED "LINK N EMIs TO <CARD>?" OFFER (`V3.5a` item 3 & Phase 5 decision 3)
// =============================================================================

const Set<String> _kCardMatchNoiseTokens = <String>{
  'card',
  'cards',
  'credit',
  'bank',
  'emi',
  'emis',
};

Set<String> _extractCardMatchTokens(String raw) {
  final cleaned = raw
      .toLowerCase()
      .replaceAll(RegExp(r'[·•*]+'), ' ')
      .replaceAll(RegExp(r'\b\d{4}\b'), ' ')
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ');
  final tokens = <String>{};
  for (final part in cleaned.split(RegExp(r'\s+'))) {
    final t = part.trim();
    if (t.length < 2 || _kCardMatchNoiseTokens.contains(t)) continue;
    tokens.add(t);
  }
  return tokens;
}

/// Pure offer model returned when a card's nickname matches one or more
/// unlinked card EMIs (`V3.5a` item 3 & `V3.5b` item 3: `"Link 2 EMIs to Amex?"`).
@immutable
class CardEmiLinkOffer {
  final LocalAccount card;
  final List<LocalSubscription> matchingEmis;

  CardEmiLinkOffer({
    required this.card,
    required List<LocalSubscription> matchingEmis,
  }) : matchingEmis = List<LocalSubscription>.unmodifiable(matchingEmis);

  int get count => matchingEmis.length;

  /// Sheet title (`"Link 2 EMIs to Amex?"` / `"Link 1 EMI to HDFC Millennia?"`).
  String get promptTitle =>
      'Link $count ${count == 1 ? 'EMI' : 'EMIs'} to ${card.nickname}?';

  List<String> get subscriptionIds =>
      matchingEmis.map((s) => s.id).toList(growable: false);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CardEmiLinkOffer &&
          card.id == other.card.id &&
          listEquals(subscriptionIds, other.subscriptionIds);

  @override
  int get hashCode => Object.hash(card.id, Object.hashAll(subscriptionIds));
}

/// Pure reading/matching rule (`V3.5a` item 3 & Phase 5 decision 3):
/// finds active, unlinked (`accountRef == null`) card EMIs (`kind == 'loan'`,
/// `loanType == 'card_emi'`) whose `lender` / `financedThrough` text matches
/// [card]'s `nickname`.
///
/// **Inferred matching rule** (documented in `product/ACCOUNTS_V3.md` & report):
/// 1. Normalizes `card.nickname` and `emi.lender` into lowercase alphanumeric
///    brand tokens excluding generic words (`card`, `cards`, `credit`, `bank`,
///    `emi`) and 4-digit suffixes.
/// 2. Requires non-empty token sets where either `emiTokens ⊆ cardTokens`
///    (e.g. `'Amex card'` -> `{'amex'}` matches `'Amex'`; `'HDFC card'` ->
///    `{'hdfc'}` matches `'HDFC Regalia'`; `'ICICI card'` -> `{'icici'}` matches
///    `'Amazon Pay ICICI'`) or `cardTokens ⊆ emiTokens`.
/// 3. When [viewerUserId] / [partnerUserId] / [homeCreatorId] can distinguish
///    household members, restricts non-shared (`whoPays != 'both'`) EMIs to
///    those belonging to `card.ownerUserId` so adding your `HDFC Regalia` never
///    offers Ancy's `HDFC card` EMI (`e19`), and vice versa.
/// 4. **Never mutates or links any record**; callers link only on explicit user
///    confirmation.
CardEmiLinkOffer? findMatchingCardEmisForOffer({
  required LocalAccount card,
  required Iterable<LocalSubscription> subscriptions,
  String? homeCreatorId,
  String? viewerUserId,
  String? partnerUserId,
}) {
  if (card.kind != AccountKind.card.wireValue || card.closedAt != null) {
    return null;
  }
  final cardTokens = _extractCardMatchTokens(card.nickname);
  if (cardTokens.isEmpty) return null;

  final effectiveCreatorId = homeCreatorId ?? viewerUserId;
  final cardOwner = card.ownerUserId.trim();

  final matches = <LocalSubscription>[];
  for (final sub in subscriptions) {
    if (!sub.isActive || sub.closedAt != null) continue;
    if (sub.accountRef != null && sub.accountRef!.trim().isNotEmpty) continue;

    final kind = resolveEffectiveCommitmentKind(
      sub,
      homeCreatorId: effectiveCreatorId,
    );
    if (kind != CommitmentKind.loan) continue;
    if (resolveEffectiveLoanType(sub) != CommitmentLoanType.cardEmi) continue;

    // Check owner compatibility when household user IDs are known:
    if (cardOwner.isNotEmpty &&
        (effectiveCreatorId != null || partnerUserId != null)) {
      final who = resolveEffectiveWhoPays(
        sub,
        homeCreatorId: effectiveCreatorId,
      );
      if (who == CommitmentWhoPays.you &&
          effectiveCreatorId != null &&
          effectiveCreatorId.isNotEmpty &&
          cardOwner != effectiveCreatorId) {
        continue;
      }
      if (who == CommitmentWhoPays.ancy) {
        if (partnerUserId != null &&
            partnerUserId.isNotEmpty &&
            cardOwner != partnerUserId) {
          continue;
        }
        if (partnerUserId == null &&
            effectiveCreatorId != null &&
            effectiveCreatorId.isNotEmpty &&
            cardOwner == effectiveCreatorId) {
          continue;
        }
      }
    }

    final rawLender = (sub.lender ?? sub.financedThrough ?? '').trim();
    if (rawLender.isEmpty) continue;
    final lenderTokens = _extractCardMatchTokens(rawLender);
    if (lenderTokens.isEmpty) continue;

    final lenderInCard = lenderTokens.every(cardTokens.contains);
    final cardInLender = cardTokens.every(lenderTokens.contains);
    if (lenderInCard || cardInLender) {
      matches.add(sub);
    }
  }

  if (matches.isEmpty) return null;
  matches.sort((a, b) {
    final amtCmp =
        moneyAmountInPaise(b.amount).compareTo(moneyAmountInPaise(a.amount));
    if (amtCmp != 0) return amtCmp;
    return a.id.compareTo(b.id);
  });
  return CardEmiLinkOffer(card: card, matchingEmis: matches);
}

// =============================================================================
// 5. ACCOUNT CHIP ITEMS & LINK COUNTS (`V3.5a` items 3 & 6)
// =============================================================================

/// Counts of household records linking to an account (`V3.5a` item 3:
/// delete is allowed only when `totalCount == 0`, otherwise offer stop tracking).
@immutable
class AccountLinkCounts {
  final int spendCount;
  final int billCount;
  final int loanCount;
  final int savingsCount;
  final int incomeCount;

  const AccountLinkCounts({
    this.spendCount = 0,
    this.billCount = 0,
    this.loanCount = 0,
    this.savingsCount = 0,
    this.incomeCount = 0,
  });

  static const AccountLinkCounts zero = AccountLinkCounts();

  int get totalCount =>
      spendCount + billCount + loanCount + savingsCount + incomeCount;

  bool get hasLinks => totalCount > 0;
  bool get canDelete => totalCount == 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AccountLinkCounts &&
          spendCount == other.spendCount &&
          billCount == other.billCount &&
          loanCount == other.loanCount &&
          savingsCount == other.savingsCount &&
          incomeCount == other.incomeCount;

  @override
  int get hashCode => Object.hash(
        spendCount,
        billCount,
        loanCount,
        savingsCount,
        incomeCount,
      );
}

/// Pure counter of records referencing [accountId] across expenses,
/// commitments, and incomes (`V3.5a` item 3).
AccountLinkCounts computeAccountLinkCounts({
  required String accountId,
  required Iterable<LocalExpense> expenses,
  required Iterable<LocalSubscription> subscriptions,
  required Iterable<LocalIncome> incomes,
  Iterable<LocalSavingEntry> savingEntries = const <LocalSavingEntry>[],
  String? homeCreatorId,
}) {
  if (accountId.isEmpty) return AccountLinkCounts.zero;
  var spends = 0;
  for (final e in expenses) {
    if (e.accountRef == accountId) spends++;
  }
  var bills = 0;
  var loans = 0;
  var savings = 0;
  for (final s in subscriptions) {
    if (s.accountRef != accountId) continue;
    final kind = resolveEffectiveCommitmentKind(
      s,
      homeCreatorId: homeCreatorId,
    );
    if (kind == null) {
      savings++;
    } else if (kind == CommitmentKind.loan) {
      loans++;
    } else {
      bills++;
    }
  }
  for (final entry in savingEntries) {
    if (entry.subscriptionRef != null) continue;
    if (entry.accountRef == accountId) savings++;
  }
  var incCount = 0;
  for (final i in incomes) {
    if (i.accountRef == accountId) incCount++;
  }
  return AccountLinkCounts(
    spendCount: spends,
    billCount: bills,
    loanCount: loans,
    savingsCount: savings,
    incomeCount: incCount,
  );
}

/// Single item in the reusable account chip row (`V3.5a` item 6 & `V3.5b` item 1),
/// always ending with the trailing `"+ Add account"` action chip.
@immutable
class V3AccountChipEntry {
  final LocalAccount? account;
  final String label;
  final String semanticsLabel;
  final bool isSelected;
  final bool isStopped;
  final bool isAddAccountChip;

  const V3AccountChipEntry._({
    this.account,
    required this.label,
    required this.semanticsLabel,
    required this.isSelected,
    required this.isStopped,
    required this.isAddAccountChip,
  });

  factory V3AccountChipEntry.account({
    required LocalAccount account,
    required bool isSelected,
  }) {
    final stopped = account.closedAt != null;
    final displayLabel = formatAccountDisplayLabel(
      nickname: account.nickname,
      last4: account.last4,
    );
    return V3AccountChipEntry._(
      account: account,
      label: displayLabel,
      semanticsLabel: formatAccountSemanticsLabel(
        nickname: account.nickname,
        last4: account.last4,
        selected: isSelected,
        stopped: stopped,
      ),
      isSelected: isSelected,
      isStopped: stopped,
      isAddAccountChip: false,
    );
  }

  const V3AccountChipEntry.addAccount({
    String label = '+ Add account',
  }) : this._(
          label: label,
          semanticsLabel: 'Add account',
          isSelected: false,
          isStopped: false,
          isAddAccountChip: true,
        );

  AccountKind? get kind =>
      account == null ? null : AccountKind.tryFromWire(account!.kind);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3AccountChipEntry &&
          account?.id == other.account?.id &&
          label == other.label &&
          semanticsLabel == other.semanticsLabel &&
          isSelected == other.isSelected &&
          isStopped == other.isStopped &&
          isAddAccountChip == other.isAddAccountChip;

  @override
  int get hashCode => Object.hash(
        account?.id,
        label,
        semanticsLabel,
        isSelected,
        isStopped,
        isAddAccountChip,
      );
}

/// Builds the ordered account/card chip list for [place], keeping any currently
/// selected stopped account visible when editing an existing linked record and
/// always appending the trailing `"+ Add account"` chip (`V3.5a` item 6 &
/// `V3.5b` item 1).
List<V3AccountChipEntry> buildAccountChipsForPlace({
  required AccountChipPlace place,
  required Iterable<LocalAccount> accounts,
  String? selectedAccountId,
}) {
  final activeCards = <LocalAccount>[];
  final activeBanks = <LocalAccount>[];
  LocalAccount? selectedStopped;

  for (final acc in accounts) {
    final kind = AccountKind.tryFromWire(acc.kind);
    if (kind == null || !place.acceptsKind(kind)) continue;
    if (acc.closedAt != null) {
      if (selectedAccountId != null && acc.id == selectedAccountId) {
        selectedStopped = acc;
      }
      continue;
    }
    if (kind == AccountKind.card) {
      activeCards.add(acc);
    } else {
      activeBanks.add(acc);
    }
  }

  // Cards precede banks on spends (`486:15535`) and manual ("I pay it") bills
  // (`486:16384`: `Card ··4521`, `Bank ··7781`).
  final orderedAccounts = (place == AccountChipPlace.spend ||
          place == AccountChipPlace.manualBill)
      ? <LocalAccount>[...activeCards, ...activeBanks]
      : <LocalAccount>[...activeBanks, ...activeCards];

  final entries = <V3AccountChipEntry>[
    for (final acc in orderedAccounts)
      V3AccountChipEntry.account(
        account: acc,
        isSelected: selectedAccountId != null && acc.id == selectedAccountId,
      ),
    if (selectedStopped != null)
      V3AccountChipEntry.account(
        account: selectedStopped,
        isSelected: true,
      ),
    const V3AccountChipEntry.addAccount(),
  ];

  return List<V3AccountChipEntry>.unmodifiable(entries);
}

/// Formats a rupee figure using Cove's Indian currency formatter (helper used
/// across account summaries & reminder previews; never calls `toStringAsFixed`).
String formatAccountRupees(
  double amount, {
  bool compact = false,
  String symbol = '₹',
}) =>
    '$symbol${formatCoveAmount(amount, compact: compact)}';

// =============================================================================
// V3.16g: a stopped account, read only (692:32876)
// =============================================================================

/// The last day [dayOfMonth] fell on or before [stoppedOn] (clamped to the
/// month's length): "What left it, till then" dates each auto-debit by it.
DateTime lastDueOnOrBefore(int dayOfMonth, DateTime stoppedOn) {
  DateTime clamp(int year, int month) {
    final last = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, dayOfMonth.clamp(1, last));
  }

  final stop = DateTime(stoppedOn.year, stoppedOn.month, stoppedOn.day);
  final inMonth = clamp(stop.year, stop.month);
  if (!inMonth.isAfter(stop)) return inMonth;
  return clamp(stop.year, stop.month - 1);
}

/// One row of "What left it, till then": the name and "₹85,000 · 2 Oct".
@immutable
class StoppedAccountHistoryRow {
  final String id;
  final String title;
  final double amount;
  final DateTime on;

  const StoppedAccountHistoryRow({
    required this.id,
    required this.title,
    required this.amount,
    required this.on,
  });

  /// "₹85,000 · 2 Oct".
  String get value =>
      '₹${formatCoveAmount(amount)} · ${on.day} ${shortAccountMonthName(on.month)}';
}

/// What left a stopped account, till it stopped: each auto-debit that still
/// points at it, dated on its last due day on or before [stoppedOn], oldest
/// first.
List<StoppedAccountHistoryRow> buildStoppedAccountHistory({
  required Iterable<BankAutoDebitItem> autoDebits,
  required DateTime stoppedOn,
}) {
  final rows = [
    for (final i in autoDebits)
      StoppedAccountHistoryRow(
        id: i.subscription.id,
        title: i.title,
        amount: i.amount,
        on: lastDueOnOrBefore(i.dayOfMonth, stoppedOn),
      ),
  ]..sort((a, b) {
      final c = a.on.compareTo(b.on);
      return c != 0 ? c : a.title.compareTo(b.title);
    });
  return List.unmodifiable(rows);
}

/// "Stopped tracking on 5 Dec 2026".
String formatStoppedTrackingOn(DateTime stoppedOn) =>
    'Stopped tracking on ${stoppedOn.day} '
    '${shortAccountMonthName(stoppedOn.month)} ${stoppedOn.year}';

/// The Stopped row's line on Accounts and cards: "Stopped 5 Dec · read only".
String formatStoppedRowLine(DateTime stoppedOn) =>
    'Stopped ${stoppedOn.day} ${shortAccountMonthName(stoppedOn.month)} · '
    'read only';

/// [accountRef] when it names a tracked account, else `null`: a new item
/// copied from an old one (Add again) never lands on a stopped account.
String? trackedAccountRefOrNull(
  String? accountRef,
  Map<String, LocalAccount> accountsById,
) {
  if (accountRef == null || accountRef.isEmpty) return accountRef;
  final acc = accountsById[accountRef];
  if (acc != null && acc.closedAt != null) return null;
  return accountRef;
}
