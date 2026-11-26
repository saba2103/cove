import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/app_shell.dart';
import 'package:cove/features/expenses/expenses_screen.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/charts/v3_arc_gauge.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

/// Builds a calm on-track variant of [V3SpendFixtures.today] (`Wed 21 Oct 2026`)
/// by omitting the two one-off large expenses (`s12` flight ₹9,200 & `s25`
/// dentist ₹4,480) so `spent = ₹24,740` of `₹50,000` (`pace = ₹1,178/day`,
/// `runsOutDate = null`, `isHeadingOver = false`, `Lasts till 31 Oct`).
V3SpendFixture _buildCalmOnTrackTodayFixture() {
  final base = V3SpendFixtures.today();
  final filtered = base.expenses
      .where((e) => e.id != 's12' && e.id != 's25')
      .toList(growable: false);
  return V3SpendFixture(
    scenario: V3SpendScenario.today,
    now: base.now,
    activeMonth: base.activeMonth,
    home: base.home,
    authUser: base.authUser,
    viewerProfile: base.viewerProfile,
    partnerProfile: base.partnerProfile,
    hasPartner: base.hasPartner,
    viewerAvatar: base.viewerAvatar,
    partnerAvatar: base.partnerAvatar,
    budgetRows: base.budgetRows,
    expenses: filtered,
    subscriptions: base.subscriptions,
  );
}

