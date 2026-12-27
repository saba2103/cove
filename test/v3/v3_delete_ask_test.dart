// V3.20i: Delete everything with the other phone confirming. Two phones
// (two user ids, two databases, two ask stores) with a fake relay and fake
// stored files; the wipe steps are recorded so their order is tested.
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/features/notifications/notification_copy.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/reminder_switches.dart';
import 'package:cove/features/profile/delete_data_dialog.dart'
    show InviteLinkBeforeWipe;
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/delete_ask.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/more/files/file_sync_service.dart'
    show StoredFilesRemoval;
import 'package:cove/v3/more/profile/delete_ask_flow.dart';
import 'package:cove/v3/more/profile/v3_delete_ask_pages.dart';
import 'package:cove/v3/more/profile/v3_profile_sheets.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _home = 'home_delete';
const _saba = 'user_saba';
const _ancy = 'user_ancy';

class _Storage extends FlutterSecureStorage {
  final Map<String, String> _map = {};
  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      _map.remove(key);
    } else {
      _map[key] = value;
    }
  }

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => _map[key];
}

/// Thrown by a step to stand for the app being killed there.
class _Killed implements Exception {}

class _Phone {
  final String userId;
  final AppDatabase db = AppDatabase(NativeDatabase.memory());
  final crypto = SodiumCryptoService();
  late final EventStoreImpl events = EventStoreImpl(
    db: db,
    cryptoService: crypto,
  );
  late final HomeKeyStore keys = HomeKeyStore(storage: _Storage());
  late final DeleteAskStore store = DeleteAskStore(
    prefix: 'cove_v3_delete_ask_$userId',
  );
  late final SyncEngineImpl engine = SyncEngineImpl(
    eventStore: events,
    localStateStore: LocalStateStoreImpl(
      db,
      storage: _Storage(),
      deleteAskStore: store,
    ),
    encryptionService: crypto,
    keyStore: keys,
    getCurrentUserId: () => userId,
    getActiveHomeId: () => _home,
  );

  /// The other phone, for the fake relay.
  late _Phone other;

  /// Whether the relay answers (false: offline).
  bool online = true;

  /// Stored copies of files this phone uploaded (fake storage).
  final Set<String> storedFiles = {'papers/a.bin', 'mood/b.bin'};

  /// The steps as they ran, in order.
  final List<String> ran = [];

  /// A step name that throws once (the app killed there).
  String? killAt;

  bool keysGone = false;
  bool signedOut = false;
  int _relayed = 0;

  _Phone(this.userId);

  Future<void> _step(String name) async {
    if (killAt == name) {
      killAt = null;
      throw _Killed();
    }
    ran.add(name);
  }

  late final DeleteSteps steps = DeleteSteps(
    store: store,
    removeStoredFiles: () async {
      await _step('files');
      final n = storedFiles.length;
      storedFiles.clear();
      return StoredFilesRemoval(removed: n, unreachable: 0);
    },
    cancelLink: () async {
      await _step('link');
      return InviteLinkBeforeWipe.none;
    },
    wipeThisPhone: () async {
      await _step('wipe');
      for (final t in db.allTables) {
        await db.delete(t).go();
      }
    },
    deleteKeys: () async {
      await _step('keys');
      await keys.clearAll();
      keysGone = true;
    },
    signOut: () async {
      await _step('signOut');
      signedOut = true;
    },
  );

  late final SyncDeleteAskTransport transport = SyncDeleteAskTransport(
    engine: engine,
    db: db,
    attempts: 2,
    pause: Duration.zero,
    flush: flush,
  );

  /// The fake relay: when online, everything new goes to [other] and is
  /// marked accepted here.
  Future<void> flush() async {
    if (!online) return;
    ran.add('relay');
    await relayTo(other);
  }

  Future<List<LocalOutboxEvent>> outbox() async =>
      (await db.select(db.localOutboxEvents).get())
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  Future<void> relayTo(_Phone to) async {
    final rows = await outbox();
    for (final r in rows.skip(_relayed)) {
      await events.markEventUploaded(r.id);
      if (to.keysGone) continue;
      await to.engine.handleInboundEvent({
        'id': r.id,
        'home_id': r.homeId,
        'actor_id': r.actorId,
        'event_type': r.eventType,
        'encrypted_payload': r.encryptedPayload,
        'created_at': r.createdAt.toIso8601String(),
      }, isLiveEvent: false);
    }
    _relayed = rows.length;
  }

  Future<void> spend(String id) => engine.dispatchLocalEvent(
    eventType: 'expense_logged',
    payload: {
      'id': id,
      'home_id': _home,
      'title': 'Spend $id',
      'amount': 100.0,
      'currency': 'INR',
      'paid_by': userId,
      'split_ratio': 0.5,
      'expense_date': DateTime.utc(2026, 12, 10).toIso8601String(),
      'category': 'Groceries',
      'is_transfer': false,
    },
  );

  Future<int> spends() async =>
      (await db.select(db.localExpenses).get()).length;

