import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../sync/db/app_database.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../sheets/v3_plan_sheet.dart' show showTimeSheetToast, timeSheetNow;
import '../time_occurrences.dart';
import '../time_page_providers.dart';
import 'habit_marks.dart';
import 'habit_writer.dart';
import 'habits_data.dart';
import '../../pickers/v3_choice_pickers.dart';
import '../../savings/v3_saving_pickers.dart' show V3SavingDatePickerSheet;
import 'v3_habit_sheets.dart';
import 'v3_habit_form.dart';
import 'v3_habits_page.dart' show habitHero;

/// The habit as a tall item sheet (V3.14f, changes 27 and 44; Figma
/// `692:40063` Morning walk, `692:40494` Gym, `692:42410` Edit habit).
///
/// Replaces the Habit page (`V3.7k`). A habit opens over the page it was
/// tapped on (PROPOSED 1); the pencil turns the same sheet into Edit habit.
/// Another person's habit and a stopped one are read only: no pencil.
abstract final class V3HabitItem {
  static const String editTitle = 'Edit habit';

  /// The habit as a tall sheet page, shown for [member] (the viewer when
  /// null).
  static V3ItemPage page(String habitId, {String? name, String? member}) {
    final n = name?.trim() ?? '';
    return V3ItemPage(
      id: 'habit:$habitId:${member ?? ''}',
      name: n.isEmpty ? 'Habit' : n,
      tall: true,
      editTitle: editTitle,
      editKey: V3HabitView.editKey,
      editGate: (_, pencil) =>
          _V3HabitEditGate(habitId: habitId, member: member, child: pencil),
      view: (_) => V3HabitView(habitId: habitId, member: member),
      edit: (_, form) => V3HabitForm(
        key: ValueKey<String>('v3_habit_edit_form_$habitId'),
        habitId: habitId,
        toastHost: form.pageToastHost,
        form: form,
      ),
    );
  }

  /// Opens the habit over the page [context] is on (the Habits page, the
  /// calendar, a notification), or in place inside an item sheet.
  static Future<void> open(
    BuildContext context, {
    required String habitId,
    String? member,
    V3ToastHostState? toastHost,
  }) {
    final container = ProviderScope.containerOf(context, listen: false);
    String? name;
    for (final h
        in container.read(v3TimeSourcesProvider).value?.habits ??
            const <LocalHabit>[]) {
      if (h.id == habitId) name = h.name;
    }
    return V3ItemSheet.open(
      context,
      page(habitId, name: name, member: member),
      pageToastHost: toastHost,
    );
  }
}

/// The pencil only on your own habit while it runs.
class _V3HabitEditGate extends ConsumerWidget {
  final String habitId;
  final String? member;
  final Widget child;
  const _V3HabitEditGate({
    required this.habitId,
    required this.member,
    required this.child,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final people = ref.watch(v3TimePeopleProvider);
    if (member != null && member != people.viewerId) {
      return const SizedBox.shrink();
    }
    LocalHabit? row;
    for (final h
        in ref.watch(v3TimeSourcesProvider).value?.habits ??
            const <LocalHabit>[]) {
      if (h.id == habitId) row = h;
    }
    if (row == null || row.stoppedAt != null) return const SizedBox.shrink();
    return child;
  }
}

/// One habit up close, read only (was the Habit page, `V3.7k`): a day habit
/// (Morning walk) or a week habit (Gym), shown for [member]; another
/// person's habit is read only. Pause and Stop stay in the view.
class V3HabitView extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_habit_page');
  static const ValueKey<String> editKey = ValueKey<String>('v3_habit_edit');
  static const ValueKey<String> heroKey = ValueKey<String>('v3_habit_hero');
  static const ValueKey<String> withKey = ValueKey<String>('v3_habit_with');
  static const ValueKey<String> sticksKey = ValueKey<String>('v3_habit_sticks');
  static const ValueKey<String> pauseKey = ValueKey<String>('v3_habit_pause');
  static const ValueKey<String> stopKey = ValueKey<String>('v3_habit_stop');
  static const ValueKey<String> pausedKey = ValueKey<String>('v3_habit_paused');
  static const ValueKey<String> titleKey = ValueKey<String>('v3_habit_title');
  static ValueKey<String> detailKey(String label) =>
      ValueKey<String>('v3_habit_detail_$label');

