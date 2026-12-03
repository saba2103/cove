import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/shape/cove_shape.dart';
import '../../add/v3_inline_mono_text.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../habit_maths.dart' show HabitDayLevel;
import 'habits_data.dart';

// The habit marks drawn in code (`V3.7k`): the row's 14-day strip, one
// habit's 30-day strip, the 66-day "Till it sticks" strip, a week habit's
// ten bars, the month grid and the seven day circles. Each is excluded from
// the screen reader; the page says what it shows in words.

Color _tickColor(HabitTick t) => switch (t) {
  HabitTick.kept => V3Colors.good,
  HabitTick.rest => V3Colors.burnt,
  HabitTick.open => V3Colors.ghost,
  HabitTick.missed || HabitTick.off => V3Colors.line,
};

/// The row's strip: 14 ticks, 1.5 wide and 12 tall, 3.5 apart (486:32157).
class V3HabitRowStrip extends StatelessWidget {
  static const double _w = 1.5;
  static const double _gap = 3.5;
  static const double _h = 12;
  final List<HabitTick> ticks;
  const V3HabitRowStrip({super.key, required this.ticks});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: ticks.length * (_w + _gap) - _gap,
      height: _h,
      child: CustomPaint(painter: _RowStripPainter(ticks)),
    ),
  );
}

class _RowStripPainter extends CustomPainter {
  final List<HabitTick> ticks;
  _RowStripPainter(this.ticks);

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < ticks.length; i++) {
      final x = i * (V3HabitRowStrip._w + V3HabitRowStrip._gap);
      canvas.drawRect(
        Rect.fromLTWH(x, 0, V3HabitRowStrip._w, size.height),
        Paint()..color = _tickColor(ticks[i]),
      );
    }
  }

  @override
  bool shouldRepaint(_RowStripPainter old) => old.ticks != ticks;
}

/// Vertical hatching: 1-wide lines every 3 (the prototype's `hatch`).
void _hatch(Canvas canvas, Rect r, Color color) {
  final p = Paint()..color = color;
  for (var x = r.left; x < r.right; x += 3) {
    canvas.drawRect(Rect.fromLTWH(x, r.top, 1, r.height), p);
  }
}

/// One habit's last 30 days: hatched 7-wide days, spread across the width
/// (486:32418). A used rest day is the one burnt day.
class V3HabitDayStrip extends StatelessWidget {
  final List<HabitTick> ticks;
  const V3HabitDayStrip({super.key, required this.ticks});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 28,
      width: double.infinity,
      child: CustomPaint(painter: _DayStripPainter(ticks)),
    ),
  );
}

class _DayStripPainter extends CustomPainter {
  final List<HabitTick> ticks;
  _DayStripPainter(this.ticks);

  @override
  void paint(Canvas canvas, Size size) {
    const w = 7.0;
    final n = ticks.length;
    if (n == 0) return;
    final step = n == 1 ? 0.0 : (size.width - w) / (n - 1);
    // Two 1.5 lines a day (486:32418 "Day").
    for (var i = 0; i < n; i++) {
      final p = Paint()..color = _tickColor(ticks[i]);
      for (final dx in const [0.0, w - V3Size.iconStroke]) {
        canvas.drawRect(
          Rect.fromLTWH(i * step + dx, 0, V3Size.iconStroke, size.height),
          p,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_DayStripPainter old) => old.ticks != ticks;
}

/// "Till it sticks": 66 ticks, green for each day kept, ghost for the rest,
/// and the last one ink and taller (486:32418, prototype `svgTicks`).
class V3HabitSticksStrip extends StatelessWidget {
  final int kept;
  final int target;
  const V3HabitSticksStrip({
    super.key,
    required this.kept,
    required this.target,
  });

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 26,
      width: double.infinity,
      child: CustomPaint(painter: _SticksPainter(kept, target)),
    ),
  );
}

class _SticksPainter extends CustomPainter {
  final int kept;
  final int target;
  _SticksPainter(this.kept, this.target);

  @override
  void paint(Canvas canvas, Size size) {
    const lw = V3Size.iconStroke;
    final step = (size.width - lw) / math.max(1, target - 1);
    for (var i = 0; i < target; i++) {
      final last = i == target - 1;
      final h = last ? size.height : 20.0;
      final color = i < kept
          ? V3Colors.good
          : last
          ? V3Colors.ink
          : V3Colors.ghost;
      canvas.drawRect(
        Rect.fromLTWH(i * step, size.height - h, lw, h),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_SticksPainter old) =>
      old.kept != kept || old.target != target;
}

/// A week habit's last ten weeks: hatched bars with a top rule, as tall as
/// the share of the target (prototype: 4 to 44 plus the rule), green when
/// met, burnt when missed, ghost for this week, a flat line before it
/// started (486:32590).
class V3HabitWeekBars extends StatelessWidget {
  final List<HabitWeekBarData> bars;
  const V3HabitWeekBars({super.key, required this.bars});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 46,
      width: double.infinity,
      child: CustomPaint(painter: _WeekBarsPainter(bars)),
    ),
  );
}

class _WeekBarsPainter extends CustomPainter {
  final List<HabitWeekBarData> bars;
  _WeekBarsPainter(this.bars);

