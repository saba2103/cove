import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/theme/v3_type.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

class _V3TypeSpecimenSheet extends StatelessWidget {
  const _V3TypeSpecimenSheet();

  @override
  Widget build(BuildContext context) {
    const rows = <(String, TextStyle, String, Color)>[
      ('pageTitle · 32w700', V3Text.pageTitle, 'Spends · ₹', V3Colors.ink),
      (
        'sheetTitle · 26w700',
        V3Text.sheetTitle,
        'What are you adding? · ₹',
        V3Colors.ink,
      ),
      ('headline · 26w600', V3Text.headline, 'Free at 7:30. · ₹', V3Colors.ink),
      (
        'headline (line 2) · 26w600',
        V3Text.headline,
        'Movie night?',
        V3Colors.ghostLarge,
      ),
      ('planTitle · 22w700', V3Text.planTitle, 'Call with Amma · ₹', V3Colors.ink),
      ('rowTitle · 17w600', V3Text.rowTitle, 'Car insurance · ₹', V3Colors.ink),
      ('cardTitle · 17w600', V3Text.cardTitle, 'Biggest spends · ₹', V3Colors.ink),
      ('pill · 15w600', V3Text.pill, 'October · Edit Home · ₹', V3Colors.ink),
      (
        'secondary · 15w500',
        V3Text.secondary,
        'Groceries · both of you · ₹',
        V3Colors.graphite,
      ),
      (
        'small · 13w500',
        V3Text.small,
        '2 open · added by both · ₹',
        V3Colors.graphite,
      ),
      ('widgetCaps · 12w700', V3Text.widgetCaps, 'SPENT IN OCTOBER · ₹', V3Colors.graphite),
      ('tinyCaps · 12w600', V3Text.tinyCaps, 'SAVED AND INVESTED · ₹', V3Colors.graphite),
      ('monoBig · 44w500', V3Text.monoBig, '₹6.49L · 17', V3Colors.ink),
      ('monoHero · 42w500', V3Text.monoHero, '₹38,420', V3Colors.ink),
      ('monoWidget · 32w400', V3Text.monoWidget, '₹38.4K · 22', V3Colors.burnt),
      ('monoCard · 26w400', V3Text.monoCard, '₹27,500', V3Colors.ink),
      ('monoAmount · 17w400', V3Text.monoAmount, '₹9,200 · ₹0', V3Colors.ink),
      ('monoRow · 15w600', V3Text.monoRow, '₹9,200 · −₹2.3K', V3Colors.ink),
      ('monoSmall · 13w500', V3Text.monoSmall, 'of ₹50K · ₹11.6K', V3Colors.graphite),
      ('monoCaps · 12w700', V3Text.monoCaps, 'DAY 17 · ₹3.6K LEFT', V3Colors.graphite),
    ];

    return ColoredBox(
      color: V3Colors.bg,
      child: Padding(
        padding: const EdgeInsets.all(V3Space.pageMargin),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (meta, style, sample, color) in rows) ...[
              Text(meta, style: V3Text.monoSmall.copyWith(color: V3Colors.midText)),
              const SizedBox(height: V3Space.xxs),
              Text(sample, style: style.copyWith(color: color)),
              const SizedBox(height: V3Space.sm),
            ],
            const SizedBox(height: V3Space.xs),
            Text(
              'CoveAmount · 50% ₹ (>=40dp) vs 100% ₹ (<40dp)',
              style: V3Text.monoSmall.copyWith(color: V3Colors.midText),
            ),
            const SizedBox(height: V3Space.xs),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: const [
                CoveAmount(
                  amount: 38420,
                  style: V3Text.monoHero,
                  color: V3Colors.ink,
                ),
                SizedBox(width: V3Space.md),
                CoveAmount(
                  amount: -2300,
                  compact: true,
                  style: V3Text.monoCard,
                  color: V3Colors.burnt,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  testWidgets('V3Text styles and CoveAmount on bg at 320 and 411 widths (light only)',
      (tester) async {
    await loadCoveFonts();

    const viewports = <(String, Size)>[
      ('320dp', Size(320, 1580)),
      ('411dp', Size(411, 1520)),
    ];

    for (final (tag, size) in viewports) {
      tester.view
        ..physicalSize = size * 2
        ..devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: const TextScaler.linear(1.0),
          ),
          child: const MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              backgroundColor: V3Colors.bg,
              body: _V3TypeSpecimenSheet(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/v3_type_styles.$tag.light.png'),
      );
    }
  });
}
