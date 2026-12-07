import 'dart:ui' show Tristate;

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

V3SpendFixture _buildOneSpendMonthFixture({
  double? monthlyBudget = 50000,
}) {
  final base = V3SpendFixtures.today();
  final singleSpend = LocalExpense(
    id: 'one_spend_oct5',
    homeId: V3SpendFixture.homeId,
    title: 'Third Wave Coffee',
    amount: 380,
    currency: 'INR',
    paidBy: V3SpendFixture.viewerUserId,
    splitRatio: 0.5,
    expenseDate: DateTime(2026, 10, 5, 10, 15),
    category: 'Eating out',
    paymentMethod: 'upi',
    isTransfer: false,
    createdAt: DateTime(2026, 10, 5, 10, 15),
  );
  final home = LocalHome(
    id: base.home.id,
    name: base.home.name,
    createdAt: base.home.createdAt,
    createdBy: base.home.createdBy,
    currency: base.home.currency,
    monthlyBudget: monthlyBudget,
  );
  return V3SpendFixture(
    scenario: V3SpendScenario.today,
    now: base.now,
    activeMonth: base.activeMonth,
    home: home,
    authUser: base.authUser,
    viewerProfile: base.viewerProfile,
    partnerProfile: base.partnerProfile,
    hasPartner: base.hasPartner,
    viewerAvatar: base.viewerAvatar,
    partnerAvatar: base.partnerAvatar,
    budgetRows: monthlyBudget == null ? const <LocalBudgetMonth>[] : base.budgetRows,
    expenses: <LocalExpense>[singleSpend],
    subscriptions: base.subscriptions,
  );
}

V3SpendFixture _buildLongMonthFixture({int count = 360}) {
  final base = V3SpendFixtures.today();
  final now = DateTime(2026, 10, 30, 21, 0);
  const categories = <String>[
    'Groceries',
    'Eating out',
    'Fuel',
    'Home',
    'Pets',
    'Health',
    'Travel',
    'Gifts',
  ];
  const methods = <String>['upi', 'card', 'cash', 'bank_transfer'];

  final generated = List<LocalExpense>.generate(count, (idx) {
    final number = idx + 1;
    final day = ((idx * 30) ~/ count) + 1; // 1..30 ascending
    final hour = 7 + ((idx % 12) * 1);
    final minute = (idx * 5) % 60;
    final dt = DateTime(2026, 10, day, hour, minute, idx % 60);
    final padded = number.toString().padLeft(3, '0');
    return LocalExpense(
      id: 'long_exp_$padded',
      homeId: V3SpendFixture.homeId,
      title: 'Long spend #$padded',
      amount: 120.0 + ((idx % 25) * 45.0),
      currency: 'INR',
      paidBy: idx.isEven
          ? V3SpendFixture.viewerUserId
          : V3SpendFixture.partnerUserId,
      splitRatio: 0.5,
      expenseDate: dt,
      category: categories[idx % categories.length],
      paymentMethod: methods[idx % methods.length],
      isTransfer: false,
      createdAt: dt,
    );
  });

  return V3SpendFixture(
    scenario: V3SpendScenario.overBudget,
    now: now,
    activeMonth: '2026-10',
    home: base.home,
    authUser: base.authUser,
    viewerProfile: base.viewerProfile,
    partnerProfile: base.partnerProfile,
    hasPartner: base.hasPartner,
    viewerAvatar: base.viewerAvatar,
    partnerAvatar: base.partnerAvatar,
    budgetRows: base.budgetRows,
    expenses: generated,
    subscriptions: base.subscriptions,
  );
}

