import 'dart:async';

import 'package:clock/clock.dart';
import 'package:cove/features/notifications/notification_copy.dart';
import 'package:cove/features/notifications/notification_models.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/v3/time/add_plan/add_plan_data.dart' show AddPlanWho;
import 'package:cove/v3/time/add_plan/v3_add_plan_flow.dart';
import 'package:cove/v3/time/asks/ask_data.dart';
import 'package:cove/v3/time/asks/ask_notifications.dart';
import 'package:cove/v3/time/asks/ask_providers.dart';
import 'package:cove/v3/time/asks/ask_writer.dart';
import 'package:cove/v3/time/asks/v3_ask_card.dart';
import 'package:cove/v3/time/asks/v3_clash_card.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/calendar/calendar_timeline.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/sheets/v3_plan_sheet.dart';
import 'package:cove/v3/time/time_data.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/widgets/v3_widgets.dart' show V3ToastHost;
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'add_plan_harness.dart';
import 'calendar_day_harness.dart';
import 'time_sheets_harness.dart'
    show FakeTimeSheetWriter, TimeSheetLauncher, timeSheetOverrides;
import 'time_page_harness.dart';

// PLACEHOLDER figures from frames 486:30144 and 486:30961 (decision 11).

const String _you = V3TimeFixture.youId;
const String _ancy = V3TimeFixture.ancyId;
const String _home = V3TimeFixture.homeId;
final DateTime _now = V3TimeFixture.now; // Wed 21 Oct 2026, 6:30 PM

LocalCalendarEvent _plan(
  String id,
  String title,
  DateTime start,
  DateTime end, {
  String owner = kOwnerBoth,
}) => LocalCalendarEvent(
  id: id,
  homeId: _home,
  title: title,
  startTime: start,
  endTime: end,
  isAllDay: false,
  createdAt: DateTime(2026, 9, 1),
  createdBy: _you,
  owner: owner,
);

LocalTimeAsk _ask(
  String id, {
  String subject = 'p_movie',
  String from = _ancy,
  String to = _you,
  String kind = 'plan',
  String? scope,
  DateTime? start,
  DateTime? end,
  String status = kAskWaiting,
  DateTime? created,
}) => LocalTimeAsk(
  id: id,
  homeId: _home,
  kind: kind,
  subjectId: subject,
  fromMember: from,
  toMember: to,
  scope: scope,
  proposedStart: start ?? DateTime(2026, 10, 22, 20),
  proposedEnd: end ?? DateTime(2026, 10, 22, 22),
  status: status,
  createdAt: created ?? DateTime(2026, 10, 21, 12),
);

final LocalCalendarEvent _movie = _plan(
  'p_movie',
  'Movie night at home',
  DateTime(2026, 10, 22, 20),
  DateTime(2026, 10, 22, 22),
  owner: _ancy,
);
final LocalCalendarEvent _gym = _plan(
  'p_gym',
  'Gym',
  DateTime(2026, 10, 22, 20),
  DateTime(2026, 10, 22, 21),
  owner: _you,
);
final LocalCalendarEvent _dinner = _plan(
  'p_dinner',
  "Dinner at Riya and Karan's",
  DateTime(2026, 10, 23, 20),
  DateTime(2026, 10, 23, 22),
);
final LocalCalendarEvent _team = _plan(
  'p_team',
  'Team dinner, Indiranagar',
  DateTime(2026, 10, 23, 20),
  DateTime(2026, 10, 23, 22),
  owner: _ancy,
);

V3TimeSources _sources(List<LocalCalendarEvent> plans) => V3TimeSources(
  plans: plans,
  routines: const [],
  routineEvents: const [],
  ticks: const [],
  skips: const [],
  ownerOverrides: const [],
  habits: const [],
  checkins: const [],
  restDays: const [],
);

V3AskCardData? _card(LocalTimeAsk ask, List<LocalCalendarEvent> plans) =>
    computeAskCard(
      ask: ask,
      plans: plans,
      routineEvents: const [],
      parsed: CalendarParsed(_sources(plans)),
      people: kTimePagePeople,
      zone: CoveTimeZone.device,
    );

V3ClashCardData? _clash(
  List<LocalCalendarEvent> plans, {
  Set<String> kept = const {},
  List<LocalTimeAsk> asks = const [],
}) {
  final parsed = CalendarParsed(_sources(plans));
  return computeClashCard(
    day: DateTime.utc(2026, 10, 23),
    occurrences: occurrencesForDay(
      day: DateTime.utc(2026, 10, 23),
      plans: parsed.plans,
    ),
    people: kTimePagePeople,
    kept: kept,
    asks: asks,
    now: _now,
  );
}

// -----------------------------------------------------------------------------
// Two simulated phones: each applies its own events and the relay replays
// them on the other.
// -----------------------------------------------------------------------------

class _Phone {
  final String member;
  final AppDatabase db = AppDatabase(NativeDatabase.memory());
  late final LocalStateStoreImpl store = LocalStateStoreImpl(db);
  final List<({String type, Map<String, dynamic> payload, DateTime at})> sent =
      [];
  int _relayed = 0;
  static int _tick = 0;
  late final V3AskWriter writer = V3AskWriter(
    homeId: () => _home,
    now: () => _now,
    emit:
        ({
          required String eventType,
          required Map<String, dynamic> payload,
          String? targetHomeId,
        }) async {
          final at = DateTime.utc(
            2026,
            10,
            21,
            13,
          ).add(Duration(seconds: _tick++));
          sent.add((type: eventType, payload: payload, at: at));
          await store.applyEvent(
            homeId: _home,
            eventType: eventType,
            payload: payload,
            timestamp: at,
            authorId: member,
          );
        },
  );

  _Phone(this.member);

  Future<void> addPlan(LocalCalendarEvent p) => writer.emit(
    eventType: 'calendar_event_added',
    payload: {
      'id': p.id,
      'home_id': p.homeId,
      'title': p.title,
      'start_time': p.startTime.toUtc().toIso8601String(),
      'end_time': p.endTime.toUtc().toIso8601String(),
      'is_all_day': false,
      'owner': p.owner,
      'created_by': p.createdBy,
    },
    targetHomeId: _home,
  );

