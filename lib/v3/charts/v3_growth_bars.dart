import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'v3_chart_motion.dart';

/// Green growth bars and projection chart on the Savings `Worth now` card
/// (`Chart v3/Worth growing` `486:10801` in `486:10496` and `Cove · Savings · 2 Portfolio tab`
/// `486:23678` -> `486:23715`, plus `charts.js` `growthFuture`).
///
/// Combines:
/// - Past `put in` step line ([V3Colors.graphite]) and `worth` line ([V3Colors.good])
///   up to the vertical `Today` rule + dark [V3Colors.ink] `'Today'` pill + ringed dot.
/// - Ascending `5dp`-wide ([V3Size.growthBarWidth]) green future growth bars and
///   dotted projection curve ending in a hollow [V3Colors.good] circle.
/// - All figures are caller-supplied parameters; zero data is invented.
class V3GrowthBars extends StatelessWidget {
  /// Historical invested (`put in`) amounts leading up to today.
  final List<num> pastPutIn;

  /// Historical portfolio (`worth`) amounts leading up to today.
  final List<num> pastWorth;

  /// Projected future worth values from today onward (rendered as ascending
  /// green growth bars + dotted projection line).
  final List<num> futureWorth;

  /// Maximum number of `5dp` green bars sampled across [futureWorth] (`17` in
  /// Figma `486:10807`).
  final int maxBars;

  /// Label inside the dark pill above the divider (`'Today'` by default).
  final String todayLabel;

  /// Optional projection suffix next to the formatted final worth (e.g. `"by Dec '30"`).
  final String? projectionSuffix;

  /// Optional left footer label (e.g. `"Nov '25"`).
  final String? startLabel;

  /// Optional right footer label (e.g. `'At this pace'`).
  final String? endLabel;

  /// Currency symbol used when formatting worth figures.
  final String currencySymbol;

  /// Colour for the green growth bars and worth lines (defaults to [V3Colors.good]).
  final Color barColor;

  /// Halo border colour around the Today dot (`V3Colors.paper` on white cards,
  /// `V3Colors.bg` on canvas).
  final Color dotRingColor;

  /// Canvas height for the chart area (`170dp` [V3Size.growthChartHeight] by default).
  final double height;

  /// Optional explicit screen-reader summary.
  final String? semanticLabel;

  const V3GrowthBars({
    super.key,
    required this.futureWorth,
    this.pastPutIn = const <num>[],
    this.pastWorth = const <num>[],
    this.maxBars = 17,
    this.todayLabel = 'Today',
    this.projectionSuffix,
    this.startLabel,
    this.endLabel,
    this.currencySymbol = '₹',
    this.barColor = V3Colors.good,
    this.dotRingColor = V3Colors.paper,
    this.height = V3Size.growthChartHeight,
    this.semanticLabel,
  }) : assert(maxBars >= 1, 'maxBars must be at least 1');

  String _defaultSemanticLabel() {
    if (pastWorth.isEmpty && futureWorth.isEmpty) {
      return 'Savings growth chart: no values';
    }
    final parts = <String>[];
    if (pastPutIn.isNotEmpty) {
      final putStr = formatCoveCurrency(
        pastPutIn.last,
        currencySymbol,
        compact: true,
      );
      parts.add('$putStr put in');
    }
    if (pastWorth.isNotEmpty) {
      final todayStr = formatCoveCurrency(
        pastWorth.last,
        currencySymbol,
        compact: true,
      );
      parts.add('worth $todayStr today');
    }
    if (futureWorth.isNotEmpty) {
      final endStr = formatCoveCurrency(
        futureWorth.last,
        currencySymbol,
        compact: true,
      );
      final suffix = projectionSuffix != null ? ' $projectionSuffix' : '';
      parts.add('growing to $endStr$suffix');
    }
    return 'Savings worth growth: ${parts.join(', ')}';
  }

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final textDirection = Directionality.of(context);
    final projectedEndFormatted = futureWorth.isNotEmpty
        ? formatCoveCurrency(futureWorth.last, currencySymbol, compact: true)
        : null;

