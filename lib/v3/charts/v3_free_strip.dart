import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../core/shape/cove_shape.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'v3_chart_motion.dart';

/// Slot classification along the `6 AM` to `11 PM` day strip (`486:26294`).
enum V3TimeSlotKind {
  /// Unscheduled / past quiet window (`14dp` in [V3Colors.ghost]).
  quiet,

  /// Scheduled plan (`30dp` in [V3Colors.ink]).
  plan,

  /// Daily routine or habit (`20dp` in [V3Colors.graphite]).
  routine,

  /// Window where both partners are free together (`27dp` in [V3Colors.good]).
  freeTogether,

  /// Busy on the Calendar Day strip (`20dp` in [V3Colors.ghost]; 486:26490).
  busy,
}

/// An axis label at [fraction] (0 is the first slot, 1 the last).
typedef V3FreeStripMark = ({double fraction, String label});

/// Full-day `6 AM` to `11 PM` vertical tick strip (`Cove · Time` `486:26276` ->
/// `486:26294` and `Calendar · Day` `486:26489`) encoding `plans` ([V3Colors.ink]),
/// `routines` ([V3Colors.graphite]), `free together` ([V3Colors.good]), `quiet`
/// ([V3Colors.ghost]), and `now` ([V3Colors.burnt]) by both colour and height.
class V3FreeStrip extends StatelessWidget {
  /// Ordered time slots spanning [startHour] to [endHour].
  final List<V3TimeSlotKind> slots;

  /// Optional index into [slots] marking the current moment (`34dp` [V3Colors.burnt]).
  final int? nowIndex;

  /// Start hour on the 24-hour clock (`6` = `6 AM` by default).
  final int startHour;

  /// End hour on the 24-hour clock (`23` = `11 PM` by default).
  final int endHour;

  /// Height of the tick strip (`34dp` [V3Size.freeStripHeight] by default).
  final double stripHeight;

  /// Whether slots before [nowIndex] fade to [V3Colors.ghost] (`486:26294`).
  final bool dimBeforeNow;

  /// Whether to render the `6 AM · 12 · 6 PM · 11 PM` axis labels below the strip.
  final bool showAxisLabels;

  /// Whether to render the `Plans · Routines · Free together · Now` legend below.
  final bool showLegend;

  /// Optional explicit screen-reader summary.
  final String? semanticLabel;

  /// Axis labels that replace the default hour marks (Calendar Day: `7`,
  /// `8`, `9`, `10 PM`; 486:26539).
  final List<V3FreeStripMark>? axisMarks;

  const V3FreeStrip({
    super.key,
    required this.slots,
    this.nowIndex,
    this.startHour = 6,
    this.endHour = 23,
    this.stripHeight = V3Size.freeStripHeight,
    this.dimBeforeNow = true,
    this.showAxisLabels = true,
    this.showLegend = false,
    this.semanticLabel,
    this.axisMarks,
  }) : assert(endHour > startHour, 'endHour must be greater than startHour');

  static String _formatHour(int hour24, {required bool withMeridiem}) {
    final wrapped = ((hour24 % 24) + 24) % 24;
    final h12 = wrapped % 12 == 0 ? 12 : wrapped % 12;
    if (!withMeridiem) return '$h12';
    return '$h12${wrapped >= 12 ? ' PM' : ' AM'}';
  }

  String _formatNowClock() {
    if (nowIndex == null || slots.isEmpty) return '';
    final idx = nowIndex!.clamp(0, slots.length - 1);
    final fraction = slots.length > 1 ? idx / (slots.length - 1) : 0.0;
    final hour24 = startHour + fraction * (endHour - startHour);
    final totalMins = (hour24 * 60.0).round();
    final h24 = (totalMins ~/ 60) % 24;
    final mins = totalMins % 60;
    final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    final meridiem = h24 >= 12 ? 'PM' : 'AM';
    return mins == 0
        ? '$h12 $meridiem'
        : '$h12:${mins.toString().padLeft(2, '0')} $meridiem';
  }

