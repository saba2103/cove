import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';

import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../habit_maths.dart' show kRestDaysPerMonth;
import '../time_occurrences.dart';
import 'habits_data.dart';

// The small Habits screens with no frame (`V3.7k`): the Stop confirm (Pause
// moved to the Pause picker in V3.14i), and the "One miss is fine" page. Plain, from the V3.2c
// sheet pattern and rule 6.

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
