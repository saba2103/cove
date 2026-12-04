// V3.10d: the Home photo belongs to the home. Two phones with the real sync
// engine, encryption and appliers; the relay is the outbox rows handed over.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cove/core/storage/app_file_stores.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/backup/backup_files.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/profile/delete_data_dialog.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/documents/paper_crypto.dart';
import 'package:cove/v3/home/home_photo_image.dart';
import 'package:cove/v3/home/home_photo_store.dart';
import 'package:cove/v3/home/v3_home_photo_controller.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_backup_remote.dart';

const String _home = 'home_photo';

class _Keys extends HomeKeyStore {
  final Map<String, Uint8List> _k = <String, Uint8List>{};
  @override
  Future<void> saveKey(String homeId, Uint8List key) async => _k[homeId] = key;
  @override
  Future<Uint8List?> getKey(String homeId) async => _k[homeId];
  @override
  Future<List<String>> getAllHomeIds() async => _k.keys.toList();
}

class _Auth extends AuthNotifier {
  final CoveUser _user;
  _Auth(this._user);
  @override
  AsyncValue<CoveUser?> build() => AsyncValue.data(_user);
}

class _HomeId extends ActiveHomeNotifier {
  @override
  String? build() => _home;
}

final Uint8List _homeKey = Uint8List.fromList(List<int>.generate(32, (i) => 200 - i));

/// A phone: its own database, folder, engine and Home photo notifier.
class _Phone {
  final String userId;
  final AppDatabase db;
  final Directory docs;
  final _Keys keys;
  final SyncEngineImpl engine;
  final ProviderContainer container;
  final Set<String> delivered = <String>{};

  _Phone._(this.userId, this.db, this.docs, this.keys, this.engine, this.container);

  Directory get privateRoot => Directory('${docs.path}/cove_private');

  static Future<_Phone> start(String userId, {bool knowsPhotos = true}) async {
    final db = AppDatabase(NativeDatabase.memory());
    final docs = await Directory.systemTemp.createTemp('cove_photo_$userId');
    final keys = _Keys();
    await keys.saveKey(_home, _homeKey);
    final crypto = SodiumCryptoService();
    final eventStore = EventStoreImpl(db: db, cryptoService: crypto);
    final photos = HomePhotoStore(
      keyStore: keys,
      root: () async => Directory('${docs.path}/cove_private'),
    );
    // A v21 phone has no case for the new kinds: no photo store.
    final stateStore = LocalStateStoreImpl(db, homePhotoStore: knowsPhotos ? photos : null);
    final engine = SyncEngineImpl(
      eventStore: eventStore,
      localStateStore: stateStore,
      encryptionService: crypto,
      keyStore: keys,
      getCurrentUserId: () => userId,
      getActiveHomeId: () => _home,
    );
    final container = ProviderContainer(overrides: <Override>[
      appDatabaseProvider.overrideWithValue(db),
      homeKeyStoreProvider.overrideWithValue(keys),
      sodiumCryptoServiceProvider.overrideWithValue(crypto),
      eventStoreProvider.overrideWithValue(eventStore),
      localStateStoreProvider.overrideWithValue(stateStore),
      syncEngineProvider.overrideWithValue(engine),
      activeHomeIdProvider.overrideWith(_HomeId.new),
      authProvider.overrideWith(
        () => _Auth(CoveUser(id: userId, email: '$userId@cove.app', displayName: userId)),
      ),
      v3PhotoDocumentsDirProvider.overrideWithValue(() async => docs),
    ]);
    // Keep the notifier alive, as Home does.
    container.listen(v3HomePhotoProvider, (_, _) {});
    final phone = _Phone._(userId, db, docs, keys, engine, container);
    addTearDown(() async {
      container.dispose();
      await db.close();
      if (await docs.exists()) await docs.delete(recursive: true);
    });
    return phone;
  }

  V3HomePhotoNotifier get notifier => container.read(v3HomePhotoProvider.notifier);

  /// What Home shows once pending file work is done.
  Future<Uint8List?> shown() async {
    await _settle();
    return container.read(v3HomePhotoProvider).memoryBytes;
  }

  Future<List<String>> photoFiles() async {
    final dir = Directory('${privateRoot.path}/home/$_home');
    if (!await dir.exists()) return const [];
    return [
      for (final f in dir.listSync().whereType<File>())
        if (f.uri.pathSegments.last.startsWith('photo_')) f.path,
    ];
  }

  Future<List<LocalOutboxEvent>> outbox() async {
    final rows = await db.select(db.localOutboxEvents).get();
    rows.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return rows;
  }
}

