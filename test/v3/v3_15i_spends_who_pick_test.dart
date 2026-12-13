import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:flutter/material.dart';
import 'dart:ui' show Tristate;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

/// V3.15i (change 43): the Who spent cards pick whose spends show below.
///
/// Rule for spends saved as Both: a spend counts as the person in its
/// `paidBy` ([isSpendPaidByViewer], the Who spent cards' own rule, the same
/// reading as V3.15a's step 2 for a real id). Add a spend writes the logger's
/// id for Both, so a Both spend counts as whoever logged it, on both phones.

const _saba = V3SpendFixture.viewerUserId;
const _ancy = V3SpendFixture.partnerUserId;

/// The same household seen from Ancy's phone.
V3SpendFixture _ancyPhone(V3SpendFixture f) => V3SpendFixture(
      scenario: f.scenario,
      now: f.now,
      activeMonth: f.activeMonth,
      home: f.home,
      authUser: const CoveUser(
        id: _ancy,
        email: 'ancy@cove.local',
        displayName: 'Ancy',
      ),
      viewerProfile: const UserProfileState(
        displayName: 'Ancy',
        email: 'ancy@cove.local',
      ),
      partnerProfile:
          const PartnerProfileState(displayName: 'Saba', userId: _saba),
      viewerAvatar: f.partnerAvatar!,
      partnerAvatar: f.viewerAvatar,
      budgetRows: f.budgetRows,
      expenses: f.expenses,
      subscriptions: f.subscriptions,
    );

ProviderContainer _container(V3SpendFixture f, {List<Override> extra = const []}) {
  final c = ProviderContainer(overrides: [...f.providerOverrides(), ...extra]);
  addTearDown(c.dispose);
  c.listen(v3SpendsWhoPickProvider, (_, _) {});
  return c;
}

