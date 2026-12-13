import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shape/cove_shape.dart';
import '../../../core/utils/cove_currency_formatter.dart';
import '../../add/v3_add.dart';
import '../../charts/v3_free_strip.dart';
import '../../home/home_headline.dart' show homeTimeZoneOffsetProvider;
import '../../home/v3_home_data.dart' show v3HomeHeaderProvider;
import '../../spends/v3_day_spend_sheet.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_day_one.dart';
import '../../widgets/v3_widgets.dart';
import '../asks/ask_data.dart' show clashCountLabel;
import '../asks/ask_providers.dart';
import '../asks/v3_ask_card.dart';
import '../asks/v3_clash_card.dart';
import '../fill_the_gaps.dart';
import '../time_format.dart';
import '../time_occurrences.dart';
import '../time_page_data.dart' show joinWithAnd, V3TimeOwner;
import '../time_page_providers.dart';
import '../sheets/v3_plan_sheet.dart';
import '../sheets/v3_routine_sheet.dart';
import '../habits/v3_habit_form.dart';
import '../habits/v3_habit_sticks_page.dart';
import '../habits/v3_habit_view.dart';
import '../habits/v3_habits_page.dart';
import '../routines/v3_routine_form.dart';
import '../routines/v3_routines_page.dart';
import 'calendar_agenda.dart' show V3AgendaCard;
import 'calendar_day_data.dart';
import 'calendar_header.dart';
import 'calendar_providers.dart';
import '../../view/v3_view.dart' show V3View;
import 'calendar_timeline.dart';
import '../time_empty.dart';
import 'routines_foot.dart';
import '../../view/partner_words.dart';

/// How long a Fill the gaps add keeps its Undo.
const Duration kGapUndo = Duration(seconds: 5);

/// Pages either side of this week in the strip's pager.
const int _kWeekPagerCentre = 5200;

/// The Calendar Day page (`V3.7d`; Figma 486:26393, 486:27468, 486:28810,
/// 486:30704): the day, who is shown, free time, the schedule and Fill the
/// gaps. Since `V3.17a` (change 39) it is the Time tab's root, with Habits
/// today at its foot and the day-one starters.
class V3CalendarDayPage extends ConsumerStatefulWidget {
  static const String routeName = '/v3/time/calendar/day';

  static const ValueKey<String> pageKey = ValueKey<String>('v3_calendar_day');
  static const ValueKey<String> whoPillKey = V3CalendarKeys.whoPill;
  static const ValueKey<String> whoMenuKey = V3CalendarKeys.whoMenu;
  static const ValueKey<String> weekStripKey = ValueKey<String>(
    'v3_calendar_week_strip',
  );
  static const ValueKey<String> allDayKey = ValueKey<String>(
    'v3_calendar_all_day',
  );
  static const ValueKey<String> bigDayRowKey = ValueKey<String>(
    'v3_calendar_big_day',
  );
  static const ValueKey<String> spentRowKey = ValueKey<String>(
    'v3_calendar_spent',
  );
  static const ValueKey<String> freeKey = ValueKey<String>('v3_calendar_free');
  static const ValueKey<String> laterCardKey = ValueKey<String>(
    'v3_calendar_later_card',
  );
  static const ValueKey<String> wentCardKey = ValueKey<String>(
    'v3_calendar_went_card',
  );
  static const ValueKey<String> freeStripKey = ValueKey<String>(
    'v3_calendar_free_strip',
  );
  static const ValueKey<String> otherFreeKey = ValueKey<String>(
    'v3_calendar_other_free',
  );
  static const ValueKey<String> fillLinkKey = ValueKey<String>(
    'v3_calendar_fill_link',
  );
  static const ValueKey<String> scheduleKey = ValueKey<String>(
    'v3_calendar_schedule',
  );
  static const ValueKey<String> earlierKey = ValueKey<String>(
    'v3_calendar_earlier',
  );
  static const ValueKey<String> hiddenNoteKey = ValueKey<String>(
    'v3_calendar_hidden_note',
  );
  static const ValueKey<String> emptyAddKey = ValueKey<String>(
    'v3_calendar_empty_add',
  );
  static const ValueKey<String> emptyKey = ValueKey<String>(
    'v3_calendar_empty',
  );
  static const ValueKey<String> gapsKey = ValueKey<String>('v3_calendar_gaps');
  static const ValueKey<String> habitsTodayKey = ValueKey<String>(
    'v3_calendar_habits_today',
  );
  static const ValueKey<String> trackerKey = ValueKey<String>(
    'v3_calendar_tracker',
  );
  static const ValueKey<String> routinesFootKey = ValueKey<String>(
    'v3_calendar_routines_foot',
  );
  static const ValueKey<String> dayOneKey = ValueKey<String>(
    'v3_calendar_day_one',
  );
  static const ValueKey<String> loadingKey = ValueKey<String>(
    'v3_calendar_loading',
  );
  static const ValueKey<String> errorKey = ValueKey<String>(
    'v3_calendar_error',
  );

  static ValueKey<String> viewKey(String view) => V3CalendarKeys.view(view);
  static ValueKey<String> whoOptionKey(V3CalendarWho who) =>
      V3CalendarKeys.whoOption(who);
  static ValueKey<String> dayKey(DateTime d) =>
      ValueKey<String>('v3_calendar_day_${isoDate(d)}');
  static ValueKey<String> chipKey(String chip) =>
      ValueKey<String>('v3_calendar_chip_$chip');
  static ValueKey<String> habitRowKey(String id) =>
      ValueKey<String>('v3_calendar_habit_$id');
  static ValueKey<String> habitTodayRowKey(String id) =>
      ValueKey<String>('v3_calendar_habit_today_$id');
  static ValueKey<String> dayOneStepKey(int step) =>
      ValueKey<String>('v3_calendar_day_one_$step');
  static ValueKey<String> gapAddKey(String id) =>
      ValueKey<String>('v3_calendar_gap_add_$id');

  /// The day it opens on (civil date); null is today.
  final DateTime? initialDay;
  final ValueChanged<DateTime>? onDayChanged;
  final bool hasBottomNav;

  /// The Time tab's controller (tap Time again to go to the top); null uses
  /// the page's own.
  final ScrollController? scrollController;

  /// Opens "Earlier today" on first show (null: closed on today, open on
  /// other days).
  final bool? initialEarlierOpen;

