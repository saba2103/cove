import 'dart:math' as math;

import 'package:flutter/widgets.dart' show Color, immutable;
import 'package:flutter/foundation.dart' show listEquals, setEquals;

import '../../core/theme/cove_tokens.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../features/expenses/expense_controller.dart';
import '../../features/subscriptions/commitment_models.dart';
import '../../features/subscriptions/subscription_controller.dart';
import '../../sync/db/app_database.dart';
import '../accounts/account_label_format.dart';
import '../home/home_headline_copy.dart';
import '../theme/v3_tokens.dart';
import 'budget_months.dart';
import '../view/partner_words.dart';

/// Default warning fraction (`80%` = `0.8`) from `03-rules-and-maths.md`.
const double kDefaultBudgetWarnAtShare = 0.8;

/// Multiplier of the daily budget (`3 × dailyAmount`) at or above which an
/// add-spend draft triggers the big-spend pause (`03-rules-and-maths.md` § Spends,
/// `wave1.js` line 263, and Figma `486:15924`).
const int kBigSpendDailyMultiple = 3;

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

/// Rounds a non-negative [value] half-up (`0.5 -> 1`), compensating for
/// IEEE-754 binary fractions (`0.005`, `0.05`, `0.5`).
int roundSpendHalfUp(double value) {
  if (!value.isFinite || value <= 0.0) return 0;
  return (value + 0.5 + 1e-11).floor();
}

/// Converts [amount] to integer paise using half-up rounding so comparisons and
/// zero checks are immune to binary floating-point drift.
int spendAmountInPaise(num amount) {
  final val = amount.toDouble();
  if (!val.isFinite || val == 0.0) return 0;
  final mag = roundSpendHalfUp(val.abs() * 100.0);
  return val < 0 ? -mag : mag;
}

/// Returns `true` when [a] and [b] represent the same rupee-and-paise amount.
bool areSameSpendAmounts(num a, num b) =>
    spendAmountInPaise(a) == spendAmountInPaise(b);

/// Returns the number of calendar days (`28`, `29`, `30`, or `31`) in
/// `(year, month)`.
int daysInCalendarMonth(int year, int month) => DateTime(year, month + 1, 0).day;

/// Short 3-letter English month label (`1 -> 'Jan' .. 12 -> 'Dec'`).
String shortSpendMonthName(int month) => _kMonthsShort[(month - 1).clamp(0, 11)];

/// Full English month label (`1 -> 'January' .. 12 -> 'December'`).
String fullSpendMonthName(int month) => HomeHeadlineCopy.monthName(month);

/// Parses a validated `'YYYY-MM'` [month] key into `(year, monthNumber)`.
({int year, int month}) parseSpendMonthKey(String month) {
  if (!isValidBudgetMonthKey(month)) {
    throw ArgumentError.value(
      month,
      'month',
      'Expected canonical YYYY-MM month key.',
    );
  }
  final parts = month.split('-');
  return (year: int.parse(parts[0]), month: int.parse(parts[1]));
}

DateTime _alignToClockZone(
  DateTime dt, {
  required DateTime referenceNow,
  Duration? timeZoneOffset,
}) {
  if (timeZoneOffset != null) {
    return dt.toUtc().add(timeZoneOffset);
  }
  return referenceNow.isUtc ? dt.toUtc() : dt.toLocal();
}

DateTime _resolveZonedNow(DateTime now, {Duration? timeZoneOffset}) {
  if (timeZoneOffset != null && now.isUtc) {
    return now.add(timeZoneOffset);
  }
  return now;
}

/// The eight canonical Cove v3 spend categories (`PROMPTS-V3-PHASE0-1.md`
/// Reference values & `PROMPTS-V3-PHASE2.md` Decisions).
enum V3SpendCategory {
  travel(
    id: 'travel',
    label: 'Travel',
    color: V3Colors.categoryTravel,
    markColor: V3Colors.categoryTravel,
  ),
  groceries(
    id: 'groceries',
    label: 'Groceries',
    color: V3Colors.categoryGroceries,
    markColor: V3Colors.categoryGroceriesMark,
  ),
  health(
    id: 'health',
    label: 'Health',
    color: V3Colors.categoryHealth,
    markColor: V3Colors.categoryHealthMark,
  ),
  eatingOut(
    id: 'eatingOut',
    label: 'Eating out',
    color: V3Colors.categoryEatingOut,
    markColor: V3Colors.categoryEatingOutMark,
  ),
  home(
    id: 'home',
    label: 'Home',
    color: V3Colors.categoryHome,
    markColor: V3Colors.categoryHome,
  ),
  fuel(
    id: 'fuel',
    label: 'Fuel',
    color: V3Colors.categoryFuel,
    markColor: V3Colors.categoryFuelMark,
  ),
  gifts(
    id: 'gifts',
    label: 'Gifts',
    color: V3Colors.categoryGifts,
    markColor: V3Colors.categoryGifts,
  ),
  pets(
    id: 'pets',
    label: 'Pets',
    color: V3Colors.categoryPets,
    markColor: V3Colors.categoryPetsMark,
  );

  /// Stable camelCase token key (`'eatingOut'`, `'groceries'`, ...).
  final String id;

  /// Canonical UI display label (`'Eating out'`, `'Groceries'`, ...).
  final String label;

  /// Decorative Figma fill colour token from [V3Colors].
  final Color color;

  /// WCAG 2.2 AA `>= 3.0:1` mark colour token from [V3Colors].
  final Color markColor;

  const V3SpendCategory({
    required this.id,
    required this.label,
    required this.color,
    required this.markColor,
  });

  /// Chip order on Step 1 of Add a spend (`486:15469` / `03-prototype/src/core.js`).
  static const List<V3SpendCategory> chipOrder = <V3SpendCategory>[
    V3SpendCategory.groceries,
    V3SpendCategory.home,
    V3SpendCategory.eatingOut,
    V3SpendCategory.pets,
    V3SpendCategory.health,
    V3SpendCategory.fuel,
    V3SpendCategory.travel,
    V3SpendCategory.gifts,
  ];
}

/// Predefined legacy v2 categories (`expense_form_sheet.dart`) outside the
/// eight canonical [V3SpendCategory] entries (`PROMPTS-V3-PHASE2.md` Decisions:
/// keep every category that exists today without deleting, renaming, merging,
/// or remapping).
const List<String> kLegacyV2PredefinedSpendCategories = <String>[
  'Home & Utilities',
  'Dining Out',
  'Travel & Transport',
  'Health & Personal',
  'Entertainment',
  'Shopping',
];

/// Maps an existing stored category name or id onto one of the eight canonical
/// [V3SpendCategory] values without merging or remapping distinct legacy v2 or
/// custom categories (`PROMPTS-V3-PHASE2.md` Decisions: *"Nothing is deleted,
/// renamed, merged or remapped, and old spends keep their category."*).
V3SpendCategory? resolveV3SpendCategory(String? rawCategory) {
  if (rawCategory == null) return null;
  final cleaned = cleanExpenseCategoryName(rawCategory);
  final key = cleaned
      .toLowerCase()
      .replaceAll(RegExp(r'[\s_-]+'), ' ')
      .trim();
  switch (key) {
    case 'travel':
      return V3SpendCategory.travel;
    case 'groceries':
      return V3SpendCategory.groceries;
    case 'health':
      return V3SpendCategory.health;
    case 'eating out':
    case 'eatingout':
      return V3SpendCategory.eatingOut;
    case 'home':
      return V3SpendCategory.home;
    case 'fuel':
      return V3SpendCategory.fuel;
    case 'gifts':
      return V3SpendCategory.gifts;
    case 'pets':
      return V3SpendCategory.pets;
    default:
      return null;
  }
}

Color? _resolveLegacyV2CategoryColor(String? rawCategory) {
  if (rawCategory == null) return null;
  final key = cleanExpenseCategoryName(rawCategory)
      .toLowerCase()
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  switch (key) {
    case 'home & utilities':
    case 'home and utilities':
    case 'utilities':
      return CoveTokens.light.categoryHome;
    case 'dining out':
    case 'dining':
      return CoveTokens.light.categoryEatingOut;
    case 'travel & transport':
    case 'travel and transport':
    case 'transport':
      return CoveTokens.light.categoryTravel;
    case 'health & personal':
    case 'health and personal':
    case 'shopping':
      return CoveTokens.light.categoryHealth;
    case 'entertainment':
      return CoveTokens.light.categoryGifts;
    default:
      return null;
  }
}

/// The ten colours a category can wear (change 34, Edit category; prototype
/// `wave7.js` `CAT_PAL`): the eight v3 category colours, then brown and slate.
/// [color] is the fill, [markColor] the 3:1 mark on the grey.
enum V3CategorySwatch {
  groceries(
    'groceries',
    V3Colors.categoryGroceries,
    V3Colors.categoryGroceriesMark,
  ),
  eatingOut(
    'eatingOut',
    V3Colors.categoryEatingOut,
    V3Colors.categoryEatingOutMark,
  ),
  home('home', V3Colors.categoryHome, V3Colors.categoryHome),
  fuel('fuel', V3Colors.categoryFuel, V3Colors.categoryFuelMark),
  pets('pets', V3Colors.categoryPets, V3Colors.categoryPetsMark),
  travel('travel', V3Colors.categoryTravel, V3Colors.categoryTravel),
  health('health', V3Colors.categoryHealth, V3Colors.categoryHealthMark),
  gifts('gifts', V3Colors.categoryGifts, V3Colors.categoryGifts),
  brown('brown', V3Colors.categoryBrown, V3Colors.categoryBrown),
  slate('slate', V3Colors.categorySlate, V3Colors.categorySlate);

  /// Stored id (the eight keep their [V3SpendCategory.id]).
  final String id;
  final Color color;
  final Color markColor;
  const V3CategorySwatch(this.id, this.color, this.markColor);

  static V3CategorySwatch? byId(String? id) {
    for (final s in values) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// The swatch one of the eight wears by default.
  static V3CategorySwatch of(V3SpendCategory c) => byId(c.id)!;
}

/// Colours picked for categories (`V3.9g` custom ones, `V3.14g` any one),
/// keyed by [v3CategoryKey]. `null` is the neutral `mid` token (custom ones
/// from before V3.14g). Set only by `V3CategorySettingsNotifier`, so every
/// pure colour lookup below (the stacked bar, rows, dots) sees the same
/// colour without threading it through.
final Map<String, V3CategorySwatch?> _customCategorySwatches =
    <String, V3CategorySwatch?>{};

/// Replaces the category colours (see [_customCategorySwatches]).
void setV3CustomCategorySwatches(Map<String, V3CategorySwatch?> swatches) {
  _customCategorySwatches
    ..clear()
    ..addAll(swatches);
}

/// Normalised key for a category label, used for hidden, order and colours.
String v3CategoryKey(String? rawCategory) {
  final canonical = resolveV3SpendCategory(rawCategory);
  if (canonical != null) return canonical.label.toLowerCase();
  return cleanExpenseCategoryName(rawCategory).toLowerCase();
}

/// Resolves the swatch/dot colour for [rawCategory] (`PROMPTS-V3-PHASE2.md`
/// Decisions: the eight v3 categories use their Figma reference colours; any
/// category outside the eight uses the colour it has in v2, or [V3Colors.mid]
/// when it has none — never an invented hue).
Color resolveV3SpendCategoryColor(String? rawCategory) {
  final key = v3CategoryKey(rawCategory);
  if (_customCategorySwatches.containsKey(key)) {
    return _customCategorySwatches[key]?.color ?? V3Colors.mid;
  }
  final canonical = resolveV3SpendCategory(rawCategory);
  if (canonical != null) return canonical.color;
  return _resolveLegacyV2CategoryColor(rawCategory) ?? V3Colors.mid;
}

/// Resolves the WCAG 2.2 AA `>= 3.0:1` mark colour for [rawCategory]
/// ([V3SpendCategory.markColor] for the eight v3 categories, the passing v2
/// light category colour when defined, or [V3Colors.midMark] otherwise).
Color resolveV3SpendCategoryMarkColor(String? rawCategory) {
  final key = v3CategoryKey(rawCategory);
  if (_customCategorySwatches.containsKey(key)) {
    return _customCategorySwatches[key]?.markColor ?? V3Colors.midMark;
  }
  final canonical = resolveV3SpendCategory(rawCategory);
  if (canonical != null) return canonical.markColor;
  return _resolveLegacyV2CategoryColor(rawCategory) ?? V3Colors.midMark;
}

/// Resolves the display label for [rawCategory]: canonical [V3SpendCategory.label]
/// when mapped, otherwise the cleaned stored name (`'Uncategorized'` if blank).
String resolveSpendCategoryLabel(String? rawCategory) {
  final canonical = resolveV3SpendCategory(rawCategory);
  if (canonical != null) return canonical.label;
  return cleanExpenseCategoryName(rawCategory);
}

/// Collects any distinct stored category names across [expenses] (excluding
/// transfers, commitment mirrors, and [deletedIds]) that do not map to one of
/// the eight canonical [V3SpendCategory] values.
Set<String> findUnmappedSpendCategories(
  Iterable<LocalExpense> expenses, {
  Set<String> deletedIds = const <String>{},
}) {
  final unmapped = <String>{};
  for (final exp in expenses) {
    if (deletedIds.contains(exp.id) || !isDayToDaySpend(exp)) continue;
    if (resolveV3SpendCategory(exp.category) == null) {
      unmapped.add(cleanExpenseCategoryName(exp.category));
    }
  }
  return Set<String>.unmodifiable(unmapped);
}

/// Single entry in Cove v3's unified spend category catalogue (`PROMPTS-V3-PHASE2.md`
/// Decisions: shared by Add chips, the Categories tab, the stacked bar, filters,
/// and budget setup).
@immutable
class V3SpendCategoryOption {
  /// Display and storage category label (`'Groceries'`, `'Entertainment'`, ...).
  final String label;

  /// Canonical v3 category when [label] is one of the eight v3 categories, else `null`.
  final V3SpendCategory? canonical;

  /// Swatch/chip-dot colour (`V3Colors.category*`, v2 `CoveTokens.light.category*`,
  /// or neutral [V3Colors.mid]).
  final Color color;

  /// WCAG `>= 3.0:1` non-text mark colour.
  final Color markColor;

  /// Total number of day-to-day spends filed under this category.
  final int spendCount;

  /// Hidden by Saba (`V3.9g`): left out of pickers and chips, still counted
  /// in totals, the stacked bar and old spends.
  final bool hidden;

  const V3SpendCategoryOption({
    required this.label,
    required this.canonical,
    required this.color,
    required this.markColor,
    required this.spendCount,
    this.hidden = false,
  });

  bool get isCanonicalV3 => canonical != null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3SpendCategoryOption &&
          label == other.label &&
          canonical == other.canonical &&
          color == other.color &&
          markColor == other.markColor &&
          spendCount == other.spendCount &&
          hidden == other.hidden;

  @override
  int get hashCode =>
      Object.hash(label, canonical, color, markColor, spendCount, hidden);
}

class _OtherCategoryEntry {
  final String label;
  final int registrationOrder;
  int spendCount = 0;

  _OtherCategoryEntry({
    required this.label,
    required this.registrationOrder,
  });
}

/// Computes the ordered list of categories outside the eight [V3SpendCategory]
/// entries, combining [predefinedV2Categories], [customCategories], and any
/// unmapped categories found in [expenses], sorted by **spend count descending**
/// (ties broken by registration order, then alphabetical).
List<String> computeOrderedUnmappedSpendCategories({
  required Iterable<LocalExpense> expenses,
  Iterable<String> customCategories = const <String>[],
  Iterable<String> predefinedV2Categories = kLegacyV2PredefinedSpendCategories,
  Set<String> deletedIds = const <String>{},
}) {
  final entries = <String, _OtherCategoryEntry>{};
  var nextOrder = 0;

  void registerLabel(String raw, {bool incrementSpend = false}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return;
    if (resolveV3SpendCategory(trimmed) != null) return;
    final clean = cleanExpenseCategoryName(trimmed);
    if (resolveV3SpendCategory(clean) != null) return;
    final normKey = clean.toLowerCase();
    final entry = entries.putIfAbsent(
      normKey,
      () => _OtherCategoryEntry(
        label: clean,
        registrationOrder: nextOrder++,
      ),
    );
    if (incrementSpend) {
      entry.spendCount += 1;
    }
  }

  for (final v2Cat in predefinedV2Categories) {
    registerLabel(v2Cat);
  }
  for (final custom in customCategories) {
    registerLabel(custom);
  }
  for (final exp in expenses) {
    if (deletedIds.contains(exp.id) || !isDayToDaySpend(exp)) continue;
    if (resolveV3SpendCategory(exp.category) != null) continue;
    registerLabel(cleanExpenseCategoryName(exp.category), incrementSpend: true);
  }

  final sorted = entries.values.toList()
    ..sort((a, b) {
      final countCmp = b.spendCount.compareTo(a.spendCount);
      if (countCmp != 0) return countCmp;
      return a.registrationOrder.compareTo(b.registrationOrder);
    });

  return List<String>.unmodifiable(sorted.map((e) => e.label));
}

/// Builds the complete unified spend category list (`PROMPTS-V3-PHASE2.md`
/// Decisions): the eight v3 categories first in the frame's order
/// ([V3SpendCategory.chipOrder]), followed by every other category ordered by
/// spend count descending.
///
/// [hidden] and [order] hold [v3CategoryKey]s (`V3.9g`): a hidden category
/// stays in the list with `hidden: true`; [order] places the categories after
/// the eight (listed ones first, in that order, the rest by spend count).
/// [removed] holds the keys of the eight deleted on this phone (`V3.14g`).
List<V3SpendCategoryOption> buildV3SpendCategoryOptions({
  required Iterable<LocalExpense> expenses,
  Iterable<String> customCategories = const <String>[],
  Iterable<String> predefinedV2Categories = kLegacyV2PredefinedSpendCategories,
  Set<String> deletedIds = const <String>{},
  Set<String> hidden = const <String>{},
  List<String> order = const <String>[],
  Set<String> removed = const <String>{},
}) {
  final canonicalCounts = <V3SpendCategory, int>{
    for (final c in V3SpendCategory.values) c: 0,
  };
  final otherCounts = <String, int>{};

  for (final exp in expenses) {
    if (deletedIds.contains(exp.id) || !isDayToDaySpend(exp)) continue;
    final canonical = resolveV3SpendCategory(exp.category);
    if (canonical != null) {
      canonicalCounts[canonical] = (canonicalCounts[canonical] ?? 0) + 1;
    } else {
      final key = cleanExpenseCategoryName(exp.category).toLowerCase();
      otherCounts[key] = (otherCounts[key] ?? 0) + 1;
    }
  }

  final byCount = computeOrderedUnmappedSpendCategories(
    expenses: expenses,
    customCategories: customCategories,
    predefinedV2Categories: predefinedV2Categories,
    deletedIds: deletedIds,
  );
  final rank = <String, int>{
    for (var i = 0; i < order.length; i++) order[i]: i,
  };
  final orderedOthers = <String>[
    ...byCount.where((l) => rank.containsKey(l.toLowerCase())).toList()
      ..sort((a, b) =>
          rank[a.toLowerCase()]!.compareTo(rank[b.toLowerCase()]!)),
    ...byCount.where((l) => !rank.containsKey(l.toLowerCase())),
  ];

  return List<V3SpendCategoryOption>.unmodifiable(<V3SpendCategoryOption>[
    for (final c in V3SpendCategory.chipOrder)
      // V3.14g (n07): one of the eight deleted on this phone stays out until
      // a spend names it again (one from the other phone).
      if (!removed.contains(c.label.toLowerCase()) ||
          (canonicalCounts[c] ?? 0) > 0)
        V3SpendCategoryOption(
          label: c.label,
          canonical: c,
          color: resolveV3SpendCategoryColor(c.label),
          markColor: resolveV3SpendCategoryMarkColor(c.label),
          spendCount: canonicalCounts[c] ?? 0,
          hidden: hidden.contains(c.label.toLowerCase()),
        ),
    for (final other in orderedOthers)
      V3SpendCategoryOption(
        label: other,
        canonical: null,
        color: resolveV3SpendCategoryColor(other),
        markColor: resolveV3SpendCategoryMarkColor(other),
        spendCount: otherCounts[other.toLowerCase()] ?? 0,
        hidden: hidden.contains(other.toLowerCase()),
      ),
  ]);
}

/// The categories a picker or chip row shows (`V3.9g`): every entry of [all]
/// that is not hidden, plus any hidden one named in [keep] (a spend being
/// edited, or a category that already holds a budget amount).
List<V3SpendCategoryOption> visibleV3Categories(
  List<V3SpendCategoryOption> all, {
  Iterable<String?> keep = const <String?>[],
}) {
  final keepKeys = <String>{
    for (final k in keep)
      if (k != null && k.trim().isNotEmpty) v3CategoryKey(k),
  };
  return List<V3SpendCategoryOption>.unmodifiable(
    all.where((c) => !c.hidden || keepKeys.contains(v3CategoryKey(c.label))),
  );
}

/// Looks up the positive per-category budget from [monthBudget] for either a
/// canonical [V3SpendCategory] or a raw category label/key.
double? lookupCategoryBudget(
  MonthBudget monthBudget, {
  V3SpendCategory? category,
  String? rawLabel,
}) {
  if (monthBudget.categories.isEmpty) return null;

  if (category != null) {
    final directByLabel = monthBudget.categories[category.label];
    if (directByLabel != null && directByLabel > 0) return directByLabel;
    final directById = monthBudget.categories[category.id];
    if (directById != null && directById > 0) return directById;
  }

  if (rawLabel != null && rawLabel.trim().isNotEmpty) {
    final clean = cleanExpenseCategoryName(rawLabel);
    final exact = monthBudget.categories[clean];
    if (exact != null && exact > 0) return exact;
  }

  for (final entry in monthBudget.categories.entries) {
    if (entry.value <= 0) continue;
    if (category != null && resolveV3SpendCategory(entry.key) == category) {
      return entry.value;
    }
    if (rawLabel != null &&
        entry.key.trim().toLowerCase() ==
            cleanExpenseCategoryName(rawLabel).toLowerCase()) {
      return entry.value;
    }
  }
  return null;
}

/// Returns `true` when [expense] was auto-created by legacy v2
/// `SubscriptionController` (`renewOrPaySubscription` / `forecloseEmi` with
/// `logExpense: true`) for a recurring bill, subscription, or loan EMI.
///
/// In Cove v3, Spends tracks day-to-day spends only; bills and EMIs live in
/// `LocalSubscriptions` and are never counted against the spend budget.
bool isCommitmentMirrorExpense(LocalExpense expense) {
  final notes = extractExpenseNotes(expense.category);
  if (notes != null) {
    if (notes == 'Recurring subscription renewal' ||
        notes.startsWith('EMI payment via ') ||
        notes.startsWith('Preclosed EMI with full settlement of remaining ')) {
      return true;
    }
  }
  final cleanCat = cleanExpenseCategoryName(expense.category).toLowerCase();
  if (cleanCat == 'loan' || cleanCat == 'emi') {
    return true;
  }
  return false;
}

/// Returns `true` when [expense] is an active, positive day-to-day spend
/// (excluding partner transfers and bill/EMI mirror entries).
bool isDayToDaySpend(LocalExpense expense) {
  if (expense.isTransfer) return false;
  if (!expense.amount.isFinite || expense.amount <= 0.0) return false;
  if (isCommitmentMirrorExpense(expense)) return false;
  return true;
}

/// Filters [expenses] to day-to-day spends falling in [month] (`'YYYY-MM'`),
/// excluding [deletedIds], partner transfers, bill/EMI mirrors, and records
/// dated in any other month.
List<LocalExpense> filterMonthDayToDaySpends({
  required Iterable<LocalExpense> expenses,
  required String month,
  required DateTime now,
  Duration? timeZoneOffset,
  Set<String> deletedIds = const <String>{},
}) {
  final parsed = parseSpendMonthKey(month);
  final result = <LocalExpense>[];
  for (final exp in expenses) {
    if (deletedIds.contains(exp.id)) continue;
    if (!isDayToDaySpend(exp)) continue;
    final zoned = _alignToClockZone(
      exp.expenseDate,
      referenceNow: now,
      timeZoneOffset: timeZoneOffset,
    );
    if (zoned.year == parsed.year && zoned.month == parsed.month) {
      result.add(exp);
    }
  }
  return result;
}

// ============================================================================
// 1. MONTH TOTALS
// ============================================================================

/// Computed monthly spend summary (`V3.2b` item 1; `03-rules-and-maths.md` § Spends;
/// Figma `486:13469`, `486:14549`, `486:15440`).
@immutable
class MonthSpendTotals {
  /// Canonical `'YYYY-MM'` month key.
  final String month;

