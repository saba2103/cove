import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';

import '../../features/calendar/calendar_screen.dart';
import '../../features/habits/habits_screen.dart';
import '../../features/routines/routine_screen.dart';
import '../savings/v3_saving_detail_widgets.dart' show V3SavingBackButton;
import '../theme/v3_tokens.dart';

/// Holds a v2 Time screen inside a plain v3 page with a back button, until its
/// v3 page lands (Calendar V3.7d, Routines V3.7i, Habits V3.7k).
class V3TimeStubPage extends StatelessWidget {
  static const String calendarRoute = '/v3/time/calendar';
  static const String routinesRoute = '/v3/time/routines';
  static const String habitsRoute = '/v3/time/habits';

  static const ValueKey<String> backKey = ValueKey<String>('v3_time_stub_back');

  /// Matches the shell's legacy frame for v2 screens.
  static const double _kLegacyMaxWidth = 540.0;

  final Widget child;

  const V3TimeStubPage({super.key, required this.child});

  static Future<void> _push(BuildContext context, String name, Widget child) =>
      Navigator.of(context).push<void>(
        CupertinoPageRoute<void>(
          settings: RouteSettings(name: name),
          builder: (_) => V3TimeStubPage(child: child),
        ),
      );

  static Future<void> pushCalendar(
    BuildContext context, {
    DateTime? selectedDate,
    ValueChanged<DateTime>? onSelectedDateChanged,
  }) => _push(
    context,
    calendarRoute,
    CalendarScreen(
      initialSelectedDate: selectedDate,
      onSelectedDateChanged: onSelectedDateChanged,
    ),
  );

  static Future<void> pushRoutines(BuildContext context) =>
      _push(context, routinesRoute, const RoutineScreen());

  static Future<void> pushHabits(BuildContext context) =>
      _push(context, habitsRoute, const HabitsScreen());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: V3Colors.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: V3Space.pageMargin,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: V3SavingBackButton(
                  key: backKey,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
              ),
            ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: _kLegacyMaxWidth),
                  child: child,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