Set<String> _ids(Iterable<LocalExpense> xs) => {for (final e in xs) e.id};

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await loadCoveFonts();
  });

  group('providers', () {
    final fixture = V3SpendFixtures.today();
    final oct = fixture.expenses.where((e) => e.expenseDate.month == 10);
    final sabaIds = {for (final e in oct) if (e.paidBy == _saba) e.id};
    final ancyIds = {for (final e in oct) if (e.paidBy == _ancy) e.id};

    for (final pick in V3SpendsWhoPick.values) {
      test('picking $pick filters Categories, Daily, All and Biggest', () {
        final c = _container(fixture);
        final heroBefore = c.read(v3ActiveMonthSpendTotalsProvider);
        final whoBefore = c.read(v3ActiveWhoSpentProvider);
        final billsBefore = c.read(v3ActiveSpendsBillsFootProvider);
        c.read(v3SpendsWhoPickProvider.notifier).toggle(pick);
        final want = pick == V3SpendsWhoPick.viewer ? sabaIds : ancyIds;
        final total = fixture.expenses
            .where((e) => want.contains(e.id))
            .fold<double>(0, (s, e) => s + e.amount);

        expect(_ids(c.read(v3ActivePickedMonthSpendsProvider)), want);
        // V3.21b: rows list every Both spend too (every fixture spend is
        // Both), at the picked person's half.
        final rowsWant = sabaIds.union(ancyIds);
        expect(_ids(c.read(v3FilteredAllTabSpendsProvider)), rowsWant);
        expect(
          _ids(c.read(v3ActiveDaySpendGroupsProvider).expand((g) => g.spends)),
          rowsWant,
        );
        final rows = c.read(v3ActiveCategorySpendRowsProvider);
        expect(rows.fold<double>(0, (s, r) => s + r.total), closeTo(total, .01));
        expect(rows.every((r) => !r.hasBudget && r.left == null), isTrue);
        // V3.21c: Daily adds up the parts the rows show (each Both spend at
        // the picked person's half), so a bar equals its Day sheet.
        final lens = c.read(v3SpendsPickLensProvider);
        final parts = c
            .read(v3PickedMonthRowSpendsProvider)
            .fold<double>(0, (s, e) => s + lens.amountOf(e));
        final days = c.read(v3ActiveDailySpendSeriesProvider).days;
        expect(days.fold<double>(0, (s, d) => s + d.dayTotal), closeTo(parts, .01));
        final biggest = c.read(v3ActiveBiggestSpendsProvider);
        expect(_ids(biggest.allByAmount), rowsWant);

        // The hero, the Who spent cards and Bills stay for both.
        expect(c.read(v3ActiveMonthSpendTotalsProvider), heroBefore);
        expect(c.read(v3ActiveWhoSpentProvider), whoBefore);
        expect(c.read(v3ActiveSpendsBillsFootProvider), billsBefore);
      });
    }

    test('Ancy picked matches the frame: ₹16,860 and Groceries ₹5,290', () {
      final c = _container(fixture);
      c.read(v3SpendsWhoPickProvider.notifier).toggle(V3SpendsWhoPick.partner);
      final rows = c.read(v3ActiveCategorySpendRowsProvider);
      expect(rows.fold<double>(0, (s, r) => s + r.total), 16860);
      expect(rows.first.label, 'Groceries');
      expect(rows.first.total, 5290);
      expect(rows.first.spendCount, 7);
    });

    test('without a pick, categories keep their budget left', () {
      final c = _container(fixture);
      expect(c.read(v3ActiveCategorySpendRowsProvider).any((r) => r.hasBudget),
          isTrue);
    });

    test('tapping the picked card again clears it', () {
      final c = _container(fixture);
      final n = c.read(v3SpendsWhoPickProvider.notifier);
      n.toggle(V3SpendsWhoPick.partner);
      n.toggle(V3SpendsWhoPick.viewer);
      expect(c.read(v3SpendsWhoPickProvider), V3SpendsWhoPick.viewer);
      n.toggle(V3SpendsWhoPick.viewer);
      expect(c.read(v3SpendsWhoPickProvider), isNull);
      expect(_ids(c.read(v3ActivePickedMonthSpendsProvider)),
          _ids(fixture.expenses.where((e) => e.expenseDate.month == 10)));
    });

    test('changing month clears the pick', () {
      final c = _container(fixture);
      c.read(v3SpendsWhoPickProvider.notifier).toggle(V3SpendsWhoPick.partner);
      c.read(v3SelectedSpendMonthProvider.notifier).selectMonth('2026-09');
      expect(c.read(v3SpendsWhoPickProvider), isNull);
    });

    test("the other person's phone is unaffected, and reads the same people",
        () {
      final saba = _container(fixture);
      final ancy = _container(_ancyPhone(fixture));
      saba.read(v3SpendsWhoPickProvider.notifier).toggle(V3SpendsWhoPick.partner);
      expect(ancy.read(v3SpendsWhoPickProvider), isNull);
      expect(_ids(ancy.read(v3ActivePickedMonthSpendsProvider)),
          sabaIds.union(ancyIds));
      // Ancy's own card on her phone is the same spends as Ancy's card on Saba's.
      ancy.read(v3SpendsWhoPickProvider.notifier).toggle(V3SpendsWhoPick.viewer);
      expect(_ids(ancy.read(v3ActivePickedMonthSpendsProvider)), ancyIds);
    });

    test('a spend saved as Both counts as whoever logged it (paidBy)', () {
      final both = LocalExpense(
        id: 'both1',
        homeId: V3SpendFixture.homeId,
        title: 'Dinner',
        amount: 1000,
        currency: 'INR',
        paidBy: _ancy,
        splitRatio: 0.5,
        expenseDate: DateTime(2026, 10, 20, 20),
        category: 'Eating out',
        paymentMethod: 'upi',
        isTransfer: false,
        createdAt: DateTime(2026, 10, 20, 20),
      );
      expect(
        filterSpendsByWhoPick([both],
            pick: V3SpendsWhoPick.partner, currentUserId: _saba),
        [both],
      );
      expect(
        filterSpendsByWhoPick([both],
            pick: V3SpendsWhoPick.viewer, currentUserId: _ancy),
        [both],
      );
      expect(
        filterSpendsByWhoPick([both],
            pick: V3SpendsWhoPick.viewer, currentUserId: _saba),
        isEmpty,
      );
    });
  });

  group('page', () {
    Future<void> pump(WidgetTester tester, {Size size = const Size(393, 852),
        double textScale = 1.0}) async {
      final fixture = V3SpendFixtures.today();
      await loadV3GoldenAssets(tester);
      tester.view
        ..physicalSize = size * 2
        ..devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
      await withClock(Clock.fixed(fixture.now), () async {
        await tester.pumpWidget(ProviderScope(
          overrides: fixture.providerOverrides(),
          child: MaterialApp(
            theme: buildV3GoldenTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                size: size,
                textScaler: TextScaler.linear(textScale),
                disableAnimations: true,
              ),
              child: child!,
            ),
            home: const V3SpendsPage(),
          ),
        ));
        await tester.pumpAndSettle();
      });
    }

    testWidgets('tap Ancy: line, toggle semantics, Biggest header; tap again',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester);
      expect(find.byKey(V3SpendsPage.whoSpentNoteKey), findsNothing);

      await tester.tap(find.byKey(V3SpendsPage.whoSpentPartnerCardKey));
      await tester.pumpAndSettle();
      expect(
        find.text('Showing Ancy’s spends below. Tap the card again for both.'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Ancy, ₹16,860, 44 percent, showing'),
          findsOneWidget);
      expect(find.bySemanticsLabel('You, ₹21,560, 56 percent, not showing'),
          findsOneWidget);
      final node = tester.getSemantics(find.bySemanticsLabel(
          'Ancy, ₹16,860, 44 percent, showing'));
      expect(node.flagsCollection.isButton, isTrue);
      expect(node.flagsCollection.isToggled, Tristate.isTrue);
      // Hero stays for both.
      expect(find.text('₹38,420', findRichText: true), findsOneWidget);
      await tester.scrollUntilVisible(
          find.byKey(V3BiggestSpendsSection.sectionKey), 300);
      expect(find.textContaining('of Ancy’s spends', findRichText: true),
          findsOneWidget);

      await tester.ensureVisible(
          find.byKey(V3SpendsPage.whoSpentPartnerCardKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3SpendsPage.whoSpentPartnerCardKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3SpendsPage.whoSpentNoteKey), findsNothing);
      handle.dispose();
    });

    testWidgets('tap your own card: "Showing your spends below."',
        (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(V3SpendsPage.whoSpentYouCardKey));
      await tester.pumpAndSettle();
      expect(
        find.text('Showing your spends below. Tap the card again for both.'),
        findsOneWidget,
      );
    });

    testWidgets('200 percent on 320 x 568 lays out with a pick',
        (tester) async {
      await pump(tester, size: const Size(320, 568), textScale: 2.0);
      await tester.ensureVisible(
          find.byKey(V3SpendsPage.whoSpentPartnerCardKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3SpendsPage.whoSpentPartnerCardKey));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(V3SpendsPage.whoSpentNoteKey), findsOneWidget);
    });
  });
}
