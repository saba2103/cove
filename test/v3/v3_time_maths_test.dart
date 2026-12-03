import 'package:cove/sync/db/app_database.dart';
import 'package:drift/drift.dart' show Value;
import 'package:cove/v3/time/clashes.dart';
import 'package:cove/v3/time/fill_the_gaps.dart';
import 'package:cove/v3/time/free_together.dart';
import 'package:cove/v3/time/habit_maths.dart';
import 'package:cove/v3/time/time_bought.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_format.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:flutter_test/flutter_test.dart';

const you = 'you';
const ancy = 'ancy';
const household = <String>[you, ancy];
const utc = CoveTimeZone.fixed(Duration.zero);

/// A zone with daylight saving: UTC+1, and UTC+2 from 29 Mar 2026 01:00 UTC
/// to 25 Oct 2026 01:00 UTC (02:00 jumps to 03:00; 03:00 falls back to 02:00).
class DstZone extends CoveTimeZone {
  const DstZone();
  static final _springUtc = DateTime.utc(2026, 3, 29, 1);
  static final _autumnUtc = DateTime.utc(2026, 10, 25, 1);
  @override
  Duration offsetAt(DateTime instant) {
    final u = instant.toUtc();
    return !u.isBefore(_springUtc) && u.isBefore(_autumnUtc)
        ? const Duration(hours: 2)
        : const Duration(hours: 1);
  }
}

DateTime d(int y, int m, int day) => DateTime.utc(y, m, day);
DateTime at(int y, int m, int day, [int h = 0, int min = 0]) =>
    DateTime.utc(y, m, day, h, min);
int hm(int h, [int m = 0]) => h * 60 + m;

PlanInput plan(
  String id,
  DateTime start,
  DateTime end, {
  String owner = kOwnerBoth,
  PlanRepeat repeat = PlanRepeat.once,
  List<int> days = const <int>[],
  bool allDay = false,
}) =>
    PlanInput(
      id: id,
      title: id,
      start: start,
      end: end,
      owner: owner,
      repeat: repeat,
      days: days,
      isAllDay: allDay,
    );

RoutineInput routine(
  String id,
  int start,
  int end, {
  String owner = kOwnerBoth,
  RoutineFrequency frequency = RoutineFrequency.daily,
  List<int> days = const <int>[],
  int? dayOfMonth,
  Set<String> skipped = const <String>{},
  Map<String, String> overrides = const <String, String>{},
  bool active = true,
  bool show = true,
  String? title,
}) =>
    RoutineInput(
      id: id,
      title: title ?? id,
      startMinute: start,
      endMinute: end,
      owner: owner,
      frequency: frequency,
      days: days,
      dayOfMonth: dayOfMonth,
      skippedDates: skipped,
      ownerOverrides: overrides,
      isActive: active,
      showOnCalendar: show,
    );

List<TimeOccurrence> on(
  DateTime day, {
  List<PlanInput> plans = const <PlanInput>[],
  List<RoutineInput> routines = const <RoutineInput>[],
  Set<String>? members,
  CoveTimeZone zone = utc,
}) =>
    occurrencesForDay(
      day: day,
      plans: plans,
      routines: routines,
      members: members,
      zone: zone,
    );

List<(String, int, int)> spans(DateTime day, List<TimeOccurrence> occ) => [
      for (final o in occ)
        if (o.spanOn(day) case (final int s, final int e)) (o.sourceId, s, e),
    ];

HabitInput habit(
  String id, {
  String owner = you,
  bool withBoth = false,
  HabitKind kind = HabitKind.days,
  Set<int> days = const <int>{1, 2, 3, 4, 5, 6, 7},
  int timesAWeek = 0,
  int? when,
  required DateTime started,
  DateTime? stopped,
  List<HabitPause> pauses = const <HabitPause>[],
}) =>
    HabitInput(
      id: id,
      name: id,
      owner: owner,
      withBoth: withBoth,
      kind: kind,
      days: days,
      timesAWeek: timesAWeek,
      whenMinutes: when,
      startedOn: started,
      stoppedOn: stopped,
      pauses: pauses,
    );

/// Keeps for one habit and member on every day from [from] to [to] except
/// [except].
Iterable<String> everyDay(
  DateTime from,
  DateTime to, {
  Set<DateTime> except = const <DateTime>{},
}) sync* {
  for (var x = from; !x.isAfter(to); x = addDays(x, 1)) {
    if (!except.contains(x)) yield isoDate(x);
  }
}

