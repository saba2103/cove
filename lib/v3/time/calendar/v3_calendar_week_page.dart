import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../add/v3_inline_mono_text.dart';
import '../../home/v3_home_data.dart' show v3HomeHeaderProvider;
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../time_format.dart';
import '../time_occurrences.dart';
import '../time_page_providers.dart';
import '../sheets/v3_plan_sheet.dart';
import 'calendar_agenda.dart';
import 'calendar_day_data.dart';
import 'calendar_header.dart';
import 'calendar_providers.dart';
import 'calendar_range_data.dart';

/// A fling faster than this (dp/s) moves a week or a month.
const double kCalendarSwipeVelocity = 300;

/// The Calendar Week page (`V3.7e`; Figma 486:26934, 486:29282): free time
/// left in the week, its seven bars and each day as a row.
class V3CalendarWeekPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_calendar_week');
  static const ValueKey<String> freeKey = ValueKey<String>(
    'v3_calendar_week_free',
  );
  static const ValueKey<String> barsKey = ValueKey<String>(
    'v3_calendar_week_bars',
  );
  static const ValueKey<String> daysKey = ValueKey<String>(
    'v3_calendar_week_days',
  );
  static const ValueKey<String> loadingKey = ValueKey<String>(
    'v3_calendar_week_loading',
  );
  static ValueKey<String> dayRowKey(DateTime d) =>
      ValueKey<String>('v3_calendar_week_day_${isoDate(d)}');
  static ValueKey<String> dateKey(DateTime d) =>
      ValueKey<String>('v3_calendar_week_date_${isoDate(d)}');

  /// Any day of the week shown (civil date); null is today.
  final DateTime? initialDay;
  final ValueChanged<DateTime>? onDayChanged;
  final bool hasBottomNav;

  /// The Time tab's controller (tap Time again to go to the top).
  final ScrollController? scrollController;

  /// Test hooks; null opens the real destinations.
  final void Function(V3CalendarView view, DateTime day)? onOpenView;
  final ValueChanged<V3AgendaPlan>? onOpenPlan;

  const V3CalendarWeekPage({
    super.key,
    this.initialDay,
    this.onDayChanged,
    this.hasBottomNav = true,
    this.scrollController,
    this.onOpenView,
    this.onOpenPlan,
  });

  @override
  ConsumerState<V3CalendarWeekPage> createState() => _V3CalendarWeekPageState();
}

class _V3CalendarWeekPageState extends ConsumerState<V3CalendarWeekPage> {
  DateTime? _day;

  @override
  void initState() {
    super.initState();
    final d = widget.initialDay;
    _day = d == null ? null : civilDate(d);
  }

  void _moveWeek(DateTime day, int weeks) {
    final d = addDays(day, weeks * 7);
    setState(() => _day = d);
    widget.onDayChanged?.call(d);
  }

  void _openView(V3CalendarView view, DateTime day) {
    if (widget.onOpenView != null) return widget.onOpenView!(view, day);
    openCalendarView(context, view, day, onDayChanged: widget.onDayChanged);
  }

  void _openPlan(V3AgendaPlan plan, DateTime day) {
    if (widget.onOpenPlan != null) return widget.onOpenPlan!(plan);
    unawaited(V3PlanSheet.show(context, planId: plan.planId));
  }

