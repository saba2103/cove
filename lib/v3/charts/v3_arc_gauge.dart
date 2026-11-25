import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'v3_chart_motion.dart';

/// Wide shallow circular-chord arc gauge with a filled segment, optional
/// next-instalment notch, optional centre readout, and left/right labels
/// (`Widget/Goals` `486:11155` inside `Home` `486:11462` and `Charts and widgets kit` `486:10496`).
class V3ArcGauge extends StatelessWidget {
  /// Share filled (`0.0` to `1.0`).
  final double progress;

  /// Optional share (`0.0` to `1.0`) where the next instalment lands, splitting
  /// the background track with a small gap (`486:11155`).
  final double? nextShare;

  /// Left caption label (e.g. `'Goal'`).
  final String leftLabel;

  /// Optional left mono value beneath [leftLabel] (e.g. `'₹40,000'`).
  final String? leftValue;

  /// Right caption label (e.g. `'By when'`).
  final String rightLabel;

  /// Optional right value beneath [rightLabel] (e.g. `'Jan 2027'`).
  final String? rightValue;

  /// Optional centre readout nestled under the crown of the arc (e.g. `CoveAmount`).
  final Widget? center;

  /// Optional plain text figure used for default spoken semantics when [center] is a widget.
  final String? centerSemanticValue;

  /// Filled arc colour (defaults to [V3Colors.good]).
  final Color fillColor;

  /// Unfilled track colour (defaults to [V3Colors.line]).
  final Color trackColor;

  /// Optional explicit screen-reader summary.
  final String? semanticLabel;

  const V3ArcGauge({
    super.key,
    required this.progress,
    required this.leftLabel,
    required this.rightLabel,
    this.nextShare,
    this.leftValue,
    this.rightValue,
    this.center,
    this.centerSemanticValue,
    this.fillColor = V3Colors.good,
    this.trackColor = V3Colors.line,
    this.semanticLabel,
  });

  String _defaultSemanticLabel() {
    final pct = (progress.clamp(0.0, 1.0) * 100.0).round();
    final head = centerSemanticValue != null
        ? '$centerSemanticValue, $pct percent'
        : '$pct percent filled';
    final leftPart =
        leftValue != null ? '$leftLabel $leftValue' : leftLabel;
    final rightPart =
        rightValue != null ? '$rightLabel $rightValue' : rightLabel;
    return '$head. $leftPart. $rightPart';
  }

  @override
  Widget build(BuildContext context) {
    final clampedTarget = progress.clamp(0.0, 1.0);
    return Semantics(
      container: true,
      label: semanticLabel ?? _defaultSemanticLabel(),
      excludeSemantics: true,
      child: V3ChartTween(
        target: clampedTarget,
        builder: (context, animatedProgress) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth.isFinite
                      ? constraints.maxWidth
                      : V3Size.contentDesignWidth;
                  // Match Figma 486:11155 proportion (sagitta 54 at W=321),
                  // capped gently on wide viewports so the arch stays sleek.
                  final sagitta =
                      (width * (54.0 / 321.0)).clamp(36.0, 60.0);
                  final arcBoxHeight = sagitta + V3Space.cardPadding;

                  return SizedBox(
                    width: width,
                    height: arcBoxHeight,
                    child: Stack(
                      alignment: Alignment.bottomCenter,
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _V3ArcGaugePainter(
                              progress: animatedProgress,
                              nextShare: nextShare?.clamp(0.0, 1.0),
                              sagitta: sagitta,
                              fillColor: fillColor,
                              trackColor: trackColor,
                            ),
                          ),
                        ),
                        if (center != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: V3Space.xxs),
                            child: center,
                          ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: V3Space.sm),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _ArcEndpointColumn(
                      label: leftLabel,
                      value: leftValue,
                      alignEnd: false,
                    ),
                  ),
                  const SizedBox(width: V3Space.sm),
                  Expanded(
                    child: _ArcEndpointColumn(
                      label: rightLabel,
                      value: rightValue,
                      alignEnd: true,
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ArcEndpointColumn extends StatelessWidget {
  final String label;
  final String? value;
  final bool alignEnd;

  const _ArcEndpointColumn({
    required this.label,
    required this.value,
    required this.alignEnd,
  });

  @override
  Widget build(BuildContext context) {
    final align = alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    final textAlign = alignEnd ? TextAlign.right : TextAlign.left;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: align,
      children: [
        Text(
          label,
          textAlign: textAlign,
          style: V3Text.small.copyWith(color: V3Colors.graphite),
        ),
        if (value != null) ...[
          const SizedBox(height: V3Space.xxs),
          Text(
            value!,
            textAlign: textAlign,
            style: V3Text.monoRow.copyWith(
              color: V3Colors.ink,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ],
    );
  }
}

class _V3ArcGaugePainter extends CustomPainter {
  final double progress;
  final double? nextShare;
  final double sagitta;
  final Color fillColor;
  final Color trackColor;

  const _V3ArcGaugePainter({
    required this.progress,
    required this.nextShare,
    required this.sagitta,
    required this.fillColor,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const strokeInset = V3Size.arcFillStroke / 2.0 + 1.0;
    final chordWidth = math.max(16.0, size.width - strokeInset * 2.0);
    final s = math.max(8.0, sagitta);
    const topY = strokeInset + V3Space.xs;
    final r = (chordWidth * chordWidth / 4.0 + s * s) / (2.0 * s);
    final cx = size.width / 2.0;
    final cy = topY + r;

    final startAngle = math.atan2(topY + s - cy, -chordWidth / 2.0);
    final endAngle = math.atan2(topY + s - cy, chordWidth / 2.0);
    final totalSweep = endAngle - startAngle;
    final arcRect = Rect.fromCircle(center: Offset(cx, cy), radius: r);

    final trackPaint = Paint()
      ..color = trackColor
      ..strokeWidth = V3Size.arcTrackStroke
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const notchGap = 0.016;
    final fn = nextShare;
    if (fn != null && fn > notchGap && fn < 1.0 - notchGap) {
      final firstEnd = math.max(0.0, fn - notchGap);
      final secondStart = math.min(1.0, fn + notchGap);
      if (firstEnd > 0) {
        canvas.drawArc(
          arcRect,
          startAngle,
          totalSweep * firstEnd,
          false,
          trackPaint,
        );
      }
      if (secondStart < 1.0) {
        canvas.drawArc(
          arcRect,
          startAngle + totalSweep * secondStart,
          totalSweep * (1.0 - secondStart),
          false,
          trackPaint,
        );
      }
    } else {
      canvas.drawArc(arcRect, startAngle, totalSweep, false, trackPaint);
    }

    if (progress > 0.0) {
      final fillPaint = Paint()
        ..color = fillColor
        ..strokeWidth = V3Size.arcFillStroke
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        arcRect,
        startAngle,
        totalSweep * progress.clamp(0.0, 1.0),
        false,
        fillPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _V3ArcGaugePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.nextShare != nextShare ||
        oldDelegate.sagitta != sagitta ||
        oldDelegate.fillColor != fillColor ||
        oldDelegate.trackColor != trackColor;
  }
}
