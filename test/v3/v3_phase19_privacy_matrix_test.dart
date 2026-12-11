// V3.19j item 2: the Phase 19 privacy matrix, on two simulated phones
// (`user_saba`, `user_ancy`) over one relay and one bucket that behaves like
// the SQL rules (`test/helpers/phase18_two_phones.dart`). Never the live
// project.
//
// For each of: paper "Both of you" / "Just you", Mood shared / "Just me",
// account (Together, the joint view) / own (a person's view), it checks
// what each viewer sees, what reaches the relay (every event the phone
// dispatches) and what reaches the file store (the bucket and the transfer
// rows). Nothing private is in an event, a log line (debugPrint and print
// are captured), a notification (the kinds that cross are silent), or a
// crash report (the app has no crash SDK and no global error hook).
//
// Accounts have no "private" setting and no joint owner (every account has
// one owner, V3.15f): both phones hold every account, the person views
// filter by owner, and only the last 4 digits ever exist.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/documents/papers_repository.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/phase18_two_phones.dart';

// What must never leave Saba's phone.
const _privatePaperName = 'Passport QZX private';
const _privatePaperNote = 'PRIVATE-NOTE-QZX';
const _privateFileMark = 'PRIVATE-FILE-QZX';
const _justMeLine = 'JUSTME-LINE-QZX';
const _justMeGood = 'JUSTME-GOOD-QZX';
const _justMePhotoMark = 'JUSTME-PHOTO-QZX';
const _fullCard = '4111111111114821';
const _fullBank = '50100012347781';

Uint8List _marked(String mark, int n, List<int> head) => Uint8List.fromList([
      ...head,
      ...utf8.encode(mark),
      ...List<int>.generate(n, (i) => (i * 31 + 7) % 251),
    ]);

class _Auth extends AuthNotifier {
  _Auth(this._user);
  final CoveUser _user;
  @override
  AsyncValue<CoveUser?> build() => AsyncValue.data(_user);
}

