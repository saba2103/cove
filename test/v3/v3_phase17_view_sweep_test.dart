// V3.17j item 2: the view switch over the screens Phase 17 changed.
//
// The Day view (today, a later day, a past day), the Week view (this week,
// the week ahead, the week gone), the Month, the Routines line at the foot
// of Time, the Routines page, the Habits page, Habits today, the ask cards
// and the waiting plan, and the empty lines, each in Together, Saba's view
// and Ancy's view, from both phones (viewer user_saba and user_ancy).
//
// The fixture is one small household (today Wed 21 Oct 2026, 6:30 PM; names
// and times are placeholders), worked out by hand below:
//
// Habits, every day from 1 Sep: Morning walk 7 AM (Saba's), Gym 6 PM
// (Saba's), Yoga 6:30 AM (Ancy's), Drink water noon (shared, both keep it).
// Routines, every day, 30 min: Coffee together 6 AM (both), Dogs' breakfast
// 7:45 AM (Ancy's), Dinner 8 PM (both), Bins out 9 PM (Saba's), Lights out
// 10:30 PM (both; it ends the free day).
//
// Rules pinned here:
// 1. A shared plan, routine or habit is in both people's views and once in
//    Together, so for HOW IT WENT, the week gone's done card, the month's
//    plan count, the Routines line and Habits today:
//    Saba + Ancy - shared = Together.
// 2. Free time is not a sum: Together is the time both are free (the
//    intersection of the two people's free time), so Together <= the less
//    free of the two, day by day.
// 3. Saba's view reads the same from either phone; so does Ancy's.
// 4. A shared habit counts once in Together, with the phone owner's own
//    tick (`memberFor` in the Day and Week maths). So Together's habit done
//    count can differ between the two phones on a day only one of them kept
//    it. Pinned as built; flagged for Saba in the report.
// 5. Asks follow the phone, not the view: the ask card shows on the phone
//    it was sent to, in every view; the waiting plan shows on the asker's.
// 6. The partner's habits are read only from your phone, in every view.
import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/spends/spend_fixtures.dart' show kV3FixtureAvatarImage;
import 'package:cove/v3/time/asks/ask_data.dart';
import 'package:cove/v3/time/asks/ask_providers.dart';
import 'package:cove/v3/time/asks/v3_ask_card.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/calendar/calendar_providers.dart';
import 'package:cove/v3/time/calendar/calendar_range_data.dart';
import 'package:cove/v3/time/calendar/routines_foot.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_month_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/time/habits/habit_writer.dart';
import 'package:cove/v3/time/habits/habits_data.dart';
import 'package:cove/v3/time/habits/v3_habit_view.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/routine_writer.dart';
import 'package:cove/v3/time/routines/routines_data.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/sheets/time_sheet_writer.dart';
import 'package:cove/v3/time/time_bought.dart';
import 'package:cove/v3/time/time_bought/time_bought_providers.dart';
import 'package:cove/v3/time/time_empty.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_occurrences.dart' show kOwnerBoth;
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/widgets/v3_avatar_stack.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'time/calendar_day_harness.dart' show FakeGapPlanWriter;
import 'time/habits_harness.dart' show FakeHabitWriter;
import 'time/routines_harness.dart' show FakeRoutineWriter;
import 'time/time_sheets_harness.dart' show FakeTimeSheetWriter, FakeTickWriter;

const String _saba = V3TimeFixture.youId;
const String _ancy = V3TimeFixture.ancyId;
const String _home = V3TimeFixture.homeId;
final DateTime _created = DateTime(2026, 8, 1, 9);
final DateTime _now = V3TimeFixture.now; // Wed 21 Oct 2026, 6:30 PM

// =============================================================================
// Phones and views
// =============================================================================

enum Phone { saba, ancy }

/// Whose view: Together, Saba's or Ancy's, whichever phone shows it.
enum Look { together, saba, ancy }

const List<Look> _looks = Look.values;

V3TimePeople _people(Phone p) => p == Phone.saba
    ? const V3TimePeople(viewerId: _saba, partnerId: _ancy, partnerName: 'Ancy')
    : const V3TimePeople(
        viewerId: _ancy,
        partnerId: _saba,
        partnerName: 'Saba',
      );

V3HomeHeaderData _header(Phone p) {
  final saba = V3AvatarPerson(
    name: 'Saba',
    imageProvider: kV3FixtureAvatarImage,
  );
  final ancy = V3AvatarPerson(
    name: 'Ancy',
    imageProvider: kV3FixtureAvatarImage,
  );
  return p == Phone.saba
      ? V3HomeHeaderData(
          viewer: saba,
          partner: ancy,
          currentUserId: _saba,
          partnerUserId: _ancy,
        )
      : V3HomeHeaderData(
          viewer: ancy,
          partner: saba,
          currentUserId: _ancy,
          partnerUserId: _saba,
        );
}

/// The view switch's value for [look] on [phone].
V3View _view(Phone phone, Look look) => switch (look) {
  Look.together => V3View.together,
  Look.saba => phone == Phone.saba ? V3View.viewer : V3View.partner,
  Look.ancy => phone == Phone.ancy ? V3View.viewer : V3View.partner,
};

String _partnerName(Phone p) => p == Phone.saba ? 'Ancy' : 'Saba';

// =============================================================================
// The household
// =============================================================================

/// Habits: id, name, minute, owner, shared.
const List<(String, String, int, String, bool)> _habits = [
  ('h_walk', 'Morning walk', 7 * 60, _saba, false),
  ('h_gym', 'Gym', 18 * 60, _saba, false),
  ('h_yoga', 'Yoga', 6 * 60 + 30, _ancy, false),
  ('h_water', 'Drink water', 12 * 60, _saba, true),
];

/// Who keeps each habit.
List<String> _keepers((String, String, int, String, bool) h) =>
    h.$5 ? const [_saba, _ancy] : [h.$4];

