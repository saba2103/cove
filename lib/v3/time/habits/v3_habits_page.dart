import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shape/cove_shape.dart';
import '../../add/v3_inline_mono_text.dart';
import '../../../sync/db/app_database.dart';
import '../../more/mood/v3_mood_page.dart';
import '../../home/v3_home_data.dart' show v3HomeHeaderProvider;
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../home/v3_home_actions.dart' show openV3PairingInvite;
import '../../widgets/v3_day_one.dart';
import '../../widgets/v3_widgets.dart';
import '../calendar/calendar_day_data.dart';
import '../calendar/calendar_header.dart' show calendarBottomNav, showV3WhoMenu;
import '../calendar/calendar_timeline.dart' show V3HabitMarkCircle;
import '../sheets/v3_plan_sheet.dart' show timeSheetNow;
import '../time_occurrences.dart';
import '../time_page_data.dart';
import '../time_page_providers.dart';
import 'habit_marks.dart';
import 'habit_writer.dart';
import 'habits_data.dart';
import 'v3_habit_page.dart';
import 'v3_habit_sheets.dart';
import 'habit_reminders.dart';
import 'habit_sticks.dart';
import 'v3_habit_form.dart';
import 'v3_habit_sticks_page.dart';

/// The "End of day" row ("How was today? Three good things") opens Mood
/// (`V3.8e` item 9; hidden by `V3.7k` until Mood shipped).
const bool kHabitsShowEndOfDay = true;

/// Opens Add habit, or Edit habit over [existing] (`V3.7l`).
Future<void> openAddHabit(BuildContext context, {LocalHabit? existing}) =>
    V3HabitForm.show(context, habitId: existing?.id);

/// The Habits page (`V3.7k`, Figma 486:32157): one person's habits at a
/// time, the "every habit kept" streak and its month, and today's habits by
/// time of day. A circle keeps a habit for today (a second tap undoes it);
/// a row opens the habit.
class V3HabitsPage extends ConsumerStatefulWidget {
  static const String routeName = '/v3/time/habits';
  static const ValueKey<String> pageKey = ValueKey<String>('v3_habits_page');
  static const ValueKey<String> addKey = ValueKey<String>('v3_habits_add');
  static const ValueKey<String> personKey = ValueKey<String>(
    'v3_habits_person',
  );
  static const ValueKey<String> countKey = ValueKey<String>('v3_habits_count');
  static const ValueKey<String> streakKey = ValueKey<String>(
    'v3_habits_streak',
  );
  static const ValueKey<String> bestKey = ValueKey<String>('v3_habits_best');
  static const ValueKey<String> leftKey = ValueKey<String>('v3_habits_left');
  static const ValueKey<String> restKey = ValueKey<String>('v3_habits_rest');
  static const ValueKey<String> endOfDayKey = ValueKey<String>(
    'v3_habits_end_of_day',
  );
  static const ValueKey<String> emptyKey = ValueKey<String>('v3_habits_empty');
  static const ValueKey<String> dayOneKey = ValueKey<String>(
    'v3_habits_day_one',
  );
  static const ValueKey<String> dayOneWithKey = ValueKey<String>(
    'v3_habits_day_one_with',
  );
  static const ValueKey<String> emptyAddKey = ValueKey<String>(
    'v3_habits_empty_add',
  );
  static const ValueKey<String> stoppedKey = ValueKey<String>(
    'v3_habits_stopped',
  );
  static const ValueKey<String> errorKey = ValueKey<String>('v3_habits_error');
  static ValueKey<String> groupKey(HabitWhen w) =>
      ValueKey<String>('v3_habits_group_${w.name}');
  static ValueKey<String> rowKey(String id) =>
      ValueKey<String>('v3_habits_row_$id');
  static ValueKey<String> circleKey(String id) =>
      ValueKey<String>('v3_habits_circle_$id');

  final bool hasBottomNav;
  final V3CalendarWho initialWho;

  const V3HabitsPage({
    super.key,
    this.hasBottomNav = true,
    this.initialWho = V3CalendarWho.viewer,
  });

  static Future<void> push(BuildContext context) =>
      Navigator.of(context).push<void>(
        CupertinoPageRoute<void>(
          settings: const RouteSettings(name: routeName),
          builder: (_) => const V3HabitsPage(),
        ),
      );

