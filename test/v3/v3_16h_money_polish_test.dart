// V3.16h (entry 77): one label style with an 11px floor, the category budget
// track (692:16444), the goal ring (692:28704) and the holding growth line
// (692:30542).
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/income/v3_income_page.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/money/money_fixtures.dart';
import 'package:cove/v3/money/v3_money_page.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/theme/v3_type.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

const _moneyDirs = [
  'lib/v3/money',
  'lib/v3/bills',
  'lib/v3/income',
  'lib/v3/loans',
  'lib/v3/savings',
  'lib/v3/spends',
];

/// Three-letter months, AM/PM: part of a date or a time, left mono (entry 77).
const _dateWords = {
  'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', //
  'NOV', 'DEC', 'AM', 'PM',
};

final _capsWord = RegExp(r"^[A-Z][A-Z’'&·\- ]*[A-Z]$");

/// Every painted leaf span with its merged style.
List<(String, TextStyle)> _spans(WidgetTester tester) {
  final out = <(String, TextStyle)>[];
  void walk(InlineSpan span, TextStyle inherited) {
    final style = inherited.merge(span.style);
    if (span is TextSpan) {
      final t = span.text;
      if (t != null && t.trim().isNotEmpty) out.add((t, style));
      for (final c in span.children ?? const <InlineSpan>[]) {
        walk(c, style);
      }
    }
  }

  for (final r in tester.widgetList<RichText>(find.byType(RichText))) {
    walk(r.text, const TextStyle());
  }
  return out;
}

Future<void> _pump(
  WidgetTester tester,
  Widget home,
  List<Override> overrides,
  DateTime now, {
  Size size = const Size(320, 568),
  double scale = 2.0,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(now), () async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: overrides,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          builder: (context, nav) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: true,
            ),
            child: nav!,
          ),
          home: V3ToastHost(child: home),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