  String _defaultSemanticLabel() {
    final startStr = _formatHour(startHour, withMeridiem: true);
    final endStr = _formatHour(endHour, withMeridiem: true);
    if (slots.isEmpty) {
      return 'Day timeline from $startStr to $endStr: no slots';
    }
    var planCount = 0;
    var routineCount = 0;
    var freeCount = 0;
    for (final s in slots) {
      switch (s) {
        case V3TimeSlotKind.plan:
          planCount++;
        case V3TimeSlotKind.routine:
          routineCount++;
        case V3TimeSlotKind.freeTogether:
          freeCount++;
        case V3TimeSlotKind.quiet:
        case V3TimeSlotKind.busy:
          break;
      }
    }
    final nowClause = nowIndex != null ? ', now at ${_formatNowClock()}' : '';
    return 'Day timeline from $startStr to $endStr: $planCount plans, $routineCount routines, $freeCount free together$nowClause';
  }

  @override
  Widget build(BuildContext context) {
    final axisMarks = this.axisMarks ?? _buildAxisMarks();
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
                    size: Size(width, stripHeight),
                    painter: _V3FreeStripPainter(
                      slots: slots,
                      nowIndex: nowIndex,
                      dimBeforeNow: dimBeforeNow,
                      progress: progress,
                    ),
                  );
                },
              ),
              if (showAxisLabels && axisMarks.isNotEmpty) ...[
                const SizedBox(height: V3Space.xs),
                _FreeStripAxisRow(marks: axisMarks),
              ],
              if (showLegend) ...[
                const SizedBox(height: V3Space.sm),
                Wrap(
                  spacing: V3Space.cardPadding,
                  runSpacing: V3Space.navPadding,
                  children: [
                    const V3FreeStripLegendItem(
                      color: V3Colors.ink,
                      label: 'Plans',
                    ),
                    const V3FreeStripLegendItem(
                      color: V3Colors.graphite,
                      label: 'Routines',
                    ),
                    const V3FreeStripLegendItem(
                      color: V3Colors.good,
                      label: 'Free together',
                    ),
                    if (nowIndex != null)
                      const V3FreeStripLegendItem(
                        color: V3Colors.burnt,
                        label: 'Now',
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

  List<V3FreeStripMark> _buildAxisMarks() {
    final span = math.max(1, endHour - startHour);
    V3FreeStripMark at(int hour, String label) =>
        (fraction: (hour - startHour) / span, label: label);
    return <V3FreeStripMark>[
      at(startHour, _formatHour(startHour, withMeridiem: true)),
      if (startHour < 12 && endHour > 12) at(12, '12'),
      if (startHour < 18 && endHour > 18) at(18, '6 PM'),
      at(endHour, _formatHour(endHour, withMeridiem: true)),
    ];
  }
}

class _FreeStripAxisRow extends StatelessWidget {
  final List<V3FreeStripMark> marks;

  const _FreeStripAxisRow({required this.marks});

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final textDirection = Directionality.of(context);
    final style = V3Text.monoSmall.copyWith(color: V3Colors.midText);
    final rowHeight = textScaler.scale(style.fontSize ?? 13.0) * 1.3;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : V3Size.contentDesignWidth;
        return CustomPaint(
          size: Size(width, rowHeight),
          painter: _FreeStripAxisPainter(
            marks: marks,
            style: style,
            textScaler: textScaler,
            textDirection: textDirection,
          ),
        );
      },
    );
  }
}

class _FreeStripAxisPainter extends CustomPainter {
  final List<V3FreeStripMark> marks;
  final TextStyle style;
  final TextScaler textScaler;
  final TextDirection textDirection;

  const _FreeStripAxisPainter({
    required this.marks,
    required this.style,
    required this.textScaler,
    required this.textDirection,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final painters = [
      for (final m in marks)
        TextPainter(
          text: TextSpan(text: m.label, style: style),
          textDirection: textDirection,
          textScaler: textScaler,
          maxLines: 1,
        )..layout(),
    ];
    // The last mark is pinned right; a middle mark that would touch either
    // neighbour is dropped (large text on narrow screens).
    final lastLeft = painters.isEmpty
        ? size.width
        : math.max(0.0, size.width - painters.last.width);
    var prevRight = -double.infinity;

    for (var i = 0; i < marks.length; i++) {
      final tp = painters[i];
      final isLast = i == marks.length - 1;
      final fraction = marks[i].fraction.clamp(0.0, 1.0);
      final double left;
      if (i == 0 && fraction == 0.0) {
        left = 0.0;
      } else if (isLast && fraction == 1.0) {
        left = lastLeft;
      } else {
        left = (fraction * size.width - tp.width / 2.0).clamp(
          0.0,
          math.max(0.0, size.width - tp.width),
        );
      }

      // The last mark only yields to its left neighbour (it used to test
      // itself against lastLeft and vanish when it sat short of the end).
      if (!(isLast && fraction == 1.0) &&
          i != 0 &&
          (left < prevRight + V3Space.xs ||
              (!isLast && left + tp.width + V3Space.xs > lastLeft))) {
        continue;
      }
      tp.paint(canvas, Offset(left, 0.0));
      prevRight = left + tp.width;
    }
  }

  @override
  bool shouldRepaint(covariant _FreeStripAxisPainter oldDelegate) {
    return oldDelegate.marks != marks ||
        oldDelegate.style != style ||
        oldDelegate.textScaler != textScaler ||
        oldDelegate.textDirection != textDirection;
  }
}

/// One key entry under a free strip: a short bar and its word.
class V3FreeStripLegendItem extends StatelessWidget {
  final Color color;
  final String label;

