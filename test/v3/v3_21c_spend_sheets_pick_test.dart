import 'dart:ui' show Tristate;

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

/// V3.21c: the Day sheet and the Category sheet follow the Who spent pick.
///
/// Saba's finding (13 Dec): after picking "only my spends", tapping a day on
/// the Daily calendar or a category opens a sheet with everyone's spends as
/// if nothing were picked.

const _saba = V3SpendFixture.viewerUserId;
const _ancy = V3SpendFixture.partnerUserId;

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

/// October: on the 20th Saba's own ₹300, Ancy's own ₹700 and a Both ₹1,000
/// Ancy logged; on the 18th only Ancy's own ₹450. All Eating out.
V3SpendFixture _small() {
  final f = V3SpendFixtures.today();
  return V3SpendFixture(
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
    expenses: [
      _spend('mine', 300, paidBy: _saba, split: 0, title: 'Auto'),
      _spend('hers', 700, paidBy: _ancy, split: 0, title: 'Haircut'),
      _spend('both', 1000, paidBy: _ancy, title: 'Dinner'),
      _spend('only_hers', 450, paidBy: _ancy, split: 0, day: 18,
          title: 'Books'),
    ],
    subscriptions: f.subscriptions,
  );
}

Override _pick(V3SpendsWhoPick? p) => v3SpendsWhoPickProvider
    .overrideWith(() => V3SpendsWhoPickNotifier(initial: p));

