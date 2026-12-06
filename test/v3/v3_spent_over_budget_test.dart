// V3.12f: a Spent widget over budget reads as an error (change 01).
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/charts/v3_spent_over_track.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/spends/budget_months.dart';
import 'package:cove/v3/spends/spend_providers.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';

class _FixedWarnAt extends V3BudgetWarnAtPercentNotifier {
  @override
  int build() => 80;
}

LocalExpense _spend(String id, double amount, DateTime date, {String? category}) {
  return LocalExpense(
    id: id,
    homeId: 'home_spent',
    title: id,
    amount: amount,
    currency: 'INR',
    paidBy: 'u1',
    splitRatio: 0.5,
    expenseDate: date,
    category: category ?? 'Groceries',
    paymentMethod: 'upi',
    isTransfer: false,
    createdAt: date,
  );
}

Future<V3SpentWidgetData> _readSpent(DateTime now, List<LocalExpense> expenses) async {
  final container = ProviderContainer(
    overrides: [
      homeClockNowProvider.overrideWithValue(now),
      activeHomeExpensesProvider.overrideWith((ref) => Stream.value(expenses)),
      v3BudgetForMonthProvider.overrideWith(
        (ref, month) => MonthBudget(
          month: month,
          source: BudgetMonthSource.exactMonth,
          sourceMonth: month,
          total: 50000,
        ),
      ),
      v3BudgetWarnAtPercentProvider.overrideWith(_FixedWarnAt.new),
    ],
  );
  addTearDown(container.dispose);
  final sub = container.listen(activeHomeExpensesProvider, (_, _) {});
  addTearDown(sub.close);
  await container.read(activeHomeExpensesProvider.future);
  return container.read(v3SpentWidgetDataProvider);
}