  /// Test hooks; null opens the real destinations.
  final ValueChanged<String>? onOpenView;
  final ValueChanged<V3ScheduleItem>? onOpenItem;
  final ValueChanged<String>? onOpenHabit;
  final ValueChanged<DateTime>? onOpenSpends;
  final VoidCallback? onOpenHabits;
  final VoidCallback? onAddPlan;
  final ValueChanged<String>? onOpenRoutine;
  final VoidCallback? onOpenRoutines;
  final VoidCallback? onAddRoutine;

  const V3CalendarDayPage({
    super.key,
    this.initialDay,
    this.onDayChanged,
    this.hasBottomNav = true,
    this.scrollController,
    this.initialEarlierOpen,
    this.onOpenView,
    this.onOpenItem,
    this.onOpenHabit,
    this.onOpenSpends,
    this.onOpenHabits,
    this.onAddPlan,
    this.onOpenRoutine,
    this.onOpenRoutines,
    this.onAddRoutine,
  });

  /// Opens the Day page over the current page (Home's plan rows, an ask
  /// notification). The Time tab shows it as its root instead.
  static Future<void> push(
    BuildContext context, {
    DateTime? day,
    ValueChanged<DateTime>? onDayChanged,
  }) => Navigator.of(context).push<void>(
    CupertinoPageRoute<void>(
      settings: const RouteSettings(name: routeName),
      builder: (_) =>
          V3CalendarDayPage(initialDay: day, onDayChanged: onDayChanged),
    ),
  );

  @override
  ConsumerState<V3CalendarDayPage> createState() => _V3CalendarDayPageState();
}

class _V3CalendarDayPageState extends ConsumerState<V3CalendarDayPage> {
  final GlobalKey<V3ToastHostState> _localToastHostKey =
      GlobalKey<V3ToastHostState>();
  final GlobalKey _gapsGlobalKey = GlobalKey();
  final ScrollController _ownScroll = ScrollController();
  ScrollController get _scroll => widget.scrollController ?? _ownScroll;
  late final PageController _weeks = PageController(
    initialPage: _kWeekPagerCentre,
  );

  DateTime? _day;
  bool? _earlierOpen;

  /// Fill the gaps jobs added on this phone, job id to the plan written.
  final Map<String, String?> _added = <String, String?>{};

  @override
  void initState() {
    super.initState();
    final d = widget.initialDay;
    _day = d == null ? null : civilDate(d);
    _earlierOpen = widget.initialEarlierOpen;
  }

  @override
  void dispose() {
    _ownScroll.dispose();
    _weeks.dispose();
    super.dispose();
  }

  DateTime get _today => ref.read(v3CalendarTodayProvider);

  int _pageFor(DateTime day) =>
      _kWeekPagerCentre +
      daysBetween(weekStartOf(_today), weekStartOf(day)) ~/ 7;

  DateTime _mondayFor(int page) =>
      addDays(weekStartOf(_today), (page - _kWeekPagerCentre) * 7);

  void _select(DateTime day) {
    final d = civilDate(day);
    setState(() {
      _day = d;
      _earlierOpen = null;
    });
    widget.onDayChanged?.call(d);
    final page = _pageFor(d);
    if (_weeks.hasClients && _weeks.page?.round() != page) {
      _weeks.jumpToPage(page);
    }
  }

  V3ToastHostState? _toastHost(BuildContext context) =>
      V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState;

  // ---------------------------------------------------------------------------
  // Navigation
  // ---------------------------------------------------------------------------

  void _openView(BuildContext context, String view, DateTime day) {
    if (widget.onOpenView != null) return widget.onOpenView!(view);
    switch (view) {
      case 'week':
        openCalendarView(
          context,
          V3CalendarView.week,
          day,
          onDayChanged: widget.onDayChanged,
        );
      case 'month':
        openCalendarView(
          context,
          V3CalendarView.month,
          day,
          onDayChanged: widget.onDayChanged,
        );
      default:
        openCalendarView(
          context,
          V3CalendarView.day,
          day,
          onDayChanged: widget.onDayChanged,
        );
    }
  }

  void _openItem(BuildContext context, V3ScheduleItem item, DateTime day) {
    if (widget.onOpenItem != null) return widget.onOpenItem!(item);
    switch (item.kind) {
      case V3ScheduleKind.plan:
        unawaited(
          V3PlanSheet.show(
            context,
            planId: item.id,
            toastHost: _toastHost(context),
          ),
        );
      case V3ScheduleKind.routine:
        unawaited(
          V3RoutineSheet.show(
            context,
            routineEventId: item.id,
            day: day,
            toastHost: _toastHost(context),
          ),
        );
      case V3ScheduleKind.habit:
        _openHabit(context, item.id);
    }
  }

  void _openHabit(BuildContext context, String habitId) {
    if (widget.onOpenHabit != null) return widget.onOpenHabit!(habitId);
    unawaited(
      V3HabitItem.open(
        context,
        habitId: habitId,
        member: _habitMember(habitId),
        toastHost: _toastHost(context),
      ),
    );
  }

  /// Who a habit opens as: the person the view shows it for (the Day
  /// maths' `memberFor`), so your partner's habit opens read only, with
  /// no pencil, Pause or Stop (V3.17j).
  String? _habitMember(String habitId) {
    final people = ref.read(v3TimePeopleProvider);
    final partner = people.partnerId;
    if (partner == null) return null;
    switch (ref.read(v3CalendarWhoProvider)) {
      case V3View.viewer:
        return people.viewerId;
      case V3View.partner:
        return partner;
      case V3View.together:
        for (final h in ref.read(v3TimeSourcesProvider).value?.habits ?? []) {
          if (h.id != habitId) continue;
          final mine = h.createdBy == people.viewerId || (h.withBoth ?? false);
          return mine ? people.viewerId : partner;
        }
        return null;
    }
  }

  void _openHabits(BuildContext context) {
    if (widget.onOpenHabits != null) return widget.onOpenHabits!();
    unawaited(V3HabitsPage.push(context));
  }

  /// A stop on the Routines line opens the routine's own sheet, the
  /// variant with Done for today (692:39034; `V3.17e`).
  void _openRoutine(BuildContext context, String id, DateTime day) {
    if (widget.onOpenRoutine != null) return widget.onOpenRoutine!(id);
    unawaited(
      V3RoutineSheet.show(
        context,
        routineEventId: id,
        day: day,
        fromList: true,
        toastHost: _toastHost(context),
      ),
    );
  }

  void _openRoutines(BuildContext context) {
    if (widget.onOpenRoutines != null) return widget.onOpenRoutines!();
    unawaited(V3RoutinesPage.push(context));
  }

  void _addRoutine(BuildContext context) {
    if (widget.onAddRoutine != null) return widget.onAddRoutine!();
    unawaited(V3RoutineForm.show(context, toastHost: _toastHost(context)));
  }