/// Routines: id, title, start minute, owner.
const List<(String, String, int, String)> _routines = [
  ('re_coffee', 'Coffee together', 6 * 60, kOwnerBoth),
  ('re_breakfast', "Dogs' breakfast", 7 * 60 + 45, _ancy),
  ('re_dinner', 'Dinner', 20 * 60, kOwnerBoth),
  ('re_bins', 'Bins out', 21 * 60, _saba),
  ('re_lights', 'Lights out', 22 * 60 + 30, kOwnerBoth),
];

/// Misses (habit id, member, day of October); every other due day from
/// 1 Sep to 20 Oct is kept.
const Set<(String, String, int)> _missed = {
  // The week gone (12 to 18 Oct).
  ('h_gym', _saba, 13),
  ('h_gym', _saba, 15),
  ('h_water', _ancy, 14),
  ('h_yoga', _ancy, 16),
  // The past day (Mon 19 Oct).
  ('h_gym', _saba, 19),
  ('h_water', _ancy, 19),
  // Today (21 Oct, 6:30 PM): Gym not yet, and Saba has not had water.
  ('h_gym', _saba, 21),
  ('h_water', _saba, 21),
};

/// Routines not ticked (id, day of October), from 12 to 21 Oct; today
/// only Coffee and the dogs' breakfast are done so far.
const Set<(String, int)> _unticked = {
  ('re_bins', 17),
  ('re_bins', 19),
  ('re_dinner', 21),
  ('re_bins', 21),
  ('re_lights', 21),
};

LocalCalendarEvent _plan(
  String id,
  String title,
  DateTime start,
  DateTime end,
  String owner,
) => LocalCalendarEvent(
  id: id,
  homeId: _home,
  title: title,
  startTime: start,
  endTime: end,
  isAllDay: false,
  createdAt: _created,
  createdBy: owner == _ancy ? _ancy : _saba,
  owner: owner,
);

DateTime _oct(int d, int h, [int m = 0]) => DateTime(2026, 10, d, h, m);

final List<LocalCalendarEvent> _plans = [
  // The week gone.
  _plan('p_vet', 'Vet for Cabo', _oct(12, 10), _oct(12, 11), _saba),
  _plan('p_team', 'Team dinner', _oct(15, 20), _oct(15, 22), _ancy),
  _plan('p_groceries', 'Groceries', _oct(17, 11), _oct(17, 12), kOwnerBoth),
  // The past day, Mon 19 Oct.
  _plan('p_market', 'Market', _oct(19, 10), _oct(19, 11), kOwnerBoth),
  _plan('p_plumber', 'Plumber visit', _oct(19, 12), _oct(19, 13), _saba),
  _plan('p_lunch', 'Lunch with Riya', _oct(19, 13), _oct(19, 14), _ancy),
  // The later day, Sat 24 Oct.
  _plan('p_haircut', 'Haircut', _oct(24, 14), _oct(24, 15), _saba),
  _plan('p_dance', 'Dance class', _oct(24, 17), _oct(24, 19), _ancy),
  // The week ahead.
  _plan('p_movie', 'Movie night', _oct(27, 20), _oct(27, 22, 30), kOwnerBoth),
  _plan('p_late', 'Late meeting', _oct(28, 17), _oct(28, 19), _saba),
  _plan('p_pottery', 'Pottery class', _oct(29, 18), _oct(29, 20), _ancy),
  _plan(
    'p_riya',
    'Dinner at Riya’s',
    _oct(31, 17),
    _oct(31, 22, 30),
    kOwnerBoth,
  ),
];

String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

V3TimeSources sweepSources({List<LocalCalendarEvent>? plans}) {
  final checkins = <LocalHabitCheckin>[];
  for (
    var d = DateTime(2026, 9, 1);
    !d.isAfter(DateTime(2026, 10, 21));
    d = d.add(const Duration(days: 1))
  ) {
    for (final h in _habits) {
      for (final m in _keepers(h)) {
        if (d.month == 10 && _missed.contains((h.$1, m, d.day))) continue;
        checkins.add(
          LocalHabitCheckin(
            id: '${h.$1}-${_iso(d)}-$m',
            homeId: _home,
            habitId: h.$1,
            checkinDate: _iso(d),
            memberId: m,
            createdAt: d.add(const Duration(hours: 22)),
          ),
        );
      }
    }
  }
  return V3TimeSources(
    plans: plans ?? _plans,
    routines: [
      for (final r in _routines)
        LocalRoutine(
          id: 'r_${r.$1}',
          homeId: _home,
          name: r.$2,
          daysJson: '[1,2,3,4,5,6,7]',
          createdAt: _created,
        ),
    ],
    routineEvents: [
      for (final r in _routines)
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
      for (var day = 12; day <= 21; day++)
        for (final r in _routines)
          if (!_unticked.contains((r.$1, day)))
            LocalRoutineTick(
              homeId: _home,
              routineEventId: r.$1,
              date: _iso(DateTime(2026, 10, day)),
              memberId: r.$4 == kOwnerBoth ? _saba : r.$4,
              doneAt: _oct(day, day == 21 ? 8 : 23),
            ),
    ],
    habits: [
      for (final h in _habits)
        LocalHabit(
          id: h.$1,
          homeId: _home,
          name: h.$2,
          cadence:
              'daily@${(h.$3 ~/ 60).toString().padLeft(2, '0')}:'
              '${(h.$3 % 60).toString().padLeft(2, '0')}',
          targetDaysPerWeek: 7,
          isArchived: false,
          createdAt: _created,
          createdBy: h.$4,
          whenKind: 'morning',
          whenMinutes: h.$3,
          withBoth: h.$5,
          startedOn: '2026-09-01',
        ),
    ],
    checkins: checkins,
  );
}

final V3TimeSources _sources = sweepSources();

V3CalendarInputs _inputs(Phone p, [V3TimeSources? s]) =>
    V3CalendarInputs(sources: s ?? _sources, people: _people(p));

V3CalendarDayData _dayData(Phone p, Look l, DateTime day) => computeCalendarDay(
  inputs: _inputs(p),
  day: DateTime.utc(day.year, day.month, day.day),
  now: _now,
  who: _view(p, l),
);