Widget _card(V3SpentWidgetData data, {double width = 171, double textScale = 1.0}) {
  return ProviderScope(
    child: MediaQuery(
      data: MediaQueryData(
        size: const Size(393, 852),
        textScaler: TextScaler.linear(textScale),
        disableAnimations: true,
      ),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: width, child: V3SpentWidget(data: data)),
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('isOverBudget means day-to-day spends > budget (bills and EMIs out)', () {
    test('exactly on budget is not over', () {
      const d = V3SpentWidgetData(spent: 50000, budget: 50000);
      expect(d.isOverBudget, isFalse);
      expect(d.overBy, 0.0);
    });

    test('one paisa over is over; overBy is spent - budget', () {
      expect(const V3SpentWidgetData(spent: 50000.01, budget: 50000).isOverBudget, isTrue);
      const d = V3SpentWidgetData(spent: 52340, budget: 50000);
      expect(d.isOverBudget, isTrue);
      expect(d.overBy, 2340);
    });

    test('no budget is never over', () {
      expect(const V3SpentWidgetData(spent: 99999).isOverBudget, isFalse);
    });

    test('provider: EMI and bill mirrors do not count, and agrees with Spends', () async {
      final now = DateTime(2026, 10, 30, 18);
      final data = await _readSpent(now, [
        _spend('groceries', 45000, DateTime(2026, 10, 10)),
        _spend('emi', 30000, DateTime(2026, 10, 5), category: 'EMI'),
        _spend('loan', 10000, DateTime(2026, 10, 6), category: 'Loan'),
      ]);
      expect(data.spent, 45000);
      expect(data.isOverBudget, isFalse);
    });

    test('provider: over in October, back to normal on 1 November', () async {
      final spends = [
        _spend('a', 30000, DateTime(2026, 10, 3)),
        _spend('b', 22340, DateTime(2026, 10, 28)),
      ];
      final oct = await _readSpent(DateTime(2026, 10, 31, 23, 59), spends);
      expect(oct.isOverBudget, isTrue);
      expect(oct.overBy, 2340);

      final nov = await _readSpent(DateTime(2026, 11, 1, 0, 1), spends);
      expect(nov.spent, 0);
      expect(nov.isOverBudget, isFalse);
    });

    test('provider: ahead of pace comes from the Spends totals', () async {
      final data = await _readSpent(
        DateTime(2026, 10, 10, 12),
        [_spend('a', 38400, DateTime(2026, 10, 9))],
      );
      expect(data.isOverBudget, isFalse);
      expect(data.isAheadOfPace, isTrue);
    });
  });

  group('the over-budget picture maths', () {
    test('₹52,340 on ₹50,000 over 155: 148 grey, the last 7 red', () {
      final grey = spentOverGreyWidth(blockWidth: 155, spent: 52340, budget: 50000);
      expect(grey.round(), 148);
      expect((155 - grey).round(), 7);
    });

    test('twice the budget: half the block red', () {
      expect(spentOverGreyWidth(blockWidth: 155, spent: 100000, budget: 50000), 77.5);
    });

    test('degenerate inputs stay inside the block', () {
      expect(spentOverGreyWidth(blockWidth: 155, spent: 0, budget: 50000), 0);
      expect(spentOverGreyWidth(blockWidth: 155, spent: 40000, budget: 50000), 155);
    });
  });

  group('V3SpentWidget over budget', () {
    setUp(() {});

    testWidgets('outline drawn inside: the card does not grow', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.pumpWidget(_card(const V3SpentWidgetData(spent: 38400, budget: 50000)));
      await tester.pumpAndSettle();
      final under = tester.getSize(find.byType(V3SpentWidget));
      expect(find.byKey(V3SpentWidget.overOutlineKey), findsNothing);

      await tester.pumpWidget(_card(const V3SpentWidgetData(spent: 52340, budget: 50000)));
      await tester.pumpAndSettle();
      expect(find.byKey(V3SpentWidget.overOutlineKey), findsOneWidget);
      expect(tester.getSize(find.byType(V3SpentWidget)), under);
      final outline = tester.widget<DecoratedBox>(find.byKey(V3SpentWidget.overOutlineKey));
      expect(outline.position, DecorationPosition.foreground);
      final shape = (outline.decoration as ShapeDecoration).shape as OutlinedBorder;
      expect(shape.side.color, V3Colors.spendOver);
      expect(shape.side.width, 1.5);
      expect(find.byType(V3SpentOverTrack), findsOneWidget);
    });

    testWidgets('label row: warning icon, SPENT and "₹2.3K over" in overText, no chip', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.pumpWidget(_card(const V3SpentWidgetData(spent: 52340, budget: 50000)));
      await tester.pumpAndSettle();
      final spent = tester.widget<Text>(find.text('SPENT'));
      expect(spent.style!.color, V3Colors.overText);
      expect(find.textContaining('2.3K', findRichText: true), findsWidgets);
      expect(find.textContaining('over', findRichText: true), findsWidgets);
      expect(
        find.descendant(of: find.byKey(V3SpentWidget.budgetPillKey), matching: find.byType(DecoratedBox)),
        findsNothing,
      );
    });

    testWidgets('on budget has no chip behind "of ₹50K"', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.pumpWidget(_card(const V3SpentWidgetData(spent: 38400, budget: 50000)));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(find.text('SPENT')).style!.color, V3Colors.graphite);
      expect(
        find.descendant(of: find.byKey(V3SpentWidget.budgetPillKey), matching: find.byType(DecoratedBox)),
        findsNothing,
      );
    });

    for (final (spent, label) in <(double, String)>[
      (97300, '₹47.3K over'),
      // "₹999K" cannot occur: from ₹1L the short form is L (rule 3), so
      // the widest strings are "₹99.9K over" and "₹9.99L over".
      (149900, '₹99.9K over'),
      (1049000, '₹9.99L over'),
    ]) {
      for (final scale in <double>[1.0, 2.0]) {
        testWidgets('"$label" never overlaps SPENT on the 171 card at ${(scale * 100).round()}%', (tester) async {
          await loadV3GoldenAssets(tester);
          await tester.pumpWidget(
            _card(V3SpentWidgetData(spent: spent, budget: 50000), textScale: scale),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final labelRect = tester.getRect(find.byKey(V3SpentWidget.labelKey));
          final budgetRect = tester.getRect(find.byKey(V3SpentWidget.budgetPillKey));
          expect(labelRect.right, lessThanOrEqualTo(budgetRect.left));
          // Pinned to the block's right edge (card padding 8).
          final card = tester.getRect(find.byType(V3SpentWidget));
          expect(budgetRect.right, closeTo(card.right - V3Space.sm, 0.01));
          final text = tester.widget<RichText>(
            find.descendant(of: find.byKey(V3SpentWidget.budgetPillKey), matching: find.byType(RichText)),
          );
          expect(text.text.toPlainText(), label);
        });
      }
    }

    testWidgets('200% text on the 171 card: no overflow in any state', (tester) async {
      await loadV3GoldenAssets(tester);
      for (final d in const <V3SpentWidgetData>[
        V3SpentWidgetData(spent: 38400, budget: 50000),
        V3SpentWidgetData(spent: 38400, budget: 50000, isAheadOfPace: true),
        V3SpentWidgetData(spent: 52340, budget: 50000),
        V3SpentWidgetData(spent: 97300, budget: 50000),
      ]) {
        await tester.pumpWidget(_card(d, textScale: 2.0));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('semantics: "Spent ₹52.3K, ₹2.3K over the budget"', (tester) async {
      final handle = tester.ensureSemantics();
      await loadV3GoldenAssets(tester);
      await tester.pumpWidget(_card(const V3SpentWidgetData(spent: 52340, budget: 50000)));
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.byKey(V3SpentWidget.cardKey)).label,
        'Spent ₹52.3K, ₹2.3K over the budget',
      );
      handle.dispose();
    });
  });
}
