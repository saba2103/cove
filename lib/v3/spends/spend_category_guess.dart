import 'package:flutter/foundation.dart';

import '../../sync/db/app_database.dart';
import 'spend_maths.dart';

/// Words Cove knows in a spend's name (change 20; `wave6.js` `CAT_WORDS`).
const Map<String, List<String>> kV3SpendCategoryWords = <String, List<String>>{
  'Eating out': <String>['swiggy', 'zomato', 'cafe', 'café', 'coffee', 'dinner', 'lunch', 'breakfast', 'pizza', 'momo', 'biryani', 'chai', 'toit', 'restaurant', 'dessert', 'drinks'],
  'Groceries': <String>['blinkit', 'zepto', 'bigbasket', 'instamart', 'namdhari', 'milk', 'eggs', 'bread', 'vegetables', 'fruit', 'grocer', 'curd', 'dmart'],
  'Fuel': <String>['uber', 'ola', 'rapido', 'auto', 'cab', 'petrol', 'diesel', 'fuel', 'metro', 'parking'],
  'Pets': <String>['vet', 'pet', 'lyla', 'cabo', 'luca', 'dog', 'grooming', 'kibble'],
  'Health': <String>['pharmacy', 'medicine', 'doctor', 'dentist', 'clinic', 'apollo', 'lab test', 'gym'],
  'Home': <String>['plumber', 'electrician', 'cleaning', 'ikea', 'bulb', 'cushion', 'curtain', 'detergent', 'repair'],
  'Travel': <String>['flight', 'train', 'hotel', 'bus', 'trip', 'airbnb', 'makemytrip', 'irctc'],
  'Gifts': <String>['gift', 'birthday', 'present', 'flowers', 'cake'],
};

/// Why Cove picked a category on New spend (change 20).
enum V3SpendCategoryGuessReason { name, word, time }

@immutable
class V3SpendCategoryGuess {
  final String category;
  final V3SpendCategoryGuessReason reason;

  const V3SpendCategoryGuess(this.category, this.reason);

  /// The line under the grid (change 20; `wave6.js` `catGrid`).
  String line(String name) => switch (reason) {
    V3SpendCategoryGuessReason.name =>
      'Picked from “${name.trim()}” last time. Tap to change.',
    V3SpendCategoryGuessReason.word => 'Picked from the name. Tap to change.',
    V3SpendCategoryGuessReason.time => 'Picked for this time of day. Tap to change.',
  };

  @override
  bool operator ==(Object other) =>
      other is V3SpendCategoryGuess &&
      other.category == category &&
      other.reason == reason;

  @override
  int get hashCode => Object.hash(category, reason);
}

/// How many day-to-day spends in [monthSpends] each category label holds,
/// keyed by [v3CategoryKey].
Map<String, int> countV3SpendCategoryUse(Iterable<LocalExpense> monthSpends) {
  final counts = <String, int>{};
  for (final e in monthSpends) {
    if (!isDayToDaySpend(e)) continue;
    final key = v3CategoryKey(resolveSpendCategoryLabel(e.category));
    counts[key] = (counts[key] ?? 0) + 1;
  }
  return counts;
}

/// [categories] ordered by this month's use, most first; ties keep the
/// order of [categories] (`wave6.js` `topCats`).
List<String> rankV3SpendCategories({
  required List<String> categories,
  required Map<String, int> counts,
}) {
  final indexed = <(int, String)>[
    for (var i = 0; i < categories.length; i++) (i, categories[i]),
  ];
  indexed.sort((a, b) {
    final byCount = (counts[v3CategoryKey(b.$2)] ?? 0)
        .compareTo(counts[v3CategoryKey(a.$2)] ?? 0);
    return byCount != 0 ? byCount : a.$1.compareTo(b.$1);
  });
  return <String>[for (final e in indexed) e.$2];
}

/// The five tiles of the grid: the five most used, and a [picked] category
/// outside them takes the fifth (change 20).
List<String> topFiveV3SpendCategories(List<String> ranked, {String? picked}) {
  final top = ranked.take(5).toList();
  if (picked != null &&
      top.isNotEmpty &&
      !top.any((c) => v3CategoryKey(c) == v3CategoryKey(picked))) {
    top[top.length - 1] = picked;
  }
  return top;
}

