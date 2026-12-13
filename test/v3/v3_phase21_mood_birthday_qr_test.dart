// V3.21k item 4: Mood, the birthday and the QR together, on two phones
// (`user_saba`, `user_ancy`): two real sync engines over a fake relay (the
// outbox's sealed rows handed to the other engine), the real notification
// pipeline and service over a recording sink, and the real join screen over
// the joining fakes. Every debugPrint is captured and searched: no code,
// token, birthday, name, amount or mood reaches a log, the relay or a push.
// Never the live project.
import 'dart:convert';
import 'dart:io';

import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/notification_service.dart';
import 'package:cove/features/notifications/reminder_switches.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/key_management/invite_link.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/share_gate.dart' show ShareSwitches;
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/joining/join_problem.dart';
import 'package:cove/v3/joining/v3_join_screen.dart';
import 'package:cove/v3/more/more_data.dart';
import 'package:cove/v3/more/more_writer.dart';
import 'package:cove/v3/more/mood/mood_data.dart';
import 'package:cove/v3/more/profile/birthday.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import 'joining_harness.dart';

const String _home = 'home_v321k';
const String _saba = 'user_saba';
const String _ancy = 'user_ancy';
const String _origin = 'https://cove.example.app';
const String _pastDay = '2026-12-08';
const String _moodLine = 'A slow walk by the lake';
const double _amount = 4321.75;

/// Every captured debugPrint line of the running test.
final List<String> _logs = <String>[];
DebugPrintCallback _realDebugPrint = debugPrint;

/// What must never be in a log: codes, tokens, birthdays (wire form, the
/// day with a year, the label), names, the amount, the mood.
List<String> get _secrets => [
  kJoinCode,
  kLinkCode,
  kLinkToken,
  '12-20', '01-05', '02-29', '20 Dec', '5 Jan', '29 Feb',
  '2026-12-20', '2027-01-05',
  'Saba', 'Ancy',
  '4321', '4,321', '4.3K',
  _moodLine, 'Calm', 'level=4', 'level: 4',
];

void _expectCleanLogs() {
  final text = _logs.join('\n');
  for (final s in _secrets) {
    expect(text, isNot(contains(s)), reason: 'a log carries "$s"');
  }
}

// ---------------------------------------------------------------------------
// One phone: a real sync engine over its own database and secure storage.

class _Storage extends FlutterSecureStorage {
  final Map<String, String> map = {};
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
      map.remove(key);
    } else {
      map[key] = value;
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
  }) async => map[key];

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => map.remove(key);
}

class _Sink implements LocalNotificationSink {
  final shown = <RenderedNotification>[];
  final scheduled = <({RenderedNotification n, DateTime at})>[];
  final cancelled = <({int id, String? tag})>[];
  @override
  Future<void> show(RenderedNotification notification) async =>
      shown.add(notification);
  @override
  Future<void> schedule(
    RenderedNotification notification, {
    required DateTime scheduledAt,
  }) async => scheduled.add((n: notification, at: scheduledAt));
  @override
  Future<void> cancel({required int id, String? tag}) async =>
      cancelled.add((id: id, tag: tag));
  @override
  Future<void> cancelAll() async {}
}

class _Phone {
  _Phone(this.userId);
  final String userId;
  final AppDatabase db = AppDatabase(NativeDatabase.memory());
  final SodiumCryptoService crypto = SodiumCryptoService();
  final _Storage storage = _Storage();
  late final EventStoreImpl events = EventStoreImpl(db: db, cryptoService: crypto);
  late final HomeKeyStore keys = HomeKeyStore(storage: _Storage());
  late final LocalStateStoreImpl store = LocalStateStoreImpl(db, storage: storage);
  late final SyncEngineImpl engine = SyncEngineImpl(
    eventStore: events,
    localStateStore: store,
    encryptionService: crypto,
    keyStore: keys,
    getCurrentUserId: () => userId,
    getActiveHomeId: () => _home,
    loadShareSwitches: () async => const ShareSwitches(),
  );
  DateTime now = DateTime.utc(2026, 12, 13, 9);
  late final MoreWriter writer = MoreWriter(
    db: db,
    dispatch: engine.dispatchLocalEvent,
    now: () => now,
  );
  final _Sink sink = _Sink();
  late final NotificationService notifications = NotificationService(
    appDatabase: db,
    notificationSink: sink,
  );
  final Set<String> _relayed = <String>{};

