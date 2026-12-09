import 'dart:convert';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/utils/uuid_generator.dart';
import '../../features/auth/auth_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/pending_delete_service.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../home/home_headline.dart';

/// Outbox / blind-relay event types for Cove v3 Income (`V3.3a`, schema v15).
abstract final class IncomeEventTypes {
  static const String created = 'income_created';
  static const String updated = 'income_updated';
  static const String deleted = 'income_deleted';
  static const String amountDeleted = 'income_amount_deleted';
  static const String receiptUpdated = 'income_receipt_updated';
  static const String receiptDeleted = 'income_receipt_deleted';

  static const List<String> all = <String>[
    created,
    updated,
    deleted,
    amountDeleted,
    receiptUpdated,
    receiptDeleted,
  ];
}

/// Canonical `dayOfMonth` value (`31`) representing "last day of every month"
/// (`28` or `29` in February, `30` in 30-day months, `31` in 31-day months).
const int kIncomeLastDayOfMonth = 31;

/// Income recurrence kind stored in `LocalIncomes.kind`.
enum IncomeKind {
  monthly('monthly'),
  oneTime('one_time');

  final String wireValue;
  const IncomeKind(this.wireValue);

  static IncomeKind? tryFromWire(String? raw) {
    for (final kind in IncomeKind.values) {
      if (kind.wireValue == raw) return kind;
    }
    return null;
  }
}

/// How a monthly income is marked landed (`LocalIncomes.markedHow`).
enum IncomeMarkedHow {
  auto('auto'),
  manual('manual');

  final String wireValue;
  const IncomeMarkedHow(this.wireValue);

  static IncomeMarkedHow fromWire(String? raw) {
    if (raw == IncomeMarkedHow.manual.wireValue) {
      return IncomeMarkedHow.manual;
    }
    return IncomeMarkedHow.auto;
  }
}

/// Display-only partner visibility flag (`LocalIncomes.visibility`).
///
/// **Privacy note (`V3.3a` item 6)**: Records sync in full to the partner's
/// phone so household totals, Money left, and Monthly reports work offline.
/// `IncomeVisibility.total` (`"Ancy sees: Only the total"`) is strictly a UI
/// display flag read by `V3.3b`–`V3.3d`, not a security boundary.
enum IncomeVisibility {
  amount('amount'),
  total('total');

  final String wireValue;
  const IncomeVisibility(this.wireValue);

  static IncomeVisibility fromWire(String? raw) {
    if (raw == IncomeVisibility.total.wireValue) {
      return IncomeVisibility.total;
    }
    return IncomeVisibility.amount;
  }
}

/// Explicit receipt state stored in `LocalIncomeReceipts.state`.
enum IncomeReceiptState {
  expected('expected'),
  landed('landed'),
  skipped('skipped');

  final String wireValue;
  const IncomeReceiptState(this.wireValue);

  static IncomeReceiptState? tryFromWire(String? raw) {
    for (final s in IncomeReceiptState.values) {
      if (s.wireValue == raw) return s;
    }
    return null;
  }
}

/// Which month's budget a monthly income counts for (`V3.10c`, schema v22).
///
/// The pay day stays the day the money arrives; this only decides the month
/// it belongs to. One-time incomes always count for the month they arrive in.
enum IncomePaidFor {
  /// Counts for the month it arrives in (the default, the pre-v22 behaviour).
  sameMonth('same_month'),

  /// The credit on the pay day of month M counts for month M+1.
  nextMonth('next_month');

  final String wireValue;
  const IncomePaidFor(this.wireValue);

  /// Unknown or missing values read as [sameMonth], so an older row or an
  /// older phone's event keeps today's behaviour.
  static IncomePaidFor fromWire(String? raw) =>
      raw == nextMonth.wireValue ? nextMonth : sameMonth;

  IncomePaidFor get other => this == sameMonth ? nextMonth : sameMonth;
}

/// Effective status of an income for a queried `'YYYY-MM'` month (`V3.3a`).
enum IncomeMonthState {
  /// Not active in the queried month (before `startsOn`, on/after `stoppedOn`,
  /// or a `one_time` income dated in another month).
  inactive,

  /// Scheduled in this month, not yet landed (future payday, unticked `manual`
  /// income, future `one_time` `receivedOn`, or explicitly marked `expected`).
  expected,

  /// Landed in this month (`auto` income on/after payday, `one_time` income
  /// on/before today, or explicitly ticked `landed` in `LocalIncomeReceipts`).
  landed,

  /// Explicitly marked `skipped` in `LocalIncomeReceipts` for this month.
  skipped,
}

/// The six canonical income categories in Figma frame order
/// (`486:12310`, `486:12412`, `486:12515`, `cove-v2.types.ts` line 54).
enum V3IncomeCategory {
  salary('Salary'),
  freelance('Freelance'),
  rentReceived('Rent received'),
  bonus('Bonus'),
  interest('Interest'),
  gift('Gift');

  final String label;
  const V3IncomeCategory(this.label);

  /// Canonical chip order from the Add / Edit income sheets.
  static const List<V3IncomeCategory> chipOrder = <V3IncomeCategory>[
    V3IncomeCategory.salary,
    V3IncomeCategory.freelance,
    V3IncomeCategory.rentReceived,
    V3IncomeCategory.bonus,
    V3IncomeCategory.interest,
    V3IncomeCategory.gift,
  ];
}

/// Canonical list of the six built-in income category labels.
final List<String> kCanonicalIncomeCategories = List<String>.unmodifiable(
  V3IncomeCategory.chipOrder.map((c) => c.label),
);

/// Single source of truth for the income category list (`V3.3a` item 1):
/// the six canonical categories in frame order first, followed by any custom
/// categories saved by the user or present on existing [incomes] (deduplicated
/// case-insensitively).
List<String> buildIncomeCategoryList({
  Iterable<String> customCategories = const <String>[],
  Iterable<LocalIncome> incomes = const <LocalIncome>[],
}) {
  final result = <String>[...kCanonicalIncomeCategories];
  final seenLower = <String>{
    for (final c in kCanonicalIncomeCategories) c.toLowerCase(),
  };

  void addIfNew(String raw) {
    final clean = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (clean.isEmpty) return;
    final lower = clean.toLowerCase();
    if (seenLower.add(lower)) {
      result.add(clean);
    }
  }

  for (final custom in customCategories) {
    addIfNew(custom);
  }
  for (final income in incomes) {
    addIfNew(income.category);
  }

  return List<String>.unmodifiable(result);
}

/// Normalizes [rawCategory] to its canonical casing if it matches one of the
/// six built-in categories, or trims whitespace for custom categories.
String normalizeIncomeCategory(String rawCategory, {IncomeKind? fallbackKind}) {
  final clean = rawCategory.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (clean.isEmpty) {
    return fallbackKind == IncomeKind.oneTime
        ? V3IncomeCategory.freelance.label
        : V3IncomeCategory.salary.label;
  }
  for (final canonical in V3IncomeCategory.chipOrder) {
    if (canonical.label.toLowerCase() == clean.toLowerCase()) {
      return canonical.label;
    }
  }
  return clean;
}

final RegExp _incomeMonthKeyPattern = RegExp(r'^\d{4}-(0[1-9]|1[0-2])$');
final RegExp _incomeDateKeyPattern =
    RegExp(r'^(\d{4})-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])$');

/// Returns the number of calendar days (`28`, `29`, `30`, or `31`) in
/// `(year, month)`.
int daysInIncomeCalendarMonth(int year, int month) =>
    DateTime.utc(year, month + 1, 0).day;

/// Returns `true` when [month] is a valid canonical `'YYYY-MM'` month key.
bool isValidIncomeMonthKey(String month) =>
    _incomeMonthKeyPattern.hasMatch(month);

/// Formats [date] as a canonical `'YYYY-MM'` month key.
String formatIncomeMonthKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}';

/// Parses a validated `'YYYY-MM'` [month] key into `(year, month)`.
({int year, int month}) parseIncomeMonthKey(String month) {
  if (!isValidIncomeMonthKey(month)) {
    throw ArgumentError.value(
      month,
      'month',
      'Expected canonical YYYY-MM month key.',
    );
  }
  final parts = month.split('-');
  return (year: int.parse(parts[0]), month: int.parse(parts[1]));
}

/// Returns `true` when [date] is a valid real calendar date in `'YYYY-MM-DD'`.
bool isValidIncomeDateKey(String date) {
  final match = _incomeDateKeyPattern.firstMatch(date);
  if (match == null) return false;
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  return day <= daysInIncomeCalendarMonth(year, month);
}

/// Formats [date] as a canonical `'YYYY-MM-DD'` calendar date key.
String formatIncomeDateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// Parses a validated `'YYYY-MM-DD'` [date] key into a UTC [DateTime] at midnight.
DateTime parseIncomeDateKey(String date) {
  if (!isValidIncomeDateKey(date)) {
    throw ArgumentError.value(
      date,
      'date',
      'Expected valid calendar date in YYYY-MM-DD format.',
    );
  }
  final parts = date.split('-');
  return DateTime.utc(
    int.parse(parts[0]),
    int.parse(parts[1]),
    int.parse(parts[2]),
  );
}

/// Returns `true` when [dayOfMonth] is within the valid `1..31` range.
bool isValidIncomeDayOfMonth(int dayOfMonth) =>
    dayOfMonth >= 1 && dayOfMonth <= 31;

/// Resolves the effective calendar payday (`1..31`) for [dayOfMonth] in
/// `(year, month)`.
///
/// Days `29`, `30`, and `31` clamp to the last day of shorter months (for
/// example, `dayOfMonth == 31` resolves to `28` in Feb 2026, `29` in leap-year
/// Feb 2028, `30` in April, and `31` in October).
int resolveMonthlyPaydayDay({
  required int year,
  required int month,
  required int dayOfMonth,
}) {
  if (!isValidIncomeDayOfMonth(dayOfMonth)) {
    throw ArgumentError.value(
      dayOfMonth,
      'dayOfMonth',
      'Monthly income dayOfMonth must be between 1 and 31.',
    );
  }
  final dim = daysInIncomeCalendarMonth(year, month);
  return math.min(dayOfMonth, dim);
}

/// Resolves the canonical `'YYYY-MM-DD'` payday date for [dayOfMonth] inside
/// `'YYYY-MM'` [month].
String resolveMonthlyPaydayDateKey({
  required String month,
  required int dayOfMonth,
}) {
  final parsed = parseIncomeMonthKey(month);
  final day = resolveMonthlyPaydayDay(
    year: parsed.year,
    month: parsed.month,
    dayOfMonth: dayOfMonth,
  );
  return '$month-${day.toString().padLeft(2, '0')}';
}

int _incomeAmountPaise(double amount) {
  if (!amount.isFinite || amount == 0.0) return 0;
  final mag = (amount.abs() * 100.0 + 0.5 + 1e-11).floor();
  return amount < 0 ? -mag : mag;
}

bool _sameIncomeAmount(double? a, double? b) {
  if (a == null && b == null) return true;
  if (a == null || b == null) return false;
  return _incomeAmountPaise(a) == _incomeAmountPaise(b);
}

/// Deterministic tombstone key in [LocalDeletedTombstones] for an income record.
String incomeTombstoneId(String incomeId) => 'income:$incomeId';

/// Deterministic tombstone key in [LocalDeletedTombstones] for a deleted
/// `(incomeId, effectiveFrom)` row (used when undoing a dated raise).
String incomeAmountTombstoneId(String incomeId, String effectiveFrom) =>
    'income_amount:$incomeId:$effectiveFrom';

/// Deterministic tombstone key in [LocalDeletedTombstones] for a cleared
/// `(incomeId, month)` receipt row.
String incomeReceiptTombstoneId(String incomeId, String month) =>
    'income_receipt:$incomeId:$month';

/// Last-write-wins comparator for income, amount, and receipt projections at
/// SQLite whole-second resolution (`V3.2a` / `V3.3a`):
/// - Newer second wins (`incomingSec > existingSec`).
/// - Same second + same author: sequential local edits / Undos apply (`true`).
/// - Same second + different authors: deterministic author tie-breaker so both
///   phones converge to the exact same state regardless of arrival order.
bool shouldIncomingIncomeWin({
  required DateTime? existingUpdatedAt,
  required String? existingUpdatedBy,
  required DateTime incomingUpdatedAt,
  required String incomingUpdatedBy,
}) {
  if (existingUpdatedAt == null) return true;
  final existingSec = existingUpdatedAt.toUtc().millisecondsSinceEpoch ~/ 1000;
  final incomingSec = incomingUpdatedAt.toUtc().millisecondsSinceEpoch ~/ 1000;
  if (incomingSec != existingSec) {
    return incomingSec > existingSec;
  }
  final cleanExistingBy = existingUpdatedBy ?? '';
  if (incomingUpdatedBy == cleanExistingBy) {
    return true;
  }
  return incomingUpdatedBy.compareTo(cleanExistingBy) >= 0;
}