  @override
  ConsumerState<V3HabitsPage> createState() => _V3HabitsPageState();
}

class _V3HabitsPageState extends ConsumerState<V3HabitsPage> {
  final GlobalKey<V3ToastHostState> _localToastHostKey =
      GlobalKey<V3ToastHostState>();
  final GlobalKey _pillKey = GlobalKey();
  late V3CalendarWho _who = widget.initialWho;

  /// The grid's month (null: today's). The arrows change only the grid, so
  /// they rebuild only the grid, not the whole page (V3.7n item 6).
  final ValueNotifier<(int, int)?> _month = ValueNotifier<(int, int)?>(null);

  /// The page maths, worked out once per change of rows, people, person or
  /// day, not on every build.
  Object? _dataKey;
  HabitsPageData? _data;
  final Map<(int, int), HabitMonth> _months = <(int, int), HabitMonth>{};

  @override
  void dispose() {
    _month.dispose();
    super.dispose();
  }

  Widget _sorted(double order, Widget child) => Semantics(
    sortKey: OrdinalSortKey(order),
    container: true,
    explicitChildNodes: true,
    child: child,
  );

  Future<void> _pickPerson(BuildContext context) async {
    final box = _pillKey.currentContext?.findRenderObject() as RenderBox?;
    final rect = box == null
        ? Rect.zero
        : box.localToGlobal(Offset.zero) & box.size;
    final header = ref.read(v3HomeHeaderProvider);
    final people = ref.read(v3TimePeopleProvider);
    final picked = await showV3WhoMenu(
      context,
      anchor: rect,
      current: _who,
      viewer: header.viewer,
      partner: header.partner,
      partnerName: people.partnerName ?? 'Your partner',
      includeBoth: false,
    );
    if (picked != null && mounted) setState(() => _who = picked);
  }

