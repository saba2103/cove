import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../theme/v3_tokens.dart';
import 'v3_chart_motion.dart';

/// Colour tone for the completed (`isDone: true`) state of [V3DayRing].
enum V3DayRingDoneTone {
  /// Lit burnt flame (`#B3430F`, matching Figma `486:11381` `Widget/Habits · Done`).
  burnt,

  /// Positive green (`#56933A` [V3Colors.good]).
  good,
}

/// Circular day-countdown ring with a centred flame glyph for Habits
/// (`Widget/Habits` `486:11283`: `To do` `486:11284`, `Running out` `486:11332`,
/// and `Done` `486:11381`).
///
/// - **Not-yet state (`isDone: false`)**: `3dp` [V3Colors.line] ring track +
///   clockwise time-left arc ([V3Colors.graphite] normal, [V3Colors.burnt] when
///   [isUrgent] is `true`) + centred grey ([V3Colors.ghost]) flame glyph.
/// - **Done state (`isDone: true`)**: lit [V3Colors.burnt] or [V3Colors.good]
///   flame glyph with soft glow; countdown ring hides cleanly unless
///   [showRingWhenDone] is `true`.
class V3DayRing extends StatelessWidget {
  /// Share of today's window remaining (`0.0` to `1.0`).
  final double remainingShare;

  /// Whether the habit is completed for today.
  final bool isDone;

  /// Whether time is running short (e.g. `< 3 hours` left), switching the
  /// countdown arc to [V3Colors.burnt].
  final bool isUrgent;

  /// Colour tone when [isDone] is `true` (defaults to [V3DayRingDoneTone.burnt]
  /// per Figma `486:11388`; [V3DayRingDoneTone.good] uses [V3Colors.good]).
  final V3DayRingDoneTone doneTone;

  /// Whether to keep a full ring visible when [isDone] is `true` (defaults to
  /// `false` per Figma `486:11381` where the countdown ring disappears once done).
  final bool showRingWhenDone;

  /// Outer diameter of the ring (`85dp` [V3Size.dayRing] by default).
  final double size;

  /// Optional tap handler (e.g. to mark the habit done on Home).
  final VoidCallback? onTap;

  /// Optional human-readable remaining time (e.g. `'5h 30m left'`) included in
  /// the default spoken semantics.
  final String? timeLeftText;

  /// Optional explicit screen-reader summary.
  final String? semanticLabel;

  const V3DayRing({
    super.key,
    required this.remainingShare,
    required this.isDone,
    this.isUrgent = false,
    this.doneTone = V3DayRingDoneTone.burnt,
    this.showRingWhenDone = false,
    this.size = V3Size.dayRing,
    this.onTap,
    this.timeLeftText,
    this.semanticLabel,
  });

  String _defaultSemanticLabel() {
    if (isDone) {
      return 'Done for today';
    }
    final pct = (remainingShare.clamp(0.0, 1.0) * 100.0).round();
    final timeClause = timeLeftText != null
        ? '$timeLeftText, $pct percent of day left'
        : '$pct percent of day left';
    return isUrgent
        ? 'Not done yet, $timeClause, time running short'
        : 'Not done yet, $timeClause';
  }

  @override
  Widget build(BuildContext context) {
    final clampedRemaining = remainingShare.clamp(0.0, 1.0);
    final effectiveSize = math.max(size, V3Size.minTapTarget);

    Widget painted = V3ChartTween(
      target: clampedRemaining,
      builder: (context, animatedRemaining) {
        return V3ChartTween(
          target: isDone ? 1.0 : 0.0,
          builder: (context, doneBlend) {
            return SizedBox(
              width: effectiveSize,
              height: effectiveSize,
              child: CustomPaint(
                painter: _V3DayRingPainter(
                  remainingShare: animatedRemaining,
                  doneBlend: doneBlend,
                  isUrgent: isUrgent,
                  doneColor: switch (doneTone) {
                    V3DayRingDoneTone.burnt => V3Colors.burnt,
                    V3DayRingDoneTone.good => V3Colors.good,
                  },
                  showRingWhenDone: showRingWhenDone,
                ),
              ),
            );
          },
        );
      },
    );

    if (onTap != null) {
      painted = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: painted,
      );
    }

    return Semantics(
      container: true,
      button: onTap != null,
      toggled: onTap != null ? isDone : null,
      onTap: onTap,
      label: semanticLabel ?? _defaultSemanticLabel(),
      excludeSemantics: true,
      child: painted,
    );
  }
}

class _V3DayRingPainter extends CustomPainter {
  final double remainingShare;
  final double doneBlend;
  final bool isUrgent;
  final Color doneColor;
  final bool showRingWhenDone;

  const _V3DayRingPainter({
    required this.remainingShare,
    required this.doneBlend,
    required this.isUrgent,
    required this.doneColor,
    required this.showRingWhenDone,
  });

