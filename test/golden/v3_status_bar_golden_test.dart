// V3.10a (finding 3): Home, Money, Spends, Loans and Profile scrolled at 393
// wide under a 40 dp status bar. The strip at the top is the canvas grey and
// nothing scrolled shows through it.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/v3_status_bar_test.dart' show kGoldenSurfaceIds, scrollPage, v3ScreenSurfaces;
import 'golden_harness.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  final byId = {for (final s in v3ScreenSurfaces()) s.id: s};
  for (final id in kGoldenSurfaceIds) {
    testWidgets('$id scrolled under the status bar', (tester) async {
      final s = byId[id]!;
      await v3ScreenGoldenMatrix(
        tester,
        'v3_status_bar_${id.replaceFirst('v3_', '')}_scrolled',
        s.build(),
        widths: const [Size(393, 852)],
        textScales: const [1.0],
        overrides: s.overrides(),
        wrap: s.wrap,
        clock: s.clock,
        insets: const EdgeInsets.only(top: 40, bottom: 16),
        onCapture: (tester, path, size, scale) async {
          await scrollPage(tester);
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile(path),
          );
        },
      );
    });
  }
}
