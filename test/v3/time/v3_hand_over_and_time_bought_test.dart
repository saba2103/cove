import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/features/notifications/notification_copy.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/v3/commitments/bills_maths.dart';
import 'package:cove/v3/commitments/commitment_data.dart';
import 'package:cove/v3/commitments/commitment_fixtures.dart';
import 'package:cove/v3/time/asks/ask_data.dart';
import 'package:cove/v3/time/asks/ask_writer.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/handover/v3_hand_over_sheet.dart';
import 'package:cove/v3/time/routines/routine_reminders.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/time_bought.dart';
import 'package:cove/v3/time/time_bought/time_bought_words.dart';
import 'package:cove/v3/time/time_bought/v3_time_bought_block.dart';
import 'package:cove/v3/time/time_bought/v3_time_bought_card.dart';
import 'package:cove/v3/time/time_data.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'routines_harness.dart';
import 'time_page_harness.dart';
import 'time_sheets_harness.dart';

// PLACEHOLDER figures from frames 486:31602, 486:31291 and 486:31978
// (decision 11): Cook ₹7,500 about 22 hours, House help ₹9,000 about 18.

const String _you = V3TimeFixture.youId;
const String _ancy = V3TimeFixture.ancyId;
const String _home = V3TimeFixture.homeId;
final DateTime _now = V3TimeFixture.now; // Wed 21 Oct 2026, 6:30 PM

final V3TimeFixture _fixture = V3TimeFixture.today();
final LocalRoutineEvent _walk = _fixture.routineEvents.firstWhere(
  (r) => r.id == 're_walk',
);
LocalSubscription _bill(String id) =>
    _fixture.bills.firstWhere((b) => b.id == id);

// -----------------------------------------------------------------------------
// Two simulated phones (the V3.7h pattern): each applies its own events and
// the relay replays them on the other.
// -----------------------------------------------------------------------------

class _Phone {
  final String member;
  final DateTime Function() clockNow;
  final AppDatabase db = AppDatabase(NativeDatabase.memory());
  late final LocalStateStoreImpl store = LocalStateStoreImpl(db);
  final List<({String type, Map<String, dynamic> payload, DateTime at})> sent =
      [];
  int _relayed = 0;
  static int _tick = 0;

  _Phone(this.member, {DateTime Function()? now})
    : clockNow = now ?? (() => _now);

  late final V3AskWriter writer = V3AskWriter(
    homeId: () => _home,
    now: clockNow,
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
  Future<LocalRoutineEvent> walk() => (db.select(
    db.localRoutineEvents,
  )..where((t) => t.id.equals('re_walk'))).getSingle();

  Future<V3TimeSources> sources() async => V3TimeSources(
    plans: const [],
    routines: await db.select(db.localRoutines).get(),
    routineEvents: await db.select(db.localRoutineEvents).get(),
    ticks: const [],
    skips: await db.select(db.localRoutineSkips).get(),
    ownerOverrides: await db.select(db.localRoutineOwnerOverrides).get(),
    habits: const [],
    checkins: const [],
    restDays: const [],
  );

  /// Who owns the walk on civil [day].
  Future<String?> walkOwnerOn(DateTime day) async {
    final parsed = CalendarParsed(await sources());
    final o = occurrencesForDay(day: day, routines: parsed.routines);
    return o.where((x) => x.sourceId == 're_walk').single.owner;
  }
}

NotificationCopy? _compose(
  ({String type, Map<String, dynamic> payload, DateTime at}) e, {
  required String viewer,
}) => composeNotification(
  DecryptedEvent(
    id: 'e1',
    homeId: _home,
    actorId: e.payload['to_member'] as String? ?? _ancy,
    eventType: e.type,
    payload: e.payload,
    createdAt: _now,
  ),
  NotificationContext(
    partnerName: viewer == _you ? 'Ancy' : 'Saba',
    homeName: 'Home',
    currencySymbol: '₹',
    today: _now,
    viewerUserId: viewer,
  ),
);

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
        }) async => events.add((type: eventType, payload: payload)),
  );
}

Future<void> _pumpHandOver(
  WidgetTester tester, {
  _Recorder? recorder,
  double textScale = 1,
  Size size = const Size(411, 900),
}) async {
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(_now), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...routinesOverrides(sources: _fixture.toSources()),
          v3AskWriterProvider.overrideWithValue(
            (recorder ?? _Recorder()).writer,
          ),
        ],
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(textScale),
            ),
            child: TimeSheetLauncher(
              open: (ctx) =>
                  V3HandOverSheet.show(ctx, routineEventId: 're_walk'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(TimeSheetLauncher.openKey));
    await tester.pumpAndSettle();
  });
}

