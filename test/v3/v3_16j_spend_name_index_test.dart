// V3.16j item 7: Cove's category guess on New spend looks the typed name up
// in an index built once per spends snapshot (`v3SpendNameIndexProvider`),
// not by sorting and normalising every spend on each key. Same answers as
// the old full scan.
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderBase;
import 'package:flutter_test/flutter_test.dart';

LocalExpense _spend(String id, String title, String category, DateTime at) =>
    LocalExpense(
      id: id,
      homeId: V3SpendFixture.homeId,
      title: title,
      amount: 500,
      currency: 'INR',
      paidBy: V3SpendFixture.viewerUserId,
      splitRatio: 0.5,
      expenseDate: at,
      category: category,
      paymentMethod: 'upi',
      isTransfer: false,
      createdAt: at,
    );

/// The pre-V3.16j guess by name: sort every spend, newest first, and take
/// the first whose normalised title starts with the typed one.
String? _oldByName(String name, List<LocalExpense> all, List<String> available) {
  final q = name.trim().toLowerCase();
  if (q.length < 3) return null;
  final norm = normalizeSpendTitleForComparison(q);
  for (final e in sortSpendsByDateDesc(all)) {
    if (!normalizeSpendTitleForComparison(e.title).startsWith(norm)) continue;
    final key = v3CategoryKey(resolveSpendCategoryLabel(e.category));
    for (final l in available) {
      if (v3CategoryKey(l) == key) return l;
    }
  }
  return null;
}

class _Snapshot extends Notifier<List<LocalExpense>> {
  @override
  List<LocalExpense> build() => const <LocalExpense>[];
  void set(List<LocalExpense> v) => state = v;
}

final _snapshot = NotifierProvider<_Snapshot, List<LocalExpense>>(_Snapshot.new);

final class _Builds extends ProviderObserver {
  int count = 0;
  bool _isIndex(ProviderBase<Object?> p) => identical(p, v3SpendNameIndexProvider);

  @override
  void didAddProvider(ProviderObserverContext context, Object? value) {
    if (_isIndex(context.provider)) count++;
  }

  @override
  void didUpdateProvider(
    ProviderObserverContext context,
    Object? previousValue,
    Object? newValue,
  ) {
    if (_isIndex(context.provider)) count++;
  }
}

void main() {
  const categories = <String>[
    'Groceries', 'Eating out', 'Fuel', 'Home', 'Pets', 'Health', 'Travel', 'Gifts', //
  ];
  const names = <String>[
    'Namdhari’s', 'Namdhari fresh', 'Swiggy', 'Swiggy Instamart', 'Petrol',
    'Petrol pump', 'Vet visit', 'Toit', 'Apollo pharmacy', 'IKEA', 'Uber',
    'Ola', 'Blinkit', 'Cake shop', 'Coffee', 'Dinner out',
  ];
  final history = List<LocalExpense>.generate(
    2000,
    (i) => _spend(
      'h$i',
      '${names[(i * 7) % names.length]}${i % 5 == 0 ? ' ${i % 3}' : ''}',
      categories[(i * 3) % categories.length],
      DateTime(2025, 1, 1).add(Duration(hours: i * 7 + (i % 4) * 3)),
    ),
  );

  group('V3.16j the name index', () {
    test('the same answer as the full scan, for every prefix of every name',
        () {
      final index = V3SpendNameIndex.build(history);
      expect(index.length, lessThan(history.length));
      for (final available in <List<String>>[
        categories,
        categories.take(5).toList(),
        const <String>['Travel', 'Gifts'],
      ]) {
        for (final n in [...names, 'zzz', 'Namdhari’s 2', 'swig gy']) {
          for (var len = 0; len <= n.length; len++) {
            final typed = n.substring(0, len);
            final q = typed.trim().toLowerCase();
            final got = q.length < 3
                ? null
                : index.lastCategoryFor(
                    normalizeSpendTitleForComparison(q),
                    available,
                  );
            expect(
              got,
              _oldByName(typed, history, available),
              reason: '"$typed" in $available',
            );
          }
        }
      }
    });

    test('a newest category not in the list falls back to an older one', () {
      final spends = [
        _spend('1', 'Namdhari’s', 'Travel', DateTime(2026, 10, 2)),
        _spend('2', 'Namdhari’s', 'Groceries', DateTime(2026, 9, 2)),
        _spend('3', 'Namdhari fresh', 'Home', DateTime(2026, 8, 2)),
      ];
      final g = guessV3SpendCategoryFromIndex(
        name: 'Namdhari',
        index: V3SpendNameIndex.build(spends),
        available: const ['Groceries', 'Home'],
      );
      expect(g, const V3SpendCategoryGuess('Groceries', V3SpendCategoryGuessReason.name));
      expect(
        V3SpendNameIndex.empty.lastCategoryFor('nam', const ['Groceries']),
        isNull,
      );
    });

    test('built once per spends snapshot, not once per key', () {
      final builds = _Builds();
      final c = ProviderContainer(
        observers: [builds],
        overrides: [
          v3AllDayToDaySpendsProvider.overrideWith((ref) => ref.watch(_snapshot)),
        ],
      );
      addTearDown(c.dispose);
      c.listen(v3SpendNameIndexProvider, (_, _) {});
      c.read(_snapshot.notifier).set(history);
      final first = c.read(v3SpendNameIndexProvider);
      expect(builds.count, 2, reason: 'the empty snapshot, then the history');
      // Typing "Namdhari’s": eleven keys read the index, none rebuild it.
      const typed = 'Namdhari’s';
      for (var i = 1; i <= typed.length; i++) {
        final idx = c.read(v3SpendNameIndexProvider);
        expect(identical(idx, first), isTrue);
        guessV3SpendCategoryFromIndex(
          name: typed.substring(0, i),
          index: idx,
          available: categories,
        );
      }
      expect(builds.count, 2);
      // A new spend is a new snapshot: one more build.
      c.read(_snapshot.notifier).set([
        ...history,
        _spend('new', 'Namdhari’s', 'Home', DateTime(2027)),
      ]);
      final second = c.read(v3SpendNameIndexProvider);
      expect(builds.count, 3);
      expect(identical(second, first), isFalse);
      expect(second.lastCategoryFor('namdhari', categories), 'Home');
    });
  });
}
