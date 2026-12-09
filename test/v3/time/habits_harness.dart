import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/time/habits/habit_form_data.dart';
import 'package:cove/v3/time/habits/habit_writer.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import 'time_page_harness.dart';

const String kYou = V3TimeFixture.youId;
const String kAncy = V3TimeFixture.ancyId;

/// Records what the Habits pages wrote.
class FakeHabitWriter implements V3HabitWriter {
  final List<String> keeps = [];
  final List<({String id, DateTime? until})> pauses = [];
  final List<({String id, bool stopped})> stops = [];
  final List<({String id, String? startedOn, DateTime? stoppedAt})> runs = [];
  final List<({HabitFormDraft draft, String? wasId, DateTime startOn})> saves =
      [];

  @override
  Future<void> keep(
    LocalHabit habit,
    DateTime date, {
    required bool kept,
  }) async => keeps.add('${habit.id}|${isoDate(date)}|$kept');

  @override
  Future<void> pause(LocalHabit habit, DateTime? until) async =>
      pauses.add((id: habit.id, until: until));

  @override
  Future<void> stop(LocalHabit habit, {required bool stopped}) async =>
      stops.add((id: habit.id, stopped: stopped));

  @override
  Future<void> setRun(
    LocalHabit habit, {
    required String? startedOn,
    required DateTime? stoppedAt,
  }) async =>
      runs.add((id: habit.id, startedOn: startedOn, stoppedAt: stoppedAt));

  @override
  Future<String> save(
    HabitFormDraft draft, {
    LocalHabit? was,
    required DateTime startOn,
  }) async {
    saves.add((draft: draft, wasId: was?.id, startOn: startOn));
    return was?.id ?? 'h_new';
  }
}

LocalHabit habitRow(
  String id,
  String name, {
  String cadence = 'daily',
  int target = 7,
  String? whenKind,
  int? whenMinutes,
  int? reminder,
  bool withBoth = false,
  String? customDaysJson,
  String createdBy = kYou,
  required String startedOn,
  String? pausedUntil,
  DateTime? stoppedAt,
}) => LocalHabit(
  id: id,
  homeId: V3TimeFixture.homeId,
  name: name,
  cadence: cadence,
  targetDaysPerWeek: target,
  isArchived: false,
  createdAt: DateTime.utc(2026, 6, 1, 9),
  createdBy: createdBy,
  whenKind: whenKind,
  whenMinutes: whenMinutes,
  reminderMinutes: reminder,
  withBoth: withBoth,
  customDaysJson: customDaysJson,
  startedOn: startedOn,
  pausedUntil: pausedUntil,
  stoppedAt: stoppedAt,
);

LocalHabitCheckin checkin(String habitId, DateTime day, String member) =>
    LocalHabitCheckin(
      id: '$habitId-${isoDate(day)}-$member',
      homeId: V3TimeFixture.homeId,
      habitId: habitId,
      checkinDate: isoDate(day),
      memberId: member,
      createdAt: day,
    );

Iterable<DateTime> _days(DateTime from, DateTime to) sync* {
  for (var d = from; !d.isAfter(to); d = addDays(d, 1)) {
    yield d;
  }
}

DateTime _d(int m, int day) => DateTime.utc(2026, m, day);

/// The Habits frames (486:32157, 486:32418, 486:32590) on Wed 21 Oct 2026.
/// PLACEHOLDER figures, shaped so the maths gives the frames' numbers where
/// a rule makes them (decision 11).
class HabitsFixture {
  static final DateTime today = _d(10, 21);

  static List<LocalHabit> habits({bool withAncyOwn = true}) => [
    habitRow(
      'h_walk',
      'Morning walk',
      cadence: 'daily@07:00',
      whenKind: 'morning',
      whenMinutes: 7 * 60,
      reminder: 0,
      withBoth: true,
      startedOn: '2026-08-18',
    ),
    habitRow(
      'h_gym',
      'Gym',
      cadence: 'times_a_week',
      target: 3,
      whenKind: 'evening',
      startedOn: '2026-06-01',
    ),
    habitRow(
      'h_cook',
      'Cook at home',
      cadence: 'times_a_week',
      target: 5,
      whenKind: 'evening',
      withBoth: true,
      startedOn: '2026-08-03',
    ),
    habitRow(
      'h_read',
      'Read before bed',
      cadence: 'daily@22:00',
      whenKind: 'night',
      whenMinutes: 22 * 60,
      withBoth: true,
      startedOn: '2026-10-04',
    ),
    if (withAncyOwn)
      habitRow(
        'h_yoga',
        'Yoga',
        whenKind: 'anytime',
        createdBy: kAncy,
        startedOn: '2026-10-01',
      ),
  ];

