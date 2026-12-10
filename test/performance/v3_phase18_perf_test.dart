// V3.18j item 7: twenty files of 5 MB. At most two transfers at once, the
// event loop is never held while they move (desktop figures: macOS, flutter
// test, debug JIT; no device used), and the engine stops when the app is
// backgrounded, except for the background task's own run.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cove/core/utils/uuid_generator.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/documents/paper_crypto.dart';
import 'package:cove/v3/documents/paper_file_store.dart';
import 'package:cove/v3/documents/papers_repository.dart';
import 'package:cove/v3/more/files/file_sync_service.dart';
import 'package:cove/v3/more/files/file_transfers.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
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

  group('item 7: twenty files of 5 MB', () {
    /// A shared paper with twenty sealed 5 MB files. Sealed once and copied,
    /// so the setup is not what is measured.
    Future<void> twenty() async {
      final p = await saba.addPaper(uploads: [PaperUpload(p18Pdf(600, 99))]);
      final version = (await saba.versionsOf(p.id)).single;
      final sealed = PaperCrypto.seal(
        PaperCrypto.fileKey(Uint8List.fromList(List<int>.filled(32, 7))),
        p18Pdf(5 * 1024 * 1024, 100),
      );
      for (var i = 1; i <= 20; i++) {
        final id = generateCoveUuid();
        final rel = PaperFileStore.relativePathFor(p.id, id);
        final f = File('${saba.root.path}/$rel');
        await f.parent.create(recursive: true);
        await f.writeAsBytes(sealed);
        await saba.db.into(saba.db.localPaperFiles).insert(LocalPaperFile(
              id: id,
              versionId: version.id,
              position: i,
              localPath: rel,
              bytes: 5 * 1024 * 1024,
              mime: 'application/pdf',
            ));
      }
      await saba.paperUploads.queuePaper(p);
      expect(await saba.rows(), hasLength(21));
    }

    test('at most two transfers at once, up and down; the event loop is never '
        'held (desktop)', timeout: const Timeout(Duration(minutes: 4)), () async {
      await twenty();
      bucket.delay = const Duration(milliseconds: 15);
      final gaps = <int>[];
      final sw = Stopwatch()..start();
      var last = 0;
      final tick = Timer.periodic(const Duration(milliseconds: 4), (_) {
        final t = sw.elapsedMicroseconds;
        gaps.add(t - last);
        last = t;
      });
      final upWatch = Stopwatch()..start();
      await saba.service.run();
      final upMs = upWatch.elapsedMilliseconds;
      expect(bucket.stored, hasLength(21));
      expect(bucket.maxInFlight, 2);

      bucket.maxInFlight = 0;
      await saba.relayTo(ancy);
      final downWatch = Stopwatch()..start();
      await ancy.service.run();
      final downMs = downWatch.elapsedMilliseconds;
      tick.cancel();
      expect(bucket.maxInFlight, 2);
      expect(ancy.onDisk('papers'), hasLength(21));

      gaps.sort();
      final p50 = gaps[gaps.length ~/ 2] / 1000;
      final p90 = gaps[(gaps.length * 0.9).floor()] / 1000;
      final worst = gaps.last / 1000;
      final report = {
        'label': 'desktop (macOS, flutter test, debug JIT); no device used',
        'files': '20 of 5 MB plus one of 600 bytes',
        'file_bytes': 5 * 1024 * 1024,
        'network_delay_ms_per_call': 15,
        'up_ms': upMs,
        'down_ms': downMs,
        'event_loop_gap_ms': {'p50': p50, 'p90': p90, 'worst': worst},
        'samples': gaps.length,
        'max_parallel': 2,
      };
      Directory('build').createSync(recursive: true);
      File('build/v3_phase18_files_desktop_timings.json')
          .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(report));
      // A frame starts only when the loop is free: a gap is the longest a
      // frame could wait. Loose limits for a busy Mac.
      expect(p90, lessThan(25));
      expect(worst, lessThan(250));
    });

    test('backgrounded: no new file starts, no retry is timed; resumed, the '
        'rest go', timeout: const Timeout(Duration(minutes: 2)), () async {
      await twenty();
      bucket.delay = const Duration(milliseconds: 10);
      final service = FileSyncService(
        db: saba.db,
        storage: saba.door,
        writer: saba.writer,
        filesRoot: () async => saba.root,
        transfers: saba.transfers,
        clock: () => saba.now,
        retryTimers: true,
      );
      addTearDown(service.dispose);
      final running = service.run();
      while (bucket.stored.length < 3) {
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
      final atPause = bucket.stored.length;
      service.appBackgrounded();
      await running;
      final sent = bucket.stored.length;
      expect(sent, lessThanOrEqualTo(atPause + 2),
          reason: 'only the (at most two) moving finish');
      expect(sent, lessThan(21));
      expect(
        (await saba.rows()).where((r) => r.state == FileTransferState.working),
        isEmpty,
      );

      // A queued file, a resume of the timer or a file event does nothing.
      await service.run();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(bucket.stored.length, sent);
      expect(bucket.objects.uploads, sent);

      service.appResumed();
      await service.run();
      expect(bucket.stored, hasLength(21));
    });

    test('the background task builds its own one-off engine, with no timers',
        () {
      final src = File('lib/v3/more/files/file_sync_background.dart').readAsStringSync();
      expect(src, contains('FileSyncService('));
      expect(src, isNot(contains('retryTimers: true')));
      expect(src, isNot(contains('fileSyncServiceProvider')));
      expect(src, contains('.timeout(budget)'));
      final shell = File('lib/features/app_shell.dart').readAsStringSync();
      expect(shell, contains('appBackgrounded()'));
      expect(shell, contains('appResumed()'));
      expect(shell, contains('resumeCutOff()'));
    });
  });
}