  @override
  void paint(Canvas canvas, Size size) {
    const w = 26.0;
    final n = bars.length;
    if (n == 0) return;
    final step = n == 1 ? 0.0 : (size.width - w) / (n - 1);
    for (var i = 0; i < n; i++) {
      final b = bars[i];
      final x = i * step;
      if (b.kind == HabitWeekBar.before) {
        canvas.drawRect(
          Rect.fromLTWH(x, size.height - 1, w, 1),
          Paint()..color = V3Colors.line,
        );
        continue;
      }
      final color = switch (b.kind) {
        HabitWeekBar.met => V3Colors.good,
        HabitWeekBar.missed => V3Colors.burnt,
        _ => V3Colors.ghost,
      };
      final h = math.max(4.0, (b.share * 44).roundToDouble()) + 1;
      final top = size.height - h;
      canvas.drawRect(Rect.fromLTWH(x, top, w, 1), Paint()..color = color);
      _hatch(canvas, Rect.fromLTWH(x, top + 1, w, h - 1), color);
    }
  }

  @override
  bool shouldRepaint(_WeekBarsPainter old) => old.bars != bars;
}

/// The month grid's tile colours: none is paper; some, most and all step up
/// the savings ramp (Figma uses one green, `habit/kept`, for every level).
Color? habitLevelFill(HabitDayLevel l) => switch (l) {
  HabitDayLevel.all => V3Colors.savingsRamp5,
  HabitDayLevel.most => V3Colors.savingsRamp6,
  HabitDayLevel.some => V3Colors.savingsRamp8,
  HabitDayLevel.none => V3Colors.paper,
  _ => null,
};

/// The month: name, arrows, M to S, a tile per day and the None to All done
/// key (486:32157). Today has the burnt outline; a used rest day is an
/// outlined tile with the rest mark.
class V3HabitMonthGrid extends StatelessWidget {
  static const ValueKey<String> prevKey = ValueKey<String>('v3_habits_prev');
  static const ValueKey<String> nextKey = ValueKey<String>('v3_habits_next');
  static const ValueKey<String> gridKey = ValueKey<String>('v3_habits_grid');
  static ValueKey<String> tileKey(int day) =>
      ValueKey<String>('v3_habits_tile_$day');

  final HabitMonth month;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  const V3HabitMonthGrid({
    super.key,
    required this.month,
    required this.onPrev,
    required this.onNext,
  });