  const V3FreeStripLegendItem({
    super.key,
    required this.color,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: CoveShape.decoration(
            V3Radius.growthBar,
            color: color,
            smoothing: V3Radius.smoothing,
          ),
          child: const SizedBox(
            width: V3Size.ringStroke,
            height: V3Space.gridGap,
          ),
        ),
        const SizedBox(width: V3Space.navPadding),
        Flexible(
          child: Text(
            label,
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
        ),
      ],
    );
  }
}

class _V3FreeStripPainter extends CustomPainter {
  final List<V3TimeSlotKind> slots;
  final int? nowIndex;
  final bool dimBeforeNow;
  final double progress;

  const _V3FreeStripPainter({
    required this.slots,
    required this.nowIndex,
    required this.dimBeforeNow,
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (slots.isEmpty || size.width <= 0 || size.height <= 0) return;

    final n = slots.length;
    const sideInset = V3Size.arcTrackStroke / 2.0;
    final usableWidth = math.max(1.0, size.width - sideInset * 2.0);
    final step = n > 1 ? usableWidth / (n - 1) : 0.0;

    for (var i = 0; i < n; i++) {
      final isNow = nowIndex == i;
      final isPast = dimBeforeNow && nowIndex != null && i < nowIndex!;
      final (double heightRatio, Color color, double strokeW) = isNow
          ? (1.0, V3Colors.burnt, V3Size.arcTrackStroke)
          : isPast
          ? (
              switch (slots[i]) {
                V3TimeSlotKind.plan => 20.0 / 34.0,
                V3TimeSlotKind.freeTogether => 20.0 / 34.0,
                V3TimeSlotKind.routine => 20.0 / 34.0,
                V3TimeSlotKind.quiet => 14.0 / 34.0,
                V3TimeSlotKind.busy => 20.0 / 34.0,
              },
              V3Colors.ghost,
              V3Size.hairline,
            )
          : switch (slots[i]) {
              V3TimeSlotKind.plan => (
                30.0 / 34.0,
                V3Colors.ink,
                V3Size.iconStroke,
              ),
              V3TimeSlotKind.freeTogether => (
                27.0 / 34.0,
                V3Colors.good,
                V3Size.iconStroke,
              ),
              V3TimeSlotKind.routine => (
                20.0 / 34.0,
                V3Colors.graphite,
                V3Size.iconStroke,
              ),
              V3TimeSlotKind.quiet => (
                14.0 / 34.0,
                V3Colors.ghost,
                V3Size.hairline,
              ),
              V3TimeSlotKind.busy => (
                20.0 / 34.0,
                V3Colors.ghost,
                V3Size.iconStroke,
              ),
            };

      // Compress stroke width slightly if hundreds of slots sit on a 320dp screen.
      final effectiveStroke = n > 1
          ? math.min(strokeW, math.max(0.8, step * 0.65))
          : strokeW;
      final barHeight = size.height * heightRatio * progress;
      if (barHeight <= 0.0) continue;

      final x = sideInset + i * step;
      canvas.drawLine(
        Offset(x, size.height - barHeight),
        Offset(x, size.height),
        Paint()
          ..color = color
          ..strokeWidth = effectiveStroke
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _V3FreeStripPainter oldDelegate) {
    return oldDelegate.slots != slots ||
        oldDelegate.nowIndex != nowIndex ||
        oldDelegate.dimBeforeNow != dimBeforeNow ||
        oldDelegate.progress != progress;
  }
}
