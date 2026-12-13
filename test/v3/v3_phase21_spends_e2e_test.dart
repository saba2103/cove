import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

/// V3.21k item 1: Spends end to end with two viewer ids (`user_saba` is the
/// viewer, `user_ancy` the partner). The view pill on each state, the Who
/// spent pick on each card, the filter sheet's WHO chips, every Spends
/// surface (All by date and by amount, Daily, Categories, search, the Day
/// and Category sheets), a Both spend, a spend with its own split, month
/// changes and no partner. A bar, its sheet and the list agree; the Who
/// spent cards and the hero keep meaning who paid.

const _saba = V3SpendFixture.viewerUserId;
const _ancy = V3SpendFixture.partnerUserId;

LocalExpense _spend(
  String id,
  double amount, {
  required String paidBy,
  double split = 0.5,
  int month = 10,
  int day = 20,
  String title = 'Dinner',
  String category = 'Eating out',
}) {
  final dt = DateTime(2026, month, day, 20);
  return LocalExpense(
    id: id,
    homeId: V3SpendFixture.homeId,
    title: title,
    amount: amount,
    currency: 'INR',
    paidBy: paidBy,
    splitRatio: split,
    expenseDate: dt,
    category: category,
    paymentMethod: 'upi',
    isTransfer: false,
    createdAt: dt,
  );
}

/// October (the viewed month):
/// - the 20th: Saba's own ₹300, Ancy's own ₹700, a Both ₹1,000 Ancy logged;
/// - the 18th: a Both ₹100.01 Saba logged (odd paisa), Ancy's own ₹450;
/// - the 17th: a ₹1,000 gift Saba logged with its own split (0.7 his).
/// September: Saba's own ₹200 and a Both ₹400 Ancy logged.
final List<LocalExpense> _expenses = [
  _spend('mine', 300, paidBy: _saba, split: 0, title: 'Auto'),
  _spend('hers', 700, paidBy: _ancy, split: 0, title: 'Haircut'),
  _spend('both', 1000, paidBy: _ancy, title: 'Dinner'),
  _spend('odd', 100.01, paidBy: _saba, day: 18, title: 'Chai'),
  _spend('only_hers', 450, paidBy: _ancy, split: 0, day: 18, title: 'Books'),
  _spend('own', 1000,
      paidBy: _saba, split: 0.7, day: 17, title: 'Gift', category: 'Gifts'),
  _spend('sep_mine', 200,
      paidBy: _saba, split: 0, month: 9, day: 12, title: 'Fuel'),
  _spend('sep_both', 400, paidBy: _ancy, month: 9, day: 14, title: 'Lunch'),
];

V3SpendFixture _fixture({bool hasPartner = true}) {
  final f = V3SpendFixtures.today();
  return V3SpendFixture(
    scenario: f.scenario,
    now: f.now,
    activeMonth: f.activeMonth,
    home: f.home,
    authUser: f.authUser,
    viewerProfile: f.viewerProfile,
    partnerProfile: f.partnerProfile,
    hasPartner: hasPartner,
    viewerAvatar: f.viewerAvatar,
    partnerAvatar: hasPartner ? f.partnerAvatar : null,
    budgetRows: f.budgetRows,
    expenses: _expenses,
    subscriptions: f.subscriptions,
  );
}

/// What each pick's rows show (id → amount) in October.
const Map<V3SpendsWhoPick?, Map<String, double>> _rows = {
  null: {
    'mine': 300, 'hers': 700, 'both': 1000, 'odd': 100.01,
    'only_hers': 450, 'own': 1000,
  },
  V3SpendsWhoPick.viewer: {
    'mine': 300, 'both': 500, 'odd': 50.01, 'own': 700,
  },
  V3SpendsWhoPick.partner: {
    'hers': 700, 'both': 500, 'odd': 50, 'only_hers': 450, 'own': 300,
  },
};

/// Who paid in October (what the cards and the hero mean, for every pick).
const double _sabaPaid = 300 + 100.01 + 1000;
const double _ancyPaid = 700 + 1000 + 450;

const Map<String, int> _dayOf = {
  'mine': 20, 'hers': 20, 'both': 20, 'odd': 18, 'only_hers': 18, 'own': 17,
};
const Map<String, String> _categoryOf = {
  'mine': 'Eating out', 'hers': 'Eating out', 'both': 'Eating out',
  'odd': 'Eating out', 'only_hers': 'Eating out', 'own': 'Gifts',
};

double _sum(Iterable<double> xs) => xs.fold<double>(0, (s, v) => s + v);

