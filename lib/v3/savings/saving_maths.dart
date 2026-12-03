import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable, listEquals;

import '../../core/utils/cove_currency_formatter.dart';
import '../../sync/db/app_database.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_due_maths.dart';
import '../money/money_maths.dart';
import '../money/money_sources.dart';
import '../spends/budget_months.dart';
import '../spends/spend_maths.dart';
import 'saving_models.dart';

// =============================================================================
// SHARED FORMATTING & DATE HELPERS (`Rule 3`, `03-rules-and-maths.md`)
// =============================================================================

/// True minus sign (`U+2212`, Rule 3: *"Negatives use a true minus U+2212 in burnt"*).
const String kSavingMinusSign = '\u2212';

/// Default annual compounding rate (`8%` a year -> `r = 0.08 / 12`) for the
/// long-horizon savings projection (`03-rules-and-maths.md` § Savings and goals).
const double kDefaultSavingsProjectionAnnualRate = 0.08;

/// Calm market-down helper line (`PROMPTS-V3-PHASE6.md` Decisions & `486:25949`).
const String kNegativeMarketGrowthLine =
    'Down for now. That’s normal for markets.';

int _roundSignedHalfUp(double value) {
  if (!value.isFinite || value == 0.0) return 0;
  final mag = (value.abs() + 0.5 + 1e-11).floor();
  return value < 0 ? -mag : mag;
}

String _formatOneDecimalClean(double value) {
  if (!value.isFinite || value == 0.0) return '0';
  final tenths = (value.abs() * 10.0 + 0.5 + 1e-11).floor();
  if (tenths == 0) return '0';
  final whole = tenths ~/ 10;
  final frac = tenths % 10;
  final body = frac == 0 ? '$whole' : '$whole.$frac';
  return value < 0 ? '$kSavingMinusSign$body' : body;
}

String _formatOneDecimalAlways(double value) {
  if (!value.isFinite || value == 0.0) return '0.0';
  final tenths = (value.abs() * 10.0 + 0.5 + 1e-11).floor();
  if (tenths == 0) return '0.0';
  final whole = tenths ~/ 10;
  final frac = tenths % 10;
  final body = '$whole.$frac';
  return value < 0 ? '$kSavingMinusSign$body' : body;
}

/// Formats `'YYYY-MM'` as `'May 2027'`.
String formatSavingMonthFullYear(String monthKey) {
  final parsed = parseCommitmentMonthKey(monthKey);
  return '${shortSpendMonthName(parsed.month)} ${parsed.year}';
}

/// Formats `'YYYY-MM'` as `'Dec ’30'` (typographic apostrophe matching Figma
/// `486:24091` & `formatShortLoanMonthYear`).
String formatSavingShortMonthYear(String monthKey) {
  final parsed = parseCommitmentMonthKey(monthKey);
  final yy = (parsed.year % 100).toString().padLeft(2, '0');
  return '${shortSpendMonthName(parsed.month)} ’$yy';
}

/// Formats `'YYYY-MM'` as `"Dec '30"` (ASCII apostrophe).
String formatSavingShortMonthYearAscii(String monthKey) {
  final parsed = parseCommitmentMonthKey(monthKey);
  final yy = (parsed.year % 100).toString().padLeft(2, '0');
  return "${shortSpendMonthName(parsed.month)} '$yy";
}

/// Formats `'YYYY-MM-DD'` as `'1 Oct'` / `'25 Nov'`.
String formatSavingDayShortMonth(String dateKey) {
  final dt = parseCommitmentDateKey(dateKey);
  return '${dt.day} ${shortSpendMonthName(dt.month)}';
}

/// Formats `'YYYY-MM-DD'` as `'25 Jan 2027'`.
String formatSavingDayMonthFullYear(String dateKey) {
  final dt = parseCommitmentDateKey(dateKey);
  return '${dt.day} ${shortSpendMonthName(dt.month)} ${dt.year}';
}

/// Formats `'YYYY-MM-DD'` as `'Sun 25 Oct'` / `'Wed 25 Nov'`.
String formatSavingWeekdayDayMonth(String dateKey) {
  final dt = parseCommitmentDateKey(dateKey);
  return '${shortCommitmentWeekday(dt)} ${dt.day} ${shortSpendMonthName(dt.month)}';
}

String _endOfMonthDateKey(String monthKey) {
  final parsed = parseCommitmentMonthKey(monthKey);
  final lastDay = daysInCalendarMonth(parsed.year, parsed.month);
  return '$monthKey-${lastDay.toString().padLeft(2, '0')}';
}

/// Formats a signed rupee delta in full Indian grouping (`+₹22,500`, `−₹3,000`,
/// `+₹0`) using [formatCoveAmount] and `U+2212` (`−`) for negatives.
String formatSignedFullSavingDeltaPaise(
  int deltaPaise, {
  String currencySymbol = '₹',
}) {
  final sign = deltaPaise < 0 ? kSavingMinusSign : '+';
  final absRupees = paiseToSavingRupees(deltaPaise.abs());
  return '$sign$currencySymbol${formatCoveAmount(absRupees, compact: false)}';
}

/// Formats a signed rupee delta in compact form (`+₹47.5K`, `−₹35K`, `+₹0`)
/// using [formatCoveAmount] and `U+2212` (`−`) for negatives.
String formatSignedCompactSavingDeltaPaise(
  int deltaPaise, {
  String currencySymbol = '₹',
}) {
  final sign = deltaPaise < 0 ? kSavingMinusSign : '+';
  final absRupees = paiseToSavingRupees(deltaPaise.abs());
  return '$sign$currencySymbol${formatCoveAmount(absRupees, compact: true)}';
}

/// Formats a signed integer percentage (`+10%`, `−6%`, `0%`) using `U+2212` for
/// negatives.
String formatSignedSavingPctInt(int pctRounded) {
  if (pctRounded < 0) return '$kSavingMinusSign${pctRounded.abs()}%';
  if (pctRounded > 0) return '+$pctRounded%';
  return '0%';
}

/// Formats a holding's growth line (`+₹22,500 · +10%`, `−₹3,000 · −6%`,
/// `−₹33%`, `486:23678` & `486:26022`).
String formatHoldingGrowthLine({
  required int grownPaise,
  required int putInPaise,
  String currencySymbol = '₹',
  bool includeVerb = false,
}) {
  final pctRounded =
      putInPaise > 0 ? _roundSignedHalfUp((grownPaise / putInPaise) * 100.0) : 0;
  final deltaStr = formatSignedFullSavingDeltaPaise(
    grownPaise,
    currencySymbol: currencySymbol,
  );
  final pctStr = formatSignedSavingPctInt(pctRounded);
  if (!includeVerb) {
    return '$deltaStr · $pctStr';
  }
  final suffix = grownPaise < 0 ? 'down, for now' : 'grew';
  return '$deltaStr · $pctStr $suffix';
}

// =============================================================================
// 1. PORTFOLIO & PER-KIND TOTALS (`V3.6b` item 1)
// =============================================================================

/// Live growth preview for a typed worth (`Update values` `486:25491` &
/// `Bring in` `486:25949`).
@immutable
class V3TypedWorthPreview {
  final int putInPaise;
  final int worthPaise;
  final int grownPaise;
  final double grownPct;
  final int grownPctRounded;

  const V3TypedWorthPreview({
    required this.putInPaise,
    required this.worthPaise,
    required this.grownPaise,
    required this.grownPct,
    required this.grownPctRounded,
  });

  double get putIn => paiseToSavingRupees(putInPaise);
  double get worth => paiseToSavingRupees(worthPaise);
  double get grown => paiseToSavingRupees(grownPaise);
  bool get isNegative => grownPaise < 0;

  /// `"+₹31,000 · +14%"` (`486:25491`) or `"−₹16,000 · −13%"` (`486:25949`).
  String get chipLabel => formatHoldingGrowthLine(
        grownPaise: grownPaise,
        putInPaise: putInPaise,
      );

  /// `"Down for now. That’s normal for markets."` when [isNegative], else `null`.
  String? get calmNegativeLine => isNegative ? kNegativeMarketGrowthLine : null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3TypedWorthPreview &&
          putInPaise == other.putInPaise &&
          worthPaise == other.worthPaise &&
          grownPaise == other.grownPaise &&
          grownPctRounded == other.grownPctRounded;

  @override
  int get hashCode => Object.hash(
        putInPaise,
        worthPaise,
        grownPaise,
        grownPctRounded,
      );
}

/// Computes the live growth chip for a single kind or brought-in holding
/// (`486:25491` & `486:25949`).
V3TypedWorthPreview computeTypedValuePreview({
  required int putInPaise,
  required int typedWorthPaise,
}) {
  final safePut = math.max(0, putInPaise);
  final safeWorth = math.max(0, typedWorthPaise);
  final grown = safeWorth - safePut;
  final pct = safePut > 0 ? (grown / safePut) * 100.0 : 0.0;
  return V3TypedWorthPreview(
    putInPaise: safePut,
    worthPaise: safeWorth,
    grownPaise: grown,
    grownPct: pct,
    grownPctRounded: _roundSignedHalfUp(pct),
  );
}

/// Complete portfolio summary across all saving kinds (`V3.6b` item 1; Figma
/// `486:23678`, `486:24091`, `486:25090`, `486:26022`).
@immutable
class V3PortfolioSummary {
  /// Active holdings sorted by `worthNowPaise` descending (largest first).
  final List<V3HoldingByKind> holdings;

  /// Sum of positive put-in entries across all kinds (in paise).
  final int grossPutInPaise;

  /// Sum of negative `'used'` withdrawal magnitudes across all kinds (in paise).
  final int usedPaise;

  /// Net put-in (`max(0, grossPutInPaise - usedPaise)`, in paise).
  final int putInPaise;

  /// Total portfolio worth now across all kinds (in paise).
  final int worthNowPaise;

  /// `worthNowPaise - putInPaise` (positive, zero, or negative, in paise).
  final int grownPaise;

  /// Exact growth percentage `(grownPaise / putInPaise) * 100` (`0` when `putInPaise == 0`).
  final double grownPct;

  /// Signed half-up integer percentage (`+8`, `-11`, `0`).
  final int grownPctRounded;

  /// Count of saving kinds that currently have money in them (`"9 kinds · worth now"`).
  final int activeKindCount;

  /// Latest `'YYYY-MM-DD'` `asOn` date across typed-worth snapshots, or `null`.
  final String? latestTypedDateKey;

  /// `true` when [latestTypedDateKey] is older than one calendar month before `now`
  /// (`V3.6e` item 5: `"Values from 1 Oct. Markets moved since."` card).
  final bool isValuesStale;

  V3PortfolioSummary({
    required List<V3HoldingByKind> holdings,
    required this.grossPutInPaise,
    required this.usedPaise,
    required this.putInPaise,
    required this.worthNowPaise,
    required this.grownPaise,
    required this.grownPct,
    required this.grownPctRounded,
    required this.activeKindCount,
    required this.latestTypedDateKey,
    required this.isValuesStale,
  }) : holdings = List<V3HoldingByKind>.unmodifiable(holdings);

  double get grossPutIn => paiseToSavingRupees(grossPutInPaise);
  double get used => paiseToSavingRupees(usedPaise);
  double get putIn => paiseToSavingRupees(putInPaise);
  double get worthNow => paiseToSavingRupees(worthNowPaise);
  double get grown => paiseToSavingRupees(grownPaise);

  bool get hasData =>
      activeKindCount > 0 || putInPaise > 0 || worthNowPaise > 0;
  bool get isNegativeGrowth => grownPaise < 0;

  /// `"9 kinds · worth now"` (`486:23678`, `V3.6b` item 1).
  String get kindsWorthHeaderLabel =>
      '$activeKindCount ${activeKindCount == 1 ? 'kind' : 'kinds'} · worth now';

  /// `"Values from 1 Oct"` (`486:24091`), or `null` when no typed values exist.
  String? get valuesFromLabel => latestTypedDateKey != null
      ? 'Values from ${formatSavingDayShortMonth(latestTypedDateKey!)}'
      : null;

  /// Full hero worth (`"₹6,48,500"`, Rule 3).
  String get formattedWorthHero =>
      '₹${formatCoveAmount(worthNow, compact: false)}';

  /// Short put-in (`"₹6.01L"`, `486:24091`).
  String get formattedPutInShort =>
      '₹${formatCoveAmount(putIn, compact: true)}';

  /// Growth stat on the `Worth now` card (`"+₹47.5K · 7.9%"` on `486:24091`, or
  /// `"−₹35K · −10.9%"` when negative).
  String get formattedGrownCardStat {
    final deltaCompact = formatSignedCompactSavingDeltaPaise(grownPaise);
    final pctOneDec = grownPaise < 0
        ? _formatOneDecimalAlways(grownPct)
        : _formatOneDecimalClean(grownPct).contains('.')
            ? _formatOneDecimalClean(grownPct)
            : _formatOneDecimalClean(grownPct);
    return '$deltaCompact · $pctOneDec%';
  }

  /// Summary caption with verb (`"+₹47,500 · +8% grew"` on `486:25090`,
  /// `"−₹35,000 · −11% down, for now"` on `486:26022`).
  String get formattedGrownVerbLine => formatHoldingGrowthLine(
        grownPaise: grownPaise,
        putInPaise: putInPaise,
        includeVerb: true,
      );

  /// Calm line shown when `grownPaise < 0` (`"Down for now. That’s normal for markets."`).
  String? get negativeGrowthCalmLine =>
      isNegativeGrowth ? kNegativeMarketGrowthLine : null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3PortfolioSummary &&
          grossPutInPaise == other.grossPutInPaise &&
          usedPaise == other.usedPaise &&
          putInPaise == other.putInPaise &&
          worthNowPaise == other.worthNowPaise &&
          grownPaise == other.grownPaise &&
          grownPctRounded == other.grownPctRounded &&
          activeKindCount == other.activeKindCount &&
          latestTypedDateKey == other.latestTypedDateKey &&
          isValuesStale == other.isValuesStale &&
          listEquals(holdings, other.holdings);

  @override
  int get hashCode => Object.hash(
        grossPutInPaise,
        usedPaise,
        putInPaise,
        worthNowPaise,
        grownPaise,
        grownPctRounded,
        activeKindCount,
        latestTypedDateKey,
        isValuesStale,
      );
}

bool _isTypedValueOlderThanOneMonth({
  required String asOnDateKey,
  required DateTime todayLocal,
}) {
  final asOn = parseCommitmentDateKey(asOnDateKey);
  final prevMonthYear = todayLocal.month == 1
      ? todayLocal.year - 1
      : todayLocal.year;
  final prevMonth = todayLocal.month == 1 ? 12 : todayLocal.month - 1;
  final clampedDay = math.min(
    todayLocal.day,
    daysInCalendarMonth(prevMonthYear, prevMonth),
  );
  final oneMonthAgo = DateTime(prevMonthYear, prevMonth, clampedDay);
  return asOn.isBefore(oneMonthAgo);
}

/// `true` when a typed worth dated [asOnDateKey] is older than one calendar
/// month before [now] (`V3.6e` item 5: the kind page's "Values from" card).
bool isSavingTypedValueStale({
  required String asOnDateKey,
  required DateTime now,
}) =>
    isValidSavingDateKey(asOnDateKey) &&
    _isTypedValueOlderThanOneMonth(
      asOnDateKey: asOnDateKey,
      todayLocal: DateTime(now.year, now.month, now.day),
    );

/// Computes [V3PortfolioSummary] per kind and in total (`V3.6b` item 1):
/// - **Put in** = positive entries minus `'used'` entries (`putInPaise`).
/// - **Worth now** = latest typed value + entries strictly after `asOn`; if no
///   typed value, rate-compounded monthly from each entry's `onDate` for PPF /
///   fixed deposit / rate kinds; otherwise falls back to `putInPaise`.
/// - **Order**: sorted by `worthNowPaise` descending (largest first).
/// - **`activeKindCount`**: counts kinds with something in them (`netPutInPaise > 0 || worthNowPaise > 0`).
V3PortfolioSummary computePortfolioSummary({
  required Iterable<LocalSavingKind> kindRows,
  required Iterable<LocalSavingEntry> entries,
  required Iterable<LocalSavingValue> values,
  required Iterable<ResolvedSavingSip> sips,
  required DateTime now,
}) {
  final todayLocal = DateTime(now.year, now.month, now.day);
  final todayKey = formatSavingDateKey(todayLocal);

  final holdings = computeHoldingsByKind(
    kindRows: kindRows,
    entries: entries,
    values: values,
    sips: sips,
    now: todayLocal,
    includeEmptyKinds: false,
  );

  var grossPutPaise = 0;
  var usedPaise = 0;
  var worthPaise = 0;
  String? latestAsOn;

  for (final h in holdings) {
    grossPutPaise += h.grossPutInPaise;
    usedPaise += h.usedPaise;
    worthPaise += h.worthNowPaise;
    final val = h.latestTypedValue;
    if (val != null &&
        (latestAsOn == null || val.asOn.compareTo(latestAsOn) > 0)) {
      latestAsOn = val.asOn;
    }
  }

  // Also check any typed values on kinds whose net/worth might currently be 0,
  // and include any legacy unconfigured SIP entries (`kUnsetSavingKindKey`).
  for (final v in values) {
    if (v.asOn.compareTo(todayKey) > 0) continue;
    if (latestAsOn == null || v.asOn.compareTo(latestAsOn) > 0) {
      latestAsOn = v.asOn;
    }
  }

  var unsetGrossPaise = 0;
  var unsetUsedPaise = 0;
  for (final e in entries) {
    if (e.kindKey != kUnsetSavingKindKey) continue;
    if (e.onDate.compareTo(todayKey) > 0) continue;
    final p = savingAmountInPaise(e.amount);
    if (p >= 0) {
      unsetGrossPaise += p;
    } else {
      unsetUsedPaise += -p;
    }
  }
  if (unsetGrossPaise > 0 || unsetUsedPaise > 0) {
    grossPutPaise += unsetGrossPaise;
    usedPaise += unsetUsedPaise;
    worthPaise += math.max(0, unsetGrossPaise - unsetUsedPaise);
  }

  final netPutPaise = math.max(0, grossPutPaise - usedPaise);
  final safeWorthPaise = math.max(0, worthPaise);
  final grownPaise = safeWorthPaise - netPutPaise;
  final grownPct = netPutPaise > 0 ? (grownPaise / netPutPaise) * 100.0 : 0.0;
  final activeCount = holdings
      .where((h) => h.netPutInPaise > 0 || h.worthNowPaise > 0)
      .length;
  final stale = latestAsOn != null &&
      _isTypedValueOlderThanOneMonth(
        asOnDateKey: latestAsOn,
        todayLocal: todayLocal,
      );

  return V3PortfolioSummary(
    holdings: holdings,
    grossPutInPaise: grossPutPaise,
    usedPaise: usedPaise,
    putInPaise: netPutPaise,
    worthNowPaise: safeWorthPaise,
    grownPaise: grownPaise,
    grownPct: grownPct,
    grownPctRounded: _roundSignedHalfUp(grownPct),
    activeKindCount: activeCount,
    latestTypedDateKey: latestAsOn,
    isValuesStale: stale,
  );
}

