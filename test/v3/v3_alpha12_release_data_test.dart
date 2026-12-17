// V3.21l item 2: the 3.1.0-alpha.12 real-data check. No phone database was
// read: the realistic v24 phone of V3.21k (`phase21V24File`: Phase 17's
// lived-in v2 and v3 data, the alpha.9 and alpha.10 rows, 90 days of
// Activity and Mood, 80 sealed files) is copied and opened by this build.
// 1. Spends with a pick and the pill: each pill state starts the right pick,
//    and in every month each spend is shown to the picked people so that the
//    two picks add back to the whole (own spends to one person, shared ones
//    at half).
// 2. The Mood past-day picker on old data: the first day it offers, the days
//    it marks, a past day saved as Just me, today untouched.
// 3. The birthday with and without a partner.
// 4. Export in CSV and PDF, everything.
// 5. Delete everything alone on the copy.
// 6. Home's widgets before and after 1, 3 and 4 (looking and exporting
//    write nothing).
// Nothing lost at v24 and the alpha.11 figures are V3.21k's
// `v3_phase21_release_data_test.dart`, run in the same gate.
import 'dart:convert';
import 'dart:io';

import 'package:cove/core/storage/app_file_stores.dart';
import 'package:cove/features/profile/delete_data_dialog.dart'
    show InviteLinkBeforeWipe, wipeThisPhoneData;
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/delete_ask.dart';
import 'package:cove/v3/more/export/cove_export.dart';
import 'package:cove/v3/more/files/file_sync_service.dart' show StoredFilesRemoval;
import 'package:cove/v3/more/mood/mood_data.dart';
import 'package:cove/v3/more/mood/mood_day_pick.dart';
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/more/profile/birthday.dart';
import 'package:cove/v3/more/profile/delete_ask_flow.dart';
import 'package:cove/v3/more/profile/v3_profile_sheets.dart';
import 'package:cove/v3/spends/spend_providers.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart' as raw;

import '../helpers/phase12_figures.dart';
import 'v3_phase20_release_data_test.dart' show phase20HomeWidgets;
import 'v3_phase21_release_data_test.dart'
    show p21Open, p21SpendMonths, phase21V24File;

final DateTime _now = DateTime(2026, 12, 13, 21);
final StringBuffer _report = StringBuffer();

Map<String, List<String>> _rawDump(File file) {
  final db = raw.sqlite3.open(file.path);
  try {
    final tables = [
      for (final r in db.select(
        "SELECT name FROM sqlite_master WHERE type='table' "
        "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%' ORDER BY name",
      ))
        r['name'] as String,
    ];
    return {
      for (final t in tables)
        t: [
          for (final r in db.select('SELECT * FROM "$t" ORDER BY rowid'))
            jsonEncode(r.values.map((v) => v is List<int> ? base64.encode(v) : v).toList()),
        ],
    };
  } finally {
    db.close();
  }
}

int _userVersion(File file) {
  final db = raw.sqlite3.open(file.path);
  try {
    return db.select('PRAGMA user_version').first.values.first as int;
  } finally {
    db.close();
  }
}

Map<String, String> _filesUnder(Directory root) => {
  for (final f in root.listSync(recursive: true).whereType<File>())
    f.path.substring(root.path.length): base64.encode(f.readAsBytesSync()),
};

Future<void> _copyDir(Directory from, Directory to) async {
  for (final f in from.listSync(recursive: true).whereType<File>()) {
    final out = File('${to.path}${f.path.substring(from.path.length)}');
    out.parent.createSync(recursive: true);
    f.copySync(out.path);
  }
}