  Future<List<Map<String, dynamic>>> sent(String type) async => [
    for (final r in await outbox())
      if (r.eventType == type)
        jsonDecode(r.payloadJson) as Map<String, dynamic>,
  ];

  Future<DeleteAsk> ask() =>
      DeleteAskFlow.ask(askerId: userId, transport: transport, store: store);
}

Future<(_Phone, _Phone)> _twoPhones() async {
  final saba = _Phone(_saba);
  final ancy = _Phone(_ancy);
  saba.other = ancy;
  ancy.other = saba;
  final key = saba.crypto.generateHomeKey();
  for (final p in [saba, ancy]) {
    await p.keys.saveKey(_home, key);
    await p.db
        .into(p.db.localHomes)
        .insert(
          LocalHomesCompanion.insert(
            id: _home,
            name: 'Cove',
            createdAt: DateTime.utc(2026, 6, 1),
            createdBy: _saba,
            currency: const Value('INR'),
          ),
        );
  }
  await saba.spend('s1');
  await ancy.spend('a1');
  await saba.relayTo(ancy);
  await ancy.relayTo(saba);
  saba.ran.clear();
  ancy.ran.clear();
  addTearDown(() async {
    await saba.db.close();
    await ancy.db.close();
  });
  return (saba, ancy);
}