/// Returns `true` when an existing tombstone at [tombstoneDeletedAt] is strictly
/// newer than [incomingUpdatedAt] and must block an out-of-order replay.
///
/// Writes at or after `tombstoneDeletedAt` (`incomingSec >= tombSec`) supersede
/// and clear the tombstone so `Undo` restores deleted records cleanly.
bool isIncomeBlockedByTombstone({
  required DateTime tombstoneDeletedAt,
  required DateTime incomingUpdatedAt,
}) {
  final tombSec = tombstoneDeletedAt.toUtc().millisecondsSinceEpoch ~/ 1000;
  final incomingSec = incomingUpdatedAt.toUtc().millisecondsSinceEpoch ~/ 1000;
  return tombSec > incomingSec;
}

/// Returns `true` when an incoming delete at [incomingDeletedAt] should apply
/// rather than losing to a newer write at [existingUpdatedAt].
bool shouldIncomeDeleteApply({
  required DateTime? existingUpdatedAt,
  required DateTime incomingDeletedAt,
}) {
  if (existingUpdatedAt == null) return true;
  final existingSec = existingUpdatedAt.toUtc().millisecondsSinceEpoch ~/ 1000;
  final deletedSec = incomingDeletedAt.toUtc().millisecondsSinceEpoch ~/ 1000;
  return deletedSec >= existingSec;
}

// =============================================================================
// WHICH MONTH AN INCOME COUNTS FOR (`V3.10c`)
// =============================================================================

/// Moves `'YYYY-MM'` [month] by [delta] months (`'2026-12'`, `+1` ->
/// `'2027-01'`).
String shiftIncomeMonthKey(String month, int delta) {
  final p = parseIncomeMonthKey(month);
  return formatIncomeMonthKey(DateTime.utc(p.year, p.month + delta, 1));
}

/// The `paidFor` rule in force for budget [month]. Months before
/// `paidForFrom` use the other value, so changing the option never changes a
/// past month. One-time incomes are always [IncomePaidFor.sameMonth].
IncomePaidFor incomePaidForInMonth({
  required LocalIncome income,
  required String month,
}) {
  if (income.kind != IncomeKind.monthly.wireValue) {
    return IncomePaidFor.sameMonth;
  }
  final rule = IncomePaidFor.fromWire(income.paidFor);
  final from = income.paidForFrom;
  if (from != null && isValidIncomeMonthKey(from) && month.compareTo(from) < 0) {
    return rule.other;
  }
  return rule;
}

/// THE rule (`V3.10c`): the calendar month whose credit counts for budget
/// [month]. `same_month` -> [month]; `next_month` -> the month before (the
/// 28 Nov salary is December's). Every reader of "income for a month" goes
/// through this, via [resolveIncomeStatusForMonth].
String incomeCreditMonthFor({
  required LocalIncome income,
  required String month,
}) {
  return incomePaidForInMonth(income: income, month: month) ==
          IncomePaidFor.nextMonth
      ? shiftIncomeMonthKey(month, -1)
      : month;
}

/// The inverse of [incomeCreditMonthFor]: the budget month the credit that
/// arrives in [creditMonth] counts for (the payday reminder's month and the
/// Give it a job month on the credit date).
String incomeCountsForMonth({
  required LocalIncome income,
  required String creditMonth,
}) {
  final next = shiftIncomeMonthKey(creditMonth, 1);
  return incomeCreditMonthFor(income: income, month: next) == creditMonth
      ? next
      : creditMonth;
}

/// The `paidForFrom` to store when [income] is set to [next] in budget month
/// [currentMonth] (`V3.10c` edge case "changing the option later"): past
/// months keep the rule they had, the current month and later use [next].
String? resolvePaidForFromOnChange({
  required LocalIncome income,
  required IncomePaidFor next,
  required String currentMonth,
}) {
  final current = IncomePaidFor.fromWire(income.paidFor);
  if (current == next) return income.paidForFrom;
  final before = incomePaidForInMonth(
    income: income,
    month: shiftIncomeMonthKey(currentMonth, -1),
  );
  // Switched back within the same month: every month is [next] again.
  return before == next ? null : currentMonth;
}

// =============================================================================
// PURE READING RULES (`V3.3a` item 2)
// =============================================================================

/// Pure reading rule (`V3.3a` item 2): returns `true` when a `'monthly'`
/// [income] is active in `'YYYY-MM'` [month] according to `startsOn` and
/// `stoppedOn`.
///
/// Evaluated against the month's effective payday (`1..31`, clamped to month
/// end for `29..31`) over the half-open interval `[startsOn, stoppedOn)`:
/// - Paydays strictly before `startsOn` are inactive (e.g. a 1st-of-month
///   salary starting `'2026-10-15'` first pays `'2026-11-01'`, whereas a
///   25th-of-month salary starting `'2026-10-15'` pays `'2026-10-25'`).
/// - Paydays on or after `stoppedOn` are inactive, while earlier months keep
///   their history untouched.
bool isMonthlyIncomeActiveInMonth({
  required LocalIncome income,
  required String month,
}) {
  final parsedMonth = parseIncomeMonthKey(month);
  if (income.kind != IncomeKind.monthly.wireValue) {
    return false;
  }
  final rawDay = (income.dayOfMonth ?? 1).clamp(1, 31);
  final effectiveDay = math.min(
    rawDay,
    daysInIncomeCalendarMonth(parsedMonth.year, parsedMonth.month),
  );
  final payday =
      '$month-${effectiveDay.toString().padLeft(2, '0')}';

  final startsOn = income.startsOn;
  if (startsOn != null &&
      isValidIncomeDateKey(startsOn) &&
      payday.compareTo(startsOn) < 0) {
    return false;
  }

  final stoppedOn = income.stoppedOn;
  if (stoppedOn != null &&
      isValidIncomeDateKey(stoppedOn) &&
      payday.compareTo(stoppedOn) >= 0) {
    return false;
  }

  return true;
}

/// `true` when the credit of a monthly [income] that arrives in calendar
/// [month] counts: the month is active and an amount row resolves for it.
bool _monthlyCreditCounts({
  required LocalIncome income,
  required String month,
  required Iterable<LocalIncomeAmount> amounts,
}) {
  return isMonthlyIncomeActiveInMonth(income: income, month: month) &&
      resolveIncomeAmountForMonth(
            income: income,
            month: month,
            amounts: amounts,
          ) !=
          null;
}

/// `V3.11b` (finding 19): the calendar months an edit of a monthly income
/// would hide, oldest first. A month is hidden when its credit counted
/// [before] the edit and does not [after] it, or when it is active [after]
/// the edit with no amount row on or before its payday.
///
/// Calendar (credit) months are compared, not budget months, so a "Paid for"
/// change, which moves a credit to another budget month by the `V3.10c` rule,
/// never reads as hidden. Months from the earlier `startsOn` through
/// [throughMonth] are checked.
List<String> monthsHiddenByMonthlyIncomeEdit({
  required LocalIncome before,
  required Iterable<LocalIncomeAmount> amountsBefore,
  required LocalIncome after,
  required Iterable<LocalIncomeAmount> amountsAfter,
  required String throughMonth,
}) {
  if (after.kind != IncomeKind.monthly.wireValue) return const <String>[];
  final starts = <String>[
    for (final s in <String?>[before.startsOn, after.startsOn])
      if (s != null && isValidIncomeDateKey(s)) s.substring(0, 7),
  ]..sort();
  if (starts.isEmpty) return const <String>[];
  final hidden = <String>[];
  var month = starts.first;
  var guard = 0;
  while (month.compareTo(throughMonth) <= 0 && guard < 600) {
    final wasCounted = _monthlyCreditCounts(
      income: before,
      month: month,
      amounts: amountsBefore,
    );
    final activeAfter = isMonthlyIncomeActiveInMonth(income: after, month: month);
    final countsAfter = _monthlyCreditCounts(
      income: after,
      month: month,
      amounts: amountsAfter,
    );
    if ((wasCounted && !countsAfter) || (activeAfter && !countsAfter)) {
      hidden.add(month);
    }
    month = shiftIncomeMonthKey(month, 1);
    guard += 1;
  }
  return hidden;
}

/// Thrown by [IncomeController.editMonthlyIncome] when the edit would hide
/// [months] (`V3.11b`). Nothing is written.
class IncomeEditHidesMonthsException implements Exception {
  final List<String> months;
  const IncomeEditHidesMonthsException(this.months);

  @override
  String toString() => 'IncomeEditHidesMonthsException(${months.length})';
}

// =============================================================================
// EDIT THE START DATE (`V3.11c`, finding 18)
// =============================================================================

/// The amount row a monthly income needs when its start moves to
/// [startsOn] (`V3.11c`), or `null` when a row on or before [startsOn]
/// already exists. The new row carries the amount that was in effect first
/// (the earliest row), so the new early months read that amount. Later rows
/// are never touched.
LocalIncomeAmount? monthlyIncomeStartRowFor({
  required String incomeId,
  required String startsOn,
  required Iterable<LocalIncomeAmount> amounts,
  DateTime? updatedAt,
  String? updatedBy,
}) {
  LocalIncomeAmount? earliest;
  for (final row in amounts) {
    if (row.incomeId != incomeId || !isValidIncomeDateKey(row.effectiveFrom)) {
      continue;
    }
    if (row.effectiveFrom.compareTo(startsOn) <= 0) return null;
    if (earliest == null ||
        row.effectiveFrom.compareTo(earliest.effectiveFrom) < 0) {
      earliest = row;
    }
  }
  if (earliest == null) return null;
  return LocalIncomeAmount(
    incomeId: incomeId,
    effectiveFrom: startsOn,
    amount: earliest.amount,
    updatedAt: updatedAt,
    updatedBy: updatedBy,
  );
}

/// What a start-date edit changes (`V3.11c`): the budget months that stop
/// counting, the budget months that start counting (with the amount the
/// first of them counts at), and the stored marks in the credit months that
/// stop counting (they are removed with the months).
class IncomeStartChange {
  final List<String> removedMonths;
  final List<String> addedMonths;
  final double? addedAmount;
  final List<LocalIncomeReceipt> receiptsToRemove;

  const IncomeStartChange({
    this.removedMonths = const <String>[],
    this.addedMonths = const <String>[],
    this.addedAmount,
    this.receiptsToRemove = const <LocalIncomeReceipt>[],
  });

  bool get isEmpty => removedMonths.isEmpty && addedMonths.isEmpty;
}

/// Compares [before] and [after] (a start-date edit of a monthly income)
/// month by month from the earlier start through the month after the later
/// start. Credit months are mapped to budget months with the "paid for" rule
/// of each version, so a `next_month` salary names the budget month it
/// counted for.
IncomeStartChange describeMonthlyIncomeStartChange({
  required LocalIncome before,
  required Iterable<LocalIncomeAmount> amountsBefore,
  required LocalIncome after,
  required Iterable<LocalIncomeAmount> amountsAfter,
  Iterable<LocalIncomeReceipt> receipts = const <LocalIncomeReceipt>[],
}) {
  if (after.kind != IncomeKind.monthly.wireValue) {
    return const IncomeStartChange();
  }
  final starts = <String>[
    for (final s in <String?>[before.startsOn, after.startsOn])
      if (s != null && isValidIncomeDateKey(s)) s.substring(0, 7),
  ]..sort();
  if (starts.length < 2 || before.startsOn == after.startsOn) {
    return const IncomeStartChange();
  }
  final removed = <String>{};
  final added = <String>{};
  final removedCredit = <String>{};
  double? addedAmount;
  final through = shiftIncomeMonthKey(starts.last, 1);
  for (var m = starts.first;
      m.compareTo(through) <= 0;
      m = shiftIncomeMonthKey(m, 1)) {
    final was = _monthlyCreditCounts(
      income: before,
      month: m,
      amounts: amountsBefore,
    );
    final now = _monthlyCreditCounts(
      income: after,
      month: m,
      amounts: amountsAfter,
    );
    if (was && !now) {
      removed.add(incomeCountsForMonth(income: before, creditMonth: m));
      removedCredit.add(m);
    } else if (!was && now) {
      added.add(incomeCountsForMonth(income: after, creditMonth: m));
      addedAmount ??= resolveIncomeAmountForMonth(
        income: after,
        month: m,
        amounts: amountsAfter,
      );
    }
  }
  return IncomeStartChange(
    removedMonths: removed.toList()..sort(),
    addedMonths: added.toList()..sort(),
    addedAmount: addedAmount,
    receiptsToRemove: <LocalIncomeReceipt>[
      for (final r in receipts)
        if (r.incomeId == after.id && removedCredit.contains(r.month)) r,
    ]..sort((a, b) => a.month.compareTo(b.month)),
  );
}

/// Thrown by [IncomeController.editMonthlyIncome] when a new start date is
/// on or after the day the income stopped (`V3.11c`). Nothing is written.
class IncomeStartAfterStopException implements Exception {
  const IncomeStartAfterStopException();
}

