import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';

import 'day_went_harness.dart';

// The week gone (12 to 18 Oct 2026) and the week ahead (26 Oct to 1 Nov)
// for V3.17d (entries 54 and 76). The fixture's today is Wed 21 Oct, 6:30
// PM. Placeholder names and times: the habits and routines of
// [kWentHabits] and [kWentRoutines] every day, three plans in each week.

const String _you = V3TimeFixture.youId;
const String _ancy = V3TimeFixture.ancyId;
const String _home = V3TimeFixture.homeId;

/// Mon 12 Oct and Mon 26 Oct.
final DateTime kWeekGone = DateTime(2026, 10, 12);
final DateTime kWeekAhead = DateTime(2026, 10, 26);

/// In the week gone Gym slipped on these days and Dinner was not ticked on
/// the last one.
const List<int> kGymSlipped = [13, 15, 17];
const int kDinnerMissed = 16;

String _iso(int day) => '2026-10-${day.toString().padLeft(2, '0')}';

List<LocalCalendarEvent> weekPlans() => [
  // The week gone.
  wentPlan(
    'p_vet',
    'Vet for Cabo',
    DateTime(2026, 10, 12, 10),
    DateTime(2026, 10, 12, 11),
    owner: _you,
  ),
  wentPlan(
    'p_team',
    'Team dinner',
    DateTime(2026, 10, 15, 20),
    DateTime(2026, 10, 15, 22),
    owner: _ancy,
  ),
  wentPlan(
    'p_groceries',
    'Groceries together',
    DateTime(2026, 10, 17, 11),
    DateTime(2026, 10, 17, 12),
  ),
  // The week ahead.
  wentPlan(
    'p_movie',
    'Movie night',
    DateTime(2026, 10, 27, 20),
    DateTime(2026, 10, 27, 22, 30),
  ),
  wentPlan(
    'p_riya',
    'Dinner at Riya’s',
    DateTime(2026, 10, 30, 17),
    DateTime(2026, 10, 30, 22, 30),
  ),
  wentPlan(
    'p_amma',
    'Amma’s birthday lunch',
    DateTime(2026, 11, 1, 13),
    DateTime(2026, 11, 1, 15),
  ),
];

/// Every habit kept and every routine ticked in the week gone, but for
/// [kGymSlipped] and [kDinnerMissed].
V3TimeSources weekSources({bool withPlans = true}) {
  final base = wentSources(plans: withPlans ? weekPlans() : const []);
  final days = [for (var d = 12; d <= 18; d++) d];
  return V3TimeSources(
    plans: base.plans,
    routines: base.routines,
    routineEvents: base.routineEvents,
    habits: base.habits,
    ticks: [
      for (final d in days)
        for (final r in kWentRoutines)
          if (!(r.$1 == 're_dinner' && d == kDinnerMissed))
            LocalRoutineTick(
              homeId: _home,
              routineEventId: r.$1,
              date: _iso(d),
              memberId: r.$4 == 'both' ? _you : r.$4,
              doneAt: DateTime(2026, 10, d, 23),
            ),
    ],
    checkins: [
      for (final d in days)
        for (final h in kWentHabits)
          if (!(h.$1 == 'h_gym' && kGymSlipped.contains(d)))
            LocalHabitCheckin(
              id: '${h.$1}-${_iso(d)}-${h.$4}',
              homeId: _home,
              habitId: h.$1,
              checkinDate: _iso(d),
              memberId: h.$4,
              createdAt: DateTime(2026, 10, d, 22),
            ),
    ],
  );
}