  /// Calendar year (`e.g. 2026`).
  final int year;

  /// Calendar month (`1..12`).
  final int monthNumber;

  /// Full month name (`'October'`).
  final String monthName;

  /// Short month name (`'Oct'`).
  final String monthShort;

  /// Number of calendar days in [month] (`28`, `29`, `30`, or `31`).
  final int daysInMonth;

  /// Elapsed days in [month] at `now` (`1..daysInMonth` in the active month so
  /// the 1st day of the month divides by `1`, `daysInMonth` for past months,
  /// `0` for future months).
  final int daysElapsed;

  /// Remaining days after today in [month] (`daysInMonth - daysElapsed`; `30` on
  /// day 1 of a 31-day month, `0` on the last day or a past month).
  final int daysRemaining;

  /// True when [month] is strictly before `now`'s calendar month.
  final bool isCompletedMonth;

  /// Count of day-to-day spends included in [spent].
  final int spendCount;

  /// Exact sum of day-to-day spends in [month] (paise preserved).
  final double spent;

  /// Positive monthly budget resolved via `V3.2a`, or `null` when unset / `0`.
  final double? budget;

  /// Daily budget allowance `round(budget / daysInMonth)` (`₹1,613` for
  /// `₹50,000` in October), or `null` when [budget] is unset.
  final int? dailyBudget;

  /// Remaining budget `budget - spent` (negative when over budget), or `null`
  /// when [budget] is unset.
  final double? left;

  /// Amount over budget (`spent - budget` when [isOverBudget], else `0.0`).
  final double overBy;

  /// Your pace `round(spent / daysElapsed)` in whole rupees (`0` when `spent == 0`).
  final int pace;

  /// Unrounded daily spend rate `spent / daysElapsed` (`0.0` when `daysElapsed == 0`).
  final double rawPace;

  /// Keep-to daily allowance `floor(left / daysRemaining)` (`0` when `left <= 0`
  /// or `daysRemaining == 0`, `null` when [budget] is unset).
  final int? keepTo;

  /// Projected date in [month] when the current [pace] passes [budget]
  /// (`floor(budget / pace)` when `pace * daysInMonth > budget` and not yet
  /// depleted; `null` if on track, unset, completed, or already over budget).
  final DateTime? runsOutDate;

  /// Actual date in [month] when the running cumulative spend first reached
  /// `>= budget` (`27 Oct` in `486:14549`; `null` when `spent < budget` or
  /// [budget] is unset).
  final DateTime? ranOutDate;

  /// True when [budget] is positive and `spent > budget`.
  final bool isOverBudget;

  /// True when [budget] is positive, not yet over budget, and [runsOutDate] is
  /// non-null (`486:13469` heading-over state).
  final bool isHeadingOver;

  /// True when [spent] exceeds the exact pro-rata share elapsed through today
  /// (`spent > budget * daysElapsed / daysInMonth`, matching `HomeSignals`).
  final bool isAheadOfProRataPace;

  /// True when [budget] is positive and `spent >= budget * warnAtShare` (`80%`
  /// default from `03-rules-and-maths.md`).
  final bool hasReachedWarnThreshold;

  const MonthSpendTotals({
    required this.month,
    required this.year,
    required this.monthNumber,
    required this.monthName,
    required this.monthShort,
    required this.daysInMonth,
    required this.daysElapsed,
    required this.daysRemaining,
    required this.isCompletedMonth,
    required this.spendCount,
    required this.spent,
    required this.budget,
    required this.dailyBudget,
    required this.left,
    required this.overBy,
    required this.pace,
    required this.rawPace,
    required this.keepTo,
    required this.runsOutDate,
    required this.ranOutDate,
    required this.isOverBudget,
    required this.isHeadingOver,
    required this.isAheadOfProRataPace,
    required this.hasReachedWarnThreshold,
  });

  /// Whether a positive monthly budget is active.
  bool get hasBudget => budget != null && budget! > 0;

  /// Unified arc endpoint date: [ranOutDate] when [isOverBudget], otherwise
  /// [runsOutDate] (`null` when lasting the whole month).
  DateTime? get budgetDepletionDate => isOverBudget ? ranOutDate : runsOutDate;

  /// Start of the next calendar month (`1 Nov` for October's `"Till 1 Nov"`).
  DateTime get nextMonthStart => DateTime(year, monthNumber + 1, 1);

  /// True when [isCompletedMonth], [hasBudget], and `spent <= budget!`
  /// (`486:15440` Celebration: budget held).
  bool get isBudgetHeld =>
      isCompletedMonth &&
      hasBudget &&
      spendAmountInPaise(spent) <= spendAmountInPaise(budget!);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MonthSpendTotals &&
          month == other.month &&
          year == other.year &&
          monthNumber == other.monthNumber &&
          daysInMonth == other.daysInMonth &&
          daysElapsed == other.daysElapsed &&
          daysRemaining == other.daysRemaining &&
          isCompletedMonth == other.isCompletedMonth &&
          spendCount == other.spendCount &&
          spendAmountInPaise(spent) == spendAmountInPaise(other.spent) &&
          budget == other.budget &&
          dailyBudget == other.dailyBudget &&
          left == other.left &&
          overBy == other.overBy &&
          pace == other.pace &&
          keepTo == other.keepTo &&
          runsOutDate == other.runsOutDate &&
          ranOutDate == other.ranOutDate &&
          isOverBudget == other.isOverBudget &&
          isHeadingOver == other.isHeadingOver &&
          isAheadOfProRataPace == other.isAheadOfProRataPace &&
          hasReachedWarnThreshold == other.hasReachedWarnThreshold;

  @override
  int get hashCode => Object.hashAll(<Object?>[
        month,
        year,
        monthNumber,
        daysInMonth,
        daysElapsed,
        daysRemaining,
        isCompletedMonth,
        spendCount,
        spendAmountInPaise(spent),
        budget,
        dailyBudget,
        pace,
        keepTo,
        runsOutDate,
        ranOutDate,
        isOverBudget,
        isHeadingOver,
        isAheadOfProRataPace,
        hasReachedWarnThreshold,
      ]);
}

/// Pure calculation of [MonthSpendTotals] for [month] (`'YYYY-MM'`).
MonthSpendTotals computeMonthSpendTotals({
  required String month,
  required Iterable<LocalExpense> expenses,
  required MonthBudget monthBudget,
  required DateTime now,
  Duration? timeZoneOffset,
  Set<String> deletedIds = const <String>{},
  double warnAtShare = kDefaultBudgetWarnAtShare,
}) {
  final parsed = parseSpendMonthKey(month);
  final year = parsed.year;
  final monthNum = parsed.month;
  final dim = daysInCalendarMonth(year, monthNum);
  final mName = fullSpendMonthName(monthNum);
  final mShort = shortSpendMonthName(monthNum);

  final zonedNow = _resolveZonedNow(now, timeZoneOffset: timeZoneOffset);
  final monthCmp = year != zonedNow.year
      ? year.compareTo(zonedNow.year)
      : monthNum.compareTo(zonedNow.month);

  final bool isCompletedMonth = monthCmp < 0;
  final int daysElapsed;
  if (monthCmp == 0) {
    daysElapsed = zonedNow.day.clamp(1, dim);
  } else if (monthCmp < 0) {
    daysElapsed = dim;
  } else {
    daysElapsed = 0;
  }
  final daysRemaining = math.max(0, dim - daysElapsed);

  final monthSpends = filterMonthDayToDaySpends(
    expenses: expenses,
    month: month,
    now: now,
    timeZoneOffset: timeZoneOffset,
    deletedIds: deletedIds,
  );

  final dayBuckets = List<double>.filled(dim, 0.0);
  var rawSpent = 0.0;
  for (final exp in monthSpends) {
    rawSpent += exp.amount;
    final zonedExp = _alignToClockZone(
      exp.expenseDate,
      referenceNow: now,
      timeZoneOffset: timeZoneOffset,
    );
    final idx = (zonedExp.day - 1).clamp(0, dim - 1);
    dayBuckets[idx] += exp.amount;
  }
  // Normalize to clean paise precision so sums like `0.1 + 0.2` equal `0.3`.
  final spent = spendAmountInPaise(rawSpent) / 100.0;

  final budget = monthBudget.effectiveTotal;
  final hasBudget = budget != null && budget > 0.0;
  final dailyBudget = hasBudget ? roundSpendHalfUp(budget / dim) : null;

  final rawPace = daysElapsed > 0 ? spent / daysElapsed : 0.0;
  final pace = daysElapsed > 0 ? roundSpendHalfUp(rawPace) : 0;

  double? left;
  var overBy = 0.0;
  var isOverBudget = false;
  int? keepTo;
  DateTime? runsOutDate;
  DateTime? ranOutDate;
  var isAheadOfProRataPace = false;
  var hasReachedWarnThreshold = false;

  if (hasBudget) {
    final leftPaise = spendAmountInPaise(budget - spent);
    left = leftPaise / 100.0;
    isOverBudget = leftPaise < 0;
    overBy = isOverBudget ? (-leftPaise) / 100.0 : 0.0;

    keepTo = (left > 0.0 && daysRemaining > 0)
        ? (left / daysRemaining + 1e-11).floor()
        : 0;

    final budgetPaise = spendAmountInPaise(budget);
    final spentPaise = spendAmountInPaise(spent);

    if (spentPaise >= budgetPaise) {
      var runningPaise = 0;
      for (var i = 0; i < dim; i++) {
        runningPaise += spendAmountInPaise(dayBuckets[i]);
        if (runningPaise >= budgetPaise) {
          ranOutDate = DateTime(year, monthNum, i + 1);
          break;
        }
      }
      ranOutDate ??= DateTime(year, monthNum, math.max(1, daysElapsed));
    } else if (!isCompletedMonth &&
        daysElapsed > 0 &&
        daysElapsed < dim &&
        pace > 0 &&
        pace * dim > budget) {
      final rawRunOutDay = (budget / pace).floor();
      final clampedDay = rawRunOutDay.clamp(daysElapsed, dim);
      runsOutDate = DateTime(year, monthNum, clampedDay);
    }

    if (daysElapsed > 0) {
      final allowedSoFar = budget * daysElapsed / dim;
      isAheadOfProRataPace =
          spendAmountInPaise(spent) > spendAmountInPaise(allowedSoFar);
    }
    hasReachedWarnThreshold = spent >= budget * warnAtShare - 1e-9;
  }

  return MonthSpendTotals(
    month: month,
    year: year,
    monthNumber: monthNum,
    monthName: mName,
    monthShort: mShort,
    daysInMonth: dim,
    daysElapsed: daysElapsed,
    daysRemaining: daysRemaining,
    isCompletedMonth: isCompletedMonth,
    spendCount: monthSpends.length,
    spent: spent,
    budget: budget,
    dailyBudget: dailyBudget,
    left: left,
    overBy: overBy,
    pace: pace,
    rawPace: rawPace,
    keepTo: keepTo,
    runsOutDate: runsOutDate,
    ranOutDate: ranOutDate,
    isOverBudget: isOverBudget,
    isHeadingOver: !isOverBudget && runsOutDate != null,
    isAheadOfProRataPace: isAheadOfProRataPace,
    hasReachedWarnThreshold: hasReachedWarnThreshold,
  );
}

// ============================================================================
// 2. WHO SPENT
// ============================================================================

/// Returns `true` when [expense] was paid by the viewer (`03-rules-and-maths.md`:
/// `"for both" spends are shown under who paid`).
bool isSpendPaidByViewer(
  LocalExpense expense, {
  required String? currentUserId,
  String? viewerName,
}) {
  final rawPaidBy = expense.paidBy.trim();
  if (rawPaidBy.isEmpty) return true;
  if (currentUserId != null &&
      currentUserId.isNotEmpty &&
      rawPaidBy == currentUserId) {
    return true;
  }
  final lower = rawPaidBy.toLowerCase();
  if (lower == 'me' || lower == 'you') return true;
  if (currentUserId == null && lower == 'user_alex') return true;
  if (viewerName != null &&
      viewerName.trim().isNotEmpty &&
      lower == viewerName.trim().toLowerCase()) {
    return true;
  }
  return false;
}

/// Share and total for one person in `WHO SPENT` (`486:13469`, `486:14549`).
@immutable
class PersonSpendShare {
  /// Display label (`'You'` or partner's name such as `'Ancy'`).
  final String label;

  /// Amount paid by this person in the month.
  final double amount;

  /// Whole-number share (`0..100`) rounded via [largestRemainderShares].
  final int sharePercent;

  /// Count of spends paid by this person in the month.
  final int spendCount;

