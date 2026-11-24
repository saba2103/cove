import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('V3 tokens (generated from design/tokens.v3.json)', () {
    test('V3Colors preserves raw Figma values alongside accessible substitutes', () {
      expect(V3Colors.bg, const Color(0xFFE8E8E8));
      expect(V3Colors.ink, const Color(0xFF111111));
      expect(V3Colors.graphite, const Color(0xFF5F5F5F));
      expect(V3Colors.mid, const Color(0xFF9A9A96));
      expect(V3Colors.midText, const Color(0xFF686865));
      expect(V3Colors.midMark, const Color(0xFF848480));
      expect(V3Colors.ghost, const Color(0xFFBEBEBB));
      expect(V3Colors.ghostLarge, const Color(0xFF767672));
      expect(V3Colors.line, const Color(0xFFD0D0CD));
      expect(V3Colors.mist, const Color(0xFFF4F4F2));
      expect(V3Colors.paper, const Color(0xFFFFFFFF));
      expect(V3Colors.burnt, const Color(0xFFB3430F));

      expect(V3Colors.good, const Color(0xFF56933A));
      expect(V3Colors.goodText, const Color(0xFF3F7A2A));
      expect(V3Colors.goodTextOnBg, const Color(0xFF3C7428));

      expect(V3Colors.billsFill, const Color(0xFF6C8F96));
      expect(V3Colors.billsFillMark, const Color(0xFF678A90));
      expect(V3Colors.billsText, const Color(0xFF396D77));

      expect(V3Colors.categoryTravel, const Color(0xFF165695));
      expect(V3Colors.categoryGroceries, const Color(0xFFA98822));
      expect(V3Colors.categoryHealth, const Color(0xFF1DB4B3));
      expect(V3Colors.categoryEatingOut, const Color(0xFFCF7786));
      expect(V3Colors.categoryHome, const Color(0xFF7160AE));
      expect(V3Colors.categoryFuel, const Color(0xFF318DC5));
      expect(V3Colors.categoryGifts, const Color(0xFF7B3A6A));
      expect(V3Colors.categoryPets, const Color(0xFFA1B866));

      expect(V3Colors.savingsRamp, hasLength(9));
      expect(V3Colors.savingsRamp.first, const Color(0xFF2F5E1E));
      expect(V3Colors.savingsRamp.last, const Color(0xFFCBDDB2));
    });

    test('V3Radius, V3Space, V3Size, and V3Shadow match Figma reference values', () {
      expect(V3Radius.card, 14.0);
      expect(V3Radius.monthPill, 19.0);
      expect(V3Radius.navIndicator, 26.0);
      expect(V3Radius.navBar, 32.0);
      expect(V3Radius.pill, 999.0);
      expect(V3Radius.smoothing, 1.0);

      expect(V3Space.xs, 4.0);
      expect(V3Space.navPadding, 6.0);
      expect(V3Space.gridGap, 12.0);
      expect(V3Space.pageMargin, 20.0);
      expect(V3Space.headerTop, 64.0);

      expect(V3Size.navIcon, 22.0);
      expect(V3Size.avatar, 28.0);
      expect(V3Size.chipHeight, 36.0);
      expect(V3Size.toastHeight, 42.0);
      expect(V3Size.sectionHeight, 44.0);
      expect(V3Size.minTapTarget, 48.0);
      expect(V3Size.navIndicatorHeight, 52.0);
      expect(V3Size.buttonHeight, 54.0);
      expect(V3Size.navBarHeight, 64.0);
      expect(V3Size.addButton, 64.0);
      expect(V3Size.contentDesignWidth, 353.0);
      expect(V3Size.frameDesignWidth, 393.0);
      expect(V3Radius.chip, 18.0);
      expect(V3Radius.sheet, 24.0);
      expect(V3Radius.button, 27.0);

      expect(V3Shadow.bar.single.offset, const Offset(0, 6));
      expect(V3Shadow.bar.single.blurRadius, 18.0);
      expect(V3Shadow.bar.single.color, const Color(0x0F000000));
      expect(V3Shadow.addButton.single.color, const Color(0x14000000));
    });

    testWidgets('V3Motion.resolve collapses duration when Reduce Motion is enabled',
        (tester) async {
      late Duration normalDuration;
      late Duration reducedDuration;

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: false),
          child: Builder(
            builder: (context) {
              normalDuration = V3Motion.resolve(context, V3Motion.nav);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(normalDuration, const Duration(milliseconds: 450));

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Builder(
            builder: (context) {
              reducedDuration = V3Motion.resolve(context, V3Motion.nav);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(reducedDuration, Duration.zero);
    });
  });
}
