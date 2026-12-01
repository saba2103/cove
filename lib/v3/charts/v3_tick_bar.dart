import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../core/shape/cove_shape.dart';
import '../theme/v3_tokens.dart';
import 'v3_chart_motion.dart';

/// A row of `1dp` ([V3Size.hairline]) vertical hairlines spaced `4dp`
/// ([V3Space.xs]) apart for spend tracks (`486:11051`), loan EMI progress
/// (`486:16930`), goal progress (`486:24198`), and income splits (`486:12096`).
///
/// Pure widget: takes [count], [filledShare], [color], and [height] directly as
/// parameters with zero data-layer access.
class V3TickBar extends StatelessWidget {
  /// Total number of vertical `1dp` hairlines to draw.
  final int count;

  /// Share (`0.0` to `1.0`) of hairlines filled from left to right.
  final double filledShare;

  /// Colour for filled hairlines (defaults to [V3Colors.ink]).
  final Color color;

  /// Colour for unfilled hairlines (defaults to [V3Colors.ghost]).
  final Color unfilledColor;

  /// Height of the vertical hairlines.
  final double height;

  /// Stroke width of each vertical tick (defaults to [V3Size.hairline] `1dp`;
  /// `1.5dp` [V3Size.iconStroke] on loan progress bars `486:17090`).
  final double strokeWidth;

  /// Clear horizontal gap between hairlines when [expand] is `false`.
  final double gap;

  /// When `true`, distributes [count] hairlines evenly across the available width.
  /// When `false` (default), spaces hairlines [gap] (`4dp`) apart and compresses
  /// only if the parent width is narrower than the natural run.
  final bool expand;

  /// Optional rounded background box (e.g. [V3Colors.mist] on `Widget/Spent`).
  final Color? trackColor;

  /// Squircle corner radius when [trackColor] is set.
  final double trackRadius;

  /// Padding inside [trackColor] when set.
  final EdgeInsetsGeometry trackPadding;

  /// Optional explicit screen-reader summary. Defaults to a spoken figure summary.
  final String? semanticLabel;

  /// Whether to animate from `0.0` to [filledShare] when first mounted.
  /// Virtualised list rows (`V3AllLoansPage`) pass `false` so recycled cells
  /// scrolling into view do not spawn concurrent animations during scroll.
  final bool animateOnMount;

  const V3TickBar({
    super.key,
    required this.count,
    required this.filledShare,
    this.color = V3Colors.ink,
    this.unfilledColor = V3Colors.ghost,
    this.height = V3Size.linkArrow,
    this.strokeWidth = V3Size.hairline,
    this.gap = V3Space.xs,
    this.expand = false,
    this.trackColor,
    this.trackRadius = V3Space.sm,
    this.trackPadding = EdgeInsets.zero,
    this.semanticLabel,
    this.animateOnMount = true,
  }) : assert(count >= 0, 'count must be non-negative');

  String _defaultSemanticLabel() {
    final clamped = filledShare.clamp(0.0, 1.0);
    final pct = (clamped * 100.0).round();
    final filledTicks = (count * clamped).round();
    return '$pct percent filled, $filledTicks of $count ticks';
  }

  @override
  Widget build(BuildContext context) {
    final clampedTarget = filledShare.clamp(0.0, 1.0);
    return Semantics(
      container: true,
      label: semanticLabel ?? _defaultSemanticLabel(),
      excludeSemantics: true,
      child: V3ChartTween(
        target: clampedTarget,
        animateOnMount: animateOnMount,
        builder: (context, animatedShare) {
          Widget bar = LayoutBuilder(
            builder: (context, constraints) {
              final naturalWidth = count <= 0
                  ? 0.0
                  : count * strokeWidth +
                      math.max(0, count - 1) * gap;
              final canvasWidth = constraints.maxWidth.isFinite
                  ? (expand
                      ? constraints.maxWidth
                      : math.min(naturalWidth, constraints.maxWidth))
                  : naturalWidth;
              return CustomPaint(
                size: Size(canvasWidth, height),
                painter: _V3TickBarPainter(
                  count: count,
                  animatedShare: animatedShare,
                  targetShare: clampedTarget,
                  color: color,
                  unfilledColor: unfilledColor,
                  strokeWidth: strokeWidth,
                  gap: gap,
                  expand: expand,
                ),
              );
            },
          );

          if (trackColor != null) {
            bar = DecoratedBox(
              decoration: CoveShape.decoration(
                trackRadius,
                color: trackColor,
                smoothing: V3Radius.smoothing,
              ),
              child: Padding(
                padding: trackPadding,
                child: bar,
              ),
            );
          }

          return bar;
        },
      ),
    );
  }
}

class _V3TickBarPainter extends CustomPainter {
  final int count;
  final double animatedShare;
  final double targetShare;
  final Color color;
  final Color unfilledColor;
  final double strokeWidth;
  final double gap;
  final bool expand;

  const _V3TickBarPainter({
    required this.count,
    required this.animatedShare,
    required this.targetShare,
    required this.color,
    required this.unfilledColor,
    required this.strokeWidth,
    required this.gap,
    required this.expand,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (count <= 0 || size.height <= 0 || size.width <= 0) return;

    final strokeW = strokeWidth;
    final naturalPitch = strokeW + gap;
    final maxFitPitch = count > 1
        ? (size.width - strokeW) / (count - 1)
        : 0.0;
    final pitch = count <= 1
        ? 0.0
        : (expand ? maxFitPitch : math.min(naturalPitch, maxFitPitch));

    final isSettled = (animatedShare - targetShare).abs() < 1e-4;
    final exactFilledCount = (count * targetShare).round();
    final exactFloat = count * animatedShare;

    final filledPaint = Paint()
      ..color = color
      ..strokeWidth = strokeW
      ..style = PaintingStyle.stroke;
    final faintPaint = Paint()
      ..color = unfilledColor
      ..strokeWidth = strokeW
      ..style = PaintingStyle.stroke;

    for (var i = 0; i < count; i++) {
      final x = strokeW / 2.0 + i * pitch;
      if (isSettled) {
        canvas.drawLine(
          Offset(x, 0),
          Offset(x, size.height),
          i < exactFilledCount ? filledPaint : faintPaint,
        );
      } else if (i < exactFloat.floor()) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), filledPaint);
      } else if (i == exactFloat.floor() && (exactFloat - i) > 0.01) {
        final partialPaint = Paint()
          ..color =
              Color.lerp(unfilledColor, color, (exactFloat - i).clamp(0.0, 1.0))!
          ..strokeWidth = strokeW
          ..style = PaintingStyle.stroke;
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), partialPaint);
      } else {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), faintPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _V3TickBarPainter oldDelegate) {
    return oldDelegate.count != count ||
        oldDelegate.animatedShare != animatedShare ||
        oldDelegate.targetShare != targetShare ||
        oldDelegate.color != color ||
        oldDelegate.unfilledColor != unfilledColor ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.gap != gap ||
        oldDelegate.expand != expand;
  }
}