  final String habitId;
  final String? member;

  const V3HabitView({super.key, required this.habitId, this.member});

  @override
  ConsumerState<V3HabitView> createState() => _V3HabitViewState();
}

class _V3HabitViewState extends ConsumerState<V3HabitView> {
  Widget _sorted(double order, Widget child) => Semantics(
    sortKey: OrdinalSortKey(order),
    container: true,
    explicitChildNodes: true,
    child: child,
  );

  Future<void> _pause(BuildContext context, HabitDetailData d) async {
    final host = V3ToastHost.maybeOf(context);
    // Pause a habit (V3.14i, change 61): previews, Done keeps it; Pick a
    // date opens the calendar.
    final until = await showV3PausePicker(
      context,
      today: d.today,
      pickDate: (c, back) async {
        final r = await V3SavingDatePickerSheet.show(
          context: c,
          title: 'Pick a date',
          initialDate: back,
          today: d.today,
          earliestAllowedDate: addDays(d.today, 1),
          latestAllowedDate: addDays(d.today, 90),
        );
        return r?.date;
      },
    );
    if (until == null || !mounted) return;
    final writer = ref.read(v3HabitWriterProvider);
    final was = parseIsoDate(d.row.pausedUntil);
    await writer.pause(d.row, until);
    showTimeSheetToast(
      host,
      '${habitPausedLine(until)}. The streak waits',
      onUndo: () => unawaited(writer.pause(d.row, was)),
    );
  }

  Future<void> _stop(BuildContext context, HabitDetailData d) async {
    final sheet = V3ItemSheet.maybeOf(context);
    final host = sheet?.widget.pageToastHost ?? V3ToastHost.maybeOf(context);
    final ok = await V3StopHabitConfirmSheet.show(
      context,
      habitName: d.habit.name,
      streak: d.streak.current,
      isWeek: d.isWeek,
    );
    if (!ok || !mounted) return;
    final writer = ref.read(v3HabitWriterProvider);
    await writer.stop(d.row, stopped: true);
    if (sheet != null && sheet.mounted) await sheet.close();
    showTimeSheetToast(
      host,
      '${d.habit.name} stopped',
      onUndo: () => unawaited(writer.stop(d.row, stopped: false)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sources = ref.watch(v3TimeSourcesProvider).value;
    final people = ref.watch(v3TimePeopleProvider);
    final now = timeSheetNow(ref);
    final today = civilDate(now.zone.toWall(now.instant));
    final member = widget.member ?? people.viewerId;
    final d = sources == null
        ? null
        : computeHabitDetail(
            sources: sources,
            people: people,
            habitId: widget.habitId,
            member: member,
            today: today,
          );
    if (d == null) {
      return const SizedBox(key: V3HabitView.pageKey, height: V3Size.rowHeight);
    }
    final mine = member == people.viewerId;
    final canChange = mine && !d.stopped;

    final header = _sorted(
      1,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(
              d.habit.name,
              key: V3HabitView.titleKey,
              style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          if (d.paused && d.pausedUntil != null) ...[
            const SizedBox(height: V3Space.xs),
            V3HabitMonoText(
              habitPausedLine(d.pausedUntil!),
              key: V3HabitView.pausedKey,
              style: V3Text.secondary.copyWith(color: V3Colors.graphite),
            ),
          ],
        ],
      ),
    );

    return Column(
      key: V3HabitView.pageKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        header,
        const SizedBox(height: V3Space.lg),
        _body(context, d, canChange: canChange),
        const SizedBox(height: V3Space.pageMargin),
      ],
    );
  }