class _Home extends ActiveHomeNotifier {
  @override
  String? build() => p18Home;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late P18Bucket bucket;
  late P18Phone saba;
  late P18Phone ancy;
  late List<String> logs;
  final privates = <String>[
    _privatePaperName,
    _privatePaperNote,
    _privateFileMark,
    _justMeLine,
    _justMeGood,
    _justMePhotoMark,
    _fullCard,
    _fullBank,
  ];

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
    bucket = P18Bucket();
    saba = await p18Phone(p18Saba, bucket);
    ancy = await p18Phone(p18Ancy, bucket);
    logs = <String>[];
    final before = debugPrint;
    debugPrint = (String? m, {int? wrapWidth}) => logs.add(m ?? '');
    addTearDown(() => debugPrint = before);
  });

  /// Runs [body] with `print` captured too.
  Future<void> captured(Future<void> Function() body) => runZoned(
        body,
        zoneSpecification: ZoneSpecification(
          print: (self, parent, zone, line) => logs.add(line),
        ),
      );

  Future<void> settle() async {
    for (var i = 0; i < 3; i++) {
      await saba.relayTo(ancy);
      await ancy.relayTo(saba);
      await saba.service.run();
      await ancy.service.run();
    }
  }

  String relayText(P18Phone p) => jsonEncode([
        for (final e in p.sent) {'kind': e.$2, 'payload': e.$3},
      ]);

  void expectNothingPrivate(String where, String text) {
    for (final s in privates) {
      expect(text.contains(s), isFalse, reason: '$s found in $where');
    }
  }

  void expectNothingPrivateInBytes(String where, List<int> bytes) {
    for (final s in privates) {
      expect(p18Contains(bytes, utf8.encode(s)), isFalse, reason: '$s in $where');
    }
  }

  group('papers', () {
    test('Both of you: both see it, its details and files reach the relay and '
        'the bucket sealed, and arrive', () async {
      late LocalPaper p;
      await captured(() async {
        p = await saba.addPaper(visibility: 'both');
        await saba.service.run();
      });
      // The relay: the paper's details, then one file_stored per file.
      expect(saba.kinds(), containsAll(['paper_saved', 'file_stored']));
      expect(relayText(saba), contains('Car insurance'));
      // The bucket: two sealed, unnamed objects.
      expect(bucket.stored, hasLength(2));
      for (final MapEntry(:key, :value) in bucket.stored.entries) {
        expect(p18SqlName.hasMatch(key), isTrue);
        expect(utf8.decode(value.sublist(0, 4)), 'CVF1');
        expect(p18Contains(value, utf8.encode('Car insurance')), isFalse);
        expect(p18Contains(value, utf8.encode('%PDF')), isFalse);
      }
      await captured(settle);
      // Saba sees it on his phone; Ancy sees it and its files on hers.
      expect(paperVisibleTo((await saba.db.getPapers(p18Home)).single, p18Saba), isTrue);
      final theirs = (await ancy.db.getPapers(p18Home)).single;
      expect(theirs.id, p.id);
      expect(paperVisibleTo(theirs, p18Ancy), isTrue);
      expect(await ancy.filesOf(p.id), hasLength(2));
      expect(bucket.stored, isEmpty, reason: 'received copies are removed');
      expectNothingPrivate('the relay', relayText(saba));
      expectNothingPrivate('the logs', logs.join('\n'));
    });

    test('Just you: only Saba sees it; nothing reaches the relay or the '
        'bucket; a partner row would still be hidden', () async {
      late LocalPaper p;
      await captured(() async {
        p = await saba.repo.addPaper(
          homeId: p18Home,
          folderId: p18Folder,
          name: _privatePaperName,
          ownerMemberId: p18Saba,
          visibility: 'justOwner',
          endsOn: '2030-01-01',
          details: const {'notes': _privatePaperNote},
          uploads: [PaperUpload(_marked(_privateFileMark, 900, utf8.encode('%PDF-1.7\n')))],
        );
        await saba.service.run();
        await settle();
      });
      expect(saba.sent, isEmpty, reason: 'no event at all');
      expect(bucket.stored, isEmpty);
      expect(bucket.uploader, isEmpty);
      expect(await saba.rows(), isEmpty, reason: 'no transfer is queued');
      // Saba sees it; Ancy's phone has no row, no version, no file.
      final mine = (await saba.db.getPapers(p18Home)).single;
      expect(paperVisibleTo(mine, p18Saba), isTrue);
      expect(paperCountsByFolder([mine], p18Saba)[p18Folder]!.private, 1);
      expect(await ancy.db.getPapers(p18Home), isEmpty);
      expect(await ancy.versionsOf(p.id), isEmpty);
      expect(ancy.onDisk('papers'), isEmpty);
      // Even if the row were somehow on her phone, she would not see it.
      expect(paperVisibleTo(mine, p18Ancy), isFalse);
      expect(paperCountsByFolder([mine], p18Ancy), isEmpty);
      // Saba's own copy is sealed at rest.
      for (final rel in saba.onDisk('papers')) {
        expectNothingPrivateInBytes('the sealed file', saba.bytesAt(rel));
      }
      expectNothingPrivate('the logs', logs.join('\n'));
    });

    test('Both of you turned Just you: withdrawn from Ancy, nothing private '
        'in the withdraw event', () async {
      final p = await saba.addPaper(visibility: 'both');
      await settle();
      await captured(() async {
        await saba.repo.setVisibility(p.id, 'justOwner', viewerId: p18Saba);
        await saba.repo.editPaper(p.id, name: _privatePaperName, details: const {'notes': _privatePaperNote});
        await settle();
      });
      expect(await ancy.db.getPapers(p18Home), isEmpty);
      expect(ancy.onDisk('papers'), isEmpty);
      expect(bucket.stored, isEmpty);
      expectNothingPrivate('the relay', relayText(saba));
      expectNothingPrivate('the logs', logs.join('\n'));
    });
  });

  group('Mood', () {
    Future<void> saveDay(P18Phone p, {required bool shared, required String line, required String good}) =>
        p.writer.saveMoodEntry(
          LocalMoodEntry(
            id: p.entryId,
            homeId: p18Home,
            memberId: p.userId,
            date: p18Date,
            level: 4,
            fine: 70,
            feelingsJson: '["Calm"]',
            line: line,
            isShared: shared,
            createdAt: p.now,
            updatedAt: p.now,
          ),
          goodThings: [good],
        );

    test('shared: both see the day, its line and good things travel in the '
        'event, the photo and voice note reach the bucket sealed and arrive', () async {
      await captured(() async {
        await saveDay(saba, shared: true, line: 'A calm day', good: 'Tea');
        await saba.attach('photo', p18Jpeg(3000, 5));
        await saba.attach('voice', p18M4a(2000, 6));
        await saba.service.run();
      });
      expect(saba.kinds(), contains('mood_entry_saved'));
      expect(relayText(saba), contains('A calm day'));
      expect(bucket.stored, hasLength(2));
      for (final b in bucket.stored.values) {
        expect(utf8.decode(b.sublist(0, 4)), 'CVF1');
        expect(p18Contains(b, utf8.encode('ftyp')), isFalse);
      }
      await captured(settle);
      final theirs = await ancy.db.select(ancy.db.localMoodEntries).get();
      expect(theirs.single.memberId, p18Saba);
      expect(theirs.single.isShared, isTrue);
      expect(theirs.single.line, 'A calm day');
      expect(await ancy.attachments(), hasLength(2));
      expect(bucket.stored, isEmpty);
      expectNothingPrivate('the logs', logs.join('\n'));
    });

    test('Just me: only Saba sees the day; no event, no transfer, no object',
        () async {
      await captured(() async {
        await saveDay(saba, shared: false, line: _justMeLine, good: _justMeGood);
        await saba.attach('photo', _marked(_justMePhotoMark, 3000, const [0xFF, 0xD8, 0xFF, 0xE0]));
        await saba.attach('voice', p18M4a(2000, 7));
        await saba.service.run();
        await settle();
      });
      expect(saba.sent, isEmpty);
      expect(await saba.rows(), isEmpty);
      expect(bucket.stored, isEmpty);
      expect(bucket.uploader, isEmpty);
      final mine = await saba.db.select(saba.db.localMoodEntries).get();
      expect(mine.single.isShared, isFalse);
      expect(mine.single.line, _justMeLine);
      expect(await ancy.db.select(ancy.db.localMoodEntries).get(), isEmpty);
      expect(await ancy.db.select(ancy.db.localGoodThings).get(), isEmpty);
      expect(await ancy.attachments(), isEmpty);
      expect(ancy.onDisk('mood'), isEmpty);
      for (final rel in saba.onDisk('mood')) {
        expectNothingPrivateInBytes('the sealed photo', saba.bytesAt(rel));
      }
      expectNothingPrivate('the logs', logs.join('\n'));
    });

    test('shared turned Just me: withdrawn; the private words never travel',
        () async {
      await saveDay(saba, shared: true, line: 'A calm day', good: 'Tea');
      await saba.attach('photo', p18Jpeg(3000, 8));
      await settle();
      expect(await ancy.attachments(), hasLength(1));
      await captured(() async {
        await saveDay(saba, shared: false, line: _justMeLine, good: _justMeGood);
        await settle();
      });
      expect(saba.kinds().last, 'mood_entry_withdrawn');
      expect(await ancy.db.select(ancy.db.localMoodEntries).get(), isEmpty);
      expect(await ancy.attachments(), isEmpty);
      expect(bucket.stored, isEmpty);
      expectNothingPrivate('the relay', relayText(saba));
      expectNothingPrivate('the logs', logs.join('\n'));
    });

    test("Ancy's Just me day never reaches Saba", () async {
      await saveDay(ancy, shared: false, line: _justMeLine, good: _justMeGood);
      await saveDay(saba, shared: true, line: 'A calm day', good: 'Tea');
      await settle();
      expect(ancy.sent, isEmpty);
      final onSaba = await saba.db.select(saba.db.localMoodEntries).get();
      expect(onSaba.map((e) => e.memberId), [p18Saba]);
      final onAncy = await ancy.db.select(ancy.db.localMoodEntries).get();
      expect(onAncy.map((e) => e.memberId).toSet(), {p18Saba, p18Ancy});
    });
  });

  group('accounts', () {
    late List<(String, Map<String, dynamic>)> emitted;

    ProviderContainer phone(P18Phone p) {
      final c = ProviderContainer(overrides: [
        appDatabaseProvider.overrideWithValue(p.db),
        localStateStoreProvider.overrideWithValue(p.store),
        activeHomeIdProvider.overrideWith(_Home.new),
        authProvider.overrideWith(() => _Auth(CoveUser(id: p.userId, email: '${p.userId}@example.test'))),
        coveEmitActionProvider.overrideWithValue(({
          required String eventType,
          required Map<String, dynamic> payload,
          String? targetHomeId,
        }) async {
          emitted.add((eventType, payload));
          await p.store.applyEvent(
            eventId: 'acct-${emitted.length}',
            homeId: p18Home,
            eventType: eventType,
            payload: payload,
            timestamp: p.now,
            authorId: p.userId,
          );
        }),
      ]);
      addTearDown(c.dispose);
      return c;
    }

    setUp(() => emitted = []);

    test('own and Together: both phones hold every account with the last 4 '
        'only; each person view shows its owner; a full number is refused and '
        'never in an error', () async {
      await captured(() async {
        final c = phone(saba);
        final accounts = c.read(accountsControllerProvider);
        await accounts.addAccount(
          kind: AccountKind.card,
          nickname: 'HDFC Regalia',
          last4: '4821',
          statementDay: 12,
          dueDay: 2,
        );
        await accounts.addAccount(
          kind: AccountKind.bank,
          nickname: 'ICICI Bank',
          last4: '2290',
          ownerUserId: p18Ancy,
        );
        for (final full in [_fullCard, _fullBank]) {
          Object? error;
          try {
            await accounts.addAccount(kind: AccountKind.bank, nickname: 'X', last4: full);
          } catch (e) {
            error = e;
          }
          expect(error, isA<ArgumentError>());
          expect('$error'.contains(full), isFalse, reason: 'the number is not in the error');
          logs.add('$error');
        }
      });
      // The relay: two events, each with the last 4 only.
      expect(emitted, hasLength(2));
      final relay = jsonEncode([for (final e in emitted) e.$2]);
      expectNothingPrivate('the relay', relay);
      for (final e in emitted) {
        final digits = RegExp(r'\d{5,}').allMatches(jsonEncode(e.$2['last4'] ?? e.$2));
        expect(
          [for (final m in digits) m.group(0)!].where((d) => d.endsWith('4821') || d.endsWith('2290')),
          isEmpty,
        );
      }
      // Ancy's phone gets the same events.
      for (final (i, e) in emitted.indexed) {
        await ancy.store.applyEvent(
          eventId: 'relay-$i',
          homeId: p18Home,
          eventType: e.$1,
          payload: e.$2,
          timestamp: ancy.now,
          authorId: p18Saba,
        );
      }
      final onSaba = await saba.db.select(saba.db.localAccounts).get();
      final onAncy = await ancy.db.select(ancy.db.localAccounts).get();
      expect(onSaba.map((a) => a.last4).toSet(), {'4821', '2290'});
      expect(onAncy.map((a) => a.last4).toSet(), {'4821', '2290'}, reason: 'Together on both phones');
      // A person's view: owner only, from either phone.
      Set<String> own(List<LocalAccount> all, String viewer, String partner) => {
            for (final a in all)
              if (!isPartnerOwnedAccount(
                account: a,
                currentUserId: viewer,
                partnerUserId: partner,
                homeCreatorId: p18Saba,
              ))
                a.last4,
          };
      expect(own(onSaba, p18Saba, p18Ancy), {'4821'});
      expect(own(onAncy, p18Ancy, p18Saba), {'2290'});
      // No file ever moves for an account.
      expect(bucket.stored, isEmpty);
      expect(await saba.rows(), isEmpty);
      // The database refuses anything but 4 digits even past the controller.
      await expectLater(
        saba.db.customStatement(
          "INSERT INTO local_accounts (id, home_id, kind, nickname, last4, owner_user_id, "
          "top_up_day, created_at, created_by, updated_at) VALUES "
          "('x', '$p18Home', 'card', 'X', '$_fullCard', '$p18Saba', 28, 0, '$p18Saba', 0)",
        ),
        throwsA(anything),
      );
      expectNothingPrivate('the logs', logs.join('\n'));
    });
  });

  group('notifications and crash reports', () {
    test('every kind a private change could send is silent', () {
      for (final k in [
        'mood_entry_saved',
        'mood_entry_withdrawn',
        'paper_saved',
        'paper_withdrawn',
        'file_stored',
        'file_removed',
        'file_received',
      ]) {
        expect(NotificationPipeline.unconditionallySilentEventTypes, contains(k));
      }
      final fn = File('supabase/functions/notify-partner/index.ts').readAsStringSync();
      for (final k in [
        'mood_entry_saved',
        'paper_saved',
        'file_stored',
      ]) {
        expect(fn, contains('"$k"'), reason: 'the server skips it too');
      }
    });

    test('no crash SDK and no global error hook that could carry a value', () {
      final pubspec = File('pubspec.yaml').readAsStringSync().toLowerCase();
      for (final sdk in ['crashlytics', 'sentry', 'bugsnag', 'datadog', 'firebase_analytics']) {
        expect(pubspec.contains(sdk), isFalse, reason: sdk);
      }
      final hooks = <String>[];
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
        if (!f.path.endsWith('.dart')) continue;
        final src = f.readAsStringSync();
        if (RegExp(r'FlutterError\.onError\s*=|PlatformDispatcher\.instance\.onError\s*=|runZonedGuarded\(')
            .hasMatch(src)) {
          hooks.add(f.path);
        }
      }
      expect(hooks, isEmpty, reason: hooks.join('\n'));
    });
  });
}