  /// Outer flame silhouette in `24×24` viewBox coordinates (`charts.js` line 423
  /// & Figma `486:11295` / `486:11388`).
  static Path _buildOuterFlamePath() {
    return Path()
      ..moveTo(12.0, 2.5)
      ..cubicTo(12.6, 5.6, 15.4, 7.1, 16.8, 9.7)
      ..cubicTo(18.3, 12.5, 17.9, 16.1, 15.6, 18.3)
      ..cubicTo(13.5, 20.3, 10.2, 20.7, 7.7, 19.4)
      ..cubicTo(5.0, 18.0, 3.9, 14.6, 5.0, 11.7)
      ..cubicTo(5.6, 10.1, 6.7, 9.1, 7.6, 7.8)
      ..cubicTo(7.8, 9.3, 8.5, 10.4, 9.6, 11.1)
      ..cubicTo(9.6, 8.1, 10.6, 5.0, 12.0, 2.5)
      ..close();
  }

  /// Inner flame core cutout in `24×24` viewBox coordinates (`charts.js` line 423).
  static Path _buildInnerFlamePath() {
    return Path()
      ..moveTo(12.0, 19.3)
      ..cubicTo(10.2, 19.3, 8.9, 18.0, 8.9, 16.3)
      ..cubicTo(8.9, 14.8, 10.0, 13.8, 10.8, 12.8)
      ..cubicTo(11.1, 13.8, 11.7, 14.4, 12.4, 14.8)
      ..cubicTo(12.5, 13.7, 13.0, 12.8, 13.7, 12.0)
      ..cubicTo(14.5, 13.2, 15.3, 14.4, 15.3, 15.8)
      ..cubicTo(15.3, 17.7, 13.9, 19.3, 12.0, 19.3)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final diameter = math.min(size.width, size.height);
    if (diameter <= 0) return;

    final center = Offset(size.width / 2.0, size.height / 2.0);
    final ringRadius = (diameter - V3Size.ringStroke) / 2.0;

    // 1. Ring track and remaining-time arc (or full done ring when requested).
    final ringAlpha = showRingWhenDone ? 1.0 : (1.0 - doneBlend).clamp(0.0, 1.0);
    if (ringAlpha > 0.005) {
      final trackPaint = Paint()
        ..color = V3Colors.line.withValues(alpha: ringAlpha)
        ..strokeWidth = V3Size.ringStroke
        ..style = PaintingStyle.stroke;
      canvas.drawCircle(center, ringRadius, trackPaint);

      final arcColor = showRingWhenDone && doneBlend > 0.0
          ? Color.lerp(
              isUrgent ? V3Colors.burnt : V3Colors.graphite,
              doneColor,
              doneBlend,
            )!
          : (isUrgent ? V3Colors.burnt : V3Colors.graphite);
      final sweepFraction = showRingWhenDone
          ? remainingShare + (1.0 - remainingShare) * doneBlend
          : remainingShare;

      if (sweepFraction > 0.0) {
        final arcPaint = Paint()
          ..color = arcColor.withValues(alpha: ringAlpha)
          ..strokeWidth = V3Size.ringStroke
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke;
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: ringRadius),
          -math.pi / 2.0,
          2.0 * math.pi * sweepFraction.clamp(0.0, 1.0),
          false,
          arcPaint,
        );
      }
    }

    // 2. Centred flame glyph (46dp at 85dp ring size, scaling proportionally).
    final flameSize = diameter * (V3Size.flameGlyph / V3Size.dayRing);
    final scale = flameSize / 24.0;
    final flameColor = Color.lerp(V3Colors.ghost, doneColor, doneBlend)!;

    canvas.save();
    canvas.translate(
      center.dx - flameSize / 2.0,
      center.dy - flameSize / 2.0,
    );
    canvas.scale(scale, scale);

    final outerFlame = _buildOuterFlamePath();
    final innerFlame = _buildInnerFlamePath();

    // Soft warm glow behind the lit flame (matching Figma 486:11388 & charts.js).
    if (doneBlend > 0.01) {
      final glowPaint = Paint()
        ..color = doneColor.withValues(alpha: 0.42 * doneBlend)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.3)
        ..style = PaintingStyle.fill;
      canvas.drawPath(outerFlame, glowPaint);
    }

    canvas.drawPath(
      outerFlame,
      Paint()
        ..color = flameColor
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      innerFlame,
      Paint()
        ..color = V3Colors.paper
        ..style = PaintingStyle.fill,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _V3DayRingPainter oldDelegate) {
    return oldDelegate.remainingShare != remainingShare ||
        oldDelegate.doneBlend != doneBlend ||
        oldDelegate.isUrgent != isUrgent ||
        oldDelegate.doneColor != doneColor ||
        oldDelegate.showRingWhenDone != showRingWhenDone;
  }
}
