// V3.7n item 2: the v2 to v3 streak table. Each row is a realistic v2 habit
// history; v3 (`HabitInput.fromRow` + `resolveRestDays` + `habitStreak`)
// must give a current and best streak the same as or larger than v2's
// `HabitStreakCalculator`. Rules decided by Saba on 4 Dec 2026:
// (a) every v2 `weekly:<days>` is 1 a week, as v2 counted it (second
// decision; N = targetDaysPerWeek stays only for v3 `times_a_week`);
// (b) a tick on a day a custom-days habit is not due counts as kept;
// (c) plain `weekly` is 1 a week; (d) rest days stay derived.
import 'package:cove/features/habits/habit_streak_calculator.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/time/habit_maths.dart';
import 'package:cove/v3/time/habits/habits_data.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:flutter_test/flutter_test.dart';

const _me = 'user_saba';

/// Wed 21 Oct 2026, as in the first attempt's table.
final _today = DateTime.utc(2026, 10, 21);

List<DateTime> _span(DateTime from, DateTime to, {int step = 1}) => [
  for (var d = from; !d.isAfter(to); d = addDays(d, step)) d,
];

class _Case {
  final String name;
  final String cadence;
  final int target;
  final DateTime created;
  final List<DateTime> ticks;

  /// The v2 figure the first attempt found (current streak).
  final int v2;
  const _Case(
    this.name,
    this.cadence,
    this.target,
    this.created,
    this.ticks,
    this.v2,
  );

  LocalHabit get row => LocalHabit(
    id: 'h',
    homeId: 'home',
    name: 'H',
    cadence: cadence,
    targetDaysPerWeek: target,
    isArchived: false,
    createdAt: DateTime(created.year, created.month, created.day, 9),
    createdBy: _me,
  );

  List<LocalHabitCheckin> get checkins => [
    for (final d in ticks)
      LocalHabitCheckin(
        id: 'h-${isoDate(d)}-$_me',
        homeId: 'home',
        habitId: 'h',
        checkinDate: isoDate(d),
        memberId: _me,
        createdAt: DateTime(d.year, d.month, d.day, 8),
      ),
  ];

  HabitStreakResult v2Streak() => HabitStreakCalculator.calculate(
    habit: row,
    checkins: checkins,
    referenceDate: DateTime(2026, 10, 21, 12),
    currentUserId: _me,
  );

  HabitStreak v3Streak() {
    final h = HabitInput.fromRow(row)!;
    final keeps = HabitKeeps.fromCheckins(checkins);
    final rest = resolveRestDays(
      habits: [h],
      member: _me,
      keeps: keeps,
      today: _today,
    );
    return habitStreak(
      habit: h,
      member: _me,
      today: _today,
      keeps: keeps,
      rest: rest,
    );
  }
}

DateTime _d(int m, int d) => DateTime.utc(2026, m, d);

/// The four cases the first attempt found smaller, then the rows that were
/// already the same or larger.
final _cases = <_Case>[
  _Case(
    'A. weekly:6 ticked on Sundays',
    'weekly:6',
    1,
    _d(8, 1),
    _span(_d(8, 2), _d(10, 18), step: 7),
    12,
  ),
  _Case(
    'C. custom:1,3,5 made Thu 15 Oct, ticked every day',
    'custom:1,3,5',
    3,
    _d(10, 15),
    _span(_d(10, 15), _d(10, 21)),
    7,
  ),
  _Case(
    'D. plain weekly, ticked on Mondays',
    'weekly',
    1,
    _d(8, 1),
    _span(_d(8, 10), _d(10, 19), step: 7),
    11,
  ),
  _Case(
    'daily, ticked every day',
    'daily@07:00',
    7,
    _d(9, 1),
    _span(_d(9, 1), _d(10, 21)),
    51,
  ),
  _Case('daily, one gap on Sun 11 Oct', 'daily', 7, _d(9, 1), [
    ..._span(_d(9, 1), _d(10, 10)),
    ..._span(_d(10, 12), _d(10, 20)),
  ], 9),
  _Case(
    'weekly:6 kept on Saturdays',
    'weekly:6@09:00',
    1,
    _d(8, 1),
    _span(_d(8, 1), _d(10, 17), step: 7),
    12,
  ),
  _Case('custom:1,3,5 kept on its days', 'custom:1,3,5', 3, _d(9, 1), [
    for (final d in _span(_d(9, 1), _d(10, 21)))
      if (d.weekday.isOdd && d.weekday < 6) d,
  ], 1),
  _Case(
    'weekdays (custom:1,2,3,4,5) ticked every day',
    'custom:1,2,3,4,5',
    5,
    _d(9, 1),
    _span(_d(9, 1), _d(10, 21)),
    51,
  ),
];

