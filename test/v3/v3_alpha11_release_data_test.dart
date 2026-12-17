// V3.20k item 2: the 3.1.0-alpha.11 real-data check. No phone database was
// read: the realistic v23 phone is V3.20j's (`phase20V23File`: Phase 17's
// lived-in v2 and v3 data opened at v23, the alpha.9 and alpha.10 rows, 90
// days of Activity, every paper file and Mood attachment sealed on disk, the
// Phase 18 first-run pass run), with the alpha.10 profile name and photo in
// the phone's preferences.
// 1. Nothing lost: a copy opens at v24 (V3.20g's local table); every row of
//    every v23 table and every file is the same.
// 2. The privacy switches with old data: each switch off writes one silent
//    `share_setting_changed` and nothing else; no old row (shared or not)
//    changes; Home's widgets are the same before, with every switch off, and
//    after they are back on.
// 3. Profile and every More settings page draw the old data (Activity reads
//    the 90 old days); About reads the new version.
// 4. Delete everything alone on the copy (the steps that run with no
//    partner, the same as Delete only on this phone): every table and every
//    file gone, keys gone, nothing sent.
// 5. The first-open pages on a fresh database: About you, Invite your
//    partner, then Profile, More settings, Privacy and Activity, empty.
//    (The flow across two phones is `v3_phase20_e2e_test.dart`, groups 1 to 3.)
// The words on each screen go to build/reports/V3.20k_real_data.txt; with
// COVE_SHOTS=1 a PNG of each, 393 wide, goes to build/compare/V3.20k/real_data/.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cove/core/storage/app_file_stores.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/backup/drive_backup_controller.dart';
import 'package:cove/features/changelog/changelog_models.dart' show kCoveCurrentBuildNumber;
import 'package:cove/features/home/home_controller.dart';
import 'package:cove/features/profile/delete_data_dialog.dart'
    show InviteLinkBeforeWipe, wipeThisPhoneData;
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/delete_ask.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/share_gate.dart';
import 'package:cove/v3/home/home_headline.dart' show homeClockNowProvider;
import 'package:cove/v3/joining/v3_about_you_screen.dart';
import 'package:cove/v3/joining/v3_invite_screen.dart';
import 'package:cove/v3/more/files/file_sync_service.dart' show StoredFilesRemoval;
import 'package:cove/v3/more/more_page_providers.dart';
import 'package:cove/v3/more/profile/delete_ask_flow.dart';
import 'package:cove/v3/more/profile/v3_about_page.dart';
import 'package:cove/v3/more/profile/v3_activity_page.dart';
import 'package:cove/v3/more/profile/v3_more_settings_page.dart';
import 'package:cove/v3/more/profile/v3_profile_page.dart';
import 'package:cove/v3/more/profile/v3_profile_pages.dart';
import 'package:cove/v3/privacy/share_providers.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart' as raw;

import '../golden/golden_harness.dart';
import '../helpers/phase12_figures.dart';
import 'joining_harness.dart';
import 'v3_phase20_release_data_test.dart' show phase20HomeWidgets, phase20V23File;

final bool _shots = Platform.environment['COVE_SHOTS'] == '1';
final DateTime _now = DateTime(2026, 12, 13, 10);
const Size _size = Size(393, 852);
final StringBuffer _report = StringBuffer();

const Map<String, Object> _alpha10Profile = {
  'cove_user_display_name': 'Saba',
  'cove_user_avatar_url': '',
  'cove_user_use_initials': true,
};

typedef _Dump = Map<String, List<String>>;

_Dump _rawDump(String path) {
  final db = raw.sqlite3.open(path);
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
        t: [for (final row in db.select('SELECT * FROM "$t"')) row.values.join('|')]..sort(),
    };
  } finally {
    db.close();
  }
}

int _userVersion(String path) {
  final db = raw.sqlite3.open(path);
  try {
    return db.select('PRAGMA user_version').first.values.first as int;
  } finally {
    db.close();
  }
}

Map<String, String> _filesUnder(Directory root) => {
  for (final f in root.listSync(recursive: true).whereType<File>())
    f.path.substring(root.path.length): f.readAsBytesSync().join(','),
};

/// Tables whose rows differ between [a] and [b], with what was added.
Map<String, List<String>> _changed(_Dump a, _Dump b) => {
  for (final t in {...a.keys, ...b.keys})
    if (!_same(a[t] ?? const [], b[t] ?? const []))
      t: [for (final r in b[t] ?? const <String>[]) if (!(a[t] ?? const []).contains(r)) r],
};

