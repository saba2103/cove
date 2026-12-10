// V3.18j items 1 and 2: Phase 18 file sync end to end, on two simulated
// phones over one bucket that behaves like the SQL rules
// (`test/helpers/phase18_two_phones.dart`). Never the live project.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cove/features/profile/delete_data_dialog.dart';
import 'package:cove/v3/documents/paper_crypto.dart';
import 'package:cove/v3/documents/papers_repository.dart';
import 'package:cove/v3/more/files/file_sync_service.dart';
import 'package:cove/v3/more/files/file_transfers.dart';
import 'package:cove/v3/more/more_data.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/phase18_two_phones.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late P18Bucket bucket;
  late P18Phone saba;
  late P18Phone ancy;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
    bucket = P18Bucket();
    saba = await p18Phone(p18Saba, bucket);
    ancy = await p18Phone(p18Ancy, bucket);
  });

  /// One round of the relay and both engines, as when both apps are open.
  Future<void> settle() async {
    for (var i = 0; i < 3; i++) {
      await saba.relayTo(ancy);
      await ancy.relayTo(saba);
      await saba.service.run();
      await ancy.service.run();
    }
  }

  group('item 1: two phones end to end', () {
    test('a shared paper with two files, a new version, "Just you", shared '
        'again, deleted', () async {
      final p = await saba.addPaper();
      await settle();
      final mine = await saba.filesOf(p.id);
      final theirs = await ancy.filesOf(p.id);
      expect(theirs.map((f) => f.id), mine.map((f) => f.id));
      for (var i = 0; i < mine.length; i++) {
        expect(theirs[i].position, mine[i].position);
        expect(ancy.bytesAt(theirs[i].localPath), saba.bytesAt(mine[i].localPath),
            reason: 'byte-identical, still sealed');
      }
      // Received: the stored copies are gone, the rows stay as the record.
      expect(bucket.stored, isEmpty);
      expect((await saba.rows()).every((r) => r.receivedAt != null), isTrue);

      // A new version with one file.
      saba.now = saba.now.add(const Duration(days: 1));
      ancy.now = saba.now;
      await saba.repo.addNewVersion(p.id,
          endsOn: '2028-06-01', uploads: [PaperUpload(p18Pdf(800, 3))]);
      await settle();
      final versions = await ancy.versionsOf(p.id);
      expect(versions, hasLength(2));
      expect(versions.where((v) => v.isCurrent).single.endsOn, '2028-06-01');
      expect(await ancy.filesOf(p.id), hasLength(3));
      expect(bucket.stored, isEmpty);

      // "Just you": gone from Ancy, files and versions too; Saba keeps it.
      await saba.repo.setVisibility(p.id, 'justOwner', viewerId: p18Saba);
      await settle();
      expect(await ancy.db.getPapers(p18Home), isEmpty);
      expect(await ancy.versionsOf(p.id), isEmpty);
      expect(ancy.onDisk('papers'), isEmpty);
      expect(await saba.filesOf(p.id), hasLength(3));
      expect(bucket.stored, isEmpty);

      // Shared again: every version goes again and arrives.
      saba.now = saba.now.add(const Duration(minutes: 5));
      await saba.repo.setVisibility(p.id, 'both', viewerId: p18Saba);
      await settle();
      expect(await ancy.filesOf(p.id), hasLength(3));
      expect(ancy.onDisk('papers'), hasLength(3));
      expect(
        (await ancy.versionsOf(p.id)).where((v) => v.isCurrent).single.endsOn,
        '2028-06-01',
      );
      await p18ExpectNothingUnwanted(bucket, [saba, ancy]);
      expect(bucket.stored, isEmpty);

      // Deleted: gone from both phones and the bucket.
      await saba.repo.deletePaper(p.id);
      await settle();
      expect(saba.onDisk('papers'), isEmpty);
      expect(ancy.onDisk('papers'), isEmpty);
      expect(await ancy.versionsOf(p.id), isEmpty);
      expect(bucket.stored, isEmpty);
      await p18ExpectNothingUnwanted(bucket, [saba, ancy]);
      // Ancy never uploaded anything.
      expect(bucket.uploader.values, isNot(contains(p18Ancy)));
    });

    test('a shared mood entry with a photo and a voice note, "Just me", '
        'shared again, withdrawn', () async {
      await saba.saveMood(shared: true);
      final photo = await saba.attach('photo', p18Jpeg(4000, 5));
      final voice = await saba.attach('voice', p18M4a(3000, 6));
      await settle();
      final got = await ancy.attachments();
      expect(got.map((a) => a.id).toSet(), {photo, voice});
      for (final a in got) {
        final read = await ancy.vault.read(homeId: p18Home, rel: a.localPath);
        expect(read, isNotNull, reason: 'opens with the home key');
      }
      expect(bucket.stored, isEmpty);

      await saba.saveMood(shared: false);
      await settle();
      expect(await ancy.attachments(), isEmpty);
      expect(ancy.onDisk('mood'), isEmpty);
      expect(saba.onDisk('mood'), hasLength(2));
      expect(bucket.stored, isEmpty);

      saba.now = saba.now.add(const Duration(minutes: 3));
      await saba.saveMood(shared: true);
      await settle();
      expect((await ancy.attachments()).map((a) => a.id).toSet(), {photo, voice});
      expect(ancy.onDisk('mood'), hasLength(2));

      await saba.writer.deleteMoodEntry(saba.entryId);
      await settle();
      expect(await ancy.attachments(), isEmpty);
      expect(ancy.onDisk('mood'), isEmpty);
      expect(await ancy.db.select(ancy.db.localMoodEntries).get(), isEmpty);
      expect(bucket.stored, isEmpty);
      await p18ExpectNothingUnwanted(bucket, [saba, ancy]);
    });

    test('Leave: Saba\'s unconfirmed copies go, her received files stay, '
        'her phone does not break', () async {
      final p = await saba.addPaper();
      await saba.service.run();
      await saba.relayTo(ancy);
      await ancy.service.run(); // she has them, not yet confirmed
      final second = await saba.addPaper(uploads: [PaperUpload(p18Pdf(500, 9))]);
      await saba.service.run();
      await saba.relayTo(ancy); // queued on her phone, not fetched
      expect(bucket.stored, hasLength(3));

      final r = await saba.service.deleteAllStoredForHome(p18Home);
      expect(r.removed, 3);
      expect(r.allReached, isTrue);
      bucket.members[p18Home]!.remove(p18Saba);
      expect(bucket.stored, isEmpty);
      expect(await saba.rows(), isEmpty);

      // Her phone: what came stays; what had not come fails quietly with a
      // short code and is retried later, never a crash.
      expect(await ancy.filesOf(p.id), hasLength(2));
      await ancy.service.run();
      final left = (await ancy.rows())
          .where((r) => r.parentId == second.id && r.direction == 'down')
          .single;
      expect(left.state, FileTransferState.failed);
      expect(left.reason, 'no_bucket_or_rules');
      expect(await ancy.filesOf(second.id), isEmpty);
      await p18ExpectNothingUnwanted(bucket, [saba, ancy]);
    });

    test('Delete everything: the copies go before the wipe; the bucket is '
        'empty', () async {
      await saba.addPaper();
      await saba.saveMood(shared: true);
      await saba.attach('photo', p18Jpeg(2000, 7));
      await saba.service.run();
      expect(bucket.stored, hasLength(3));
      final r = await deleteAllStoredFiles(saba.db, saba.service);
      expect(r.removed, 3);
      expect(r.unreachable, 0);
      await wipeThisPhoneData(saba.db, () async => saba.root);
      expect(bucket.stored, isEmpty);
      expect(await saba.rows(), isEmpty);
      expect(saba.onDisk('papers'), isEmpty);
      expect(saba.onDisk('mood'), isEmpty);
    });

    test('offline for a while, then back: no try is burnt, everything goes',
        () async {
      saba.door.offline = true;
      ancy.door.offline = true;
      final p = await saba.addPaper();
      await saba.saveMood(shared: true);
      await saba.attach('voice', p18M4a(2000, 8));
      for (var h = 0; h < 6; h++) {
        saba.now = saba.now.add(const Duration(hours: 1));
        await settle();
      }
      for (final r in await saba.rows()) {
        expect(r.state, FileTransferState.waiting);
        expect(r.tries, 0);
      }
      expect(bucket.stored, isEmpty);

      saba.door.offline = false;
      await settle(); // Ancy is still offline: copies wait for her
      expect(bucket.stored, hasLength(3));
      await p18ExpectNothingUnwanted(bucket, [saba, ancy]);
      for (final r in await ancy.rows()) {
        expect(r.tries, 0, reason: 'offline is not a try');
      }

      ancy.door.offline = false;
      await settle();
      expect(await ancy.filesOf(p.id), hasLength(2));
      expect(await ancy.attachments(), hasLength(1));
      expect(bucket.stored, isEmpty);
    });

    test('the app closed mid-upload and reopened: the file goes once',
        () async {
      final dir = await Directory.systemTemp.createTemp('cove_v318j_db_');
      addTearDown(() => dir.delete(recursive: true));
      final dbFile = File('${dir.path}/cove.sqlite');
      final first = await p18Phone(p18Saba, bucket,
          executor: NativeDatabase(dbFile), root: dir);
      final p = await first.addPaper();

      // The upload reaches the bucket, then the app is killed before it
      // hears back: the call never returns.
      final hang = Completer<void>();
      final dying = P18HangAfterStore(first.door, hang);
      final cut = FileSyncService(
        db: first.db,
        storage: dying,
        writer: first.writer,
        filesRoot: () async => first.root,
        transfers: first.transfers,
        clock: () => first.now,
        parallel: 1,
      );
      unawaited(cut.run());
      await dying.stored.future;
      expect(bucket.stored, hasLength(1));
      expect(
        (await first.rows()).map((r) => r.state),
        contains(FileTransferState.working),
      );
      await first.db.close();

      // Reopened a minute later on the same database and files.
      final again = await p18Phone(p18Saba, bucket,
          executor: NativeDatabase(dbFile), root: dir);
      again.now = first.now.add(const Duration(minutes: 1));
      // Without the app-start step the cut-off row waits 15 minutes.
      expect(await again.transfers.due(again.now), hasLength(1));
      expect(await again.transfers.resumeCutOff(), 1);
      expect(await again.transfers.due(again.now), hasLength(2));
      await again.service.run();
      expect(bucket.stored, hasLength(2), reason: 'the same name counts as done');
      final rows = await again.rows();
      expect(rows.every((r) => r.state == FileTransferState.done), isTrue);
      expect(again.kinds().where((k) => k == MoreEventTypes.fileStored), hasLength(2));

      await again.relayTo(ancy);
      await first.relayTo(ancy); // the paper itself, written before the close
      await ancy.service.run();
      expect(await ancy.filesOf(p.id), hasLength(2));
      await ancy.relayTo(again);
      await again.service.run();
      expect(bucket.stored, isEmpty);
    });

    test('the same event delivered twice changes nothing more', () async {
      final p = await saba.addPaper();
      await saba.saveMood(shared: true);
      await saba.attach('photo', p18Jpeg(1500, 9));
      await saba.service.run();
      await saba.relayTo(ancy, twice: true);
      final down = await ancy.rows();
      expect(down, hasLength(3));
      await ancy.service.run();
      expect(bucket.objects.downloads, 3);
      expect(await ancy.filesOf(p.id), hasLength(2));
      expect(await ancy.attachments(), hasLength(1));
      expect(ancy.onDisk('papers'), hasLength(2));
      expect(
        ancy.kinds().where((k) => k == MoreEventTypes.fileReceived),
        hasLength(3),
      );
      await ancy.relayTo(saba, twice: true);
      await saba.service.run();
      expect(bucket.stored, isEmpty);

      // And again after the end: still one copy each.
      await saba.relayTo(ancy, twice: true);
      await ancy.service.run();
      expect(await ancy.filesOf(p.id), hasLength(2));
      expect(ancy.onDisk('papers'), hasLength(2));
    });

    test('events delivered in the wrong order end the same', () async {
      final p = await saba.addPaper();
      await saba.saveMood(shared: true);
      await saba.attach('voice', p18M4a(1800, 10));
      await saba.service.run();
      // file_stored arrives before paper_saved and mood_entry_saved.
      await saba.relayTo(ancy, reversed: true);
      await ancy.service.run();
      expect(await ancy.filesOf(p.id), hasLength(2));
      expect(await ancy.attachments(), hasLength(1));

      // A removal that arrives before its file_stored: the file never lands.
      final q = await saba.addPaper(uploads: [PaperUpload(p18Pdf(600, 11))]);
      await saba.service.run();
      final oldVersion = (await saba.versionsOf(q.id)).single;
      final gone = (await saba.filesOf(q.id)).single;
      saba.now = saba.now.add(const Duration(minutes: 1));
      await saba.repo.addNewVersion(q.id,
          endsOn: '2028-01-01', uploads: [PaperUpload(p18Pdf(650, 15))]);
      await saba.service.run();
      await saba.repo.deleteVersion(oldVersion.id);
      await saba.service.run();
      await saba.relayTo(ancy, reversed: true);
      await ancy.service.run();
      final landed = await ancy.filesOf(q.id);
      expect(landed.map((f) => f.id), [
        for (final f in await saba.filesOf(q.id)) f.id,
      ]);
      expect(landed.map((f) => f.id), isNot(contains(gone.id)));
      expect(ancy.onDisk('papers').where((f) => f.contains(gone.id)), isEmpty);
      expect((await ancy.versionsOf(q.id)).map((v) => v.id),
          isNot(contains(oldVersion.id)));
      await ancy.relayTo(saba);
      await saba.service.run();
      expect(bucket.stored, isEmpty);
      await p18ExpectNothingUnwanted(bucket, [saba, ancy]);
    });

    test('the partner on the old build ignores the new kinds; nothing breaks',
        () async {
      final old = await p18Phone(p18Ancy, bucket, old: true);
      final p = await saba.addPaper();
      await saba.saveMood(shared: true);
      await saba.attach('photo', p18Jpeg(1500, 12));
      await saba.service.run();
      await saba.relayTo(old);
      await old.service.run();
      // The details arrive as before; no file, no row, no download.
      expect((await old.db.getPapers(p18Home)).single.id, p.id);
      expect(await old.db.select(old.db.localMoodEntries).get(), hasLength(1));
      expect(await old.rows(), isEmpty);
      expect(old.onDisk('papers'), isEmpty);
      expect(bucket.objects.downloads, 0);
      // The copies wait for her (wanted), and go with the paper and the day.
      await p18ExpectNothingUnwanted(bucket, [saba, old]);
      await saba.repo.deletePaper(p.id);
      await saba.writer.deleteMoodEntry(saba.entryId);
      await saba.service.run();
      await saba.relayTo(old);
      expect(bucket.stored, isEmpty);
      expect(await old.db.getPapers(p18Home), isEmpty);
    });
  });

  group('item 2: what the server can see', () {
    test('one realistic paper and one voice note: the name, the CVF1 seal, '
        'no plain text or name, and another home key cannot open it',
        () async {
      const secret = 'Policy HDFC-ERGO-88231 insured Saba Raman, '
          'engine no. K12M-554210, premium Rs 18,420';
      final plain = Uint8List.fromList([
        ...utf8.encode('%PDF-1.7\n1 0 obj << /Title (Car insurance) >>\n'),
        ...utf8.encode('BT /F1 12 Tf ($secret) Tj ET\n'),
        ...p18Pdf(60000, 13),
      ]);
      final p = await saba.repo.addPaper(
        homeId: p18Home,
        folderId: p18Folder,
        name: 'Car insurance 2026',
        ownerMemberId: p18Saba,
        visibility: 'both',
        endsOn: '2027-06-01',
        uploads: [PaperUpload(plain)],
      );
      await saba.saveMood(shared: true);
      final voicePlain = p18M4a(48000, 14);
      await saba.attach('voice', voicePlain);
      await saba.service.run();
      expect(bucket.stored, hasLength(2));

      final fileId = (await saba.filesOf(p.id)).single.id;
      for (final e in bucket.stored.entries) {
        expect(
          e.key,
          matches(RegExp('^$p18Home/[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-'
              r'[89ab][0-9a-f]{3}-[0-9a-f]{12}$')),
        );
        expect(e.value.sublist(0, 4), utf8.encode('CVF1'));
        expect(PaperCrypto.isSealed(e.value), isTrue);
        for (final needle in [
          'Car insurance',
          'Car insurance 2026',
          'HDFC-ERGO',
          'Saba',
          '%PDF',
          'ftyp',
          'insurance',
          p18Date,
          p.id,
          saba.entryId,
        ]) {
          expect(p18Contains(e.value, utf8.encode(needle)), isFalse,
              reason: '"$needle" is readable in ${e.key}');
        }
        expect(p18Contains(e.value, plain.sublist(200, 264)), isFalse);
        expect(p18Contains(e.value, voicePlain.sublist(100, 164)), isFalse);
      }
      expect(bucket.stored.keys, contains('$p18Home/$fileId'));

      final right = PaperCrypto.fileKey(Uint8List.fromList(List<int>.filled(32, 7)));
      final wrong = PaperCrypto.fileKey(Uint8List.fromList(List<int>.filled(32, 8)));
      final paperObj = bucket.stored['$p18Home/$fileId']!;
      expect(PaperCrypto.open(right, paperObj), plain);
      for (final obj in bucket.stored.values) {
        expect(() => PaperCrypto.open(wrong, obj), throwsA(anything));
      }
      // A phone holding another home key gets nothing it can read.
      final stranger = await p18Phone(p18Ancy, bucket,
          key: Uint8List.fromList(List<int>.filled(32, 8)));
      await saba.relayTo(stranger);
      await stranger.service.run();
      expect(await stranger.filesOf(p.id), isEmpty);
      expect(await stranger.attachments(), isEmpty);
      expect(stranger.onDisk('papers'), isEmpty);
      expect(stranger.onDisk('mood'), isEmpty);
      expect(
        (await stranger.rows()).map((r) => r.reason).toSet(),
        {'badFile'},
      );
    });
  });
}
