// V3.9f item 1 (PROPOSED d25): the hidden way back to v2.
// Seven taps on the version tag in About ask "Use the old Cove on this
// phone"; yes turns the v3 flag off. The v2 Profile's "Try the new Cove"
// turns it on again. A v21 database written by v3 reads the same in v2 and
// again in v3: every list, spend, bill, habit and paper, every row of every
// table.
import 'dart:io';

import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/backup/drive_backup_controller.dart';
import 'package:cove/features/changelog/changelog_screen.dart';
import 'package:cove/features/profile/profile_screen.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/more/profile/v3_old_cove_switch.dart';
import 'package:cove/v3/more/profile/v3_about_page.dart';
import 'package:cove/v3/more/profile/v3_more_settings_page.dart';
import 'package:cove/v3/more/profile/v3_profile_page.dart';
import 'package:cove/v3/more/profile/v3_profile_sheets.dart';
import 'package:cove/v3/shell/v3_shell_flag.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_profile_golden_test.dart' show profileOverrides;
import '../helpers/fake_backup_remote.dart';

const String _home = 'home_1';
const String _you = 'user_saba';
const String _ancy = 'user_ancy';

int _sec(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;

/// What a v3 phone holds at v21: v2 records plus the v3 columns and tables.
Future<void> _seedV3(AppDatabase db) async {
  Future<void> ins(String sql, List<Object?> args) =>
      db.customStatement(sql, args);
  final made = DateTime(2026, 6, 1, 21);
  await ins(
    'INSERT INTO local_homes (id, name, created_at, created_by) VALUES (?, ?, ?, ?)',
    [_home, 'Our home', _sec(made), _you],
  );
  // Lists: ordered by v3, one archived by v3.
  final lists = [
    ('l_general', 'General', 0, false),
    ('l_goa', 'Goa packing', 1, false),
    ('l_wedding', 'Wedding', 2, true),
  ];
  for (final (id, name, order, archived) in lists) {
    await ins(
      'INSERT INTO local_lists (id, home_id, name, is_archived, sort_order, created_at, created_by) '
      'VALUES (?, ?, ?, ?, ?, ?, ?)',
      [id, _home, name, archived ? 1 : 0, order, _sec(made), _you],
    );
  }
  for (var i = 0; i < 12; i++) {
    await ins(
      'INSERT INTO local_list_items (id, home_id, list_id, title, is_completed, '
      'created_at, created_by, owner, sort_order, estimate_minutes) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        'item_$i',
        _home,
        lists[i % 3].$1,
        'Thing $i',
        i % 4 == 0 ? 1 : 0,
        _sec(made.add(Duration(hours: i))),
        i.isEven ? _you : _ancy,
        i.isEven ? _you : _ancy,
        i,
        i % 3 == 0 ? 15 : null,
      ],
    );
  }
  // Spends, with the v3 account column.
  for (var i = 0; i < 20; i++) {
    await ins(
      'INSERT INTO local_expenses (id, home_id, title, amount, paid_by, expense_date, '
      'category, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [
        'exp_$i',
        _home,
        'Spend $i',
        250.0 + i * 41.5,
        i.isEven ? _you : _ancy,
        _sec(DateTime(2026, 11, 1).add(Duration(days: i))),
        const ['groceries', 'eatingOut', 'fuel', 'home'][i % 4],
        _sec(DateTime(2026, 11, 1).add(Duration(days: i))),
      ],
    );
  }
  // Bills and a loan, with the v3 bill columns.
  for (final (id, name, kind, due) in const [
    ('sub_rent', 'Rent', 'bill', 1),
    ('sub_net', 'Internet', 'bill', 12),
    ('sub_car', 'Car loan', 'loan', 5),
  ]) {
    await ins(
      'INSERT INTO local_subscriptions (id, home_id, name, amount, currency, billing_cycle, '
      'next_billing_date, created_at, kind, due_day, marked_how, who_pays) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        id,
        _home,
        name,
        12000.0 + due,
        'INR',
        'monthly',
        _sec(DateTime(2026, 12, due)),
        _sec(made),
        kind,
        due,
        'manual',
        'both',
      ],
    );
  }
  // Habits with check-ins and a v3 rest day.
  for (final (id, cadence) in const [('h_walk', 'daily'), ('h_read', 'weekly:6')]) {
    await ins(
      'INSERT INTO local_habits (id, home_id, name, cadence, target_days_per_week, '
      'created_at, created_by, started_on) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [id, _home, id, cadence, 7, _sec(made), _you, '2026-06-01'],
    );
  }
  for (var d = 1; d <= 10; d++) {
    await ins(
      'INSERT INTO local_habit_checkins (id, home_id, habit_id, checkin_date, member_id, created_at) '
      'VALUES (?, ?, ?, ?, ?, ?)',
      [
        'ci_$d',
        _home,
        'h_walk',
        '2026-11-${d.toString().padLeft(2, '0')}',
        _you,
        _sec(DateTime(2026, 11, d, 7)),
      ],
    );
  }
  await ins(
    'INSERT INTO local_habit_rest_days (home_id, habit_id, member_id, date, used_at) VALUES (?, ?, ?, ?, ?)',
    [_home, 'h_walk', _you, '2026-11-11', _sec(DateTime(2026, 11, 11, 9))],
  );
  // Papers (v3 only), one shared and one "just me".
  const folder = 'f_insurance';
  await ins(
    'INSERT INTO local_doc_folders (id, home_id, name, sort_order, is_default) VALUES (?, ?, ?, ?, ?)',
    [folder, _home, 'Insurance', 0, 1],
  );
  for (final (id, vis) in const [('p_ins', 'shared'), ('p_pass', 'just_me')]) {
    await ins(
      'INSERT INTO local_papers (id, home_id, folder_id, name, owner_member_id, visibility, '
      'created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [id, _home, folder, id, _you, vis, _sec(made), _sec(made)],
    );
  }
}

