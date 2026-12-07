import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shape/cove_shape.dart';
import '../../savings/v3_saving_detail_widgets.dart' show V3SavingBackButton;
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../calendar/calendar_header.dart' show calendarBottomNav;
import '../sheets/v3_plan_sheet.dart' show showTimeSheetToast, timeSheetNow;
import '../time_occurrences.dart';
import '../time_page_providers.dart';
import 'habit_marks.dart';
import 'habit_writer.dart';
import 'habits_data.dart';
import 'v3_habit_sheets.dart';
import 'v3_habits_page.dart' show habitHero, openAddHabit;

/// One habit up close (`V3.7k`): a day habit (Figma 486:32418, Morning walk)
/// or a week habit (486:32590, Gym). Shown for [member]; another person's
/// habit is read only.
class V3HabitPage extends ConsumerStatefulWidget {
  static const String routeName = '/v3/time/habit';
  static const ValueKey<String> pageKey = ValueKey<String>('v3_habit_page');
  static const ValueKey<String> backKey = ValueKey<String>('v3_habit_back');
  static const ValueKey<String> editKey = ValueKey<String>('v3_habit_edit');
  static const ValueKey<String> heroKey = ValueKey<String>('v3_habit_hero');
  static const ValueKey<String> withKey = ValueKey<String>('v3_habit_with');
  static const ValueKey<String> sticksKey = ValueKey<String>('v3_habit_sticks');
  static const ValueKey<String> pauseKey = ValueKey<String>('v3_habit_pause');
  static const ValueKey<String> stopKey = ValueKey<String>('v3_habit_stop');
  static const ValueKey<String> pausedKey = ValueKey<String>('v3_habit_paused');
  static ValueKey<String> detailKey(String label) =>
      ValueKey<String>('v3_habit_detail_$label');

  final String habitId;
  final String? member;
  final bool hasBottomNav;

  /// Where "Gym stopped" shows once this page has closed (the page it
  /// was opened from).
  final V3ToastHostState? toastHost;

  const V3HabitPage({
    super.key,
    required this.habitId,
    this.member,
    this.hasBottomNav = true,
    this.toastHost,
  });

  static Future<void> push(
    BuildContext context, {
    required String habitId,
    String? member,
    V3ToastHostState? toastHost,
  }) => Navigator.of(context).push<void>(
    CupertinoPageRoute<void>(
      settings: const RouteSettings(name: routeName),
      builder: (_) => V3HabitPage(
        habitId: habitId,
        member: member,
        toastHost: toastHost ?? V3ToastHost.maybeOf(context),
      ),
    ),
  );

  @override
  ConsumerState<V3HabitPage> createState() => _V3HabitPageState();
}

class _V3HabitPageState extends ConsumerState<V3HabitPage> {
  final GlobalKey<V3ToastHostState> _localToastHostKey =
      GlobalKey<V3ToastHostState>();

  V3ToastHostState? _toastHost(BuildContext context) =>
      V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState;

  Widget _sorted(double order, Widget child) => Semantics(
    sortKey: OrdinalSortKey(order),
    container: true,
    explicitChildNodes: true,
    child: child,
  );

