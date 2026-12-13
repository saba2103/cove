import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// V3.21b: Spends follows the view pill and the Who spent pick everywhere.
///
/// Saba's finding (13 Dec): with "only my spends" the All tab still lists
/// every spend. The fixture's spends are all "Both" (split 0.5); here Ancy's
/// are made hers alone (split 0) so the pick has something to hide.

const _saba = V3SpendFixture.viewerUserId;
const _ancy = V3SpendFixture.partnerUserId;

V3SpendFixture _withExpenses(V3SpendFixture f, List<LocalExpense> xs) =>
    V3SpendFixture(
      scenario: f.scenario,
      now: f.now,
      activeMonth: f.activeMonth,
      home: f.home,
      authUser: f.authUser,
      viewerProfile: f.viewerProfile,
      partnerProfile: f.partnerProfile,
      hasPartner: f.hasPartner,
      viewerAvatar: f.viewerAvatar,
      partnerAvatar: f.partnerAvatar,
      budgetRows: f.budgetRows,
      expenses: xs,
      subscriptions: f.subscriptions,
    );

/// Today, with Ancy's spends hers alone and Saba's spends his alone.
V3SpendFixture _solo() {
  final f = V3SpendFixtures.today();
  return _withExpenses(f, [
    for (final e in f.expenses) e.copyWith(splitRatio: 0.0),
  ]);
}

ProviderContainer _container(
  V3SpendFixture f, {
  List<Override> extra = const [],
}) {
  final c = ProviderContainer(overrides: [...f.providerOverrides(), ...extra]);
  addTearDown(c.dispose);
  c.listen(v3SpendsWhoPickProvider, (_, _) {});
  return c;
}

Set<String> _octIds(V3SpendFixture f, String who) => {
      for (final e in f.expenses)
        if (e.expenseDate.month == 10 && e.paidBy == who) e.id,
    };

Set<String> _entryIds(List<V3AllTabListEntry> entries) => {
      for (final e in entries)
        if (e is V3AllTabSpendRowEntry) e.expense.id,
    };

Override _pill(V3View v) =>
    v3ViewProvider.overrideWith(() => V3ViewController(v));

LocalExpense _spend(
  String id,
  double amount, {
  required String paidBy,
  double split = 0.5,
  int day = 20,
  String title = 'Dinner',
}) {
  final dt = DateTime(2026, 10, day, 20);
  return LocalExpense(
    id: id,
    homeId: V3SpendFixture.homeId,
    title: title,
    amount: amount,
    currency: 'INR',
    paidBy: paidBy,
    splitRatio: split,
    expenseDate: dt,
    category: 'Eating out',
    paymentMethod: 'upi',
    isTransfer: false,
    createdAt: dt,
  );
}

/// A small October: Saba's own ₹300, Ancy's own ₹700, a Both ₹1,000 Ancy
/// logged, a Both ₹100.01 Saba logged, and a ₹1,000 Saba logged with its own
/// split (0.7 his).
V3SpendFixture _small({bool hasPartner = true}) {
  final f = V3SpendFixtures.today();
  final base = _withExpenses(f, [
    _spend('mine', 300, paidBy: _saba, split: 0, title: 'Auto'),
    _spend('hers', 700, paidBy: _ancy, split: 0, title: 'Haircut'),
    _spend('both', 1000, paidBy: _ancy, day: 19, title: 'Dinner'),
    _spend('odd', 100.01, paidBy: _saba, day: 18, title: 'Chai'),
    _spend('own', 1000, paidBy: _saba, split: 0.7, day: 17, title: 'Gift'),
  ]);
  if (hasPartner) return base;
  return V3SpendFixture(
    scenario: base.scenario,
    now: base.now,
    activeMonth: base.activeMonth,
    home: base.home,
    authUser: base.authUser,
    viewerProfile: base.viewerProfile,
    partnerProfile: base.partnerProfile,
    hasPartner: false,
    viewerAvatar: base.viewerAvatar,
    budgetRows: base.budgetRows,
    expenses: base.expenses,
    subscriptions: base.subscriptions,
  );
}

Map<String, double> _rowAmounts(ProviderContainer c) {
  final lens = c.read(v3SpendsPickLensProvider);
  return {
    for (final e in c.read(v3FilteredAllTabSpendsProvider))
      e.id: lens.amountOf(e),
  };
}