  /// The rows the relay holds from this phone (sealed), in order.
  final List<Map<String, dynamic>> onRelay = [];

  Future<List<LocalOutboxEvent>> outbox() async {
    final rows = await db
        .customSelect(
          'SELECT * FROM local_outbox_events ORDER BY rowid',
          readsFrom: {db.localOutboxEvents},
        )
        .get();
    return [for (final r in rows) db.localOutboxEvents.map(r.data)];
  }

  /// The fake relay: what is new in the outbox, sealed, handed to [to]. The
  /// push the server would send is the row's type and ids only; [to]'s
  /// pipeline gets it as a data message.
  Future<void> relayTo(_Phone to) async {
    for (final r in await outbox()) {
      if (!_relayed.add(r.id)) continue;
      await events.markEventUploaded(r.id);
      final row = {
        'id': r.id,
        'home_id': r.homeId,
        'actor_id': r.actorId,
        'event_type': r.eventType,
        'encrypted_payload': r.encryptedPayload,
        'created_at': DateTime.utc(2026, 12, 13, 9).toIso8601String(),
      };
      onRelay.add(row);
      await to.engine.handleInboundEvent(row, isLiveEvent: false);
      await to.pipeline.handleDataMessage({
        'home_id': r.homeId,
        'event_id': r.id,
        'event_type': r.eventType,
      });
    }
  }

  late final NotificationPipeline pipeline = NotificationPipeline(
    sink: sink,
    database: db,
    decryptEvent: ({
      required String homeId,
      required String eventId,
      required String eventType,
      required Map<String, dynamic> data,
    }) => throw StateError('a silent event is never opened'),
  );

  Future<LocalMoodEntry?> mood(String member, String day) =>
      (db.select(db.localMoodEntries)
            ..where((t) => t.id.equals(moodEntryId(member, day))))
          .getSingleOrNull();

  Future<DateTime?> partnerBirthday() =>
      PartnerBirthdayStore(storage).read(_home);

  /// What the reminder sync does on this phone when the app opens.
  Future<({DateTime at, DateTime day})?> syncReminder(String partnerName) async =>
      notifications.syncPartnerBirthdayReminder(
        name: partnerName,
        birthday: await partnerBirthday(),
        homeId: _home,
        now: DateTime(2026, 12, 13, 10),
      );
}

Future<(_Phone, _Phone)> _two() async {
  final saba = _Phone(_saba);
  final ancy = _Phone(_ancy);
  final key = Uint8List.fromList(List<int>.generate(32, (i) => i * 7 % 256));
  for (final p in [saba, ancy]) {
    await p.keys.saveKey(_home, key);
    await p.db
        .into(p.db.localHomes)
        .insert(
          LocalHomesCompanion.insert(
            id: _home,
            name: 'Cove',
            createdAt: DateTime.utc(2026, 11, 1),
            createdBy: _saba,
          ),
        );
  }
  addTearDown(() async {
    await saba.db.close();
    await ancy.db.close();
  });
  return (saba, ancy);
}

/// Nothing the relay holds reads as plain text: no name, birthday, mood or
/// amount outside the sealed payload, and the sealed payload carries none.
void _expectSealed(_Phone p) {
  expect(p.onRelay, isNotEmpty);
  final text = jsonEncode(p.onRelay);
  for (final s in _secrets) {
    expect(text, isNot(contains(s)), reason: 'the relay holds "$s"');
  }
}

LocalMoodEntry _entry(String member, String day, {required bool shared}) =>
    LocalMoodEntry(
      id: moodEntryId(member, day),
      homeId: _home,
      memberId: member,
      date: day,
      level: 4,
      fine: 70,
      feelingsJson: '["Calm"]',
      line: _moodLine,
      isShared: shared,
      createdAt: DateTime.utc(2026, 12, 13, 9),
      updatedAt: DateTime.utc(2026, 12, 13, 9),
    );

Map<String, dynamic> _spend(String id) => {
  'id': id,
  'home_id': _home,
  'title': 'Groceries for Saba',
  'amount': _amount,
  'currency': 'INR',
  'paid_by': _saba,
  'split_ratio': 0.5,
  'expense_date': DateTime.utc(2026, 12, 8).toIso8601String(),
  'category': 'Groceries',
  'is_transfer': false,
};