/// Returns `true` when [income] (`'monthly'` or `'one_time'`) belongs to / is
/// active in `'YYYY-MM'` [month].
///
/// An explicit `'landed'` [receipt] for `(income.id, month)` always preserves
/// historical visibility in [month].
bool isIncomeActiveInMonth({
  required LocalIncome income,
  required String month,
  LocalIncomeReceipt? receipt,
}) {
  if (!isValidIncomeMonthKey(month)) {
    throw ArgumentError.value(
      month,
      'month',
      'Expected canonical YYYY-MM month key.',
    );
  }
  if (receipt?.state == IncomeReceiptState.landed.wireValue) {
    return true;
  }
  if (income.kind == IncomeKind.monthly.wireValue) {
    return isMonthlyIncomeActiveInMonth(income: income, month: month);
  }
  if (income.kind == IncomeKind.oneTime.wireValue) {
    final receivedOn = income.receivedOn;
    if (receivedOn == null || !isValidIncomeDateKey(receivedOn)) {
      return false;
    }
    return receivedOn.startsWith('$month-');
  }
  return false;
}

/// Pure reading rule (`V3.3a` items 1 & 2): resolves the amount of [income]
/// for `'YYYY-MM'` [month], or `null` when [income] is not active in [month].
///
/// - **Monthly**: selects the row in [amounts] for `income.id` with the latest
///   `effectiveFrom` on or before that month's effective payday (`29..31`
///   clamped to the last day of shorter months). Rows dated after that month's
///   payday are ignored, so raises never alter past months.
/// - **One-time**: returns the single row in [amounts] when `receivedOn` falls
///   in [month] (or when an explicit `'landed'` [receipt] exists for [month]).
/// - When [preferLandedReceiptAmount] is `true` and [receipt] is `'landed'`
///   with a non-null `receipt.amount`, returns `receipt.amount`.
double? resolveIncomeAmountForMonth({
  required LocalIncome income,
  required String month,
  required Iterable<LocalIncomeAmount> amounts,
  LocalIncomeReceipt? receipt,
  bool preferLandedReceiptAmount = false,
}) {
  final parsedMonth = parseIncomeMonthKey(month);
  if (!isIncomeActiveInMonth(
    income: income,
    month: month,
    receipt: receipt,
  )) {
    return null;
  }

  if (preferLandedReceiptAmount &&
      receipt?.state == IncomeReceiptState.landed.wireValue &&
      receipt?.amount != null) {
    return receipt!.amount;
  }

  if (income.kind == IncomeKind.monthly.wireValue) {
    final rawDay = (income.dayOfMonth ?? 1).clamp(1, 31);
    final effectiveDay = math.min(
      rawDay,
      daysInIncomeCalendarMonth(parsedMonth.year, parsedMonth.month),
    );
    final payday = '$month-${effectiveDay.toString().padLeft(2, '0')}';

    LocalIncomeAmount? best;
    for (final row in amounts) {
      if (row.incomeId != income.id) continue;
      if (!isValidIncomeDateKey(row.effectiveFrom)) continue;
      if (row.effectiveFrom.compareTo(payday) > 0) continue;

      if (best == null) {
        best = row;
      } else {
        final cmp = row.effectiveFrom.compareTo(best.effectiveFrom);
        if (cmp > 0 ||
            (cmp == 0 &&
                row.updatedAt != null &&
                shouldIncomingIncomeWin(
                  existingUpdatedAt: best.updatedAt,
                  existingUpdatedBy: best.updatedBy,
                  incomingUpdatedAt: row.updatedAt!,
                  incomingUpdatedBy: row.updatedBy ?? '',
                ))) {
          best = row;
        }
      }
    }
    return best?.amount;
  }

  if (income.kind == IncomeKind.oneTime.wireValue) {
    LocalIncomeAmount? best;
    for (final row in amounts) {
      if (row.incomeId != income.id) continue;
      if (best == null) {
        best = row;
      } else {
        final cmp = row.effectiveFrom.compareTo(best.effectiveFrom);
        if (cmp > 0 ||
            (cmp == 0 &&
                row.updatedAt != null &&
                shouldIncomingIncomeWin(
                  existingUpdatedAt: best.updatedAt,
                  existingUpdatedBy: best.updatedBy,
                  incomingUpdatedAt: row.updatedAt!,
                  incomingUpdatedBy: row.updatedBy ?? '',
                ))) {
          best = row;
        }
      }
    }
    return best?.amount;
  }

  return null;
}

/// Resolved monthly view of a single [LocalIncome] (`V3.3a` item 2).
@immutable
class IncomeMonthResolution {
  final String incomeId;

  /// The budget month this resolution is for.
  final String month;

  /// The calendar month the credit arrives in (`V3.10c`): [month] for
  /// `same_month` and one-time incomes, the month before for `next_month`.
  /// Receipts, [scheduledDate] and [landedOn] belong to this month.
  final String creditMonth;
  final IncomeMonthState state;

  /// Scheduled contractual amount from [LocalIncomeAmounts] for [month].
  final double? scheduledAmount;

  /// Effective amount for [month]: `receipt.amount ?? scheduledAmount` when
  /// [state] is [IncomeMonthState.landed] or [IncomeMonthState.expected], or
  /// `null` when [IncomeMonthState.inactive] or [IncomeMonthState.skipped].
  final double? effectiveAmount;

  /// Effective payday (`'YYYY-MM-DD'`) for a monthly income in [month], or
  /// `receivedOn` for a one-time income.
  final String? scheduledDate;

  /// Date (`'YYYY-MM-DD'`) the income landed when [isLanded] is `true`.
  final String? landedOn;

  /// `true` when [isLanded] was derived automatically from `markedHow == 'auto'`
  /// (or a non-future `one_time` date) rather than an explicit receipt row.
  final bool isAutoLanded;

  /// Explicit receipt row from [LocalIncomeReceipts] for `(incomeId, month)`,
  /// if one exists.
  final LocalIncomeReceipt? receipt;

  const IncomeMonthResolution({
    required this.incomeId,
    required this.month,
    String? creditMonth,
    required this.state,
    this.scheduledAmount,
    this.effectiveAmount,
    this.scheduledDate,
    this.landedOn,
    this.isAutoLanded = false,
    this.receipt,
  }) : creditMonth = creditMonth ?? month;

  const IncomeMonthResolution.inactive({
    required String incomeId,
    required String month,
  }) : this(
          incomeId: incomeId,
          month: month,
          state: IncomeMonthState.inactive,
        );

  bool get isActive => state != IncomeMonthState.inactive;
  bool get isLanded => state == IncomeMonthState.landed;
  bool get isExpected => state == IncomeMonthState.expected;
  bool get isSkipped => state == IncomeMonthState.skipped;

  /// This resolution re-labelled for budget [budgetMonth] (`V3.10c`).
  IncomeMonthResolution forBudgetMonth(String budgetMonth) =>
      IncomeMonthResolution(
        incomeId: incomeId,
        month: budgetMonth,
        creditMonth: creditMonth,
        state: state,
        scheduledAmount: scheduledAmount,
        effectiveAmount: effectiveAmount,
        scheduledDate: scheduledDate,
        landedOn: landedOn,
        isAutoLanded: isAutoLanded,
        receipt: receipt,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is IncomeMonthResolution &&
          incomeId == other.incomeId &&
          month == other.month &&
          creditMonth == other.creditMonth &&
          state == other.state &&
          _sameIncomeAmount(scheduledAmount, other.scheduledAmount) &&
          _sameIncomeAmount(effectiveAmount, other.effectiveAmount) &&
          scheduledDate == other.scheduledDate &&
          landedOn == other.landedOn &&
          isAutoLanded == other.isAutoLanded &&
          receipt == other.receipt;

  @override
  int get hashCode => Object.hash(
        incomeId,
        month,
        creditMonth,
        state,
        scheduledAmount == null ? null : _incomeAmountPaise(scheduledAmount!),
        effectiveAmount == null ? null : _incomeAmountPaise(effectiveAmount!),
        scheduledDate,
        landedOn,
        isAutoLanded,
        receipt,
      );

  @override
  String toString() =>
      'IncomeMonthResolution(incomeId: $incomeId, month: $month, '
      'state: ${state.name}, scheduledAmount: $scheduledAmount, '
      'effectiveAmount: $effectiveAmount, scheduledDate: $scheduledDate, '
      'landedOn: $landedOn, isAutoLanded: $isAutoLanded)';
}

/// Pure reading rule (`V3.3a` item 2): resolves landed vs expected (or skipped
/// / inactive) and effective amount for [income] in `'YYYY-MM'` [month] as of
/// calendar date [today]:
///
/// - **Explicit receipt override**: if [receipts] contains a row for
///   `(income.id, month)`, its `'landed' | 'expected' | 'skipped'` state wins
///   (supporting custom landed amounts, late payday overrides, and Undo of an
///   auto-mark).
/// - **Monthly + `auto`**: lands on its effective payday (`1..31`, clamped to
///   month end for `29..31`), so it is `landed` when `today >= payday` and
///   `expected` before `payday`.
/// - **Monthly + `manual`**: `expected` until explicitly ticked (`landed` in
///   [receipts]), even after payday has passed.
/// - **One-time**: `expected` when `receivedOn > today` (in the future);
///   `landed` when `receivedOn <= today` (unless `markedHow == 'manual'`, in
///   which case it waits for a tick).
///
/// [month] is a **budget** month (`V3.10c`): the credit that counts for it is
/// found with [incomeCreditMonthFor] and resolved by
/// [resolveIncomeStatusForCreditMonth]. For `same_month` incomes (every
/// income before v22) the two months are the same and nothing changes.
IncomeMonthResolution resolveIncomeStatusForMonth({
  required LocalIncome income,
  required String month,
  required DateTime today,
  required Iterable<LocalIncomeAmount> amounts,
  Iterable<LocalIncomeReceipt> receipts = const <LocalIncomeReceipt>[],
}) {
  final creditMonth = incomeCreditMonthFor(income: income, month: month);
  final res = resolveIncomeStatusForCreditMonth(
    income: income,
    month: creditMonth,
    today: today,
    amounts: amounts,
    receipts: receipts,
  );
  return creditMonth == month ? res : res.forBudgetMonth(month);
}

/// Resolves the credit of [income] that arrives in calendar [month] (the
/// pre-v22 rule, unchanged): payday, `startsOn` / `stoppedOn`, the amount row
/// and the receipt all read this calendar month. Bank pages, the payday
/// countdown and Export use it, since they show money on the day it arrived.
IncomeMonthResolution resolveIncomeStatusForCreditMonth({
  required LocalIncome income,
  required String month,
  required DateTime today,
  required Iterable<LocalIncomeAmount> amounts,
  Iterable<LocalIncomeReceipt> receipts = const <LocalIncomeReceipt>[],
}) {
  final parsedMonth = parseIncomeMonthKey(month);
  final todayKey = formatIncomeDateKey(today);

  LocalIncomeReceipt? matchingReceipt;
  for (final r in receipts) {
    if (r.incomeId == income.id && r.month == month) {
      if (matchingReceipt == null ||
          (r.updatedAt != null &&
              shouldIncomingIncomeWin(
                existingUpdatedAt: matchingReceipt.updatedAt,
                existingUpdatedBy: matchingReceipt.markedBy,
                incomingUpdatedAt: r.updatedAt!,
                incomingUpdatedBy: r.markedBy,
              ))) {
        matchingReceipt = r;
      }
    }
  }

  if (!isIncomeActiveInMonth(
    income: income,
    month: month,
    receipt: matchingReceipt,
  )) {
    return IncomeMonthResolution.inactive(
      incomeId: income.id,
      month: month,
    );
  }

  final scheduled = resolveIncomeAmountForMonth(
    income: income,
    month: month,
    amounts: amounts,
    receipt: matchingReceipt,
    preferLandedReceiptAmount: false,
  );

  final String? scheduledDate;
  if (income.kind == IncomeKind.monthly.wireValue) {
    final rawDay = (income.dayOfMonth ?? 1).clamp(1, 31);
    final effectiveDay = math.min(
      rawDay,
      daysInIncomeCalendarMonth(parsedMonth.year, parsedMonth.month),
    );
    scheduledDate = '$month-${effectiveDay.toString().padLeft(2, '0')}';
  } else {
    scheduledDate = income.receivedOn;
  }

  if (matchingReceipt != null) {
    final explicitState = IncomeReceiptState.tryFromWire(matchingReceipt.state);
    switch (explicitState) {
      case IncomeReceiptState.landed:
        final effectiveAmt = matchingReceipt.amount ?? scheduled;
        return IncomeMonthResolution(
          incomeId: income.id,
          month: month,
          state: IncomeMonthState.landed,
          scheduledAmount: scheduled,
          effectiveAmount: effectiveAmt,
          scheduledDate: scheduledDate,
          landedOn: matchingReceipt.landedOn ?? scheduledDate,
          isAutoLanded: false,
          receipt: matchingReceipt,
        );
      case IncomeReceiptState.skipped:
        return IncomeMonthResolution(
          incomeId: income.id,
          month: month,
          state: IncomeMonthState.skipped,
          scheduledAmount: scheduled,
          effectiveAmount: null,
          scheduledDate: scheduledDate,
          landedOn: null,
          isAutoLanded: false,
          receipt: matchingReceipt,
        );
      case IncomeReceiptState.expected:
        return IncomeMonthResolution(
          incomeId: income.id,
          month: month,
          state: IncomeMonthState.expected,
          scheduledAmount: scheduled,
          effectiveAmount: matchingReceipt.amount ?? scheduled,
          scheduledDate: scheduledDate,
          landedOn: null,
          isAutoLanded: false,
          receipt: matchingReceipt,
        );
      case null:
        break;
    }
  }

  if (scheduled == null) {
    return IncomeMonthResolution.inactive(
      incomeId: income.id,
      month: month,
    );
  }

  final markedHow = IncomeMarkedHow.fromWire(income.markedHow);
  if (income.kind == IncomeKind.monthly.wireValue) {
    if (markedHow == IncomeMarkedHow.manual) {
      return IncomeMonthResolution(
        incomeId: income.id,
        month: month,
        state: IncomeMonthState.expected,
        scheduledAmount: scheduled,
        effectiveAmount: scheduled,
        scheduledDate: scheduledDate,
        landedOn: null,
        isAutoLanded: false,
      );
    }
    final isOnOrAfterPayday =
        scheduledDate != null && todayKey.compareTo(scheduledDate) >= 0;
    return IncomeMonthResolution(
      incomeId: income.id,
      month: month,
      state: isOnOrAfterPayday
          ? IncomeMonthState.landed
          : IncomeMonthState.expected,
      scheduledAmount: scheduled,
      effectiveAmount: scheduled,
      scheduledDate: scheduledDate,
      landedOn: isOnOrAfterPayday ? scheduledDate : null,
      isAutoLanded: isOnOrAfterPayday,
    );
  }

  // One-time income with no explicit receipt row:
  // future `receivedOn` (> today) is expected; on/before today is landed
  // (unless markedHow == 'manual').
  final isFutureOneTime =
      scheduledDate == null || scheduledDate.compareTo(todayKey) > 0;
  if (isFutureOneTime || markedHow == IncomeMarkedHow.manual) {
    return IncomeMonthResolution(
      incomeId: income.id,
      month: month,
      state: IncomeMonthState.expected,
      scheduledAmount: scheduled,
      effectiveAmount: scheduled,
      scheduledDate: scheduledDate,
      landedOn: null,
      isAutoLanded: false,
    );
  }

  return IncomeMonthResolution(
    incomeId: income.id,
    month: month,
    state: IncomeMonthState.landed,
    scheduledAmount: scheduled,
    effectiveAmount: scheduled,
    scheduledDate: scheduledDate,
    landedOn: scheduledDate,
    isAutoLanded: true,
  );
}

// =============================================================================
// CUSTOM CATEGORIES, PROVIDERS & CONTROLLER (`V3.3a` items 1 & 3)
// =============================================================================

class CustomIncomeCategoriesNotifier extends Notifier<List<String>> {
  static FlutterSecureStorage storage = const FlutterSecureStorage();
  static const String storageKey = 'cove_custom_income_categories_v1';

