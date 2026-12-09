import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';

// A past day (Mon 19 Oct 2026) and a later day (Sat 24 Oct) as small, known
// households for V3.17c (entry 54). Placeholder names and times.

const String _you = V3TimeFixture.youId;
const String _ancy = V3TimeFixture.ancyId;
const String _home = V3TimeFixture.homeId;
final DateTime _created = DateTime(2026, 9, 1, 9);

/// Mon 19 Oct, two days before the fixture's today.
final DateTime kPastDay = DateTime(2026, 10, 19);

/// Sat 24 Oct, three days after.
final DateTime kLaterDay = DateTime(2026, 10, 24);

LocalCalendarEvent wentPlan(
  String id,
  String title,
  DateTime start,
  DateTime end, {
  String owner = 'both',
}) => LocalCalendarEvent(
  id: id,
  homeId: _home,
  title: title,
  startTime: start,
  endTime: end,
  isAllDay: false,
  createdAt: _created,
  createdBy: _you,
  owner: owner,
);

LocalHabit _habit(String id, String name, int minute, String by) => LocalHabit(
  id: id,
  homeId: _home,
  name: name,
  cadence:
      'daily@${(minute ~/ 60).toString().padLeft(2, '0')}:'
      '${(minute % 60).toString().padLeft(2, '0')}',
  targetDaysPerWeek: 7,
  isArchived: false,
  createdAt: _created,
  createdBy: by,
  whenKind: 'morning',
  whenMinutes: minute,
  startedOn: '2026-09-01',
);

/// What each habit is: id, name, minute, owner.
const List<(String, String, int, String)> kWentHabits = [
  ('h_walk', 'Morning walk', 7 * 60, _you),
  ('h_stretch', 'Stretch', 7 * 60 + 30, _you),
  ('h_gym', 'Gym', 18 * 60, _you),
  ('h_read', 'Read before bed', 21 * 60 + 30, _you),
  ('h_yoga', 'Yoga', 6 * 60 + 30, _ancy),
];

/// What each routine is: id, title, start minute, owner.
const List<(String, String, int, String)> kWentRoutines = [
  ('re_coffee', 'Coffee together', 6 * 60, 'both'),
  ('re_breakfast', "Lyla and Cabo's breakfast", 7 * 60 + 45, _ancy),
  ('re_dinner', 'Dinner', 20 * 60, 'both'),
  ('re_lights_out', 'Lights out', 22 * 60 + 30, 'both'),
];

/// A household with [kWentHabits] and [kWentRoutines] every day, [plans], and
/// the habits in [kept] and the routines in [ticked] done on [kPastDay].
V3TimeSources wentSources({
  Set<String> kept = const {},
  Set<String> ticked = const {},
  List<LocalCalendarEvent>? plans,
}) {
  final day = '2026-10-19';
  return V3TimeSources(
    plans:
        plans ??
        [
          wentPlan(
            'p_plumber',
            'Plumber visit',
            DateTime(2026, 10, 19, 12),
            DateTime(2026, 10, 19, 13),
            owner: _you,
          ),
        ],
    routines: [
      for (final r in kWentRoutines)
        LocalRoutine(
          id: 'r_${r.$1}',
          homeId: _home,
          name: r.$2,
          daysJson: '[1,2,3,4,5,6,7]',
          createdAt: _created,
        ),
    ],
    routineEvents: [
      for (final r in kWentRoutines)
        LocalRoutineEvent(
          id: r.$1,
          routineId: 'r_${r.$1}',
          homeId: _home,
          title: r.$2,
          startMinutes: r.$3,
          endMinutes: r.$3 + 30,
          createdAt: _created,
          owner: r.$4,
          frequency: 'daily',
          showOnCalendar: true,
          isActive: true,
        ),
    ],
    ticks: [
      for (final r in kWentRoutines)
        if (ticked.contains(r.$1))
          LocalRoutineTick(
            homeId: _home,
            routineEventId: r.$1,
            date: day,
            memberId: r.$4 == 'both' ? _you : r.$4,
            doneAt: DateTime(2026, 10, 19, 23),
          ),
    ],
    habits: [for (final h in kWentHabits) _habit(h.$1, h.$2, h.$3, h.$4)],
    checkins: [
      for (final h in kWentHabits)
        if (kept.contains(h.$1))
          LocalHabitCheckin(
            id: '${h.$1}-$day-${h.$4}',
            homeId: _home,
            habitId: h.$1,
            checkinDate: day,
            memberId: h.$4,
            createdAt: DateTime(2026, 10, 19, 22),
          ),
    ],
  );
}

/// Every habit and routine done.
Set<String> get allHabits => {for (final h in kWentHabits) h.$1};
Set<String> get allRoutines => {for (final r in kWentRoutines) r.$1};

/// The frame's day: everything done but Gym.
V3TimeSources wentFrameSources() =>
    wentSources(kept: allHabits.difference({'h_gym'}), ticked: allRoutines);
