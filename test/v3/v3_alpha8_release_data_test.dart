// V3.17k item 2: the 3.1.0-alpha.8 real-data check.
// The lived-in v22 phone (`phase17V22File`: Phase 16's realistic data of v2
// and v3 plus Phase 17's plans, asks, routines with ticks and a skip, habits
// with rest days, a habit kept with both, one of Ancy's and a stopped Gym;
// no phone database was read), opened by this build with the real
// `AppDatabase` on both phones: Saba's and Ancy's.
// 1. Nothing is lost: schema 22; both phones open the Time tab (today, a
//    later day, a past day), the Week (this, next, last), the Month, the
//    Routines page, the Habits page, a plan, the waiting plan, the ask cards
//    and Home's Time widgets in Together, Saba's view and Ancy's; every row
//    of every table is identical afterwards. The numbers above each list add
//    up to its rows, and each person's view is the same from either phone.
// 2. Tick a routine done from its sheet's path (the tick writer) and undo
//    it: the Routines line, HOW IT WENT's source and Home's Routines widget
//    move by one and come back, on both phones.
// 3. Stop a habit and Start again (the habit view's and the Stopped list's
//    paths): it moves to Stopped and back, the habit counts move by one and
//    come back, on both phones; Start again makes today day 1.
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/v3_home_time_widgets_data.dart';
import 'package:cove/v3/time/asks/ask_providers.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/calendar/calendar_providers.dart';
import 'package:cove/v3/time/habits/habit_writer.dart';
import 'package:cove/v3/time/habits/habits_data.dart';
import 'package:cove/v3/time/routines/routines_data.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/phase12_figures.dart';
import '../helpers/phase17_figures.dart';

Future<void> _settle() async {
  for (var i = 0; i < 12; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 15));
  }
}

typedef _Dump = Map<String, List<Map<String, Object?>>>;

Future<_Dump> _dump(AppDatabase db) async {
  final tables = [
    for (final r
        in await db
            .customSelect(
              "SELECT name FROM sqlite_master WHERE type='table' "
              "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%' ORDER BY name;",
            )
            .get())
      r.read<String>('name'),
  ];
  return {
    for (final t in tables)
      t: (await db.customSelect('SELECT * FROM "$t" ORDER BY rowid;').get())
          .map((r) => r.data)
          .toList(),
  };
}

enum _Phone { saba, ancy }

/// Whose view, whichever phone shows it.
enum _Look { together, saba, ancy }

V3View _view(_Phone phone, _Look look) => switch (look) {
  _Look.together => V3View.together,
  _Look.saba => phone == _Phone.saba ? V3View.viewer : V3View.partner,
  _Look.ancy => phone == _Phone.ancy ? V3View.viewer : V3View.partner,
};

DateTime _d(int y, int m, int d) => DateTime.utc(y, m, d);

// Thu 10 Dec 2026: a later day (Sat 12, the waiting plan), a past day
// (Tue 8), this week (from Mon 7), next week (Mon 14), last week (Mon 30 Nov).
final DateTime _today = _d(2026, 12, 10);
final DateTime _later = _d(2026, 12, 12);
final DateTime _past = _d(2026, 12, 8);
final List<DateTime> _mondays = [
  _d(2026, 11, 30),
  _d(2026, 12, 7),
  _d(2026, 12, 14),
];

Future<ProviderContainer> _open(
  AppDatabase db,
  _Phone phone,
  DateTime now, [
  V3View view = V3View.together,
]) async {
  final c = await phase12Container(
    db,
    now,
    onAncyPhone: phone == _Phone.ancy,
    extra: [v3ViewProvider.overrideWith(() => V3ViewController(view))],
  );
  final today = DateTime.utc(now.year, now.month, now.day);
  for (final p in <ProviderListenable<Object?>>[
    v3TimeSourcesProvider,
    v3TimePeopleProvider,
    v3HomeHeaderProvider,
    v3CalendarInputsProvider,
    v3CalendarDayDataProvider(today),
    v3CalendarDayDataProvider(_later),
    v3CalendarDayDataProvider(_past),
    for (final m in _mondays) v3CalendarWeekDataProvider(m),
    for (var i = 0; i < 31; i++)
      v3CalendarAgendaDayProvider(_d(2026, 11, 30 + i)),
    v3CalendarMonthDataProvider(_d(2026, 12, 1)),
    v3AsksNowProvider,
    v3AskCardsProvider,
    v3NextPlanWidgetDataProvider,
    v3HabitWidgetDataProvider,
    v3BigDaysWidgetDataProvider,
    v3RoutinesWidgetDataProvider,
    v3FreeTogetherWidgetDataProvider,
  ]) {
    c.listen(p, (_, _) {});
  }
  await _settle();
  return c;
}