  Future<void> _keep(LocalHabit row, DateTime today, bool kept) async {
    final sources = ref.read(v3TimeSourcesProvider).value;
    final people = ref.read(v3TimePeopleProvider);
    final stuck = kept && sources != null
        ? habitSticksAfterKeep(
            sources: sources,
            people: people,
            row: row,
            today: today,
          )
        : null;
    await ref.read(v3HabitWriterProvider).keep(row, today, kept: kept);
    // "Habit sticks" opens on its own only here, right after the keep that
    // made 66, and only once (V3.7l item 4).
    if (stuck != null && mounted) {
      final key = HabitSticksMoment.seenKey(row.id, people.viewerId);
      if (!ref.read(v3HabitSticksSeenProvider).contains(key)) {
        V3HabitSticksPage.present(context, stuck);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(v3TimeSourcesProvider, (_, next) {
      if (next.hasValue) unawaited(syncActiveHomeHabitReminders(ref));
    });
    final child = Builder(builder: _buildPage);
    if (V3ToastHost.maybeOf(context) != null) return child;
    return V3ToastHost(
      key: _localToastHostKey,
      aboveNavBar: widget.hasBottomNav,
      child: child,
    );
  }

  Widget _buildPage(BuildContext context) {
    final sources = ref.watch(v3TimeSourcesProvider);
    final people = ref.watch(v3TimePeopleProvider);
    final now = timeSheetNow(ref);
    final today = civilDate(now.zone.toWall(now.instant));
    final partner = people.partnerId;
    final viewingPartner = _who == V3CalendarWho.partner && partner != null;
    final member = viewingPartner ? partner : people.viewerId;

    final src = sources.value;
    final dataKey = (
      src,
      people.viewerId,
      people.partnerId,
      people.partnerName,
      member,
      today,
    );
    if (src != null && dataKey != _dataKey) {
      _dataKey = dataKey;
      _months.clear();
      _data = computeHabitsPage(
        sources: src,
        people: people,
        member: member,
        today: today,
      );
    }
    final data = src == null ? null : _data;
    // Day one (486:36024) only while the home has no habits at all.
    final dayOne = !sources.hasError && src != null && src.habits.isEmpty;

    final count = data?.habitCount ?? 0;
    final digits = V3Text.small.copyWith(color: V3Colors.graphite);
    final header = _sorted(
      1,
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  // One line: shrinks at large text, never "Ha / bits".
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Habits',
                      style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
                      maxLines: 1,
                    ),
                  ),
                ),
                if (!dayOne) ...[
                  const SizedBox(height: V3Space.xs),
                  V3HabitMonoText(
                    '$count ${count == 1 ? 'habit' : 'habits'}',
                    key: V3HabitsPage.countKey,
                    style: digits,
                  ),
                ],
              ],
            ),
          ),
          if (!dayOne)
            V3HeaderIconButton.add(
              key: V3HabitsPage.addKey,
              semanticLabel: 'Add a habit',
              onTap: () => unawaited(openAddHabit(context)),
            ),
          if (partner != null && !dayOne)
            _PersonPill(
              key: V3HabitsPage.personKey,
              anchorKey: _pillKey,
              who: viewingPartner
                  ? V3CalendarWho.partner
                  : V3CalendarWho.viewer,
              partnerName: people.partnerName ?? 'Your partner',
              onTap: () => _pickPerson(context),
            ),
        ],
      ),
    );

    Widget content;
    if (sources.hasError) {
      // NO-FRAME: Habits error line (the Time page's one grey line).
      content = Text(
        "Can't show your habits right now.",
        key: V3HabitsPage.errorKey,
        style: V3Text.secondary.copyWith(color: V3Colors.graphite),
      );
    } else if (data == null) {
      content = const SizedBox(height: V3Size.rowHeight);
    } else if (dayOne) {
      final name = people.partnerName?.trim();
      content = _DayOne(
        withTitle: name != null && name.isNotEmpty && name != 'Partner'
            ? 'Do it with $name'
            : 'Do it with your partner',
        onAdd: () => unawaited(openAddHabit(context)),
        // With a partner, a habit you share starts in the form; without
        // one, the invite comes first (prototype `go|invite`).
        onWith: partner != null
            ? () => unawaited(openAddHabit(context))
            : () => unawaited(openV3PairingInvite(context, ref)),
      );
    } else if (data.isEmpty) {
      content = _Empty(onAdd: () => unawaited(openAddHabit(context)));
    } else {
      final rows = {for (final h in sources.value!.habits) h.id: h};
      content = _body(
        context,
        data,
        people,
        monthFor: (ym) => _months[ym] ??= computeHabitsMonth(
          sources: src!,
          member: member,
          today: today,
          year: ym.$1,
          month: ym.$2,
        ),
        viewingPartner: viewingPartner,
        partnerName: people.partnerName ?? 'Your partner',
        onKeep: viewingPartner
            ? null
            : (id, kept) {
                final row = rows[id];
                if (row != null) unawaited(_keep(row, today, kept));
              },
        onOpen: (id) => unawaited(
          V3HabitPage.push(
            context,
            habitId: id,
            member: member,
            toastHost:
                V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState,
          ),
        ),
      );
    }

    return V3Scaffold(
      key: V3HabitsPage.pageKey,
      hasBottomNav: widget.hasBottomNav,
      topPadding: V3Scaffold.topPaddingFor(context),
      headerGap: V3Space.xl,
      header: header,
      bottomBar: calendarBottomNav(
        context,
        hasBottomNav: widget.hasBottomNav,
        day: today,
      ),
      body: content,
    );
  }

  Widget _body(
    BuildContext context,
    HabitsPageData data,
    V3TimePeople people, {
    required HabitMonth Function((int, int) ym) monthFor,
    required bool viewingPartner,
    required String partnerName,
    required void Function(String id, bool kept)? onKeep,
    required ValueChanged<String> onOpen,
  }) {
    final whose = viewingPartner ? "${partnerName.toUpperCase()}'S" : 'YOUR';
    final s = data.streak;
    final unit = s.current == 1 ? 'day' : 'days';
    final anyDue = data.groups.any(
      (g) => g.$2.any((r) => !r.isWeek && !r.paused),
    );
    final leftLine = habitsLeftLine(data.left, anyDue: anyDue);
    final streak = Semantics(
      key: V3HabitsPage.streakKey,
      container: true,
      label:
          '${viewingPartner ? "$partnerName's" : 'Your'} streak: ${s.current} '
          '$unit in a row, every habit kept.'
          '${s.isBest ? ' ${viewingPartner ? "$partnerName's" : 'Your'} best yet.' : ''}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(height: V3Size.hairline, color: V3Colors.ink),
          const SizedBox(height: V3Space.sheetTopPadding),
          Row(
            children: [
              V3Icons.of(
                V3IconKey.flame,
                size: V3Size.chevron,
                color: V3Colors.burnt,
                excludeFromSemantics: true,
              ),
              const SizedBox(width: V3Space.navPadding),
              Expanded(
                child: Text(
                  '$whose STREAK',
                  style: V3Text.widgetCaps.copyWith(color: V3Colors.burnt),
                ),
              ),
              if (s.isBest)
                Text(
                  '$whose BEST YET',
                  key: V3HabitsPage.bestKey,
                  style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
                ),
            ],
          ),
          const SizedBox(height: V3Space.pickerGap),
          _Hero(
            figure: '${s.current}',
            words: '$unit in a row',
            sub: 'every habit kept',
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!viewingPartner)
          _sorted(
            1.5,
            const V3HabitSticksSlot(
              padding: EdgeInsets.only(bottom: V3Space.lg),
            ),
          ),
        _sorted(2, streak),
        const SizedBox(height: V3Space.pickerGap),
        _sorted(
          3,
          ValueListenableBuilder<(int, int)?>(
            valueListenable: _month,
            builder: (context, ym, _) {
              final current = data.month;
              final m =
                  ym == null ||
                      (ym.$1 == current.year && ym.$2 == current.month)
                  ? current
                  : monthFor(ym);
              return V3HabitMonthGrid(
                month: m,
                onPrev: () => _month.value = m.month == 1
                    ? (m.year - 1, 12)
                    : (m.year, m.month - 1),
                onNext: () => _month.value = m.month == 12
                    ? (m.year + 1, 1)
                    : (m.year, m.month + 1),
              );
            },
          ),
        ),
        if (leftLine != null) ...[
          const SizedBox(height: V3Space.pickerGap),
          _sorted(4, _LeftLine(key: V3HabitsPage.leftKey, line: leftLine)),
        ],
        if (data.hasDayHabits) ...[
          const SizedBox(height: V3Space.pickerGap),
          _sorted(
            5,
            _RestRow(
              key: V3HabitsPage.restKey,
              line: restDaysLine(data.restDaysLeft, data.today.month),
              onTap: () => unawaited(V3RestDaysPage.push(context)),
            ),
          ),
        ],
        const SizedBox(height: V3Space.pickerSectionTop + V3Space.gridGap),
        _sorted(
          6,
          V3Section(
            label: 'Today',
            trailing: V3HabitMonoText(
              formatDayMonth(data.today),
              style: V3Text.small.copyWith(color: V3Colors.graphite),
            ),
          ),
        ),
        for (var g = 0; g < data.groups.length; g++)
          _sorted(
            7.0 + g,
            _Group(
              key: V3HabitsPage.groupKey(data.groups[g].$1),
              when: data.groups[g].$1,
              rows: data.groups[g].$2,
              first: g == 0,
              onKeep: onKeep,
              onOpen: onOpen,
            ),
          ),
        if (kHabitsShowEndOfDay && !viewingPartner) ...[
          const SizedBox(height: V3Space.lg),
          _sorted(
            19,
            _EndOfDayRow(
              key: V3HabitsPage.endOfDayKey,
              onTap: () => unawaited(V3MoodPage.push(context)),
            ),
          ),
        ],
        if (data.stopped.isNotEmpty) ...[
          const SizedBox(height: V3Space.xl),
          _sorted(
            20,
            Column(
              key: V3HabitsPage.stoppedKey,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                // NO-FRAME: the quiet "Stopped" list at the foot.
                V3Section(
                  label: 'Stopped',
                  readout: '${data.stopped.length}',
                  strongRule: false,
                ),
                for (var i = 0; i < data.stopped.length; i++)
                  _HabitRowView(
                    key: V3HabitsPage.rowKey(data.stopped[i].id),
                    row: data.stopped[i],
                    topRule: i > 0,
                    stopped: true,
                    onKeep: null,
                    onOpen: () => onOpen(data.stopped[i].id),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// The big figure with its words (486:32157, 486:32418).
class _Hero extends StatelessWidget {
  final String figure;
  final String words;
  final Widget? subWidget;
  final String? sub;
  const _Hero({
    required this.figure,
    required this.words,
    this.sub,
    this.subWidget,
  });

  @override
  Widget build(BuildContext context) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.end,
    spacing: V3Space.cardPadding,
    children: [
      Text(figure, style: V3Text.monoStreak.copyWith(color: V3Colors.ink)),
      Padding(
        padding: const EdgeInsets.only(bottom: V3Space.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              words,
              style: V3Text.planTitle.copyWith(
                fontWeight: FontWeight.w600,
                letterSpacing: 0,
                color: V3Colors.ink,
              ),
            ),
            const SizedBox(height: V3Space.xxs),
            subWidget ??
                Text(
                  sub ?? '',
                  style: V3Text.secondary.copyWith(color: V3Colors.graphite),
                ),
          ],
        ),
      ),
    ],
  );
}

/// The streak figure and its words, shared with one habit's page.
Widget habitHero({
  required String figure,
  required String words,
  Widget? sub,
}) => _Hero(figure: figure, words: words, subWidget: sub);

/// "1 left: Read before bed at 10 PM keeps it going." The count and "left:"
/// in ink, the rest graphite.
class _LeftLine extends StatelessWidget {
  final String line;
  const _LeftLine({super.key, required this.line});

  @override
  Widget build(BuildContext context) {
    final cut = line.indexOf(':');
    final rest = V3Text.secondary.copyWith(color: V3Colors.graphite);
    if (cut < 0) {
      // "All done today. The streak goes on."
      final dot = line.indexOf('.');
      return Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: line.substring(0, dot + 1),
              style: V3Text.rowTitle.copyWith(color: V3Colors.goodTextOnBg),
            ),
            TextSpan(text: line.substring(dot + 1)),
          ],
        ),
        style: rest,
      );
    }
    final head = V3Text.rowTitle.copyWith(color: V3Colors.ink);
    final mono = rest.copyWith(
      fontFamily: V3Text.monoFamily,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final space = line.indexOf(' ');
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: line.substring(0, space),
            style: head.copyWith(
              fontFamily: V3Text.monoFamily,
              fontWeight: FontWeight.w400,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          TextSpan(text: line.substring(space, cut + 1), style: head),
          ...V3InlineMonoText.buildSpans(
            input: line.substring(cut + 1),
            prose: rest,
            mono: mono,
          ),
        ],
      ),
      style: rest,
    );
  }
}

