// V3.21t item 3: Free together across a whole day on a fixed clock, every
// five minutes from 00:00 to 23:55, against a table of expected ranges.
// No flicker at a boundary (the shown window only moves forward, and only
// when its end passes), never a window under 30 minutes, and the headline
// agrees with the widget: inside a window it names the window's end
// (V3.21y), before one it counts from now as it did in alpha.12.
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_time_widgets_data.dart';
import 'package:cove/v3/time/free_together.dart';
import 'package:cove/v3/time/time_format.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:flutter_test/flutter_test.dart';

const _me = 'user_saba';
const _utc = CoveTimeZone.fixed(Duration.zero);
final _created = DateTime.utc(2026, 9, 1);

/// Wednesday 21 October 2026, minute [m] of the day (UTC wall time).
DateTime _t(int m, [int s = 0]) =>
    DateTime.utc(2026, 10, 21).add(Duration(minutes: m, seconds: s));

int _hm(int h, [int m = 0]) => h * 60 + m;

class _Day {
  final plans = <LocalCalendarEvent>[];
  final routines = <LocalRoutine>[];
  final events = <LocalRoutineEvent>[];

  void plan(String id, int s, int e, {bool allDay = false}) =>
      plans.add(LocalCalendarEvent(
        id: id,
        homeId: 'h',
        title: 'Plan $id',
        startTime: allDay ? _t(0) : _t(s),
        endTime: allDay ? _t(1440) : _t(e),
        isAllDay: allDay,
        createdAt: _created,
        createdBy: _me,
        owner: 'both',
      ));

  void routine(String id, String title, int start, int takes) {
    routines.add(LocalRoutine(
      id: 'r_$id',
      homeId: 'h',
      name: title,
      daysJson: '[1,2,3,4,5,6,7]',
      createdAt: _created,
    ));
    events.add(LocalRoutineEvent(
      id: id,
      routineId: 'r_$id',
      homeId: 'h',
      title: title,
      startMinutes: start,
      endMinutes: start + takes,
      createdAt: _created,
      owner: 'both',
      frequency: 'daily',
      showOnCalendar: true,
      isActive: true,
    ));
  }

  V3TimeSources get sources => V3TimeSources(
        plans: plans,
        routines: routines,
        routineEvents: events,
        ticks: const [],
      );

  V3FreeTogetherWidgetData at(DateTime now) =>
      buildFreeTogetherWidgetData(sources: sources, now: now, zone: _utc);
}

/// One row of the expected table: from [from] (inclusive) to [to]
/// (exclusive), the widget shows [big] with [line] and [windows].
class _Row {
  final int from;
  final int to;
  final String big;
  final String line;
  final List<int> windows;
  const _Row(this.from, this.to, this.big, this.line, this.windows);
}

/// The busy day:
///   06:00-07:00 plan, 07:40-08:00 plan, 08:25-13:00 plans,
///   17:00-18:02 plan, 21:00-21:20 plan, Lights out at 21:50.
/// Raw windows of the rule (from 06:00): 07:00-07:40 (40 min),
///   [08:00-08:25 is 25 min: never a window], 13:00-17:00 (240),
///   18:02-21:00 (178, shown from 18:05), 21:20-21:50 (exactly 30).
_Day _busyDay() => _Day()
  ..plan('a', _hm(6), _hm(7))
  ..plan('b', _hm(7, 40), _hm(8))
  ..plan('c', _hm(8, 25), _hm(9))
  ..plan('d', _hm(9), _hm(13))
  ..plan('e', _hm(17), _hm(18, 2))
  ..plan('f', _hm(21), _hm(21, 20))
  ..routine('lo', 'Lights out', _hm(21, 50), 20);

const _busyTable = <_Row>[
  _Row(0, 460, '7 to 7:40 AM', 'Today · 4 gaps', [40, 240, 178, 30]),
  _Row(460, 1020, '1 to 5 PM', 'Today · 3 gaps', [240, 178, 30]),
  _Row(1020, 1260, '6:05 to 9 PM', 'Today · 2 gaps', [178, 30]),
  _Row(1260, 1310, '9:20 to 9:50 PM', 'Today · 1 short gap', [30]),
  _Row(1310, 1440, '0 min', 'Today · 0 gaps', []),
];

