import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../features/profile/profile_screen.dart';
import '../add/v3_add.dart';
import '../charts/v3_free_strip.dart';
import '../home/home_headline.dart' show homeClockNowProvider;
import '../home/v3_home_data.dart' show v3HomeHeaderProvider;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'time_format.dart';
import 'time_occurrences.dart' show isoDate;
import 'time_page_data.dart';
import 'asks/v3_ask_card.dart';
import 'time_page_providers.dart';
import 'calendar/v3_calendar_day_page.dart';
import 'routines/v3_routines_page.dart';
import 'habits/v3_habit_form.dart';
import 'habits/v3_habit_sticks_page.dart';
import 'habits/v3_habits_page.dart';

/// How long the routine tick keeps its Undo (`V3.7c` item 4).
const Duration kRoutineTickUndo = Duration(seconds: 5);

const List<String> _monthShort = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// `9:00 PM`, `6:35 PM`: routine times keep their minutes (486:26324).
String formatClockWithMinutes(int minutes) {
  final m = ((minutes % 1440) + 1440) % 1440;
  final h = (m ~/ 60) % 12 == 0 ? 12 : (m ~/ 60) % 12;
  return '$h:${(m % 60).toString().padLeft(2, '0')} ${m < 720 ? 'AM' : 'PM'}';
}

/// `Wed 21 Oct`.
String formatTimePageDate(DateTime day) =>
    '${formatDayShort(day)} ${_monthShort[day.month - 1]}';

/// The Time front page (`V3.7c`, Figma 486:26276): next up, today as a strip,
/// routines today, and the doors to Calendar, Routines and Habits.
class V3TimePage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_time_page');
  static const ValueKey<String> profileButtonKey = ValueKey<String>(
    'v3_time_profile',
  );
  static const ValueKey<String> nextUpKey = ValueKey<String>('v3_time_next_up');
  static const ValueKey<String> nextUpEmptyKey = ValueKey<String>(
    'v3_time_next_up_empty',
  );
  static const ValueKey<String> addPlanButtonKey = ValueKey<String>(
    'v3_time_add_plan',
  );
  static const ValueKey<String> todayKey = ValueKey<String>('v3_time_today');
  static const ValueKey<String> stripKey = ValueKey<String>('v3_time_strip');
  static const ValueKey<String> freeSentenceKey = ValueKey<String>(
    'v3_time_free_sentence',
  );
  static const ValueKey<String> routinesKey = ValueKey<String>(
    'v3_time_routines_today',
  );
  static const ValueKey<String> seeAllRoutinesKey = ValueKey<String>(
    'v3_time_see_all_routines',
  );
  static const ValueKey<String> calendarRowKey = ValueKey<String>(
    'v3_time_row_calendar',
  );
  static const ValueKey<String> routinesRowKey = ValueKey<String>(
    'v3_time_row_routines',
  );
  static const ValueKey<String> habitsRowKey = ValueKey<String>(
    'v3_time_row_habits',
  );
  static const ValueKey<String> dayOneKey = ValueKey<String>('v3_time_day_one');
  static const ValueKey<String> loadingKey = ValueKey<String>(
    'v3_time_loading',
  );
  static const ValueKey<String> errorKey = ValueKey<String>('v3_time_error');

  static ValueKey<String> routineRowKey(String id) =>
      ValueKey<String>('v3_time_routine_$id');
  static ValueKey<String> routineTickKey(String id) =>
      ValueKey<String>('v3_time_routine_tick_$id');
  static ValueKey<String> dayOneCardKey(int step) =>
      ValueKey<String>('v3_time_day_one_$step');

  final ScrollController? scrollController;

  /// The day the Calendar opens on (the shell's `selectedCalendarDate`).
  final DateTime? selectedCalendarDate;
  final ValueChanged<DateTime>? onSelectedCalendarDateChanged;

  /// Test hooks; null opens the real destinations.
  final VoidCallback? onOpenProfile;
  final VoidCallback? onOpenCalendar;
  final VoidCallback? onOpenRoutines;
  final VoidCallback? onOpenHabits;
  final VoidCallback? onAddPlan;

  const V3TimePage({
    super.key,
    this.scrollController,
    this.selectedCalendarDate,
    this.onSelectedCalendarDateChanged,
    this.onOpenProfile,
    this.onOpenCalendar,
    this.onOpenRoutines,
    this.onOpenHabits,
    this.onAddPlan,
  });

  @override
  ConsumerState<V3TimePage> createState() => _V3TimePageState();
}