V3CalendarWeekData _weekData(Phone p, Look l, DateTime day) =>
    computeCalendarWeek(
      inputs: _inputs(p),
      day: DateTime.utc(day.year, day.month, day.day),
      now: _now,
      who: _view(p, l),
      amount: (v) => '$v',
    );

final DateTime _pastDay = DateTime(2026, 10, 19);
final DateTime _laterDay = DateTime(2026, 10, 24);
final DateTime _today = DateTime(2026, 10, 21);
final DateTime _weekGone = DateTime(2026, 10, 12);
final DateTime _weekAhead = DateTime(2026, 10, 26);

(int, int) _went(V3DayWent w) => (w.done, w.total);

// =============================================================================
// Pumping a page on a phone in a view
// =============================================================================

List<Override> _overrides(
  Phone phone,
  Look look, {
  V3TimeSources? sources,
  List<LocalTimeAsk> asks = const [],
  FakeHabitWriter? habitWriter,
}) => [
  v3ViewProvider.overrideWith(() => V3ViewController(_view(phone, look))),
  v3TimeSourcesProvider.overrideWithValue(AsyncValue.data(sources ?? _sources)),
  v3TimePeopleProvider.overrideWithValue(_people(phone)),
  v3HomeHeaderProvider.overrideWithValue(_header(phone)),
  homeClockNowProvider.overrideWithValue(_now),
  v3TimeIsDayOneProvider.overrideWithValue(false),
  v3CalendarBillsProvider.overrideWithValue(const []),
  v3CalendarSpendsProvider.overrideWithValue(const []),
  v3GapPlanWriterProvider.overrideWithValue(FakeGapPlanWriter()),
  v3CalendarGapTodosProvider.overrideWithValue(const []),
  v3HabitWriterProvider.overrideWithValue(habitWriter ?? FakeHabitWriter()),
  v3RoutineWriterProvider.overrideWithValue(FakeRoutineWriter()),
  v3TimeSheetWriterProvider.overrideWithValue(FakeTimeSheetWriter()),
  v3RoutineTickWriterProvider.overrideWithValue(FakeTickWriter()),
  v3TimeBoughtProvider.overrideWithValue(const TimeBought([])),
  v3AsksNowProvider.overrideWithValue(asks),
];

