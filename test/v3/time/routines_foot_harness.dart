import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';

/// Today in the fixtures (Wed 21 Oct 2026) at [hour]:[minute].
DateTime routinesFootNow(int hour, [int minute = 0]) =>
    DateTime(2026, 10, 21, hour, minute);

/// The fixture's routines with today's ticks replaced by [done] (ids).
V3TimeSources routinesFootSources({Set<String>? done}) {
  final s = V3TimeFixture.today().toSources();
  final ticks = done == null
      ? s.ticks
      : [
          for (final id in done)
            LocalRoutineTick(
              homeId: s.routineEvents.first.homeId,
              routineEventId: id,
              date: '2026-10-21',
              memberId: V3TimeFixture.youId,
              doneAt: DateTime(2026, 10, 21, 6),
            ),
        ];
  return V3TimeSources(
    plans: s.plans,
    routines: s.routines,
    routineEvents: s.routineEvents,
    ticks: ticks,
    skips: s.skips,
    ownerOverrides: s.ownerOverrides,
    habits: s.habits,
    checkins: s.checkins,
    restDays: s.restDays,
  );
}

/// Every routine id that runs on the fixture's today (Together).
const List<String> kRoutinesToday = [
  're_coffee',
  're_breakfast',
  're_plants',
  're_pets_dinner',
  're_walk',
  're_lights_out',
];

/// [n] every-day routines, one an hour from 6 AM, none done.
V3TimeSources manyRoutinesSources(int n) {
  final s = V3TimeFixture.today().toSources();
  final base = s.routineEvents.firstWhere((e) => e.id == 're_coffee');
  final parent = s.routines.firstWhere((r) => r.id == base.routineId);
  return V3TimeSources(
    plans: s.plans,
    routines: [for (var i = 0; i < n; i++) parent.copyWith(id: 'r_many_$i')],
    routineEvents: [
      for (var i = 0; i < n; i++)
        base.copyWith(
          id: 're_many_$i',
          routineId: 'r_many_$i',
          title: 'Job ${i + 1}',
          startMinutes: (6 + i) * 60,
          endMinutes: (6 + i) * 60 + 15,
        ),
    ],
    habits: s.habits,
    checkins: s.checkins,
    restDays: s.restDays,
  );
}
