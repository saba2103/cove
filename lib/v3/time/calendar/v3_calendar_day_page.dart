import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shape/cove_shape.dart';
import '../../../core/utils/cove_currency_formatter.dart';
import '../../../features/app_shell.dart';
import '../../add/v3_add.dart';
import '../../charts/v3_free_strip.dart';
import '../../home/home_headline.dart' show homeTimeZoneOffsetProvider;
import '../../home/v3_home_data.dart' show v3HomeHeaderProvider;
import '../../shell/v3_shell.dart';
import '../../spends/v3_day_spend_sheet.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../fill_the_gaps.dart';
import '../time_format.dart';
import '../time_occurrences.dart';
import '../time_page_data.dart' show joinWithAnd;
import '../time_page_providers.dart';
import '../v3_time_stub_page.dart';
import 'calendar_day_data.dart';
import 'calendar_providers.dart';
import 'calendar_timeline.dart';

/// How long a Fill the gaps add keeps its Undo.
const Duration kGapUndo = Duration(seconds: 5);

/// Pages either side of this week in the strip's pager.
const int _kWeekPagerCentre = 5200;

/// The Calendar Day page (`V3.7d`; Figma 486:26393, 486:27468, 486:28810,
/// 486:30704): the day, who is shown, free time, the schedule and Fill the
/// gaps.
class V3CalendarDayPage extends ConsumerStatefulWidget {
  static const String routeName = '/v3/time/calendar/day';

  static const ValueKey<String> pageKey = ValueKey<String>('v3_calendar_day');
  static const ValueKey<String> whoPillKey = ValueKey<String>(
    'v3_calendar_who_pill',
  );
  static const ValueKey<String> whoMenuKey = ValueKey<String>(
    'v3_calendar_who_menu',
  );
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
  static const ValueKey<String> emptyKey = ValueKey<String>(
    'v3_calendar_empty',
  );
  static const ValueKey<String> gapsKey = ValueKey<String>('v3_calendar_gaps');
  static const ValueKey<String> loadingKey = ValueKey<String>(
    'v3_calendar_loading',
  );
  static const ValueKey<String> errorKey = ValueKey<String>(
    'v3_calendar_error',
  );

  static ValueKey<String> viewKey(String view) =>
      ValueKey<String>('v3_calendar_view_$view');
  static ValueKey<String> whoOptionKey(V3CalendarWho who) =>
      ValueKey<String>('v3_calendar_who_${who.name}');
  static ValueKey<String> dayKey(DateTime d) =>
      ValueKey<String>('v3_calendar_day_${isoDate(d)}');
  static ValueKey<String> chipKey(String chip) =>
      ValueKey<String>('v3_calendar_chip_$chip');
  static ValueKey<String> habitRowKey(String id) =>
      ValueKey<String>('v3_calendar_habit_$id');
  static ValueKey<String> gapAddKey(String id) =>
      ValueKey<String>('v3_calendar_gap_add_$id');

  /// The day it opens on (civil date); null is today.
  final DateTime? initialDay;
  final ValueChanged<DateTime>? onDayChanged;
  final bool hasBottomNav;

  /// Opens "Earlier today" on first show (null: closed on today, open on
  /// other days).
  final bool? initialEarlierOpen;

  /// Test hooks; null opens the real destinations.
  final ValueChanged<String>? onOpenView;
  final ValueChanged<V3ScheduleItem>? onOpenItem;
  final ValueChanged<String>? onOpenHabit;
  final ValueChanged<DateTime>? onOpenSpends;

  const V3CalendarDayPage({
    super.key,
    this.initialDay,
    this.onDayChanged,
    this.hasBottomNav = true,
    this.initialEarlierOpen,
    this.onOpenView,
    this.onOpenItem,
    this.onOpenHabit,
    this.onOpenSpends,
  });