  Widget _arrow(Key key, V3IconKey icon, String label, VoidCallback? onTap) =>
      Semantics(
        button: true,
        enabled: onTap != null,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: GestureDetector(
          key: key,
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox.square(
            dimension: V3Size.minTapTarget,
            child: Center(
              child: V3Icons.of(
                icon,
                size: V3Size.chevron,
                color: onTap == null ? V3Colors.ghost : V3Colors.ink,
                excludeFromSemantics: true,
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final name = monthName(month.month);
    final summary =
        '$name. ${month.allKept} of ${month.counted} days all kept'
        '${month.restDays > 0 ? ', ${month.restDays} rest ${month.restDays == 1 ? 'day' : 'days'}' : ''}.';
    const gap = V3Space.navPadding;
    final caps = V3Text.widgetCaps.copyWith(color: V3Colors.graphite);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                name,
                style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
              ),
            ),
            _arrow(
              prevKey,
              V3IconKey.chevronLeft,
              'Month before',
              month.canGoBack ? onPrev : null,
            ),
            _arrow(
              nextKey,
              V3IconKey.chevronRight,
              'Month after',
              month.canGoForward ? onNext : null,
            ),
          ],
        ),
        ExcludeSemantics(
          child: Row(
            children: [
              for (var i = 0; i < 7; i++) ...[
                if (i > 0) const SizedBox(width: gap),
                Expanded(
                  child: Text(
                    'MTWTFSS'[i],
                    textAlign: TextAlign.center,
                    style: caps,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: V3Space.sheetTopPadding),
        Semantics(
          key: gridKey,
          container: true,
          label: summary,
          excludeSemantics: true,
          child: LayoutBuilder(
            builder: (context, c) {
              final tile = (c.maxWidth - 6 * gap) / 7;
              final cells = month.leadingBlanks + month.levels.length;
              final rows = (cells / 7).ceil();
              return Column(
                children: [
                  for (var r = 0; r < rows; r++) ...[
                    if (r > 0) const SizedBox(height: gap),
                    Row(
                      children: [
                        for (var col = 0; col < 7; col++) ...[
                          if (col > 0) const SizedBox(width: gap),
                          SizedBox.square(
                            dimension: tile,
                            child: _cell(r * 7 + col - month.leadingBlanks),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              );
            },
          ),
        ),
        const SizedBox(height: V3Space.sheetTopPadding),
        ExcludeSemantics(child: _Key()),
      ],
    );
  }

  Widget _cell(int i) {
    if (i < 0 || i >= month.levels.length) return const SizedBox.shrink();
    final level = month.levels[i];
    final today = i == month.todayIndex;
    final fill = habitLevelFill(level);
    final rest = level == HabitDayLevel.rest;
    final side = today
        ? const BorderSide(color: V3Colors.burnt, width: V3Size.avatarRing)
        : rest
        ? const BorderSide(color: V3Colors.good, width: V3Size.iconStroke)
        : fill == null
        ? const BorderSide(color: V3Colors.line)
        : BorderSide.none;
    final number = Text(
      '${i + 1}',
      maxLines: 1,
      style: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        color: fill == null && !rest ? V3Colors.graphite : V3Colors.ink,
      ),
    );
    return Container(
      key: tileKey(i + 1),
      decoration: ShapeDecoration(
        color: fill,
        shape: CoveShape.border(
          V3Radius.calendarCell,
          side: side,
          smoothing: V3Radius.smoothing,
        ),
      ),
      padding: const EdgeInsets.all(V3Space.xxs),
      child: Stack(
        children: [
          Center(
            child: FittedBox(fit: BoxFit.scaleDown, child: number),
          ),
          if (rest)
            Align(
              alignment: Alignment.topRight,
              child: V3Icons.of(
                V3IconKey.rest,
                size: V3Size.legendDot,
                color: V3Colors.goodTextOnBg,
                excludeFromSemantics: true,
              ),
            ),
        ],
      ),
    );
  }
}

class _Key extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final word = V3Text.small.copyWith(color: V3Colors.graphite);
    Widget step(Color c) => Expanded(
      child: Container(
        height: 5,
        decoration: CoveShape.decoration(
          V3Radius.swatch,
          color: c,
          smoothing: V3Radius.smoothing,
        ),
      ),
    );
    // Large text lets the words wrap; otherwise they keep one line.
    final scaled = MediaQuery.textScalerOf(context).scale(1) > 1.35;
    Widget wrapWord(Widget w) => scaled ? Flexible(child: w) : w;
    return Row(
      children: [
        wrapWord(Text('None', style: word)),
        const SizedBox(width: V3Space.navPadding),
        step(V3Colors.paper),
        const SizedBox(width: V3Space.navPadding),
        step(V3Colors.savingsRamp8),
        const SizedBox(width: V3Space.navPadding),
        step(V3Colors.savingsRamp6),
        const SizedBox(width: V3Space.navPadding),
        step(V3Colors.savingsRamp5),
        const SizedBox(width: V3Space.navPadding),
        wrapWord(Text('All done', textAlign: TextAlign.right, style: word)),
      ],
    );
  }
}

/// "This week": seven 30 circles with M to S under them (486:32418,
/// 486:32590). Done is green with a tick; today is an ink ring with a burnt
/// letter; the rest are ghost rings; a used rest day is a burnt ring.
class V3HabitWeekCircles extends StatelessWidget {
  final List<HabitWeekDay> days;
  final int todayIndex;
  const V3HabitWeekCircles({
    super.key,
    required this.days,
    required this.todayIndex,
  });

  static const List<String> _names = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      for (var i = 0; i < 7; i++)
        Semantics(
          label:
              '${_names[i]}${i == todayIndex ? ', today' : ''}, ${switch (days[i]) {
                HabitWeekDay.done => 'kept',
                HabitWeekDay.rest => 'rest day',
                HabitWeekDay.missed => 'missed',
                HabitWeekDay.today => 'not yet',
                HabitWeekDay.open => 'ahead',
                HabitWeekDay.off => 'not due',
              }}',
          excludeSemantics: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(dimension: 30, child: _circle(days[i])),
              const SizedBox(height: V3Space.navPadding),
              Text(
                'MTWTFSS'[i],
                style: V3Text.widgetCaps.copyWith(
                  letterSpacing: 0,
                  color: i == todayIndex ? V3Colors.burnt : V3Colors.graphite,
                ),
              ),
            ],
          ),
        ),
    ],
  );

  Widget _circle(HabitWeekDay d) {
    if (d == HabitWeekDay.done) {
      return DecoratedBox(
        decoration: const ShapeDecoration(
          shape: CircleBorder(),
          color: V3Colors.good,
        ),
        child: Center(
          child: V3Icons.of(
            V3IconKey.tick,
            size: V3Size.chevron,
            color: V3Colors.paper,
            excludeFromSemantics: true,
          ),
        ),
      );
    }
    final color = switch (d) {
      HabitWeekDay.today => V3Colors.ink,
      HabitWeekDay.rest => V3Colors.burnt,
      HabitWeekDay.off => V3Colors.line,
      _ => V3Colors.ghost,
    };
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: CircleBorder(
          side: BorderSide(color: color, width: V3Size.iconStroke),
        ),
      ),
    );
  }
}

/// Words with every digit in Space Mono Cove (rule 4).
class V3HabitMonoText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final TextAlign? textAlign;
  const V3HabitMonoText(
    this.text, {
    super.key,
    required this.style,
    this.textAlign,
  });

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: V3InlineMonoText.buildSpans(
        input: text,
        prose: style,
        mono: style.copyWith(
          fontFamily: V3Text.monoFamily,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    ),
    style: style,
    textAlign: textAlign,
  );
}