/// "End of day" (486:32157): opens Mood (`V3.8e`).
class _EndOfDayRow extends StatelessWidget {
  final VoidCallback onTap;
  const _EndOfDayRow({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'End of day. How was today? Three good things',
    excludeSemantics: true,
    onTap: onTap,
    child: InkWell(
      onTap: onTap,
      child: Container(
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: V3Colors.line)),
        ),
        padding: const EdgeInsets.only(bottom: V3Space.gridGap),
        constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
        child: Row(
          children: [
            Container(
              width: V3Size.iconPlate,
              height: V3Size.iconPlate,
              decoration: CoveShape.decoration(
                V3Radius.iconPlate,
                color: V3Colors.paper,
                smoothing: V3Radius.smoothing,
              ),
              alignment: Alignment.center,
              child: V3Icons.of(
                V3IconKey.smile,
                size: V3Size.navIcon,
                color: V3Colors.ink,
                excludeFromSemantics: true,
              ),
            ),
            const SizedBox(width: V3Space.gridGap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'End of day',
                    style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                  ),
                  const SizedBox(height: V3Space.xxs),
                  Text(
                    'How was today? Three good things',
                    style: V3Text.secondary.copyWith(color: V3Colors.graphite),
                  ),
                ],
              ),
            ),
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
  );
}

