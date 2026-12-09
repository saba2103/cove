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

/// Cove's guess from a typed [name] (change 20, PROPOSED order p16a item 4):
/// the category of the last spend whose name starts with it, then words it
/// knows in the name. `null` under three letters or when nothing matches.
/// Only categories in [available] are guessed.
V3SpendCategoryGuess? guessV3SpendCategoryFromName({
  required String name,
  required Iterable<LocalExpense> expenses,
  required List<String> available,
}) {
  final q = name.trim().toLowerCase();
  if (q.length < 3) return null;
  final norm = normalizeSpendTitleForComparison(q);
  for (final e in sortSpendsByDateDesc(expenses)) {
    if (!isDayToDaySpend(e)) continue;
    if (!normalizeSpendTitleForComparison(e.title).startsWith(norm)) continue;
    final cat = _find(available, resolveSpendCategoryLabel(e.category));
    if (cat != null) {
      return V3SpendCategoryGuess(cat, V3SpendCategoryGuessReason.name);
    }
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