  /// Opens the Day page from the Time page.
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
  final GlobalKey _whoPillGlobalKey = GlobalKey();
  final GlobalKey _gapsGlobalKey = GlobalKey();
  final ScrollController _scroll = ScrollController();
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
    _scroll.dispose();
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
    // Week and Month are V3.7e; the v2 views stand in until then.
    unawaited(V3TimeStubPage.pushCalendar(context, selectedDate: day));
  }

  void _openItem(BuildContext context, V3ScheduleItem item, DateTime day) {
    if (widget.onOpenItem != null) return widget.onOpenItem!(item);
    switch (item.kind) {
      // The plan and routine sheets are V3.7f; stubs until then.
      case V3ScheduleKind.plan:
        unawaited(V3TimeStubPage.pushCalendar(context, selectedDate: day));
      case V3ScheduleKind.routine:
        unawaited(V3TimeStubPage.pushRoutines(context));
      case V3ScheduleKind.habit:
        _openHabit(context, item.id);
    }
  }

  void _openHabit(BuildContext context, String habitId) {
    if (widget.onOpenHabit != null) return widget.onOpenHabit!(habitId);
    unawaited(V3TimeStubPage.pushHabits(context));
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

  void _navSelect(BuildContext context, V3NavPlace place) {
    final nav = Navigator.of(context);
    if (place == V3NavPlace.time) {
      unawaited(nav.maybePop());
      return;
    }
    if (nav.canPop()) nav.popUntil((r) => r.isFirst);
    switch (place) {
      case V3NavPlace.home:
        AppShell.maybeNavigateTo(context, 'home');
      case V3NavPlace.money:
        AppShell.maybeNavigateTo(context, 'money');
      case V3NavPlace.time:
        break;
      case V3NavPlace.more:
        AppShell.maybeNavigateTo(context, 'more');
    }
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
  // Who menu
  // ---------------------------------------------------------------------------

  Future<void> _openWhoMenu(BuildContext context) async {
    final box =
        _whoPillGlobalKey.currentContext?.findRenderObject() as RenderBox?;
    final rect = box == null
        ? Rect.zero
        : box.localToGlobal(Offset.zero) & box.size;
    final header = ref.read(v3HomeHeaderProvider);
    final people = ref.read(v3TimePeopleProvider);
    final current = ref.read(v3CalendarWhoProvider);
    final picked = await showGeneralDialog<V3CalendarWho>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close',
      barrierColor: V3Colors.scrim,
      transitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (dialogContext, _, _) => _WhoMenu(
        anchor: rect,
        current: current,
        viewer: header.viewer,
        partner: header.partner,
        partnerName: people.partnerName ?? 'Your partner',
        onPick: (w) => Navigator.of(dialogContext).pop(w),
      ),
    );
    if (picked != null && picked != current) {
      await ref.read(v3CalendarWhoProvider.notifier).set(picked);
    }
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

  Widget _whoPill(BuildContext context, V3CalendarWho who) {
    final header = ref.watch(v3HomeHeaderProvider);
    final people = ref.watch(v3TimePeopleProvider);
    final label = switch (who) {
      V3CalendarWho.both => 'Both',
      V3CalendarWho.viewer => 'You',
      V3CalendarWho.partner => people.partnerName ?? 'Your partner',
    };
    final avatars = switch (who) {
      V3CalendarWho.both => [header.viewer, ?header.partner],
      V3CalendarWho.viewer => [header.viewer],
      V3CalendarWho.partner => [header.partner ?? header.viewer],
    };
    return Semantics(
      button: true,
      label: 'Showing $label. Change who is shown',
      excludeSemantics: true,
      onTap: () => _openWhoMenu(context),
      child: GestureDetector(
        key: V3CalendarDayPage.whoPillKey,
        behavior: HitTestBehavior.opaque,
        onTap: () => _openWhoMenu(context),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
          child: Center(
            child: Container(
              key: _whoPillGlobalKey,
              padding: const EdgeInsets.fromLTRB(
                V3Space.xs,
                V3Space.xs,
                V3Space.gridGap,
                V3Space.xs,
              ),
              decoration: CoveShape.decoration(
                V3Radius.pill,
                color: V3Colors.paper,
                smoothing: V3Radius.smoothing,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  V3AvatarStack(people: avatars, size: V3AvatarSize.s24),
                  // Narrow phones keep the weekday on one line: the pill
                  // drops its word (the screen reader still says it).
                  if (MediaQuery.sizeOf(context).width >=
                      V3Size.whoPillLabelMinWidth) ...[
                    const SizedBox(width: V3Space.navPadding),
                    Text(
                      label,
                      style: V3Text.pill.copyWith(color: V3Colors.ink),
                    ),
                  ],
                  const SizedBox(width: V3Space.navPadding),
                  V3Icons.of(
                    V3IconKey.chevronDown,
                    size: V3Size.chevron,
                    color: V3Colors.ink,
                    excludeFromSemantics: true,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final child = Builder(builder: _buildPage);
    if (V3ToastHost.maybeOf(context) != null) return child;
    return V3ToastHost(key: _localToastHostKey, child: child);
  }

  Widget _buildPage(BuildContext context) {
    final today = ref.watch(v3CalendarTodayProvider);
    final day = _day ?? today;
    final who = ref.watch(v3CalendarWhoProvider);
    final hasPartner = ref.watch(v3TimePeopleProvider).partnerId != null;
    final async = ref.watch(v3CalendarDayDataProvider(day));
    final insideShell =
        context.findAncestorWidgetOfExactType<V3Shell>() != null;
    final showNav = widget.hasBottomNav && !insideShell;

    final header = _sorted(
      1,
      V3PageHeader(
        title: weekdayLong(day),
        subtitle: calendarDaySubtitle(day, today),
        trailing: hasPartner ? _whoPill(context, who) : null,
      ),
    );

    Widget body(Widget content) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _sorted(1.5, _ViewTabs(onTap: (v) => _openView(context, v, day))),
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
        content,
      ],
    );

    return V3Scaffold(
      key: V3CalendarDayPage.pageKey,
      controller: _scroll,
      hasBottomNav: widget.hasBottomNav,
      topPadding: V3Scaffold.topPaddingFor(context),
      headerGap: V3Space.pickerGap,
      header: header,
      bottomBar: showNav
          ? Semantics(
              sortKey: const OrdinalSortKey(20),
              container: true,
              explicitChildNodes: true,
              child: Builder(
                builder: (navContext) => V3Nav(
                  selected: V3NavPlace.time,
                  onSelect: (p) => _navSelect(navContext, p),
                  onAdd: () => V3AddFlow.show(navContext, anchor: day),
                ),
              ),
            )
          : null,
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
        data: (data) => body(_content(context, data)),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (allDay.hasRows) _sorted(3, allDay),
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
            earlierOpen: earlierOpen,
            onToggleEarlier: () => setState(() => _earlierOpen = !earlierOpen),
            onChip: (show) =>
                ref.read(v3CalendarShowProvider.notifier).set(show),
            timeline: (items, startHour) => V3CalendarTimeline(
              items: items,
              startHour: startHour,
              endHour: _endHour(items),
              nowMinute: data.isToday ? data.nowMinute : null,
              viewer: header.viewer,
              partner: header.partner,
              partnerName: people.partnerName,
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
      ],
    );
  }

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

class _ViewTabs extends StatelessWidget {
  final ValueChanged<String> onTap;
  const _ViewTabs({required this.onTap});

  @override
  Widget build(BuildContext context) {
    Widget tab(String id, String label, bool on) => Expanded(
      child: Semantics(
        button: true,
        selected: on,
        label: label,
        excludeSemantics: true,
        onTap: on ? null : () => onTap(id),
        child: GestureDetector(
          key: V3CalendarDayPage.viewKey(id),
          behavior: HitTestBehavior.opaque,
          onTap: on ? null : () => onTap(id),
          child: Container(
            constraints: const BoxConstraints(minHeight: V3Size.chipHeight),
            alignment: Alignment.center,
            decoration: on
                ? CoveShape.decoration(
                    V3Radius.chip,
                    color: V3Colors.ink,
                    smoothing: V3Radius.smoothing,
                  )
                : null,
            child: Text(
              label,
              style: V3Text.pill.copyWith(
                fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                color: on ? V3Colors.paper : V3Colors.ink,
              ),
            ),
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(V3Space.xs),
      decoration: CoveShape.decoration(
        V3Radius.sheet,
        color: V3Colors.mist,
        side: const BorderSide(color: V3Colors.line),
        smoothing: V3Radius.smoothing,
      ),
      child: Row(
        children: [
          tab('day', 'Day', true),
          tab('week', 'Week', false),
          tab('month', 'Month', false),
        ],
      ),
    );
  }
}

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
        V3Space.sheetTopPadding * 2 +
        line(V3Text.tinyCaps) +
        line(V3Text.monoDate) +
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
      if (i != null && !past && i.hasPlan) dot(V3Colors.ink),
      if (i != null && !past && i.hasBigDay) dot(V3Colors.burnt),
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
          padding: const EdgeInsets.symmetric(
            vertical: V3Space.sheetTopPadding,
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
                  style: V3Text.monoDate.copyWith(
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

class _WhoMenu extends StatelessWidget {
  final Rect anchor;
  final V3CalendarWho current;
  final V3AvatarPerson viewer;
  final V3AvatarPerson? partner;
  final String partnerName;
  final ValueChanged<V3CalendarWho> onPick;

  const _WhoMenu({
    required this.anchor,
    required this.current,
    required this.viewer,
    required this.partner,
    required this.partnerName,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    Widget option(V3CalendarWho who, String label, List<V3AvatarPerson> p) {
      final on = who == current;
      return Semantics(
        button: true,
        selected: on,
        label: label,
        excludeSemantics: true,
        onTap: () => onPick(who),
        child: GestureDetector(
          key: V3CalendarDayPage.whoOptionKey(who),
          behavior: HitTestBehavior.opaque,
          onTap: () => onPick(who),
          child: Container(
            constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
            padding: const EdgeInsets.symmetric(horizontal: V3Space.gridGap),
            decoration: on
                ? CoveShape.decoration(
                    V3Radius.menuItem,
                    color: V3Colors.mist,
                    smoothing: V3Radius.smoothing,
                  )
                : null,
            child: Row(
              children: [
                V3AvatarStack(people: p, size: V3AvatarSize.s24),
                const SizedBox(width: V3Space.sheetTopPadding),
                Flexible(
                  child: Text(
                    label,
                    style: V3Text.rowTitle.copyWith(
                      fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                      color: V3Colors.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final menuWidth = V3Size.whoMenuWidth.clamp(0.0, size.width - V3Space.lg);
    return Stack(
      children: [
        Positioned(
          top: anchor.bottom + V3Space.sm,
          right: (size.width - anchor.right).clamp(
            V3Space.sm,
            size.width - menuWidth,
          ),
          width: menuWidth,
          child: Material(
            type: MaterialType.transparency,
            child: Container(
              key: V3CalendarDayPage.whoMenuKey,
              padding: const EdgeInsets.all(V3Space.navPadding),
              decoration: CoveShape.decoration(
                V3Radius.sheet,
                color: V3Colors.paper,
                smoothing: V3Radius.smoothing,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      V3Space.gridGap,
                      V3Space.sheetTopPadding,
                      V3Space.gridGap,
                      V3Space.navPadding,
                    ),
                    child: Semantics(
                      header: true,
                      child: Text(
                        'SHOW',
                        style: V3Text.tinyCaps.copyWith(
                          color: V3Colors.graphite,
                        ),
                      ),
                    ),
                  ),
                  option(V3CalendarWho.both, 'Both of you', [viewer, ?partner]),
                  option(V3CalendarWho.viewer, 'You', [viewer]),
                  option(V3CalendarWho.partner, partnerName, [
                    partner ?? viewer,
                  ]),
                ],
              ),
            ),
          ),
        ),
      ],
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
    final together = data.who == V3CalendarWho.both;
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
// Schedule
// =============================================================================

class _Schedule extends StatelessWidget {
  final V3CalendarDayData data;
  final bool earlierOpen;
  final VoidCallback onToggleEarlier;
  final ValueChanged<V3CalendarShow> onChip;
  final Widget Function(List<V3ScheduleItem> items, int startHour) timeline;

  const _Schedule({
    super.key,
    required this.data,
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
              child: const CustomPaint(painter: V3HatchPainter()),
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
    final children = <Widget>[
      V3Section(
        label: 'Schedule',
        trailing: V3InlineMonoText(
          text: data.scheduleReadout(),
          proseStyle: secondary,
        ),
      ),
      chips,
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
      const SizedBox(height: V3Space.lg),
    ];

    if (!data.dayHasAnything) {
      children.add(
        Text(
          data.isPast
              ? 'Nothing was planned.'
              : 'Nothing planned yet. The evening is yours.',
          key: V3CalendarDayPage.emptyKey,
          style: secondary,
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