/// "One miss is fine" (486:32157).
class _RestRow extends StatelessWidget {
  final String line;
  final VoidCallback onTap;
  const _RestRow({super.key, required this.line, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'One miss is fine. $line',
    excludeSemantics: true,
    onTap: onTap,
    child: InkWell(
      onTap: onTap,
      child: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: V3Colors.line)),
        ),
        padding: const EdgeInsets.only(
          top: V3Space.cardPadding,
          bottom: V3Space.xs,
        ),
        constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
        child: Row(
          children: [
            V3Icons.of(
              V3IconKey.rest,
              size: V3Size.navIcon,
              color: V3Colors.graphite,
              excludeFromSemantics: true,
            ),
            const SizedBox(width: V3Space.gridGap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'One miss is fine',
                    style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                  ),
                  const SizedBox(height: V3Space.xxs),
                  V3HabitMonoText(
                    line,
                    style: V3Text.secondary.copyWith(color: V3Colors.graphite),
                  ),
                ],
              ),
            ),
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
  );
}

class _Group extends StatelessWidget {
  final HabitWhen when;
  final List<HabitRow> rows;
  final bool first;
  final void Function(String id, bool kept)? onKeep;
  final ValueChanged<String> onOpen;

  const _Group({
    super.key,
    required this.when,
    required this.rows,
    required this.first,
    required this.onKeep,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Padding(
        padding: EdgeInsets.only(
          top: first ? V3Space.cardPadding : V3Space.pageMargin,
        ),
        child: Semantics(
          header: true,
          child: Text(
            habitWhenLabel(when).toUpperCase(),
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
        ),
      ),
      for (var i = 0; i < rows.length; i++)
        _HabitRowView(
          key: V3HabitsPage.rowKey(rows[i].id),
          row: rows[i],
          topRule: i > 0,
          onKeep: onKeep == null
              ? null
              : () => onKeep!(rows[i].id, !rows[i].keptToday),
          onOpen: () => onOpen(rows[i].id),
        ),
    ],
  );
}

class _HabitRowView extends StatelessWidget {
  final HabitRow row;
  final bool topRule;
  final bool stopped;
  final VoidCallback? onKeep;
  final VoidCallback onOpen;