Future<Map<String, List<Map<String, Object?>>>> _dump(AppDatabase db) async {
  final tables = [
    for (final r in await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type='table' "
          "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%' ORDER BY name;",
        )
        .get())
      r.read<String>('name'),
  ];
  return {
    for (final t in tables)
      t: [
        for (final r
            in await db.customSelect('SELECT * FROM "$t" ORDER BY rowid;').get())
          r.data,
      ],
  };
}

/// Opens the file the way the app does on a start: the same `AppDatabase`,
/// whichever shell the flag picks, and the sync engine's start-up purge.
Future<AppDatabase> _open(File file) async {
  final db = AppDatabase(NativeDatabase(file));
  await db.purgeOrphanedAndArchivedListItems();
  return db;
}

Future<void> _pumpProfile(WidgetTester tester) async {
  await loadV3GoldenAssets(tester);
  await tester.binding.setSurfaceSize(const Size(393, 2600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: profileOverrides(),
      child: MediaQuery(
        data: const MediaQueryData(size: Size(393, 2600), disableAnimations: true),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: CoveTheme.lightTheme,
          home: const V3ToastHost(autoDismiss: false, child: V3ProfilePage()),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapVersion(WidgetTester tester, int times) async {
  for (var i = 0; i < times; i++) {
    await tester.tap(find.byKey(ChangelogScreen.versionKey));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
}

bool _flag(WidgetTester tester, Type on) => ProviderScope.containerOf(
  tester.element(find.byType(on).first),
).read(v3ShellProvider);

/// V3.20e: About Cove is in Profile › More settings; V3.20f: the version
/// tag with the hidden seven taps is on About › What's new.
Future<void> _tapAbout(WidgetTester tester) async {
  final more = find.byKey(V3ProfilePage.rowKey(V3ProfileRow.moreSettings));
  await tester.ensureVisible(more);
  await tester.pumpAndSettle();
  await tester.tap(more);
  await tester.pumpAndSettle();
  final about = find.byKey(V3MoreSettingsPage.rowKey(V3MoreSettingsRow.about));
  await tester.ensureVisible(about);
  await tester.pumpAndSettle();
  await tester.tap(about);
  await tester.pumpAndSettle();
  // V3.20f: About shows the way back as a row too (change 56).
  expect(find.byKey(V3AboutPage.oldCoveKey), findsOneWidget);
  await tester.tap(find.byKey(V3AboutPage.rowKey(V3AboutRow.whatsNew)));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues(<String, Object>{
      V3ShellFlagNotifier.prefKey: true,
    });
    V3ShellFlagNotifier.cachedInitialValue = true;
  });
  tearDown(V3ShellFlagNotifier.resetTestState);

  group('the switch', () {
    testWidgets('no words on Profile or What\'s new; the tag is hidden', (
      tester,
    ) async {
      await _pumpProfile(tester);
      expect(find.textContaining('old Cove'), findsNothing);
      await _tapAbout(tester);
      expect(find.byType(ChangelogScreen), findsOneWidget);
      expect(find.textContaining('old Cove'), findsNothing);
      // The tag carries no tap action for a screen reader.
      final handle = tester.ensureSemantics();
      expect(
        tester.getSemantics(find.byKey(ChangelogScreen.versionKey)),
        isNot(matchesSemantics(hasTapAction: true)),
      );
      handle.dispose();
    });

    testWidgets('seven taps, a plain confirm, Cancel keeps v3; yes turns the '
        'flag off and goes back to the first screen', (tester) async {
      await _pumpProfile(tester);
      expect(_flag(tester, V3ProfilePage), isTrue);
      await _tapAbout(tester);

      await _tapVersion(tester, 6);
      expect(find.byKey(V3ProfileConfirmSheet.sheetKey), findsNothing);
      await _tapVersion(tester, 1);
      expect(find.byKey(V3ProfileConfirmSheet.sheetKey), findsOneWidget);
      // V3.14a: a centred pop-up with the words of Figma 692:47368.
      expect(find.byType(V3ConfirmPopup), findsOneWidget);
      expect(find.byType(V3Sheet), findsNothing);
      expect(
        find.text(V3OldCoveSwitch.question.toUpperCase()),
        findsOneWidget,
      );
      expect(find.text(V3OldCoveSwitch.line), findsOneWidget);
      expect(find.text('Use the old Cove'), findsOneWidget);
      expect(find.text('Stay'), findsOneWidget);

      await tester.tap(find.byKey(V3ProfileConfirmSheet.keepKey));
      await tester.pumpAndSettle();
      expect(_flag(tester, ChangelogScreen), isTrue);

      await _tapVersion(tester, 7);
      await tester.tap(find.byKey(V3ProfileConfirmSheet.confirmKey));
      await tester.pumpAndSettle();
      expect(find.byType(ChangelogScreen), findsNothing);
      expect(_flag(tester, V3ProfilePage), isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(V3ShellFlagNotifier.prefKey), isFalse);
    });

    testWidgets('the old Profile switches forward again', (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        V3ShellFlagNotifier.prefKey: false,
      });
      V3ShellFlagNotifier.cachedInitialValue = false;
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [backupRemoteProvider.overrideWithValue(FakeBackupRemote())],
          child: MaterialApp(
            theme: CoveTheme.lightTheme,
            home: Scaffold(
              body: ProfileScreen(
                initialProfile: const UserProfileState(
                  displayName: 'Saba',
                  email: 'saba@example.com',
                  hasCustomName: true,
                ),
                initialHome: LocalHome(
                  id: _home,
                  name: 'Our home',
                  currency: 'INR',
                  createdAt: DateTime(2026, 6, 1),
                  createdBy: _you,
                ),
                initialHomes: const [],
                initialDriveBackupState: const DriveBackupState(isLoaded: true),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(_flag(tester, ProfileScreen), isFalse);
      final toggle = find.byKey(const ValueKey('profile_try_v3_shell_toggle'));
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(_flag(tester, ProfileScreen), isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(V3ShellFlagNotifier.prefKey), isTrue);
    });
  });

  group('the tap counter (V3.10g, finding 11)', () {
    Future<void> openAbout(WidgetTester tester) async {
      await _pumpProfile(tester);
      await _tapAbout(tester);
    }

    Future<void> tapOnce(WidgetTester tester) async {
      await tester.tap(find.byKey(ChangelogScreen.versionKey));
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('quiet for two taps, then counts down in place, one toast, '
        'and the seventh opens the confirm', (tester) async {
      await openAbout(tester);
      await tapOnce(tester);
      await tapOnce(tester);
      expect(find.byType(V3Toast), findsNothing);
      for (final left in [4, 3, 2]) {
        await tapOnce(tester);
        expect(find.byType(V3Toast), findsOneWidget);
        expect(find.text('$left more taps to use the old Cove'), findsOneWidget);
      }
      await tapOnce(tester);
      expect(find.byType(V3Toast), findsOneWidget);
      expect(find.text('1 more tap to use the old Cove'), findsOneWidget);
      expect(find.byKey(V3ProfileConfirmSheet.sheetKey), findsNothing);
      await tapOnce(tester);
      await tester.pumpAndSettle();
      expect(find.byType(V3Toast), findsNothing);
      expect(find.byKey(V3ProfileConfirmSheet.sheetKey), findsOneWidget);
      await tester.tap(find.byKey(V3ProfileConfirmSheet.keepKey));
      await tester.pumpAndSettle();
    });

    testWidgets('the count starts again after a pause', (tester) async {
      await openAbout(tester);
      for (var i = 0; i < 5; i++) {
        await tapOnce(tester);
      }
      expect(find.text('2 more taps to use the old Cove'), findsOneWidget);
      await tester.pump(V3OldCoveSwitch.resetAfter);
      await tester.pumpAndSettle();
      expect(find.byType(V3Toast), findsNothing);
      // Two more taps would have opened it; after the pause they are quiet.
      await tapOnce(tester);
      await tapOnce(tester);
      expect(find.byKey(V3ProfileConfirmSheet.sheetKey), findsNothing);
      expect(find.byType(V3Toast), findsNothing);
      await tapOnce(tester);
      expect(find.text('4 more taps to use the old Cove'), findsOneWidget);
      await tester.pump(V3OldCoveSwitch.resetAfter);
      await tester.pumpAndSettle();
    });

    testWidgets('a screen reader hears nothing before the confirm', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await openAbout(tester);
      for (var i = 0; i < 4; i++) {
        await tapOnce(tester);
      }
      expect(find.byType(V3Toast), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('more tap')), findsNothing);
      expect(
        find.descendant(
          of: find.byType(V3Toast),
          matching: find.byWidgetPredicate(
            (w) => w is Semantics && (w.properties.liveRegion ?? false),
          ),
        ),
        findsNothing,
      );
      await tester.pump(V3OldCoveSwitch.resetAfter);
      await tester.pumpAndSettle();
      handle.dispose();
    });

    testWidgets('200 percent text and Reduce Motion: the toast fits, no '
        'motion', (tester) async {
      await loadV3GoldenAssets(tester);
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: profileOverrides(),
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 568),
              textScaler: TextScaler.linear(2),
              disableAnimations: true,
            ),
            child: MaterialApp(
              theme: CoveTheme.lightTheme,
              home: Builder(
                builder: (context) => V3ToastHost(
                  child: ChangelogScreen(onVersionTap: V3OldCoveSwitch().tap),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        await tapOnce(tester);
      }
      expect(find.text('4 more taps to use the old Cove'), findsOneWidget);
      expect(tester.takeException(), isNull);
      // The toast has no animation: one frame shows it in place.
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pump(V3OldCoveSwitch.resetAfter);
      await tester.pumpAndSettle();
    });
  });

  test('a v21 database written by v3 opens in v2 with every list, spend, '
      'bill, habit and paper, and back in v3 nothing is lost', () async {
    final dir = await Directory.systemTemp.createTemp('cove_v39f_');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/cove_db.sqlite');

    // v3 writes.
    var db = AppDatabase(NativeDatabase(file));
    await _seedV3(db);
    final written = await _dump(db);
    await db.close();

    // Flag off: v2 opens the same file. No migration, nothing changes.
    db = await _open(file);
    expect(db.schemaVersion, 24);
    expect(
      (await db.customSelect('PRAGMA user_version;').getSingle())
          .read<int>('user_version'),
      24,
    );
    expect(await _dump(db), equals(written));
    // v2's own readers.
    expect((await db.getLists(_home)).map((l) => l.name), [
      'General',
      'Goa packing',
    ]);
    expect(await db.getListItems(_home, 'l_general'), hasLength(4));
    expect(await db.getAllHomeListItems(_home), hasLength(8));
    expect(await db.getExpenses(_home), hasLength(20));
    expect(await db.getSubscriptions(_home), hasLength(3));
    expect(await db.getHabits(_home), hasLength(2));
    expect(await db.getPapers(_home), hasLength(2));
    // v2 hides the archived list but keeps it and its to-dos.
    final archived = await db.watchArchivedLists(_home).first;
    expect(archived.single.$1.name, 'Wedding');
    expect(archived.single.$2, 4);
    await db.close();

    // Flag on again: v3 reads the very same rows.
    db = await _open(file);
    expect(await _dump(db), equals(written));
    var rows = 0;
    for (final t in written.values) {
      rows += t.length;
    }
    expect(rows, greaterThan(50));
    await db.close();
  });
}