/// Plan ids on a day, timed and all-day.
Set<String> _planIds(V3CalendarDayData d) => {
  for (final i in d.items)
    if (i.kind == V3ScheduleKind.plan) i.id,
  for (final p in d.allDayPlans) p.planId,
};

V3CalendarDayData _day(ProviderContainer c, DateTime day) =>
    c.read(v3CalendarDayDataProvider(day)).requireValue;

RoutinesPageData _routines(ProviderContainer c, DateTime now) {
  final people = c.read(v3TimePeopleProvider);
  return computeRoutinesPage(
    sources: c.read(v3TimeSourcesProvider).requireValue,
    people: people,
    today: DateTime.utc(now.year, now.month, now.day),
    now: now,
    view: c.read(v3ViewProvider),
    asks: c.read(v3AsksNowProvider),
  );
}

HabitsPageData _habitsOf(ProviderContainer c, String member, DateTime now) =>
    computeHabitsPage(
      sources: c.read(v3TimeSourcesProvider).requireValue,
      people: c.read(v3TimePeopleProvider),
      member: member,
      today: DateTime.utc(now.year, now.month, now.day),
    );

HabitsTogetherData _habitsTogether(ProviderContainer c, DateTime now) {
  final people = c.read(v3TimePeopleProvider);
  final header = c.read(v3HomeHeaderProvider);
  return computeHabitsTogether(
    sources: c.read(v3TimeSourcesProvider).requireValue,
    people: people,
    partnerId: people.partnerId!,
    viewerName: header.viewer.name,
    partnerName: header.partner?.name ?? 'Partner',
    today: DateTime.utc(now.year, now.month, now.day),
  );
}

int _rows(HabitsPageData h) => h.groups.fold<int>(0, (n, g) => n + g.$2.length);