  @override
  List<String> build() {
    _load();
    return const <String>[];
  }

  Future<void> _load() async {
    try {
      final raw = await storage.read(key: storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final cleaned = <String>[];
          for (final entry in decoded) {
            final s = entry.toString().trim();
            if (s.isNotEmpty) cleaned.add(s);
          }
          state = List<String>.unmodifiable(cleaned);
        }
      }
    } catch (_) {}
  }

  Future<void> _save(List<String> categories) async {
    try {
      await storage.write(key: storageKey, value: jsonEncode(categories));
    } catch (_) {}
  }

  /// Adds a custom income category if not already present (case-insensitive).
  Future<String> addCategory(String rawCategory) async {
    final normalized = normalizeIncomeCategory(rawCategory);
    final existsInCanonical = kCanonicalIncomeCategories.any(
      (c) => c.toLowerCase() == normalized.toLowerCase(),
    );
    if (existsInCanonical) return normalized;
    final existsInState = state.any(
      (c) => c.toLowerCase() == normalized.toLowerCase(),
    );
    if (existsInState) {
      return state.firstWhere(
        (c) => c.toLowerCase() == normalized.toLowerCase(),
      );
    }
    final next = List<String>.unmodifiable(<String>[...state, normalized]);
    state = next;
    await _save(next);
    return normalized;
  }
}

final customIncomeCategoriesProvider =
    NotifierProvider<CustomIncomeCategoriesNotifier, List<String>>(
  CustomIncomeCategoriesNotifier.new,
);

/// Streams all [LocalIncome] rows for the active home (excluding in-flight
/// pending deletes).
final activeHomeIncomesProvider = StreamProvider<List<LocalIncome>>((ref) {
  final activeId = ref.watch(activeHomeIdProvider);
  if (activeId == null || activeId.isEmpty) {
    return Stream<List<LocalIncome>>.value(const <LocalIncome>[]);
  }
  final db = ref.watch(appDatabaseProvider);
  try {
    return watchWithoutPendingDeletes<LocalIncome>(
      ref: ref,
      kind: PendingDeleteKind.income,
      source: db.watchIncomes(activeId),
      idOf: (item) => item.id,
    );
  } on UnimplementedError {
    return Stream<List<LocalIncome>>.value(const <LocalIncome>[]);
  }
});

/// Streams all [LocalIncomeAmount] rows belonging to incomes in the active home.
final activeHomeIncomeAmountsProvider =
    StreamProvider<List<LocalIncomeAmount>>((ref) {
  final activeId = ref.watch(activeHomeIdProvider);
  if (activeId == null || activeId.isEmpty) {
    return Stream<List<LocalIncomeAmount>>.value(const <LocalIncomeAmount>[]);
  }
  final db = ref.watch(appDatabaseProvider);
  try {
    return db.watchIncomeAmountsForHome(activeId);
  } on UnimplementedError {
    return Stream<List<LocalIncomeAmount>>.value(const <LocalIncomeAmount>[]);
  }
});

/// Streams all [LocalIncomeReceipt] rows belonging to incomes in the active home.
final activeHomeIncomeReceiptsProvider =
    StreamProvider<List<LocalIncomeReceipt>>((ref) {
  final activeId = ref.watch(activeHomeIdProvider);
  if (activeId == null || activeId.isEmpty) {
    return Stream<List<LocalIncomeReceipt>>.value(const <LocalIncomeReceipt>[]);
  }
  final db = ref.watch(appDatabaseProvider);
  try {
    return db.watchIncomeReceiptsForHome(activeId);
  } on UnimplementedError {
    return Stream<List<LocalIncomeReceipt>>.value(const <LocalIncomeReceipt>[]);
  }
});

/// Single source of truth for Cove v3 income categories in the active home:
/// the six canonical categories in frame order plus custom ones.
final v3IncomeCategoriesProvider = Provider<List<String>>((ref) {
  final custom = ref.watch(customIncomeCategoriesProvider);
  final incomes =
      ref.watch(activeHomeIncomesProvider).value ?? const <LocalIncome>[];
  return buildIncomeCategoryList(
    customCategories: custom,
    incomes: incomes,
  );
});

/// Resolves every active income's [IncomeMonthResolution] for a given `'YYYY-MM'`
/// month in the active home.
final v3IncomeResolutionsForMonthProvider =
    Provider.family<List<IncomeMonthResolution>, String>((ref, month) {
  final incomes =
      ref.watch(activeHomeIncomesProvider).value ?? const <LocalIncome>[];
  final amounts = ref.watch(activeHomeIncomeAmountsProvider).value ??
      const <LocalIncomeAmount>[];
  final receipts = ref.watch(activeHomeIncomeReceiptsProvider).value ??
      const <LocalIncomeReceipt>[];
  final today = ref.watch(homeClockNowProvider);

  final resolved = <IncomeMonthResolution>[];
  for (final income in incomes) {
    final res = resolveIncomeStatusForMonth(
      income: income,
      month: month,
      today: today,
      amounts: amounts,
      receipts: receipts,
    );
    if (res.isActive) {
      resolved.add(res);
    }
  }
  return List<IncomeMonthResolution>.unmodifiable(resolved);
});

/// Result returned by every [IncomeController] write operation, carrying the
/// affected [incomeId] and a one-call [undo] action (`3.2s` toast Undo).
@immutable
class IncomeMutationResult {
  final String incomeId;
  final Future<void> Function() onUndo;

  const IncomeMutationResult({
    required this.incomeId,
    required this.onUndo,
  });

  /// Reverts this mutation and syncs the reversal through the outbox.
  Future<void> undo() => onUndo();
}

final incomeControllerProvider = Provider<IncomeController>((ref) {
  return IncomeController(ref);
});

/// Controller for writing household incomes, dated raises, stops, one-time
/// deletes, receipt ticks, and Undos (`V3.3a` item 3).
class IncomeController {
  final Ref ref;

  IncomeController(this.ref);

  AppDatabase get _db => ref.read(appDatabaseProvider);
  String? get _activeHomeId => ref.read(activeHomeIdProvider);
  CoveUser? get _currentUser => ref.read(authProvider).value;

  String _requireHomeId() {
    final homeId = _activeHomeId;
    if (homeId == null || homeId.isEmpty) {
      throw StateError('No active home selected.');
    }
    return homeId;
  }

  String _resolveActorId() => _currentUser?.id ?? 'local_user';

  DateTime _monotonicTimestampAfter(DateTime floorUtc, {DateTime? nowOverride}) {
    final candidate = (nowOverride ?? clock.now()).toUtc();
    final floorSec = floorUtc.toUtc().millisecondsSinceEpoch ~/ 1000;
    final candSec = candidate.millisecondsSinceEpoch ~/ 1000;
    if (candSec < floorSec) {
      return DateTime.fromMillisecondsSinceEpoch(floorSec * 1000, isUtc: true);
    }
    return candidate;
  }

  Future<void> _emitAndEnsureApplied({
    required String homeId,
    required String eventType,
    required Map<String, dynamic> payload,
    required DateTime timestampUtc,
    required String actorId,
    required Future<bool> Function() verifyApplied,
  }) async {
    final emit = ref.read(coveEmitActionProvider);
    await emit(
      eventType: eventType,
      payload: payload,
      targetHomeId: homeId,
    );

    // Fallback for isolated unit tests that stub `coveEmitActionProvider`
    // without forwarding to `LocalStateStoreImpl`. In production,
    // `SyncEngineImpl.dispatchLocalEvent` has already committed both the SQLite
    // projection and `LocalOutboxEvents` row inside one transaction.
    if (!await verifyApplied()) {
      await ref.read(localStateStoreProvider).applyEvent(
            homeId: homeId,
            eventType: eventType,
            payload: payload,
            timestamp: timestampUtc,
            authorId: actorId,
          );
    }
  }

  static Map<String, dynamic> _encodeIncomePayload({
    required String id,
    required String homeId,
    required String name,
    required IncomeKind kind,
    required String category,
    required String source,
    required String whoUserId,
    required int? dayOfMonth,
    required IncomeMarkedHow markedHow,
    required String? startsOn,
    required String? stoppedOn,
    required String? receivedOn,
    required IncomeVisibility visibility,
    required String? note,
    String? accountRef,
    bool accountRefCleared = false,
    String? goalRef,
    IncomePaidFor? paidFor,
    String? paidForFrom,
    required DateTime createdAtUtc,
    required String createdBy,
    required DateTime updatedAtUtc,
    required String updatedBy,
    List<Map<String, dynamic>> upsertedAmounts = const <Map<String, dynamic>>[],
    bool replaceAmounts = false,
    List<Map<String, dynamic>> restoredReceipts = const <Map<String, dynamic>>[],
  }) {
    return <String, dynamic>{
      'id': id,
      'home_id': homeId,
      'name': name,
      'kind': kind.wireValue,
      'category': category,
      'source': source,
      'who_user_id': whoUserId,
      'day_of_month': dayOfMonth,
      'marked_how': markedHow.wireValue,
      'starts_on': startsOn,
      'stopped_on': stoppedOn,
      'received_on': receivedOn,
      'visibility': visibility.wireValue,
      'note': note,
      // Phase 5 (`V3.5a`) `account_ref` + Phase 6 (`V3.6i`) `goal_ref` (the
      // goal a one-time income put some aside for):
      'account_ref': accountRef,
      if (accountRef == null && accountRefCleared) 'account_ref_cleared': true,
      'goal_ref': goalRef,
      // V3.10c (schema v22): which month a monthly credit counts for. Older
      // phones ignore both keys; a payload without them keeps the stored
      // value on the receiving phone.
      if (paidFor != null) 'paid_for': paidFor.wireValue,
      if (paidFor != null) 'paid_for_from': paidForFrom,
      'created_at': createdAtUtc.toIso8601String(),
      'created_by': createdBy,
      'updated_at': updatedAtUtc.toIso8601String(),
      'updated_by': updatedBy,
      if (upsertedAmounts.isNotEmpty) 'upserted_amounts': upsertedAmounts,
      if (replaceAmounts) 'replace_amounts': true,
      if (restoredReceipts.isNotEmpty) 'restored_receipts': restoredReceipts,
    };
  }