Future<void> _pumpSpendsShell(
  WidgetTester tester, {
  required V3SpendFixture fixture,
  List<Override> extraOverrides = const <Override>[],
  Size size = const Size(393, 852),
  double textScale = 1.0,
  bool boldText = false,
  bool disableAnimations = true,
  Widget? child,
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
          home: child ??
              V3Shell(
                selected: V3NavPlace.money,
                onSelect: (_) {},
                onAdd: () {},
              ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await loadCoveFonts();
  });

  group('V3SpendsPage — five household states + on-track & no-budget', () {
    testWidgets(
        '1. Heading over (V3SpendFixtures.today, 486:13469) renders exact figures, arc, Who spent, and chips',
        (tester) async {
      final handle = tester.ensureSemantics();
      try {
        final fixture = V3SpendFixtures.today();
        await _pumpSpendsShell(tester, fixture: fixture);

        expect(find.text('Spends'), findsOneWidget);
        expect(find.text('October'), findsOneWidget);
        expect(find.byKey(V3SpendsPage.searchButtonKey), findsOneWidget);

        expect(find.text('SPENT IN OCTOBER'), findsOneWidget);
        expect(find.text('Edit budget'), findsOneWidget);
        expect(find.text('₹38,420', findRichText: true), findsOneWidget);
        expect(find.text('/₹50,000'), findsOneWidget);
        expect(
          find.text('Day-to-day spends. Bills and EMIs not included.'),
          findsOneWidget,
        );
        expect(find.byType(V3ArcGauge), findsOneWidget);

        // Stats: Left ₹11.6K, Your pace ₹1.8K a day, Keep to ₹1.2K a day.
        expect(find.text('Left'), findsOneWidget);
        expect(find.text('₹11.6K', findRichText: true), findsOneWidget);
        expect(find.text('Your pace'), findsOneWidget);
        expect(find.text('₹1.8K', findRichText: true), findsOneWidget);
        expect(find.text('Keep to'), findsOneWidget);
        expect(find.text('₹1.2K', findRichText: true), findsOneWidget);
        expect(find.text('a day'), findsNWidgets(2));

        // Who spent: You 56% ₹21,560 & Ancy 44% ₹16,860.
        expect(find.text('WHO SPENT'), findsOneWidget);
        expect(find.text('You'), findsOneWidget);
        expect(find.text('56%'), findsOneWidget);
        expect(find.text('₹21,560', findRichText: true), findsOneWidget);
        expect(find.text('Ancy'), findsOneWidget);
        expect(find.text('44%'), findsOneWidget);
        expect(find.text('₹16,860', findRichText: true), findsOneWidget);

        // Tabs & right count.
        expect(find.text('Categories'), findsOneWidget);
        expect(find.text('Daily'), findsOneWidget);
        expect(find.text('All'), findsOneWidget);
        expect(find.text('8 categories', findRichText: true), findsOneWidget);

        // Single-sentence spoken summary on budget card & Who spent cards (Rule 7).
        expect(
          find.bySemanticsLabel(RegExp(r'Spent in October: ₹38,420 of ₹50,000 budget')),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel('You spent ₹21,560, 56 percent of total.'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel('Ancy spent ₹16,860, 44 percent of total.'),
          findsOneWidget,
        );
      } finally {
        handle.dispose();
      }
    });

    testWidgets(
        '1b. Calm on-track Today shows Lasts till 31 Oct and Left / Your pace / Keep to',
        (tester) async {
      final handle = tester.ensureSemantics();
      try {
        final fixture = _buildCalmOnTrackTodayFixture();
        final snap = fixture.snapshotForMonth();
        expect(snap.totals.isHeadingOver, isFalse);
        expect(snap.totals.isOverBudget, isFalse);
        expect(snap.totals.runsOutDate, isNull);

        await _pumpSpendsShell(tester, fixture: fixture);

        expect(find.text('SPENT IN OCTOBER'), findsOneWidget);
        expect(find.text('₹24,740', findRichText: true), findsOneWidget);
        expect(find.text('/₹50,000'), findsOneWidget);
        expect(find.text('Left'), findsOneWidget);
        expect(find.text('₹25.3K', findRichText: true), findsOneWidget);
        expect(
          find.bySemanticsLabel(RegExp(r'lasts till 31 Oct')),
          findsOneWidget,
        );
      } finally {
        handle.dispose();
      }
    });

    testWidgets(
        '2. Day one (V3SpendFixtures.dayOne, 486:15382) shows exact frame copy, omits illustration, and launches Add a spend',
        (tester) async {
      final fixture = V3SpendFixtures.dayOne();
      await _pumpSpendsShell(tester, fixture: fixture);

      expect(find.text('Spends'), findsOneWidget);
      expect(find.text('June'), findsOneWidget);
      expect(find.byKey(V3SpendsPage.searchButtonKey), findsNothing);
      expect(find.byType(V3Illustration), findsNothing);
      expect(find.byType(V3IllustrationPlaceholder), findsNothing);

      expect(find.text('DAY 1/30 · MON 1 JUN', findRichText: true), findsOneWidget);
      expect(find.text('₹0', findRichText: true), findsOneWidget);
      expect(
        find.text(
          'Nothing spent yet. Three steps and Cove keeps count for both of you.',
        ),
        findsOneWidget,
      );
      expect(find.text('START HERE'), findsOneWidget);
      expect(find.text('Add your income'), findsOneWidget);
      expect(find.text('Cove fits the budget to your pay.'), findsOneWidget);
      expect(find.text('01'), findsOneWidget);
      expect(find.text('Set a monthly budget'), findsOneWidget);
      expect(find.text('Cove turns it into a daily amount.'), findsOneWidget);
      expect(find.text('02'), findsOneWidget);
      expect(find.text('Add your first spend'), findsOneWidget);
      expect(find.text('How much, who paid. Done.'), findsOneWidget);
      expect(find.text('03'), findsOneWidget);
      expect(
        find.text(
          'You add everything yourself. Cove never reads your bank, SMS or email.',
        ),
        findsOneWidget,
      );

      // Step 02 opens budget setup stub sheet and closes cleanly.
      await tester.tap(find.byKey(V3SpendsPage.dayOneStepKey(2)));
      await tester.pumpAndSettle();
      expect(find.byKey(V3SpendsPage.budgetSetupStubSheetKey), findsOneWidget);
      await tester.tap(find.byKey(V3SpendsPage.budgetSetupStubSheetKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3SpendsPage.budgetSetupStubSheetKey), findsNothing);

      // Step 03 opens V3AddFlow directly on Add a spend Step 1.
      await tester.scrollUntilVisible(
        find.byKey(V3SpendsPage.dayOneStepKey(3)),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(V3SpendsPage.dayOneStepKey(3)));
      await tester.pumpAndSettle();
      expect(find.byType(V3AddFlow), findsOneWidget);
      expect(find.byType(V3AddSpendStep1Sheet), findsOneWidget);
      expect(find.text('How much?'), findsOneWidget);
    });

    testWidgets(
        '3. Missed payment (V3SpendFixtures.missedPayment) excludes overdue EMI and bills from Spends',
        (tester) async {
      final fixture = V3SpendFixtures.missedPayment();
      await _pumpSpendsShell(tester, fixture: fixture);

      expect(find.text('₹47,961', findRichText: true), findsOneWidget);
      expect(find.text('/₹50,000'), findsOneWidget);
      expect(find.text('Left'), findsOneWidget);

      await tester.tap(find.byKey(V3SpendsPage.tabChipKey(V3SpendsTab.all)));
      await tester.pumpAndSettle();
      expect(find.text('50 spends', findRichText: true), findsOneWidget);
    });

    testWidgets(
        '4. Over budget (V3SpendFixtures.overBudget, 486:14549) shows Over by in burnt and Hold big spends',
        (tester) async {
      final fixture = V3SpendFixtures.overBudget();
      await _pumpSpendsShell(tester, fixture: fixture);

      expect(find.text('SPENT IN OCTOBER'), findsOneWidget);
      expect(find.text('₹52,340', findRichText: true), findsOneWidget);
      expect(find.text('/₹50,000'), findsOneWidget);
      expect(find.text('Over by'), findsOneWidget);
      expect(find.text('₹2.3K', findRichText: true), findsOneWidget);
      expect(find.text('Your pace'), findsOneWidget);
      expect(find.text('₹1.7K', findRichText: true), findsOneWidget);
      expect(find.text('Till 1 Nov', findRichText: true), findsOneWidget);
      expect(find.text('Hold big spends'), findsOneWidget);
      expect(find.text('Left'), findsNothing);
      expect(find.text('Keep to'), findsNothing);

      // Verify Over by amount uses V3Colors.burnt.
      final overAmount = tester
          .widgetList<CoveAmount>(find.byType(CoveAmount))
          .firstWhere((w) => w.amount == 2340);
      expect(overAmount.color, equals(V3Colors.burnt));

      // Who spent: You 55% ₹28,900 & Ancy 45% ₹23,440.
      expect(find.text('55%'), findsOneWidget);
      expect(find.text('₹28,900', findRichText: true), findsOneWidget);
      expect(find.text('45%'), findsOneWidget);
      expect(find.text('₹23,440', findRichText: true), findsOneWidget);
    });

    testWidgets(
        '5. Month end (V3SpendFixtures.monthEnd) renders November carried-forward budget card, not Day one',
        (tester) async {
      final fixture = V3SpendFixtures.monthEnd();
      await _pumpSpendsShell(tester, fixture: fixture);

      expect(find.text('November'), findsOneWidget);
      expect(find.text('SPENT IN NOVEMBER'), findsOneWidget);
      expect(find.text('/₹50,000'), findsOneWidget);
      expect(find.text('Left'), findsOneWidget);
      expect(find.text('₹50K', findRichText: true), findsOneWidget);
      expect(find.text('0 categories', findRichText: true), findsOneWidget);
      expect(find.text('START HERE'), findsNothing);
    });

    testWidgets(
        '6. Populated month without a budget hides /₹ slash and arc gauge cleanly',
        (tester) async {
      final today = V3SpendFixtures.today();
      final noBudgetHome = LocalHome(
        id: today.home.id,
        name: today.home.name,
        createdAt: today.home.createdAt,
        createdBy: today.home.createdBy,
        currency: today.home.currency,
        monthlyBudget: null,
      );
      final fixture = V3SpendFixture(
        scenario: V3SpendScenario.today,
        now: today.now,
        activeMonth: today.activeMonth,
        home: noBudgetHome,
        authUser: today.authUser,
        viewerProfile: today.viewerProfile,
        partnerProfile: today.partnerProfile,
        hasPartner: today.hasPartner,
        viewerAvatar: today.viewerAvatar,
        partnerAvatar: today.partnerAvatar,
        budgetRows: const <LocalBudgetMonth>[],
        expenses: today.expenses,
        subscriptions: today.subscriptions,
      );

      await _pumpSpendsShell(tester, fixture: fixture);

      expect(find.text('SPENT IN OCTOBER'), findsOneWidget);
      expect(find.text('₹38,420', findRichText: true), findsOneWidget);
      expect(find.textContaining('/₹'), findsNothing);
      expect(find.byType(V3ArcGauge), findsNothing);
      expect(find.text('WHO SPENT'), findsOneWidget);
    });
  });

  group('V3SpendsPage — interactions, stubs, scroll-to-top, flag off & a11y', () {
    testWidgets(
        'month pill opens an empty sheet that says nothing and closes in debug only',
        (tester) async {
      final fixture = V3SpendFixtures.today();

      // 1. Debug mode: opens sheet with zero Text widgets and closes cleanly.
      await _pumpSpendsShell(
        tester,
        fixture: fixture,
        child: const V3SpendsPage(isDebugBuildOverride: true),
      );

      await tester.tap(find.byKey(V3SpendsPage.monthPillKey));
      await tester.pumpAndSettle();

      final sheetFinder = find.byKey(V3SpendsPage.monthPickerDebugSheetKey);
      expect(sheetFinder, findsOneWidget);
      expect(
        find.descendant(of: sheetFinder, matching: find.byType(Text)),
        findsNothing,
      );

      await tester.tap(sheetFinder);
      await tester.pumpAndSettle();
      expect(sheetFinder, findsNothing);

      // 2. Release mode (`isDebugBuildOverride: false`): never opens empty sheet.
      await _pumpSpendsShell(
        tester,
        fixture: fixture,
        child: const V3SpendsPage(isDebugBuildOverride: false),
      );

      await tester.tap(find.byKey(V3SpendsPage.monthPillKey), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byKey(V3SpendsPage.monthPickerDebugSheetKey), findsNothing);
    });

    testWidgets(
        'Edit budget opens budget setup stub sheet and tabs switch between three 36dp chip bodies',
        (tester) async {
      final fixture = V3SpendFixtures.today();
      await _pumpSpendsShell(tester, fixture: fixture);

      // Verify all interactive controls meet >= 48x48dp hit target & chips are 36dp tall visually.
      for (final key in <Key>[
        V3SpendsPage.monthPillKey,
        V3SpendsPage.searchButtonKey,
        V3SpendsPage.editBudgetButtonKey,
        V3SpendsPage.tabChipKey(V3SpendsTab.categories),
        V3SpendsPage.tabChipKey(V3SpendsTab.daily),
        V3SpendsPage.tabChipKey(V3SpendsTab.all),
      ]) {
        final rect = tester.getRect(find.byKey(key));
        expect(rect.width, greaterThanOrEqualTo(V3Size.minTapTarget));
        expect(rect.height, greaterThanOrEqualTo(V3Size.minTapTarget));
      }

      // Visual DecoratedBox inside V3Chip is 36dp tall (Rule: chips 36 tall).
      final catChipDecorated = find.descendant(
        of: find.byKey(V3SpendsPage.tabChipKey(V3SpendsTab.categories)),
        matching: find.byType(DecoratedBox),
      );
      expect(
        tester.getSize(catChipDecorated.first).height,
        equals(V3Size.chipHeight),
      );

      // Edit budget opens stub sheet and closes via grabber.
      await tester.tap(find.byKey(V3SpendsPage.editBudgetButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3SpendsPage.budgetSetupStubSheetKey), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3SpendsPage.budgetSetupStubSheetKey), findsNothing);

      // Tabs switch between Categories body and 2 remaining stub bodies and update right count.
      expect(find.byType(V3SpendsCategoriesTab), findsOneWidget);
      expect(find.byType(V3SpendsDailyTabStub), findsNothing);
      expect(find.byType(V3SpendsAllTabStub), findsNothing);
      expect(find.text('8 categories', findRichText: true), findsOneWidget);

      await tester.tap(find.byKey(V3SpendsPage.tabChipKey(V3SpendsTab.daily)));
      await tester.pumpAndSettle();
      expect(find.byType(V3SpendsCategoriesTab), findsNothing);
      expect(find.byType(V3SpendsDailyTabStub), findsOneWidget);
      expect(find.text('Budget ₹1,613', findRichText: true), findsOneWidget);

      await tester.tap(find.byKey(V3SpendsPage.tabChipKey(V3SpendsTab.all)));
      await tester.pumpAndSettle();
      expect(find.byType(V3SpendsDailyTabStub), findsNothing);
      expect(find.byType(V3SpendsAllTabStub), findsOneWidget);
      expect(find.text('39 spends', findRichText: true), findsOneWidget);
    });

    testWidgets(
        'tapping Money tab while on Spends scrolls back to top and resets selected month (Rule 6)',
        (tester) async {
      final fixture = V3SpendFixtures.today();
      await _pumpSpendsShell(
        tester,
        fixture: fixture,
        size: const Size(393, 460),
        disableAnimations: false,
      );

      final container = ProviderScope.containerOf(
        tester.element(find.byType(V3SpendsPage)),
        listen: false,
      );
      container.read(v3SelectedSpendMonthProvider.notifier).selectMonth('2026-09');
      await tester.pumpAndSettle();
      expect(find.text('September'), findsOneWidget);

      final scrollable = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(V3SpendsPage),
          matching: find.byType(Scrollable),
        ),
      );
      scrollable.position.jumpTo(180.0);
      await tester.pump();
      expect(scrollable.position.pixels, closeTo(180.0, 0.5));

      // Re-tap Money tab -> scrolls smoothly to 0.0 and returns to October.
      await tester.tap(find.byKey(V3Nav.placeKey(V3NavPlace.money)));
      await tester.pumpAndSettle();

      expect(scrollable.position.pixels, closeTo(0.0, 0.5));
      expect(find.text('October'), findsOneWidget);
    });

    testWidgets('v3Shell flag off leaves v2 ExpensesScreen untouched',
        (tester) async {
      final fixture = V3SpendFixtures.today();
      await loadV3GoldenAssets(tester);
      tester.view
        ..physicalSize = const Size(393 * 2, 852 * 2)
        ..devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      await withClock(Clock.fixed(fixture.now), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: fixture.providerOverrides(v3ShellEnabled: false),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: CoveTheme.darkTheme,
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => const ExpensesScreen(),
                        ),
                      ),
                      child: const Text('Open v2'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AppShell), findsNothing);
        expect(find.byType(V3SpendsPage), findsNothing);

        await tester.tap(find.text('Open v2'));
        await tester.pumpAndSettle();
        expect(find.byType(ExpensesScreen), findsOneWidget);
        expect(find.byType(V3SpendsPage), findsNothing);
      });
    });

    testWidgets(
        'holds at 320dp cover width with 200% text scale and Bold Text across all states',
        (tester) async {
      for (final fixture in <V3SpendFixture>[
        _buildCalmOnTrackTodayFixture(),
        ...V3SpendFixtures.allFiveStates(),
      ]) {
        await _pumpSpendsShell(
          tester,
          fixture: fixture,
          size: CoveWidth.cover,
          textScale: 2.0,
          boldText: true,
        );
        expect(
          tester.takeException(),
          isNull,
          reason: 'Zero layout overflow/exception expected for ${fixture.scenario}',
        );
      }
    });
  });
}
