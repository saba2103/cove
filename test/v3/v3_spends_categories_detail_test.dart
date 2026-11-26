import 'package:cove/features/subscriptions/subscriptions_screen.dart';
import 'package:cove/sync/db/app_database.dart';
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

Future<void> _pumpSpendsApp(
  WidgetTester tester, {
  required V3SpendFixture fixture,
  List<Override> extraOverrides = const <Override>[],
  Size size = const Size(393, 852),
  double textScale = 1.0,
  bool boldText = false,
  bool disableAnimations = true,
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

  group('V3.2g — Categories tab, Biggest spends & Bills foot block', () {
    testWidgets(
        '1. Today renders stacked bar, 8 category rows (left, over in burnt, no-budget count only), Biggest spends, and Bills foot block',
        (tester) async {
      final fixture = V3SpendFixtures.today();
      await _pumpSpendsApp(
        tester,
        fixture: fixture,
        size: const Size(393, 2200),
      );

      expect(find.byKey(V3SpendsCategoriesTab.stackedBarKey), findsOneWidget);
      expect(find.byType(V3CategorySpendRowTile), findsNWidgets(8));

      // Unbudgeted category shows count only ("1 spend").
      expect(find.text('Travel'), findsOneWidget);
      expect(find.text('₹9,200', findRichText: true), findsNWidgets(2)); // Travel + Biggest #01
      expect(find.text('24%'), findsOneWidget);
      expect(find.text('1 spend', findRichText: true), findsNWidgets(3)); // Travel, Health, Gifts

      // Within-budget category shows "<n> spends · ₹left left of ₹budget".
      expect(find.text('Groceries'), findsOneWidget);
      expect(
        find.text('10 spends · ₹3,370 left of ₹12,000', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('22%'), findsOneWidget);

      // Over-budget category shows "<n> spends · ₹over over ₹budget" with burnt over span.
      expect(find.text('Eating out'), findsOneWidget);
      expect(
        find.text('9 spends · ₹350 over ₹4,000', findRichText: true),
        findsOneWidget,
      );
      final eatingOutRow = find.byKey(V3SpendsCategoriesTab.rowKey('Eating out'));
      final richTexts = tester.widgetList<Text>(
        find.descendant(of: eatingOutRow, matching: find.byType(Text)),
      );
      final hasBurntSpan = richTexts.any((t) {
        final span = t.textSpan;
        if (span is! TextSpan || span.children == null) return false;
        return span.children!.any(
          (c) => c is TextSpan && c.style?.color == V3Colors.burnt,
        );
      });
      expect(hasBurntSpan, isTrue);

      // Biggest spends block: 01, 02, 03 + "43% of all spends" + "See all".
      expect(find.text('Biggest spends'), findsOneWidget);
      expect(find.text('43% of all spends', findRichText: true), findsOneWidget);
      expect(find.text('01'), findsOneWidget);
      expect(find.text('02'), findsOneWidget);
      expect(find.text('03'), findsOneWidget);
      expect(find.text('Flight tickets to Chennai'), findsOneWidget);
      expect(find.text('Dentist, both of us'), findsOneWidget);
      expect(find.text('Monthly stock-up'), findsOneWidget);
      expect(find.byKey(V3BiggestSpendsSection.seeAllButtonKey), findsOneWidget);

      // Bills foot block: "Bills", "₹1,45,907" + "a month", "21 of 22 paid",
      // "₹3,600 to go", "Car insurance" ("Tomorrow · Insurance"), "All bills".
      expect(find.text('Bills'), findsOneWidget);
      expect(find.text('₹1,45,907', findRichText: true), findsOneWidget);
      expect(find.text('a month'), findsOneWidget);
      expect(find.text('21 of 22 paid', findRichText: true), findsOneWidget);
      expect(find.text('₹3,600 to go', findRichText: true), findsOneWidget);
      expect(find.text('Car insurance'), findsOneWidget);
      expect(find.text('Tomorrow · Insurance', findRichText: true), findsOneWidget);
      final nextBillRow = find.byKey(V3SpendsBillsSection.nextBillRowKey);
      final nextBillTexts = tester.widgetList<Text>(
        find.descendant(of: nextBillRow, matching: find.byType(Text)),
      );
      final hasBurntTomorrow = nextBillTexts.any((t) {
        final span = t.textSpan;
        if (span is! TextSpan || span.children == null) return false;
        return span.children!.any(
          (c) => c is TextSpan && c.style?.color == V3Colors.burnt,
        );
      });
      expect(hasBurntTomorrow, isTrue);
      expect(find.byKey(V3SpendsBillsSection.allBillsButtonKey), findsOneWidget);
    });

    testWidgets(
        '2. Categories outside the eight appear after the eight, join the stacked bar, and sum shares to 100%',
        (tester) async {
      final base = V3SpendFixtures.today();
      final extraExpenses = <LocalExpense>[
        ...base.expenses,
        LocalExpense(
          id: 'legacy_shop_1',
          homeId: V3SpendFixture.homeId,
          title: 'Sneakers',
          amount: 4200,
          currency: 'INR',
          paidBy: V3SpendFixture.viewerUserId,
          splitRatio: 0.5,
          expenseDate: DateTime(2026, 10, 19, 14, 0),
          category: 'Shopping',
          paymentMethod: 'Card',
          isTransfer: false,
          createdAt: DateTime(2026, 10, 19, 14, 0),
        ),
        LocalExpense(
          id: 'custom_misc_1',
          homeId: V3SpendFixture.homeId,
          title: 'Stationery',
          amount: 900,
          currency: 'INR',
          paidBy: V3SpendFixture.partnerUserId,
          splitRatio: 0.5,
          expenseDate: DateTime(2026, 10, 18, 11, 0),
          category: 'Stationery',
          paymentMethod: 'UPI',
          isTransfer: false,
          createdAt: DateTime(2026, 10, 18, 11, 0),
        ),
      ];
      final fixture = V3SpendFixture(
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
        expenses: extraExpenses,
        subscriptions: base.subscriptions,
      );

      await _pumpSpendsApp(
        tester,
        fixture: fixture,
        size: const Size(393, 2400),
      );

      expect(find.text('10 categories', findRichText: true), findsOneWidget);
      final tiles = tester
          .widgetList<V3CategorySpendRowTile>(
            find.byType(V3CategorySpendRowTile),
          )
          .toList();
      expect(tiles.length, 10);
      // First 8 are the canonical v3 categories; rows 9 & 10 are outside the 8.
      expect(tiles.take(8).every((t) => t.row.category != null), isTrue);
      expect(tiles[8].row.label, 'Shopping');
      expect(tiles[9].row.label, 'Stationery');
      expect(tiles[9].row.markColor, V3Colors.midMark);
      expect(
        tiles.fold<int>(0, (sum, t) => sum + t.row.sharePercent),
        equals(100),
      );
    });

    testWidgets(
        '3. "See all" on Biggest spends opens All tab filtered to nothing and sorted by amount descending',
        (tester) async {
      final fixture = V3SpendFixtures.today();
      await _pumpSpendsApp(
        tester,
        fixture: fixture,
        size: const Size(393, 2200),
      );

      await tester.tap(find.byKey(V3BiggestSpendsSection.seeAllButtonKey));
      await tester.pumpAndSettle();

      expect(find.byType(V3SpendsAmountSortedList), findsOneWidget);
      expect(find.text('39 spends', findRichText: true), findsOneWidget);

      // Verify first row in All is the largest spend (Flight tickets to Chennai ₹9,200)
      // and precedes Dentist (₹4,480) vertically.
      final listFinder = find.byKey(V3SpendsAmountSortedList.listKey);
      final flightY = tester
          .getTopLeft(
            find.descendant(
              of: listFinder,
              matching: find.text('Flight tickets to Chennai'),
            ),
          )
          .dy;
      final dentistY = tester
          .getTopLeft(
            find.descendant(
              of: listFinder,
              matching: find.text('Dentist, both of us'),
            ),
          )
          .dy;
      expect(flightY, lessThan(dentistY));
    });

    testWidgets(
        '4. Over budget shows "All paid" in Bills foot block, and "All bills" navigates to SubscriptionsScreen',
        (tester) async {
      final fixture = V3SpendFixtures.overBudget();
      await _pumpSpendsApp(
        tester,
        fixture: fixture,
        size: const Size(393, 2200),
        home: const V3SpendsPage(hasBottomNav: false),
      );

      expect(find.text('22 of 22 paid', findRichText: true), findsOneWidget);
      expect(find.text('All paid'), findsOneWidget);
      expect(find.byKey(V3SpendsBillsSection.nextBillRowKey), findsNothing);

      await tester.tap(find.byKey(V3SpendsBillsSection.allBillsButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(SubscriptionsScreen), findsOneWidget);
    });

    testWidgets(
        '5. Empty Categories tab (Month end 1 Nov) shows "No spends yet this month." and hides Biggest spends',
        (tester) async {
      final fixture = V3SpendFixtures.monthEnd();
      await _pumpSpendsApp(tester, fixture: fixture);

      expect(find.byKey(V3SpendsCategoriesTab.emptyStateKey), findsOneWidget);
      expect(find.text('No spends yet this month.'), findsOneWidget);
      expect(find.byKey(V3SpendsCategoriesTab.stackedBarKey), findsNothing);
      expect(find.byKey(V3BiggestSpendsSection.sectionKey), findsNothing);
    });
  });

  group('V3.2g — Category detail page (486:13978)', () {
    testWidgets(
        '1. Tapping Eating out opens Category detail with hero, small bar, burnt caption, vs-Sep card, collapsible groups, Back, system Back & swipe-back',
        (tester) async {
      final fixture = V3SpendFixtures.today();
      await _pumpSpendsApp(
        tester,
        fixture: fixture,
        size: const Size(393, 1200),
        disableAnimations: false,
      );

      // Tap "Eating out" row -> pushes V3SpendCategoryDetailPage.
      await tester.tap(find.byKey(V3SpendsCategoriesTab.rowKey('Eating out')));
      await tester.pumpAndSettle();

      expect(find.byType(V3SpendCategoryDetailPage), findsOneWidget);
      expect(find.text('Eating out'), findsOneWidget);
      expect(find.text('9 spends', findRichText: true), findsOneWidget);
      expect(find.text('SPENT IN OCTOBER'), findsOneWidget);
      expect(find.text('₹4,350', findRichText: true), findsOneWidget);
      expect(find.text('BUDGET'), findsOneWidget);
      expect(find.text('₹4,000', findRichText: true), findsOneWidget);
      expect(
        find.byKey(V3SpendCategoryDetailPage.smallBarKey),
        findsOneWidget,
      );
      expect(
        find.text('₹350 over budget · 10 days to go', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text('₹1,230 more than September', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text('Raise the budget, or keep the rest of October light.'),
        findsOneWidget,
      );

      // Rule 1: at most ONE primary burnt V3Button on Category detail.
      final primaryButtons = tester
          .widgetList<V3Button>(find.byType(V3Button))
          .where((b) => b.variant == V3ButtonVariant.primary)
          .toList();
      expect(primaryButtons.length, 1);
      expect(primaryButtons.single.label, 'Edit budget');

      // Person sections: You · 4 (₹1,830) and Ancy · 5 (₹2,520).
      expect(find.text('You · 4', findRichText: true), findsOneWidget);
      expect(find.text('₹1,830', findRichText: true), findsOneWidget);
      expect(find.text('Toit'), findsOneWidget);
      expect(find.text('Ancy · 5', findRichText: true), findsOneWidget);
      expect(find.text('₹2,520', findRichText: true), findsOneWidget);
      expect(find.text('Momos'), findsOneWidget);

      // Collapse and re-expand "You · 4".
      await tester.tap(
        find.byKey(V3SpendCategoryDetailPage.personHeaderKey('viewer')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Toit'), findsNothing);

      await tester.tap(
        find.byKey(V3SpendCategoryDetailPage.personHeaderKey('viewer')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Toit'), findsOneWidget);

      // 1a. "<" Back button pops back to Spends.
      await tester.tap(find.byKey(V3SpendCategoryDetailPage.backButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3SpendCategoryDetailPage), findsNothing);
      expect(find.byType(V3SpendsPage), findsOneWidget);

      // 1b. Re-open and test Android/system Back (`handlePopRoute`).
      await tester.tap(find.byKey(V3SpendsCategoriesTab.rowKey('Eating out')));
      await tester.pumpAndSettle();
      expect(find.byType(V3SpendCategoryDetailPage), findsOneWidget);
      final popped = await tester.binding.handlePopRoute();
      expect(popped, isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(V3SpendCategoryDetailPage), findsNothing);

      // 1c. Re-open and test horizontal left-edge swipe-back (`CupertinoPageRoute`).
      await tester.tap(find.byKey(V3SpendsCategoriesTab.rowKey('Eating out')));
      await tester.pumpAndSettle();
      expect(find.byType(V3SpendCategoryDetailPage), findsOneWidget);

      await tester.flingFrom(
        const Offset(6, 400),
        const Offset(340, 0),
        1200,
      );
      await tester.pumpAndSettle();
      expect(find.byType(V3SpendCategoryDetailPage), findsNothing);
      expect(find.byType(V3SpendsPage), findsOneWidget);
    });

    testWidgets(
        '2. Category with no budget (Travel) hides small bar & BUDGET and shows "Set a budget for Travel"',
        (tester) async {
      final fixture = V3SpendFixtures.today();
      await _pumpSpendsApp(
        tester,
        fixture: fixture,
        home: const V3SpendCategoryDetailPage(categoryLabel: 'Travel'),
      );

      expect(find.text('Travel'), findsOneWidget);
      expect(find.text('1 spend', findRichText: true), findsOneWidget);
      // Hero (₹9,200) + "You · 1" subtotal (₹9,200) + Flight tickets row (₹9,200).
      expect(find.text('₹9,200', findRichText: true), findsNWidgets(3));
      expect(find.text('BUDGET'), findsNothing);
      expect(
        find.byKey(V3SpendCategoryDetailPage.smallBarKey),
        findsNothing,
      );
      expect(
        find.byKey(V3SpendCategoryDetailPage.setBudgetButtonKey),
        findsOneWidget,
      );
      expect(find.text('Set a budget for Travel'), findsOneWidget);
    });

    testWidgets(
        '3. Category detail holds at 320dp cover width with 200% text scale and Bold Text',
        (tester) async {
      final fixture = V3SpendFixtures.today();
      for (final category in <String>['Eating out', 'Groceries', 'Travel']) {
        await _pumpSpendsApp(
          tester,
          fixture: fixture,
          size: CoveWidth.cover,
          textScale: 2.0,
          boldText: true,
          home: V3SpendCategoryDetailPage(categoryLabel: category),
        );
        expect(tester.takeException(), isNull);
      }
    });
  });
}