class _V3TimePageState extends ConsumerState<V3TimePage> {
  final GlobalKey<V3ToastHostState> _localToastHostKey =
      GlobalKey<V3ToastHostState>();

  /// Ticked on this phone and not yet seen back from the database, so the
  /// row leaves at once (and returns on Undo).
  final Set<String> _tickedHere = <String>{};

  V3ToastHostState? _toastHost(BuildContext context) =>
      V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState;

  // ---------------------------------------------------------------------------
  // Navigation
  // ---------------------------------------------------------------------------

  void _openProfile(BuildContext context) {
    if (widget.onOpenProfile != null) return widget.onOpenProfile!();
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const ProfileScreen()),
    );
  }

  void _openCalendar(BuildContext context) {
    if (widget.onOpenCalendar != null) return widget.onOpenCalendar!();
    unawaited(
      V3CalendarDayPage.push(
        context,
        day: widget.selectedCalendarDate,
        onDayChanged: widget.onSelectedCalendarDateChanged,
      ),
    );
  }

  void _openRoutines(BuildContext context) {
    if (widget.onOpenRoutines != null) return widget.onOpenRoutines!();
    unawaited(V3RoutinesPage.push(context));
  }

  void _openHabits(BuildContext context) {
    if (widget.onOpenHabits != null) return widget.onOpenHabits!();
    unawaited(V3HabitsPage.push(context));
  }

  void _addPlan(BuildContext context) {
    if (widget.onAddPlan != null) return widget.onAddPlan!();
    unawaited(
      V3AddFlow.show(
        context,
        anchor: widget.selectedCalendarDate ?? ref.read(homeClockNowProvider),
        initialType: V3AddType.plan,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // The tick
  // ---------------------------------------------------------------------------

  Future<void> _tick(
    BuildContext context,
    V3RoutineToday routine,
    DateTime today,
  ) async {
    final writer = ref.read(v3RoutineTickWriterProvider);
    final member = ref.read(v3TimePeopleProvider).viewerId;
    final date = isoDate(today);
    final host = _toastHost(context);
    setState(() => _tickedHere.add(routine.routineEventId));
    final write = writer.tick(
      routineEventId: routine.routineEventId,
      date: date,
      memberId: member,
    );
    host?.show(
      CoveToastEntry(
        message: '${routine.title}, done',
        duration: kRoutineTickUndo,
        onUndo: () {
          if (mounted) {
            setState(() => _tickedHere.remove(routine.routineEventId));
          }
          // Clear only after the tick has landed, so the two stay in order.
          unawaited(
            write.then(
              (_) => writer.untick(
                routineEventId: routine.routineEventId,
                date: date,
                memberId: member,
              ),
            ),
          );
        },
      ),
    );
    try {
      await write;
    } catch (_) {
      if (mounted) setState(() => _tickedHere.remove(routine.routineEventId));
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

  Widget _header(BuildContext context, DateTime today) {
    final viewer = ref.watch(v3HomeHeaderProvider).viewer;
    return V3PageHeader(
      title: 'Time',
      subtitle: formatTimePageDate(today),
      trailing: V3AvatarStack(
        key: V3TimePage.profileButtonKey,
        people: [viewer],
        size: V3AvatarSize.s32,
        semanticLabel: 'Profile and settings',
        onTap: () => _openProfile(context),
      ),
    );
  }

  Widget _buildPage(BuildContext context) {
    final async = ref.watch(v3TimePageDataProvider);
    final now = ref.watch(homeClockNowProvider);
    final fallbackDay = DateTime.utc(now.year, now.month, now.day);
    final topPad = V3Scaffold.topPaddingFor(context);

    Widget scaffold({required DateTime day, required Widget body}) =>
        V3Scaffold(
          key: V3TimePage.pageKey,
          controller: widget.scrollController,
          topPadding: topPad,
          headerGap: V3Space.pickerGap,
          header: _sorted(1.0, _header(context, day)),
          body: body,
        );

    return async.when(
      loading: () => scaffold(
        day: fallbackDay,
        body: const SizedBox(
          key: V3TimePage.loadingKey,
          height: V3Size.rowHeight,
        ),
      ),
      // NO-FRAME: Time page error line (05-copy "one grey line" pattern).
      error: (_, _) => scaffold(
        day: fallbackDay,
        body: _sorted(
          2.0,
          Text(
            "Can't show your plans right now.",
            key: V3TimePage.errorKey,
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
        ),
      ),
      data: (data) {
        if (data.isDayOne) {
          return scaffold(
            day: data.today,
            body: _sorted(
              2.0,
              V3TimeDayOneBody(
                key: V3TimePage.dayOneKey,
                onAddPlan: () => _addPlan(context),
                onAddRoutine: () => _openRoutines(context),
                onStartHabit: () => unawaited(V3HabitForm.show(context)),
              ),
            ),
          );
        }
        final left = data.routinesLeft
            .where((r) => !_tickedHere.contains(r.routineEventId))
            .toList(growable: false);
        final doneEarlier =
            data.routinesDoneToday + (data.routinesLeft.length - left.length);
        final people = ref.watch(v3TimePeopleProvider);
        final header = ref.watch(v3HomeHeaderProvider);
        return scaffold(
          day: data.today,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              _sorted(
                1.5,
                const V3AskSlot(padding: EdgeInsets.only(bottom: V3Space.lg)),
              ),
              _sorted(
                1.6,
                const V3HabitSticksSlot(
                  padding: EdgeInsets.only(bottom: V3Space.lg),
                ),
              ),
              _sorted(
                2.0,
                V3TimeNextUp(
                  nextUp: data.nextUp,
                  partnerName: people.partnerName,
                  onAddPlan: () => _addPlan(context),
                ),
              ),
              const SizedBox(height: V3Space.lg),
              _sorted(3.0, V3TimeToday(key: V3TimePage.todayKey, data: data)),
              const SizedBox(height: V3Space.lg),
              _sorted(
                4.0,
                V3TimeRoutinesToday(
                  key: V3TimePage.routinesKey,
                  routines: left,
                  doneEarlier: doneEarlier,
                  partnerName: people.partnerName,
                  viewer: header.viewer,
                  partner: header.partner,
                  onTick: (r) => _tick(context, r, data.today),
                  onSeeAll: () => _openRoutines(context),
                ),
              ),
              const SizedBox(height: V3Space.lg),
              _sorted(
                5.0,
                V3TimeDoors(
                  data: data,
                  onCalendar: () => _openCalendar(context),
                  onRoutines: () => _openRoutines(context),
                  onHabits: () => _openHabits(context),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final child = Builder(builder: _buildPage);
    if (V3ToastHost.maybeOf(context) != null) return child;
    return V3ToastHost(key: _localToastHostKey, child: child);
  }
}

// =============================================================================
// Sections
// =============================================================================

/// "NEXT UP".
class V3TimeNextUp extends StatelessWidget {
  final V3NextUp? nextUp;
  final String? partnerName;
  final VoidCallback onAddPlan;

  const V3TimeNextUp({
    super.key,
    required this.nextUp,
    required this.partnerName,
    required this.onAddPlan,
  });

  String _who(V3TimeOwner owner) => switch (owner) {
    V3TimeOwner.both => 'Both of you',
    V3TimeOwner.viewer => 'You',
    V3TimeOwner.partner => partnerName ?? 'You',
    V3TimeOwner.other => 'You',
  };

  @override
  Widget build(BuildContext context) {
    final capsStyle = V3Text.tinyCaps.copyWith(color: V3Colors.graphite);
    final n = nextUp;
    final label = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text('NEXT UP', style: capsStyle),
          ),
        ),
        if (n != null)
          Flexible(
            flex: 0,
            child: V3InlineMonoText(
              text: n.whenLabel.toUpperCase(),
              textAlign: TextAlign.right,
              proseStyle: V3Text.tinyCaps.copyWith(
                color: n.isToday ? V3Colors.burnt : V3Colors.graphite,
              ),
            ),
          ),
      ],
    );

    if (n == null) {
      return Column(
        key: V3TimePage.nextUpEmptyKey,
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          label,
          const SizedBox(height: V3Space.sheetTopPadding),
          Text(
            'Nothing planned yet.',
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.gridGap),
          V3Button.secondary(
            key: V3TimePage.addPlanButtonKey,
            label: 'Add a plan',
            size: V3ButtonSize.compact,
            onPressed: onAddPlan,
          ),
        ],
      );
    }

    final scaled = MediaQuery.textScalerOf(context).scale(1.0) > 1.5;
    final clock = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(n.clock, style: V3Text.monoClock.copyWith(color: V3Colors.ink)),
        const SizedBox(width: V3Space.xs),
        Padding(
          padding: const EdgeInsets.only(top: V3Space.sm),
          child: Text(
            n.period,
            style: V3Text.tinyCaps.copyWith(color: V3Colors.ink),
          ),
        ),
      ],
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          n.title,
          style: V3Text.planTitle.copyWith(
            fontWeight: FontWeight.w600,
            color: V3Colors.ink,
          ),
        ),
        const SizedBox(height: V3Space.xxs),
        V3InlineMonoText(
          text: '${_who(n.owner)} · ${formatDuration(n.lengthMinutes)}',
          proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
      ],
    );

    final whenWords = n.isToday
        ? 'in ${formatDuration(n.minutesUntil!)}'
        : 'on ${formatTimePageDate(n.day)}';
    return Semantics(
      key: V3TimePage.nextUpKey,
      container: true,
      label:
          'Next up, $whenWords: ${n.title} at ${n.clock} ${n.period}. '
          '${_who(n.owner)}, ${formatDuration(n.lengthMinutes)}.',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          label,
          const SizedBox(height: V3Space.sm),
          if (scaled) ...[
            // The 60dp clock scales down rather than overflow at large text.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: clock,
            ),
            const SizedBox(height: V3Space.sm),
            words,
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                clock,
                const SizedBox(width: V3Space.md),
                Expanded(child: words),
              ],
            ),
        ],
      ),
    );
  }
}

