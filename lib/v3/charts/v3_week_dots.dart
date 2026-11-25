import 'package:flutter/widgets.dart';

import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'v3_chart_motion.dart';

/// Day status inside [V3WeekDots] (`Widget/Habits` `486:11302` / `486:11395`).
enum V3WeekDotState {
  /// Completed day: solid [V3Colors.good] circle with a white checkmark.
  ticked,

  /// Current day (not yet ticked): `2dp` [V3Colors.burnt] outline.
  today,

  /// Upcoming or unticked day: `1.5dp` accessible [V3Colors.midMark] grey outline.
  empty,
}

/// Seven-day `M T W T F S S` habit strip with `ticked` (green), `today`
/// (burnt outline), and `empty` (accessible grey outline) circles (`486:11302`).
class V3WeekDots extends StatelessWidget {
  static const List<String> _kDefaultSpokenDays = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  /// Status for each day in [dayLabels].
  final List<V3WeekDotState> states;

  /// Single-letter day labels underneath the dots (`M T W T F S S` by default).
  final List<String> dayLabels;

  /// Circle diameter (`16dp` [V3Size.weekDot] on Home widget, `28dp` on Habits page).
  final double dotSize;

  /// Optional explicit screen-reader summary.
  final String? semanticLabel;

  const V3WeekDots({
    super.key,
    required this.states,
    this.dayLabels = const <String>['M', 'T', 'W', 'T', 'F', 'S', 'S'],
    this.dotSize = V3Size.weekDot,
    this.semanticLabel,
  });

  String _defaultSemanticLabel() {
    final total = states.length;
    final tickedCount =
        states.where((s) => s == V3WeekDotState.ticked).length;
    final todayIndex = states.indexOf(V3WeekDotState.today);
    final details = <String>[];
    for (var i = 0; i < total; i++) {
      final dayName = i < _kDefaultSpokenDays.length && total == 7
          ? _kDefaultSpokenDays[i]
          : dayLabels[i];
      final statusWord = switch (states[i]) {
        V3WeekDotState.ticked => 'ticked',
        V3WeekDotState.today => 'today',
        V3WeekDotState.empty => 'empty',
      };
      details.add('$dayName $statusWord');
    }
    final todayClause = todayIndex >= 0 && todayIndex < _kDefaultSpokenDays.length && total == 7
        ? ', ${_kDefaultSpokenDays[todayIndex]} is today'
        : '';
    return 'Week progress: $tickedCount of $total days ticked$todayClause (${details.join(', ')})';
  }

  @override
  Widget build(BuildContext context) {
    assert(
      states.length == dayLabels.length,
      'states and dayLabels must have the same length',
    );
    final tickedCount =
        states.where((s) => s == V3WeekDotState.ticked).length;
    final targetProgress =
        states.isEmpty ? 0.0 : tickedCount / states.length;

    return Semantics(
      container: true,
      label: semanticLabel ?? _defaultSemanticLabel(),
      excludeSemantics: true,
      child: V3ChartTween(
        target: targetProgress,
        builder: (context, animatedProgress) {
          final fillScale = targetProgress <= 0.0
              ? 1.0
              : (animatedProgress / targetProgress).clamp(0.0, 1.0);
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < states.length; i++)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CustomPaint(
                      size: Size.square(dotSize),
                      painter: _V3WeekDotPainter(
                        state: states[i],
                        tickedScale: fillScale,
                      ),
                    ),
                    const SizedBox(height: V3Space.xs),
                    Text(
                      dayLabels[i],
                      style: V3Text.tinyCaps.copyWith(
                        color: V3Colors.graphite,
                        letterSpacing: 0,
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

class _V3WeekDotPainter extends CustomPainter {
  final V3WeekDotState state;
  final double tickedScale;

  const _V3WeekDotPainter({
    required this.state,
    required this.tickedScale,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2.0;
    if (r <= 0) return;
    final center = Offset(size.width / 2.0, size.height / 2.0);

    switch (state) {
      case V3WeekDotState.ticked:
        final currentRadius = r * tickedScale.clamp(0.0, 1.0);
        if (currentRadius <= 0) return;
        canvas.drawCircle(
          center,
          currentRadius,
          Paint()
            ..color = V3Colors.good
            ..style = PaintingStyle.fill,
        );
        if (tickedScale > 0.35) {
          final checkScale = (size.shortestSide / 16.0) * tickedScale;
          final checkPath = Path()
            ..moveTo(center.dx - 3.0 * checkScale, center.dy + 0.2 * checkScale)
            ..lineTo(center.dx - 0.8 * checkScale, center.dy + 2.3 * checkScale)
            ..lineTo(center.dx + 3.2 * checkScale, center.dy - 1.9 * checkScale);
          canvas.drawPath(
            checkPath,
            Paint()
              ..color = V3Colors.paper
              ..strokeWidth = 1.8 * (size.shortestSide / 16.0)
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round
              ..style = PaintingStyle.stroke,
          );
        }
      case V3WeekDotState.today:
        const strokeW = V3Size.arcTrackStroke;
        canvas.drawCircle(
          center,
          r - strokeW / 2.0,
          Paint()
            ..color = V3Colors.burnt
            ..strokeWidth = strokeW
            ..style = PaintingStyle.stroke,
        );
      case V3WeekDotState.empty:
        const strokeW = V3Size.iconStroke;
        canvas.drawCircle(
          center,
          r - strokeW / 2.0,
          Paint()
            ..color = V3Colors.midMark
            ..strokeWidth = strokeW
            ..style = PaintingStyle.stroke,
        );
    }
  }

  @override
  bool shouldRepaint(covariant _V3WeekDotPainter oldDelegate) {
    return oldDelegate.state != state ||
        oldDelegate.tickedScale != tickedScale;
  }
}