  const _HabitRowView({
    super.key,
    required this.row,
    required this.topRule,
    required this.onKeep,
    required this.onOpen,
    this.stopped = false,
  });

  @override
  Widget build(BuildContext context) {
    final greyed = row.paused || stopped;
    final canKeep = onKeep != null && !greyed;
    final mark = V3HabitMarkCircle(
      mark: switch (row.circle) {
        HabitCircle.kept => V3HabitMark.kept,
        HabitCircle.ring => V3HabitMark.ring,
        HabitCircle.empty => V3HabitMark.empty,
      },
      done: row.done,
      target: row.target,
      size: V3Size.avatar,
    );
    final state = row.keptToday
        ? 'kept today'
        : row.isWeek
        ? '${row.done} of ${row.target} this week'
        : 'not yet today';
    // A 44dp column (the frame); V3MinTapArea grows the target to 48.
    final circle = V3MinTapArea(
      child: Semantics(
        button: canKeep,
        checked: row.keptToday,
        label: canKeep
            ? (row.keptToday
                  ? 'Undo ${row.name} for today'
                  : 'Keep ${row.name}')
            : '${row.name}, $state',
        excludeSemantics: true,
        onTap: canKeep ? onKeep : null,
        child: GestureDetector(
          key: V3HabitsPage.circleKey(row.id),
          behavior: HitTestBehavior.opaque,
          onTap: canKeep ? onKeep : null,
          child: SizedBox(
            width: V3Size.caretHeight,
            height: V3Size.minTapTarget,
            child: Align(alignment: Alignment.centerLeft, child: mark),
          ),
        ),
      ),
    );
    final sub = V3Text.secondary.copyWith(color: V3Colors.graphite);
    final line = row.paused && row.pausedUntil != null
        ? habitPausedLine(row.pausedUntil!)
        : row.line;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(row.name, style: V3Text.rowTitle.copyWith(color: V3Colors.ink)),
        const SizedBox(height: V3Space.xs),
        V3HabitMonoText(line, style: sub),
        const SizedBox(height: V3Space.xs),
        V3HabitRowStrip(ticks: row.strip),
      ],
    );
    final streak = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${row.streak}',
          style: V3Text.monoDate.copyWith(
            fontWeight: FontWeight.w500,
            color: V3Colors.ink,
          ),
        ),
        Text(
          row.streakUnit,
          style: V3Text.small.copyWith(color: V3Colors.graphite),
        ),
      ],
    );
    final open = Semantics(
      button: true,
      label:
          '${row.name}. $line. $state. ${row.streak} ${row.streakUnit}. '
          '${_stripWords(row.strip)}',
      excludeSemantics: true,
      onTap: onOpen,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onOpen,
        child: MediaQuery.textScalerOf(context).scale(1) > 1.35
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  words,
                  const SizedBox(height: V3Space.xs),
                  streak,
                ],
              )
            : Row(
                children: [
                  Expanded(child: words),
                  const SizedBox(width: V3Space.sm),
                  streak,
                ],
              ),
      ),
    );
    return Opacity(
      opacity: greyed ? 0.5 : 1,
      child: Container(
        decoration: topRule
            ? const BoxDecoration(
                border: Border(top: BorderSide(color: V3Colors.line)),
              )
            : null,
        padding: EdgeInsets.only(
          top: topRule ? V3Space.cardPadding : V3Space.sm,
          bottom: V3Space.cardPadding,
        ),
        child: Row(
          children: [
            if (!stopped) circle,
            Expanded(child: open),
          ],
        ),
      ),
    );
  }
}

