// V3.17j item 5: the figure dump shared by 3.1.0-alpha.7 (bcc42f68) and
// HEAD.
//
// This file must compile at both commits: it reads only providers and fields
// that exist with the same name at bcc42f68. It is copied unchanged into a
// worktree of bcc42f68 to write `test/v3/fixtures/phase17_figures_alpha7.json`
// and read at HEAD by `test/v3/v3_phase17_release_data_test.dart`.
//
// The data: Phase 16's realistic v22 phone (Phase 12's plus skipped months)
// plus what Phase 17 reads and the v22 schema already holds at alpha.7 (raw
// v22 columns only): plans (one waiting for Ancy's yes, a move ask and a
// hand-over ask from Ancy, two of your own plans at the same time, a big
// day, an all-day plan), routines with ticks, habits with rest days, a habit
// kept with both, one of Ancy's own, and a stopped habit.
//
// The figures: everything Home shows about Time, on Saba's phone and on
// Ancy's, at [p17Clocks]: Next plan, Habit, Big days, Routines and Free
// together widgets, the ask cards and today's clash card (Home's top card),
// the headline with its busy spans and habit counts, and the old Time page
// data the Routines widget still reads.
import 'dart:io';

import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/v3_home_time_widgets_data.dart';
import 'package:cove/v3/time/asks/ask_providers.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import 'phase12_figures.dart';
import 'phase16_figures.dart';

Future<void> _settle() async {
  for (var i = 0; i < 12; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 15));
  }
}