  /// Adds a new monthly income (`kind == 'monthly'`) and its initial
  /// [LocalIncomeAmounts] row dated at [startsOn].
  Future<IncomeMutationResult> addMonthlyIncome({
    String? id,
    String? name,
    String category = 'Salary',
    String source = '',
    String? whoUserId,
    required double amount,
    required int dayOfMonth,
    IncomeMarkedHow markedHow = IncomeMarkedHow.auto,
    required String startsOn,
    IncomeVisibility visibility = IncomeVisibility.amount,
    String? note,
    String? accountRef,
    IncomePaidFor paidFor = IncomePaidFor.sameMonth,
    DateTime? nowOverride,
  }) async {
    if (!amount.isFinite || amount <= 0) {
      throw ArgumentError.value(
        amount,
        'amount',
        'Income amount must be greater than zero.',
      );
    }
    if (!isValidIncomeDayOfMonth(dayOfMonth)) {
      throw ArgumentError.value(
        dayOfMonth,
        'dayOfMonth',
        'Monthly income dayOfMonth must be between 1 and 31.',
      );
    }
    if (!isValidIncomeDateKey(startsOn)) {
      throw ArgumentError.value(
        startsOn,
        'startsOn',
        'Expected valid startsOn date in YYYY-MM-DD format.',
      );
    }

    final homeId = _requireHomeId();
    final actorId = _resolveActorId();
    final nowUtc = (nowOverride ?? clock.now()).toUtc();
    final incomeId = (id != null && id.trim().isNotEmpty)
        ? id.trim()
        : generateCoveUuid();
    final cleanCategory = normalizeIncomeCategory(
      category,
      fallbackKind: IncomeKind.monthly,
    );
    if (!kCanonicalIncomeCategories.any(
      (c) => c.toLowerCase() == cleanCategory.toLowerCase(),
    )) {
      await ref
          .read(customIncomeCategoriesProvider.notifier)
          .addCategory(cleanCategory);
    }
    final cleanName = (name != null && name.trim().isNotEmpty)
        ? name.trim()
        : cleanCategory;
    final cleanSource = source.trim();
    final cleanWho = (whoUserId != null && whoUserId.trim().isNotEmpty)
        ? whoUserId.trim()
        : actorId;
    final cleanNote =
        (note != null && note.trim().isNotEmpty) ? note.trim() : null;
    final cleanAccountRef =
        (accountRef != null && accountRef.trim().isNotEmpty)
            ? accountRef.trim()
            : null;

    final payload = _encodeIncomePayload(
      id: incomeId,
      homeId: homeId,
      name: cleanName,
      kind: IncomeKind.monthly,
      paidFor: paidFor,
      category: cleanCategory,
      source: cleanSource,
      whoUserId: cleanWho,
      dayOfMonth: dayOfMonth,
      markedHow: markedHow,
      startsOn: startsOn,
      stoppedOn: null,
      receivedOn: null,
      visibility: visibility,
      note: cleanNote,
      accountRef: cleanAccountRef,
      createdAtUtc: nowUtc,
      createdBy: actorId,
      updatedAtUtc: nowUtc,
      updatedBy: actorId,
      upsertedAmounts: <Map<String, dynamic>>[
        <String, dynamic>{
          'effective_from': startsOn,
          'amount': amount,
          'updated_at': nowUtc.toIso8601String(),
          'updated_by': actorId,
        },
      ],
    );

    await _emitAndEnsureApplied(
      homeId: homeId,
      eventType: IncomeEventTypes.created,
      payload: payload,
      timestampUtc: nowUtc,
      actorId: actorId,
      verifyApplied: () async {
        final row = await _db.getIncome(incomeId);
        return row != null && row.accountRef == cleanAccountRef;
      },
    );

    return IncomeMutationResult(
      incomeId: incomeId,
      onUndo: () => _deleteIncomeInternal(
        id: incomeId,
        requireOneTime: false,
        floorUtc: nowUtc,
      ),
    );
  }

  /// Adds a new one-time income (`kind == 'one_time'`) and its single
  /// [LocalIncomeAmounts] row dated at [receivedOn].
  Future<IncomeMutationResult> addOneTimeIncome({
    String? id,
    String? name,
    String category = 'Freelance',
    String source = '',
    String? whoUserId,
    required double amount,
    required String receivedOn,
    IncomeMarkedHow markedHow = IncomeMarkedHow.auto,
    IncomeVisibility visibility = IncomeVisibility.amount,
    String? note,
    String? accountRef,
    String? goalRef,
    DateTime? nowOverride,
  }) async {
    if (!amount.isFinite || amount <= 0) {
      throw ArgumentError.value(
        amount,
        'amount',
        'Income amount must be greater than zero.',
      );
    }
    if (!isValidIncomeDateKey(receivedOn)) {
      throw ArgumentError.value(
        receivedOn,
        'receivedOn',
        'Expected valid receivedOn date in YYYY-MM-DD format.',
      );
    }

    final homeId = _requireHomeId();
    final actorId = _resolveActorId();
    final nowUtc = (nowOverride ?? clock.now()).toUtc();
    final incomeId = (id != null && id.trim().isNotEmpty)
        ? id.trim()
        : generateCoveUuid();
    final cleanCategory = normalizeIncomeCategory(
      category,
      fallbackKind: IncomeKind.oneTime,
    );
    if (!kCanonicalIncomeCategories.any(
      (c) => c.toLowerCase() == cleanCategory.toLowerCase(),
    )) {
      await ref
          .read(customIncomeCategoriesProvider.notifier)
          .addCategory(cleanCategory);
    }
    final cleanName = (name != null && name.trim().isNotEmpty)
        ? name.trim()
        : cleanCategory;
    final cleanSource = source.trim();
    final cleanWho = (whoUserId != null && whoUserId.trim().isNotEmpty)
        ? whoUserId.trim()
        : actorId;
    final cleanNote =
        (note != null && note.trim().isNotEmpty) ? note.trim() : null;
    final cleanAccountRef =
        (accountRef != null && accountRef.trim().isNotEmpty)
            ? accountRef.trim()
            : null;
    final cleanGoalRef = (goalRef != null && goalRef.trim().isNotEmpty)
        ? goalRef.trim()
        : null;

    final payload = _encodeIncomePayload(
      id: incomeId,
      homeId: homeId,
      name: cleanName,
      kind: IncomeKind.oneTime,
      category: cleanCategory,
      source: cleanSource,
      whoUserId: cleanWho,
      dayOfMonth: null,
      markedHow: markedHow,
      startsOn: null,
      stoppedOn: null,
      receivedOn: receivedOn,
      visibility: visibility,
      note: cleanNote,
      accountRef: cleanAccountRef,
      goalRef: cleanGoalRef,
      createdAtUtc: nowUtc,
      createdBy: actorId,
      updatedAtUtc: nowUtc,
      updatedBy: actorId,
      replaceAmounts: true,
      upsertedAmounts: <Map<String, dynamic>>[
        <String, dynamic>{
          'effective_from': receivedOn,
          'amount': amount,
          'updated_at': nowUtc.toIso8601String(),
          'updated_by': actorId,
        },
      ],
    );

    await _emitAndEnsureApplied(
      homeId: homeId,
      eventType: IncomeEventTypes.created,
      payload: payload,
      timestampUtc: nowUtc,
      actorId: actorId,
      verifyApplied: () async {
        final row = await _db.getIncome(incomeId);
        return row != null && row.accountRef == cleanAccountRef;
      },
    );

    return IncomeMutationResult(
      incomeId: incomeId,
      onUndo: () => _deleteIncomeInternal(
        id: incomeId,
        requireOneTime: false,
        floorUtc: nowUtc,
      ),
    );
  }