/// Ancy's example (14 Dec): busy to 13:00, free 13:00-17:00, an event to
/// 18:00, the next at 21:00.
_Day _ancyDay() => _Day()
  ..plan('am', _hm(6), _hm(13))
  ..plan('e1', _hm(17), _hm(18))
  ..plan('e2', _hm(21), _hm(23));

const _ancyTable = <_Row>[
  _Row(0, 1020, '1 to 5 PM', 'Today · 2 gaps', [240, 180]),
  _Row(1020, 1260, '6 to 9 PM', 'Today · 1 gap', [180]),
  _Row(1260, 1440, '0 min', 'Today · 0 gaps', []),
];

/// Only an all-day plan: it marks the day and blocks nothing.
_Day _allDay() => _Day()..plan('bday', 0, 0, allDay: true);

const _allDayTable = <_Row>[
  _Row(0, 1380, '6 AM to 11 PM', 'Today · 1 gap', [1020]),
  _Row(1380, 1440, '0 min', 'Today · 0 gaps', []),
];

/// Busy all day: never a window.
_Day _fullDay() => _Day()..plan('all', _hm(6), _hm(23));

const _fullTable = <_Row>[
  _Row(0, 1440, '0 min', 'Today · 0 gaps', []),
];

_Row _rowAt(List<_Row> table, int m) =>
    table.firstWhere((r) => m >= r.from && m < r.to);

void _sweep(String name, _Day Function() day, List<_Row> table) {
  group(name, () {
    test('every five minutes from 00:00 to 23:55 matches the table', () {
      final d = day();
      final misses = <String>[];
      var steps = 0;
      for (var m = 0; m < 1440; m += 5) {
        steps++;
        final got = d.at(_t(m));
        final want = _rowAt(table, m);
        final hh = '${(m ~/ 60).toString().padLeft(2, '0')}:'
            '${(m % 60).toString().padLeft(2, '0')}';
        if (got.big() != want.big ||
            got.line != want.line ||
            got.windowsToday.join(',') != want.windows.join(',')) {
          misses.add('$hh: ${got.big()} | ${got.line} | ${got.windowsToday} '
              '(want ${want.big} | ${want.line} | ${want.windows})');
        }
      }
      expect(steps, 288);
      expect(misses, isEmpty, reason: misses.join('\n'));
    });

    test('no flicker: the shown window only moves forward, and only at its '
        'end (one second before, at, and one second after)', () {
      final d = day();
      int? lastEnd;
      for (var m = 0; m < 1440; m += 5) {
        final got = d.at(_t(m));
        final end = got.endMinute;
        if (lastEnd != null) {
          // Once the day has no window left, it never gets one back.
          expect(end == null || end >= lastEnd, isTrue, reason: 'minute $m');
        } else if (m > 0 && end != null) {
          final before = d.at(_t(m - 5));
          expect(before.hasWindow, isTrue, reason: 'minute $m');
        }
        if (end != null) lastEnd = end;
      }
      for (final row in table) {
        if (row.to >= 1440) continue;
        final before = d.at(_t(row.to, -1));
        final at = d.at(_t(row.to));
        final after = d.at(_t(row.to, 1));
        expect(before.big(), row.big, reason: '1 s before ${row.to}');
        expect(at.big(), _rowAt(table, row.to).big, reason: 'at ${row.to}');
        expect(after.big(), at.big(), reason: '1 s after ${row.to}');
      }
      // Every second of a boundary minute agrees with its neighbours: the
      // range changes exactly once.
      for (final row in table) {
        if (row.to >= 1440 || row.from == 0) continue;
        var changes = 0;
        String? prev;
        for (var s = -60; s <= 60; s++) {
          final b = d.at(_t(row.from, s)).big();
          if (prev != null && b != prev) changes++;
          prev = b;
        }
        expect(changes, 1, reason: 'around minute ${row.from}');
      }
    });

    test('never a window under 30 minutes', () {
      final d = day();
      for (var m = 0; m < 1440; m += 5) {
        final got = d.at(_t(m));
        for (final w in got.windowsToday) {
          expect(w, greaterThanOrEqualTo(kFreeTogetherMinMinutes),
              reason: 'minute $m');
        }
        if (got.hasWindow) {
          expect(got.endMinute! - got.startMinute!,
              greaterThanOrEqualTo(kFreeTogetherMinMinutes - 4),
              reason: 'shown from its rounded start, minute $m');
        }
      }
    });
  });
}

