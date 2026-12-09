// V3.16d: New spend asks what it was first (change 20), the same-spend
// window of six days (change 69), over budget and discard on the new step 1.
import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';
import 'add_spend_test_helpers.dart';

LocalExpense _spend(
  String id,
  String title,
  String category,
  DateTime at, {
  double amount = 500,
}) => LocalExpense(
  id: id,
  homeId: V3SpendFixture.homeId,
  title: title,
  amount: amount,
  currency: 'INR',
  paidBy: V3SpendFixture.viewerUserId,
  splitRatio: 0.5,
  expenseDate: at,
  category: category,
  paymentMethod: 'upi',
  isTransfer: false,
  createdAt: at,
);

V3SpendFixture _at(DateTime now, {List<LocalExpense>? expenses}) {
  final b = V3SpendFixtures.today();
  return V3SpendFixture(
    scenario: b.scenario,
    now: now,
    activeMonth: b.activeMonth,
    home: b.home,
    authUser: b.authUser,
    viewerProfile: b.viewerProfile,
    partnerProfile: b.partnerProfile,
    hasPartner: b.hasPartner,
    viewerAvatar: b.viewerAvatar,
    partnerAvatar: b.partnerAvatar,
    budgetRows: b.budgetRows,
    expenses: expenses ?? b.expenses,
    subscriptions: b.subscriptions,
  );
}

Widget _host(V3SpendFixture f, Widget sheet) => ProviderScope(
  key: UniqueKey(),
  overrides: f.providerOverrides(),
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: CoveTheme.lightTheme.copyWith(scaffoldBackgroundColor: V3Colors.bg),
    home: Scaffold(
      backgroundColor: V3Colors.bg,
      body: Align(alignment: Alignment.bottomCenter, child: sheet),
    ),
  ),
);

Future<void> _type(WidgetTester tester, String name) async {
  await tester.enterText(find.byKey(V3AddSpendStep1Sheet.nameFieldKey), name);
  await tester.pump();
}

