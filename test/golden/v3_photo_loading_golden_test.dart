import 'package:cove/core/shape/cove_shape.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_photo_loading.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

/// V3.11f item 7: the photo loader at every thumbnail size in use, mid
/// sweep, still (Reduce Motion) and failed, at 393 and 320 wide.
///
/// Sizes: Mood thumbnail 44, PDF card thumbnail 64 x 85, gallery tile
/// (a third of the content), Home photo tile (half the content x 163), the
/// paper strip (the content x 3/4).
void main() {
  Widget shaped(double radius, double w, double h, Widget child) =>
      SizedBox(width: w, height: h, child: CoveShape.clip(radius, child, smoothing: V3Radius.smoothing));

  Widget sizes(Widget Function() state) => LayoutBuilder(
    builder: (context, c) {
      final w = c.maxWidth;
      final side = ((w - V3Space.sm * 2) / 3).floorToDouble();
      const homeHeight = V3Size.spentTrackHeight + V3Size.illustrationSmall + V3Space.lg - V3Space.xxs;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: V3Space.sm,
            runSpacing: V3Space.sm,
            crossAxisAlignment: WrapCrossAlignment.start,
            children: [
              shaped(V3Radius.iconPlate, V3Size.minTapTarget, V3Size.minTapTarget, state()),
              shaped(V3Radius.iconPlate, V3Size.illustrationSmall, V3Size.illustrationSmall * 4 / 3, state()),
              shaped(V3Radius.card, side, side, state()),
              shaped(V3Radius.card, (w - V3Space.gridGap) / 2, homeHeight, state()),
            ],
          ),
          const SizedBox(height: V3Space.sm),
          shaped(V3Radius.card, w, w * 3 / 4, state()),
        ],
      );
    },
  );

  for (final size in const [Size(393, 1900), Size(320, 1700)]) {
    testWidgets('V3PhotoLoading at ${size.width.toInt()} wide: sweeping, still, failed', (tester) async {
      await loadV3GoldenAssets(tester);
      tester.view
        ..physicalSize = size * 2
        ..devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
      Widget section(bool still, Widget Function() state) => MediaQuery(
        data: MediaQueryData(size: size, disableAnimations: still),
        child: sizes(state),
      );
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(size: size),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: ColoredBox(
              color: V3Colors.bg,
              child: Padding(
                padding: const EdgeInsets.all(V3Space.pageMargin),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    section(false, () => const V3PhotoReveal(image: null)),
                    const SizedBox(height: V3Space.lg),
                    section(true, () => const V3PhotoReveal(image: null)),
                    const SizedBox(height: V3Space.lg),
                    section(true, () => const V3PhotoReveal(image: null, failed: true)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      // Past the delay, then half way through the first sweep.
      await tester.pump(const Duration(milliseconds: 130));
      await tester.pump();
      await tester.pump(kV3PhotoLoaderSweep ~/ 2);
      await expectLater(
        find.byType(ColoredBox).first,
        matchesGoldenFile('goldens/v3_photo_loading.${size.width.toInt()}dp.light.png'),
      );
      await tester.pumpWidget(const SizedBox());
    });
  }
}