  void _addPlan(BuildContext context, DateTime day) {
    if (widget.onAddPlan != null) return widget.onAddPlan!();
    unawaited(
      V3AddFlow.show(context, anchor: day, initialType: V3AddType.plan),
    );
  }

  void _openSpends(BuildContext context, DateTime day) {
    if (widget.onOpenSpends != null) return widget.onOpenSpends!(day);
    unawaited(
      V3DaySpendSheet.show(
        context: context,
        date: DateTime(day.year, day.month, day.day),
      ),
    );
  }

  void _scrollToGaps() {
    final ctx = _gapsGlobalKey.currentContext;
    if (ctx == null) return;
    unawaited(
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Fill the gaps
  // ---------------------------------------------------------------------------

  Future<void> _addGap(BuildContext context, GapMatch m) async {
    final key = m.job.id;
    if (_added.containsKey(key)) return;
    final writer = ref.read(v3GapPlanWriterProvider);
    final viewer = ref.read(v3TimePeopleProvider).viewerId;
    final offset = ref.read(homeTimeZoneOffsetProvider);
    final zone = offset == null
        ? CoveTimeZone.device
        : CoveTimeZone.fixed(offset);
    final day = m.window.day!;
    final wall = DateTime.utc(
      day.year,
      day.month,
      day.day,
    ).add(Duration(minutes: m.window.displayStartMinutes));
    final start = zone.toInstant(wall).toLocal();
    final end = start.add(Duration(minutes: m.job.minutes));
    final base = m.job.kind == GapJobKind.bill
        ? 'Pay ${m.job.title}'
        : m.job.title;
    final host = _toastHost(context);
    setState(() => _added[key] = null);
    final write = writer.add(
      title: base,
      start: start,
      end: end,
      owner: viewer,
    );
    host?.show(
      CoveToastEntry(
        message: m.isTomorrow
            ? '$base goes in tomorrow’s gap'
            : '$base goes in tonight’s gap',
        duration: kGapUndo,
        onUndo: () {
          if (mounted) setState(() => _added.remove(key));
          unawaited(write.then(writer.remove));
        },
      ),
    );
    try {
      final id = await write;
      if (mounted && _added.containsKey(key)) setState(() => _added[key] = id);
    } catch (_) {
      if (mounted) setState(() => _added.remove(key));
      host?.dismiss();
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  Widget _sorted(double order, Widget child) => Semantics(
    sortKey: OrdinalSortKey(order),
    container: true,
    explicitChildNodes: true,
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final child = Builder(builder: _buildPage);
    if (V3ToastHost.maybeOf(context) != null) return child;
    return V3ToastHost(key: _localToastHostKey, child: child);
  }

  Widget _buildPage(BuildContext context) {
    final today = ref.watch(v3CalendarTodayProvider);
    final day = _day ?? today;
    final people = ref.watch(v3TimePeopleProvider);
    final hasPartner = people.partnerId != null;
    final partnerName = people.partnerName ?? kYourPartner;
    final async = ref.watch(v3CalendarDayDataProvider(day));
    final plansFailed = ref.watch(v3PartnerPlansFailedProvider);
    final retry = ref.watch(v3PartnerPlansRetryProvider);

    final header = _sorted(
      1,
      V3PageHeader(
        title: weekdayLong(day),
        fitTitle: true,
        // 692:41837: "Ancy's day · 21 Oct" in the partner's view.
        subtitle:
            hasPartner && ref.watch(v3CalendarWhoProvider) == V3View.partner
            ? '${partnerViewSub(partnerName, 'day')} · ${day.day} ${monthShort(day.month)}'
            : calendarDaySubtitle(day, today),
        trailing: hasPartner ? const V3CalendarWhoPill() : null,
      ),
    );

    Widget body(Widget content) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _sorted(
          1.5,
          V3CalendarViewTabs(
            selected: V3CalendarView.day,
            onTap: (v) => _openView(context, v.name, day),
          ),
        ),
        const SizedBox(height: V3Space.md),
        _sorted(
          2,
          _WeekStrip(
            key: V3CalendarDayPage.weekStripKey,
            controller: _weeks,
            selected: day,
            mondayFor: _mondayFor,
            onSelect: _select,
            onPageChanged: (page) {
              final monday = _mondayFor(page);
              if (weekStartOf(day) != monday) {
                _select(addDays(day, daysBetween(weekStartOf(day), monday)));
              }
            },
          ),
        ),
        if (plansFailed)
          _sorted(
            2.4,
            V3PartnerPlansErrorCard(partnerName: partnerName, onRetry: retry),
          ),
        _sorted(
          2.5,
          V3AskSlot(
            padding: const EdgeInsets.only(top: V3Space.xs, bottom: V3Space.xs),
            toastHost: _toastHost,
          ),
        ),
        // A habit that stuck (V3.9g), moved here from the old Time page
        // (V3.17a; frame 692:42597 puts it under the strip). Yours only:
        // not in your partner's view.
        if (day == today && ref.watch(v3CalendarWhoProvider) != V3View.partner)
          _sorted(
            2.6,
            const V3HabitSticksSlot(
              padding: EdgeInsets.only(top: V3Space.xs, bottom: V3Space.xs),
            ),
          ),
        content,
      ],
    );

    return V3Scaffold(
      key: V3CalendarDayPage.pageKey,
      controller: _scroll,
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
      body: async.when(
        loading: () => body(
          const SizedBox(
            key: V3CalendarDayPage.loadingKey,
            height: V3Size.rowHeight,
          ),
        ),
        // NO-FRAME: Calendar Day error line (Time page's one grey line).
        error: (_, _) => body(
          Padding(
            padding: const EdgeInsets.only(top: V3Space.lg),
            child: Text(
              "Can't show your plans right now.",
              key: V3CalendarDayPage.errorKey,
              style: V3Text.secondary.copyWith(color: V3Colors.graphite),
            ),
          ),
        ),
        data: (data) => body(
          ref.watch(v3TimeIsDayOneProvider)
              ? _dayOne(context, data.day)
              : _content(context, data),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, V3CalendarDayData data) {
    final header = ref.watch(v3HomeHeaderProvider);
    final people = ref.watch(v3TimePeopleProvider);
    final allDay = _AllDay(
      key: V3CalendarDayPage.allDayKey,
      data: data,
      onBigDay: () => _openView(context, 'day', data.bigDay!.day),
      onHabit: (id) => _openHabit(context, id),
      onPlan: () => _openView(context, 'day', data.day),
      onSpent: () => _openSpends(context, data.day),
    );
    final earlierOpen = _earlierOpen ?? !data.isToday;
    final clash = ref.watch(v3ClashCardProvider(data.day));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // A later or past day's card sits under the week strip (692:41536,
        // 692:41599); today keeps All day above Rest of today.
        if (!data.isToday) ?_dayCard(data),
        if (allDay.hasRows) _sorted(3, allDay),
        if (data.isToday)
          _sorted(
            4,
            _FreeSection(
              key: V3CalendarDayPage.freeKey,
              data: data,
              partner: data.who == V3CalendarWho.viewer
                  ? header.partner
                  : header.viewer,
              onFill: data.gaps.isEmpty ? null : _scrollToGaps,
            ),
          ),
        _sorted(
          5,
          _Schedule(
            key: V3CalendarDayPage.scheduleKey,
            data: data,
            readout: clash == null ? null : clashCountLabel(clash.count),
            clash: clash == null
                ? null
                : V3ClashSlot(
                    day: data.day,
                    padding: const EdgeInsets.only(
                      top: V3Space.navPadding,
                      bottom: V3Space.cardPadding,
                    ),
                    toastHost: _toastHost,
                    onMoveOne: (id) => _openItem(
                      context,
                      V3ScheduleItem(
                        kind: V3ScheduleKind.plan,
                        id: id,
                        title: '',
                        startMinute: 0,
                        endMinute: 0,
                        owner: V3TimeOwner.viewer,
                      ),
                      data.day,
                    ),
                  ),
            partnerName: people.partnerName ?? kYourPartner,
            onAddPlan: () => _addPlan(context, data.day),
            earlierOpen: earlierOpen,
            onToggleEarlier: () => setState(() => _earlierOpen = !earlierOpen),
            onChip: (show) =>
                ref.read(v3CalendarShowProvider.notifier).set(show),
            timeline: (items, startHour) => V3CalendarTimeline(
              items: items,
              startHour: startHour,
              endHour: _endHour(items),
              nowMinute: data.isToday ? data.nowMinute : null,
              greyPlans: data.isPast,
              viewer: header.viewer,
              partner: header.partner,
              partnerName: people.partnerName,
              clashIds: clash == null
                  ? const <String>{}
                  : {clash.first.sourceId, clash.second.sourceId},
              onTap: (i) => _openItem(context, i, data.day),
            ),
          ),
        ),
        if (data.gaps.isNotEmpty)
          _sorted(
            6,
            KeyedSubtree(
              key: _gapsGlobalKey,
              child: _Gaps(
                key: V3CalendarDayPage.gapsKey,
                gaps: data.gaps,
                added: _added.keys.toSet(),
                onAdd: (m) => _addGap(context, m),
              ),
            ),
          ),
        if (data.isToday && data.habitsToday.isNotEmpty)
          _sorted(
            7,
            _HabitsToday(
              key: V3CalendarDayPage.habitsTodayKey,
              data: data,
              onTracker: () => _openHabits(context),
              onHabit: (id) => _openHabit(context, id),
            ),
          ),
        if (data.isToday)
          _sorted(
            8,
            V3RoutinesFoot(
              key: V3CalendarDayPage.routinesFootKey,
              stops: data.routineStops,
              nowMinute: data.nowMinute,
              jobsAtHome: data.jobsAtHome,
              viewer: header.viewer,
              partner: header.partner,
              partnerName: people.partnerName,
              onAllRoutines: () => _openRoutines(context),
              onStop: (id) => _openRoutine(context, id, data.day),
              onAdd: () => _addRoutine(context),
            ),
          ),
      ],
    );
  }

  // NO-FRAME (PROPOSED): FREE for one person's view, the plans in HOW IT
  // WENT's line, and no card on a past day with nothing due.
  /// FREE TOGETHER on a later day, HOW IT WENT on a past day (entry 54);
  /// null when a past day had nothing due.
  Widget? _dayCard(V3CalendarDayData data) {
    if (data.isLater) {
      // An empty later day says it once, in the schedule (692:42650).
      if (!data.dayHasAnything) return null;
      return _sorted(
        2.8,
        _LaterDayCard(key: V3CalendarDayPage.laterCardKey, data: data),
      );
    }
    final went = data.went;
    if (went == null || went.isEmpty) return null;
    return _sorted(
      2.8,
      _HowItWentCard(key: V3CalendarDayPage.wentCardKey, went: went),
    );
  }

  /// Day one for Time (`V3.17a`): no plans, routines or habits yet.
  // NO-FRAME: the empty day (692:42650) with the old Time page's three
  // starters (486:35924) under it, in the shared day-one steps.
  Widget _dayOne(BuildContext context, DateTime day) => _sorted(
    3,
    Padding(
      key: V3CalendarDayPage.dayOneKey,
      padding: const EdgeInsets.only(top: V3Space.pickerSectionTop),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Nothing planned',
              style: V3Text.cardTitle.copyWith(
                fontWeight: FontWeight.w700,
                color: V3Colors.ink,
              ),
            ),
          ),
          const SizedBox(height: V3Space.xs),
          Text(
            'A free day for both of you. Add a plan to keep it that way, or not.',
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.pickerSectionTop),
          V3DayOneSteps(
            steps: [
              V3DayOneStep(
                key: V3CalendarDayPage.dayOneStepKey(1),
                title: 'Add a plan',
                subtitle: 'Dinner, a call, a trip.',
                onTap: () => _addPlan(context, day),
              ),
              V3DayOneStep(
                key: V3CalendarDayPage.dayOneStepKey(2),
                title: 'Set up routines',
                subtitle: 'Jobs at home, one owner each.',
                onTap: () => unawaited(V3RoutineForm.show(context)),
              ),
              V3DayOneStep(
                key: V3CalendarDayPage.dayOneStepKey(3),
                title: 'Start a habit',
                subtitle: 'Something small, every day.',
                onTap: () => unawaited(V3HabitForm.show(context)),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  int _endHour(List<V3ScheduleItem> items) {
    var end = 23;
    for (final i in items) {
      final h = (i.endMinute + 59) ~/ 60;
      if (h > end) end = h;
    }
    return end.clamp(23, 24);
  }
}

// =============================================================================
// Header parts
// =============================================================================

class _WeekStrip extends ConsumerWidget {
  final PageController controller;
  final DateTime selected;
  final DateTime Function(int page) mondayFor;
  final ValueChanged<DateTime> onSelect;
  final ValueChanged<int> onPageChanged;

  const _WeekStrip({
    super.key,
    required this.controller,
    required this.selected,
    required this.mondayFor,
    required this.onSelect,
    required this.onPageChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scaler = MediaQuery.textScalerOf(context);
    double line(TextStyle style) => (TextPainter(
      text: TextSpan(text: '0', style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout()).height;
    final height =
        V3Space.weekStripInset * 2 +
        line(V3Text.tinyCaps) +
        line(V3Text.monoWeekDate) +
        line(V3Text.monoCaps) +
        V3Space.navPadding * 2 +
        V3Size.hairline;
    return SizedBox(
      height: height,
      child: PageView.builder(
        controller: controller,
        onPageChanged: onPageChanged,
        itemBuilder: (context, page) {
          final monday = mondayFor(page);
          final days = ref.watch(v3CalendarWeekProvider(monday));
          return Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: _DayTile(
                    day: addDays(monday, i),
                    info: days?[i],
                    selected: addDays(monday, i) == selected,
                    onTap: () => onSelect(addDays(monday, i)),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _DayTile extends StatelessWidget {
  final DateTime day;
  final V3WeekStripDay? info;
  final bool selected;
  final VoidCallback onTap;

  const _DayTile({
    required this.day,
    required this.info,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final i = info;
    final past = i?.isPast ?? false;
    final today = i?.isToday ?? false;
    Widget dot(Color c) => Container(
      width: V3Space.xs,
      height: V3Space.xs,
      margin: const EdgeInsets.symmetric(horizontal: V3Size.avatarRing / 2),
      decoration: ShapeDecoration(shape: const CircleBorder(), color: c),
    );
    final dots = <Widget>[
      if (i != null && past && (i.hasPlan || i.hasBigDay)) dot(V3Colors.mid),
      // Big day first, then plans (486:26393, Fri 23).
      if (i != null && !past && i.hasBigDay) dot(V3Colors.burnt),
      if (i != null && !past && i.hasPlan) dot(V3Colors.ink),
      if (i != null && !past && i.hasPaymentDue)
        Text('₹', style: V3Text.monoCaps.copyWith(color: V3Colors.midText)),
    ];
    return Semantics(
      button: true,
      selected: selected,
      label: i?.semanticsFor(selected: selected) ?? '${day.day}',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        key: V3CalendarDayPage.dayKey(day),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          decoration: selected
              ? CoveShape.decoration(
                  V3Radius.iconPlate,
                  color: V3Colors.paper,
                  smoothing: V3Radius.smoothing,
                )
              : null,
          // The side padding keeps scaled-down dates apart at large text.
          padding: const EdgeInsets.symmetric(
            vertical: V3Space.weekStripInset,
            horizontal: V3Space.xxs,
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'MTWTFSS'[day.weekday - 1],
                  style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
                ),
                const SizedBox(height: V3Space.navPadding),
                Text(
                  '${day.day}',
                  style: V3Text.monoWeekDate.copyWith(
                    color: today
                        ? V3Colors.burnt
                        : past
                        ? V3Colors.midText
                        : V3Colors.ink,
                  ),
                ),
                const SizedBox(height: V3Space.navPadding),
                SizedBox(
                  height: MediaQuery.textScalerOf(
                    context,
                  ).scale(V3Text.monoCaps.fontSize! * V3Text.monoCaps.height!),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: dots,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// All day
// =============================================================================

class _AllDay extends StatelessWidget {
  final V3CalendarDayData data;
  final VoidCallback onBigDay;
  final ValueChanged<String> onHabit;
  final VoidCallback onPlan;
  final VoidCallback onSpent;

  const _AllDay({
    super.key,
    required this.data,
    required this.onBigDay,
    required this.onHabit,
    required this.onPlan,
    required this.onSpent,
  });

  bool get hasRows =>
      data.bigDay != null ||
      data.allDayPlans.isNotEmpty ||
      data.allDayHabits.isNotEmpty ||
      data.spent != null;

  @override
  Widget build(BuildContext context) {
    final spent = data.spent;
    return Padding(
      padding: const EdgeInsets.only(top: V3Space.pickerSectionTop),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const V3Section(label: 'All day'),
          if (data.bigDay != null)
            _AllDayRow(
              key: V3CalendarDayPage.bigDayRowKey,
              mark: V3Icons.of(
                V3IconKey.gift,
                size: V3Size.chevron + V3Space.xxs,
                color: V3Colors.burnt,
                excludeFromSemantics: true,
              ),
              text: data.bigDay!.sentence,
              onTap: onBigDay,
            ),
          for (final p in data.allDayPlans)
            _AllDayRow(
              mark: V3Icons.of(
                V3IconKey.calendar,
                size: V3Size.chevron + V3Space.xxs,
                color: V3Colors.ink,
                excludeFromSemantics: true,
              ),
              text: p.title,
              onTap: onPlan,
            ),
          for (final h in data.allDayHabits)
            _AllDayRow(
              key: V3CalendarDayPage.habitRowKey(h.habitId),
              mark: V3HabitMarkCircle(
                mark: h.keptOnDay
                    ? V3HabitMark.kept
                    : h.target == null
                    ? V3HabitMark.empty
                    : V3HabitMark.ring,
                done: h.done ?? 0,
                target: h.target ?? 0,
              ),
              text: h.sentence,
              onTap: () => onHabit(h.habitId),
            ),
          if (spent != null)
            _AllDayRow(
              key: V3CalendarDayPage.spentRowKey,
              mark: V3Icons.of(
                V3IconKey.wallet,
                size: V3Size.chevron + V3Space.xxs,
                color: V3Colors.ink,
                excludeFromSemantics: true,
              ),
              text:
                  '${formatCoveAmount(spent, symbol: '₹')} spent${data.isToday ? ' today' : ''}',
              onTap: onSpent,
            ),
        ],
      ),
    );
  }
}

class _AllDayRow extends StatelessWidget {
  final Widget mark;
  final String text;
  final VoidCallback onTap;

  const _AllDayRow({
    super.key,
    required this.mark,
    required this.text,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: text,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: V3Space.sheetTopPadding,
            ),
            child: Row(
              children: [
                SizedBox(
                  width: V3Space.pageMargin + V3Space.xxs,
                  child: Center(child: mark),
                ),
                const SizedBox(width: V3Space.sheetTopPadding),
                Expanded(
                  child: V3InlineMonoText(
                    text: text,
                    proseStyle: V3Text.rowTitle.copyWith(
                      fontWeight: FontWeight.w500,
                      color: V3Colors.ink,
                    ),
                  ),
                ),
                const SizedBox(width: V3Space.sheetTopPadding),
                V3Icons.of(
                  V3IconKey.chevronRight,
                  size: V3Size.chevron,
                  color: V3Colors.graphite,
                  excludeFromSemantics: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// Rest of today
// =============================================================================

class _FreeSection extends StatelessWidget {
  final V3CalendarDayData data;

  /// The other person, for the "is free" line.
  final V3AvatarPerson? partner;
  final VoidCallback? onFill;

  const _FreeSection({
    super.key,
    required this.data,
    required this.partner,
    required this.onFill,
  });

  @override
  Widget build(BuildContext context) {
    final free = data.free;
    final together = data.who == V3CalendarWho.together;
    final secondary = V3Text.secondary.copyWith(color: V3Colors.graphite);
    final label = data.isToday
        ? 'Rest of today'
        : weekdayLong(data.day); // NO-FRAME: label on other days.
    final children = <Widget>[];

    if (free.isPast) {
      children.add(
        V3InlineMonoText(
          text: free.pastLine!,
          proseStyle: V3Text.planTitle.copyWith(
            fontWeight: FontWeight.w600,
            color: V3Colors.ink,
          ),
        ),
      );
    } else if (!free.hasFree) {
      // NO-FRAME: no free window (the Time page's line).
      children.add(
        Text(
          together ? 'No free time together today.' : 'No free time today.',
          style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
        ),
      );
    } else {
      final says = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          V3InlineMonoText(
            text: free.saysFor(together: together),
            proseStyle: V3Text.planTitle.copyWith(
              fontWeight: FontWeight.w600,
              color: V3Colors.ink,
            ),
          ),
          if (free.tomorrowLine != null)
            V3InlineMonoText(text: free.tomorrowLine!, proseStyle: secondary),
        ],
      );
      final figure = Text(
        free.figure,
        style: V3Text.monoFree.copyWith(color: V3Colors.ink),
      );
      children.add(
        Semantics(
          container: true,
          label:
              '${formatDuration(free.totalMinutes)} ${free.saysFor(together: together)}.'
              '${free.tomorrowLine == null ? '' : ' ${free.tomorrowLine}.'}',
          excludeSemantics: true,
          child:
              MediaQuery.textScalerOf(context).scale(1) > 1.3 ||
                  free.figure.length > 4
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [figure, says],
                )
              : Row(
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
        ),
      );
    }

    if (!free.isPast && free.slots.isNotEmpty) {
      children
        ..add(const SizedBox(height: V3Space.md))
        ..add(
          V3FreeStrip(
            key: V3CalendarDayPage.freeStripKey,
            slots: free.slots,
            nowIndex: free.nowIndex,
            dimBeforeNow: false,
            axisMarks: free.marks,
            semanticLabel: free.hasFree
                ? 'Free ${joinWithAnd([for (final w in free.day!.windows) w.timeLabel])}'
                : 'No free time',
          ),
        );
    }
    if (free.otherLine != null) {
      children
        ..add(const SizedBox(height: V3Space.gridGap))
        ..add(
          Row(
            key: V3CalendarDayPage.otherFreeKey,
            children: [
              if (partner != null) ...[
                ExcludeSemantics(
                  child: V3AvatarStack(
                    people: [partner!],
                    size: V3AvatarSize.s20,
                  ),
                ),
                const SizedBox(width: V3Space.sm),
              ],
              Expanded(
                child: V3InlineMonoText(
                  text: free.otherLine!,
                  proseStyle: secondary,
                ),
              ),
            ],
          ),
        );
    }
    if (!free.isPast && free.slots.isNotEmpty) {
      children
        ..add(const SizedBox(height: V3Space.md))
        ..add(
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: V3Space.xs,
            children: [
              const ExcludeSemantics(
                child: Wrap(
                  spacing: V3Space.cardPadding,
                  children: [
                    V3FreeStripLegendItem(color: V3Colors.good, label: 'Free'),
                    V3FreeStripLegendItem(color: V3Colors.ghost, label: 'Busy'),
                    V3FreeStripLegendItem(color: V3Colors.burnt, label: 'Now'),
                  ],
                ),
              ),
              if (onFill != null)
                // NO-FRAME: "Fill your free time" scrolls to Fill the gaps (the
                // prototype's scrollGaps); there is no list frame.
                Semantics(
                  button: true,
                  label: 'Fill your free time',
                  excludeSemantics: true,
                  onTap: onFill,
                  child: GestureDetector(
                    key: V3CalendarDayPage.fillLinkKey,
                    behavior: HitTestBehavior.opaque,
                    onTap: onFill,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: V3Size.minTapTarget,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              'Fill your free time',
                              style: secondary,
                            ),
                          ),
                          const SizedBox(width: V3Space.xs),
                          V3Icons.of(
                            V3IconKey.arrowRight,
                            size: V3Size.linkArrow,
                            color: V3Colors.graphite,
                            excludeFromSemantics: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
    }

    final window = free.windowLabel;
    return Padding(
      padding: const EdgeInsets.only(top: V3Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          V3Section(
            label: label,
            uppercase: true,
            trailing: window == null || free.isPast
                ? null
                : Text(
                    window,
                    style: V3Text.monoCaps.copyWith(
                      fontWeight: FontWeight.w400,
                      color: V3Colors.graphite,
                    ),
                  ),
          ),
          ...children,
        ],
      ),
    );
  }
}

// =============================================================================
// A later day, a past day (entry 54, 692:41579, 692:41642)
// =============================================================================

/// FREE TOGETHER on a later day: the longest free window (692:41579).
class _LaterDayCard extends StatelessWidget {
  final V3CalendarDayData data;

  const _LaterDayCard({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final free = data.free;
    final together = data.who == V3CalendarWho.together;
    final secondary = V3Text.secondary.copyWith(color: V3Colors.graphite);
    final window = free.laterLine;
    // NO-FRAME (PROPOSED): a later day with no free window.
    final title =
        window ?? (together ? 'No free time together.' : 'No free time.');
    final meta = together && !free.sharedPlanOnDay
        ? 'Nothing planned for both of you yet. Add a plan to keep it.'
        : null;
    final label = together ? 'Free together' : 'Free';
    final w = free.longest;
    final spoken = w == null
        ? title
        : '${formatClockRange(w.displayStartMinutes, w.rawEndMinutes)}, '
              '${formatDuration(w.rawEndMinutes - w.displayStartMinutes)}.';
    return V3AgendaCard(
      label: label,
      labelColor: V3Colors.goodText,
      sentence: ['$label: $spoken', ?meta, ?free.otherLine].join(' '),
      children: [
        V3InlineMonoText(
          text: title,
          proseStyle: V3Text.planTitle.copyWith(
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
            color: V3Colors.ink,
          ),
        ),
        if (meta != null) ...[
          const SizedBox(height: V3Space.xs),
          Text(meta, style: secondary),
        ],
        if (free.otherLine != null) ...[
          const SizedBox(height: V3Space.xs),
          V3InlineMonoText(
            key: V3CalendarDayPage.otherFreeKey,
            text: free.otherLine!,
            proseStyle: secondary,
          ),
        ],
      ],
    );
  }
}

/// HOW IT WENT on a past day (692:41642). Never red, never a percentage.
class _HowItWentCard extends StatelessWidget {
  final V3DayWent went;

  const _HowItWentCard({super.key, required this.went});

  @override
  Widget build(BuildContext context) {
    final secondary = V3Text.secondary.copyWith(color: V3Colors.graphite);
    return V3AgendaCard(
      label: 'How it went',
      labelColor: V3Colors.graphite,
      sentence: went.sentence,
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
        V3InlineMonoText(text: went.line, proseStyle: secondary),
      ],
    );
  }
}

// =============================================================================
// Schedule
// =============================================================================

class _Schedule extends StatelessWidget {
  final V3CalendarDayData data;

  /// The clash card, under the chips (486:31061).
  final Widget? clash;

  /// "1 clash" in place of the count when a clash shows (486:31029).
  final String? readout;
  final bool earlierOpen;
  final VoidCallback onToggleEarlier;
  final ValueChanged<V3CalendarShow> onChip;
  final Widget Function(List<V3ScheduleItem> items, int startHour) timeline;

  /// The partner's name, for the empty day's line in their view.
  final String partnerName;
  final VoidCallback onAddPlan;

  const _Schedule({
    super.key,
    required this.data,
    required this.partnerName,
    required this.onAddPlan,
    this.clash,
    this.readout,
    required this.earlierOpen,
    required this.onToggleEarlier,
    required this.onChip,
    required this.timeline,
  });

  @override
  Widget build(BuildContext context) {
    final show = data.show;
    final secondary = V3Text.secondary.copyWith(color: V3Colors.graphite);
    final earlier = data.earlierItems;
    final hasEarlier = data.isToday && earlier.isNotEmpty;
    final items = hasEarlier && !earlierOpen
        ? data.items
              .where((i) => i.startMinute >= data.earlierBoundary)
              .toList()
        : data.items;
    final firstHour = items.isEmpty ? 23 : items.first.startMinute ~/ 60;
    final int startHour;
    if (data.isToday && !(hasEarlier && earlierOpen)) {
      startHour = (data.nowMinute ~/ 60).clamp(0, 23);
    } else {
      startHour = firstHour < 6 ? firstHour : 6;
    }

    final chips = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _ShowChip(
            id: 'plans',
            label: 'Plans',
            on: show.plans,
            leading: Container(
              width: V3Size.chipSwatchWidth,
              height: V3Space.sheetTopPadding,
              decoration: CoveShape.decoration(
                V3Radius.swatch,
                color: V3Colors.planTint,
                smoothing: V3Radius.smoothing,
              ),
            ),
            onTap: () => onChip(show.copyWith(plans: !show.plans)),
          ),
          _ShowChip(
            id: 'habits',
            label: 'Habits',
            on: show.habits,
            leading: const V3HabitMarkCircle(
              mark: V3HabitMark.kept,
              size: V3Size.chipSwatchWidth,
            ),
            onTap: () => onChip(show.copyWith(habits: !show.habits)),
          ),
          _ShowChip(
            id: 'routines',
            label: 'Routine',
            on: show.routines,
            leading: Container(
              width: V3Size.chipSwatchWidth,
              height: V3Space.sheetTopPadding,
              decoration: CoveShape.decoration(
                V3Radius.swatch,
                side: const BorderSide(color: V3Colors.ghost),
                smoothing: V3Radius.smoothing,
              ),
              child: const ClipRect(
                child: CustomPaint(painter: V3HatchPainter.swatch()),
              ),
            ),
            onTap: () => onChip(show.copyWith(routines: !show.routines)),
          ),
          _ShowChip(
            id: 'big_days',
            label: 'Birthdays & anniversaries',
            on: show.bigDays,
            leading: V3Icons.of(
              V3IconKey.gift,
              size: V3Size.chipSwatchWidth,
              color: V3Colors.burnt,
              excludeFromSemantics: true,
            ),
            onTap: () => onChip(show.copyWith(bigDays: !show.bigDays)),
          ),
        ],
      ),
    );

    final summary = data.earlierSummary();
    // An empty day is only its lines (692:42650): no Schedule, no chips.
    final blank = !data.dayHasAnything && !data.isPast;
    final children = <Widget>[
      if (!blank) ...[
        V3Section(
          label: 'Schedule',
          trailing: V3InlineMonoText(
            text: readout ?? data.scheduleReadout(),
            proseStyle: secondary,
          ),
        ),
        chips,
      ],
      ?clash,
      if (hasEarlier)
        Semantics(
          button: true,
          expanded: earlierOpen,
          label: 'Earlier today${summary.isEmpty ? '' : ', $summary'}',
          excludeSemantics: true,
          onTap: onToggleEarlier,
          child: GestureDetector(
            key: V3CalendarDayPage.earlierKey,
            behavior: HitTestBehavior.opaque,
            onTap: onToggleEarlier,
            child: Container(
              constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: V3Colors.line)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Earlier today',
                      style: V3Text.rowTitle.copyWith(
                        fontWeight: FontWeight.w500,
                        color: V3Colors.ink,
                      ),
                    ),
                  ),
                  Flexible(
                    child: V3InlineMonoText(
                      text: summary,
                      textAlign: TextAlign.right,
                      proseStyle: secondary,
                    ),
                  ),
                  const SizedBox(width: V3Space.sm),
                  V3Icons.of(
                    earlierOpen ? V3IconKey.chevronUp : V3IconKey.chevronDown,
                    size: V3Size.chevron,
                    color: V3Colors.graphite,
                    excludeFromSemantics: true,
                  ),
                ],
              ),
            ),
          ),
        ),
      if (!blank) const SizedBox(height: V3Space.lg),
    ];

    if (!data.dayHasAnything) {
      children.add(
        data.isPast
            ? Text(
                'Nothing was planned.',
                key: V3CalendarDayPage.emptyKey,
                style: secondary,
              )
            // An empty day (692:42650; `V3.17i`).
            : V3TimeEmpty(
                key: V3CalendarDayPage.emptyKey,
                title: 'Nothing planned',
                line: emptyDayLine(data.who, partnerName),
                actionLabel: 'Add a plan',
                actionKey: V3CalendarDayPage.emptyAddKey,
                onAction: onAddPlan,
              ),
      );
    } else {
      children.add(timeline(items, startHour));
    }
    final note = show.hiddenNote;
    if (note != null && data.dayHasAnything) {
      children
        ..add(const SizedBox(height: V3Space.gridGap))
        ..add(
          Text(note, key: V3CalendarDayPage.hiddenNoteKey, style: secondary),
        );
    }

    return Padding(
      padding: const EdgeInsets.only(top: V3Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}

class _ShowChip extends StatelessWidget {
  final String id;
  final String label;
  final bool on;
  final Widget leading;
  final VoidCallback onTap;

  const _ShowChip({
    required this.id,
    required this.label,
    required this.on,
    required this.leading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: on,
      label: 'Show $label',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        key: V3CalendarDayPage.chipKey(id),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
          child: Center(
            child: Container(
              margin: const EdgeInsets.only(right: V3Space.sm),
              constraints: const BoxConstraints(minHeight: V3Size.chipHeight),
              padding: const EdgeInsets.symmetric(horizontal: V3Space.gridGap),
              decoration: CoveShape.decoration(
                V3Radius.chip,
                color: on ? V3Colors.paper : null,
                smoothing: V3Radius.smoothing,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  leading,
                  const SizedBox(width: V3Space.navPadding),
                  Text(
                    label,
                    style: V3Text.pill.copyWith(
                      fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                      color: on ? V3Colors.ink : V3Colors.graphite,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// Fill the gaps
// =============================================================================

// =============================================================================
// Habits today
// =============================================================================

/// "Habits today" with "Tracker →" (`V3.17a`, PROPOSED 1; prototype
/// `wave2.js` Time). Today's habits in the view, as All day lists them.
// NO-FRAME: Habits today at the foot of the Day view (Figma's Day view
// 692:33260 has no such section yet).
class _HabitsToday extends StatelessWidget {
  final V3CalendarDayData data;
  final VoidCallback onTracker;
  final ValueChanged<String> onHabit;

  const _HabitsToday({
    super.key,
    required this.data,
    required this.onTracker,
    required this.onHabit,
  });

  @override
  Widget build(BuildContext context) {
    final left = data.habitsLeftToday;
    final linkStyle = V3Text.widgetCaps.copyWith(color: V3Colors.graphite);
    final tracker = Semantics(
      button: true,
      label: 'Tracker',
      excludeSemantics: true,
      onTap: onTracker,
      child: GestureDetector(
        key: V3CalendarDayPage.trackerKey,
        behavior: HitTestBehavior.opaque,
        onTap: onTracker,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('TRACKER', style: linkStyle),
              const SizedBox(width: V3Space.xs),
              V3Icons.of(
                V3IconKey.arrowRight,
                size: V3Size.linkArrow,
                color: V3Colors.graphite,
                excludeFromSemantics: true,
              ),
            ],
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: V3Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          V3Section(label: 'Habits today', trailing: tracker),
          V3InlineMonoText(
            text: left == 0 ? 'All done today' : '$left left today',
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          for (final h in data.habitsToday)
            _AllDayRow(
              key: V3CalendarDayPage.habitTodayRowKey(h.habitId),
              mark: V3HabitMarkCircle(
                mark: h.keptOnDay
                    ? V3HabitMark.kept
                    : h.target == null
                    ? V3HabitMark.empty
                    : V3HabitMark.ring,
                done: h.done ?? 0,
                target: h.target ?? 0,
              ),
              text: h.sentence,
              onTap: () => onHabit(h.habitId),
            ),
        ],
      ),
    );
  }
}

class _Gaps extends StatelessWidget {
  final List<GapMatch> gaps;
  final Set<String> added;
  final ValueChanged<GapMatch> onAdd;

  const _Gaps({
    super.key,
    required this.gaps,
    required this.added,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final left = gaps.where((g) => !added.contains(g.job.id)).length;
    return Padding(
      padding: const EdgeInsets.only(top: V3Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          V3Section(
            label: 'Fill the gaps',
            trailing: V3InlineMonoText(
              text: '$left quick ${left == 1 ? 'thing' : 'things'}',
              proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
            ),
          ),
          for (var i = 0; i < gaps.length; i++)
            _GapRow(
              match: gaps[i],
              added: added.contains(gaps[i].job.id),
              last: i == gaps.length - 1,
              onAdd: () => onAdd(gaps[i]),
            ),
        ],
      ),
    );
  }
}

class _GapRow extends StatelessWidget {
  final GapMatch match;
  final bool added;
  final bool last;
  final VoidCallback onAdd;

  const _GapRow({
    required this.match,
    required this.added,
    required this.last,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final title = gapJobTitle(match);
    final quiet = added || match.isTomorrow;
    return Container(
      constraints: const BoxConstraints(minHeight: V3Size.gapRowHeight),
      decoration: last
          ? null
          : const BoxDecoration(
              border: Border(bottom: BorderSide(color: V3Colors.line)),
            ),
      child: Row(
        children: [
          SizedBox(
            width: V3Size.gapDurationWidth,
            child: Text(
              formatDuration(match.job.minutes),
              style: V3Text.monoSmall.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.graphite,
              ),
            ),
          ),
          const SizedBox(width: V3Space.gridGap),
          Expanded(
            child: Text(
              title,
              style: V3Text.rowTitle.copyWith(
                fontWeight: FontWeight.w500,
                color: quiet ? V3Colors.graphite : V3Colors.ink,
              ),
            ),
          ),
          Semantics(
            button: true,
            label: added ? '$title, added' : 'Add $title to the first free gap',
            excludeSemantics: true,
            onTap: added ? null : onAdd,
            child: GestureDetector(
              key: V3CalendarDayPage.gapAddKey(match.job.id),
              behavior: HitTestBehavior.opaque,
              onTap: added ? null : onAdd,
              child: SizedBox.square(
                dimension: V3Size.minTapTarget,
                child: Center(
                  child: Container(
                    width: V3Size.avatarMedium,
                    height: V3Size.avatarMedium,
                    decoration: const ShapeDecoration(
                      shape: CircleBorder(),
                      color: V3Colors.paper,
                    ),
                    child: Center(
                      child: V3Icons.of(
                        added ? V3IconKey.check : V3IconKey.plus,
                        size: V3Size.chevron - V3Space.xxs,
                        color: V3Colors.ink,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
