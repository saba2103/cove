import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../theme/v3_tokens.dart';

/// The Cove loop (change log 04 and 07, 5 Dec art with the wider cut).
///
/// Every number here is read from `06-changes-after-handoff/04-logo/*.svg` and
/// the prototype's `src/logo.js`; nothing is redrawn from screenshots.
/// V3.12d draws the launch pen along [cCentreLine], [linkCentreLine] and
/// [oCentreLine], masked over [loop].
@immutable
class CoveLogoGeometry {
  const CoveLogoGeometry._();

  /// The loop alone (c, link and o as one filled shape), viewBox [markSize].
  static const String loopData =
      'M66.2608 5.06617C71.2041 1.54039 77.1837 -0.235036 83.2501 0.0232017C89.3165 0.281583 95.1234 2.55868 99.7491 6.49195C104.375 10.4253 107.555 15.791 108.785 21.7371C110.015 27.683 109.225 33.8704 106.539 39.3162C103.854 44.7617 99.4259 49.1546 93.96 51.7986C88.4939 54.4425 82.3009 55.1862 76.3643 53.9109C70.8106 52.7177 65.7775 49.8218 61.96 45.6414L65.8302 38.9373C66.1182 39.3384 66.4215 39.7303 66.7403 40.1111C69.603 43.5302 73.526 45.8961 77.8858 46.8328C82.2455 47.7692 86.7935 47.2226 90.8077 45.281C94.8218 43.3393 98.0737 40.1132 100.046 36.114C102.018 32.1147 102.599 27.5705 101.695 23.2039C100.792 18.8373 98.4566 14.8962 95.0596 12.0076C91.6626 9.11907 87.3975 7.44646 82.9425 7.2566C78.5307 7.0688 74.181 8.34622 70.5714 10.8855C69.0162 11.9887 67.0717 14.2819 64.7803 17.6687C62.5314 20.9928 60.2054 24.9713 57.8009 29.0867C55.4281 33.1477 52.9757 37.3469 50.5665 40.908C48.3279 44.2167 45.8749 47.3599 43.2784 49.3084L43.2833 49.3142C43.1663 49.3992 43.048 49.4822 42.9298 49.5652C42.9182 49.5733 42.9071 49.5825 42.8956 49.5906L42.8946 49.5896C38.4316 52.7144 33.1317 54.433 27.6768 54.5164C22.063 54.6021 16.5589 52.9526 11.918 49.7927C7.27722 46.6328 3.72485 42.1167 1.74715 36.8621C-0.230443 31.6075 -0.537501 25.8699 0.868243 20.4343C2.27404 14.9987 5.32445 10.1299 9.60164 6.49293C13.8789 2.85594 19.1748 0.627821 24.7657 0.114022C30.3566 -0.399714 35.9705 0.826227 40.8389 3.62281C43.2953 5.03389 45.5008 6.81129 47.3888 8.87867L43.5186 15.5818C41.8602 13.273 39.7221 11.3303 37.2325 9.90016C33.6572 7.84642 29.5347 6.9468 25.4288 7.32398C21.3228 7.70131 17.4323 9.33751 14.2911 12.0086C11.1502 14.6795 8.91044 18.2552 7.87801 22.2468C6.84561 26.2388 7.07112 30.4532 8.52352 34.3123C9.97598 38.1712 12.5851 41.4878 15.9932 43.8084C19.4014 46.1288 23.4429 47.3399 27.5655 47.2771C31.6195 47.2152 35.5556 45.9212 38.8575 43.574C40.3992 42.4498 42.318 40.1805 44.5704 36.8513C46.8193 33.5272 49.1453 29.5488 51.5499 25.4334C53.9226 21.3725 56.3741 17.173 58.7833 13.6121C61.0768 10.222 63.5953 7.00559 66.2628 5.07008L66.2608 5.06617Z';

