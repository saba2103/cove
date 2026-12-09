import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/shape/cove_shape.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../time_format.dart';
import '../time_page_data.dart' show V3TimeOwner;
import 'calendar_day_data.dart';

// The hour grid of the Calendar Day page (486:26596, 486:27468).

/// One hour on the grid at 100% text (486:26597: lines 56dp apart).
const double kTimelineHourHeight = 56;

/// The hour-label column (486:26597: lines start at x 48).
const double kTimelineLabelWidth = 48;

/// Card heights at 100% text (486:26685 plan 38, 486:26609 habit 26,
/// 486:26618 routine 22).
const double kTimelinePlanMinHeight = 38;
const double kTimelineHabitHeight = 26;
const double kTimelineRoutineMinHeight = 22;

/// Gap between a card and the next (486:26690: 1.5dp above, about 3dp below).
const double kTimelineCardInset = 2;

/// Below this width a card keeps only its name (side-by-side cards on 320).
const double kTimelineRoomyWidth = 200;

/// Where a card sits and how wide it is.
@immutable
class TimelinePlacement {
  final V3ScheduleItem item;
  final double top;
  final double height;
  final int column;
  final int columns;

  const TimelinePlacement({
    required this.item,
    required this.top,
    required this.height,
    required this.column,
    required this.columns,
  });
}

/// Lays [items] out from [startMinute]: cards whose boxes overlap sit side by
/// side, each cluster split into as many columns as it needs.
List<TimelinePlacement> layoutTimeline(
  List<V3ScheduleItem> items, {
  required int startMinute,
  double hourHeight = kTimelineHourHeight,
  double scale = 1,
  double Function(V3ScheduleItem item, int columns)? fit,
}) {
  final perMinute = hourHeight / 60;
  final boxes = <({V3ScheduleItem item, double top, double height})>[];
  for (final i in items) {
    final top = (i.startMinute - startMinute) * perMinute + kTimelineCardInset;
    final span = (i.endMinute - i.startMinute) * perMinute;
    final double drawn = switch (i.kind) {
      V3ScheduleKind.habit => kTimelineHabitHeight * scale,
      V3ScheduleKind.plan => math.max(
        kTimelinePlanMinHeight * scale,
        span - kTimelineCardInset * 2,
      ),
      V3ScheduleKind.routine => math.max(
        kTimelineRoutineMinHeight * scale,
        span - kTimelineCardInset * 2,
      ),
    };
    boxes.add((item: i, top: top, height: drawn));
  }
  boxes.sort((a, b) => a.top.compareTo(b.top));
  // Habits are moments: ones at the same time stack as rows (486:27468)
  // instead of splitting into narrow columns.
  var habitBottom = double.negativeInfinity;
  for (var k = 0; k < boxes.length; k++) {
    final b = boxes[k];
    if (b.item.kind != V3ScheduleKind.habit) continue;
    if (b.top < habitBottom) {
      boxes[k] = (item: b.item, top: habitBottom, height: b.height);
    }
    habitBottom = boxes[k].top + b.height;
  }
  boxes.sort((a, b) => a.top.compareTo(b.top));

  final out = <TimelinePlacement>[];
  var cluster = <({V3ScheduleItem item, double top, double height, int col})>[];
  var clusterEnd = double.negativeInfinity;
  void flush() {
    if (cluster.isEmpty) return;
    final columns = cluster.map((c) => c.col).reduce(math.max) + 1;
    for (final c in cluster) {
      out.add(
        TimelinePlacement(
          item: c.item,
          top: c.top,
          // A card grows to show its whole name (long names, large text).
          height: fit == null
              ? c.height
              : math.max(c.height, fit(c.item, columns)),
          column: c.col,
          columns: columns,
        ),
      );
    }
    cluster = [];
  }

  final colEnds = <double>[];
  for (final b in boxes) {
    if (b.top >= clusterEnd) {
      flush();
      colEnds.clear();
    }
    var col = colEnds.indexWhere((end) => end <= b.top);
    if (col == -1) {
      col = colEnds.length;
      colEnds.add(0);
    }
    colEnds[col] = b.top + b.height;
    cluster.add((item: b.item, top: b.top, height: b.height, col: col));
    clusterEnd = math.max(clusterEnd, b.top + b.height);
  }
  flush();
  if (fit == null) return out;
  // A grown card pushes the cards under it down, so none covers another.
  out.sort((a, b) => a.top.compareTo(b.top));
  bool side(TimelinePlacement a, TimelinePlacement b) =>
      a.column / a.columns < (b.column + 1) / b.columns &&
      b.column / b.columns < (a.column + 1) / a.columns;
  for (var k = 0; k < out.length; k++) {
    final p = out[k];
    var top = p.top;
    var moved = true;
    while (moved) {
      moved = false;
      for (var j = 0; j < k; j++) {
        final a = out[j];
        final aEnd = a.top + a.height + kTimelineCardInset;
        if (side(a, p) && a.top < top + p.height && aEnd > top) {
          top = aEnd;
          moved = true;
        }
      }
    }
    if (top != p.top) {
      out[k] = TimelinePlacement(
        item: p.item,
        top: top,
        height: p.height,
        column: p.column,
        columns: p.columns,
      );
    }
  }
  return out;
}

