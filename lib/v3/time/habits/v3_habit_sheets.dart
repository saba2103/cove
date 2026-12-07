import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';

import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../habit_maths.dart' show kRestDaysPerMonth;
import '../time_occurrences.dart';
import 'habits_data.dart';

// The small Habits screens with no frame (`V3.7k`): Pause for a few days,
// the Stop confirm, and the "One miss is fine" page. Plain, from the V3.2c
// sheet pattern and rule 6.

/// "Paused till Fri 23 Oct. The streak waits" (prototype `habPause`).
/// [until] is the day it counts again, so the last paused day is the one
/// before.
String habitPausedLine(DateTime until) =>
    'Paused till ${formatDayMonth(addDays(until, -1))}';

/// Pause for a few days: a number of days or a date. Returns the civil date
/// the habit counts again.
// NO-FRAME: "Pause for a few days" sheet (prototype has only a toast).
class V3HabitPauseSheet extends StatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey<String>(
    'v3_habit_pause_sheet',
  );
  static const ValueKey<String> pauseKey = ValueKey<String>(
    'v3_habit_pause_confirm',
  );
  static const ValueKey<String> pickDateKey = ValueKey<String>(
    'v3_habit_pause_pick_date',
  );
  static ValueKey<String> daysKey(int n) =>
      ValueKey<String>('v3_habit_pause_days_$n');

  /// The day choices.
  static const List<int> choices = [1, 3, 7, 14];

  final DateTime today;
  const V3HabitPauseSheet({super.key, required this.today});

  static Future<DateTime?> show(BuildContext context, DateTime today) =>
      V3Sheet.show<DateTime>(
        context: context,
        barrierLabel: 'Close',
        builder: (_) => V3HabitPauseSheet(today: today),
      );

  @override
  State<V3HabitPauseSheet> createState() => _V3HabitPauseSheetState();
}

class _V3HabitPauseSheetState extends State<V3HabitPauseSheet> {
  int? _days = 3;
  DateTime? _picked;

  DateTime get _until =>
      _picked != null ? addDays(_picked!, 1) : addDays(widget.today, _days!);

  String _label(int n) => switch (n) {
    1 => '1 day',
    7 => '1 week',
    14 => '2 weeks',
    _ => '$n days',
  };

  Future<void> _pickDate() async {
    final first = widget.today;
    final picked = await showDatePicker(
      context: context,
      initialDate: _picked ?? addDays(first, 2),
      firstDate: first,
      lastDate: addDays(first, 90),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _picked = civilDate(picked);
      _days = null;
    });
  }

  @override
  Widget build(BuildContext context) => V3Sheet(
    key: V3HabitPauseSheet.sheetKey,
    title: 'Pause for a few days',
    onDismiss: () => Navigator.of(context).pop(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: V3Space.sm,
          children: [
            for (final n in V3HabitPauseSheet.choices)
              V3Chip(
                key: V3HabitPauseSheet.daysKey(n),
                label: _label(n),
                monoFigures: true,
                selected: _days == n,
                onSelected: (_) => setState(() {
                  _days = n;
                  _picked = null;
                }),
              ),
            V3Chip(
              key: V3HabitPauseSheet.pickDateKey,
              label: _picked == null ? 'Pick a date' : formatDayMonth(_picked!),
              monoFigures: true,
              selected: _picked != null,
              onSelected: (_) => _pickDate(),
            ),
          ],
        ),
        const SizedBox(height: V3Space.md),
        Text(
          '${habitPausedLine(_until)}. The streak waits.',
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.pageMargin),
        V3Button.primary(
          key: V3HabitPauseSheet.pauseKey,
          label: 'Pause',
          expand: true,
          onPressed: () => Navigator.of(context).pop(_until),
        ),
      ],
    ),
  );
}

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

/// What "One miss is fine" means, in two sentences.
// NO-FRAME: the "One miss is fine" page (a missing frame; the rule from
// 03-rules-and-maths.md "Rest days").
class V3RestDaysPage extends StatelessWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_rest_days_page');
  static const String routeName = '/v3/time/habits/rest-days';

  const V3RestDaysPage({super.key});

  static Future<void> push(BuildContext context) =>
      Navigator.of(context).push<void>(
        CupertinoPageRoute<void>(
          settings: const RouteSettings(name: routeName),
          builder: (_) => const V3RestDaysPage(),
        ),
      );

  static const String body =
      'Each of you has $kRestDaysPerMonth rest days a month, and Cove uses '
      'one on its own when a day is missed. The streak stays, and with none '
      'left it starts again.';

  @override
  Widget build(BuildContext context) => V3Scaffold(
    key: pageKey,
    hasBottomNav: false,
    topPadding: V3Scaffold.topPaddingFor(context),
    headerGap: V3Space.md,
    header: V3PageHeader(
      title: 'One miss is fine',
      onBack: () => Navigator.of(context).maybePop(),
    ),
    body: Text(
      body,
      style: V3Text.secondary.copyWith(color: V3Colors.graphite),
    ),
  );
}