  /// Edits a `'monthly'` income (`V3.3a` item 3).
  ///
  /// When [amount] differs from the scheduled amount in effect on
  /// [newAmountFrom], writes a **new** [LocalIncomeAmounts] row dated at
  /// [newAmountFrom] and **never edits or removes any older row**.
  Future<IncomeMutationResult> editMonthlyIncome({
    required String id,
    String? name,
    String? category,
    String? source,
    String? whoUserId,
    int? dayOfMonth,
    IncomeMarkedHow? markedHow,
    String? startsOn,
    IncomeVisibility? visibility,
    String? note,
    bool clearNote = false,
    String? accountRef,
    bool clearAccountRef = false,
    double? amount,
    String? newAmountFrom,
    IncomePaidFor? paidFor,
    DateTime? nowOverride,
  }) async {
    final homeId = _requireHomeId();
    final existing = await _db.getIncome(id);
    if (existing == null || existing.homeId != homeId) {
      throw StateError('Monthly income $id not found in active home.');
    }
    if (existing.kind != IncomeKind.monthly.wireValue) {
      throw StateError('Income $id is not a monthly income.');
    }

    final nextDayOfMonth = dayOfMonth ?? existing.dayOfMonth ?? 1;
    if (!isValidIncomeDayOfMonth(nextDayOfMonth)) {
      throw ArgumentError.value(
        nextDayOfMonth,
        'dayOfMonth',
        'Monthly income dayOfMonth must be between 1 and 31.',
      );
    }

    final nextStartsOn = startsOn ?? existing.startsOn;
    if (nextStartsOn != null && !isValidIncomeDateKey(nextStartsOn)) {
      throw ArgumentError.value(
        nextStartsOn,
        'startsOn',
        'Expected valid startsOn date in YYYY-MM-DD format.',
      );
    }
    // V3.11c: a changed start date. It must stay before the day it stopped.
    final startChanged = startsOn != null && startsOn != existing.startsOn;
    final stoppedOn = existing.stoppedOn;
    if (startChanged &&
        stoppedOn != null &&
        isValidIncomeDateKey(stoppedOn) &&
        startsOn.compareTo(stoppedOn) >= 0) {
      throw const IncomeStartAfterStopException();
    }

    final existingAmounts = await _db.getIncomeAmounts(id);
    String? targetEffectiveFrom;
    LocalIncomeAmount? previousRowAtTargetDate;
    final upsertedAmounts = <Map<String, dynamic>>[];

    final actorId = _resolveActorId();
    final nowUtc = _monotonicTimestampAfter(
      existing.updatedAt,
      nowOverride: nowOverride,
    );

    if (amount != null) {
      if (!amount.isFinite || amount <= 0) {
        throw ArgumentError.value(
          amount,
          'amount',
          'Income amount must be greater than zero.',
        );
      }

      // Determine the current amount on or before `newAmountFrom` (or latest).
      final probeDate = newAmountFrom ??
          existingAmounts.lastOrNull?.effectiveFrom ??
          nextStartsOn;
      LocalIncomeAmount? currentInEffect;
      if (probeDate != null) {
        for (final row in existingAmounts) {
          if (row.effectiveFrom.compareTo(probeDate) <= 0) {
            if (currentInEffect == null ||
                row.effectiveFrom.compareTo(currentInEffect.effectiveFrom) >=
                    0) {
              currentInEffect = row;
            }
          }
        }
      }
      currentInEffect ??= existingAmounts.lastOrNull;

      final amountChanged = currentInEffect == null ||
          !_sameIncomeAmount(currentInEffect.amount, amount);
      if (amountChanged) {
        final effectiveDate = newAmountFrom;
        if (effectiveDate == null || !isValidIncomeDateKey(effectiveDate)) {
          throw ArgumentError.value(
            newAmountFrom,
            'newAmountFrom',
            'Changing a monthly income amount requires a valid newAmountFrom date (YYYY-MM-DD).',
          );
        }
        // Guard against rewriting an older row when newer dated rows exist, or
        // rewriting a historical row strictly earlier than `newAmountFrom` (PK
        // guarantees older dates are untouched; also forbid choosing a date
        // that collides with an already-existing historical effectiveFrom unless
        // no earlier row exists).
        previousRowAtTargetDate = existingAmounts
            .where((r) => r.effectiveFrom == effectiveDate)
            .firstOrNull;
        final hasStrictlyEarlierRow = existingAmounts.any(
          (r) => r.effectiveFrom.compareTo(effectiveDate) < 0,
        );
        if (previousRowAtTargetDate != null && !hasStrictlyEarlierRow) {
          throw ArgumentError.value(
            newAmountFrom,
            'newAmountFrom',
            'A changed monthly amount must choose a new effective date rather than editing the original start row.',
          );
        }

        targetEffectiveFrom = effectiveDate;
        upsertedAmounts.add(<String, dynamic>{
          'effective_from': effectiveDate,
          'amount': amount,
          'updated_at': nowUtc.toIso8601String(),
          'updated_by': actorId,
        });
      }
    }

    final nextCategory = category != null
        ? normalizeIncomeCategory(category, fallbackKind: IncomeKind.monthly)
        : existing.category;
    if (!kCanonicalIncomeCategories.any(
      (c) => c.toLowerCase() == nextCategory.toLowerCase(),
    )) {
      await ref
          .read(customIncomeCategoriesProvider.notifier)
          .addCategory(nextCategory);
    }
    final nextName = name != null
        ? (name.trim().isNotEmpty ? name.trim() : nextCategory)
        : existing.name;
    final nextSource = source != null ? source.trim() : existing.source;
    final nextWho = (whoUserId != null && whoUserId.trim().isNotEmpty)
        ? whoUserId.trim()
        : existing.whoUserId;
    final nextMarkedHow =
        markedHow ?? IncomeMarkedHow.fromWire(existing.markedHow);
    final nextVisibility =
        visibility ?? IncomeVisibility.fromWire(existing.visibility);
    final nextNote = clearNote
        ? null
        : (note != null
            ? (note.trim().isNotEmpty ? note.trim() : null)
            : existing.note);
    final nextAccountRef = clearAccountRef
        ? null
        : (accountRef != null
            ? (accountRef.trim().isNotEmpty ? accountRef.trim() : null)
            : existing.accountRef);
    final accountRefCleared = clearAccountRef ||
        (accountRef != null && accountRef.trim().isEmpty) ||
        (existing.accountRef != null && nextAccountRef == null);

    // V3.10c: a changed "Paid for" applies from this month on; past months
    // keep the rule they were counted with.
    final nextPaidFor = paidFor ?? IncomePaidFor.fromWire(existing.paidFor);
    final nextPaidForFrom = resolvePaidForFromOnChange(
      income: existing,
      next: nextPaidFor,
      currentMonth: formatIncomeMonthKey(nowOverride ?? clock.now()),
    );

    // V3.11c: a start moved before every amount row writes the row the new
    // early months need, with the amount that was in effect first. Later
    // rows are never rewritten.
    LocalIncomeAmount? startRow;
    if (startChanged) {
      final candidate = monthlyIncomeStartRowFor(
        incomeId: id,
        startsOn: startsOn,
        amounts: existingAmounts,
        updatedAt: nowUtc,
        updatedBy: actorId,
      );
      if (candidate != null && candidate.effectiveFrom != targetEffectiveFrom) {
        startRow = candidate;
        upsertedAmounts.insert(0, <String, dynamic>{
          'effective_from': candidate.effectiveFrom,
          'amount': candidate.amount,
          'updated_at': nowUtc.toIso8601String(),
          'updated_by': actorId,
        });
      }
    }
    final baseAmounts = <LocalIncomeAmount>[
      ...existingAmounts,
      ?startRow,
    ];

    // V3.11b: an edit never hides an income. Checked on the rows this edit
    // would leave, before anything is written or sent. A start-date change
    // drops the months before the new start on purpose (V3.11c), so the
    // check reads the income as if it had always started there.
    final amountsAfter = <LocalIncomeAmount>[
      for (final row in baseAmounts)
        if (row.effectiveFrom != targetEffectiveFrom) row,
      if (targetEffectiveFrom != null)
        LocalIncomeAmount(
          incomeId: id,
          effectiveFrom: targetEffectiveFrom,
          amount: amount!,
          updatedAt: nowUtc,
          updatedBy: actorId,
        ),
    ];
    final hidden = monthsHiddenByMonthlyIncomeEdit(
      before: existing.copyWith(startsOn: Value(nextStartsOn)),
      amountsBefore: baseAmounts,
      after: existing.copyWith(
        dayOfMonth: Value(nextDayOfMonth),
        startsOn: Value(nextStartsOn),
      ),
      amountsAfter: amountsAfter,
      throughMonth: shiftIncomeMonthKey(
        formatIncomeMonthKey(nowOverride ?? clock.now()),
        24,
      ),
    );
    if (hidden.isNotEmpty) {
      throw IncomeEditHidesMonthsException(hidden);
    }

    // V3.11c: the marks in the months a later start drops go with them (a
    // `landed` mark would otherwise keep the month counting).
    final startChange = startChanged
        ? describeMonthlyIncomeStartChange(
            before: existing,
            amountsBefore: existingAmounts,
            after: existing.copyWith(
              dayOfMonth: Value(nextDayOfMonth),
              startsOn: Value(nextStartsOn),
              paidFor: Value(nextPaidFor.wireValue),
              paidForFrom: Value(nextPaidForFrom),
            ),
            amountsAfter: amountsAfter,
            receipts: await _db.getIncomeReceipts(id),
          )
        : const IncomeStartChange();

    final payload = _encodeIncomePayload(
      id: existing.id,
      goalRef: existing.goalRef,
      paidFor: nextPaidFor,
      paidForFrom: nextPaidForFrom,
      homeId: homeId,
      name: nextName,
      kind: IncomeKind.monthly,
      category: nextCategory,
      source: nextSource,
      whoUserId: nextWho,
      dayOfMonth: nextDayOfMonth,
      markedHow: nextMarkedHow,
      startsOn: nextStartsOn,
      stoppedOn: existing.stoppedOn,
      receivedOn: null,
      visibility: nextVisibility,
      note: nextNote,
      accountRef: nextAccountRef,
      accountRefCleared: accountRefCleared,
      createdAtUtc: existing.createdAt.toUtc(),
      createdBy: existing.createdBy,
      updatedAtUtc: nowUtc,
      updatedBy: actorId,
      upsertedAmounts: upsertedAmounts,
    );

    final expectedSec = nowUtc.millisecondsSinceEpoch ~/ 1000;
    await _emitAndEnsureApplied(
      homeId: homeId,
      eventType: IncomeEventTypes.updated,
      payload: payload,
      timestampUtc: nowUtc,
      actorId: actorId,
      verifyApplied: () async {
        final row = await _db.getIncome(id);
        if (row == null) return false;
        final rowSec = row.updatedAt.toUtc().millisecondsSinceEpoch ~/ 1000;
        if (rowSec < expectedSec) return false;
        if (row.accountRef != nextAccountRef) return false;
        if (row.startsOn != nextStartsOn) return false;
        if (targetEffectiveFrom != null) {
          final amtRow = await _db.getIncomeAmount(id, targetEffectiveFrom);
          if (amtRow == null || !_sameIncomeAmount(amtRow.amount, amount)) {
            return false;
          }
        }
        return true;
      },
    );

    var lastStamp = nowUtc;
    for (final rec in startChange.receiptsToRemove) {
      final delAt = _monotonicTimestampAfter(
        rec.updatedAt ?? nowUtc,
        nowOverride: nowUtc,
      );
      if (delAt.isAfter(lastStamp)) lastStamp = delAt;
      await _emitAndEnsureApplied(
        homeId: homeId,
        eventType: IncomeEventTypes.receiptDeleted,
        payload: <String, dynamic>{
          'home_id': homeId,
          'income_id': id,
          'month': rec.month,
          'deleted_at': delAt.toIso8601String(),
          'marked_by': actorId,
        },
        timestampUtc: delAt,
        actorId: actorId,
        verifyApplied: () async =>
            (await _db.getIncomeReceipt(id, rec.month)) == null,
      );
    }

    return IncomeMutationResult(
      incomeId: id,
      onUndo: () async {
        final undoNow = _monotonicTimestampAfter(lastStamp);
        final undoActor = _resolveActorId();
        final restoreAmounts = <Map<String, dynamic>>[
          if (targetEffectiveFrom != null && previousRowAtTargetDate != null)
            <String, dynamic>{
              'effective_from': previousRowAtTargetDate.effectiveFrom,
              'amount': previousRowAtTargetDate.amount,
              'updated_at': undoNow.toIso8601String(),
              'updated_by': undoActor,
            },
        ];

        final undoPayload = _encodeIncomePayload(
          id: existing.id,
          goalRef: existing.goalRef,
          paidFor: IncomePaidFor.fromWire(existing.paidFor),
          paidForFrom: existing.paidForFrom,
          homeId: existing.homeId,
          name: existing.name,
          kind: IncomeKind.monthly,
          category: existing.category,
          source: existing.source,
          whoUserId: existing.whoUserId,
          dayOfMonth: existing.dayOfMonth,
          markedHow: IncomeMarkedHow.fromWire(existing.markedHow),
          startsOn: existing.startsOn,
          stoppedOn: existing.stoppedOn,
          receivedOn: existing.receivedOn,
          visibility: IncomeVisibility.fromWire(existing.visibility),
          note: existing.note,
          accountRef: existing.accountRef,
          accountRefCleared:
              nextAccountRef != null && existing.accountRef == null,
          createdAtUtc: existing.createdAt.toUtc(),
          createdBy: existing.createdBy,
          updatedAtUtc: undoNow,
          updatedBy: undoActor,
          upsertedAmounts: restoreAmounts,
        );

        await _emitAndEnsureApplied(
          homeId: homeId,
          eventType: IncomeEventTypes.updated,
          payload: undoPayload,
          timestampUtc: undoNow,
          actorId: undoActor,
          verifyApplied: () async {
            final row = await _db.getIncome(id);
            return row != null &&
                row.name == existing.name &&
                row.source == existing.source &&
                row.dayOfMonth == existing.dayOfMonth &&
                row.markedHow == existing.markedHow &&
                row.visibility == existing.visibility &&
                row.note == existing.note &&
                row.accountRef == existing.accountRef &&
                row.startsOn == existing.startsOn;
          },
        );

        final addedStartRow = startRow;
        if (addedStartRow != null) {
          await _emitAndEnsureApplied(
            homeId: homeId,
            eventType: IncomeEventTypes.amountDeleted,
            payload: <String, dynamic>{
              'home_id': homeId,
              'income_id': id,
              'effective_from': addedStartRow.effectiveFrom,
              'deleted_at': undoNow.toIso8601String(),
              'updated_by': undoActor,
            },
            timestampUtc: undoNow,
            actorId: undoActor,
            verifyApplied: () async =>
                (await _db.getIncomeAmount(id, addedStartRow.effectiveFrom)) ==
                null,
          );
        }

        for (final rec in startChange.receiptsToRemove) {
          await _emitAndEnsureApplied(
            homeId: homeId,
            eventType: IncomeEventTypes.receiptUpdated,
            payload: <String, dynamic>{
              'home_id': homeId,
              'income_id': id,
              'month': rec.month,
              'state': rec.state,
              'landed_on': rec.landedOn,
              'amount': rec.amount,
              'marked_by':
                  rec.markedBy.isNotEmpty ? rec.markedBy : undoActor,
              'updated_at': undoNow.toIso8601String(),
            },
            timestampUtc: undoNow,
            actorId: undoActor,
            verifyApplied: () async =>
                (await _db.getIncomeReceipt(id, rec.month))?.state ==
                rec.state,
          );
        }

        if (targetEffectiveFrom != null && previousRowAtTargetDate == null) {
          final delAmtPayload = <String, dynamic>{
            'home_id': homeId,
            'income_id': id,
            'effective_from': targetEffectiveFrom,
            'deleted_at': undoNow.toIso8601String(),
            'updated_by': undoActor,
          };
          await _emitAndEnsureApplied(
            homeId: homeId,
            eventType: IncomeEventTypes.amountDeleted,
            payload: delAmtPayload,
            timestampUtc: undoNow,
            actorId: undoActor,
            verifyApplied: () async =>
                (await _db.getIncomeAmount(id, targetEffectiveFrom!)) == null,
          );
        }
      },
    );
  }