bool _same(List<String> a, List<String> b) =>
    a.length == b.length && Iterable<int>.generate(a.length).every((i) => a[i] == b[i]);

Future<void> _copyDir(Directory from, Directory to) async {
  for (final f in from.listSync(recursive: true).whereType<File>()) {
    final out = File('${to.path}${f.path.substring(from.path.length)}');
    out.parent.createSync(recursive: true);
    f.copySync(out.path);
  }
}

class _Backup extends DriveBackupController {
  @override
  DriveBackupState build() => DriveBackupState(
    isLoaded: true,
    isConnected: true,
    accountEmail: 'saba@example.com',
    hasPassphrase: true,
    lastBackupAt: DateTime(2026, 12, 13, 2, 14),
  );
}

/// The pages' fakes that do not touch the data: the Invite code, Drive.
List<Override> _pageFakes(JoinScript script) => [
  homeControllerProvider.overrideWith((ref) => FakeHomeController(ref, script)),
  driveBackupProvider.overrideWith(_Backup.new),
  v3MoreShowUnshippedProvider.overrideWithValue(true),
];

Future<void> _wait(WidgetTester tester, {int tries = 20}) async {
  for (var i = 0; i < tries; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  if (!_shots) return;
  final ro = tester.binding.renderViews.first;
  final layer = ro.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(Offset.zero & (ro.size * 2));
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    File('build/compare/V3.20k/real_data/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}

List<String> _words(WidgetTester tester) => [
  for (final r in tester.widgetList<RichText>(find.byType(RichText)))
    if (r.text.toPlainText().trim() case final t
        when t.isNotEmpty && !t.runes.every((c) => c >= 0xE000 && c <= 0xF8FF))
      t.replaceAll('\n', ' '),
];

Future<String> _record(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull, reason: name);
  final words = _words(tester);
  _report
    ..writeln('== $name ==')
    ..writeln(words.join(' | '))
    ..writeln();
  await _shot(tester, name);
  return words.join(' | ');
}

Future<void> _open(WidgetTester tester, ProviderContainer c, Widget page) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 1));
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: CoveTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: V3ToastHost(autoDismiss: false, child: page),
      ),
    ),
  );
  await _wait(tester);
}