Future<void> _digits(WidgetTester tester, String raw) async {
  for (final c in raw.split('')) {
    final key = find.byKey(V3Keypad.digitKey(int.parse(c)));
    await tester.ensureVisible(key);
    await tester.tap(key);
    await tester.pump();
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadCoveFonts();
  });

  group('the five most used', () {
    const all = <String>[
      'Groceries', 'Home', 'Eating out', 'Pets', 'Health', 'Fuel', 'Travel', 'Gifts', //
    ];

    test('ordered by this month, ties keep the list order', () {
      final ranked = rankV3SpendCategories(
        categories: all,
        counts: {'fuel': 6, 'gifts': 9, 'home': 6, 'pets': 1},
      );
      expect(ranked.take(5), ['Gifts', 'Home', 'Fuel', 'Pets', 'Groceries']);
      expect(topFiveV3SpendCategories(ranked), [
        'Gifts', 'Home', 'Fuel', 'Pets', 'Groceries', //
      ]);
    });

    test('a pick outside the five takes the fifth square', () {
      final top = topFiveV3SpendCategories(all, picked: 'Travel');
      expect(top, ['Groceries', 'Home', 'Eating out', 'Pets', 'Travel']);
      expect(topFiveV3SpendCategories(all, picked: 'Home'), all.take(5));
    });

    test('counts only this month, from the spends given', () {
      final oct = DateTime(2026, 10, 5, 10);
      final counts = countV3SpendCategoryUse([
        _spend('a', 'x', 'Fuel', oct),
        _spend('b', 'y', 'Fuel • a note', oct),
        _spend('c', 'z', 'Pets', oct),
      ]);
      expect(counts['fuel'], 2);
      expect(counts['pets'], 1);
    });
  });

  group('Cove guesses the category (PROPOSED order)', () {
    const available = <String>['Groceries', 'Home', 'Eating out', 'Fuel', 'Pets'];
    final past = [
      _spend('1', 'Namdhari’s', 'Home', DateTime(2026, 10, 2, 10)),
      _spend('2', 'Namdhari’s', 'Groceries', DateTime(2026, 9, 2, 10)),
    ];

    test('1, a name used before wins over words (latest spend)', () {
      final g = guessV3SpendCategoryFromName(
        name: 'namdhari',
        expenses: past,
        available: available,
      );
      expect(g, const V3SpendCategoryGuess('Home', V3SpendCategoryGuessReason.name));
      expect(
        g!.line('Namdhari'),
        'Picked from “Namdhari” last time. Tap to change.',
      );
    });

    test('2, words it knows', () {
      final g = guessV3SpendCategoryFromName(
        name: 'Swiggy, dinner',
        expenses: past,
        available: available,
      );
      expect(g?.category, 'Eating out');
      expect(g?.reason, V3SpendCategoryGuessReason.word);
      expect(g?.line('x'), 'Picked from the name. Tap to change.');
    });

    test('3, the time of day: meals lean to Eating out, else the most used', () {
      for (final h in [12, 14, 20, 22]) {
        expect(
          timeOfDayV3SpendCategory(now: DateTime(2026, 10, 21, h, 10), ranked: available)
              ?.category,
          'Eating out',
          reason: '$h:10',
        );
      }
      final morning = timeOfDayV3SpendCategory(
        now: DateTime(2026, 10, 21, 9),
        ranked: available,
      )!;
      expect(morning.category, 'Groceries');
      expect(morning.line(''), 'Picked for this time of day. Tap to change.');
      expect(
        timeOfDayV3SpendCategory(now: DateTime(2026, 10, 21, 14, 30), ranked: available)
            ?.category,
        'Groceries',
      );
    });

    test('none: under three letters, nothing known, or not in the list', () {
      for (final name in ['', 'Sw', 'Qwerty']) {
        expect(
          guessV3SpendCategoryFromName(name: name, expenses: past, available: available),
          isNull,
          reason: name,
        );
      }
      expect(
        guessV3SpendCategoryFromName(
          name: 'Flight',
          expenses: past,
          available: available,
        ),
        isNull,
      );
      expect(timeOfDayV3SpendCategory(now: DateTime(2026), ranked: const []), isNull);
    });
  });

  group('step 1', () {
    testWidgets('the guess follows the name until a square is tapped', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final f = V3SpendFixtures.today(); // 6:30 PM: not a meal time
      final semantics = tester.ensureSemantics();
      await withClock(Clock.fixed(f.now), () async {
        await tester.pumpWidget(_host(f, const V3AddSpendStep1Sheet()));
        await tester.pumpAndSettle();

        expect(find.text('WHAT WAS IT?'), findsOneWidget);
        expect(find.text('CATEGORY'), findsOneWidget);
        expect(find.byKey(V3AddSpendStep1Sheet.moreTileKey), findsOneWidget);
        expect(find.text('Picked for this time of day. Tap to change.'), findsOneWidget);

        await _type(tester, 'Petrol');
        expect(find.text('Picked from “Petrol” last time. Tap to change.'), findsOneWidget);
        expect(isSpendCategoryPicked(tester, 'Fuel'), isTrue);
        expect(find.bySemanticsLabel('Category, Fuel, suggested'), findsOneWidget);

        await _type(tester, 'Zomato');
        expect(find.text('Picked from the name. Tap to change.'), findsOneWidget);
        expect(isSpendCategoryPicked(tester, 'Eating out'), isTrue);

        await pickSpendCategory(tester, 'Home');
        expect(find.byKey(V3AddSpendStep1Sheet.guessLineKey), findsNothing);
        await _type(tester, 'Petrol');
        expect(isSpendCategoryPicked(tester, 'Home'), isTrue);
        expect(find.bySemanticsLabel('Category, Home'), findsOneWidget);
      });
      semantics.dispose();
    });

    testWidgets('Next carries the name and the category', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final f = V3SpendFixtures.today();
      V3SpendStep1Draft? draft;
      await withClock(Clock.fixed(f.now), () async {
        await tester.pumpWidget(
          _host(f, V3AddSpendStep1Sheet(onNext: (d) => draft = d)),
        );
        await tester.pumpAndSettle();
        await _type(tester, 'Blinkit, milk');
        await _digits(tester, '842');
        await tester.ensureVisible(find.byKey(V3AddSpendStep1Sheet.nextButtonKey));
        await tester.tap(find.byKey(V3AddSpendStep1Sheet.nextButtonKey));
        await tester.pump();
      });
      expect(draft?.name, 'Blinkit, milk');
      expect(draft?.category, 'Groceries');
      expect(draft?.amount, 842);
    });

    testWidgets('the guessed category drives the over-budget note', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      // 9:35 PM, before Toit was logged: dinner time guesses Eating out, at
      // ₹3,730 of its ₹4,000 budget (692:17156).
      final b = V3SpendFixtures.today();
      final f = _at(
        DateTime(2026, 10, 20, 21, 35),
        expenses: b.expenses.where((e) => e.id != 's35').toList(),
      );
      await withClock(Clock.fixed(f.now), () async {
        await tester.pumpWidget(_host(f, const V3AddSpendStep1Sheet()));
        await tester.pumpAndSettle();
        expect(isSpendCategoryPicked(tester, 'Eating out'), isTrue);
        await _digits(tester, '620');
        expect(
          find.textContaining('This takes Eating out ₹350 over its ₹4,000 budget.', findRichText: true),
          findsOneWidget,
        );
        // A month over (692:17093): ₹12,420 on Gifts.
        await pickSpendCategory(tester, 'Gifts');
        await tester.ensureVisible(find.byKey(V3Keypad.backspaceKey));
        await tester.longPress(find.byKey(V3Keypad.backspaceKey));
        await tester.pump();
        await _digits(tester, '12420');
        expect(find.byKey(V3AddSpendStep1Sheet.liveNoteKey), findsOneWidget);
        expect(
          find.textContaining('over budget.', findRichText: true),
          findsOneWidget,
        );
      });
    });

    testWidgets('closing with a name typed asks Discard this?', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final f = V3SpendFixtures.today();
      var closed = 0;
      await withClock(Clock.fixed(f.now), () async {
        await tester.pumpWidget(
          _host(f, V3AddSpendStep1Sheet(onClose: () => closed++)),
        );
        await tester.pumpAndSettle();
        await _type(tester, 'Toit');
        await tester.tap(find.byKey(const ValueKey('v3_sheet_grabber')));
        await tester.pumpAndSettle();
        expect(find.text('DISCARD THIS?'), findsOneWidget);
        await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
        await tester.pumpAndSettle();
      });
      expect(closed, 1);
    });
  });

  group('200 percent on 320 x 568', () {
    testWidgets('no category name is cut, on step 1 and More', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final f = V3SpendFixtures.today();
      void noWordCut(String label) {
        final p = tester.renderObject<RenderParagraph>(
          find.descendant(
            of: find.byType(V3SpendCategoryTile),
            matching: find.text(label),
          ).first,
        );
        expect(
          p.getMinIntrinsicWidth(double.infinity),
          lessThanOrEqualTo(p.size.width + 0.5),
          reason: label,
        );
      }

      await withClock(Clock.fixed(f.now), () async {
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 568),
              textScaler: TextScaler.linear(2.0),
            ),
            child: _host(f, const V3AddSpendStep1Sheet()),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        for (final l in ['Groceries', 'Eating out', 'Home', 'Fuel', 'Pets']) {
          noWordCut(l);
        }
        await tester.ensureVisible(find.byKey(V3AddSpendStep1Sheet.moreTileKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3AddSpendStep1Sheet.moreTileKey));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        noWordCut('Groceries');
        noWordCut('Eating out');
      });
    });
  });

  group('More: every category', () {
    testWidgets('two wide, counts this month, picking returns it', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final f = V3SpendFixtures.today();
      await withClock(Clock.fixed(f.now), () async {
        await tester.pumpWidget(_host(f, const V3AddSpendStep1Sheet()));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(V3AddSpendStep1Sheet.moreTileKey));
        await tester.tap(find.byKey(V3AddSpendStep1Sheet.moreTileKey));
        await tester.pumpAndSettle();

        expect(find.text('Pick one'), findsOneWidget);
        expect(find.text('The number is how many times you used it this month.'), findsOneWidget);
        final travel = tester.widget<V3SpendCategoryTile>(
          find.byKey(V3SpendCategoryMoreSheet.tileKey('Travel')),
        );
        expect(travel.count, 1); // Flight tickets to Chennai, 7 Oct
        final groceries = tester.widget<V3SpendCategoryTile>(
          find.byKey(V3SpendCategoryMoreSheet.tileKey('Groceries')),
        );
        expect(groceries.count, 10);
        expect(
          tester.getTopLeft(find.byKey(V3SpendCategoryMoreSheet.tileKey('Home'))).dy,
          tester.getTopLeft(find.byKey(V3SpendCategoryMoreSheet.tileKey('Groceries'))).dy,
          reason: 'two to a row',
        );

        await tester.tap(find.byKey(V3SpendCategoryMoreSheet.tileKey('Travel')));
        await tester.pumpAndSettle();
        expect(find.byType(V3SpendCategoryMoreSheet), findsNothing);
        expect(isSpendCategoryPicked(tester, 'Travel'), isTrue);
        expect(find.byKey(V3AddSpendStep1Sheet.guessLineKey), findsNothing);
      });
    });

    testWidgets('+ New opens the New category form', (tester) async {
      await loadV3GoldenAssets(tester);
      final f = V3SpendFixtures.today();
      var opened = 0;
      await withClock(Clock.fixed(f.now), () async {
        await tester.pumpWidget(
          _host(
            f,
            V3SpendCategoryMoreSheet(
              openNewCategory: (_) async => opened++,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('+ New'), findsOneWidget);
        await tester.tap(find.byKey(V3SpendCategoryMoreSheet.newTileKey));
        await tester.pumpAndSettle();
      });
      expect(opened, 1);

      // The real one is the Categories form.
      await withClock(Clock.fixed(f.now), () async {
        await tester.pumpWidget(_host(f, const V3SpendCategoryMoreSheet()));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(V3SpendCategoryMoreSheet.newTileKey));
        await tester.tap(find.byKey(V3SpendCategoryMoreSheet.newTileKey));
        await tester.pumpAndSettle();
        expect(find.text(V3CategoryCopy.newTitle), findsOneWidget);
      });
    });
  });

  group('step 2 leads with the name', () {
    testWidgets('title, line and a real note row', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final f = V3SpendFixtures.today();
      await withClock(Clock.fixed(f.now), () async {
        await tester.pumpWidget(
          _host(
            f,
            const V3AddSpendStep2Sheet(
              step1Draft: V3SpendStep1Draft(
                rawAmount: '842',
                amount: 842,
                category: 'Groceries',
                name: 'Namdhari’s',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Namdhari’s'), findsOneWidget);
        expect(find.text('₹842 · Groceries', findRichText: true), findsOneWidget);
        expect(find.text('Anything to remember'), findsOneWidget);
        expect(find.text('₹842 on Groceries', findRichText: true), findsNothing);

        await tester.tap(find.byKey(V3AddSpendStep2Sheet.noteRowKey));
        await tester.pumpAndSettle();
        expect(find.text('Add a note'), findsOneWidget);
        expect(find.text('RECENT'), findsNothing);
        await tester.enterText(find.byKey(V3SpendNoteSheet.textFieldKey), 'For Diwali');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(find.text('For Diwali'), findsOneWidget);
        expect(find.text('Namdhari’s'), findsOneWidget);
      });
    });
  });

  group('same spend, six days either side (change 69)', () {
    final day = DateTime(2026, 10, 21, 18, 30);
    final first = _spend('a', 'Namdhari’s', 'Groceries', DateTime(2026, 10, 15, 10), amount: 842);

    LocalExpense? check(DateTime on, {double amount = 842, String title = "Namdhari's"}) =>
        detectSameSpend(title: title, amount: amount, expenses: [first], now: on);

    test('day 6 matches, day 7 does not, both ways', () {
      expect(kV3SameSpendWindowDays, 6);
      expect(check(day)?.id, 'a'); // 6 days after
      expect(check(DateTime(2026, 10, 22, 9)), isNull); // 7 after
      expect(check(DateTime(2026, 10, 9, 9))?.id, 'a'); // 6 before
      expect(check(DateTime(2026, 10, 8, 23)), isNull); // 7 before
    });

    test('the same name and the same amount, both', () {
      expect(check(day, amount: 843), isNull);
      expect(check(day, title: 'Namdhari'), isNull);
    });

    test('the heading says when', () {
      final now = DateTime(2026, 10, 21, 18, 30);
      expect(sameSpendWhenWords(DateTime(2026, 10, 21, 9), now: now), 'today');
      expect(sameSpendWhenWords(DateTime(2026, 10, 20, 23), now: now), 'yesterday');
      expect(sameSpendWhenWords(DateTime(2026, 10, 15, 10), now: now), 'on Thu 15 Oct');
    });
  });
}
