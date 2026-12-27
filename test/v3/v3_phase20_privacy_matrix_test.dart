// V3.20j item 2: the Phase 20 privacy matrix, on two simulated phones
// (`user_saba`, `user_ancy`). Never the live project.
//
// Two fixtures:
// - two real sync engines (each its own in-memory database, the same home
//   key, a fake relay that carries one outbox to the other phone) for the
//   four switches (V3.20g, V3.20h), entries made while a switch is off
//   (PROPOSED 5) and the ask to delete everything (V3.20i);
// - the Phase 18 two phones over one bucket (`phase18_two_phones.dart`) for
//   the Mood default, a Just me day and a Just you paper (files).
//
// For each case: what Saba and Ancy see (own view and Together), what
// reaches the relay (each event and its payload), the file store and the
// notifications. Then: a pairing code, an invite link, a token, a delete ask
// id, an amount or a name is in no log line (debugPrint and print are
// captured), no analytics event and no notification body. The one exception
// is by design: "<name> asked to delete everything." (PROPOSED 7) carries the
// asker's name. A shared spend, habit or tick notifies as before Phase 20
// (with its amount or name); only what a switch holds back is private here.
// Where a runtime check is not possible, the source is read (grep).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cove/core/utils/cove_currency_formatter.dart';
import 'package:cove/features/notifications/notification_copy.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/delete_ask.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/share_gate.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/documents/papers_repository.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/more/profile/delete_ask_flow.dart';
import 'package:cove/v3/privacy/share_providers.dart';
import 'package:cove/v3/privacy/v3_partner_share_note.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/widgets/v3_widgets.dart' show V3AvatarPerson;
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/phase18_two_phones.dart';

const _home = 'home_p20_matrix';
const _saba = 'user_saba';
const _ancy = 'user_ancy';

// What a switch holds back must never leave Saba's phone, and no value at
// all may be in a log line.
const _spendAmount = 98765.0;
const _spendTitle = 'SPEND-QZX';
const _putInAmount = 54321.0;
const _putInBank = 'BANK-QZX';
const _habitName = 'HABIT-QZX';
const _justMeLine = 'JUSTME-LINE-QZX';
const _justMeGood = 'JUSTME-GOOD-QZX';
const _paperName = 'Passport QZX private';
const _paperNote = 'PRIVATE-NOTE-QZX';
const _paperFileMark = 'PRIVATE-FILE-QZX';

/// The shapes an amount takes on screen and in a payload.
List<String> _amountShapes(double a) => [
  '${a.toInt()}',
  a.toString(),
  formatCoveAmount(a),
];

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

/// One phone with a real sync engine. Saba's engine reads the switches the
/// Privacy page saves (the real preferences); Ancy's are all on.
class _Phone {
  _Phone(this.userId, {required this.loadSwitches});

  final String userId;
  final Future<ShareSwitches> Function() loadSwitches;
  final AppDatabase db = AppDatabase(NativeDatabase.memory());
  final crypto = SodiumCryptoService();
  late final EventStoreImpl events = EventStoreImpl(
    db: db,
    cryptoService: crypto,
  );
  late final HomeKeyStore keys = HomeKeyStore(storage: _Storage());
  late final DeleteAskStore asks = DeleteAskStore(
    prefix: 'cove_v3_delete_ask_$userId',
  );
  late final SyncEngineImpl engine = SyncEngineImpl(
    eventStore: events,
    localStateStore: LocalStateStoreImpl(
      db,
      storage: _Storage(),
      deleteAskStore: asks,
    ),
    encryptionService: crypto,
    keyStore: keys,
    getCurrentUserId: () => userId,
    getActiveHomeId: () => _home,
    loadShareSwitches: loadSwitches,
  );
  late final SyncDeleteAskTransport transport = SyncDeleteAskTransport(
    engine: engine,
    db: db,
    attempts: 2,
    pause: Duration.zero,
    flush: () => relayTo(other),
  );
  late _Phone other;

  /// Every row the relay carried from this phone, as the server holds it.
  final List<LocalOutboxEvent> relayed = [];
  int _relayed = 0;