void main() {
  group('V3.7n streak table: v3 is the same or larger than v2', () {
    for (final c in _cases) {
      test(c.name, () {
        final v2 = c.v2Streak();
        final v3 = c.v3Streak();
        expect(v2.currentStreak, c.v2, reason: 'v2 figure');
        expect(
          v3.current,
          greaterThanOrEqualTo(v2.currentStreak),
          reason: '${c.name}: v3 ${v3.current} < v2 ${v2.currentStreak}',
        );
        expect(v3.best, greaterThanOrEqualTo(v2.bestStreak));
      });
    }
  });

  group('V3.7n streak table: B and B2, same or larger (1 a week)', () {
    final b = _Case(
      'B. weekly:2,4 (target 2) ticked Tuesdays only',
      'weekly:2,4',
      2,
      _d(8, 1),
      _span(_d(8, 4), _d(10, 20), step: 7),
      12,
    );
    test(b.name, () {
      final v2 = b.v2Streak();
      final v3 = b.v3Streak();
      expect(v2.currentStreak, 12);
      expect(v3.current, 12);
      expect(v3.best, greaterThanOrEqualTo(v2.bestStreak));
    });

    // Kept on both days, today (Wed) mid-week: any tick keeps this week.
    final b2 = _Case(
      'B2. weekly:2,4 (target 2) kept Tue and Thu, Wed today',
      'weekly:2,4',
      2,
      _d(8, 1),
      [
        for (final d in _span(_d(8, 4), _d(10, 20)))
          if (d.weekday == 2 || d.weekday == 4) d,
      ],
      12,
    );
    test(b2.name, () {
      final v2 = b2.v2Streak();
      final v3 = b2.v3Streak();
      expect(v2.currentStreak, 12);
      expect(v3.current, 12);
      expect(v3.best, greaterThanOrEqualTo(v2.bestStreak));
    });
  });

  group('V3.7n rules (a) to (c) on the row', () {
    LocalHabit row(String cadence, int target) => LocalHabit(
      id: 'h',
      homeId: 'home',
      name: 'H',
      cadence: cadence,
      targetDaysPerWeek: target,
      isArchived: false,
      createdAt: DateTime(2026, 9, 1, 9),
      createdBy: _me,
    );
    final rows = <(String, LocalHabit, HabitKind, int)>[
      ('weekly:6 is 1 a week', row('weekly:6', 1), HabitKind.timesAWeek, 1),
      ('weekly:2,4 is 1 a week', row('weekly:2,4', 2), HabitKind.timesAWeek, 1),
      (
        'private weekly:6@09:00',
        row('weekly:6@09:00', -1),
        HabitKind.timesAWeek,
        1,
      ),
      ('plain weekly is 1 a week', row('weekly', 3), HabitKind.timesAWeek, 1),
      (
        'custom:1,3,5 stays a day habit',
        row('custom:1,3,5', 3),
        HabitKind.days,
        0,
      ),
    ];
    for (final (name, r, kind, times) in rows) {
      test(name, () {
        final h = HabitInput.fromRow(r)!;
        expect((h.kind, h.timesAWeek), (kind, times));
      });
    }

    test('a v2 weekly habit still shows its days', () {
      expect(
        habitHowOften(HabitInput.fromRow(row('weekly:2,4', 2))!),
        '1 a week, Tue and Thu',
      );
      expect(habitHowOften(HabitInput.fromRow(row('weekly', 1))!), '1 a week');
    });

    test(
      '(b) an off-day tick is kept for that day; untick leaves it not due',
      () {
        final h = HabitInput.fromRow(row('custom:1,3,5', 3))!;
        final tue = _d(10, 20);
        HabitDayStatus at(HabitKeeps k) => habitDayStatus(
          habit: h,
          member: _me,
          day: tue,
          today: _today,
          keeps: k,
        );
        expect(
          at(
            HabitKeeps.of({
              'h': {
                _me: ['2026-10-20'],
              },
            }),
          ),
          HabitDayStatus.kept,
        );
        expect(at(HabitKeeps.of({})), HabitDayStatus.notDue);
      },
    );
  });
}