  /// Edits a `'one_time'` income (`V3.3a` item 3), keeping exactly one row in
  /// [LocalIncomeAmounts].
  Future<IncomeMutationResult> editOneTimeIncome({
    required String id,
    String? name,
    String? category,
    String? source,
    String? whoUserId,
    String? receivedOn,
    IncomeMarkedHow? markedHow,
    IncomeVisibility? visibility,
    String? note,
    bool clearNote = false,
    String? accountRef,
    bool clearAccountRef = false,
    double? amount,
    DateTime? nowOverride,
  }) async {
    final homeId = _requireHomeId();
    final existing = await _db.getIncome(id);
    if (existing == null || existing.homeId != homeId) {
      throw StateError('One-time income $id not found in active home.');
    }
    if (existing.kind != IncomeKind.oneTime.wireValue) {
      throw StateError('Income $id is not a one-time income.');
    }

    final existingAmounts = await _db.getIncomeAmounts(id);
    final previousAmount = existingAmounts.lastOrNull?.amount ?? 0.0;
    final nextAmount = amount ?? previousAmount;
    if (!nextAmount.isFinite || nextAmount <= 0) {
      throw ArgumentError.value(
        nextAmount,
        'amount',
        'Income amount must be greater than zero.',
      );
    }

    final nextReceivedOn = receivedOn ?? existing.receivedOn;
    if (nextReceivedOn == null || !isValidIncomeDateKey(nextReceivedOn)) {
      throw ArgumentError.value(
        nextReceivedOn,
        'receivedOn',
        'Expected valid receivedOn date in YYYY-MM-DD format.',
      );
    }

    final nextCategory = category != null
        ? normalizeIncomeCategory(category, fallbackKind: IncomeKind.oneTime)
        : existing.category;
    if (!kCanonicalIncomeCategories.any(
      (c) => c.toLowerCase() == nextCategory.toLowerCase(),
    )) {
      await ref
          .read(customIncomeCategoriesProvider.notifier)
          .addCategory(nextCategory);
    }
    final nextName = name != null
        ? (name.trim().isNotEmpty ? name.trim() : nextCategory)
        : existing.name;
    final nextSource = source != null ? source.trim() : existing.source;
    final nextWho = (whoUserId != null && whoUserId.trim().isNotEmpty)
        ? whoUserId.trim()
        : existing.whoUserId;
    final nextMarkedHow =
        markedHow ?? IncomeMarkedHow.fromWire(existing.markedHow);
    final nextVisibility =
        visibility ?? IncomeVisibility.fromWire(existing.visibility);
    final nextNote = clearNote
        ? null
        : (note != null
            ? (note.trim().isNotEmpty ? note.trim() : null)
            : existing.note);
    final nextAccountRef = clearAccountRef
        ? null
        : (accountRef != null
            ? (accountRef.trim().isNotEmpty ? accountRef.trim() : null)
            : existing.accountRef);
    final accountRefCleared = clearAccountRef ||
        (accountRef != null && accountRef.trim().isEmpty) ||
        (existing.accountRef != null && nextAccountRef == null);

    final actorId = _resolveActorId();
    final nowUtc = _monotonicTimestampAfter(
      existing.updatedAt,
      nowOverride: nowOverride,
    );

    final payload = _encodeIncomePayload(
      id: existing.id,
      goalRef: existing.goalRef,
      paidFor: IncomePaidFor.fromWire(existing.paidFor),
      paidForFrom: existing.paidForFrom,
      homeId: homeId,
      name: nextName,
      kind: IncomeKind.oneTime,
      category: nextCategory,
      source: nextSource,
      whoUserId: nextWho,
      dayOfMonth: null,
      markedHow: nextMarkedHow,
      startsOn: null,
      stoppedOn: null,
      receivedOn: nextReceivedOn,
      visibility: nextVisibility,
      note: nextNote,
      accountRef: nextAccountRef,
      accountRefCleared: accountRefCleared,
      createdAtUtc: existing.createdAt.toUtc(),
      createdBy: existing.createdBy,
      updatedAtUtc: nowUtc,
      updatedBy: actorId,
      replaceAmounts: true,
      upsertedAmounts: <Map<String, dynamic>>[
        <String, dynamic>{
          'effective_from': nextReceivedOn,
          'amount': nextAmount,
          'updated_at': nowUtc.toIso8601String(),
          'updated_by': actorId,
        },
      ],
    );

    await _emitAndEnsureApplied(
      homeId: homeId,
      eventType: IncomeEventTypes.updated,
      payload: payload,
      timestampUtc: nowUtc,
      actorId: actorId,
      verifyApplied: () async {
        final row = await _db.getIncome(id);
        final amtRows = await _db.getIncomeAmounts(id);
        return row != null &&
            row.receivedOn == nextReceivedOn &&
            row.accountRef == nextAccountRef &&
            amtRows.length == 1 &&
            _sameIncomeAmount(amtRows.single.amount, nextAmount);
      },
    );

    return IncomeMutationResult(
      incomeId: id,
      onUndo: () async {
        final undoNow = _monotonicTimestampAfter(nowUtc);
        final undoActor = _resolveActorId();
        final prevDate = existing.receivedOn ?? nextReceivedOn;
        final undoPayload = _encodeIncomePayload(
          id: existing.id,
          goalRef: existing.goalRef,
          paidFor: IncomePaidFor.fromWire(existing.paidFor),
          paidForFrom: existing.paidForFrom,
          homeId: existing.homeId,
          name: existing.name,
          kind: IncomeKind.oneTime,
          category: existing.category,
          source: existing.source,
          whoUserId: existing.whoUserId,
          dayOfMonth: null,
          markedHow: IncomeMarkedHow.fromWire(existing.markedHow),
          startsOn: null,
          stoppedOn: null,
          receivedOn: prevDate,
          visibility: IncomeVisibility.fromWire(existing.visibility),
          note: existing.note,
          accountRef: existing.accountRef,
          accountRefCleared:
              nextAccountRef != null && existing.accountRef == null,
          createdAtUtc: existing.createdAt.toUtc(),
          createdBy: existing.createdBy,
          updatedAtUtc: undoNow,
          updatedBy: undoActor,
          replaceAmounts: true,
          upsertedAmounts: <Map<String, dynamic>>[
            <String, dynamic>{
              'effective_from': prevDate,
              'amount': previousAmount,
              'updated_at': undoNow.toIso8601String(),
              'updated_by': undoActor,
            },
          ],
        );
        await _emitAndEnsureApplied(
          homeId: homeId,
          eventType: IncomeEventTypes.updated,
          payload: undoPayload,
          timestampUtc: undoNow,
          actorId: undoActor,
          verifyApplied: () async {
            final row = await _db.getIncome(id);
            final amtRows = await _db.getIncomeAmounts(id);
            return row != null &&
                row.accountRef == existing.accountRef &&
                amtRows.length == 1 &&
                _sameIncomeAmount(amtRows.single.amount, previousAmount);
          },
        );
      },
    );
  }

  /// Links or unlinks a bank account (`accountRef`) on an existing monthly or
  /// one-time income (`V3.5a` item 3) without altering [LocalIncomeAmounts].
  Future<IncomeMutationResult> setIncomeAccount({
    required String id,
    required String? accountRef,
    DateTime? nowOverride,
  }) async {
    final homeId = _requireHomeId();
    final existing = await _db.getIncome(id);
    if (existing == null || existing.homeId != homeId) {
      throw StateError('Income $id not found in active home.');
    }
    final kind = IncomeKind.tryFromWire(existing.kind) ?? IncomeKind.monthly;
    final cleanAccountRef =
        (accountRef != null && accountRef.trim().isNotEmpty)
            ? accountRef.trim()
            : null;
    final accountRefCleared = cleanAccountRef == null;

    final actorId = _resolveActorId();
    final nowUtc = _monotonicTimestampAfter(
      existing.updatedAt,
      nowOverride: nowOverride,
    );

    final payload = _encodeIncomePayload(
      id: existing.id,
      goalRef: existing.goalRef,
      paidFor: IncomePaidFor.fromWire(existing.paidFor),
      paidForFrom: existing.paidForFrom,
      homeId: homeId,
      name: existing.name,
      kind: kind,
      category: existing.category,
      source: existing.source,
      whoUserId: existing.whoUserId,
      dayOfMonth: existing.dayOfMonth,
      markedHow: IncomeMarkedHow.fromWire(existing.markedHow),
      startsOn: existing.startsOn,
      stoppedOn: existing.stoppedOn,
      receivedOn: existing.receivedOn,
      visibility: IncomeVisibility.fromWire(existing.visibility),
      note: existing.note,
      accountRef: cleanAccountRef,
      accountRefCleared: accountRefCleared,
      createdAtUtc: existing.createdAt.toUtc(),
      createdBy: existing.createdBy,
      updatedAtUtc: nowUtc,
      updatedBy: actorId,
    );

    await _emitAndEnsureApplied(
      homeId: homeId,
      eventType: IncomeEventTypes.updated,
      payload: payload,
      timestampUtc: nowUtc,
      actorId: actorId,
      verifyApplied: () async =>
          (await _db.getIncome(id))?.accountRef == cleanAccountRef,
    );

    return IncomeMutationResult(
      incomeId: id,
      onUndo: () async {
        final undoNow = _monotonicTimestampAfter(nowUtc);
        final undoActor = _resolveActorId();
        final undoPayload = _encodeIncomePayload(
          id: existing.id,
          goalRef: existing.goalRef,
          paidFor: IncomePaidFor.fromWire(existing.paidFor),
          paidForFrom: existing.paidForFrom,
          homeId: homeId,
          name: existing.name,
          kind: kind,
          category: existing.category,
          source: existing.source,
          whoUserId: existing.whoUserId,
          dayOfMonth: existing.dayOfMonth,
          markedHow: IncomeMarkedHow.fromWire(existing.markedHow),
          startsOn: existing.startsOn,
          stoppedOn: existing.stoppedOn,
          receivedOn: existing.receivedOn,
          visibility: IncomeVisibility.fromWire(existing.visibility),
          note: existing.note,
          accountRef: existing.accountRef,
          accountRefCleared: existing.accountRef == null,
          createdAtUtc: existing.createdAt.toUtc(),
          createdBy: existing.createdBy,
          updatedAtUtc: undoNow,
          updatedBy: undoActor,
        );
        await _emitAndEnsureApplied(
          homeId: homeId,
          eventType: IncomeEventTypes.updated,
          payload: undoPayload,
          timestampUtc: undoNow,
          actorId: undoActor,
          verifyApplied: () async =>
              (await _db.getIncome(id))?.accountRef == existing.accountRef,
        );
      },
    );
  }

  /// Stops a `'monthly'` income from [stoppedOn] (`'YYYY-MM-DD'`) onwards
  /// (`V3.3a` item 3). All prior months, [LocalIncomeAmounts], and
  /// [LocalIncomeReceipts] stay intact.
  Future<IncomeMutationResult> stopIncome({
    required String id,
    required String stoppedOn,
    DateTime? nowOverride,
  }) async {
    if (!isValidIncomeDateKey(stoppedOn)) {
      throw ArgumentError.value(
        stoppedOn,
        'stoppedOn',
        'Expected valid stoppedOn date in YYYY-MM-DD format.',
      );
    }

    final homeId = _requireHomeId();
    final existing = await _db.getIncome(id);
    if (existing == null || existing.homeId != homeId) {
      throw StateError('Monthly income $id not found in active home.');
    }
    if (existing.kind != IncomeKind.monthly.wireValue) {
      throw StateError('Only monthly incomes can be stopped (use deleteOneTimeIncome for one-time incomes).');
    }

    final previousStoppedOn = existing.stoppedOn;
    final actorId = _resolveActorId();
    final nowUtc = _monotonicTimestampAfter(
      existing.updatedAt,
      nowOverride: nowOverride,
    );

    final payload = _encodeIncomePayload(
      id: existing.id,
      goalRef: existing.goalRef,
      paidFor: IncomePaidFor.fromWire(existing.paidFor),
      paidForFrom: existing.paidForFrom,
      homeId: homeId,
      name: existing.name,
      kind: IncomeKind.monthly,
      category: existing.category,
      source: existing.source,
      whoUserId: existing.whoUserId,
      dayOfMonth: existing.dayOfMonth,
      markedHow: IncomeMarkedHow.fromWire(existing.markedHow),
      startsOn: existing.startsOn,
      stoppedOn: stoppedOn,
      receivedOn: null,
      visibility: IncomeVisibility.fromWire(existing.visibility),
      note: existing.note,
      accountRef: existing.accountRef,
      createdAtUtc: existing.createdAt.toUtc(),
      createdBy: existing.createdBy,
      updatedAtUtc: nowUtc,
      updatedBy: actorId,
    );

    await _emitAndEnsureApplied(
      homeId: homeId,
      eventType: IncomeEventTypes.updated,
      payload: payload,
      timestampUtc: nowUtc,
      actorId: actorId,
      verifyApplied: () async =>
          (await _db.getIncome(id))?.stoppedOn == stoppedOn,
    );

    return IncomeMutationResult(
      incomeId: id,
      onUndo: () async {
        final undoNow = _monotonicTimestampAfter(nowUtc);
        final undoActor = _resolveActorId();
        final undoPayload = _encodeIncomePayload(
          id: existing.id,
          goalRef: existing.goalRef,
          paidFor: IncomePaidFor.fromWire(existing.paidFor),
          paidForFrom: existing.paidForFrom,
          homeId: homeId,
          name: existing.name,
          kind: IncomeKind.monthly,
          category: existing.category,
          source: existing.source,
          whoUserId: existing.whoUserId,
          dayOfMonth: existing.dayOfMonth,
          markedHow: IncomeMarkedHow.fromWire(existing.markedHow),
          startsOn: existing.startsOn,
          stoppedOn: previousStoppedOn,
          receivedOn: null,
          visibility: IncomeVisibility.fromWire(existing.visibility),
          note: existing.note,
          accountRef: existing.accountRef,
          createdAtUtc: existing.createdAt.toUtc(),
          createdBy: existing.createdBy,
          updatedAtUtc: undoNow,
          updatedBy: undoActor,
        );
        await _emitAndEnsureApplied(
          homeId: homeId,
          eventType: IncomeEventTypes.updated,
          payload: undoPayload,
          timestampUtc: undoNow,
          actorId: undoActor,
          verifyApplied: () async =>
              (await _db.getIncome(id))?.stoppedOn == previousStoppedOn,
        );
      },
    );
  }