Future<void> _pumpSpends(
  WidgetTester tester, {
  required V3SpendsTab tab,
  V3SpendsWhoPick? pick,
  Size size = const Size(393, 1600),
  double textScale = 1.0,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  final scaler = TextScaler.linear(textScale);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [..._small().providerOverrides(), _pick(pick)],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildV3GoldenTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            size: size,
            textScaler: scaler,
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

Future<void> _openDay(WidgetTester tester, int day) async {
  await tester.tap(find.byKey(V3SpendsDailyTab.dayCellKey(day)));
  await tester.pumpAndSettle();
}

Future<void> _openCategory(WidgetTester tester) async {
  await tester.tap(find.byKey(V3SpendsCategoriesTab.rowKey('Eating out')));
  await tester.pumpAndSettle();
}

/// Taps [row] and says whether it opened the spend.
Future<bool> _tapOpens(WidgetTester tester, Finder row) async {
  await tester.tap(row, warnIfMissed: false);
  await tester.pumpAndSettle();
  return find.byKey(V3SpendSheet.pageKey).evaluate().isNotEmpty;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await loadCoveFonts();
  });

  group('step 0: the sheets with the pick on you', () {
    testWidgets("the day sheet does not list Ancy's spend as normal",
        (t) async {
      await _pumpSpends(t, tab: V3SpendsTab.daily, pick: V3SpendsWhoPick.viewer);
      await _openDay(t, 20);
      final hers = find.byKey(V3DaySpendSheet.spendRowKey('hers'));
      expect(hers, findsOneWidget);
      expect(await _tapOpens(t, hers), isFalse);
    });

    testWidgets("the category sheet does not list Ancy's spend as normal",
        (t) async {
      await _pumpSpends(t,
          tab: V3SpendsTab.categories, pick: V3SpendsWhoPick.viewer);
      await _openCategory(t);
      final hers = find.byKey(V3SpendCategorySheet.spendRowKey('hers'));
      await t.ensureVisible(hers);
      expect(await _tapOpens(t, hers), isFalse);
    });
  });

  group('the Day sheet', () {
    testWidgets('pick on you: mine normal, Both at half, Ancy\'s disabled',
        (t) async {
      await _pumpSpends(t, tab: V3SpendsTab.daily, pick: V3SpendsWhoPick.viewer);
      await _openDay(t, 20);
      // ₹300 mine + ₹500 my half of the Both ₹1,000.
      expect(_dayTotal(t), 800);
      expect(find.byKey(V3SpendsOthersSection.lineKey), findsOneWidget);
      expect(find.text("Ancy's"), findsOneWidget);
      expect(find.byKey(V3SpendRowAmount.struckKey), findsOneWidget);
      expect(_enabled(t, V3DaySpendSheet.spendRowKey('mine')), isTrue);
      expect(_enabled(t, V3DaySpendSheet.spendRowKey('both')), isTrue);
      expect(_enabled(t, V3DaySpendSheet.spendRowKey('hers')), isFalse);
      // Ancy's spend is listed after the line.
      expect(
        t.getTopLeft(find.byKey(V3DaySpendSheet.spendRowKey('hers'))).dy,
        greaterThan(t.getTopLeft(find.byKey(V3SpendsOthersSection.lineKey)).dy),
      );
    });

    testWidgets("pick on Ancy: hers normal, mine disabled under Yours",
        (t) async {
      await _pumpSpends(t,
          tab: V3SpendsTab.daily, pick: V3SpendsWhoPick.partner);
      await _openDay(t, 20);
      expect(_dayTotal(t), 1200);
      expect(find.text('Yours'), findsOneWidget);
      expect(_enabled(t, V3DaySpendSheet.spendRowKey('hers')), isTrue);
      expect(_enabled(t, V3DaySpendSheet.spendRowKey('mine')), isFalse);
    });

    testWidgets('no pick: every spend normal, nothing disabled', (t) async {
      await _pumpSpends(t, tab: V3SpendsTab.daily);
      await _openDay(t, 20);
      expect(_dayTotal(t), 2000);
      expect(find.byKey(V3SpendsOthersSection.lineKey), findsNothing);
      expect(find.byKey(V3SpendRowAmount.struckKey), findsNothing);
      for (final id in ['mine', 'hers', 'both']) {
        expect(_enabled(t, V3DaySpendSheet.spendRowKey(id)), isTrue);
      }
    });

    testWidgets('a disabled row opens nothing: no edit, no delete',
        (t) async {
      await _pumpSpends(t, tab: V3SpendsTab.daily, pick: V3SpendsWhoPick.viewer);
      await _openDay(t, 20);
      final hers = find.byKey(V3DaySpendSheet.spendRowKey('hers'));
      expect(find.descendant(of: hers, matching: find.byType(InkWell)),
          findsNothing);
      expect(await _tapOpens(t, hers), isFalse);
      expect(find.byKey(V3SpendSheet.editButtonKey), findsNothing);
      expect(find.byKey(V3SpendSheet.deleteButtonKey), findsNothing);
      // My own row still opens.
      expect(
        await _tapOpens(t, find.byKey(V3DaySpendSheet.spendRowKey('mine'))),
        isTrue,
      );
    });

    testWidgets('a day with nothing of mine: "Nothing from you this day."',
        (t) async {
      await _pumpSpends(t, tab: V3SpendsTab.daily, pick: V3SpendsWhoPick.viewer);
      await _openDay(t, 18);
      expect(find.text('Nothing from you this day.'), findsOneWidget);
      expect(_dayTotal(t), 0);
      expect(_enabled(t, V3DaySpendSheet.spendRowKey('only_hers')), isFalse);
    });

    testWidgets('the sheet total equals the bar', (t) async {
      await _pumpSpends(t, tab: V3SpendsTab.daily, pick: V3SpendsWhoPick.viewer);
      final c = ProviderScope.containerOf(
          t.element(find.byType(V3SpendsDailyTab)));
      final bar = c.read(v3ActiveDailySpendSeriesProvider).days[19].dayTotal;
      expect(bar, 800);
      await _openDay(t, 20);
      final total = t.widget<CoveAmount>(
          find.byKey(V3DaySpendSheet.totalAmountKey));
      expect(total.amount, bar);
    });

    testWidgets('200% text at 320 wide: no overflow', (t) async {
      await _pumpSpends(t,
          tab: V3SpendsTab.daily,
          pick: V3SpendsWhoPick.viewer,
          size: const Size(320, 2400),
          textScale: 2.0);
      await _openDay(t, 20);
      expect(t.takeException(), isNull);
      expect(find.text("Ancy's"), findsOneWidget);
    });

    testWidgets('screen reader: the disabled row is read as disabled',
        (t) async {
      final handle = t.ensureSemantics();
      await _pumpSpends(t, tab: V3SpendsTab.daily, pick: V3SpendsWhoPick.viewer);
      await _openDay(t, 20);
      expect(
        t.getSemantics(find.byKey(V3DaySpendSheet.spendRowKey('hers'))),
        matchesSemantics(
          label: 'Haircut, paid by Ancy, ₹700.',
          hasEnabledState: true,
          isEnabled: false,
        ),
      );
      expect(
        t.getSemantics(find.byKey(V3DaySpendSheet.spendRowKey('both'))),
        matchesSemantics(
          label: 'Dinner, paid by Ancy, ₹500, your half of ₹1,000.',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      handle.dispose();
    });
  });

  group('the Category sheet', () {
    testWidgets('pick on you: mine normal, Both at half, Ancy\'s disabled',
        (t) async {
      await _pumpSpends(t,
          tab: V3SpendsTab.categories, pick: V3SpendsWhoPick.viewer);
      final c = ProviderScope.containerOf(
          t.element(find.byType(V3SpendsCategoriesTab)));
      // The Categories row keeps who paid (frame 692:16118): ₹300.
      expect(c.read(v3ActiveCategorySpendRowsProvider).single.total, 300);
      await _openCategory(t);
      expect(_inCategory('2 spends'), findsOneWidget);
      expect(find.byKey(V3SpendCategorySheet.setBudgetButtonKey), findsNothing);
      // The sheet: ₹300 mine + ₹500 my half of the Both ₹1,000.
      expect(c.read(v3PickedCategoryDetailProvider('Eating out')).total, 800);
      expect(find.text("Ancy's"), findsOneWidget);
      expect(_enabled(t, V3SpendCategorySheet.spendRowKey('mine')), isTrue);
      expect(_enabled(t, V3SpendCategorySheet.spendRowKey('both')), isTrue);
      expect(_enabled(t, V3SpendCategorySheet.spendRowKey('hers')), isFalse);
      expect(
          _enabled(t, V3SpendCategorySheet.spendRowKey('only_hers')), isFalse);
      expect(find.byKey(V3SpendRowAmount.struckKey), findsOneWidget);
    });

    testWidgets('pick on Ancy: hers normal, mine disabled', (t) async {
      await _pumpSpends(t,
          tab: V3SpendsTab.categories, pick: V3SpendsWhoPick.partner);
      final c = ProviderScope.containerOf(
          t.element(find.byType(V3SpendsCategoriesTab)));
      await _openCategory(t);
      expect(c.read(v3PickedCategoryDetailProvider('Eating out')).total,
          700 + 450 + 500);
      expect(c.read(v3ActiveCategorySpendRowsProvider).single.total,
          700 + 450 + 1000);
      expect(find.text('Yours'), findsOneWidget);
      expect(_enabled(t, V3SpendCategorySheet.spendRowKey('hers')), isTrue);
      expect(_enabled(t, V3SpendCategorySheet.spendRowKey('mine')), isFalse);
    });

    testWidgets('no pick: as before, nothing disabled', (t) async {
      await _pumpSpends(t, tab: V3SpendsTab.categories);
      await _openCategory(t);
      expect(_inCategory('4 spends'), findsOneWidget);
      expect(find.byKey(V3SpendsOthersSection.lineKey), findsNothing);
      expect(find.byKey(V3SpendRowAmount.struckKey), findsNothing);
      for (final id in ['mine', 'hers', 'both', 'only_hers']) {
        expect(_enabled(t, V3SpendCategorySheet.spendRowKey(id)), isTrue);
      }
    });

    testWidgets('a disabled row opens nothing', (t) async {
      await _pumpSpends(t,
          tab: V3SpendsTab.categories, pick: V3SpendsWhoPick.viewer);
      await _openCategory(t);
      final hers = find.byKey(V3SpendCategorySheet.spendRowKey('hers'));
      await t.ensureVisible(hers);
      expect(find.descendant(of: hers, matching: find.byType(InkWell)),
          findsNothing);
      expect(await _tapOpens(t, hers), isFalse);
      expect(find.byKey(V3SpendSheet.editButtonKey), findsNothing);
      expect(find.byKey(V3SpendSheet.deleteButtonKey), findsNothing);
    });

    testWidgets('200% text at 320 wide: no overflow', (t) async {
      await _pumpSpends(t,
          tab: V3SpendsTab.categories,
          pick: V3SpendsWhoPick.viewer,
          size: const Size(320, 2400),
          textScale: 2.0);
      await _openCategory(t);
      expect(t.takeException(), isNull);
    });

    testWidgets('screen reader: disabled', (t) async {
      final handle = t.ensureSemantics();
      await _pumpSpends(t,
          tab: V3SpendsTab.categories, pick: V3SpendsWhoPick.viewer);
      await _openCategory(t);
      final node =
          t.getSemantics(find.byKey(V3SpendCategorySheet.spendRowKey('hers')));
      expect(node.flagsCollection.isEnabled, Tristate.isFalse);
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
      handle.dispose();
    });
  });

  group('words', () {
    test("the line names the partner, or says your partner", () {
      expect(spendsOthersLine(forViewer: true, partnerName: 'Ancy'), "Ancy's");
      expect(spendsOthersLine(forViewer: true, partnerName: ' '),
          "Your partner's");
      expect(spendsOthersLine(forViewer: false, partnerName: 'Ancy'), 'Yours');
      expect(spendsNothingFromLine(forViewer: true),
          'Nothing from you this day.');
      expect(spendsNothingFromLine(forViewer: false, partnerName: 'Ancy'),
          'Nothing from Ancy this day.');
      expect(spendsNothingFromLine(forViewer: false),
          'Nothing from your partner this day.');
    });
  });
}

bool _enabled(WidgetTester t, Key key) {
  final f = find.byKey(key);
  expect(f, findsOneWidget);
  return find
      .descendant(of: f, matching: find.byType(InkWell))
      .evaluate()
      .isNotEmpty;
}

num _dayTotal(WidgetTester t) =>
    t.widget<CoveAmount>(find.byKey(V3DaySpendSheet.totalAmountKey)).amount;

Finder _inCategory(String text) => find.descendant(
      of: find.byKey(V3SpendCategorySheet.pageKey),
      matching: find.text(text, findRichText: true),
    );