Override _pill(V3View v) =>
    v3ViewProvider.overrideWith(() => V3ViewController(v));

ProviderContainer _container(
  V3SpendFixture f, {
  List<Override> extra = const [],
}) {
  final c = ProviderContainer(overrides: [...f.providerOverrides(), ...extra]);
  addTearDown(c.dispose);
  c.listen(v3SpendsWhoPickProvider, (_, _) {});
  return c;
}

Map<String, double> _shown(ProviderContainer c) {
  final lens = c.read(v3SpendsPickLensProvider);
  return {
    for (final e in c.read(v3FilteredAllTabSpendsProvider))
      e.id: lens.amountOf(e),
  };
}

void _setPick(ProviderContainer c, V3SpendsWhoPick? pick) {
  final now = c.read(v3SpendsWhoPickProvider);
  if (now == pick) return;
  if (pick == null) {
    c.read(v3SpendsWhoPickProvider.notifier).toggle(now!);
  } else {
    c.read(v3SpendsWhoPickProvider.notifier).toggle(pick);
  }
}

/// Every surface agrees with [_rows] for the current pick, and the cards and
/// the hero still mean who paid.
void _expectAllSurfaces(ProviderContainer c, V3SpendsWhoPick? pick) {
  final want = _rows[pick]!;
  final reason = '$pick';

  // All by date.
  expect(_shown(c), want, reason: reason);
  final entries = c.read(v3ActiveAllTabEntriesProvider);
  expect(
    {for (final e in entries) if (e is V3AllTabSpendRowEntry) e.expense.id},
    want.keys.toSet(),
    reason: reason,
  );

  // All by amount: ordered by what each row shows.
  final byAmount = c.read(v3FilteredAllTabAmountSortedSpendsProvider);
  expect(byAmount.map((e) => e.id).toSet(), want.keys.toSet(), reason: reason);
  final shown = [for (final e in byAmount) want[e.id]!];
  expect(shown, [...shown]..sort((a, b) => b.compareTo(a)), reason: reason);

  // Daily: each bar = its Day sheet = the list's day header = its rows.
  final days = c.read(v3ActiveDailySpendSeriesProvider).days;
  final groups = c.read(v3ActiveDaySpendGroupsProvider);
  for (final d in {17, 18, 20}) {
    final rowsOfDay = _sum([
      for (final e in want.entries)
        if (_dayOf[e.key] == d) e.value,
    ]);
    expect(days[d - 1].dayTotal, closeTo(rowsOfDay, .001),
        reason: '$reason bar $d');
    final group = groups.where((g) => g.spends.any((e) => _dayOf[e.id] == d));
    if (rowsOfDay == 0 && group.isEmpty) continue;
    expect(group.single.dayTotal, closeTo(rowsOfDay, .001),
        reason: '$reason list day $d');
  }
  expect(_sum(days.map((d) => d.dayTotal)), closeTo(_sum(want.values), .001),
      reason: reason);

  // The Category sheet follows the pick: the parts its rows show.
  for (final cat in ['Eating out', 'Gifts']) {
    final inCat = _sum([
      for (final e in want.entries)
        if (_categoryOf[e.key] == cat) e.value,
    ]);
    expect(c.read(v3PickedCategoryDetailProvider(cat)).total,
        closeTo(inCat, .001),
        reason: '$reason sheet $cat');
  }

  // Categories tab rows stay by who paid (frame 692:16118).
  final catRows = c.read(v3ActiveCategorySpendRowsProvider);
  final paid = switch (pick) {
    null => _sabaPaid + _ancyPaid,
    V3SpendsWhoPick.viewer => _sabaPaid,
    V3SpendsWhoPick.partner => _ancyPaid,
  };
  expect(_sum(catRows.map((r) => r.total)), closeTo(paid, .001),
      reason: reason);

  // Who spent cards and the hero: who paid, whatever the pick.
  final who = c.read(v3ActiveWhoSpentProvider);
  expect(who.viewer.amount, closeTo(_sabaPaid, .001), reason: reason);
  expect(who.partner.amount, closeTo(_ancyPaid, .001), reason: reason);
  expect(who.totalSpent, closeTo(_sabaPaid + _ancyPaid, .001), reason: reason);
  expect(c.read(v3ActiveMonthSpendTotalsProvider).spent,
      closeTo(_sabaPaid + _ancyPaid, .001),
      reason: reason);
}

