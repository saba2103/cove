// V3.20g item 3: Together counts only what both phones can see. A spend or
// put-in that never left this phone is left out of Together (Money, Spends,
// Savings, Home) and still counted in the owner's own view. With every
// switch on (no unshared entries) every figure is what it was.
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/money/money_view_providers.dart';
import 'package:cove/v3/privacy/share_providers.dart';
import 'package:cove/v3/savings/saving_providers.dart';
import 'package:cove/v3/savings/saving_view.dart';
import 'package:cove/v3/spends/spend_fixtures.dart';
import 'package:cove/v3/spends/spend_maths.dart';
import 'package:cove/v3/spends/spend_providers.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _month = '2026-10';

ProviderContainer _container(
  V3SpendFixture f, {
  Set<String>? unshared,
  V3View view = V3View.together,
  List<Override> extra = const [],
}) {
  final c = ProviderContainer(
    overrides: [
      ...f.providerOverrides(),
      if (unshared != null)
        v3UnsharedEntryIdsProvider.overrideWithValue(AsyncData(unshared)),
      v3ViewProvider.overrideWith(() => V3ViewController(view)),
      ...extra,
    ],
  );
  addTearDown(c.dispose);
  return c;
}

LocalSavingEntry _entry(String id, double amount, String who) =>
    LocalSavingEntry(
      id: id,
      homeId: V3SpendFixture.homeId,
      kindKey: 'mutual_fund',
      heldWith: '',
      amount: amount,
      onDate: '2026-10-05',
      source: 'one_time',
      putInBy: who,
      createdAt: DateTime.utc(2026, 10, 5),
      createdBy: V3SpendFixture.viewerUserId,
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final f = V3SpendFixtures.today();
  final mine = f.expenses.firstWhere(
    (e) =>
        e.paidBy == V3SpendFixture.viewerUserId &&
        isDayToDaySpend(e) &&
        e.expenseDate.month == 10,
  );

  test('switches on: every figure is identical to before (no marks read)', () {
    final before = _container(f);
    final after = _container(f, unshared: const {});
    expect(
      after.read(v3AllDayToDaySpendsProvider),
      before.read(v3AllDayToDaySpendsProvider),
    );
    expect(
      after.read(v3MonthSpendTotalsProvider(_month)).spent,
      before.read(v3MonthSpendTotalsProvider(_month)).spent,
    );
    expect(
      after.read(v3WhoSpentForMonthProvider(_month)).viewer.amount,
      before.read(v3WhoSpentForMonthProvider(_month)).viewer.amount,
    );
    // Home's Spent and Money left widgets read the current month's totals.
    expect(
      after.read(v3CurrentMonthSpendTotalsProvider).spent,
      before.read(v3CurrentMonthSpendTotalsProvider).spent,
    );
    expect(
      after.read(v3OwnSpentWithUnsharedForMonthProvider(_month)),
      after.read(v3WhoSpentForMonthProvider(_month)).viewer.amount,
    );
  });

  test('an unshared spend: Together leaves it out, the owner\'s view counts '
      'it', () {
    final on = _container(f, unshared: const {});
    final off = _container(f, unshared: {mine.id});
    final ownView = _container(f, unshared: {mine.id}, view: V3View.viewer);

    final spentOn = on.read(v3MonthSpendTotalsProvider(_month)).spent;
    final spentOff = off.read(v3MonthSpendTotalsProvider(_month)).spent;
    expect(spentOff, closeTo(spentOn - mine.amount, 0.001));
    expect(
      off.read(v3MonthSpendsProvider(_month)).map((e) => e.id),
      isNot(contains(mine.id)),
    );
    expect(
      off.read(v3MonthSpendsWithUnsharedProvider(_month)).map((e) => e.id),
      contains(mine.id),
    );

    // Who spent on Spends is Together: the owner's card leaves it out too.
    final whoOn = on.read(v3WhoSpentForMonthProvider(_month)).viewer.amount;
    final whoOff = off.read(v3WhoSpentForMonthProvider(_month)).viewer.amount;
    expect(whoOff, closeTo(whoOn - mine.amount, 0.001));

    // The owner's own view on Money counts it.
    final view = ownView.read(v3ViewSpentForMonthProvider(_month))!;
    expect(view.mine, closeTo(whoOn, 0.001));

    // Picking your own card on Spends lists it.
    final picked = _container(
      f,
      unshared: {mine.id},
      extra: [
        v3SpendsWhoPickProvider.overrideWith(
          () => V3SpendsWhoPickNotifier(initial: V3SpendsWhoPick.viewer),
        ),
      ],
    );
    expect(
      picked.read(v3ActivePickedMonthSpendsProvider).map((e) => e.id),
      contains(mine.id),
    );
  });

  test('an unshared put-in: Together leaves it out, the owner\'s view counts '
      'it; a joint one is always counted', () {
    final entries = [
      _entry('p_mine', 5000, 'you'),
      _entry('p_joint', 2000, 'both'),
    ];
    final extra = [
      v3FilteredSavingEntriesWithUnsharedProvider.overrideWithValue(entries),
    ];
    final together = _container(f, unshared: {'p_mine'}, extra: extra);
    expect(
      together.read(v3FilteredSavingEntriesProvider).map((e) => e.id),
      ['p_joint'],
    );
    expect(
      together.read(v3ViewSavingRowsProvider).entries.map((e) => e.id),
      ['p_joint'],
    );
    final own = _container(
      f,
      unshared: {'p_mine'},
      view: V3View.viewer,
      extra: extra,
    );
    final rows = own.read(v3ViewSavingRowsProvider).entries;
    expect(rows.map((e) => e.id), ['p_mine', 'p_joint']);
    expect(
      rows.fold<double>(0, (s, e) => s + e.amount),
      5000 + 1000,
      reason: 'the joint one counts half in a person\'s view',
    );
  });
}