/// The person pill ("You", "Ancy"): one person at a time.
class _PersonPill extends ConsumerWidget {
  final GlobalKey anchorKey;
  final V3CalendarWho who;
  final String partnerName;
  final VoidCallback onTap;

  const _PersonPill({
    super.key,
    required this.anchorKey,
    required this.who,
    required this.partnerName,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final header = ref.watch(v3HomeHeaderProvider);
    final label = who == V3CalendarWho.partner ? partnerName : 'You';
    final person = who == V3CalendarWho.partner
        ? (header.partner ?? header.viewer)
        : header.viewer;
    return Semantics(
      button: true,
      label: 'Showing $label. Change whose habits are shown',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
          child: Center(
            child: Container(
              key: anchorKey,
              margin: const EdgeInsets.only(left: V3Space.xs),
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
                  V3AvatarStack(people: [person], size: V3AvatarSize.s28),
                  const SizedBox(width: V3Space.navPadding),
                  Text(label, style: V3Text.pill.copyWith(color: V3Colors.ink)),
                  const SizedBox(width: V3Space.navPadding),
                  V3Icons.of(
                    V3IconKey.chevronDown,
                    size: V3Space.gridGap,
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
}

/// Day one (486:36024): no habits in the home yet.
class _DayOne extends StatelessWidget {
  final String withTitle;
  final VoidCallback onAdd;
  final VoidCallback onWith;
  const _DayOne({
    required this.withTitle,
    required this.onAdd,
    required this.onWith,
  });

  @override
  Widget build(BuildContext context) => V3DayOneBody(
    key: V3HabitsPage.dayOneKey,
    // PHASE 9: the habits illustration (486:36024).
    picture: V3IconKey.flame,
    headline: 'Small things, every day',
    line: 'Start one. Cove counts the streak, and one miss is fine.',
    steps: [
      V3DayOneStep(
        key: V3HabitsPage.emptyAddKey,
        icon: V3IconKey.flame,
        title: 'Start a habit',
        subtitle: 'A walk, reading, cooking at home.',
        onTap: onAdd,
      ),
      V3DayOneStep(
        key: V3HabitsPage.dayOneWithKey,
        icon: V3IconKey.user,
        title: withTitle,
        subtitle: 'Keep each other going.',
        onTap: onWith,
      ),
    ],
  );
}

/// The person shown has no habits while the other one does.
// NO-FRAME: one person's empty Habits list (the old day one line).
class _Empty extends StatelessWidget {
  final VoidCallback onAdd;
  const _Empty({required this.onAdd});

  @override
  Widget build(BuildContext context) => Column(
    key: V3HabitsPage.emptyKey,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(height: V3Size.hairline, color: V3Colors.ink),
      const SizedBox(height: V3Space.lg),
      Text(
        'Start one. Cove counts the streak, and one miss is fine.',
        style: V3Text.secondary.copyWith(color: V3Colors.graphite),
      ),
      const SizedBox(height: V3Space.lg),
      V3Button.primary(
        key: V3HabitsPage.emptyAddKey,
        label: 'Start a habit',
        expand: true,
        onPressed: onAdd,
      ),
    ],
  );
}

/// The row's tick strip as a sentence, as the habit page says its strip
/// ("Last 14 days: 12 kept, 1 rest day.").
String _stripWords(List<HabitTick> ticks) {
  final kept = ticks.where((t) => t == HabitTick.kept).length;
  final rest = ticks.where((t) => t == HabitTick.rest).length;
  return 'Last ${ticks.length} days: $kept kept'
      '${rest > 0 ? ', $rest rest ${rest == 1 ? 'day' : 'days'}' : ''}.';
}