  Widget _sorted(double order, Widget child) => Semantics(
    sortKey: OrdinalSortKey(order),
    container: true,
    explicitChildNodes: true,
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(v3CalendarTodayProvider);
    final day = _day ?? today;
    final monday = weekStartOf(day);
    final hasPartner = ref.watch(v3TimePeopleProvider).partnerId != null;
    final async = ref.watch(v3CalendarWeekDataProvider(monday));

    final header = _sorted(
      1,
      V3PageHeader(
        title: weekTitle(monday, today),
        subtitle: dayRangeLabel(monday, addDays(monday, 6)),
        trailing: hasPartner ? const V3CalendarWhoPill() : null,
      ),
    );

    return V3Scaffold(
      key: V3CalendarWeekPage.pageKey,
      controller: widget.scrollController,
      hasBottomNav: widget.hasBottomNav,
      topPadding: V3Scaffold.topPaddingFor(context),
      headerGap: V3Space.pickerGap,
      header: header,
      bottomBar: calendarBottomNav(
        context,
        hasBottomNav: widget.hasBottomNav,
        day: day,
      ),
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (v.abs() < kCalendarSwipeVelocity) return;
          _moveWeek(day, v < 0 ? 1 : -1);
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _sorted(
              1.5,
              V3CalendarViewTabs(
                selected: V3CalendarView.week,
                onTap: (v) => _openView(v, day),
              ),
            ),
            ...async.when(
              loading: () => [
                const SizedBox(
                  key: V3CalendarWeekPage.loadingKey,
                  height: V3Size.rowHeight,
                ),
              ],
              // NO-FRAME: Calendar Week error line (the Day page's line).
              error: (_, _) => [
                Padding(
                  padding: const EdgeInsets.only(top: V3Space.lg),
                  child: Text(
                    "Can't show your plans right now.",
                    style: V3Text.secondary.copyWith(color: V3Colors.graphite),
                  ),
                ),
              ],
              data: (data) => _content(context, data),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(BuildContext context, V3CalendarWeekData data) {
    final header = ref.watch(v3HomeHeaderProvider);
    final people = ref.watch(v3TimePeopleProvider);
    final readout = data.readout(calendarAmount);
    return [
      if (data.freeLabel != null)
        _sorted(2, _WeekFree(key: V3CalendarWeekPage.freeKey, data: data)),
      _sorted(
        3,
        Padding(
          key: V3CalendarWeekPage.daysKey,
          padding: const EdgeInsets.only(top: V3Space.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              V3Section(
                label: 'Day by day',
                trailing: readout == null
                    ? null
                    : V3InlineMonoText(
                        text: readout,
                        proseStyle: V3Text.small.copyWith(
                          color: V3Colors.graphite,
                        ),
                      ),
              ),
              for (var i = 0; i < data.days.length; i++)
                _WeekDayRow(
                  key: V3CalendarWeekPage.dayRowKey(data.days[i].day),
                  day: data.days[i],
                  last: i == data.days.length - 1,
                  onOpenDay: () =>
                      _openView(V3CalendarView.day, data.days[i].day),
                  body: V3AgendaBody(
                    day: data.days[i],
                    who: data.who,
                    viewer: header.viewer,
                    partner: header.partner,
                    partnerName: people.partnerName,
                    onPlan: (p) => _openPlan(p, data.days[i].day),
                  ),
                ),
            ],
          ),
        ),
      ),
    ];
  }
}

// =============================================================================
// Rest of the week
// =============================================================================

class _WeekFree extends StatelessWidget {
  final V3CalendarWeekData data;

  const _WeekFree({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final together = data.who == V3CalendarWho.together;
    final says = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          together ? 'free together' : 'free',
          style: V3Text.planTitle.copyWith(
            fontWeight: FontWeight.w600,
            color: V3Colors.ink,
          ),
        ),
        if (data.mostLine != null)
          V3InlineMonoText(
            text: data.mostLine!,
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
      ],
    );
    final figure = Text(
      data.figure,
      style: V3Text.monoFree.copyWith(color: V3Colors.ink),
    );
    final big =
        MediaQuery.textScalerOf(context).scale(1) > 1.3 ||
        data.figure.length > 4;
    return Padding(
      padding: const EdgeInsets.only(top: V3Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          V3Section(
            label: data.freeLabel!, // NO-FRAME: "The week" ahead of this one.
            uppercase: true,
            trailing: Text(
              data.freeRange!,
              style: V3Text.monoCaps.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.graphite,
              ),
            ),
          ),
          Semantics(
            container: true,
            label:
                '${formatDuration(data.freeMinutes)} ${together ? 'free together' : 'free'}.'
                '${data.mostLine == null ? '' : ' ${data.mostLine}.'}'
                ' ${data.barsSemantics}.',
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (big)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [figure, says],
                  )
                else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      figure,
                      const SizedBox(width: V3Space.gridGap),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: V3Space.xs),
                          child: says,
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: V3Space.md),
                _WeekBars(key: V3CalendarWeekPage.barsKey, bars: data.bars),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Seven bars of half-hour lines (486:26965): green lines for free time,
/// one flat line for a day that is over, the day letter under each.
class _WeekBars extends StatelessWidget {
  final List<V3WeekBar> bars;

  const _WeekBars({super.key, required this.bars});

  /// 21 lines of 3dp plus the flat line.
  static const double _height = kWeekBarMaxLines * 3.0 + V3Space.xs;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final b in bars)
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: _height,
                  width: V3Size.avatarSmall + V3Space.xxs,
                  child: CustomPaint(
                    painter: _BarPainter(b.isPast ? 0 : b.lines),
                  ),
                ),
                const SizedBox(height: V3Space.sm),
                Text(
                  'MTWTFSS'[b.day.weekday - 1],
                  style: V3Text.tinyCaps.copyWith(
                    color: b.isToday ? V3Colors.burnt : V3Colors.midText,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _BarPainter extends CustomPainter {
  final int lines;
  const _BarPainter(this.lines);

  @override
  void paint(Canvas canvas, Size size) {
    const pitch = 3.0;
    final paint = Paint()..strokeWidth = V3Size.iconStroke;
    if (lines <= 0) {
      paint.color = V3Colors.line;
      final y = size.height - V3Size.iconStroke / 2;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
      return;
    }
    paint.color = V3Colors.good;
    for (var i = 0; i < lines; i++) {
      final y = size.height - V3Size.iconStroke / 2 - i * pitch;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BarPainter old) => old.lines != lines;
}

// =============================================================================
// Day by day
// =============================================================================

class _WeekDayRow extends StatelessWidget {
  final V3AgendaDay day;
  final bool last;
  final VoidCallback onOpenDay;
  final Widget body;

  const _WeekDayRow({
    super.key,
    required this.day,
    required this.last,
    required this.onOpenDay,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    // The row is the button and says the day; the date is read with it.
    final date = ExcludeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onOpenDay,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: V3Size.minTapTarget,
            minHeight: V3Size.minTapTarget,
          ),
          // The date hugs its text and sits centred (change 70: no fixed
          // 10-high column spilling over the hairlines).
          child: Column(
            key: V3CalendarWeekPage.dateKey(day.day),
            crossAxisAlignment: CrossAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${day.day.day}',
                style: V3Text.monoCard.copyWith(
                  color: day.isPast ? V3Colors.midText : V3Colors.ink,
                ),
              ),
              Text(
                day.weekdayLabel,
                style: V3Text.tinyCaps.copyWith(
                  color: day.isToday ? V3Colors.burnt : V3Colors.graphite,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      button: true,
      label: day.semantics,
      hint: 'Opens the day',
      onTap: onOpenDay,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onOpenDay,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: V3Space.md),
          decoration: last
              ? null
              : const BoxDecoration(
                  border: Border(bottom: BorderSide(color: V3Colors.line)),
                ),
          child: stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Align(alignment: Alignment.centerLeft, child: date),
                    const SizedBox(height: V3Space.sm),
                    body,
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(width: V3Size.iconPlate + V3Space.xs, child: date),
                    const SizedBox(width: V3Space.gridGap),
                    Expanded(child: body),
                  ],
                ),
        ),
      ),
    );
  }
}
