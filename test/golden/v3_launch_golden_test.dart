import 'package:cove/v3/launch/v3_launch.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// V3.12d: motion A on the launch page at 393 wide (Figma 692:47771 is
/// 393 × 852), at 0.2, 0.5, 0.95, 1.1 and 1.4 s.
void main() {
  for (final t in [200, 500, 950, 1100, 1400]) {
    testWidgets('launch frame at $t ms, 393 wide', (tester) async {
      tester.view
        ..physicalSize = const Size(393, 852) * 2
        ..devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: RepaintBoundary(child: V3LaunchPage(t: t.toDouble())),
        ),
      );
      await expectLater(
        find.byType(RepaintBoundary).last,
        matchesGoldenFile('goldens/v3_launch_${t}ms.393dp.png'),
      );
    });
  }
}