int _sec(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;
String _mm(int m) => m.toString().padLeft(2, '0');
String _iso(DateTime d) => '${d.year}-${_mm(d.month)}-${_mm(d.day)}';

/// The clocks the Time figures are read at (home wall time, device zone):
/// a Saturday morning, the evening of the hand-over, a weekday lunch, the
/// night of two plans at once, a Sunday night and the first Monday of 2027.
final List<DateTime> p17Clocks = <DateTime>[
  DateTime(2026, 12, 5, 8),
  DateTime(2026, 12, 9, 18, 30),
  DateTime(2026, 12, 10, 12),
  DateTime(2026, 12, 10, 19, 45),
  DateTime(2026, 12, 13, 21),
  DateTime(2027, 1, 4, 7),
];

/// The Phase 17 rows, written straight into a v22 file (no migration runs).
Future<void> seedPhase17Extras(AppDatabase db) async {
  Future<void> ins(String table, Map<String, Object?> row) =>
      db.customStatement(
        'INSERT INTO "$table" (${row.keys.map((k) => '"$k"').join(', ')}) '
        'VALUES (${List.filled(row.length, '?').join(', ')})',
        row.values.toList(),
      );
  final made = _sec(DateTime(2026, 11, 1, 9));

  // Plans.
  Future<void> plan(
    String id,
    String title,
    DateTime start,
    DateTime end,
    String owner, {
    String by = p12Saba,
    bool allDay = false,
    bool bigDay = false,
    String? recurrence,
  }) => ins('local_calendar_events', {
    'id': id,
    'home_id': p12Home,
    'title': title,
    'start_time': _sec(start),
    'end_time': _sec(end),
    'is_all_day': allDay ? 1 : 0,
    'created_at': made,
    'created_by': by,
    'recurrence': recurrence,
    'owner': owner,
    'is_big_day': bigDay ? 1 : 0,
  });
  // Your own plan Ancy asks you to move to Saturday.
  await plan(
    'p17_movie',
    'Movie night',
    DateTime(2026, 12, 11, 20),
    DateTime(2026, 12, 11, 22),
    p12Saba,
  );
  // Ask Ancy first: saved as your own, waiting for her yes.
  await plan(
    'p17_waiting',
    'Dinner at Toit',
    DateTime(2026, 12, 12, 19, 30),
    DateTime(2026, 12, 12, 21, 30),
    p12Saba,
  );
  // Ancy's lunch, and two of your own plans at 8 PM (your own clash).
  await plan(
    'p17_lunch',
    'Lunch with Meera',
    DateTime(2026, 12, 10, 13),
    DateTime(2026, 12, 10, 14),
    p12Ancy,
    by: p12Ancy,
  );
  await plan(
    'p17_call',
    'Call with Amma',
    DateTime(2026, 12, 10, 20),
    DateTime(2026, 12, 10, 21),
    p12Saba,
  );
  await plan(
    'p17_class',
    'Pottery class',
    DateTime(2026, 12, 10, 20),
    DateTime(2026, 12, 10, 21, 30),
    p12Saba,
  );
  // A shared morning, an all-day trip and a yearly big day.
  await plan(
    'p17_market',
    'Farmers market',
    DateTime(2026, 12, 13, 9),
    DateTime(2026, 12, 13, 11),
    'both',
  );
  await plan(
    'p17_trip',
    'Nandi Hills',
    DateTime(2026, 12, 19),
    DateTime(2026, 12, 20),
    'both',
    allDay: true,
  );
  await plan(
    'p17_bday',
    'Ancy’s birthday',
    DateTime(2026, 12, 24),
    DateTime(2026, 12, 25),
    'both',
    allDay: true,
    bigDay: true,
    recurrence: 'yearly',
  );
  await plan(
    'p17_new_year',
    'New year walk',
    DateTime(2027, 1, 4, 7, 30),
    DateTime(2027, 1, 4, 8, 30),
    'both',
  );

  // Routines: the dogs' dinner every day (both), recycling on Wednesdays
  // (you), plants on the 10th (Ancy).
  Future<void> routine(
    String id,
    String title,
    String days,
    String freq,
    int start,
    int end,
    String owner, {
    int? dayOfMonth,
  }) async {
    await ins('local_routines', {
      'id': 'r_$id',
      'home_id': p12Home,
      'name': title,
      'days_json': days,
      'created_at': made,
    });
    await ins('local_routine_events', {
      'id': 'ev_$id',
      'routine_id': 'r_$id',
      'home_id': p12Home,
      'title': title,
      'start_minutes': start,
      'end_minutes': end,
      'created_at': made,
      'owner': owner,
      'frequency': freq,
      'day_of_month': dayOfMonth,
      'is_active': 1,
      'show_on_calendar': 1,
    });
  }

  await routine(
    'p17_dogs',
    'Lyla and Cabo’s dinner',
    '[1,2,3,4,5,6,7]',
    'daily',
    18 * 60 + 35,
    18 * 60 + 50,
    'both',
  );
  await routine(
    'p17_recycle',
    'Recycling out',
    '[3]',
    'weekly',
    7 * 60 + 30,
    7 * 60 + 45,
    p12Saba,
  );
  await routine(
    'p17_plants',
    'Water the plants',
    '[]',
    'monthly',
    9 * 60,
    9 * 60 + 20,
    p12Ancy,
    dayOfMonth: 10,
  );
  // Ticks: the dogs fed most nights, recycling out on 2 and 9 Dec.
  for (
    var d = DateTime(2026, 11, 25);
    d.isBefore(DateTime(2026, 12, 14));
    d = DateTime(d.year, d.month, d.day + 1)
  ) {
    if (d.day == 7 || d.day == 11) continue;
    await ins('local_routine_ticks', {
      'home_id': p12Home,
      'routine_event_id': 'ev_p17_dogs',
      'date': _iso(d),
      'member_id': d.day.isEven ? p12Saba : p12Ancy,
      'done_at': _sec(DateTime(d.year, d.month, d.day, 18, 45)),
    });
  }
  for (final day in [2, 9]) {
    await ins('local_routine_ticks', {
      'home_id': p12Home,
      'routine_event_id': 'ev_p17_recycle',
      'date': _iso(DateTime(2026, 12, day)),
      'member_id': p12Saba,
      'done_at': _sec(DateTime(2026, 12, day, 7, 40)),
    });
  }
  await ins('local_routine_skips', {
    'home_id': p12Home,
    'routine_event_id': 'ev_p17_dogs',
    'date': '2026-12-11',
    'skipped_by': p12Ancy,
    'skipped_at': _sec(DateTime(2026, 12, 11, 17)),
  });

  // Asks. Yours, waiting for Ancy (Ask Ancy first).
  Future<void> ask(
    String id,
    String kind,
    String subject,
    String from,
    String to,
    DateTime created, {
    DateTime? start,
    DateTime? end,
    String? scope,
  }) => ins('local_time_asks', {
    'id': id,
    'home_id': p12Home,
    'kind': kind,
    'subject_id': subject,
    'from_member': from,
    'to_member': to,
    'scope': scope,
    'proposed_start': start == null ? null : _sec(start),
    'proposed_end': end == null ? null : _sec(end),
    'status': 'waiting',
    'created_at': _sec(created),
  });
  await ask(
    'ask_p17_wait',
    'plan',
    'p17_waiting',
    p12Saba,
    p12Ancy,
    DateTime(2026, 12, 4, 21),
    start: DateTime(2026, 12, 12, 19, 30),
    end: DateTime(2026, 12, 12, 21, 30),
  );
  // Ancy asks you to move Movie night to Saturday.
  await ask(
    'ask_p17_move',
    'plan',
    'p17_movie',
    p12Ancy,
    p12Saba,
    DateTime(2026, 12, 8, 10),
    start: DateTime(2026, 12, 12, 19),
    end: DateTime(2026, 12, 12, 21),
  );
  // Ancy hands over the dogs' dinner for 9 Dec.
  await ask(
    'ask_p17_hand',
    'handover',
    'ev_p17_dogs',
    p12Ancy,
    p12Saba,
    DateTime(2026, 12, 9, 16),
    scope: 'tonight',
    start: DateTime(2026, 12, 9, 18, 35),
    end: DateTime(2026, 12, 9, 18, 50),
  );

  // Habits.
  Future<void> habit(
    String id,
    String name,
    String cadence,
    String by,
    String started, {
    bool both = false,
    String? stopped,
    int? when,
  }) => ins('local_habits', {
    'id': id,
    'home_id': p12Home,
    'name': name,
    'cadence': cadence,
    'target_days_per_week': 7,
    'is_archived': 0,
    'created_at': made,
    'created_by': by,
    'when_kind': when == null ? 'anytime' : 'evening',
    'when_minutes': when,
    'with_both': both ? 1 : 0,
    'started_on': started,
    'stopped_at': stopped == null
        ? null
        : _sec(DateTime.parse('${stopped}T12:00:00')),
  });
  await habit(
    'h_p17_read',
    'Read 20 pages',
    'daily',
    p12Saba,
    '2026-11-01',
    when: 21 * 60,
  );
  await habit(
    'h_p17_walk',
    'Evening walk',
    'daily',
    p12Ancy,
    '2026-11-01',
    both: true,
    when: 19 * 60,
  );
  await habit('h_p17_yoga', 'Yoga', 'daily', p12Ancy, '2026-11-01');
  await habit(
    'h_p17_gym',
    'Gym',
    'custom:1,3,5',
    p12Saba,
    '2026-09-01',
    stopped: '2026-11-20',
  );
  Future<void> tick(String habit, DateTime d, String member) =>
      ins('local_habit_checkins', {
        'id': '$habit-${_iso(d)}-$member',
        'home_id': p12Home,
        'habit_id': habit,
        'checkin_date': _iso(d),
        'member_id': member,
        'created_at': _sec(DateTime(d.year, d.month, d.day, 21)),
      });
  for (
    var d = DateTime(2026, 9, 1);
    d.isBefore(DateTime(2026, 12, 14));
    d = DateTime(d.year, d.month, d.day + 1)
  ) {
    if (d.isBefore(DateTime(2026, 11, 20)) &&
        {1, 3, 5}.contains(d.weekday) &&
        d.day != 16) {
      await tick('h_p17_gym', d, p12Saba);
    }
    if (d.isBefore(DateTime(2026, 11, 1))) continue;
    // Read: a miss on 14 Nov and 3 Dec (rest days), and on 8 Dec.
    if (!{
      DateTime(2026, 11, 14),
      DateTime(2026, 12, 3),
      DateTime(2026, 12, 8),
    }.contains(d)) {
      await tick('h_p17_read', d, p12Saba);
    }
    if (d.day % 6 != 0) await tick('h_p17_walk', d, p12Saba);
    if (d.day % 5 != 0) await tick('h_p17_walk', d, p12Ancy);
    if (d.day != 2) await tick('h_p17_yoga', d, p12Ancy);
  }
  for (final (member, date, habitId) in [
    (p12Saba, '2026-11-14', 'h_p17_read'),
    (p12Saba, '2026-12-03', 'h_p17_read'),
    (p12Ancy, '2026-12-02', 'h_p17_yoga'),
  ]) {
    await ins('local_habit_rest_days', {
      'home_id': p12Home,
      'habit_id': habitId,
      'member_id': member,
      'date': date,
      'used_at': _sec(DateTime.parse('${date}T22:00:00')),
    });
  }
}

/// Phase 16's realistic v22 phone plus [seedPhase17Extras]. Returns the file
/// (closed).
Future<File> phase17V22File(Directory dir, String name) async {
  final file = await phase16V22File(dir, name);
  final db = AppDatabase(NativeDatabase(file));
  await seedPhase17Extras(db);
  await closeAsV22(db);
  return file;
}

final List<ProviderListenable<Object?>> _watched = [
  homeSignalsProvider,
  homeHeadlineProvider,
  v3TimePageDataProvider,
  v3TimeSourcesProvider,
  v3NextPlanWidgetDataProvider,
  v3HabitWidgetDataProvider,
  v3BigDaysWidgetDataProvider,
  v3RoutinesWidgetDataProvider,
  v3FreeTogetherWidgetDataProvider,
  v3AskCardsProvider,
];

String? _t(DateTime? d) => d?.toIso8601String();

Map<String, Object?> _occ(TimeOccurrence? o) => o == null
    ? const {}
    : {
        'id': o.sourceId,
        'title': o.title,
        'day': _t(o.day),
        'start': o.startMinute,
        'end': o.endMinute,
        'owner': o.owner,
      };

/// Everything Home shows about Time at [now].
Map<String, Object?> _homeTimeAt(ProviderContainer c, DateTime now) {
  T r<T>(ProviderListenable<T> p) => c.read(p);
  final s = r(homeSignalsProvider);
  final headline = r(homeHeadlineProvider);
  final next = r(v3NextPlanWidgetDataProvider).nextPlan;
  final habit = r(v3HabitWidgetDataProvider);
  final big = r(v3BigDaysWidgetDataProvider);
  final routines = r(v3RoutinesWidgetDataProvider);
  final free = r(v3FreeTogetherWidgetDataProvider);
  final page = r(v3TimePageDataProvider).value;
  final clash = r(v3ClashCardProvider(DateTime(now.year, now.month, now.day)));
  return {
    'headline': [headline.$1, headline.$2],
    'busy': [
      for (final b in s.busyIntervalsToday) [b.startMinutes, b.endMinutes],
    ],
    'freeDayEnd': s.freeDayEndMinutes,
    'habitsLeftNames': s.remainingDailyHabitNames,
    'habitsDoneCount': s.completedDailyHabitCount,
    'nextPlan': next == null
        ? null
        : {
            'id': next.id,
            'title': next.title,
            'start': _t(next.startTime),
            'end': _t(next.endTime),
            'allDay': next.isAllDay,
            'people': [for (final p in next.people) p.name],
          },
    'habit': {
      'selected': habit.selectedHabit?.id,
      'week': [for (final w in habit.weekStates) w.name],
      'habits': [
        for (final h in habit.habits)
          {
            'id': h.id,
            'name': h.name,
            'streak': h.streak,
            'done': h.isDoneToday,
            'due': h.isDueToday,
            'weekly': h.isWeekly,
            'perWeek': h.targetPerWeek,
            'often': h.frequencyLabel,
            'canCheckIn': h.canCheckIn,
          },
      ],
    },
    'bigDays': big == null
        ? null
        : {
            'id': big.planId,
            'title': big.title,
            'day': _t(big.day),
            'daysAway': big.daysAway,
            'count': big.countLabel,
          },
    'routines': routines == null
        ? null
        : {
            'has': routines.hasRoutines,
            'left': routines.left,
            'done': routines.doneToday,
            'nextTitle': routines.nextTitle,
            'nextStart': routines.nextStartMinute,
            'nextOwner': routines.nextOwner?.name,
            'people': [for (final p in routines.ownerPeople) p.name],
            'partner': routines.partnerName,
            'line': routines.line,
            'label': routines.label,
            'time': [routines.timeMain, routines.timePeriod],
            'semantics': routines.semanticLabel,
          },
    'freeTogether': free == null
        ? null
        : {
            'has': free.hasCalendar,
            'windows': free.windowsToday,
            'weekMinutes': free.weekMinutes,
            'line': free.line,
            'big': [free.bigMain, free.bigSuffix],
            'label': free.label,
            'semantics': free.semanticLabel,
          },
    'askCards': [
      for (final a in r(v3AskCardsProvider))
        {
          'id': a.ask.id,
          'type': a.type.name,
          'label': a.label,
          'title': a.title,
          'when': a.when,
          'free': a.freeWords.name,
          'busyWith': a.busyWith,
          'freeLine': a.freeLine,
          'semantics': a.semantics,
        },
    ],
    'clash': clash == null
        ? null
        : {
            'kind': clash.kind.name,
            'first': _occ(clash.first),
            'second': _occ(clash.second),
            'minute': clash.minute,
            'count': clash.count,
            'label': clash.label,
            'theirs': clash.theirs?.sourceId,
            'ours': clash.ours?.sourceId,
            'asked': clash.asked?.id,
          },
    'timePage': page == null
        ? null
        : {
            'today': _t(page.today),
            'nowMinute': page.nowMinute,
            'isDayOne': page.isDayOne,
            'routinesLeft': [
              for (final x in page.routinesLeft)
                [x.routineEventId, x.title, x.startMinute, x.owner.name],
            ],
            'routinesDone': page.routinesDoneToday,
            'plansToday': page.plansToday,
            'habits': page.habitsCount,
            'habitsLeft': page.habitsLeftToday,
            'streak': page.habitStreak,
          },
  };
}

/// Home's Time figures at every clock in [p17Clocks], on Saba's phone and on
/// Ancy's.
Future<Map<String, Object?>> phase17Figures(File file) async {
  final out = <String, Object?>{};
  for (final now in p17Clocks) {
    for (final ancy in [false, true]) {
      final db = AppDatabase(NativeDatabase(file));
      final c = await phase12Container(db, now, onAncyPhone: ancy);
      for (final p in _watched) {
        c.listen(p, (_, _) {});
      }
      c.listen(
        v3ClashCardProvider(DateTime(now.year, now.month, now.day)),
        (_, _) {},
      );
      await _settle();
      out['${now.toIso8601String()} ${ancy ? 'ancy' : 'saba'}'] = _homeTimeAt(
        c,
        now,
      );
      c.dispose();
      await db.close();
    }
  }
  return out;
}
