import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shape/cove_shape.dart';

import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../habit_maths.dart' show kRestDaysPerMonth;
import '../sheets/v3_plan_sheet.dart' show timeSheetNow;
import '../time_occurrences.dart';
import '../time_page_providers.dart';
import 'habit_marks.dart' show V3HabitMonoText;
import 'habits_data.dart';

// The small Habits screens (`V3.7k`): the Stop confirm (Pause moved to the
// Pause picker in V3.14i), and the "One miss is fine" page (692:42460,
// V3.17g).

/// "Paused till Fri 23 Oct. The streak waits" (prototype `habPause`).
/// [until] is the day it counts again, so the last paused day is the one
/// before.
String habitPausedLine(DateTime until) =>
    'Paused till ${formatDayMonth(addDays(until, -1))}';

/// "Stop this habit" asks once (rule 6), as a centred pop-up (change 49,
/// V3.14a): the habit's name, the streak that ends, and where it goes.
class V3StopHabitConfirmSheet extends StatelessWidget {
  static const ValueKey<String> confirmKey = ValueKey<String>(
    'v3_stop_habit_confirm',
  );
  static const ValueKey<String> keepKey = ValueKey<String>(
    'v3_stop_habit_keep',
  );

  final String habitName;

  /// The current streak (days, or weeks for a week habit).
  final int streak;
  final bool isWeek;
  final VoidCallback onConfirm;
  final VoidCallback onKeep;
  const V3StopHabitConfirmSheet({
    super.key,
    required this.habitName,
    this.streak = 0,
    this.isWeek = false,
    required this.onConfirm,
    required this.onKeep,
  });

  /// "The 23-day streak ends. It moves to Stopped habits, and you can start
  /// it again."; the second sentence alone with no streak.
  static String lineFor(int streak, {bool isWeek = false}) {
    const rest = 'It moves to Stopped habits, and you can start it again.';
    if (streak <= 0) return rest;
    return 'The $streak-${isWeek ? 'week' : 'day'} streak ends. $rest';
  }

  static Future<bool> show(
    BuildContext context, {
    required String habitName,
    int streak = 0,
    bool isWeek = false,
  }) async {
    final r = await V3Popup.show<bool>(
      context: context,
      barrierLabel: 'Keep it',
      builder: (ctx) => V3StopHabitConfirmSheet(
        habitName: habitName,
        streak: streak,
        isWeek: isWeek,
        onConfirm: () => Navigator.of(ctx).pop(true),
        onKeep: () => Navigator.of(ctx).pop(false),
      ),
    );
    return r == true;
  }

  @override
  Widget build(BuildContext context) => V3ConfirmPopup(
    question: 'Stop this habit?',
    title: habitName,
    line: lineFor(streak, isWeek: isWeek),
    yesLabel: 'Stop habit',
    noLabel: 'Keep it',
    yesKey: confirmKey,
    noKey: keepKey,
    onYes: onConfirm,
    onNo: onKeep,
  );
}

/// The kept tint of the rest-days month (prototype `.dv-cd.kept`: savings
/// ramp 5 at .55 over the page).
const double kRestDaysKeptOpacity = 0.55;