Widget _allTabApp(V3SpendFixture f, {List<Override> extra = const []}) =>
    ProviderScope(
      overrides: [...f.providerOverrides(), ...extra],
      child: const MaterialApp(
        home: Scaffold(
          backgroundColor: V3Colors.bg,
          body: CustomScrollView(slivers: [V3SpendsAllTab()]),
        ),
      ),
    );

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('step 0: the pick on the All tab by date', () {
    test('only my spends lists only mine on the All tab', () {
      final f = _solo();
      final c = _container(f);
      c.read(v3SpendsWhoPickProvider.notifier).toggle(V3SpendsWhoPick.viewer);
      expect(_entryIds(c.read(v3ActiveAllTabEntriesProvider)),
          _octIds(f, _saba));
    });

    test('the pill on only mine starts Spends on you', () {
      final f = _solo();
      final c = _container(f, extra: [
        v3ViewProvider.overrideWith(() => V3ViewController(V3View.viewer)),
      ]);
      expect(c.read(v3SpendsWhoPickProvider), V3SpendsWhoPick.viewer);
      expect(_entryIds(c.read(v3ActiveAllTabEntriesProvider)),
          _octIds(f, _saba));
    });

    test("a Both spend Ancy logged is listed in my pick", () {
      final f = V3SpendFixtures.today();
      final c = _container(f);
      c.read(v3SpendsWhoPickProvider.notifier).toggle(V3SpendsWhoPick.viewer);
      expect(_entryIds(c.read(v3ActiveAllTabEntriesProvider)),
          _octIds(f, _saba).union(_octIds(f, _ancy)));
    });
  });

  group('the pick on every Spends surface', () {
    final f = _small();
    final sums = {
      V3SpendsWhoPick.viewer: {
        'mine': 300.0, 'both': 500.0, 'odd': 50.01, 'own': 700.0,
      },
      V3SpendsWhoPick.partner: {
        'hers': 700.0, 'both': 500.0, 'odd': 50.0, 'own': 300.0,
      },
    };
    for (final pick in V3SpendsWhoPick.values) {
      test('$pick: All by date, by amount, Biggest, day totals', () {
        final c = _container(f);
        final heroBefore = c.read(v3ActiveMonthSpendTotalsProvider);
        final whoBefore = c.read(v3ActiveWhoSpentProvider);
        c.read(v3SpendsWhoPickProvider.notifier).toggle(pick);
        final want = sums[pick]!;
        expect(_rowAmounts(c), want);
        expect(_entryIds(c.read(v3ActiveAllTabEntriesProvider)),
            want.keys.toSet());
        // Amount sort orders by what the row shows.
        final byAmount = c.read(v3FilteredAllTabAmountSortedSpendsProvider);
        final shown = [for (final e in byAmount) want[e.id]!];
        expect(shown, [...shown]..sort((a, b) => b.compareTo(a)));
        expect(byAmount.map((e) => e.id).toSet(), want.keys.toSet());
        final biggest = c.read(v3ActiveBiggestSpendsProvider);
        expect(biggest.monthTotal,
            closeTo(want.values.fold<double>(0, (s, v) => s + v), .001));
        // Day headers add up what their rows show.
        final groups = c.read(v3ActiveDaySpendGroupsProvider);
        expect(groups.fold<double>(0, (s, g) => s + g.dayTotal),
            closeTo(want.values.fold<double>(0, (s, v) => s + v), .001));
        // Who paid: the hero and the Who spent cards never change.
        expect(c.read(v3ActiveMonthSpendTotalsProvider), heroBefore);
        expect(c.read(v3ActiveWhoSpentProvider), whoBefore);
      });

      // V3.21c: Daily adds up the parts the rows show (a bar equals its Day
      // sheet); Categories stay by who paid (frame 692:16118).
      test('$pick: Categories by who paid, Daily by the parts shown', () {
        final c = _container(f);
        c.read(v3SpendsWhoPickProvider.notifier).toggle(pick);
        final paid = pick == V3SpendsWhoPick.viewer
            ? 300 + 100.01 + 1000
            : 700 + 1000;
        final parts =
            sums[pick]!.values.fold<double>(0, (s, v) => s + v);
        final rows = c.read(v3ActiveCategorySpendRowsProvider);
        expect(rows.fold<double>(0, (s, r) => s + r.total), closeTo(paid, .001));
        final days = c.read(v3ActiveDailySpendSeriesProvider).days;
        expect(days.fold<double>(0, (s, d) => s + d.dayTotal),
            closeTo(parts, .001));
      });
    }

    test('no pick: every spend in full, as before', () {
      final c = _container(f);
      expect(_rowAmounts(c), {
        'mine': 300.0, 'hers': 700.0, 'both': 1000.0, 'odd': 100.01,
        'own': 1000.0,
      });
      expect(c.read(v3ActiveAllTabEntriesProvider),
          c.read(v3AllTabEntriesForMonthProvider(f.activeMonth)));
    });

    test('filters and the pick together', () {
      final c = _container(f);
      c.read(v3SpendsWhoPickProvider.notifier).toggle(V3SpendsWhoPick.viewer);
      c.read(v3SpendsFilterProvider.notifier).setAmountRange(minAmount: 400);
      // ₹1,000 Both, ₹1,000 own split (Saba's ₹700); the ₹300 and ₹100.01
      // fall out by their full amount, Ancy's own ₹700 by the pick.
      expect(_rowAmounts(c), {'both': 500.0, 'own': 700.0});
      expect(
        c.read(v3FilteredAllTabAmountSortedSpendsProvider).map((e) => e.id),
        ['own', 'both'],
      );
    });

    test('a spend with its own split uses it; speech says share', () {
      final lens = _container(f)
        ..read(v3SpendsWhoPickProvider.notifier)
            .toggle(V3SpendsWhoPick.viewer);
      final c = lens.read(v3SpendsPickLensProvider);
      final own = f.expenses.firstWhere((e) => e.id == 'own');
      final both = f.expenses.firstWhere((e) => e.id == 'both');
      expect(spendAmountSpeech(own, c.share(own), whose: 'your'),
          '₹700, your share of ₹1,000');
      expect(spendAmountSpeech(both, c.share(both), whose: 'your'),
          '₹500, your half of ₹1,000');
    });
  });

  group('the view pill', () {
    final f = _small();
    test('Together starts with no pick', () {
      final c = _container(f, extra: [_pill(V3View.together)]);
      expect(c.read(v3SpendsWhoPickProvider), isNull);
    });
    test('only theirs starts on the partner', () {
      final c = _container(f, extra: [_pill(V3View.partner)]);
      expect(c.read(v3SpendsWhoPickProvider), V3SpendsWhoPick.partner);
      expect(_rowAmounts(c).keys.toSet(), {'hers', 'both', 'odd', 'own'});
    });
    test('changing the pill while Spends is open updates the pick', () {
      final c = _container(f);
      expect(c.read(v3SpendsWhoPickProvider), isNull);
      c.read(v3ViewProvider.notifier).pick(V3View.viewer);
      expect(c.read(v3SpendsWhoPickProvider), V3SpendsWhoPick.viewer);
      c.read(v3ViewProvider.notifier).pick(V3View.partner);
      expect(c.read(v3SpendsWhoPickProvider), V3SpendsWhoPick.partner);
      c.read(v3ViewProvider.notifier).tabChanged();
      expect(c.read(v3SpendsWhoPickProvider), isNull);
    });
    test('a card tap changes the page only, never the pill', () {
      final c = _container(f, extra: [_pill(V3View.viewer)]);
      c.read(v3SpendsWhoPickProvider.notifier).toggle(V3SpendsWhoPick.partner);
      expect(c.read(v3SpendsWhoPickProvider), V3SpendsWhoPick.partner);
      expect(c.read(v3ViewProvider), V3View.viewer);
      c.read(v3SpendsWhoPickProvider.notifier).toggle(V3SpendsWhoPick.partner);
      expect(c.read(v3SpendsWhoPickProvider), isNull);
      expect(c.read(v3ViewProvider), V3View.viewer);
    });
    test('the month changes while a pick is on: back to the pill', () {
      final c = _container(f, extra: [_pill(V3View.viewer)]);
      c.read(v3SpendsWhoPickProvider.notifier).toggle(V3SpendsWhoPick.partner);
      c.read(v3SelectedSpendMonthProvider.notifier).selectMonth('2026-09');
      expect(c.read(v3SpendsWhoPickProvider), V3SpendsWhoPick.viewer);
      expect(_rowAmounts(c), isEmpty);
    });
    test('no partner: nothing changes', () {
      final solo = _small(hasPartner: false);
      for (final v in V3View.values) {
        final c = _container(solo, extra: [_pill(v)]);
        expect(c.read(v3SpendsWhoPickProvider), isNull);
        expect(_rowAmounts(c).length, 5);
      }
    });
  });

  group('rows', () {
    testWidgets('a Both spend at half with the full amount struck', (t) async {
      final f = _small();
      await t.pumpWidget(_allTabApp(f, extra: [_pill(V3View.viewer)]));
      await t.pumpAndSettle();
      final both = find.byKey(V3SpendsAllTab.spendRowKey('both'));
      expect(find.descendant(of: both, matching: find.text('₹500', findRichText: true)),
          findsOneWidget);
      final struck = find.descendant(
          of: both, matching: find.byKey(V3SpendRowAmount.struckKey));
      expect(struck, findsOneWidget);
      final rich = t.widget<Text>(find.descendant(
          of: struck, matching: find.byType(Text)).first);
      expect(rich.textSpan!.toPlainText(), '₹1,000');
      final style = (rich.textSpan! as TextSpan).style ?? rich.style;
      expect(style?.decoration ?? rich.style?.decoration,
          TextDecoration.lineThrough);
      // A spend that is one person's shows one amount.
      final mine = find.byKey(V3SpendsAllTab.spendRowKey('mine'));
      expect(find.descendant(
              of: mine, matching: find.byKey(V3SpendRowAmount.struckKey)),
          findsNothing);
      expect(find.byKey(V3SpendsAllTab.spendRowKey('hers')), findsNothing);
    });

    testWidgets('screen reader: "₹500, your half of ₹1,000"', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(_allTabApp(_small(), extra: [_pill(V3View.viewer)]));
      await t.pumpAndSettle();
      expect(
        find.bySemanticsLabel(
            RegExp(r'^Dinner, ₹500, your half of ₹1,000, Eating out')),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(RegExp(r'^Auto, ₹300, Eating out')),
          findsOneWidget);
      handle.dispose();
    });

    testWidgets("Ancy's pick speaks Ancy's half", (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(_allTabApp(_small(), extra: [_pill(V3View.partner)]));
      await t.pumpAndSettle();
      expect(
        find.bySemanticsLabel(
            RegExp(r"^Dinner, ₹500, Ancy's half of ₹1,000")),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('Together: no struck amount anywhere', (t) async {
      await t.pumpWidget(_allTabApp(_small()));
      await t.pumpAndSettle();
      expect(find.byKey(V3SpendRowAmount.struckKey), findsNothing);
      expect(find.byKey(V3SpendsAllTab.spendRowKey('hers')), findsOneWidget);
    });

    testWidgets('200% text at 320 wide: no overflow, amounts stacked',
        (t) async {
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MediaQuery(
        data: const MediaQueryData(
            size: Size(320, 568), textScaler: TextScaler.linear(2)),
        child: _allTabApp(_small(), extra: [_pill(V3View.viewer)]),
      ));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      final row = find.byKey(V3SpendsAllTab.spendRowKey('both'));
      await t.ensureVisible(row);
      final struck = find.descendant(
          of: row, matching: find.byKey(V3SpendRowAmount.struckKey));
      final half = find.descendant(
          of: row, matching: find.text('₹500', findRichText: true));
      // Under 150%+ text the struck amount sits under the half.
      expect(t.getTopLeft(struck).dy, greaterThan(t.getTopLeft(half).dy));
    });

    testWidgets('the search page follows the pick', (t) async {
      final f = _small();
      await t.pumpWidget(ProviderScope(
        overrides: [...f.providerOverrides(), _pill(V3View.viewer)],
        child: const MaterialApp(
          home: V3SpendsSearchPage(debounceDuration: Duration.zero),
        ),
      ));
      await t.pumpAndSettle();
      expect(find.byKey(V3SpendsSearchPage.spendRowKey('hers')), findsNothing);
      final both = find.byKey(V3SpendsSearchPage.spendRowKey('both'));
      expect(both, findsOneWidget);
      expect(find.descendant(
              of: both, matching: find.byKey(V3SpendRowAmount.struckKey)),
          findsOneWidget);
    });

    testWidgets('the search page with no pick lists everyone', (t) async {
      final f = _small();
      await t.pumpWidget(ProviderScope(
        overrides: f.providerOverrides(),
        child: const MaterialApp(
          home: V3SpendsSearchPage(debounceDuration: Duration.zero),
        ),
      ));
      await t.pumpAndSettle();
      expect(find.byKey(V3SpendsSearchPage.spendRowKey('hers')), findsOneWidget);
      expect(find.byKey(V3SpendRowAmount.struckKey), findsNothing);
    });
  });
}