/// What one phone shows in one view, as plain values.
Map<String, Object?> _read(ProviderContainer c, DateTime now, String where) {
  final today = DateTime.utc(now.year, now.month, now.day);
  final out = <String, Object?>{};
  for (final (name, day) in [
    ('today', today),
    ('later', _later),
    ('past', _past),
  ]) {
    final d = _day(c, day);
    out['$name plans'] = _planIds(d).toList()..sort();
    out['$name stops'] = [for (final s in d.routineStops) s.routineEventId];
    out['$name habits'] = [for (final h in d.habitsToday) h.habitId];
    final went = d.went;
    if (name == 'past') {
      expect(went, isNotNull, reason: '$where HOW IT WENT on a past day');
      expect(
        went!.done,
        went.plansDone + went.habitsDone + went.routinesDone,
        reason: '$where HOW IT WENT done',
      );
      expect(went.done, lessThanOrEqualTo(went.total), reason: where);
      expect(went.slipped.length, went.total - went.done, reason: where);
      out['past went'] = [went.done, went.total];
    } else {
      expect(went, isNull, reason: '$where no HOW IT WENT on $name');
    }
    if (name != 'today') {
      expect(
        d.routineStops,
        isEmpty,
        reason: '$where Routines line only today',
      );
    }
  }
  // The Week: the plan count above it is the plans of its seven days, each
  // read on its own; the week gone's done card is the sum of its days.
  for (final m in _mondays) {
    final w = c.read(v3CalendarWeekDataProvider(m)).requireValue;
    var plans = 0;
    for (var i = 0; i < 7; i++) {
      final a = c
          .read(v3CalendarAgendaDayProvider(_d(m.year, m.month, m.day + i)))
          .requireValue;
      plans += a.plans.length;
    }
    expect(w.planCount, plans, reason: '$where week of $m plans');
    if (w.isPastWeek) {
      final went = w.went;
      expect(went.done, lessThanOrEqualTo(went.total), reason: where);
      out['last week went'] = [went.done, went.total];
    } else {
      expect(w.freeMinutes, greaterThanOrEqualTo(0), reason: where);
      out['week $m free'] = w.freeMinutes;
    }
    out['week $m plans'] = w.planCount;
    expect(w.label, switch (m.day) {
      30 => 'The week gone',
      7 => 'Rest of the week',
      _ => 'The week ahead',
    }, reason: where);
  }
  // The Month: plans above the grid against the days under it.
  final month = c.read(v3CalendarMonthDataProvider(_d(2026, 12, 1)));
  final mo = month.requireValue;
  expect(mo.cells.length, 31, reason: where);
  out['month plans'] = mo.planCount;
  out['month birthdays'] = mo.birthdayCount;
  out['month dots'] = [
    for (final cell in mo.cells)
      if (cell.hasPlan) cell.day.day,
  ];
  // The Routines page: the rows under the groups and the total above.
  final r = _routines(c, now);
  out['routines'] = [
    for (final g in r.groups)
      for (final row in g.$2) row.id,
  ];
  out['routines total'] = r.total;
  return out;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory dir;
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    dir = await Directory.systemTemp.createTemp('cove_v317k_');
  });
  tearDown(() async {
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  final DateTime noon = DateTime(2026, 12, 10, 12);

  test('1. nothing lost: both phones open every Time page in every view; the '
      'numbers add up', () async {
    final file = await phase17V22File(dir, 'v22.sqlite');
    final first = AppDatabase(NativeDatabase(file));
    final version = await first
        .customSelect('PRAGMA user_version;')
        .getSingle();
    expect(version.read<int>('user_version'), 23);
    expect(first.schemaVersion, 23);
    final before = await _dump(first);
    await first.close();

    final seen = <String, Map<String, Object?>>{};
    for (final phone in _Phone.values) {
      final me = phone == _Phone.saba ? p12Saba : p12Ancy;
      for (final look in _Look.values) {
        final db = AppDatabase(NativeDatabase(file));
        final c = await _open(db, phone, noon, _view(phone, look));
        final where = '${phone.name} phone, ${look.name}';
        final r = _read(c, noon, where);
        seen['${phone.name} ${look.name}'] = r;

        // Home's Time widgets read.
        expect(c.read(v3NextPlanWidgetDataProvider), isNotNull);
        final routines = c.read(v3RoutinesWidgetDataProvider);
        expect(routines?.hasRoutines, isTrue, reason: where);

        // Habits: the count above the page is its rows; Together is the
        // two people's habits, the shared one once.
        final people = c.read(v3TimePeopleProvider);
        final mine = _habitsOf(c, people.viewerId, noon);
        final theirs = _habitsOf(c, people.partnerId!, noon);
        expect(_rows(mine), mine.habitCount, reason: '$where my habits');
        expect(_rows(theirs), theirs.habitCount, reason: '$where theirs');
        final both = _habitsTogether(c, noon);
        final ids = {
          for (final g in [...mine.groups, ...theirs.groups])
            for (final h in g.$2) h.id,
        };
        expect(both.habitCount, ids.length, reason: '$where Together');
        // Gym is the stopped one, at the foot of Saba's page only.
        final sabaHabits = me == p12Saba ? mine : theirs;
        final ancyHabits = me == p12Saba ? theirs : mine;
        expect([for (final s in sabaHabits.stopped) s.id], ['h_p17_gym']);
        expect(ancyHabits.stopped, isEmpty);

        // The waiting plan (Ask Ancy first) on Saba's phone; Movie night's
        // move ask on Saba's (Ancy asked him). Asks follow the phone.
        final asks = c.read(v3AsksNowProvider);
        final waiting = [
          for (final a in asks)
            if (a.fromMember == me && a.status == 'waiting') a.subjectId,
        ];
        final cards = [for (final a in c.read(v3AskCardsProvider)) a.ask.id];
        if (phone == _Phone.saba) {
          expect(waiting, contains('p17_waiting'), reason: where);
          expect(cards, contains('ask_p17_move'), reason: where);
        } else {
          // Ancy's own asks wait on her phone; Saba's waiting plan does not.
          expect(waiting, isNot(contains('p17_waiting')), reason: where);
          expect(cards, isNot(contains('ask_p17_move')), reason: where);
        }
        // A plan sheet: the waiting plan's row, on the later day where it is
        // in view (Saba's own until Ancy says yes).
        if (look != _Look.ancy) {
          expect(
            (r['later plans']! as List).contains('p17_waiting'),
            isTrue,
            reason: '$where waiting plan on Sat 12',
          );
        }
        final plan = await (db.select(
          db.localCalendarEvents,
        )..where((t) => t.id.equals('p17_waiting'))).getSingle();
        expect(plan.title, 'Dinner at Toit');

        c.dispose();
        await db.close();
      }
    }

    // Each person's view is the same from either phone, except Saba's "just
    // me" habit (`h_private`, daily, not kept), which Ancy's phone never
    // shows: it leaves the habit lists and HOW IT WENT's totals (1 on the
    // past day, 7 in the week gone), never what was done.
    final sabaOnSaba = Map<String, Object?>.of(seen['saba saba']!);
    final sabaOnAncy = seen['ancy saba']!;
    for (final k in ['today habits', 'later habits', 'past habits']) {
      expect(sabaOnSaba[k], contains('h_private'));
      sabaOnSaba[k] = [
        for (final id in sabaOnSaba[k]! as List)
          if (id != 'h_private') id,
      ];
    }
    for (final (k, private) in [('past went', 1), ('last week went', 7)]) {
      final [done, total] = sabaOnSaba[k]! as List;
      sabaOnSaba[k] = [done, (total as int) - private];
    }
    expect(sabaOnSaba, sabaOnAncy);
    expect(seen['saba ancy'], seen['ancy ancy']);
    // Together holds what either person's view holds.
    for (final phone in ['saba', 'ancy']) {
      final t = seen['$phone together']!;
      final s = seen['$phone saba']!;
      final a = seen['$phone ancy']!;
      for (final k in [
        'today plans',
        'later plans',
        'past plans',
        'today stops',
        'routines',
      ]) {
        expect(
          (t[k]! as List).toSet(),
          {...(s[k]! as List), ...(a[k]! as List)},
          reason: '$phone phone: $k, Together = Saba ∪ Ancy',
        );
      }
      expect(t['routines total'], s['routines total']);
    }

    final after = AppDatabase(NativeDatabase(file));
    expect(await _dump(after), before);
    await after.close();
  });

  test('2. tick a routine from its sheet and undo it, read on both '
      'phones', () async {
    // Mon 7 Dec, 7 PM: the dogs' dinner (6:35 PM, both) is not ticked yet.
    final now = DateTime(2026, 12, 7, 19);
    final day = _d(2026, 12, 7);
    final file = await phase17V22File(dir, 'v22.sqlite');
    final db = AppDatabase(NativeDatabase(file));
    final ticksBefore = (await _dump(db))['local_routine_ticks'];
    final saba = await _open(db, _Phone.saba, now);
    final ancy = await _open(db, _Phone.ancy, now);

    bool dogsDone(ProviderContainer c) => _day(
      c,
      day,
    ).routineStops.singleWhere((s) => s.routineEventId == 'ev_p17_dogs').done;
    final widgetBefore = saba.read(v3RoutinesWidgetDataProvider)!;
    expect(dogsDone(saba), isFalse);
    expect(dogsDone(ancy), isFalse);
    final stops = _day(saba, day).routineStops.length;
    expect(widgetBefore.left + widgetBefore.doneToday, stops);

    final tick = saba.read(v3RoutineTickWriterProvider);
    await tick.tick(
      routineEventId: 'ev_p17_dogs',
      date: '2026-12-07',
      memberId: p12Saba,
    );
    await _settle();
    expect(dogsDone(saba), isTrue);
    expect(dogsDone(ancy), isTrue);
    final widgetDone = saba.read(v3RoutinesWidgetDataProvider)!;
    expect(widgetDone.doneToday, widgetBefore.doneToday + 1);
    expect(widgetDone.left, widgetBefore.left - 1);
    expect(widgetDone.left + widgetDone.doneToday, stops);

    // The toast's Undo.
    await tick.untick(
      routineEventId: 'ev_p17_dogs',
      date: '2026-12-07',
      memberId: p12Saba,
    );
    await _settle();
    expect(dogsDone(saba), isFalse);
    expect(dogsDone(ancy), isFalse);
    final widgetAfter = saba.read(v3RoutinesWidgetDataProvider)!;
    expect(widgetAfter.doneToday, widgetBefore.doneToday);
    expect(widgetAfter.left, widgetBefore.left);
    expect((await _dump(db))['local_routine_ticks'], ticksBefore);

    saba.dispose();
    ancy.dispose();
    await db.close();
  });

  test('3. stop a habit and start it again, read on both phones', () =>
      // The stop is stamped with the clock: pinned to the test's day.
      withClock(Clock.fixed(noon), () async {
    final file = await phase17V22File(dir, 'v22.sqlite');
    final db = AppDatabase(NativeDatabase(file));
    final saba = await _open(db, _Phone.saba, noon);
    final ancy = await _open(db, _Phone.ancy, noon);

    Future<LocalHabit> row() => (db.select(
      db.localHabits,
    )..where((t) => t.id.equals('h_p17_read'))).getSingle();
    List<String> stopped(ProviderContainer c) => [
      for (final s in _habitsOf(c, p12Saba, noon).stopped) s.id,
    ];
    // Saba's "just me" habit (`h_private`) never shows on Ancy's phone.
    int count(ProviderContainer c) =>
        _habitsOf(c, p12Saba, noon).habitCount + (c == ancy ? 1 : 0);
    int together(ProviderContainer c) => _habitsTogether(c, noon).habitCount;

    final n = count(saba);
    final t = together(saba);
    final tAncy = together(ancy);
    expect(count(ancy), n);
    expect([
      for (final g in _habitsOf(ancy, p12Saba, noon).groups)
        for (final r in g.$2) r.id,
    ], isNot(contains('h_private')));
    expect(stopped(saba), ['h_p17_gym']);

    // Stop (the habit view's Stop).
    final writer = saba.read(v3HabitWriterProvider);
    await writer.stop(await row(), stopped: true);
    await _settle();
    for (final c in [saba, ancy]) {
      expect(stopped(c).toSet(), {'h_p17_gym', 'h_p17_read'});
      expect(count(c), n - 1);
    }
    expect(together(saba), t - 1);
    expect(together(ancy), tAncy - 1);
    expect([
      for (final h in _day(saba, _today).habitsToday) h.habitId,
    ], isNot(contains('h_p17_read')));

    // Start again (the Stopped list): today is day 1, old settings kept.
    final was = await row();
    await writer.setRun(was, startedOn: '2026-12-10', stoppedAt: null);
    await _settle();
    for (final c in [saba, ancy]) {
      expect(stopped(c), ['h_p17_gym']);
      expect(count(c), n);
    }
    expect(together(saba), t);
    expect(together(ancy), tAncy);
    final again = await row();
    expect(again.startedOn, '2026-12-10');
    expect(again.stoppedAt, isNull);
    expect(again.name, was.name);
    expect(again.cadence, was.cadence);
    expect(again.whenMinutes, was.whenMinutes);
    expect([
      for (final h in _day(saba, _today).habitsToday) h.habitId,
    ], contains('h_p17_read'));

    saba.dispose();
    ancy.dispose();
    await db.close();
  }));
}
