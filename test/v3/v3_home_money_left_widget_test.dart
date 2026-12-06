import 'dart:convert';
import 'dart:io';

import 'package:cove/core/utils/cove_currency_formatter.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/home/home_widget_registry.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/v3_home_grid.dart';
import 'package:cove/v3/home/v3_home_layout_controller.dart';
import 'package:cove/v3/home/v3_home_money_left_data.dart';
import 'package:cove/v3/home/v3_home_time_widgets_data.dart';
import 'package:cove/v3/home/widgets/money_left_widget.dart';
import 'package:cove/v3/money/money_fixtures.dart';
import 'package:cove/v3/money/money_providers.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';

// V3.12p: the Money left widget on Home (Figma `Widget/Money left`
// 692:12914 in 692:12858).

const _saba = V3AvatarPerson(name: 'Saba');
const _ancy = V3AvatarPerson(name: 'Ancy');
final _now = DateTime(2026, 10, 21, 18, 30);

const _positive = V3MoneyLeftWidgetData(
  left: 207363,
  hasIncome: true,
  expenses: 323637,
  saved: 19000,
  daysToPayday: 11,
);
const _negative = V3MoneyLeftWidgetData(
  left: -2340,
  hasIncome: true,
  expenses: 102340,
  daysToPayday: 1,
);

V3HomeData _homeData({V3MoneyLeftWidgetData? moneyLeft}) => V3HomeData(
      viewer: _saba,
      partner: _ancy,
      headline: ('Free at 7:30.', 'Movie night?'),
      spent: const V3SpentWidgetData(spent: 38400, budget: 50000),
      bills: const V3BillsWidgetData.empty(monthName: 'October'),
      nextPlan: V3NextPlanWidgetData(now: _now),
      todo: const V3TodoWidgetData(openCount: 0, items: <V3TodoItemEntry>[]),
      routines: const V3RoutinesWidgetData(hasRoutines: false),
      freeTogether: const V3FreeTogetherWidgetData(hasCalendar: false),
      moneyLeft: moneyLeft,
    );

Widget _wide(Widget child, {double width = 393, double textScale = 1}) =>
    _wideApp(SizedBox(width: width - V3Space.pageMargin * 2, child: child),
        width: width, textScale: textScale);

Widget _wideApp(Widget child, {required double width, double textScale = 1}) =>
    MediaQuery(
      data: MediaQueryData(
        size: Size(width, 852),
        textScaler: TextScaler.linear(textScale),
        disableAnimations: true,
      ),
      child: MaterialApp(
        theme: buildV3GoldenTheme(),
        home: Scaffold(
          backgroundColor: V3Colors.bg,
          body: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: V3Space.pageMargin,
            ),
            child: child,
          ),
        ),
      ),
    );

/// [f] moved to [now] (its month becomes the current month).
V3MoneyFixture _at(V3MoneyFixture f, DateTime now) => V3MoneyFixture(
      scenario: f.scenario,
      now: now,
      activeMonth:
          '${now.year}-${now.month.toString().padLeft(2, '0')}',
      home: f.home,
      authUser: f.authUser,
      viewerProfile: f.viewerProfile,
      partnerProfile: f.partnerProfile,
      hasPartner: f.hasPartner,
      viewerAvatar: f.viewerAvatar,
      partnerAvatar: f.partnerAvatar,
      budgetRows: f.budgetRows,
      expenses: f.expenses,
      subscriptions: f.subscriptions,
      incomes: f.incomes,
      incomeAmounts: f.incomeAmounts,
      incomeReceipts: f.incomeReceipts,
    );

Future<void> _settle() async {
  for (var i = 0; i < 12; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 15));
  }
}

