import 'package:cove/v3/brand/cove_logo.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(WidgetTester tester, Size size, Widget child) async {
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: ColoredBox(
        color: V3Colors.bg,
        child: Center(child: RepaintBoundary(child: child)),
      ),
    ),
  );
}

Widget _onGround(Color ground, Widget child, {double pad = 12}) =>
    ColoredBox(color: ground, child: Padding(padding: EdgeInsets.all(pad), child: child));

void main() {
  testWidgets('lockup at 44 high and 223 wide', (tester) async {
    await _pump(
      tester,
      const Size(300, 200),
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _onGround(V3Colors.bg, const CoveLogo.lockup(height: 44)),
          _onGround(
            V3Colors.burnt,
            const CoveLogo.lockup(
              height: 223 * 54.52 / 206.17,
              color: V3Colors.paper,
            ),
          ),
        ],
      ),
    );
    await expectLater(
      find.byType(RepaintBoundary).last,
      matchesGoldenFile('goldens/v3_cove_logo_lockup.png'),
    );
  });

  testWidgets('mark at 21 wide with the 0.22 outline, ink and on the pill',
      (tester) async {
    await _pump(
      tester,
      const Size(160, 80),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _onGround(
            V3Colors.paper,
            const CoveLogo.mark(width: 21, outline: 0.22),
          ),
          const SizedBox(width: 8),
          _onGround(
            V3Colors.ink,
            const CoveLogo.mark(
              width: 21,
              outline: 0.22,
              color: V3Colors.paper,
            ),
          ),
        ],
      ),
    );
    await expectLater(
      find.byType(RepaintBoundary).last,
      matchesGoldenFile('goldens/v3_cove_logo_mark_21.png'),
    );
  });

  testWidgets('app icon at 120, 40 and 24', (tester) async {
    await _pump(
      tester,
      const Size(240, 160),
      Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (final px in const [120.0, 40.0, 24.0]) ...[
            CustomPaint(
              size: Size.square(px),
              painter: const CoveAppIconPainter(
                cornerFraction: kCoveAppIconCorner,
              ),
            ),
            const SizedBox(width: 12),
          ],
        ],
      ),
    );
    await expectLater(
      find.byType(RepaintBoundary).last,
      matchesGoldenFile('goldens/v3_cove_app_icon.png'),
    );
  });
}