Future<void> _settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

Map<String, dynamic> _relayRow(LocalOutboxEvent e) => <String, dynamic>{
      'id': e.id,
      'home_id': e.homeId,
      'actor_id': e.actorId,
      'event_type': e.eventType,
      'encrypted_payload': e.encryptedPayload,
      'created_at': e.createdAt.toUtc().toIso8601String(),
    };

/// Hands every outbox row [from] has not sent yet to [to], optionally in
/// another order or with some held back. Returns how many went.
Future<int> _deliver(
  _Phone from,
  _Phone to, {
  List<LocalOutboxEvent> Function(List<LocalOutboxEvent>)? arrange,
}) async {
  var rows = (await from.outbox()).where((e) => !from.delivered.contains(e.id)).toList();
  if (arrange != null) rows = arrange(rows);
  for (final e in rows) {
    from.delivered.add(e.id);
    await to.engine.handleInboundEvent(_relayRow(e), isLiveEvent: true);
  }
  await _settle();
  return rows.length;
}

/// A real, shrunk JPEG; [noisy] makes it big enough to need several parts.
Uint8List _jpeg(int seed, {bool noisy = false, int w = 1600, int h = 1200}) {
  final im = img.Image(width: w, height: h);
  var x = seed * 7919;
  for (final p in im) {
    if (noisy) {
      x = (x * 1103515245 + 12345) & 0x7fffffff;
      p
        ..r = x & 0xff
        ..g = (x >> 8) & 0xff
        ..b = (x >> 16) & 0xff;
    } else {
      p
        ..r = (p.x + seed * 40) % 256
        ..g = (p.y + seed * 20) % 256
        ..b = (seed * 60) % 256;
    }
  }
  return shrinkHomePhotoSync(img.encodeJpg(im, quality: 90))!;
}

bool _contains(List<int> hay, List<int> needle) {
  outer:
  for (var i = 0; i + needle.length <= hay.length; i++) {
    for (var j = 0; j < needle.length; j++) {
      if (hay[i + j] != needle[j]) continue outer;
    }
    return true;
  }
  return false;
}