/// Lets the real async work (preferences, the database) run between frames.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('alone: the steps of the old Delete everything, in order, and '
      'nothing is sent', () async {
    final (saba, _) = await _twoPhones();
    final before = (await saba.outbox()).length;
    await saba.steps.cancelLink();
    await saba.steps.wipeAndSignOut();
    expect(saba.ran, ['link', 'files', 'wipe', 'keys', 'signOut']);
    expect(saba.storedFiles, isEmpty);
    expect(saba.signedOut, isTrue);
    // The wipe emptied the outbox too; nothing new was written first.
    expect(before, 1);
    expect(await saba.outbox(), isEmpty);
  });

  group('with a partner', () {
    test('yes: the ask crosses with ids only, the other phone removes its '
        'files, sends the yes and has it accepted before its keys go, then '
        'the asker wipes too', () async {
      final (saba, ancy) = await _twoPhones();
      final ask = await saba.ask();
      expect(await saba.sent(DeleteAskEvents.asked), [
        {
          'ask_id': ask.id,
          'asker_id': _saba,
          'asked_at': ask.at.millisecondsSinceEpoch,
        },
      ]);
      expect((await saba.store.load()).mine, ask);
      // Nothing is wiped on the asking phone.
      expect(saba.ran, isEmpty);
      expect(await saba.spends(), 2);

      await saba.relayTo(ancy);
      expect((await ancy.store.load()).theirs?.id, ask.id);
      expect((await ancy.store.load()).theirs?.askerId, _saba);

      final ok = await DeleteAskFlow.answerYes(
        (await ancy.store.load()).theirs!,
        ancy.steps,
        ancy.transport,
      );
      expect(ok, isTrue);
      expect(ancy.ran, ['files', 'relay', 'wipe', 'keys', 'signOut']);
      expect(ancy.storedFiles, isEmpty);
      expect(await ancy.spends(), 0);
      expect((await ancy.store.load()).isEmpty, isTrue);

      // The yes reached Saba's phone through the relay.
      final state = await saba.store.load();
      expect(state.answer, DeleteAskAnswer.yes);
      final done = await DeleteAskFlow.finishAsker(
        state.mine!,
        saba.steps,
        saba.transport,
      );
      expect(done, isNotNull);
      expect(saba.ran, ['files', 'link', 'wipe', 'keys', 'signOut']);
      expect(saba.storedFiles, isEmpty);
      expect(await saba.spends(), 0);
      expect(saba.signedOut && ancy.signedOut, isTrue);
      expect((await saba.store.load()).isEmpty, isTrue);
    });

    test('the answer carries the ask id and yes, nothing else', () async {
      final (saba, ancy) = await _twoPhones();
      final ask = await saba.ask();
      await saba.relayTo(ancy);
      ancy.online = false; // keep the row to read it
      ancy.transport; // built
      await ancy.engine.dispatchLocalEvent(
        eventType: DeleteAskEvents.answered,
        payload: {'ask_id': ask.id, 'yes': true},
      );
      expect(await ancy.sent(DeleteAskEvents.answered), [
        {'ask_id': ask.id, 'yes': true},
      ]);
    });

    test(
      'no: nothing is deleted on either phone; the asker hears no',
      () async {
        final (saba, ancy) = await _twoPhones();
        final ask = await saba.ask();
        await saba.relayTo(ancy);
        await DeleteAskFlow.answerNo(
          (await ancy.store.load()).theirs!,
          ancy.transport,
          ancy.store,
        );
        expect(await ancy.sent(DeleteAskEvents.answered), [
          {'ask_id': ask.id, 'yes': false},
        ]);
        expect((await ancy.store.load()).theirs, isNull);
        await ancy.relayTo(saba);
        expect((await saba.store.load()).answer, DeleteAskAnswer.no);
        expect(saba.ran, isEmpty);
        expect(ancy.ran, isEmpty);
        expect(await saba.spends(), 2);
        expect(await ancy.spends(), 2);
      },
    );

    test('cancel: the other phone forgets the ask', () async {
      final (saba, ancy) = await _twoPhones();
      final ask = await saba.ask();
      await saba.relayTo(ancy);
      await DeleteAskFlow.cancel(ask, saba.transport, saba.store);
      expect(await saba.sent(DeleteAskEvents.cancelled), [
        {'ask_id': ask.id},
      ]);
      expect((await saba.store.load()).mine, isNull);
      await saba.relayTo(ancy);
      expect((await ancy.store.load()).theirs, isNull);
    });

    test('an ask lives 7 days, then both phones forget it', () async {
      final (saba, ancy) = await _twoPhones();
      final start = DateTime.now();
      await saba.ask();
      await saba.relayTo(ancy);
      await withClock(
        Clock.fixed(start.add(const Duration(days: 6))),
        () async {
          expect((await saba.store.load()).mine, isNotNull);
          expect((await ancy.store.load()).theirs, isNotNull);
        },
      );
      await withClock(
        Clock.fixed(start.add(const Duration(days: 7, minutes: 1))),
        () async {
          expect((await saba.store.load()).mine, isNull);
          expect((await ancy.store.load()).theirs, isNull);
        },
      );
    });

    test('an ask older than 7 days that arrives late is never shown', () async {
      final (_, ancy) = await _twoPhones();
      await ancy.store.apply(
        eventType: DeleteAskEvents.asked,
        payload: {'ask_id': 'old', 'asker_id': _saba},
        authorId: _saba,
        at: DateTime.now().subtract(const Duration(days: 8)),
      );
      expect((await ancy.store.load()).theirs, isNull);
    });

    test('the answer that cannot be sent: nothing is wiped, nothing stays '
        'queued, the ask is still there to try again', () async {
      final (saba, ancy) = await _twoPhones();
      await saba.ask();
      await saba.relayTo(ancy);
      ancy.online = false;
      final theirs = (await ancy.store.load()).theirs!;
      final ok = await DeleteAskFlow.answerYes(
        theirs,
        ancy.steps,
        ancy.transport,
      );
      expect(ok, isFalse);
      expect(ancy.ran, ['files']);
      expect(ancy.keysGone, isFalse);
      expect(await ancy.spends(), 2);
      expect(await ancy.sent(DeleteAskEvents.answered), isEmpty);
      final state = await ancy.store.load();
      expect(state.theirs?.id, theirs.id);
      expect(state.answeringId, isNull);
      // Back online, try again: it goes.
      ancy.online = true;
      expect(
        await DeleteAskFlow.answerYes(theirs, ancy.steps, ancy.transport),
        isTrue,
      );
      expect(ancy.keysGone, isTrue);
    });

    test('both ask at once: each phone takes the other ask as yes, both '
        'wipe, no confirm is shown and no answer is sent', () async {
      final (saba, ancy) = await _twoPhones();
      await saba.ask();
      await ancy.ask();
      await saba.relayTo(ancy);
      await ancy.relayTo(saba);
      for (final p in [saba, ancy]) {
        final s = await p.store.load();
        expect(s.answer, DeleteAskAnswer.yes, reason: p.userId);
        expect(s.theirs, isNull, reason: p.userId);
        expect(await p.sent(DeleteAskEvents.answered), isEmpty);
        expect(
          await DeleteAskFlow.finishAsker(s.mine!, p.steps, p.transport),
          isNotNull,
        );
        expect(p.signedOut, isTrue);
      }
    });

    test('an older phone ignores the unknown kinds; the newer one keeps '
        'everything', () async {
      final (saba, ancy) = await _twoPhones();
      // An older phone's store has no case for these; the default branch
      // takes any kind it does not know, shown here by one neither knows.
      await saba.engine.dispatchLocalEvent(
        eventType: 'home_delete_from_the_future',
        payload: {'ask_id': 'x'},
      );
      await saba.relayTo(ancy);
      expect((await ancy.store.load()).isEmpty, isTrue);
      expect(await ancy.spends(), 2);
    });

    test('none of the three kinds enters the activity log', () async {
      final (saba, ancy) = await _twoPhones();
      final before =
          (await ancy.db.select(ancy.db.localActivityEvents).get()).length;
      final ask = await saba.ask();
      await DeleteAskFlow.cancel(ask, saba.transport, saba.store);
      await saba.relayTo(ancy);
      await saba.ask();
      await saba.relayTo(ancy);
      await DeleteAskFlow.answerNo(
        (await ancy.store.load()).theirs!,
        ancy.transport,
        ancy.store,
      );
      expect(
        (await ancy.db.select(ancy.db.localActivityEvents).get()).length,
        before,
      );
    });
  });

  group('a kill at each step leaves a state that recovers', () {
    test('the asker, between keeping the ask and sending it', () async {
      final (saba, ancy) = await _twoPhones();
      final ask = DeleteAsk(id: 'k1', askerId: _saba, at: DateTime.now());
      await saba.store.saveMine(ask);
      expect(await saba.sent(DeleteAskEvents.asked), isEmpty);
      // Next open.
      await DeleteAskFlow.resumeAsk(await saba.store.load(), saba.transport);
      await DeleteAskFlow.resumeAsk(await saba.store.load(), saba.transport);
      expect(await saba.sent(DeleteAskEvents.asked), hasLength(1));
      await saba.relayTo(ancy);
      expect((await ancy.store.load()).theirs?.id, 'k1');
    });

    for (final at in ['files', 'relay', 'wipe', 'keys']) {
      test('the other phone saying yes, killed at "$at"', () async {
        final (saba, ancy) = await _twoPhones();
        await saba.ask();
        await saba.relayTo(ancy);
        final theirs = (await ancy.store.load()).theirs!;
        ancy.killAt = at;
        if (at == 'relay') {
          // Killed while the yes was on its way: flush throws.
          ancy.online = false;
        }
        Object? err;
        try {
          final ok = await DeleteAskFlow.answerYes(
            theirs,
            ancy.steps,
            ancy.transport,
          );
          if (!ok) err = 'not sent';
        } catch (e) {
          err = e;
        }
        expect(err, isNotNull);
        ancy.online = true;
        ancy.killAt = null;
        // Next open: the answering mark (or the ask) is still here.
        final state = await ancy.store.load();
        expect(state.theirs?.id, theirs.id);
        expect(
          await DeleteAskFlow.answerYes(theirs, ancy.steps, ancy.transport),
          isTrue,
        );
        expect(ancy.signedOut && ancy.keysGone, isTrue);
        expect((await saba.store.load()).answer, DeleteAskAnswer.yes);
        // Once on the relay, the yes is not sent again.
        expect(
          ancy.ran.where((s) => s == 'relay').length,
          at == 'wipe' || at == 'keys' ? 1 : lessThanOrEqualTo(2),
        );
      });
    }

    test('killed at sign out (either phone): the keys and the ask are gone, '
        'so the next open finds no key and has nothing left to wipe', () async {
      final (saba, ancy) = await _twoPhones();
      await saba.ask();
      await saba.relayTo(ancy);
      ancy.killAt = 'signOut';
      await expectLater(
        DeleteAskFlow.answerYes(
          (await ancy.store.load()).theirs!,
          ancy.steps,
          ancy.transport,
        ),
        throwsA(isA<_Killed>()),
      );
      saba.killAt = 'signOut';
      await expectLater(
        DeleteAskFlow.finishAsker(
          (await saba.store.load()).mine!,
          saba.steps,
          saba.transport,
        ),
        throwsA(isA<_Killed>()),
      );
      for (final p in [saba, ancy]) {
        expect(p.keysGone, isTrue);
        expect(await p.spends(), 0);
        expect((await p.store.load()).isEmpty, isTrue);
        expect(await p.keys.getAllHomeIds(), isEmpty);
      }
    });

    for (final at in ['files', 'link', 'wipe', 'keys']) {
      test('the asker wiping on yes, killed at "$at"', () async {
        final (saba, ancy) = await _twoPhones();
        await saba.ask();
        await saba.relayTo(ancy);
        await DeleteAskFlow.answerYes(
          (await ancy.store.load()).theirs!,
          ancy.steps,
          ancy.transport,
        );
        saba.killAt = at;
        final mine = (await saba.store.load()).mine!;
        await expectLater(
          DeleteAskFlow.finishAsker(mine, saba.steps, saba.transport),
          throwsA(isA<_Killed>()),
        );
        // Next open: the yes is still here, the rest runs.
        final state = await saba.store.load();
        expect(state.answer, DeleteAskAnswer.yes);
        expect(
          await DeleteAskFlow.finishAsker(
            state.mine!,
            saba.steps,
            saba.transport,
          ),
          isNotNull,
        );
        expect(saba.signedOut && saba.keysGone, isTrue);
        expect((await saba.store.load()).isEmpty, isTrue);
      });
    }
  });

  group('pages', () {
    Widget app(_Phone p, Widget child, {String partner = 'Ancy'}) =>
        ProviderScope(
          overrides: [
            deleteAskStoreProvider.overrideWithValue(p.store),
            deleteStepsProvider.overrideWithValue(p.steps),
            deleteAskTransportProvider.overrideWithValue(p.transport),
            deleteAskViewerIdProvider.overrideWithValue(p.userId),
            deleteAskPartnerIdProvider.overrideWithValue(
              p.userId == _saba ? _ancy : _saba,
            ),
            deleteAskPullProvider.overrideWithValue(() async {}),
            partnerProfileProvider.overrideWith(
              () => _Partner(
                p.userId == _saba ? partner : 'Saba',
              ),
            ),
          ],
          child: MaterialApp(home: Scaffold(body: child)),
        );

    testWidgets('with a partner, Delete everything asks and opens the '
        'waiting page; the phone is not wiped', (tester) async {
      final (saba, _) =
          await tester.runAsync(_twoPhones) ?? (throw StateError('no phones'));
      var deleted = false;
      var asked = false;
      await tester.pumpWidget(
        app(
          saba,
          Builder(
            builder: (c) => TextButton(
              onPressed: () => V3Popup.show<void>(
                context: c,
                builder: (_) => V3DeleteEverythingSheet(
                  onDelete: (_) async => deleted = true,
                  hasOpenLink: (_) async => false,
                  onAsk: (_) async => asked = true,
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'For both of you, on both phones. Ancy has to say yes first. '
          'This can’t be undone.',
        ),
        findsOneWidget,
      );
      // Focus lands on the field.
      final field = tester.widget<TextField>(
        find.byKey(V3DeleteEverythingSheet.fieldKey),
      );
      expect(field.autofocus, isTrue);
      await tester.enterText(
        find.byKey(V3DeleteEverythingSheet.fieldKey),
        'DELETE',
      );
      await tester.pump();
      await tester.tap(find.byKey(V3DeleteEverythingSheet.deleteKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(asked, isTrue);
      expect(deleted, isFalse);
      expect(find.byKey(V3DeleteAskWaitingPage.pageKey), findsOneWidget);
    });

    testWidgets('the waiting page: waiting, then the older-phone line after '
        'an hour, then "Ancy said no." on no', (tester) async {
      final (saba, ancy) =
          await tester.runAsync(_twoPhones) ?? (throw StateError('no phones'));
      final at = DateTime.utc(2026, 12, 12, 10);
      await tester.runAsync(
        () => saba.store.saveMine(DeleteAsk(id: 'w1', askerId: _saba, at: at)),
      );
      Future<void> pumpAt(DateTime now) async {
        await withClock(Clock.fixed(now), () async {
          await tester.pumpWidget(
            app(
              saba,
              Builder(
                builder: (c) => TextButton(
                  onPressed: () => V3DeleteAskWaitingPage.show(c),
                  child: const Text('open'),
                ),
              ),
            ),
          );
          await tester.tap(find.text('open'));
          await tester.pumpAndSettle();
        });
      }

      await tester.runAsync(() async {});
      await pumpAt(at.add(const Duration(minutes: 30)));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      expect(find.text('Waiting for Ancy'), findsOneWidget);
      expect(
        find.text('Nothing is deleted until Ancy says yes on their phone.'),
        findsOneWidget,
      );
      expect(find.text('Ancy’s phone may need the latest Cove.'), findsNothing);
      expect(find.text('Cancel the ask'), findsOneWidget);
      expect(find.text('Delete only on this phone'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await pumpAt(at.add(const Duration(hours: 1, minutes: 1)));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      expect(
        find.text('Ancy’s phone may need the latest Cove.'),
        findsOneWidget,
      );
      expect(find.text('Delete only on this phone'), findsOneWidget);

      await tester.runAsync(() => saba.store.setAnswer(DeleteAskAnswer.no));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      expect(find.text('Ancy said no.'), findsOneWidget);
      expect(find.text('Nothing was deleted.'), findsOneWidget);
      await tester.tap(find.byKey(V3DeleteAskWaitingPage.doneKey));
      await _settle(tester);
      expect(find.byKey(V3DeleteAskWaitingPage.pageKey), findsNothing);
      expect((await tester.runAsync(saba.store.load))!.mine, isNull);
      expect(ancy.ran, isEmpty);
    });

    // V3.21g: the asker's pages with a name, with no name and with the
    // profile's "Partner" placeholder (never shown as a name).
    for (final (label, stored, start, mid) in [
      ('a name', 'Ancy', 'Ancy', 'Ancy'),
      ('no name', '', 'Your partner', 'your partner'),
      ('the placeholder', 'Partner', 'Your partner', 'your partner'),
    ]) {
      Future<_Phone> openWaiting(WidgetTester tester) async {
        final (saba, _) =
            await tester.runAsync(_twoPhones) ??
            (throw StateError('no phones'));
        await tester.runAsync(
          () => saba.store.saveMine(
            DeleteAsk(id: 'g1', askerId: _saba, at: clock.now()),
          ),
        );
        await tester.pumpWidget(
          app(
            saba,
            Builder(
              builder: (c) => TextButton(
                onPressed: () => V3DeleteAskWaitingPage.show(c),
                child: const Text('open'),
              ),
            ),
            partner: stored,
          ),
        );
        await tester.tap(find.text('open'));
        await _settle(tester);
        return saba;
      }

      testWidgets('V3.21g with $label: waiting, then "said no." on no',
          (tester) async {
        final saba = await openWaiting(tester);
        expect(find.text('Waiting for $mid'), findsOneWidget);
        expect(
          find.text('Nothing is deleted until $mid says yes on their phone.'),
          findsOneWidget,
        );
        expect(find.textContaining('Partner'), findsNothing);
        await tester.runAsync(() => saba.store.setAnswer(DeleteAskAnswer.no));
        await _settle(tester);
        expect(find.text('$start said no.'), findsOneWidget);
        expect(find.text('Nothing was deleted.'), findsOneWidget);
        expect(find.textContaining('kept'), findsNothing);
        expect(find.textContaining('Partner'), findsNothing);
      });

      testWidgets('V3.21g with $label: Cancel the ask closes the page',
          (tester) async {
        await openWaiting(tester);
        await tester.tap(find.byKey(V3DeleteAskWaitingPage.cancelKey));
        await _settle(tester);
        expect(find.byKey(V3DeleteAskWaitingPage.pageKey), findsNothing);
      });

      testWidgets('V3.21g with $label: an expired ask closes the page',
          (tester) async {
        final saba = await openWaiting(tester);
        await tester.runAsync(
          () => withClock(
            Clock.fixed(clock.now().add(DeleteAsk.lifetime)),
            () => saba.store.load(),
          ),
        );
        await _settle(tester);
        expect(find.byKey(V3DeleteAskWaitingPage.pageKey), findsNothing);
      });

      testWidgets('V3.21g with $label: the done page after a yes',
          (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: V3DeleteAskDonePage(partner: stored)),
          ),
        );
        expect(
          find.text('$start said yes. Everything is deleted, on both phones.'),
          findsOneWidget,
        );
        expect(find.textContaining('Partner'), findsNothing);
      });
    }

    testWidgets('Delete only on this phone asks once more with the Leave-style '
        'line, wipes this phone only and sends nothing', (tester) async {
      final (saba, ancy) =
          await tester.runAsync(_twoPhones) ?? (throw StateError('no phones'));
      await tester.runAsync(saba.ask);
      await tester.runAsync(() => saba.relayTo(ancy));
      final outBefore = (await tester.runAsync(saba.outbox))!.length;
      await tester.pumpWidget(
        app(
          saba,
          Builder(
            builder: (c) => TextButton(
              onPressed: () => V3DeleteAskWaitingPage.show(c),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await _settle(tester);
      await tester.tap(find.byKey(V3DeleteAskWaitingPage.onlyHereKey));
      await tester.pumpAndSettle();
      expect(
        find.text('Ancy keeps the home, its history and the Home photos.'),
        findsOneWidget,
      );
      expect(find.text('DELETE ONLY ON THIS PHONE?'), findsOneWidget);
      // Nothing new in the outbox before the wipe.
      expect((await tester.runAsync(saba.outbox))!.length, outBefore);
      await tester.tap(find.byKey(V3ProfileConfirmSheet.confirmKey));
      await _settle(tester);
      expect(saba.ran, ['link', 'files', 'wipe', 'keys', 'signOut']);
      expect(saba.ran, isNot(contains('relay')));
      // The other phone keeps everything; its confirm is still there.
      expect(ancy.ran, isEmpty);
      expect(await tester.runAsync(ancy.spends), 2);
      expect(ancy.storedFiles, isNotEmpty);
    });

    testWidgets('the other phone\'s confirm reads its question first, '
        'Keep it all says no, and a cancel closes it', (tester) async {
      final (saba, ancy) =
          await tester.runAsync(_twoPhones) ?? (throw StateError('no phones'));
      await tester.runAsync(saba.ask);
      await tester.runAsync(() => saba.relayTo(ancy));
      final theirs = (await tester.runAsync(ancy.store.load))!.theirs!;
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        app(
          ancy,
          Builder(
            builder: (c) => TextButton(
              onPressed: () => V3DeleteAskConfirm.show(c, theirs),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await _settle(tester);
      expect(
        find.text(
          'Saba asked to delete everything for both of you. '
          'This can’t be undone.',
        ),
        findsOneWidget,
      );
      final popup = tester.getSemantics(
        find.byKey(V3DeleteAskConfirm.popupKey),
      );
      expect(popup.label, startsWith('Delete everything?'));
      expect(
        find.bySemanticsLabel(RegExp('^Type DELETE to confirm')),
        findsOneWidget,
      );
      handle.dispose();

      // Saba cancels: the confirm closes.
      await tester.runAsync(
        () => DeleteAskFlow.cancel(
          DeleteAsk(id: theirs.id, askerId: _saba, at: theirs.at),
          saba.transport,
          saba.store,
        ),
      );
      await tester.runAsync(() => saba.relayTo(ancy));
      await _settle(tester);
      expect(find.byKey(V3DeleteAskConfirm.popupKey), findsNothing);

      // A new ask; Keep it all says no.
      await tester.runAsync(saba.ask);
      await tester.runAsync(() => saba.relayTo(ancy));
      final again = (await tester.runAsync(ancy.store.load))!.theirs!;
      await tester.pumpWidget(
        app(
          ancy,
          Builder(
            builder: (c) => TextButton(
              onPressed: () => V3DeleteAskConfirm.show(c, again),
              child: const Text('open again'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open again'));
      await _settle(tester);
      await tester.tap(find.byKey(V3DeleteAskConfirm.noKey));
      await _settle(tester);
      expect(find.byKey(V3DeleteAskConfirm.popupKey), findsNothing);
      expect(await tester.runAsync(() => ancy.sent(DeleteAskEvents.answered)), [
        {'ask_id': again.id, 'yes': false},
      ]);
      expect(ancy.ran, isEmpty);
    });

    testWidgets('the confirm says "Couldn\'t reach Cove" and does not wipe '
        'when the yes cannot be sent', (tester) async {
      final (saba, ancy) =
          await tester.runAsync(_twoPhones) ?? (throw StateError('no phones'));
      await tester.runAsync(saba.ask);
      await tester.runAsync(() => saba.relayTo(ancy));
      final theirs = (await tester.runAsync(ancy.store.load))!.theirs!;
      ancy.online = false;
      await tester.pumpWidget(
        app(
          ancy,
          Builder(
            builder: (c) => TextButton(
              onPressed: () => V3DeleteAskConfirm.show(c, theirs),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await _settle(tester);
      await tester.enterText(find.byKey(V3DeleteAskConfirm.fieldKey), 'DELETE');
      await tester.pump();
      await tester.tap(find.byKey(V3DeleteAskConfirm.yesKey));
      await _settle(tester);
      expect(find.text('Couldn’t reach Cove. Try again.'), findsOneWidget);
      expect(ancy.keysGone, isFalse);
      expect(ancy.ran, ['files']);
    });

    testWidgets('the answer that came while the asker was closed is read '
        'before Home, and the done page shows', (tester) async {
      final (saba, ancy) =
          await tester.runAsync(_twoPhones) ?? (throw StateError('no phones'));
      final ask = (await tester.runAsync(saba.ask))!;
      await tester.runAsync(() => saba.relayTo(ancy));
      // Saba's app is closed; Ancy says yes (the relay holds it for Saba).
      final relayOnly = _Phone('relay')..keysGone = true;
      addTearDown(relayOnly.db.close);
      ancy.other = relayOnly;
      await tester.runAsync(
        () async => DeleteAskFlow.answerYes(
          (await ancy.store.load()).theirs!,
          ancy.steps,
          ancy.transport,
        ),
      );
      expect(ancy.signedOut, isTrue);
      expect(
        (await tester.runAsync(saba.store.load))!.answer,
        DeleteAskAnswer.waiting,
      );
      // Ancy's yes, as the relay will hand it to Saba on open.
      final pending = (await tester.runAsync(ancy.outbox))!;
      expect(pending, isEmpty, reason: 'wiped after it was accepted');

      var homeShown = false;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            deleteAskStoreProvider.overrideWithValue(saba.store),
            deleteStepsProvider.overrideWithValue(saba.steps),
            deleteAskTransportProvider.overrideWithValue(saba.transport),
            deleteAskViewerIdProvider.overrideWithValue(_saba),
            deleteAskPartnerIdProvider.overrideWithValue(_ancy),
            // The pull at open brings Ancy's yes.
            deleteAskPullProvider.overrideWithValue(
              () => saba.store.apply(
                eventType: DeleteAskEvents.answered,
                payload: {'ask_id': ask.id, 'yes': true},
                authorId: _ancy,
                at: DateTime.now(),
              ),
            ),
            partnerProfileProvider.overrideWith(() => _Partner('Ancy')),
          ],
          child: MaterialApp(
            home: V3DeleteAskHost(
              child: Builder(
                builder: (_) {
                  homeShown = true;
                  return const Text('Home');
                },
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(saba.ran, ['files', 'link', 'wipe', 'keys', 'signOut']);
      expect(find.byKey(V3DeleteAskDonePage.pageKey), findsOneWidget);
      expect(
        find.text('Ancy said yes. Everything is deleted, on both phones.'),
        findsOneWidget,
      );
      expect(homeShown, isFalse);
    });
  });

  testWidgets('V3.21z the host: an ask 8 days old shows no confirm and '
      'keeps nothing; Home stays', (tester) async {
    final (_, ancy) =
        await tester.runAsync(_twoPhones) ?? (throw StateError('no phones'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          deleteAskStoreProvider.overrideWithValue(ancy.store),
          deleteStepsProvider.overrideWithValue(ancy.steps),
          deleteAskTransportProvider.overrideWithValue(ancy.transport),
          deleteAskViewerIdProvider.overrideWithValue(_ancy),
          deleteAskPartnerIdProvider.overrideWithValue(_saba),
          deleteAskPullProvider.overrideWithValue(() async {}),
          partnerProfileProvider.overrideWith(() => _Partner('Saba')),
        ],
        child: const MaterialApp(home: V3DeleteAskHost(child: Text('Home'))),
      ),
    );
    await _settle(tester);
    await tester.runAsync(
      () => ancy.store.apply(
        eventType: DeleteAskEvents.asked,
        payload: {
          'ask_id': 'stale',
          'asker_id': _saba,
          'asked_at': DateTime.now()
              .subtract(const Duration(days: 8))
              .millisecondsSinceEpoch,
        },
        authorId: _saba,
        at: DateTime.now(),
      ),
    );
    await _settle(tester);
    expect(find.byKey(V3DeleteAskConfirm.popupKey), findsNothing);
    expect(find.text('Home'), findsOneWidget);
    expect((await tester.runAsync(ancy.store.load))!.isEmpty, isTrue);
    expect(
      (await tester.runAsync(ancy.outbox))!.where(
        (r) => DeleteAskEvents.all.contains(r.eventType),
      ),
      isEmpty,
      reason: 'no answer sent',
    );
  });

  testWidgets('the host: an ask that arrives while open shows the confirm '
      'over the page; this phone\'s own ask read back is dropped', (
    tester,
  ) async {
    final (saba, ancy) =
        await tester.runAsync(_twoPhones) ?? (throw StateError('no phones'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          deleteAskStoreProvider.overrideWithValue(ancy.store),
          deleteStepsProvider.overrideWithValue(ancy.steps),
          deleteAskTransportProvider.overrideWithValue(ancy.transport),
          deleteAskViewerIdProvider.overrideWithValue(_ancy),
          deleteAskPartnerIdProvider.overrideWithValue(_saba),
          deleteAskPullProvider.overrideWithValue(() async {}),
          partnerProfileProvider.overrideWith(() => _Partner('Saba')),
        ],
        child: const MaterialApp(home: V3DeleteAskHost(child: Text('Home'))),
      ),
    );
    await _settle(tester);
    expect(find.text('Home'), findsOneWidget);

    // Ancy's own ask, read back after a restore: no confirm, forgotten.
    await tester.runAsync(
      () => ancy.store.apply(
        eventType: DeleteAskEvents.asked,
        payload: {'ask_id': 'own', 'asker_id': _ancy},
        authorId: _ancy,
        at: DateTime.now(),
      ),
    );
    await _settle(tester);
    expect(find.byKey(V3DeleteAskConfirm.popupKey), findsNothing);
    expect((await tester.runAsync(ancy.store.load))!.theirs, isNull);

    await tester.runAsync(saba.ask);
    await tester.runAsync(() => saba.relayTo(ancy));
    await _settle(tester);
    expect(find.byKey(V3DeleteAskConfirm.popupKey), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
  });

  group('privacy', () {
    test('the three kinds are never named in a log line; the answer and the '
        'cancel are silent; the ask always comes through', () {
      for (final k in DeleteAskEvents.all) {
        expect(SyncEngineImpl.loggableEventType(k), 'private');
      }
      expect(
        NotificationPipeline.unconditionallySilentEventTypes,
        containsAll([DeleteAskEvents.answered, DeleteAskEvents.cancelled]),
      );
      expect(
        NotificationPipeline.unconditionallySilentEventTypes,
        isNot(contains(DeleteAskEvents.asked)),
      );
      expect(isAlwaysThroughEventType(DeleteAskEvents.asked), isTrue);
      final ts = File(
        'supabase/functions/notify-partner/index.ts',
      ).readAsStringSync();
      final start = ts.indexOf('export const SILENT_SYNC_EVENTS');
      final silent = ts.substring(start, ts.indexOf(']);', start));
      expect(silent, contains('"home_delete_answered"'));
      expect(silent, contains('"home_delete_cancelled"'));
      expect(silent, isNot(contains('"home_delete_asked"')));
    });

    test('the notification says who asked and nothing else', () {
      final copy = composeDeleteAskNotification(
        partnerName: 'Saba',
        homeName: 'Cove',
      );
      expect(copy.body, 'Saba asked to delete everything.');
      expect(copy.title, 'Cove');
    });

    test('V3.21z grep: the ask\'s time is read only where the ask is made '
        'and read, and never in a log, analytics or crash line', () {
      final allowed = {
        'lib/sync/delete_ask.dart',
        'lib/v3/more/profile/delete_ask_flow.dart',
        'lib/features/notifications/notification_copy.dart',
      };
      final logLine = RegExp(
        r'debugPrint|print\(|log\(|developer\.|logEvent|analytics|'
        r'Analytics|Crashlytics|Sentry|recordError|captureException',
      );
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final path = f.path.replaceAll(r'\', '/');
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          if (!lines[i].contains('asked_at')) continue;
          expect(allowed, contains(path), reason: '$path:${i + 1}');
          expect(logLine.hasMatch(lines[i]), isFalse, reason: '$path:${i + 1}');
        }
      }
      for (final k in DeleteAskEvents.all) {
        expect(SyncEngineImpl.loggableEventType(k), 'private');
      }
    });

    test('grep: the new files write no log line, analytics event or crash '
        'report', () {
      for (final path in [
        'lib/sync/delete_ask.dart',
        'lib/v3/more/profile/delete_ask_flow.dart',
        'lib/v3/more/profile/v3_delete_ask_pages.dart',
      ]) {
        final src = File(path).readAsStringSync();
        for (final bad in [
          'debugPrint',
          'print(',
          'log(',
          'developer.',
          'analytics',
          'Analytics',
          'Crashlytics',
          'Sentry',
          'recordError',
        ]) {
          expect(src.contains(bad), isFalse, reason: '$path has $bad');
        }
      }
    });
  });
}

class _Partner extends PartnerProfileNotifier {
  _Partner(this.name);
  final String name;
  @override
  PartnerProfileState build() =>
      PartnerProfileState(displayName: name, hasCustomName: true);
}