  /// Deletes a `'one_time'` income (`V3.3a` item 3), writing a tombstone in
  /// [LocalDeletedTombstones] and emitting `income_deleted`. Calling `.undo()`
  /// supersedes and clears the tombstone and restores the exact record.
  /// Deletes a `'monthly'` income completely (`V3.11c`, finding 20): the
  /// income, every amount row and every mark go from this phone, and the
  /// `income:<id>` tombstone removes them from the other phone. Goals,
  /// saving entries, pay allocations and accounts it fed are left as they
  /// are. `.undo()` restores every row and sends the restore.
  Future<IncomeMutationResult> deleteMonthlyIncome({
    required String id,
    DateTime? nowOverride,
  }) async {
    final existing = await _db.getIncome(id);
    if (existing != null && existing.kind != IncomeKind.monthly.wireValue) {
      throw StateError('Income $id is not a monthly income.');
    }
    return _deleteIncomeInternal(
      id: id,
      requireOneTime: false,
      nowOverride: nowOverride,
    );
  }

  Future<IncomeMutationResult> deleteOneTimeIncome({
    required String id,
    DateTime? nowOverride,
  }) =>
      _deleteIncomeInternal(
        id: id,
        requireOneTime: true,
        nowOverride: nowOverride,
      );

  Future<IncomeMutationResult> _deleteIncomeInternal({
    required String id,
    required bool requireOneTime,
    DateTime? floorUtc,
    DateTime? nowOverride,
  }) async {
    final homeId = _requireHomeId();
    final existing = await _db.getIncome(id);
    if (existing != null &&
        requireOneTime &&
        existing.kind != IncomeKind.oneTime.wireValue) {
      throw StateError(
        'Only one-time incomes are deleted via tombstone; stop monthly incomes with stopIncome.',
      );
    }

    final snapshotAmounts = existing != null
        ? await _db.getIncomeAmounts(id)
        : const <LocalIncomeAmount>[];
    final snapshotReceipts = existing != null
        ? await _db.getIncomeReceipts(id)
        : const <LocalIncomeReceipt>[];

    final actorId = _resolveActorId();
    final baseFloor = floorUtc ?? existing?.updatedAt ?? DateTime.utc(1970);
    final deletedAtUtc = _monotonicTimestampAfter(
      baseFloor,
      nowOverride: nowOverride,
    );

    final deletePayload = <String, dynamic>{
      'id': id,
      'home_id': homeId,
      'deleted_at': deletedAtUtc.toIso8601String(),
      'updated_by': actorId,
    };

    await _emitAndEnsureApplied(
      homeId: homeId,
      eventType: IncomeEventTypes.deleted,
      payload: deletePayload,
      timestampUtc: deletedAtUtc,
      actorId: actorId,
      verifyApplied: () async =>
          (await _db.getIncome(id)) == null &&
          await _db.isTombstoned(incomeTombstoneId(id)),
    );

    return IncomeMutationResult(
      incomeId: id,
      onUndo: () async {
        if (existing == null) return;
        final undoNow = _monotonicTimestampAfter(deletedAtUtc);
        final undoActor = _resolveActorId();
        final kind = IncomeKind.tryFromWire(existing.kind) ?? IncomeKind.oneTime;
        final restorePayload = _encodeIncomePayload(
          id: existing.id,
          goalRef: existing.goalRef,
          paidFor: IncomePaidFor.fromWire(existing.paidFor),
          paidForFrom: existing.paidForFrom,
          homeId: existing.homeId,
          name: existing.name,
          kind: kind,
          category: existing.category,
          source: existing.source,
          whoUserId: existing.whoUserId,
          dayOfMonth: existing.dayOfMonth,
          markedHow: IncomeMarkedHow.fromWire(existing.markedHow),
          startsOn: existing.startsOn,
          stoppedOn: existing.stoppedOn,
          receivedOn: existing.receivedOn,
          visibility: IncomeVisibility.fromWire(existing.visibility),
          note: existing.note,
          accountRef: existing.accountRef,
          createdAtUtc: existing.createdAt.toUtc(),
          createdBy: existing.createdBy,
          updatedAtUtc: undoNow,
          updatedBy: undoActor,
          replaceAmounts: kind == IncomeKind.oneTime,
          upsertedAmounts: <Map<String, dynamic>>[
            for (final amt in snapshotAmounts)
              <String, dynamic>{
                'effective_from': amt.effectiveFrom,
                'amount': amt.amount,
                'updated_at': undoNow.toIso8601String(),
                'updated_by': undoActor,
              },
          ],
          restoredReceipts: <Map<String, dynamic>>[
            for (final rec in snapshotReceipts)
              <String, dynamic>{
                'month': rec.month,
                'state': rec.state,
                'landed_on': rec.landedOn,
                'amount': rec.amount,
                'marked_by': rec.markedBy,
                'updated_at': undoNow.toIso8601String(),
              },
          ],
        );

        await _emitAndEnsureApplied(
          homeId: homeId,
          eventType: IncomeEventTypes.created,
          payload: restorePayload,
          timestampUtc: undoNow,
          actorId: undoActor,
          verifyApplied: () async => (await _db.getIncome(id)) != null,
        );
      },
    );
  }

  /// Marks [incomeId] as `'landed'` for `'YYYY-MM'` [month] (`V3.3a` item 3).
  ///
  /// Defaults [landedOn] to today's calendar date and [amount] to the income's
  /// scheduled amount for [month] (allowing a custom [amount] when what
  /// actually landed differed).
  Future<IncomeMutationResult> markIncomeLanded({
    required String incomeId,
    required String month,
    String? landedOn,
    double? amount,
    DateTime? nowOverride,
  }) async {
    if (!isValidIncomeMonthKey(month)) {
      throw ArgumentError.value(
        month,
        'month',
        'Expected canonical YYYY-MM month key.',
      );
    }
    if (landedOn != null && !isValidIncomeDateKey(landedOn)) {
      throw ArgumentError.value(
        landedOn,
        'landedOn',
        'Expected valid landedOn date in YYYY-MM-DD format.',
      );
    }
    if (amount != null && (!amount.isFinite || amount <= 0)) {
      throw ArgumentError.value(
        amount,
        'amount',
        'Landed amount must be greater than zero.',
      );
    }

    final homeId = _requireHomeId();
    final income = await _db.getIncome(incomeId);
    if (income == null || income.homeId != homeId) {
      throw StateError('Income $incomeId not found in active home.');
    }

    final amounts = await _db.getIncomeAmounts(incomeId);
    final previousReceipt = await _db.getIncomeReceipt(incomeId, month);
    final scheduled = resolveIncomeAmountForMonth(
      income: income,
      month: month,
      amounts: amounts,
      receipt: previousReceipt,
    );
    final effectiveAmount = amount ?? scheduled;
    if (effectiveAmount == null || effectiveAmount <= 0) {
      throw StateError(
        'Cannot resolve a positive amount to mark landed for $incomeId in $month.',
      );
    }

    final effectiveNow = nowOverride ?? clock.now();
    final effectiveLandedOn = landedOn ?? formatIncomeDateKey(effectiveNow);

    return _setIncomeReceipt(
      homeId: homeId,
      incomeId: incomeId,
      month: month,
      state: IncomeReceiptState.landed,
      landedOn: effectiveLandedOn,
      amount: effectiveAmount,
      previousReceipt: previousReceipt,
      nowOverride: effectiveNow,
    );
  }

  /// Explicitly marks [incomeId] as `'expected'` in [month] (for example, when
  /// undoing an `'auto'` payday mark because a salary is running late).
  Future<IncomeMutationResult> markIncomeExpected({
    required String incomeId,
    required String month,
    DateTime? nowOverride,
  }) async {
    if (!isValidIncomeMonthKey(month)) {
      throw ArgumentError.value(
        month,
        'month',
        'Expected canonical YYYY-MM month key.',
      );
    }
    final homeId = _requireHomeId();
    final previousReceipt = await _db.getIncomeReceipt(incomeId, month);
    return _setIncomeReceipt(
      homeId: homeId,
      incomeId: incomeId,
      month: month,
      state: IncomeReceiptState.expected,
      landedOn: null,
      amount: null,
      previousReceipt: previousReceipt,
      nowOverride: nowOverride,
    );
  }

  /// Explicitly marks [incomeId] as `'skipped'` in [month].
  Future<IncomeMutationResult> markIncomeSkipped({
    required String incomeId,
    required String month,
    DateTime? nowOverride,
  }) async {
    if (!isValidIncomeMonthKey(month)) {
      throw ArgumentError.value(
        month,
        'month',
        'Expected canonical YYYY-MM month key.',
      );
    }
    final homeId = _requireHomeId();
    final previousReceipt = await _db.getIncomeReceipt(incomeId, month);
    return _setIncomeReceipt(
      homeId: homeId,
      incomeId: incomeId,
      month: month,
      state: IncomeReceiptState.skipped,
      landedOn: null,
      amount: null,
      previousReceipt: previousReceipt,
      nowOverride: nowOverride,
    );
  }

  /// Removes the explicit receipt for [incomeId] in [month], so the month
  /// reads by its schedule again (`V3.16f`: the Skipped list's Undo after the
  /// toast is gone). A no-op when there is none.
  Future<void> clearIncomeReceipt({
    required String incomeId,
    required String month,
    DateTime? nowOverride,
  }) async {
    if (!isValidIncomeMonthKey(month)) {
      throw ArgumentError.value(
        month,
        'month',
        'Expected canonical YYYY-MM month key.',
      );
    }
    final homeId = _requireHomeId();
    final previous = await _db.getIncomeReceipt(incomeId, month);
    if (previous == null) return;
    final actorId = _resolveActorId();
    final nowUtc = _monotonicTimestampAfter(
      previous.updatedAt ?? DateTime.utc(1970),
      nowOverride: nowOverride,
    );
    await _emitAndEnsureApplied(
      homeId: homeId,
      eventType: IncomeEventTypes.receiptDeleted,
      payload: <String, dynamic>{
        'home_id': homeId,
        'income_id': incomeId,
        'month': month,
        'deleted_at': nowUtc.toIso8601String(),
        'marked_by': actorId,
      },
      timestampUtc: nowUtc,
      actorId: actorId,
      verifyApplied: () async =>
          (await _db.getIncomeReceipt(incomeId, month)) == null,
    );
  }

  Future<IncomeMutationResult> _setIncomeReceipt({
    required String homeId,
    required String incomeId,
    required String month,
    required IncomeReceiptState state,
    required String? landedOn,
    required double? amount,
    required LocalIncomeReceipt? previousReceipt,
    DateTime? nowOverride,
  }) async {
    final actorId = _resolveActorId();
    final nowUtc = _monotonicTimestampAfter(
      previousReceipt?.updatedAt ?? DateTime.utc(1970),
      nowOverride: nowOverride,
    );

    final payload = <String, dynamic>{
      'home_id': homeId,
      'income_id': incomeId,
      'month': month,
      'state': state.wireValue,
      'landed_on': landedOn,
      'amount': amount,
      'marked_by': actorId,
      'updated_at': nowUtc.toIso8601String(),
    };

    await _emitAndEnsureApplied(
      homeId: homeId,
      eventType: IncomeEventTypes.receiptUpdated,
      payload: payload,
      timestampUtc: nowUtc,
      actorId: actorId,
      verifyApplied: () async {
        final rec = await _db.getIncomeReceipt(incomeId, month);
        return rec != null && rec.state == state.wireValue;
      },
    );

    return IncomeMutationResult(
      incomeId: incomeId,
      onUndo: () async {
        final undoNow = _monotonicTimestampAfter(nowUtc);
        final undoActor = _resolveActorId();
        if (previousReceipt == null) {
          final delPayload = <String, dynamic>{
            'home_id': homeId,
            'income_id': incomeId,
            'month': month,
            'deleted_at': undoNow.toIso8601String(),
            'marked_by': undoActor,
          };
          await _emitAndEnsureApplied(
            homeId: homeId,
            eventType: IncomeEventTypes.receiptDeleted,
            payload: delPayload,
            timestampUtc: undoNow,
            actorId: undoActor,
            verifyApplied: () async =>
                (await _db.getIncomeReceipt(incomeId, month)) == null,
          );
        } else {
          final restorePayload = <String, dynamic>{
            'home_id': homeId,
            'income_id': incomeId,
            'month': month,
            'state': previousReceipt.state,
            'landed_on': previousReceipt.landedOn,
            'amount': previousReceipt.amount,
            'marked_by': previousReceipt.markedBy.isNotEmpty
                ? previousReceipt.markedBy
                : undoActor,
            'updated_at': undoNow.toIso8601String(),
          };
          await _emitAndEnsureApplied(
            homeId: homeId,
            eventType: IncomeEventTypes.receiptUpdated,
            payload: restorePayload,
            timestampUtc: undoNow,
            actorId: undoActor,
            verifyApplied: () async =>
                (await _db.getIncomeReceipt(incomeId, month))?.state ==
                previousReceipt.state,
          );
        }
      },
    );
  }
}
