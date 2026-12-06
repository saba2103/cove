import 'dart:typed_data';
import 'dart:ui' as ui;

import '../theme/v3_tokens.dart';
import 'cove_logo.dart';

/// One generated launcher, notification or web icon file.
class CoveIconFile {
  final String path;
  final int px;

  /// Null paints a transparent ground (adaptive foreground, monochrome,
  /// notification small icon).
  final ui.Color? background;
  final double loopWidthFraction;
  final double cornerFraction;

  const CoveIconFile(
    this.path,
    this.px, {
    this.background = V3Colors.burnt,
    this.loopWidthFraction = kCoveAppIconLoopWidth,
    this.cornerFraction = 0,
  });
}

const _densities = <(String, double)>[
  ('mdpi', 1),
  ('hdpi', 1.5),
  ('xhdpi', 2),
  ('xxhdpi', 3),
  ('xxxhdpi', 4),
];

/// Adaptive icons: the visible area is the middle 72 of 108 dp, so the loop
/// is 70% of 72 dp (50.4 dp; its far corners sit 28.2 dp from the centre,
/// inside the 33 dp safe circle).
const double kAdaptiveLoopFraction = kCoveAppIconLoopWidth * 72 / 108;

/// Notification small icon: the loop 20 of 24 dp wide, white on clear.
const double kNotificationLoopFraction = 20 / 24;

/// Every file tool/gen_app_icon.dart writes. Run it again with:
/// `flutter test tool/gen_app_icon.dart`.
final List<CoveIconFile> kCoveIconFiles = [
  for (final (d, k) in _densities) ...[
    CoveIconFile(
      'android/app/src/main/res/mipmap-$d/ic_launcher.png',
      (48 * k).round(),
    ),
    CoveIconFile(
      'android/app/src/main/res/mipmap-$d/ic_launcher_round.png',
      (48 * k).round(),
      cornerFraction: 0.5,
    ),
    CoveIconFile(
      'android/app/src/main/res/mipmap-$d/ic_launcher_foreground.png',
      (108 * k).round(),
      background: null,
      loopWidthFraction: kAdaptiveLoopFraction,
    ),
    // PROPOSED (V3.12c): the themed monochrome layer is the loop alone.
    CoveIconFile(
      'android/app/src/main/res/mipmap-$d/ic_launcher_monochrome.png',
      (108 * k).round(),
      background: null,
      loopWidthFraction: kAdaptiveLoopFraction,
    ),
    CoveIconFile(
      'android/app/src/main/res/drawable-$d/ic_stat_cove.png',
      (24 * k).round(),
      background: null,
      loopWidthFraction: kNotificationLoopFraction,
    ),
  ],
  const CoveIconFile('web/favicon.png', 32, cornerFraction: kCoveAppIconCorner),
  const CoveIconFile('web/icons/Icon-192.png', 192),
  const CoveIconFile('web/icons/Icon-512.png', 512),
  const CoveIconFile('web/icons/Icon-maskable-192.png', 192),
  const CoveIconFile('web/icons/Icon-maskable-512.png', 512),
];

/// Renders [file] as PNG bytes.
Future<Uint8List> renderCoveIconPng(CoveIconFile file) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final size = ui.Size.square(file.px.toDouble());
  final painter = CoveAppIconPainter(
    background: file.background,
    loopColor: V3Colors.paper,
    loopWidthFraction: file.loopWidthFraction,
    cornerFraction: file.cornerFraction,
  );
  painter.paint(canvas, size);
  final image = await recorder.endRecording().toImage(file.px, file.px);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}