Future<T> _at<T>(int ms, Future<T> Function() body) =>
    withClock(Clock.fixed(DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true)), body);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    V3HomePhotoNotifier.resetTestState();
  });

  group('V3.10d the Home photo travels between the phones', () {
    test('set on A shows on B, sealed at rest on both', () async {
      final a = await _Phone.start('user_saba');
      final b = await _Phone.start('user_ancy');
      final photo = _jpeg(1);

      await a.notifier.savePhotoBytes(photo);
      expect(await a.shown(), photo);
      expect(await b.shown(), isNull, reason: 'B shows what it showed until it has it');

      final sentParts = (await a.outbox()).length;
      expect(sentParts, greaterThanOrEqualTo(1));
      expect(await _deliver(a, b), sentParts);
      expect(await b.shown(), photo);
      for (final p in [a, b]) {
        final files = await p.photoFiles();
        expect(files, hasLength(1));
        final onDisk = await File(files.single).readAsBytes();
        expect(PaperCrypto.isSealed(onDisk), isTrue);
        expect(_contains(onDisk, photo.sublist(0, 32)), isFalse);
      }
      // No activity line for the photo.
      expect(await b.db.select(b.db.localActivityEvents).get(), isEmpty);
    });

    test('change replaces the old file; remove removes it on both phones', () async {
      final a = await _Phone.start('user_saba');
      final b = await _Phone.start('user_ancy');
      final first = _jpeg(1);
      final second = _jpeg(2);

      await _at(1000, () => a.notifier.savePhotoBytes(first));
      await _deliver(a, b);
      await _at(2000, () => a.notifier.savePhotoBytes(second));
      await _deliver(a, b);
      expect(await b.shown(), second);
      expect(await b.photoFiles(), hasLength(1));

      // B removes it this time.
      await _at(3000, () => b.notifier.removePhoto());
      expect(await b.shown(), isNull);
      await _deliver(b, a);
      expect(await a.shown(), isNull);
      expect(await a.photoFiles(), isEmpty);
      expect(await b.photoFiles(), isEmpty);
      final removed = (await b.outbox()).last;
      expect(removed.eventType, HomePhotoEventTypes.removed);
      expect(jsonDecode(removed.payloadJson), isNot(contains('data')));
    });

    test('two changes at once: the later updatedAt wins on both phones', () async {
      final a = await _Phone.start('user_saba');
      final b = await _Phone.start('user_ancy');
      final fromA = _jpeg(1);
      final fromB = _jpeg(2);

      await _at(5000, () => a.notifier.savePhotoBytes(fromA));
      await _at(6000, () => b.notifier.savePhotoBytes(fromB));
      // Both cross on the relay.
      await _deliver(a, b);
      await _deliver(b, a);

      expect(await a.shown(), fromB);
      expect(await b.shown(), fromB);
      expect(await a.photoFiles(), hasLength(1));
    });

    test('changes made here in the same millisecond still apply in order', () async {
      final a = await _Phone.start('user_saba');
      final b = await _Phone.start('user_ancy');
      final second = _jpeg(2);
      await _at(4000, () async {
        await a.notifier.savePhotoBytes(_jpeg(1));
        await a.notifier.removePhoto();
        await a.notifier.savePhotoBytes(second);
      });
      expect(await a.shown(), second);
      await _deliver(a, b);
      expect(await b.shown(), second);
      await _at(4000, () => a.notifier.removePhoto());
      await _deliver(a, b);
      expect(await a.photoFiles(), isEmpty);
      expect(await b.shown(), isNull);
    });

    test('a stale event is ignored, whether a photo or a removal', () async {
      final a = await _Phone.start('user_saba');
      final b = await _Phone.start('user_ancy');
      final newer = _jpeg(2);

      await _at(1000, () => a.notifier.savePhotoBytes(_jpeg(1)));
      await _at(1500, () => a.notifier.removePhoto());
      await _at(9000, () => b.notifier.savePhotoBytes(newer));
      await _deliver(a, b); // An older set and an older removal.
      expect(await b.shown(), newer);
      expect(await b.photoFiles(), hasLength(1));

      // The same event twice changes nothing.
      final again = (await a.outbox()).first;
      await b.engine.handleInboundEvent(_relayRow(again));
      expect(await b.shown(), newer);
    });

    test('a v21 phone ignores both kinds: no crash, no file, no activity, '
        'and no notification anywhere', () async {
      final a = await _Phone.start('user_saba');
      final old = await _Phone.start('user_ancy', knowsPhotos: false);

      await _at(1000, () => a.notifier.savePhotoBytes(_jpeg(1)));
      await _at(2000, () => a.notifier.removePhoto());
      final sent = (await a.outbox()).length;
      expect(await _deliver(a, old), sent);

      expect(await old.photoFiles(), isEmpty);
      expect(Directory('${old.privateRoot.path}/home').existsSync(), isFalse);
      expect(await old.db.select(old.db.localActivityEvents).get(), isEmpty);
      // Recorded as seen, like any kind a phone does not know.
      expect(await old.db.select(old.db.localAppliedEvents).get(), hasLength(sent));

      for (final t in HomePhotoEventTypes.all) {
        expect(NotificationPipeline.unconditionallySilentEventTypes, contains(t));
      }
      final ts = File('supabase/functions/notify-partner/index.ts').readAsStringSync();
      final start = ts.indexOf('export const SILENT_SYNC_EVENTS');
      final silent = ts.substring(start, ts.indexOf(']);', start));
      for (final t in HomePhotoEventTypes.all) {
        expect(silent, contains('"$t"'));
        expect(ts.contains('case "$t"'), isFalse);
      }
    });
  });

  group('V3.10d numbered parts', () {
    test('a big photo goes in parts, each far under the 256 KB broadcast '
        'limit; a part-received photo is never shown', () async {
      final a = await _Phone.start('user_saba');
      final b = await _Phone.start('user_ancy');
      final big = _jpeg(3, noisy: true, w: 700, h: 700);
      expect(big.length, greaterThan(HomePhotoStore.partBytes * 2));

      await a.notifier.savePhotoBytes(big);
      final rows = await a.outbox();
      expect(rows.length, greaterThan(2));
      for (final r in rows) {
        expect(r.eventType, HomePhotoEventTypes.set);
        expect(utf8.encode(r.encryptedPayload).length, lessThan(120 * 1024));
      }

      // Arrive backwards; hold the last one back.
      final reversed = rows.reversed.toList();
      for (final r in reversed.take(reversed.length - 1)) {
        a.delivered.add(r.id);
        await b.engine.handleInboundEvent(_relayRow(r));
        expect(await b.shown(), isNull);
        expect(await b.photoFiles(), isEmpty);
      }
      await _deliver(a, b);
      expect(await b.shown(), big);
    });

    test('a damaged part never shows', () async {
      final a = await _Phone.start('user_saba');
      final b = await _Phone.start('user_ancy');
      final sealed = (await a.container
          .read(v3HomePhotoStoreProvider)
          .saveLocal(_home, _jpeg(3, noisy: true, w: 700, h: 700)))!;
      final parts = HomePhotoStore.setPayloads(sealed.$1, sealed.$2);
      expect(parts.length, greaterThan(1));
      final bad = Map<String, dynamic>.from(parts.first);
      final bytes = base64Decode(bad['data'] as String)..[40] ^= 0xff;
      bad['data'] = base64Encode(bytes);
      final store = b.container.read(v3HomePhotoStoreProvider);
      for (final p in [bad, ...parts.skip(1)]) {
        expect(
          await store.applyInbound(homeId: _home, eventType: HomePhotoEventTypes.set, payload: p),
          isFalse,
        );
      }
      expect(await b.shown(), isNull);
      expect(await b.photoFiles(), isEmpty);
    });
  });

  group('V3.10d what leaves the phone', () {
    test('metadata is stripped: a photo with EXIF location comes out with none, '
        'upright and at most 1,000 px', () {
      final im = img.Image(width: 3000, height: 2000);
      for (final p in im) {
        p
          ..r = p.x % 256
          ..g = p.y % 256
          ..b = 90;
      }
      im.exif.gpsIfd['GPSLatitudeRef'] = img.IfdValueAscii('N');
      im.exif.gpsIfd['GPSLatitude'] = img.IfdValueRational(1297, 100);
      im.exif.imageIfd['Make'] = img.IfdValueAscii('PhoneMaker');
      im.exif.imageIfd['DateTime'] = img.IfdValueAscii('2026:12:04 10:11:12');
      im.exif.imageIfd['Orientation'] = img.IfdValueShort(6); // Turned 90°.
      final withExif = img.encodeJpg(im, quality: 90);
      expect(_contains(withExif, ascii.encode('Exif')), isTrue);
      expect(img.decodeJpg(withExif)!.exif.gpsIfd.isEmpty, isFalse);

      final out = shrinkHomePhotoSync(withExif)!;
      expect(_contains(out, ascii.encode('Exif')), isFalse);
      expect(_contains(out, ascii.encode('PhoneMaker')), isFalse);
      expect(_contains(out, ascii.encode('2026:12:04')), isFalse);
      final back = img.decodeJpg(out)!;
      expect(back.exif.isEmpty, isTrue);
      expect(back.exif.gpsIfd.isEmpty, isTrue);
      // Upright: the 3000 x 2000 photo marked "turned" comes out portrait.
      expect(back.width, 667);
      expect(back.height, kHomePhotoLongestSide);
    });

    test('encrypted on the wire: neither the relay row nor the stored outbox '
        'body holds the JPEG', () async {
      final a = await _Phone.start('user_saba');
      final photo = _jpeg(4);
      await a.notifier.savePhotoBytes(photo);
      final rows = await a.outbox();
      expect(rows, isNotEmpty);
      final head = photo.sublist(0, 48);
      final headB64 = base64Encode(head);
      for (final r in rows) {
        final relay = _relayRow(r)['encrypted_payload'] as String;
        expect(relay.contains(headB64), isFalse);
        expect(relay.contains('/9j/'), isFalse, reason: 'base64 of FF D8 FF');
        final c = base64Decode((jsonDecode(relay) as Map)['c'] as String);
        expect(_contains(c, const [0xFF, 0xD8, 0xFF]), isFalse);
        expect(_contains(c, head), isFalse);
        // The stored body carries the sealed part only.
        final body = jsonDecode(r.payloadJson) as Map<String, dynamic>;
        final part = base64Decode(body['data'] as String);
        if (body['part'] == 0) expect(PaperCrypto.isSealed(part), isTrue);
        expect(_contains(part, head), isFalse);
        expect(r.payloadJson.contains(headB64), isFalse);
        expect(body.keys.toSet(),
            {'photo_id', 'updated_at', 'part', 'parts', 'data', 'actor_name'});
      }
    });
  });

  group('V3.10d this phone only', () {
    test('Delete everything wipes the photo here and asks nothing of the other '
        'phone', () async {
      final a = await _Phone.start('user_saba');
      final b = await _Phone.start('user_ancy');
      final photo = _jpeg(5);
      await a.notifier.savePhotoBytes(photo);
      await _deliver(a, b);

      await wipeThisPhoneData(
        a.db,
        () async => a.privateRoot,
        roots: () async => {AppFileRoot.documents: a.docs},
      );
      expect(await a.photoFiles(), isEmpty);
      expect(a.privateRoot.existsSync() ? a.privateRoot.listSync() : const [], isEmpty);
      expect(await _deliver(a, b), 0, reason: 'nothing sent');
      expect(await b.shown(), photo);
    });

    test('backup carries the sealed photo; restore brings it back on a new phone',
        () async {
      final a = await _Phone.start('user_saba');
      final photo = _jpeg(6);
      await a.notifier.savePhotoBytes(photo);

      final files = BackupFiles(db: a.db, keyStore: a.keys, filesRoot: () async => a.privateRoot);
      final list = await files.index();
      final entry = list.singleWhere((e) => e.path.startsWith('home/'));
      expect(entry.form, BackupFileForm.raw);
      final remote = FakeBackupRemote();
      await files.upload(remote, list);
      for (final c in remote.fileCopies.values) {
        expect(PaperCrypto.isSealed(c.$2), isTrue);
        expect(_contains(c.$2, photo.sublist(0, 32)), isFalse);
      }

      final fresh = await _Phone.start('user_saba_new');
      final back = await BackupFiles(
        db: fresh.db,
        keyStore: fresh.keys,
        filesRoot: () async => fresh.privateRoot,
      ).restore(remote, list);
      expect(back.missing, isEmpty);
      fresh.container.invalidate(v3HomePhotoProvider);
      fresh.container.read(v3HomePhotoProvider);
      expect(await fresh.shown(), photo);
    });

    test('a photo set before V3.10d is sealed in place, shows as before, is not '
        'sent, and any shared change wins over it', () async {
      final a = await _Phone.start('user_saba');
      final b = await _Phone.start('user_ancy');
      final old = _jpeg(7);
      final legacy = File('${b.docs.path}/v3_home_photos/home_photo_${_home}_1.jpg');
      await legacy.create(recursive: true);
      await legacy.writeAsBytes(old);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(V3HomePhotoNotifier.prefKeyFor(_home), legacy.path);

      b.container.invalidate(v3HomePhotoProvider);
      b.container.read(v3HomePhotoProvider);
      expect(await b.shown(), old);
      expect(legacy.existsSync(), isFalse);
      expect(PaperCrypto.isSealed(await File((await b.photoFiles()).single).readAsBytes()), isTrue);
      expect(await b.outbox(), isEmpty);

      final shared = _jpeg(8);
      await a.notifier.savePhotoBytes(shared);
      await _deliver(a, b);
      expect(await b.shown(), shared);
    });
  });

  group('V3.10d no picture or file name reaches a log', () {
    test('the Home photo files make no log, analytics or crash-report call', () {
      final call = RegExp(
        r'\b(debugPrint|print|developer\.log|log|debugPrintStack)\(|'
        r'\b(Logger|logger|talker|_log)\b\s*[.(]|'
        r'Crashlytics|recordError|logEvent|Analytics',
      );
      final hits = <String>[];
      for (final path in [
        'lib/v3/home/home_photo_store.dart',
        'lib/v3/home/home_photo_image.dart',
        'lib/v3/home/v3_home_photo_controller.dart',
        'lib/v3/home/widgets/photo_widget.dart',
      ]) {
        for (final (i, l) in File(path).readAsLinesSync().indexed) {
          if (l.trimLeft().startsWith('//')) continue;
          if (call.hasMatch(l)) hits.add('$path:${i + 1} $l');
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    test('no log line in sync, backup or the wipe interpolates a photo field', () {
      final interp = RegExp(r'\$\{([^}]*)\}|\$(\w+)');
      final sensitive = RegExp(r'photo|data\b|payload|bytes|sealed|path|file', caseSensitive: false);
      final logLine = RegExp(r'\b(debugPrint|print|log)\(');
      final leaks = <String>[];
      final files = [
        ...Directory('lib/sync').listSync(recursive: true).whereType<File>(),
        ...Directory('lib/features/backup').listSync(recursive: true).whereType<File>(),
        File('lib/features/profile/delete_data_dialog.dart'),
      ].where((f) => f.path.endsWith('.dart') && !f.path.endsWith('.g.dart'));
      for (final f in files) {
        for (final (i, l) in f.readAsLinesSync().indexed) {
          if (!logLine.hasMatch(l)) continue;
          for (final m in interp.allMatches(l)) {
            final e = (m.group(1) ?? m.group(2))!;
            if (sensitive.hasMatch(e)) leaks.add('${f.path}:${i + 1} $l');
          }
        }
      }
      expect(leaks, isEmpty, reason: leaks.join('\n'));
    });
  });
}
