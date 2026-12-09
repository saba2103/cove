import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/shape/cove_shape.dart';
import '../../add/v3_inline_mono_text.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../habit_maths.dart' show HabitDayLevel, habitShareOpacity;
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

/// The row's strip: 14 lines, 2 wide and 12 tall, 3.5 apart (entry 73).
class V3HabitRowStrip extends StatelessWidget {
  static const double _w = 2;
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

/// A past day's tile: `paper` with one `habit/kept` on top at 0.85 times
/// the share of that day's habits done (entry 73): all done 0.85, 2 of 3
/// 0.57, 1 of 2 0.42, none plain white.
Color habitShareFill(double share) => Color.alphaBlend(
  V3Colors.savingsRamp5.withValues(alpha: habitShareOpacity(share)),
  V3Colors.paper,
);

/// The key's five steps (entry 73).
const List<double> kHabitKeySteps = [0, 0.21, 0.42, 0.64, 0.85];

/// The month: name, arrows, M to S, a tile per day and the None to All done
/// key (entry 73). Past days are tinted by their share, with no outline;
/// days ahead are outlined; today has the burnt outline over its share; a
/// used rest day keeps its share with the small rest mark.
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

  /// One arrow: a 16 glyph in a 48 target, moved [shift] off centre.
  Widget _arrow(
    Key key,
    V3IconKey icon,
    String label,
    VoidCallback? onTap,
    double shift,
  ) => Semantics(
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
        child: Transform.translate(
          offset: Offset(shift, 0),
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
    ),
  );

  /// "12 of 21 days all done" (entry 73, item 6).
  static String summaryOf(HabitMonth month) {
    final rest = month.restDays;
    return '${monthName(month.month)}. ${month.allKept} of ${month.counted} '
        'days all done'
        '${rest > 0 ? ', $rest rest ${rest == 1 ? 'day' : 'days'}' : ''}.';
  }

  /// One day read aloud: "21 October, today, 67% done".
  // NO-FRAME: the screen-reader words per day ("nothing due", "rest day").
  static String dayLabel(HabitMonth month, int i) {
    final share = i < month.shares.length ? month.shares[i] : null;
    final level = month.levels[i];
    final today = i == month.todayIndex;
    final state = level == HabitDayLevel.future
        ? 'ahead'
        : share == null
        ? 'nothing due'
        : share >= 1
        ? 'all done'
        : share <= 0
        ? 'none done'
        : '${(share * 100).round()}% done';
    return '${i + 1} ${monthName(month.month)}, '
        '${today ? 'today, ' : ''}$state'
        '${level == HabitDayLevel.rest ? ', rest day' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    const gap = V3Space.navPadding;
    // Glyphs 16 with 16 between (entry 73) in two 48 targets; the pair
    // moves 16 into the page margin so the right glyph meets the edge.
    const inner = V3Size.minTapTarget - 2 * V3Size.chevron;
    final caps = V3Text.widgetCaps.copyWith(color: V3Colors.graphite);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                monthName(month.month),
                style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
              ),
            ),
            Transform.translate(
              offset: const Offset(V3Size.chevron, 0),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _arrow(
                    prevKey,
                    V3IconKey.chevronLeft,
                    'Month before',
                    month.canGoBack ? onPrev : null,
                    inner,
                  ),
                  _arrow(
                    nextKey,
                    V3IconKey.chevronRight,
                    'Month after',
                    month.canGoForward ? onNext : null,
                    0,
                  ),
                ],
              ),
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
          explicitChildNodes: true,
          label: summaryOf(month),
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
    final share = i < month.shares.length ? month.shares[i] : null;
    final ahead = level == HabitDayLevel.future;
    // NO-FRAME: a rest day in the month (share tint and the rest mark).
    final rest = level == HabitDayLevel.rest;
    // Past days: paper under the share's green, no outline. A day ahead: a
    // 1 px line outline, no fill. Today: a 2 px burnt outline over its share.
    final fill = share == null ? null : habitShareFill(share);
    final side = today
        ? const BorderSide(color: V3Colors.burnt, width: V3Size.avatarRing)
        : ahead
        ? const BorderSide(color: V3Colors.line)
        : BorderSide.none;
    final number = Text(
      '${i + 1}',
      maxLines: 1,
      style: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        color: fill == null ? V3Colors.graphite : V3Colors.ink,
      ),
    );
    return Semantics(
      label: dayLabel(month, i),
      excludeSemantics: true,
      child: Container(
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
      ),
    );
  }
}

/// None, five steps 48 by 5 (radius 3) at the share opacities, All done.
class _Key extends StatelessWidget {
  static const double _stepWidth = 48;
  static const double _stepHeight = 5;

  @override
  Widget build(BuildContext context) {
    final word = V3Text.small.copyWith(color: V3Colors.graphite);
    Widget step(double k) => Flexible(
      child: Container(
        width: _stepWidth,
        height: _stepHeight,
        decoration: CoveShape.decoration(
          V3Radius.swatch,
          color: Color.alphaBlend(
            V3Colors.savingsRamp5.withValues(alpha: k),
            V3Colors.paper,
          ),
          smoothing: V3Radius.smoothing,
        ),
      ),
    );
    // Large text lets the words wrap; otherwise they keep one line.
    final scaled = MediaQuery.textScalerOf(context).scale(1) > 1.35;
    Widget wrapWord(Widget w) => scaled ? Flexible(child: w) : w;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        wrapWord(Text('None', style: word)),
        for (final k in kHabitKeySteps) ...[
          const SizedBox(width: V3Space.navPadding),
          step(k),
        ],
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