void main() {
  // -------------------------------------------------------------------------
  group('time_occurrences: plans', () {
    final cases = <(String, PlanInput, DateTime, bool)>[
      ('once: on its day', plan('p', at(2026, 10, 21, 19), at(2026, 10, 21, 20)), d(2026, 10, 21), true),
      ('once: not the next day', plan('p', at(2026, 10, 21, 19), at(2026, 10, 21, 20)), d(2026, 10, 22), false),
      ('every day: later day', plan('p', at(2026, 10, 1, 9), at(2026, 10, 1, 10), repeat: PlanRepeat.daily), d(2026, 12, 25), true),
      ('every day: never before it starts', plan('p', at(2026, 10, 1, 9), at(2026, 10, 1, 10), repeat: PlanRepeat.daily), d(2026, 9, 30), false),
      ('weekdays: Friday', plan('p', at(2026, 10, 19, 10), at(2026, 10, 19, 11), repeat: PlanRepeat.weekly, days: [1, 2, 3, 4, 5]), d(2026, 10, 23), true),
      ('weekdays: not Saturday', plan('p', at(2026, 10, 19, 10), at(2026, 10, 19, 11), repeat: PlanRepeat.weekly, days: [1, 2, 3, 4, 5]), d(2026, 10, 24), false),
      ('weekly with no days: its own weekday', plan('p', at(2026, 10, 23, 20), at(2026, 10, 23, 21), repeat: PlanRepeat.weekly), d(2026, 10, 30), true),
      ('weekly with no days: not another day', plan('p', at(2026, 10, 23, 20), at(2026, 10, 23, 21), repeat: PlanRepeat.weekly), d(2026, 10, 29), false),
      ('custom days Tue and Thu: Thursday', plan('p', at(2026, 10, 20, 7), at(2026, 10, 20, 8), repeat: PlanRepeat.weekly, days: [2, 4]), d(2026, 10, 22), true),
      ('custom days Tue and Thu: not Wednesday', plan('p', at(2026, 10, 20, 7), at(2026, 10, 20, 8), repeat: PlanRepeat.weekly, days: [2, 4]), d(2026, 10, 21), false),
      ('every two weeks: 14 days on', plan('p', at(2026, 10, 1, 7), at(2026, 10, 1, 8), repeat: PlanRepeat.everyTwoWeeks), d(2026, 10, 15), true),
      ('every two weeks: not 7 days on', plan('p', at(2026, 10, 1, 7), at(2026, 10, 1, 8), repeat: PlanRepeat.everyTwoWeeks), d(2026, 10, 8), false),
      ('monthly on the 31st: last day of April', plan('p', at(2026, 1, 31, 9), at(2026, 1, 31, 10), repeat: PlanRepeat.monthly), d(2026, 4, 30), true),
      ('yearly big day on 29 Feb: 28 Feb in 2027', plan('p', at(2024, 2, 29), at(2024, 2, 29, 23, 59), repeat: PlanRepeat.yearly, allDay: true), d(2027, 2, 28), true),
      ('yearly big day on 29 Feb: 29 Feb in 2028', plan('p', at(2024, 2, 29), at(2024, 2, 29, 23, 59), repeat: PlanRepeat.yearly, allDay: true), d(2028, 2, 29), true),
      ('yearly big day on 29 Feb: not 28 Feb in 2028', plan('p', at(2024, 2, 29), at(2024, 2, 29, 23, 59), repeat: PlanRepeat.yearly, allDay: true), d(2028, 2, 28), false),
    ];
    for (final (name, p, day, expected) in cases) {
      test(name, () {
        expect(planOccursOn(p, day, utc), expected);
        expect(on(day, plans: [p]).any((o) => o.day == day), expected);
      });
    }

    test('a plan crossing midnight shows on both days', () {
      final p = plan('late', at(2026, 10, 23, 23), at(2026, 10, 24, 1, 30));
      expect(spans(d(2026, 10, 23), on(d(2026, 10, 23), plans: [p])), [('late', hm(23), 1440)]);
      expect(spans(d(2026, 10, 24), on(d(2026, 10, 24), plans: [p])), [('late', 0, hm(1, 30))]);
      expect(on(d(2026, 10, 25), plans: [p]), isEmpty);
    });

    test('an all-day plan over three days covers each day', () {
      final p = plan('trip', at(2026, 12, 24), at(2026, 12, 26, 23, 59), allDay: true);
      for (final day in [d(2026, 12, 24), d(2026, 12, 25), d(2026, 12, 26)]) {
        expect(spans(day, on(day, plans: [p])), [('trip', 0, 1440)], reason: '$day');
      }
      expect(on(d(2026, 12, 27), plans: [p]), isEmpty);
    });

    test('daylight saving: a 7 PM daily plan stays at 7 PM after the clocks go back', () {
      const zone = DstZone();
      final p = plan('call', DateTime.utc(2026, 10, 20, 17), DateTime.utc(2026, 10, 20, 18), repeat: PlanRepeat.daily);
      for (final day in [d(2026, 10, 24), d(2026, 10, 25), d(2026, 10, 26)]) {
        expect(spans(day, on(day, plans: [p], zone: zone)), [('call', hm(19), hm(20))], reason: '$day');
      }
    });

    test('daylight saving: a 2-hour plan at 1:30 AM on the spring-forward night ends at 4:30', () {
      const zone = DstZone();
      // 01:30 local (+1) is 00:30 UTC.
      final p = plan('night', DateTime.utc(2026, 3, 29, 0, 30), DateTime.utc(2026, 3, 29, 2, 30));
      expect(spans(d(2026, 3, 29), on(d(2026, 3, 29), plans: [p], zone: zone)), [('night', hm(1, 30), hm(4, 30))]);
    });

    test('daylight saving: a 2-hour plan at 1:30 AM on the fall-back night ends at 2:30', () {
      const zone = DstZone();
      // 01:30 local (+2) is 23:30 UTC the day before.
      final p = plan('night', DateTime.utc(2026, 10, 24, 23, 30), DateTime.utc(2026, 10, 25, 1, 30));
      expect(spans(d(2026, 10, 25), on(d(2026, 10, 25), plans: [p], zone: zone)), [('night', hm(1, 30), hm(2, 30))]);
    });

    test('a wall time inside the spring-forward gap moves after it', () {
      const zone = DstZone();
      final i = zone.toInstant(DateTime.utc(2026, 3, 29, 2, 30));
      expect(zone.toWall(i), DateTime.utc(2026, 3, 29, 3, 30));
    });
  });

  // -------------------------------------------------------------------------
  group('time_occurrences: routines', () {
    final cases = <(String, RoutineInput, DateTime, bool)>[
      ('daily', routine('r', hm(6), hm(6, 30)), d(2026, 10, 21), true),
      ('some days Mon Wed Fri: Wednesday', routine('r', hm(7, 30), hm(7, 50), frequency: RoutineFrequency.days, days: [1, 3, 5]), d(2026, 10, 21), true),
      ('some days Mon Wed Fri: not Thursday', routine('r', hm(7, 30), hm(7, 50), frequency: RoutineFrequency.days, days: [1, 3, 5]), d(2026, 10, 22), false),
      ('weekly on Saturday', routine('r', hm(10), hm(10, 30), frequency: RoutineFrequency.weekly, days: [6]), d(2026, 10, 24), true),
      ('monthly on the 15th: the 15th', routine('r', hm(11), hm(11, 15), frequency: RoutineFrequency.monthly, dayOfMonth: 15), d(2026, 10, 15), true),
      ('monthly on the 15th: not the 14th', routine('r', hm(11), hm(11, 15), frequency: RoutineFrequency.monthly, dayOfMonth: 15), d(2026, 10, 14), false),
      ('on the 31st: 31 Oct', routine('r', hm(9), hm(9, 5), frequency: RoutineFrequency.monthly, dayOfMonth: 31), d(2026, 10, 31), true),
      ('on the 31st: 30 Nov, the last day', routine('r', hm(9), hm(9, 5), frequency: RoutineFrequency.monthly, dayOfMonth: 31), d(2026, 11, 30), true),
      ('on the 31st: not 29 Nov', routine('r', hm(9), hm(9, 5), frequency: RoutineFrequency.monthly, dayOfMonth: 31), d(2026, 11, 29), false),
      ('on the 31st: 28 Feb 2027', routine('r', hm(9), hm(9, 5), frequency: RoutineFrequency.monthly, dayOfMonth: 31), d(2027, 2, 28), true),
      ('on the 31st: 29 Feb 2028, a leap year', routine('r', hm(9), hm(9, 5), frequency: RoutineFrequency.monthly, dayOfMonth: 31), d(2028, 2, 29), true),
      ('on the 31st: not 28 Feb 2028', routine('r', hm(9), hm(9, 5), frequency: RoutineFrequency.monthly, dayOfMonth: 31), d(2028, 2, 28), false),
      ('a skipped date does not run', routine('r', hm(20), hm(20, 45), skipped: {'2026-10-21'}), d(2026, 10, 21), false),
      ('the day after a skip runs', routine('r', hm(20), hm(20, 45), skipped: {'2026-10-21'}), d(2026, 10, 22), true),
      ('a paused (inactive) routine does not run', routine('r', hm(20), hm(21), active: false), d(2026, 10, 21), false),
      ('a routine hidden from the calendar does not show', routine('r', hm(20), hm(21), show: false), d(2026, 10, 21), false),
    ];
    for (final (name, r, day, expected) in cases) {
      test(name, () {
        expect(on(day, routines: [r]).any((o) => o.day == day), expected);
      });
    }

    test('"Just tonight" changes the owner for that date only', () {
      final r = routine('walk', hm(21), hm(21, 30), owner: you, overrides: {'2026-10-21': ancy});
      expect(on(d(2026, 10, 21), routines: [r]).single.owner, ancy);
      expect(on(d(2026, 10, 22), routines: [r]).single.owner, you);
      expect(on(d(2026, 10, 21), routines: [r], members: {you}), isEmpty);
    });

    test('a routine crossing midnight blocks the next morning', () {
      final r = routine('sleep', hm(22, 30), hm(6, 30));
      expect(spans(d(2026, 10, 22), on(d(2026, 10, 22), routines: [r])), [('sleep', 0, hm(6, 30)), ('sleep', hm(22, 30), 1440)]);
    });

    test('two people with different routines: who is shown filters them', () {
      final rs = [routine('mine', hm(18), hm(19), owner: you), routine('hers', hm(19), hm(20), owner: ancy), routine('ours', hm(20), hm(21))];
      final day = d(2026, 10, 21);
      expect(on(day, routines: rs).map((o) => o.sourceId), ['mine', 'hers', 'ours']);
      expect(on(day, routines: rs, members: {you}).map((o) => o.sourceId), ['mine', 'ours']);
      expect(on(day, routines: rs, members: {ancy}).map((o) => o.sourceId), ['hers', 'ours']);
    });

    test('a week holds 7 days and a month 28 to 31 days of a daily routine', () {
      final r = routine('r', hm(6), hm(6, 30));
      expect(occurrencesForWeek(day: d(2026, 10, 21), routines: [r], zone: utc).length, 7);
      expect(occurrencesForWeek(day: d(2026, 10, 21), routines: [r], zone: utc).first.day, d(2026, 10, 19));
      expect(occurrencesForMonth(year: 2027, month: 2, routines: [r], zone: utc).length, 28);
      expect(occurrencesForMonth(year: 2028, month: 2, routines: [r], zone: utc).length, 29);
      expect(occurrencesForMonth(year: 2026, month: 4, routines: [r], zone: utc).length, 30);
      expect(occurrencesForMonth(year: 2026, month: 10, routines: [r], zone: utc).length, 31);
    });

    test('rows: a v19 routine with no frequency reads it from its days', () {
      expect(routineFrequencyOf(null, [1, 2, 3, 4, 5, 6, 7]), RoutineFrequency.daily);
      expect(routineFrequencyOf(null, [6]), RoutineFrequency.weekly);
      expect(routineFrequencyOf(null, [1, 3]), RoutineFrequency.days);
      expect(routineFrequencyOf('monthly', const []), RoutineFrequency.monthly);
      expect(parseWeekdays('[5,1,9,"3"]'), [1, 3, 5]);
      expect(parseWeekdays('nope'), isEmpty);
    });

    test('rows: the fixture plans and routines read back', () {
      final f = V3TimeFixture.today();
      final plans = f.plans.map(PlanInput.fromRow).toList();
      expect(plans.firstWhere((p) => p.id == 'plan_weekdays').days, [1, 2, 3, 4, 5]);
      expect(plans.firstWhere((p) => p.id == 'plan_riya_birthday').isBigDay, isTrue);
      expect(plans.firstWhere((p) => p.id == 'plan_riya_birthday').repeat, PlanRepeat.yearly);
      final parents = {for (final r in f.routines) r.id: r};
      final routines = [
        for (final ev in f.routineEvents)
          RoutineInput.fromRows(ev, parent: parents[ev.routineId], skips: f.skips, overrides: f.ownerOverrides),
      ];
      expect(routines.firstWhere((r) => r.id == 're_dinner').skippedDates, {'2026-10-21'});
      expect(routines.firstWhere((r) => r.id == 're_walk').ownerOverrides, {'2026-10-21': V3TimeFixture.ancyId});
      expect(routines.firstWhere((r) => r.id == 're_gas').frequency, RoutineFrequency.monthly);
    });
  });

  // -------------------------------------------------------------------------
  group('free_together: windows', () {
    final cases = <(String, int, int, List<BusySpan>, List<(int, int)>)>[
      ('nothing on: one window to 23:00', hm(6), hm(23), [], [(hm(6), hm(23))]),
      ('exactly 30 minutes counts', hm(19), hm(23), [BusySpan(startMinutes: hm(19, 30), endMinutes: hm(23))], [(hm(19), hm(19, 30))]),
      ('29 minutes does not', hm(19), hm(23), [BusySpan(startMinutes: hm(19, 29), endMinutes: hm(23))], []),
      ('overlapping busy spans merge', hm(6), hm(23), [BusySpan(startMinutes: hm(9), endMinutes: hm(12)), BusySpan(startMinutes: hm(11), endMinutes: hm(14))], [(hm(6), hm(9)), (hm(14), hm(23))]),
      ('busy before the start is ignored', hm(18), hm(23), [BusySpan(startMinutes: hm(9), endMinutes: hm(10))], [(hm(18), hm(23))]),
      ('short gaps under 30 do not count, the last 30 does', hm(18), hm(19, 30), [BusySpan(startMinutes: hm(18, 20), endMinutes: hm(18, 30)), BusySpan(startMinutes: hm(18, 50), endMinutes: hm(19))], [(hm(19), hm(19, 30))]),
      ('a busy day has nothing', hm(6), hm(23), [BusySpan(startMinutes: 0, endMinutes: 1440)], []),
      ('start after end has nothing', hm(23), hm(22, 30), [], []),
    ];
    for (final (name, from, end, busy, expected) in cases) {
      test(name, () {
        final ws = freeWindowsBetween(fromMinute: from, endMinute: end, busy: busy);
        expect([for (final w in ws) (w.rawStartMinutes, w.rawEndMinutes)], expected);
      });
    }

    test('the shown start rounds up to 5 minutes', () {
      final w = freeWindowsBetween(fromMinute: hm(7, 26), endMinute: hm(9), busy: const []).single;
      expect(w.displayStartMinutes, hm(7, 30));
      expect(w.formattedStart, '7:30');
    });

    test('the minimum is one constant of 30 minutes', () {
      expect(kFreeTogetherMinMinutes, 30);
    });

    test('daylight saving: a window across the spring-forward jump is an hour shorter', () {
      final w = freeWindowsBetween(fromMinute: hm(1), endMinute: hm(4), busy: const [], day: d(2026, 3, 29), zone: const DstZone()).single;
      expect(w.rawEndMinutes - w.rawStartMinutes, 180);
      expect(w.lengthMinutes, 120);
    });

    final labels = <(String, FreeWindow, String)>[
      ('a window in the day', FreeWindow(day: d(2026, 10, 23), rawStartMinutes: hm(17, 30), rawEndMinutes: hm(19, 30), displayStartMinutes: hm(17, 30)), 'Fri 23 · 5:30 to 7:30 PM'),
      ('a window to the end of the day', FreeWindow(day: d(2026, 10, 22), rawStartMinutes: hm(19), rawEndMinutes: hm(23), displayStartMinutes: hm(19)), 'Thu 22 · after 7 PM'),
      ('a window across the halves', FreeWindow(day: d(2026, 10, 24), rawStartMinutes: hm(13, 30), rawEndMinutes: hm(20), displayStartMinutes: hm(13, 30)), 'Sat 24 · 1:30 to 8 PM'),
      ('a whole free day', FreeWindow(day: d(2026, 10, 25), rawStartMinutes: hm(6), rawEndMinutes: hm(23), displayStartMinutes: hm(6)), 'Sun 25 · all day'),
      ('morning to afternoon', FreeWindow(day: d(2026, 10, 25), rawStartMinutes: hm(10), rawEndMinutes: hm(13), displayStartMinutes: hm(10)), 'Sun 25 · 10 AM to 1 PM'),
    ];
    for (final (name, w, expected) in labels) {
      test('label: $name', () => expect(w.label, expected));
    }

    final durations = <(int, String)>[(210, '3h 30 min'), (60, '1h'), (45, '45 min'), (0, '0 min'), (125, '2h 5 min')];
    for (final (m, expected) in durations) {
      test('duration $m is "$expected"', () => expect(formatDuration(m), expected));
    }
    final clocks = <(int, String)>[(hm(19), '7 PM'), (hm(19, 30), '7:30 PM'), (0, '12 AM'), (hm(12), '12 PM'), (hm(6, 5), '6:05 AM')];
    for (final (m, expected) in clocks) {
      test('clock $m is "$expected"', () => expect(formatClock(m), expected));
    }
  });

  group('free_together: the rule', () {
    test('the fixture at 6:30 PM: 8 to 9 PM and after 9:30 PM, ending at Lights out', () {
      final f = V3TimeFixture.today();
      final parents = {for (final r in f.routines) r.id: r};
      final free = computeFreeTogether(
        now: V3TimeFixture.now,
        plans: f.plans.map(PlanInput.fromRow).toList(),
        routines: [
          for (final ev in f.routineEvents)
            RoutineInput.fromRows(ev, parent: parents[ev.routineId], skips: f.skips, overrides: f.ownerOverrides),
        ],
      );
      expect(free.today.dayEndMinute, hm(22, 30));
      expect([for (final w in free.today.windows) w.timeLabel], ['8 to 9 PM', 'after 9:30 PM']);
      expect(free.today.totalMinutes, 120);
    });

    test('Lights out ends the day; without it the day ends at 23:00', () {
      final day = d(2026, 10, 21);
      final now = at(2026, 10, 21, 21);
      final withLights = freeDayFor(day: day, wallNow: now, occurrences: on(day, routines: [routine('l', hm(22, 30), hm(23), title: 'Lights out')]));
      final without = freeDayFor(day: day, wallNow: now, occurrences: const []);
      expect(withLights.dayEndMinute, hm(22, 30));
      expect(withLights.totalMinutes, 90);
      expect(without.dayEndMinute, hm(23));
      expect(without.totalMinutes, 120);
    });

    test("one person's routine blocks together but not that person's partner", () {
      final day = d(2026, 10, 21);
      final occ = on(day, routines: [routine('gym', hm(6), hm(22), owner: ancy)]);
      final now = at(2026, 10, 21, 5);
      expect(freeDayFor(day: day, wallNow: now, occurrences: occ).totalMinutes, 60);
      expect(freeDayFor(day: day, wallNow: now, occurrences: occ, members: {you}).totalMinutes, hm(17));
      expect(freeDayFor(day: day, wallNow: now, occurrences: occ, members: {ancy}).totalMinutes, 60);
    });

    test('all-day plans and big days do not block free time', () {
      final day = d(2026, 10, 23);
      final occ = on(day, plans: [plan('bday', at(2026, 10, 23), at(2026, 10, 23, 23, 59), allDay: true)]);
      expect(freeDayFor(day: day, wallNow: at(2026, 10, 23, 5), occurrences: occ).totalMinutes, hm(17));
    });

    test('at 11:30 PM nothing is left today; tomorrow counts from 6 AM', () {
      final free = computeFreeTogether(now: at(2026, 10, 21, 23, 30), zone: utc);
      expect(free.today.windows, isEmpty);
      expect(free.tomorrow.fromMinute, hm(6));
      expect(free.tomorrow.totalMinutes, hm(17));
    });

    test('just after midnight the day starts at 6 AM', () {
      final free = computeFreeTogether(now: at(2026, 10, 22, 0, 10), zone: utc);
      expect(free.today.fromMinute, hm(6));
      expect(free.today.day, d(2026, 10, 22));
    });

    test('a plan crossing midnight takes the start of tomorrow', () {
      final free = computeFreeTogether(
        now: at(2026, 10, 21, 20),
        plans: [plan('late', at(2026, 10, 21, 22), at(2026, 10, 22, 7))],
        zone: utc,
      );
      expect(free.today.windows.single.timeLabel, '8 to 10 PM');
      expect(free.tomorrow.windows.single.rawStartMinutes, hm(7));
    });

    test('tomorrow: "3h 30 min free after 7 PM"', () {
      final free = computeFreeTogether(
        now: at(2026, 10, 21, 20),
        plans: [plan('work', at(2026, 10, 22, 6), at(2026, 10, 22, 19))],
        routines: [routine('lights', hm(22, 30), hm(23), title: 'Lights out')],
        zone: utc,
      );
      expect(free.tomorrowLine, '3h 30 min free after 7 PM');
    });

    test('no free time tomorrow gives no line', () {
      final free = computeFreeTogether(
        now: at(2026, 10, 21, 20),
        plans: [plan('away', at(2026, 10, 22), at(2026, 10, 23))],
        zone: utc,
      );
      expect(free.tomorrowLine, isNull);
    });

    test('a past day has no free time', () {
      expect(freeDayFor(day: d(2026, 10, 20), wallNow: at(2026, 10, 21, 9), occurrences: const []).windows, isEmpty);
    });
  });

  // -------------------------------------------------------------------------
  group('clashes', () {
    final day = d(2026, 10, 23);
    final cases = <(String, List<PlanInput>, List<RoutineInput>, Set<String>?)>[
      ('two of your plans overlap', [plan('a', at(2026, 10, 23, 19), at(2026, 10, 23, 21), owner: you), plan('b', at(2026, 10, 23, 20), at(2026, 10, 23, 20, 30), owner: you)], [], {you}),
      ('your plan and her plan overlap: no clash', [plan('a', at(2026, 10, 23, 19), at(2026, 10, 23, 21), owner: you), plan('b', at(2026, 10, 23, 20), at(2026, 10, 23, 21), owner: ancy)], [], null),
      ('a plan for both overlaps her plan', [plan('a', at(2026, 10, 23, 19), at(2026, 10, 23, 21)), plan('b', at(2026, 10, 23, 20), at(2026, 10, 23, 21), owner: ancy)], [], {ancy}),
      ('two plans for both', [plan('a', at(2026, 10, 23, 19), at(2026, 10, 23, 21)), plan('b', at(2026, 10, 23, 20), at(2026, 10, 23, 22))], [], {you, ancy}),
      ('back to back is not a clash', [plan('a', at(2026, 10, 23, 19), at(2026, 10, 23, 20)), plan('b', at(2026, 10, 23, 20), at(2026, 10, 23, 21))], [], null),
      ('a routine never clashes', [plan('a', at(2026, 10, 23, 19), at(2026, 10, 23, 21))], [routine('dinner', hm(20), hm(20, 45))], null),
      ('an all-day big day never clashes', [plan('a', at(2026, 10, 23, 19), at(2026, 10, 23, 21)), plan('bday', at(2026, 10, 23), at(2026, 10, 23, 23, 59), allDay: true)], [], null),
      ('a plan from last night still running clashes', [plan('late', at(2026, 10, 22, 23), at(2026, 10, 23, 1), owner: you), plan('early', at(2026, 10, 23, 0, 30), at(2026, 10, 23, 1, 30), owner: you)], [], {you}),
    ];
    for (final (name, plans, routines, people) in cases) {
      test(name, () {
        final clashes = clashesOnDay(day: day, occurrences: on(day, plans: plans, routines: routines), household: household);
        if (people == null) {
          expect(clashes, isEmpty);
        } else {
          expect(clashes.first.people, people);
        }
      });
    }

    test('the fixture Fri 23 clash: your weekly call inside the plan for both', () {
      final f = V3TimeFixture.today();
      final clashes = clashesOnDay(
        day: day,
        occurrences: occurrencesForDay(day: day, plans: f.plans.map(PlanInput.fromRow).toList(), zone: CoveTimeZone.device),
        household: const [V3TimeFixture.youId, V3TimeFixture.ancyId],
      );
      expect(clashes.length, 1);
      expect({clashes.first.first.sourceId, clashes.first.second.sourceId}, {'plan_clash_a', 'plan_clash_b'});
      expect(clashes.first.people, {V3TimeFixture.youId});
    });

    test('a proposed plan for both at 8 PM on Fri 23: both busy, four nearest windows', () {
      final plans = [plan('dinner', at(2026, 10, 23, 19, 30), at(2026, 10, 23, 23))];
      final check = checkProposedPlan(
        proposal: ProposedPlan(day: day, startMinute: hm(20), endMinute: hm(21)),
        plans: plans,
        routines: [routine('work', hm(6), hm(17, 30), frequency: RoutineFrequency.days, days: [1, 2, 3, 4, 5])],
        household: household,
        now: at(2026, 10, 22, 9),
        zone: utc,
      );
      expect(check.hasClash, isTrue);
      expect(check.busyPeople, {you, ancy});
      expect(check.nearestFree.map((w) => w.label), [
        'Thu 22 · after 5:30 PM',
        'Fri 23 · 5:30 to 7:30 PM',
        'Sat 24 · all day',
        'Sun 25 · all day',
      ]);
    });

    test('a proposed plan for you only says only you are busy', () {
      final check = checkProposedPlan(
        proposal: ProposedPlan(day: day, startMinute: hm(20), endMinute: hm(21), owner: you),
        plans: [plan('a', at(2026, 10, 23, 19), at(2026, 10, 23, 21))],
        routines: const [],
        household: household,
        now: at(2026, 10, 22, 9),
        zone: utc,
      );
      expect(check.busyPeople, {you});
    });

    test('a proposed plan with nothing in the way has no clash and no suggestions', () {
      final check = checkProposedPlan(
        proposal: ProposedPlan(day: day, startMinute: hm(20), endMinute: hm(21)),
        plans: [plan('a', at(2026, 10, 23, 19), at(2026, 10, 23, 20), owner: ancy)],
        routines: const [],
        household: household,
        now: at(2026, 10, 22, 9),
        zone: utc,
      );
      expect(check.hasClash, isFalse);
      expect(check.nearestFree, isEmpty);
    });

    test('moving a plan never clashes with itself', () {
      final check = checkProposedPlan(
        proposal: ProposedPlan(day: day, startMinute: hm(19, 30), endMinute: hm(20, 30), planId: 'a'),
        plans: [plan('a', at(2026, 10, 23, 19), at(2026, 10, 23, 20))],
        routines: const [],
        household: household,
        now: at(2026, 10, 22, 9),
        zone: utc,
      );
      expect(check.hasClash, isFalse);
    });
  });

  // -------------------------------------------------------------------------
  group('fill the gaps', () {
    final today = d(2026, 10, 21);
    FreeTogether free({required bool todayFree, bool tomorrowFree = true}) => FreeTogether(
          today: FreeDay(day: today, fromMinute: hm(19), dayEndMinute: hm(23), windows: [
            if (todayFree) FreeWindow(day: today, rawStartMinutes: hm(19, 30), rawEndMinutes: hm(20), displayStartMinutes: hm(19, 30)),
          ]),
          tomorrow: FreeDay(day: addDays(today, 1), fromMinute: hm(6), dayEndMinute: hm(23), windows: [
            if (tomorrowFree) FreeWindow(day: addDays(today, 1), rawStartMinutes: hm(19), rawEndMinutes: hm(22, 30), displayStartMinutes: hm(19)),
          ]),
        );

    final routineOcc = on(today, routines: [
      routine('meals', hm(18), hm(18, 20), owner: you),
      routine('purifier', hm(11), hm(11, 15), owner: ancy),
      routine('later', hm(21), hm(21, 30), owner: you),
      routine('ticked', hm(7), hm(7, 10), owner: you),
    ]);
    final jobs = fillTheGapsCandidates(
      today: today,
      nowMinute: hm(19),
      member: you,
      bills: [
        GapBill(id: 'gas', name: 'Gas', dueDate: d(2026, 10, 23)),
        GapBill(id: 'paid', name: 'Paid', dueDate: d(2026, 10, 22), isPaid: true),
        GapBill(id: 'far', name: 'Far', dueDate: d(2026, 10, 26)),
        GapBill(id: 'late', name: 'Late', dueDate: d(2026, 10, 18)),
      ],
      todaysOccurrences: routineOcc,
      tickedRoutineIds: {'ticked'},
      todos: const [
        GapTodo(id: 'shelf', title: 'Fix the shelf', estimateMinutes: 45),
        GapTodo(id: 'none', title: 'No estimate'),
        GapTodo(id: 'big', title: 'Paint the room', estimateMinutes: 600),
        GapTodo(id: 'done', title: 'Fixed', estimateMinutes: 5, isDone: true),
      ],
    );

    final cases = <(String, String, bool)>[
      ('a bill due in 2 days is in', 'gas', true),
      ('an overdue bill is in', 'late', true),
      ('a paid bill is out', 'paid', false),
      ('a bill due in 5 days is out', 'far', false),
      ('your due routine job is in', 'meals', true),
      ("her routine job is out of yours", 'purifier', false),
      ('a routine whose time has not come is out', 'later', false),
      ('a ticked routine is out', 'ticked', false),
      ('a to-do with an estimate is in', 'shelf', true),
      ('a to-do with no estimate is out', 'none', false),
      ('a done to-do is out', 'done', false),
    ];
    for (final (name, id, expected) in cases) {
      test(name, () => expect(jobs.any((j) => j.id == id), expected));
    }

    test('shortest first, today when it fits, else tomorrow', () {
      final matches = fillTheGaps(jobs: jobs, free: free(todayFree: true));
      expect([for (final m in matches) (m.job.id, m.isTomorrow)], [
        ('gas', false),
        ('late', false),
        ('meals', false),
        ('shelf', true),
      ]);
      expect(matches.first.job.minutes, kFillGapsBillMinutes);
      // V3.8d: a to-do longer than every gap is never offered.
      expect(matches.any((m) => m.job.id == 'big'), isFalse);
    });

    test('nothing free today: everything says tomorrow', () {
      final matches = fillTheGaps(jobs: jobs, free: free(todayFree: false));
      expect(matches.every((m) => m.isTomorrow), isTrue);
    });

    test('nothing fits either day: nothing offered', () {
      expect(fillTheGaps(jobs: jobs, free: free(todayFree: false, tomorrowFree: false)), isEmpty);
    });
  });

  // -------------------------------------------------------------------------
  group('time bought', () {
    test('the frames: Cook 22h and House help 18h make 40h for ₹16,500', () {
      final bills = V3TimeFixture.today().bills.map(TimeBoughtBill.fromRow).whereType<TimeBoughtBill>();
      final t = TimeBought.of(bills);
      expect(t.totalMinutes, 40 * 60);
      expect(t.hoursLabel, '40h');
      expect(t.totalMonthlyAmount, 16500);
      expect(t.forAmountLine, 'for ₹16,500 a month');
      expect(t.buysLine, '₹16,500 buys you 40 hours');
      expect(t.bills.firstWhere((b) => b.name == 'Cook').aboutLine, 'About 22 hours a month');
      expect(t.bills.firstWhere((b) => b.name == 'House help').aboutLine, 'About 18 hours a month');
    });

    final cases = <(String, List<TimeBoughtBill>, int, double)>[
      ('nothing typed', [const TimeBoughtBill(id: 'a', name: 'A', monthlyAmount: 900)], 0, 0),
      ('minutes round to hours', [const TimeBoughtBill(id: 'a', name: 'A', monthlyAmount: 900, minutesPerMonth: 90)], 2, 900),
      ('two bills add up', [const TimeBoughtBill(id: 'a', name: 'A', monthlyAmount: 1000, minutesPerMonth: 600), const TimeBoughtBill(id: 'b', name: 'B', monthlyAmount: 500, minutesPerMonth: 300)], 15, 1500),
    ];
    for (final (name, bills, hours, amount) in cases) {
      test(name, () {
        final t = TimeBought.of(bills);
        expect(t.totalHours, hours);
        expect(t.totalMonthlyAmount, amount);
      });
    }

    test('a closed bill, an inactive bill or one with no hours does not count; a yearly bill counts by month', () {
      final cook = V3TimeFixture.today().bills.firstWhere((b) => b.id == 'u9');
      expect(TimeBoughtBill.fromRow(cook.copyWith(isActive: false)), isNull);
      expect(TimeBoughtBill.fromRow(cook.copyWith(closedAt: Value(DateTime(2026, 10, 1)))), isNull);
      expect(TimeBoughtBill.fromRow(cook.copyWith(timeBoughtMinutesPerMonth: const Value(null))), isNull);
      expect(TimeBoughtBill.fromRow(cook.copyWith(billingCycle: 'yearly', amount: 12000))!.monthlyAmount, 1000);
    });

    test('one hour reads "About 1 hour a month"', () => expect(aboutHoursLine(1), 'About 1 hour a month'));
  });

  // -------------------------------------------------------------------------
  group('habits: day streak', () {
    final today = d(2026, 10, 21); // Wednesday
    final cases = <(String, HabitInput, List<String>, int)>[
      ('kept every day for 5 days', habit('h', started: d(2026, 10, 17)), [...everyDay(d(2026, 10, 17), today)], 5),
      ('today not kept yet does not break it', habit('h', started: d(2026, 10, 17)), [...everyDay(d(2026, 10, 17), d(2026, 10, 20))], 4),
      ('started today and kept starts at 1', habit('h', started: today), [isoDate(today)], 1),
      ('started today and not kept is 0', habit('h', started: today), [], 0),
      ('custom days skip the days off', habit('h', started: d(2026, 10, 12), days: {1, 3, 5}), ['2026-10-12', '2026-10-14', '2026-10-16', '2026-10-19', '2026-10-21'], 5),
      ('weekdays: the weekend does not break it', habit('h', started: d(2026, 10, 15), days: {1, 2, 3, 4, 5}), ['2026-10-15', '2026-10-16', '2026-10-19', '2026-10-20'], 4),
    ];
    for (final (name, h, kept, expected) in cases) {
      test(name, () {
        final keeps = HabitKeeps.of({h.id: {you: kept}});
        expect(dayStreak(habit: h, member: you, today: today, keeps: keeps).current, expected);
      });
    }

    test('a miss with no rest day ends the streak', () {
      final h = habit('h', started: d(2026, 10, 10));
      final keeps = HabitKeeps.of({'h': {you: [...everyDay(d(2026, 10, 10), today, except: {d(2026, 10, 18)})]}});
      final s = dayStreak(habit: h, member: you, today: today, keeps: keeps);
      expect(s.current, 3);
      expect(s.since, d(2026, 10, 19));
      expect(s.best, 8);
    });

    test('a miss covered by a rest day keeps the streak and counts in it', () {
      final h = habit('h', started: d(2026, 10, 10));
      final keeps = HabitKeeps.of({'h': {you: [...everyDay(d(2026, 10, 10), today, except: {d(2026, 10, 18)})]}});
      final rest = resolveRestDays(habits: [h], member: you, keeps: keeps, today: today);
      expect(rest.toRecord, [d(2026, 10, 18)]);
      final s = dayStreak(habit: h, member: you, today: today, keeps: keeps, rest: rest);
      expect(s.current, 12);
      expect(s.since, d(2026, 10, 10));
    });

    test('the frame: 23 days in a row since Tue 29 Sep, 59 of 66 kept, 7 to go', () {
      final h = habit('walk', started: d(2026, 8, 13));
      final misses = {
        d(2026, 8, 20), d(2026, 8, 21), d(2026, 8, 22), d(2026, 8, 23),
        d(2026, 9, 5), d(2026, 9, 6), d(2026, 9, 7),
        d(2026, 9, 26), d(2026, 9, 27), d(2026, 9, 28),
        d(2026, 10, 1),
      };
      final keeps = HabitKeeps.of({'walk': {you: [...everyDay(d(2026, 8, 13), today, except: misses)]}});
      final rest = resolveRestDays(habits: [h], member: you, keeps: keeps, today: today);
      final s = dayStreak(habit: h, member: you, today: today, keeps: keeps, rest: rest);
      expect(s.current, 23);
      expect(s.since, d(2026, 9, 29));
      expect(s.best, 23);
      final sticks = habitSticks(habit: h, member: you, today: today, keeps: keeps)!;
      expect(sticks.kept, 59);
      expect(sticks.toGo, 7);
      expect(rest.leftIn(2026, 10), 1);
      expect(keptThisMonth(habit: h, member: you, today: today, keeps: keeps), const KeptCount(20, 21));
    });
  });

  group('habits: rest days', () {
    test('two a month, spent on their own in date order; the third miss breaks', () {
      final h = habit('h', started: d(2026, 10, 1));
      final today = d(2026, 10, 21);
      final keeps = HabitKeeps.of({'h': {you: [...everyDay(d(2026, 10, 1), today, except: {d(2026, 10, 5), d(2026, 10, 9), d(2026, 10, 15)})]}});
      final rest = resolveRestDays(habits: [h], member: you, keeps: keeps, today: today);
      expect(rest.dates, {'2026-10-05', '2026-10-09'});
      expect(rest.leftIn(2026, 10), 0);
      expect(dayStreak(habit: h, member: you, today: today, keeps: keeps, rest: rest).current, 6);
    });

    test('a rest day spent on the last day of the month is that month\'s', () {
      final h = habit('h', started: d(2026, 10, 25));
      final today = d(2026, 11, 2);
      final keeps = HabitKeeps.of({'h': {you: [...everyDay(d(2026, 10, 25), today, except: {d(2026, 10, 31)})]}});
      final rest = resolveRestDays(habits: [h], member: you, keeps: keeps, today: today);
      expect(rest.toRecord, [d(2026, 10, 31)]);
      expect(rest.usedIn(2026, 10), 1);
      expect(rest.leftIn(2026, 11), 2);
      expect(dayStreak(habit: h, member: you, today: today, keeps: keeps, rest: rest).current, 9);
    });

    test('recorded rest days count and never go past the month\'s two', () {
      final h = habit('h', started: d(2026, 10, 1));
      final today = d(2026, 10, 21);
      final keeps = HabitKeeps.of({'h': {you: [...everyDay(d(2026, 10, 1), today, except: {d(2026, 10, 12)})]}});
      final rest = resolveRestDays(habits: [h], member: you, keeps: keeps, today: today, recorded: ['2026-10-02', '2026-10-03', '2026-10-04']);
      expect(rest.dates, {'2026-10-02', '2026-10-03'});
      expect(rest.toRecord, isEmpty);
      expect(rest.leftIn(2026, 10), 0);
    });

    test('one rest day covers every habit missed that day', () {
      final a = habit('a', started: d(2026, 10, 1));
      final b = habit('b', started: d(2026, 10, 1));
      final today = d(2026, 10, 10);
      final keeps = HabitKeeps.of({
        'a': {you: [...everyDay(d(2026, 10, 1), today, except: {d(2026, 10, 5)})]},
        'b': {you: [...everyDay(d(2026, 10, 1), today, except: {d(2026, 10, 5)})]},
      });
      final rest = resolveRestDays(habits: [a, b], member: you, keeps: keeps, today: today);
      expect(rest.dates, {'2026-10-05'});
    });

    test("each person has their own rest days", () {
      final h = habit('h', started: d(2026, 10, 1), withBoth: true);
      final today = d(2026, 10, 10);
      final keeps = HabitKeeps.of({'h': {you: [...everyDay(d(2026, 10, 1), today)], ancy: [...everyDay(d(2026, 10, 1), today, except: {d(2026, 10, 3)})]}});
      expect(resolveRestDays(habits: [h], member: you, keeps: keeps, today: today).dates, isEmpty);
      expect(resolveRestDays(habits: [h], member: ancy, keeps: keeps, today: today).dates, {'2026-10-03'});
    });

    test('today is never spent as a rest day', () {
      final h = habit('h', started: d(2026, 10, 1));
      final today = d(2026, 10, 10);
      final keeps = HabitKeeps.of({'h': {you: [...everyDay(d(2026, 10, 1), d(2026, 10, 9))]}});
      expect(resolveRestDays(habits: [h], member: you, keeps: keeps, today: today).dates, isEmpty);
    });
  });

  group('habits: paused', () {
    final today = d(2026, 10, 21);
    test('paused days are not misses, and it resumes counting', () {
      final h = habit('h', started: d(2026, 10, 1), pauses: [HabitPause(from: d(2026, 10, 10), until: d(2026, 10, 15))]);
      final keeps = HabitKeeps.of({'h': {you: [...everyDay(d(2026, 10, 1), d(2026, 10, 9)), ...everyDay(d(2026, 10, 15), today)]}});
      final rest = resolveRestDays(habits: [h], member: you, keeps: keeps, today: today);
      expect(rest.dates, isEmpty);
      expect(dayStreak(habit: h, member: you, today: today, keeps: keeps, rest: rest).current, 16);
      expect(habitDayStatus(habit: h, member: you, day: d(2026, 10, 12), today: today, keeps: keeps), HabitDayStatus.paused);
      expect(keptThisMonth(habit: h, member: you, today: today, keeps: keeps), const KeptCount(16, 16));
    });

    test('with only "paused until", the pause runs back to the day after the last keep', () {
      final h = habit('h', started: d(2026, 10, 1), pauses: [HabitPause(until: d(2026, 10, 15))]);
      final keeps = HabitKeeps.of({'h': {you: [...everyDay(d(2026, 10, 1), d(2026, 10, 9)), ...everyDay(d(2026, 10, 15), today)]}});
      expect(isPausedOn(h, you, d(2026, 10, 9), keeps), isFalse);
      expect(isPausedOn(h, you, d(2026, 10, 10), keeps), isTrue);
      expect(isPausedOn(h, you, d(2026, 10, 15), keeps), isFalse);
    });

    test('still paused today: no misses, streak kept', () {
      final h = habit('h', started: d(2026, 10, 1), pauses: [HabitPause(from: d(2026, 10, 18), until: d(2026, 10, 25))]);
      final keeps = HabitKeeps.of({'h': {you: [...everyDay(d(2026, 10, 1), d(2026, 10, 17))]}});
      expect(dayStreak(habit: h, member: you, today: today, keeps: keeps).current, 17);
      expect(habitsLeftToday(habits: [h], member: you, today: today, keeps: keeps), isEmpty);
    });
  });

  group('habits: week streak', () {
    // Gym, 3 a week, started Mon 31 Aug 2026.
    final gym = habit('gym', kind: HabitKind.timesAWeek, timesAWeek: 3, started: d(2026, 8, 31));
    List<String> weeks(List<int> perWeek, {DateTime? firstMonday}) {
      final out = <String>[];
      var monday = firstMonday ?? d(2026, 8, 31);
      for (final n in perWeek) {
        for (var i = 0; i < n; i++) {
          out.add(isoDate(addDays(monday, i * 2)));
        }
        monday = addDays(monday, 7);
      }
      return out;
    }

    final cases = <(String, List<int>, DateTime, int, int)>[
      ('every week met, this week in progress', [3, 3, 3, 3, 3, 3, 3, 1], d(2026, 10, 21), 7, 7),
      ('this week already met counts', [3, 3, 3, 3, 3, 3, 3, 3], d(2026, 10, 23), 8, 8),
      ('a missed week ends it', [3, 3, 1, 3, 3, 3, 3, 3, 0], d(2026, 10, 27), 5, 5),
      ('the best stays', [3, 3, 3, 3, 3, 0, 3, 3, 0], d(2026, 10, 27), 2, 5),
    ];
    for (final (name, perWeek, today, current, best) in cases) {
      test(name, () {
        final keeps = HabitKeeps.of({'gym': {you: weeks(perWeek)}});
        final s = weekStreak(habit: gym, member: you, today: today, keeps: keeps);
        expect((s.current, s.best), (current, best));
      });
    }

    test('meets its target on Sunday night: the week counts', () {
      final keeps = HabitKeeps.of({'gym': {you: ['2026-08-31', '2026-09-02', '2026-09-06']}});
      expect(weekStreak(habit: gym, member: you, today: d(2026, 9, 6), keeps: keeps).current, 1);
      expect(weekStreak(habit: gym, member: you, today: d(2026, 9, 7), keeps: keeps).current, 1);
      expect(weekStreak(habit: gym, member: you, today: d(2026, 9, 7), keeps: keeps).since, d(2026, 8, 31));
    });

    test('a week habit made mid-week: the short first week is not a miss', () {
      final h = habit('g', kind: HabitKind.timesAWeek, timesAWeek: 3, started: d(2026, 10, 8)); // Thursday
      final keeps = HabitKeeps.of({'g': {you: ['2026-10-09', '2026-10-12', '2026-10-14', '2026-10-16']}});
      final s = weekStreak(habit: h, member: you, today: d(2026, 10, 21), keeps: keeps);
      expect(s.current, 1);
      expect(s.since, d(2026, 10, 12));
    });

    test('sessions: this month, last 10 weeks, more needed by Sunday', () {
      final keeps = HabitKeeps.of({'gym': {you: weeks([3, 3, 3, 3, 3, 3, 3, 2])}});
      final today = d(2026, 10, 21);
      expect(sessionsThisMonth(habit: gym, member: you, today: today, keeps: keeps), 9);
      expect(sessionsInLastWeeks(habit: gym, member: you, today: today, keeps: keeps), 23);
      expect(sessionsLeftThisWeek(habit: gym, member: you, today: today, keeps: keeps), 1);
      expect(habitSticks(habit: gym, member: you, today: today, keeps: keeps), isNull);
    });

    test('a paused week is not a miss', () {
      final h = habit('g', kind: HabitKind.timesAWeek, timesAWeek: 3, started: d(2026, 8, 31), pauses: [HabitPause(from: d(2026, 9, 14), until: d(2026, 9, 21))]);
      final keeps = HabitKeeps.of({'g': {you: weeks([3, 3, 0, 3])}});
      expect(weekStreak(habit: h, member: you, today: d(2026, 9, 27), keeps: keeps).current, 3);
    });
  });

  group('habits: counts, dots, grid', () {
    final today = d(2026, 10, 21);

    test('the frame: kept in October 21 of 21, with Ancy 18 of 21', () {
      final f = V3TimeFixture.today();
      final walk = HabitInput.fromRow(f.habits.firstWhere((h) => h.id == 'h_walk'))!;
      final ancyDays = [...everyDay(d(2026, 10, 1), today, except: {d(2026, 10, 3), d(2026, 10, 10), d(2026, 10, 17)})];
      final keeps = HabitKeeps.fromCheckins([
        ...f.checkins,
        for (final day in ancyDays)
          LocalHabitCheckin(id: 'a$day', homeId: 'h', habitId: 'h_walk', checkinDate: day, memberId: V3TimeFixture.ancyId, createdAt: DateTime(2026, 10, 1)),
      ]);
      expect(keptThisMonth(habit: walk, member: V3TimeFixture.youId, today: today, keeps: keeps).toString(), '21 of 21');
      expect(keptTogetherThisMonth(habit: walk, member: V3TimeFixture.youId, partner: V3TimeFixture.ancyId, today: today, keeps: keeps).toString(), '18 of 21');
    });

    test('kept this month before today is kept leaves today out', () {
      final h = habit('h', started: d(2026, 10, 1));
      final keeps = HabitKeeps.of({'h': {you: [...everyDay(d(2026, 10, 1), d(2026, 10, 20))]}});
      expect(keptThisMonth(habit: h, member: you, today: today, keeps: keeps), const KeptCount(20, 20));
    });

    test('this week: M T W kept is 3 of 3 so far', () {
      final h = habit('h', started: d(2026, 9, 1));
      final keeps = HabitKeeps.of({'h': {you: ['2026-10-19', '2026-10-20', '2026-10-21']}});
      expect(weekDots(habit: h, member: you, today: today, keeps: keeps), [
        HabitDayStatus.kept,
        HabitDayStatus.kept,
        HabitDayStatus.kept,
        HabitDayStatus.future,
        HabitDayStatus.future,
        HabitDayStatus.future,
        HabitDayStatus.future,
      ]);
      expect(keptThisWeek(habit: h, member: you, today: today, keeps: keeps).toString(), '3 of 3');
    });

    test('a habit made mid-week: the days before it are not due', () {
      final h = habit('h', started: d(2026, 10, 21));
      final dots = weekDots(habit: h, member: you, today: today, keeps: HabitKeeps.of({}));
      expect(dots.take(3), [HabitDayStatus.notDue, HabitDayStatus.notDue, HabitDayStatus.pending]);
    });

    test('a week habit\'s dots: kept, today waiting', () {
      final g = habit('g', kind: HabitKind.timesAWeek, timesAWeek: 3, started: d(2026, 9, 1));
      final dots = weekDots(habit: g, member: you, today: today, keeps: HabitKeeps.of({'g': {you: ['2026-10-19', '2026-10-20']}}));
      expect(dots.take(4), [HabitDayStatus.kept, HabitDayStatus.kept, HabitDayStatus.pending, HabitDayStatus.future]);
    });

    final hs = [
      habit('a', started: d(2026, 10, 1)),
      habit('b', started: d(2026, 10, 1)),
      habit('c', started: d(2026, 10, 1)),
      habit('wknd', started: d(2026, 10, 1), days: {6, 7}),
    ];
    final levels = <(String, DateTime, Map<String, List<String>>, Set<String>, HabitDayLevel)>[
      ('all kept', d(2026, 10, 5), {'a': ['2026-10-05'], 'b': ['2026-10-05'], 'c': ['2026-10-05']}, {}, HabitDayLevel.all),
      ('two of three is most', d(2026, 10, 5), {'a': ['2026-10-05'], 'b': ['2026-10-05']}, {}, HabitDayLevel.most),
      ('one of three is some', d(2026, 10, 5), {'a': ['2026-10-05']}, {}, HabitDayLevel.some),
      ('none kept', d(2026, 10, 5), {}, {}, HabitDayLevel.none),
      ('two of four is most', d(2026, 10, 10), {'a': ['2026-10-10'], 'b': ['2026-10-10']}, {}, HabitDayLevel.most),
      ('a rest day shows as rest', d(2026, 10, 5), {'a': ['2026-10-05']}, {'2026-10-05'}, HabitDayLevel.rest),
      ('a future day', d(2026, 10, 25), {}, {}, HabitDayLevel.future),
      ('before any habit', d(2026, 9, 30), {}, {}, HabitDayLevel.noHabits),
    ];
    for (final (name, day, kept, restDates, expected) in levels) {
      test('month grid: $name', () {
        final keeps = HabitKeeps.of({for (final e in kept.entries) e.key: {you: e.value}});
        final rest = RestDays(dates: restDates, toRecord: const []);
        expect(habitDayLevel(habits: hs, member: you, day: day, today: today, keeps: keeps, rest: rest), expected);
      });
    }

    test('the month grid has one level per day', () {
      expect(monthGrid(habits: hs, member: you, year: 2026, month: 10, today: today, keeps: HabitKeeps.of({})).length, 31);
      expect(monthGrid(habits: hs, member: you, year: 2028, month: 2, today: today, keeps: HabitKeeps.of({})).length, 29);
    });

    test('every habit kept: 17 days in a row, today waiting on one', () {
      final a = habit('walk', started: d(2026, 9, 1), when: hm(7));
      final b = habit('read', started: d(2026, 9, 1), when: hm(22));
      final keeps = HabitKeeps.of({
        'walk': {you: [...everyDay(d(2026, 9, 1), today)]},
        'read': {you: [...everyDay(d(2026, 9, 1), d(2026, 10, 20), except: {d(2026, 10, 1), d(2026, 10, 2), d(2026, 10, 3)})]},
      });
      final rest = resolveRestDays(habits: [a, b], member: you, keeps: keeps, today: today);
      final s = everyHabitStreak(habits: [a, b], member: you, today: today, keeps: keeps, rest: rest);
      expect(s.current, 17);
      expect(s.since, d(2026, 10, 4));
      final left = habitsLeftToday(habits: [a, b], member: you, today: today, keeps: keeps);
      expect(oneLeftLine(left), '1 left: read at 10 PM keeps it going.');
    });

    test('every habit kept: week habits and partner habits do not count', () {
      final a = habit('walk', started: d(2026, 10, 15));
      final g = habit('gym', kind: HabitKind.timesAWeek, timesAWeek: 3, started: d(2026, 10, 1));
      final hers = habit('hers', owner: ancy, started: d(2026, 10, 1));
      final keeps = HabitKeeps.of({'walk': {you: [...everyDay(d(2026, 10, 15), today)]}});
      expect(everyHabitStreak(habits: [a, g, hers], member: you, today: today, keeps: keeps).current, 7);
    });

    test('two or none left: no "1 left" line', () {
      expect(oneLeftLine(const []), isNull);
      expect(oneLeftLine([habit('a', started: today), habit('b', started: today)]), isNull);
    });

    test('Habit sticks shows on the day kept reaches 66', () {
      final h = habit('h', started: d(2026, 8, 17));
      final keeps = HabitKeeps.of({'h': {you: [...everyDay(d(2026, 8, 17), today)]}});
      expect(habitSticks(habit: h, member: you, today: today, keeps: keeps)!.kept, 66);
      expect(habitSticksToday(habit: h, member: you, today: today, keeps: keeps), isTrue);
      expect(habitSticksToday(habit: h, member: you, today: addDays(today, 1), keeps: keeps), isFalse);
    });
  });

  group('habits: rows', () {
    LocalHabit row(String cadence, {int target = 7, String? custom, String? paused, bool archived = false, int? when}) => LocalHabit(
          id: 'h',
          homeId: 'home',
          name: 'H',
          cadence: cadence,
          targetDaysPerWeek: target,
          isArchived: archived,
          createdAt: DateTime(2026, 9, 1, 9),
          createdBy: you,
          customDaysJson: custom,
          pausedUntil: paused,
          whenMinutes: when,
        );

    final cases = <(String, LocalHabit, HabitKind, Set<int>, int, int?)>[
      ('every day with a v2 time', row('daily@07:00'), HabitKind.days, {1, 2, 3, 4, 5, 6, 7}, 0, hm(7)),
      ('times a week', row('times_a_week', target: 3), HabitKind.timesAWeek, {1, 2, 3, 4, 5, 6, 7}, 3, null),
      ('custom days from the v3 column', row('custom:1,3,5@07:00', custom: '[1,3,5]'), HabitKind.days, {1, 3, 5}, 0, hm(7)),
      ('v2 weekly on Saturday is 1 a week (Saba, 4 Dec 2026)', row('weekly:6', target: 1), HabitKind.timesAWeek, {6}, 1, null),
      ('a private v2 habit (negative target)', row('times_a_week', target: -4), HabitKind.timesAWeek, {1, 2, 3, 4, 5, 6, 7}, 4, null),
      ('whenMinutes wins over the v2 time', row('daily@07:00', when: hm(8)), HabitKind.days, {1, 2, 3, 4, 5, 6, 7}, 0, hm(8)),
    ];
    for (final (name, r, kind, days, times, whenAt) in cases) {
      test(name, () {
        final h = HabitInput.fromRow(r)!;
        expect(h.kind, kind);
        expect(h.days, days);
        expect((h.timesAWeek, h.whenMinutes), (times, whenAt));
        expect(h.startedOn, d(2026, 9, 1));
      });
    }

    test('archived habits are left out; paused until becomes a pause', () {
      expect(HabitInput.fromRow(row('daily', archived: true)), isNull);
      expect(HabitInput.fromRow(row('daily', paused: '2026-10-25'))!.pauses.single.until, d(2026, 10, 25));
    });
  });
}