  Widget _body(
    BuildContext context,
    HabitDetailData d, {
    required bool canChange,
  }) {
    final s = d.streak;
    final unit = d.isWeek
        ? (s.current == 1 ? 'week' : 'weeks')
        : (s.current == 1 ? 'day' : 'days');
    final bestUnit = d.isWeek
        ? (s.best == 1 ? 'week' : 'weeks')
        : (s.best == 1 ? 'day' : 'days');
    final since = s.since == null ? null : 'Since ${formatDayMonth(s.since!)}';
    final caps = V3Text.widgetCaps;
    final tick = V3Text.monoCaps.copyWith(
      fontWeight: FontWeight.w400,
      letterSpacing: 0,
      color: V3Colors.midText,
    );
    final grey = V3Text.secondary.copyWith(color: V3Colors.graphite);

    Widget ticks(String a, String b) => ExcludeSemantics(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: V3HabitMonoText(a, style: tick)),
          const SizedBox(width: V3Space.sm),
          Flexible(
            child: V3HabitMonoText(b, style: tick, textAlign: TextAlign.right),
          ),
        ],
      ),
    );

    Widget stat(String label, String value, String? sub, {Key? key}) =>
        Expanded(
          child: Semantics(
            key: key,
            container: true,
            label: [label, value, ?sub].join(', '),
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                V3HabitMonoText(
                  label.toUpperCase(),
                  style: caps.copyWith(color: V3Colors.graphite),
                ),
                const SizedBox(height: V3Space.xs),
                Text(
                  value,
                  style: V3Text.monoDate.copyWith(color: V3Colors.ink),
                ),
                if (sub != null) ...[
                  const SizedBox(height: V3Space.xs),
                  Text(sub, style: grey),
                ],
              ],
            ),
          ),
        );

    final stats = <Widget>[
      if (!d.isWeek) ...[
        stat('Kept in ${d.monthName}', d.keptThisMonth.toString(), 'so far'),
        if (d.keptTogether != null) ...[
          const SizedBox(width: V3Space.md),
          stat(
            'With ${d.withWho}',
            d.keptTogether.toString(),
            'days together',
            key: V3HabitView.withKey,
          ),
        ] else
          const Spacer(),
      ] else ...[
        stat(
          'In ${d.monthName}',
          '${d.sessionsThisMonth} ${d.sessionsThisMonth == 1 ? 'session' : 'sessions'}',
          d.everyWeekOnPlan ? 'on plan every week' : null,
        ),
        const SizedBox(width: V3Space.md),
        stat(
          'Last $kHabitWeekBars weeks',
          '${d.sessionsLast10Weeks}',
          'sessions in all',
        ),
      ],
    ];

    final sticks = d.sticks;
    final todayIndex = d.today.weekday - 1;

    final details = <(String, String)>[
      ('How often', d.howOften),
      ('When', d.when),
      ('Remind me', d.remind),
      ('With', d.withWho),
      ('Started', d.started),
    ];

    final rest = d.dayStrip.where((t) => t == HabitTick.rest).length;
    final kept = d.dayStrip.where((t) => t == HabitTick.kept).length;
    final met = d.weekBars.where((b) => b.kind == HabitWeekBar.met).length;
    final missed = d.weekBars
        .where((b) => b.kind == HabitWeekBar.missed)
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _sorted(
          2,
          Semantics(
            key: V3HabitView.heroKey,
            container: true,
            label:
                '${d.isWeek ? 'Week' : 'Day'} streak: ${s.current} $unit in '
                'a row${since == null ? '' : ', ${since.toLowerCase()}'}. '
                'Best ${s.best} $bestUnit.',
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    // Not Flexible: a loose share would leave BEST short of
                    // the right edge (486:32418).
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.sizeOf(context).width / 2,
                      ),
                      child: Text(
                        d.isWeek ? 'WEEK STREAK' : 'DAY STREAK',
                        style: caps.copyWith(color: V3Colors.burnt),
                      ),
                    ),
                    const SizedBox(width: V3Space.sm),
                    if (s.best > 0)
                      Expanded(
                        child: V3HabitMonoText(
                          'BEST ${s.best} ${bestUnit.toUpperCase()}',
                          textAlign: TextAlign.right,
                          style: caps.copyWith(color: V3Colors.graphite),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: V3Space.pickerGap),
                habitHero(
                  figure: '${s.current}',
                  words: '$unit in a row',
                  sub: since == null
                      ? null
                      : V3HabitMonoText(since, style: grey),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: V3Space.lg),
        _sorted(
          3,
          Semantics(
            container: true,
            label: d.isWeek
                ? 'Last $kHabitWeekBars weeks: $met on plan, $missed missed.'
                : 'Last $kHabitDayStripDays days: $kept kept'
                      '${rest > 0 ? ', $rest rest ${rest == 1 ? 'day' : 'days'}' : ''}.',
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (d.isWeek)
                  V3HabitWeekBars(bars: d.weekBars)
                else
                  V3HabitDayStrip(ticks: d.dayStrip),
                const SizedBox(height: V3Space.navPadding),
                if (d.isWeek)
                  ticks(formatTickDate(d.barsFrom), 'THIS WEEK')
                else
                  ticks(formatTickDate(d.stripFrom), formatTickDate(d.today)),
              ],
            ),
          ),
        ),
        const SizedBox(height: V3Space.pickerGap),
        _sorted(
          4,
          Container(
            padding: const EdgeInsets.only(top: V3Space.cardPadding),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: V3Colors.line)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: stats,
            ),
          ),
        ),
        if (sticks != null) ...[
          const SizedBox(height: V3Space.lg + V3Space.xxs),
          _sorted(
            5,
            Column(
              key: V3HabitView.sticksKey,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                V3Section(
                  label: 'Till it sticks',
                  readout: sticks.hasStuck ? null : '${sticks.toGo} days to go',
                ),
                const SizedBox(height: V3Space.sheetTopPadding),
                V3HabitSticksStrip(kept: sticks.counted, target: sticks.target),
                const SizedBox(height: V3Space.navPadding),
                ticks('DAY 1', 'DAY ${sticks.target}'),
                const SizedBox(height: V3Space.sm),
                V3HabitMonoText(
                  '${sticks.counted} of ${sticks.target} days kept. Habits '
                  'take about ${sticks.target} days to feel automatic. One '
                  'miss won’t undo it.',
                  style: grey,
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: V3Space.lg + V3Space.xxs),
        _sorted(
          6,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              V3Section(label: 'This week', readout: d.weekReadout),
              const SizedBox(height: V3Space.sheetTopPadding),
              V3HabitWeekCircles(days: d.week, todayIndex: todayIndex),
            ],
          ),
        ),
        const SizedBox(height: V3Space.lg + V3Space.xxs),
        _sorted(
          7,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const V3Section(label: 'Details'),
              for (final (label, value) in details)
                _DetailRow(
                  key: V3HabitView.detailKey(label),
                  label: label,
                  value: value,
                ),
            ],
          ),
        ),
        if (canChange) ...[
          const SizedBox(height: V3Space.sm),
          _sorted(
            8,
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _FootButton(
                    key: V3HabitView.pauseKey,
                    label: 'Pause for a few days',
                    color: V3Colors.graphite,
                    onTap: () => unawaited(_pause(context, d)),
                  ),
                ),
                const SizedBox(width: V3Space.gridGap),
                Expanded(
                  child: _FootButton(
                    key: V3HabitView.stopKey,
                    label: 'Stop this habit',
                    color: V3Colors.burnt,
                    end: true,
                    onTap: () => unawaited(_stop(context, d)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// A read-only detail row (change 27: no chevron, no tap).
class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  const _DetailRow({super.key, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    const style = V3Text.secondary;
    return Semantics(
      label: '$label, $value',
      excludeSemantics: true,
      child: Container(
        // The sheets' detail-row height (52); the frame's rows are 50.
        constraints: const BoxConstraints(
          minHeight: V3Size.rowMinHeight - V3Space.xs,
        ),
        padding: const EdgeInsets.symmetric(vertical: V3Space.sm),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: V3Colors.line)),
        ),
        // The label takes its own width (up to half), so the value sits at
        // the right edge (692:40063).
        child: Row(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width / 2,
              ),
              child: Text(label, style: style.copyWith(color: V3Colors.ink)),
            ),
            const SizedBox(width: V3Space.sm),
            Expanded(
              child: V3HabitMonoText(
                value,
                textAlign: TextAlign.right,
                style: style.copyWith(color: V3Colors.graphite),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FootButton extends StatelessWidget {
  final String label;
  final Color color;
  final bool end;
  final VoidCallback onTap;
  const _FootButton({
    super.key,
    required this.label,
    required this.color,
    required this.onTap,
    this.end = false,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    onTap: onTap,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
          child: Text(
            label,
            textAlign: end ? TextAlign.right : TextAlign.left,
            style: V3Text.cardTitle.copyWith(color: color),
          ),
        ),
      ),
    ),
  );
}