class _Auth extends AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() =>
      const AsyncValue.data(CoveUser(id: _saba, email: 'x@y.z'));
}

Future<void> _pumpJoin(WidgetTester t, String scanned, JoinScript script) async {
  await loadV3GoldenAssets(t);
  t.view
    ..physicalSize = const Size(393, 852)
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: joiningOverrides(script),
      child: MaterialApp(
        theme: buildV3GoldenTheme(),
        home: V3JoinScreen(debugScanned: scanned),
      ),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    JoinTryLimit.instance.resetForTest();
    _logs.clear();
    _realDebugPrint = debugPrint;
    debugPrint = (String? m, {int? wrapWidth}) => _logs.add(m ?? '');
    addTearDown(() => debugPrint = _realDebugPrint);
  });

  group('a past-day mood on two phones', () {
    test('Saba saves 8 Dec (shared) after the day: it reaches Ancy on that '
        'day, today is untouched, no notification on either phone, and '
        'the relay and the logs carry no mood', () async {
      final (saba, ancy) = await _two();
      await saba.writer.saveMoodEntry(
        _entry(_saba, _pastDay, shared: true),
        goodThings: const ['Tea'],
      );
      // A spend in the same round, so an amount is in play.
      await saba.engine.dispatchLocalEvent(
        eventType: 'expense_logged',
        payload: _spend('spend_v321k'),
      );
      await saba.relayTo(ancy);

      final hers = (await ancy.mood(_saba, _pastDay))!;
      expect((hers.date, hers.level, hers.isShared), (_pastDay, 4, true));
      expect(await ancy.mood(_saba, '2026-12-13'), isNull);
      // A backfilled day sends no notification (PROPOSED 7): the type is
      // silent on the phone and on the server.
      expect(
        (await saba.outbox()).map((r) => r.eventType),
        contains(MoreEventTypes.moodEntrySaved),
      );
      expect(
        NotificationPipeline.unconditionallySilentEventTypes,
        contains(MoreEventTypes.moodEntrySaved),
      );
      final fn = File(
        'supabase/functions/notify-partner/index.ts',
      ).readAsStringSync();
      final silent = fn.indexOf('Mood and Documents never push');
      expect(silent, greaterThan(0));
      expect(fn.indexOf('"mood_entry_saved"', silent), greaterThan(silent));
      expect(ancy.sink.shown.where((n) => n.module.name == 'mood'), isEmpty);
      expect(
        ancy.sink.shown.map((n) => '${n.title} ${n.body}').join(' '),
        isNot(contains(_moodLine)),
      );

      _expectSealed(saba);
      // The engines did log (so the capture works), and nothing secret.
      expect(_logs, isNotEmpty);
      _expectCleanLogs();
    });

    test('Just me on a past day stays on this phone: nothing on the relay',
        () async {
      final (saba, ancy) = await _two();
      await saba.writer.saveMoodEntry(_entry(_saba, '2026-12-01', shared: false));
      await saba.relayTo(ancy);
      expect(await saba.mood(_saba, '2026-12-01'), isNotNull);
      expect(await ancy.mood(_saba, '2026-12-01'), isNull);
      expect(saba.onRelay, isEmpty);
      expect(ancy.sink.shown, isEmpty);
      _expectCleanLogs();
    });

    test('a shared past day turned Just me is withdrawn from the other '
        'phone; still no notification', () async {
      final (saba, ancy) = await _two();
      await saba.writer.saveMoodEntry(_entry(_saba, _pastDay, shared: true));
      await saba.relayTo(ancy);
      expect(await ancy.mood(_saba, _pastDay), isNotNull);
      await saba.writer.saveMoodEntry(_entry(_saba, _pastDay, shared: false));
      await saba.relayTo(ancy);
      expect(await ancy.mood(_saba, _pastDay), isNull);
      expect(
        NotificationPipeline.unconditionallySilentEventTypes,
        contains('mood_entry_withdrawn'),
      );
      expect(ancy.sink.shown, isEmpty);
      _expectSealed(saba);
      _expectCleanLogs();
    });
  });

  group('the birthday: set, changed, cleared; the reminder follows', () {
    test('Edit profile Save sends it sealed; Ancy\'s phone keeps it and '
        'schedules the reminder a week before at 9:00; a change moves it; '
        'a clear cancels it; no birthday or name in a log or on the relay',
        () async {
      final (saba, ancy) = await _two();
      // What Save on Edit profile emits on Saba's phone.
      final emitted = <Map<String, dynamic>>[];
      final c = ProviderContainer(
        overrides: [
          authProvider.overrideWith(_Auth.new),
          supabaseClientProvider.overrideWithValue(null),
          coveEmitActionProvider.overrideWithValue(({
            required String eventType,
            required Map<String, dynamic> payload,
            String? targetHomeId,
          }) async {
            if (eventType == 'member_profile_updated') emitted.add(payload);
          }),
        ],
      );
      addTearDown(c.dispose);
      c.read(activeHomeIdProvider.notifier).setActiveHome(_home);
      final profile = c.read(userProfileProvider.notifier);

      Future<void> save(DateTime? day) async {
        await V3ProfileBirthday.write(_saba, day);
        await profile.saveProfile(displayName: 'Saba', useInitials: true);
        await saba.engine.dispatchLocalEvent(
          eventType: 'member_profile_updated',
          payload: emitted.last,
        );
        await saba.relayTo(ancy);
      }

      // Set: 20 Dec.
      await save(DateTime(2000, 12, 20));
      expect(emitted.last[kBirthdayPayloadKey], '12-20');
      expect(await ancy.partnerBirthday(), DateTime(2000, 12, 20));
      // A birthday inside the week waits for next year.
      final first = await ancy.syncReminder('Saba');
      expect(first?.at, DateTime(2027, 12, 13, 9));
      expect(ancy.sink.scheduled, hasLength(1));
      final s = ancy.sink.scheduled.single;
      expect(s.n.id, NotificationService.partnerBirthdayId);
      expect(s.n.tag, NotificationService.partnerBirthdayTag);
      expect(s.n.body, isEmpty);
      expect(s.n.tapPayload.eventType, ReminderSwitches.birthdayEvent);
      // The tap target: the day only, never the wire form.
      expect(s.n.tapPayload.payload?.keys, ['day']);

      // Changed: 5 Jan, rescheduled under the same id.
      await save(DateTime(2000, 1, 5));
      expect(await ancy.partnerBirthday(), DateTime(2000, 1, 5));
      final second = await ancy.syncReminder('Saba');
      expect(second?.at, DateTime(2026, 12, 29, 9));
      expect(ancy.sink.scheduled, hasLength(2));
      expect(ancy.sink.scheduled.last.n.id, s.n.id);
      expect(ancy.sink.scheduled.last.n.tapPayload.payload?['day'], '2027-01-05');

      // Cleared: the store forgets it, the reminder is cancelled.
      await save(null);
      expect(emitted.last.containsKey(kBirthdayPayloadKey), isTrue);
      expect(emitted.last[kBirthdayPayloadKey], isNull);
      expect(await ancy.partnerBirthday(), isNull);
      expect(await ancy.syncReminder('Saba'), isNull);
      expect(ancy.sink.scheduled, hasLength(2));
      expect(
        ancy.sink.cancelled.map((x) => x.id),
        contains(NotificationService.partnerBirthdayId),
      );
      expect(await partnerBirthdayReminderOn(), isFalse);

      // The profile event never notifies; nothing was shown on either phone.
      expect(
        NotificationPipeline.unconditionallySilentEventTypes,
        contains('member_profile_updated'),
      );
      expect(ancy.sink.shown, isEmpty);
      expect(saba.sink.shown, isEmpty);
      expect(saba.sink.scheduled, isEmpty);
      // The server's push never reads the birthday.
      expect(
        File('supabase/functions/notify-partner/index.ts').readAsStringSync(),
        isNot(contains('birthday')),
      );
      _expectSealed(saba);
      _expectCleanLogs();
    });

    test('29 Feb travels and reminds on 21 Feb in a year without one',
        () async {
      final (saba, ancy) = await _two();
      await saba.engine.dispatchLocalEvent(
        eventType: 'member_profile_updated',
        payload: {
          'display_name': 'Saba',
          'avatar_url': null,
          'use_initials': true,
          'user_id': _saba,
          kBirthdayPayloadKey: encodeBirthday(DateTime(2000, 2, 29)),
        },
      );
      await saba.relayTo(ancy);
      expect(await ancy.partnerBirthday(), DateTime(2000, 2, 29));
      expect((await ancy.syncReminder('Saba'))?.at, DateTime(2027, 2, 21, 9));
      _expectSealed(saba);
      _expectCleanLogs();
    });
  });

  group('a QR scanned in each form', () {
    final forms = <String, (String, List<String>)>{
      'the six digits (no web address set)': (
        InviteQr.payloadFor(kJoinCode, origin: ''),
        ['preview:$kJoinCode'],
      ),
      'the link any camera opens (<origin>/join#c=<code>)': (
        InviteQr.payloadFor(kJoinCode, origin: _origin),
        ['preview:$kJoinCode'],
      ),
      'Open in Cove (cove://join#c=<code>)': (
        InviteQr.appLinkFor(kJoinCode),
        ['preview:$kJoinCode'],
      ),
      'the 7-day link (cove://join#<token>)': (
        'cove://join#$kLinkToken',
        ['previewLink'],
      ),
      'the 7-day link on the web (<origin>/join#<token>)': (
        '$_origin/join#$kLinkToken',
        ['previewLink'],
      ),
    };
    for (final MapEntry(key: name, value: (scanned, calls)) in forms.entries) {
      testWidgets('$name: read, previewed, nothing logged', (t) async {
        final script = JoinScript();
        await _pumpJoin(t, scanned, script);
        expect(script.calls, calls);
        expect(find.text('Join Saba on Cove'), findsWidgets);
        if (calls.single.startsWith('preview:')) {
          await t.tap(find.byKey(V3JoinScreen.joinKey));
          await t.pump();
          expect(script.calls.last, 'joinCode:$kJoinCode');
        }
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 1));
        // A widget test must hand debugPrint back before it ends.
        debugPrint = _realDebugPrint;
        _expectCleanLogs();
      });
    }

    test('the link form keeps the code out of what a web server sees', () {
      final uri = Uri.parse(InviteQr.payloadFor(kJoinCode, origin: _origin));
      expect(uri.removeFragment().toString(), '$_origin/join');
      expect(uri.query, isEmpty);
      expect(InviteQr.codeFrom(uri), kJoinCode);
    });
  });

  group('no analytics, no crash reports, no log of a secret', () {
    test('the app has no analytics or crash-report SDK and no error hook '
        'that sends anything', () {
      final pubspec = File('pubspec.yaml').readAsStringSync().toLowerCase();
      for (final sdk in [
        'firebase_analytics',
        'firebase_crashlytics',
        'sentry',
        'mixpanel',
        'amplitude',
        'posthog',
        'segment_analytics',
        'datadog',
        'bugsnag',
      ]) {
        expect(pubspec, isNot(contains(sdk)), reason: sdk);
      }
      final hooks = <String>[];
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final src = f.readAsStringSync();
        if (src.contains('FlutterError.onError') ||
            src.contains('PlatformDispatcher.instance.onError') ||
            src.contains('dart:developer')) {
          hooks.add(f.path);
        }
      }
      expect(hooks, isEmpty);
    });

    test('the Phase 21 files never print a code, token, birthday, name, '
        'amount or mood', () {
      final files = [
        'lib/v3/more/profile/birthday.dart',
        'lib/v3/more/profile/birthday_reminder_sync.dart',
        'lib/sync/key_management/invite_link.dart',
        'lib/v3/joining/v3_join_screen.dart',
        'lib/v3/joining/v3_invite_screen.dart',
        'lib/v3/joining/invite_link_inbox.dart',
        'lib/v3/joining/v3_invite_link_screens.dart',
        'lib/v3/more/mood/mood_day_pick.dart',
        'lib/v3/more/mood/v3_mood_add_sheet.dart',
        'lib/v3/more/mood/v3_mood_page.dart',
        'lib/v3/spends/spend_in_view.dart',
      ];
      for (final path in files) {
        final src = File(path).readAsStringSync();
        expect(
          RegExp(r'(debugPrint|[^.\w]print)\(').hasMatch(src),
          isFalse,
          reason: path,
        );
      }
      // The birthday's lines in the service log nothing at all.
      final service = File(
        'lib/features/notifications/notification_service.dart',
      ).readAsStringSync();
      final start = service.indexOf('Future<({DateTime at, DateTime day})?> '
          'syncPartnerBirthdayReminder');
      final end = service.indexOf('_cancelPartnerBirthdayIfScheduled() async');
      expect(start, greaterThan(0));
      expect(end, greaterThan(start));
      expect(service.substring(start, end), isNot(contains('debugPrint')));
    });
  });
}