  /// The e of the lockup, viewBox [lockupSize].
  static const String eData =
      'M179.074 54.520C174.315 54.520 169.555 53.296 165.337 50.848C161.258 48.399 157.963 45.123 155.467 41.020C153.056 36.882 151.835 32.312 151.811 27.312C151.824 23.519 152.534 19.984 153.937 16.708C155.368 13.397 157.314 10.501 159.771 8.018C162.299 5.500 165.212 3.535 168.498 2.121C171.860 0.707 175.522 0.000 179.074 0.000C182.902 0.000 186.748 0.759 190.187 2.276C193.580 3.793 196.515 5.914 198.977 8.638C201.437 11.363 203.297 14.553 204.552 18.208C205.810 21.863 206.336 25.812 206.124 30.053L159.473 30.053C159.915 33.330 160.994 36.261 162.703 38.847C164.464 41.434 166.673 43.485 169.321 45.003C172.012 46.486 175.147 47.244 179.074 47.279C183.342 47.279 186.624 46.382 189.466 44.589C192.328 42.796 194.649 40.330 196.414 37.192L203.721 38.899C201.511 43.485 198.217 47.244 193.850 50.175C189.370 53.072 184.247 54.520 179.074 54.520ZM159.268 24.208L198.828 24.208C198.559 21.001 197.531 18.070 195.750 15.415C193.983 12.725 191.717 10.587 188.960 9.001C186.188 7.380 183.012 6.569 179.074 6.569C175.136 6.569 171.979 7.362 169.244 8.949C166.521 10.501 164.272 12.621 162.505 15.311C160.757 17.967 159.677 20.932 159.268 24.208Z';

  /// The v of the lockup, viewBox [lockupSize].
  static const String vData =
      'M135.637 53.175L126.293 53.175L107.131 1.293L114.953 1.293L130.965 44.692L146.977 1.293L154.799 1.293L135.637 53.175Z';

  /// The link's centre line (logo.js `L_D`), tangent to both circles.
  static const String linkCentreLineData =
      'M40.8193 46.6248C49.4204 40.6022 59.9296 13.9178 68.5307 7.8952';

  static const Size markSize = Size(109.35, 54.52);
  static const Size lockupSize = Size(206.17, 54.52);

  /// Centre-line radius of the c, o and e bowls.
  static const double centreLineRadius = 23.64;

  /// One even stroke.
  static const double stroke = 7.24;

  /// Outer radius (`centreLineRadius + stroke / 2`), half the height.
  static const double outerRadius = 27.26;

  static const Offset cCentre = Offset(27.26, 27.26);
  static const Offset oCentre = Offset(82.09, 27.26);
  static double get centreDistance => oCentre.dx - cCentre.dx; // 54.83

  /// The point the mark turns about: turn it 180° here and it lands on itself.
  static const Offset symmetryCentre = Offset(54.675, 27.26);

  /// Both ends are cut at 60° from the horizontal, parallel to the link.
  static const double cutAngleDegrees = 60;

  /// The wider cut (07): ±15.5° between the c and the link, gap 11.9 units.
  static const double cutSpreadDegrees = 15.5;
  static const double cutGap = 11.9;

  /// The c's cut end (the straight edge in [loopData]), top to bottom.
  static const (Offset, Offset) cCut =
      (Offset(47.3888, 8.87867), Offset(43.5186, 15.5818));

  /// The o's cut end.
  static const (Offset, Offset) oCut =
      (Offset(61.96, 45.6414), Offset(65.8302, 38.9373));

  /// The launch pen (logo.js): a butt-capped stroke `stroke + 3` wide.
  static const double penWidth = stroke + 3;

  /// Pen angles on the c (336° back round to 54°) and the o (234° to 516°).
  static const (double, double) cPenDegrees = (336, 54);
  static const (double, double) oPenDegrees = (234, 516);

  /// Launch motion A: the v and e start this far left, behind the o.
  static const double vSlide = 62;
  static const double eSlide = 112;

  static final Path loop = parseSvgPath(loopData);
  static final Path v = parseSvgPath(vData);
  static final Path e = parseSvgPath(eData);
  static final Path linkCentreLine = parseSvgPath(linkCentreLineData);
  static final Path cCentreLine = _penArc(cCentre, cPenDegrees);
  static final Path oCentreLine = _penArc(oCentre, oPenDegrees);

  static Path _penArc(Offset centre, (double, double) degrees) {
    final (a0, a1) = degrees;
    final rad = math.pi / 180;
    return Path()
      ..addArc(
        Rect.fromCircle(center: centre, radius: centreLineRadius),
        a0 * rad,
        (a1 - a0) * rad,
      );
  }
}