/// "Today": the strip, its legend and the free-together sentence.
class V3TimeToday extends StatelessWidget {
  final V3TimePageData data;

  const V3TimeToday({super.key, required this.data});

  String _stripSentence() {
    int count(V3TimeSlotKind k) => data.slots.where((s) => s == k).length;
    final parts = <String>[];
    if (count(V3TimeSlotKind.plan) > 0) parts.add('plans');
    if (count(V3TimeSlotKind.routine) > 0) parts.add('routines');
    if (count(V3TimeSlotKind.freeTogether) > 0) parts.add('free time together');
    final what = parts.isEmpty ? 'nothing planned' : joinWithAnd(parts);
    final now = data.nowIndex == null
        ? ''
        : ', now ${formatClock(data.nowMinute)}';
    return 'Today from 6 AM to 11 PM: $what$now.';
  }

  @override
  Widget build(BuildContext context) {
    final sentenceStyle = V3Text.rowTitle.copyWith(color: V3Colors.ink);
    final times = freeTogetherTimes(data.free);
    final sentence = freeTogetherSentence(times);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        V3Section(
          label: 'Today',
          trailing: V3InlineMonoText(
            text: '6 AM to 11 PM',
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
        ),
        const SizedBox(height: V3Space.xs),
        V3FreeStrip(
          key: V3TimePage.stripKey,
          slots: data.slots,
          nowIndex: data.nowIndex,
          showLegend: true,
          semanticLabel: _stripSentence(),
        ),
        const SizedBox(height: V3Space.gridGap),
        V3InlineMonoText(
          key: V3TimePage.freeSentenceKey,
          // NO-FRAME: the line with no free window today.
          text: sentence ?? 'No free time together today.',
          proseStyle: sentenceStyle,
        ),
      ],
    );
  }
}