Future<void> _pump(
  WidgetTester tester,
  Widget page,
  Phone phone,
  Look look, {
  V3TimeSources? sources,
  List<LocalTimeAsk> asks = const [],
  FakeHabitWriter? habitWriter,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view
    ..physicalSize = const Size(411, 3200) * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(_now), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(
          phone,
          look,
          sources: sources,
          asks: asks,
          habitWriter: habitWriter,
        ),
        child: MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(411, 3200)),
            child: page,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

Widget _dayPage(DateTime day) => V3CalendarDayPage(
  key: UniqueKey(),
  hasBottomNav: false,
  initialDay: DateTime.utc(day.year, day.month, day.day),
  onOpenItem: (_) {},
  onOpenView: (_) {},
  onOpenSpends: (_) {},
  onAddPlan: () {},
);

Finder _text(String s) => find.textContaining(s, findRichText: true);

String _phoneName(Phone p) => p == Phone.saba ? "Saba's phone" : "Ancy's phone";
String _lookName(Look l) => switch (l) {
  Look.together => 'Together',
  Look.saba => "Saba's view",
  Look.ancy => "Ancy's view",
};

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  // ===========================================================================
  // HOW IT WENT, a past day (Mon 19 Oct)
  // ===========================================================================
  group('HOW IT WENT, Mon 19 Oct', () {
    // Saba: plans Market (shared) + Plumber = 2 of 2; habits walk, gym,
    // water = 3, Gym slipped = 2; routines coffee, dinner, bins, lights =
    // 4, Bins slipped = 3. 7 of 9.
    // Ancy: plans Market + Lunch = 2 of 2; habits yoga, water = 2, water
    // slipped = 1; routines coffee, breakfast, dinner, lights = 4 of 4.
    // 7 of 8.
    // Together: plans 3 of 3; habits walk, gym, yoga, water (once) = 4;
    // routines 5, Bins slipped = 4.
    test('each view, by hand, the same from both phones', () {
      for (final p in Phone.values) {
        final s = _dayData(p, Look.saba, _pastDay).went!;
        final a = _dayData(p, Look.ancy, _pastDay).went!;
        expect((s.plansDone, s.plans), (2, 2), reason: '$p');
        expect((s.habitsDone, s.habits), (2, 3), reason: '$p');
        expect((s.routinesDone, s.routines), (3, 4), reason: '$p');
        expect(_went(s), (7, 9), reason: '$p');
        expect(s.slipped, ['Gym', 'Bins out']);
        expect(
          s.line,
          'Plans 2 of 2 · habits 2 of 3 · routines 3 of 4. Two slipped.',
        );
        expect((a.plansDone, a.plans), (2, 2), reason: '$p');
        expect((a.habitsDone, a.habits), (1, 2), reason: '$p');
        expect((a.routinesDone, a.routines), (4, 4), reason: '$p');
        expect(_went(a), (7, 8), reason: '$p');
        expect(
          a.line,
          'Plans 2 of 2 · habits 1 of 2 · routines 4 of 4. '
          'Drink water was the one that slipped.',
        );
      }
    });

    test('Saba + Ancy - shared = Together (totals, both phones)', () {
      // Shared on the day: Market; Drink water; Coffee, Dinner, Lights out.
      const sharedPlans = 1, sharedHabits = 1, sharedRoutines = 3;
      for (final p in Phone.values) {
        final s = _dayData(p, Look.saba, _pastDay).went!;
        final a = _dayData(p, Look.ancy, _pastDay).went!;
        final t = _dayData(p, Look.together, _pastDay).went!;
        expect(t.plans, s.plans + a.plans - sharedPlans);
        expect(t.habits, s.habits + a.habits - sharedHabits);
        expect(t.routines, s.routines + a.routines - sharedRoutines);
        expect(t.total, 12);
        // Plans and routines are done whoever looks: they add up too.
        expect(t.plansDone, s.plansDone + a.plansDone - sharedPlans);
        expect(t.routinesDone, s.routinesDone + a.routinesDone - 3);
        expect((t.plansDone, t.routinesDone), (3, 4));
      }
    });

    test(
      'rule 4: a shared habit in Together takes the phone owner\'s tick',
      () {
        // Saba drank water on the 19th, Ancy did not.
        final onSaba = _dayData(Phone.saba, Look.together, _pastDay).went!;
        final onAncy = _dayData(Phone.ancy, Look.together, _pastDay).went!;
        expect((onSaba.habitsDone, onSaba.habits), (3, 4));
        expect(_went(onSaba), (10, 12));
        expect(onSaba.slipped, ['Gym', 'Bins out']);
        expect((onAncy.habitsDone, onAncy.habits), (2, 4));
        expect(_went(onAncy), (9, 12));
        expect(onAncy.slipped, ['Drink water', 'Gym', 'Bins out']);
      },
    );

    for (final p in Phone.values) {
      for (final l in _looks) {
        testWidgets('rendered: ${_phoneName(p)}, ${_lookName(l)}', (
          tester,
        ) async {
          await _pump(tester, _dayPage(_pastDay), p, l);
          final w = _dayData(p, l, _pastDay).went!;
          expect(find.byKey(V3CalendarDayPage.wentCardKey), findsOneWidget);
          expect(_text('HOW IT WENT'), findsOneWidget);
          expect(_text('of ${w.total} done'), findsOneWidget);
          expect(_text(w.line), findsOneWidget);
          // Ancy's day / Saba's day in the partner's view (V3.17i).
          final sub = _view(p, l) == V3View.partner
              ? "${_partnerName(p)}'s day · 19 Oct"
              : calendarDaySubtitle(
                  DateTime.utc(2026, 10, 19),
                  DateTime.utc(2026, 10, 21),
                );
          expect(_text(sub), findsOneWidget);
        });
      }
    }
  });

  // ===========================================================================
  // The week gone (12 to 18 Oct): HOW THE WEEK WENT
  // ===========================================================================
  group('the week gone, 12 to 18 Oct', () {
    // Saba: plans Vet + Groceries = 2; habits 3 a day x 7 = 21, Gym missed
    // 13 and 15 = 19; routines 4 a day x 7 = 28, Bins missed 17 = 27.
    // 48 of 51.
    // Ancy: plans Team dinner + Groceries = 2; habits 2 x 7 = 14, water 14
    // and yoga 16 missed = 12; routines 4 x 7 = 28, all done. 42 of 44.
    // Together: plans 3; habits 4 x 7 = 28; routines 5 x 7 = 35, 34 done.
    test('each view, by hand, the same from both phones', () {
      for (final p in Phone.values) {
        final s = _weekData(p, Look.saba, _weekGone).went;
        final a = _weekData(p, Look.ancy, _weekGone).went;
        expect((s.plansDone, s.plans, s.habitsDone, s.habits), (2, 2, 19, 21));
        expect((s.routinesDone, s.routines), (27, 28));
        expect(_went(s), (48, 51));
        expect((a.plansDone, a.plans, a.habitsDone, a.habits), (2, 2, 12, 14));
        expect((a.routinesDone, a.routines), (28, 28));
        expect(_went(a), (42, 44));
        expect(_weekData(p, Look.saba, _weekGone).isPastWeek, isTrue);
      }
    });

    test('Saba + Ancy - shared = Together (totals, both phones)', () {
      // Shared: Groceries; Drink water x 7; three routines x 7.
      for (final p in Phone.values) {
        final s = _weekData(p, Look.saba, _weekGone).went;
        final a = _weekData(p, Look.ancy, _weekGone).went;
        final t = _weekData(p, Look.together, _weekGone).went;
        expect(t.plans, s.plans + a.plans - 1);
        expect(t.habits, s.habits + a.habits - 7);
        expect(t.routines, s.routines + a.routines - 21);
        expect((t.plans, t.habits, t.routines, t.total), (3, 28, 35, 66));
        expect(t.routinesDone, s.routinesDone + a.routinesDone - 21);
      }
    });

    test('rule 4 on the week: Ancy missed water on the 14th', () {
      final onSaba = _weekData(Phone.saba, Look.together, _weekGone).went;
      final onAncy = _weekData(Phone.ancy, Look.together, _weekGone).went;
      // Saba's phone: Gym x2 and Yoga missed: 25 of 28 habits.
      expect((onSaba.habitsDone, onSaba.habits), (25, 28));
      expect(_went(onSaba), (62, 66));
      // Ancy's phone: her own water miss counts too.
      expect((onAncy.habitsDone, onAncy.habits), (24, 28));
      expect(_went(onAncy), (61, 66));
    });

    test('the week card is the seven past days of the Day view, summed', () {
      for (final p in Phone.values) {
        for (final l in _looks) {
          final week = _weekData(p, l, _weekGone).went;
          var done = 0, total = 0;
          for (var d = 12; d <= 18; d++) {
            final w = _dayData(p, l, DateTime(2026, 10, d)).went!;
            done += w.done;
            total += w.total;
          }
          expect((week.done, week.total), (done, total), reason: '$p $l');
        }
      }
    });

    for (final p in Phone.values) {
      for (final l in _looks) {
        testWidgets('rendered: ${_phoneName(p)}, ${_lookName(l)}', (
          tester,
        ) async {
          await _pump(
            tester,
            V3CalendarWeekPage(
              hasBottomNav: false,
              initialDay: DateTime.utc(2026, 10, 14),
            ),
            p,
            l,
          );
          final w = _weekData(p, l, _weekGone).went;
          expect(find.byKey(V3CalendarWeekPage.wentKey), findsOneWidget);
          expect(_text('of ${w.total} done'), findsOneWidget);
          expect(_text(w.counts), findsOneWidget);
          if (_view(p, l) == V3View.partner) {
            expect(_text("${_partnerName(p)}'s week"), findsOneWidget);
          }
        });
      }
    }
  });

  // ===========================================================================
  // Free time: the week ahead and a later day
  // ===========================================================================
  group('free time', () {
    // Evenings are 5 to 10 PM. Every day: Dinner 8 to 8:30 (both), Bins
    // out 9 to 9:30 (Saba's). A plain evening is 3 h + 30 min + 30 min =
    // 240 min for Saba and Together, 3 h + 1 h 30 = 270 min for Ancy.
    //            Mon  Tue  Wed  Thu  Fri  Sat  Sun
    // Together   240  180  120  120  240    0  240  = 1,140 min = 19 h
    // Saba       240  180  120  240  240    0  240  = 1,260 min = 21 h
    // Ancy       270  180  270  150  270    0  270  = 1,410 min = 23 h 30
    // Tue: Movie night 8 to 10:30 (both). Wed: Late meeting 5 to 7
    // (Saba's). Thu: Pottery class 6 to 8 (Ancy's). Sat: Dinner at Riya's 5
    // to 10:30 (both).
    const together = [240, 180, 120, 120, 240, 0, 240];
    const saba = [240, 180, 120, 240, 240, 0, 240];
    const ancy = [270, 180, 270, 150, 270, 0, 270];

    test('the week ahead, each evening by hand, both phones', () {
      for (final p in Phone.values) {
        List<int> ev(Look l) => [
          for (final d in _weekData(p, l, _weekAhead).days)
            d.eveningFreeMinutes,
        ];
        expect(ev(Look.together), together, reason: '$p');
        expect(ev(Look.saba), saba, reason: '$p');
        expect(ev(Look.ancy), ancy, reason: '$p');
      }
    });

    test('the FREE TOGETHER figures per view', () {
      for (final p in Phone.values) {
        final t = _weekData(p, Look.together, _weekAhead);
        final s = _weekData(p, Look.saba, _weekAhead);
        final a = _weekData(p, Look.ancy, _weekAhead);
        expect(t.eveningMinutes, 1140);
        expect(t.eveningsTitle, '19 h in 6 evenings');
        expect(
          t.eveningsLine,
          'Mon, Tue, Wed, Thu, Fri and Sun evenings are open for both of you.',
        );
        expect(s.eveningMinutes, 1260);
        expect(s.eveningsTitle, '21 h in 6 evenings');
        expect(a.eveningMinutes, 1410);
        expect(a.eveningsTitle, '23 h in 6 evenings');
        expect(
          a.eveningsLine,
          'Mon, Tue, Wed, Thu, Fri and Sun evenings are open.',
        );
      }
    });

    test('rule 2: Together is the time both are free, not a sum', () {
      for (final p in Phone.values) {
        final t = _weekData(p, Look.together, _weekAhead).days;
        final s = _weekData(p, Look.saba, _weekAhead).days;
        final a = _weekData(p, Look.ancy, _weekAhead).days;
        for (var i = 0; i < 7; i++) {
          expect(
            t[i].eveningFreeMinutes,
            lessThanOrEqualTo(
              s[i].eveningFreeMinutes < a[i].eveningFreeMinutes
                  ? s[i].eveningFreeMinutes
                  : a[i].eveningFreeMinutes,
            ),
          );
          expect(t[i].freeMinutes, lessThanOrEqualTo(s[i].freeMinutes));
          expect(t[i].freeMinutes, lessThanOrEqualTo(a[i].freeMinutes));
        }
        expect(
          _weekData(p, Look.together, _weekAhead).eveningMinutes,
          isNot(1260 + 1410),
        );
      }
    });

    // Sat 24 Oct, 6 AM to Lights out at 10:30 PM (windows of 30 min or
    // more). Busy for both: Coffee 6 to 6:30, Dinner 8 to 8:30. Saba's:
    // Haircut 2 to 3, Bins out 9 to 9:30. Ancy's: breakfast 7:45 to 8:15,
    // Dance class 5 to 7.
    // Saba: 6:30-2 (450), 3-8 (300), 8:30-9 (30), 9:30-10:30 (60) = 840.
    // Ancy: 6:30-7:45 (75), 8:15-5 (525), 7-8 (60), 8:30-10:30 (120) = 780.
    // Together = the overlap: 75 + 345 + 120 + 60 + 30 + 60 = 690.
    test('a later day (Sat 24 Oct), by hand, both phones', () {
      for (final p in Phone.values) {
        final t = _dayData(p, Look.together, _laterDay).free;
        final s = _dayData(p, Look.saba, _laterDay).free;
        final a = _dayData(p, Look.ancy, _laterDay).free;
        expect(s.totalMinutes, 840);
        expect(a.totalMinutes, 780);
        expect(t.totalMinutes, 690);
        expect(t.longest!.lengthMinutes, 345);
        expect(s.longest!.lengthMinutes, 450);
        expect(a.longest!.lengthMinutes, 525);
        expect(t.laterLine, endsWith(' · 5 h 45 min'));
        expect(s.laterLine, endsWith(' · 7 h 30 min'));
        expect(a.laterLine, endsWith(' · 8 h 45 min'));
        expect(t.totalMinutes, lessThan(s.totalMinutes));
        expect(t.totalMinutes, lessThan(a.totalMinutes));
        expect(t.sharedPlanOnDay, isFalse);
      }
    });

    test('Together = the overlap of the two people\'s free windows', () {
      int overlap(V3CalendarFree x, V3CalendarFree y) {
        var n = 0;
        for (final a in x.day!.windows) {
          for (final b in y.day!.windows) {
            final s = a.rawStartMinutes > b.rawStartMinutes
                ? a.rawStartMinutes
                : b.rawStartMinutes;
            final e = a.rawEndMinutes < b.rawEndMinutes
                ? a.rawEndMinutes
                : b.rawEndMinutes;
            if (e > s) n += e - s;
          }
        }
        return n;
      }

      for (final p in Phone.values) {
        expect(
          overlap(
            _dayData(p, Look.saba, _laterDay).free,
            _dayData(p, Look.ancy, _laterDay).free,
          ),
          _dayData(p, Look.together, _laterDay).free.totalMinutes,
        );
      }
    });

    for (final p in Phone.values) {
      for (final l in _looks) {
        testWidgets('later day rendered: ${_phoneName(p)}, ${_lookName(l)}', (
          tester,
        ) async {
          await _pump(tester, _dayPage(_laterDay), p, l);
          final f = _dayData(p, l, _laterDay).free;
          expect(find.byKey(V3CalendarDayPage.laterCardKey), findsOneWidget);
          expect(_text(f.laterLine!), findsOneWidget);
          expect(
            _text(l == Look.together ? 'FREE TOGETHER' : 'FREE'),
            findsWidgets,
          );
        });

        testWidgets('week ahead rendered: ${_phoneName(p)}, ${_lookName(l)}', (
          tester,
        ) async {
          await _pump(
            tester,
            V3CalendarWeekPage(
              hasBottomNav: false,
              initialDay: DateTime.utc(2026, 10, 28),
            ),
            p,
            l,
          );
          final w = _weekData(p, l, _weekAhead);
          expect(find.byKey(V3CalendarWeekPage.eveningsKey), findsOneWidget);
          expect(_text(w.eveningsTitle!), findsOneWidget);
        });
      }
    }
  });

  // ===========================================================================
  // This week and the Month
  // ===========================================================================
  group('this week and the month', () {
    test('this week shows no done card and no evenings card', () {
      for (final p in Phone.values) {
        for (final l in _looks) {
          final w = _weekData(p, l, _today);
          expect(w.isThisWeek, isTrue);
          expect(w.label, 'Rest of the week');
        }
      }
    });

    // October plans: Saba's Vet, Plumber, Haircut, Late meeting (4); Ancy's
    // Team dinner, Lunch, Dance class, Pottery (4); shared Groceries,
    // Market, Movie night, Dinner at Riya's (4).
    test('October plan count: Saba 8, Ancy 8, Together 12 = 8 + 8 - 4', () {
      for (final p in Phone.values) {
        int n(Look l) => computeCalendarMonth(
          inputs: _inputs(p),
          year: 2026,
          month: 10,
          today: DateTime.utc(2026, 10, 21),
          who: _view(p, l),
        ).planCount;
        expect((n(Look.together), n(Look.saba), n(Look.ancy)), (12, 8, 8));
      }
    });

    for (final p in Phone.values) {
      for (final l in _looks) {
        testWidgets('month rendered: ${_phoneName(p)}, ${_lookName(l)}', (
          tester,
        ) async {
          await _pump(
            tester,
            V3CalendarMonthPage(
              hasBottomNav: false,
              initialDay: DateTime.utc(2026, 10, 21),
            ),
            p,
            l,
          );
          final n = l == Look.together ? 12 : 8;
          expect(_text('$n plans'), findsWidgets);
          if (_view(p, l) == V3View.partner) {
            expect(
              _text("${_partnerName(p)}'s month · $n plans"),
              findsOneWidget,
            );
          }
        });
      }
    }
  });

  // ===========================================================================
  // Today: Habits today and the Routines line
  // ===========================================================================
  group('today: Habits today and the Routines line', () {
    // Habits today: Saba walk, gym, water; Ancy yoga, water; Together all
    // four, water once. Saba kept walk only (gym and water not yet);
    // Ancy kept yoga and water.
    test('Habits today per view', () {
      for (final p in Phone.values) {
        List<String> ids(Look l) =>
            [for (final h in _dayData(p, l, _today).habitsToday) h.habitId]
              ..sort();
        expect(ids(Look.saba), ['h_gym', 'h_walk', 'h_water']);
        expect(ids(Look.ancy), ['h_water', 'h_yoga']);
        expect(ids(Look.together), ['h_gym', 'h_walk', 'h_water', 'h_yoga']);
        expect(_dayData(p, Look.saba, _today).habitsLeftToday, 2);
        expect(_dayData(p, Look.ancy, _today).habitsLeftToday, 0);
      }
      // Rule 4 again: Together's water is the phone owner's.
      expect(_dayData(Phone.saba, Look.together, _today).habitsLeftToday, 2);
      expect(_dayData(Phone.ancy, Look.together, _today).habitsLeftToday, 1);
    });

    // Routines today: Coffee and breakfast done; Dinner, Bins, Lights out
    // not yet. Saba: coffee, dinner, bins, lights = 1 of 4 done (3 left).
    // Ancy: coffee, breakfast, dinner, lights = 2 of 4 (2 left).
    // Together: 5, 2 done (3 left) = Saba 4 + Ancy 4 - 3 shared.
    test('the Routines line per view: Saba + Ancy - shared = Together', () {
      for (final p in Phone.values) {
        List<String> ids(Look l) => [
          for (final s in _dayData(p, l, _today).routineStops) s.routineEventId,
        ];
        expect(ids(Look.saba), [
          're_coffee',
          're_dinner',
          're_bins',
          're_lights',
        ]);
        expect(ids(Look.ancy), [
          're_coffee',
          're_breakfast',
          're_dinner',
          're_lights',
        ]);
        expect(ids(Look.together), [
          're_coffee',
          're_breakfast',
          're_dinner',
          're_bins',
          're_lights',
        ]);
        int left(Look l) => _dayData(p, l, _today).routinesLeftToday;
        expect(
          (left(Look.together), left(Look.saba), left(Look.ancy)),
          (3, 3, 2),
        );
        // Jobs at home is the whole home in every view.
        for (final l in _looks) {
          expect(_dayData(p, l, _today).jobsAtHome, 5);
        }
      }
    });

    test('the owner on each stop reads from the phone', () {
      final bins = _dayData(
        Phone.saba,
        Look.together,
        _today,
      ).routineStops.firstWhere((s) => s.routineEventId == 're_bins');
      final binsOnAncy = _dayData(
        Phone.ancy,
        Look.together,
        _today,
      ).routineStops.firstWhere((s) => s.routineEventId == 're_bins');
      expect(bins.owner, V3TimeOwner.viewer);
      expect(binsOnAncy.owner, V3TimeOwner.partner);
    });

    for (final p in Phone.values) {
      for (final l in _looks) {
        testWidgets('today rendered: ${_phoneName(p)}, ${_lookName(l)}', (
          tester,
        ) async {
          await _pump(tester, _dayPage(_today), p, l);
          final d = _dayData(p, l, _today);
          expect(find.byKey(V3CalendarDayPage.habitsTodayKey), findsOneWidget);
          for (final h in d.habitsToday) {
            expect(
              find.byKey(V3CalendarDayPage.habitTodayRowKey(h.habitId)),
              findsOneWidget,
            );
          }
          expect(
            find.byKey(V3CalendarDayPage.habitTodayRowKey('h_yoga')),
            l == Look.saba ? findsNothing : findsOneWidget,
          );
          expect(
            find.byKey(V3CalendarDayPage.habitTodayRowKey('h_walk')),
            l == Look.ancy ? findsNothing : findsOneWidget,
          );
          expect(find.byKey(V3CalendarDayPage.routinesFootKey), findsOneWidget);
          for (final s in d.routineStops) {
            expect(
              find.byKey(V3RoutinesFoot.stopKey(s.routineEventId)),
              findsOneWidget,
            );
          }
          expect(
            _text('${d.routinesLeftToday} left today · 5 jobs at home'),
            findsOneWidget,
          );
        });
      }
    }
  });

  // ===========================================================================
  // The Routines page
  // ===========================================================================
  group('the Routines page', () {
    test('rows per view, both phones', () {
      for (final p in Phone.values) {
        List<String> ids(Look l) {
          final d = computeRoutinesPage(
            sources: _sources,
            people: _people(p),
            today: DateTime.utc(2026, 10, 21),
            now: _now,
            view: _view(p, l),
          );
          expect(d.total, 5);
          return [
            for (final g in d.groups)
              for (final r in g.$2) r.id,
          ];
        }

        expect(ids(Look.together), [
          're_coffee',
          're_breakfast',
          're_dinner',
          're_bins',
          're_lights',
        ]);
        expect(ids(Look.saba), [
          're_coffee',
          're_dinner',
          're_bins',
          're_lights',
        ]);
        expect(ids(Look.ancy), [
          're_coffee',
          're_breakfast',
          're_dinner',
          're_lights',
        ]);
      }
    });

    for (final p in Phone.values) {
      for (final l in _looks) {
        testWidgets('rendered: ${_phoneName(p)}, ${_lookName(l)}', (
          tester,
        ) async {
          await _pump(tester, const V3RoutinesPage(hasBottomNav: false), p, l);
          expect(
            find.byKey(V3RoutinesPage.rowKey('re_bins')),
            l == Look.ancy ? findsNothing : findsOneWidget,
          );
          expect(
            find.byKey(V3RoutinesPage.rowKey('re_breakfast')),
            l == Look.saba ? findsNothing : findsOneWidget,
          );
          expect(
            find.byKey(V3RoutinesPage.rowKey('re_coffee')),
            findsOneWidget,
          );
        });
      }
    }
  });

  // ===========================================================================
  // The Habits page: counts and read only
  // ===========================================================================
  group('the Habits page', () {
    test('habit counts per view, both phones', () {
      for (final p in Phone.values) {
        final people = _people(p);
        int n(String member) => computeHabitsPage(
          sources: _sources,
          people: people,
          member: member,
          today: DateTime.utc(2026, 10, 21),
        ).habitCount;
        expect(n(_saba), 3);
        expect(n(_ancy), 2);
        final both = computeHabitsTogether(
          sources: _sources,
          people: people,
          partnerId: people.partnerId!,
          viewerName: p == Phone.saba ? 'Saba' : 'Ancy',
          partnerName: _partnerName(p),
          today: DateTime.utc(2026, 10, 21),
        );
        // The shared habit is one row in Together: 3 + 2 - 1.
        expect(both.habitCount, 4);
      }
    });

    for (final p in Phone.values) {
      testWidgets('${_phoneName(p)}: the partner\'s view is read only', (
        tester,
      ) async {
        final writer = FakeHabitWriter();
        await _pump(
          tester,
          const V3HabitsPage(hasBottomNav: false, initialWho: V3View.partner),
          p,
          p == Phone.saba ? Look.ancy : Look.saba,
          habitWriter: writer,
        );
        final n = p == Phone.saba ? 2 : 3;
        expect(
          _text('${_partnerName(p)} · $n habits · read only'),
          findsOneWidget,
        );
        expect(find.byKey(V3HabitsPage.addKey), findsNothing);
        // The partner's own habit: no tick.
        final theirs = p == Phone.saba ? 'h_yoga' : 'h_gym';
        await tester.tap(find.byKey(V3HabitsPage.circleKey(theirs)));
        await tester.pumpAndSettle();
        expect(writer.keeps, isEmpty);
        // Opened: no pencil, no Pause or Stop.
        await tester.tap(find.byKey(V3HabitsPage.rowKey(theirs)));
        await tester.pumpAndSettle();
        expect(find.byKey(V3HabitView.pageKey), findsOneWidget);
        expect(find.byKey(V3HabitView.editKey), findsNothing);
        expect(find.byKey(V3HabitView.pauseKey), findsNothing);
        expect(find.byKey(V3HabitView.stopKey), findsNothing);
      });

      testWidgets('${_phoneName(p)}: your own view ticks and edits', (
        tester,
      ) async {
        final writer = FakeHabitWriter();
        await _pump(
          tester,
          const V3HabitsPage(hasBottomNav: false),
          p,
          p == Phone.saba ? Look.saba : Look.ancy,
          habitWriter: writer,
        );
        expect(find.byKey(V3HabitsPage.addKey), findsOneWidget);
        final mine = p == Phone.saba ? 'h_gym' : 'h_yoga';
        await tester.tap(find.byKey(V3HabitsPage.circleKey(mine)));
        await tester.pumpAndSettle();
        expect(writer.keeps, hasLength(1));
        expect(writer.keeps.single, startsWith('$mine|2026-10-21|'));
      });

      testWidgets('${_phoneName(p)}: Together opens the partner\'s habit '
          'read only', (tester) async {
        await _pump(
          tester,
          const V3HabitsPage(hasBottomNav: false, initialWho: V3View.together),
          p,
          Look.together,
        );
        final theirs = p == Phone.saba ? 'h_yoga' : 'h_gym';
        await tester.tap(find.byKey(V3HabitsPage.togetherRowKey(theirs)));
        await tester.pumpAndSettle();
        expect(find.byKey(V3HabitView.pageKey), findsOneWidget);
        expect(find.byKey(V3HabitView.editKey), findsNothing);
        expect(find.byKey(V3HabitView.pauseKey), findsNothing);
      });

      for (final l in [
        Look.together,
        p == Phone.saba ? Look.ancy : Look.saba,
      ]) {
        testWidgets('${_phoneName(p)}, ${_lookName(l)}: the partner\'s habit '
            'from the Day view is read only', (tester) async {
          await _pump(tester, _dayPage(_today), p, l);
          final theirs = p == Phone.saba ? 'h_yoga' : 'h_gym';
          await tester.tap(
            find.byKey(V3CalendarDayPage.habitTodayRowKey(theirs)),
          );
          await tester.pumpAndSettle();
          expect(find.byKey(V3HabitView.pageKey), findsOneWidget);
          expect(find.byKey(V3HabitView.editKey), findsNothing);
          expect(find.byKey(V3HabitView.pauseKey), findsNothing);
          expect(find.byKey(V3HabitView.stopKey), findsNothing);
        });
      }

      testWidgets('${_phoneName(p)}: your own habit from the Day view keeps '
          'its pencil', (tester) async {
        await _pump(
          tester,
          _dayPage(_today),
          p,
          p == Phone.saba ? Look.saba : Look.ancy,
        );
        final mine = p == Phone.saba ? 'h_gym' : 'h_yoga';
        await tester.tap(find.byKey(V3CalendarDayPage.habitTodayRowKey(mine)));
        await tester.pumpAndSettle();
        expect(find.byKey(V3HabitView.pageKey), findsOneWidget);
        expect(find.byKey(V3HabitView.editKey), findsOneWidget);
      });
    }
  });

  // ===========================================================================
  // Asks and the waiting plan
  // ===========================================================================
  group('asks follow the phone, not the view', () {
    // Saba asked Ancy to join Movie night (Tue 27 Oct, 8 PM).
    final ask = LocalTimeAsk(
      id: 'ask_movie',
      homeId: _home,
      kind: 'join',
      subjectId: 'p_movie',
      fromMember: _saba,
      toMember: _ancy,
      scope: 'once',
      proposedStart: _oct(27, 20),
      proposedEnd: _oct(27, 22, 30),
      status: kAskWaiting,
      createdAt: _oct(21, 12),
    );
    // A plan of Saba's waiting for Ancy (the plan is Saba's until she
    // answers).
    final sources = sweepSources(
      plans: [
        for (final p in _plans)
          p.id == 'p_movie' ? p.copyWith(owner: const Value(_saba)) : p,
      ],
    );

    test(
      'the card is on the asked phone; the waiting plan on the asker\'s',
      () {
        expect(asksWaitingFor([ask], _ancy, _now), [ask]);
        expect(asksWaitingFor([ask], _saba, _now), isEmpty);
        expect(askSentAbout([ask], 'p_movie', _saba, _now), ask);
        expect(askSentAbout([ask], 'p_movie', _ancy, _now), isNull);
      },
    );

    for (final p in Phone.values) {
      for (final l in _looks) {
        testWidgets('Day view: ${_phoneName(p)}, ${_lookName(l)}', (
          tester,
        ) async {
          await _pump(
            tester,
            _dayPage(_today),
            p,
            l,
            sources: sources,
            asks: [ask],
          );
          expect(
            find.byKey(V3AskCard.cardKey),
            p == Phone.ancy ? findsOneWidget : findsNothing,
          );
          if (p == Phone.ancy) expect(_text('SABA ASKED YOU'), findsOneWidget);
        });
      }
    }
  });

  // ===========================================================================
  // Empty lines
  // ===========================================================================
  group('empty lines follow the view', () {
    // A home with no routines or habits; one plan of Saba's on Sat 24 Oct.
    final sources = V3TimeSources(
      plans: [_plans.firstWhere((p) => p.id == 'p_haircut')],
    );

    for (final p in Phone.values) {
      for (final l in _looks) {
        testWidgets('Thu 22 Oct, nothing: ${_phoneName(p)}, ${_lookName(l)}', (
          tester,
        ) async {
          await _pump(
            tester,
            _dayPage(DateTime(2026, 10, 22)),
            p,
            l,
            sources: sources,
          );
          final v = _view(p, l);
          expect(find.byKey(V3CalendarDayPage.emptyKey), findsOneWidget);
          expect(_text(emptyDayLine(v, _partnerName(p))), findsOneWidget);
          expect(
            _text(switch (v) {
              V3View.together => 'A free day for both of you.',
              V3View.viewer => 'A free day for you.',
              V3View.partner => 'A free day for ${_partnerName(p)}.',
            }),
            findsOneWidget,
          );
        });

        testWidgets('Sat 24 Oct, only Saba\'s haircut: ${_phoneName(p)}, '
            '${_lookName(l)}', (tester) async {
          await _pump(tester, _dayPage(_laterDay), p, l, sources: sources);
          // Empty only in Ancy's view.
          expect(
            find.byKey(V3CalendarDayPage.emptyKey),
            l == Look.ancy ? findsOneWidget : findsNothing,
          );
          if (l == Look.ancy) {
            expect(
              _text(
                p == Phone.ancy
                    ? 'A free day for you.'
                    : 'A free day for Ancy.',
              ),
              findsOneWidget,
            );
          }
        });

        testWidgets('the week ahead, empty: ${_phoneName(p)}, '
            '${_lookName(l)}', (tester) async {
          await _pump(
            tester,
            V3CalendarWeekPage(
              hasBottomNav: false,
              initialDay: DateTime.utc(2026, 11, 4),
            ),
            p,
            l,
            sources: sources,
          );
          expect(find.byKey(V3CalendarWeekPage.emptyKey), findsOneWidget);
          expect(
            _text(emptyWeekLine(_view(p, l), _partnerName(p))),
            findsOneWidget,
          );
        });
      }
    }
  });
}