/// Parses the absolute `M`, `L`, `C` and `Z` commands the logo art uses.
Path parseSvgPath(String data) {
  final tokens =
      RegExp(r'[MLCZ]|-?(?:\d+\.?\d*|\.\d+)(?:e-?\d+)?').allMatches(data);
  final path = Path();
  var command = '';
  final nums = <double>[];
  void flush() {
    switch (command) {
      case 'M':
        for (var i = 0; i + 1 < nums.length; i += 2) {
          i == 0
              ? path.moveTo(nums[i], nums[i + 1])
              : path.lineTo(nums[i], nums[i + 1]);
        }
      case 'L':
        for (var i = 0; i + 1 < nums.length; i += 2) {
          path.lineTo(nums[i], nums[i + 1]);
        }
      case 'C':
        for (var i = 0; i + 5 < nums.length; i += 6) {
          path.cubicTo(nums[i], nums[i + 1], nums[i + 2], nums[i + 3],
              nums[i + 4], nums[i + 5]);
        }
    }
    nums.clear();
  }

  for (final m in tokens) {
    final t = m.group(0)!;
    if ('MLCZ'.contains(t)) {
      flush();
      command = t;
      if (t == 'Z') path.close();
    } else {
      nums.add(double.parse(t));
    }
  }
  flush();
  return path;
}

/// The logo as vector paths: the full lockup, or the loop alone.
class CoveLogo extends StatelessWidget {
  final bool _lockup;
  final double _extent;
  final Color color;

  /// Outside stroke in logical pixels that thickens the loop (07: 0.22 on the
  /// nav, 0.017 × font size between the names).
  final double outline;

  /// Read as this label when set; otherwise left out of semantics.
  final String? semanticLabel;

  /// The word "cove": 206.17 × 54.52 scaled to [height].
  const CoveLogo.lockup({
    super.key,
    required double height,
    this.color = V3Colors.ink,
    this.semanticLabel,
  })  : _lockup = true,
        _extent = height,
        outline = 0;

  /// The loop alone: 109.35 × 54.52 scaled to [width].
  const CoveLogo.mark({
    super.key,
    required double width,
    this.color = V3Colors.ink,
    this.outline = 0,
    this.semanticLabel,
  })  : _lockup = false,
        _extent = width;

  Size get size {
    if (_lockup) {
      final s = CoveLogoGeometry.lockupSize;
      return Size(_extent * s.width / s.height, _extent);
    }
    final s = CoveLogoGeometry.markSize;
    return Size(_extent, _extent * s.height / s.width);
  }

  @override
  Widget build(BuildContext context) {
    final art = CustomPaint(
      size: size,
      painter: CoveLogoPainter(
        lockup: _lockup,
        color: color,
        outline: outline,
      ),
    );
    final label = semanticLabel;
    if (label == null) return ExcludeSemantics(child: art);
    return Semantics(label: label, image: true, child: art);
  }
}

/// Paints the lockup or the loop scaled to fit the canvas width.
class CoveLogoPainter extends CustomPainter {
  final bool lockup;
  final Color color;
  final double outline;

