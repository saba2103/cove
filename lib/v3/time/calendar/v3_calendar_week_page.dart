import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../add/v3_add.dart';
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
import '../../view/v3_view.dart' show V3View;
import '../time_empty.dart';
import '../../view/partner_words.dart';

/// A fling faster than this (dp/s) moves a week or a month.
const double kCalendarSwipeVelocity = 300;

/// The Calendar Week page (`V3.7e`; Figma 486:26934, 486:29282): free time
/// left in the week, its seven bars and each day as a row. A week ahead
/// shows its free evenings and a week gone how it went, each with one row
/// per day (`V3.17d`, entries 54 and 76; 692:41660, 692:41749). ‹ › on the
/// label row step one week.
class V3CalendarWeekPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_calendar_week');
  static const ValueKey<String> emptyKey = ValueKey<String>(
    'v3_calendar_week_empty',
  );
  static const ValueKey<String> emptyAddKey = ValueKey<String>(
    'v3_calendar_week_empty_add',
  );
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
  static const ValueKey<String> labelRowKey = ValueKey<String>(
    'v3_calendar_week_label_row',
  );
  static const ValueKey<String> prevKey = ValueKey<String>(
    'v3_calendar_week_prev',
  );
  static const ValueKey<String> nextKey = ValueKey<String>(
    'v3_calendar_week_next',
  );
  static const ValueKey<String> eveningsKey = ValueKey<String>(
    'v3_calendar_week_evenings',
  );
  static const ValueKey<String> wentKey = ValueKey<String>(
    'v3_calendar_week_went',
  );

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
    final people = ref.watch(v3TimePeopleProvider);
    final hasPartner = people.partnerId != null;
    final async = ref.watch(v3CalendarWeekDataProvider(monday));
    final plansFailed = ref.watch(v3PartnerPlansFailedProvider);
    final retry = ref.watch(v3PartnerPlansRetryProvider);
    final range = weekStartOf(today) == monday
        ? dayRangeLabel(monday, addDays(monday, 6))
        : weekRangeLabel(monday, addDays(monday, 6));

    final header = _sorted(
      1,
      V3PageHeader(
        title: weekTitle(monday, today),
        // 692:41916: "Ancy's week · 19 to 25 Oct" in the partner's view.
        subtitle:
            hasPartner && ref.watch(v3CalendarWhoProvider) == V3View.partner
            ? '${partnerViewSub(people.partnerName ?? kYourPartner, 'week')} · $range'
            : range,
        trailing: hasPartner ? const V3CalendarWhoPill() : null,
      ),
    );

    return V3Scaffold(
      key: V3CalendarWeekPage.pageKey,
      controller: widget.scrollController,
      onRefresh: plansFailed ? retry : null,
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
            if (plansFailed)
              _sorted(
                1.8,
                V3PartnerPlansErrorCard(
                  partnerName: people.partnerName ?? kYourPartner,
                  onRetry: retry,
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
              data: (data) => _content(context, data, day),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(
    BuildContext context,
    V3CalendarWeekData data,
    DateTime day,
  ) {
    final header = ref.watch(v3HomeHeaderProvider);
    final people = ref.watch(v3TimePeopleProvider);
    V3AgendaBody bodyOf(V3AgendaDay d, {bool timeInCard = false}) =>
        V3AgendaBody(
          timeInCard: timeInCard,
          day: d,
          who: data.who,
          viewer: header.viewer,
          partner: header.partner,
          partnerName: people.partnerName,
          onPlan: (p) => _openPlan(p, d.day),
        );
    // An empty week (692:42666; `V3.17i`).
    // NO-FRAME: this week keeps its chart; a week ahead drops Free together.
    // A week gone keeps its rows ("Nothing planned"): "yet" is for later.
    final empty = data.hasNoPlans && !data.isPastWeek
        ? _sorted(
            2.6,
            Padding(
              padding: const EdgeInsets.only(top: V3Space.lg),
              child: V3TimeEmpty(
                key: V3CalendarWeekPage.emptyKey,
                title: 'An empty week',
                line: emptyWeekLine(
                  data.who,
                  people.partnerName ?? kYourPartner,
                ),
                actionLabel: 'Add a plan',
                actionKey: V3CalendarWeekPage.emptyAddKey,
                onAction: () => unawaited(
                  V3AddFlow.show(
                    context,
                    anchor: data.isThisWeek ? data.today : data.monday,
                    initialType: V3AddType.plan,
                  ),
                ),
              ),
            ),
          )
        : null;
    final labelRow = _sorted(
      2,
      Padding(
        padding: const EdgeInsets.only(top: V3Space.md),
        child: _WeekLabelRow(
          key: V3CalendarWeekPage.labelRowKey,
          label: data.label,
          range: data.labelRange,
          onPrev: () => _moveWeek(day, -1),
          onNext: () => _moveWeek(day, 1),
        ),
      ),
    );
    if (!data.isThisWeek) {
      final went = data.went;
      return [
        labelRow,
        if (data.isPastWeek && !went.isEmpty)
          _sorted(
            2.5,
            _WeekWentCard(key: V3CalendarWeekPage.wentKey, went: went),
          )
        else if (!data.isPastWeek && empty == null)
          _sorted(
            2.5,
            _WeekEveningsCard(key: V3CalendarWeekPage.eveningsKey, data: data),
          ),
        // Another empty week: the block says it once, not seven times.
        if (empty != null)
          empty
        else
          _sorted(
            3,
            Padding(
              key: V3CalendarWeekPage.daysKey,
              padding: const EdgeInsets.only(top: V3Space.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < data.days.length; i++)
                    _otherWeekRow(
                      data.days[i],
                      last: i == data.days.length - 1,
                      past: data.isPastWeek,
                      bodyOf: bodyOf,
                    ),
                ],
              ),
            ),
          ),
      ];
    }
    final readout = data.readout(calendarAmount);
    return [
      labelRow,
      _sorted(2.5, _WeekFree(key: V3CalendarWeekPage.freeKey, data: data)),
      ?empty,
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
                  semantics: data.days[i].semantics,
                  last: i == data.days.length - 1,
                  onOpenDay: () =>
                      _openView(V3CalendarView.day, data.days[i].day),
                  body: bodyOf(data.days[i]),
                ),
            ],
          ),
        ),
      ),
    ];
  }

  /// A day of a week ahead or gone (692:41660, 692:41749): its plans, or
  /// "Free" / "Nothing planned". The small lines of this week are not shown.
  Widget _otherWeekRow(
    V3AgendaDay d, {
    required bool last,
    required bool past,
    required V3AgendaBody Function(V3AgendaDay, {bool timeInCard}) bodyOf,
  }) {
    final shown = V3AgendaDay(
      day: d.day,
      isToday: d.isToday,
      isPast: d.isPast,
      gifts: d.gifts,
      plans: d.plans,
      lines: const <V3AgendaLine>[],
      freeMinutes: d.freeMinutes,
      due: d.due,
    );
    final empty = d.plans.isEmpty && d.gifts.isEmpty;
    final word = past ? 'Nothing planned' : 'Free';
    return _WeekDayRow(
      key: V3CalendarWeekPage.dayRowKey(d.day),
      day: d,
      compact: true,
      semantics: empty ? '${shown.semantics} $word.' : shown.semantics,
      last: last,
      onOpenDay: () => _openView(V3CalendarView.day, d.day),
      body: empty
          // The row already says it.
          ? ExcludeSemantics(
              child: Text(
                word,
                style: V3Text.secondary.copyWith(color: V3Colors.graphite),
              ),
            )
          : bodyOf(shown, timeInCard: true),
    );
  }
}