  Future<List<LocalOutboxEvent>> outbox() async =>
      (await db.select(db.localOutboxEvents).get())
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  /// The fake relay: everything new in this outbox, in order, to [to].
  Future<void> relayTo(_Phone to) async {
    final rows = await outbox();
    for (final r in rows.skip(_relayed)) {
      relayed.add(r);
      await events.markEventUploaded(r.id);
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

  Future<void> spend(String id, double amount, {String title = _spendTitle}) =>
      engine.dispatchLocalEvent(
        eventType: 'expense_logged',
        payload: {
          'id': id,
          'home_id': _home,
          'title': title,
          'amount': amount,
          'currency': 'INR',
          'paid_by': userId,
          'split_ratio': 0.5,
          'expense_date': DateTime.utc(2026, 12, 10).toIso8601String(),
          'category': 'Groceries',
          'is_transfer': false,
        },
      );

  Future<void> putIn(
    String id,
    double amount, {
    String bank = _putInBank,
  }) => engine.dispatchLocalEvent(
    eventType: 'saving_entry_upserted',
    payload: {
      'id': id,
      'home_id': _home,
      'kind_key': 'mutual_fund',
      'held_with': bank,
      'amount': amount,
      'on_date': '2026-12-10',
      'source': 'one_time',
      'put_in_by': userId == _saba ? 'you' : 'ancy',
      'created_at': DateTime.utc(2026, 12, 10).toIso8601String(),
      'created_by': userId,
      'updated_at': DateTime.utc(2026, 12, 10).toIso8601String(),
      'updated_by': userId,
    },
  );

  Future<void> habit(String id, {bool withBoth = false}) =>
      engine.dispatchLocalEvent(
        eventType: 'habit_created',
        payload: {
          'id': id,
          'home_id': _home,
          'name': withBoth ? 'Walk together' : _habitName,
          'cadence': 'daily',
          'target_days_per_week': 7,
          'when_kind': 'anytime',
          'with_both': withBoth,
          'started_on': '2026-12-01',
          'created_by': userId,
          'created_at': DateTime.utc(2026, 12, 1).toIso8601String(),
        },
      );

  Future<void> tick(String habitId, {required String name}) =>
      engine.dispatchLocalEvent(
        eventType: 'habit_checkin_toggled',
        payload: {
          'habit_id': habitId,
          'habit_name': name,
          'checkin_date': '2026-12-10',
          'checked': true,
          'home_id': _home,
        },
      );

  Future<Set<String>> spendIds() async => {
    for (final e in await db.select(db.localExpenses).get()) e.id,
  };
  Future<Set<String>> entryIds() async => {
    for (final e in await db.select(db.localSavingEntries).get()) e.id,
  };
  Future<Set<String>> habitIds() async => {
    for (final h in await db.select(db.localHabits).get()) h.id,
  };
  Future<Set<String>> unshared() async =>
      db.watchUnsharedEntryIds(_home).first;

  /// Together on this phone: every spend but the ones that never left.
  Future<double> togetherSpent() async {
    final all = await db.select(db.localExpenses).get();
    return withoutUnshared(
      all,
      await unshared(),
      (e) => e.id,
    ).fold<double>(0, (s, e) => s + e.amount);
  }

  /// A person's view on this phone: [who]'s spends, unshared ones too.
  Future<double> spentBy(String who) async => (await db
          .select(db.localExpenses)
          .get())
      .where((e) => e.paidBy == who)
      .fold<double>(0, (s, e) => s + e.amount);

  Future<double> togetherPutIn() async {
    final all = await db.select(db.localSavingEntries).get();
    return withoutUnshared(
      all,
      await unshared(),
      (e) => e.id,
    ).fold<double>(0, (s, e) => s + e.amount);
  }

  Future<double> putInBySaba() async => (await db
          .select(db.localSavingEntries)
          .get())
      .where((e) => e.putInBy == 'you')
      .fold<double>(0, (s, e) => s + e.amount);

  Future<Set<String>> togetherHabits() async => {
    ...withoutUnshared(
      await db.select(db.localHabits).get(),
      await unshared(),
      (h) => h.id,
    ).map((h) => h.id),
  };
}

Future<(_Phone, _Phone)> _twoPhones() async {
  final saba = _Phone(_saba, loadSwitches: ShareSwitches.load);
  final ancy = _Phone(
    _ancy,
    loadSwitches: () async => const ShareSwitches(),
  );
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
  addTearDown(() async {
    await saba.db.close();
    await ancy.db.close();
  });
  return (saba, ancy);
}

/// Saba's Privacy page: the real switches notifier and the real writer,
/// whose engine is Saba's.
ProviderContainer _privacyPage(_Phone saba) {
  final c = ProviderContainer(
    overrides: [syncEngineProvider.overrideWithValue(saba.engine)],
  );
  addTearDown(c.dispose);
  return c;
}

/// What Ancy's phone would show for each event the relay carried to it:
/// nothing for a silent kind, else the composed notification.
List<NotificationCopy> _notificationsOn(
  String viewerId,
  String partnerName,
  List<LocalOutboxEvent> rows,
) => [
  for (final r in rows)
    if (!NotificationPipeline.unconditionallySilentEventTypes.contains(
      r.eventType,
    ))
      ?composeNotification(
        DecryptedEvent(
          id: r.id,
          homeId: r.homeId,
          eventType: r.eventType,
          actorId: r.actorId,
          payload: jsonDecode(r.payloadJson) as Map<String, dynamic>,
        ),
        NotificationContext(
          partnerName: partnerName,
          homeName: 'Cove',
          currencySymbol: '₹',
          today: DateTime(2026, 12, 10),
          viewerUserId: viewerId,
        ),
      ),
];

/// The relay as the server holds it: kind, actor, home and the sealed
/// payload (the plain payload never leaves the phone).
String _relayText(List<LocalOutboxEvent> rows) => jsonEncode([
  for (final r in rows)
    {
      'kind': r.eventType,
      'actor': r.actorId,
      'home': r.homeId,
      'sealed': r.encryptedPayload,
    },
]);

/// The plain payloads the relay carries once opened by the other phone.
String _payloadText(List<LocalOutboxEvent> rows) =>
    jsonEncode([for (final r in rows) jsonDecode(r.payloadJson)]);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late List<String> logs;
  late DebugPrintCallback originalDebugPrint;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    logs = <String>[];
    final before = originalDebugPrint = debugPrint;
    debugPrint = (String? m, {int? wrapWidth}) => logs.add(m ?? '');
    addTearDown(() => debugPrint = before);
  });

  /// Runs [body] with `print` captured too.
  Future<T> captured<T>(Future<T> Function() body) => runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      print: (self, parent, zone, line) => logs.add(line),
    ),
  );

  /// No value of any entry, and no name, is in a log line.
  void expectCleanLogs([List<String> extra = const []]) {
    final text = logs.join('\n');
    for (final s in [
      _spendTitle,
      ..._amountShapes(_spendAmount),
      _putInBank,
      ..._amountShapes(_putInAmount),
      _habitName,
      _justMeLine,
      _justMeGood,
      _paperName,
      _paperNote,
      _paperFileMark,
      'Saba',
      'Ancy',
      ...extra,
    ]) {
      expect(text.contains(s), isFalse, reason: '"$s" in a log line');
    }
  }

  group('the four switches, on and off (Saba\'s phone)', () {
    for (final kind in ShareKind.values) {
      for (final on in [true, false]) {
        test('Your ${kind.name} ${on ? 'on' : 'off'}', () async {
          final (saba, ancy) = await _twoPhones();
          await captured(() async {
            final page = _privacyPage(saba);
            page.read(shareSwitchesProvider);
            await Future<void>.delayed(Duration.zero);
            if (!on) {
              await page.read(shareSwitchesProvider.notifier).set(kind, false);
            }
            await saba.spend('sp', _spendAmount);
            await saba.putIn('pi', _putInAmount);
            await saba.habit('hb');
            await saba.tick('hb', name: _habitName);
            await saba.habit('both', withBoth: true);
            await saba.tick('both', name: 'Walk together');
            await saba.relayTo(ancy);
            await ancy.relayTo(saba);
          });
          final sw = await ShareSwitches.load();
          expect(sw.isOn(kind), on, reason: 'kept on this phone');

          // The relay: the switch change first (only when it changed), then
          // what the switches let through. A habit for both always goes.
          final relay = saba.relayed;
          expect(relay.map((e) => e.eventType).toList(), [
            if (!on) ShareGate.settingChangedEvent,
            if (sw.spends) 'expense_logged',
            if (sw.savings) 'saving_entry_upserted',
            if (sw.habits) ...['habit_created', 'habit_checkin_toggled'],
            'habit_created',
            'habit_checkin_toggled',
          ]);
          if (!on) {
            expect(jsonDecode(relay.first.payloadJson), {
              'kind': kind.wire,
              'on': false,
            }, reason: 'the kind and the state, nothing else');
          }
          expect(
            relay.where((e) => e.eventType.startsWith('file_')),
            isEmpty,
            reason: 'nothing here reaches the file store',
          );

          // Saba sees everything he made, in his own view.
          expect(await saba.spendIds(), {'sp'});
          expect(await saba.entryIds(), {'pi'});
          expect(await saba.habitIds(), {'hb', 'both'});
          expect(await saba.spentBy(_saba), _spendAmount);
          expect(await saba.putInBySaba(), _putInAmount);
          expect(await saba.unshared(), {
            if (!sw.spends) 'sp',
            if (!sw.savings) 'pi',
            if (!sw.habits) 'hb',
          });

          // Ancy sees only what crossed; Saba's view on her phone too.
          expect(await ancy.spendIds(), {if (sw.spends) 'sp'});
          expect(await ancy.entryIds(), {if (sw.savings) 'pi'});
          expect(await ancy.habitIds(), {if (sw.habits) 'hb', 'both'});
          expect(await ancy.spentBy(_saba), sw.spends ? _spendAmount : 0);
          expect(await ancy.putInBySaba(), sw.savings ? _putInAmount : 0);

          // Together agrees on both phones.
          expect(await saba.togetherSpent(), await ancy.togetherSpent());
          expect(await saba.togetherPutIn(), await ancy.togetherPutIn());
          expect(await saba.togetherHabits(), await ancy.togetherHabits());
          expect(await ancy.togetherSpent(), sw.spends ? _spendAmount : 0);

          // What Ancy's phone knows of Saba's switches, and her note.
          final told = await PartnerShareStates.load(_saba);
          expect(told, on ? isEmpty : {kind: false});
          const noted = [ShareKind.spends, ShareKind.savings, ShareKind.habits];
          expect(
            partnerKindsOff(told, noted),
            [if (!on && kind != ShareKind.mood) kind],
            reason: 'Mood has no line (it is per day)',
          );
          expect(
            await ancy.db.select(ancy.db.localActivityEvents).get(),
            everyElement(
              isA<LocalActivityEvent>().having(
                (a) => a.eventType,
                'kind',
                isNot(ShareGate.settingChangedEvent),
              ),
            ),
          );

          // Notifications on Ancy's phone: the switch change is silent;
          // nothing held back is in any body.
          final notes = _notificationsOn(_ancy, 'Saba', relay);
          final bodies = notes.map((n) => '${n.title} ${n.body}').join('\n');
          expect(bodies.contains('share'), isFalse);
          if (!sw.spends) {
            for (final s in [_spendTitle, ..._amountShapes(_spendAmount)]) {
              expect(bodies.contains(s), isFalse, reason: s);
            }
          }
          if (!sw.savings) {
            for (final s in [_putInBank, ..._amountShapes(_putInAmount)]) {
              expect(bodies.contains(s), isFalse, reason: s);
            }
          }
          if (!sw.habits) expect(bodies.contains(_habitName), isFalse);

          // The relay never holds what stayed, sealed or opened.
          final opened = _payloadText(relay);
          final sealed = _relayText(relay);
          for (final text in [opened, sealed]) {
            if (!sw.spends) expect(text.contains(_spendTitle), isFalse);
            if (!sw.savings) expect(text.contains(_putInBank), isFalse);
            if (!sw.habits) expect(text.contains(_habitName), isFalse);
          }
          for (final s in [_spendTitle, _putInBank, _habitName]) {
            expect(sealed.contains(s), isFalse, reason: 'payloads are sealed');
          }
          expectCleanLogs();
        });
      }
    }

    test('share_setting_changed is silent in the app and on the server, '
        'composes no notification and is never named in a log', () {
      expect(
        NotificationPipeline.unconditionallySilentEventTypes,
        contains(ShareGate.settingChangedEvent),
      );
      for (final k in ShareKind.values) {
        expect(
          composeNotification(
            DecryptedEvent(
              eventType: ShareGate.settingChangedEvent,
              actorId: _saba,
              payload: {'kind': k.wire, 'on': false},
            ),
            NotificationContext(
              partnerName: 'Saba',
              homeName: 'Cove',
              currencySymbol: '₹',
              today: DateTime(2026, 12, 10),
              viewerUserId: _ancy,
            ),
          ),
          isNull,
        );
      }
      final ts = File(
        'supabase/functions/notify-partner/index.ts',
      ).readAsStringSync();
      final start = ts.indexOf('export const SILENT_SYNC_EVENTS');
      expect(start, greaterThanOrEqualTo(0));
      final silent = ts.substring(start, ts.indexOf(']);', start));
      expect(silent, contains('"share_setting_changed"'));
      expect(
        SyncEngineImpl.loggableEventType(ShareGate.settingChangedEvent),
        'private',
      );
      // The writer sends the kind and the state and nothing else.
      final writer = File(
        'lib/v3/privacy/share_providers.dart',
      ).readAsStringSync();
      expect(
        writer,
        contains("payload: <String, dynamic>{'kind': kind.wire, 'on': on}"),
      );
    });

    testWidgets('Ancy\'s Together reads the note from what the relay told '
        'her phone; her own view has none', (tester) async {
      await tester.runAsync(() async {
        final (saba, ancy) = await _twoPhones();
        await saba.engine.dispatchLocalEvent(
          eventType: ShareGate.settingChangedEvent,
          payload: {'kind': 'spends', 'on': false},
        );
        await saba.relayTo(ancy);
      });
      Future<void> pump(V3View view) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              v3HomeHeaderProvider.overrideWithValue(
                const V3HomeHeaderData(
                  viewer: V3AvatarPerson(name: 'Ancy'),
                  partner: V3AvatarPerson(name: 'Saba'),
                  currentUserId: _ancy,
                  partnerUserId: _saba,
                ),
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: V3PartnerShareNote(
                  view: view,
                  kinds: const [
                    ShareKind.spends,
                    ShareKind.savings,
                    ShareKind.habits,
                  ],
                  header: const Text('Money'),
                ),
              ),
            ),
          ),
        );
        for (var i = 0; i < 3; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pumpAndSettle();
        }
      }

      await pump(V3View.together);
      expect(
        find.text('Saba isn’t sharing spends. Together leaves them out.'),
        findsOneWidget,
      );
      expect(find.textContaining('isn’t sharing'), findsOneWidget);
      await pump(V3View.viewer);
      expect(find.textContaining('isn’t sharing'), findsNothing);
      expectCleanLogs();
      debugPrint = originalDebugPrint;
    });
  });

  group('made while a switch is off (PROPOSED 5)', () {
    test('a spend and a savings put-in made while off stay on Saba\'s phone '
        'after the switches are on again, edits too; the next ones flow',
        () async {
      final (saba, ancy) = await _twoPhones();
      await captured(() async {
        final page = _privacyPage(saba);
        page.read(shareSwitchesProvider);
        await Future<void>.delayed(Duration.zero);
        final sw = page.read(shareSwitchesProvider.notifier);
        await sw.set(ShareKind.spends, false);
        await sw.set(ShareKind.savings, false);
        await saba.spend('off_sp', _spendAmount);
        await saba.putIn('off_pi', _putInAmount);
        await sw.set(ShareKind.spends, true);
        await sw.set(ShareKind.savings, true);
        await saba.spend('on_sp', 200, title: 'Milk');
        await saba.putIn('on_pi', 300, bank: 'HDFC');
        await saba.spend('off_sp', _spendAmount + 1); // an edit
        await saba.relayTo(ancy);
      });
      final kinds = saba.relayed.map((e) => e.eventType).toList();
      expect(kinds, [
        ShareGate.settingChangedEvent,
        ShareGate.settingChangedEvent,
        ShareGate.settingChangedEvent,
        ShareGate.settingChangedEvent,
        'expense_logged',
        'saving_entry_upserted',
      ]);
      expect(
        [
          for (final r in saba.relayed.take(4)) jsonDecode(r.payloadJson),
        ],
        [
          {'kind': 'spends', 'on': false},
          {'kind': 'savings', 'on': false},
          {'kind': 'spends', 'on': true},
          {'kind': 'savings', 'on': true},
        ],
      );
      expect(await saba.unshared(), {'off_sp', 'off_pi'});
      expect(await ancy.spendIds(), {'on_sp'});
      expect(await ancy.entryIds(), {'on_pi'});
      expect(await saba.spentBy(_saba), _spendAmount + 1 + 200);
      expect(await saba.togetherSpent(), 200);
      expect(await ancy.togetherSpent(), 200);
      expect(await saba.togetherPutIn(), await ancy.togetherPutIn());
      expect(await PartnerShareStates.load(_saba), {
        ShareKind.spends: true,
        ShareKind.savings: true,
      });
      final payloads = _payloadText(saba.relayed);
      for (final s in [
        _spendTitle,
        _putInBank,
        'off_sp',
        'off_pi',
        ..._amountShapes(_spendAmount),
        ..._amountShapes(_putInAmount),
      ]) {
        expect(payloads.contains(s), isFalse, reason: s);
      }
      final bodies = _notificationsOn(
        _ancy,
        'Saba',
        saba.relayed,
      ).map((n) => n.body).join('\n');
      expect(bodies, contains('Milk'), reason: 'a shared spend notifies');
      for (final s in [_spendTitle, ..._amountShapes(_spendAmount)]) {
        expect(bodies.contains(s), isFalse, reason: s);
      }
      expectCleanLogs();
    });
  });

  group('Mood default, a Just me day, a Just you paper (files)', () {
    late P18Bucket bucket;
    late P18Phone saba;
    late P18Phone ancy;

    setUp(() async {
      bucket = P18Bucket();
      saba = await p18Phone(p18Saba, bucket);
      ancy = await p18Phone(p18Ancy, bucket);
    });

    Future<void> settle() async {
      for (var i = 0; i < 3; i++) {
        await saba.relayTo(ancy);
        await ancy.relayTo(saba);
        await saba.service.run();
        await ancy.service.run();
      }
    }

    Future<void> saveDay({
      required String date,
      required bool shared,
      String? line,
      String? good,
    }) => saba.writer.saveMoodEntry(
      LocalMoodEntry(
        id: '${p18Saba}_$date',
        homeId: p18Home,
        memberId: p18Saba,
        date: date,
        level: 4,
        fine: 70,
        feelingsJson: '["Calm"]',
        line: line,
        isShared: shared,
        createdAt: saba.now,
        updatedAt: saba.now,
      ),
      goodThings: [?good],
    );

    /// The day a new day starts with, as the add sheet reads it.
    Future<bool> newDayDefault(ProviderContainer c) async {
      c.read(shareSwitchesProvider);
      await Future<void>.delayed(Duration.zero);
      return c.read(shareSwitchesProvider).mood;
    }

    test('Mood default: off, a new day starts Just me and nothing leaves; '
        'on, it starts shared; a saved day never changes; the switch '
        'change itself is all Ancy hears', () async {
      final told = <(ShareKind, bool)>[];
      final c = ProviderContainer(
        overrides: [
          shareSettingWriterProvider.overrideWithValue(
            (k, on) async => told.add((k, on)),
          ),
        ],
      );
      addTearDown(c.dispose);
      // The add sheet starts its day from this switch.
      final sheet = File(
        'lib/v3/more/mood/v3_mood_add_sheet.dart',
      ).readAsStringSync();
      expect(sheet, contains('ref.read(shareSwitchesProvider).mood'));
      // The engine never holds a mood event back: the day decides.
      expect(ShareGate.kindOf('mood_entry_saved'), isNull);
      expect(ShareGate.kindOf('mood_entry_withdrawn'), isNull);

      await captured(() async {
        expect(await newDayDefault(c), isTrue);
        await saveDay(date: '2026-12-08', shared: true);
        await settle();
        await c.read(shareSwitchesProvider.notifier).set(ShareKind.mood, false);
        expect(await newDayDefault(c), isFalse);
        await saveDay(
          date: '2026-12-09',
          shared: await newDayDefault(c),
          line: _justMeLine,
        );
        await settle();
      });
      expect(told, [(ShareKind.mood, false)]);
      expect(saba.kinds(), ['mood_entry_saved'], reason: 'only the 8th');
      final hers = await ancy.db.select(ancy.db.localMoodEntries).get();
      expect(hers.map((e) => e.date), ['2026-12-08']);
      final mine = await saba.db.select(saba.db.localMoodEntries).get();
      expect({for (final e in mine) e.date: e.isShared}, {
        '2026-12-08': true,
        '2026-12-09': false,
      });
      expect(bucket.stored, isEmpty);
      expect(jsonEncode([for (final e in saba.sent) e.$3]), isNot(contains(_justMeLine)));
      expectCleanLogs();
    });

    test('a Just me day: Saba sees it; no event, no transfer, no object; '
        'Ancy has nothing', () async {
      await captured(() async {
        await saveDay(
          date: p18Date,
          shared: false,
          line: _justMeLine,
          good: _justMeGood,
        );
        await saba.attach('photo', p18Jpeg(3000, 3));
        await saba.service.run();
        await settle();
      });
      expect(saba.sent, isEmpty);
      expect(await saba.rows(), isEmpty);
      expect(bucket.stored, isEmpty);
      expect(bucket.uploader, isEmpty);
      final mine = await saba.db.select(saba.db.localMoodEntries).get();
      expect((mine.single.isShared, mine.single.line), (false, _justMeLine));
      expect(await ancy.db.select(ancy.db.localMoodEntries).get(), isEmpty);
      expect(await ancy.db.select(ancy.db.localGoodThings).get(), isEmpty);
      expect(await ancy.attachments(), isEmpty);
      expectCleanLogs();
    });

    test('a Just you paper: Saba sees it; no event, nothing in the bucket; '
        'Ancy has no row and would not see one', () async {
      late LocalPaper p;
      await captured(() async {
        p = await saba.repo.addPaper(
          homeId: p18Home,
          folderId: p18Folder,
          name: _paperName,
          ownerMemberId: p18Saba,
          visibility: 'justOwner',
          endsOn: '2030-01-01',
          details: const {'notes': _paperNote},
          uploads: [
            PaperUpload(
              Uint8List.fromList([
                ...utf8.encode('%PDF-1.7\n'),
                ...utf8.encode(_paperFileMark),
                ...List<int>.filled(500, 7),
              ]),
            ),
          ],
        );
        await saba.service.run();
        await settle();
      });
      expect(saba.sent, isEmpty);
      expect(bucket.stored, isEmpty);
      expect(await saba.rows(), isEmpty);
      final mine = (await saba.db.getPapers(p18Home)).single;
      expect(mine.id, p.id);
      expect(paperVisibleTo(mine, p18Saba), isTrue);
      expect(paperVisibleTo(mine, p18Ancy), isFalse);
      expect(await ancy.db.getPapers(p18Home), isEmpty);
      expect(ancy.onDisk('papers'), isEmpty);
      for (final rel in saba.onDisk('papers')) {
        expect(
          p18Contains(saba.bytesAt(rel), utf8.encode(_paperFileMark)),
          isFalse,
          reason: 'sealed at rest',
        );
      }
      expectCleanLogs();
    });
  });

  group('the ask to delete everything', () {
    test('ids only on the relay; the ask notifies with the asker\'s name '
        '(by design, PROPOSED 7) and nothing else; the answer and the '
        'cancel are silent; the ask id is in no log line', () async {
      final (saba, ancy) = await _twoPhones();
      late DeleteAsk ask;
      late DeleteAsk second;
      await captured(() async {
        ask = await DeleteAskFlow.ask(
          askerId: _saba,
          transport: saba.transport,
          store: saba.asks,
        );
        await saba.relayTo(ancy);
        final theirs = (await ancy.asks.load()).theirs!;
        expect(theirs.id, ask.id);
        await DeleteAskFlow.answerNo(theirs, ancy.transport, ancy.asks);
        await ancy.relayTo(saba);
        second = await DeleteAskFlow.ask(
          askerId: _saba,
          transport: saba.transport,
          store: saba.asks,
        );
        await DeleteAskFlow.cancel(second, saba.transport, saba.asks);
        await saba.relayTo(ancy);
      });
      final fromSaba = saba.relayed;
      final fromAncy = ancy.relayed;
      expect(fromSaba.map((e) => e.eventType).toList(), [
        DeleteAskEvents.asked,
        DeleteAskEvents.asked,
        DeleteAskEvents.cancelled,
      ]);
      expect(jsonDecode(fromSaba.first.payloadJson), {
        'ask_id': ask.id,
        'asker_id': _saba,
        'asked_at': ask.at.millisecondsSinceEpoch,
      });
      expect(jsonDecode(fromSaba.last.payloadJson), {'ask_id': second.id});
      expect(fromAncy.map((e) => e.eventType).toList(), [
        DeleteAskEvents.answered,
      ]);
      expect(jsonDecode(fromAncy.single.payloadJson), {
        'ask_id': ask.id,
        'yes': false,
      });
      expect((await ancy.asks.load()).theirs, isNull);

      // Ancy's phone: one notification per ask, the name only.
      final onAncy = _notificationsOn(_ancy, 'Saba', fromSaba);
      expect(onAncy.map((n) => n.body).toList(), [
        'Saba asked to delete everything.',
        'Saba asked to delete everything.',
      ]);
      // Saba's phone: the answer is silent.
      expect(_notificationsOn(_saba, 'Ancy', fromAncy), isEmpty);
      for (final n in onAncy) {
        expect('${n.title} ${n.body}'.contains(ask.id), isFalse);
        expect('${n.title} ${n.body}'.contains(second.id), isFalse);
      }
      expect(_relayText([...fromSaba, ...fromAncy]).contains(ask.id), isFalse);
      // Nothing was wiped.
      expect(await saba.db.select(saba.db.localHomes).get(), hasLength(1));
      expect(await ancy.db.select(ancy.db.localHomes).get(), hasLength(1));
      expectCleanLogs([ask.id, second.id]);
    });
  });

  group('logs, analytics, notifications and crash reports (source)', () {
    final logCall = RegExp(
      r'\b(debugPrint|print|developer\.log|log|debugPrintStack|logEvent|'
      r'captureException|recordError)\s*\(',
    );

    /// Every log call in lib with its next line (a wrapped argument).
    List<(String, String)> logCalls() {
      final out = <(String, String)>[];
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final l = lines[i];
          if (l.trimLeft().startsWith('//')) continue;
          if (!logCall.hasMatch(l)) continue;
          final call = l + (i + 1 < lines.length ? lines[i + 1] : '');
          out.add(('${f.path}:${i + 1}', call));
        }
      }
      return out;
    }

    test('no log line in lib interpolates a code, a link, a token, an ask '
        'id, an amount or a name', () {
      final calls = logCalls();
      expect(calls, isNotEmpty, reason: 'the scan reads lib');
      final names = RegExp(
        r'\$\{?(?:\w+\.)*(code|pairingCode|rawCode|digits|candidate|token|'
        r'fcmToken|link|url|uri|askId|ask|amount|total|balance|'
        r'displayName|partnerName|inviterName|nickname|email|phone|'
        r'title|note|line|payload|payloadJson)\b(?!\.)',
        caseSensitive: false,
      );
      final hits = [
        for (final (where, call) in calls)
          if (names.hasMatch(call)) '$where ${call.trim()}',
      ];
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    test('the Phase 20 paths log nothing at all', () {
      for (final path in [
        'lib/sync/share_gate.dart',
        'lib/v3/privacy/share_providers.dart',
        'lib/v3/privacy/v3_partner_share_note.dart',
        'lib/sync/delete_ask.dart',
        'lib/v3/more/profile/delete_ask_flow.dart',
        'lib/v3/more/profile/v3_delete_ask_pages.dart',
        'lib/sync/key_management/pairing_code_rotator.dart',
        'lib/sync/key_management/invite_link.dart',
      ]) {
        final hits = [
          for (final l in File(path).readAsLinesSync())
            if (!l.trimLeft().startsWith('//') && logCall.hasMatch(l)) l,
        ];
        expect(hits, isEmpty, reason: '$path: ${hits.join('\n')}');
      }
      for (final k in [ShareGate.settingChangedEvent, ...DeleteAskEvents.all]) {
        expect(SyncEngineImpl.loggableEventType(k), 'private');
      }
    });

    test('no analytics: no SDK, no event call in lib', () {
      final pubspec = File('pubspec.yaml').readAsStringSync().toLowerCase();
      for (final sdk in [
        'firebase_analytics',
        'mixpanel',
        'amplitude',
        'posthog',
        'segment_analytics',
        'appsflyer',
        'adjust_sdk',
      ]) {
        expect(pubspec.contains(sdk), isFalse, reason: sdk);
      }
      final hits = <String>[];
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final src = f.readAsStringSync();
        if (RegExp(r'\blogEvent\(|\btrackEvent\(|FirebaseAnalytics|Mixpanel')
            .hasMatch(src)) {
          hits.add(f.path);
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    test('no crash reporter: no SDK and no global error hook', () {
      final pubspec = File('pubspec.yaml').readAsStringSync().toLowerCase();
      for (final sdk in ['crashlytics', 'sentry', 'bugsnag', 'datadog']) {
        expect(pubspec.contains(sdk), isFalse, reason: sdk);
      }
      final hooks = <String>[];
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        if (RegExp(
          r'FlutterError\.onError\s*=|PlatformDispatcher\.instance\.onError'
          r'\s*=|runZonedGuarded\(|Isolate\.current\.addErrorListener',
        ).hasMatch(f.readAsStringSync())) {
          hooks.add(f.path);
        }
      }
      expect(hooks, isEmpty, reason: hooks.join('\n'));
    });

    test('no notification carries a code, a link or a token; the delete '
        'ask is the only Phase 20 kind that notifies', () {
      final fn = File(
        'supabase/functions/notify-partner/index.ts',
      ).readAsStringSync();
      expect(RegExp(r'pairing.?code', caseSensitive: false).hasMatch(fn), isFalse);
      expect(fn.contains('invite_links'), isFalse);
      final start = fn.indexOf('export const SILENT_SYNC_EVENTS');
      final silent = fn.substring(start, fn.indexOf(']);', start));
      for (final k in [
        ShareGate.settingChangedEvent,
        DeleteAskEvents.answered,
        DeleteAskEvents.cancelled,
      ]) {
        expect(silent, contains('"$k"'));
        expect(NotificationPipeline.unconditionallySilentEventTypes, contains(k));
      }
      expect(silent, isNot(contains('"${DeleteAskEvents.asked}"')));
      final copy = File(
        'lib/features/notifications/notification_copy.dart',
      ).readAsStringSync();
      expect(RegExp(r'pairing.?code|invite_link|token', caseSensitive: false)
          .hasMatch(copy), isFalse);
    });
  });
}