String _amountText(WidgetTester tester) {
  final rich = tester.widget<RichText>(
    find.descendant(
      of: find.byKey(V3MoneyLeftWidget.amountKey),
      matching: find.byType(RichText),
    ),
  );
  return rich.text.toPlainText();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadCoveFonts();
    await V3Icons.precacheAll();
  });

  group('registry and Add a widget', () {
    test('offered only with income, last in the list', () {
      final layout = HomeLayoutState.defaults();
      final withIncome = layout.addableKindsFor(_homeData(moneyLeft: _positive));
      expect(withIncome.last, HomeWidgetKind.moneyLeft);
      expect(
        layout.addableKindsFor(
          _homeData(moneyLeft: const V3MoneyLeftWidgetData.empty()),
        ),
        isNot(contains(HomeWidgetKind.moneyLeft)),
      );
      expect(layout.addableKindsFor(_homeData()),
          isNot(contains(HomeWidgetKind.moneyLeft)));
      // Negative is still income: offered.
      expect(layout.addableKindsFor(_homeData(moneyLeft: _negative)),
          contains(HomeWidgetKind.moneyLeft));
      expect(HomeWidgetRegistry.addAWidgetOrder.last, HomeWidgetKind.moneyLeft);
    });

    test('not on Home by default; wide; on Home once added', () {
      expect(HomeWidgetRegistry.defaultOrder,
          isNot(contains(HomeWidgetKind.moneyLeft)));
      expect(HomeLayoutState.defaults().orderedKinds,
          isNot(contains(HomeWidgetKind.moneyLeft)));
      final spec = HomeWidgetRegistry.specFor(HomeWidgetKind.moneyLeft);
      expect(spec.size, HomeWidgetSize.wide);
      expect(spec.displayName, 'Money left');
      // Once placed it stays visible, even before income (day-one state).
      final placed = HomeLayoutState(
        items: [
          ...HomeLayoutState.defaultItems(),
          HomeLayoutItem(
            kind: HomeWidgetKind.moneyLeft,
            size: HomeWidgetSize.wide,
            options: const {kMoneyLeftAddedOption: true},
          ),
        ],
        hasPersistedRow: true,
      );
      final empty = _homeData(moneyLeft: const V3MoneyLeftWidgetData.empty());
      expect(placed.visibleKindsFor(empty), contains(HomeWidgetKind.moneyLeft));
      expect(placed.addableKindsFor(_homeData(moneyLeft: _positive)),
          isNot(contains(HomeWidgetKind.moneyLeft)));
    });

    test('a 3.0.0 layout holding the old default Money left drops it; '
        'an added one persists (no schema change)', () {
      final old = jsonEncode([
        {'kind': 'spent', 'size': 'half', 'options': {}},
        {'kind': 'moneyLeft', 'size': 'wide', 'options': {}},
        {'kind': 'bills', 'size': 'half', 'options': {}},
      ]);
      final s = HomeLayoutState.fromLayoutJson(old);
      expect(s.orderedKinds, [HomeWidgetKind.spent, HomeWidgetKind.bills]);

      final added = HomeLayoutState(
        items: [
          ...s.items,
          HomeLayoutItem(
            kind: HomeWidgetKind.moneyLeft,
            size: HomeWidgetSize.wide,
            options: const {kMoneyLeftAddedOption: true},
          ),
        ],
        hasPersistedRow: true,
      );
      final back = HomeLayoutState.fromLayoutJson(added.toLayoutJson());
      expect(back.orderedKinds.last, HomeWidgetKind.moneyLeft);
      expect(back.toLayoutJson(), added.toLayoutJson());
    });

    test('add, reorder and remove follow the others, and persist', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      V3HomeLayoutNotifier.resetTestState();
      final c = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(c.dispose);
      c.listen(v3HomeLayoutProvider, (_, _) {});
      await _settle();
      final n = c.read(v3HomeLayoutProvider.notifier);
      await n.addWidgetAtEnd(HomeWidgetKind.moneyLeft);
      await _settle();
      var s = c.read(v3HomeLayoutProvider);
      expect(s.orderedKinds.last, HomeWidgetKind.moneyLeft);
      expect(s.optionsFor(HomeWidgetKind.moneyLeft)[kMoneyLeftAddedOption],
          isTrue);
      // Persists: a fresh read of the database row has Money left in place.
      V3HomeLayoutNotifier.resetTestState();
      final c2 = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(c2.dispose);
      c2.listen(v3HomeLayoutProvider, (_, _) {});
      await _settle();
      expect(c2.read(v3HomeLayoutProvider).hasPersistedRow, isTrue);
      expect(c2.read(v3HomeLayoutProvider).orderedKinds, s.orderedKinds);

      final data = _homeData(moneyLeft: _positive);
      final visible = s.visibleKindsFor(data);
      await n.reorderVisible(
        data: data,
        fromVisibleIndex: visible.indexOf(HomeWidgetKind.moneyLeft),
        toVisibleIndex: 0,
      );
      await _settle();
      s = c.read(v3HomeLayoutProvider);
      expect(s.visibleKindsFor(data).first, HomeWidgetKind.moneyLeft);

      final before = await n.removeWidget(HomeWidgetKind.moneyLeft);
      await _settle();
      s = c.read(v3HomeLayoutProvider);
      expect(s.orderedKinds, isNot(contains(HomeWidgetKind.moneyLeft)));
      expect(s.addableKindsFor(data).last, HomeWidgetKind.moneyLeft);
      // Undo puts it back where it was.
      await n.restoreSnapshot(before);
      await _settle();
      expect(c.read(v3HomeLayoutProvider).visibleKindsFor(data).first,
          HomeWidgetKind.moneyLeft);
    });
  });

  group('the figure is the Add keypad\'s', () {
    final months = <DateTime>[
      DateTime(2026, 7, 9, 10),
      DateTime(2026, 8, 14, 10),
      DateTime(2026, 9, 2, 10),
      DateTime(2026, 10, 21, 18, 30),
      DateTime(2026, 11, 28, 10),
    ];
    for (final entry in <String, V3MoneyFixture Function()>{
      'today': V3MoneyFixtures.today,
      'income below bills': V3MoneyFixtures.incomeBelowBills,
      'one-time income only': V3MoneyFixtures.oneTimeIncomeOnly,
    }.entries) {
      test('${entry.key}, across 5 months', () {
        for (final now in months) {
          final f = _at(entry.value(), now);
          final c = ProviderContainer(overrides: f.providerOverrides());
          addTearDown(c.dispose);
          final data = c.read(v3MoneyLeftWidgetDataProvider);
          final keypad = c.read(v3KeypadMoneyLeftProvider);
          final pair = c.read(v3KeypadMoneyLeftPairProvider(0));
          expect(data.left, keypad, reason: '$now');
          expect(data.hasIncome, pair.hasIncome, reason: '$now');
          expect(formatCoveCurrency(data.shownAmount, '₹'),
              data.hasIncome ? pair.formattedBefore() : '₹0',
              reason: '$now');
        }
      });
    }

    test('income below bills reads negative; day one has no income', () {
      final below = ProviderContainer(
        overrides: V3MoneyFixtures.incomeBelowBills().providerOverrides(),
      );
      addTearDown(below.dispose);
      expect(below.read(v3MoneyLeftWidgetDataProvider).isNegative, isTrue);
      final dayOne = ProviderContainer(
        overrides: V3MoneyFixtures.dayOne().providerOverrides(),
      );
      addTearDown(dayOne.dispose);
      final d = dayOne.read(v3MoneyLeftWidgetDataProvider);
      expect(d.hasIncome, isFalse);
      expect(d.shownAmount, 0);
    });

    test('shares sum to 100 with income, Left is 0 when negative', () {
      expect(_positive.shares.reduce((a, b) => a + b), 100);
      expect(_positive.shares, [59, 3, 38]);
      expect(_negative.shares.last, 0);
      expect(const V3MoneyLeftWidgetData.empty().shares, [0, 0, 0]);
    });
  });

  group('the widget', () {
    testWidgets('positive: label, payday, full figure, the three steps',
        (tester) async {
      await tester.pumpWidget(_wide(V3MoneyLeftWidget(data: _positive, onTap: () {})));
      expect(find.text('MONEY LEFT'), findsOneWidget);
      expect(find.text('11 DAYS TO PAYDAY', findRichText: true), findsOneWidget);
      expect(_amountText(tester), '₹2,07,363');
      expect(find.text('Expenses 59%', findRichText: true), findsOneWidget);
      expect(find.text('Saved 3%', findRichText: true), findsOneWidget);
      expect(find.text('Left 38%', findRichText: true), findsOneWidget);
      expect(find.byKey(V3MoneyLeftWidget.overOutlineKey), findsNothing);
      final h = tester.getSize(find.byKey(V3MoneyLeftWidget.cardKey));
      expect(h.width, 353);
      expect(h.height, greaterThanOrEqualTo(177));
    });

    testWidgets('negative reads as an error, the Spent over-budget way',
        (tester) async {
      await tester.pumpWidget(_wide(V3MoneyLeftWidget(data: _negative, onTap: () {})));
      expect(find.byKey(V3MoneyLeftWidget.overOutlineKey), findsOneWidget);
      final label = tester.widget<Text>(find.text('MONEY LEFT'));
      expect(label.style?.color, V3Colors.overText);
      // The figure keeps ink, with a true minus (rule 3).
      expect(_amountText(tester), '$kCoveTrueMinus₹2,340');
      expect(find.text('1 DAY TO PAYDAY', findRichText: true), findsOneWidget);
      expect(find.text('Left 0%', findRichText: true), findsOneWidget);
    });

    testWidgets('no income: ₹0, no percentages, no outline', (tester) async {
      await tester.pumpWidget(_wide(V3MoneyLeftWidget(
        data: const V3MoneyLeftWidgetData.empty(),
        onTap: () {},
      )));
      expect(_amountText(tester), '₹0');
      expect(find.text('Expenses', findRichText: true), findsOneWidget);
      expect(find.textContaining('%', findRichText: true), findsNothing);
      expect(find.byKey(V3MoneyLeftWidget.overOutlineKey), findsNothing);
      expect(find.byKey(V3MoneyLeftWidget.paydayKey), findsNothing);
    });

    testWidgets('payday today', (tester) async {
      await tester.pumpWidget(_wide(V3MoneyLeftWidget(
        data: const V3MoneyLeftWidgetData(left: 5000, hasIncome: true, daysToPayday: 0),
        onTap: () {},
      )));
      expect(find.text('PAYDAY TODAY', findRichText: true), findsOneWidget);
    });

    testWidgets('semantics: "Money left, ₹X" and the sign; one 44+ target',
        (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(_wide(V3MoneyLeftWidget(data: _positive, onTap: () => taps++)));
      expect(find.bySemanticsLabel('Money left, ₹2,07,363'), findsOneWidget);
      final size = tester.getSize(find.byKey(V3MoneyLeftWidget.cardKey));
      expect(size.width, greaterThanOrEqualTo(44));
      expect(size.height, greaterThanOrEqualTo(44));
      await tester.tap(find.byKey(V3MoneyLeftWidget.cardKey));
      expect(taps, 1);
      await tester.pumpWidget(_wide(V3MoneyLeftWidget(data: _negative, onTap: () {})));
      expect(find.bySemanticsLabel('Money left, minus ₹2,340'), findsOneWidget);
      await tester.pumpWidget(_wide(V3MoneyLeftWidget(
        data: const V3MoneyLeftWidgetData.empty(),
        onTap: () {},
      )));
      expect(find.bySemanticsLabel('Money left, ₹0'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('text at 200 percent on 320 x 568', (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final d in [_positive, _negative, const V3MoneyLeftWidgetData.empty()]) {
        await tester.pumpWidget(_wide(
          V3MoneyLeftWidget(
            data: const V3MoneyLeftWidgetData(
              left: 2207363,
              hasIncome: true,
              expenses: 323637,
              saved: 19000,
              daysToPayday: 28,
            ),
            onTap: () {},
          ),
          width: 320,
          textScale: 2,
        ));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(_wide(
          V3MoneyLeftWidget(data: d, onTap: () {}),
          width: 320,
          textScale: 2,
        ));
        expect(tester.takeException(), isNull);
        final card = tester.getRect(find.byKey(V3MoneyLeftWidget.cardKey));
        expect(card.right, lessThanOrEqualTo(320));
      }
    });

    testWidgets('no amounts in logs', (tester) async {
      final logged = <String>[];
      final original = debugPrint;
      debugPrint = (String? m, {int? wrapWidth}) => logged.add(m ?? '');
      try {
        await tester.pumpWidget(_wide(V3MoneyLeftWidget(data: _positive, onTap: () {})));
        await tester.pumpWidget(_wide(V3MoneyLeftWidget(data: _negative, onTap: () {})));
      } finally {
        debugPrint = original;
      }
      final all = logged.join('\n');
      expect(all, isNot(contains('2,07,363')));
      expect(all, isNot(contains('2,340')));
    });

    testWidgets('on the Home grid: long-press enters edit, the badge removes',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const order = <HomeWidgetKind>[
        HomeWidgetKind.spent,
        HomeWidgetKind.bills,
        HomeWidgetKind.moneyLeft,
      ];
      var longPresses = 0;
      await tester.pumpWidget(ProviderScope(
        child: _wideApp(
          V3HomeGrid(
            data: _homeData(moneyLeft: _positive),
            order: order,
            onLongPressEnterEdit: () => longPresses++,
          ),
          width: 393,
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.byType(V3MoneyLeftWidget), findsOneWidget);
      final slot = tester.getRect(
        find.byKey(V3HomeGrid.slotKey(HomeWidgetKind.moneyLeft)),
      );
      expect(slot.width, 353);
      await tester.longPress(find.byType(V3MoneyLeftWidget));
      await tester.pumpAndSettle();
      expect(longPresses, 1);

      final removed = <HomeWidgetKind>[];
      await tester.pumpWidget(ProviderScope(
        child: _wideApp(
          V3HomeGrid(
            data: _homeData(moneyLeft: _positive),
            order: order,
            isEditing: true,
            onRemoveWidget: removed.add,
            onReorderVisible: (_, _) {},
          ),
          width: 393,
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(V3HomeGrid.removeBadgeKey(HomeWidgetKind.moneyLeft)),
      );
      expect(removed, [HomeWidgetKind.moneyLeft]);
    });

    test('the new files never log', () {
      for (final path in [
        'lib/v3/home/v3_home_money_left_data.dart',
        'lib/v3/home/widgets/money_left_widget.dart',
      ]) {
        final src = File(path).readAsStringSync();
        for (final bad in ['print(', 'log(', 'analytics', 'Analytics', 'logEvent']) {
          expect(src, isNot(contains(bad)), reason: '$path has $bad');
        }
      }
    });
  });
}