// =============================================================================
// The label row and its arrows (entry 76)
// =============================================================================

/// `REST OF THE WEEK · 21 TO 25 OCT ‹ ›` (692:34031, 692:41680, 692:41769):
/// the words and dates wrap; the arrows stay at the end of the row.
class _WeekLabelRow extends StatelessWidget {
  final String label;
  final String range;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  const _WeekLabelRow({
    super.key,
    required this.label,
    required this.range,
    required this.onPrev,
    required this.onNext,
  });

  /// One arrow: a 16 glyph in a 44 square, the glyph moved [shift] off
  /// centre so the pair sits 16 apart.
  Widget _arrow(
    Key key,
    V3IconKey icon,
    String label,
    VoidCallback onTap,
    double shift,
  ) => Semantics(
    button: true,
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
              color: V3Colors.ink,
              excludeFromSemantics: true,
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    // Glyph centres 32 apart (16 glyph, 16 gap) in two 44 targets.
    const shift = (V3Size.minTapTarget - 2 * V3Size.chevron) / 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(height: V3Size.hairline, color: V3Colors.ink),
        Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: V3Space.sm),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: V3Space.sm,
                  runSpacing: V3Space.xs,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        label.toUpperCase(),
                        style: V3Text.widgetCaps.copyWith(
                          color: V3Colors.graphite,
                        ),
                      ),
                    ),
                    Text(
                      range,
                      style: V3Text.monoCaps.copyWith(
                        fontWeight: FontWeight.w400,
                        color: V3Colors.graphite,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            _arrow(
              V3CalendarWeekPage.prevKey,
              V3IconKey.chevronLeft,
              'Last week',
              onPrev,
              shift,
            ),
            _arrow(
              V3CalendarWeekPage.nextKey,
              V3IconKey.chevronRight,
              'Next week',
              onNext,
              -shift,
            ),
          ],
        ),
      ],
    );
  }
}

