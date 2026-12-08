import 'package:clock/clock.dart';
import 'package:cove/v3/pickers/v3_day_picker.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/add/v3_add_sheet_frame.dart';
import 'package:cove/v3/time/routines/routine_reminders.dart';
import 'package:cove/v3/time/routines/routine_writer.dart';
import 'package:cove/v3/time/routines/routines_data.dart';
import 'package:cove/v3/time/routines/v3_routine_form.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/sheets/v3_routine_sheet.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'routines_harness.dart';
import 'time_page_harness.dart';
import 'time_sheets_harness.dart';

const _you = V3TimeFixture.youId;
const _ancy = V3TimeFixture.ancyId;
final DateTime _today = DateTime.utc(2026, 10, 21);

Finder _text(String s) => find.textContaining(s, findRichText: true);

RoutinesPageData _page(
  V3TimeSources s, {
  RoutineFilter filter = RoutineFilter.all,
  DateTime? today,
}) => computeRoutinesPage(
  sources: s,
  people: kTimePagePeople,
  today: today ?? _today,
  now: kTimePageNow,
  filter: filter,
);

Future<void> _pump(
  WidgetTester tester, {
  Widget? home,
  V3TimeSources? sources,
  FakeRoutineWriter? writer,
  FakeTickWriter? tick,
  double textScale = 1,
  double height = 900,
}) async {
  tester.view
    ..physicalSize = Size(411, height) * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(kTimePageNow), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: routinesOverrides(
          sources: sources,
          writer: writer,
          tick: tick,
        ),
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: home ?? const V3RoutinesPage(hasBottomNav: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

Future<void> _openForm(
  WidgetTester tester, {
  String? id,
  FakeRoutineWriter? writer,
  RoutineDraft draft = const RoutineDraft(),
  double textScale = 1,
}) async {
  await _pump(
    tester,
    writer: writer,
    textScale: textScale,
    height: textScale > 1 ? 2400 : 1300,
    home: TimeSheetLauncher(
      open: (ctx) => id == null
          ? V3Sheet.show<void>(
              context: ctx,
              barrierLabel: 'Dismiss sheet',
              builder: (_) => V3RoutineForm(
                initialDraft: draft,
                toastHost: V3ToastHost.maybeOf(ctx),
              ),
            )
          : V3RoutineForm.show(ctx, routineEventId: id),
    ),
  );
  await tester.tap(find.byKey(TimeSheetLauncher.openKey));
  await tester.pumpAndSettle();
}

V3TimeSources _sourcesWith({
  List<LocalRoutine>? routines,
  List<LocalRoutineEvent>? events,
  List<LocalRoutineTick>? ticks,
}) {
  final s = V3TimeFixture.today().toSources();
  return V3TimeSources(
    plans: s.plans,
    routines: routines ?? s.routines,
    routineEvents: events ?? s.routineEvents,
    ticks: ticks ?? s.ticks,
    skips: s.skips,
    ownerOverrides: s.ownerOverrides,
    habits: s.habits,
    checkins: s.checkins,
    restDays: s.restDays,
  );
}

void main() {
  group('grouping and counts', () {
    final s = V3TimeFixture.today().toSources();

    test('All 11, Yours 4, Ancy\'s 4, Together 3', () {
      final p = _page(s);
      expect(p.counts, {
        RoutineFilter.all: 11,
        RoutineFilter.yours: 4,
        RoutineFilter.partner: 4,
        RoutineFilter.together: 3,
      });
      expect(
        [for (final g in p.groups) (g.$1, g.$2.length)],
        [
          (RoutineGroup.day, 7),
          (RoutineGroup.week, 2),
          (RoutineGroup.month, 2),
        ],
      );
      final day = p.groups.first.$2;
      expect(day.map((r) => r.timeMain).toList(), [
        '6:00',
        '7:00',
        '7:30',
        '6:35',
        '8:00',
        '9:00',
        '10:30',
      ]);
      expect(day.first.timeSmall, 'AM');
      expect(day[3].timeSmall, 'PM');
      expect(day[2].frequencyLine, 'Mon, Wed, Fri · 20 min');
      expect(day.first.frequencyLine, 'Every day · 30 min');
      final week = p.groups[1].$2;
      expect(week.first.frequencyLine, 'Saturdays · 30 min');
      expect(week.last.frequencyLine, 'Sundays · 20 min');
      final month = p.groups[2].$2;
      expect([month.first.timeMain, month.first.timeSmall], ['1', 'ST']);
      expect([month.last.timeMain, month.last.timeSmall], ['15', 'TH']);
      expect(month.first.frequencyLine, 'On the 1st · 5 min');
    });

    test('each chip keeps only its owner, and empty groups are left out', () {
      int rows(RoutineFilter f) =>
          _page(s, filter: f).groups.fold(0, (n, g) => n + g.$2.length);
      expect(rows(RoutineFilter.yours), 4);
      expect(rows(RoutineFilter.partner), 4);
      expect(rows(RoutineFilter.together), 3);
      // Together has only daily jobs: one group.
      expect(_page(s, filter: RoutineFilter.together).groups.map((g) => g.$1), [
        RoutineGroup.day,
      ]);
      // Counts stay the same whatever the chip.
      expect(
        _page(s, filter: RoutineFilter.yours).counts[RoutineFilter.all],
        11,
      );
    });

    test('a skipped date and a handover show on the row', () {
      final day = _page(s).groups.first.$2;
      expect(
        day.firstWhere((r) => r.id == 're_dinner').status,
        'Skipped tonight',
      );
      expect(day.firstWhere((r) => r.id == 're_walk').status, "Ancy's tonight");
      // Tomorrow neither shows.
      final next = _page(s, today: addDays(_today, 1)).groups.first.$2;
      expect(next.every((r) => r.status == null), isTrue);
    });

    test('a waiting handover ask shows "Asked Ancy" in burnt', () {
      final p = computeRoutinesPage(
        sources: s,
        people: kTimePagePeople,
        today: _today,
        now: kTimePageNow,
        asks: [
          LocalTimeAsk(
            id: 'a1',
            homeId: V3TimeFixture.homeId,
            kind: 'handover',
            subjectId: 're_meals',
            fromMember: _you,
            toMember: _ancy,
            scope: 'fromNowOn',
            status: 'waiting',
            createdAt: kTimePageNow,
          ),
        ],
      );
      final row = p.groups[1].$2.firstWhere((r) => r.id == 're_meals');
      expect(row.status, 'Asked Ancy');
      expect(row.statusBurnt, isTrue);
    });

    test('a stopped routine is left out', () {
      final events = [
        for (final e in s.routineEvents)
          e.id == 're_gas' ? e.copyWith(isActive: const Value(false)) : e,
      ];
      final p = _page(_sourcesWith(events: events));
      expect(p.counts[RoutineFilter.all], 10);
      expect(p.groups[2].$2.map((r) => r.id), ['re_purifier']);
    });
  });

  group('the monthly day-of-month rule', () {
    RoutineInput monthly(int dom) => RoutineInput(
      id: 'm',
      title: 'Rent',
      startMinute: 600,
      endMinute: 615,
      frequency: RoutineFrequency.monthly,
      dayOfMonth: dom,
    );

    test('the 31st runs on the last day of a short month', () {
      final r = monthly(31);
      expect(routineRunsOn(r, DateTime.utc(2026, 4, 30)), isTrue);
      expect(routineRunsOn(r, DateTime.utc(2026, 4, 29)), isFalse);
      expect(routineRunsOn(r, DateTime.utc(2026, 2, 28)), isTrue);
      expect(routineRunsOn(r, DateTime.utc(2028, 2, 28)), isFalse);
      expect(routineRunsOn(r, DateTime.utc(2028, 2, 29)), isTrue);
      expect(routineRunsOn(r, DateTime.utc(2026, 5, 31)), isTrue);
      expect(routineRunsOn(r, DateTime.utc(2026, 5, 30)), isFalse);
    });

    test('the 30th runs on 28 Feb and the 15th only on the 15th', () {
      expect(routineRunsOn(monthly(30), DateTime.utc(2026, 2, 28)), isTrue);
      expect(routineRunsOn(monthly(15), DateTime.utc(2026, 2, 15)), isTrue);
      expect(routineRunsOn(monthly(15), DateTime.utc(2026, 2, 28)), isFalse);
    });

    test('the row says "On the 31st" with 31 and ST', () {
      final s = V3TimeFixture.today().toSources();
      final events = [
        for (final e in s.routineEvents)
          e.id == 're_gas' ? e.copyWith(dayOfMonth: const Value(31)) : e,
      ];
      final row = _page(_sourcesWith(events: events)).groups[2].$2.last;
      expect(row.frequencyLine, 'On the 31st · 5 min');
      expect([row.timeMain, row.timeSmall], ['31', 'ST']);
    });
  });

  group('ticking', () {
    test('a tick takes the job off today, and the next day it is back', () {
      final s = V3TimeFixture.today().toSources();
      final tick = LocalRoutineTick(
        homeId: V3TimeFixture.homeId,
        routineEventId: 're_lights_out',
        date: '2026-10-21',
        memberId: _you,
        doneAt: kTimePageNow,
      );
      List<String> left(V3TimeSources src, DateTime now) => computeTimePage(
        sources: src,
        people: kTimePagePeople,
        now: now,
        zone: const CoveTimeZone.fixed(Duration.zero),
      ).routinesLeft.map((r) => r.routineEventId).toList();

      final now = DateTime.utc(2026, 10, 21, 18, 30);
      expect(left(s, now), contains('re_lights_out'));
      final ticked = _sourcesWith(ticks: [...s.ticks, tick]);
      expect(left(ticked, now), isNot(contains('re_lights_out')));
      // Undo clears the row: back to the list.
      expect(left(s, now), contains('re_lights_out'));
      // The next day resets.
      expect(
        left(ticked, DateTime.utc(2026, 10, 22, 6)),
        contains('re_lights_out'),
      );
    });

    testWidgets('"Done for today" from a row ticks, and Undo clears it', (
      tester,
    ) async {
      final tick = FakeTickWriter();
      await _pump(tester, tick: tick, height: 2000);
      await tester.tap(find.byKey(V3RoutinesPage.rowKey('re_lights_out')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3RoutineSheet.sheetKey), findsOneWidget);
      expect(find.text('ROUTINE · TOGETHER'), findsOneWidget);
      await tester.tap(find.byKey(V3RoutineSheet.doneKey));
      await tester.pumpAndSettle();
      expect(tick.ticked, ['re_lights_out|2026-10-21|$_you']);
      expect(find.text('Lights out, done'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(tick.unticked, ['re_lights_out|2026-10-21|$_you']);
    });
  });

  group('v2 routines upgrade and appear', () {
    test('v2 rows get a frequency and show in their group', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final store = LocalStateStoreImpl(db);
      const home = 'home_v2';
      final at = DateTime.utc(2026, 1, 1);
      Future<void> apply(String type, Map<String, dynamic> p) =>
          store.applyEvent(
            homeId: home,
            eventType: type,
            payload: p,
            timestamp: at,
            authorId: _you,
          );
      // v2 grouped jobs under "Weekdays", "Everyday" and "Weekend" parents.
      await apply('routine_created', {
        'id': 'p_week',
        'name': 'Weekdays',
        'days_json': '[1,2,3,4,5]',
      });
      await apply('routine_created', {
        'id': 'p_all',
        'name': 'Everyday',
        'days_json': '[1,2,3,4,5,6,7]',
      });
      await apply('routine_created', {
        'id': 'p_sat',
        'name': 'Saturday',
        'days_json': '[6]',
      });
      for (final (id, parent, title, start) in [
        ('e1', 'p_week', 'School run', 8 * 60),
        ('e2', 'p_week', 'Gym', 7 * 60),
        ('e3', 'p_all', 'Dishes', 21 * 60),
        ('e4', 'p_sat', 'Laundry', 10 * 60),
      ]) {
        await apply('routine_event_created', {
          'id': id,
          'routine_id': parent,
          'title': title,
          'start_minutes': start,
          'end_minutes': start + 30,
          'owner': _you,
        });
      }
      final sources = V3TimeSources(
        routines: await db.select(db.localRoutines).get(),
        routineEvents: await db.select(db.localRoutineEvents).get(),
      );
      final p = _page(sources);
      expect(p.counts[RoutineFilter.all], 4);
      expect(p.counts[RoutineFilter.yours], 4);
      final day = p.groups.first.$2;
      expect(p.groups.first.$1, RoutineGroup.day);
      expect(day.map((r) => r.title), ['Gym', 'School run', 'Dishes']);
      expect(day.first.frequencyLine, 'Mon, Tue, Wed, Thu, Fri · 30 min');
      expect(day.last.frequencyLine, 'Every day · 30 min');
      expect(p.groups[1].$1, RoutineGroup.week);
      expect(p.groups[1].$2.single.frequencyLine, 'Saturdays · 30 min');
    });
  });

  group('the writer', () {
    late List<({String type, Map<String, dynamic> payload})> emitted;
    late ProviderContainer c;

    setUp(() {
      emitted = [];
      c = ProviderContainer(
        overrides: [
          activeHomeIdProvider.overrideWith(_Home.new),
          coveEmitActionProvider.overrideWithValue(({
            required String eventType,
            required Map<String, dynamic> payload,
            String? targetHomeId,
            bool isPrivate = false,
          }) async {
            emitted.add((type: eventType, payload: payload));
          }),
        ],
      );
    });
    tearDown(() => c.dispose());

    test(
      'a new routine is its own parent and job, with the v20 fields',
      () async {
        await c
            .read(v3RoutineWriterProvider)
            .create(
              const RoutineDraft(
                name: ' Take out the recycling ',
                howOften: RoutineHowOften.someDays,
                days: [2, 5],
                reminderBoth: true,
              ),
              kTimePagePeople,
            );
        expect(emitted.map((e) => e.type), [
          'routine_created',
          'routine_event_created',
        ]);
        expect(emitted.first.payload['days_json'], '[2,5]');
        final job = emitted.last.payload;
        expect(job['routine_id'], emitted.first.payload['id']);
        expect(job['title'], 'Take out the recycling');
        expect(job['frequency'], 'days');
        expect(job['start_minutes'], 21 * 60);
        expect(job['end_minutes'], 21 * 60 + 15);
        expect(job['owner'], _you);
        expect(job['reminder_minutes'], 10);
        expect(job['reminder_both'], isTrue);
      },
    );

    test(
      'a shared v2 parent is left alone when one job changes its days',
      () async {
        final s = V3TimeFixture.today().toSources();
        final e = s.routineEvents.firstWhere((x) => x.id == 're_plants');
        final parent = s.routines.firstWhere((r) => r.id == e.routineId);
        await c
            .read(v3RoutineWriterProvider)
            .update(
              e,
              const RoutineDraft(
                name: 'Water the plants',
                howOften: RoutineHowOften.everyWeek,
                weekday: 3,
              ),
              kTimePagePeople,
              parent: parent,
              siblings: 2,
            );
        expect(emitted.map((x) => x.type), [
          'routine_created',
          'routine_event_updated',
        ]);
        expect(emitted.first.payload['id'], isNot(parent.id));
        expect(emitted.last.payload['routine_id'], emitted.first.payload['id']);
        expect(emitted.last.payload['frequency'], 'weekly');
      },
    );

    test('its own parent is updated; stop and Undo flip is_active', () async {
      final s = V3TimeFixture.today().toSources();
      final e = s.routineEvents.firstWhere((x) => x.id == 're_gas');
      final parent = s.routines.firstWhere((r) => r.id == e.routineId);
      final w = c.read(v3RoutineWriterProvider);
      await w.update(
        e,
        const RoutineDraft(
          name: 'Book the gas cylinder',
          howOften: RoutineHowOften.everyMonth,
          dayOfMonth: 31,
        ),
        kTimePagePeople,
        parent: parent,
      );
      expect(emitted.map((x) => x.type), ['routine_event_updated']);
      expect(emitted.last.payload['day_of_month'], 31);
      await w.setActive(e, active: false);
      expect(emitted.last.payload['is_active'], isFalse);
      await w.setActive(e, active: true);
      expect(emitted.last.payload['is_active'], isTrue);
    });
  });

  group('reminders', () {
    final s = V3TimeFixture.today().toSources();
    final now = DateTime.utc(2026, 10, 21, 12);
    const utc = CoveTimeZone.fixed(Duration.zero);
    V3TimeSources only(String id, {bool both = false, int minutes = 10}) =>
        _sourcesWith(
          events: [
            for (final e in s.routineEvents)
              if (e.id == id)
                e.copyWith(
                  reminderMinutes: Value(minutes),
                  reminderBoth: Value(both),
                ),
          ],
        );
    List<RoutineReminderPlan> plan(V3TimeSources src, V3TimePeople people) =>
        planRoutineReminders(sources: src, people: people, now: now, zone: utc);
    const ancy = V3TimePeople(
      viewerId: _ancy,
      partnerId: _you,
      partnerName: 'Saba',
    );

    test('the owner gets it, the other person only with Both', () {
      final mine = plan(only('re_meals'), kTimePagePeople);
      expect(mine.single.routineEventId, 're_meals');
      // Next Sunday 25 Oct, 6 PM, 10 minutes before.
      expect(mine.single.at, DateTime.utc(2026, 10, 25, 17, 50));
      expect(plan(only('re_meals'), ancy), isEmpty);
      expect(plan(only('re_meals', both: true), ancy), hasLength(1));
    });

    test('a Together job reminds both of you', () {
      expect(plan(only('re_lights_out'), kTimePagePeople), hasLength(1));
      expect(plan(only('re_lights_out'), ancy), hasLength(1));
    });

    test('a handover tonight moves tonight\'s reminder; skips are passed', () {
      // re_walk is Ancy's tonight: your next reminder is tomorrow.
      final mine = plan(only('re_walk'), kTimePagePeople);
      expect(mine.single.at, DateTime.utc(2026, 10, 22, 20, 50));
      expect(
        plan(only('re_walk'), ancy).single.at,
        DateTime.utc(2026, 10, 21, 20, 50),
      );
      // re_dinner is skipped tonight.
      expect(
        plan(only('re_dinner'), kTimePagePeople).single.at,
        DateTime.utc(2026, 10, 22, 19, 50),
      );
    });

    test('a ticked day and a stopped routine get none', () {
      final ticked = _sourcesWith(
        events: only('re_lights_out').routineEvents,
        ticks: [
          LocalRoutineTick(
            homeId: V3TimeFixture.homeId,
            routineEventId: 're_lights_out',
            date: '2026-10-21',
            memberId: _ancy,
            doneAt: now,
          ),
        ],
      );
      expect(
        plan(ticked, kTimePagePeople).single.at,
        DateTime.utc(2026, 10, 22, 22, 20),
      );
      final stopped = _sourcesWith(
        events: [
          for (final e in only('re_lights_out').routineEvents)
            e.copyWith(isActive: const Value(false)),
        ],
      );
      expect(plan(stopped, kTimePagePeople), isEmpty);
    });

    test('a monthly reminder on the 31st lands on 30 Nov', () {
      final src = _sourcesWith(
        events: [
          for (final e in s.routineEvents)
            if (e.id == 're_gas')
              e.copyWith(
                dayOfMonth: const Value(31),
                reminderMinutes: const Value(60),
              ),
        ],
      );
      final p = planRoutineReminders(
        sources: src,
        people: kTimePagePeople,
        now: DateTime.utc(2026, 11, 2),
        zone: utc,
      );
      expect(p.single.at, DateTime.utc(2026, 11, 30, 9));
    });
  });

  group('the page', () {
    testWidgets('shows the header, the live chips and the three groups', (
      tester,
    ) async {
      await _pump(tester, height: 2000);
      expect(find.text('Routines'), findsOneWidget);
      expect(
        find.text('Jobs at home. One owner each, from noticing to done.'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('All, 11'), findsOneWidget);
      expect(find.bySemanticsLabel('Yours, 4'), findsOneWidget);
      expect(find.bySemanticsLabel("Ancy's, 4"), findsOneWidget);
      expect(find.bySemanticsLabel('Together, 3'), findsOneWidget);
      expect(find.text('Every day'), findsOneWidget);
      expect(find.text('Every week'), findsOneWidget);
      expect(find.text('Every month'), findsOneWidget);
      expect(find.text('6:35'), findsOneWidget);
      expect(find.text('ST'), findsOneWidget);
      expect(_text('Skipped tonight'), findsOneWidget);
      expect(_text("Ancy's tonight"), findsOneWidget);
    });

    testWidgets('a chip filters the rows and hides empty groups', (
      tester,
    ) async {
      await _pump(tester, height: 2000);
      await tester.ensureVisible(
        find.byKey(V3RoutinesPage.chipKey(RoutineFilter.together)),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(V3RoutinesPage.chipKey(RoutineFilter.together)),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(V3RoutinesPage.groupKey(RoutineGroup.day)),
        findsOneWidget,
      );
      expect(
        find.byKey(V3RoutinesPage.groupKey(RoutineGroup.week)),
        findsNothing,
      );
      expect(
        find.byKey(V3RoutinesPage.groupKey(RoutineGroup.month)),
        findsNothing,
      );
      expect(find.byKey(V3RoutinesPage.rowKey('re_coffee')), findsOneWidget);
      expect(find.byKey(V3RoutinesPage.rowKey('re_walk')), findsNothing);
    });

    testWidgets('the + opens New routine', (tester) async {
      await _pump(tester);
      await tester.tap(find.byKey(V3RoutinesPage.addKey));
      await tester.pumpAndSettle();
      expect(find.text('What needs doing?'), findsOneWidget);
      expect(find.text('New routine'), findsOneWidget);
    });

    testWidgets('an empty page shows one calm line and the add button', (
      tester,
    ) async {
      await _pump(tester, sources: timeSourcesWith(noRoutines: true));
      expect(find.byKey(V3RoutinesPage.emptyKey), findsOneWidget);
      expect(find.text('Dinner, laundry, the plants.'), findsOneWidget);
      expect(find.byKey(V3RoutinesPage.chipsKey), findsNothing);
      await tester.tap(find.byKey(V3RoutinesPage.emptyAddKey));
      await tester.pumpAndSettle();
      expect(find.text('What needs doing?'), findsOneWidget);
    });

    testWidgets('text at 200% lays out without overflow', (tester) async {
      await _pump(tester, textScale: 2, height: 4000);
      expect(tester.takeException(), isNull);
      expect(find.text('Book the gas cylinder'), findsOneWidget);
    });

    testWidgets('screen reader order: header, chips, groups, rows', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, height: 2000);
      final labels = [
        'Back',
        'Add a routine',
        'Routines',
        'All, 11',
        'Every day',
        'Coffee together. 6:00 AM. Every day · 30 min',
        'Every week',
        "Change the bedsheets. 10:00 AM. Saturdays · 30 min",
        'Every month',
        'Book the gas cylinder. On the 1st. On the 1st · 5 min',
      ];
      var lastTop = -1.0;
      for (final l in labels) {
        final f = find.bySemanticsLabel(RegExp('^${RegExp.escape(l)}'));
        expect(f, findsWidgets, reason: l);
        final top = tester.getCenter(f.first).dy;
        expect(top, greaterThanOrEqualTo(lastTop), reason: l);
        lastTop = top;
      }
      final row = tester.getSemantics(
        find.bySemanticsLabel(RegExp('^Coffee together')),
      );
      expect(row.flagsCollection.isButton, isTrue);
      handle.dispose();
    });
  });

  group('the form', () {
    testWidgets('New routine shows its words and saves Every day', (
      tester,
    ) async {
      final writer = FakeRoutineWriter();
      await _openForm(tester, writer: writer);
      expect(find.text('NAME'), findsOneWidget);
      expect(find.text('WHO OWNS IT'), findsOneWidget);
      expect(
        find.text('One owner notices it, plans it and sees it through.'),
        findsOneWidget,
      );
      expect(find.text('HOW OFTEN'), findsOneWidget);
      expect(_text('9:00 PM'), findsOneWidget);
      expect(_text('15 min'), findsOneWidget);
      expect(_text('Just you, 10 min before'), findsOneWidget);
      expect(find.text('Shows on both calendars on the day.'), findsOneWidget);
      // No name: it asks for one.
      await tester.tap(find.byKey(V3RoutineForm.saveKey));
      await tester.pump();
      expect(find.text('Name the routine first'), findsOneWidget);
      expect(writer.created, isEmpty);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(V3RoutineForm.nameKey),
        'Take out the recycling',
      );
      await tester.tap(find.byKey(V3RoutineForm.saveKey));
      await tester.pumpAndSettle();
      final d = writer.created.single;
      expect(d.frequency, 'daily');
      expect(d.storedDays, [1, 2, 3, 4, 5, 6, 7]);
      expect(find.text('Take out the recycling is yours'), findsOneWidget);
    });

    testWidgets('Some days: the seven circles pick the days', (tester) async {
      final writer = FakeRoutineWriter();
      await _openForm(
        tester,
        writer: writer,
        draft: const RoutineDraft(name: 'Take out the recycling'),
      );
      expect(find.byKey(V3RoutineForm.dayKey(1)), findsNothing);
      await tester.tap(
        find.byKey(V3RoutineForm.oftenKey(RoutineHowOften.someDays)),
      );
      await tester.pumpAndSettle();
      for (final d in [1, 3, 4, 6, 7]) {
        await tester.tap(find.byKey(V3RoutineForm.dayKey(d)));
      }
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3RoutineForm.saveKey));
      await tester.pumpAndSettle();
      final d = writer.created.single;
      expect(d.frequency, 'days');
      expect(d.storedDays, [2, 5]);
    });

    testWidgets('Every week: one weekday', (tester) async {
      final writer = FakeRoutineWriter();
      await _openForm(
        tester,
        writer: writer,
        draft: const RoutineDraft(name: 'Change the bedsheets'),
      );
      await tester.tap(
        find.byKey(V3RoutineForm.oftenKey(RoutineHowOften.everyWeek)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3RoutineForm.dayKey(2)));
      await tester.tap(find.byKey(V3RoutineForm.dayKey(4)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3RoutineForm.saveKey));
      await tester.pumpAndSettle();
      final d = writer.created.single;
      expect(d.frequency, 'weekly');
      expect(d.storedDays, [4]);
    });

    testWidgets('Every month: a day number', (tester) async {
      final writer = FakeRoutineWriter();
      await _openForm(
        tester,
        writer: writer,
        draft: const RoutineDraft(name: 'Book the gas cylinder'),
      );
      await tester.tap(
        find.byKey(V3RoutineForm.oftenKey(RoutineHowOften.everyMonth)),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(V3RoutineForm.dayKey(1)), findsNothing);
      expect(_text('On the 1st'), findsOneWidget);
      await tester.tap(find.byKey(V3RoutineForm.dayOfMonthKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3DayOfMonthPicker), findsOneWidget);
      await tester.tap(find.byKey(V3DayOfMonthPicker.dayKey(12)));
      await tester.pumpAndSettle();
      expect(_text('On the 12th'), findsOneWidget);
      // Last day of the month is the 31st, which short months clamp.
      await tester.tap(find.byKey(V3RoutineForm.dayOfMonthKey));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(V3DayOfMonthPicker.lastDayKey));
      await tester.tap(find.byKey(V3DayOfMonthPicker.lastDayKey));
      await tester.pumpAndSettle();
      expect(_text('Last day of the month'), findsOneWidget);
      await tester.tap(find.byKey(V3RoutineForm.saveKey));
      await tester.pumpAndSettle();
      final d = writer.created.single;
      expect(d.frequency, 'monthly');
      expect(d.storedDayOfMonth, 31);
      expect(d.storedDays, isEmpty);
    });

    testWidgets('Remind: the time before, one tap', (tester) async {
      final writer = FakeRoutineWriter();
      await _openForm(
        tester,
        writer: writer,
        draft: const RoutineDraft(name: 'Dishes'),
      );
      await tester.tap(find.byKey(V3RoutineForm.remindKey));
      await tester.pumpAndSettle();
      expect(find.text('REMIND'), findsOneWidget);
      await tester.tap(find.byKey(V3PickerRows.rowKey('30 min before')));
      await tester.pumpAndSettle();
      expect(find.byType(V3Picker), findsNothing);
      expect(_text('Just you, 30 min before'), findsOneWidget);
      await tester.tap(find.byKey(V3RoutineForm.saveKey));
      await tester.pumpAndSettle();
      expect(writer.created.single.reminderMinutes, 30);
    });

    testWidgets('V3.9d: New routine keeps the shared header, no illustration', (
      tester,
    ) async {
      // 486:31760's isometric header icon is not on the artwork sheet.
      await _openForm(tester);
      final form = find.byKey(V3RoutineForm.formKey);
      expect(form, findsOneWidget);
      expect(
        find.descendant(of: form, matching: find.byType(V3Illustration)),
        findsNothing,
      );
      expect(
        find.descendant(of: form, matching: find.text('New routine')),
        findsOneWidget,
      );
    });

    testWidgets('Together changes the line under WHO OWNS IT', (tester) async {
      await _openForm(tester);
      await tester.tap(find.byKey(V3RoutineForm.whoKey(RoutineWho.together)));
      await tester.pumpAndSettle();
      expect(
        find.text('For things you do side by side, like dinner.'),
        findsOneWidget,
      );
      expect(_text('Both of you, 10 min before'), findsOneWidget);
    });

    testWidgets('closing with something typed asks "Discard this?"', (
      tester,
    ) async {
      await _openForm(tester);
      await tester.enterText(find.byKey(V3RoutineForm.nameKey), 'Dishes');
      await tester.pump();
      await tester.tap(find.byKey(V3AddSheetFrame.backButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3RoutineForm.formKey), findsNothing);
    });

    testWidgets('an untouched form closes without asking', (tester) async {
      await _openForm(tester);
      await tester.tap(find.byKey(V3AddSheetFrame.backButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsNothing);
      expect(find.byKey(V3RoutineForm.formKey), findsNothing);
    });

    testWidgets('a tap on a chip counts: Keep editing, then Discard', (
      tester,
    ) async {
      await _openForm(tester);
      await tester.tap(find.byKey(V3RoutineForm.whoKey(RoutineWho.together)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3AddSheetFrame.backButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      await tester.tap(find.byKey(V3DiscardPopup.keepButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3RoutineForm.formKey), findsOneWidget);
      // The dim asks too.
      await tester.tapAt(const Offset(200, 10));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3RoutineForm.formKey), findsNothing);
    });

    testWidgets(
      'Edit routine opens filled, saves, and asks before discarding',
      (tester) async {
        final writer = FakeRoutineWriter();
        await _openForm(tester, id: 're_plants', writer: writer);
        expect(find.text('Edit routine'), findsOneWidget);
        expect(find.text('Water the plants'), findsWidgets);
        expect(find.byKey(V3RoutineForm.stopKey), findsOneWidget);
        // Some days, Mon Wed Fri.
        final some = tester.getSemantics(
          find.byKey(V3RoutineForm.oftenKey(RoutineHowOften.someDays)),
        );
        expect(some, isSemantics(isSelected: true));
        // Nothing changed: closes at once.
        await tester.tap(find.byKey(V3AddSheetFrame.backButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3RoutineForm.formKey), findsNothing);

        await tester.tap(find.byKey(TimeSheetLauncher.openKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3RoutineForm.dayKey(2)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3AddSheetFrame.backButtonKey));
        await tester.pumpAndSettle();
        expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
        await tester.tap(find.byKey(V3DiscardPopup.keepButtonKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3RoutineForm.saveKey));
        await tester.pumpAndSettle();
        final u = writer.updated.single;
        expect(u.id, 're_plants');
        expect(u.draft.storedDays, [1, 2, 3, 5]);
      },
    );

    testWidgets('Stop this routine asks once and has a 5-second Undo', (
      tester,
    ) async {
      final writer = FakeRoutineWriter();
      await _openForm(tester, id: 're_gas', writer: writer);
      await tester.ensureVisible(find.byKey(V3RoutineForm.stopKey));
      await tester.tap(find.byKey(V3RoutineForm.stopKey));
      await tester.pumpAndSettle();
      // A centred pop-up over the form now (V3.14a).
      expect(find.byType(V3ConfirmPopup), findsOneWidget);
      expect(find.byType(V3Sheet), findsOneWidget, reason: 'the form only');
      expect(find.text('STOP THIS ROUTINE?'), findsOneWidget);
      expect(
        find.text('Nobody gets reminded anymore. Its history stays.'),
        findsOneWidget,
      );
      expect(find.text('Stop routine'), findsOneWidget);
      await tester.tap(find.byKey(V3StopRoutineConfirmSheet.confirmKey));
      await tester.pumpAndSettle();
      expect(writer.active, [(id: 're_gas', active: false)]);
      expect(find.text('Book the gas cylinder stopped'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(writer.active.last, (id: 're_gas', active: true));
    });

    testWidgets('"Edit routine" on the sheet opens the form', (tester) async {
      await _pump(tester);
      await tester.tap(find.byKey(V3RoutinesPage.rowKey('re_coffee')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3RoutineSheet.editKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3RoutineForm.formKey), findsOneWidget);
      expect(find.text('Edit routine'), findsOneWidget);
    });

    testWidgets('text at 200% lays out without overflow', (tester) async {
      await _openForm(
        tester,
        textScale: 2,
        draft: const RoutineDraft(
          name: 'Take out the recycling',
          howOften: RoutineHowOften.someDays,
          days: [2, 5],
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Save routine'), findsOneWidget);
    });

    testWidgets('screen reader order of the form', (tester) async {
      final handle = tester.ensureSemantics();
      await _openForm(
        tester,
        draft: const RoutineDraft(
          name: 'Take out the recycling',
          howOften: RoutineHowOften.someDays,
          days: [2, 5],
        ),
      );
      final labels = [
        'What needs doing?',
        'WHO OWNS IT',
        'You',
        'HOW OFTEN',
        'Some days',
        'Tuesday',
        'Time, 9:00 PM',
        'Takes, 15 min',
        'Remind, Just you, 10 min before',
        'Save routine',
      ];
      var lastTop = -1.0;
      for (final l in labels) {
        final f = find.bySemanticsLabel(RegExp('^${RegExp.escape(l)}'));
        expect(f, findsWidgets, reason: l);
        final top = tester.getCenter(f.first).dy;
        expect(top, greaterThanOrEqualTo(lastTop), reason: l);
        lastTop = top;
      }
      handle.dispose();
    });
  });
}

class _Home extends ActiveHomeNotifier {
  @override
  String? build() => V3TimeFixture.homeId;
}
