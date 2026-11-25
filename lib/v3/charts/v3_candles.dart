import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../core/shape/cove_shape.dart';
import '../theme/v3_tokens.dart';
import 'v3_chart_motion.dart';

/// Loan-free descending staircase of rounded candle bars (`Widget/Loan-free`
/// `486:11123` / `486:11130` and `charts.js` `loanFreeWidget`):
/// - **Faint paid** (`i < paidCount`, `0.30` opacity)
/// - **Solid to go** (`paidCount <= i < paidCount + solidCount`, `1.0` opacity,
///   with an indicator dot above the current period when [showCurrentDot] is `true`)
/// - **Soft far future** (`i >= paidCount + solidCount`, `0.62` opacity)
///
/// Use `V3Candles.onBurnt(...)` (white [V3Colors.paper] bars) inside the burnt
/// `Loan-free` card (`486:11123`), or the default constructor ([V3Colors.burnt]
/// bars) on light `paper` / `bg` surfaces.
class V3Candles extends StatelessWidget {
  /// Remaining instalments or loan balance at the start of each period.
  final List<num> counts;

  /// Number of leading periods already paid (drawn faint).
  final int paidCount;

  /// Number of near-term unpaid periods drawn at full solid opacity (`1` by
  /// default to match Figma `486:11130`; pass `> 1` for a wider solid near-term
  /// block before the soft far-future periods).
  final int solidCount;

  /// Base bar colour (`V3Colors.paper` on burnt cards, `V3Colors.burnt` on light ground).
  final Color color;

  /// Whether to draw the `6.3dp` indicator dot `2.2dp` above the first unpaid bar.
  final bool showCurrentDot;

  /// Total chart height (`39dp` [V3Size.candleChartHeight] by default).
  final double height;

  /// Preferred candle width (`7dp` [V3Size.candleWidth] by default, compressed
  /// automatically if many periods sit inside a narrow container).
  final double barWidth;

  /// Optional explicit screen-reader summary.
  final String? semanticLabel;

  const V3Candles({
    super.key,
    required this.counts,
    this.paidCount = 0,
    this.solidCount = 1,
    this.color = V3Colors.burnt,
    this.showCurrentDot = true,
    this.height = V3Size.candleChartHeight,
    this.barWidth = V3Size.candleWidth,
    this.semanticLabel,
  }) : assert(paidCount >= 0, 'paidCount must be non-negative'),
       assert(solidCount >= 1, 'solidCount must be at least 1');

  /// Convenience constructor for the burnt `Loan-free` Home card (`486:11123`),
  /// where every candle and the current-period dot are rendered in [V3Colors.paper].
  const V3Candles.onBurnt({
    super.key,
    required this.counts,
    this.paidCount = 0,
    this.solidCount = 1,
    this.showCurrentDot = true,
    this.height = V3Size.candleChartHeight,
    this.barWidth = V3Size.candleWidth,
    this.semanticLabel,
  }) : color = V3Colors.paper,
       assert(paidCount >= 0, 'paidCount must be non-negative'),
       assert(solidCount >= 1, 'solidCount must be at least 1');

  String _defaultSemanticLabel() {
    if (counts.isEmpty) return 'Loan-free staircase: no periods';
    final n = counts.length;
    final clampedPaid = paidCount.clamp(0, n);
    final remainingPeriods = n - clampedPaid;
    if (remainingPeriods <= 0) {
      return 'Loan-free staircase: all $n periods paid';
    }
    final currentVal = counts[clampedPaid];
    final lastVal = counts.last;
    return 'Loan-free staircase: $n periods, $clampedPaid paid, $remainingPeriods to go from $currentVal down to $lastVal';
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: semanticLabel ?? _defaultSemanticLabel(),
      excludeSemantics: true,
      child: V3ChartTween(
        target: 1.0,
        builder: (context, progress) {
          return LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : V3Size.contentDesignWidth;
              return CustomPaint(
                size: Size(width, height),
                painter: _V3CandlesPainter(
                  counts: counts,
                  paidCount: paidCount,
                  solidCount: solidCount,
                  color: color,
                  showCurrentDot: showCurrentDot,
                  barWidth: barWidth,
                  progress: progress,
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _V3CandlesPainter extends CustomPainter {
  final List<num> counts;
  final int paidCount;
  final int solidCount;
  final Color color;
  final bool showCurrentDot;
  final double barWidth;
  final double progress;

  const _V3CandlesPainter({
    required this.counts,
    required this.paidCount,
    required this.solidCount,
    required this.color,
    required this.showCurrentDot,
    required this.barWidth,
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (counts.isEmpty || size.width <= 0 || size.height <= 0) return;

    final n = counts.length;
    final maxCount = counts.fold<double>(
      0.0,
      (prev, e) => math.max(prev, e.toDouble()),
    );
    final denom = maxCount > 0 ? maxCount : 1.0;

    // Reserve 8.5dp top headroom when the 6.3dp current-period dot + 2.2dp gap is shown.
    const dotRadius = 3.15;
    const dotGap = 2.2;
    final topHeadroom =
        (showCurrentDot && paidCount < n) ? (dotRadius * 2.0 + dotGap) : 0.0;
    final maxBarHeight = math.max(5.4, size.height - topHeadroom);
    const minBarHeight = 5.4;

    final effectiveBarWidth = n == 1
        ? math.min(barWidth, size.width)
        : math.min(barWidth, size.width / (n * 1.45));
    final gap = n > 1 ? (size.width - n * effectiveBarWidth) / (n - 1) : 0.0;

    for (var i = 0; i < n; i++) {
      final share = (counts[i].toDouble() / denom).clamp(0.0, 1.0);
      final targetH = math.max(minBarHeight, share * maxBarHeight);
      final h = targetH * progress;
      if (h <= 0.0) continue;

      final x = i * (effectiveBarWidth + gap);
      final y = size.height - h;

      final double alpha;
      if (i < paidCount) {
        alpha = 0.30; // Faint paid
      } else if (i < paidCount + solidCount) {
        alpha = 1.0; // Solid to go
      } else {
        alpha = 0.62; // Soft far future
      }

      final rect = Rect.fromLTWH(x, y, effectiveBarWidth, h);
      final barRadius = math.min(effectiveBarWidth, h) / 2.0;
      canvas.drawPath(
        smoothCornerPath(
          rect,
          radius: barRadius,
          smoothing: V3Radius.smoothing,
        ),
        Paint()
          ..color = color.withValues(alpha: alpha)
          ..style = PaintingStyle.fill,
      );

      if (showCurrentDot && i == paidCount && progress > 0.25) {
        final dotAlpha = ((progress - 0.25) / 0.75).clamp(0.0, 1.0);
        final dotCenter = Offset(
          x + effectiveBarWidth / 2.0,
          math.max(dotRadius, y - dotGap - dotRadius),
        );
        canvas.drawCircle(
          dotCenter,
          dotRadius,
          Paint()
            ..color = color.withValues(alpha: dotAlpha)
            ..style = PaintingStyle.fill,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _V3CandlesPainter oldDelegate) {
    return oldDelegate.counts != counts ||
        oldDelegate.paidCount != paidCount ||
        oldDelegate.solidCount != solidCount ||
        oldDelegate.color != color ||
        oldDelegate.showCurrentDot != showCurrentDot ||
        oldDelegate.barWidth != barWidth ||
        oldDelegate.progress != progress;
  }
}