/// The headline counts from now (unchanged): the first window of at least 30
/// minutes from max(now, 06:00), its start rounded up to 5 minutes.
String? _expectedHeadlineStart(List<(int, int)> raw, int now) {
  final from = now < 360 ? 360 : now;
  for (final (s, e) in raw) {
    final start = s > from ? s : from;
    if (e - start >= 30) {
      final r = (start + 4) ~/ 5 * 5;
      final h = (r ~/ 60) % 12 == 0 ? 12 : (r ~/ 60) % 12;
      return '$h:${(r % 60).toString().padLeft(2, '0')}';
    }
  }
  return null;
}

void main() {
  _sweep('the busy day', _busyDay, _busyTable);
  _sweep("Ancy's example", _ancyDay, _ancyTable);
  _sweep('an all-day plan only', _allDay, _allDayTable);
  _sweep('busy all day', _fullDay, _fullTable);

  test('no calendar: "Add your plans" all day', () {
    final d = _Day();
    for (var m = 0; m < 1440; m += 5) {
      final got = d.at(_t(m));
      expect(got.line, 'Add your plans');
      expect(got.big(), isNull);
      expect(got.label, 'Cove finds the gaps');
    }
  });

  test('the 24-hour phone reads the same windows', () {
    final d = _ancyDay();
    expect(d.at(_t(_hm(12))).big(use24Hour: true), '13:00 to 17:00');
    expect(d.at(_t(_hm(17, 30))).big(use24Hour: true), '18:00 to 21:00');
  });

  // V3.21y (Saba, 28 Dec; PROPOSED 3): inside a window the headline names
  // the widget's window end; before one it counts from now as in alpha.12.
  group('the headline agrees with the widget', () {
    test('every five minutes: inside a window it names the end, before one '
        'it counts from now', () {
      // The busy day's busy spans (Lights out ends the day at 21:50).
      const busy = <HomeBusyInterval>[
        BusySpan(startMinutes: 360, endMinutes: 420),
        BusySpan(startMinutes: 460, endMinutes: 480),
        BusySpan(startMinutes: 505, endMinutes: 780),
        BusySpan(startMinutes: 1020, endMinutes: 1082),
        BusySpan(startMinutes: 1260, endMinutes: 1280),
      ];
      const raw = [(420, 460), (780, 1020), (1082, 1260), (1280, 1310)];
      const signals = HomeSignals(
        busyIntervalsToday: busy,
        freeDayEndMinutes: 1310,
      );
      var inside = 0;
      for (var m = 0; m < 1440; m += 5) {
        final now = DateTime(2026, 10, 21).add(Duration(minutes: m));
        final (line1, line2) = composeHomeHeadline(signals, now);
        final (l1h24, l2h24) =
            composeHomeHeadline(signals, now, use24Hour: true);
        final window = [
          for (final w in raw)
            if (w.$1 <= m && m < w.$2) w,
        ].firstOrNull;
        final start = _expectedHeadlineStart(raw, m);
        final hour = m ~/ 60;
        final morning = hour >= 5 && hour < 12;
        final evening = hour >= 17 && hour < 22;
        if ((morning || evening) && window != null) {
          inside++;
          final widget = _busyDay().at(_t(m));
          expect(widget.endMinute, window.$2, reason: '$m');
          final end12 = formatClock(window.$2);
          final end24 = formatClock24(window.$2);
          if (morning) {
            expect(line2, HomeHeadlineCopy.morningInsideLine2(end12),
                reason: '$m');
            expect(l2h24, HomeHeadlineCopy.morningInsideLine2(end24),
                reason: '$m');
          } else {
            expect(line1, HomeHeadlineCopy.eveningInsideLine1(end12),
                reason: '$m');
            expect(l1h24, HomeHeadlineCopy.eveningInsideLine1(end24),
                reason: '$m');
          }
        } else if (morning && start != null) {
          expect(line2, HomeHeadlineCopy.morningLine2(start), reason: '$m');
          expect(l2h24, line2, reason: '$m');
        } else if (evening && start != null) {
          expect(line1, HomeHeadlineCopy.eveningLine1(start), reason: '$m');
          expect(l1h24, line1, reason: '$m');
        } else {
          expect('$line1 $line2', isNot(contains('Free')), reason: '$m');
        }
      }
      expect(inside, greaterThan(0));
    });
  });
}