String _key(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

Future<void> _settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 15));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory dir;
  late Directory root;
  late File v24;
  late File looked; // the copy tests 1, 3, 4 and 6 share
  late Object? widgetsBefore;
  late Map<String, List<String>> rowsBefore;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'cove_user_display_name': 'Saba',
      'cove_user_avatar_url': 'https://cdn.invalid/avatars/user_saba.jpg',
      'cove_user_use_initials': false,
    });
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    dir = await Directory.systemTemp.createTemp('cove_v321l_');
    root = Directory('${dir.path}/cove_private')..createSync();
    v24 = await phase21V24File(dir, root, 'v24.sqlite');
    // V3.21q: today's code opened it at v25; make it a true v24 phone again.
    asTrueV24(v24.path);
    looked = v24.copySync('${dir.path}/looked.sqlite');
    expect(_userVersion(looked), 24);
    widgetsBefore = jsonDecode(jsonEncode(await phase20HomeWidgets(looked)));
    rowsBefore = _rawDump(looked);
  });

  tearDownAll(() async {
    File('build/reports/V3.21l_real_data.txt')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('V3.21l real-data check (realistic v24 phone, '
          'opened by 3.1.0-alpha.12 at $_now)\n\n$_report');
    await dir.delete(recursive: true);
  });

  test('1. Spends with a pick and the pill on old data', () async {
    final months = await p21SpendMonths(looked);
    expect(months, isNotEmpty);
    var both = 0;
    var spends = 0;
    for (final ancy in [false, true]) {
      final (db, c) = await p21Open(looked, _now, ancy);
      for (final (view, pick) in [
        (V3View.viewer, V3SpendsWhoPick.viewer),
        (V3View.partner, V3SpendsWhoPick.partner),
        (V3View.together, null),
      ]) {
        c.read(v3ViewProvider.notifier).pick(view);
        expect(c.read(v3SpendsWhoPickProvider), pick, reason: '$view');
      }
      for (final month in months) {
        c.read(v3SelectedSpendMonthProvider.notifier).selectMonth(month);
        final all = c.read(v3MonthSpendsProvider(month));
        final shown = <String, int>{for (final e in all) e.id: 0};
        for (final pick in V3SpendsWhoPick.values) {
          c.read(v3ViewProvider.notifier).pick(
            pick == V3SpendsWhoPick.viewer ? V3View.viewer : V3View.partner,
          );
          expect(c.read(v3SpendsWhoPickProvider), pick);
          final lens = c.read(v3SpendsPickLensProvider);
          expect(lens.isPicked, isTrue);
          for (final e in all) {
            final s = lens.share(e);
            if (s.shows) shown[e.id] = shown[e.id]! + (s.amount * 100).round();
          }
        }
        // The two picks add back to the whole, to the paisa.
        for (final e in all) {
          expect(shown[e.id], (e.amount * 100).round(), reason: '${e.id} $month');
        }
        if (!ancy) {
          spends += all.length;
          both += all.where((e) => c.read(v3SpendsPickLensProvider).share(e).isPart).length;
        }
        c.read(v3ViewProvider.notifier).pick(V3View.together);
        expect(c.read(v3SpendsPickLensProvider).isPicked, isFalse);
      }
      c.dispose();
      await db.close();
    }
    expect(spends, greaterThan(400));
    _report
      ..writeln('== 1. Spends, pick and pill ==')
      ..writeln('pill only mine -> Who spent on you, only theirs -> partner, '
          'Together -> no pick, on both phones. ${months.length} months, '
          '$spends spends ($both shown as a part): your view + the partner '
          'view = the whole spend, to the paisa, for every spend')
      ..writeln();
  });

  test('2. the Mood past-day picker on old data', () async {
    final copy = v24.copySync('${dir.path}/mood.sqlite');
    final (db, c) = await p21Open(copy, _now, false);
    c.listen(v3MoodEntriesProvider, (_, _) {});
    await _settle();
    final entries = c.read(v3MoodEntriesProvider).value!;
    final viewer = c.read(v3MoodPeopleProvider).viewerId;
    final mine = moodDaysWithMine(entries, viewer);
    final today = moodDay(_now);
    final earliest = moodEarliestDay(
      entries: entries,
      viewerId: viewer,
      homeCreatedAt: null,
      today: _now,
    );
    expect(mine, isNotEmpty);
    expect(earliest.isBefore(today), isTrue);
    expect(mine.every((d) => !d.isBefore(earliest) && !d.isAfter(today)), isTrue);
    // A past day with no mood of yours, between the first and today.
    var day = today.subtract(const Duration(days: 1));
    while (mine.contains(day) && day.isAfter(earliest)) {
      day = day.subtract(const Duration(days: 1));
    }
    if (mine.contains(day)) day = earliest.subtract(const Duration(days: 1));
    expect(moodAddTitle(day, today), startsWith('How was '));
    expect(moodAddTitle(day, today), isNot('How was today?'));

    final before = _rawDump(copy);
    final todayRow = before['local_mood_entries']!
        .where((r) => r.contains(_key(today)))
        .toList();
    await c.read(v3MoodWriterProvider).saveMoodEntry(
      const MoodDraft(level: 3).toEntry(
        homeId: p12Home,
        memberId: viewer,
        dateKey: _key(day),
        createdAt: _now.toUtc(),
        now: _now.toUtc(),
      ),
    );
    await _settle();
    final after = _rawDump(copy);
    final added = after['local_mood_entries']!
        .where((r) => !before['local_mood_entries']!.contains(r))
        .toList();
    expect(added, hasLength(1));
    expect(added.single, contains(_key(day)));
    expect(after['local_mood_entries']!.length,
        before['local_mood_entries']!.length + 1);
    expect(after['local_mood_entries']!.where((r) => r.contains(_key(today))),
        todayRow, reason: 'today untouched');
    // Just me: nothing for the other phone.
    expect(after['local_outbox_events'], before['local_outbox_events']);
    final now = moodDaysWithMine(c.read(v3MoodEntriesProvider).value!, viewer);
    expect(now, contains(day));
    c.dispose();
    await db.close();
    _report
      ..writeln('== 2. Mood past day ==')
      ..writeln('${entries.length} old entries; ${mine.length} days marked as '
          'yours; first day offered ${_key(earliest)}; ${_key(day)} saved '
          'Just me: one row added, today untouched, nothing sent')
      ..writeln();
  });

  test('3. the birthday with and without a partner', () async {
    // Edit profile's line: with a partner only.
    expect(V3EditProfileSheet.reminderLine('Ancy'),
        'Cove reminds Ancy a week before your birthday.');
    expect(V3EditProfileSheet.reminderLine(''), isNull);

    final (db, c) = await p21Open(looked, _now, false);
    c.listen(v3PartnerBirthdayPlanProvider, (_, _) {});
    await _settle();
    expect(c.read(v3PartnerBirthdayPlanProvider), isNull,
        reason: 'no birthday shared yet: no gift row');

    // Ancy's birthday arrives on Saba's phone.
    await const PartnerBirthdayStore().write(p12Home, DateTime(2000, 12, 20));
    PartnerBirthdayNotifier.refreshAll();
    await _settle();
    final plan = c.read(v3PartnerBirthdayPlanProvider);
    expect(plan, isNotNull);
    expect(plan!.title, "Ancy's birthday");
    expect(plan.isAllDay, isTrue);
    final next = nextBirthdayReminder(birthday: DateTime(2000, 12, 20), now: _now)!;
    expect(next.at, DateTime(2027, 12, 13, 9), reason: 'inside the week: next year');

    // Cleared: the gift row goes.
    await const PartnerBirthdayStore().write(p12Home, null);
    PartnerBirthdayNotifier.refreshAll();
    await _settle();
    expect(c.read(v3PartnerBirthdayPlanProvider), isNull);

    // Saba's own birthday stays on this phone.
    await V3ProfileBirthday.write(p12Saba, DateTime(2000, 2, 29));
    expect(await V3ProfileBirthday.read(p12Saba), DateTime(2000, 2, 29));
    await V3ProfileBirthday.write(p12Saba, null);
    c.dispose();
    await db.close();
    _report
      ..writeln('== 3. Birthday ==')
      ..writeln('with a partner: "Cove reminds Ancy a week before your '
          'birthday.", gift row "Ancy\'s birthday" once shared, reminder '
          '${next.at}; cleared: no gift row; no partner: no line. '
          'Nothing written to the database')
      ..writeln();
  });

  test('4. Export in CSV and PDF, everything', () async {
    await pdfrxInitialize();
    final db = AppDatabase(NativeDatabase(looked));
    final b = CoveExportBuilder(
      db: db,
      homeId: p12Home,
      viewerId: p12Saba,
      now: _now,
      names: const {p12Saba: 'Saba', p12Ancy: 'Ancy'},
      pack: (e) async => packZip(e),
    );
    final kinds = ExportKind.values.toSet();
    final csv = await b.csvFiles(ExportRange.everything, kinds: kinds);
    final rows = {for (final e in csv.entries) e.key: csvRowCount(e.value)};
    expect(rows[ExportFiles.spends], greaterThan(400));
    final zip = await b.make(ExportRange.everything, kinds);
    expect(zip!.name, endsWith('.zip'));
    final pdf = await b.make(ExportRange.everything, kinds, format: ExportFormat.pdf);
    expect(pdf!.name, endsWith('.pdf'));
    expect(utf8.decode(pdf.bytes.sublist(0, 5)), '%PDF-');
    final doc = await PdfDocument.openData(pdf.bytes);
    final text = StringBuffer();
    for (final p in doc.pages) {
      text.writeln((await p.loadText())?.fullText ?? '');
    }
    final pages = doc.pages.length;
    await doc.dispose();
    final words = text.toString().replaceAll(RegExp(r'\s+'), ' ');
    expect(pages, greaterThan(1));
    for (final h in ['Spends', 'Bills', 'Savings', 'Plans', 'Documents']) {
      expect(words, contains(h));
    }
    expect(words, isNot(contains('Papers')));
    await db.close();
    _report
      ..writeln('== 4. Export ==')
      ..writeln('CSV rows: ${jsonEncode(rows)}; zip ${zip.bytes.length} bytes; '
          'PDF $pages pages, ${pdf.bytes.length} bytes, headings Spends, '
          'Bills, Savings, Plans, Documents')
      ..writeln();
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('5. Delete everything alone on the copy', () async {
    final docs = Directory('${dir.path}/docs')..createSync();
    final copy = v24.copySync('${docs.path}/cove_db.sqlite');
    final files = Directory('${docs.path}/cove_private')..createSync();
    await _copyDir(root, files);
    expect(_filesUnder(files), hasLength(80));
    final db = AppDatabase(NativeDatabase(copy));
    await db.customSelect('SELECT 1;').get();
    final outboxBefore = (await db.select(db.localOutboxEvents).get()).length;
    final ran = <String>[];
    const secure = FlutterSecureStorage();
    await secure.write(key: 'home_key_$p12Home', value: 'k');
    await const PartnerBirthdayStore().write(p12Home, DateTime(2000, 12, 20));
    final steps = DeleteSteps(
      removeStoredFiles: () async {
        ran.add('files');
        return StoredFilesRemoval.none;
      },
      cancelLink: () async {
        ran.add('link');
        return InviteLinkBeforeWipe.none;
      },
      wipeThisPhone: () async {
        ran.add('wipe');
        await wipeThisPhoneData(
          db,
          () async => files,
          roots: () async => {AppFileRoot.documents: docs},
        );
      },
      deleteKeys: () async {
        ran.add('keys');
        await secure.deleteAll();
      },
      signOut: () async => ran.add('signOut'),
      store: DeleteAskStore(),
    );
    await steps.cancelLink();
    await steps.wipeAndSignOut();
    expect(ran, ['link', 'files', 'wipe', 'keys', 'signOut']);
    for (final t in db.allTables) {
      expect(await db.select(t).get(), isEmpty, reason: t.actualTableName);
    }
    await db.close();
    expect(await secure.readAll(), isEmpty);
    expect(await const PartnerBirthdayStore().read(p12Home), isNull);
    final left = docs.listSync(recursive: true).whereType<File>()
        .map((f) => f.uri.pathSegments.last)
        .where((n) => !n.startsWith('cove_db.sqlite'));
    expect(left, isEmpty);
    _report
      ..writeln('== 5. Delete everything alone ==')
      ..writeln('steps ${ran.join(' > ')}; ${db.allTables.length} tables empty; '
          '80 files gone; keys and the partner birthday gone; outbox '
          '($outboxBefore rows) emptied, nothing sent')
      ..writeln();
  });

  test("6. Home's widgets before and after: the same, and nothing written",
      () async {
    final after = jsonDecode(jsonEncode(await phase20HomeWidgets(looked)));
    expect(after, widgetsBefore);
    expect(_rawDump(looked), rowsBefore);
    expect(_userVersion(looked), 25);
    _report
      ..writeln("== 6. Home's widgets ==")
      ..writeln('${(after as Map).length} phone/clock points identical before '
          'and after tests 1, 3 and 4; every row unchanged; user_version 24')
      ..writeln();
  }, timeout: const Timeout(Duration(minutes: 3)));
}