/// "One miss is fine" (692:42460, change 54): the page behind the Rest days
/// row. What a rest day does, this month with the kept days green, the rest
/// days hatched and today ringed, the Used list and what is left.
class V3RestDaysPage extends ConsumerWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_rest_days_page');
  static const ValueKey<String> gridKey = ValueKey<String>('v3_rest_days_grid');
  static const ValueKey<String> usedKey = ValueKey<String>('v3_rest_days_used');
  static const ValueKey<String> footKey = ValueKey<String>('v3_rest_days_foot');
  static ValueKey<String> dayKey(int day) =>
      ValueKey<String>('v3_rest_days_day_$day');
  static const String routeName = '/v3/time/habits/rest-days';

  /// Whose rest days: the viewer, or the partner in their view (read only).
  final String member;
  const V3RestDaysPage({super.key, required this.member});

  static Future<void> push(BuildContext context, {required String member}) =>
      Navigator.of(context).push<void>(
        CupertinoPageRoute<void>(
          settings: const RouteSettings(name: routeName),
          builder: (_) => V3RestDaysPage(member: member),
        ),
      );

  static const String body =
      'Miss a day and Cove uses a rest day, so the streak stays. Two a month, '
      'and they don’t carry over.';

  /// "9 October, rest day".
  static String dayLabel(RestDaysPageData d, int i) {
    final today = i == d.todayIndex;
    final state = switch (d.cells[i]) {
      RestDayCell.kept => 'done',
      RestDayCell.rest => 'rest day',
      RestDayCell.missed => 'missed',
      RestDayCell.open => null,
    };
    return ['${i + 1} ${d.monthWord}', if (today) 'today', ?state].join(', ');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sources = ref.watch(v3TimeSourcesProvider).value;
    final now = timeSheetNow(ref);
    final today = civilDate(now.zone.toWall(now.instant));
    final d = sources == null
        ? null
        : computeRestDaysPage(sources: sources, member: member, today: today);
    final graphite = V3Text.secondary.copyWith(color: V3Colors.graphite);
    return V3Scaffold(
      key: pageKey,
      hasBottomNav: false,
      topPadding: V3Scaffold.topPaddingFor(context),
      headerGap: V3Space.sm,
      header: V3PageHeader(
        title: 'One miss is fine',
        fitTitle: true,
        subtitleChild: V3HabitMonoText(
          '$kRestDaysPerMonth rest days a month',
          style: V3Text.small.copyWith(color: V3Colors.graphite),
        ),
        onBack: () => Navigator.of(context).maybePop(),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(body, style: graphite),
          if (d != null) ...[
            const SizedBox(height: V3Space.lg),
            V3Section(
              label: d.monthWord,
              trailing: V3HabitMonoText(
                d.usedLine,
                style: V3Text.small.copyWith(color: V3Colors.graphite),
              ),
              strongRule: true,
            ),
            const SizedBox(height: V3Space.sm),
            _RestMonth(data: d),
            const SizedBox(height: V3Space.sheetTopPadding),
            const ExcludeSemantics(child: _RestKey()),
            if (d.used.isNotEmpty) ...[
              const SizedBox(height: V3Space.lg),
              Column(
                key: usedKey,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const V3Section(label: 'Used', strongRule: false),
                  for (var i = 0; i < d.used.length; i++)
                    Container(
                      decoration: i > 0
                          ? const BoxDecoration(
                              border: Border(
                                top: BorderSide(color: V3Colors.line),
                              ),
                            )
                          : null,
                      padding: const EdgeInsets.symmetric(
                        vertical: V3Space.sheetTopPadding,
                      ),
                      child: Semantics(
                        container: true,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            V3HabitMonoText(
                              formatDayMonth(d.used[i].day),
                              style: V3Text.rowTitle.copyWith(
                                color: V3Colors.ink,
                              ),
                            ),
                            const SizedBox(height: V3Space.xs),
                            V3HabitMonoText(d.used[i].line, style: graphite),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: V3Space.gridGap),
            V3HabitMonoText(d.footLine, key: footKey, style: graphite),
          ],
        ],
      ),
    );
  }
}

/// The month: M to S, then a tile per day. Kept is green, a rest day is
/// hatched, today has the burnt ring.
class _RestMonth extends StatelessWidget {
  final RestDaysPageData data;
  const _RestMonth({required this.data});

  static Color get keptFill => Color.alphaBlend(
    V3Colors.savingsRamp5.withValues(alpha: kRestDaysKeptOpacity),
    V3Colors.bg,
  );

  @override
  Widget build(BuildContext context) {
    const gap = V3Space.navPadding;
    final caps = V3Text.small.copyWith(color: V3Colors.graphite);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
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
        const SizedBox(height: V3Space.sm),
        Semantics(
          key: V3RestDaysPage.gridKey,
          container: true,
          explicitChildNodes: true,
          label: '${data.monthWord}. ${data.usedLine}.',
          child: LayoutBuilder(
            builder: (context, c) {
              final tile = (c.maxWidth - 6 * gap) / 7;
              final rows = ((data.leadingBlanks + data.cells.length) / 7)
                  .ceil();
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
                            child: _cell(r * 7 + col - data.leadingBlanks),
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
      ],
    );
  }

  Widget _cell(int i) {
    if (i < 0 || i >= data.cells.length) return const SizedBox.shrink();
    final cell = data.cells[i];
    final today = i == data.todayIndex;
    final number = Text(
      '${i + 1}',
      maxLines: 1,
      style: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.ink,
      ),
    );
    return Semantics(
      label: V3RestDaysPage.dayLabel(data, i),
      excludeSemantics: true,
      child: Container(
        key: V3RestDaysPage.dayKey(i + 1),
        clipBehavior: Clip.antiAlias,
        decoration: ShapeDecoration(
          color: cell == RestDayCell.kept ? keptFill : V3Colors.paper,
          shape: CoveShape.border(
            V3Radius.calendarCell,
            side: today
                ? const BorderSide(
                    color: V3Colors.burnt,
                    width: V3Size.avatarRing,
                  )
                : BorderSide.none,
            smoothing: V3Radius.smoothing,
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (cell == RestDayCell.rest)
              const CustomPaint(painter: _HatchPainter()),
            Center(
              child: FittedBox(fit: BoxFit.scaleDown, child: number),
            ),
          ],
        ),
      ),
    );
  }
}

/// The rest day's hatch: line-coloured stripes at 45 degrees on paper
/// (prototype `.dv-cd.rest`, 2 of every 6).
class _HatchPainter extends CustomPainter {
  static const double _period = 6;
  static const double _stroke = 2;
  const _HatchPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = V3Colors.line
      ..strokeWidth = _stroke;
    for (var x = -size.height; x < size.width; x += _period) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_HatchPainter oldDelegate) => false;
}

/// Kept · Rest day · Today, each with its swatch, so no meaning is colour
/// alone.
class _RestKey extends StatelessWidget {
  const _RestKey();

  @override
  Widget build(BuildContext context) {
    final word = V3Text.small.copyWith(color: V3Colors.graphite);
    Widget swatch({Color? fill, bool hatch = false, bool ring = false}) =>
        Container(
          width: V3Size.legendDot,
          height: V3Size.legendDot,
          clipBehavior: Clip.antiAlias,
          decoration: ShapeDecoration(
            color: fill ?? V3Colors.paper,
            shape: CoveShape.border(
              V3Radius.swatch,
              side: ring
                  ? const BorderSide(
                      color: V3Colors.burnt,
                      width: V3Size.avatarRing,
                    )
                  : BorderSide.none,
              smoothing: V3Radius.smoothing,
            ),
          ),
          child: hatch ? const CustomPaint(painter: _HatchPainter()) : null,
        );
    Widget item(Widget s, String w) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        s,
        const SizedBox(width: V3Space.navPadding),
        Text(w, style: word),
      ],
    );
    return Wrap(
      spacing: V3Space.md,
      runSpacing: V3Space.xs,
      children: [
        item(swatch(fill: _RestMonth.keptFill), 'Done'),
        item(swatch(hatch: true), 'Rest day'),
        item(swatch(ring: true), 'Today'),
      ],
    );
  }
}
