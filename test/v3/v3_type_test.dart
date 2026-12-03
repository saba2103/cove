import 'dart:io';
import 'dart:ui' as ui;

import 'package:cove/core/theme/cove_font_licenses.dart';
import 'package:cove/v3/theme/v3_type.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';

Future<int> _countInkedPixels(String text, TextStyle style) async {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: style.copyWith(color: const Color(0xFF000000), letterSpacing: 0),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  final width = painter.width.ceil().clamp(1, 256);
  final height = painter.height.ceil().clamp(1, 256);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  painter.paint(canvas, Offset.zero);
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  picture.dispose();

  final data = bytes!.buffer.asUint8List();
  var inked = 0;
  for (var i = 3; i < data.length; i += 4) {
    if (data[i] > 16) inked++;
  }
  return inked;
}

class _DiskAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    final bytes = File(key).readAsBytesSync();
    return ByteData.sublistView(bytes);
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadCoveFonts();
  });

  group('V3Text style invariants', () {
    test('every style is colourless, >= 12dp, and sets family/fallback/tabular features',
        () {
      expect(V3Text.allStyles.length, 21);

      final monoWeights = <FontWeight>{};
      for (final entry in V3Text.allStyles.entries) {
        final name = entry.key;
        final style = entry.value;

        expect(style.color, isNull, reason: '$name must never bake in colour');
        expect(
          style.fontSize,
          greaterThanOrEqualTo(12.0),
          reason: '$name violated the 12dp minimum floor',
        );

        if (name.startsWith('mono')) {
          expect(style.fontFamily, 'SpaceMonoCove', reason: name);
          expect(
            style.fontFeatures,
            contains(const FontFeature.tabularFigures()),
            reason: '$name must enable tabular figures',
          );
          monoWeights.add(style.fontWeight!);
        } else {
          expect(style.fontFamily, 'Urbanist', reason: name);
          expect(
            style.fontFamilyFallback,
            contains('SpaceMonoCove'),
            reason:
                '$name must fall back to SpaceMonoCove because Urbanist lacks U+20B9',
          );
        }
      }

      // All four SpaceMonoCove weights (400, 500, 600, 700) are used explicitly
      expect(
        monoWeights,
        containsAll(<FontWeight>[
          FontWeight.w400,
          FontWeight.w500,
          FontWeight.w600,
          FontWeight.w700,
        ]),
      );
    });

    test(
      '₹ (U+20B9) in every V3Text style resolves to SpaceMonoCove (advance 0.612em and matching glyph pixels)',
      () async {
        // Control proof: Urbanist WITHOUT SpaceMonoCove fallback misses U+20B9
        // and does NOT match SpaceMonoCove's 0.612em advance or glyph pixels.
        const brokenStyle = TextStyle(
          fontFamily: 'Urbanist',
          fontSize: 20,
          fontWeight: FontWeight.w600,
        );
        final brokenPainter = TextPainter(
          text: const TextSpan(text: '₹', style: brokenStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        expect(
          (brokenPainter.width - 20.0 * 0.612).abs(),
          greaterThan(1.5),
          reason:
              'Control check: Urbanist without fallback must differ from SpaceMonoCove metrics',
        );

        for (final entry in V3Text.allStyles.entries) {
          final name = entry.key;
          final style = entry.value;
          final size = style.fontSize!;

          final stylePainter = TextPainter(
            text: TextSpan(
              text: '₹',
              style: style.copyWith(letterSpacing: 0),
            ),
            textDirection: TextDirection.ltr,
          )..layout();

          // SpaceMonoCove U+20B9 has advanceWidth = 612 / 1000 upm across all weights.
          expect(
            stylePainter.width,
            closeTo(size * 0.612, 0.6),
            reason:
                '$name rendered ₹ at width ${stylePainter.width} instead of SpaceMonoCove ${size * 0.612}',
          );

          final directMonoStyle = TextStyle(
            fontFamily: 'SpaceMonoCove',
            fontSize: size,
            fontWeight: style.fontWeight,
          );
          final actualInked = await _countInkedPixels('₹', style);
          final expectedInked = await _countInkedPixels('₹', directMonoStyle);
          expect(actualInked, greaterThan(0), reason: name);
          expect(
            actualInked,
            expectedInked,
            reason:
                '$name ₹ pixel coverage ($actualInked) must match SpaceMonoCove ($expectedInked)',
          );
        }
      },
    );

    test('registerCoveFontLicenses registers OFL texts for Urbanist and SpaceMonoCove',
        () async {
      registerCoveFontLicenses(bundle: _DiskAssetBundle());
      final entries = await LicenseRegistry.licenses.toList();

      final urbanist = entries.where((e) => e.packages.contains('Urbanist')).toList();
      final spaceMonoCove =
          entries.where((e) => e.packages.contains('SpaceMonoCove')).toList();

      expect(urbanist, isNotEmpty);
      expect(spaceMonoCove, isNotEmpty);
      expect(
        urbanist.first.paragraphs.map((p) => p.text).join('\n'),
        contains('SIL OPEN FONT LICENSE'),
      );
      expect(
        spaceMonoCove.first.paragraphs.map((p) => p.text).join('\n'),
        contains('SIL OPEN FONT LICENSE'),
      );
    });
  });
}