Widget _sheet(V3ItemPage page) => V3ItemSheetPreview(
      background: const ColoredBox(color: V3Colors.bg),
      page: page,
    );

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });
  setUp(V3SavingCelebrationActedNotifier.resetTestState);

  group('One label style, 11px floor', () {
    test('the label style has one definition: Urbanist 600, +7%, 12', () {
      const s = V3Text.tinyCaps;
      expect(s.fontFamily, V3Text.uiFamily);
      expect(s.fontWeight, FontWeight.w600);
      expect(s.fontSize, 12);
      expect(s.letterSpacing! / s.fontSize!, closeTo(0.07, 0.001));
    });

    test('no text style in the app is under 11', () {
      for (final e in V3Text.allStyles.entries) {
        expect(e.value.fontSize, greaterThanOrEqualTo(11), reason: e.key);
      }
      final literal = RegExp(r'fontSize:\s*([0-9.]+)');
      for (final f in Directory('lib/v3')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))) {
        for (final m in literal.allMatches(f.readAsStringSync())) {
          expect(double.parse(m.group(1)!), greaterThanOrEqualTo(11),
              reason: f.path);
        }
      }
    });

    test('the Money pages use the one label style, not widgetCaps', () {
      for (final dir in _moneyDirs) {
        for (final f in Directory(dir)
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))) {
          expect(f.readAsStringSync().contains('V3Text.widgetCaps'), isFalse,
              reason: f.path);
        }
      }
    });

    final pages = <String, (Widget Function(), List<Override> Function(), DateTime)>{
      'Money': (
        () => const V3MoneyPage(),
        () => V3MoneyFixtures.today().providerOverrides(),
        V3MoneyFixtures.today().now,
      ),
      'Bills': (
        () => const V3BillsPage(),
        () => V3CommitmentFixtures.today().providerOverrides(),
        V3CommitmentFixtures.today().now,
      ),
      'Loans': (
        () => const V3LoansPage(),
        () => V3CommitmentFixtures.today().providerOverrides(),
        V3CommitmentFixtures.today().now,
      ),
      'Income': (
        () => const V3IncomePage(),
        () => V3IncomeFixtures.today().providerOverrides(),
        V3IncomeFixtures.today().now,
      ),
      'Savings': (
        () => const V3SavingsPage(),
        () => V3SavingsFixtures.today().providerOverrides(),
        V3SavingsFixtures.today().now,
      ),
      'Spends': (
        () => const V3SpendsPage(),
        () => V3SpendFixtures.today().providerOverrides(),
        V3SpendFixtures.today().now,
      ),
      'Category': (
        () => _sheet(V3SpendCategorySheet.page(categoryLabel: 'Eating out')),
        () => V3SpendFixtures.today().providerOverrides(),
        V3SpendFixtures.today().now,
      ),
      'Goal': (
        () => _sheet(V3GoalItem.pageById(V3SavingsFixture.giftGoalId,
            name: 'Amma & Appa’s gift')),
        () => V3SavingsFixtures.today().providerOverrides(),
        V3SavingsFixtures.today().now,
      ),
      'Holding': (
        () => _sheet(
            V3HoldingItem.pageById('mutual_funds', name: 'Mutual funds')),
        () => V3SavingsFixtures.today().providerOverrides(),
        V3SavingsFixtures.today().now,
      ),
    };

    for (final p in pages.entries) {
      testWidgets(
          '${p.key} at 200% on 320 x 568: caps labels are Urbanist, nothing under 11',
          (tester) async {
        final (build, overrides, now) = p.value;
        await _pump(tester, build(), overrides(), now);
        final spans = _spans(tester);
        expect(spans, isNotEmpty);
        var caps = 0;
        for (final (text, style) in spans) {
          if (style.fontSize != null) {
            expect(style.fontSize, greaterThanOrEqualTo(11), reason: text);
          }
          final t = text.trim();
          if (t.length < 3 || !_capsWord.hasMatch(t)) continue;
          if (_dateWords.contains(t)) continue;
          caps++;
          expect(style.fontFamily, V3Text.uiFamily,
              reason: '${p.key}: "$t" is a caps label');
        }
        expect(caps, greaterThan(0), reason: '${p.key} has caps labels');
      });
    }
  });

  group('Category budget track (692:16444)', () {
    int count(List<V3BudgetHairPart> p, V3BudgetHairPart k) =>
        p.where((x) => x == k).length;

    test('under: spent then left, nothing over', () {
      final p = budgetHairParts(3000, 4000);
      expect(p.length, 78);
      expect(count(p, V3BudgetHairPart.spent), 59);
      expect(count(p, V3BudgetHairPart.left), 19);
      expect(count(p, V3BudgetHairPart.over), 0);
    });

    test('at the budget: all spent', () {
      final p = budgetHairParts(4000, 4000);
      expect(count(p, V3BudgetHairPart.spent), 78);
      expect(count(p, V3BudgetHairPart.left), 0);
      expect(count(p, V3BudgetHairPart.over), 0);
    });

    test('over: the budget in spent, the rest over', () {
      final p = budgetHairParts(4350, 4000);
      expect(count(p, V3BudgetHairPart.spent), 72);
      expect(count(p, V3BudgetHairPart.left), 0);
      expect(count(p, V3BudgetHairPart.over), 6);
      expect(p.last, V3BudgetHairPart.over);
    });

    test('no budget: no track', () {
      expect(budgetHairParts(500, 0), isEmpty);
    });

    testWidgets('over names it in words; Edit budget opens Budget setup',
        (tester) async {
      final f = V3SpendFixtures.today();
      await _pump(
        tester,
        _sheet(V3SpendCategorySheet.page(categoryLabel: 'Eating out')),
        f.providerOverrides(),
        f.now,
        size: const Size(393, 852),
        scale: 1.0,
      );
      expect(find.text('SPENT IN OCTOBER'), findsOneWidget);
      expect(find.text('10 days to go', findRichText: true), findsOneWidget);
      expect(find.text('/₹4,000'), findsOneWidget);
      expect(find.byType(V3BudgetHairTrack), findsOneWidget);
      // The card is read as one sentence that names the over part.
      expect(find.bySemanticsLabel(RegExp(r'₹350 over budget')), findsOneWidget);
      expect(find.text('₹350 over budget', findRichText: true), findsOneWidget);

      await tester.ensureVisible(
          find.byKey(V3SpendCategorySheet.editBudgetButtonKey));
      await tester.tap(find.byKey(V3SpendCategorySheet.editBudgetButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3BudgetSetupSheet), findsOneWidget);
    });

    testWidgets('under says what is left and about how much a day',
        (tester) async {
      final f = V3SpendFixtures.today();
      await _pump(
        tester,
        _sheet(V3SpendCategorySheet.page(categoryLabel: 'Groceries')),
        f.providerOverrides(),
        f.now,
        size: const Size(393, 852),
        scale: 1.0,
      );
      expect(find.textContaining(RegExp(r'left · about ₹[\d,]+ a day'),
              findRichText: true),
          findsOneWidget);
    });
  });

  group('Goal ring (692:28704)', () {
    Future<void> ring(WidgetTester tester, double share) => _pump(
          tester,
          Scaffold(
            body: Center(child: V3GoalRing(share: share, target: 300000)),
          ),
          const [],
          DateTime(2026, 10, 15),
          scale: 1.0,
        );

    for (final (share, label) in [(0.0, '0%'), (0.6, '60%'), (1.0, '100%')]) {
      testWidgets('at $label', (tester) async {
        await ring(tester, share);
        expect(find.text(label), findsOneWidget);
        expect(find.text('of ₹3L', findRichText: true), findsOneWidget);
        expect(find.bySemanticsLabel('$label put in of ₹3L'), findsOneWidget);
        final painter = tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .map((c) => c.painter)
            .whereType<V3GoalRingPainter>()
            .single;
        expect(painter.share, share);
      });
    }

    testWidgets('the goal sheet shows the ring, not "% THERE" or "Of ₹"',
        (tester) async {
      final f = V3SavingsFixtures.today();
      await _pump(
        tester,
        _sheet(V3GoalItem.pageById(V3SavingsFixture.giftGoalId,
            name: 'Amma & Appa’s gift')),
        f.providerOverrides(),
        f.now,
        size: const Size(393, 852),
        scale: 1.0,
      );
      expect(find.byKey(V3GoalView.ringKey), findsOneWidget);
      expect(find.textContaining('THERE'), findsNothing);
      expect(find.textContaining('Of ₹', findRichText: true), findsNothing);
    });

    testWidgets('a reached goal: full ring and GOAL REACHED in words',
        (tester) async {
      final f = V3SavingsFixtures.oneGoalReached();
      await _pump(
        tester,
        _sheet(V3GoalItem.pageById(V3SavingsFixture.giftGoalId,
            name: 'Amma & Appa’s gift')),
        f.providerOverrides(),
        f.now,
        size: const Size(393, 852),
        scale: 1.0,
      );
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('GOAL REACHED'), findsOneWidget);
    });
  });

  group('Holding growth line (692:30542)', () {
    const put = 22000000;
    V3HoldingGrowth g(List<int> pts) => V3HoldingGrowth(
          worthPaise: pts,
          putInPaise: put,
          firstMonthKey: pts.isEmpty ? null : '2026-05',
        );

    Future<void> line(WidgetTester tester, V3HoldingGrowth growth) => _pump(
          tester,
          Scaffold(body: V3HoldingGrowthLine(growth: growth)),
          const [],
          DateTime(2026, 10, 15),
          size: const Size(393, 300),
          scale: 1.0,
        );

    testWidgets('no points: no line, no words', (tester) async {
      await line(tester, g(const []));
      expect(find.byType(Text), findsNothing);
      expect(find.byType(CustomPaint), findsNothing);
    });

    testWidgets('one point: no line, no words', (tester) async {
      await line(tester, g(const [24250000]));
      expect(find.byType(Text), findsNothing);
    });

    testWidgets('many points: the field, Put in, MAY … TODAY', (tester) async {
      await line(tester, g(const [21000000, 22500000, 23000000, 24250000]));
      expect(find.text('Put in'), findsOneWidget);
      expect(find.text('MAY'), findsOneWidget);
      expect(find.text('TODAY'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Worth since May')), findsOneWidget);
    });

    test('points come from the worth you typed, then worth now', () {
      final f = V3SavingsFixtures.today();
      final now = f.now;
      final extra = [
        for (final (m, w) in [(5, 200000.0), (7, 221000.0)])
          LocalSavingValue(
            id: 'v$m',
            homeId: V3SavingsFixture.homeId,
            kindKey: 'mutual_funds',
            worth: w,
            asOn: '2026-0$m-01',
            createdAt: DateTime.utc(2026, m),
            createdBy: V3SavingsFixture.viewerUserId,
          ),
      ];
      final values = [...f.values, ...extra];
      final holding = computeHoldingsByKind(
        kindRows: f.kindRows,
        entries: f.entries,
        values: values,
        sips: const [],
        now: now,
      ).firstWhere((h) => h.kindKey == 'mutual_funds');
      final growth =
          computeHoldingGrowth(holding: holding, values: values, now: now);
      expect(growth.firstMonthKey, '2026-05');
      expect(growth.worthPaise.first, 20000000);
      expect(growth.worthPaise.last, holding.worthNowPaise);
      expect(growth.worthPaise.length, 4);
      expect(growth.hasLine, isTrue);

      final none = computeHoldingGrowth(
        holding: holding,
        values: const <LocalSavingValue>[],
        now: now,
      );
      expect(none.hasLine, isFalse);
    });
  });
}