Future<void> _pumpPage(
  WidgetTester tester, {
  required V3SpendsTab tab,
  V3View pill = V3View.together,
  bool hasPartner = true,
}) async {
  await loadV3GoldenAssets(tester);
  const size = Size(393, 1600);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ..._fixture(hasPartner: hasPartner).providerOverrides(),
        _pill(pill),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildV3GoldenTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            size: size,
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: V3SpendsPage(initialTab: tab),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

ProviderContainer _of(WidgetTester t) =>
    ProviderScope.containerOf(t.element(find.byType(V3SpendsPage)));

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await loadCoveFonts();
  });

  group('1. the pill on each state seeds the pick; every surface follows', () {
    const seeds = {
      V3View.together: null,
      V3View.viewer: V3SpendsWhoPick.viewer,
      V3View.partner: V3SpendsWhoPick.partner,
    };
    for (final MapEntry(key: pill, value: pick) in seeds.entries) {
      test('pill $pill starts on $pick; All, amount, Daily, Categories, '
          'sheets agree; cards mean who paid', () {
        final c = _container(_fixture(), extra: [_pill(pill)]);
        expect(c.read(v3SpendsWhoPickProvider), pick);
        _expectAllSurfaces(c, pick);
      });
    }

    test('each Who spent card on each pill: the page changes, the pill '
        'never moves', () {
      for (final pill in V3View.values) {
        final c = _container(_fixture(), extra: [_pill(pill)]);
        for (final card in V3SpendsWhoPick.values) {
          _setPick(c, null);
          c.read(v3SpendsWhoPickProvider.notifier).toggle(card);
          expect(c.read(v3SpendsWhoPickProvider), card);
          _expectAllSurfaces(c, card);
          // The same card again shows both.
          c.read(v3SpendsWhoPickProvider.notifier).toggle(card);
          expect(c.read(v3SpendsWhoPickProvider), isNull);
          _expectAllSurfaces(c, null);
          expect(c.read(v3ViewProvider), pill);
        }
      }
    });
  });

  group('2. a Both spend and a spend with its own split', () {
    test('Both ₹1,000: ₹500 for either; odd paisa to the viewer; own split '
        '0.7 is ₹700 for the payer and ₹300 for the other', () {
      final c = _container(_fixture());
      String speech(String id, String whose) {
        final lens = c.read(v3SpendsPickLensProvider);
        final e = _expenses.firstWhere((x) => x.id == id);
        return spendAmountSpeech(e, lens.share(e), whose: whose);
      }

      _setPick(c, V3SpendsWhoPick.viewer);
      expect(speech('both', 'your'), '₹500, your half of ₹1,000');
      expect(speech('own', 'your'), '₹700, your share of ₹1,000');
      expect(speech('mine', 'your'), '₹300');
      _setPick(c, V3SpendsWhoPick.partner);
      expect(speech('both', "Ancy's"), "₹500, Ancy's half of ₹1,000");
      expect(speech('own', "Ancy's"), "₹300, Ancy's share of ₹1,000");
      // Halves of the odd spend add back to the whole.
      expect(_rows[V3SpendsWhoPick.viewer]!['odd']! +
              _rows[V3SpendsWhoPick.partner]!['odd']!,
          closeTo(100.01, 1e-9));
      // Halves and shares of every split spend add back to the whole.
      for (final id in ['both', 'odd', 'own']) {
        expect(
          _rows[V3SpendsWhoPick.viewer]![id]! +
              _rows[V3SpendsWhoPick.partner]![id]!,
          closeTo(_rows[null]![id]!, 1e-9),
          reason: id,
        );
      }
    });
  });

  group('3. the filter sheet WHO chips with the pick', () {
    test('WHO You with no pick: the spends Saba logged, in full', () {
      final c = _container(_fixture());
      c.read(v3SpendsFilterProvider.notifier).setWho(V3SpendWhoFilter.you);
      expect(_shown(c), {'mine': 300, 'odd': 100.01, 'own': 1000});
      c.read(v3SpendsFilterProvider.notifier).setWho(V3SpendWhoFilter.partner);
      expect(_shown(c), {'hers': 700, 'both': 1000, 'only_hers': 450});
    });

    test('WHO and the pick together: the chip narrows by who logged, the '
        'pick shows the part', () {
      final c = _container(_fixture(), extra: [_pill(V3View.partner)]);
      c.read(v3SpendsFilterProvider.notifier).setWho(V3SpendWhoFilter.you);
      expect(_shown(c), {'odd': 50, 'own': 300});
      final byAmount = c.read(v3FilteredAllTabAmountSortedSpendsProvider);
      expect(byAmount.map((e) => e.id), ['own', 'odd']);
      c.read(v3SpendsFilterProvider.notifier).clearAll();
      expect(_shown(c), _rows[V3SpendsWhoPick.partner]);
    });

    testWidgets('the sheet: tap Ancy, Show applies WHO; the pick still holds',
        (t) async {
      await _pumpPage(t, tab: V3SpendsTab.all, pill: V3View.viewer);
      final c = _of(t);
      expect(c.read(v3SpendsWhoPickProvider), V3SpendsWhoPick.viewer);
      final ctx = t.element(find.byType(V3SpendsPage));
      final applied = V3SpendsFilterSheet.show(context: ctx);
      await t.pumpAndSettle();
      await t.tap(find.byKey(V3SpendsFilterSheet.whoChipKey('partner')));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(V3SpendsFilterSheet.showButtonKey));
      await t.tap(find.byKey(V3SpendsFilterSheet.showButtonKey));
      await t.pumpAndSettle();
      expect((await applied)?.who, V3SpendWhoFilter.partner);
      expect(c.read(v3SpendsFilterProvider).who, V3SpendWhoFilter.partner);
      expect(c.read(v3SpendsWhoPickProvider), V3SpendsWhoPick.viewer);
      // Ancy logged hers, the Both dinner and the books; Saba's pick shows
      // only his half of the dinner.
      expect(_shown(c), {'both': 500});
    });
  });

  group('4. the page on screen', () {
    testWidgets('only mine: All lists mine and the Both at half struck; a '
        'card tap moves the page, not the pill', (t) async {
      await _pumpPage(t, tab: V3SpendsTab.all, pill: V3View.viewer);
      Finder row(String id) => find.byKey(V3SpendsAllTab.spendRowKey(id));
      expect(row('hers'), findsNothing);
      expect(row('only_hers'), findsNothing);
      await t.ensureVisible(row('both'));
      expect(
        find.descendant(
            of: row('both'), matching: find.byKey(V3SpendRowAmount.struckKey)),
        findsOneWidget,
      );
      expect(
        find.descendant(
            of: row('mine'), matching: find.byKey(V3SpendRowAmount.struckKey)),
        findsNothing,
      );
      // Tap Ancy's card on the page.
      final card = find.byKey(V3SpendsPage.whoSpentPartnerCardKey);
      await t.ensureVisible(card);
      await t.tap(card);
      await t.pumpAndSettle();
      final c = _of(t);
      expect(c.read(v3SpendsWhoPickProvider), V3SpendsWhoPick.partner);
      expect(c.read(v3ViewProvider), V3View.viewer);
      expect(row('mine'), findsNothing);
      await t.ensureVisible(row('hers'));
      expect(row('hers'), findsOneWidget);
      // Tapping it again shows both.
      await t.ensureVisible(card);
      await t.tap(card);
      await t.pumpAndSettle();
      expect(c.read(v3SpendsWhoPickProvider), isNull);
      expect(find.byKey(V3SpendRowAmount.struckKey), findsNothing);
    });

    testWidgets('Daily: the bar of the 20th, its Day sheet and the All '
        'list agree under each pick', (t) async {
      for (final pill in V3View.values) {
        await _pumpPage(t, tab: V3SpendsTab.daily, pill: pill);
        final c = _of(t);
        final pick = c.read(v3SpendsWhoPickProvider);
        final bar = c.read(v3ActiveDailySpendSeriesProvider).days[19].dayTotal;
        final list = c
            .read(v3ActiveDaySpendGroupsProvider)
            .firstWhere((g) => g.spends.any((e) => e.id == 'both'))
            .dayTotal;
        final want = _sum([
          for (final e in _rows[pick]!.entries)
            if (_dayOf[e.key] == 20) e.value,
        ]);
        expect(bar, closeTo(want, .001), reason: '$pill');
        expect(list, closeTo(want, .001), reason: '$pill');
        await t.tap(find.byKey(V3SpendsDailyTab.dayCellKey(20)));
        await t.pumpAndSettle();
        final sheet =
            t.widget<CoveAmount>(find.byKey(V3DaySpendSheet.totalAmountKey));
        expect(sheet.amount, closeTo(want, .001), reason: '$pill');
        // Ancy's own spend: normal with no pick or hers, disabled in mine.
        final hersRow = find.byKey(V3DaySpendSheet.spendRowKey('hers'));
        expect(hersRow, findsOneWidget);
        expect(
          find.descendant(of: hersRow, matching: find.byType(InkWell))
              .evaluate()
              .isNotEmpty,
          pick != V3SpendsWhoPick.viewer,
          reason: '$pill',
        );
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('Categories: the row is who paid; its sheet is the parts',
        (t) async {
      await _pumpPage(t, tab: V3SpendsTab.categories, pill: V3View.viewer);
      final c = _of(t);
      final row = c
          .read(v3ActiveCategorySpendRowsProvider)
          .firstWhere((r) => r.label == 'Eating out');
      expect(row.total, closeTo(300 + 100.01, .001));
      await t.tap(find.byKey(V3SpendsCategoriesTab.rowKey('Eating out')));
      await t.pumpAndSettle();
      expect(c.read(v3PickedCategoryDetailProvider('Eating out')).total,
          closeTo(300 + 500 + 50.01, .001));
      expect(find.byKey(V3SpendsOthersSection.lineKey), findsOneWidget);
      expect(find.text("Ancy's"), findsOneWidget);
    });

    testWidgets('search follows the pick, by each pill', (t) async {
      for (final pill in V3View.values) {
        await t.pumpWidget(ProviderScope(
          overrides: [..._fixture().providerOverrides(), _pill(pill)],
          child: const MaterialApp(
            home: V3SpendsSearchPage(debounceDuration: Duration.zero),
          ),
        ));
        await t.pumpAndSettle();
        final c = ProviderScope.containerOf(
            t.element(find.byType(V3SpendsSearchPage)));
        final pick = c.read(v3SpendsWhoPickProvider);
        for (final id in _rows[null]!.keys) {
          final f = find.byKey(V3SpendsSearchPage.spendRowKey(id));
          if (f.evaluate().isEmpty) {
            await t.scrollUntilVisible(f, 200,
                    scrollable: find.byType(Scrollable).first)
                .catchError((_) {});
          }
          expect(f.evaluate().isNotEmpty, _rows[pick]!.containsKey(id),
              reason: '$pill $id');
        }
        await t.pumpWidget(const SizedBox());
      }
    });
  });

  group('5. month changes', () {
    test('September: the pick starts again from the pill; every surface '
        'reads September', () {
      final c = _container(_fixture(), extra: [_pill(V3View.viewer)]);
      c.read(v3SpendsWhoPickProvider.notifier).toggle(V3SpendsWhoPick.partner);
      c.read(v3SpendsWhoPickProvider.notifier).toggle(V3SpendsWhoPick.partner);
      expect(c.read(v3SpendsWhoPickProvider), isNull);
      c.read(v3SelectedSpendMonthProvider.notifier).selectMonth('2026-09');
      expect(c.read(v3SpendsWhoPickProvider), V3SpendsWhoPick.viewer);
      expect(_shown(c), {'sep_mine': 200, 'sep_both': 200});
      final days = c.read(v3ActiveDailySpendSeriesProvider).days;
      expect(days[11].dayTotal, 200);
      expect(days[13].dayTotal, 200);
      final who = c.read(v3ActiveWhoSpentProvider);
      expect(who.viewer.amount, 200);
      expect(who.partner.amount, 400);
      // And back to October: the pill again, October's figures.
      c.read(v3SelectedSpendMonthProvider.notifier).selectMonth('2026-10');
      expect(c.read(v3SpendsWhoPickProvider), V3SpendsWhoPick.viewer);
      _expectAllSurfaces(c, V3SpendsWhoPick.viewer);
    });
  });

  group('6. no partner', () {
    test('every pill: no pick, every spend in full, nothing struck', () {
      for (final pill in V3View.values) {
        final c = _container(_fixture(hasPartner: false), extra: [_pill(pill)]);
        expect(c.read(v3SpendsWhoPickProvider), isNull, reason: '$pill');
        expect(_shown(c), _rows[null], reason: '$pill');
        final lens = c.read(v3SpendsPickLensProvider);
        for (final e in _expenses) {
          expect(lens.share(e).isPart, isFalse, reason: '$pill ${e.id}');
        }
        expect(c.read(v3PickOthersOnDayProvider(20)), isEmpty);
        expect(c.read(v3PickOthersInCategoryProvider('Eating out')), isEmpty);
      }
    });

    testWidgets('the page: no struck amount, no disabled line', (t) async {
      await _pumpPage(t,
          tab: V3SpendsTab.daily, pill: V3View.viewer, hasPartner: false);
      expect(find.byKey(V3SpendRowAmount.struckKey), findsNothing);
      await t.tap(find.byKey(V3SpendsDailyTab.dayCellKey(20)));
      await t.pumpAndSettle();
      expect(find.byKey(V3SpendsOthersSection.lineKey), findsNothing);
      expect(
        t.widget<CoveAmount>(find.byKey(V3DaySpendSheet.totalAmountKey)).amount,
        2000,
      );
    });
  });
}
