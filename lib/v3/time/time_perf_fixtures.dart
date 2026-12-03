import '../../sync/db/app_database.dart';
import 'time_fixtures.dart';
import 'time_occurrences.dart';
import 'time_page_data.dart';

/// Heavy Time data for the Phase 7 performance benchmarks (`V3.7n` item 6).
///
/// PLACEHOLDER: names and times are made up to load the pages, not copy.
/// "Today" is [V3TimeFixture.now] (Wed 21 Oct 2026, 6:30 PM).
class V3TimePerfFixtures {
  static const String _home = V3TimeFixture.homeId;
  static const String _you = V3TimeFixture.youId;
  static const String _ancy = V3TimeFixture.ancyId;

  /// One-off plans on Wed 21 Oct; with the routines that run that day the
  /// Day page has 30 timed items.
  static const int dayPlans = 24;

  /// One-off plans in the week of Mon 19 to Sun 25 Oct.
  static const int weekPlans = 60;

  /// One-off plans in October 2026.
  static const int monthPlans = 150;

  static String _owner(int i) => switch (i % 3) {
    0 => 'both',
    1 => _you,
    _ => _ancy,
  };

  static LocalCalendarEvent _plan(int i, DateTime start) => LocalCalendarEvent(
    id: 'perf_plan_$i',
    homeId: _home,
    title: 'Plan number $i',
    startTime: start,
    endTime: start.add(const Duration(minutes: 30)),
    isAllDay: false,
    createdAt: DateTime(2026, 9, 1, 9),
    createdBy: _you,
    owner: _owner(i),
  );

  /// 150 one-off plans in October 2026: 24 on Wed 21, 60 in the week of
  /// 19 Oct, the rest over the other days; the fixture's routines; no habits.
  static V3TimeSources calendar() {
    final base = V3TimeFixture.today();
    final plans = <LocalCalendarEvent>[];
    var i = 0;
    // 24 on Wed 21 Oct, every 40 minutes from 6:00.
    for (var k = 0; k < dayPlans; k++) {
      plans.add(
        _plan(i++, DateTime(2026, 10, 21, 6).add(Duration(minutes: 40 * k))),
      );
    }
    // 36 more over the rest of the week (Mon 19, Tue 20, Thu 22 to Sun 25).
    const otherWeekDays = <int>[19, 20, 22, 23, 24, 25];
    for (var k = 0; k < weekPlans - dayPlans; k++) {
      final d = otherWeekDays[k % otherWeekDays.length];
      final slot = k ~/ otherWeekDays.length;
      plans.add(
        _plan(i++, DateTime(2026, 10, d, 7).add(Duration(minutes: 90 * slot))),
      );
    }
    // 90 over the other 24 days of October.
    final rest = <int>[
      for (var d = 1; d <= 31; d++)
        if (d < 19 || d > 25) d,
    ];
    for (var k = 0; k < monthPlans - weekPlans; k++) {
      final d = rest[k % rest.length];
      final slot = k ~/ rest.length;
      plans.add(
        _plan(i++, DateTime(2026, 10, d, 8).add(Duration(minutes: 120 * slot))),
      );
    }
    return V3TimeSources(
      plans: plans,
      routines: base.routines,
      routineEvents: base.routineEvents,
      ticks: base.ticks,
      skips: base.skips,
      ownerOverrides: base.ownerOverrides,
    );
  }

  /// Habits on the Habits page.
  static const int habitCount = 15;

  /// 15 habits (every schedule and "when"), started a year before today, with
  /// a year of check-ins for both of you (about four days in five kept).
  static V3TimeSources habits() {
    final today = DateTime.utc(2026, 10, 21);
    final start = addDays(today, -365);
    const whens = <String>['morning', 'evening', 'night', 'anytime'];
    final habits = <LocalHabit>[];
    final checkins = <LocalHabitCheckin>[];
    for (var h = 0; h < habitCount; h++) {
      final id = 'perf_habit_$h';
      final kind = h % 3;
      final cadence = switch (kind) {
        0 => 'daily',
        1 => 'times_a_week',
        _ => 'custom:1,3,5',
      };
      habits.add(
        LocalHabit(
          id: id,
          homeId: _home,
          name: 'Habit number $h',
          cadence: cadence,
          targetDaysPerWeek: kind == 0 ? 7 : 3,
          isArchived: false,
          createdAt: DateTime(2025, 10, 21, 9),
          // Shared, or yours alone, so all 15 are on your page.
          createdBy: h.isEven || h % 4 == 3 ? _you : _ancy,
          whenKind: whens[h % whens.length],
          withBoth: h % 4 != 3,
          customDaysJson: kind == 2 ? '[1,3,5]' : null,
          startedOn: isoDate(start),
        ),
      );
      for (var d = start; !d.isAfter(today); d = addDays(d, 1)) {
        final n = daysBetween(start, d);
        if (kind == 2 && !const {1, 3, 5}.contains(d.weekday)) continue;
        if (kind == 1 && !const {1, 3, 5, 6}.contains(d.weekday)) continue;
        for (final m in const <String>[_you, _ancy]) {
          // A deterministic miss about one day in five.
          if ((n * 7 + h * 3 + (m == _you ? 0 : 2)) % 5 == 0) continue;
          checkins.add(
            LocalHabitCheckin(
              id: '$id-${isoDate(d)}-$m',
              homeId: _home,
              habitId: id,
              checkinDate: isoDate(d),
              memberId: m,
              createdAt: d,
            ),
          );
        }
      }
    }
    return V3TimeSources(habits: habits, checkins: checkins);
  }
}