Future<void> _pumpRoutines(
  WidgetTester tester, {
  required TimeBought bought,
  double textScale = 1,
  Size size = const Size(411, 3200),
}) async {
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(_now), () async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: routinesOverrides(
          sources: _fixture.toSources(),
          timeBought: bought,
        ),
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(textScale),
            ),
            child: const V3RoutinesPage(hasBottomNav: false),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

Finder _text(String s) => find.textContaining(s, findRichText: true);

TimeBought _two() => timeBoughtFromRows(_fixture.bills);
TimeBought _one() => timeBoughtFromRows([_bill('u9')]);

void main() {
  // ===========================================================================
  // Hand it over
  // ===========================================================================
  group('Hand it over words', () {
    test('the line follows the choice', () {
      expect(
        handOverLine(HandOverScope.tonight, 'Ancy'),
        'It comes back to you tomorrow.',
      );
      expect(
        handOverLine(HandOverScope.fromNowOn, 'Ancy'),
        'It becomes Ancy’s if Ancy says yes.',
      );
    });

    test('the routine row says when it runs', () {
      final parsed = CalendarParsed(_fixture.toSources());
      final r = parsed.routines.firstWhere((x) => x.id == 're_walk');
      expect(handOverWhenLine(r), 'Every day · 9:00 PM');
    });

    test('tonight is the routine\'s time on that day', () {
      final (start, end) = handOverTonight(
        _walk,
        DateTime.utc(2026, 10, 22),
        CoveTimeZone.device,
      );
      expect(start.toUtc(), DateTime(2026, 10, 22, 21).toUtc());
      expect(end.toUtc(), DateTime(2026, 10, 22, 21, 30).toUtc());
    });

    test('a From now on ask shows when the routine runs on her card', () {
      final ask = LocalTimeAsk(
        id: 'a1',
        homeId: _home,
        kind: 'handover',
        subjectId: 're_walk',
        fromMember: _ancy,
        toMember: _you,
        scope: 'fromNowOn',
        status: kAskWaiting,
        createdAt: _now,
      );
      final card = computeAskCard(
        ask: ask,
        plans: const [],
        routineEvents: _fixture.routineEvents,
        parsed: CalendarParsed(_fixture.toSources()),
        people: kTimePagePeople,
        zone: CoveTimeZone.device,
      )!;
      expect(card.label, 'ANCY ASKED YOU');
      expect(card.title, 'Evening walk, Lyla and Cabo');
      expect(card.when, 'Every day · 9 PM');
      expect(card.type, V3AskType.handover);
    });
  });

  group('Hand it over sheet', () {
    testWidgets('frame copy, Just tonight by default', (tester) async {
      await _pumpHandOver(tester);
      expect(find.byKey(V3HandOverSheet.sheetKey), findsOneWidget);
      expect(find.text('HAND IT OVER'), findsOneWidget);
      expect(find.text('Can you take this?'), findsOneWidget);
      expect(find.text('Evening walk, Lyla and Cabo'), findsOneWidget);
      expect(_text('Every day · '), findsOneWidget);
      expect(find.text('ASK ANCY FOR'), findsOneWidget);
      expect(find.text('Just tonight'), findsOneWidget);
      expect(find.text('From now on'), findsOneWidget);
      expect(find.text('It comes back to you tomorrow.'), findsOneWidget);
      expect(find.text('Ask Ancy'), findsOneWidget);
    });

    testWidgets('Just tonight asks for tonight at 9 PM', (tester) async {
      final r = _Recorder();
      await _pumpHandOver(tester, recorder: r);
      await tester.tap(find.byKey(V3HandOverSheet.askKey));
      await tester.pumpAndSettle();
      final e = r.events.single;
      expect(e.type, TimeEventTypes.askCreated);
      expect(e.payload['kind'], 'handover');
      expect(e.payload['scope'], 'tonight');
      expect(e.payload['subject_id'], 're_walk');
      expect(e.payload['from_member'], _you);
      expect(e.payload['to_member'], _ancy);
      expect(
        DateTime.parse(e.payload['proposed_start'] as String),
        DateTime(2026, 10, 21, 21).toUtc(),
      );
      expect(find.byKey(V3HandOverSheet.sheetKey), findsNothing);
      expect(find.text('Asked Ancy to take it tonight'), findsOneWidget);
    });

    testWidgets('From now on changes the line and asks with no date', (
      tester,
    ) async {
      final r = _Recorder();
      await _pumpHandOver(tester, recorder: r);
      await tester.tap(
        find.byKey(V3HandOverSheet.scopeKey(HandOverScope.fromNowOn)),
      );
      await tester.pumpAndSettle();
      expect(find.text('It becomes Ancy’s if Ancy says yes.'), findsOneWidget);
      expect(find.text('It comes back to you tomorrow.'), findsNothing);
      await tester.tap(find.byKey(V3HandOverSheet.askKey));
      await tester.pumpAndSettle();
      final e = r.events.single;
      expect(e.payload['scope'], 'fromNowOn');
      expect(e.payload['proposed_start'], isNull);
      expect(find.text('Asked Ancy to take it from now on'), findsOneWidget);
    });

    testWidgets('holds at 200% text', (tester) async {
      await _pumpHandOver(tester, textScale: 2, size: const Size(320, 1400));
      expect(tester.takeException(), isNull);
      expect(find.byKey(V3HandOverSheet.askKey), findsOneWidget);
    });

    testWidgets('screen reader order: label, title, routine, choices, line, '
        'button', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpHandOver(tester);
      final labels = <String>[];
      void walk(SemanticsNode n) {
        if (n.label.isNotEmpty) labels.add(n.label);
        n.visitChildren((c) {
          walk(c);
          return true;
        });
      }

      walk(tester.getSemantics(find.byKey(V3HandOverSheet.sheetKey)));
      int at(String s) => labels.indexWhere((l) => l.contains(s));
      expect(at('HAND IT OVER'), lessThan(at('Can you take this?')));
      expect(at('Can you take this?'), lessThan(at('Evening walk')));
      expect(at('Evening walk'), lessThan(at('Just tonight')));
      expect(at('Just tonight'), lessThan(at('From now on')));
      expect(at('From now on'), lessThan(at('It comes back')));
      expect(at('It comes back'), lessThan(at('Ask Ancy')));
      handle.dispose();
    });
  });

  group('Hand it over between two phones', () {
    late _Phone you;
    late _Phone ancy;
    setUp(() async {
      you = _Phone(_you);
      ancy = _Phone(_ancy);
      // Start from the frame's rows without the fixture's tonight override.
      final f = V3TimeFixture.today();
      for (final p in [you, ancy]) {
        await f.seed(p.db);
        await p.db.delete(p.db.localRoutineOwnerOverrides).go();
        await p.db.delete(p.db.localTimeAsks).go();
      }
    });
    tearDown(() async {
      await you.db.close();
      await ancy.db.close();
    });

    Future<String> askTonight() => you.writer.askHandover(
      routine: _walk,
      fromMember: _you,
      toMember: _ancy,
      scope: 'tonight',
      start: DateTime(2026, 10, 22, 21),
      end: DateTime(2026, 10, 22, 21, 30),
    );

    Future<String> askFromNowOn() => you.writer.askHandover(
      routine: _walk,
      fromMember: _you,
      toMember: _ancy,
      scope: 'fromNowOn',
    );

    test('until she answers the routine stays yours and keeps reminding '
        'you', () async {
      await askTonight();
      await askFromNowOn();
      await you.relayTo(ancy);
      for (final p in [you, ancy]) {
        expect((await p.walk()).owner, _you);
        expect(await p.walkOwnerOn(DateTime.utc(2026, 10, 22)), _you);
      }
      final plans = planRoutineReminders(
        sources: await you.sources(),
        people: kTimePagePeople,
        now: DateTime(2026, 10, 22, 8),
      );
      final walk = plans.firstWhere((p) => p.routineEventId == 're_walk');
      expect(walk.at.toUtc(), DateTime(2026, 10, 22, 20, 50).toUtc());
    });

    test('Just tonight, yes: hers for that date, back to you the next '
        'day', () async {
      final id = await askTonight();
      await you.relayTo(ancy);
      await ancy.writer.accept(
        (await ancy.ask(id))!,
        routine: await ancy.walk(),
      );
      await ancy.relayTo(you);
      for (final p in [you, ancy]) {
        expect((await p.ask(id))!.status, kAskAccepted);
        expect((await p.walk()).owner, _you);
        expect(await p.walkOwnerOn(DateTime.utc(2026, 10, 22)), _ancy);
        expect(await p.walkOwnerOn(DateTime.utc(2026, 10, 23)), _you);
      }
      // Your next reminder skips the night she has it.
      final mine = planRoutineReminders(
        sources: await you.sources(),
        people: kTimePagePeople,
        now: DateTime(2026, 10, 22, 8),
      ).firstWhere((p) => p.routineEventId == 're_walk');
      expect(mine.at.toUtc(), DateTime(2026, 10, 23, 20, 50).toUtc());
      // The asker is told.
      final told = _compose(ancy.sent.last, viewer: _you)!;
      expect(told.body, 'Ancy said yes to Evening walk, Lyla and Cabo');
    });

    test('Just tonight, no: the routine stays and the asker is told', () async {
      final id = await askTonight();
      await you.relayTo(ancy);
      await ancy.writer.decline((await ancy.ask(id))!, title: _walk.title);
      await ancy.relayTo(you);
      for (final p in [you, ancy]) {
        expect((await p.ask(id))!.status, kAskDeclined);
        expect(
          await p.db.select(p.db.localRoutineOwnerOverrides).get(),
          isEmpty,
        );
        expect(await p.walkOwnerOn(DateTime.utc(2026, 10, 22)), _you);
      }
      expect(
        _compose(ancy.sent.last, viewer: _you)!.body,
        'Ancy can’t this time',
      );
      expect(_compose(ancy.sent.last, viewer: _ancy), isNull);
    });

    test('From now on, yes: the owner changes and the asker is told', () async {
      final id = await askFromNowOn();
      await you.relayTo(ancy);
      await ancy.writer.accept(
        (await ancy.ask(id))!,
        routine: await ancy.walk(),
      );
      await ancy.relayTo(you);
      for (final p in [you, ancy]) {
        expect((await p.ask(id))!.status, kAskAccepted);
        expect((await p.walk()).owner, _ancy);
        expect(await p.walkOwnerOn(DateTime.utc(2026, 10, 30)), _ancy);
      }
      expect(
        _compose(ancy.sent.last, viewer: _you)!.body,
        'Ancy said yes to Evening walk, Lyla and Cabo',
      );
    });

    test('From now on, no: the routine stays yours', () async {
      final id = await askFromNowOn();
      await you.relayTo(ancy);
      await ancy.writer.decline((await ancy.ask(id))!, title: _walk.title);
      await ancy.relayTo(you);
      for (final p in [you, ancy]) {
        expect((await p.ask(id))!.status, kAskDeclined);
        expect((await p.walk()).owner, _you);
      }
      expect(
        _compose(ancy.sent.last, viewer: _you)!.body,
        'Ancy can’t this time',
      );
    });

    test('a stale tonight ask closes by itself; From now on never goes '
        'stale', () async {
      final tonight = await askTonight();
      final forever = await askFromNowOn();
      await you.relayTo(ancy);
      final late = _Phone(_ancy, now: () => DateTime(2026, 10, 22, 22));
      final all = await ancy.db.select(ancy.db.localTimeAsks).get();
      expect(staleAsks(all, DateTime(2026, 10, 22, 22)).map((a) => a.id), [
        tonight,
      ]);
      await V3AskWriter(
        homeId: () => _home,
        now: late.clockNow,
        emit: ancy.writer.emit,
      ).closeStale(all);
      await ancy.relayTo(you);
      for (final p in [you, ancy]) {
        expect((await p.ask(tonight))!.status, kAskClosed);
        expect((await p.ask(forever))!.status, kAskWaiting);
        expect(
          await p.db.select(p.db.localRoutineOwnerOverrides).get(),
          isEmpty,
        );
      }
      // A late yes from an old copy cannot reopen it.
      await ancy.writer.accept(
        (await ancy.ask(tonight))!,
        routine: await ancy.walk(),
      );
      expect(
        await ancy.db.select(ancy.db.localRoutineOwnerOverrides).get(),
        isEmpty,
      );
      await late.db.close();
    });
  });

  // ===========================================================================
  // Time bought
  // ===========================================================================
  group('Time bought maths and words', () {
    test('0, 1 and 2 bills, and the sum', () {
      expect(timeBoughtFromRows(const []).isEmpty, isTrue);
      // A bill with no typed hours does not count.
      expect(
        timeBoughtFromRows([
          _bill('u9').copyWith(timeBoughtMinutesPerMonth: const Value(null)),
        ]).isEmpty,
        isTrue,
      );
      final one = _one();
      expect(one.bills.single.name, 'Cook');
      expect(one.hoursLabel, '22h');
      expect(one.forAmountLine, 'for ₹7,500 a month');
      expect(timeBoughtNamesLine(one), 'Cook');

      final two = _two();
      expect(two.hoursLabel, '40h');
      expect(two.forAmountLine, 'for ₹16,500 a month');
      expect(timeBoughtNamesLine(two), 'Cook and house help');
      expect(two.bills.map((b) => b.name), ['House help', 'Cook']);
      expect(two.bills.map(timeBoughtRowAmount), ['₹9,000', '₹7,500']);
      expect(two.bills.map((b) => b.aboutLine), [
        'About 18 hours a month',
        'About 22 hours a month',
      ]);
    });

    test('a stopped bill leaves the sum', () {
      final t = timeBoughtFromRows([
        _bill('u9'),
        _bill('u8').copyWith(isActive: false),
      ]);
      expect(t.hoursLabel, '22h');
    });

    test('the card: shared says "both", yours alone says "you"', () {
      final shared = timeBoughtCardWords(bill: _bill('u9'), all: _two())!;
      expect(shared.headline, 'About 22 hours a month, back to you both.');
      expect(
        shared.withOthers,
        'With the house help, ₹16,500 buys you 40 hours.',
      );

      final mine = _bill('u9').copyWith(
          whoPays: const Value('you'),
          paidBy: Value(_bill('u9').createdBy), // V3.15a: the id decides
        );
      expect(
        timeBoughtCardWords(bill: mine, all: _two())!.headline,
        'About 22 hours a month, back to you.',
      );
      final private = _bill('u9').copyWith(isPrivate: true);
      expect(
        timeBoughtCardWords(bill: private, all: _two())!.headline,
        'About 22 hours a month, back to you.',
      );
    });

    test('the card alone has no "With the …" line; no hours, no card', () {
      expect(
        timeBoughtCardWords(bill: _bill('u9'), all: _one())!.withOthers,
        isNull,
      );
      final cleared = _bill(
        'u9',
      ).copyWith(timeBoughtMinutesPerMonth: const Value(null));
      expect(timeBoughtCardWords(bill: cleared, all: _two()), isNull);
    });

    test('hint chips only when the name matches', () {
      expect(timeBoughtHintHours('Cook'), 22);
      expect(timeBoughtHintHours('Morning cook'), 22);
      expect(timeBoughtHintHours('House help'), 18);
      expect(timeBoughtHintHours('Rent'), isNull);
      expect(timeBoughtHintHours(''), isNull);
      expect(timeBoughtHintLabel(22), '22 hours');
    });

    test('the hours field: typed hours to minutes; empty or off clears', () {
      expect(buysTimeMinutes(on: true, typed: '22'), 22 * 60);
      expect(buysTimeMinutes(on: true, typed: ''), isNull);
      expect(buysTimeMinutes(on: true, typed: '0'), isNull);
      expect(buysTimeMinutes(on: false, typed: '22'), isNull);
      expect(cleanTimeBoughtMinutes(-5), isNull);
    });

    test('Money and Bills totals do not change: time bought is a reading of '
        'the same bills', () {
      final f = V3CommitmentFixtures.today();
      final withTime = [
        for (final s in f.subscriptions)
          s.id == 'u9' || s.id == 'u8'
              ? s.copyWith(timeBoughtMinutesPerMonth: const Value(1200))
              : s,
      ];
      BillsOverviewSummary run(List<LocalSubscription> subs) =>
          computeBillsOverview(
            subscriptions: subs,
            payments: f.payments,
            month: '2026-10',
            now: f.now,
          );
      final before = run(f.subscriptions);
      final after = run(withTime);
      expect(after.billsPerMonth, before.billsPerMonth);
      expect(after.totalThisMonth, before.totalThisMonth);
      expect(after.leftThisMonth, before.leftThisMonth);
      expect(after.paidSoFarThisMonth, before.paidSoFarThisMonth);
      expect(after.toGoCount, before.toGoCount);
    });

    test(
      'privacy: no amounts or hours in logs, crash reports or analytics',
      () {
        final files = [
          ...Directory('lib/v3/time/time_bought').listSync(),
          ...Directory('lib/v3/time/handover').listSync(),
        ].whereType<File>();
        expect(files, isNotEmpty);
        final banned = RegExp(
          r'debugPrint|print\(|log\(|developer\.|Sentry|Crashlytics|analytics',
          caseSensitive: false,
        );
        for (final f in files) {
          expect(
            banned.hasMatch(f.readAsStringSync()),
            isFalse,
            reason: f.path,
          );
        }
      },
    );
  });

  group('the sync round trip', () {
    late AppDatabase other;
    setUp(() => other = AppDatabase(NativeDatabase.memory()));
    tearDown(() => other.close());

    test(
      'the hours travel on the bill and clearing them travels too',
      () async {
        final store = LocalStateStoreImpl(other);
        final cook = _bill('u9');
        Future<void> send(LocalSubscription s, String type, int sec) =>
            store.applyEvent(
              homeId: cook.homeId,
              eventType: type,
              payload: CommitmentsController.encodeSubscriptionPayload(
                sub: s,
                updatedAtUtc: DateTime.utc(2026, 10, 21, 12, 0, sec),
                updatedBy: _you,
              ),
              timestamp: DateTime.utc(2026, 10, 21, 12, 0, sec),
              authorId: _you,
            );
        expect(
          CommitmentsController.encodeSubscriptionPayload(
            sub: cook,
            updatedAtUtc: DateTime.utc(2026),
            updatedBy: _you,
          )[TimePayloadKeys.timeBoughtMinutesPerMonth],
          22 * 60,
        );
        await send(cook, 'subscription_added', 1);
        expect(
          (await other.getSubscriptionById('u9'))!.timeBoughtMinutesPerMonth,
          22 * 60,
        );
        await send(
          cook.copyWith(timeBoughtMinutesPerMonth: const Value(null)),
          'subscription_updated',
          2,
        );
        expect(
          (await other.getSubscriptionById('u9'))!.timeBoughtMinutesPerMonth,
          isNull,
        );
      },
    );
  });

  group('Time bought block on the Routines page', () {
    testWidgets('with no bills it is left out, with no nudge', (tester) async {
      await _pumpRoutines(tester, bought: const TimeBought([]));
      expect(find.byKey(V3TimeBoughtBlock.blockKey), findsNothing);
      expect(find.text('Time bought'), findsNothing);
      expect(
        find.text('Tap one to hand it over. Owners get the reminders.'),
        findsOneWidget,
      );
    });

    testWidgets('one bill', (tester) async {
      await _pumpRoutines(tester, bought: _one());
      expect(find.byKey(V3TimeBoughtBlock.blockKey), findsOneWidget);
      expect(find.text('22h'), findsOneWidget);
      expect(find.byKey(V3TimeBoughtBlock.rowKey('u9')), findsOneWidget);
      expect(find.byKey(V3TimeBoughtBlock.rowKey('u8')), findsNothing);
    });

    testWidgets('two bills: the frame', (tester) async {
      await _pumpRoutines(tester, bought: _two());
      expect(find.text('Time bought'), findsOneWidget);
      expect(find.text('Cook and house help'), findsOneWidget);
      expect(find.text('40h'), findsOneWidget);
      expect(find.text('back every month'), findsOneWidget);
      expect(_text('for ₹16,500 a month'), findsOneWidget);
      expect(find.text('House help'), findsOneWidget);
      expect(find.text('₹9,000'), findsOneWidget);
      expect(_text('About 18 hours a month'), findsOneWidget);
      expect(find.text('Cook'), findsOneWidget);
      expect(find.text('₹7,500'), findsOneWidget);
      expect(_text('About 22 hours a month'), findsOneWidget);
      expect(
        find.text(
          'Paying for time is money well spent. It’s yours to rest, or to '
          'spend together.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a row opens its bill', (tester) async {
      String? opened;
      tester.view
        ..physicalSize = const Size(411, 900) * 2
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: V3TimeBoughtBlock(
              data: _two(),
              onOpenBill: (id) => opened = id,
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(V3TimeBoughtBlock.rowKey('u9')));
      expect(opened, 'u9');
    });

    testWidgets('holds at 200% text', (tester) async {
      await _pumpRoutines(
        tester,
        bought: _two(),
        textScale: 2,
        size: const Size(320, 6000),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('40h'), findsOneWidget);
    });

    testWidgets('screen reader order: routines, then the block, then the '
        'line', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpRoutines(tester, bought: _two());
      final labels = <String>[];
      void walk(SemanticsNode n) {
        if (n.label.isNotEmpty) labels.add(n.label);
        final kids = <SemanticsNode>[];
        n.visitChildren((c) {
          kids.add(c);
          return true;
        });
        for (final c in kids) {
          walk(c);
        }
      }

      walk(tester.getSemantics(find.byKey(V3RoutinesPage.pageKey)));
      int at(String s) => labels.indexWhere((l) => l.contains(s));
      expect(at('Service the water purifier'), greaterThan(-1));
      expect(at('Service the water purifier'), lessThan(at('Time bought')));
      expect(at('Time bought'), lessThan(at('back every month')));
      expect(at('back every month'), lessThan(at('House help, ₹9,000')));
      expect(at('House help, ₹9,000'), lessThan(at('Cook, ₹7,500')));
      expect(at('Cook, ₹7,500'), lessThan(at('Paying for time')));
      expect(at('Paying for time'), lessThan(at('Tap one to hand it over')));
      handle.dispose();
    });
  });

  group('TIME BOUGHT card', () {
    Future<void> pumpCard(
      WidgetTester tester,
      TimeBoughtCardWords w, {
      double scale = 1,
    }) async {
      tester.view
        ..physicalSize = const Size(320, 900) * 2
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Scaffold(body: V3TimeBoughtCard(words: w)),
          ),
        ),
      );
    }

    testWidgets('shared bill', (tester) async {
      await pumpCard(
        tester,
        timeBoughtCardWords(bill: _bill('u9'), all: _two())!,
      );
      expect(find.text('TIME BOUGHT'), findsOneWidget);
      expect(_text('back to you both.'), findsOneWidget);
      expect(_text('With the house help, '), findsOneWidget);
    });

    testWidgets('own bill at 200%', (tester) async {
      await pumpCard(
        tester,
        timeBoughtCardWords(
          bill: _bill('u9').copyWith(
          whoPays: const Value('you'),
          paidBy: Value(_bill('u9').createdBy), // V3.15a: the id decides
        ),
          all: _one(),
        )!,
        scale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(_text('back to you.'), findsOneWidget);
      expect(_text('With the'), findsNothing);
    });
  });

  group('Buys time field', () {
    Future<TextEditingController> pumpField(
      WidgetTester tester, {
      required String name,
      bool on = true,
    }) async {
      final hours = TextEditingController();
      addTearDown(hours.dispose);
      final focus = FocusNode();
      addTearDown(focus.dispose);
      var isOn = on;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => V3BuysTimeField(
                on: isOn,
                onToggle: (v) => setState(() => isOn = v),
                hours: hours,
                focusNode: focus,
                billName: name,
                onChanged: () => setState(() {}),
              ),
            ),
          ),
        ),
      );
      return hours;
    }

    testWidgets('off: only the Buys time row', (tester) async {
      await pumpField(tester, name: 'Cook', on: false);
      expect(find.text('Buys time'), findsOneWidget);
      expect(find.byKey(V3BuysTimeField.hoursKey), findsNothing);
      await tester.tap(find.byKey(V3BuysTimeField.switchKey));
      await tester.pump();
      expect(find.text('About how many hours a month?'), findsOneWidget);
      expect(find.byKey(V3BuysTimeField.hoursKey), findsOneWidget);
    });

    testWidgets('a cook gets the 22 hours hint; tapping it fills the field', (
      tester,
    ) async {
      final hours = await pumpField(tester, name: 'Cook');
      expect(hours.text, isEmpty, reason: 'Cove suggests nothing silently');
      expect(find.byKey(V3BuysTimeField.hintKey(22)), findsOneWidget);
      await tester.tap(find.byKey(V3BuysTimeField.hintKey(22)));
      await tester.pump();
      expect(hours.text, '22');
      expect(find.byKey(V3BuysTimeField.hintKey(22)), findsNothing);
    });

    testWidgets('house help gets 18; rent gets none', (tester) async {
      await pumpField(tester, name: 'House help');
      expect(find.byKey(V3BuysTimeField.hintKey(18)), findsOneWidget);
      await pumpField(tester, name: 'Rent');
      expect(find.byType(V3Chip), findsNothing);
    });

    testWidgets('digits only', (tester) async {
      final hours = await pumpField(tester, name: 'Cook');
      await tester.enterText(find.byKey(V3BuysTimeField.hoursKey), '2a2');
      expect(hours.text, '22');
    });
  });
}