/// `8:00-8:45` (mono, hyphen: rule 1 keeps long dashes out of UI copy).
String timelineRange(int start, int end) =>
    '${formatClock(start, withPeriod: false).padMinutes()}-'
    '${formatClock(end, withPeriod: false).padMinutes()}';

extension on String {
  String padMinutes() => contains(':') ? this : '$this:00';
}

/// The hour grid with its cards and the "now" line.
class V3CalendarTimeline extends StatelessWidget {
  static const ValueKey<String> nowLineKey = ValueKey<String>(
    'v3_calendar_now_line',
  );
  static ValueKey<String> itemKey(String id) =>
      ValueKey<String>('v3_calendar_item_$id');
  static ValueKey<String> hourKey(int hour) =>
      ValueKey<String>('v3_calendar_hour_$hour');

  final List<V3ScheduleItem> items;
  final int startHour;
  final int endHour;

  /// Wall minute now; null away from today.
  final int? nowMinute;

  // NO-FRAME (PROPOSED 4): past-day greying; shared plans lose the tint.
  /// A past day: plans in the grey card with a graphite title (entry 54,
  /// PROPOSED rule 4).
  final bool greyPlans;
  final V3AvatarPerson viewer;
  final V3AvatarPerson? partner;
  final String? partnerName;

  /// Plans in the clash the card names, drawn with the burnt outline.
  final Set<String> clashIds;
  final ValueChanged<V3ScheduleItem> onTap;

  const V3CalendarTimeline({
    super.key,
    required this.items,
    required this.startHour,
    required this.endHour,
    required this.nowMinute,
    this.greyPlans = false,
    required this.viewer,
    required this.partner,
    required this.partnerName,
    this.clashIds = const <String>{},
    required this.onTap,
  });

  String _who(V3TimeOwner o) => switch (o) {
    V3TimeOwner.both => 'Both of you',
    V3TimeOwner.viewer => 'You',
    V3TimeOwner.partner => partnerName ?? 'Your partner',
    V3TimeOwner.other => 'You',
  };

  List<V3AvatarPerson>? _people(V3TimeOwner o) => switch (o) {
    V3TimeOwner.both => [viewer, ?partner],
    V3TimeOwner.viewer => [viewer],
    V3TimeOwner.partner => partner == null ? null : [partner!],
    V3TimeOwner.other => null,
  };

