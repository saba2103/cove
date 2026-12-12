// V3.12h: day one as lines with one clear first step (changes 06 and 35).
import 'dart:io';

import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/widgets/home_day_one_body.dart';
import 'package:cove/v3/widgets/v3_day_one.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';

const _titles = ['Add your income', 'Set a monthly budget', 'Add your first plan', 'Invite your partner'];
const _lines = [
  'Salary or freelance. Cove plans around it.',
  'Cove turns it into a daily amount.',
  'Dinner, a call, a trip.',
  'A link or a QR. It’s your partner’s home too.',
];

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(393, 1200),
  double textScale = 1.0,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: buildV3GoldenTheme(),
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(V3Space.pageMargin),
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

List<V3DayOneStep> _steps(int n, {Set<int> done = const {}, List<int>? taps}) => [
  for (var i = 0; i < n; i++)
    V3DayOneStep(
      key: ValueKey('step_$i'),
      title: _titles[i],
      subtitle: _lines[i],
      done: done.contains(i),
      onTap: () => taps?.add(i),
    ),
];

Finder _inButton(String text) => find.descendant(
  of: find.byKey(V3DayOneSteps.firstButtonKey),
  matching: find.text(text),
);

void main() {
  group('the shared steps', () {
    for (final n in [1, 2, 3, 4]) {
      testWidgets('$n step(s): the first is the burnt button, the rest are lines', (
        tester,
      ) async {
        final taps = <int>[];
        await _pump(tester, V3DayOneSteps(steps: _steps(n, taps: taps)));
        expect(find.text('START HERE'), findsOneWidget);
        expect(_inButton(_titles[0]), findsOneWidget);
        expect(find.byKey(V3DayOneSteps.firstLineKey), findsOneWidget);
        if (n == 1) {
          expect(find.byKey(V3DayOneSteps.stepCountKey), findsNothing);
          expect(find.text('THEN'), findsNothing);
        } else {
          expect(find.text('STEP 1 OF $n', findRichText: true), findsOneWidget);
          expect(find.text('THEN'), findsOneWidget);
          for (var i = 1; i < n; i++) {
            expect(find.text('${i + 1}'), findsOneWidget);
            expect(find.text(_titles[i]), findsOneWidget);
          }
        }
        for (var i = 0; i < n; i++) {
          await tester.tap(find.byKey(ValueKey('step_$i')));
        }
        expect(taps, [for (var i = 0; i < n; i++) i]);
      });
    }

    testWidgets('a done step shows a check and "Done"; the button moves on', (
      tester,
    ) async {
      await _pump(tester, V3DayOneSteps(steps: _steps(3, done: {0})));
      expect(_inButton('Set a monthly budget'), findsOneWidget);
      expect(find.text('STEP 2 OF 3', findRichText: true), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
      // The ring shows the check, not the number.
      expect(
        find.descendant(
          of: find.byKey(V3DayOneSteps.rowKey(0)),
          matching: find.text('1'),
        ),
        findsNothing,
      );
      // Done steps keep their place, in page order.
      final y0 = tester.getTopLeft(find.byKey(V3DayOneSteps.rowKey(0))).dy;
      final y2 = tester.getTopLeft(find.byKey(V3DayOneSteps.rowKey(2))).dy;
      expect(y0 < y2, isTrue);

      await _pump(tester, V3DayOneSteps(steps: _steps(3, done: {0, 1})));
      expect(_inButton('Add your first plan'), findsOneWidget);
      expect(find.text('Done'), findsNWidgets(2));
    });

    testWidgets('every step done: "All set" and a burnt button to the page', (
      tester,
    ) async {
      var opened = false;
      await _pump(
        tester,
        V3DayOneSteps(
          steps: _steps(3, done: {0, 1, 2}),
          allSetLabel: 'See Home',
          onAllSet: () => opened = true,
        ),
      );
      expect(find.byKey(V3DayOneSteps.allSetKey), findsOneWidget);
      expect(find.text('START HERE'), findsNothing);
      expect(find.text('Done'), findsNWidgets(3));
      await tester.tap(find.byKey(V3DayOneSteps.allSetButtonKey));
      expect(opened, isTrue);
    });

    testWidgets('names: buttons with the step, title and line; done is said', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, V3DayOneSteps(steps: _steps(3, done: {2})));
      expect(
        find.bySemanticsLabel(
          'Step 1 of 3, Add your income, Salary or freelance. Cove plans around it.',
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          'Step 2 of 3, Set a monthly budget, Cove turns it into a daily amount.',
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Step 3 of 3, Add your first plan, Done'),
        findsOneWidget,
      );
      final node = tester.getSemantics(
        find.bySemanticsLabel(RegExp('^Step 2 of 3')),
      );
      expect(node.flagsCollection.isButton, isTrue);
      handle.dispose();
    });

    testWidgets('tap targets are at least 44 x 44', (tester) async {
      await _pump(tester, V3DayOneSteps(steps: _steps(4)));
      for (var i = 0; i < 4; i++) {
        final size = tester.getSize(find.byKey(V3DayOneSteps.rowKey(i)));
        expect(size.height, greaterThanOrEqualTo(44));
        expect(size.width, greaterThanOrEqualTo(44));
      }
    });

    testWidgets('200 percent text at 320 x 568: nothing overflows', (
      tester,
    ) async {
      await _pump(
        tester,
        V3DayOneSteps(steps: _steps(4, done: {1}), note: 'Skip any step. Nothing locks.'),
        size: const Size(320, 568),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      expect(find.byKey(V3DayOneSteps.firstButtonKey), findsOneWidget);
    });
  });

  group('Home', () {
    V3HomeDayOneState state({
      bool income = false,
      bool plan = false,
      bool budget = false,
      bool other = false,
    }) => V3HomeDayOneState(
      hasIncome: income,
      hasPlan: plan,
      hasOtherRecords: other || budget,
      hasBudget: budget,
    );

    Widget body(V3HomeDayOneState s, {List<String>? taps}) => V3HomeDayOneBody(
      state: s,
      onAddIncome: () => taps?.add('income'),
      onSetBudget: () => taps?.add('budget'),
      onAddFirstPlan: () => taps?.add('plan'),
    );

    testWidgets('three steps in frame order (692:48018), no invite step', (
      tester,
    ) async {
      final taps = <String>[];
      await _pump(tester, body(state(), taps: taps));
      expect(find.text('Three steps, in any order.'), findsOneWidget);
      expect(find.text('STEP 1 OF 3', findRichText: true), findsOneWidget);
      expect(_inButton('Add your income'), findsOneWidget);
      expect(find.text('Set a monthly budget'), findsOneWidget);
      expect(find.text('Add your first plan'), findsOneWidget);
      expect(find.textContaining('nvite'), findsNothing);
      expect(find.textContaining('partner'), findsNothing);
      for (final k in [
        V3HomeDayOneBody.stepIncomeKey,
        V3HomeDayOneBody.stepBudgetKey,
        V3HomeDayOneBody.stepPlanKey,
      ]) {
        await tester.tap(find.byKey(k));
      }
      expect(taps, ['income', 'budget', 'plan']);
    });

    // 0, 1, 2 and 3 steps done: the button moves on, done steps say Done.
    for (final (done, s, button) in [
      (0, state(), 'Add your income'),
      (1, state(income: true), 'Set a monthly budget'),
      (2, state(income: true, budget: true), 'Add your first plan'),
    ]) {
      testWidgets('$done of 3 done', (tester) async {
        await _pump(tester, body(s));
        expect(find.text('Done'), findsNWidgets(done));
        expect(_inButton(button), findsOneWidget);
        expect(
          find.text('STEP ${done + 1} OF 3', findRichText: true),
          findsOneWidget,
        );
      });
    }

    testWidgets('3 of 3 done: three Done lines and no button', (tester) async {
      await _pump(tester, body(state(income: true, budget: true, plan: true)));
      expect(find.text('Done'), findsNWidgets(3));
      expect(find.byKey(V3DayOneSteps.firstButtonKey), findsNothing);
    });

    test('the exit rule: one member leaves day one with income and a plan', () {
      expect(state().showDayOneBody, isTrue);
      expect(state(income: true).showDayOneBody, isTrue);
      expect(state(plan: true).showDayOneBody, isTrue);
      // V3.20d: the partner no longer counts.
      expect(state(income: true, plan: true).showDayOneBody, isFalse);
      // A budget counts as a record, so it ends day one, as before.
      expect(state(budget: true).showDayOneBody, isFalse);
      expect(state(other: true).showDayOneBody, isFalse);
    });
  });

  group('words', () {
    final dayOneFiles = [
      'lib/v3/widgets/v3_day_one.dart',
      'lib/v3/home/widgets/home_day_one_body.dart',
    ];
    test('no banned word or long dash in the day one words', () {
      final banned = RegExp(
        r'overdue|\bkept\b|fixed costs|went out|came in|going out|The Nest|[—–]',
        caseSensitive: false,
      );
      for (final path in dayOneFiles) {
        final strings = RegExp(r"'([^'\\]|\\.)*'")
            .allMatches(File(path).readAsStringSync())
            .map((m) => m.group(0)!);
        for (final s in strings) {
          expect(banned.hasMatch(s), isFalse, reason: '$path: $s');
        }
      }
    });

    // V3.20d (change 06): the invite lives in sign-up and Profile, so no
    // day one names it. Every file that builds a day-one step is checked.
    test('no day one mentions inviting', () {
      final files = Directory('lib/v3')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .where((f) {
            final t = f.readAsStringSync();
            return t.contains('V3DayOneStep(') ||
                t.contains('home_day_one') ||
                t.contains('class _DayOne');
          })
          .toList();
      expect(files.length, greaterThanOrEqualTo(12));
      final invite = RegExp(r'invit|a link or a qr', caseSensitive: false);
      for (final f in files) {
        final strings = RegExp(r"'([^'\\]|\\.)*'")
            .allMatches(f.readAsStringSync())
            .map((m) => m.group(0)!);
        for (final s in strings) {
          expect(invite.hasMatch(s), isFalse, reason: '${f.path}: $s');
        }
      }
    });

    test('every tab draws START HERE through the shared body', () {
      final hits = Directory('lib/v3')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .where((f) => f.readAsStringSync().contains("'START HERE'"))
          .map((f) => f.path)
          .toList();
      expect(hits, ['lib/v3/widgets/v3_day_one.dart']);
    });
  });
}