/// Before a name is typed: lunch (12 to 2:30 PM) and dinner (7:30 to
/// 10:30 PM) lean to Eating out, otherwise the most used (`wave6.js` `timeCat`).
/// PROPOSED (p16a item 4).
V3SpendCategoryGuess? timeOfDayV3SpendCategory({
  required DateTime now,
  required List<String> ranked,
}) {
  if (ranked.isEmpty) return null;
  final h = now.hour + now.minute / 60.0;
  final mealTime = (h >= 12 && h < 14.5) || (h >= 19.5 && h < 22.5);
  final eatingOut = _find(ranked, 'Eating out');
  final cat = mealTime && eatingOut != null ? eatingOut : ranked.first;
  return V3SpendCategoryGuess(cat, V3SpendCategoryGuessReason.time);
}

/// The past spends' names, built once per spends snapshot, so a key in
/// New spend's name field does a prefix look-up instead of sorting and
/// normalising every spend (V3.16j item 7).
///
/// Holds each normalised title once (sorted, for a binary-search prefix
/// range) with its distinct categories, newest first, each with its rank in
/// the newest-first order of every spend.
class V3SpendNameIndex {
  final List<String> _titles;
  final List<List<(int, String)>> _categories;

  V3SpendNameIndex._(this._titles, this._categories);

  /// The index for no spends.
  static final V3SpendNameIndex empty = V3SpendNameIndex._(const [], const []);

  /// How many distinct names the index holds.
  int get length => _titles.length;

  factory V3SpendNameIndex.build(Iterable<LocalExpense> expenses) {
    final byTitle = <String, List<(int, String)>>{};
    final sorted = sortSpendsByDateDesc(expenses);
    for (var rank = 0; rank < sorted.length; rank++) {
      final e = sorted[rank];
      final label = resolveSpendCategoryLabel(e.category);
      final key = v3CategoryKey(label);
      final cats = byTitle.putIfAbsent(
        normalizeSpendTitleForComparison(e.title),
        () => <(int, String)>[],
      );
      if (cats.any((c) => v3CategoryKey(c.$2) == key)) continue;
      cats.add((rank, label));
    }
    final titles = byTitle.keys.toList()..sort();
    return V3SpendNameIndex._(
      titles,
      <List<(int, String)>>[for (final t in titles) byTitle[t]!],
    );
  }

  /// The category (from [available]) of the newest spend whose normalised
  /// title starts with [prefix], or `null`.
  String? lastCategoryFor(String prefix, List<String> available) {
    var lo = 0;
    var hi = _titles.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (_titles[mid].compareTo(prefix) < 0) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    int? bestRank;
    String? best;
    for (var i = lo; i < _titles.length && _titles[i].startsWith(prefix); i++) {
      for (final (rank, label) in _categories[i]) {
        if (bestRank != null && rank >= bestRank) break;
        final cat = _find(available, label);
        if (cat == null) continue;
        bestRank = rank;
        best = cat;
        break;
      }
    }
    return best;
  }
}

/// Cove's guess from a typed [name] (change 20, PROPOSED order p16a item 4):
/// the category of the last spend whose name starts with it, then words it
/// knows in the name. `null` under three letters or when nothing matches.
/// Only categories in [available] are guessed.
V3SpendCategoryGuess? guessV3SpendCategoryFromName({
  required String name,
  required Iterable<LocalExpense> expenses,
  required List<String> available,
}) => guessV3SpendCategoryFromIndex(
  name: name,
  index: V3SpendNameIndex.build(expenses),
  available: available,
);

/// [guessV3SpendCategoryFromName] over a prebuilt [index]
/// (`v3SpendNameIndexProvider`).
V3SpendCategoryGuess? guessV3SpendCategoryFromIndex({
  required String name,
  required V3SpendNameIndex index,
  required List<String> available,
}) {
  final q = name.trim().toLowerCase();
  if (q.length < 3) return null;
  final byName = index.lastCategoryFor(
    normalizeSpendTitleForComparison(q),
    available,
  );
  if (byName != null) {
    return V3SpendCategoryGuess(byName, V3SpendCategoryGuessReason.name);
  }
  for (final entry in kV3SpendCategoryWords.entries) {
    if (!entry.value.any(q.contains)) continue;
    final cat = _find(available, entry.key);
    if (cat != null) {
      return V3SpendCategoryGuess(cat, V3SpendCategoryGuessReason.word);
    }
  }
  return null;
}

String? _find(List<String> labels, String label) {
  final key = v3CategoryKey(label);
  for (final l in labels) {
    if (v3CategoryKey(l) == key) return l;
  }
  return null;
}