  const CoveLogoPainter({
    required this.lockup,
    required this.color,
    this.outline = 0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final box =
        lockup ? CoveLogoGeometry.lockupSize : CoveLogoGeometry.markSize;
    final scale = size.width / box.width;
    canvas.save();
    canvas.scale(scale);
    final fill = Paint()
      ..color = color
      ..isAntiAlias = true;
    final parts = <Path>[
      CoveLogoGeometry.loop,
      if (lockup) ...[CoveLogoGeometry.v, CoveLogoGeometry.e],
    ];
    for (final p in parts) {
      canvas.drawPath(p, fill);
    }
    if (outline > 0) {
      // A stroke centred on the edge; the inner half is under the fill, so
      // what shows is an outside stroke of [outline] logical pixels.
      final stroke = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * outline / scale
        ..isAntiAlias = true;
      canvas.drawPath(CoveLogoGeometry.loop, stroke);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(CoveLogoPainter old) =>
      old.lockup != lockup || old.color != color || old.outline != outline;
}

/// The app icon (cove-app-icon.svg): a white loop on burnt, the loop 70% of
/// the icon's width, centred. [cornerFraction] rounds the square (the SVG
/// uses 27 of 120); 0 paints full bleed, 0.5 a circle.
class CoveAppIconPainter extends CustomPainter {
  final Color? background;
  final Color loopColor;
  final double loopWidthFraction;
  final double cornerFraction;

  const CoveAppIconPainter({
    this.background = V3Colors.burnt,
    this.loopColor = V3Colors.paper,
    this.loopWidthFraction = kCoveAppIconLoopWidth,
    this.cornerFraction = 0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final bg = background;
    if (bg != null) {
      final paint = Paint()..color = bg;
      final r = cornerFraction * size.shortestSide;
      if (r <= 0) {
        canvas.drawRect(Offset.zero & size, paint);
      } else {
        canvas.drawPath(roundedSquarePath(size, r), paint);
      }
    }
    final mark = CoveLogoGeometry.markSize;
    final w = size.width * loopWidthFraction;
    final scale = w / mark.width;
    final h = mark.height * scale;
    canvas.save();
    canvas.translate((size.width - w) / 2, (size.height - h) / 2);
    canvas.scale(scale);
    canvas.drawPath(
      CoveLogoGeometry.loop,
      Paint()
        ..color = loopColor
        ..isAntiAlias = true,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(CoveAppIconPainter old) =>
      old.background != background ||
      old.loopColor != loopColor ||
      old.loopWidthFraction != loopWidthFraction ||
      old.cornerFraction != cornerFraction;
}

/// The loop is 70% of the app icon's width (change log 04).
const double kCoveAppIconLoopWidth = 0.70;

/// The SVG icon's corner: 27 of 120.
const double kCoveAppIconCorner = 27 / 120;

/// A square with circular corners of radius [r], built from arcs.
Path roundedSquarePath(Size size, double r) {
  final w = size.width, h = size.height;
  final rr = math.min(r, size.shortestSide / 2);
  const q = math.pi / 2;
  return Path()
    ..moveTo(rr, 0)
    ..lineTo(w - rr, 0)
    ..arcTo(Rect.fromLTWH(w - 2 * rr, 0, 2 * rr, 2 * rr), -q, q, false)
    ..lineTo(w, h - rr)
    ..arcTo(Rect.fromLTWH(w - 2 * rr, h - 2 * rr, 2 * rr, 2 * rr), 0, q, false)
    ..lineTo(rr, h)
    ..arcTo(Rect.fromLTWH(0, h - 2 * rr, 2 * rr, 2 * rr), q, q, false)
    ..lineTo(0, rr)
    ..arcTo(Rect.fromLTWH(0, 0, 2 * rr, 2 * rr), 2 * q, q, false)
    ..close();
}

/// Saba ∞ Ancy (07, 13): the names with the loop between them at cap height
/// (0.72 em), thickened by a 0.017 × font size outside stroke. The loop is
/// burnt (V3.12s, change log 13); the names keep the caller's colour. One name
/// alone has no loop. The loop is left out of semantics; the caller labels
/// the row ("Saba and Ancy").
class CovePairNames extends StatelessWidget {
  final List<String> names;
  final TextStyle style;
  final Color loopColor;

  /// V3.12e: marks the loop so the launch can land on it.
  final GlobalKey? loopBoxKey;

  const CovePairNames({
    super.key,
    required this.names,
    required this.style,
    this.loopColor = V3Colors.burnt,
    this.loopBoxKey,
  });

  static const double loopHeightEm = 0.72;
  static const double loopOutlineEm = 0.017;
  static const double loopGapEm = 0.34;

  static const ValueKey<String> loopKey = ValueKey<String>('cove_pair_loop');

  @override
  Widget build(BuildContext context) {
    final size = style.fontSize ?? 14;
    final spans = <InlineSpan>[];
    for (var i = 0; i < names.length; i++) {
      if (i > 0) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: loopGapEm * size),
              child: _BaselineAtBottom(
                child: KeyedSubtree(
                  key: loopBoxKey,
                  child: CoveLogo.mark(
                    key: loopKey,
                    width: loopHeightEm *
                        size *
                        CoveLogoGeometry.markSize.width /
                        CoveLogoGeometry.markSize.height,
                    color: loopColor,
                    outline: loopOutlineEm * size,
                  ),
                ),
              ),
            ),
          ),
        );
      }
      spans.add(TextSpan(text: names[i]));
    }
    return Text.rich(TextSpan(style: style, children: spans));
  }
}

/// Reports its bottom edge as the baseline, so the loop sits on the line.
class _BaselineAtBottom extends SingleChildRenderObjectWidget {
  const _BaselineAtBottom({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderBaselineAtBottom();
}

class _RenderBaselineAtBottom extends RenderProxyBox {
  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      size.height;
}
