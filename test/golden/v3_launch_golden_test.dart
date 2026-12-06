import 'package:cove/v3/launch/v3_launch.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// V3.12d: motion A on the launch page at 393 wide (Figma 692:47771 is
/// 393 × 852), at 0.2, 0.5, 0.95, 1.1 and 1.4 s. V3.12n adds 0, 0.7, 0.79
/// and 1.2 s (made from the V3.12d painter before the reveal changed).
const _frame = ValueKey<String>('v3_launch_golden_frame');

/// V3.12n: while the pen draws (0 to 0.95 s) the loop is revealed by an
/// anti-aliased clip instead of a dstIn mask. The covered ground is the same
/// (at 16x supersampling not one pixel differs); at 1x the two blend the
/// pixels where the pen's edge crosses the loop's edge a little differently.
/// Those frames may differ in at most 0.05% of pixels; every other frame
/// must match exactly.
const double kLaunchRevealGoldenTolerance = 0.0005;

class _Tolerant extends LocalFileComparator {
  _Tolerant(super.testFile);

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    if (result.passed || result.diffPercent <= kLaunchRevealGoldenTolerance) {
      result.dispose();
      return true;
    }
    final error = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(error);
  }
}

void main() {
  final exact = goldenFileComparator;
  tearDownAll(() => goldenFileComparator = exact);
  for (final t in [0, 200, 500, 700, 790, 950, 1100, 1200, 1400]) {
    testWidgets('launch frame at $t ms, 393 wide', (tester) async {
      tester.view
        ..physicalSize = const Size(393, 852) * 2
        ..devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
      final drawing = t > 0 && t < CoveLaunchMotion.drawWindow.$2;
      goldenFileComparator = drawing && exact is LocalFileComparator
          ? _Tolerant(exact.basedir.resolve('v3_launch_golden_test.dart'))
          : exact;
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: RepaintBoundary(
            key: _frame,
            child: V3LaunchPage(t: t.toDouble()),
          ),
        ),
      );
      await expectLater(
        find.byKey(_frame),
        matchesGoldenFile('goldens/v3_launch_${t}ms.393dp.png'),
      );
    });
  }
}