// =============================================================================
// A week ahead, a week gone (entry 54)
// =============================================================================

/// FREE TOGETHER on a week ahead (692:41692): `11 h in 4 evenings`.
class _WeekEveningsCard extends StatelessWidget {
  final V3CalendarWeekData data;

  const _WeekEveningsCard({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final together = data.who == V3CalendarWho.together;
    final label = together ? 'Free together' : 'Free';
    // NO-FRAME (PROPOSED): a week ahead with no free evening (the Day page's
    // words for a later day with no free window).
    final title =
        data.eveningsTitle ??
        (together ? 'No free time together.' : 'No free time.');
    final line = data.eveningsLine;
    return V3AgendaCard(
      label: label,
      labelColor: V3Colors.goodText,
      sentence: [
        '$label: ${title.endsWith('.') ? title : '$title.'}',
        ?line,
      ].join(' '),
      children: [
        V3InlineMonoText(
          text: title,
          proseStyle: V3Text.planTitle.copyWith(
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
            color: V3Colors.ink,
          ),
        ),
        if (line != null) ...[
          const SizedBox(height: V3Space.xs),
          Text(
            line,
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
        ],
      ],
    );
  }
}

/// HOW THE WEEK WENT on a week gone (692:41749): **41** of 46 done. Never
/// red, never a score or a percentage.
class _WeekWentCard extends StatelessWidget {
  final V3DayWent went;

  const _WeekWentCard({super.key, required this.went});

  @override
  Widget build(BuildContext context) => V3AgendaCard(
    label: 'How the week went',
    labelColor: V3Colors.graphite,
    sentence: 'How the week went: ${went.done} ${went.ofLine}. ${went.counts}',
    children: [
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: V3Space.sm,
        children: [
          Text(
            '${went.done}',
            style: V3Text.monoStand.copyWith(
              fontWeight: FontWeight.w500,
              color: V3Colors.ink,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: V3Space.xs),
            child: V3InlineMonoText(
              text: went.ofLine,
              proseStyle: V3Text.secondary.copyWith(color: V3Colors.ink),
            ),
          ),
        ],
      ),
      const SizedBox(height: V3Space.xs),
      V3InlineMonoText(
        text: went.counts,
        proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
      ),
    ],
  );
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
      padding: const EdgeInsets.only(top: V3Space.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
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
  final String semantics;

  /// A week ahead or gone: the day letter over a small date (692:41660).
  final bool compact;

  const _WeekDayRow({
    super.key,
    required this.day,
    required this.last,
    required this.onOpenDay,
    required this.body,
    required this.semantics,
    this.compact = false,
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
            children: compact
                ? [
                    Text(
                      'MTWTFSS'[day.day.weekday - 1],
                      style: V3Text.tinyCaps.copyWith(color: V3Colors.ink),
                    ),
                    Text(
                      '${day.day.day}',
                      style: V3Text.monoSmall.copyWith(
                        color: V3Colors.graphite,
                      ),
                    ),
                  ]
                : [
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
      label: semantics,
      hint: 'Opens the day',
      onTap: onOpenDay,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onOpenDay,
        child: Container(
          padding: EdgeInsets.symmetric(
            vertical: compact ? V3Space.xs : V3Space.md,
          ),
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
                    SizedBox(
                      width: compact
                          ? V3Size.minTapTarget
                          : V3Size.iconPlate + V3Space.xs,
                      child: date,
                    ),
                    SizedBox(width: compact ? V3Space.sm : V3Space.gridGap),
                    Expanded(child: body),
                  ],
                ),
        ),
      ),
    );
  }
}