  static List<LocalHabitCheckin> checkins() {
    final out = <LocalHabitCheckin>[];
    // Morning walk: from Tue 18 Aug, misses on 20 to 22 Aug, 3, 25 and
    // 28 Sep. 59 of 66 kept; 23 in a row since Tue 29 Sep; 25 Sep is the
    // rest day in the 30-day strip.
    final walkMiss = {
      _d(8, 20),
      _d(8, 21),
      _d(8, 22),
      _d(9, 3),
      _d(9, 25),
      _d(9, 28),
    };
    for (final d in _days(_d(8, 18), today)) {
      if (!walkMiss.contains(d)) out.add(checkin('h_walk', d, kYou));
    }
    // Ancy walks 18 of the 21 October days.
    final ancyMiss = {_d(10, 6), _d(10, 12), _d(10, 15)};
    for (final d in _days(_d(10, 1), today)) {
      if (!ancyMiss.contains(d)) out.add(checkin('h_walk', d, kAncy));
    }
    // Gym: Mon, Wed, Fri from 1 Jun; the week of 22 Jun missed (best 9),
    // one session in the week of 31 Aug (the burnt bar), Mon and Tue this
    // week ("1 more by Sun").
    for (
      var monday = _d(6, 1);
      monday.isBefore(_d(10, 19));
      monday = addDays(monday, 7)
    ) {
      if (monday == _d(6, 22)) continue;
      final days = monday == _d(8, 31) ? [0] : [0, 2, 4];
      for (final i in days) {
        out.add(checkin('h_gym', addDays(monday, i), kYou));
      }
    }
    out
      ..add(checkin('h_gym', _d(10, 19), kYou))
      ..add(checkin('h_gym', _d(10, 20), kYou));
    // Cook at home: five weekdays a week from 3 Aug, but the week of 14 Sep
    // missed (4 in a row); this week Mon and Tue, for both of you.
    for (
      var monday = _d(8, 3);
      monday.isBefore(_d(10, 19));
      monday = addDays(monday, 7)
    ) {
      if (monday == _d(9, 14)) continue;
      for (var i = 0; i < 5; i++) {
        out
          ..add(checkin('h_cook', addDays(monday, i), kYou))
          ..add(checkin('h_cook', addDays(monday, i), kAncy));
      }
    }
    for (final d in [_d(10, 19), _d(10, 20)]) {
      out
        ..add(checkin('h_cook', d, kYou))
        ..add(checkin('h_cook', d, kAncy));
    }
    // Read before bed: from 4 Oct, every night so far (17), not yet today.
    for (final d in _days(_d(10, 4), _d(10, 20))) {
      out
        ..add(checkin('h_read', d, kYou))
        ..add(checkin('h_read', d, kAncy));
    }
    // Ancy's own habit, kept today.
    for (final d in _days(_d(10, 1), today)) {
      out.add(checkin('h_yoga', d, kAncy));
    }
    // An acknowledgement row is never a keep.
    out.add(
      LocalHabitCheckin(
        id: 'h_walk-2026-10-21-$kYou-ack-$kAncy',
        homeId: V3TimeFixture.homeId,
        habitId: 'h_walk',
        checkinDate: '2026-10-21',
        memberId: 'ack:$kAncy',
        createdAt: today,
      ),
    );
    return out;
  }

  static V3TimeSources sources({
    List<LocalHabit>? habits,
    List<LocalHabitCheckin>? checkins,
    List<LocalHabitRestDay> restDays = const [],
  }) => V3TimeSources(
    habits: habits ?? HabitsFixture.habits(),
    checkins: checkins ?? HabitsFixture.checkins(),
    restDays: restDays,
  );
}

List<Override> habitsOverrides({
  V3TimeSources? sources,
  FakeHabitWriter? writer,
  DateTime? now,
}) => [
  ...timePageOverrides(
    sources: AsyncValue.data(sources ?? HabitsFixture.sources()),
    now: now,
  ),
  v3HabitWriterProvider.overrideWithValue(writer ?? FakeHabitWriter()),
];

// V3.17g fixtures: the rest-days month and a stopped habit.

/// Morning walk and Gym every day from 1 Oct, all kept up to yesterday
/// except Gym on [missed] (days of October).
V3TimeSources restSources({
  Set<int> missed = const {},
  bool keptToday = false,
}) {
  final checkins = <LocalHabitCheckin>[];
  for (var day = 1; day <= (keptToday ? 21 : 20); day++) {
    final d = DateTime.utc(2026, 10, day);
    checkins.add(checkin('h_walk', d, kYou));
    if (!missed.contains(day)) checkins.add(checkin('h_gym', d, kYou));
  }
  return V3TimeSources(
    habits: [
      habitRow('h_walk', 'Morning walk', startedOn: '2026-10-01'),
      habitRow('h_gym', 'Gym', startedOn: '2026-10-01'),
    ],
    checkins: checkins,
  );
}

/// Habits with Stretch stopped on 2 Oct after a 41-day run.
V3TimeSources stoppedSources() {
  final base = HabitsFixture.sources();
  final checkins = <LocalHabitCheckin>[
    ...base.checkins.where((c) => c.habitId != 'h_old'),
    for (
      var d = DateTime.utc(2026, 8, 22);
      d.isBefore(DateTime.utc(2026, 10, 2));
      d = addDays(d, 1)
    )
      checkin('h_old', d, kYou),
  ];
  return V3TimeSources(
    habits: [
      ...base.habits,
      habitRow(
        'h_old',
        'Stretch',
        startedOn: '2026-08-22',
        stoppedAt: DateTime.utc(2026, 10, 2, 6),
      ),
    ],
    checkins: checkins,
  );
}