void _view(WidgetTester tester) {
  tester.view
    ..physicalSize = _size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory dir;
  late Directory root;
  late File v23;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(Map<String, Object>.of(_alpha10Profile));
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    PendingDeleteService.resetBackgroundIsolateMarkForTest();
    dir = await Directory.systemTemp.createTemp('cove_v320k_');
    root = Directory('${dir.path}/cove_private')..createSync();
    v23 = await phase20V23File(dir, root, 'v23.sqlite');
    // V3.21q: a true v23 phone has no v25 account columns.
    dropV25AccountColumns(v23.path);
  });

  tearDownAll(() async {
    File('build/reports/V3.20k_real_data.txt')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('V3.20k real-data check: the words on each screen\n'
          '(realistic v23 phone opened by this build at $_now, Saba\'s phone; '
          'then a fresh database)\n\n$_report');
    await dir.delete(recursive: true);
  });

  test('1. nothing lost: v23 opens at v24, every row and every file kept', () async {
    final copy = v23.copySync('${dir.path}/lost.sqlite');
    expect(_userVersion(copy.path), 23);
    final before = _rawDump(copy.path);
    final files = _filesUnder(root);
    expect(files, hasLength(80));
    final db = AppDatabase(NativeDatabase(copy));
    expect(db.schemaVersion, 25);
    await db.customSelect('SELECT 1;').get();
    await db.close();
    expect(_userVersion(copy.path), 25);
    final after = _rawDump(copy.path);
    expect(after.keys.toSet(), {...before.keys, 'local_unshared_entries'});
    // V3.21q: the v25 step adds three null account columns, nothing else.
    final kept = {
      ...before,
      'local_accounts': [
        for (final r in before['local_accounts']!) '$r|null|null|null',
      ]..sort(),
    };
    expect(_changed(kept, after), isEmpty);
    expect(after['local_unshared_entries'], isEmpty);
    expect(_filesUnder(root), files);
    _report
      ..writeln('== 1. nothing lost ==')
      ..writeln('user_version 23 -> 24; ${before.length} v23 tables, '
          '${before.values.fold<int>(0, (n, r) => n + r.length)} rows, all identical; '
          '${files.length} files byte-identical')
      ..writeln();
  });

  test('2. the privacy switches with old data: nothing already shared changes; '
      "Home's widgets the same before, with every switch off, and after", () async {
    final copy = v23.copySync('${dir.path}/switches.sqlite');
    // Opened once by this build, so the dumps compare v24 with v24.
    final first = AppDatabase(NativeDatabase(copy));
    await first.customSelect('SELECT 1;').get();
    await first.close();
    final widgetsBefore = await phase20HomeWidgets(copy);
    final before = _rawDump(copy.path);

    Future<void> setAll(bool on) async {
      final db = AppDatabase(NativeDatabase(copy));
      final c = await phase12Container(db, _now);
      c.read(shareSwitchesProvider);
      // The notifier loads this phone's switches a moment after it builds.
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      for (final k in ShareKind.values) {
        await c.read(shareSwitchesProvider.notifier).set(k, on);
      }
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      c.dispose();
      await db.close();
    }

    await setAll(false);
    expect([for (final k in ShareKind.values) (await ShareSwitches.load()).isOn(k)],
        everyElement(isFalse));
    final off = _rawDump(copy.path);
    final changedOff = _changed(before, off);
    // Only the outbox grew: one silent switch event per kind, {kind, on}.
    expect(changedOff.keys.toSet().difference({'local_outbox_events', 'local_applied_events'}),
        isEmpty, reason: '$changedOff');
    final sent = changedOff['local_outbox_events'] ?? const <String>[];
    expect(sent, hasLength(ShareKind.values.length));
    expect(sent, everyElement(contains(ShareGate.settingChangedEvent)));
    // Every old row is still there as it was.
    for (final t in before.keys) {
      expect(off[t]!.toSet().containsAll(before[t]!), isTrue, reason: t);
    }
    final widgetsOff = await phase20HomeWidgets(copy);
    expect(widgetsOff, widgetsBefore, reason: 'a switch off changed an old figure');

    await setAll(true);
    expect((await ShareSwitches.load()).anyOff, isFalse);
    final widgetsAfter = await phase20HomeWidgets(copy);
    expect(widgetsAfter, widgetsBefore);
    final on = _rawDump(copy.path);
    for (final t in before.keys) {
      expect(on[t]!.toSet().containsAll(before[t]!), isTrue, reason: t);
    }
    expect(on['local_unshared_entries'], isEmpty, reason: 'nothing was made while off');
    expect(_changed(off, on)['local_outbox_events'], hasLength(ShareKind.values.length));
    _report
      ..writeln('== 2. privacy switches on old data ==')
      ..writeln('off: ${sent.length} share_setting_changed rows added, no old row changed; '
          'on again: ${sent.length} more; '
          'Home widgets at ${widgetsBefore.length} phone/clock points: before == off == after on')
      ..writeln();
  });

  testWidgets('3. Profile and every More settings page draw the old data', (tester) async {
    _view(tester);
    await loadV3GoldenAssets(tester);
    late AppDatabase db;
    late ProviderContainer c;
    late File copy;
    late _Dump before;
    await tester.runAsync(() async {
      copy = v23.copySync('${dir.path}/pages.sqlite');
      final first = AppDatabase(NativeDatabase(copy));
      await first.customSelect('SELECT 1;').get();
      await first.close();
      before = _rawDump(copy.path);
      db = AppDatabase(NativeDatabase(copy));
      c = await phase12Container(db, _now, extra: _pageFakes(JoinScript()));
    });

    await _open(tester, c, const V3ProfilePage(hasBottomNav: false));
    final profile = await _record(tester, 'profile');
    expect(profile, contains('Saba'));
    expect(profile, contains('More settings'));

    final pages = <String, Widget>{
      'more_settings': const V3MoreSettingsPage(),
      'notifications': const V3NotificationsPage(),
      'reminders': const V3RemindersPage(),
      'activity': const V3ActivityPage(),
      'backup': const V3BackupPage(),
      'about': const V3AboutPage(),
      'privacy': const V3PrivacyPage(),
      'pair_a_device': V3InviteScreen(payload: kJoinPayload),
    };
    final words = <String, String>{};
    for (final e in pages.entries) {
      await _open(tester, c, e.value);
      words[e.key] = await _record(tester, e.key);
    }
    expect(words['more_settings'], contains('Version ${v3DisplayVersion()}'));
    expect(words['about'], contains('Version ${v3DisplayVersion()} ($kCoveCurrentBuildNumber)'));
    expect(find.byKey(V3ActivityPage.emptyKey), findsNothing);
    expect(words['backup'], contains('Back up now'));
    for (final k in ShareKind.values) {
      await _open(tester, c, const V3PrivacyPage());
      expect(find.byKey(V3PrivacyPage.switchKey(k)), findsOneWidget, reason: k.name);
    }
    // Currency, from More settings.
    await _open(tester, c, const V3MoreSettingsPage());
    await tester.tap(find.byKey(V3MoreSettingsPage.rowKey(V3MoreSettingsRow.currency)));
    await _wait(tester);
    await _record(tester, 'currency');
    expect(find.text('CURRENCY'), findsOneWidget);

    // Activity reads the old 90 days; looking wrote nothing.
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      c.dispose();
      await db.close();
      expect(_changed(before, _rawDump(copy.path)), isEmpty);
    });
  });

  test('4. Delete everything alone on the copy: every table and file gone, '
      'keys gone, nothing sent', () async {
    final docs = Directory('${dir.path}/docs')..createSync();
    final copy = v23.copySync('${docs.path}/cove_db.sqlite');
    final files = Directory('${docs.path}/cove_private')..createSync();
    await _copyDir(root, files);
    expect(_filesUnder(files), hasLength(80));
    final db = AppDatabase(NativeDatabase(copy));
    await db.customSelect('SELECT 1;').get();
    final outboxBefore = (await db.select(db.localOutboxEvents).get()).length;
    final ran = <String>[];
    const secure = FlutterSecureStorage();
    await secure.write(key: 'home_key_$p12Home', value: 'k');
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
    expect(outboxBefore, greaterThan(0));
    for (final t in db.allTables) {
      expect(await db.select(t).get(), isEmpty, reason: t.actualTableName);
    }
    await db.close();
    expect(await secure.readAll(), isEmpty);
    // The database file stays (emptied in place); nothing else is left.
    final left = docs.listSync(recursive: true).whereType<File>()
        .map((f) => f.uri.pathSegments.last)
        .where((n) => !n.startsWith('cove_db.sqlite'));
    expect(left, isEmpty);
    expect(_rawDump(copy.path).values.every((r) => r.isEmpty), isTrue);
    _report
      ..writeln('== 4. Delete everything alone ==')
      ..writeln('steps ${ran.join(' > ')}; ${db.allTables.length} tables empty; '
          '80 files gone; keys gone; outbox emptied ($outboxBefore rows), nothing sent')
      ..writeln();
  });

  testWidgets('5. a fresh database: About you, Invite your partner, then the '
      'Profile pages, empty', (tester) async {
    _view(tester);
    await loadV3GoldenAssets(tester);
    late AppDatabase db;
    late ProviderContainer c;
    await tester.runAsync(() async {
      final f = File('${dir.path}/fresh.sqlite');
      db = AppDatabase(NativeDatabase(f));
      await db.customSelect('SELECT 1;').get();
      expect(_userVersion(f.path), 25);
      c = ProviderContainer(overrides: [
        appDatabaseProvider.overrideWithValue(db),
        homeClockNowProvider.overrideWithValue(_now),
        ...joiningOverrides(JoinScript(), partner: null),
        v3MoreShowUnshippedProvider.overrideWithValue(true),
      ]);
    });
    final fresh = <String, Widget>{
      'fresh_about_you': const V3AboutYouScreen(),
      'fresh_invite': V3InviteScreen(payload: kJoinPayload),
      'fresh_profile': const V3ProfilePage(hasBottomNav: false),
      'fresh_more_settings': const V3MoreSettingsPage(),
      'fresh_privacy': const V3PrivacyPage(),
      'fresh_activity': const V3ActivityPage(),
    };
    final words = <String, String>{};
    for (final e in fresh.entries) {
      await _open(tester, c, e.value);
      words[e.key] = await _record(tester, e.key);
    }
    expect(find.byKey(V3ActivityPage.emptyKey), findsOneWidget);
    expect(words['fresh_invite'], isNot(contains('Ancy')));
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      c.dispose();
      await db.close();
    });
  });
}