  /// Replays what this phone sent since the last relay on [other].
  Future<void> relayTo(_Phone other) async {
    for (final e in sent.skip(_relayed)) {
      await other.store.applyEvent(
        homeId: _home,
        eventType: e.type,
        payload: e.payload,
        timestamp: e.at,
        authorId: member,
      );
    }
    _relayed = sent.length;
  }

  Future<LocalTimeAsk?> ask(String id) => db.getTimeAskById(id);
  Future<LocalCalendarEvent?> plan(String id) => (db.select(
    db.localCalendarEvents,
  )..where((t) => t.id.equals(id))).getSingleOrNull();
  Future<List<LocalTimeAsk>> asks() => db.select(db.localTimeAsks).get();
}

// -----------------------------------------------------------------------------
// Widgets
// -----------------------------------------------------------------------------

class _Recorder {
  final List<({String type, Map<String, dynamic> payload})> events = [];
  late final V3AskWriter writer = V3AskWriter(
    homeId: () => _home,
    now: () => _now,
    emit:
        ({
          required String eventType,
          required Map<String, dynamic> payload,
          String? targetHomeId,
        }) async {
          events.add((type: eventType, payload: payload));
        },
  );
  Iterable<String> get types => events.map((e) => e.type);
}

Future<void> _pumpDay(
  WidgetTester tester, {
  required List<LocalCalendarEvent> plans,
  List<LocalTimeAsk> asks = const [],
  _Recorder? recorder,
  DateTime? day,
  double textScale = 1,
  V3TimeSources? sources,
  Size size = const Size(411, 3000),
  Map<String, Object> prefs = const {},
  ValueChanged<V3ScheduleItem>? onOpenItem,
  List<Override> extra = const [],
}) async {
  SharedPreferences.setMockInitialValues({...calendarPrefs(), ...prefs});
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final r = recorder ?? _Recorder();
  await withClock(Clock.fixed(_now), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...calendarDayOverrides(
            sources: AsyncValue.data(sources ?? _sources(plans)),
          ),
          v3TimeAsksProvider.overrideWith((ref) => Stream.value(asks)),
          v3AskWriterProvider.overrideWithValue(r.writer),
          ...extra,
        ],
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(textScale),
            ),
            child: V3CalendarDayPage(
              key: UniqueKey(),
              hasBottomNav: false,
              initialDay: day,
              onOpenItem: onOpenItem ?? (_) {},
              onOpenView: (_) {},
              onOpenSpends: (_) {},
              onOpenHabit: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

Finder _text(String s) => find.textContaining(s, findRichText: true);

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  group('ask records', () {
    test('join, move and hand-over are told apart', () {
      final plans = {_movie.id: _movie, _team.id: _team};
      expect(askTypeOf(_ask('a'), plans), V3AskType.join);
      expect(
        askTypeOf(_ask('b', subject: 'p_team', from: _you, to: _ancy), plans),
        V3AskType.move,
      );
      expect(
        askTypeOf(_ask('c', kind: 'handover', subject: 're_walk'), plans),
        V3AskType.handover,
      );
    });

    test('stale once its time has passed; answered asks never go stale', () {
      expect(askIsStale(_ask('a'), _now), isFalse);
      expect(askIsStale(_ask('a'), DateTime(2026, 10, 22, 20)), isTrue);
      expect(
        askIsStale(_ask('a', status: kAskAccepted), DateTime(2026, 10, 23)),
        isFalse,
      );
      final fromNowOn = LocalTimeAsk(
        id: 'h',
        homeId: _home,
        kind: 'handover',
        subjectId: 're_walk',
        fromMember: _ancy,
        toMember: _you,
        scope: 'fromNowOn',
        status: kAskWaiting,
        createdAt: _now,
      );
      expect(askIsStale(fromNowOn, DateTime(2030)), isFalse);
    });

    test('two waiting: oldest first; others, stale and answered left out', () {
      final asks = [
        _ask('second', created: DateTime(2026, 10, 21, 14)),
        _ask('first', created: DateTime(2026, 10, 21, 9)),
        _ask('mine', from: _you, to: _ancy),
        _ask('old', start: DateTime(2026, 10, 20, 20)),
        _ask('done', status: kAskDeclined),
      ];
      expect(asksWaitingFor(asks, _you, _now).map((a) => a.id), [
        'first',
        'second',
      ]);
      expect(staleAsks(asks, _now).map((a) => a.id), ['old']);
    });

    test('the plan sheet finds the ask you sent', () {
      final asks = [_ask('a', from: _you, to: _ancy, subject: 'p_x')];
      expect(askSentAbout(asks, 'p_x', _you, _now)?.id, 'a');
      expect(askSentAbout(asks, 'p_x', _ancy, _now), isNull);
      expect(
        askSentAbout(asks, 'p_x', _you, DateTime(2026, 10, 23)),
        isNull,
        reason: 'stale',
      );
    });
  });

  group('the free-time words in the card', () {
    test('both free: the green words', () {
      final c = _card(_ask('a'), [_movie])!;
      expect(c.label, 'ANCY ASKED YOU');
      expect(c.title, 'Movie night at home');
      expect(c.when, 'Thu 22 Oct · 8 PM');
      expect(c.freeWords, V3AskFreeWords.bothFree);
      expect(c.freeLine, 'You’re both free');
    });

    test('you are busy: "You have Gym then."', () {
      final c = _card(_ask('a'), [_movie, _gym])!;
      expect(c.freeWords, V3AskFreeWords.busy);
      expect(c.freeLine, 'You have Gym then.');
    });

    test('only the asker is busy: no words', () {
      final busy = _plan(
        'p_call',
        'Call',
        DateTime(2026, 10, 22, 21),
        DateTime(2026, 10, 22, 21, 30),
        owner: _ancy,
      );
      final c = _card(_ask('a'), [_movie, busy])!;
      expect(c.freeWords, V3AskFreeWords.none);
      expect(c.freeLine, isNull);
    });

    test('a plan not on this phone has no card', () {
      expect(_card(_ask('a', subject: 'gone'), [_movie]), isNull);
    });
  });

  group('clash card maths', () {
    test('with Ancy\'s own plan', () {
      final c = _clash([_dinner, _team])!;
      expect(c.kind, V3ClashKind.partner);
      expect(c.label, 'CLASH AT 8 PM');
      expect(c.title('Ancy'), 'Ancy has Team dinner, Indiranagar then.');
      expect(
        c.body('Ancy'),
        "Same time as Dinner at Riya and Karan's. Ask Ancy to move it, or "
        'keep both.',
      );
      expect(c.theirs!.sourceId, 'p_team');
      expect(c.count, 1);
      expect(clashCountLabel(c.count), '1 clash');
    });

    test('two of your own plans', () {
      final mine = _team.copyWith(id: 'p_mine', owner: const Value(_you));
      final c = _clash([_dinner, mine])!;
      expect(c.kind, V3ClashKind.own);
      expect(c.title('Ancy'), 'You have two plans at 8 PM.');
      expect(c.body('Ancy'), isNull);
    });

    test('Keep both is remembered, and forgotten when either plan moves', () {
      final c = _clash([_dinner, _team])!;
      expect(_clash([_dinner, _team], kept: {c.keepKey}), isNull);
      final moved = _team.copyWith(
        startTime: DateTime(2026, 10, 23, 21),
        endTime: DateTime(2026, 10, 23, 23),
      );
      expect(_clash([_dinner, moved], kept: {c.keepKey}), isNotNull);
      final movedOurs = _dinner.copyWith(
        startTime: DateTime(2026, 10, 23, 19, 30),
      );
      expect(_clash([movedOurs, _team], kept: {c.keepKey}), isNotNull);
    });

    test('after Ask Ancy the card says so', () {
      final c = _clash(
        [_dinner, _team],
        asks: [_ask('m', subject: 'p_team', from: _you, to: _ancy)],
      )!;
      expect(c.asked, isNotNull);
      expect(c.title('Ancy'), 'Asked Ancy to move it.');
      expect(c.body('Ancy'), 'Cove tells you when Ancy does.');
    });

    test('two of Ancy\'s own plans are hers to sort out', () {
      final hers = _dinner.copyWith(owner: const Value(_ancy));
      expect(_clash([hers, _team]), isNull);
    });

    test('the nearest free window clears the clash', () {
      final parsed = CalendarParsed(_sources([_dinner, _team]));
      final team = occurrencesForDay(
        day: DateTime.utc(2026, 10, 23),
        plans: parsed.plans,
      ).firstWhere((o) => o.sourceId == 'p_team');
      final move = nearestMoveFor(
        plan: team,
        owner: _ancy,
        parsed: parsed,
        people: kTimePagePeople,
        now: _now,
        zone: CoveTimeZone.device,
      )!;
      expect(move.start.toLocal(), DateTime(2026, 10, 23, 18));
      expect(move.end.toLocal(), DateTime(2026, 10, 23, 20));
    });
  });

  group('every transition, between two phones', () {
    late _Phone ancy;
    late _Phone you;
    setUp(() {
      ancy = _Phone(_ancy);
      you = _Phone(_you);
    });
    tearDown(() async {
      await ancy.db.close();
      await you.db.close();
    });

    test('ask, then accept: on both calendars only after yes', () async {
      await ancy.addPlan(_movie);
      final id = await ancy.writer.askToJoin(plan: _movie, toMember: _you);
      await ancy.relayTo(you);

      final asked = (await you.ask(id))!;
      expect(asked.status, kAskWaiting);
      expect(asked.toMember, _you);
      expect((await you.plan('p_movie'))!.owner, _ancy);
      expect(
        ancy.sent.last.payload[kAskSubjectTitleKey],
        'Movie night at home',
      );

      await you.writer.accept(asked, plan: await you.plan('p_movie'));
      await you.relayTo(ancy);
      for (final p in [you, ancy]) {
        expect((await p.ask(id))!.status, kAskAccepted);
        expect((await p.ask(id))!.answeredAt, isNotNull);
        expect((await p.plan('p_movie'))!.owner, kOwnerBoth);
      }
    });

    test('decline: the plan stays Ancy\'s own', () async {
      await ancy.addPlan(_movie);
      final id = await ancy.writer.askToJoin(plan: _movie, toMember: _you);
      await ancy.relayTo(you);
      await you.writer.decline((await you.ask(id))!, title: 'Movie night');
      await you.relayTo(ancy);
      for (final p in [you, ancy]) {
        expect((await p.ask(id))!.status, kAskDeclined);
        expect((await p.plan('p_movie'))!.owner, _ancy);
      }
      expect(you.sent.single.type, TimeEventTypes.askAnswered);
    });

    test('move: her plan moves only when she says yes', () async {
      await ancy.addPlan(_team);
      await ancy.relayTo(you);
      final id = await you.writer.askToMove(
        planId: 'p_team',
        title: _team.title,
        fromMember: _you,
        toMember: _ancy,
        start: DateTime(2026, 10, 23, 18),
        end: DateTime(2026, 10, 23, 20),
      );
      await you.relayTo(ancy);
      expect(
        (await ancy.plan('p_team'))!.startTime,
        DateTime(2026, 10, 23, 20),
      );
      await ancy.writer.accept(
        (await ancy.ask(id))!,
        plan: await ancy.plan('p_team'),
      );
      await ancy.relayTo(you);
      for (final p in [you, ancy]) {
        final plan = (await p.plan('p_team'))!;
        expect(plan.startTime, DateTime(2026, 10, 23, 18));
        expect(plan.owner, _ancy);
        expect((await p.ask(id))!.status, kAskAccepted);
      }
    });

    test('close when stale, and a late answer cannot reopen it', () async {
      await ancy.addPlan(_movie);
      final id = await ancy.writer.askToJoin(plan: _movie, toMember: _you);
      await ancy.relayTo(you);
      final late = V3AskWriter(
        homeId: () => _home,
        now: () => DateTime(2026, 10, 22, 21),
        emit: you.writer.emit,
      );
      await late.closeStale(await you.asks());
      await you.relayTo(ancy);
      for (final p in [you, ancy]) {
        expect((await p.ask(id))!.status, kAskClosed);
      }
      // Ancy's phone answers late from an old copy: ignored.
      await ancy.writer.decline(
        _ask(id, from: _ancy, to: _you),
        title: 'Movie night',
      );
      await ancy.relayTo(you);
      expect((await you.ask(id))!.status, kAskClosed);
      expect((await you.plan('p_movie'))!.owner, _ancy);
    });

    test('two waiting: both arrive, answered one at a time', () async {
      await ancy.addPlan(_movie);
      final first = await ancy.writer.askToJoin(plan: _movie, toMember: _you);
      final other = _movie.copyWith(id: 'p_other', title: 'Walk');
      await ancy.addPlan(other);
      final second = await ancy.writer.askToJoin(plan: other, toMember: _you);
      await ancy.relayTo(you);
      var waiting = asksWaitingFor(await you.asks(), _you, _now);
      expect(waiting.map((a) => a.id), [first, second]);
      await you.writer.accept(waiting.first, plan: await you.plan('p_movie'));
      waiting = asksWaitingFor(await you.asks(), _you, _now);
      expect(waiting.map((a) => a.id), [second]);
    });

    test('hand over, just tonight and from now on', () async {
      final fixture = V3TimeFixture.today();
      await fixture.seed(ancy.db);
      await fixture.seed(you.db);
      final walk = fixture.routineEvents.firstWhere((r) => r.id == 're_walk');
      final tonight = await you.writer.askHandover(
        routine: walk,
        fromMember: _you,
        toMember: _ancy,
        scope: 'tonight',
        start: DateTime(2026, 10, 22, 21),
        end: DateTime(2026, 10, 22, 21, 30),
      );
      await you.relayTo(ancy);
      await ancy.writer.accept((await ancy.ask(tonight))!, routine: walk);
      await ancy.relayTo(you);
      final overrides = await you.db
          .select(you.db.localRoutineOwnerOverrides)
          .get();
      expect(
        overrides.where((o) => o.date == '2026-10-22').single.memberId,
        _ancy,
      );

      final forever = await you.writer.askHandover(
        routine: walk,
        fromMember: _you,
        toMember: _ancy,
        scope: 'fromNowOn',
      );
      await you.relayTo(ancy);
      await ancy.writer.accept((await ancy.ask(forever))!, routine: walk);
      await ancy.relayTo(you);
      final row = await (you.db.select(
        you.db.localRoutineEvents,
      )..where((t) => t.id.equals('re_walk'))).getSingle();
      expect(row.owner, _ancy);
      expect((await you.ask(forever))!.status, kAskAccepted);
    });
  });

  group('notifications', () {
    final start = DateTime(2026, 10, 22, 20).toUtc().toIso8601String();
    NotificationCopy? compose(
      String type,
      Map<String, dynamic> p, {
      String viewer = _you,
    }) => composeNotification(
      DecryptedEvent(
        id: 'e1',
        homeId: _home,
        actorId: _ancy,
        eventType: type,
        payload: p,
        createdAt: _now,
      ),
      NotificationContext(
        partnerName: 'Ancy',
        homeName: 'Home',
        currencySymbol: '₹',
        today: _now,
        viewerUserId: viewer,
      ),
    );

    test('asked, to the person asked only', () {
      final p = {
        'from_member': _ancy,
        'to_member': _you,
        'status': 'waiting',
        'proposed_start': start,
        kAskSubjectTitleKey: 'Movie night at home',
      };
      final c = compose('time_ask_created', p)!;
      expect(c.body, 'Ancy asked you: Movie night at home, Thu 8 PM');
      expect(c.groupKey, NotificationModule.calendar);
      expect(compose('time_ask_created', p, viewer: _ancy), isNull);
    });

    test('said yes and can\'t this time, to the asker only', () {
      final yes = {
        'from_member': _you,
        'to_member': _ancy,
        'status': 'accepted',
        kAskSubjectTitleKey: 'Movie night',
      };
      expect(
        compose('time_ask_answered', yes)!.body,
        'Ancy said yes to Movie night',
      );
      expect(compose('time_ask_answered', yes, viewer: _ancy), isNull);
      final no = {...yes, 'status': 'declined'};
      expect(compose('time_ask_answered', no)!.body, 'Ancy can’t this time');
      expect(compose('time_ask_closed', {...yes, 'status': 'closed'}), isNull);
    });

    test('the module and the day a tap opens', () {
      expect(
        CoveNotificationPayload.moduleForEventType('time_ask_created'),
        NotificationModule.calendar,
      );
      expect(isTimeAskEventType('time_ask_answered'), isTrue);
      expect(isTimeAskEventType('calendar_event_added'), isFalse);
      expect(
        timeAskNotificationDay({'proposed_start': start}, CoveTimeZone.device),
        DateTime.utc(2026, 10, 22),
      );
      expect(timeAskNotificationDay(null, CoveTimeZone.device), isNull);
    });

    testWidgets('a tap opens the Day page on that day with the card', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues(calendarPrefs());
      tester.view
        ..physicalSize = const Size(411, 3000) * 2
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await withClock(Clock.fixed(_now), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ...calendarDayOverrides(
                sources: AsyncValue.data(_sources([_movie])),
              ),
              v3TimeAsksProvider.overrideWith(
                (ref) => Stream.value([_ask('a')]),
              ),
            ],
            child: MaterialApp(
              home: Builder(
                builder: (context) => TextButton(
                  onPressed: () => openTimeAskNotification(
                    context,
                    timeAskNotificationDay({
                      'proposed_start': start,
                    }, CoveTimeZone.device),
                  ),
                  child: const Text('tap'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('tap'));
        await tester.pumpAndSettle();
      });
      expect(find.byType(V3CalendarDayPage), findsOneWidget);
      expect(find.text('Thursday'), findsOneWidget);
      expect(find.byKey(V3AskCard.cardKey), findsOneWidget);
    });
  });

  group('ANCY ASKED YOU card on the Day page', () {
    testWidgets('shows on top with the green words', (tester) async {
      await _pumpDay(tester, plans: [_movie], asks: [_ask('a')]);
      expect(find.text('ANCY ASKED YOU'), findsOneWidget);
      expect(find.text('Movie night at home'), findsOneWidget);
      expect(_text('Thu 22 Oct · 8 PM'), findsOneWidget);
      expect(find.byKey(V3AskCard.freeKey), findsOneWidget);
      final cardTop = tester.getTopLeft(find.byKey(V3AskCard.cardKey)).dy;
      final allDay = tester
          .getTopLeft(find.byKey(V3CalendarDayPage.scheduleKey))
          .dy;
      expect(cardTop < allDay, isTrue);
    });

    testWidgets('busy: the burnt line instead', (tester) async {
      await _pumpDay(tester, plans: [_movie, _gym], asks: [_ask('a')]);
      expect(find.byKey(V3AskCard.freeKey), findsNothing);
      expect(find.text('You have Gym then.'), findsOneWidget);
    });

    testWidgets("I'm in adds it to both calendars and closes the ask", (
      tester,
    ) async {
      final r = _Recorder();
      await _pumpDay(tester, plans: [_movie], asks: [_ask('a')], recorder: r);
      await tester.tap(find.byKey(V3AskCard.yesKey));
      await tester.pump();
      expect(r.types, ['calendar_event_updated', TimeEventTypes.askAnswered]);
      expect(r.events.first.payload['owner'], kOwnerBoth);
      expect(r.events.last.payload['status'], kAskAccepted);
      expect(find.byKey(V3AskCard.cardKey), findsNothing);
      expect(
        find.text('Movie night at home is on. Ancy knows'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('Not this time closes it and tells Ancy', (tester) async {
      final r = _Recorder();
      await _pumpDay(tester, plans: [_movie], asks: [_ask('a')], recorder: r);
      await tester.tap(find.byKey(V3AskCard.noKey));
      await tester.pump();
      expect(r.types, [TimeEventTypes.askAnswered]);
      expect(r.events.single.payload['status'], kAskDeclined);
      expect(find.text('Cove let Ancy know, kindly'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('two waiting: the second shows after the first is answered', (
      tester,
    ) async {
      final walk = _movie.copyWith(id: 'p_walk', title: 'Walk by the lake');
      await _pumpDay(
        tester,
        plans: [_movie, walk],
        asks: [
          _ask('a', created: DateTime(2026, 10, 21, 9)),
          _ask('b', subject: 'p_walk', created: DateTime(2026, 10, 21, 10)),
        ],
      );
      expect(find.byKey(V3AskCard.cardKey), findsOneWidget);
      expect(find.text('Movie night at home'), findsOneWidget);
      expect(find.text('Walk by the lake'), findsNothing);
      await tester.tap(find.byKey(V3AskCard.noKey));
      await tester.pump();
      expect(find.text('Walk by the lake'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('a stale ask closes by itself, with no card', (tester) async {
      final r = _Recorder();
      await _pumpDay(
        tester,
        plans: [_movie],
        asks: [_ask('old', start: DateTime(2026, 10, 21, 12))],
        recorder: r,
      );
      expect(find.byKey(V3AskCard.cardKey), findsNothing);
      expect(r.types, [TimeEventTypes.askClosed]);
    });
  });

  group('clash card on the Day page', () {
    final fri = DateTime.utc(2026, 10, 23);

    testWidgets('Ancy\'s clash: Ask Ancy and Keep both, burnt outlines', (
      tester,
    ) async {
      final r = _Recorder();
      await _pumpDay(tester, plans: [_dinner, _team], day: fri, recorder: r);
      expect(find.byKey(V3ClashCard.cardKey), findsOneWidget);
      expect(_text('CLASH AT 8 PM'), findsOneWidget);
      expect(
        find.text(
          'Ancy has Team dinner, Indiranagar then.',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(_text('1 clash'), findsOneWidget);
      expect(find.byKey(V3ClashCard.moveKey), findsNothing);
      expect(
        tester.getTopLeft(find.byKey(V3CalendarTimeline.itemKey('p_team'))).dx,
        greaterThan(
          tester
              .getTopLeft(find.byKey(V3CalendarTimeline.itemKey('p_dinner')))
              .dx,
        ),
        reason: 'side by side',
      );
      await tester.tap(find.byKey(V3ClashCard.askKey));
      await tester.pumpAndSettle();
      expect(r.types, [TimeEventTypes.askCreated]);
      final p = r.events.single.payload;
      expect(p['subject_id'], 'p_team');
      expect(p['to_member'], _ancy);
      expect(
        DateTime.parse(p['proposed_start'] as String).toLocal(),
        DateTime(2026, 10, 23, 18),
      );
      expect(
        find.text('Asked Ancy to move Team dinner, Indiranagar'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('Keep both: the card goes and the choice is kept', (
      tester,
    ) async {
      await _pumpDay(tester, plans: [_dinner, _team], day: fri);
      await tester.tap(find.byKey(V3ClashCard.keepKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3ClashCard.cardKey), findsNothing);
      expect(
        find.text('Both stay. Cove won’t flag this again'),
        findsOneWidget,
      );
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(
        '${V3KeepBothNotifier.prefsPrefix}$_you',
      );
      expect(saved, hasLength(1));
      await tester.pump(const Duration(seconds: 4));

      // Kept on this phone across a restart.
      await _pumpDay(
        tester,
        plans: [_dinner, _team],
        day: fri,
        prefs: {'${V3KeepBothNotifier.prefsPrefix}$_you': saved!},
      );
      expect(find.byKey(V3ClashCard.cardKey), findsNothing);

      // Forgotten once a plan moves.
      final moved = _team.copyWith(
        startTime: DateTime(2026, 10, 23, 20, 30),
        endTime: DateTime(2026, 10, 23, 22, 30),
      );
      await _pumpDay(
        tester,
        plans: [_dinner, moved],
        day: fri,
        prefs: {'${V3KeepBothNotifier.prefsPrefix}$_you': saved},
      );
      expect(find.byKey(V3ClashCard.cardKey), findsOneWidget);
    });

    testWidgets('your own clash: Move one opens the later plan', (
      tester,
    ) async {
      final mine = _plan(
        'p_mine',
        'Weekly call',
        DateTime(2026, 10, 23, 20, 30),
        DateTime(2026, 10, 23, 21),
        owner: _you,
      );
      V3ScheduleItem? opened;
      await _pumpDay(
        tester,
        plans: [_dinner, mine],
        day: fri,
        onOpenItem: (i) => opened = i,
      );
      expect(_text('CLASH AT 8:30 PM'), findsOneWidget);
      expect(
        find.text('You have two plans at 8:30 PM.', findRichText: true),
        findsOneWidget,
      );
      expect(find.byKey(V3ClashCard.askKey), findsNothing);
      await tester.tap(find.byKey(V3ClashCard.moveKey));
      expect(opened!.id, 'p_mine');
    });

    testWidgets('after asking, the card says so and keeps only Keep both', (
      tester,
    ) async {
      await _pumpDay(
        tester,
        plans: [_dinner, _team],
        day: fri,
        asks: [_ask('m', subject: 'p_team', from: _you, to: _ancy)],
      );
      expect(
        find.text('Asked Ancy to move it.', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Cove tells you when Ancy does.'), findsOneWidget);
      expect(find.byKey(V3ClashCard.askKey), findsNothing);
      expect(find.byKey(V3ClashCard.keepKey), findsOneWidget);
    });
  });

  group('plan sheet', () {
    testWidgets('a plan with a waiting ask shows Waiting for Ancy', (
      tester,
    ) async {
      final mine = _movie.copyWith(owner: const Value(_you));
      await withClock(Clock.fixed(_now), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ...timePageOverrides(sources: AsyncValue.data(_sources([mine]))),
              v3TimeAsksProvider.overrideWith(
                (ref) => Stream.value([_ask('a', from: _you, to: _ancy)]),
              ),
            ],
            child: const MaterialApp(
              home: Scaffold(body: V3PlanSheet(planId: 'p_movie')),
            ),
          ),
        );
        await tester.pumpAndSettle();
      });
      expect(find.byKey(V3PlanSheet.waitingKey), findsOneWidget);
      expect(_text('Waiting for Ancy'), findsOneWidget);
      expect(find.byKey(V3PlanSheet.moveKey), findsNothing);
      expect(find.byKey(V3PlanSheet.cancelKey), findsNothing);
    });
  });

  group('200% text and screen reader', () {
    testWidgets('both cards hold at 200%', (tester) async {
      await _pumpDay(
        tester,
        plans: [_movie, _dinner, _team],
        asks: [_ask('a')],
        day: DateTime.utc(2026, 10, 23),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(find.byKey(V3AskCard.cardKey), findsOneWidget);
      expect(find.byKey(V3ClashCard.cardKey), findsOneWidget);
    });

    testWidgets('order: strip, ask card, all day, schedule, clash card', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pumpDay(
        tester,
        plans: [_movie, _dinner, _team],
        asks: [_ask('a')],
        day: DateTime.utc(2026, 10, 23),
      );
      final order = <int>[];
      void visit(SemanticsNode n) {
        order.add(n.id);
        for (final c in n.debugListChildrenInOrder(
          DebugSemanticsDumpOrder.traversalOrder,
        )) {
          visit(c);
        }
      }

      visit(
        tester
            .binding
            .renderViews
            .first
            .owner!
            .semanticsOwner!
            .rootSemanticsNode!,
      );
      int at(Finder f) => order.indexOf(tester.getSemantics(f).id);
      final strip = at(
        find.byKey(V3CalendarDayPage.dayKey(DateTime.utc(2026, 10, 23))),
      );
      final ask = at(
        find.bySemanticsLabel(RegExp('^Ancy asked you, Movie night at home')),
      );
      final yes = at(find.byKey(V3AskCard.yesKey));
      final clash = at(find.bySemanticsLabel(RegExp('^Clash at 8 PM')));
      final keep = at(find.byKey(V3ClashCard.keepKey));
      expect([strip, ask, yes, clash, keep].every((i) => i >= 0), isTrue);
      expect(strip < ask, isTrue);
      expect(ask < yes, isTrue);
      expect(yes < clash, isTrue);
      expect(clash < keep, isTrue);
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('^Ancy asked you'))),
        matchesSemantics(
          label:
              'Ancy asked you, Movie night at home, Thu 22 Oct · 8 PM, '
              'You’re both free',
        ),
      );
      handle.dispose();
    });
  });

  group('Add plan: Ask Ancy', () {
    Future<void> open(
      WidgetTester tester, {
      required FakeAddPlanWriter writer,
      required _Recorder recorder,
      V3TimeSources? sources,
      DateTime? day,
    }) async {
      tester.view
        ..physicalSize = const Size(411, 900) * 2
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await withClock(Clock.fixed(_now), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ...addPlanOverrides(sources: sources, writer: writer),
              v3AskWriterProvider.overrideWithValue(recorder.writer),
            ],
            child: MaterialApp(
              home: TimeSheetLauncher(
                open: (ctx) => V3AddPlanFlow.show(ctx, day: day),
              ),
            ),
          ),
        );
        await tester.tap(find.byKey(TimeSheetLauncher.openKey));
        await tester.pumpAndSettle();
      });
    }

    testWidgets('Ask Ancy first, off: Save plan saves it for both', (
      tester,
    ) async {
      final writer = FakeAddPlanWriter();
      final r = _Recorder();
      await open(tester, writer: writer, recorder: r);
      await nameAndNext(tester, name: 'Movie night at home');
      expect(find.byKey(V3AddPlanFlow.askFirstKey), findsOneWidget);
      expect(find.text('Ask Ancy first'), findsOneWidget);
      expect(find.text('Off: it goes on both calendars now.'), findsOneWidget);
      expect(find.byKey(V3AddPlanFlow.askKey), findsNothing);
      await tapKey(tester, V3AddPlanFlow.saveKey);
      expect(writer.rows.single.owner, kOwnerBoth);
      expect(r.types, isEmpty);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('Ask Ancy first, on: the button reads Ask Ancy and asks', (
      tester,
    ) async {
      final writer = FakeAddPlanWriter();
      final r = _Recorder();
      await open(tester, writer: writer, recorder: r);
      await nameAndNext(tester, name: 'Movie night at home');
      await tapKey(tester, V3AddPlanFlow.askFirstKey);
      expect(
        find.text('It shows as Waiting for Ancy till Ancy says yes.'),
        findsOneWidget,
      );
      expect(find.byKey(V3AddPlanFlow.saveKey), findsNothing);
      expect(find.text('Ask Ancy'), findsOneWidget);
      await tapKey(tester, V3AddPlanFlow.askKey);
      final row = writer.rows.single;
      expect(row.owner, _you, reason: 'not on her calendar until yes');
      expect(r.types, [TimeEventTypes.askCreated]);
      expect(r.events.single.payload['subject_id'], row.id);
      expect(r.events.single.payload['to_member'], _ancy);
      expect(find.text('Asked Ancy'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('for you alone: no Ask Ancy first', (tester) async {
      await open(tester, writer: FakeAddPlanWriter(), recorder: _Recorder());
      await tapKey(tester, V3AddPlanFlow.whoKey(AddPlanWho.you));
      await nameAndNext(tester, name: 'Haircut');
      expect(find.byKey(V3AddPlanFlow.askFirstKey), findsNothing);
      expect(find.byKey(V3AddPlanFlow.askKey), findsNothing);
    });

    testWidgets('in the clash step Ask Ancy asks her to move hers', (
      tester,
    ) async {
      final hers = _plan(
        'p_team',
        'Team dinner, Indiranagar',
        DateTime(2026, 10, 23, 6),
        DateTime(2026, 10, 23, 23),
        owner: _ancy,
      );
      final writer = FakeAddPlanWriter();
      final r = _Recorder();
      await open(
        tester,
        writer: writer,
        recorder: r,
        sources: timeSourcesWith(
          plans: [hers],
          noRoutines: true,
          noHabits: true,
        ),
        day: DateTime(2026, 10, 23),
      );
      await nameAndNext(tester, name: "Dinner at Riya and Karan's");
      await tapKey(tester, V3AddPlanFlow.saveKey);
      expect(find.byKey(V3AddPlanFlow.askMoveKey), findsOneWidget);
      await tapKey(tester, V3AddPlanFlow.askMoveKey);
      expect(writer.rows.single.owner, kOwnerBoth);
      expect(r.types, [TimeEventTypes.askCreated]);
      final p = r.events.single.payload;
      expect(p['subject_id'], 'p_team');
      expect(p['to_member'], _ancy);
      expect(
        find.text('Asked Ancy to move Team dinner, Indiranagar'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 4));
    });
  });

  // ---------------------------------------------------------------------------
  // V3.17h: asking Ancy (change 54)
  // ---------------------------------------------------------------------------

  group('V3.17h waiting for Ancy (692:42161)', () {
    final mine = _movie.copyWith(owner: const Value(_you));
    LocalTimeAsk sent() => _ask(
      'a',
      from: _you,
      to: _ancy,
      created: _now.subtract(const Duration(minutes: 2)),
    );

    Future<({_Recorder r, FakeTimeSheetWriter w})> pumpSheet(
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final r = _Recorder();
      final w = FakeTimeSheetWriter();
      await withClock(Clock.fixed(_now), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ...timeSheetOverrides(sources: _sources([mine]), writer: w),
              v3TimeAsksProvider.overrideWith((ref) => Stream.value([sent()])),
              v3AskWriterProvider.overrideWithValue(r.writer),
            ],
            child: const MaterialApp(
              home: V3ToastHost(
                child: Scaffold(body: V3PlanSheet(planId: 'p_movie')),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      });
      return (r: r, w: w);
    }

    testWidgets('Time, Asked 2 min ago, the card, Remind and Cancel', (
      tester,
    ) async {
      await pumpSheet(tester);
      expect(_text('Thu 22 Oct · 8 PM'), findsOneWidget);
      expect(find.text('Asked'), findsOneWidget);
      expect(_text('2 min ago'), findsOneWidget);
      expect(find.byKey(V3PlanSheet.waitingKey), findsOneWidget);
      expect(
        _text('It goes on both calendars once Ancy says yes.'),
        findsOneWidget,
      );
      expect(find.text('Remind Ancy'), findsOneWidget);
      expect(find.text('Cancel the ask'), findsOneWidget);
      expect(find.byKey(V3PlanSheet.repeatsRowKey), findsNothing);
      expect(find.byKey(V3PlanSheet.moveKey), findsNothing);
    });

    testWidgets('Remind Ancy once, then again inside the hour does nothing', (
      tester,
    ) async {
      final h = await pumpSheet(tester);
      await tester.tap(find.byKey(V3PlanSheet.remindKey));
      await tester.pumpAndSettle();
      expect(h.r.types, [TimeEventTypes.askCreated]);
      expect(h.r.events.single.payload['id'], 'a');
      expect(h.r.events.single.payload['status'], kAskWaiting);
      expect(
        h.r.events.single.payload[kAskSubjectTitleKey],
        'Movie night at home',
      );
      expect(find.text('Nudged Ancy'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(V3PlanSheet.remindKey));
      await tester.pumpAndSettle();
      expect(h.r.types, [TimeEventTypes.askCreated], reason: 'not sent again');
      expect(
        find.text('Already nudged Ancy. Try again in an hour'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('Cancel the ask: asks once, the plan goes, with Undo', (
      tester,
    ) async {
      final h = await pumpSheet(tester);
      await tester.tap(find.byKey(V3PlanSheet.cancelAskKey));
      await tester.pumpAndSettle();
      expect(h.w.cancelled, isEmpty, reason: 'asks first');
      await tester.tap(find.byKey(V3CancelPlanConfirmSheet.confirmKey));
      await tester.pumpAndSettle();
      expect(h.w.cancelled, ['p_movie']);
      expect(find.text('Movie night at home cancelled'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(h.w.uncancelled, ['p_movie']);
      expect(h.r.types, isEmpty, reason: 'the ask is left as it is');
    });

    test('once an hour per ask, kept on this phone', () async {
      SharedPreferences.setMockInitialValues({});
      final t = DateTime.utc(2026, 10, 21, 13);
      expect(await V3AskReminders.mayRemind('a', t), isTrue);
      await V3AskReminders.mark('a', t);
      expect(
        await V3AskReminders.mayRemind('a', t.add(const Duration(minutes: 59))),
        isFalse,
      );
      expect(await V3AskReminders.mayRemind('b', t), isTrue);
      expect(
        await V3AskReminders.mayRemind('a', t.add(const Duration(hours: 1))),
        isTrue,
      );
    });

    test('a reminder never reopens an answered ask', () async {
      final ancy = _Phone(_ancy);
      final you = _Phone(_you);
      addTearDown(() async {
        await ancy.db.close();
        await you.db.close();
      });
      await you.addPlan(mine);
      final id = await you.writer.askToJoin(plan: mine, toMember: _ancy);
      await you.relayTo(ancy);
      final waiting = (await you.ask(id))!;
      await ancy.writer.decline((await ancy.ask(id))!, title: mine.title);
      await ancy.relayTo(you);
      // A stale copy on a slow phone: the writer sends it, the store ignores it.
      await you.writer.remind(waiting, title: mine.title);
      await you.relayTo(ancy);
      for (final p in [you, ancy]) {
        expect((await p.ask(id))!.status, kAskDeclined);
      }
    });
  });

  group('V3.17h ask cards on the Day view (692:42218, 692:42274)', () {
    // Ancy asks you to move your Gym (Thu 8 PM) to Sat 7 PM: it clashes with
    // her Movie night at home.
    final move = _ask(
      'm',
      subject: 'p_gym',
      start: DateTime(2026, 10, 24, 19),
      end: DateTime(2026, 10, 24, 20),
    );
    final hand = _ask(
      'h',
      kind: 'handover',
      subject: 're_bedsheets',
      scope: 'tonight',
      start: DateTime(2026, 10, 21, 21),
      end: DateTime(2026, 10, 21, 21, 30),
    );

    testWidgets('a move reads as one question with Move it and Keep Thu', (
      tester,
    ) async {
      await _pumpDay(tester, plans: [_movie, _gym], asks: [move]);
      expect(find.text('ANCY ASKED YOU'), findsOneWidget);
      expect(_text('Move Gym to Sat, 7 PM?'), findsOneWidget);
      expect(
        _text('It clashes with Ancy’s Movie night at home on Thu.'),
        findsOneWidget,
      );
      expect(find.text('Move it'), findsOneWidget);
      expect(find.text('Keep Thu'), findsOneWidget);
      final cardTop = tester.getTopLeft(find.byKey(V3AskCard.cardKey)).dy;
      expect(
        cardTop <
            tester.getTopLeft(find.byKey(V3CalendarDayPage.scheduleKey)).dy,
        isTrue,
      );
    });

    testWidgets('Move it moves the plan and closes the ask', (tester) async {
      final r = _Recorder();
      await _pumpDay(tester, plans: [_movie, _gym], asks: [move], recorder: r);
      await tester.tap(find.byKey(V3AskCard.yesKey));
      await tester.pump();
      expect(r.types, ['calendar_event_updated', TimeEventTypes.askAnswered]);
      expect(
        r.events.first.payload['start_time'],
        DateTime(2026, 10, 24, 19).toUtc().toIso8601String(),
      );
      expect(r.events.last.payload['status'], kAskAccepted);
      expect(find.byKey(V3AskCard.cardKey), findsNothing);
      expect(find.text('Moved to Sat, 7 PM. Ancy gets told'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('Keep Thu says no and the plan stays', (tester) async {
      final r = _Recorder();
      await _pumpDay(tester, plans: [_movie, _gym], asks: [move], recorder: r);
      await tester.tap(find.byKey(V3AskCard.noKey));
      await tester.pump();
      expect(r.types, [TimeEventTypes.askAnswered]);
      expect(r.events.single.payload['status'], kAskDeclined);
      expect(find.text('Gym stays on Thu. Ancy gets told'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('a hand-over: Take it and Can’t today', (tester) async {
      final sources = V3TimeFixture.today().toSources();
      await _pumpDay(tester, plans: const [], sources: sources, asks: [hand]);
      expect(_text('Take Change the bedsheets tonight?'), findsOneWidget);
      expect(_text('It’s at 9 PM.'), findsOneWidget);
      expect(find.text('Take it'), findsOneWidget);
      expect(find.text('Can’t today'), findsOneWidget);
    });

    testWidgets('Take it: tonight is yours', (tester) async {
      final r = _Recorder();
      await _pumpDay(
        tester,
        plans: const [],
        sources: V3TimeFixture.today().toSources(),
        asks: [hand],
        recorder: r,
      );
      await tester.tap(find.byKey(V3AskCard.yesKey));
      await tester.pump();
      expect(r.types, [
        TimeEventTypes.routineOwnerOverrideSet,
        TimeEventTypes.askAnswered,
      ]);
      expect(r.events.first.payload['member_id'], _you);
      expect(r.events.last.payload['status'], kAskAccepted);
      expect(find.text('It’s yours tonight. Ancy gets told'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('Can’t today answers no, quietly (PROPOSED 6)', (tester) async {
      final r = _Recorder();
      await _pumpDay(
        tester,
        plans: const [],
        sources: V3TimeFixture.today().toSources(),
        asks: [hand],
        recorder: r,
      );
      await tester.tap(find.byKey(V3AskCard.noKey));
      await tester.pump();
      expect(r.types, [TimeEventTypes.askAnswered]);
      expect(r.events.single.payload['status'], kAskDeclined);
      expect(find.byKey(V3AskCard.cardKey), findsNothing);
      expect(find.text('Told Ancy you can’t today'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('200% on 320 x 568: one sentence, then the two actions', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pumpDay(
        tester,
        plans: [_movie, _gym],
        asks: [move],
        size: const Size(320, 568),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      final card = find.bySemanticsLabel(
        'Ancy asked you, Move Gym to Sat, 7 PM?, '
        'It clashes with Ancy’s Movie night at home on Thu.',
      );
      expect(card, findsOneWidget);
      final order = <int>[];
      void visit(SemanticsNode n) {
        order.add(n.id);
        for (final c in n.debugListChildrenInOrder(
          DebugSemanticsDumpOrder.traversalOrder,
        )) {
          visit(c);
        }
      }

      visit(
        tester
            .binding
            .renderViews
            .first
            .owner!
            .semanticsOwner!
            .rootSemanticsNode!,
      );
      int at(Finder f) => order.indexOf(tester.getSemantics(f).id);
      expect(at(card) < at(find.byKey(V3AskCard.yesKey)), isTrue);
      expect(
        at(find.byKey(V3AskCard.yesKey)) < at(find.byKey(V3AskCard.noKey)),
        isTrue,
      );
      handle.dispose();
    });

    testWidgets('a hand-over holds at 200% on 320 x 568', (tester) async {
      await _pumpDay(
        tester,
        plans: const [],
        sources: V3TimeFixture.today().toSources(),
        asks: [hand],
        size: const Size(320, 568),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(find.byKey(V3AskCard.cardKey), findsOneWidget);
    });
  });
}