    return Semantics(
      container: true,
      label: semanticLabel ?? _defaultSemanticLabel(),
      excludeSemantics: true,
      child: V3ChartTween(
        target: 1.0,
        builder: (context, progress) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth.isFinite
                      ? constraints.maxWidth
                      : V3Size.contentDesignWidth;
                  return CustomPaint(
                    size: Size(width, height),
                    painter: _V3GrowthBarsPainter(
                      pastPutIn: pastPutIn,
                      pastWorth: pastWorth,
                      futureWorth: futureWorth,
                      maxBars: maxBars,
                      todayLabel: todayLabel,
                      projectedEndFormatted: projectedEndFormatted,
                      projectionSuffix: projectionSuffix,
                      barColor: barColor,
                      dotRingColor: dotRingColor,
                      progress: progress,
                      textScaler: textScaler,
                      textDirection: textDirection,
                    ),
                  );
                },
              ),
              if (startLabel != null || endLabel != null) ...[
                const SizedBox(height: V3Space.navPadding),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (startLabel != null)
                      Flexible(
                        child: Text(
                          startLabel!,
                          style: V3Text.small.copyWith(color: V3Colors.graphite),
                        ),
                      )
                    else
                      const SizedBox.shrink(),
                    if (endLabel != null)
                      Flexible(
                        child: Text(
                          endLabel!,
                          textAlign: TextAlign.right,
                          style: V3Text.small.copyWith(color: V3Colors.graphite),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _V3GrowthBarsPainter extends CustomPainter {
  final List<num> pastPutIn;
  final List<num> pastWorth;
  final List<num> futureWorth;
  final int maxBars;
  final String todayLabel;
  final String? projectedEndFormatted;
  final String? projectionSuffix;
  final Color barColor;
  final Color dotRingColor;
  final double progress;
  final TextScaler textScaler;
  final TextDirection textDirection;

  const _V3GrowthBarsPainter({
    required this.pastPutIn,
    required this.pastWorth,
    required this.futureWorth,
    required this.maxBars,
    required this.todayLabel,
    required this.projectedEndFormatted,
    required this.projectionSuffix,
    required this.barColor,
    required this.dotRingColor,
    required this.progress,
    required this.textScaler,
    required this.textDirection,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    if (pastWorth.isEmpty && futureWorth.isEmpty) return;

    // Measure 'Today' pill so top plot area clears both the pill and projection text.
    final todayPainter = TextPainter(
      text: TextSpan(
        text: todayLabel,
        style: V3Text.widgetCaps.copyWith(
          color: V3Colors.paper,
          letterSpacing: 0,
        ),
      ),
      textDirection: textDirection,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();

    final pillHeight = math.max(
      V3Size.todayPillHeight,
      todayPainter.height + V3Space.navPadding,
    );
    final pillWidth = todayPainter.width + V3Space.md;

    final plotTop = pillHeight + V3Space.lg;
    final baselineY = size.height - V3Space.xs;
    final plotHeight = math.max(24.0, baselineY - plotTop);

    var maxVal = 0.0;
    for (final v in pastPutIn) {
      maxVal = math.max(maxVal, v.toDouble());
    }
    for (final v in pastWorth) {
      maxVal = math.max(maxVal, v.toDouble());
    }
    for (final v in futureWorth) {
      maxVal = math.max(maxVal, v.toDouble());
    }
    if (maxVal <= 0) maxVal = 1.0;

    double yOf(double val) {
      final norm = (val / maxVal).clamp(0.0, 1.0);
      return baselineY - norm * plotHeight;
    }

    final hasPast = pastWorth.isNotEmpty;
    final hasFuture = futureWorth.isNotEmpty;
    final todayX = hasPast && hasFuture
        ? size.width * (120.0 / 353.0)
        : (hasPast ? size.width - V3Space.sm : 0.0);
    final rightEndX = size.width - V3Space.navPadding;

    // 1. Baseline rule (1dp line).
    canvas.drawLine(
      Offset(0.0, baselineY),
      Offset(size.width, baselineY),
      Paint()
        ..color = V3Colors.line
        ..strokeWidth = V3Size.hairline
        ..style = PaintingStyle.stroke,
    );

    // 2. Ascending 5dp green future projection bars.
    if (hasFuture) {
      final barIndices = _sampleBarIndices(futureWorth.length, maxBars);
      final futureSpanW = math.max(1.0, rightEndX - todayX);
      final maxFitBarW = barIndices.length > 1
          ? math.min(
              V3Size.growthBarWidth,
              (futureSpanW / (barIndices.length * 1.65)).clamp(2.5, V3Size.growthBarWidth),
            )
          : V3Size.growthBarWidth;

      for (var b = 0; b < barIndices.length; b++) {
        final idx = barIndices[b];
        final frac = futureWorth.length == 1
            ? 0.5
            : (idx + 1) / futureWorth.length;
        final cx = todayX + frac * futureSpanW;
        final fullBarH = math.max(
          2.0,
          baselineY - yOf(futureWorth[idx].toDouble()),
        );
        final barH = fullBarH * progress;
        final rect = Rect.fromLTWH(
          cx - maxFitBarW / 2.0,
          baselineY - barH,
          maxFitBarW,
          barH,
        );
        canvas.drawPath(
          smoothCornerPath(
            rect,
            topLeft: V3Radius.growthBar,
            topRight: V3Radius.growthBar,
            bottomLeft: 0.0,
            bottomRight: 0.0,
            smoothing: V3Radius.smoothing,
          ),
          Paint()
            ..color = barColor
            ..style = PaintingStyle.fill,
        );
      }
    }

    // 3. Past 'put in' stepped line (graphite 1.5dp) and 'worth' line (good 2.4dp).
    if (pastPutIn.length >= 2 && hasPast) {
      final stepPath = Path()..moveTo(0.0, yOf(pastPutIn.first.toDouble()));
      for (var i = 1; i < pastPutIn.length; i++) {
        final x = (i / (pastPutIn.length - 1)) * todayX;
        final prevY = yOf(pastPutIn[i - 1].toDouble());
        final currY = yOf(pastPutIn[i].toDouble());
        stepPath
          ..lineTo(x, prevY)
          ..lineTo(x, currY);
      }
      _drawClippedPath(
        canvas,
        stepPath,
        todayX * progress,
        size.height,
        Paint()
          ..color = V3Colors.graphite
          ..strokeWidth = V3Size.iconStroke
          ..style = PaintingStyle.stroke,
      );
    }

    if (hasPast) {
      final worthPath = Path()..moveTo(0.0, yOf(pastWorth.first.toDouble()));
      for (var i = 1; i < pastWorth.length; i++) {
        final x = (i / (pastWorth.length - 1)) * todayX;
        worthPath.lineTo(x, yOf(pastWorth[i].toDouble()));
      }
      if (pastWorth.length >= 2) {
        _drawClippedPath(
          canvas,
          worthPath,
          todayX * progress,
          size.height,
          Paint()
            ..color = barColor
            ..strokeWidth = 2.4
            ..strokeJoin = StrokeJoin.round
            ..strokeCap = StrokeCap.round
            ..style = PaintingStyle.stroke,
        );
      }
    }

    // 4. Dotted green future projection curve + hollow end circle.
    if (hasFuture) {
      final futurePoints = <Offset>[];
      if (hasPast) {
        futurePoints.add(Offset(todayX, yOf(pastWorth.last.toDouble())));
      }
      final futureSpanW = math.max(1.0, rightEndX - todayX);
      for (var i = 0; i < futureWorth.length; i++) {
        final frac = futureWorth.length == 1
            ? 0.5
            : (i + 1) / futureWorth.length;
        futurePoints.add(
          Offset(todayX + frac * futureSpanW, yOf(futureWorth[i].toDouble())),
        );
      }
      if (futurePoints.length >= 2) {
        final dotPaint = Paint()
          ..color = barColor
          ..strokeWidth = V3Size.arcTrackStroke
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.fill;
        final curvePath = Path()
          ..moveTo(futurePoints.first.dx, futurePoints.first.dy);
        for (var i = 1; i < futurePoints.length; i++) {
          curvePath.lineTo(futurePoints[i].dx, futurePoints[i].dy);
        }
        for (final metric in curvePath.computeMetrics()) {
          final visibleLen = metric.length * progress;
          for (var d = 0.0; d <= visibleLen; d += 5.0) {
            final tangent = metric.getTangentForOffset(d);
            if (tangent != null) {
              canvas.drawCircle(tangent.position, 1.0, dotPaint);
            }
          }
        }

        if (progress > 0.8) {
          final endPt = futurePoints.last;
          canvas.drawCircle(
            endPt,
            5.0,
            Paint()
              ..color = V3Colors.paper
              ..style = PaintingStyle.fill,
          );
          canvas.drawCircle(
            endPt,
            5.0,
            Paint()
              ..color = barColor
              ..strokeWidth = V3Size.arcTrackStroke
              ..style = PaintingStyle.stroke,
          );
        }
      }
    }

    // 5. Today vertical rule, ringed green dot, and dark 'Today' squircle pill.
    if (hasPast) {
      canvas.drawLine(
        Offset(todayX, pillHeight + V3Space.xxs),
        Offset(todayX, baselineY),
        Paint()
          ..color = V3Colors.ink
          ..strokeWidth = V3Size.hairline
          ..style = PaintingStyle.stroke,
      );

      final todayDotCenter = Offset(todayX, yOf(pastWorth.last.toDouble()));
      canvas.drawCircle(
        todayDotCenter,
        6.0,
        Paint()
          ..color = dotRingColor
          ..strokeWidth = V3Size.ringStroke
          ..style = PaintingStyle.stroke,
      );
      canvas.drawCircle(
        todayDotCenter,
        6.0,
        Paint()
          ..color = barColor
          ..style = PaintingStyle.fill,
      );

      final pillLeft = (todayX - pillWidth / 2.0)
          .clamp(0.0, math.max(0.0, size.width - pillWidth))
          .toDouble();
      final pillRect = Rect.fromLTWH(pillLeft, 0.0, pillWidth, pillHeight);
      canvas.drawPath(
        smoothCornerPath(
          pillRect,
          radius: V3Radius.todayPill,
          smoothing: V3Radius.smoothing,
        ),
        Paint()
          ..color = V3Colors.ink
          ..style = PaintingStyle.fill,
      );
      todayPainter.paint(
        canvas,
        Offset(
          pillLeft + (pillWidth - todayPainter.width) / 2.0,
          (pillHeight - todayPainter.height) / 2.0,
        ),
      );

      // 6. Optional top-right projection callout (e.g. "₹20.3L by Dec '30").
      if (projectedEndFormatted != null) {
        final calloutMaxWidth = math.max(
          0.0,
          size.width - (pillLeft + pillWidth + V3Space.sm),
        );
        TextPainter callout(bool withSuffix) => TextPainter(
          text: TextSpan(
            children: [
              TextSpan(
                text: projectedEndFormatted,
                style: V3Text.monoRow.copyWith(
                  color: V3Colors.ink,
                  fontWeight: FontWeight.w400,
                ),
              ),
              if (withSuffix && projectionSuffix != null)
                TextSpan(
                  text: ' $projectionSuffix',
                  style: V3Text.small.copyWith(color: V3Colors.graphite),
                ),
            ],
          ),
          textDirection: textDirection,
          textScaler: textScaler,
          maxLines: 1,
        )..layout(maxWidth: calloutMaxWidth);

        // Never paint a cut figure ("₹20.3" for "₹20.3L") at large text:
        // drop the "by Dec '30" suffix first, then the callout itself. The
        // chart's sentence for the screen reader always carries both (V3.6j).
        var calloutPainter = callout(true);
        if (calloutPainter.didExceedMaxLines) calloutPainter = callout(false);
        if (calloutPainter.width > 0 && !calloutPainter.didExceedMaxLines) {
          final endY = hasFuture
              ? yOf(futureWorth.last.toDouble())
              : pillHeight / 2.0;
          final calloutTop = math.max(
            0.0,
            endY - calloutPainter.height - V3Space.sm,
          );
          calloutPainter.paint(
            canvas,
            Offset(size.width - calloutPainter.width, calloutTop),
          );
        }
      }
    }
  }

  static void _drawClippedPath(
    Canvas canvas,
    Path path,
    double maxX,
    double height,
    Paint paint,
  ) {
    if (maxX <= 0) return;
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0.0, 0.0, maxX + 2.0, height));
    canvas.drawPath(path, paint);
    canvas.restore();
  }

  static List<int> _sampleBarIndices(int length, int maxBars) {
    if (length <= maxBars) {
      return List<int>.generate(length, (i) => i);
    }
    final indices = <int>[];
    for (var b = 0; b < maxBars; b++) {
      final idx = ((b / (maxBars - 1)) * (length - 1)).round();
      if (indices.isEmpty || indices.last != idx) {
        indices.add(idx);
      }
    }
    return indices;
  }

  @override
  bool shouldRepaint(covariant _V3GrowthBarsPainter oldDelegate) {
    return oldDelegate.pastPutIn != pastPutIn ||
        oldDelegate.pastWorth != pastWorth ||
        oldDelegate.futureWorth != futureWorth ||
        oldDelegate.maxBars != maxBars ||
        oldDelegate.todayLabel != todayLabel ||
        oldDelegate.projectedEndFormatted != projectedEndFormatted ||
        oldDelegate.projectionSuffix != projectionSuffix ||
        oldDelegate.barColor != barColor ||
        oldDelegate.dotRingColor != dotRingColor ||
        oldDelegate.progress != progress ||
        oldDelegate.textScaler != textScaler ||
        oldDelegate.textDirection != textDirection;
  }
}
