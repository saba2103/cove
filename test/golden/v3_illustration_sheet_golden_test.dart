// V3.9a: the gallery's illustration page, all 23 at native size, 393 wide.
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/v3/gallery/v3_illustration_sheet.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

void main() {
  testWidgets('gallery illustration page at 393 wide', (tester) async {
    await loadCoveFonts();
    await tester.binding.setSurfaceSize(const Size(393, 3400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: CoveTheme.lightTheme,
        home: const Scaffold(
          backgroundColor: V3Colors.bg,
          body: Padding(
            padding: EdgeInsets.all(V3Space.pageMargin),
            child: Align(
              alignment: Alignment.topCenter,
              child: V3IllustrationSheet(),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }

    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/v3_9a_illustration_sheet.393.png'),
    );
  });
}