  String _semantics(V3ScheduleItem i) {
    final when = i.isHabit
        ? 'at ${formatClock(i.startMinute)}'
        : formatClockRange(i.startMinute, i.endMinute);
    final state = switch (i.habitMark) {
      _ when !i.isHabit => '',
      V3HabitMark.kept => ', done',
      V3HabitMark.ring => ', ${i.ringDone} of ${i.ringTarget} this week',
      V3HabitMark.empty => ', not yet',
    };
    final kind = switch (i.kind) {
      V3ScheduleKind.plan => 'Plan',
      V3ScheduleKind.routine => 'Routine',
      V3ScheduleKind.habit => 'Habit',
    };
    return '$kind, ${i.title}, $when, ${_who(i.owner)}$state';
  }

  static double _textWidth(String text, TextStyle style, TextScaler scaler) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final w = painter.width;
    painter.dispose();
    return w;
  }

  static double _textHeight(
    String text,
    TextStyle style,
    TextScaler scaler,
    double width,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout(maxWidth: math.max(0, width));
    final h = painter.height;
    painter.dispose();
    return h;
  }

  /// The height a card needs to show its whole name at [width].
  double _fitHeight(
    V3ScheduleItem i,
    double width,
    double scale,
    TextScaler scaler,
  ) {
    final roomy = width >= kTimelineRoomyWidth * scale;
    const avatars = V3Space.sm + V3Size.avatarTiny * 2 - V3Space.navPadding;
    switch (i.kind) {
      case V3ScheduleKind.plan:
        final text =
            width -
            V3Space.gridGap * 2 -
            V3Size.iconStroke * 2 -
            (roomy ? avatars : 0) -
            1;
        return _textHeight(i.title, V3Text.calEvent, scaler, text) +
            V3Space.sm * 2 +
            V3Size.iconStroke * 2;
      case V3ScheduleKind.routine:
        final time = roomy
            ? V3Space.sm +
                  _textWidth(
                    timelineRange(i.startMinute, i.endMinute),
                    V3Text.monoSmall.copyWith(fontWeight: FontWeight.w400),
                    scaler,
                  )
            : 0.0;
        final people = roomy && i.owner != V3TimeOwner.both ? avatars : 0.0;
        final text = width - V3Space.sheetTopPadding * 2 - time - people - 1;
        return _textHeight(i.title, V3Text.small, scaler, text) +
            V3Space.navPadding * 2;
      case V3ScheduleKind.habit:
        final text =
            width -
            V3Space.sheetTopPadding * 2 -
            V3Size.avatarTiny -
            (roomy ? avatars : 0) -
            1;
        return _textHeight(i.title, V3Text.calHabit, scaler, text) + V3Space.xs;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    final hourHeight = kTimelineHourHeight * scale;
    final labelStyle = V3Text.monoSmall.copyWith(
      fontWeight: FontWeight.w400,
      color: V3Colors.midText,
    );
    final labelHeight = MediaQuery.textScalerOf(
      context,
    ).scale(labelStyle.fontSize! * labelStyle.height!);
    final scaler = MediaQuery.textScalerOf(context);
    final startMinute = startHour * 60;
    final nowText = nowMinute == null
        ? null
        : formatClock(nowMinute!, withPeriod: false).padMinutes();
    // The label column keeps the frame's 48dp and only widens when the hour
    // or "now" label would not fit (large text, "10:30").
    final labelWidth = <double>[
      kTimelineLabelWidth,
      for (var h = startHour; h <= endHour; h++)
        _textWidth(formatClock(h * 60), labelStyle, scaler) + V3Space.xs,
      if (nowText != null)
        _textWidth(nowText, labelStyle, scaler) + V3Space.sm + V3Space.xs,
    ].reduce(math.max);
    final gridHeight = (endHour - startHour) * hourHeight + labelHeight;
    final nowTop = nowMinute == null
        ? null
        : (nowMinute! - startMinute) * hourHeight / 60;
    final showNow =
        nowTop != null && nowTop >= 0 && nowTop <= gridHeight - labelHeight;

    return LayoutBuilder(
      builder: (context, constraints) {
        final cardsWidth = constraints.maxWidth - labelWidth;
        final placements = layoutTimeline(
          items,
          startMinute: startMinute,
          hourHeight: hourHeight,
          scale: scale,
          fit: (i, columns) => _fitHeight(
            i,
            cardsWidth / columns - (columns > 1 ? V3Space.xs / 2 : 0),
            scale,
            scaler,
          ),
        );
        final height = placements.fold<double>(
          gridHeight,
          (h, p) => math.max(h, p.top + p.height),
        );
        return SizedBox(
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (var h = startHour; h <= endHour; h++) ...[
                Positioned(
                  left: labelWidth,
                  right: 0,
                  top: (h - startHour) * hourHeight,
                  child: Container(
                    height: V3Size.hairline,
                    color: V3Colors.line,
                  ),
                ),
                if (!(showNow &&
                    ((h - startHour) * hourHeight - nowTop).abs() <
                        labelHeight))
                  Positioned(
                    key: hourKey(h),
                    left: 0,
                    width: labelWidth,
                    top: (h - startHour) * hourHeight - labelHeight / 2,
                    child: ExcludeSemantics(
                      child: Text(
                        formatClock(h * 60),
                        style: labelStyle,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.visible,
                      ),
                    ),
                  ),
              ],
              for (final p in placements)
                Positioned(
                  key: itemKey(p.item.id),
                  left:
                      labelWidth +
                      cardsWidth * p.column / p.columns +
                      (p.column > 0 ? V3Space.xs / 2 : 0),
                  width:
                      cardsWidth / p.columns -
                      (p.columns > 1 ? V3Space.xs / 2 : 0),
                  top: p.top,
                  height: p.height,
                  child: Semantics(
                    button: true,
                    label: _semantics(p.item),
                    excludeSemantics: true,
                    onTap: () => onTap(p.item),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onTap(p.item),
                      child: LayoutBuilder(
                        builder: (context, c) {
                          final roomy =
                              c.maxWidth >= kTimelineRoomyWidth * scale;
                          return switch (p.item.kind) {
                            V3ScheduleKind.plan => _PlanCard(
                              item: p.item,
                              grey: greyPlans,
                              clash: clashIds.contains(p.item.id),
                              people: roomy ? _people(p.item.owner) : null,
                              tall:
                                  p.height >
                                  kTimelinePlanMinHeight * scale * 1.5,
                            ),
                            V3ScheduleKind.routine => _RoutineCard(
                              item: p.item,
                              people: p.item.owner == V3TimeOwner.both || !roomy
                                  ? null
                                  : _people(p.item.owner),
                              showTime: roomy,
                            ),
                            V3ScheduleKind.habit => _HabitRow(
                              item: p.item,
                              people: roomy ? _people(p.item.owner) : null,
                            ),
                          };
                        },
                      ),
                    ),
                  ),
                ),
              if (showNow)
                Positioned(
                  key: nowLineKey,
                  left: 0,
                  right: 0,
                  top: nowTop - labelHeight / 2,
                  height: labelHeight,
                  child: ExcludeSemantics(
                    child: Row(
                      children: [
                        SizedBox(
                          width: labelWidth - V3Space.sm - V3Space.xs,
                          child: Text(
                            nowText!,
                            style: labelStyle.copyWith(color: V3Colors.burnt),
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.visible,
                          ),
                        ),
                        const SizedBox(width: V3Space.xs - V3Size.hairline),
                        Container(
                          width: V3Radius.timeBubble,
                          height: V3Radius.timeBubble,
                          decoration: const ShapeDecoration(
                            shape: CircleBorder(),
                            color: V3Colors.burnt,
                          ),
                        ),
                        Expanded(
                          child: Container(
                            height: V3Size.iconStroke,
                            color: V3Colors.burnt,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _PlanCard extends StatelessWidget {
  final V3ScheduleItem item;

  /// Drawn with the burnt outline (486:31224).
  final bool clash;
  final List<V3AvatarPerson>? people;
  final bool tall;

  /// A plan on a day gone by.
  final bool grey;

  const _PlanCard({
    required this.item,
    this.grey = false,
    this.clash = false,
    required this.people,
    required this.tall,
  });

  @override
  Widget build(BuildContext context) {
    final both = item.owner == V3TimeOwner.both && !grey;
    return Container(
      decoration: CoveShape.decoration(
        V3Radius.event,
        color: both ? V3Colors.planTint : V3Colors.planSolo,
        side: clash
            ? const BorderSide(color: V3Colors.burnt, width: V3Size.iconStroke)
            : BorderSide.none,
        smoothing: V3Radius.smoothing,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: V3Space.gridGap,
        vertical: V3Space.sm,
      ),
      child: Row(
        crossAxisAlignment: tall
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Align(
              alignment: tall ? Alignment.topLeft : Alignment.centerLeft,
              child: Text(
                item.title,
                style: V3Text.calEvent.copyWith(
                  color: both ? V3Colors.ink : V3Colors.graphite,
                ),
                // The card is sized to the whole name (_fitHeight).
                overflow: TextOverflow.clip,
              ),
            ),
          ),
          if (people != null) ...[
            const SizedBox(width: V3Space.sm),
            V3AvatarStack(people: people!, size: V3AvatarSize.s20),
          ],
        ],
      ),
    );
  }
}

class _RoutineCard extends StatelessWidget {
  final V3ScheduleItem item;
  final List<V3AvatarPerson>? people;
  final bool showTime;

  const _RoutineCard({
    required this.item,
    required this.people,
    required this.showTime,
  });

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.event,
      side: const BorderSide(color: V3Colors.line),
      smoothing: V3Radius.smoothing,
    );
    final tall = (item.endMinute - item.startMinute) >= 45;
    return ClipPath(
      clipper: ShapeBorderClipper(shape: shape),
      child: CustomPaint(
        painter: const V3HatchPainter(),
        foregroundPainter: _ShapeOutlinePainter(shape),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: V3Space.sheetTopPadding,
          ),
          child: Row(
            crossAxisAlignment: tall
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(top: tall ? V3Space.navPadding : 0),
                  child: Text(
                    item.title,
                    style: V3Text.small.copyWith(color: V3Colors.graphite),
                  ),
                ),
              ),
              if (showTime) ...[
                const SizedBox(width: V3Space.sm),
                Padding(
                  padding: EdgeInsets.only(top: tall ? V3Space.navPadding : 0),
                  child: Text(
                    timelineRange(item.startMinute, item.endMinute),
                    style: V3Text.monoSmall.copyWith(
                      fontWeight: FontWeight.w400,
                      color: V3Colors.graphite,
                    ),
                    maxLines: 1,
                  ),
                ),
              ],
              if (people != null) ...[
                const SizedBox(width: V3Space.sm),
                Padding(
                  padding: EdgeInsets.only(top: tall ? V3Space.xxs : 0),
                  child: V3AvatarStack(people: people!, size: V3AvatarSize.s20),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ShapeOutlinePainter extends CustomPainter {
  final ShapeBorder shape;
  const _ShapeOutlinePainter(this.shape);

  @override
  void paint(Canvas canvas, Size size) =>
      shape.paint(canvas, Offset.zero & size);

  @override
  bool shouldRepaint(covariant _ShapeOutlinePainter old) => old.shape != shape;
}

/// The routine hatch: 135° bands, 6dp of 3.5% ink every 12dp (prototype
/// `.evt.ghost`, 486:26619).
class V3HatchPainter extends CustomPainter {
  final Color? color;
  final double step;
  final double strokeWidth;

  const V3HatchPainter()
    : color = null,
      step = V3Space.gridGap,
      strokeWidth = V3Space.navPadding * math.sqrt1_2;

  /// The small legend swatch: fine ghost lines every 4dp (486:26393 chips).
  const V3HatchPainter.swatch()
    : color = V3Colors.ghost,
      step = V3Space.xs,
      strokeWidth = V3Size.hairline;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color ?? V3Colors.ink.withValues(alpha: 0.035)
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;
    for (var x = -size.height; x < size.width + size.height; x += step) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant V3HatchPainter oldDelegate) => false;
}

class _HabitRow extends StatelessWidget {
  final V3ScheduleItem item;
  final List<V3AvatarPerson>? people;

  const _HabitRow({required this.item, required this.people});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: V3Space.sheetTopPadding),
      child: Row(
        children: [
          V3HabitMarkCircle(
            mark: item.habitMark,
            done: item.ringDone,
            target: item.ringTarget,
          ),
          const SizedBox(width: V3Space.sheetTopPadding),
          Expanded(
            child: Text(
              item.title,
              style: V3Text.calHabit.copyWith(color: V3Colors.ink),
            ),
          ),
          if (people != null) ...[
            const SizedBox(width: V3Space.sm),
            V3AvatarStack(people: people!, size: V3AvatarSize.s20),
          ],
        ],
      ),
    );
  }
}

/// A habit's circle: green with a tick when kept, a ring with progress for
/// a "times a week" habit, an empty circle when not yet (486:26610, 486:26829).
///
/// [segmented] is the Habits page's check (entry 73): to do is white inside
/// its outline, and a weekly target is a 2.5 ring with one segment per time,
/// done ones green and the rest ghost.
class V3HabitMarkCircle extends StatelessWidget {
  final V3HabitMark mark;
  final int done;
  final int target;
  final double size;
  final bool segmented;

  const V3HabitMarkCircle({
    super.key,
    required this.mark,
    this.done = 0,
    this.target = 0,
    this.size = V3Size.avatarTiny,
    this.segmented = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: switch (mark) {
        V3HabitMark.kept => DecoratedBox(
          decoration: const ShapeDecoration(
            shape: CircleBorder(),
            color: V3Colors.good,
          ),
          child: Center(
            child: V3Icons.of(
              V3IconKey.tick,
              size: size * 0.6,
              color: V3Colors.paper,
              excludeFromSemantics: true,
            ),
          ),
        ),
        V3HabitMark.ring when segmented => CustomPaint(
          painter: V3HabitSegmentsPainter(done: done, target: target),
        ),
        V3HabitMark.ring => CustomPaint(
          painter: _RingPainter(
            share: target <= 0 ? 0 : (done / target).clamp(0.0, 1.0),
          ),
        ),
        V3HabitMark.empty => DecoratedBox(
          decoration: ShapeDecoration(
            color: segmented ? V3Colors.paper : null,
            shape: const CircleBorder(
              side: BorderSide(
                color: V3Colors.midMark,
                width: V3Size.iconStroke,
              ),
            ),
          ),
        ),
      },
    );
  }
}

/// One arc per time in the week, 3.2 apart along the ring, from the top:
/// the first [done] green, the rest ghost (prototype `habCirc()`).
class V3HabitSegmentsPainter extends CustomPainter {
  static const double stroke = 2.5;
  static const double gap = 3.2;
  final int done;
  final int target;
  const V3HabitSegmentsPainter({required this.done, required this.target});

  @override
  void paint(Canvas canvas, Size size) {
    final n = math.max(1, target);
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final r = rect.width / 2;
    final each = math.pi * 2 / n;
    final gapAngle = n == 1 ? 0.0 : gap / r;
    for (var i = 0; i < n; i++) {
      canvas.drawArc(
        rect,
        -math.pi / 2 + i * each + gapAngle / 2,
        each - gapAngle,
        false,
        Paint()
          ..color = i < done ? V3Colors.good : V3Colors.ghost
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );
    }
  }

  @override
  bool shouldRepaint(covariant V3HabitSegmentsPainter old) =>
      old.done != done || old.target != target;
}

class _RingPainter extends CustomPainter {
  final double share;
  const _RingPainter({required this.share});

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = V3Size.avatarRing;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = V3Colors.line
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    if (share <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * share,
      false,
      Paint()
        ..color = V3Colors.good
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.share != share;
}
