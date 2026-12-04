// V3.9c: each celebration shows its 200 artwork (decorative), opens silently,
// keeps the heading on screen with large text and scrolls cleanly on a short
// screen; Goal reached and the Mark 3 closed sheet have no artwork; none of
// these files still says "phase 9".
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_celebration_illustrations_golden_test.dart';

Future<List<MethodCall>> _pump(
  WidgetTester tester,
  CelebrationFrame f, {
  Size size = const Size(393, 852),
  double textScale = 1.0,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final calls = <MethodCall>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      calls.add(call);
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  await withClock(Clock.fixed(f.now), () async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: f.overrides(),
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
          home: f.page(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
  return calls;
}

final Finder _heading = find.byWidgetPredicate(
  (w) => w is Semantics && (w.properties.header ?? false),
);

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3AutoPaymentOpenGate.resetTestState();
    V3SelectedLoanSortNotifier.resetTestState();
    V3BudgetHeldSeenNotifier.resetTestState();
    V3BudgetHeldCelebrationGate.resetTestState();
  });

  final frames = celebrationFrames();
  final withArt = frames.where((f) => f.art != null);

  for (final f in withArt) {
    group('${f.golden} (${f.node})', () {
      testWidgets('shows ${f.art} at 200, decorative, one picture', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, f);
        final art = find.byType(V3Illustration);
        expect(art, findsOneWidget);
        final widget = tester.widget<V3Illustration>(art);
        expect(widget.name, f.art);
        expect(widget.excludeFromSemantics, isTrue);
        expect(tester.getSize(art).height, V3Size.illustrationLarge);
        // Centred, above the heading.
        expect(tester.getCenter(art).dx, closeTo(393 / 2, 0.5));
        expect(
          tester.getRect(art).bottom,
          lessThan(tester.getRect(_heading.first).top),
        );
        // The whole frame fits at 393 by 852 with 100 percent text.
        final scroll = tester.state<ScrollableState>(
          find.byType(Scrollable).first,
        );
        expect(scroll.position.maxScrollExtent, 0);
        handle.dispose();
      });

      testWidgets('opens silently: no haptic, no sound', (tester) async {
        final calls = await _pump(tester, f);
        expect(
          calls.where(
            (c) =>
                c.method.startsWith('HapticFeedback') ||
                c.method.startsWith('SystemSound'),
          ),
          isEmpty,
        );
        expect(tester.hasRunningAnimations, isFalse);
      });

      testWidgets('200 percent at 393 by 852: art shrinks, heading on screen', (
        tester,
      ) async {
        await _pump(tester, f, textScale: 2.0);
        expect(tester.getSize(find.byType(V3Illustration)).height, 100);
        expect(tester.getRect(_heading.first).bottom, lessThan(852));
        expect(tester.takeException(), isNull);
      });

      testWidgets('200 percent at 320 by 568: scrolls cleanly to the buttons', (
        tester,
      ) async {
        await _pump(tester, f, size: const Size(320, 568), textScale: 2.0);
        expect(tester.takeException(), isNull);
        final buttons = find.byType(V3Button);
        expect(buttons, findsWidgets);
        await tester.ensureVisible(buttons.last);
        await tester.pumpAndSettle();
        final r = tester.getRect(buttons.last);
        expect(r.top, greaterThanOrEqualTo(0));
        expect(r.bottom, lessThanOrEqualTo(568));
        expect(tester.takeException(), isNull);
      });

      testWidgets('320 by 568 at 100 percent: heading on the first screen', (
        tester,
      ) async {
        await _pump(tester, f, size: const Size(320, 568));
        expect(tester.getSize(find.byType(V3Illustration)).height, 142);
        expect(tester.getRect(_heading.first).bottom, lessThan(568));
      });
    });
  }

  testWidgets('Goal reached keeps its photo place (486:26221 has no art)', (
    tester,
  ) async {
    await _pump(tester, frames.firstWhere((f) => f.node == '486:26221'));
    expect(find.byType(V3Illustration), findsNothing);
    expect(find.byKey(V3SavingCelebrationPage.photoSlotKey), findsOneWidget);
  });

  testWidgets('Mark 3 closed sheet has no picture (486:19665)', (tester) async {
    await _pump(tester, frames.firstWhere((f) => f.node == '486:19665'));
    expect(find.byType(V3Illustration), findsNothing);
  });

  test('no celebration file still says "phase 9"', () {
    const files = [
      'lib/v3/spends/v3_budget_held_celebration_page.dart',
      'lib/v3/bills/v3_all_bills_paid_celebration.dart',
      'lib/v3/loans/v3_loan_celebrations.dart',
      'lib/v3/savings/v3_saving_celebration_page.dart',
      'lib/v3/time/habits/v3_habit_sticks_page.dart',
      'lib/v3/home/widgets/loan_free_widget.dart',
      'lib/v3/widgets/v3_celebration_art.dart',
    ];
    for (final path in files) {
      final text = File(path).readAsStringSync().toLowerCase();
      expect(text.contains('phase 9'), isFalse, reason: path);
      expect(text.contains('intentionally omitted'), isFalse, reason: path);
    }
  });
}