  const PersonSpendShare({
    required this.label,
    required this.amount,
    required this.sharePercent,
    required this.spendCount,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PersonSpendShare &&
          label == other.label &&
          spendAmountInPaise(amount) == spendAmountInPaise(other.amount) &&
          sharePercent == other.sharePercent &&
          spendCount == other.spendCount;

  @override
  int get hashCode => Object.hash(
        label,
        spendAmountInPaise(amount),
        sharePercent,
        spendCount,
      );
}

/// Two-person `WHO SPENT` breakdown (`V3.2b` item 2).
@immutable
class WhoSpentSummary {
  final PersonSpendShare viewer;
  final PersonSpendShare partner;
  final double totalSpent;

  const WhoSpentSummary({
    required this.viewer,
    required this.partner,
    required this.totalSpent,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WhoSpentSummary &&
          viewer == other.viewer &&
          partner == other.partner &&
          spendAmountInPaise(totalSpent) ==
              spendAmountInPaise(other.totalSpent);

  @override
  int get hashCode =>
      Object.hash(viewer, partner, spendAmountInPaise(totalSpent));
}

/// Computes [WhoSpentSummary] for [monthSpends], using [largestRemainderShares]
/// so `viewer.sharePercent + partner.sharePercent == 100` whenever
/// `totalSpent > 0` (and `0 + 0 == 0` when no spends exist).
WhoSpentSummary computeWhoSpent({
  required Iterable<LocalExpense> monthSpends,
  required String? currentUserId,
  String viewerLabel = 'You',
  String partnerLabel = kYourPartner,
  String? viewerProfileName,
  Set<String> deletedIds = const <String>{},
}) {
  var viewerRaw = 0.0;
  var partnerRaw = 0.0;
  var viewerCount = 0;
  var partnerCount = 0;

  for (final exp in monthSpends) {
    if (deletedIds.contains(exp.id) || !isDayToDaySpend(exp)) continue;
    final byViewer = isSpendPaidByViewer(
      exp,
      currentUserId: currentUserId,
      viewerName: viewerProfileName,
    );
    if (byViewer) {
      viewerRaw += exp.amount;
      viewerCount++;
    } else {
      partnerRaw += exp.amount;
      partnerCount++;
    }
  }

  final viewerAmount = spendAmountInPaise(viewerRaw) / 100.0;
  final partnerAmount = spendAmountInPaise(partnerRaw) / 100.0;
  final total = spendAmountInPaise(viewerAmount + partnerAmount) / 100.0;
  final shares = largestRemainderShares(<num>[viewerAmount, partnerAmount]);

  return WhoSpentSummary(
    viewer: PersonSpendShare(
      label: viewerLabel,
      amount: viewerAmount,
      sharePercent: shares[0],
      spendCount: viewerCount,
    ),
    partner: PersonSpendShare(
      label: partnerLabel,
      amount: partnerAmount,
      sharePercent: shares[1],
      spendCount: partnerCount,
    ),
    totalSpent: total,
  );
}

// ============================================================================
// 3. PER-CATEGORY ROWS
// ============================================================================

/// Computed row for one category on the Spends `Categories` tab (`V3.2b` item 3;
/// `486:13469`, `486:14549`, `486:13978`).
@immutable
class CategorySpendRow {
  /// Canonical category enum when mapped, or `null` for an unmapped legacy name.
  final V3SpendCategory? category;

  /// Canonical category label (`'Eating out'`, `'Groceries'`, ...).
  final String label;

  /// Number of day-to-day spends in this category during the month.
  final int spendCount;

  /// Total rupee amount spent in this category during the month.
  final double total;

  /// Whole-number percent share (`0..100`) rounded via [largestRemainderShares]
  /// across all rows so non-empty rows sum to `100`.
  final int sharePercent;

  /// Positive monthly category budget from `MonthBudget`, or `null` when unset.
  final double? budget;

  /// Remaining category budget `budget - total` (negative when over), or `null`
  /// when [budget] is unset.
  final double? left;

  /// Positive over-budget delta `total - budget` when [isOverBudget], else `null`.
  final double? overAmount;

  /// True when [budget] is positive and `total > budget`.
  final bool isOverBudget;

  const CategorySpendRow({
    required this.category,
    required this.label,
    required this.spendCount,
    required this.total,
    required this.sharePercent,
    required this.budget,
    required this.left,
    required this.overAmount,
    required this.isOverBudget,
  });

  /// Whether this category has an active positive monthly budget.
  bool get hasBudget => budget != null && budget! > 0.0;

  /// Decorative swatch colour (`V3Colors.category*`, v2 `CoveTokens.light.category*`,
  /// or neutral [V3Colors.mid]).
  Color get color => category?.color ?? resolveV3SpendCategoryColor(label);

  /// WCAG `>= 3.0:1` mark colour (`V3Colors.category*Mark`, v2
  /// `CoveTokens.light.category*`, or [V3Colors.midMark]).
  Color get markColor =>
      category?.markColor ?? resolveV3SpendCategoryMarkColor(label);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CategorySpendRow &&
          category == other.category &&
          label == other.label &&
          spendCount == other.spendCount &&
          spendAmountInPaise(total) == spendAmountInPaise(other.total) &&
          sharePercent == other.sharePercent &&
          budget == other.budget &&
          left == other.left &&
          overAmount == other.overAmount &&
          isOverBudget == other.isOverBudget;

  @override
  int get hashCode => Object.hash(
        category,
        label,
        spendCount,
        spendAmountInPaise(total),
        sharePercent,
        budget,
        left,
        overAmount,
        isOverBudget,
      );
}

class _CategoryAccumulator {
  final V3SpendCategory? category;
  final String label;
  int count = 0;
  double rawTotal = 0.0;

  _CategoryAccumulator({required this.category, required this.label});
}

/// Computes per-category rows sorted by [CategorySpendRow.total] descending,
/// with side-by-side shares computed via [largestRemainderShares] so they sum
/// to `100`.
List<CategorySpendRow> computeCategorySpendRows({
  required Iterable<LocalExpense> monthSpends,
  required MonthBudget monthBudget,
  Set<String> deletedIds = const <String>{},
}) {
  final buckets = <String, _CategoryAccumulator>{};

  for (final exp in monthSpends) {
    if (deletedIds.contains(exp.id) || !isDayToDaySpend(exp)) continue;
    final canonical = resolveV3SpendCategory(exp.category);
    final label = canonical?.label ?? cleanExpenseCategoryName(exp.category);
    final bucketKey = canonical != null
        ? 'canonical:${canonical.id}'
        : 'legacy:${label.toLowerCase()}';
    final bucket = buckets.putIfAbsent(
      bucketKey,
      () => _CategoryAccumulator(category: canonical, label: label),
    );
    bucket.count += 1;
    bucket.rawTotal += exp.amount;
  }

  if (buckets.isEmpty) {
    return const <CategorySpendRow>[];
  }

  final sorted = buckets.values.toList()
    ..sort((a, b) {
      final aCanonical = a.category != null;
      final bCanonical = b.category != null;
      if (aCanonical != bCanonical) {
        return aCanonical ? -1 : 1;
      }
      if (!aCanonical) {
        final countCmp = b.count.compareTo(a.count);
        if (countCmp != 0) return countCmp;
      }
      final totalCmp =
          spendAmountInPaise(b.rawTotal).compareTo(spendAmountInPaise(a.rawTotal));
      if (totalCmp != 0) return totalCmp;
      final countCmp = b.count.compareTo(a.count);
      if (countCmp != 0) return countCmp;
      return a.label.compareTo(b.label);
    });

  final totals = sorted
      .map((b) => spendAmountInPaise(b.rawTotal) / 100.0)
      .toList(growable: false);
  final shares = largestRemainderShares(totals);

  return List<CategorySpendRow>.unmodifiable(
    List<CategorySpendRow>.generate(sorted.length, (i) {
      final item = sorted[i];
      final total = totals[i];
      final catBudget = lookupCategoryBudget(
        monthBudget,
        category: item.category,
        rawLabel: item.label,
      );
      double? left;
      double? overAmount;
      var isOver = false;
      if (catBudget != null && catBudget > 0.0) {
        final leftPaise = spendAmountInPaise(catBudget - total);
        left = leftPaise / 100.0;
        isOver = leftPaise < 0;
        overAmount = isOver ? (-leftPaise) / 100.0 : null;
      }
      return CategorySpendRow(
        category: item.category,
        label: item.label,
        spendCount: item.count,
        total: total,
        sharePercent: shares[i],
        budget: catBudget,
        left: left,
        overAmount: overAmount,
        isOverBudget: isOver,
      );
    }),
  );
}

// ============================================================================
// 4. BIGGEST SPENDS & FULL LIST FOR SEE ALL / ALL TAB
// ============================================================================

/// Sorts day-to-day spends by `amount` descending (ties broken newest-first,
/// then `createdAt` descending, then `id`).
List<LocalExpense> sortSpendsByAmountDesc(
  Iterable<LocalExpense> spends, {
  Set<String> deletedIds = const <String>{},
  double Function(LocalExpense)? amountOf,
}) {
  final amt = amountOf ?? (LocalExpense e) => e.amount;
  final filtered = <LocalExpense>[
    for (final exp in spends)
      if (!deletedIds.contains(exp.id) && isDayToDaySpend(exp)) exp,
  ];
  filtered.sort((a, b) {
    final amtCmp =
        spendAmountInPaise(amt(b)).compareTo(spendAmountInPaise(amt(a)));
    if (amtCmp != 0) return amtCmp;
    final dateCmp = b.expenseDate.compareTo(a.expenseDate);
    if (dateCmp != 0) return dateCmp;
    final createdCmp = b.createdAt.compareTo(a.createdAt);
    if (createdCmp != 0) return createdCmp;
    return a.id.compareTo(b.id);
  });
  return List<LocalExpense>.unmodifiable(filtered);
}

/// Sorts day-to-day spends newest-first (`expenseDate` descending, then
/// `createdAt` descending, then `id`).
List<LocalExpense> sortSpendsByDateDesc(
  Iterable<LocalExpense> spends, {
  Set<String> deletedIds = const <String>{},
}) {
  final filtered = <LocalExpense>[
    for (final exp in spends)
      if (!deletedIds.contains(exp.id) && isDayToDaySpend(exp)) exp,
  ];
  filtered.sort((a, b) {
    final dateCmp = b.expenseDate.compareTo(a.expenseDate);
    if (dateCmp != 0) return dateCmp;
    final createdCmp = b.createdAt.compareTo(a.createdAt);
    if (createdCmp != 0) return createdCmp;
    return b.id.compareTo(a.id);
  });
  return List<LocalExpense>.unmodifiable(filtered);
}

/// Single day group on the Spends `All` tab (`486:13798`).
@immutable
class DaySpendGroup {
  final DateTime date;
  final int day;
  final bool isToday;
  final double dayTotal;
  final List<LocalExpense> spends;

  DaySpendGroup({
    required this.date,
    required this.day,
    required this.isToday,
    required this.dayTotal,
    required List<LocalExpense> spends,
  }) : spends = List<LocalExpense>.unmodifiable(spends);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DaySpendGroup &&
          date == other.date &&
          day == other.day &&
          isToday == other.isToday &&
          spendAmountInPaise(dayTotal) == spendAmountInPaise(other.dayTotal) &&
          listEquals(spends, other.spends);

  @override
  int get hashCode => Object.hash(
        date,
        day,
        isToday,
        spendAmountInPaise(dayTotal),
        Object.hashAll(spends),
      );
}

/// Groups [monthSpends] by calendar day in descending day order (`newest first`),
/// with spends inside each day also ordered newest-first.
List<DaySpendGroup> groupSpendsByDayDesc({
  required Iterable<LocalExpense> monthSpends,
  required DateTime now,
  Duration? timeZoneOffset,
  Set<String> deletedIds = const <String>{},
  double Function(LocalExpense)? amountOf,
}) {
  final amt = amountOf ?? (LocalExpense e) => e.amount;
  final zonedNow = _resolveZonedNow(now, timeZoneOffset: timeZoneOffset);
  final sorted = sortSpendsByDateDesc(monthSpends, deletedIds: deletedIds);
  if (sorted.isEmpty) return const <DaySpendGroup>[];

  final map = <DateTime, List<LocalExpense>>{};
  for (final exp in sorted) {
    final zoned = _alignToClockZone(
      exp.expenseDate,
      referenceNow: now,
      timeZoneOffset: timeZoneOffset,
    );
    final dayDate = DateTime(zoned.year, zoned.month, zoned.day);
    (map[dayDate] ??= <LocalExpense>[]).add(exp);
  }

  final keys = map.keys.toList()..sort((a, b) => b.compareTo(a));
  return List<DaySpendGroup>.unmodifiable(
    keys.map((dayDate) {
      final list = map[dayDate]!;
      final rawDaySum = list.fold<double>(0.0, (sum, e) => sum + amt(e));
      final isToday = dayDate.year == zonedNow.year &&
          dayDate.month == zonedNow.month &&
          dayDate.day == zonedNow.day;
      return DaySpendGroup(
        date: dayDate,
        day: dayDate.day,
        isToday: isToday,
        dayTotal: spendAmountInPaise(rawDaySum) / 100.0,
        spends: list,
      );
    }),
  );
}

/// `Biggest spends` block + full `See all` / `All` lists (`V3.2b` item 4;
/// `486:13469`, `486:14549`, `486:13798`, `spends.js` lines 120-124).
@immutable
class BiggestSpendsSummary {
  /// Top up-to-three spends ordered by amount descending.
  final List<LocalExpense> topThree;

  /// Sum of [topThree] amounts.
  final double topThreeTotal;

  /// Total month day-to-day spends against which [topThreeSharePercent] is measured.
  final double monthTotal;

  /// Whole-number share of [topThreeTotal] out of [monthTotal] (`43` in
  /// `"43% of all spends"`, `32` in `"32% of all spends"`).
  final int topThreeSharePercent;

  /// Full list of the month's spends ordered by amount descending (`See all`
  /// from Biggest spends, `V3.2g` item 2).
  final List<LocalExpense> allByAmount;

  /// Full list of the month's spends ordered newest-first (`All` tab, `V3.2h`).
  final List<LocalExpense> allByDateDesc;

  BiggestSpendsSummary({
    required List<LocalExpense> topThree,
    required this.topThreeTotal,
    required this.monthTotal,
    required this.topThreeSharePercent,
    required List<LocalExpense> allByAmount,
    required List<LocalExpense> allByDateDesc,
  })  : topThree = List<LocalExpense>.unmodifiable(topThree),
        allByAmount = List<LocalExpense>.unmodifiable(allByAmount),
        allByDateDesc = List<LocalExpense>.unmodifiable(allByDateDesc);

  /// Section right readout string verbatim from Figma (`"43% of all spends"`).
  String get shareLabel => '$topThreeSharePercent% of all spends';

  /// Matches `spends.js` line 121 (`S.spends.length >= 3`).
  bool get hasMinimumForSection => allByAmount.length >= 3;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BiggestSpendsSummary &&
          listEquals(topThree, other.topThree) &&
          spendAmountInPaise(topThreeTotal) ==
              spendAmountInPaise(other.topThreeTotal) &&
          spendAmountInPaise(monthTotal) ==
              spendAmountInPaise(other.monthTotal) &&
          topThreeSharePercent == other.topThreeSharePercent &&
          listEquals(allByAmount, other.allByAmount) &&
          listEquals(allByDateDesc, other.allByDateDesc);

  @override
  int get hashCode => Object.hash(
        Object.hashAll(topThree),
        spendAmountInPaise(topThreeTotal),
        spendAmountInPaise(monthTotal),
        topThreeSharePercent,
        Object.hashAll(allByAmount),
        Object.hashAll(allByDateDesc),
      );
}

/// Computes [BiggestSpendsSummary] for [monthSpends].
BiggestSpendsSummary computeBiggestSpends({
  required Iterable<LocalExpense> monthSpends,
  Set<String> deletedIds = const <String>{},
  double Function(LocalExpense)? amountOf,
}) {
  final amt = amountOf ?? (LocalExpense e) => e.amount;
  final byAmount = sortSpendsByAmountDesc(
    monthSpends,
    deletedIds: deletedIds,
    amountOf: amountOf,
  );
  final byDateDesc = sortSpendsByDateDesc(monthSpends, deletedIds: deletedIds);
  final top3 = byAmount.take(3).toList(growable: false);

  final rawMonthTotal = byAmount.fold<double>(0.0, (s, e) => s + amt(e));
  final rawTopTotal = top3.fold<double>(0.0, (s, e) => s + amt(e));
  final monthTotal = spendAmountInPaise(rawMonthTotal) / 100.0;
  final topTotal = spendAmountInPaise(rawTopTotal) / 100.0;

  final sharePct = (monthTotal > 0.0 && topTotal > 0.0)
      ? roundSpendHalfUp((topTotal / monthTotal) * 100.0).clamp(0, 100)
      : 0;

  return BiggestSpendsSummary(
    topThree: top3,
    topThreeTotal: topTotal,
    monthTotal: monthTotal,
    topThreeSharePercent: sharePct,
    allByAmount: byAmount,
    allByDateDesc: byDateDesc,
  );
}

// ============================================================================
// 5. DAILY SERIES FOR THE DAILY TAB
// ============================================================================

/// Single calendar day entry in [DailySpendSeries] (`V3.2b` item 5; `486:13618`,
/// `486:13246`).
@immutable
class DailySpendPoint {
  /// Day of month (`1..daysInMonth`).
  final int day;

  /// Calendar date (`DateTime(year, month, day)`).
  final DateTime date;

  /// Total day-to-day spends logged on this day (`0.0` on quiet days).
  final double dayTotal;

  /// Running cumulative spend from day `1` through [day] across the month.
  final double cumulativeTotal;

  /// Running cumulative spend up to today (`null` for [isFuture] days so a
  /// cumulative line stops at today instead of flat-lining across future days).
  final double? elapsedCumulativeTotal;

  /// Count of spends on this day.
  final int spendCount;

  /// Day's spends ordered newest-first (for the Day sheet `486:13246`).
  final List<LocalExpense> spends;

  /// True when [date] matches `now`'s calendar day.
  final bool isToday;

  /// True when [date] is strictly after `now` in the active month.
  final bool isFuture;

  /// True when `!isFuture`, a positive daily budget exists, and
  /// `dayTotal > dailyBudget`.
  final bool isOverDailyBudget;

  DailySpendPoint({
    required this.day,
    required this.date,
    required this.dayTotal,
    required this.cumulativeTotal,
    required this.elapsedCumulativeTotal,
    required this.spendCount,
    required List<LocalExpense> spends,
    required this.isToday,
    required this.isFuture,
    required this.isOverDailyBudget,
  }) : spends = List<LocalExpense>.unmodifiable(spends);

  /// True when zero spends were logged on this day.
  bool get isQuiet => spendCount == 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailySpendPoint &&
          day == other.day &&
          date == other.date &&
          spendAmountInPaise(dayTotal) == spendAmountInPaise(other.dayTotal) &&
          spendAmountInPaise(cumulativeTotal) ==
              spendAmountInPaise(other.cumulativeTotal) &&
          elapsedCumulativeTotal == other.elapsedCumulativeTotal &&
          spendCount == other.spendCount &&
          listEquals(spends, other.spends) &&
          isToday == other.isToday &&
          isFuture == other.isFuture &&
          isOverDailyBudget == other.isOverDailyBudget;

  @override
  int get hashCode => Object.hash(
        day,
        date,
        spendAmountInPaise(dayTotal),
        spendAmountInPaise(cumulativeTotal),
        elapsedCumulativeTotal,
        spendCount,
        Object.hashAll(spends),
        isToday,
        isFuture,
        isOverDailyBudget,
      );
}

/// Full daily spend & cumulative series for [month] (`V3.2b` item 5; `486:13618`).
@immutable
class DailySpendSeries {
  final String month;
  final int year;
  final int monthNumber;
  final int daysInMonth;

  /// Leading blank cells (`0..6`) before day `1` in a Monday-first `M T W T F S S`
  /// week grid (`DateTime(year, monthNumber, 1).weekday - 1`; `3` for Thu 1 Oct 2026).
  final int leadingWeekdayOffset;

  /// Daily budget allowance `round(budget / daysInMonth)`, or `null` when unset.
  final int? dailyBudget;

  /// Ordered points for days `1..daysInMonth`.
  final List<DailySpendPoint> days;

  DailySpendSeries({
    required this.month,
    required this.year,
    required this.monthNumber,
    required this.daysInMonth,
    required this.leadingWeekdayOffset,
    required this.dailyBudget,
    required List<DailySpendPoint> days,
  }) : days = List<DailySpendPoint>.unmodifiable(days);

  /// Convenience getter for the cumulative line values across all days.
  List<double> get cumulativeLine =>
      days.map((d) => d.cumulativeTotal).toList(growable: false);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailySpendSeries &&
          month == other.month &&
          year == other.year &&
          monthNumber == other.monthNumber &&
          daysInMonth == other.daysInMonth &&
          leadingWeekdayOffset == other.leadingWeekdayOffset &&
          dailyBudget == other.dailyBudget &&
          listEquals(days, other.days);

  @override
  int get hashCode => Object.hash(
        month,
        year,
        monthNumber,
        daysInMonth,
        leadingWeekdayOffset,
        dailyBudget,
        Object.hashAll(days),
      );
}

/// Computes [DailySpendSeries] for [month] (`'YYYY-MM'`).
DailySpendSeries computeDailySpendSeries({
  required String month,
  required Iterable<LocalExpense> expenses,
  required MonthBudget monthBudget,
  required DateTime now,
  Duration? timeZoneOffset,
  Set<String> deletedIds = const <String>{},
  double Function(LocalExpense)? amountOf,
}) {
  final amt = amountOf ?? (LocalExpense e) => e.amount;
  final parsed = parseSpendMonthKey(month);
  final year = parsed.year;
  final monthNum = parsed.month;
  final dim = daysInCalendarMonth(year, monthNum);
  final firstDay = DateTime(year, monthNum, 1);
  final leadingOffset = firstDay.weekday - 1;

  final zonedNow = _resolveZonedNow(now, timeZoneOffset: timeZoneOffset);
  final todayDate = DateTime(zonedNow.year, zonedNow.month, zonedNow.day);

  final budget = monthBudget.effectiveTotal;
  final dailyBudget =
      (budget != null && budget > 0.0) ? roundSpendHalfUp(budget / dim) : null;

  final monthSpends = filterMonthDayToDaySpends(
    expenses: expenses,
    month: month,
    now: now,
    timeZoneOffset: timeZoneOffset,
    deletedIds: deletedIds,
  );

  final perDayLists = List<List<LocalExpense>>.generate(
    dim,
    (_) => <LocalExpense>[],
    growable: false,
  );
  for (final exp in sortSpendsByDateDesc(monthSpends)) {
    final zonedExp = _alignToClockZone(
      exp.expenseDate,
      referenceNow: now,
      timeZoneOffset: timeZoneOffset,
    );
    final idx = (zonedExp.day - 1).clamp(0, dim - 1);
    perDayLists[idx].add(exp);
  }

  final points = <DailySpendPoint>[];
  var runningPaise = 0;

  for (var i = 0; i < dim; i++) {
    final dayNum = i + 1;
    final date = DateTime(year, monthNum, dayNum);
    final dayList = perDayLists[i];
    final rawDaySum = dayList.fold<double>(0.0, (s, e) => s + amt(e));
    final dayPaise = spendAmountInPaise(rawDaySum);
    runningPaise += dayPaise;

    final dayTotal = dayPaise / 100.0;
    final cumulative = runningPaise / 100.0;
    final isToday = date == todayDate;
    final isFuture = date.isAfter(todayDate);
    final isOverDaily = !isFuture &&
        dailyBudget != null &&
        dailyBudget > 0 &&
        spendAmountInPaise(dayTotal) > spendAmountInPaise(dailyBudget);

    points.add(
      DailySpendPoint(
        day: dayNum,
        date: date,
        dayTotal: dayTotal,
        cumulativeTotal: cumulative,
        elapsedCumulativeTotal: isFuture ? null : cumulative,
        spendCount: dayList.length,
        spends: dayList,
        isToday: isToday,
        isFuture: isFuture,
        isOverDailyBudget: isOverDaily,
      ),
    );
  }

  return DailySpendSeries(
    month: month,
    year: year,
    monthNumber: monthNum,
    daysInMonth: dim,
    leadingWeekdayOffset: leadingOffset,
    dailyBudget: dailyBudget,
    days: points,
  );
}

// ============================================================================
// 6. ADD-TIME HINTS (NO "MONEY LEFT" — INCOME IS PHASE 3)
// ============================================================================

/// Kind of live add-spend hint displayed beneath the typed amount on Step 1
/// (`V3.2b` item 6a-b, `V3.2d` item 3; `486:15924`, `486:14414`, `486:14477`).
enum AddSpendHintKind {
  /// Crosses the selected category's budget (`486:14477`, burnt).
  takesCategoryOverBudget,

  /// Crosses the overall monthly budget (`486:14414`, burnt).
  takesMonthOverBudget,

  /// Month was already over budget prior to this spend (`03-rules-and-maths.md` #3, burnt).
  monthAlreadyOverBudget,

  /// Big-spend pause when `amount >= 3 × dailyBudget` (`486:15924`, ink).
  bigSpendPause,
}

/// Structured live hint returned while typing a spend amount (`V3.2b` item 6a-b).
@immutable
class AddSpendLiveHint {
  final AddSpendHintKind kind;

  /// Complete verbatim UI sentence (`"That’s 4 days of budget. Worth it? Then go ahead."`,
  /// `"This takes October ₹840 over budget."`, or
  /// `"This takes Eating out ₹350 over its ₹4,000 budget."`).
  final String text;

  /// True when the hint renders in `V3Colors.burnt` (`takesCategoryOverBudget`,
  /// `takesMonthOverBudget`, `monthAlreadyOverBudget`); `false` for `bigSpendPause`.
  final bool isWarning;

  /// Computed `N` in `"That’s N days of budget..."` when [kind] is
  /// [AddSpendHintKind.bigSpendPause].
  final int? daysOfBudget;

  /// Daily budget `round(budget / daysInMonth)` used for [daysOfBudget].
  final int? dailyBudget;

  /// Computed rupee overage (`₹840`, `₹350`) for over-budget hints.
  final double? overAmount;

  /// Category or monthly budget ceiling (`₹4,000`, `₹50,000`) for over-budget hints.
  final double? budgetAmount;

  /// Target month or category name (`'October'`, `'Eating out'`).
  final String? subjectLabel;

  const AddSpendLiveHint({
    required this.kind,
    required this.text,
    required this.isWarning,
    this.daysOfBudget,
    this.dailyBudget,
    this.overAmount,
    this.budgetAmount,
    this.subjectLabel,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AddSpendLiveHint &&
          kind == other.kind &&
          text == other.text &&
          isWarning == other.isWarning &&
          daysOfBudget == other.daysOfBudget &&
          dailyBudget == other.dailyBudget &&
          overAmount == other.overAmount &&
          budgetAmount == other.budgetAmount &&
          subjectLabel == other.subjectLabel;

  @override
  int get hashCode => Object.hash(
        kind,
        text,
        isWarning,
        daysOfBudget,
        dailyBudget,
        overAmount,
        budgetAmount,
        subjectLabel,
      );
}

/// (6a) Big-spend pause hint (`03-rules-and-maths.md` line 39, `05-copy.md`
/// line 35, `wave1.js` lines 263-264, Figma `486:15924`).
///
/// - Threshold: `amount >= 3 × dailyBudget`, where
///   `dailyBudget = round(monthlyBudget / daysInMonth)`.
/// - Days count: `N = round(amount / dailyBudget)`.
/// - Copy: `"That’s N days of budget. Worth it? Then go ahead."`
/// - Returns `null` when no positive [monthlyBudget] is set or below threshold.
AddSpendLiveHint? computeBigSpendHint({
  required double amount,
  required double? monthlyBudget,
  required int daysInMonth,
}) {
  if (!amount.isFinite ||
      amount <= 0.0 ||
      monthlyBudget == null ||
      !monthlyBudget.isFinite ||
      monthlyBudget <= 0.0 ||
      daysInMonth <= 0) {
    return null;
  }

  final daily = roundSpendHalfUp(monthlyBudget / daysInMonth);
  if (daily <= 0) return null;

  if (spendAmountInPaise(amount) <
      spendAmountInPaise(kBigSpendDailyMultiple * daily)) {
    return null;
  }

  final days = math.max(
    kBigSpendDailyMultiple,
    roundSpendHalfUp(amount / daily),
  );

  return AddSpendLiveHint(
    kind: AddSpendHintKind.bigSpendPause,
    text: 'That’s $days days of budget. Worth it? Then go ahead.',
    isWarning: false,
    daysOfBudget: days,
    dailyBudget: daily,
  );
}

/// (6b-1) Month over-budget hint (`03-rules-and-maths.md` lines 36 & 38,
/// `spends.js` lines 256 & 259, Figma `486:14414`).
///
/// - When `baseSpent <= monthlyBudget` and `baseSpent + amount > monthlyBudget`:
///   returns `"This takes <Month> ₹<over> over budget."`
/// - When [includeAlreadyOver] is `true` and `baseSpent > monthlyBudget`:
///   returns `"<Month> is ₹<over> over budget after this."`
/// - Formats `<over>` through [formatCoveAmount] (full Indian grouping, clean
///   paise when present).
AddSpendLiveHint? computeMonthOverBudgetHint({
  required double amount,
  required double spentSoFar,
  required double? monthlyBudget,
  required String monthName,
  double? editingPreviousAmount,
  bool includeAlreadyOver = false,
}) {
  if (!amount.isFinite ||
      amount <= 0.0 ||
      monthlyBudget == null ||
      !monthlyBudget.isFinite ||
      monthlyBudget <= 0.0) {
    return null;
  }

  final base = math.max(
    0.0,
    spentSoFar - (editingPreviousAmount ?? 0.0),
  );
  final after = base + amount;
  final budgetPaise = spendAmountInPaise(monthlyBudget);
  final basePaise = spendAmountInPaise(base);
  final afterPaise = spendAmountInPaise(after);

  if (afterPaise <= budgetPaise) return null;

  final overAmount = (afterPaise - budgetPaise) / 100.0;
  final formattedOver = formatCoveAmount(overAmount);

  if (basePaise <= budgetPaise) {
    return AddSpendLiveHint(
      kind: AddSpendHintKind.takesMonthOverBudget,
      text: 'This takes $monthName ₹$formattedOver over budget.',
      isWarning: true,
      overAmount: overAmount,
      budgetAmount: monthlyBudget,
      subjectLabel: monthName,
    );
  }

  if (!includeAlreadyOver) return null;

  return AddSpendLiveHint(
    kind: AddSpendHintKind.monthAlreadyOverBudget,
    text: '$monthName is ₹$formattedOver over budget after this.',
    isWarning: true,
    overAmount: overAmount,
    budgetAmount: monthlyBudget,
    subjectLabel: monthName,
  );
}

/// (6b-2) Category over-budget hint (`03-rules-and-maths.md` line 37,
/// `spends.js` line 258, Figma `486:14477`).
///
/// - When `baseCategorySpent <= categoryBudget` and
///   `baseCategorySpent + amount > categoryBudget`:
///   returns `"This takes <Category> ₹<over> over its ₹<budget> budget."`
/// - Returns `null` when [categoryBudget] is unset / `0`, when not crossing,
///   or when the category was already over budget prior to this spend.
AddSpendLiveHint? computeCategoryOverBudgetHint({
  required double amount,
  required String categoryLabel,
  required double categorySpentSoFar,
  required double? categoryBudget,
  double? editingPreviousCategoryAmount,
}) {
  if (!amount.isFinite ||
      amount <= 0.0 ||
      categoryBudget == null ||
      !categoryBudget.isFinite ||
      categoryBudget <= 0.0) {
    return null;
  }

  final base = math.max(
    0.0,
    categorySpentSoFar - (editingPreviousCategoryAmount ?? 0.0),
  );
  final after = base + amount;
  final budgetPaise = spendAmountInPaise(categoryBudget);
  final basePaise = spendAmountInPaise(base);
  final afterPaise = spendAmountInPaise(after);

  if (basePaise > budgetPaise || afterPaise <= budgetPaise) {
    return null;
  }

  final overAmount = (afterPaise - budgetPaise) / 100.0;
  final formattedOver = formatCoveAmount(overAmount);
  final formattedBudget = formatCoveAmount(categoryBudget);

  return AddSpendLiveHint(
    kind: AddSpendHintKind.takesCategoryOverBudget,
    text:
        'This takes $categoryLabel ₹$formattedOver over its ₹$formattedBudget budget.',
    isWarning: true,
    overAmount: overAmount,
    budgetAmount: categoryBudget,
    subjectLabel: categoryLabel,
  );
}

/// Resolves the single live note to display beneath the typed amount on Step 1
/// (`V3.2d` item 3: one note at a time; category note wins over month note by
/// default; nothing shows when no budget is set).
AddSpendLiveHint? resolveAddSpendHint({
  required double amount,
  required Iterable<LocalExpense> monthSpends,
  required MonthBudget monthBudget,
  required String month,
  String? selectedCategory,
  LocalExpense? editingExpense,
  Set<String> deletedIds = const <String>{},
  bool categoryWinsOverMonth = true,
  bool includeMonthAlreadyOver = false,
}) {
  if (!amount.isFinite || amount <= 0.0) return null;
  if (!monthBudget.hasTotal) return null;

  final parsed = parseSpendMonthKey(month);
  final dim = daysInCalendarMonth(parsed.year, parsed.month);
  final mName = fullSpendMonthName(parsed.month);

  var spentSoFar = 0.0;
  var catSpentSoFar = 0.0;
  final targetCanonical = resolveV3SpendCategory(selectedCategory);
  final targetLabel = selectedCategory != null && selectedCategory.trim().isNotEmpty
      ? resolveSpendCategoryLabel(selectedCategory)
      : null;

  for (final exp in monthSpends) {
    if (deletedIds.contains(exp.id) || !isDayToDaySpend(exp)) continue;
    spentSoFar += exp.amount;
    if (targetLabel != null) {
      final expCanonical = resolveV3SpendCategory(exp.category);
      final sameCategory = targetCanonical != null
          ? expCanonical == targetCanonical
          : cleanExpenseCategoryName(exp.category).toLowerCase() ==
              targetLabel.toLowerCase();
      if (sameCategory) {
        catSpentSoFar += exp.amount;
      }
    }
  }

  double? prevTotalAmt;
  double? prevCatAmt;
  if (editingExpense != null && isDayToDaySpend(editingExpense)) {
    prevTotalAmt = editingExpense.amount;
    if (targetLabel != null) {
      final editCanonical = resolveV3SpendCategory(editingExpense.category);
      final wasSameCat = targetCanonical != null
          ? editCanonical == targetCanonical
          : cleanExpenseCategoryName(editingExpense.category).toLowerCase() ==
              targetLabel.toLowerCase();
      if (wasSameCat) {
        prevCatAmt = editingExpense.amount;
      }
    }
  }

  final catBudget = targetLabel != null
      ? lookupCategoryBudget(
          monthBudget,
          category: targetCanonical,
          rawLabel: targetLabel,
        )
      : null;

  final catHint = targetLabel != null
      ? computeCategoryOverBudgetHint(
          amount: amount,
          categoryLabel: targetLabel,
          categorySpentSoFar: catSpentSoFar,
          categoryBudget: catBudget,
          editingPreviousCategoryAmount: prevCatAmt,
        )
      : null;

  final monthHint = computeMonthOverBudgetHint(
    amount: amount,
    spentSoFar: spentSoFar,
    monthlyBudget: monthBudget.effectiveTotal,
    monthName: mName,
    editingPreviousAmount: prevTotalAmt,
    includeAlreadyOver: includeMonthAlreadyOver,
  );

  if (categoryWinsOverMonth) {
    if (catHint != null) return catHint;
    if (monthHint != null) return monthHint;
  } else {
    if (monthHint != null) return monthHint;
    if (catHint != null) return catHint;
  }

  return computeBigSpendHint(
    amount: amount,
    monthlyBudget: monthBudget.effectiveTotal,
    daysInMonth: dim,
  );
}

/// Normalizes a spend title for case-, space-, and apostrophe-insensitive
/// matching (`V3.2b` item 6c-d, `wave4.js` line 91).
///
/// Lowercases, normalizes curly/typographic apostrophes (`’`, `‘`, `` ` ``) to
/// ASCII `'`, and strips all whitespace so `"  Diwali   gifts  "`,
/// `"diwali gifts"`, and `"Third Wave"` / `"thirdwave"` match identically.
String normalizeSpendTitleForComparison(String? rawTitle) {
  if (rawTitle == null) return '';
  return rawTitle
      .toLowerCase()
      .replaceAll(RegExp(r'[’‘`]'), "'")
      .replaceAll(RegExp(r'\s+'), '');
}

/// (6c) Structured `"Last time ₹842"` hint for a repeated spend title
/// (`V3.2b` item 6c, `V3.2c` item 3, Figma `486:15859`).
@immutable
class LastTimeSpendHint {
  final LocalExpense previousSpend;
  final double amount;
  final String text;

  const LastTimeSpendHint({
    required this.previousSpend,
    required this.amount,
    required this.text,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LastTimeSpendHint &&
          previousSpend == other.previousSpend &&
          spendAmountInPaise(amount) == spendAmountInPaise(other.amount) &&
          text == other.text;

  @override
  int get hashCode =>
      Object.hash(previousSpend, spendAmountInPaise(amount), text);
}

/// (6c) Finds the most recent day-to-day spend matching [title] (ignoring case,
/// spaces, and apostrophe variant) and formats `"Last time ₹<amount>"` via
/// [formatCoveAmount].
LastTimeSpendHint? computeLastTimeHint({
  required String title,
  required Iterable<LocalExpense> expenses,
  String? excludeExpenseId,
  Set<String> deletedIds = const <String>{},
}) {
  final normalizedTarget = normalizeSpendTitleForComparison(title);
  if (normalizedTarget.isEmpty) return null;

  LocalExpense? latest;
  for (final exp in expenses) {
    if (deletedIds.contains(exp.id)) continue;
    if (excludeExpenseId != null && exp.id == excludeExpenseId) continue;
    if (!isDayToDaySpend(exp)) continue;
    if (normalizeSpendTitleForComparison(exp.title) != normalizedTarget) {
      continue;
    }
    if (latest == null) {
      latest = exp;
    } else {
      final dateCmp = exp.expenseDate.compareTo(latest.expenseDate);
      if (dateCmp > 0 ||
          (dateCmp == 0 && exp.createdAt.compareTo(latest.createdAt) > 0)) {
        latest = exp;
      }
    }
  }

  if (latest == null) return null;
  final formatted = formatCoveAmount(latest.amount);
  return LastTimeSpendHint(
    previousSpend: latest,
    amount: latest.amount,
    text: 'Last time ₹$formatted',
  );
}

/// Returns deduplicated recent day-to-day spends (newest first, one entry per
/// normalized title) for the `"Add again"` list on the `+` picker (`V3.2c`).
List<LocalExpense> recentRepeatableSpends({
  required Iterable<LocalExpense> expenses,
  int? limit,
  Set<String> deletedIds = const <String>{},
}) {
  final sorted = sortSpendsByDateDesc(expenses, deletedIds: deletedIds);
  final seenTitles = <String>{};
  final unique = <LocalExpense>[];
  for (final exp in sorted) {
    final norm = normalizeSpendTitleForComparison(exp.title);
    if (norm.isEmpty || !seenTitles.add(norm)) continue;
    unique.add(exp);
    if (limit != null && unique.length >= limit) break;
  }
  return List<LocalExpense>.unmodifiable(unique);
}

/// (6d) Same-spend detector (`V3.2b` item 6d, `V3.2e` item 6, Figma `486:16202`).
///
/// Finds the most recent existing day-to-day spend with:
/// - the same title (ignoring case, spaces, and apostrophe style),
/// - the same rupee/paise amount, and
/// - within [maxDaySpan] calendar days either side of [now], the day of the
///   spend being added ([kV3SameSpendWindowDays], six, by default; change 69).
///
/// Transfers, bill/EMI mirrors, [deletedIds], and [editingExpenseId] (`"Edits
/// never ask"`) are excluded.
/// Days either side of a new spend's day that count as "the same spend"
/// (change 69, PROPOSED p16a item 5).
const int kV3SameSpendWindowDays = 6;

LocalExpense? detectSameSpend({
  required String title,
  required double amount,
  required Iterable<LocalExpense> expenses,
  required DateTime now,
  Duration? timeZoneOffset,
  String? editingExpenseId,
  Set<String> deletedIds = const <String>{},
  int maxDaySpan = kV3SameSpendWindowDays,
}) {
  final normalizedTarget = normalizeSpendTitleForComparison(title);
  if (normalizedTarget.isEmpty || !amount.isFinite || amount <= 0.0) {
    return null;
  }

  final zonedNow = _resolveZonedNow(now, timeZoneOffset: timeZoneOffset);
  final targetDay = DateTime(zonedNow.year, zonedNow.month, zonedNow.day);

  LocalExpense? match;
  for (final exp in expenses) {
    if (deletedIds.contains(exp.id)) continue;
    if (editingExpenseId != null && exp.id == editingExpenseId) continue;
    if (!isDayToDaySpend(exp)) continue;
    if (!areSameSpendAmounts(exp.amount, amount)) continue;
    if (normalizeSpendTitleForComparison(exp.title) != normalizedTarget) {
      continue;
    }

    final zonedExp = _alignToClockZone(
      exp.expenseDate,
      referenceNow: now,
      timeZoneOffset: timeZoneOffset,
    );
    final expDay = DateTime(zonedExp.year, zonedExp.month, zonedExp.day);
    final dayDiff = (targetDay.difference(expDay).inDays).abs();
    if (dayDiff > maxDaySpan) continue;

    if (match == null) {
      match = exp;
    } else {
      final dateCmp = exp.expenseDate.compareTo(match.expenseDate);
      if (dateCmp > 0 ||
          (dateCmp == 0 && exp.createdAt.compareTo(match.createdAt) > 0)) {
        match = exp;
      }
    }
  }
  return match;
}

/// Boolean convenience wrapper around [detectSameSpend] for same-day duplicate
/// checks (`V3.2b` item 6d).
bool hasSameSpendToday({
  required String title,
  required double amount,
  required Iterable<LocalExpense> expenses,
  required DateTime now,
  Duration? timeZoneOffset,
  String? editingExpenseId,
  Set<String> deletedIds = const <String>{},
}) {
  return detectSameSpend(
        title: title,
        amount: amount,
        expenses: expenses,
        now: now,
        timeZoneOffset: timeZoneOffset,
        editingExpenseId: editingExpenseId,
        deletedIds: deletedIds,
        maxDaySpan: 0,
      ) !=
      null;
}

// ============================================================================
// AGGREGATED MONTH SNAPSHOT
// ============================================================================

/// Complete immutable snapshot of a month's v3 Spends state (`V3.2b`).
@immutable
class V3MonthSpendSnapshot {
  final String month;
  final MonthBudget budget;
  final MonthSpendTotals totals;
  final WhoSpentSummary whoSpent;
  final List<CategorySpendRow> categories;
  final BiggestSpendsSummary biggest;
  final DailySpendSeries dailySeries;
  final List<DaySpendGroup> dayGroups;
  final Set<String> unmappedCategories;

  V3MonthSpendSnapshot({
    required this.month,
    required this.budget,
    required this.totals,
    required this.whoSpent,
    required List<CategorySpendRow> categories,
    required this.biggest,
    required this.dailySeries,
    required List<DaySpendGroup> dayGroups,
    required Set<String> unmappedCategories,
  })  : categories = List<CategorySpendRow>.unmodifiable(categories),
        dayGroups = List<DaySpendGroup>.unmodifiable(dayGroups),
        unmappedCategories = Set<String>.unmodifiable(unmappedCategories);

  factory V3MonthSpendSnapshot.compute({
    required String month,
    required Iterable<LocalExpense> allExpenses,
    required MonthBudget monthBudget,
    required DateTime now,
    required String? currentUserId,
    String viewerLabel = 'You',
    String partnerLabel = kYourPartner,
    String? viewerProfileName,
    Duration? timeZoneOffset,
    Set<String> deletedIds = const <String>{},
    double warnAtShare = kDefaultBudgetWarnAtShare,
  }) {
    final monthSpends = filterMonthDayToDaySpends(
      expenses: allExpenses,
      month: month,
      now: now,
      timeZoneOffset: timeZoneOffset,
      deletedIds: deletedIds,
    );
    return V3MonthSpendSnapshot(
      month: month,
      budget: monthBudget,
      totals: computeMonthSpendTotals(
        month: month,
        expenses: monthSpends,
        monthBudget: monthBudget,
        now: now,
        timeZoneOffset: timeZoneOffset,
        deletedIds: deletedIds,
        warnAtShare: warnAtShare,
      ),
      whoSpent: computeWhoSpent(
        monthSpends: monthSpends,
        currentUserId: currentUserId,
        viewerLabel: viewerLabel,
        partnerLabel: partnerLabel,
        viewerProfileName: viewerProfileName,
        deletedIds: deletedIds,
      ),
      categories: computeCategorySpendRows(
        monthSpends: monthSpends,
        monthBudget: monthBudget,
        deletedIds: deletedIds,
      ),
      biggest: computeBiggestSpends(
        monthSpends: monthSpends,
        deletedIds: deletedIds,
      ),
      dailySeries: computeDailySpendSeries(
        month: month,
        expenses: monthSpends,
        monthBudget: monthBudget,
        now: now,
        timeZoneOffset: timeZoneOffset,
        deletedIds: deletedIds,
      ),
      dayGroups: groupSpendsByDayDesc(
        monthSpends: monthSpends,
        now: now,
        timeZoneOffset: timeZoneOffset,
        deletedIds: deletedIds,
      ),
      unmappedCategories: findUnmappedSpendCategories(
        monthSpends,
        deletedIds: deletedIds,
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3MonthSpendSnapshot &&
          month == other.month &&
          budget == other.budget &&
          totals == other.totals &&
          whoSpent == other.whoSpent &&
          listEquals(categories, other.categories) &&
          biggest == other.biggest &&
          dailySeries == other.dailySeries &&
          listEquals(dayGroups, other.dayGroups) &&
          setEquals(unmappedCategories, other.unmappedCategories);

  @override
  int get hashCode => Object.hash(
        month,
        budget,
        totals,
        whoSpent,
        Object.hashAll(categories),
        biggest,
        dailySeries,
        Object.hashAll(dayGroups),
        Object.hashAll(unmappedCategories),
      );
}

// ============================================================================
// 7. SPENDS FOOT BILLS BLOCK & CATEGORY DETAIL (`V3.2g`)
// ============================================================================

const List<String> _kShortWeekdaysTitle = <String>[
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

/// Formats [date] as `'Tue 20 Oct'` (`<Dow> <d> <Mon>`, matching `486:13978`
/// and `spends.js` `dLabel`).
String formatSpendShortDayLabel(DateTime date) {
  final dow = _kShortWeekdaysTitle[(date.weekday - 1).clamp(0, 6)];
  return '$dow ${date.day} ${shortSpendMonthName(date.month)}';
}

/// Formats stored `LocalExpense.paymentMethod` into its display label
/// (`'upi' -> 'UPI'`, `'card' -> 'Card'`, `'cash' -> 'Cash'`,
/// `'bank_transfer' -> 'Bank transfer'`), returning `null` when blank.
String? formatSpendPaymentMethodLabel(String? rawPaymentMethod) {
  if (rawPaymentMethod == null) return null;
  final trimmed = rawPaymentMethod.trim();
  if (trimmed.isEmpty) return null;
  switch (trimmed.toLowerCase()) {
    case 'upi':
      return 'UPI';
    case 'card':
      return 'Card';
    case 'cash':
      return 'Cash';
    case 'bank_transfer':
    case 'bank transfer':
      return 'Bank transfer';
    default:
      return trimmed;
  }
}

/// Resolves the human-readable payment method or linked account/card display
/// label for [expense] (`V3.5c` items 2 & 3):
/// - When `expense.accountRef` matches a [LocalAccount] in [accountsById]
///   (whether active or stopped), returns `"<Nickname> ··<last4>"` via
///   [formatAccountDisplayLabel].
/// - Otherwise falls back to [formatSpendPaymentMethodLabel].
String? resolveSpendPaidWithLabel(
  LocalExpense expense, {
  Map<String, LocalAccount>? accountsById,
}) {
  final refId = expense.accountRef?.trim();
  if (refId != null && refId.isNotEmpty && accountsById != null) {
    final account = accountsById[refId];
    if (account != null) {
      return formatAccountDisplayLabel(
        nickname: account.nickname,
        last4: account.last4,
      );
    }
  }
  return formatSpendPaymentMethodLabel(expense.paymentMethod);
}

/// Resolves the screen-reader speech phrase for [expense]'s payment method or
/// linked account (`"HDFC Regalia, ending 4821"` when linked, plain method
/// otherwise).
String? resolveSpendPaidWithSpeechLabel(
  LocalExpense expense, {
  Map<String, LocalAccount>? accountsById,
}) {
  final refId = expense.accountRef?.trim();
  if (refId != null && refId.isNotEmpty && accountsById != null) {
    final account = accountsById[refId];
    if (account != null) {
      return formatAccountSemanticsLabel(
        nickname: account.nickname,
        last4: account.last4,
      );
    }
  }
  return formatSpendPaymentMethodLabel(expense.paymentMethod);
}

/// Pure implementation of the `V3.5c` item 1 last-used card rule:
/// *"The last-used card is preselected on the next spend only if the user used
/// a card last; nothing else is guessed."*
///
/// Inspects only the viewer's most recent day-to-day spend (ordered by
/// `createdAt` descending, then `expenseDate` descending, then `id` descending).
/// Returns that spend's `accountRef` strictly when:
/// 1. `normalizeSpendPaymentMethodKey(latest.paymentMethod) == 'card'`, and
/// 2. `latest.accountRef` points to an active (`closedAt == null`) card in
///    [accounts].
/// Otherwise returns `null` (so `UPI` remains the default without guessing
/// `Cash`, `Bank transfer`, or an older card).
String? resolveLastUsedCardIdForSpend({
  required Iterable<LocalExpense> expenses,
  required Iterable<LocalAccount> accounts,
  required String? currentUserId,
  String? viewerProfileName,
  Set<String> deletedIds = const <String>{},
}) {
  final activeCardIds = <String>{
    for (final account in accounts)
      if (account.closedAt == null &&
          account.kind == AccountKind.card.wireValue)
        account.id,
  };
  if (activeCardIds.isEmpty) return null;

  LocalExpense? latestViewerSpend;
  for (final exp in expenses) {
    if (deletedIds.contains(exp.id) || !isDayToDaySpend(exp)) continue;
    final byViewer = isSpendPaidByViewer(
      exp,
      currentUserId: currentUserId,
      viewerName: viewerProfileName,
    );
    if (!byViewer) continue;
    if (latestViewerSpend == null ||
        _compareSpendRecency(exp, latestViewerSpend) > 0) {
      latestViewerSpend = exp;
    }
  }

  if (latestViewerSpend == null) return null;
  if (normalizeSpendPaymentMethodKey(latestViewerSpend.paymentMethod) !=
      'card') {
    return null;
  }
  final refId = latestViewerSpend.accountRef?.trim();
  if (refId == null || refId.isEmpty) return null;
  return activeCardIds.contains(refId) ? refId : null;
}

int _compareSpendRecency(LocalExpense a, LocalExpense b) {
  final byCreated = a.createdAt.compareTo(b.createdAt);
  if (byCreated != 0) return byCreated;
  final byDate = a.expenseDate.compareTo(b.expenseDate);
  if (byDate != 0) return byDate;
  return a.id.compareTo(b.id);
}

/// Returns the canonical `'YYYY-MM'` key for the calendar month immediately
/// preceding [month].
String previousSpendMonthKey(String month) {
  final parsed = parseSpendMonthKey(month);
  final prev = DateTime(parsed.year, parsed.month - 1, 1);
  return '${prev.year.toString().padLeft(4, '0')}-${prev.month.toString().padLeft(2, '0')}';
}

/// Returns `true` when [rawExpenseCategory] belongs to the same canonical or
/// unmapped category as [targetCategoryLabel].
bool matchesSpendCategory(
  String? rawExpenseCategory,
  String targetCategoryLabel,
) {
  final targetCanonical = resolveV3SpendCategory(targetCategoryLabel);
  final expCanonical = resolveV3SpendCategory(rawExpenseCategory);
  if (targetCanonical != null) {
    return expCanonical == targetCanonical;
  }
  if (expCanonical != null) return false;
  return cleanExpenseCategoryName(rawExpenseCategory).toLowerCase() ==
      cleanExpenseCategoryName(targetCategoryLabel).toLowerCase();
}

/// Next unpaid bill item shown inside the Spends `Bills` foot block (`486:16368`).
@immutable
class SpendsNextBillDue {
  final LocalSubscription subscription;
  final DateTime dueDate;

  /// Human-readable day label (`'Tomorrow'`, `'Today'`, `'Due Sun 25 Oct'`, or
  /// `'Sat 24 Oct'`).
  final String dueLabel;

  /// True when [dueLabel] renders in `V3Colors.burnt` (`Today`, `Tomorrow`, or
  /// past-due in the active month).
  final bool isUrgentDue;

  /// Optional bill category/kind from `LocalSubscription.category` (`'Insurance'`,
  /// `'Rent'`, `'Home'`); `null` when unset in the record.
  final String? kindLabel;

  const SpendsNextBillDue({
    required this.subscription,
    required this.dueDate,
    required this.dueLabel,
    required this.isUrgentDue,
    required this.kindLabel,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpendsNextBillDue &&
          subscription == other.subscription &&
          dueDate == other.dueDate &&
          dueLabel == other.dueLabel &&
          isUrgentDue == other.isUrgentDue &&
          kindLabel == other.kindLabel;

  @override
  int get hashCode => Object.hash(
        subscription,
        dueDate,
        dueLabel,
        isUrgentDue,
        kindLabel,
      );
}

/// Computed `Bills` foot section on the v3 Spends page (`V3.2g` item 3;
/// Figma `486:16362` in `486:16228`, `486:14698` in `486:14549`, `money.js:517-527`).
///
/// Built strictly from existing `LocalSubscription` records (excluding EMIs and
/// savings commitments). Returns `null` from [computeSpendsBillsFootData] when
/// the home has zero active bills so nothing is shown on Day one or when empty.
@immutable
class SpendsBillsFootData {
  /// Monthly run-rate across active bills (`monthly + round(annual / 12)`), e.g.
  /// `₹1,45,907` in `"₹1,45,907 a month"`.
  final double monthlyTotal;

  /// Total active bill records in the home.
  final int activeBillCount;

  /// True when paid/unpaid counts for the viewed month can be derived from
  /// `LocalSubscription.nextBillingDate` (current month with `>= 1` scheduled bill).
  final bool hasMonthProgress;

  /// Number of bills scheduled in the viewed month (`22` in `"21 of 22 paid"`).
  final int totalScheduledCount;

  /// Number of bills already paid in the viewed month (`21` in `"21 of 22 paid"`).
  final int paidCount;

  /// Unpaid bill rupee sum remaining in the viewed month (`₹3,600` in `"₹3,600 to go"`).
  final double toGoAmount;

  /// True when [hasMonthProgress] and every scheduled bill in the month is paid
  /// (`"All paid"` in `486:14703`).
  final bool isAllPaid;

  /// Soonest unpaid bill due in the viewed month (`null` when [isAllPaid] or
  /// `!hasMonthProgress`).
  final SpendsNextBillDue? nextBill;

  const SpendsBillsFootData({
    required this.monthlyTotal,
    required this.activeBillCount,
    required this.hasMonthProgress,
    required this.totalScheduledCount,
    required this.paidCount,
    required this.toGoAmount,
    required this.isAllPaid,
    required this.nextBill,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpendsBillsFootData &&
          spendAmountInPaise(monthlyTotal) ==
              spendAmountInPaise(other.monthlyTotal) &&
          activeBillCount == other.activeBillCount &&
          hasMonthProgress == other.hasMonthProgress &&
          totalScheduledCount == other.totalScheduledCount &&
          paidCount == other.paidCount &&
          spendAmountInPaise(toGoAmount) ==
              spendAmountInPaise(other.toGoAmount) &&
          isAllPaid == other.isAllPaid &&
          nextBill == other.nextBill;

  @override
  int get hashCode => Object.hash(
        spendAmountInPaise(monthlyTotal),
        activeBillCount,
        hasMonthProgress,
        totalScheduledCount,
        paidCount,
        spendAmountInPaise(toGoAmount),
        isAllPaid,
        nextBill,
      );
}

/// Computes [SpendsBillsFootData] for [month] (`'YYYY-MM'`) from existing
/// `LocalSubscription` commitments, returning `null` when no active non-EMI,
/// non-savings bills exist.
SpendsBillsFootData? computeSpendsBillsFootData({
  required Iterable<LocalSubscription> subscriptions,
  required String month,
  required DateTime now,
  Duration? timeZoneOffset,
  Set<String> deletedIds = const <String>{},
}) {
  final parsed = parseSpendMonthKey(month);
  final activeBills = <LocalSubscription>[
    for (final s in subscriptions)
      if (!deletedIds.contains(s.id) &&
          s.isActive &&
          !s.isEmi &&
          !isSavingsCommitment(s) &&
          s.amount.isFinite &&
          s.amount > 0.0)
        s,
  ];

  if (activeBills.isEmpty) return null;

  var rawMonthlyTotal = 0.0;
  for (final sub in activeBills) {
    final cycleMonths = getBillingCycleMonths(sub.billingCycle);
    if (cycleMonths <= 1) {
      rawMonthlyTotal += sub.amount;
    } else {
      rawMonthlyTotal += roundSpendHalfUp(sub.amount / cycleMonths).toDouble();
    }
  }
  final monthlyTotal = spendAmountInPaise(rawMonthlyTotal) / 100.0;

  final zonedNow = _resolveZonedNow(now, timeZoneOffset: timeZoneOffset);
  final today = DateTime(zonedNow.year, zonedNow.month, zonedNow.day);
  final tomorrow = DateTime(today.year, today.month, today.day + 1);
  final isCurrentMonth =
      parsed.year == today.year && parsed.month == today.month;

  // Existing `LocalSubscriptions` stores only the rolling `nextBillingDate`
  // (no historical per-month bill ledger until Phase 4), so historical months
  // display only the real monthly run-rate and "All bills ->".
  if (!isCurrentMonth) {
    return SpendsBillsFootData(
      monthlyTotal: monthlyTotal,
      activeBillCount: activeBills.length,
      hasMonthProgress: false,
      totalScheduledCount: 0,
      paidCount: 0,
      toGoAmount: 0.0,
      isAllPaid: false,
      nextBill: null,
    );
  }

  final monthStart = DateTime(parsed.year, parsed.month, 1);
  final nextMonthStart = DateTime(parsed.year, parsed.month + 1, 1);

  final toGoList = <({LocalSubscription sub, DateTime dueDay})>[];
  var paidCount = 0;

  for (final sub in activeBills) {
    final dueZoned = _alignToClockZone(
      sub.nextBillingDate,
      referenceNow: now,
      timeZoneOffset: timeZoneOffset,
    );
    final dueDay = DateTime(dueZoned.year, dueZoned.month, dueZoned.day);
    if (dueDay.isBefore(nextMonthStart)) {
      toGoList.add((sub: sub, dueDay: dueDay));
    } else {
      final cycleMonths = getBillingCycleMonths(sub.billingCycle);
      final prevDue = DateTime(
        dueDay.year,
        dueDay.month - cycleMonths,
        dueDay.day,
      );
      if (!prevDue.isBefore(monthStart) && prevDue.isBefore(nextMonthStart)) {
        paidCount += 1;
      }
    }
  }

  toGoList.sort((a, b) {
    final dayCmp = a.dueDay.compareTo(b.dueDay);
    if (dayCmp != 0) return dayCmp;
    final amtCmp =
        spendAmountInPaise(b.sub.amount).compareTo(spendAmountInPaise(a.sub.amount));
    if (amtCmp != 0) return amtCmp;
    return a.sub.id.compareTo(b.sub.id);
  });

  final totalScheduled = paidCount + toGoList.length;
  if (totalScheduled <= 0) {
    return SpendsBillsFootData(
      monthlyTotal: monthlyTotal,
      activeBillCount: activeBills.length,
      hasMonthProgress: false,
      totalScheduledCount: 0,
      paidCount: 0,
      toGoAmount: 0.0,
      isAllPaid: false,
      nextBill: null,
    );
  }

  final rawToGo = toGoList.fold<double>(0.0, (sum, item) => sum + item.sub.amount);
  final toGoAmount = spendAmountInPaise(rawToGo) / 100.0;
  final isAllPaid = toGoList.isEmpty;

  SpendsNextBillDue? nextBill;
  if (toGoList.isNotEmpty) {
    final first = toGoList.first;
    final String dueLabel;
    final bool isUrgentDue;
    if (first.dueDay == today) {
      dueLabel = 'Today';
      isUrgentDue = true;
    } else if (first.dueDay == tomorrow) {
      dueLabel = 'Tomorrow';
      isUrgentDue = true;
    } else if (first.dueDay.isBefore(today)) {
      dueLabel = 'Due ${formatSpendShortDayLabel(first.dueDay)}';
      isUrgentDue = true;
    } else {
      dueLabel = formatSpendShortDayLabel(first.dueDay);
      isUrgentDue = false;
    }

    final rawKind = first.sub.category?.trim();
    final kindLabel = (rawKind != null && rawKind.isNotEmpty) ? rawKind : null;

    nextBill = SpendsNextBillDue(
      subscription: first.sub,
      dueDate: first.dueDay,
      dueLabel: dueLabel,
      isUrgentDue: isUrgentDue,
      kindLabel: kindLabel,
    );
  }

  return SpendsBillsFootData(
    monthlyTotal: monthlyTotal,
    activeBillCount: activeBills.length,
    hasMonthProgress: true,
    totalScheduledCount: totalScheduled,
    paidCount: paidCount,
    toGoAmount: toGoAmount,
    isAllPaid: isAllPaid,
    nextBill: nextBill,
  );
}

/// Per-person collapsible spend group on Category detail (`486:14006`, `486:14013`).
@immutable
class PersonCategorySpendGroup {
  /// Stable group identifier (`'viewer'` or `'partner'`).
  final String id;

  /// Display name (`'You'` or partner's name such as `'Ancy'`).
  final String label;

  /// Total amount paid by this person in this category during the month.
  final double total;

  /// Spends paid by this person in this category, ordered newest-first.
  final List<LocalExpense> spends;

  PersonCategorySpendGroup({
    required this.id,
    required this.label,
    required this.total,
    required List<LocalExpense> spends,
  }) : spends = List<LocalExpense>.unmodifiable(spends);

  int get spendCount => spends.length;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PersonCategorySpendGroup &&
          id == other.id &&
          label == other.label &&
          spendAmountInPaise(total) == spendAmountInPaise(other.total) &&
          listEquals(spends, other.spends);

  @override
  int get hashCode => Object.hash(
        id,
        label,
        spendAmountInPaise(total),
        Object.hashAll(spends),
      );
}

/// Computed view model for `V3SpendCategorySheet` (`V3.2g` item 4;
/// Figma `486:13978`, `spends.js:148-168`).
@immutable
class CategoryDetailData {
  final String month;
  final String monthName;
  final V3SpendCategory? canonical;
  final String label;
  final Color color;
  final Color markColor;
  final int spendCount;
  final double total;
  final double? budget;
  final double? left;
  final double? overAmount;
  final bool isOverBudget;
  final int daysRemaining;
  final bool isCompletedMonth;

  /// Non-zero rupee difference `total - previousMonthTotal` when the previous
  /// calendar month had positive spending in this category (`+1230` for
  /// `"₹1,230 more than September"` in `486:14002`), else `null`.
  final double? vsPreviousMonthDelta;
  final String previousMonthName;

  /// Verbatim comparison headline (`"₹1,230 more than September"`), or `null`
  /// when [vsPreviousMonthDelta] is `null`.
  final String? vsPreviousHeadline;

  /// Verbatim comparison sub-line (`"Raise the budget, or keep the rest of October light."`
  /// or `"You’re on a lighter month here."`), or `null` when none applies.
  final String? vsPreviousSubline;

  /// Non-empty person groups (`You` first, `<Partner>` second).
  final List<PersonCategorySpendGroup> personGroups;

  CategoryDetailData({
    required this.month,
    required this.monthName,
    required this.canonical,
    required this.label,
    required this.color,
    required this.markColor,
    required this.spendCount,
    required this.total,
    required this.budget,
    required this.left,
    required this.overAmount,
    required this.isOverBudget,
    required this.daysRemaining,
    required this.isCompletedMonth,
    required this.vsPreviousMonthDelta,
    required this.previousMonthName,
    required this.vsPreviousHeadline,
    required this.vsPreviousSubline,
    required List<PersonCategorySpendGroup> personGroups,
  }) : personGroups = List<PersonCategorySpendGroup>.unmodifiable(personGroups);

  bool get hasBudget => budget != null && budget! > 0.0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CategoryDetailData &&
          month == other.month &&
          canonical == other.canonical &&
          label == other.label &&
          spendCount == other.spendCount &&
          spendAmountInPaise(total) == spendAmountInPaise(other.total) &&
          budget == other.budget &&
          left == other.left &&
          overAmount == other.overAmount &&
          isOverBudget == other.isOverBudget &&
          daysRemaining == other.daysRemaining &&
          isCompletedMonth == other.isCompletedMonth &&
          vsPreviousMonthDelta == other.vsPreviousMonthDelta &&
          vsPreviousHeadline == other.vsPreviousHeadline &&
          vsPreviousSubline == other.vsPreviousSubline &&
          listEquals(personGroups, other.personGroups);

  @override
  int get hashCode => Object.hash(
        month,
        canonical,
        label,
        spendCount,
        spendAmountInPaise(total),
        budget,
        left,
        overAmount,
        isOverBudget,
        daysRemaining,
        isCompletedMonth,
        vsPreviousMonthDelta,
        vsPreviousHeadline,
        vsPreviousSubline,
        Object.hashAll(personGroups),
      );
}

/// Pure calculation of [CategoryDetailData] for [categoryLabel] in [month].
CategoryDetailData computeCategoryDetailData({
  required String categoryLabel,
  required String month,
  required Iterable<LocalExpense> allExpenses,
  required MonthBudget monthBudget,
  required DateTime now,
  required String? currentUserId,
  String viewerLabel = 'You',
  String partnerLabel = kYourPartner,
  String? viewerProfileName,
  Duration? timeZoneOffset,
  Set<String> deletedIds = const <String>{},
  double Function(LocalExpense)? amountOf,
  ({String id, String label})? oneGroup,
}) {
  final amt = amountOf ?? (LocalExpense e) => e.amount;
  final parsed = parseSpendMonthKey(month);
  final dim = daysInCalendarMonth(parsed.year, parsed.month);
  final monthName = fullSpendMonthName(parsed.month);

  final zonedNow = _resolveZonedNow(now, timeZoneOffset: timeZoneOffset);
  final monthCmp = parsed.year != zonedNow.year
      ? parsed.year.compareTo(zonedNow.year)
      : parsed.month.compareTo(zonedNow.month);
  final isCompletedMonth = monthCmp < 0;
  final daysElapsed = monthCmp == 0
      ? zonedNow.day.clamp(1, dim)
      : (monthCmp < 0 ? dim : 0);
  final daysRemaining = math.max(0, dim - daysElapsed);

  final canonical = resolveV3SpendCategory(categoryLabel);
  final resolvedLabel = resolveSpendCategoryLabel(categoryLabel);
  final color = resolveV3SpendCategoryColor(resolvedLabel);
  final markColor = resolveV3SpendCategoryMarkColor(resolvedLabel);

  final monthSpends = filterMonthDayToDaySpends(
    expenses: allExpenses,
    month: month,
    now: now,
    timeZoneOffset: timeZoneOffset,
    deletedIds: deletedIds,
  );
  final catSpends = sortSpendsByDateDesc(
    monthSpends.where((e) => matchesSpendCategory(e.category, resolvedLabel)),
  );

  final rawTotal = catSpends.fold<double>(0.0, (sum, e) => sum + amt(e));
  final total = spendAmountInPaise(rawTotal) / 100.0;

  final budget = lookupCategoryBudget(
    monthBudget,
    category: canonical,
    rawLabel: resolvedLabel,
  );
  double? left;
  double? overAmount;
  var isOver = false;
  if (budget != null && budget > 0.0) {
    final leftPaise = spendAmountInPaise(budget - total);
    left = leftPaise / 100.0;
    isOver = leftPaise < 0;
    overAmount = isOver ? (-leftPaise) / 100.0 : null;
  }

  // Compare against the immediately preceding calendar month (`486:14000`, `spends.js:152 & 165`).
  final prevKey = previousSpendMonthKey(month);
  final prevParsed = parseSpendMonthKey(prevKey);
  final prevMonthName = fullSpendMonthName(prevParsed.month);
  final prevMonthSpends = filterMonthDayToDaySpends(
    expenses: allExpenses,
    month: prevKey,
    now: now,
    timeZoneOffset: timeZoneOffset,
    deletedIds: deletedIds,
  );
  final rawPrevTotal = prevMonthSpends
      .where((e) => matchesSpendCategory(e.category, resolvedLabel))
      .fold<double>(0.0, (sum, e) => sum + amt(e));
  final prevPaise = spendAmountInPaise(rawPrevTotal);

  double? vsPrevDelta;
  String? vsPrevHeadline;
  String? vsPrevSubline;
  if (prevPaise > 0) {
    final diffPaise = spendAmountInPaise(total) - prevPaise;
    if (diffPaise != 0) {
      vsPrevDelta = diffPaise / 100.0;
      final absFormatted = formatCoveAmount(diffPaise.abs() / 100.0);
      if (diffPaise > 0) {
        vsPrevHeadline = '₹$absFormatted more than $prevMonthName';
        if (budget != null && budget > 0.0 && isOver) {
          vsPrevSubline =
              'Raise the budget, or keep the rest of $monthName light.';
        }
      } else {
        vsPrevHeadline = '₹$absFormatted less than $prevMonthName';
        vsPrevSubline = 'You’re on a lighter month here.';
      }
    }
  }

  final viewerSpends = <LocalExpense>[];
  final partnerSpends = <LocalExpense>[];
  // One person's pick (`V3.21c`): every spend shown is that person's.
  for (final exp in oneGroup == null ? catSpends : const <LocalExpense>[]) {
    final byViewer = isSpendPaidByViewer(
      exp,
      currentUserId: currentUserId,
      viewerName: viewerProfileName,
    );
    if (byViewer) {
      viewerSpends.add(exp);
    } else {
      partnerSpends.add(exp);
    }
  }

  final groups = <PersonCategorySpendGroup>[
    if (oneGroup != null && catSpends.isNotEmpty)
      PersonCategorySpendGroup(
        id: oneGroup.id,
        label: oneGroup.label,
        total: total,
        spends: catSpends,
      ),
  ];
  if (viewerSpends.isNotEmpty) {
    final vRaw = viewerSpends.fold<double>(0.0, (s, e) => s + amt(e));
    groups.add(
      PersonCategorySpendGroup(
        id: 'viewer',
        label: viewerLabel,
        total: spendAmountInPaise(vRaw) / 100.0,
        spends: viewerSpends,
      ),
    );
  }
  if (partnerSpends.isNotEmpty) {
    final pRaw = partnerSpends.fold<double>(0.0, (s, e) => s + amt(e));
    groups.add(
      PersonCategorySpendGroup(
        id: 'partner',
        label: partnerLabel,
        total: spendAmountInPaise(pRaw) / 100.0,
        spends: partnerSpends,
      ),
    );
  }

  return CategoryDetailData(
    month: month,
    monthName: monthName,
    canonical: canonical,
    label: resolvedLabel,
    color: color,
    markColor: markColor,
    spendCount: catSpends.length,
    total: total,
    budget: budget,
    left: left,
    overAmount: overAmount,
    isOverBudget: isOver,
    daysRemaining: daysRemaining,
    isCompletedMonth: isCompletedMonth,
    vsPreviousMonthDelta: vsPrevDelta,
    previousMonthName: prevMonthName,
    vsPreviousHeadline: vsPrevHeadline,
    vsPreviousSubline: vsPrevSubline,
    personGroups: groups,
  );
}

// ============================================================================
// 8. SPEND DETAIL, EDIT & DELETE HELPERS (`V3.2i`)
// ============================================================================

/// Formats [amount] into a clean keypad buffer string (`620.0 -> '620'`,
/// `2491.5 -> '2491.5'`, `842.05 -> '842.05'`) using integer paise arithmetic
/// (never calling `toStringAsFixed`).
String formatRawKeypadAmountFromDouble(double amount) {
  final paise = spendAmountInPaise(amount);
  if (paise <= 0) return '';
  final rupees = paise ~/ 100;
  final remPaise = paise % 100;
  if (remPaise == 0) {
    return '$rupees';
  }
  if (remPaise % 10 == 0) {
    return '$rupees.${remPaise ~/ 10}';
  }
  return '$rupees.${remPaise.toString().padLeft(2, '0')}';
}

/// Formats [date] for the `When` row on the Spend page (change 28, Figma
/// `Cove · Spends · Spend · Toit · sheet` 692:16547): the day only,
/// `'Tue 20 Oct'` (or `'Tue 20 Oct 2025'` in another year). Never a time.
String formatSpendDetailWhenLabel(
  DateTime date, {
  required DateTime now,
}) {
  return date.year == now.year
      ? formatSpendShortDayLabel(date)
      : '${formatSpendShortDayLabel(date)} ${date.year}';
}

/// Formats [date] for the `When` row on Edit spend (change 28, Figma
/// `Cove · Spends · Edit spend (Toit)` 692:16751): `'Today'` on [now]'s
/// calendar day, otherwise [formatSpendDetailWhenLabel]. Never a time.
String formatEditSpendWhenRowLabel(
  DateTime date, {
  required DateTime now,
}) {
  final isSameDay = date.year == now.year &&
      date.month == now.month &&
      date.day == now.day;
  if (isSameDay) return 'Today';
  return formatSpendDetailWhenLabel(date, now: now);
}

/// Computed view model for the Spend view (`V3SpendView`) (`486:14023`) and
/// [V3DeleteSpendSheet] (`486:14128`).
@immutable
class SpendDetailViewData {
  final LocalExpense expense;
  final DateTime zonedDate;
  final String monthKey;
  final String monthName;
  final String title;
  final double amount;
  final String categoryLabel;

  /// Payment method label (`'Card'`, `'UPI'`, `'Cash'`, `'Bank transfer'`), or
  /// `null` when unset (rendered as `'Add'` in `V3Colors.midText`).
  final String? paidWithLabel;

  /// `'You'` or `<partnerLabel>` (`'Ancy'`).
  final String whoPaidLabel;

  /// Lowercase `'you'` when paid by the viewer, or `<partnerLabel>` (`'Ancy'`)
  /// for the delete confirmation sentence (`spends.js:193`).
  final String byWhoSentenceLabel;

  /// `'Both of you'`, `'You'`, `<partnerLabel>`, or `'Just you'`.
  final String forLabel;

  /// `'Tue 20 Oct'` (change 28: the day only).
  final String whenLabel;

  /// `'Tue 20 Oct'` (or `'Tue 20 Oct 2025'`).
  final String shortDayLabel;

  /// Extracted note (`'Friday drinks with Ria'`), or `null` when none exists
  /// (rendered as `'Add'` in `V3Colors.midText` on `486:14023`).
  final String? noteLabel;

  /// Category over-budget warning (`'Eating out is ₹350 over its October budget.'`,
  /// `486:14038` & `spends.js:181`), or `null` when within budget / unbudgeted.
  final String? categoryOverBudgetLine;

  /// Delete confirmation body (`'Toit · Tue 20 Oct · by you. It comes off October and Eating out, for both of you.'`,
  /// `486:14140` & `spends.js:193`).
  final String deleteSummaryLine;

  /// Category budget drop footnote (`'Eating out drops to ₹3,730, back under its ₹4,000 budget.'`
  /// or `'Groceries drops to ₹5,990.'`, `486:14149` & `spends.js:195`), or `null`
  /// when the category has no budget.
  final String? deleteBudgetDropLine;

  /// True when editing or deleting this spend affects the partner (`hasPartner`
  /// and `visibility != privateToMe`).
  final bool affectsPartner;

  const SpendDetailViewData({
    required this.expense,
    required this.zonedDate,
    required this.monthKey,
    required this.monthName,
    required this.title,
    required this.amount,
    required this.categoryLabel,
    required this.paidWithLabel,
    required this.whoPaidLabel,
    required this.byWhoSentenceLabel,
    required this.forLabel,
    required this.whenLabel,
    required this.shortDayLabel,
    required this.noteLabel,
    required this.categoryOverBudgetLine,
    required this.deleteSummaryLine,
    required this.deleteBudgetDropLine,
    required this.affectsPartner,
  });
}

/// Pure calculation of [SpendDetailViewData] for [expense] (`V3.2i` items 1 & 3;
/// Figma `486:14023` & `486:14128`, `spends.js:172-197`).
SpendDetailViewData computeSpendDetailViewData({
  required LocalExpense expense,
  required Iterable<LocalExpense> monthSpends,
  required MonthBudget monthBudget,
  required DateTime now,
  required String? currentUserId,
  String viewerLabel = 'You',
  String partnerLabel = kYourPartner,
  String? viewerProfileName,
  bool hasPartner = true,
  Duration? timeZoneOffset,
  Set<String> deletedIds = const <String>{},
  Map<String, LocalAccount>? accountsById,
}) {
  final zonedNow = _resolveZonedNow(now, timeZoneOffset: timeZoneOffset);
  final zonedDate = _alignToClockZone(
    expense.expenseDate,
    referenceNow: now,
    timeZoneOffset: timeZoneOffset,
  );
  final monthKey =
      '${zonedDate.year.toString().padLeft(4, '0')}-${zonedDate.month.toString().padLeft(2, '0')}';
  final monthName = fullSpendMonthName(zonedDate.month);

  final canonical = resolveV3SpendCategory(expense.category);
  final categoryLabel = resolveSpendCategoryLabel(expense.category);
  final paidWithLabel = resolveSpendPaidWithLabel(
    expense,
    accountsById: accountsById,
  );
  final noteLabel = extractExpenseNotes(expense.category);

  final cleanPartner =
      partnerLabel.trim().isNotEmpty ? partnerLabel.trim() : kYourPartner;
  final paidByViewer = isSpendPaidByViewer(
    expense,
    currentUserId: currentUserId,
    viewerName: viewerProfileName,
  );
  final whoPaidLabel = paidByViewer ? viewerLabel : cleanPartner;
  final byWhoSentenceLabel = paidByViewer ? 'you' : cleanPartner;

  final visibility =
      ExpenseVisibilityExtension.fromSplitRatio(expense.splitRatio);
  final String forLabel;
  switch (visibility) {
    case ExpenseVisibility.privateToMe:
      forLabel = 'Just you';
    case ExpenseVisibility.shared:
      forLabel = hasPartner ? 'Both of you' : viewerLabel;
    case ExpenseVisibility.partnerCanSee:
      forLabel = paidByViewer ? viewerLabel : cleanPartner;
  }

  final affectsPartner =
      hasPartner && visibility != ExpenseVisibility.privateToMe;

  final shortDayLabel = zonedDate.year == zonedNow.year
      ? formatSpendShortDayLabel(zonedDate)
      : '${formatSpendShortDayLabel(zonedDate)} ${zonedDate.year}';
  final whenLabel = formatSpendDetailWhenLabel(zonedDate, now: zonedNow);

  final catBudget = lookupCategoryBudget(
    monthBudget,
    category: canonical,
    rawLabel: categoryLabel,
  );

  var rawCatSpent = 0.0;
  var includedTargetInMonth = false;
  for (final exp in monthSpends) {
    if (deletedIds.contains(exp.id) || !isDayToDaySpend(exp)) continue;
    if (matchesSpendCategory(exp.category, categoryLabel)) {
      rawCatSpent += exp.amount;
      if (exp.id == expense.id) {
        includedTargetInMonth = true;
      }
    }
  }
  if (!includedTargetInMonth &&
      !deletedIds.contains(expense.id) &&
      isDayToDaySpend(expense)) {
    rawCatSpent += expense.amount;
  }
  final catSpentPaise = spendAmountInPaise(rawCatSpent);

  String? categoryOverBudgetLine;
  String? deleteBudgetDropLine;
  if (catBudget != null && catBudget > 0.0) {
    final budgetPaise = spendAmountInPaise(catBudget);
    final budgetFormatted = formatCoveAmount(catBudget);
    if (catSpentPaise > budgetPaise) {
      final overAmt = (catSpentPaise - budgetPaise) / 100.0;
      categoryOverBudgetLine =
          '$categoryLabel is ₹${formatCoveAmount(overAmt)} over its $monthName budget.';
    }

    final afterPaise =
        math.max(0, catSpentPaise - spendAmountInPaise(expense.amount));
    final afterFormatted = formatCoveAmount(afterPaise / 100.0);
    if (catSpentPaise > budgetPaise && afterPaise <= budgetPaise) {
      deleteBudgetDropLine =
          '$categoryLabel drops to ₹$afterFormatted, back under its ₹$budgetFormatted budget.';
    } else {
      deleteBudgetDropLine = '$categoryLabel drops to ₹$afterFormatted.';
    }
  }

  final deleteScopeSuffix = affectsPartner ? ', for both of you.' : '.';
  final deleteSummaryLine =
      '${expense.title} · $shortDayLabel · by $byWhoSentenceLabel. '
      'It comes off $monthName and $categoryLabel$deleteScopeSuffix';

  return SpendDetailViewData(
    expense: expense,
    zonedDate: zonedDate,
    monthKey: monthKey,
    monthName: monthName,
    title: expense.title,
    amount: expense.amount,
    categoryLabel: categoryLabel,
    paidWithLabel: paidWithLabel,
    whoPaidLabel: whoPaidLabel,
    byWhoSentenceLabel: byWhoSentenceLabel,
    forLabel: forLabel,
    whenLabel: whenLabel,
    shortDayLabel: shortDayLabel,
    noteLabel: noteLabel,
    categoryOverBudgetLine: categoryOverBudgetLine,
    deleteSummaryLine: deleteSummaryLine,
    deleteBudgetDropLine: deleteBudgetDropLine,
    affectsPartner: affectsPartner,
  );
}

// ============================================================================
// 9. SEARCH, FILTER & MONTH PICKER (`V3.2j`)
// ============================================================================

/// Canonical normalized key for a stored `LocalExpense.paymentMethod` value.
String? normalizeSpendPaymentMethodKey(String? rawPaymentMethod) {
  if (rawPaymentMethod == null) return null;
  final trimmed = rawPaymentMethod.trim();
  if (trimmed.isEmpty) return null;
  final lower = trimmed.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  switch (lower) {
    case 'upi':
      return 'upi';
    case 'cash':
      return 'cash';
    case 'card':
      return 'card';
    case 'bank_transfer':
    case 'bank transfer':
      return 'bank_transfer';
    default:
      return lower;
  }
}

/// Returns `true` when [rawExpensePaymentMethod] matches [targetFilterKey].
bool matchesSpendPaymentMethod(
  String? rawExpensePaymentMethod,
  String targetFilterKey,
) {
  final expKey = normalizeSpendPaymentMethodKey(rawExpensePaymentMethod);
  final targetKey = normalizeSpendPaymentMethodKey(targetFilterKey);
  if (targetKey == null) return true;
  if (expKey == null) return false;
  return expKey == targetKey;
}

/// Single `PAID WITH` chip option in `Filter spends` (`486:14221` node `486:14264`
/// & `V3.5c` item 4).
@immutable
class V3SpendPaymentFilterOption {
  /// Canonical filter key for a tracked [LocalAccount] (`'account:<id>'`).
  static String accountFilterKey(String accountId) => 'account:$accountId';

  /// Normalized storage/filter key (`'upi'`, `'cash'`, `'card'`,
  /// `'bank_transfer'`, `'account:<id>'`, ...).
  final String key;

  /// Human-readable chip label (`'UPI'`, `'Cash'`, `'HDFC Regalia ··4521'`,
  /// `'Bank ··7781'`, `'Bank transfer'`, ...).
  final String label;

  /// Non-null when this option filters by `LocalExpense.accountRef == accountId`
  /// (`V3.5c` item 4). `null` when filtering by `paymentMethod`.
  final String? accountId;

  /// True when digits (`··last4`) should render in `SpaceMonoCove`.
  final bool monoFigures;

  /// Optional screen-reader label (`"HDFC Regalia, ending 4521"`).
  final String? semanticLabel;

  const V3SpendPaymentFilterOption({
    required this.key,
    required this.label,
    this.accountId,
    this.monoFigures = false,
    this.semanticLabel,
  });

  bool get isAccountOption => accountId != null && accountId!.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3SpendPaymentFilterOption &&
          key == other.key &&
          label == other.label &&
          accountId == other.accountId &&
          monoFigures == other.monoFigures &&
          semanticLabel == other.semanticLabel;

  @override
  int get hashCode =>
      Object.hash(key, label, accountId, monoFigures, semanticLabel);
}

/// Builds the `PAID WITH` options for `Filter spends` (`486:14221` & `V3.5c`
/// item 4):
/// - Always starts with `UPI` and `Cash`.
/// - When tracked cards exist, lists each active card (`"HDFC Regalia ··4521"`)
///   followed by any stopped card that still has linked spends or is currently
///   selected; when no cards exist (or [selectedPaymentMethod] is `'card'`),
///   keeps the plain `'Card'` option as in Phase 2.
/// - Lists tracked bank accounts (`"Bank ··7781"`, active + linked/selected
///   stopped), followed by `Bank transfer` and any custom legacy stored
///   `paymentMethod` values.
List<V3SpendPaymentFilterOption> buildV3FilterPaymentOptions({
  required Iterable<LocalExpense> expenses,
  Iterable<LocalAccount> accounts = const <LocalAccount>[],
  String? selectedAccountId,
  String? selectedPaymentMethod,
  Set<String> deletedIds = const <String>{},
}) {
  final linkedAccountIds = <String>{
    for (final exp in expenses)
      if (!deletedIds.contains(exp.id) &&
          isDayToDaySpend(exp) &&
          exp.accountRef != null &&
          exp.accountRef!.trim().isNotEmpty)
        exp.accountRef!.trim(),
  };
  final cleanSelectedAccId = selectedAccountId?.trim();

  final sortedAccounts = accounts.toList()
    ..sort((a, b) {
      final cmp = a.createdAt.compareTo(b.createdAt);
      return cmp != 0 ? cmp : a.id.compareTo(b.id);
    });

  V3SpendPaymentFilterOption toAccountOption(LocalAccount acc) {
    final stopped = acc.closedAt != null;
    return V3SpendPaymentFilterOption(
      key: V3SpendPaymentFilterOption.accountFilterKey(acc.id),
      label: formatAccountDisplayLabel(
        nickname: acc.nickname,
        last4: acc.last4,
      ),
      accountId: acc.id,
      monoFigures: true,
      semanticLabel: formatAccountSemanticsLabel(
        nickname: acc.nickname,
        last4: acc.last4,
        stopped: stopped,
      ),
    );
  }

  final cardOptions = <V3SpendPaymentFilterOption>[];
  final bankOptions = <V3SpendPaymentFilterOption>[];
  for (final acc in sortedAccounts) {
    final include = acc.closedAt == null ||
        linkedAccountIds.contains(acc.id) ||
        cleanSelectedAccId == acc.id;
    if (!include) continue;
    if (acc.kind == AccountKind.card.wireValue) {
      cardOptions.add(toAccountOption(acc));
    } else if (acc.kind == AccountKind.bank.wireValue) {
      bankOptions.add(toAccountOption(acc));
    }
  }

  final showPlainCard = cardOptions.isEmpty ||
      normalizeSpendPaymentMethodKey(selectedPaymentMethod) == 'card';

  final baseOptions = <V3SpendPaymentFilterOption>[
    const V3SpendPaymentFilterOption(key: 'upi', label: 'UPI'),
    const V3SpendPaymentFilterOption(key: 'cash', label: 'Cash'),
    ...cardOptions,
    if (showPlainCard)
      const V3SpendPaymentFilterOption(key: 'card', label: 'Card'),
    ...bankOptions,
    const V3SpendPaymentFilterOption(
      key: 'bank_transfer',
      label: 'Bank transfer',
    ),
  ];

  final seenMethodKeys = <String>{
    'upi',
    'cash',
    'card',
    'bank_transfer',
  };
  final extras = <V3SpendPaymentFilterOption>[];

  for (final exp in expenses) {
    if (deletedIds.contains(exp.id) || !isDayToDaySpend(exp)) continue;
    final normKey = normalizeSpendPaymentMethodKey(exp.paymentMethod);
    final label = formatSpendPaymentMethodLabel(exp.paymentMethod);
    if (normKey == null || label == null) continue;
    if (seenMethodKeys.add(normKey)) {
      extras.add(V3SpendPaymentFilterOption(key: normKey, label: label));
    }
  }

  return List<V3SpendPaymentFilterOption>.unmodifiable(
    <V3SpendPaymentFilterOption>[
      ...baseOptions,
      ...extras,
    ],
  );
}

/// `WHO` filter choice on `Filter spends` (`486:14221` node `486:14232`).
enum V3SpendWhoFilter {
  everyone,
  you,
  partner,
}

/// `MONTH` scope choice on `Filter spends` (`486:14221` node `486:14278`).
enum V3SpendMonthFilterMode {
  /// Tracks the currently viewed month on Spends (`October` highlighted by
  /// default in `486:14221` without adding a redundant chip on the `All` tab).
  viewedMonth,

  /// Includes matching spends across all months (`Any month` chip in `486:14221`).
  anyMonth,

  /// Pins filtering to a specific `'YYYY-MM'` month chosen in `Filter spends`.
  specificMonth,
}

/// Kind of removable chip rendered above the `All` tab when filters are active
/// (`V3.2j` item 2).
enum V3RemovableFilterChipKind {
  who,
  category,
  paymentMethod,
  month,
  dateRange,
  amountRange,
}

/// Descriptor for one removable filter chip (`<Label> ×`) on the Spends `All` tab.
@immutable
class V3RemovableFilterChipSpec {
  final V3RemovableFilterChipKind kind;
  final String label;
  final V3SpendFilter clearedFilter;

  const V3RemovableFilterChipSpec({
    required this.kind,
    required this.label,
    required this.clearedFilter,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3RemovableFilterChipSpec &&
          kind == other.kind &&
          label == other.label &&
          clearedFilter == other.clearedFilter;

  @override
  int get hashCode => Object.hash(kind, label, clearedFilter);
}

const Object _kFilterUnsetSentinel = Object();

/// Immutable filter state shared by `Filter spends` (`486:14221`), `Search`
/// (`486:14166`), and the Spends `All` tab (`V3.2j` item 2).
///
/// Never affects `V3SpendsBudgetCard` or monthly budget calculations, which
/// always reflect the whole viewed month (`V3.2j` item 2).
@immutable
class V3SpendFilter {
  final V3SpendWhoFilter who;
  final String? category;
  final String? paymentMethod;
  final String? accountId;
  final V3SpendMonthFilterMode monthMode;
  final String? specificMonth;
  final DateTime? startDate;
  final DateTime? endDate;
  final double? minAmount;
  final double? maxAmount;

  const V3SpendFilter({
    this.who = V3SpendWhoFilter.everyone,
    this.category,
    this.paymentMethod,
    this.accountId,
    this.monthMode = V3SpendMonthFilterMode.viewedMonth,
    this.specificMonth,
    this.startDate,
    this.endDate,
    this.minAmount,
    this.maxAmount,
  });

  V3SpendFilter copyWith({
    V3SpendWhoFilter? who,
    Object? category = _kFilterUnsetSentinel,
    Object? paymentMethod = _kFilterUnsetSentinel,
    Object? accountId = _kFilterUnsetSentinel,
    V3SpendMonthFilterMode? monthMode,
    Object? specificMonth = _kFilterUnsetSentinel,
    Object? startDate = _kFilterUnsetSentinel,
    Object? endDate = _kFilterUnsetSentinel,
    Object? minAmount = _kFilterUnsetSentinel,
    Object? maxAmount = _kFilterUnsetSentinel,
  }) {
    return V3SpendFilter(
      who: who ?? this.who,
      category: identical(category, _kFilterUnsetSentinel)
          ? this.category
          : category as String?,
      paymentMethod: identical(paymentMethod, _kFilterUnsetSentinel)
          ? this.paymentMethod
          : paymentMethod as String?,
      accountId: identical(accountId, _kFilterUnsetSentinel)
          ? this.accountId
          : accountId as String?,
      monthMode: monthMode ?? this.monthMode,
      specificMonth: identical(specificMonth, _kFilterUnsetSentinel)
          ? this.specificMonth
          : specificMonth as String?,
      startDate: identical(startDate, _kFilterUnsetSentinel)
          ? this.startDate
          : startDate as DateTime?,
      endDate: identical(endDate, _kFilterUnsetSentinel)
          ? this.endDate
          : endDate as DateTime?,
      minAmount: identical(minAmount, _kFilterUnsetSentinel)
          ? this.minAmount
          : minAmount as double?,
      maxAmount: identical(maxAmount, _kFilterUnsetSentinel)
          ? this.maxAmount
          : maxAmount as double?,
    );
  }

  /// Resolves the `'YYYY-MM'` month restriction (`null` when across all months).
  String? resolveEffectiveMonth({required String viewedMonth}) {
    switch (monthMode) {
      case V3SpendMonthFilterMode.viewedMonth:
        return viewedMonth;
      case V3SpendMonthFilterMode.anyMonth:
        return null;
      case V3SpendMonthFilterMode.specificMonth:
        final m = specificMonth;
        if (m != null && isValidBudgetMonthKey(m)) return m;
        return viewedMonth;
    }
  }

  /// True when either `paymentMethod` or `accountId` is active.
  bool get hasPaymentOrAccountFilter =>
      (paymentMethod != null && paymentMethod!.trim().isNotEmpty) ||
      (accountId != null && accountId!.trim().isNotEmpty);

  /// True when any non-month criterion (`who`, `category`, `paymentMethod`,
  /// `accountId`, `dateRange`, or `amountRange`) is active.
  bool get hasActiveNonMonthFilters =>
      who != V3SpendWhoFilter.everyone ||
      (category != null && category!.trim().isNotEmpty) ||
      hasPaymentOrAccountFilter ||
      startDate != null ||
      endDate != null ||
      minAmount != null ||
      maxAmount != null;

  /// True when at least one removable filter chip should appear on the `All` tab
  /// while viewing [viewedMonth].
  bool hasActiveAllTabFilters({required String viewedMonth}) {
    if (hasActiveNonMonthFilters) return true;
    if (monthMode == V3SpendMonthFilterMode.anyMonth) return true;
    if (monthMode == V3SpendMonthFilterMode.specificMonth &&
        specificMonth != null &&
        specificMonth != viewedMonth) {
      return true;
    }
    return false;
  }

  /// Formats the `Who` dropdown chip label on `Search` (`486:14180`).
  String whoChipLabel({required String partnerLabel}) {
    final cleanPartner =
        partnerLabel.trim().isNotEmpty ? partnerLabel.trim() : kYourPartner;
    switch (who) {
      case V3SpendWhoFilter.everyone:
        return 'Everyone';
      case V3SpendWhoFilter.you:
        return 'You';
      case V3SpendWhoFilter.partner:
        return cleanPartner;
    }
  }

  /// Formats the `Category` dropdown chip label on `Search` (`486:14185`).
  String get categoryChipLabel =>
      (category != null && category!.trim().isNotEmpty)
          ? resolveSpendCategoryLabel(category)
          : 'All categories';

  /// Formats the `"Any account"` dropdown chip label on `Search` (`486:14190`
  /// & `V3.5c` item 4), resolving a tracked card/account's `"Nickname ··last4"`
  /// when [accountId] is active, or the plain payment method otherwise.
  String resolvePaymentChipLabel({
    Iterable<LocalAccount> accounts = const <LocalAccount>[],
  }) {
    final cleanAccId = accountId?.trim();
    if (cleanAccId != null && cleanAccId.isNotEmpty) {
      for (final acc in accounts) {
        if (acc.id == cleanAccId) {
          return formatAccountDisplayLabel(
            nickname: acc.nickname,
            last4: acc.last4,
          );
        }
      }
      return 'Any account';
    }
    if (paymentMethod != null && paymentMethod!.trim().isNotEmpty) {
      return formatSpendPaymentMethodLabel(paymentMethod) ?? 'Any account';
    }
    return 'Any account';
  }

  /// Formats the `Paid with` dropdown chip label on `Search` (`486:14190`) when
  /// no accounts list is required.
  String get paymentChipLabel => resolvePaymentChipLabel();

  /// Formats the `Month` dropdown chip label on `Search` (`486:14195`).
  String monthChipLabel({
    required String viewedMonth,
    required DateTime now,
  }) {
    if (monthMode == V3SpendMonthFilterMode.anyMonth) {
      return 'Any month';
    }
    final target = resolveEffectiveMonth(viewedMonth: viewedMonth) ?? viewedMonth;
    return formatSpendMonthTitle(target, referenceYear: now.year);
  }

  /// Builds the ordered list of removable filter chips (`<Label> ×`) for the
  /// Spends `All` tab (`V3.2j` item 2 & `V3.5c` item 4; Rule 1: no em/en dashes).
  List<V3RemovableFilterChipSpec> buildRemovableChips({
    required String viewedMonth,
    required String partnerLabel,
    required DateTime now,
    Iterable<LocalAccount> accounts = const <LocalAccount>[],
  }) {
    final chips = <V3RemovableFilterChipSpec>[];
    final cleanPartner =
        partnerLabel.trim().isNotEmpty ? partnerLabel.trim() : kYourPartner;

    if (who != V3SpendWhoFilter.everyone) {
      chips.add(
        V3RemovableFilterChipSpec(
          kind: V3RemovableFilterChipKind.who,
          label: who == V3SpendWhoFilter.you ? 'You' : cleanPartner,
          clearedFilter: copyWith(who: V3SpendWhoFilter.everyone),
        ),
      );
    }

    if (category != null && category!.trim().isNotEmpty) {
      chips.add(
        V3RemovableFilterChipSpec(
          kind: V3RemovableFilterChipKind.category,
          label: resolveSpendCategoryLabel(category),
          clearedFilter: copyWith(category: null),
        ),
      );
    }

    final cleanAccId = accountId?.trim();
    if (cleanAccId != null && cleanAccId.isNotEmpty) {
      LocalAccount? matchedAcc;
      for (final acc in accounts) {
        if (acc.id == cleanAccId) {
          matchedAcc = acc;
          break;
        }
      }
      final accLabel = matchedAcc != null
          ? formatAccountDisplayLabel(
              nickname: matchedAcc.nickname,
              last4: matchedAcc.last4,
            )
          : cleanAccId;
      chips.add(
        V3RemovableFilterChipSpec(
          kind: V3RemovableFilterChipKind.paymentMethod,
          label: accLabel,
          clearedFilter: copyWith(accountId: null, paymentMethod: null),
        ),
      );
    } else if (paymentMethod != null && paymentMethod!.trim().isNotEmpty) {
      final label = formatSpendPaymentMethodLabel(paymentMethod);
      if (label != null) {
        chips.add(
          V3RemovableFilterChipSpec(
            kind: V3RemovableFilterChipKind.paymentMethod,
            label: label,
            clearedFilter: copyWith(paymentMethod: null),
          ),
        );
      }
    }

    if (monthMode == V3SpendMonthFilterMode.anyMonth) {
      chips.add(
        V3RemovableFilterChipSpec(
          kind: V3RemovableFilterChipKind.month,
          label: 'Any month',
          clearedFilter: copyWith(
            monthMode: V3SpendMonthFilterMode.viewedMonth,
            specificMonth: null,
          ),
        ),
      );
    } else if (monthMode == V3SpendMonthFilterMode.specificMonth &&
        specificMonth != null &&
        specificMonth != viewedMonth &&
        isValidBudgetMonthKey(specificMonth!)) {
      chips.add(
        V3RemovableFilterChipSpec(
          kind: V3RemovableFilterChipKind.month,
          label: formatSpendMonthTitle(specificMonth!, referenceYear: now.year),
          clearedFilter: copyWith(
            monthMode: V3SpendMonthFilterMode.viewedMonth,
            specificMonth: null,
          ),
        ),
      );
    }

    if (startDate != null || endDate != null) {
      final String rangeLabel;
      if (startDate != null && endDate != null) {
        final sStr = _formatFilterDayShort(startDate!, referenceYear: now.year);
        final eStr = _formatFilterDayShort(endDate!, referenceYear: now.year);
        rangeLabel = sStr == eStr ? sStr : '$sStr to $eStr';
      } else if (startDate != null) {
        rangeLabel =
            'From ${_formatFilterDayShort(startDate!, referenceYear: now.year)}';
      } else {
        rangeLabel =
            'Up to ${_formatFilterDayShort(endDate!, referenceYear: now.year)}';
      }
      chips.add(
        V3RemovableFilterChipSpec(
          kind: V3RemovableFilterChipKind.dateRange,
          label: rangeLabel,
          clearedFilter: copyWith(startDate: null, endDate: null),
        ),
      );
    }

    if (minAmount != null || maxAmount != null) {
      final String amountLabel;
      if (minAmount != null && maxAmount != null) {
        final minStr = '₹${formatCoveAmount(minAmount!)}';
        final maxStr = '₹${formatCoveAmount(maxAmount!)}';
        amountLabel = minStr == maxStr ? minStr : '$minStr to $maxStr';
      } else if (minAmount != null) {
        amountLabel = '₹${formatCoveAmount(minAmount!)} and up';
      } else {
        amountLabel = 'Up to ₹${formatCoveAmount(maxAmount!)}';
      }
      chips.add(
        V3RemovableFilterChipSpec(
          kind: V3RemovableFilterChipKind.amountRange,
          label: amountLabel,
          clearedFilter: copyWith(minAmount: null, maxAmount: null),
        ),
      );
    }

    return List<V3RemovableFilterChipSpec>.unmodifiable(chips);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is V3SpendFilter &&
          who == other.who &&
          category == other.category &&
          paymentMethod == other.paymentMethod &&
          accountId == other.accountId &&
          monthMode == other.monthMode &&
          specificMonth == other.specificMonth &&
          startDate == other.startDate &&
          endDate == other.endDate &&
          minAmount == other.minAmount &&
          maxAmount == other.maxAmount;

  @override
  int get hashCode => Object.hash(
        who,
        category,
        paymentMethod,
        accountId,
        monthMode,
        specificMonth,
        startDate,
        endDate,
        minAmount,
        maxAmount,
      );
}

String _formatFilterDayShort(DateTime date, {required int referenceYear}) {
  final base = '${date.day} ${shortSpendMonthName(date.month)}';
  return date.year == referenceYear ? base : '$base ${date.year}';
}

/// Formats a canonical `'YYYY-MM'` [month] as `'October'` when in
/// [referenceYear], or `'December 2025'` when in another calendar year.
String formatSpendMonthTitle(String month, {required int referenceYear}) {
  final parsed = parseSpendMonthKey(month);
  final name = fullSpendMonthName(parsed.month);
  return parsed.year == referenceYear ? name : '$name ${parsed.year}';
}

String _normalizeSearchText(String input) {
  return input
      .replaceAll('\u2019', "'")
      .replaceAll('\u2018', "'")
      .replaceAll('\u02BC', "'")
      .toLowerCase()
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// Pure local matcher for Spends search (`V3.2j` item 1 & `V3.5c` item 4),
/// checking **title**, **note**, **category**, **linked account**, and
/// **amount** (Indian-grouped, plain digits, `₹`-prefixed, and paise forms)
/// case- and apostrophe-insensitively.
bool matchesSpendSearchQuery(
  LocalExpense expense,
  String query, {
  Map<String, LocalAccount>? accountsById,
}) {
  final normQuery = _normalizeSearchText(query);
  if (normQuery.isEmpty) return true;

  final titleField = _normalizeSearchText(expense.title);
  final rawNote = extractExpenseNotes(expense.category);
  final noteField = rawNote == null ? '' : _normalizeSearchText(rawNote);
  final categoryLabelField =
      _normalizeSearchText(resolveSpendCategoryLabel(expense.category));
  final rawCategoryField =
      _normalizeSearchText(cleanExpenseCategoryName(expense.category));

  String accountField = '';
  final refId = expense.accountRef?.trim();
  if (refId != null && refId.isNotEmpty && accountsById != null) {
    final acc = accountsById[refId];
    if (acc != null) {
      accountField = _normalizeSearchText(
        formatAccountDisplayLabel(nickname: acc.nickname, last4: acc.last4),
      );
    }
  }

  final formattedAmt = formatCoveAmount(expense.amount).toLowerCase();
  final plainAmt = formattedAmt.replaceAll(',', '');
  final paise = spendAmountInPaise(expense.amount);
  final remPaise = paise.abs() % 100;
  final paddedTwoDec = remPaise > 0
      ? '${paise.abs() ~/ 100}.${remPaise.toString().padLeft(2, '0')}'
      : '';

  final fields = <String>[
    titleField,
    if (noteField.isNotEmpty) noteField,
    categoryLabelField,
    if (rawCategoryField != categoryLabelField) rawCategoryField,
    if (accountField.isNotEmpty) accountField,
    formattedAmt,
    plainAmt,
    '₹$formattedAmt',
    '₹$plainAmt',
    if (paddedTwoDec.isNotEmpty) ...<String>[
      paddedTwoDec,
      '₹$paddedTwoDec',
    ],
  ];

  bool fieldContains(String needle) {
    for (final f in fields) {
      if (f.contains(needle)) return true;
    }
    return false;
  }

  if (fieldContains(normQuery)) return true;

  final tokens = normQuery.split(' ').where((t) => t.isNotEmpty).toList();
  if (tokens.length <= 1) return false;
  return tokens.every(fieldContains);
}

bool _matchesSpendFilterCriteria({
  required LocalExpense expense,
  required DateTime zonedDate,
  required V3SpendFilter filter,
  required String? effectiveMonth,
  required String? currentUserId,
  required String? viewerProfileName,
}) {
  if (effectiveMonth != null) {
    final parsed = parseSpendMonthKey(effectiveMonth);
    if (zonedDate.year != parsed.year || zonedDate.month != parsed.month) {
      return false;
    }
  }

  if (filter.who != V3SpendWhoFilter.everyone) {
    final byViewer = isSpendPaidByViewer(
      expense,
      currentUserId: currentUserId,
      viewerName: viewerProfileName,
    );
    if (filter.who == V3SpendWhoFilter.you && !byViewer) return false;
    if (filter.who == V3SpendWhoFilter.partner && byViewer) return false;
  }

  if (filter.category != null && filter.category!.trim().isNotEmpty) {
    if (!matchesSpendCategory(expense.category, filter.category!)) {
      return false;
    }
  }

  if (filter.accountId != null && filter.accountId!.trim().isNotEmpty) {
    if ((expense.accountRef?.trim() ?? '') != filter.accountId!.trim()) {
      return false;
    }
  }

  if (filter.paymentMethod != null && filter.paymentMethod!.trim().isNotEmpty) {
    if (!matchesSpendPaymentMethod(
      expense.paymentMethod,
      filter.paymentMethod!,
    )) {
      return false;
    }
  }

  if (filter.startDate != null) {
    final startDay = DateTime(
      filter.startDate!.year,
      filter.startDate!.month,
      filter.startDate!.day,
    );
    final expDay = DateTime(zonedDate.year, zonedDate.month, zonedDate.day);
    if (expDay.isBefore(startDay)) return false;
  }

  if (filter.endDate != null) {
    final endDay = DateTime(
      filter.endDate!.year,
      filter.endDate!.month,
      filter.endDate!.day,
    );
    final expDay = DateTime(zonedDate.year, zonedDate.month, zonedDate.day);
    if (expDay.isAfter(endDay)) return false;
  }

  if (filter.minAmount != null) {
    if (spendAmountInPaise(expense.amount) <
        spendAmountInPaise(filter.minAmount!)) {
      return false;
    }
  }

  if (filter.maxAmount != null) {
    if (spendAmountInPaise(expense.amount) >
        spendAmountInPaise(filter.maxAmount!)) {
      return false;
    }
  }

  return true;
}

/// Filters and searches day-to-day spends across [expenses], returning matches
/// ordered newest-first (`expenseDate` descending, matching `486:14166` and
/// `spends.js:215`).
List<LocalExpense> filterAndSearchSpends({
  required Iterable<LocalExpense> expenses,
  required V3SpendFilter filter,
  required String viewedMonth,
  required DateTime now,
  required String? currentUserId,
  String query = '',
  String? viewerProfileName,
  Duration? timeZoneOffset,
  Set<String> deletedIds = const <String>{},
  bool ignoreMonthScope = false,
  Map<String, LocalAccount>? accountsById,
}) {
  final effectiveMonth = ignoreMonthScope
      ? null
      : filter.resolveEffectiveMonth(viewedMonth: viewedMonth);

  final matched = <LocalExpense>[];
  for (final exp in expenses) {
    if (deletedIds.contains(exp.id) || !isDayToDaySpend(exp)) continue;
    final zoned = _alignToClockZone(
      exp.expenseDate,
      referenceNow: now,
      timeZoneOffset: timeZoneOffset,
    );
    if (!_matchesSpendFilterCriteria(
      expense: exp,
      zonedDate: zoned,
      filter: filter,
      effectiveMonth: effectiveMonth,
      currentUserId: currentUserId,
      viewerProfileName: viewerProfileName,
    )) {
      continue;
    }
    if (!matchesSpendSearchQuery(exp, query, accountsById: accountsById)) {
      continue;
    }
    matched.add(exp);
  }
  return sortSpendsByDateDesc(matched);
}

/// Single day group on `Search` (`486:14203`) or cross-month filtered `All` tab.
@immutable
class SearchDayGroup {
  /// Calendar date (`DateTime(year, month, day)`).
  final DateTime date;

  /// Uppercase day header (`'21 OCT'`, `'12 SEP'`, or `'12 SEP 2025'`).
  final String headerLabel;

  /// True when [date] matches `now`'s zoned calendar day.
  final bool isToday;

  /// Sum of [spends] on [date].
  final double dayTotal;

  /// Matching spends on [date], ordered newest-first.
  final List<LocalExpense> spends;

  SearchDayGroup({
    required this.date,
    required this.headerLabel,
    required this.isToday,
    required this.dayTotal,
    required List<LocalExpense> spends,
  }) : spends = List<LocalExpense>.unmodifiable(spends);
}

/// Past-month summary row under `"Earlier"` on `Search` (`486:14215`, `spends.js:222`).
@immutable
class SearchEarlierMonthSummary {
  /// Canonical `'YYYY-MM'` month key.
  final String month;

  /// Display title (`'September'` or `'December 2025'`).
  final String monthTitle;

  /// Number of matching spends in [month].
  final int spendCount;

  /// Sum of matching spends in [month].
  final double total;

  /// Shared category label when all matching spends in [month] belong to one
  /// category (`'Fuel'` in `'5 spends · Fuel'`, `486:14217`), else `null`.
  final String? singleCategoryLabel;

  /// Formatted sub-line (`'5 spends · Fuel'` or `'5 spends'`).
  final String subline;

  const SearchEarlierMonthSummary({
    required this.month,
    required this.monthTitle,
    required this.spendCount,
    required this.total,
    required this.singleCategoryLabel,
    required this.subline,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SearchEarlierMonthSummary &&
          month == other.month &&
          monthTitle == other.monthTitle &&
          spendCount == other.spendCount &&
          spendAmountInPaise(total) == spendAmountInPaise(other.total) &&
          singleCategoryLabel == other.singleCategoryLabel &&
          subline == other.subline;

  @override
  int get hashCode => Object.hash(
        month,
        monthTitle,
        spendCount,
        spendAmountInPaise(total),
        singleCategoryLabel,
        subline,
      );
}

/// Complete computed result set for `V3SpendsSearchPage` (`486:14166`).
@immutable
class SpendSearchResult {
  /// Trimmed search query.
  final String query;

  /// Effective `'YYYY-MM'` month scope (`null` when showing results across all months).
  final String? effectiveMonth;

  /// True when a non-empty query had `0` matches in `viewedMonth` (under default
  /// `viewedMonth` mode) and automatically expanded across all months so older
  /// matching spends render directly as rows (`V3.2j` item 1).
  final bool expandedToAllMonths;

  /// Primary matching spends ordered newest-first.
  final List<LocalExpense> matches;

  /// Primary [matches] grouped newest-first by calendar day.
  final List<SearchDayGroup> dayGroups;

  /// Total rupee sum of [matches].
  final double total;

  /// Summary caption (`'4 spends · ₹1,200 · all by you'`, or `'0 spends · ₹0'`,
  /// `486:14201` & `spends.js:214, 220`).
  final String summaryLine;

  /// Past months strictly before [effectiveMonth] that also have matching spends
  /// (`486:14215` `"Earlier"`).
  final List<SearchEarlierMonthSummary> earlierMonths;

  /// Right caption on the `"Earlier"` section header (`'“auto” in past months'`,
  /// `486:14216` & `spends.js:222`).
  final String? earlierRightCaption;

  SpendSearchResult({
    required this.query,
    required this.effectiveMonth,
    required this.expandedToAllMonths,
    required List<LocalExpense> matches,
    required List<SearchDayGroup> dayGroups,
    required this.total,
    required this.summaryLine,
    required List<SearchEarlierMonthSummary> earlierMonths,
    required this.earlierRightCaption,
  })  : matches = List<LocalExpense>.unmodifiable(matches),
        dayGroups = List<SearchDayGroup>.unmodifiable(dayGroups),
        earlierMonths = List<SearchEarlierMonthSummary>.unmodifiable(
          earlierMonths,
        );
}

/// Groups an arbitrary newest-first list of day-to-day spends (within a single
/// month or spanning multiple months/years) into [SearchDayGroup]s.
List<SearchDayGroup> groupFilteredSpendsByCalendarDayDesc({
  required Iterable<LocalExpense> spends,
  required DateTime now,
  Duration? timeZoneOffset,
  double Function(LocalExpense)? amountOf,
}) {
  final amt = amountOf ?? (LocalExpense e) => e.amount;
  final sorted = sortSpendsByDateDesc(spends);
  if (sorted.isEmpty) return const <SearchDayGroup>[];

  final zonedNow = _resolveZonedNow(now, timeZoneOffset: timeZoneOffset);
  final buckets = <String, List<LocalExpense>>{};
  final datesByKey = <String, DateTime>{};

  for (final exp in sorted) {
    final zoned = _alignToClockZone(
      exp.expenseDate,
      referenceNow: now,
      timeZoneOffset: timeZoneOffset,
    );
    final dayDate = DateTime(zoned.year, zoned.month, zoned.day);
    final key =
        '${dayDate.year.toString().padLeft(4, '0')}-${dayDate.month.toString().padLeft(2, '0')}-${dayDate.day.toString().padLeft(2, '0')}';
    datesByKey.putIfAbsent(key, () => dayDate);
    buckets.putIfAbsent(key, () => <LocalExpense>[]).add(exp);
  }

  final keysDesc = datesByKey.keys.toList()..sort((a, b) => b.compareTo(a));
  return List<SearchDayGroup>.unmodifiable(
    keysDesc.map((key) {
      final date = datesByKey[key]!;
      final list = buckets[key]!;
      final rawTotal = list.fold<double>(0.0, (sum, e) => sum + amt(e));
      final monUpper = shortSpendMonthName(date.month).toUpperCase();
      final headerLabel = date.year == zonedNow.year
          ? '${date.day} $monUpper'
          : '${date.day} $monUpper ${date.year}';
      final isToday = date.year == zonedNow.year &&
          date.month == zonedNow.month &&
          date.day == zonedNow.day;
      return SearchDayGroup(
        date: date,
        headerLabel: headerLabel,
        isToday: isToday,
        dayTotal: spendAmountInPaise(rawTotal) / 100.0,
        spends: list,
      );
    }),
  );
}

/// Pure computation of [SpendSearchResult] (`V3.2j` item 1; Figma `486:14166`
/// and `spends.js:205-225`).
SpendSearchResult computeSpendSearchResults({
  required Iterable<LocalExpense> allExpenses,
  required String query,
  required V3SpendFilter filter,
  required String viewedMonth,
  required DateTime now,
  required String? currentUserId,
  String partnerLabel = kYourPartner,
  String? viewerProfileName,
  bool hasPartner = true,
  Duration? timeZoneOffset,
  Set<String> deletedIds = const <String>{},
  Map<String, LocalAccount>? accountsById,
  double Function(LocalExpense)? amountOf,
}) {
  final amt = amountOf ?? (LocalExpense e) => e.amount;
  final trimmedQuery = query.trim();
  final zonedNow = _resolveZonedNow(now, timeZoneOffset: timeZoneOffset);
  final cleanPartner =
      partnerLabel.trim().isNotEmpty ? partnerLabel.trim() : kYourPartner;

  var effectiveMonth = filter.resolveEffectiveMonth(viewedMonth: viewedMonth);
  var primaryMatches = filterAndSearchSpends(
    expenses: allExpenses,
    filter: filter,
    viewedMonth: viewedMonth,
    now: now,
    currentUserId: currentUserId,
    query: trimmedQuery,
    viewerProfileName: viewerProfileName,
    timeZoneOffset: timeZoneOffset,
    deletedIds: deletedIds,
    accountsById: accountsById,
  );

  final allMonthMatches = filterAndSearchSpends(
    expenses: allExpenses,
    filter: filter,
    viewedMonth: viewedMonth,
    now: now,
    currentUserId: currentUserId,
    query: trimmedQuery,
    viewerProfileName: viewerProfileName,
    timeZoneOffset: timeZoneOffset,
    deletedIds: deletedIds,
    ignoreMonthScope: true,
    accountsById: accountsById,
  );

  var expandedToAllMonths = false;
  if (primaryMatches.isEmpty &&
      allMonthMatches.isNotEmpty &&
      trimmedQuery.isNotEmpty &&
      filter.monthMode == V3SpendMonthFilterMode.viewedMonth) {
    primaryMatches = allMonthMatches;
    effectiveMonth = null;
    expandedToAllMonths = true;
  }

  final dayGroups = groupFilteredSpendsByCalendarDayDesc(
    spends: primaryMatches,
    now: now,
    timeZoneOffset: timeZoneOffset,
    amountOf: amountOf,
  );

  final rawTotal = primaryMatches.fold<double>(0.0, (sum, e) => sum + amt(e));
  final total = spendAmountInPaise(rawTotal) / 100.0;

  String whoSuffix = '';
  if (hasPartner && primaryMatches.isNotEmpty) {
    final firstByViewer = isSpendPaidByViewer(
      primaryMatches.first,
      currentUserId: currentUserId,
      viewerName: viewerProfileName,
    );
    final allSamePayer = primaryMatches.every(
      (e) =>
          isSpendPaidByViewer(
            e,
            currentUserId: currentUserId,
            viewerName: viewerProfileName,
          ) ==
          firstByViewer,
    );
    if (allSamePayer) {
      whoSuffix = ' · all by ${firstByViewer ? 'you' : cleanPartner}';
    }
  }

  final countWord = primaryMatches.length == 1 ? 'spend' : 'spends';
  final summaryLine =
      '${primaryMatches.length} $countWord · ₹${formatCoveAmount(total)}$whoSuffix';

  final earlierMonths = <SearchEarlierMonthSummary>[];
  String? earlierRightCaption;
  final shouldShowEarlier = effectiveMonth != null &&
      (trimmedQuery.isNotEmpty || filter.hasActiveNonMonthFilters);

  if (shouldShowEarlier) {
    final byMonth = <String, List<LocalExpense>>{};
    for (final exp in allMonthMatches) {
      final zoned = _alignToClockZone(
        exp.expenseDate,
        referenceNow: now,
        timeZoneOffset: timeZoneOffset,
      );
      final mKey = formatBudgetMonthKey(zoned);
      if (mKey.compareTo(effectiveMonth) < 0) {
        byMonth.putIfAbsent(mKey, () => <LocalExpense>[]).add(exp);
      }
    }

    if (byMonth.isNotEmpty) {
      final monthKeysDesc = byMonth.keys.toList()
        ..sort((a, b) => b.compareTo(a));
      for (final mKey in monthKeysDesc) {
        final list = byMonth[mKey]!;
        final mRawTotal = list.fold<double>(0.0, (sum, e) => sum + amt(e));
        final mTotal = spendAmountInPaise(mRawTotal) / 100.0;
        final categories = <String>{
          for (final e in list) resolveSpendCategoryLabel(e.category),
        };
        final singleCat = categories.length == 1 ? categories.first : null;
        final nWord = list.length == 1 ? 'spend' : 'spends';
        final subline = singleCat != null
            ? '${list.length} $nWord · $singleCat'
            : '${list.length} $nWord';
        earlierMonths.add(
          SearchEarlierMonthSummary(
            month: mKey,
            monthTitle:
                formatSpendMonthTitle(mKey, referenceYear: zonedNow.year),
            spendCount: list.length,
            total: mTotal,
            singleCategoryLabel: singleCat,
            subline: subline,
          ),
        );
      }
      earlierRightCaption = trimmedQuery.isNotEmpty
          ? '“$trimmedQuery” in past months'
          : 'In past months';
    }
  }

  return SpendSearchResult(
    query: trimmedQuery,
    effectiveMonth: effectiveMonth,
    expandedToAllMonths: expandedToAllMonths,
    matches: primaryMatches,
    dayGroups: dayGroups,
    total: total,
    summaryLine: summaryLine,
    earlierMonths: earlierMonths,
    earlierRightCaption: earlierRightCaption,
  );
}

/// Colour tone for a row's second-line status in `V3MonthMenu`
/// (`486:14713`).
enum MonthPickerStatusTone {
  /// Current month (`Now...`) or past month over budget (`V3Colors.burnt`).
  burnt,

  /// Past month within budget (`V3Colors.goodTextOnBg`, `4.61:1` on `bg`).
  good,

  /// Unbudgeted past month (`V3Colors.graphite`).
  neutral,
}

/// Single month entry in `V3MonthMenu` (`486:14713`, `V3.2j` item 3).
@immutable
class MonthPickerItem {
  /// Canonical `'YYYY-MM'` month key.
  final String month;

  /// Display title (`'October'` or `'December 2025'`).
  final String title;

  /// True when [month] is `now`'s current calendar month.
  final bool isCurrentMonth;

  /// Total day-to-day spends in [month].
  final double spent;

  /// Resolved [MonthBudget] for [month] under the `V3.2a` reading rule.
  final MonthBudget budget;

  /// Computed [MonthSpendTotals] for [month].
  final MonthSpendTotals totals;

  /// Second-line status copy (`'Now · runs out 27 Oct'`, `'₹3,820 under budget'`,
  /// `'₹1,200 over budget'`, `'Now · day 1'`, `'Now'`, or empty for a past
  /// month with no budget).
  final String statusLine;

  /// Semantic colour tone for [statusLine].
  final MonthPickerStatusTone statusTone;

  const MonthPickerItem({
    required this.month,
    required this.title,
    required this.isCurrentMonth,
    required this.spent,
    required this.budget,
    required this.totals,
    required this.statusLine,
    required this.statusTone,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MonthPickerItem &&
          month == other.month &&
          title == other.title &&
          isCurrentMonth == other.isCurrentMonth &&
          spendAmountInPaise(spent) == spendAmountInPaise(other.spent) &&
          budget == other.budget &&
          totals == other.totals &&
          statusLine == other.statusLine &&
          statusTone == other.statusTone;

  @override
  int get hashCode => Object.hash(
        month,
        title,
        isCurrentMonth,
        spendAmountInPaise(spent),
        budget,
        totals,
        statusLine,
        statusTone,
      );
}

bool _budgetRowHasActiveBudget(LocalBudgetMonth row) {
  if (normalizeBudgetTotal(row.total) != null) return true;
  return decodeBudgetCategoryMap(row.categoryJson).isNotEmpty;
}

/// Pure computation of [MonthPickerItem]s for `V3MonthMenu`
/// (`V3.2j` item 3; Figma `486:14713` & `spends.js:348-357`):
/// - Includes every month `<= currentMonth` that has day-to-day spends or a
///   budget (explicit or carried forward from an earlier explicit `LocalBudgetMonths`
///   row).
/// - **Current month is never omitted** (`currentMonth` is always offered even
///   on Day one when no spends or budgets exist yet).
/// - **Future months (`> currentMonth`) are never offered**.
/// - Each month resolves its own [MonthBudget] via [resolveBudgetForMonth]
///   (`V3.2a`), so editing a later month's budget never rewrites an older month.
List<MonthPickerItem> computeMonthPickerItems({
  required Iterable<LocalExpense> expenses,
  required Iterable<LocalBudgetMonth> budgetRows,
  required DateTime now,
  double? legacyMonthlyBudget,
  Duration? timeZoneOffset,
  Set<String> deletedIds = const <String>{},
}) {
  final zonedNow = _resolveZonedNow(now, timeZoneOffset: timeZoneOffset);
  final currentMonth = formatBudgetMonthKey(zonedNow);

  final offeredMonths = <String>{currentMonth};
  String? earliestPositiveBudgetMonth;

  final budgetRowList = budgetRows.toList(growable: false);
  for (final row in budgetRowList) {
    if (!isValidBudgetMonthKey(row.month)) continue;
    if (row.month.compareTo(currentMonth) > 0) continue;
    if (_budgetRowHasActiveBudget(row)) {
      offeredMonths.add(row.month);
      if (earliestPositiveBudgetMonth == null ||
          row.month.compareTo(earliestPositiveBudgetMonth) < 0) {
        earliestPositiveBudgetMonth = row.month;
      }
    }
  }

  final validSpends = <LocalExpense>[];
  for (final exp in expenses) {
    if (deletedIds.contains(exp.id) || !isDayToDaySpend(exp)) continue;
    validSpends.add(exp);
    final zoned = _alignToClockZone(
      exp.expenseDate,
      referenceNow: now,
      timeZoneOffset: timeZoneOffset,
    );
    final mKey = formatBudgetMonthKey(zoned);
    if (mKey.compareTo(currentMonth) <= 0) {
      offeredMonths.add(mKey);
    }
  }

  // Also offer any intermediate month between `earliestPositiveBudgetMonth` and
  // `currentMonth` whose V3.2a carried-forward budget is active (without ever
  // fabricating pre-history months from `legacyMonthlyBudget` alone).
  if (earliestPositiveBudgetMonth != null) {
    final start = parseSpendMonthKey(earliestPositiveBudgetMonth);
    var cursor = DateTime(start.year, start.month, 1);
    final end = DateTime(zonedNow.year, zonedNow.month, 1);
    while (cursor.isBefore(end)) {
      final mKey = formatBudgetMonthKey(cursor);
      if (!offeredMonths.contains(mKey)) {
        final resolved = resolveBudgetForMonth(
          month: mKey,
          rows: budgetRowList,
          legacyMonthlyBudget: null,
        );
        if (resolved.hasTotal || resolved.categories.isNotEmpty) {
          offeredMonths.add(mKey);
        }
      }
      cursor = DateTime(cursor.year, cursor.month + 1, 1);
    }
  }

  final sortedMonthsDesc = offeredMonths.toList()
    ..sort((a, b) => b.compareTo(a));

  return List<MonthPickerItem>.unmodifiable(
    sortedMonthsDesc.map((mKey) {
      final isCurrent = mKey == currentMonth;
      final monthBudget = resolveBudgetForMonth(
        month: mKey,
        rows: budgetRowList,
        legacyMonthlyBudget: legacyMonthlyBudget,
      );
      final totals = computeMonthSpendTotals(
        month: mKey,
        expenses: validSpends,
        monthBudget: monthBudget,
        now: now,
        timeZoneOffset: timeZoneOffset,
        deletedIds: deletedIds,
      );

      final String statusLine;
      final MonthPickerStatusTone statusTone;

      if (isCurrent) {
        statusTone = MonthPickerStatusTone.burnt;
        if (totals.isOverBudget && totals.ranOutDate != null) {
          statusLine =
              'Now · ran out ${totals.ranOutDate!.day} ${totals.monthShort}';
        } else if (totals.isHeadingOver && totals.runsOutDate != null) {
          statusLine =
              'Now · runs out ${totals.runsOutDate!.day} ${totals.monthShort}';
        } else if (totals.daysElapsed == 1 && totals.spendCount == 0) {
          statusLine = 'Now · day 1';
        } else {
          statusLine = 'Now';
        }
      } else if (totals.hasBudget) {
        if (totals.isOverBudget) {
          statusTone = MonthPickerStatusTone.burnt;
          statusLine = '₹${formatCoveAmount(totals.overBy)} over budget';
        } else {
          statusTone = MonthPickerStatusTone.good;
          final underAmt = math.max(0.0, totals.left ?? 0.0);
          statusLine = '₹${formatCoveAmount(underAmt)} under budget';
        }
      } else {
        // PROPOSED (V3.13d): a past month with no budget shows only its
        // total in the month menu, no state line.
        statusTone = MonthPickerStatusTone.neutral;
        statusLine = '';
      }

      return MonthPickerItem(
        month: mKey,
        title: formatSpendMonthTitle(mKey, referenceYear: zonedNow.year),
        isCurrentMonth: isCurrent,
        spent: totals.spent,
        budget: monthBudget,
        totals: totals,
        statusLine: statusLine,
        statusTone: statusTone,
      );
    }),
  );
}

// ============================================================================
// 10. BUDGET SETUP & BUDGET HELD CELEBRATION (`V3.2k`)
// ============================================================================

/// Supported `"Warn me at"` percentage choices on `V3BudgetSetupSheet`
/// (`486:14354`, `spends.js:420`).
const List<int> kBudgetWarnAtPercentOptions = <int>[70, 80, 90];

/// Default `"Warn me at"` percentage (`80%`, `03-rules-and-maths.md` § Budgets).
const int kDefaultBudgetWarnAtPercent = 80;

/// Days at the start of a new month (`1..7`) during which `"Budget held"`
/// (`486:15440`) may auto-present on first open for the immediately preceding
/// completed month (`V3.2k` item 4: `"Month end is the only trigger; do not
/// show it mid-month"`).
const int kBudgetHeldTriggerWindowDays = 7;

/// Live summary card computation for `V3BudgetSetupSheet` (`486:14361`..`486:14368`,
/// `V3.2k` item 1).
@immutable
class BudgetSetupSummary {
  /// Canonical `'YYYY-MM'` month key.
  final String month;

  /// Full month name (`'October'`).
  final String monthName;

  /// Number of days in [month] (`31` for October).
  final int daysInMonth;

  /// Normalized positive monthly total, or `null` when `0` / empty (`"no budget"`).
  final double? effectiveTotal;

  /// Daily allowance `round(effectiveTotal / daysInMonth)` (`₹1,613`), or `0`
  /// when [effectiveTotal] is `null`.
  final int dailyAllowance;

  /// Running sum of all positive per-category budget amounts (`₹30,000`).
  final double categorySum;

  /// Unallocated remainder `max(0, effectiveTotal - categorySum)` (`₹20,000`).
  final double unallocatedAmount;

  /// Over-allocated excess `max(0, categorySum - effectiveTotal)` when
  /// [isOverAllocated] is `true`, else `0`.
  final double overAllocatedAmount;

  /// True when [hasTotal] and `categorySum > effectiveTotal`.
  final bool isOverAllocated;

  /// Prose prefix on the summary card caption (`'A day in October.'` or
  /// `'A day in October. '`).
  final String captionLead;

  /// Trailing gap sentence (`'₹20,000 is free for anything else.'` or
  /// `'₹4,000 over budget.'`), or `null` when [effectiveTotal] is `null`.
  final String? captionGapText;

  const BudgetSetupSummary({
    required this.month,
    required this.monthName,
    required this.daysInMonth,
    required this.effectiveTotal,
    required this.dailyAllowance,
    required this.categorySum,
    required this.unallocatedAmount,
    required this.overAllocatedAmount,
    required this.isOverAllocated,
    required this.captionLead,
    required this.captionGapText,
  });

  bool get hasTotal => effectiveTotal != null && effectiveTotal! > 0.0;

  /// Full combined caption string (`'A day in October. ₹20,000 is free for anything else.'`).
  String get fullCaption =>
      captionGapText == null ? captionLead : '$captionLead$captionGapText';
}

/// Pure calculation of [BudgetSetupSummary] for `V3BudgetSetupSheet` (`486:14361`).
BudgetSetupSummary computeBudgetSetupSummary({
  required String month,
  required double? draftTotal,
  required Map<String, double> draftCategories,
}) {
  final parsed = parseSpendMonthKey(month);
  final dim = daysInCalendarMonth(parsed.year, parsed.month);
  final mName = fullSpendMonthName(parsed.month);
  final effectiveTotal = normalizeBudgetTotal(draftTotal);
  final hasTotal = effectiveTotal != null && effectiveTotal > 0.0;

  var catPaise = 0;
  for (final rawVal in draftCategories.values) {
    final norm = normalizeBudgetTotal(rawVal);
    if (norm != null) {
      catPaise += spendAmountInPaise(norm);
    }
  }
  final categorySum = catPaise / 100.0;

  final dailyAllowance =
      hasTotal ? roundSpendHalfUp(effectiveTotal / dim) : 0;

  if (!hasTotal) {
    return BudgetSetupSummary(
      month: month,
      monthName: mName,
      daysInMonth: dim,
      effectiveTotal: null,
      dailyAllowance: 0,
      categorySum: categorySum,
      unallocatedAmount: 0.0,
      overAllocatedAmount: 0.0,
      isOverAllocated: false,
      captionLead: 'A day in $mName.',
      captionGapText: null,
    );
  }

  final totalPaise = spendAmountInPaise(effectiveTotal);
  final diffPaise = totalPaise - catPaise;
  if (diffPaise >= 0) {
    final freeAmt = diffPaise / 100.0;
    return BudgetSetupSummary(
      month: month,
      monthName: mName,
      daysInMonth: dim,
      effectiveTotal: effectiveTotal,
      dailyAllowance: dailyAllowance,
      categorySum: categorySum,
      unallocatedAmount: freeAmt,
      overAllocatedAmount: 0.0,
      isOverAllocated: false,
      captionLead: 'A day in $mName. ',
      captionGapText: '₹${formatCoveAmount(freeAmt)} is free for anything else.',
    );
  }

  final overAmt = (-diffPaise) / 100.0;
  return BudgetSetupSummary(
    month: month,
    monthName: mName,
    daysInMonth: dim,
    effectiveTotal: effectiveTotal,
    dailyAllowance: dailyAllowance,
    categorySum: categorySum,
    unallocatedAmount: 0.0,
    overAllocatedAmount: overAmt,
    isOverAllocated: true,
    captionLead: 'A day in $mName. ',
    captionGapText: '₹${formatCoveAmount(overAmt)} over budget.',
  );
}

/// Resolves the immediately preceding month's [MonthBudget] when a positive
/// prior-month budget actually exists (`V3.2k` item 2: `"Suggest no numbers
/// (never invent), but a 'last month's budget' shortcut is allowed when one
/// exists"`).
MonthBudget? resolveLastMonthBudgetShortcut({
  required String month,
  required Iterable<LocalBudgetMonth> budgetRows,
}) {
  final prevKey = previousSpendMonthKey(month);
  final resolved = resolveBudgetForMonth(
    month: prevKey,
    rows: budgetRows,
    legacyMonthlyBudget: null,
  );
  if (!resolved.hasTotal) return null;
  return resolved;
}

/// View model for the `"Budget held"` celebration (`486:15440`, `wave3.js:21-24`,
/// `V3.2k` item 4).
@immutable
class BudgetHeldCelebrationData {
  /// Completed `'YYYY-MM'` month that stayed within budget (`'2026-09'`).
  final String month;

  /// Full month name (`'September'`).
  final String monthName;

  /// Following month name (`'October'`).
  final String nextMonthName;

  /// Computed [MonthSpendTotals] for [month].
  final MonthSpendTotals totals;

  /// Non-negative leftover rupee amount `max(0, budget - spent)` (`₹3,820`).
  final double leftOver;

  /// Uppercase green eyebrow (`'BUDGET HELD · SEPTEMBER'`, `486:15448`).
  final String eyebrow;

  /// Hero title (`'September stayed inside the budget'`, `486:15449`).
  final String title;

  /// Proof subline (`'₹46,180 of ₹50,000. ₹3,820 left over.'`, `486:15450`).
  final String proofLine;

  /// Action card title (`'Keep what’s left'`, `486:15452`).
  final String cardTitle;

  /// Action card body (`'Put the ₹3,820 into Emergency fund before it blends into October.'`, `486:15453`).
  final String cardBody;

  /// Quiet link label (`'Read September’s report'`, `486:15458`).
  final String reportLinkLabel;

  /// Shared partner footnote (`'Ancy sees this too.'`, `486:15462`), or `null`
  /// in a solo home.
  final String? partnerFootnote;

  const BudgetHeldCelebrationData({
    required this.month,
    required this.monthName,
    required this.nextMonthName,
    required this.totals,
    required this.leftOver,
    required this.eyebrow,
    required this.title,
    required this.proofLine,
    required this.cardTitle,
    required this.cardBody,
    required this.reportLinkLabel,
    required this.partnerFootnote,
  });

  /// Builds [BudgetHeldCelebrationData] directly from a completed budget-held
  /// [totals] snapshot (used by both the month-end trigger and standalone
  /// celebration rendering).
  factory BudgetHeldCelebrationData.fromTotals({
    required MonthSpendTotals totals,
    bool hasPartner = true,
    String partnerLabel = kYourPartner,
  }) {
    final leftOver = math.max(0.0, totals.left ?? 0.0);
    final budgetVal = totals.budget ?? totals.spent;
    final nextMonthDate = DateTime(totals.year, totals.monthNumber + 1, 1);
    final nextMonthName = fullSpendMonthName(nextMonthDate.month);
    final cleanPartner = partnerLabel.trim();

    return BudgetHeldCelebrationData(
      month: totals.month,
      monthName: totals.monthName,
      nextMonthName: nextMonthName,
      totals: totals,
      leftOver: leftOver,
      eyebrow: 'BUDGET HELD · ${totals.monthName.toUpperCase()}',
      title: '${totals.monthName} stayed inside the budget',
      proofLine:
          '₹${formatCoveAmount(totals.spent)} of ₹${formatCoveAmount(budgetVal)}. '
          '₹${formatCoveAmount(leftOver)} left over.',
      cardTitle: 'Keep what’s left',
      cardBody:
          'Put the ₹${formatCoveAmount(leftOver)} into Emergency fund before it blends into $nextMonthName.',
      reportLinkLabel: 'Read ${totals.monthName}’s report',
      partnerFootnote:
          (hasPartner && cleanPartner.isNotEmpty) ? '$cleanPartner sees this too.' : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BudgetHeldCelebrationData &&
          month == other.month &&
          totals == other.totals &&
          partnerFootnote == other.partnerFootnote;

  @override
  int get hashCode => Object.hash(month, totals, partnerFootnote);
}

/// Pure eligibility evaluation for the `"Budget held"` celebration (`486:15440`,
/// `V3.2k` item 4):
/// - **Month end is the only trigger**: evaluates only within the start-of-month
///   open window (`zonedNow.day <= kBudgetHeldTriggerWindowDays`) for the
///   immediately preceding completed calendar month (`previousSpendMonthKey`);
///   never triggers mid-month (`21 Oct`, `30 Oct`, `31 Oct`, etc.).
/// - Requires an active positive budget on the ended month where
///   `spent <= budget` (`totals.isBudgetHeld == true`). Never triggers when the
///   month went over budget or had no budget.
/// - Requires that the ended month actually existed for the household (either
///   had at least one day-to-day spend or an explicit `LocalBudgetMonths` row
///   on or before that month) so a brand-new home never celebrates a pre-signup
///   month via `legacyMonthlyBudget` alone.
/// - Suppresses any month already in [seenMonths].
BudgetHeldCelebrationData? computePendingBudgetHeldCelebration({
  required DateTime now,
  required Iterable<LocalExpense> expenses,
  required Iterable<LocalBudgetMonth> budgetRows,
  required Set<String> seenMonths,
  double? legacyMonthlyBudget,
  DateTime? homeCreatedAt,
  bool hasPartner = true,
  String partnerLabel = kYourPartner,
  Duration? timeZoneOffset,
  Set<String> deletedIds = const <String>{},
}) {
  final zonedNow = _resolveZonedNow(now, timeZoneOffset: timeZoneOffset);
  if (zonedNow.day > kBudgetHeldTriggerWindowDays) {
    return null;
  }

  final currentMonth = formatBudgetMonthKey(zonedNow);
  final endedMonth = previousSpendMonthKey(currentMonth);
  if (seenMonths.contains(endedMonth)) {
    return null;
  }

  final rowList = budgetRows.toList(growable: false);
  final endedBudget = resolveBudgetForMonth(
    month: endedMonth,
    rows: rowList,
    legacyMonthlyBudget: legacyMonthlyBudget,
  );
  if (!endedBudget.hasTotal) {
    return null;
  }

  final totals = computeMonthSpendTotals(
    month: endedMonth,
    expenses: expenses,
    monthBudget: endedBudget,
    now: now,
    timeZoneOffset: timeZoneOffset,
    deletedIds: deletedIds,
  );
  if (!totals.isBudgetHeld) {
    return null;
  }

  final hasExplicitBudgetOnOrBefore = rowList.any(
    (r) =>
        isValidBudgetMonthKey(r.month) &&
        r.month.compareTo(endedMonth) <= 0 &&
        normalizeBudgetTotal(r.total) != null,
  );
  if (totals.spendCount == 0 && !hasExplicitBudgetOnOrBefore) {
    return null;
  }

  if (homeCreatedAt != null &&
      totals.spendCount == 0 &&
      !rowList.any((r) => r.month == endedMonth)) {
    final createdZoned = _alignToClockZone(
      homeCreatedAt,
      referenceNow: now,
      timeZoneOffset: timeZoneOffset,
    );
    final createdMonthStart = DateTime(createdZoned.year, createdZoned.month, 1);
    final endedMonthStart = DateTime(totals.year, totals.monthNumber, 1);
    if (createdMonthStart.isAfter(endedMonthStart)) {
      return null;
    }
  }

  return BudgetHeldCelebrationData.fromTotals(
    totals: totals,
    hasPartner: hasPartner,
    partnerLabel: partnerLabel,
  );
}