  Future<void> _pause(BuildContext context, HabitDetailData d) async {
    final host = _toastHost(context);
    final until = await V3HabitPauseSheet.show(context, d.today);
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
    final host = widget.toastHost ?? _toastHost(context);
    final nav = Navigator.of(context);
    final ok = await V3StopHabitConfirmSheet.show(
      context,
      habitName: d.habit.name,
      streak: d.streak.current,
      isWeek: d.isWeek,
    );
    if (!ok || !mounted) return;
    final writer = ref.read(v3HabitWriterProvider);
    await writer.stop(d.row, stopped: true);
    nav.pop();
    showTimeSheetToast(
      host,
      '${d.habit.name} stopped',
      onUndo: () => unawaited(writer.stop(d.row, stopped: false)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final child = Builder(builder: _buildPage);
    if (V3ToastHost.maybeOf(context) != null) return child;
    return V3ToastHost(
      key: _localToastHostKey,
      aboveNavBar: widget.hasBottomNav,
      child: child,
    );
  }

  Widget _buildPage(BuildContext context) {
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
    final mine = member == people.viewerId;
    final canChange = mine && d != null && !d.stopped;
    void edit() => unawaited(openAddHabit(context, existing: d!.row));

    final header = _sorted(
      1,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              V3SavingBackButton(
                key: V3HabitPage.backKey,
                onTap: () => Navigator.of(context).maybePop(),
              ),
              const Spacer(),
              if (canChange) _EditPill(key: V3HabitPage.editKey, onTap: edit),
            ],
          ),
          const SizedBox(height: V3Space.cardPadding),
          if (d != null)
            Semantics(
              header: true,
              child: Text(
                d.habit.name,
                style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
              ),
            ),
          if (d != null && d.paused && d.pausedUntil != null) ...[
            const SizedBox(height: V3Space.xs),
            V3HabitMonoText(
              habitPausedLine(d.pausedUntil!),
              key: V3HabitPage.pausedKey,
              style: V3Text.secondary.copyWith(color: V3Colors.graphite),
            ),
          ],
        ],
      ),
    );

    return V3Scaffold(
      key: V3HabitPage.pageKey,
      hasBottomNav: widget.hasBottomNav,
      topPadding: V3Scaffold.topPaddingFor(context),
      headerGap: V3Space.pickerSectionTop,
      header: header,
      bottomBar: calendarBottomNav(
        context,
        hasBottomNav: widget.hasBottomNav,
        day: today,
      ),
      body: d == null
          ? const SizedBox(height: V3Size.rowHeight)
          : _body(
              context,
              d,
              partnerName: people.partnerName,
              canChange: canChange,
              onEdit: edit,
            ),
    );
  }

  Widget _body(
    BuildContext context,
    HabitDetailData d, {
    required String? partnerName,
    required bool canChange,
    required VoidCallback onEdit,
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
            key: V3HabitPage.withKey,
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
            key: V3HabitPage.heroKey,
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
              key: V3HabitPage.sticksKey,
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
              V3Section(
                label: 'Details',
                trailing: canChange
                    ? Text(
                        'Edit anytime',
                        style: V3Text.small.copyWith(color: V3Colors.graphite),
                      )
                    : null,
              ),
              for (final (label, value) in details)
                _DetailRow(
                  key: V3HabitPage.detailKey(label),
                  label: label,
                  value: value,
                  onTap: canChange ? onEdit : null,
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
                    key: V3HabitPage.pauseKey,
                    label: 'Pause for a few days',
                    color: V3Colors.graphite,
                    onTap: () => unawaited(_pause(context, d)),
                  ),
                ),
                const SizedBox(width: V3Space.gridGap),
                Expanded(
                  child: _FootButton(
                    key: V3HabitPage.stopKey,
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

class _EditPill extends StatelessWidget {
  final VoidCallback onTap;
  const _EditPill({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Edit',
    excludeSemantics: true,
    onTap: onTap,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
        child: Center(
          child: Container(
            height: V3Size.monthPillHeight,
            padding: const EdgeInsets.symmetric(horizontal: V3Space.md),
            alignment: Alignment.center,
            decoration: CoveShape.decoration(
              V3Radius.monthPill,
              color: V3Colors.paper,
              smoothing: V3Radius.smoothing,
            ),
            child: Text(
              'Edit',
              style: V3Text.pill.copyWith(color: V3Colors.ink),
            ),
          ),
        ),
      ),
    ),
  );
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback? onTap;
  const _DetailRow({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const style = V3Text.secondary;
    return Semantics(
      button: onTap != null,
      label: '$label, $value',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Container(
          // The sheets' detail-row height (52); the frame's rows are 50.
          constraints: const BoxConstraints(
            minHeight: V3Size.rowMinHeight - V3Space.xs,
          ),
          padding: const EdgeInsets.symmetric(vertical: V3Space.sm),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: V3Colors.line)),
          ),
          // The label takes its own width (up to half), so the value and
          // chevron sit at the right edge (486:32418). A loose Flexible label
          // left its unused share empty after the chevron.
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
              if (onTap != null) ...[
                const SizedBox(width: V3Space.sm),
                V3Icons.of(
                  V3IconKey.chevronRight,
                  size: V3Size.addHeaderChevron,
                  color: V3Colors.graphite,
                  excludeFromSemantics: true,
                ),
              ],
            ],
          ),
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