/// "Routines today".
class V3TimeRoutinesToday extends StatelessWidget {
  final List<V3RoutineToday> routines;
  final int doneEarlier;
  final String? partnerName;
  final V3AvatarPerson viewer;
  final V3AvatarPerson? partner;
  final ValueChanged<V3RoutineToday> onTick;
  final VoidCallback onSeeAll;

  const V3TimeRoutinesToday({
    super.key,
    required this.routines,
    required this.doneEarlier,
    required this.partnerName,
    required this.viewer,
    required this.partner,
    required this.onTick,
    required this.onSeeAll,
  });

  String? _ownerWord(V3TimeOwner owner) => switch (owner) {
    V3TimeOwner.viewer => 'Yours',
    V3TimeOwner.partner => partnerName == null ? null : '$partnerName’s',
    V3TimeOwner.both => 'Together',
    V3TimeOwner.other => null,
  };

  List<V3AvatarPerson>? _people(V3TimeOwner owner) => switch (owner) {
    V3TimeOwner.viewer => [viewer],
    V3TimeOwner.partner => partner == null ? null : [partner!],
    V3TimeOwner.both => [viewer, ?partner],
    V3TimeOwner.other => null,
  };

  @override
  Widget build(BuildContext context) {
    final linkStyle = V3Text.secondary.copyWith(
      fontWeight: FontWeight.w600,
      color: V3Colors.graphite,
    );
    final linkText = doneEarlier > 0
        ? '$doneEarlier done earlier · see all routines'
        : 'See all routines';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        V3Section(
          label: 'Routines today',
          trailing: V3InlineMonoText(
            text: '${routines.length} left',
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
        ),
        for (var i = 0; i < routines.length; i++)
          _RoutineRow(
            key: V3TimePage.routineRowKey(routines[i].routineEventId),
            routine: routines[i],
            ownerWord: _ownerWord(routines[i].owner),
            people: _people(routines[i].owner),
            showSeparator: i < routines.length - 1,
            onTick: () => onTick(routines[i]),
          ),
        Semantics(
          button: true,
          label: linkText,
          onTap: onSeeAll,
          excludeSemantics: true,
          child: GestureDetector(
            key: V3TimePage.seeAllRoutinesKey,
            behavior: HitTestBehavior.opaque,
            onTap: onSeeAll,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
              child: Row(
                children: [
                  Flexible(
                    child: V3InlineMonoText(
                      text: linkText,
                      proseStyle: linkStyle,
                    ),
                  ),
                  const SizedBox(width: V3Space.sm),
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
    );
  }
}

class _RoutineRow extends StatelessWidget {
  final V3RoutineToday routine;
  final String? ownerWord;
  final List<V3AvatarPerson>? people;
  final bool showSeparator;
  final VoidCallback onTick;

  const _RoutineRow({
    super.key,
    required this.routine,
    required this.ownerWord,
    required this.people,
    required this.showSeparator,
    required this.onTick,
  });

  @override
  Widget build(BuildContext context) {
    final when = formatClockWithMinutes(routine.startMinute);
    final sub = ownerWord == null ? when : '$when · $ownerWord';
    // The circle keeps a 44dp hit area, so the words start at 44dp, not the
    // frame's 36dp (rule 6); V3MinTapArea grows the target to 48.
    final circle = V3MinTapArea(
      child: Semantics(
        button: true,
        label: '${routine.title}, $sub. Mark done for today',
        onTap: onTick,
        excludeSemantics: true,
        child: GestureDetector(
          key: V3TimePage.routineTickKey(routine.routineEventId),
          behavior: HitTestBehavior.opaque,
          onTap: onTick,
          child: SizedBox(
            width: V3Size.minTapTarget - V3Space.xs,
            height: V3Size.minTapTarget,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: V3Size.fabIcon,
                height: V3Size.fabIcon,
                decoration: const ShapeDecoration(
                  shape: CircleBorder(side: BorderSide(color: V3Colors.ink)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.rowHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
            child: Row(
              children: [
                circle,
                Expanded(
                  // The circle's label already says the name and time.
                  child: ExcludeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          routine.title,
                          style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                        ),
                        const SizedBox(height: V3Space.xxs),
                        V3InlineMonoText(
                          text: sub,
                          proseStyle: V3Text.secondary.copyWith(
                            color: V3Colors.graphite,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (people != null) ...[
                  const SizedBox(width: V3Space.gridGap),
                  ExcludeSemantics(
                    child: V3AvatarStack(
                      people: people!,
                      size: V3AvatarSize.s28,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (showSeparator)
          Container(height: V3Size.hairline, color: V3Colors.line),
      ],
    );
  }
}

/// Calendar, Routines and Habits.
class V3TimeDoors extends StatelessWidget {
  final V3TimePageData data;
  final VoidCallback onCalendar;
  final VoidCallback onRoutines;
  final VoidCallback onHabits;

  const V3TimeDoors({
    super.key,
    required this.data,
    required this.onCalendar,
    required this.onRoutines,
    required this.onHabits,
  });

  String _calendarLine() {
    final plans =
        '${data.plansToday} ${data.plansToday == 1 ? 'plan' : 'plans'} today';
    final big = data.bigDayTitle;
    if (big == null) return plans;
    final day = data.bigDayDate!;
    final when = day.difference(data.today).inDays < 7
        ? formatDayShort(day).split(' ').first
        : formatDayShort(day);
    return '$plans · $big $when';
  }

  String _routinesLine() =>
      '${data.jobsAtHome} ${data.jobsAtHome == 1 ? 'job' : 'jobs'} at home · one owner each';

  String _habitsLine() {
    if (data.habitsCount == 0) return 'Start your first habit';
    final left = data.habitsLeftToday == 0
        ? 'All done today'
        : '${data.habitsLeftToday} left today';
    if (data.habitStreak <= 0) return left;
    return '$left · ${data.habitStreak}-day streak';
  }

  Widget _row(
    Key key,
    V3IconKey icon,
    String title,
    String sub,
    VoidCallback onTap, {
    bool last = false,
  }) => V3Row(
    key: key,
    title: title,
    subLineWidget: V3InlineMonoText(
      text: sub,
      proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
    ),
    leadingIcon: V3Icons.of(
      icon,
      size: V3Space.pageMargin,
      color: V3Colors.ink,
      excludeFromSemantics: true,
    ),
    trailing: V3Icons.of(
      V3IconKey.chevronRight,
      size: V3Size.chevron,
      color: V3Colors.graphite,
      excludeFromSemantics: true,
    ),
    showSeparator: !last,
    onTap: onTap,
    semanticLabel: '$title. $sub',
    excludeSemanticsWhenLabeled: true,
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(height: V3Size.hairline, color: V3Colors.ink),
        const SizedBox(height: V3Space.xs),
        _row(
          V3TimePage.calendarRowKey,
          V3IconKey.calendar,
          'Calendar',
          _calendarLine(),
          onCalendar,
        ),
        _row(
          V3TimePage.routinesRowKey,
          V3IconKey.repeat,
          'Routines',
          _routinesLine(),
          onRoutines,
        ),
        _row(
          V3TimePage.habitsRowKey,
          V3IconKey.flame,
          'Habits',
          _habitsLine(),
          onHabits,
          last: true,
        ),
      ],
    );
  }
}

/// Day one: nothing planned, no routines, no habits.
// NO-FRAME: Time day one (built from the Savings day-one pattern 486:35875;
// copy from the prototype's Time day one).
class V3TimeDayOneBody extends StatelessWidget {
  final VoidCallback onAddPlan;
  final VoidCallback onAddRoutine;
  final VoidCallback onStartHabit;

  const V3TimeDayOneBody({
    super.key,
    required this.onAddPlan,
    required this.onAddRoutine,
    required this.onStartHabit,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        V3Icons.of(
          V3IconKey.clock,
          size: V3Size.primaryIcon,
          color: V3Colors.ink,
          excludeFromSemantics: true,
        ),
        const SizedBox(height: V3Space.md),
        Text(
          'Your days, side by side',
          style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
        ),
        const SizedBox(height: V3Space.navPadding),
        Text(
          'Plans, routines and habits for both of you. Start with one.',
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.pickerSectionTop),
        _StarterCard(
          key: V3TimePage.dayOneCardKey(1),
          icon: V3IconKey.calendar,
          title: 'Add a plan',
          subtitle: 'Dinner, a call, a trip',
          onTap: onAddPlan,
        ),
        const SizedBox(height: V3Space.sheetTopPadding),
        _StarterCard(
          key: V3TimePage.dayOneCardKey(2),
          icon: V3IconKey.repeat,
          title: 'Set up a routine',
          subtitle: 'Jobs at home, one owner each',
          onTap: onAddRoutine,
        ),
        const SizedBox(height: V3Space.sheetTopPadding),
        _StarterCard(
          key: V3TimePage.dayOneCardKey(3),
          icon: V3IconKey.flame,
          title: 'Start a habit',
          subtitle: 'Small, every day',
          onTap: onStartHabit,
        ),
      ],
    );
  }
}

class _StarterCard extends StatelessWidget {
  final V3IconKey icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _StarterCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final iconBox = Container(
      width: V3Size.primaryIcon,
      height: V3Size.primaryIcon,
      decoration: CoveShape.decoration(
        V3Radius.iconPlate,
        color: V3Colors.mist,
        smoothing: V3Radius.smoothing,
      ),
      child: Center(
        child: V3Icons.of(
          icon,
          size: V3Size.fabIcon,
          color: V3Colors.ink,
          excludeFromSemantics: true,
        ),
      ),
    );
    final texts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: V3Text.rowTitle.copyWith(color: V3Colors.ink)),
        const SizedBox(height: V3Space.xxs),
        Text(subtitle, style: V3Text.small.copyWith(color: V3Colors.graphite)),
      ],
    );
    final scaled = MediaQuery.textScalerOf(context).scale(1.0) > 1.35;
    return V3WidgetCard(
      padding: const EdgeInsets.all(V3Space.md),
      semanticLabel: '$title. $subtitle',
      onTap: onTap,
      child: ExcludeSemantics(
        child: scaled
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  iconBox,
                  const SizedBox(height: V3Space.sm),
                  texts,
                ],
              )
            : Row(
                children: [
                  iconBox,
                  const SizedBox(width: V3Space.cardPadding),
                  Expanded(child: texts),
                ],
              ),
      ),
    );
  }
}
