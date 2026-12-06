// V3.12g goldens: the Welcome wheel in its three states at 393 (692:47637
// money, 692:47678 loans, 692:47720 time), and money at 320 x 568.
import 'package:cove/v3/joining/v3_welcome_screen.dart';
import 'package:cove/v3/joining/v3_welcome_wheel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../v3/joining_harness.dart';
import 'golden_harness.dart';

Future<void> _state(WidgetTester tester, String name, int steps, Size size) =>
    v3ScreenGoldenMatrix(
      tester,
      name,
      const V3WelcomeScreen(),
      widths: [size],
      textScales: const [1.0],
      overrides: joiningOverrides(JoinScript()),
      onCapture: (tester, path, size, scale) async {
        // The harness turns Reduce Motion on, so the wheel jumps and only
        // the words cross-fade.
        tester
            .state<V3WelcomeWheelState>(find.byType(V3WelcomeWheel))
            .turn(steps);
        await tester.pumpAndSettle();
        await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
      },
    );

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  testWidgets('Welcome 1, money (692:47637)', (tester) async {
    await _state(tester, 'v3_welcome_wheel_money', 0, const Size(393, 852));
  });

  testWidgets('Welcome 2, loans (692:47678)', (tester) async {
    await _state(tester, 'v3_welcome_wheel_loans', 1, const Size(393, 852));
  });

  testWidgets('Welcome 3, time (692:47720)', (tester) async {
    await _state(tester, 'v3_welcome_wheel_time', 2, const Size(393, 852));
  });

  testWidgets('Welcome 1 at 320 x 568', (tester) async {
    await _state(tester, 'v3_welcome_wheel_money', 0, const Size(320, 568));
  });
}