// =============================================================================
// 2. SAVED FROM PAY FOR A MONTH (`V3.6b` item 2; `486:24091`, `wave1.js:120-121`)
// =============================================================================

/// Bar geometry & marks (`0%`, `10%`, `20%`) for `"SAVED FROM PAY"` (`486:24091`).
@immutable
class V3SavedFromPayBar {
  static const List<int> defaultMarks = <int>[0, 10, 20];

  final int minPct;
  final int targetMarkPct;
  final int maxPct;
  final List<int> marks;

  /// Rounded percentage clamped onto `[0.0 .. 1.0]` across `0..20%` (`wave1.js:120`:
  /// `thinBar(rate, 20, 10)` -> `4 / 20 = 0.20`).
  final double fillFraction;

  /// Exact unrounded percentage clamped onto `[0.0 .. 1.0]` across `0..20%`.
  final double exactFillFraction;

  /// Position of the `10%` burnt tick on the `0..20%` bar (`0.5`).
  final double targetMarkFraction;

  const V3SavedFromPayBar({
    this.minPct = 0,
    this.targetMarkPct = 10,
    this.maxPct = 20,
    this.marks = defaultMarks,
    required this.fillFraction,
    required this.exactFillFraction,
    this.targetMarkFraction = 0.5,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3SavedFromPayBar &&
          minPct == other.minPct &&
          targetMarkPct == other.targetMarkPct &&
          maxPct == other.maxPct &&
          (fillFraction - other.fillFraction).abs() < 1e-6 &&
          (exactFillFraction - other.exactFillFraction).abs() < 1e-6 &&
          (targetMarkFraction - other.targetMarkFraction).abs() < 1e-6 &&
          listEquals(marks, other.marks);

  @override
  int get hashCode => Object.hash(
        minPct,
        targetMarkPct,
        maxPct,
        (fillFraction * 1000).round(),
        (exactFillFraction * 1000).round(),
        (targetMarkFraction * 1000).round(),
      );
}

/// Monthly `"Saved from pay"` figures (`V3.6b` item 2).
@immutable
class V3SavedFromPaySummary {
  /// Canonical `'YYYY-MM'` month key.
  final String month;

  /// SIP instalments put in / scheduled in [month] (in paise; one-time savings excluded).
  final int savedPaise;

  /// Regular monthly pay from the Income source (in paise).
  final int regularPayPaise;

  /// `10%` of [regularPayPaise] (`₹51,000` -> `"₹51K"` when `regularPay == ₹5,10,000`).
  final int tenPercentOfPayPaise;

  /// Exact `saved / regularPay * 100`, or `0.0` when `!hasRegularPay`.
  final double shareOfPayExactPct;

  /// Half-up integer percentage of regular pay (`4` in `"4% of pay"`), or `null`
  /// when `!hasRegularPay`.
  final int? shareOfPayPct;

  /// `0 / 10 / 20%` bar specification, or **`null`** when `!hasRegularPay`
  /// (`V3.6b` item 2: *"with no regular pay, return 'no pay set' and the page leaves the bar out"*).
  final V3SavedFromPayBar? bar;

  /// Status / helper line (`"4% of pay. 10% would be ₹51K a month."`,
  /// `"12% of pay. That’s the habit that grows."`, or `"no pay set"`).
  final String line;

  /// Frame variant with `"your pay"` (`"4% of your pay. 10% would be ₹51K a month."`,
  /// `486:24091` & `wave1.js:121`), or `"no pay set"` when `!hasRegularPay`.
  final String yourPayLine;

  const V3SavedFromPaySummary({
    required this.month,
    required this.savedPaise,
    required this.regularPayPaise,
    required this.tenPercentOfPayPaise,
    required this.shareOfPayExactPct,
    required this.shareOfPayPct,
    required this.bar,
    required this.line,
    required this.yourPayLine,
  });

  static const String noPaySetCode = 'no pay set';

  bool get hasRegularPay => regularPayPaise > 0;
  bool get isNoPaySet => !hasRegularPay;
  bool get showBar => bar != null;

  double get savedAmount => paiseToSavingRupees(savedPaise);
  double get regularPay => paiseToSavingRupees(regularPayPaise);
  double get tenPercentOfPay => paiseToSavingRupees(tenPercentOfPayPaise);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3SavedFromPaySummary &&
          month == other.month &&
          savedPaise == other.savedPaise &&
          regularPayPaise == other.regularPayPaise &&
          tenPercentOfPayPaise == other.tenPercentOfPayPaise &&
          shareOfPayPct == other.shareOfPayPct &&
          bar == other.bar &&
          line == other.line &&
          yourPayLine == other.yourPayLine;

  @override
  int get hashCode => Object.hash(
        month,
        savedPaise,
        regularPayPaise,
        tenPercentOfPayPaise,
        shareOfPayPct,
        bar,
        line,
        yourPayLine,
      );
}

/// Pure calculation of `"Saved from pay"` for `'YYYY-MM'` [month] (`V3.6b` item 2):
/// - Counts SIP instalments in [month] (`computeSavedFromPayMonthPaise`, plus
///   optional [extraAllocatedPerMonth] from `"Give it a job"`). One-time savings
///   and brought-in amounts never count.
/// - Uses [regularPay] from the Income source (`MonthIncomeFigures.regularPay`).
/// - With no regular pay (`regularPay <= 0`), returns `line == 'no pay set'`
///   and `bar == null` so the page leaves the bar out cleanly.
V3SavedFromPaySummary computeSavedFromPay({
  required String month,
  required double regularPay,
  required Iterable<ResolvedSavingSip> sips,
  required Iterable<LocalCommitmentPayment> payments,
  required Iterable<LocalSavingEntry> entries,
  double extraAllocatedPerMonth = 0.0,
}) {
  validateSavingMonthKey(month);

  final sipPaise = computeSavedFromPayMonthPaise(
    month: month,
    sips: sips,
    payments: payments,
    entries: entries,
  );
  final extraPaise = math.max(0, savingAmountInPaise(extraAllocatedPerMonth));
  final savedPaise = sipPaise + extraPaise;
  final payPaise = math.max(0, savingAmountInPaise(regularPay));

  if (payPaise <= 0) {
    return V3SavedFromPaySummary(
      month: month,
      savedPaise: savedPaise,
      regularPayPaise: 0,
      tenPercentOfPayPaise: 0,
      shareOfPayExactPct: 0.0,
      shareOfPayPct: null,
      bar: null,
      line: V3SavedFromPaySummary.noPaySetCode,
      yourPayLine: V3SavedFromPaySummary.noPaySetCode,
    );
  }

  final exactPct = (savedPaise / payPaise) * 100.0;
  final roundedPct = _roundSignedHalfUp(exactPct);
  // Match `wave1.js:121`: `Math.round(pay / 10)` in rupees, expressed in paise:
  final tenPctRupeesRounded =
      ((paiseToSavingRupees(payPaise) / 10.0) + 0.5 + 1e-11).floor();
  final tenPctPaise = tenPctRupeesRounded * 100;
  final tenPctShort =
      '₹${formatCoveAmount(tenPctRupeesRounded.toDouble(), compact: true)}';

  final String line;
  final String yourPayLine;
  if (roundedPct >= 10) {
    line = '$roundedPct% of pay. That’s the habit that grows.';
    yourPayLine = '$roundedPct% of your pay. That’s the habit that grows.';
  } else {
    line = '$roundedPct% of pay. 10% would be $tenPctShort a month.';
    yourPayLine =
        '$roundedPct% of your pay. 10% would be $tenPctShort a month.';
  }

  final bar = V3SavedFromPayBar(
    fillFraction: (roundedPct / 20.0).clamp(0.0, 1.0),
    exactFillFraction: (exactPct / 20.0).clamp(0.0, 1.0),
  );

  return V3SavedFromPaySummary(
    month: month,
    savedPaise: savedPaise,
    regularPayPaise: payPaise,
    tenPercentOfPayPaise: tenPctPaise,
    shareOfPayExactPct: exactPct,
    shareOfPayPct: roundedPct,
    bar: bar,
    line: line,
    yourPayLine: yourPayLine,
  );
}

// =============================================================================
// 3. PROJECTION & GROWTH CHART SERIES (`V3.6b` item 3; `charts.js:266-289`)
// =============================================================================

/// Single monthly point on the Savings `Worth now` growth chart (`486:24091`).
@immutable
class V3SavingsGrowthPoint {
  /// Canonical `'YYYY-MM'` month key (`'2025-11'` .. `'2030-12'`).
  final String monthKey;

  /// Cumulative net put-in at this month (in paise).
  final int putInPaise;

  /// Portfolio worth (historical / today) or 8% projected worth (future), in paise.
  final int worthPaise;

  /// `true` for points strictly after `todayMonth` (`k = 1..m`).
  final bool isFuture;

  /// `true` for the single anchor point at `todayMonth`.
  final bool isToday;

  const V3SavingsGrowthPoint({
    required this.monthKey,
    required this.putInPaise,
    required this.worthPaise,
    required this.isFuture,
    required this.isToday,
  });

  double get putIn => paiseToSavingRupees(putInPaise);
  double get worth => paiseToSavingRupees(worthPaise);
  String get shortMonthYearLabel => formatSavingShortMonthYear(monthKey);
  String get shortMonthYearAsciiLabel =>
      formatSavingShortMonthYearAscii(monthKey);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3SavingsGrowthPoint &&
          monthKey == other.monthKey &&
          putInPaise == other.putInPaise &&
          worthPaise == other.worthPaise &&
          isFuture == other.isFuture &&
          isToday == other.isToday;

  @override
  int get hashCode =>
      Object.hash(monthKey, putInPaise, worthPaise, isFuture, isToday);
}

/// Complete long-horizon savings projection (`V3.6b` item 3; Figma `486:24091`).
@immutable
class V3SavingsProjection {
  /// Starting worth today (`w0`, in paise).
  final int w0Paise;

  /// Monthly total of active SIPs **that have started** (`sip`, in paise).
  final int startedMonthlySipPaise;

  /// Annual compounding rate (`0.08` = 8% a year).
  final double annualRate;

  /// First historical month on the chart (`'2025-11'` -> `"Nov ’25"`).
  final String startMonthKey;

  /// Current calendar month (`'2026-10'`).
  final String todayMonthKey;

  /// Horizon month — the December four years on (`'2030-12'` -> `"Dec ’30"`).
  final String horizonMonthKey;

  /// Number of future compounding months from [todayMonthKey] to [horizonMonthKey]
  /// (`50` from `'2026-10'` to `'2030-12'`).
  final int monthsAhead;

  /// Index of [todayMonthKey] inside [allPoints] (`pastPoints.length - 1`).
  final int todayIndex;

  /// Projected worth at [horizonMonthKey] (`₹20,27,152` -> `"₹20.3L"`).
  final int endWorthPaise;

  /// Historical monthly points from [startMonthKey] through [todayMonthKey] (inclusive).
  final List<V3SavingsGrowthPoint> pastPoints;

  /// Future monthly points strictly after [todayMonthKey] through [horizonMonthKey] (`1..monthsAhead`).
  final List<V3SavingsGrowthPoint> futurePoints;

  /// Combined `[...pastPoints, ...futurePoints]` series for the growth chart.
  final List<V3SavingsGrowthPoint> allPoints;

  V3SavingsProjection({
    required this.w0Paise,
    required this.startedMonthlySipPaise,
    required this.annualRate,
    required this.startMonthKey,
    required this.todayMonthKey,
    required this.horizonMonthKey,
    required this.monthsAhead,
    required this.todayIndex,
    required this.endWorthPaise,
    required List<V3SavingsGrowthPoint> pastPoints,
    required List<V3SavingsGrowthPoint> futurePoints,
    required List<V3SavingsGrowthPoint> allPoints,
  })  : pastPoints = List<V3SavingsGrowthPoint>.unmodifiable(pastPoints),
        futurePoints = List<V3SavingsGrowthPoint>.unmodifiable(futurePoints),
        allPoints = List<V3SavingsGrowthPoint>.unmodifiable(allPoints);

  double get w0 => paiseToSavingRupees(w0Paise);
  double get startedMonthlySip => paiseToSavingRupees(startedMonthlySipPaise);
  double get endWorth => paiseToSavingRupees(endWorthPaise);

  /// Compact projected end amount (`"₹20.3L"`).
  String get endShortAmount => '₹${formatCoveAmount(endWorth, compact: true)}';

  /// `"Nov ’25"` left foot label (`486:24091`).
  String get startShortLabel => formatSavingShortMonthYear(startMonthKey);

  /// `"Nov '25"` ASCII variant.
  String get startAsciiLabel => formatSavingShortMonthYearAscii(startMonthKey);

  /// `"₹20.3L by Dec ’30"` (`486:24091` & `charts.js:287`).
  String get endFigureLabel =>
      '$endShortAmount by ${formatSavingShortMonthYear(horizonMonthKey)}';

  /// `"₹20.3L by Dec '30"` ASCII variant (`V3.6b` item 3).
  String get endFigureAsciiLabel =>
      '$endShortAmount by ${formatSavingShortMonthYearAscii(horizonMonthKey)}';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3SavingsProjection &&
          w0Paise == other.w0Paise &&
          startedMonthlySipPaise == other.startedMonthlySipPaise &&
          (annualRate - other.annualRate).abs() < 1e-9 &&
          startMonthKey == other.startMonthKey &&
          todayMonthKey == other.todayMonthKey &&
          horizonMonthKey == other.horizonMonthKey &&
          monthsAhead == other.monthsAhead &&
          todayIndex == other.todayIndex &&
          endWorthPaise == other.endWorthPaise &&
          listEquals(allPoints, other.allPoints);

  @override
  int get hashCode => Object.hash(
        w0Paise,
        startedMonthlySipPaise,
        (annualRate * 10000).round(),
        startMonthKey,
        todayMonthKey,
        horizonMonthKey,
        monthsAhead,
        todayIndex,
        endWorthPaise,
      );
}

/// Pure handoff compounding formula (`03-rules-and-maths.md` line 88,
/// `charts.js:266`, `PROMPTS-V3-PHASE6.md` Decision #5 & `V3.6b` item 3):
///
/// ```
/// projected(m) = w0 * (1 + r)^m + sip * (((1 + r)^m - 1) / r),  r = annualRate / 12
/// ```
///
/// With `w0 = ₹6,48,500`, `sip = ₹19,000`, `m = 50`, `annualRate = 0.08`, this
/// yields `₹20,27,151.96` (`202715196` paise) -> compact `"₹20.3L"`.
int projectCompoundWorthPaise({
  required int w0Paise,
  required int monthlySipPaise,
  required int months,
  double annualRate = kDefaultSavingsProjectionAnnualRate,
}) {
  final safeW0 = math.max(0, w0Paise);
  final safeSip = math.max(0, monthlySipPaise);
  if (months <= 0) return safeW0;
  if (annualRate <= 0.0) {
    return safeW0 + safeSip * months;
  }
  final r = annualRate / 12.0;
  final factor = math.pow(1.0 + r, months).toDouble();
  final compounded = safeW0 * factor + safeSip * ((factor - 1.0) / r);
  return _roundSignedHalfUp(math.max(0.0, compounded));
}

/// Convenience rupee wrapper around [projectCompoundWorthPaise].
double projectCompoundWorthRupees({
  required num w0,
  required num monthlySip,
  required int months,
  double annualRate = kDefaultSavingsProjectionAnnualRate,
}) =>
    paiseToSavingRupees(
      projectCompoundWorthPaise(
        w0Paise: savingAmountInPaise(w0),
        monthlySipPaise: savingAmountInPaise(monthlySip),
        months: months,
        annualRate: annualRate,
      ),
    );

/// Sums the monthly SIP total (in paise) across active SIPs **that have started**
/// on or before [now] (`startsOn <= todayKey`, `V3.6b` item 3).
///
/// SIPs whose `startsOn` is strictly after `today` (such as `Goa trip`'s
/// `₹10,000` starting `25 Nov` when `now` is `21 Oct`) are excluded.
int computeStartedMonthlySipPaise({
  required Iterable<ResolvedSavingSip> sips,
  required DateTime now,
}) {
  final todayLocal = DateTime(now.year, now.month, now.day);
  final todayKey = formatSavingDateKey(todayLocal);
  var totalPaise = 0;

  for (final sip in sips) {
    if (!sip.isActive) continue;
    if (sip.startsOn.compareTo(todayKey) > 0) continue;
    if (sip.subscription.closedAt != null) {
      final closedKey =
          formatSavingDateKey(sip.subscription.closedAt!.toLocal());
      if (closedKey.compareTo(todayKey) < 0) continue;
    }
    final cycleMonths =
        parseCommitmentCycleMonths(sip.subscription.billingCycle);
    if (cycleMonths > 1) {
      totalPaise += _roundSignedHalfUp(sip.amountPaise / cycleMonths);
    } else {
      totalPaise += sip.amountPaise;
    }
  }
  return totalPaise;
}

/// Computes the full past + future [V3SavingsProjection] to the December four
/// years on (`'${now.year + 4}-12'`, `V3.6b` item 3).
V3SavingsProjection computeSavingsProjection({
  required Iterable<LocalSavingKind> kindRows,
  required Iterable<LocalSavingEntry> entries,
  required Iterable<LocalSavingValue> values,
  required Iterable<ResolvedSavingSip> sips,
  required DateTime now,
  int? w0OverridePaise,
  double annualRate = kDefaultSavingsProjectionAnnualRate,
}) {
  final todayLocal = DateTime(now.year, now.month, now.day);
  final todayKey = formatSavingDateKey(todayLocal);
  final todayMonth = formatSavingMonthKey(todayLocal);
  final horizonMonth = '${(todayLocal.year + 4).toString().padLeft(4, '0')}-12';
  final monthsAhead = math.max(
    0,
    commitmentMonthDifference(todayMonth, horizonMonth),
  );

  // Earliest entry month (`onDate <= todayKey`), falling back to `todayMonth`.
  String? earliestMonth;
  for (final e in entries) {
    if (e.onDate.compareTo(todayKey) > 0) continue;
    if (e.onDate.length < 7) continue;
    final m = e.onDate.substring(0, 7);
    if (!isValidSavingMonthKey(m)) continue;
    if (earliestMonth == null || m.compareTo(earliestMonth) < 0) {
      earliestMonth = m;
    }
  }
  final startMonth = earliestMonth ?? todayMonth;

  final todayPortfolio = computePortfolioSummary(
    kindRows: kindRows,
    entries: entries,
    values: values,
    sips: sips,
    now: todayLocal,
  );
  final w0Paise = w0OverridePaise ?? todayPortfolio.worthNowPaise;
  final startedSipPaise = computeStartedMonthlySipPaise(
    sips: sips,
    now: todayLocal,
  );

  final pastCount = math.max(
    0,
    commitmentMonthDifference(startMonth, todayMonth),
  );
  final pastPoints = <V3SavingsGrowthPoint>[];
  for (var i = 0; i <= pastCount; i++) {
    final mKey = addCommitmentMonths(startMonth, i);
    final isToday = mKey == todayMonth;
    if (isToday) {
      pastPoints.add(
        V3SavingsGrowthPoint(
          monthKey: mKey,
          putInPaise: todayPortfolio.putInPaise,
          worthPaise: w0Paise,
          isFuture: false,
          isToday: true,
        ),
      );
    } else {
      final monthEnd = parseCommitmentDateKey(_endOfMonthDateKey(mKey));
      final snap = computePortfolioSummary(
        kindRows: kindRows,
        entries: entries,
        values: values,
        sips: sips,
        now: monthEnd,
      );
      pastPoints.add(
        V3SavingsGrowthPoint(
          monthKey: mKey,
          putInPaise: snap.putInPaise,
          worthPaise: snap.worthNowPaise,
          isFuture: false,
          isToday: false,
        ),
      );
    }
  }

  final futurePoints = <V3SavingsGrowthPoint>[];
  for (var k = 1; k <= monthsAhead; k++) {
    final mKey = addCommitmentMonths(todayMonth, k);
    final projWorth = projectCompoundWorthPaise(
      w0Paise: w0Paise,
      monthlySipPaise: startedSipPaise,
      months: k,
      annualRate: annualRate,
    );
    futurePoints.add(
      V3SavingsGrowthPoint(
        monthKey: mKey,
        putInPaise: todayPortfolio.putInPaise + startedSipPaise * k,
        worthPaise: projWorth,
        isFuture: true,
        isToday: false,
      ),
    );
  }

  final allPoints = <V3SavingsGrowthPoint>[...pastPoints, ...futurePoints];
  final endWorthPaise =
      futurePoints.isNotEmpty ? futurePoints.last.worthPaise : w0Paise;

  return V3SavingsProjection(
    w0Paise: w0Paise,
    startedMonthlySipPaise: startedSipPaise,
    annualRate: annualRate,
    startMonthKey: startMonth,
    todayMonthKey: todayMonth,
    horizonMonthKey: horizonMonth,
    monthsAhead: monthsAhead,
    todayIndex: pastPoints.length - 1,
    endWorthPaise: endWorthPaise,
    pastPoints: pastPoints,
    futurePoints: futurePoints,
    allPoints: allPoints,
  );
}

// =============================================================================
// 4 & 5. GOALS, MONTH-BY-MONTH STRIP, CATCH-UP & NEW-GOAL HELPER (`V3.6b` items 4 & 5)
// =============================================================================

/// State of a single month circle in a goal's `"Month by month"` strip
/// (`V3.6b` item 5; Figma `486:24469`, `486:24632`, `486:24808`).
enum GoalMonthCircleState {
  /// Instalment put in (solid green circle with white tick).
  putIn,

  /// Due month missed or skipped (dashed burnt outline circle).
  missed,

  /// Current / next active month to put in (solid ink outline circle).
  now,

  /// Future scheduled month after `now` (light grey outline circle).
  ahead,
}

/// Single circle in [V3GoalMonthStrip] (`V3.6b` item 5).
@immutable
class V3GoalMonthCircle {
  /// Canonical `'YYYY-MM'` month key (`'2026-05'` .. `'2027-01'`).
  final String monthKey;

  /// Uppercase 3-letter month caption (`'MAY'`, `'JUN'`, ..., `'JAN'`).
  final String shortUpperLabel;

  /// Visual circle state (`putIn`, `missed`, `now`, `ahead`).
  final GoalMonthCircleState state;

  /// `true` when this month has an explicit `'skipped'` commitment payment.
  final bool isSkipped;

  /// Amount put in during [monthKey] across the goal's SIP(s) (in paise).
  final int putInPaise;

  const V3GoalMonthCircle({
    required this.monthKey,
    required this.shortUpperLabel,
    required this.state,
    required this.isSkipped,
    required this.putInPaise,
  });

  double get putInAmount => paiseToSavingRupees(putInPaise);

  /// Screen-reader label (`"May, put in"`, `"Oct, missed"`, `"Nov, now"`,
  /// `"Dec, ahead"`, `V3.6e` item 8).
  String get semanticLabel {
    final parsed = parseCommitmentMonthKey(monthKey);
    final shortName = shortSpendMonthName(parsed.month);
    final stateWords = switch (state) {
      GoalMonthCircleState.putIn => 'put in',
      GoalMonthCircleState.missed => isSkipped ? 'skipped' : 'missed',
      GoalMonthCircleState.now => 'now',
      GoalMonthCircleState.ahead => 'ahead',
    };
    return '$shortName, $stateWords';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3GoalMonthCircle &&
          monthKey == other.monthKey &&
          shortUpperLabel == other.shortUpperLabel &&
          state == other.state &&
          isSkipped == other.isSkipped &&
          putInPaise == other.putInPaise;

  @override
  int get hashCode => Object.hash(
        monthKey,
        shortUpperLabel,
        state,
        isSkipped,
        putInPaise,
      );
}

/// Suggestion under `"Month by month"` when a goal is on track (`486:24469`:
/// `"Put in ₹5,000 a month and it’s done by Dec."`, `V3.6b` item 5).
@immutable
class V3GoalFinishSoonerSuggestion {
  final int monthlyAmountPaise;
  final int soonerInstalmentCount;
  final String soonerMonthKey;
  final String soonerMonthShort;
  final String line;
  final String asciiLine;

  const V3GoalFinishSoonerSuggestion({
    required this.monthlyAmountPaise,
    required this.soonerInstalmentCount,
    required this.soonerMonthKey,
    required this.soonerMonthShort,
    required this.line,
    required this.asciiLine,
  });

  double get monthlyAmount => paiseToSavingRupees(monthlyAmountPaise);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3GoalFinishSoonerSuggestion &&
          monthlyAmountPaise == other.monthlyAmountPaise &&
          soonerInstalmentCount == other.soonerInstalmentCount &&
          soonerMonthKey == other.soonerMonthKey &&
          line == other.line;

  @override
  int get hashCode => Object.hash(
        monthlyAmountPaise,
        soonerInstalmentCount,
        soonerMonthKey,
        line,
      );
}

/// Catch-up helper when a goal has missed or skipped due month(s) (`486:24632`:
/// `"Put in ₹8,000 in November to catch up. Done by Jan again."`, `V3.6b` item 4).
@immutable
class V3GoalCatchUp {
  /// Total catch-up amount to put in during [inMonthKey] (regular monthly SIP +
  /// uncaught arrears, capped at `leftToPutInPaise`).
  final int amountPaise;

  /// Next open SIP month `'YYYY-MM'` (`'2026-11'`).
  final String inMonthKey;

  /// Full month name (`'November'`).
  final String inMonthFullName;

  /// Restored finish month `'YYYY-MM'` after catching up (`'2027-01'`).
  final String restoredDoneByMonthKey;

  /// Short restored finish month (`'Jan'`).
  final String restoredMonthShortName;

  /// `"Put in ₹8,000 in November to catch up. Done by Jan again."`
  final String line;

  const V3GoalCatchUp({
    required this.amountPaise,
    required this.inMonthKey,
    required this.inMonthFullName,
    required this.restoredDoneByMonthKey,
    required this.restoredMonthShortName,
    required this.line,
  });

  double get amount => paiseToSavingRupees(amountPaise);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3GoalCatchUp &&
          amountPaise == other.amountPaise &&
          inMonthKey == other.inMonthKey &&
          restoredDoneByMonthKey == other.restoredDoneByMonthKey &&
          line == other.line;

  @override
  int get hashCode => Object.hash(
        amountPaise,
        inMonthKey,
        restoredDoneByMonthKey,
        line,
      );
}

/// Month-by-month strip model for a goal (`V3.6b` item 5; Figma `486:24469`,
/// `486:24632`, `486:24808`).
@immutable
class V3GoalMonthStrip {
  final List<V3GoalMonthCircle> circles;
  final int putInCount;
  final int missedCount;
  final int totalCount;

  /// `"5 of 9 in"` (`486:24469`), `"5 of 10 in"` (`486:24632`), `"9 of 9 in"` (`486:24808`).
  final String countLabel;

  /// Present when on track with at least 2 instalments remaining (`486:24469`).
  final V3GoalFinishSoonerSuggestion? soonerSuggestion;

  /// Present when behind (`486:24632`).
  final V3GoalCatchUp? catchUp;

  /// Reached summary (`"Every month in. January needed just ₹500."` on `486:24808`).
  final String? reachedSummaryLine;

  /// Contextual line directly beneath the strip circles.
  final String? footerLine;

  V3GoalMonthStrip({
    required List<V3GoalMonthCircle> circles,
    required this.putInCount,
    required this.missedCount,
    required this.totalCount,
    required this.countLabel,
    this.soonerSuggestion,
    this.catchUp,
    this.reachedSummaryLine,
    this.footerLine,
  }) : circles = List<V3GoalMonthCircle>.unmodifiable(circles);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3GoalMonthStrip &&
          putInCount == other.putInCount &&
          missedCount == other.missedCount &&
          totalCount == other.totalCount &&
          countLabel == other.countLabel &&
          soonerSuggestion == other.soonerSuggestion &&
          catchUp == other.catchUp &&
          reachedSummaryLine == other.reachedSummaryLine &&
          footerLine == other.footerLine &&
          listEquals(circles, other.circles);

  @override
  int get hashCode => Object.hash(
        putInCount,
        missedCount,
        totalCount,
        countLabel,
        soonerSuggestion,
        catchUp,
        reachedSummaryLine,
        footerLine,
      );
}

/// Complete worked-out goal maths (`V3.6b` items 4, 5 & 7).
@immutable
class V3GoalMaths {
  final LocalSavingGoal goal;
  final int grossPutInPaise;
  final int usedPaise;
  final int netPutInPaise;

  /// Effective put-in for goal progress (`grossPutInPaise` when already marked
  /// `'used'`, `netPutInPaise` otherwise).
  final int putInPaise;
  final int targetPaise;
  final int leftToPutInPaise;
  final int percentThere;

  /// `"EVERY MONTH"` — active monthly SIP total linked to this goal (in paise).
  final int everyMonthPaise;

  /// Number of future SIP instalments needed (`ceil(left / everyMonth)`), or
  /// `null` when `everyMonthPaise == 0` (`0` when reached).
  final int? instalmentsLeft;

  /// `"4 more months"` (`486:24469`) / `"5 more months"` (`486:24632`), or `null`
  /// when the goal has no SIP and no target month.
  final int? monthsLeft;

  /// Projected finish `'YYYY-MM'` at the current SIP pace (or `reachedMonth`
  /// when reached; falls back to `goal.targetMonth` only when no SIP exists).
  final String? doneByMonthKey;

  /// Number of uncaught-up missed or skipped due months (`1` -> `"1 behind"`).
  final int behindCount;

  /// Earliest future `startsOn` `'YYYY-MM-DD'` when none of the goal's SIPs
  /// have started yet (`'2026-11-25'` -> `"Starts 25 Nov"` on `Goa trip`).
  final String? unstartedFirstSipDateKey;

  /// `true` when `putInPaise >= targetPaise` (`targetPaise > 0`).
  final bool isReached;

  /// `'YYYY-MM-DD'` date on which cumulative put-in crossed `targetPaise`
  /// (`'2027-01-25'` on `486:24808`), or `null` when not yet reached.
  final String? reachedOnDateKey;

  /// Catch-up calculation when `behindCount > 0` and an active SIP exists.
  final V3GoalCatchUp? catchUp;

  /// Month-by-month circle strip (`null` when the goal has no SIPs).
  final V3GoalMonthStrip? monthStrip;

  /// Per-person contribution split (`You` vs `Ancy`, `'both'` split evenly).
  final V3WhoPutInBreakdown whoPutIn;

  final List<ResolvedSavingSip> linkedSips;
  final List<LocalSavingEntry> entries;
  final String? localPhotoPath;

  V3GoalMaths({
    required this.goal,
    required this.grossPutInPaise,
    required this.usedPaise,
    required this.netPutInPaise,
    required this.putInPaise,
    required this.targetPaise,
    required this.leftToPutInPaise,
    required this.percentThere,
    required this.everyMonthPaise,
    required this.instalmentsLeft,
    required this.monthsLeft,
    required this.doneByMonthKey,
    required this.behindCount,
    required this.unstartedFirstSipDateKey,
    required this.isReached,
    required this.reachedOnDateKey,
    required this.catchUp,
    required this.monthStrip,
    required this.whoPutIn,
    required List<ResolvedSavingSip> linkedSips,
    required List<LocalSavingEntry> entries,
    this.localPhotoPath,
  })  : linkedSips = List<ResolvedSavingSip>.unmodifiable(linkedSips),
        entries = List<LocalSavingEntry>.unmodifiable(entries);

  String get id => goal.id;
  String get name => goal.name;
  bool get isEmergencyFund => goal.isEmergencyFund;
  bool get isClosed => goal.closedAt != null;
  bool get isUsed => goal.usedOn != null;
  bool get hasActiveSip => everyMonthPaise > 0;
  bool get isBehind => behindCount > 0 && !isReached;
  bool get hasNoDate =>
      !hasActiveSip && (goal.targetMonth == null || goal.targetMonth!.isEmpty);

  double get putIn => paiseToSavingRupees(putInPaise);
  double get targetAmount => paiseToSavingRupees(targetPaise);
  double get leftToPutIn => paiseToSavingRupees(leftToPutInPaise);
  double get everyMonth => paiseToSavingRupees(everyMonthPaise);

  /// `"69% THERE"` (`486:24469`) or `"GOAL REACHED"` (`486:24808`).
  String get progressHeaderRightLabel =>
      isReached ? 'GOAL REACHED' : '$percentThere% THERE';

  /// `"4 more months"` / `"1 more month"`, or `null`.
  String? get monthsLeftLabel {
    final m = monthsLeft;
    if (m == null || m <= 0) return null;
    return '$m more ${m == 1 ? 'month' : 'months'}';
  }

  /// `"1 behind"` / `"2 behind"`, or `null` when on track / reached.
  String? get behindLabel => isBehind ? '$behindCount behind' : null;

  /// `"Done by May 2027"` / `"Done by Feb 2027"`, or `null` when `doneByMonthKey == null`.
  String? get doneByLabel => doneByMonthKey != null
      ? 'Done by ${formatSavingMonthFullYear(doneByMonthKey!)}'
      : null;

  /// `"By May 2027"` / `"By Jan 2027"` (`486:24091`), or `null`.
  String? get byMonthLabel => doneByMonthKey != null
      ? 'By ${formatSavingMonthFullYear(doneByMonthKey!)}'
      : null;

  /// `"Starts 25 Nov"` (`486:24091`) when the goal's first SIP has not come yet.
  String? get startsLabel => unstartedFirstSipDateKey != null
      ? 'Starts ${formatSavingDayShortMonth(unstartedFirstSipDateKey!)}'
      : null;

  /// `"25 Jan 2027"` when reached (`486:26221`), or `null`.
  String? get reachedOnFormatted => reachedOnDateKey != null
      ? formatSavingDayMonthFullYear(reachedOnDateKey!)
      : null;

  /// Status label for the standard photo-slot Goal card (`486:24091`):
  /// - Reached: `"Goal reached"`
  /// - Behind: `"1 behind · Done by Feb 2027"`
  /// - Unstarted SIP (`putIn == 0`): `"Starts 25 Nov"`
  /// - With SIP / target month: `"By May 2027"`
  /// - With neither: `"No date"`
  String get cardStatusLabel {
    if (isReached) return 'Goal reached';
    if (isBehind && doneByLabel != null) {
      return '$behindLabel · $doneByLabel';
    }
    if (startsLabel != null && putInPaise == 0) {
      return startsLabel!;
    }
    if (byMonthLabel != null) {
      return byMonthLabel!;
    }
    return 'No date';
  }

  /// Status label for the ring Goal card (`486:25090`: `"Done by May 2027"`,
  /// `"1 behind · Done by Feb 2027"`, `"Starts 25 Nov"`, `"No date"`).
  String get ringCardStatusLabel {
    if (isReached) return 'Goal reached';
    if (isBehind && doneByLabel != null) {
      return '$behindLabel · $doneByLabel';
    }
    if (startsLabel != null && putInPaise == 0) {
      return startsLabel!;
    }
    if (doneByLabel != null) {
      return doneByLabel!;
    }
    return 'No date';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3GoalMaths &&
          goal == other.goal &&
          putInPaise == other.putInPaise &&
          targetPaise == other.targetPaise &&
          leftToPutInPaise == other.leftToPutInPaise &&
          percentThere == other.percentThere &&
          everyMonthPaise == other.everyMonthPaise &&
          instalmentsLeft == other.instalmentsLeft &&
          monthsLeft == other.monthsLeft &&
          doneByMonthKey == other.doneByMonthKey &&
          behindCount == other.behindCount &&
          unstartedFirstSipDateKey == other.unstartedFirstSipDateKey &&
          isReached == other.isReached &&
          reachedOnDateKey == other.reachedOnDateKey &&
          catchUp == other.catchUp &&
          monthStrip == other.monthStrip &&
          whoPutIn == other.whoPutIn &&
          localPhotoPath == other.localPhotoPath;

  @override
  int get hashCode => Object.hash(
        goal,
        putInPaise,
        targetPaise,
        leftToPutInPaise,
        percentThere,
        everyMonthPaise,
        instalmentsLeft,
        monthsLeft,
        doneByMonthKey,
        behindCount,
        unstartedFirstSipDateKey,
        isReached,
        reachedOnDateKey,
        catchUp,
        monthStrip,
        whoPutIn,
        localPhotoPath,
      );
}

/// Computes the finish-1-month-sooner helper (`"Put in ₹5,000 a month and it’s
/// done by Dec."` on `486:24469`, `V3.6b` item 5) from [leftToPutInPaise],
/// [currentMonthlySipPaise], [instalmentsLeft], and [nextOpenSipMonthKey].
V3GoalFinishSoonerSuggestion? computeGoalFinishSoonerSuggestion({
  required int leftToPutInPaise,
  required int currentMonthlySipPaise,
  required int instalmentsLeft,
  required String nextOpenSipMonthKey,
}) {
  if (leftToPutInPaise <= 0 || instalmentsLeft < 2) return null;
  final soonerCount = instalmentsLeft - 1;
  final soonerMonthKey = addCommitmentMonths(
    nextOpenSipMonthKey,
    soonerCount - 1,
  );
  final parsedSooner = parseCommitmentMonthKey(soonerMonthKey);
  final soonerShort = shortSpendMonthName(parsedSooner.month);

  // Exact minimum in whole rupees to finish in `soonerCount` instalments:
  final leftRupees = (leftToPutInPaise + 99) ~/ 100;
  final rawMinRupees = (leftRupees + soonerCount - 1) ~/ soonerCount;

  // Prefer clean human steps (`₹1,000`, `₹500`, `₹100`, then exact `rawMinRupees`)
  // as long as `ceil(left / candidate) == soonerCount` and `candidate > currentSip`:
  int chosenRupees = rawMinRupees;
  for (final step in const <int>[1000, 500, 100, 1]) {
    if (step > 1 && leftRupees < step * 2) continue;
    final snapped = ((rawMinRupees + step - 1) ~/ step) * step;
    final actualMonths = (leftRupees + snapped - 1) ~/ snapped;
    if (actualMonths == soonerCount &&
        snapped * 100 > currentMonthlySipPaise) {
      chosenRupees = snapped;
      break;
    }
  }
  if (chosenRupees * 100 <= currentMonthlySipPaise) {
    final bumped = (currentMonthlySipPaise ~/ 100) + 1;
    final actualMonths = (leftRupees + bumped - 1) ~/ bumped;
    if (actualMonths > soonerCount) return null;
    chosenRupees = bumped;
  }

  final amtPaise = chosenRupees * 100;
  final amtFormatted =
      '₹${formatCoveAmount(chosenRupees.toDouble(), compact: false)}';
  return V3GoalFinishSoonerSuggestion(
    monthlyAmountPaise: amtPaise,
    soonerInstalmentCount: soonerCount,
    soonerMonthKey: soonerMonthKey,
    soonerMonthShort: soonerShort,
    line: 'Put in $amtFormatted a month and it’s done by $soonerShort.',
    asciiLine: "Put in $amtFormatted a month and it's done by $soonerShort.",
  );
}

/// Evaluates whether a single SIP's scheduled due date in `'YYYY-MM'` [month]
/// is put in, skipped, missed, or upcoming as of [todayKey].
({
  bool isScheduled,
  String dueOn,
  bool isPutIn,
  bool isSkipped,
  bool isMissed,
  int putInPaise,
}) _evaluateSipMonthState({
  required ResolvedSavingSip sip,
  required String month,
  required String todayKey,
  required Map<String, LocalCommitmentPayment> paymentByKey,
  required Map<String, LocalSavingEntry> sipEntryByKey,
  required List<LocalSavingEntry> goalSipEntriesInMonth,
}) {
  final scheduled = sip.isScheduledInMonth(month);
  final dueOn = resolveCommitmentDueDateKey(month: month, dueDay: sip.dueDay);
  final key = '${sip.subscriptionId}|$dueOn';
  final payment = paymentByKey[key];
  final entry = sipEntryByKey[key];

  var entryPaise = entry != null ? savingAmountInPaise(entry.amount) : 0;
  if (entryPaise <= 0) {
    for (final e in goalSipEntriesInMonth) {
      if (e.subscriptionRef == sip.subscriptionId) {
        final p = savingAmountInPaise(e.amount);
        if (p > 0) entryPaise += p;
      }
    }
  }

  final isSkipped = payment?.state == CommitmentPaymentState.skipped.wireValue;
  final explicitPaid =
      payment?.state == CommitmentPaymentState.paid.wireValue || entryPaise > 0;
  final autoPaid = scheduled &&
      !isSkipped &&
      sip.isAutoDebit &&
      dueOn.compareTo(todayKey) <= 0 &&
      payment?.state != CommitmentPaymentState.missed.wireValue;
  final isPutIn = explicitPaid || autoPaid;
  final paidPaise = entryPaise > 0
      ? entryPaise
      : (isPutIn
          ? (payment?.amount != null
              ? savingAmountInPaise(payment!.amount!)
              : sip.amountPaise)
          : 0);
  final explicitMissed =
      payment?.state == CommitmentPaymentState.missed.wireValue;
  final isMissed = scheduled &&
      !isPutIn &&
      !isSkipped &&
      (explicitMissed || (!sip.isAutoDebit && dueOn.compareTo(todayKey) < 0));

  return (
    isScheduled: scheduled || isPutIn || isSkipped || explicitMissed,
    dueOn: dueOn,
    isPutIn: isPutIn,
    isSkipped: isSkipped,
    isMissed: isMissed,
    putInPaise: paidPaise,
  );
}

/// Computes the month-by-month circle strip for a goal (`V3.6b` item 5; Figma
/// `486:24469`, `486:24632`, `486:24808`).
V3GoalMonthStrip? computeGoalMonthStrip({
  required LocalSavingGoal goal,
  required Iterable<ResolvedSavingSip> goalSips,
  required Iterable<LocalSavingEntry> goalEntries,
  required Iterable<LocalCommitmentPayment> payments,
  required DateTime now,
  required bool isReached,
  required String? reachedOnDateKey,
  required int leftToPutInPaise,
  required int everyMonthPaise,
  required int? instalmentsLeft,
  required String? doneByMonthKey,
  required V3GoalCatchUp? catchUp,
}) {
  final sipsList = goalSips.toList(growable: false);
  if (sipsList.isEmpty) return null;

  final todayLocal = DateTime(now.year, now.month, now.day);
  final todayKey = formatSavingDateKey(todayLocal);
  final todayMonth = formatSavingMonthKey(todayLocal);

  final paymentByKey = <String, LocalCommitmentPayment>{
    for (final p in payments) '${p.subscriptionId}|${p.dueOn}': p,
  };
  final sipEntryByKey = <String, LocalSavingEntry>{
    for (final e in goalEntries)
      if (e.subscriptionRef != null && e.dueOn != null)
        '${e.subscriptionRef}|${e.dueOn}': e,
  };
  final sipEntriesByMonth = <String, List<LocalSavingEntry>>{};
  for (final e in goalEntries) {
    if (e.source != SavingEntrySource.sip.wireValue) continue;
    final m = (e.dueOn != null && e.dueOn!.length >= 7)
        ? e.dueOn!.substring(0, 7)
        : (e.onDate.length >= 7 ? e.onDate.substring(0, 7) : '');
    if (isValidSavingMonthKey(m)) {
      sipEntriesByMonth.putIfAbsent(m, () => <LocalSavingEntry>[]).add(e);
    }
  }

  String? stripStart;
  for (final s in sipsList) {
    if (s.startsOn.length >= 7) {
      final m = s.startsOn.substring(0, 7);
      if (isValidSavingMonthKey(m) &&
          (stripStart == null || m.compareTo(stripStart) < 0)) {
        stripStart = m;
      }
    }
  }
  for (final m in sipEntriesByMonth.keys) {
    if (stripStart == null || m.compareTo(stripStart) < 0) {
      stripStart = m;
    }
  }
  if (stripStart == null) return null;

  String stripEnd;
  if (isReached) {
    String? latestSipMonth;
    for (final m in sipEntriesByMonth.keys) {
      if (latestSipMonth == null || m.compareTo(latestSipMonth) > 0) {
        latestSipMonth = m;
      }
    }
    final reachedMonth =
        (reachedOnDateKey != null && reachedOnDateKey.length >= 7)
            ? reachedOnDateKey.substring(0, 7)
            : null;
    stripEnd = latestSipMonth ??
        (reachedMonth != null && isValidSavingMonthKey(reachedMonth)
            ? reachedMonth
            : (goal.targetMonth != null &&
                    isValidSavingMonthKey(goal.targetMonth)
                ? goal.targetMonth!
                : todayMonth));
  } else {
    stripEnd = doneByMonthKey ??
        (goal.targetMonth != null && isValidSavingMonthKey(goal.targetMonth)
            ? goal.targetMonth!
            : todayMonth);
  }
  if (stripEnd.compareTo(stripStart) < 0) {
    stripEnd = stripStart;
  }

  final span = commitmentMonthDifference(stripStart, stripEnd);
  final circles = <V3GoalMonthCircle>[];
  var putInCount = 0;
  var missedCount = 0;
  var assignedNow = false;
  String? firstOpenMonthKey;

  for (var i = 0; i <= span; i++) {
    final mKey = addCommitmentMonths(stripStart, i);
    final parsed = parseCommitmentMonthKey(mKey);
    final upperLabel = shortSpendMonthName(parsed.month).toUpperCase();
    final monthSipEntries =
        sipEntriesByMonth[mKey] ?? const <LocalSavingEntry>[];

    var anyScheduled = false;
    var allPutIn = true;
    var anyPutIn = false;
    var anySkipped = false;
    var anyMissed = false;
    var monthPutInPaise = 0;

    for (final s in sipsList) {
      final ev = _evaluateSipMonthState(
        sip: s,
        month: mKey,
        todayKey: todayKey,
        paymentByKey: paymentByKey,
        sipEntryByKey: sipEntryByKey,
        goalSipEntriesInMonth: monthSipEntries,
      );
      if (!ev.isScheduled) continue;
      anyScheduled = true;
      monthPutInPaise += ev.putInPaise;
      if (ev.isPutIn) {
        anyPutIn = true;
      } else {
        allPutIn = false;
      }
      if (ev.isSkipped) anySkipped = true;
      if (ev.isMissed) anyMissed = true;
    }

    GoalMonthCircleState state;
    if (anyScheduled && allPutIn && anyPutIn) {
      state = GoalMonthCircleState.putIn;
      putInCount += 1;
    } else if (anyMissed || anySkipped || (!anyPutIn && mKey.compareTo(todayMonth) < 0 && !isReached)) {
      state = GoalMonthCircleState.missed;
      missedCount += 1;
    } else if (isReached) {
      // Reached early via one-time saving or larger instalment:
      if (anyPutIn) {
        state = GoalMonthCircleState.putIn;
        putInCount += 1;
      } else {
        continue;
      }
    } else if (!assignedNow) {
      state = GoalMonthCircleState.now;
      assignedNow = true;
      firstOpenMonthKey = mKey;
    } else {
      state = GoalMonthCircleState.ahead;
    }

    circles.add(
      V3GoalMonthCircle(
        monthKey: mKey,
        shortUpperLabel: upperLabel,
        state: state,
        isSkipped: anySkipped,
        putInPaise: monthPutInPaise,
      ),
    );
  }

  final totalCount = circles.length;
  final countLabel = '$putInCount of $totalCount in';

  String? reachedSummary;
  if (isReached && circles.isNotEmpty) {
    final allIn = missedCount == 0 && putInCount == totalCount;
    final lastCircle = circles.last;
    final lastParsed = parseCommitmentMonthKey(lastCircle.monthKey);
    final lastFullMonth = fullSpendMonthName(lastParsed.month);
    if (allIn &&
        everyMonthPaise > 0 &&
        lastCircle.putInPaise > 0 &&
        lastCircle.putInPaise < everyMonthPaise) {
      final lastAmtStr =
          '₹${formatCoveAmount(lastCircle.putInAmount, compact: false)}';
      reachedSummary = 'Every month in. $lastFullMonth needed just $lastAmtStr.';
    } else if (allIn) {
      reachedSummary = 'Every month in.';
    }
  }

  V3GoalFinishSoonerSuggestion? sooner;
  if (!isReached &&
      catchUp == null &&
      everyMonthPaise > 0 &&
      instalmentsLeft != null &&
      instalmentsLeft >= 2 &&
      firstOpenMonthKey != null) {
    sooner = computeGoalFinishSoonerSuggestion(
      leftToPutInPaise: leftToPutInPaise,
      currentMonthlySipPaise: everyMonthPaise,
      instalmentsLeft: instalmentsLeft,
      nextOpenSipMonthKey: firstOpenMonthKey,
    );
  }

  final footer = isReached
      ? reachedSummary
      : (catchUp != null ? catchUp.line : sooner?.line);

  return V3GoalMonthStrip(
    circles: circles,
    putInCount: putInCount,
    missedCount: missedCount,
    totalCount: totalCount,
    countLabel: countLabel,
    soonerSuggestion: sooner,
    catchUp: catchUp,
    reachedSummaryLine: reachedSummary,
    footerLine: footer,
  );
}

/// Computes [V3GoalMaths] for a single [goal] (`V3.6b` items 4, 5 & 7).
V3GoalMaths computeGoalMaths({
  required LocalSavingGoal goal,
  required Iterable<LocalSavingEntry> entries,
  required Iterable<ResolvedSavingSip> sips,
  required Iterable<LocalCommitmentPayment> payments,
  required DateTime now,
  String? localPhotoPath,
}) {
  final todayLocal = DateTime(now.year, now.month, now.day);
  final todayKey = formatSavingDateKey(todayLocal);
  final todayMonth = formatSavingMonthKey(todayLocal);

  final goalEntries = entries
      .where((e) => e.goalRef == goal.id && e.onDate.compareTo(todayKey) <= 0)
      .toList(growable: false);
  final goalSips =
      sips.where((s) => s.goalRef == goal.id).toList(growable: false);
  final activeGoalSips =
      goalSips.where((s) => s.isActive).toList(growable: false);

  var grossPaise = 0;
  var usedPaise = 0;
  for (final e in goalEntries) {
    final p = savingAmountInPaise(e.amount);
    if (p >= 0) {
      grossPaise += p;
    } else {
      usedPaise += -p;
    }
  }
  final netPaise = math.max(0, grossPaise - usedPaise);
  final targetPaise = math.max(0, savingAmountInPaise(goal.targetAmount));
  final effectivePutPaise = goal.usedOn != null ? grossPaise : netPaise;
  final leftPaise = math.max(0, targetPaise - effectivePutPaise);
  final pct = targetPaise > 0
      ? math.min(
          100,
          _roundSignedHalfUp((effectivePutPaise / targetPaise) * 100.0),
        )
      : 0;

  // Determine whether the goal is reached and the exact date it was reached:
  final isReached =
      (targetPaise > 0 && effectivePutPaise >= targetPaise) ||
          (goal.reachedOn != null && leftPaise == 0);
  String? reachedOnDateKey;
  if (isReached) {
    final chronological = goalEntries
        .where((e) => e.source != SavingEntrySource.used.wireValue)
        .toList(growable: false)
      ..sort((a, b) {
        final cmpDate = a.onDate.compareTo(b.onDate);
        if (cmpDate != 0) return cmpDate;
        final cmpCreated = a.createdAt.compareTo(b.createdAt);
        if (cmpCreated != 0) return cmpCreated;
        return a.id.compareTo(b.id);
      });
    var running = 0;
    for (final e in chronological) {
      running += savingAmountInPaise(e.amount);
      if (targetPaise > 0 && running >= targetPaise) {
        reachedOnDateKey = e.onDate;
        break;
      }
    }
    reachedOnDateKey ??=
        (goal.reachedOn != null && isValidSavingDateKey(goal.reachedOn))
            ? goal.reachedOn
            : null;
  }

  // Monthly SIP amount for this goal ("every month"):
  var everyMonthPaise = 0;
  String? earliestUnstartedDate;
  var anyStartedActiveSip = false;
  for (final s in activeGoalSips) {
    final cycleMonths =
        parseCommitmentCycleMonths(s.subscription.billingCycle);
    everyMonthPaise += cycleMonths > 1
        ? _roundSignedHalfUp(s.amountPaise / cycleMonths)
        : s.amountPaise;
    if (s.startsOn.compareTo(todayKey) <= 0) {
      anyStartedActiveSip = true;
    } else if (earliestUnstartedDate == null ||
        s.startsOn.compareTo(earliestUnstartedDate) < 0) {
      earliestUnstartedDate = s.startsOn;
    }
  }
  final unstartedFirstSipDateKey =
      (!anyStartedActiveSip && earliestUnstartedDate != null)
          ? earliestUnstartedDate
          : null;

  // Evaluate past/current SIP months to detect missed/skipped ("behind") & next open month:
  final paymentByKey = <String, LocalCommitmentPayment>{
    for (final p in payments) '${p.subscriptionId}|${p.dueOn}': p,
  };
  final sipEntryByKey = <String, LocalSavingEntry>{
    for (final e in goalEntries)
      if (e.subscriptionRef != null && e.dueOn != null)
        '${e.subscriptionRef}|${e.dueOn}': e,
  };
  final sipEntriesByMonth = <String, List<LocalSavingEntry>>{};
  for (final e in goalEntries) {
    if (e.source != SavingEntrySource.sip.wireValue) continue;
    final m = (e.dueOn != null && e.dueOn!.length >= 7)
        ? e.dueOn!.substring(0, 7)
        : (e.onDate.length >= 7 ? e.onDate.substring(0, 7) : '');
    if (isValidSavingMonthKey(m)) {
      sipEntriesByMonth.putIfAbsent(m, () => <LocalSavingEntry>[]).add(e);
    }
  }

  var rawMissedOrSkippedMonths = 0;
  var rawMissedArrearsPaise = 0;
  var extraSipSurplusPaise = 0;
  var currentMonthHasOpenUpcomingSip = false;
  var currentMonthPutIn = false;

  if (activeGoalSips.isNotEmpty) {
    String? earliestStartMonth;
    for (final s in activeGoalSips) {
      if (s.startsOn.length >= 7) {
        final sm = s.startsOn.substring(0, 7);
        if (isValidSavingMonthKey(sm) &&
            (earliestStartMonth == null ||
                sm.compareTo(earliestStartMonth) < 0)) {
          earliestStartMonth = sm;
        }
      }
    }
    if (earliestStartMonth != null &&
        earliestStartMonth.compareTo(todayMonth) <= 0) {
      final span = commitmentMonthDifference(earliestStartMonth, todayMonth);
      for (var i = 0; i <= span; i++) {
        final mKey = addCommitmentMonths(earliestStartMonth, i);
        final mEntries =
            sipEntriesByMonth[mKey] ?? const <LocalSavingEntry>[];
        var mMissed = false;
        var mPutIn = false;
        var mOpenUpcoming = false;
        for (final s in activeGoalSips) {
          final ev = _evaluateSipMonthState(
            sip: s,
            month: mKey,
            todayKey: todayKey,
            paymentByKey: paymentByKey,
            sipEntryByKey: sipEntryByKey,
            goalSipEntriesInMonth: mEntries,
          );
          if (!ev.isScheduled) continue;
          if (ev.isPutIn) {
            mPutIn = true;
            if (ev.putInPaise > s.amountPaise) {
              extraSipSurplusPaise += ev.putInPaise - s.amountPaise;
            }
          } else if (ev.isMissed || ev.isSkipped) {
            mMissed = true;
            rawMissedArrearsPaise += s.amountPaise;
          } else if (mKey == todayMonth) {
            mOpenUpcoming = true;
          }
        }
        if (mMissed && !mPutIn) {
          rawMissedOrSkippedMonths += 1;
        }
        if (mKey == todayMonth) {
          currentMonthHasOpenUpcomingSip = mOpenUpcoming;
          currentMonthPutIn = mPutIn && !mOpenUpcoming && !mMissed;
        }
      }
    }
  }

  // Offset missed/skipped arrears with any catch-up surplus paid in subsequent months:
  final uncaughtArrearsPaise =
      math.max(0, rawMissedArrearsPaise - extraSipSurplusPaise);
  final behindCount = (!isReached &&
          everyMonthPaise > 0 &&
          rawMissedOrSkippedMonths > 0 &&
          uncaughtArrearsPaise > 0)
      ? math.min(
          rawMissedOrSkippedMonths,
          (uncaughtArrearsPaise + everyMonthPaise - 1) ~/ everyMonthPaise,
        )
      : 0;

  int? instalmentsLeft;
  int? monthsLeft;
  String? doneByMonthKey;
  String? nextOpenSipMonthKey;

  if (isReached) {
    instalmentsLeft = 0;
    monthsLeft = 0;
    doneByMonthKey = (reachedOnDateKey != null && reachedOnDateKey.length >= 7)
        ? reachedOnDateKey.substring(0, 7)
        : goal.targetMonth;
  } else if (everyMonthPaise > 0) {
    instalmentsLeft = (leftPaise + everyMonthPaise - 1) ~/ everyMonthPaise;
    if (unstartedFirstSipDateKey != null &&
        unstartedFirstSipDateKey.length >= 7) {
      nextOpenSipMonthKey = unstartedFirstSipDateKey.substring(0, 7);
    } else if (currentMonthHasOpenUpcomingSip) {
      nextOpenSipMonthKey = todayMonth;
    } else {
      nextOpenSipMonthKey = addCommitmentMonths(todayMonth, 1);
    }
    doneByMonthKey = addCommitmentMonths(
      nextOpenSipMonthKey,
      math.max(0, instalmentsLeft - 1),
    );
    if (nextOpenSipMonthKey.compareTo(todayMonth) > 0 &&
        unstartedFirstSipDateKey != null) {
      monthsLeft = instalmentsLeft;
    } else {
      monthsLeft = commitmentMonthDifference(todayMonth, doneByMonthKey) +
          (currentMonthPutIn ? 0 : 1);
    }
  } else if (goal.targetMonth != null &&
      isValidSavingMonthKey(goal.targetMonth)) {
    doneByMonthKey = goal.targetMonth;
    final diff = commitmentMonthDifference(todayMonth, goal.targetMonth!);
    monthsLeft = math.max(0, diff);
  }

  // Catch-up calculation (`"Put in ₹8,000 in November to catch up. Done by Jan again."`):
  V3GoalCatchUp? catchUp;
  if (behindCount > 0 &&
      everyMonthPaise > 0 &&
      nextOpenSipMonthKey != null &&
      leftPaise > 0) {
    final catchUpPaise = math.min(
      leftPaise,
      everyMonthPaise + uncaughtArrearsPaise,
    );
    final remAfterCatchUp = math.max(0, leftPaise - catchUpPaise);
    final extraMonthsAfter = remAfterCatchUp > 0
        ? (remAfterCatchUp + everyMonthPaise - 1) ~/ everyMonthPaise
        : 0;
    final restoredDoneMonth = addCommitmentMonths(
      nextOpenSipMonthKey,
      extraMonthsAfter,
    );
    final parsedCatchMonth = parseCommitmentMonthKey(nextOpenSipMonthKey);
    final inMonthFull = fullSpendMonthName(parsedCatchMonth.month);
    final parsedRestored = parseCommitmentMonthKey(restoredDoneMonth);
    final restoredShort = shortSpendMonthName(parsedRestored.month);
    final catchAmtFormatted =
        '₹${formatCoveAmount(paiseToSavingRupees(catchUpPaise), compact: false)}';
    catchUp = V3GoalCatchUp(
      amountPaise: catchUpPaise,
      inMonthKey: nextOpenSipMonthKey,
      inMonthFullName: inMonthFull,
      restoredDoneByMonthKey: restoredDoneMonth,
      restoredMonthShortName: restoredShort,
      line:
          'Put in $catchAmtFormatted in $inMonthFull to catch up. Done by $restoredShort again.',
    );
  }

  final positiveGoalEntries = goalEntries
      .where((e) => savingAmountInPaise(e.amount) > 0)
      .toList(growable: false);
  final whoPutIn = computeWhoPutInBreakdown(entries: positiveGoalEntries);

  final strip = computeGoalMonthStrip(
    goal: goal,
    goalSips: goalSips,
    goalEntries: goalEntries,
    payments: payments,
    now: todayLocal,
    isReached: isReached,
    reachedOnDateKey: reachedOnDateKey,
    leftToPutInPaise: leftPaise,
    everyMonthPaise: everyMonthPaise,
    instalmentsLeft: instalmentsLeft,
    doneByMonthKey: doneByMonthKey,
    catchUp: catchUp,
  );

  return V3GoalMaths(
    goal: goal,
    grossPutInPaise: grossPaise,
    usedPaise: usedPaise,
    netPutInPaise: netPaise,
    putInPaise: effectivePutPaise,
    targetPaise: targetPaise,
    leftToPutInPaise: leftPaise,
    percentThere: pct,
    everyMonthPaise: everyMonthPaise,
    instalmentsLeft: instalmentsLeft,
    monthsLeft: monthsLeft,
    doneByMonthKey: doneByMonthKey,
    behindCount: behindCount,
    unstartedFirstSipDateKey: unstartedFirstSipDateKey,
    isReached: isReached,
    reachedOnDateKey: reachedOnDateKey,
    catchUp: catchUp,
    monthStrip: strip,
    whoPutIn: whoPutIn,
    linkedSips: goalSips,
    entries: goalEntries,
    localPhotoPath: localPhotoPath,
  );
}

/// Computes [V3GoalMaths] across all [goals].
List<V3GoalMaths> computeAllGoalsMaths({
  required Iterable<LocalSavingGoal> goals,
  required Iterable<LocalSavingEntry> entries,
  required Iterable<ResolvedSavingSip> sips,
  required Iterable<LocalCommitmentPayment> payments,
  required DateTime now,
  Map<String, String> localPhotoPathsByGoalId = const <String, String>{},
  bool includeClosed = true,
}) {
  final result = <V3GoalMaths>[];
  for (final g in goals) {
    if (!includeClosed && g.closedAt != null) continue;
    result.add(
      computeGoalMaths(
        goal: g,
        entries: entries,
        sips: sips,
        payments: payments,
        now: now,
        localPhotoPath: localPhotoPathsByGoalId[g.id],
      ),
    );
  }
  return List<V3GoalMaths>.unmodifiable(result);
}

/// Live calculator for the `"New goal"` sheet (`V3.6b` item 4; Figma `486:25831`:
/// `"Put in every month ₹21,429, each ₹10,715, 14 months, from November. Done by Dec 2027."`).
@immutable
class V3NewGoalHelper {
  static const String noDateHelperLine =
      'No date? Leave it, and Cove just counts what goes in.';

  final int targetPaise;
  final int alreadySavedPaise;
  final int remainingToSavePaise;
  final String? targetMonthKey;
  final SavingPutInBy putInBy;
  final int? months;
  final String? startMonthKey;
  final String? fromMonthFullName;
  final String? doneByLabel;
  final int? everyMonthPaise;
  final int? eachPaise;

  /// `"14 months, from November. Done by Dec 2027."` (`486:25831`), or
  /// [noDateHelperLine] when `targetMonthKey == null`.
  final String subline;

  /// Full combined summary (`"Put in every month ₹21,429, each ₹10,715, 14 months, from November. Done by Dec 2027."`).
  final String summaryLine;

  const V3NewGoalHelper({
    required this.targetPaise,
    required this.alreadySavedPaise,
    required this.remainingToSavePaise,
    required this.targetMonthKey,
    required this.putInBy,
    required this.months,
    required this.startMonthKey,
    required this.fromMonthFullName,
    required this.doneByLabel,
    required this.everyMonthPaise,
    required this.eachPaise,
    required this.subline,
    required this.summaryLine,
  });

  bool get hasTargetDate => targetMonthKey != null && months != null;
  double? get everyMonth =>
      everyMonthPaise != null ? paiseToSavingRupees(everyMonthPaise!) : null;
  double? get each =>
      eachPaise != null ? paiseToSavingRupees(eachPaise!) : null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3NewGoalHelper &&
          targetPaise == other.targetPaise &&
          alreadySavedPaise == other.alreadySavedPaise &&
          remainingToSavePaise == other.remainingToSavePaise &&
          targetMonthKey == other.targetMonthKey &&
          putInBy == other.putInBy &&
          months == other.months &&
          startMonthKey == other.startMonthKey &&
          everyMonthPaise == other.everyMonthPaise &&
          eachPaise == other.eachPaise &&
          subline == other.subline &&
          summaryLine == other.summaryLine;

  @override
  int get hashCode => Object.hash(
        targetPaise,
        alreadySavedPaise,
        remainingToSavePaise,
        targetMonthKey,
        putInBy,
        months,
        startMonthKey,
        everyMonthPaise,
        eachPaise,
        subline,
      );
}

/// Computes [V3NewGoalHelper] (`V3.6b` item 4 & `486:25831`).
V3NewGoalHelper computeNewGoalHelper({
  required num targetAmount,
  required String? targetMonth,
  required SavingPutInBy putInBy,
  required DateTime now,
  num alreadySavedAmount = 0,
}) {
  final targetPaise = math.max(0, savingAmountInPaise(targetAmount));
  final savedPaise = math.max(0, savingAmountInPaise(alreadySavedAmount));
  final remainingPaise = math.max(0, targetPaise - savedPaise);

  final cleanTargetMonth = targetMonth?.trim();
  if (cleanTargetMonth == null || cleanTargetMonth.isEmpty) {
    return V3NewGoalHelper(
      targetPaise: targetPaise,
      alreadySavedPaise: savedPaise,
      remainingToSavePaise: remainingPaise,
      targetMonthKey: null,
      putInBy: putInBy,
      months: null,
      startMonthKey: null,
      fromMonthFullName: null,
      doneByLabel: null,
      everyMonthPaise: null,
      eachPaise: null,
      subline: V3NewGoalHelper.noDateHelperLine,
      summaryLine: V3NewGoalHelper.noDateHelperLine,
    );
  }

  validateSavingMonthKey(cleanTargetMonth, fieldName: 'targetMonth');
  final todayMonth =
      formatSavingMonthKey(DateTime(now.year, now.month, now.day));
  final rawDiff = commitmentMonthDifference(todayMonth, cleanTargetMonth);
  final months = math.max(1, rawDiff);
  final startMonthKey =
      rawDiff >= 1 ? addCommitmentMonths(todayMonth, 1) : todayMonth;
  final parsedStart = parseCommitmentMonthKey(startMonthKey);
  final fromMonthName = fullSpendMonthName(parsedStart.month);
  final doneBy = formatSavingMonthFullYear(cleanTargetMonth);

  // Match `money.js:471` & `486:25831`: whole-rupee `ceil(remaining / months)`,
  // and `ceil(everyMonth / 2)` for `EACH` (`300000 / 14 = 21429`, `each = 10715`).
  final remRupees = (remainingPaise + 99) ~/ 100;
  final everyMonthRupees =
      remRupees > 0 ? ((remRupees + months - 1) ~/ months) : 0;
  final everyMonthPaise = everyMonthRupees * 100;
  final eachRupees = putInBy == SavingPutInBy.both
      ? ((everyMonthRupees + 1) ~/ 2)
      : null;
  final eachPaise = eachRupees != null ? eachRupees * 100 : null;

  final monthsWord = months == 1 ? 'month' : 'months';
  final subline = '$months $monthsWord, from $fromMonthName. Done by $doneBy.';
  final everyMonthStr =
      '₹${formatCoveAmount(everyMonthRupees.toDouble(), compact: false)}';
  final eachPart = eachRupees != null
      ? ', each ₹${formatCoveAmount(eachRupees.toDouble(), compact: false)}'
      : '';
  final summaryLine =
      'Put in every month $everyMonthStr$eachPart, $subline';

  return V3NewGoalHelper(
    targetPaise: targetPaise,
    alreadySavedPaise: savedPaise,
    remainingToSavePaise: remainingPaise,
    targetMonthKey: cleanTargetMonth,
    putInBy: putInBy,
    months: months,
    startMonthKey: startMonthKey,
    fromMonthFullName: fromMonthName,
    doneByLabel: doneBy,
    everyMonthPaise: everyMonthPaise,
    eachPaise: eachPaise,
    subline: subline,
    summaryLine: summaryLine,
  );
}

// =============================================================================
// 6. EMERGENCY FUND & MONTHLY ESSENTIALS (`V3.6b` item 6; `486:24091`, `486:26244`)
// =============================================================================

/// How the Groceries component of monthly essentials was resolved (`V3.6b` item 6).
enum GroceriesEssentialSource {
  /// Positive Groceries category budget from `MonthBudget`.
  budget,

  /// Three-month average of Groceries day-to-day spends when no Groceries budget is set.
  threeMonthAverage,

  /// Neither a Groceries budget nor any Groceries spends exist (`₹0`).
  none,
}

/// Breakdown of one month of household essentials (`bills + EMIs + groceries`,
/// `03-rules-and-maths.md` line 89 & `V3.6b` item 6).
@immutable
class V3MonthlyEssentials {
  final int billsPerMonthPaise;
  final int emisPerMonthPaise;
  final int groceriesPerMonthPaise;
  final GroceriesEssentialSource groceriesSource;
  final int totalPerMonthPaise;

  const V3MonthlyEssentials({
    required this.billsPerMonthPaise,
    required this.emisPerMonthPaise,
    required this.groceriesPerMonthPaise,
    required this.groceriesSource,
    required this.totalPerMonthPaise,
  });

  double get billsPerMonth => paiseToSavingRupees(billsPerMonthPaise);
  double get emisPerMonth => paiseToSavingRupees(emisPerMonthPaise);
  double get groceriesPerMonth => paiseToSavingRupees(groceriesPerMonthPaise);
  double get totalPerMonth => paiseToSavingRupees(totalPerMonthPaise);

  /// `"Sized for you"` 3-month emergency fund target (`3 × essentials`, in paise).
  int get sizedForYouThreeMonthsPaise => totalPerMonthPaise * 3;
  double get sizedForYouThreeMonths =>
      paiseToSavingRupees(sizedForYouThreeMonthsPaise);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3MonthlyEssentials &&
          billsPerMonthPaise == other.billsPerMonthPaise &&
          emisPerMonthPaise == other.emisPerMonthPaise &&
          groceriesPerMonthPaise == other.groceriesPerMonthPaise &&
          groceriesSource == other.groceriesSource &&
          totalPerMonthPaise == other.totalPerMonthPaise;

  @override
  int get hashCode => Object.hash(
        billsPerMonthPaise,
        emisPerMonthPaise,
        groceriesPerMonthPaise,
        groceriesSource,
        totalPerMonthPaise,
      );
}

double? _extractGroceriesCategoryBudget(MonthBudget? budget) {
  if (budget == null || budget.categories.isEmpty) return null;
  for (final entry in budget.categories.entries) {
    if (resolveV3SpendCategory(entry.key) == V3SpendCategory.groceries &&
        entry.value > 0) {
      return entry.value;
    }
  }
  return null;
}

/// Computes [V3MonthlyEssentials] (`bills + EMIs + Groceries budget`, falling
/// back to the 3-month average of Groceries day-to-day spends across the three
/// preceding calendar months `[M-3, M-2, M-1]` when no Groceries category budget
/// is set; if the home has zero spends in `[M-3..M-1]`, falls back to Groceries
/// spends in `M`).
V3MonthlyEssentials computeMonthlyEssentials({
  required double billsPerMonth,
  required double emisPerMonth,
  required MonthBudget? monthBudget,
  required Iterable<LocalExpense> allDayToDaySpends,
  required DateTime now,
  Duration? timeZoneOffset,
}) {
  final billsPaise = math.max(0, savingAmountInPaise(billsPerMonth));
  final emisPaise = math.max(0, savingAmountInPaise(emisPerMonth));

  final groceriesBudget = _extractGroceriesCategoryBudget(monthBudget);
  int groceriesPaise = 0;
  GroceriesEssentialSource source = GroceriesEssentialSource.none;

  if (groceriesBudget != null && savingAmountInPaise(groceriesBudget) > 0) {
    groceriesPaise = savingAmountInPaise(groceriesBudget);
    source = GroceriesEssentialSource.budget;
  } else {
    final zonedNow =
        (timeZoneOffset != null && now.isUtc) ? now.add(timeZoneOffset) : now;
    final currentMonth = formatSavingMonthKey(
      DateTime(zonedNow.year, zonedNow.month, zonedNow.day),
    );
    final priorMonths = <String>[
      addCommitmentMonths(currentMonth, -3),
      addCommitmentMonths(currentMonth, -2),
      addCommitmentMonths(currentMonth, -1),
    ];

    var anyPriorHouseholdSpend = false;
    var priorGroceriesSumPaise = 0;
    for (final m in priorMonths) {
      final mSpends = filterMonthDayToDaySpends(
        expenses: allDayToDaySpends,
        month: m,
        now: now,
        timeZoneOffset: timeZoneOffset,
      );
      if (mSpends.isNotEmpty) {
        anyPriorHouseholdSpend = true;
      }
      for (final s in mSpends) {
        if (resolveV3SpendCategory(s.category) == V3SpendCategory.groceries) {
          priorGroceriesSumPaise += math.max(0, savingAmountInPaise(s.amount));
        }
      }
    }

    if (anyPriorHouseholdSpend) {
      groceriesPaise = _roundSignedHalfUp(priorGroceriesSumPaise / 3.0);
      source = groceriesPaise > 0
          ? GroceriesEssentialSource.threeMonthAverage
          : GroceriesEssentialSource.none;
    } else {
      final curSpends = filterMonthDayToDaySpends(
        expenses: allDayToDaySpends,
        month: currentMonth,
        now: now,
        timeZoneOffset: timeZoneOffset,
      );
      var curGroceriesPaise = 0;
      for (final s in curSpends) {
        if (resolveV3SpendCategory(s.category) == V3SpendCategory.groceries) {
          curGroceriesPaise += math.max(0, savingAmountInPaise(s.amount));
        }
      }
      if (curGroceriesPaise > 0) {
        groceriesPaise = _roundSignedHalfUp(curGroceriesPaise / 3.0);
        source = GroceriesEssentialSource.threeMonthAverage;
      }
    }
  }

  final totalPaise = billsPaise + emisPaise + groceriesPaise;
  return V3MonthlyEssentials(
    billsPerMonthPaise: billsPaise,
    emisPerMonthPaise: emisPaise,
    groceriesPerMonthPaise: groceriesPaise,
    groceriesSource: source,
    totalPerMonthPaise: totalPaise,
  );
}

String _approximateMonthsWord(double months) {
  final rounded = (months + 0.5).floor();
  return switch (rounded) {
    <= 0 => 'less than one',
    1 => 'one',
    2 => 'two',
    3 => 'three',
    _ => '$rounded',
  };
}

/// Worked-out Emergency fund block (`V3.6b` item 6; Figma `486:24091`,
/// `486:23678`, `486:26244`).
///
/// Pure read model — never modifies the goal's `targetAmount`. Changing the
/// goal happens exclusively when the user taps `"Raise the goal to ..."` via
/// `SavingsRepository.raiseEmergencyFundGoal`.
@immutable
class V3EmergencyFundSummary {
  final LocalSavingGoal goal;
  final V3MonthlyEssentials essentials;
  final int savedPaise;
  final int goalTargetPaise;

  /// `3 × essentials.totalPerMonthPaise` (`₹8,91,651` -> `"₹8.92L"` on `486:24091`).
  final int sizedForYouPaise;

  /// `savedPaise / essentials.totalPerMonthPaise` (`0.6056` on `486:24091`).
  final double coverageMonths;

  /// `"covers 3 weeks"` (under 2 months) or `"covers 2.5 months"` (from 2 months),
  /// per `PROMPTS-V3-PHASE6.md` Decision #6.
  final String? coverageLabel;

  /// `true` when `essentials > 0` and `goalTargetPaise < sizedForYouPaise`.
  final bool shouldSuggestRaise;

  /// `"Three months of rent, bills, EMIs and groceries is ₹8.92L for you two. Your ₹3L goal covers about one."`
  final String? explanationLine;

  /// `"Raise the goal to ₹8.92L"` (`486:24091`).
  final String raiseButtonLabel;

  /// `"Raise it to ₹8.92L"` (`486:26244` fund-full celebration).
  final String celebrationRaiseButtonLabel;

  /// `"Keep ₹3L"` (`486:24091` & `486:26244`).
  final String keepButtonLabel;

  /// `"About a month of rent, bills, EMIs and groceries."` (`486:26244` subtitle).
  final String? fundFullAboutCoverageLine;

  const V3EmergencyFundSummary({
    required this.goal,
    required this.essentials,
    required this.savedPaise,
    required this.goalTargetPaise,
    required this.sizedForYouPaise,
    required this.coverageMonths,
    required this.coverageLabel,
    required this.shouldSuggestRaise,
    required this.explanationLine,
    required this.raiseButtonLabel,
    required this.celebrationRaiseButtonLabel,
    required this.keepButtonLabel,
    required this.fundFullAboutCoverageLine,
  });

  bool get hasEssentials => essentials.totalPerMonthPaise > 0;
  double get savedAmount => paiseToSavingRupees(savedPaise);
  double get goalTarget => paiseToSavingRupees(goalTargetPaise);
  double get sizedForYou => paiseToSavingRupees(sizedForYouPaise);

  /// Bar fill fraction (`saved / max(sizedForYou, goalTarget)`).
  double get barFillFraction {
    final denom = math.max(sizedForYouPaise, goalTargetPaise);
    if (denom <= 0) return 0.0;
    return (savedPaise / denom).clamp(0.0, 1.0);
  }

  /// Position of the current goal mark (`Goal ₹3L`) on the `0 .. 3 months ₹8.92L` bar.
  double? get goalMarkFraction {
    final denom = math.max(sizedForYouPaise, goalTargetPaise);
    if (denom <= 0 || !shouldSuggestRaise) return null;
    return (goalTargetPaise / denom).clamp(0.0, 1.0);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3EmergencyFundSummary &&
          goal == other.goal &&
          essentials == other.essentials &&
          savedPaise == other.savedPaise &&
          goalTargetPaise == other.goalTargetPaise &&
          sizedForYouPaise == other.sizedForYouPaise &&
          coverageLabel == other.coverageLabel &&
          shouldSuggestRaise == other.shouldSuggestRaise &&
          explanationLine == other.explanationLine &&
          raiseButtonLabel == other.raiseButtonLabel &&
          keepButtonLabel == other.keepButtonLabel;

  @override
  int get hashCode => Object.hash(
        goal,
        essentials,
        savedPaise,
        goalTargetPaise,
        sizedForYouPaise,
        coverageLabel,
        shouldSuggestRaise,
      );
}

/// Formats emergency-fund coverage (`PROMPTS-V3-PHASE6.md` Decision #6:
/// *"shown in weeks under two months and in months after that"*).
String? formatEmergencyCoverageLabel({
  required int savedPaise,
  required int essentialsPerMonthPaise,
}) {
  if (essentialsPerMonthPaise <= 0) return null;
  if (savedPaise <= 0) return 'covers 0 weeks';
  final months = savedPaise / essentialsPerMonthPaise;
  if (months < 2.0 - 1e-9) {
    final weeks = math.max(1, _roundSignedHalfUp(months * 30.0 / 7.0));
    return 'covers $weeks ${weeks == 1 ? 'week' : 'weeks'}';
  }
  final tenths = (months * 10.0 + 0.5 + 1e-11).floor();
  final whole = tenths ~/ 10;
  final frac = tenths % 10;
  final numStr = frac == 0 ? '$whole' : '$whole.$frac';
  return 'covers $numStr ${tenths == 10 ? 'month' : 'months'}';
}

/// Computes [V3EmergencyFundSummary] for the household's emergency fund goal
/// (`isEmergencyFund == true` and `closedAt == null`), or returns `null` when
/// no open emergency fund goal exists (`V3.6b` item 6 & `V3.6d` item 3).
V3EmergencyFundSummary? computeEmergencyFundSummary({
  required Iterable<LocalSavingGoal> goals,
  required Iterable<LocalSavingEntry> entries,
  required V3MonthlyEssentials essentials,
  required DateTime now,
  bool hasPartner = true,
}) {
  LocalSavingGoal? efGoal;
  for (final g in goals) {
    if (g.isEmergencyFund && g.closedAt == null) {
      efGoal = g;
      break;
    }
  }
  if (efGoal == null) return null;

  final todayKey = formatSavingDateKey(DateTime(now.year, now.month, now.day));
  var grossPaise = 0;
  var usedPaise = 0;
  for (final e in entries) {
    if (e.goalRef != efGoal.id) continue;
    if (e.onDate.compareTo(todayKey) > 0) continue;
    final p = savingAmountInPaise(e.amount);
    if (p >= 0) {
      grossPaise += p;
    } else {
      usedPaise += -p;
    }
  }
  final savedPaise = math.max(0, grossPaise - usedPaise);
  final targetPaise = math.max(0, savingAmountInPaise(efGoal.targetAmount));
  final sizedPaise = essentials.sizedForYouThreeMonthsPaise;
  final essPaise = essentials.totalPerMonthPaise;

  final coverageMonths = essPaise > 0 ? savedPaise / essPaise : 0.0;
  final coverageLabel = formatEmergencyCoverageLabel(
    savedPaise: savedPaise,
    essentialsPerMonthPaise: essPaise,
  );

  final sizedShort =
      '₹${formatCoveAmount(paiseToSavingRupees(sizedPaise), compact: true)}';
  final targetShort =
      '₹${formatCoveAmount(paiseToSavingRupees(targetPaise), compact: true)}';
  final suggestRaise = essPaise > 0 && targetPaise < sizedPaise;

  String? explanationLine;
  String? aboutLine;
  if (essPaise > 0) {
    final targetMonths = targetPaise / essPaise;
    final approxWord = _approximateMonthsWord(targetMonths);
    final forWho = hasPartner ? ' for you two' : '';
    if (suggestRaise) {
      explanationLine =
          'Three months of rent, bills, EMIs and groceries is $sizedShort$forWho. '
          'Your $targetShort goal covers about $approxWord.';
    } else {
      explanationLine =
          'Three months of rent, bills, EMIs and groceries is $sizedShort$forWho.';
    }
    final savedMonths = savedPaise / essPaise;
    final roundedSavedMonths = (savedMonths + 0.5).floor();
    if (roundedSavedMonths <= 1) {
      aboutLine = 'About a month of rent, bills, EMIs and groceries.';
    } else {
      final word = _approximateMonthsWord(savedMonths);
      aboutLine = 'About $word months of rent, bills, EMIs and groceries.';
    }
  }

  return V3EmergencyFundSummary(
    goal: efGoal,
    essentials: essentials,
    savedPaise: savedPaise,
    goalTargetPaise: targetPaise,
    sizedForYouPaise: sizedPaise,
    coverageMonths: coverageMonths,
    coverageLabel: coverageLabel,
    shouldSuggestRaise: suggestRaise,
    explanationLine: explanationLine,
    raiseButtonLabel: 'Raise the goal to $sizedShort',
    celebrationRaiseButtonLabel: 'Raise it to $sizedShort',
    keepButtonLabel: 'Keep $targetShort',
    fundFullAboutCoverageLine: aboutLine,
  );
}

// =============================================================================
// 7. WHO PUT IT IN (`V3.6b` item 7)
// =============================================================================

/// Computes `Who put it in` (`You` vs `Ancy`, `'both'` split evenly in paise,
/// largest-remainder percentages summing to `100`) for a single goal (`goalId`),
/// counting positive contributions (`486:24808`: `You ₹7,500 · 19%`,
/// `Ancy ₹32,500 · 81%`).
V3WhoPutInBreakdown computeWhoPutInForGoal({
  required String goalId,
  required Iterable<LocalSavingEntry> entries,
  DateTime? now,
}) {
  final todayKey = now != null
      ? formatSavingDateKey(DateTime(now.year, now.month, now.day))
      : null;
  final positiveGoalEntries = entries.where((e) {
    if (e.goalRef != goalId) return false;
    if (todayKey != null && e.onDate.compareTo(todayKey) > 0) return false;
    return savingAmountInPaise(e.amount) > 0;
  });
  return computeWhoPutInBreakdown(entries: positiveGoalEntries);
}

/// Computes `Who put it in` across all of Savings (`486:23678` & `486:25090`:
/// `You ₹3,32,000 · 55%` / `Ancy ₹2,69,000 · 45%` on `21 Oct`, and
/// `You ₹3,39,500 · 55%` / `Ancy ₹2,76,500 · 45%` on `26 Oct`).
V3WhoPutInBreakdown computeWhoPutInForSavings({
  required Iterable<LocalSavingEntry> entries,
  DateTime? now,
}) =>
    computeWhoPutInBreakdown(entries: entries, now: now);

// =============================================================================
// 8. COMING UP, MATURING SAVINGS & HISTORY BY MONTH (`V3.6b` item 8)
// =============================================================================

/// Action affordance on a `"Coming up"` SIP row (`"Auto"` vs `"tick"`).
enum SavingComingUpAction {
  auto('Auto'),
  tick('tick');

  final String label;
  const SavingComingUpAction(this.label);
}

/// Enriched upcoming SIP row/card (`V3.6b` item 8; Figma `486:24091`,
/// `486:25090`, `486:24978`).
@immutable
class V3ComingUpSipItem {
  final ResolvedSavingSip sip;
  final String dueOn; // 'YYYY-MM-DD'
  final String monthKey; // 'YYYY-MM'
  final String formattedDate; // 'Sun 25 Oct', 'Wed 25 Nov'
  final int amountPaise;
  final String? goalId;
  final String? goalName;
  final String? kindKey;
  final String kindLabel;
  final SavingComingUpAction action;
  final bool isFirstInstalment;
  final bool isThisMonth;
  final bool isNextMonth;
  final bool isPutIn;
  final bool isSkipped;
  final bool isMissed;

  const V3ComingUpSipItem({
    required this.sip,
    required this.dueOn,
    required this.monthKey,
    required this.formattedDate,
    required this.amountPaise,
    required this.goalId,
    required this.goalName,
    required this.kindKey,
    required this.kindLabel,
    required this.action,
    required this.isFirstInstalment,
    required this.isThisMonth,
    required this.isNextMonth,
    required this.isPutIn,
    required this.isSkipped,
    required this.isMissed,
  });

  double get amount => paiseToSavingRupees(amountPaise);
  bool get isAuto => action == SavingComingUpAction.auto;
  bool get isTick => action == SavingComingUpAction.tick;

  /// Row title on Savings (`"₹4,000 for Amma & Appa’s gift"` on `486:24091`, or
  /// `"₹10,000 for Mutual funds"` when ungoaled).
  String get savingsRowTitle {
    final amtStr = '₹${formatCoveAmount(amount, compact: false)}';
    final target = (goalName != null && goalName!.trim().isNotEmpty)
        ? goalName!.trim()
        : (sip.name.trim().isNotEmpty ? sip.name.trim() : kindLabel);
    return '$amtStr for $target';
  }

  /// Row subtitle on Savings (`"Sun 25 Oct · Gold · Put it in, then tick it"` or
  /// `"Sun 25 Oct · Mutual funds"`).
  String get savingsRowSubtitle {
    final parts = <String>[formattedDate, kindLabel];
    if (isTick) {
      parts.add('Put it in, then tick it');
    }
    return parts.join(' · ');
  }

  /// Kind-page subtitle (`"Sun 25 Oct · Emergency fund · Auto"` or
  /// `"Wed 25 Nov · Goa trip · first one"`, `486:24978`).
  String get kindPageSubtitle {
    final parts = <String>[
      formattedDate,
      if (goalName != null && goalName!.trim().isNotEmpty) goalName!.trim(),
      isFirstInstalment ? 'first one' : (isAuto ? 'Auto' : 'By you'),
    ];
    return parts.join(' · ');
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3ComingUpSipItem &&
          sip == other.sip &&
          dueOn == other.dueOn &&
          amountPaise == other.amountPaise &&
          goalId == other.goalId &&
          goalName == other.goalName &&
          kindKey == other.kindKey &&
          kindLabel == other.kindLabel &&
          action == other.action &&
          isFirstInstalment == other.isFirstInstalment &&
          isPutIn == other.isPutIn &&
          isSkipped == other.isSkipped &&
          isMissed == other.isMissed;

  @override
  int get hashCode => Object.hash(
        sip,
        dueOn,
        amountPaise,
        goalId,
        kindKey,
        action,
        isFirstInstalment,
        isPutIn,
        isSkipped,
        isMissed,
      );
}

/// One-time or brought-in saving whose `maturesOn` falls inside a queried month
/// (`V3.6b` item 8).
@immutable
class V3MaturingSavingItem {
  final LocalSavingEntry entry;
  final ResolvedSavingKind kind;
  final String maturesOn; // 'YYYY-MM-DD'
  final String formattedMaturesDate; // 'Sun 12 Sep'
  final String? goalName;
  final int principalPaise;
  final int maturityWorthPaise;

  const V3MaturingSavingItem({
    required this.entry,
    required this.kind,
    required this.maturesOn,
    required this.formattedMaturesDate,
    required this.goalName,
    required this.principalPaise,
    required this.maturityWorthPaise,
  });

  double get principal => paiseToSavingRupees(principalPaise);
  double get maturityWorth => paiseToSavingRupees(maturityWorthPaise);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3MaturingSavingItem &&
          entry == other.entry &&
          kind == other.kind &&
          maturesOn == other.maturesOn &&
          goalName == other.goalName &&
          principalPaise == other.principalPaise &&
          maturityWorthPaise == other.maturityWorthPaise;

  @override
  int get hashCode => Object.hash(
        entry,
        kind,
        maturesOn,
        goalName,
        principalPaise,
        maturityWorthPaise,
      );
}

/// Computes all one-time / brought-in savings whose `maturesOn` date lies inside
/// `'YYYY-MM'` [month] (`V3.6b` item 8).
List<V3MaturingSavingItem> computeMaturingSavingsInMonth({
  required String month,
  required Iterable<LocalSavingEntry> entries,
  Iterable<LocalSavingKind> kindRows = const <LocalSavingKind>[],
  Iterable<LocalSavingGoal> goals = const <LocalSavingGoal>[],
}) {
  validateSavingMonthKey(month);
  final prefix = '$month-';
  final goalNameById = <String, String>{
    for (final g in goals) g.id: g.name,
  };

  final items = <V3MaturingSavingItem>[];
  for (final e in entries) {
    final mat = e.maturesOn?.trim();
    if (mat == null || !mat.startsWith(prefix)) continue;
    if (!isValidSavingDateKey(mat)) continue;
    final principalPaise = savingAmountInPaise(e.amount);
    if (principalPaise <= 0) continue;

    final resolvedKind = resolveSavingKindForKey(e.kindKey, kindRows);
    final matWorthPaise =
        (resolvedKind.isRateBased &&
                resolvedKind.ratePct != null &&
                resolvedKind.ratePct! > 0)
            ? computeRateCompoundedWorthPaise(
                entries: <LocalSavingEntry>[e],
                ratePct: resolvedKind.ratePct!,
                asOfDateKey: mat,
              )
            : principalPaise;

    items.add(
      V3MaturingSavingItem(
        entry: e,
        kind: resolvedKind,
        maturesOn: mat,
        formattedMaturesDate: formatSavingWeekdayDayMonth(mat),
        goalName: e.goalRef != null ? goalNameById[e.goalRef!] : null,
        principalPaise: principalPaise,
        maturityWorthPaise: matWorthPaise,
      ),
    );
  }

  items.sort((a, b) {
    final cmp = a.maturesOn.compareTo(b.maturesOn);
    if (cmp != 0) return cmp;
    return a.entry.id.compareTo(b.entry.id);
  });
  return List<V3MaturingSavingItem>.unmodifiable(items);
}

/// Complete `"Coming up"` summary for this month and next (`V3.6b` item 8;
/// Figma `486:24091` & `486:25090`).
@immutable
class V3ComingUpSummary {
  final String thisMonthKey;
  final String nextMonthKey;

  /// Open upcoming SIPs due on or after `today` in [thisMonthKey].
  final List<V3ComingUpSipItem> thisMonthItems;

  /// Missed manual (`by_you`) SIPs from [thisMonthKey] (`dueOn < today`,
  /// surfaced on the top missed-saving card).
  final List<V3ComingUpSipItem> missedThisMonthItems;

  /// Scheduled SIPs in [nextMonthKey].
  final List<V3ComingUpSipItem> nextMonthItems;

  /// Visible items for the Savings `"Coming up"` section:
  /// - When [thisMonthItems] is non-empty (`486:24091` on `21 Oct`): open items
  ///   this month plus any newly starting SIPs next month (`isFirstInstalment`).
  /// - When [thisMonthItems] is empty (`486:25090` on `26 Oct`, once October's
  ///   due date has passed): all [nextMonthItems] (`"Wed 25 Nov · ₹29,000"`).
  final List<V3ComingUpSipItem> displayItems;

  /// `true` when [thisMonthItems] is empty and [nextMonthItems] is shown as
  /// next month's swipe cards (`486:25090`).
  final bool isNextMonthCardMode;

  final int thisMonthOpenTotalPaise;
  final int nextMonthTotalPaise;

  /// Right-hand section header label in next-month card mode
  /// (`"Wed 25 Nov · ₹29,000"` on `486:25090`), or `null`.
  final String? nextMonthHeaderTotalLabel;

  /// Always-available formatted total for [nextMonthItems] (`"Wed 25 Nov · ₹29,000"`
  /// when all next-month SIPs share one date, else `"Nov · ₹29,000"`).
  final String? nextMonthSummaryLabel;

  final List<V3MaturingSavingItem> maturingThisMonth;
  final List<V3MaturingSavingItem> maturingNextMonth;

  V3ComingUpSummary({
    required this.thisMonthKey,
    required this.nextMonthKey,
    required List<V3ComingUpSipItem> thisMonthItems,
    required List<V3ComingUpSipItem> missedThisMonthItems,
    required List<V3ComingUpSipItem> nextMonthItems,
    required List<V3ComingUpSipItem> displayItems,
    required this.isNextMonthCardMode,
    required this.thisMonthOpenTotalPaise,
    required this.nextMonthTotalPaise,
    required this.nextMonthHeaderTotalLabel,
    required this.nextMonthSummaryLabel,
    required List<V3MaturingSavingItem> maturingThisMonth,
    required List<V3MaturingSavingItem> maturingNextMonth,
  })  : thisMonthItems = List<V3ComingUpSipItem>.unmodifiable(thisMonthItems),
        missedThisMonthItems =
            List<V3ComingUpSipItem>.unmodifiable(missedThisMonthItems),
        nextMonthItems = List<V3ComingUpSipItem>.unmodifiable(nextMonthItems),
        displayItems = List<V3ComingUpSipItem>.unmodifiable(displayItems),
        maturingThisMonth =
            List<V3MaturingSavingItem>.unmodifiable(maturingThisMonth),
        maturingNextMonth =
            List<V3MaturingSavingItem>.unmodifiable(maturingNextMonth);

  double get thisMonthOpenTotal => paiseToSavingRupees(thisMonthOpenTotalPaise);
  double get nextMonthTotal => paiseToSavingRupees(nextMonthTotalPaise);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3ComingUpSummary &&
          thisMonthKey == other.thisMonthKey &&
          nextMonthKey == other.nextMonthKey &&
          isNextMonthCardMode == other.isNextMonthCardMode &&
          thisMonthOpenTotalPaise == other.thisMonthOpenTotalPaise &&
          nextMonthTotalPaise == other.nextMonthTotalPaise &&
          nextMonthHeaderTotalLabel == other.nextMonthHeaderTotalLabel &&
          nextMonthSummaryLabel == other.nextMonthSummaryLabel &&
          listEquals(thisMonthItems, other.thisMonthItems) &&
          listEquals(missedThisMonthItems, other.missedThisMonthItems) &&
          listEquals(nextMonthItems, other.nextMonthItems) &&
          listEquals(displayItems, other.displayItems) &&
          listEquals(maturingThisMonth, other.maturingThisMonth) &&
          listEquals(maturingNextMonth, other.maturingNextMonth);

  @override
  int get hashCode => Object.hash(
        thisMonthKey,
        nextMonthKey,
        isNextMonthCardMode,
        thisMonthOpenTotalPaise,
        nextMonthTotalPaise,
        nextMonthHeaderTotalLabel,
        nextMonthSummaryLabel,
      );
}

int _compareComingUpItems(V3ComingUpSipItem a, V3ComingUpSipItem b) {
  final cmpDate = a.dueOn.compareTo(b.dueOn);
  if (cmpDate != 0) return cmpDate;
  // Manual ("tick") before Auto on the same day (`486:24091` & `486:25090`).
  if (a.isAuto != b.isAuto) {
    return a.isAuto ? 1 : -1;
  }
  return a.sip.subscriptionId.compareTo(b.sip.subscriptionId);
}

/// Builds the [V3ComingUpSipItem] for [sip]'s due date in `'YYYY-MM'` [month]
/// (put in, skipped, missed or open as of [todayKey]), or `null` when the SIP
/// is not scheduled that month. Shared by Coming up and the missed-saving card.
V3ComingUpSipItem? buildSavingSipItemForMonth({
  required ResolvedSavingSip sip,
  required String month,
  required String todayKey,
  required String thisMonth,
  required String nextMonth,
  required Map<String, LocalCommitmentPayment> paymentByKey,
  required Map<String, LocalSavingEntry> sipEntryByKey,
  required Map<String, String> goalNameById,
}) {
  if (!sip.isScheduledInMonth(month)) return null;
  final dueOn = resolveCommitmentDueDateKey(month: month, dueDay: sip.dueDay);
  final key = '${sip.subscriptionId}|$dueOn';
  final payment = paymentByKey[key];
  final entry = sipEntryByKey[key];

  final isSkipped =
      payment?.state == CommitmentPaymentState.skipped.wireValue;
  final explicitPaid =
      payment?.state == CommitmentPaymentState.paid.wireValue ||
          (entry != null && savingAmountInPaise(entry.amount) > 0);
  final autoPaid = !isSkipped &&
      sip.isAutoDebit &&
      dueOn.compareTo(todayKey) <= 0 &&
      payment?.state != CommitmentPaymentState.missed.wireValue;
  final isPutIn = explicitPaid || autoPaid;
  final explicitMissed =
      payment?.state == CommitmentPaymentState.missed.wireValue;
  final isMissed = !isPutIn &&
      !isSkipped &&
      (explicitMissed || (!sip.isAutoDebit && dueOn.compareTo(todayKey) < 0));

  final amtPaise = entry != null
      ? savingAmountInPaise(entry.amount)
      : (payment?.amount != null
          ? savingAmountInPaise(payment!.amount!)
          : sip.amountPaise);

  return V3ComingUpSipItem(
    sip: sip,
    dueOn: dueOn,
    monthKey: month,
    formattedDate: formatSavingWeekdayDayMonth(dueOn),
    amountPaise: amtPaise,
    goalId: sip.goalRef,
    goalName: sip.goalRef != null ? goalNameById[sip.goalRef!] : null,
    kindKey: sip.kindKey,
    kindLabel: sip.kindDisplayLabel,
    action: sip.isAutoDebit
        ? SavingComingUpAction.auto
        : SavingComingUpAction.tick,
    isFirstInstalment: dueOn == sip.startsOn,
    isThisMonth: month == thisMonth,
    isNextMonth: month == nextMonth,
    isPutIn: isPutIn,
    isSkipped: isSkipped,
    isMissed: isMissed,
  );
}

/// Computes [V3ComingUpSummary] for this month and next (`V3.6b` item 8).
V3ComingUpSummary computeComingUpSummary({
  required Iterable<ResolvedSavingSip> sips,
  required Iterable<LocalCommitmentPayment> payments,
  required Iterable<LocalSavingEntry> entries,
  required Iterable<LocalSavingGoal> goals,
  Iterable<LocalSavingKind> kindRows = const <LocalSavingKind>[],
  required DateTime now,
  String? kindKeyFilter,
}) {
  final todayLocal = DateTime(now.year, now.month, now.day);
  final todayKey = formatSavingDateKey(todayLocal);
  final thisMonth = formatSavingMonthKey(todayLocal);
  final nextMonth = addCommitmentMonths(thisMonth, 1);

  final goalNameById = <String, String>{
    for (final g in goals) g.id: g.name,
  };
  final paymentByKey = <String, LocalCommitmentPayment>{
    for (final p in payments) '${p.subscriptionId}|${p.dueOn}': p,
  };
  final sipEntryByKey = <String, LocalSavingEntry>{
    for (final e in entries)
      if (e.subscriptionRef != null && e.dueOn != null)
        '${e.subscriptionRef}|${e.dueOn}': e,
  };

  V3ComingUpSipItem? buildForMonth(ResolvedSavingSip sip, String month) =>
      buildSavingSipItemForMonth(
        sip: sip,
        month: month,
        todayKey: todayKey,
        thisMonth: thisMonth,
        nextMonth: nextMonth,
        paymentByKey: paymentByKey,
        sipEntryByKey: sipEntryByKey,
        goalNameById: goalNameById,
      );

  final thisMonthOpen = <V3ComingUpSipItem>[];
  final thisMonthMissed = <V3ComingUpSipItem>[];
  final nextMonthAll = <V3ComingUpSipItem>[];

  for (final sip in sips) {
    if (!sip.isActive) continue;
    if (kindKeyFilter != null && sip.kindKey != kindKeyFilter) continue;

    final cur = buildForMonth(sip, thisMonth);
    if (cur != null && !cur.isPutIn && !cur.isSkipped) {
      if (cur.isMissed) {
        thisMonthMissed.add(cur);
      } else {
        thisMonthOpen.add(cur);
      }
    }

    final nxt = buildForMonth(sip, nextMonth);
    if (nxt != null && !nxt.isPutIn && !nxt.isSkipped) {
      nextMonthAll.add(nxt);
    }
  }

  thisMonthOpen.sort(_compareComingUpItems);
  thisMonthMissed.sort(_compareComingUpItems);
  nextMonthAll.sort(_compareComingUpItems);

  final thisOpenTotal =
      thisMonthOpen.fold<int>(0, (s, x) => s + x.amountPaise);
  final nextTotal = nextMonthAll.fold<int>(0, (s, x) => s + x.amountPaise);

  String? nextSummaryLabel;
  if (nextMonthAll.isNotEmpty) {
    final distinctDates =
        nextMonthAll.map((x) => x.dueOn).toSet();
    final totalStr =
        '₹${formatCoveAmount(paiseToSavingRupees(nextTotal), compact: false)}';
    if (distinctDates.length == 1) {
      nextSummaryLabel = '${nextMonthAll.first.formattedDate} · $totalStr';
    } else {
      final parsedNext = parseCommitmentMonthKey(nextMonth);
      nextSummaryLabel =
          '${shortSpendMonthName(parsedNext.month)} · $totalStr';
    }
  }

  final bool nextCardMode = thisMonthOpen.isEmpty && nextMonthAll.isNotEmpty;
  final List<V3ComingUpSipItem> displayItems;
  if (nextCardMode) {
    displayItems = nextMonthAll;
  } else {
    final curIds = thisMonthOpen.map((x) => x.sip.subscriptionId).toSet();
    final newlyStartingNext = nextMonthAll
        .where((x) => !curIds.contains(x.sip.subscriptionId))
        .toList(growable: false);
    displayItems = <V3ComingUpSipItem>[
      ...thisMonthOpen,
      ...newlyStartingNext,
    ]..sort(_compareComingUpItems);
  }

  final filteredEntries = kindKeyFilter == null
      ? entries
      : entries.where((e) => e.kindKey == kindKeyFilter);

  return V3ComingUpSummary(
    thisMonthKey: thisMonth,
    nextMonthKey: nextMonth,
    thisMonthItems: thisMonthOpen,
    missedThisMonthItems: thisMonthMissed,
    nextMonthItems: nextMonthAll,
    displayItems: displayItems,
    isNextMonthCardMode: nextCardMode,
    thisMonthOpenTotalPaise: thisOpenTotal,
    nextMonthTotalPaise: nextTotal,
    nextMonthHeaderTotalLabel: nextCardMode ? nextSummaryLabel : null,
    nextMonthSummaryLabel: nextSummaryLabel,
    maturingThisMonth: computeMaturingSavingsInMonth(
      month: thisMonth,
      entries: filteredEntries,
      kindRows: kindRows,
      goals: goals,
    ),
    maturingNextMonth: computeMaturingSavingsInMonth(
      month: nextMonth,
      entries: filteredEntries,
      kindRows: kindRows,
      goals: goals,
    ),
  );
}

/// Single row inside a month group in `"History"` (`V3.6b` item 8; Figma
/// `486:24091`, `486:25090`, `486:24978`).
@immutable
class V3SavingHistoryItem {
  final LocalSavingEntry entry;
  final String title;
  final String kindPageTitle;
  final String subtitle;
  final String kindPageSubtitle;
  final int amountPaise;
  final bool isUsed;

  const V3SavingHistoryItem({
    required this.entry,
    required this.title,
    required this.kindPageTitle,
    required this.subtitle,
    required this.kindPageSubtitle,
    required this.amountPaise,
    required this.isUsed,
  });

  double get amount => paiseToSavingRupees(amountPaise);
  String get onDate => entry.onDate;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3SavingHistoryItem &&
          entry == other.entry &&
          title == other.title &&
          subtitle == other.subtitle &&
          amountPaise == other.amountPaise &&
          isUsed == other.isUsed;

  @override
  int get hashCode =>
      Object.hash(entry, title, subtitle, amountPaise, isUsed);
}

/// Month group in `"History"` ordered newest first (`V3.6b` item 8; Figma
/// `486:24091`, `486:25090`, `486:24978`).
@immutable
class V3SavingHistoryMonthGroup {
  /// Canonical `'YYYY-MM'` month key (`'2026-10'`, `'2026-09'`, ...).
  final String monthKey;

  /// Uppercase month header (`'OCTOBER'`, `'SEPTEMBER'`; includes year when not
  /// in the current year if needed via [headerWithOptionalYear]).
  final String monthUpperName;

  /// Sum of positive put-in entries in [monthKey] (`₹25,000` in October on
  /// `486:25090`; `₹39,000` in September on `486:24091` & `486:25090`).
  final int putInTotalPaise;

  /// Sum of negative `'used'` withdrawal magnitudes in [monthKey] (in paise).
  final int usedTotalPaise;

  /// Net signed sum in [monthKey] (`putInTotalPaise - usedTotalPaise`, in paise).
  final int netTotalPaise;

  /// Entries in [monthKey], ordered newest `onDate` first.
  final List<V3SavingHistoryItem> items;

  V3SavingHistoryMonthGroup({
    required this.monthKey,
    required this.monthUpperName,
    required this.putInTotalPaise,
    required this.usedTotalPaise,
    required this.netTotalPaise,
    required List<V3SavingHistoryItem> items,
  }) : items = List<V3SavingHistoryItem>.unmodifiable(items);

  double get totalAmount => paiseToSavingRupees(putInTotalPaise);
  double get netAmount => paiseToSavingRupees(netTotalPaise);

  /// Formatted month total (`"₹25,000"`, `"₹39,000"`).
  String get formattedMonthTotal =>
      '₹${formatCoveAmount(totalAmount, compact: false)}';

  String headerWithOptionalYear(int referenceYear) {
    final parsed = parseCommitmentMonthKey(monthKey);
    if (parsed.year == referenceYear) return monthUpperName;
    return '$monthUpperName ${parsed.year}';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3SavingHistoryMonthGroup &&
          monthKey == other.monthKey &&
          monthUpperName == other.monthUpperName &&
          putInTotalPaise == other.putInTotalPaise &&
          usedTotalPaise == other.usedTotalPaise &&
          netTotalPaise == other.netTotalPaise &&
          listEquals(items, other.items);

  @override
  int get hashCode => Object.hash(
        monthKey,
        monthUpperName,
        putInTotalPaise,
        usedTotalPaise,
        netTotalPaise,
      );
}

String _whoDisplayLabel(SavingPutInBy who, {String partnerName = 'Ancy'}) =>
    switch (who) {
      SavingPutInBy.both => 'Both',
      SavingPutInBy.you => 'You',
      SavingPutInBy.ancy => partnerName,
    };

String _sourceDisplayLabel(String rawSource) {
  final parsed = SavingEntrySource.tryFromWire(rawSource);
  return switch (parsed) {
    SavingEntrySource.sip => 'SIP',
    SavingEntrySource.oneTime => 'One-time',
    SavingEntrySource.bringIn => 'Brought in',
    SavingEntrySource.used => 'Used',
    null => 'One-time',
  };
}

/// Short source label for a saving entry (`"SIP"`, `"One-time"`, `"Brought in"`).
String formatSavingEntrySourceLabel(String rawSource) =>
    _sourceDisplayLabel(rawSource);

/// Short "who put it in" label (`"Both"`, `"You"`, partner name).
String formatSavingWhoShortLabel(
  SavingPutInBy who, {
  String partnerName = 'Ancy',
}) =>
    _whoDisplayLabel(who, partnerName: partnerName);

/// Groups saving history entries by `'YYYY-MM'` month, newest month first and
/// newest entry first within each month (`V3.6b` item 8).
///
/// By default (`includeBroughtIn == false`), initial `'bring_in'` baseline rows
/// stay out of the monthly activity log (matching `486:24091` & `486:24978`),
/// while passing `includeBroughtIn: true` includes them when needed.
List<V3SavingHistoryMonthGroup> computeSavingHistoryByMonth({
  required Iterable<LocalSavingEntry> entries,
  Iterable<LocalSavingGoal> goals = const <LocalSavingGoal>[],
  Iterable<LocalSavingKind> kindRows = const <LocalSavingKind>[],
  Iterable<ResolvedSavingSip> sips = const <ResolvedSavingSip>[],
  DateTime? now,
  String? kindKeyFilter,
  String? goalIdFilter,
  String partnerName = 'Ancy',
  bool includeBroughtIn = false,
}) {
  final todayKey = now != null
      ? formatSavingDateKey(DateTime(now.year, now.month, now.day))
      : null;

  final goalNameById = <String, String>{
    for (final g in goals) g.id: g.name,
  };
  final sipById = <String, ResolvedSavingSip>{
    for (final s in sips) s.subscriptionId: s,
  };

  final filtered = <LocalSavingEntry>[];
  for (final e in entries) {
    if (todayKey != null && e.onDate.compareTo(todayKey) > 0) continue;
    if (!includeBroughtIn && e.source == SavingEntrySource.bringIn.wireValue) {
      continue;
    }
    if (kindKeyFilter != null && e.kindKey != kindKeyFilter) continue;
    if (goalIdFilter != null && e.goalRef != goalIdFilter) continue;
    if (e.onDate.length < 7 || !isValidSavingMonthKey(e.onDate.substring(0, 7))) {
      continue;
    }
    filtered.add(e);
  }

  filtered.sort((a, b) {
    final cmpDate = b.onDate.compareTo(a.onDate);
    if (cmpDate != 0) return cmpDate;
    final cmpCreated = b.createdAt.compareTo(a.createdAt);
    if (cmpCreated != 0) return cmpCreated;
    return a.id.compareTo(b.id);
  });

  final byMonth = <String, List<V3SavingHistoryItem>>{};
  // Resolve each kind once, not once per entry (V3.6j item 6).
  final kindByKey = <String, ResolvedSavingKind>{};
  for (final e in filtered) {
    final mKey = e.onDate.substring(0, 7);
    final kind = kindByKey.putIfAbsent(
      e.kindKey,
      () => resolveSavingKindForKey(e.kindKey, kindRows),
    );
    final goalName = e.goalRef != null ? goalNameById[e.goalRef!] : null;
    final sip =
        e.subscriptionRef != null ? sipById[e.subscriptionRef!] : null;
    final dayShort = formatSavingDayShortMonth(e.onDate);
    final srcLabel = _sourceDisplayLabel(e.source);
    final who = SavingPutInBy.fromWire(e.putInBy);
    final whoLabel = _whoDisplayLabel(who, partnerName: partnerName);
    final signedPaise = savingAmountInPaise(e.amount);
    final isUsed =
        signedPaise < 0 || e.source == SavingEntrySource.used.wireValue;

    final title = (goalName != null && goalName.trim().isNotEmpty)
        ? goalName.trim()
        : (e.note != null && e.note!.trim().isNotEmpty
            ? e.note!.trim()
            : kind.name);
    final kindPageTitle = (sip != null && sip.name.trim().isNotEmpty)
        ? sip.name.trim()
        : (e.note != null && e.note!.trim().isNotEmpty
            ? e.note!.trim()
            : (goalName ?? kind.name));

    final subtitle = <String>[
      dayShort,
      srcLabel,
      kind.name,
      whoLabel,
    ].join(' · ');

    final kindPageSubtitle = <String>[
      dayShort,
      srcLabel,
      if (goalName != null && goalName.trim().isNotEmpty) goalName.trim(),
      whoLabel,
    ].join(' · ');

    byMonth.putIfAbsent(mKey, () => <V3SavingHistoryItem>[]).add(
          V3SavingHistoryItem(
            entry: e,
            title: title,
            kindPageTitle: kindPageTitle,
            subtitle: subtitle,
            kindPageSubtitle: kindPageSubtitle,
            amountPaise: signedPaise,
            isUsed: isUsed,
          ),
        );
  }

  final monthKeys = byMonth.keys.toList()..sort((a, b) => b.compareTo(a));
  final groups = <V3SavingHistoryMonthGroup>[];

  for (final mKey in monthKeys) {
    final parsed = parseCommitmentMonthKey(mKey);
    final upperName = fullSpendMonthName(parsed.month).toUpperCase();
    final items = byMonth[mKey]!;
    var putInTotal = 0;
    var usedTotal = 0;
    for (final item in items) {
      if (item.amountPaise >= 0) {
        putInTotal += item.amountPaise;
      } else {
        usedTotal += -item.amountPaise;
      }
    }
    groups.add(
      V3SavingHistoryMonthGroup(
        monthKey: mKey,
        monthUpperName: upperName,
        putInTotalPaise: putInTotal,
        usedTotalPaise: usedTotal,
        netTotalPaise: putInTotal - usedTotal,
        items: items,
      ),
    );
  }

  return List<V3SavingHistoryMonthGroup>.unmodifiable(groups);
}

// =============================================================================
// 9. MONEY-PAGE SAVINGS FIGURES & SNAPSHOT (`V3.6b` item 9)
// =============================================================================

/// Complete savings figures consumed by the Money & Income pages (`V3.6b` item 9):
/// - [savedThisMonthPaise]: `"Saved"` (this month's SIP total, `₹19,000` in Oct).
/// - [wherePayGoesSavingsPaise] & [wherePayGoesSharePct]: Savings' row in
///   `"Where the pay goes"` (`₹19,000` + any extra monthly pay allocation, `4%`
///   of `₹5,10,000` regular pay).
/// - [savedSoFarPutInPaise]: `"Saved so far"` (**put in** up to the month cutoff,
///   `₹6,01,000` on `21 Oct`, per `V3.6b` item 9).
/// - [worthNowPaise]: portfolio worth as of the month cutoff (also exposed for
///   cross-frame inspection).
@immutable
class V3MoneyPageSavingsFigures {
  final String month;
  final bool hasData;
  final int savedThisMonthPaise;
  final int extraAllocatedPerMonthPaise;
  final int wherePayGoesSavingsPaise;
  final int wherePayGoesSharePct;
  final int savedSoFarPutInPaise;
  final int worthNowPaise;

  const V3MoneyPageSavingsFigures({
    required this.month,
    required this.hasData,
    required this.savedThisMonthPaise,
    required this.extraAllocatedPerMonthPaise,
    required this.wherePayGoesSavingsPaise,
    required this.wherePayGoesSharePct,
    required this.savedSoFarPutInPaise,
    required this.worthNowPaise,
  });

  bool get isNoData => !hasData;
  double get savedThisMonth => paiseToSavingRupees(savedThisMonthPaise);
  double get wherePayGoesSavings =>
      paiseToSavingRupees(wherePayGoesSavingsPaise);
  double get savedSoFar => paiseToSavingRupees(savedSoFarPutInPaise);
  double get worthNow => paiseToSavingRupees(worthNowPaise);

  /// Converts to [MoneySavingsSnapshot], returning [MoneySavingsSnapshot.noData]
  /// cleanly when `!hasData` (`V3.6b` items 9 & 11).
  MoneySavingsSnapshot toMoneySavingsSnapshot() {
    if (!hasData) {
      return const MoneySavingsSnapshot.noData();
    }
    return MoneySavingsSnapshot(
      savedThisMonth: savedThisMonth,
      savedSoFar: savedSoFar,
      hasData: true,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3MoneyPageSavingsFigures &&
          month == other.month &&
          hasData == other.hasData &&
          savedThisMonthPaise == other.savedThisMonthPaise &&
          extraAllocatedPerMonthPaise == other.extraAllocatedPerMonthPaise &&
          wherePayGoesSavingsPaise == other.wherePayGoesSavingsPaise &&
          wherePayGoesSharePct == other.wherePayGoesSharePct &&
          savedSoFarPutInPaise == other.savedSoFarPutInPaise &&
          worthNowPaise == other.worthNowPaise;

  @override
  int get hashCode => Object.hash(
        month,
        hasData,
        savedThisMonthPaise,
        extraAllocatedPerMonthPaise,
        wherePayGoesSavingsPaise,
        wherePayGoesSharePct,
        savedSoFarPutInPaise,
        worthNowPaise,
      );
}

/// Computes [V3MoneyPageSavingsFigures] for `'YYYY-MM'` [month] (`V3.6b` item 9).
V3MoneyPageSavingsFigures computeMoneyPageSavingsFigures({
  required String month,
  required DateTime now,
  required Iterable<ResolvedSavingSip> sips,
  required Iterable<LocalCommitmentPayment> payments,
  required Iterable<LocalSavingGoal> goals,
  required Iterable<LocalSavingKind> kindRows,
  required Iterable<LocalSavingEntry> entries,
  required Iterable<LocalSavingValue> values,
  double regularPay = 0.0,
  double bills = 0.0,
  double loans = 0.0,
  double? spendBudget,
  double extraAllocatedPerMonth = 0.0,
}) {
  validateSavingMonthKey(month);

  final hasRecords = sips.any((s) => s.isActive) ||
      goals.any((g) => g.closedAt == null) ||
      entries.isNotEmpty ||
      values.isNotEmpty;
  final extraPaise = math.max(0, savingAmountInPaise(extraAllocatedPerMonth));

  if (!hasRecords) {
    return V3MoneyPageSavingsFigures(
      month: month,
      hasData: false,
      savedThisMonthPaise: 0,
      extraAllocatedPerMonthPaise: extraPaise,
      wherePayGoesSavingsPaise: extraPaise,
      wherePayGoesSharePct: 0,
      savedSoFarPutInPaise: 0,
      worthNowPaise: 0,
    );
  }

  final savedMonthPaise = computeSavedFromPayMonthPaise(
    month: month,
    sips: sips,
    payments: payments,
    entries: entries,
  );

  // Evaluate cumulative put-in & worth as of `min(endOfMonth(month), today)` when
  // `month <= todayMonth` (so historical months & reports see that month's
  // cumulative figure), or `today` when `month >= todayMonth`.
  final todayLocal = DateTime(now.year, now.month, now.day);
  final todayMonth = formatSavingMonthKey(todayLocal);
  final DateTime cutoffDate;
  if (month.compareTo(todayMonth) < 0) {
    cutoffDate = parseCommitmentDateKey(_endOfMonthDateKey(month));
  } else {
    cutoffDate = todayLocal;
  }

  final portfolioAtCutoff = computePortfolioSummary(
    kindRows: kindRows,
    entries: entries,
    values: values,
    sips: sips,
    now: cutoffDate,
  );

  final payPlan = computePayPlan(
    regularPay: regularPay,
    bills: bills,
    loans: loans,
    spendBudget: spendBudget,
    savings: paiseToSavingRupees(savedMonthPaise),
    extraAllocatedPerMonth: extraAllocatedPerMonth,
    hasSavingsData: true,
  );

  return V3MoneyPageSavingsFigures(
    month: month,
    hasData: true,
    savedThisMonthPaise: savedMonthPaise,
    extraAllocatedPerMonthPaise: extraPaise,
    wherePayGoesSavingsPaise: savedMonthPaise + extraPaise,
    wherePayGoesSharePct: payPlan.savingsSharePercent,
    savedSoFarPutInPaise: portfolioAtCutoff.putInPaise,
    worthNowPaise: portfolioAtCutoff.worthNowPaise,
  );
}