Future<void> _pumpSpendsApp(
  WidgetTester tester, {
  required V3SpendFixture fixture,
  List<Override> extraOverrides = const <Override>[],
  Size size = const Size(393, 852),
  double textScale = 1.0,
  bool boldText = false,
  bool disableAnimations = true,
  V3SpendsTab initialSpendsTab = V3SpendsTab.categories,
  Widget? home,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);

  final scaler = TextScaler.linear(textScale);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        ...fixture.providerOverrides(),
        ...extraOverrides,
      ],
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: scaler,
          boldText: boldText,
          disableAnimations: disableAnimations,
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          builder: (context, navChild) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              size: size,
              textScaler: scaler,
              boldText: boldText,
              disableAnimations: disableAnimations,
            ),
            child: navChild ?? const SizedBox.shrink(),
          ),
          home: home ??
              V3SpendsPage(
                key: UniqueKey(),
                initialTab: initialSpendsTab,
              ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

BorderSide _cellBorderSide(WidgetTester tester, Finder cellFinder) {
  final materialFinder = find.descendant(
    of: cellFinder,
    matching: find.byType(Material),
  );
  final mat = tester.widget<Material>(materialFinder.first);
  final shape = mat.shape! as OutlinedBorder;
  return shape.side;
}

Color? _cellFillColor(WidgetTester tester, Finder cellFinder) {
  final materialFinder = find.descendant(
    of: cellFinder,
    matching: find.byType(Material),
  );
  return tester.widget<Material>(materialFinder.first).color;
}

void _assertNoTextEllipsis(WidgetTester tester) {
  for (final element in find.byType(RichText).evaluate()) {
    final richText = element.widget as RichText;
    expect(
      richText.overflow,
      isNot(equals(TextOverflow.ellipsis)),
      reason: 'Unexpected TextOverflow.ellipsis on ${richText.text.toPlainText()}',
    );
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await loadCoveFonts();
  });

  group('V3.2h — Daily tab (486:13618)', () {
    testWidgets(
        '1. Today renders M..S calendar grid, under/over outlines, marked Today (1.5dp ink), disabled future days, and legend',
        (tester) async {
      final fixture = V3SpendFixtures.today();
      await _pumpSpendsApp(
        tester,
        fixture: fixture,
        size: const Size(393, 2100),
        initialSpendsTab: V3SpendsTab.daily,
      );

      expect(find.byType(V3SpendsDailyTab), findsOneWidget);
      expect(find.text('Budget ₹1,613', findRichText: true), findsOneWidget);

      for (var d = 1; d <= 31; d++) {
        expect(find.byKey(V3SpendsDailyTab.dayCellKey(d)), findsOneWidget);
      }

      // Day 1 (₹820 <= ₹1,613): white paper fill, 1dp V3Colors.good border.
      final day1 = find.byKey(V3SpendsDailyTab.dayCellKey(1));
      expect(_cellFillColor(tester, day1), equals(V3Colors.paper));
      expect(_cellBorderSide(tester, day1).color, equals(V3Colors.good));
      expect(_cellBorderSide(tester, day1).width, equals(V3Size.hairline));
      expect(
        find.descendant(of: day1, matching: find.text('₹820', findRichText: true)),
        findsOneWidget,
      );

      // Day 7 (₹9,200 > ₹1,613): white paper fill, 1dp V3Colors.spendOver border.
      final day7 = find.byKey(V3SpendsDailyTab.dayCellKey(7));
      expect(_cellFillColor(tester, day7), equals(V3Colors.paper));
      expect(_cellBorderSide(tester, day7).color, equals(V3Colors.spendOver));
      expect(
        find.descendant(of: day7, matching: find.text('₹9.2K', findRichText: true)),
        findsOneWidget,
      );

      // Today (Day 21, ₹5,631): white paper fill, 1.5dp V3Colors.ink border, selected semantics.
      final day21 = find.byKey(V3SpendsDailyTab.dayCellKey(21));
      expect(_cellFillColor(tester, day21), equals(V3Colors.paper));
      expect(_cellBorderSide(tester, day21).color, equals(V3Colors.ink));
      expect(_cellBorderSide(tester, day21).width, equals(V3Size.iconStroke));
      expect(
        find.descendant(of: day21, matching: find.text('₹5.6K', findRichText: true)),
        findsOneWidget,
      );
      final day21Semantics = tester.getSemantics(day21);
      expect(
        day21Semantics.getSemanticsData().flagsCollection.isSelected,
        Tristate.isTrue,
      );

      // Future day (Day 25): transparent fill, 1dp line border, not tappable.
      final day25 = find.byKey(V3SpendsDailyTab.dayCellKey(25));
      expect(_cellFillColor(tester, day25), equals(Colors.transparent));
      expect(_cellBorderSide(tester, day25).color, equals(V3Colors.line));
      await tester.tap(day25);
      await tester.pumpAndSettle();
      expect(find.byKey(V3DaySpendSheet.sheetKey), findsNothing);

      // Legend items.
      expect(find.text('Under ₹1,613', findRichText: true), findsOneWidget);
      expect(find.text('Over'), findsOneWidget);
      expect(find.text('Tap a day'), findsOneWidget);
    });

    testWidgets(
        '2. Month with one spend keeps empty past days quiet, marks Today, and opens empty Day sheet on tap',
        (tester) async {
      final fixture = _buildOneSpendMonthFixture();
      await _pumpSpendsApp(
        tester,
        fixture: fixture,
        size: const Size(393, 2100),
        initialSpendsTab: V3SpendsTab.daily,
      );

      // Quiet past day (Day 10): transparent fill, line border, no ₹0 text.
      final day10 = find.byKey(V3SpendsDailyTab.dayCellKey(10));
      expect(_cellFillColor(tester, day10), equals(Colors.transparent));
      expect(_cellBorderSide(tester, day10).color, equals(V3Colors.line));
      expect(
        find.descendant(of: day10, matching: find.text('₹0', findRichText: true)),
        findsNothing,
      );

      // Single active day (Day 5, ₹380): paper fill, good border, ₹380.
      final day5 = find.byKey(V3SpendsDailyTab.dayCellKey(5));
      expect(_cellFillColor(tester, day5), equals(V3Colors.paper));
      expect(_cellBorderSide(tester, day5).color, equals(V3Colors.good));
      expect(
        find.descendant(of: day5, matching: find.text('₹380', findRichText: true)),
        findsOneWidget,
      );

      // Today (Day 21, ₹0 spent): still marked with paper fill & 1.5dp ink border + ₹0.
      final day21 = find.byKey(V3SpendsDailyTab.dayCellKey(21));
      expect(_cellFillColor(tester, day21), equals(V3Colors.paper));
      expect(_cellBorderSide(tester, day21).color, equals(V3Colors.ink));
      expect(
        find.descendant(of: day21, matching: find.text('₹0', findRichText: true)),
        findsOneWidget,
      );

      // Tapping quiet past Day 10 opens Day sheet showing "Nothing that day.".
      await tester.tap(day10);
      await tester.pumpAndSettle();
      expect(find.byKey(V3DaySpendSheet.sheetKey), findsOneWidget);
      expect(find.text('SAT 10 OCT', findRichText: true), findsOneWidget);
      expect(find.byKey(V3DaySpendSheet.emptyStateKey), findsOneWidget);
      expect(find.text('Nothing that day.'), findsOneWidget);
      expect(
        find.text('₹1,613 under the day’s ₹1,613.', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets(
        '3. Unbudgeted month hides Under/Over legend items and Day one renders Day-one onboarding',
        (tester) async {
      final unbudgeted = _buildOneSpendMonthFixture(monthlyBudget: null);
      await _pumpSpendsApp(
        tester,
        fixture: unbudgeted,
        size: const Size(393, 2100),
        initialSpendsTab: V3SpendsTab.daily,
      );

      expect(find.text('21 days', findRichText: true), findsOneWidget);
      expect(find.textContaining('Under ₹', findRichText: true), findsNothing);
      expect(find.text('Over'), findsNothing);
      expect(find.text('Tap a day'), findsOneWidget);

      final day5 = find.byKey(V3SpendsDailyTab.dayCellKey(5));
      expect(_cellBorderSide(tester, day5).color, equals(V3Colors.midMark));

      // Day one state.
      await _pumpSpendsApp(
        tester,
        fixture: V3SpendFixtures.dayOne(),
        size: const Size(393, 1200),
      );
      expect(
        find.text(
          'Nothing spent yet. Three steps and Cove keeps count for both of you.',
        ),
        findsOneWidget,
      );
      expect(find.byType(V3SpendsDailyTab), findsNothing);
      expect(find.byType(V3SpendsAllTab), findsNothing);
    });
  });

  group('V3.2h — Day sheet (486:13246) & Spend detail link', () {
    testWidgets(
        '4. Day sheet shows day spends, day total, over/under comparison, single primary button, Close/drag dismiss, Add-for-that-day, and Spend detail push + back',
        (tester) async {
      final fixture = V3SpendFixtures.today();
      await _pumpSpendsApp(
        tester,
        fixture: fixture,
        size: const Size(393, 1800),
        initialSpendsTab: V3SpendsTab.daily,
      );

      // Open Today (21 Oct, ₹5,631, over ₹1,613).
      await tester.tap(find.byKey(V3SpendsDailyTab.dayCellKey(21)));
      await tester.pumpAndSettle();

      expect(find.byKey(V3DaySpendSheet.sheetKey), findsOneWidget);
      expect(
        find.text('WED 21 OCT · TODAY', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(V3DaySpendSheet.sheetKey),
          matching: find.text('₹5,631', findRichText: true),
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          "₹4,018 over the day’s ₹1,613. Mostly Namdhari's.",
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(
        find.text('Diwali gifts for Amma, Appa · Ancy', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text("Namdhari's, the big run · You", findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text('Auto to the market · You', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Tap a spend to see or change it.'), findsOneWidget);

      // Rule 2: strictly one primary burnt button inside the sheet.
      final sheetButtons = tester.widgetList<V3Button>(
        find.descendant(
          of: find.byKey(V3DaySpendSheet.sheetKey),
          matching: find.byType(V3Button),
        ),
      );
      expect(
        sheetButtons.where((b) => b.variant == V3ButtonVariant.primary).length,
        equals(1),
      );

      // Close button dismisses cleanly.
      await tester.tap(find.byKey(V3DaySpendSheet.closeButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DaySpendSheet.sheetKey), findsNothing);

      // Under-budget past day (15 Oct is ₹4,480; 1 Oct is ₹820 under ₹1,613).
      await tester.tap(find.byKey(V3SpendsDailyTab.dayCellKey(1)));
      await tester.pumpAndSettle();
      expect(find.text('THU 1 OCT', findRichText: true), findsOneWidget);
      expect(
        find.text('₹793 under the day’s ₹1,613.', findRichText: true),
        findsOneWidget,
      );

      // Drag down to dismiss.
      await tester.drag(
        find.byKey(V3DaySpendSheet.capsLabelKey),
        const Offset(0, 240),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(V3DaySpendSheet.sheetKey), findsNothing);

      // V3.14c: a spend tapped in the Day sheet swaps in place, with
      // "‹ Tue 20 Oct" back to the day; Android back goes back one.
      await tester.tap(find.byKey(V3SpendsDailyTab.dayCellKey(20)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3DaySpendSheet.spendRowKey('s35')));
      await tester.pumpAndSettle();

      expect(find.byKey(V3DaySpendSheet.sheetKey), findsNothing);
      expect(find.byKey(V3SpendSheet.pageKey), findsOneWidget);
      expect(find.byKey(V3ItemSheet.backKey), findsOneWidget);
      expect(find.text('SPENT'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(V3SpendSheet.pageKey), findsNothing);
      expect(find.byKey(V3DaySpendSheet.sheetKey), findsOneWidget);
      await tester.tap(find.byKey(V3ItemSheet.closeKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DaySpendSheet.sheetKey), findsNothing);

      // "Add a spend" on Day 15 anchors Step 2's When row to Thu 15 Oct!
      await tester.tap(find.byKey(V3SpendsDailyTab.dayCellKey(15)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3DaySpendSheet.addSpendButtonKey));
      await tester.pumpAndSettle();

      expect(find.byType(V3AddSpendStep1Sheet), findsOneWidget);
      final keypad = find.byType(V3Keypad);
      await tester.tap(find.descendant(of: keypad, matching: find.text('2')));
      await tester.tap(find.descendant(of: keypad, matching: find.text('5')));
      await tester.tap(find.descendant(of: keypad, matching: find.text('0')));
      await tester.pump();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      expect(find.byType(V3AddSpendStep2Sheet), findsOneWidget);
      expect(
        find.text('Thu 15 Oct', findRichText: true),
        findsOneWidget,
      );
    });
  });

  group('V3.2h — All tab (486:13798) & lazy scroll across 320/411/840', () {
    testWidgets(
        '5. Today groups all 39 spends newest-first using V3Row, and tapping a row opens V3SpendDetailPage',
        (tester) async {
      final fixture = V3SpendFixtures.today();
      await _pumpSpendsApp(
        tester,
        fixture: fixture,
        size: const Size(393, 1000),
        initialSpendsTab: V3SpendsTab.all,
      );

      expect(find.byType(V3SpendsAllTab), findsOneWidget);
      expect(find.text('39 spends', findRichText: true), findsOneWidget);
      expect(find.text('21 OCT · TODAY', findRichText: true), findsOneWidget);
      expect(find.text('20 OCT', findRichText: true), findsOneWidget);

      final day21Y = tester
          .getTopLeft(find.text('21 OCT · TODAY', findRichText: true))
          .dy;
      final day20Y =
          tester.getTopLeft(find.text('20 OCT', findRichText: true)).dy;
      expect(day21Y, lessThan(day20Y));

      // Built using V3Row with category dot, title, "<Category> · <Who> · <How>", and full amount.
      final firstSpendRow = find.byKey(V3SpendsAllTab.spendRowKey('s37'));
      expect(firstSpendRow, findsOneWidget);
      expect(
        find.descendant(of: firstSpendRow, matching: find.byType(V3Row)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: firstSpendRow,
          matching: find.text('Gifts · Ancy · Card', findRichText: true),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: firstSpendRow,
          matching: find.text('₹2,491', findRichText: true),
        ),
        findsOneWidget,
      );

      // Tap spend row -> its sheet opens over Spends; Close returns.
      await tester.tap(firstSpendRow);
      await tester.pumpAndSettle();
      expect(find.byKey(V3SpendSheet.pageKey), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(V3SpendSheet.pageKey),
          matching: find.text('Diwali gifts for Amma, Appa', findRichText: true),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(V3ItemSheet.closeKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3SpendSheet.pageKey), findsNothing);
    });

    testWidgets(
        '6. Very long month (360 spends) builds lazily at 320, 411, and 840 widths',
        (tester) async {
      final longFixture = _buildLongMonthFixture(count: 360);

      for (final viewport in <Size>[
        CoveWidth.cover,
        CoveWidth.phone,
        CoveWidth.wide,
      ]) {
        await _pumpSpendsApp(
          tester,
          fixture: longFixture,
          size: viewport,
          initialSpendsTab: V3SpendsTab.all,
        );

        expect(find.text('360 spends', findRichText: true), findsOneWidget);

        // Lazy assertion at top of list: only visible + cacheExtent rows exist!
        final initialMountedRows = find.byType(V3Row).evaluate().length;
        expect(
          initialMountedRows,
          greaterThan(0),
          reason: 'Expected visible V3Rows at ${viewport.width}dp',
        );
        expect(
          initialMountedRows,
          lessThan(25),
          reason:
              'Expected SliverList.builder to mount < 25 of 360 V3Rows at ${viewport.width}dp (got $initialMountedRows)',
        );
        expect(
          find.text('Long spend #360', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.text('Long spend #001', findRichText: true),
          findsNothing,
        );

        // Scroll down lazily until the oldest spend mounts; newest unmounts,
        // and mounted V3Row count stays bounded (< 25).
        final scrollableFinder = find.descendant(
          of: find.byKey(V3SpendsPage.pageKey),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.text('Long spend #001', findRichText: true),
          600.0,
          scrollable: scrollableFinder,
          maxScrolls: 80,
        );
        await tester.pumpAndSettle();

        final bottomMountedRows = find.byType(V3Row).evaluate().length;
        expect(bottomMountedRows, lessThan(25));
        expect(
          find.text('Long spend #001', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.text('Long spend #360', findRichText: true),
          findsNothing,
        );
      }
    });

    testWidgets(
        '7. Empty All tab (Month end 1 Nov) shows "No spends yet." and 200% text scale + Bold Text holds at 320/411/840',
        (tester) async {
      await _pumpSpendsApp(
        tester,
        fixture: V3SpendFixtures.monthEnd(),
        size: CoveWidth.phone,
        initialSpendsTab: V3SpendsTab.all,
      );
      expect(find.byKey(V3SpendsAllTab.emptyStateKey), findsOneWidget);
      expect(find.text('No spends yet.'), findsOneWidget);

      // 200% text scale + Bold Text across 320, 411, and 840 on Daily, All, and Day sheet.
      final today = V3SpendFixtures.today();
      for (final viewport in <Size>[
        CoveWidth.cover,
        CoveWidth.phone,
        CoveWidth.wide,
      ]) {
        for (final tab in <V3SpendsTab>[
          V3SpendsTab.daily,
          V3SpendsTab.all,
        ]) {
          await _pumpSpendsApp(
            tester,
            fixture: today,
            size: viewport,
            textScale: 2.0,
            boldText: true,
            initialSpendsTab: tab,
          );
          expect(tester.takeException(), isNull);
          _assertNoTextEllipsis(tester);
        }

        // Day sheet at 200% + Bold Text.
        await _pumpSpendsApp(
          tester,
          fixture: today,
          size: viewport,
          textScale: 2.0,
          boldText: true,
          home: Scaffold(
            backgroundColor: V3Colors.bg,
            body: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: V3Colors.scrim),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: V3DaySpendSheet(
                    date: DateTime(2026, 10, 21),
                    monthOverride: '2026-10',
                    onDismiss: () {},
                  ),
                ),
              ],
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        _assertNoTextEllipsis(tester);
      }
    });
  });
}
