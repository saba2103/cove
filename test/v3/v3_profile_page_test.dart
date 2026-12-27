import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/notifications/notification_copy.dart' show DecryptedEvent;
import 'package:cove/features/notifications/notification_models.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/quiet_hours.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/share_gate.dart';
import 'package:cove/v3/privacy/share_providers.dart';
import 'package:cove/v3/add/v3_inline_mono_text.dart';
import 'package:flutter/rendering.dart'
    show DebugSemanticsDumpOrder, SemanticsNode;
import 'package:cove/features/profile/edit_profile_dialog.dart'
    show profilePhotoUploaderProvider;
import 'package:cove/v3/income/v3_income_pickers.dart'
    show V3IncomeDatePickerSheet;
import 'package:cove/features/roadmap/roadmap_screen.dart';
import 'package:cove/v3/more/profile/v3_categories_page.dart';
import 'package:cove/v3/more/profile/v3_more_settings_page.dart';
import 'package:cove/v3/more/profile/v3_profile_page.dart';
import 'package:cove/v3/more/v3_more_page.dart' show v3MoreProfileLine;
import 'package:cove/v3/more/profile/v3_profile_pages.dart';
import 'package:cove/v3/more/profile/v3_profile_sheets.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/notifications/notification_pipeline_test.dart'
    show FakeNotificationSink;
import '../golden/golden_harness.dart';
import '../golden/v3_profile_golden_test.dart';

Future<void> _pump(
  WidgetTester tester,
  List<Override> overrides, {
  Widget home = const V3ProfilePage(),
  Size size = const Size(393, 852),
  double textScale = 1.0,
}) async {
  await loadV3GoldenAssets(tester);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: overrides,
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: CoveTheme.lightTheme,
          home: V3ToastHost(autoDismiss: false, child: home),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openEdit(WidgetTester tester) async {
  await tester.tap(find.byKey(V3ProfilePage.editKey));
  await tester.pumpAndSettle();
}

Future<void> _tapRow(WidgetTester tester, V3ProfileRow row) async {
  final f = find.byKey(V3ProfilePage.rowKey(row));
  await tester.scrollUntilVisible(
    f,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  // V3.21d: the last reveal keeps the row clear of the pinned top row.
  await tester.pump();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _tapSetting(WidgetTester tester, V3MoreSettingsRow row) async {
  await _tapRow(tester, V3ProfileRow.moreSettings);
  final f = find.byKey(V3MoreSettingsPage.rowKey(row));
  await tester.scrollUntilVisible(
    f,
    200,
    scrollable: find.byType(Scrollable).last,
  );
  await tester.pump();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Every v2 setting (`ProfileScreen`, v2) and where it lives now: a Profile
/// row, a More settings row (V3.20e moved them), or the photo. "Switch
/// Home" is gone: one Cove per couple (change 56).
final Map<String, Object> kV2SettingsInV3 = {
  'Edit profile (name and photo)': V3ProfilePage.editKey,
  'Currency': V3MoreSettingsRow.currency,
  'Monthly budget': V3ProfileRow.month,
  'Notifications: Lists': V3MoreSettingsRow.notifications,
  'Notifications: Expenses': V3MoreSettingsRow.notifications,
  'Notifications: Commitments': V3MoreSettingsRow.notifications,
  'Notifications: Habits': V3MoreSettingsRow.notifications,
  'Notifications: Calendar': V3MoreSettingsRow.notifications,
  'Check-in reminders': V3ProfileRow.reminders,
  'Backup: Google Drive': V3MoreSettingsRow.backup,
  'Backup: Recovery passphrase': V3MoreSettingsRow.backup,
  'Backup: Last backup': V3MoreSettingsRow.backup,
  'Backup: Backup window': V3MoreSettingsRow.backup,
  'Backup: Restore': V3MoreSettingsRow.backup,
  'Backup: Back up now': V3MoreSettingsRow.backup,
  'Household: Our home (and Pets)': V3ProfileRow.home,
  'Household: Pair a new phone': V3MoreSettingsRow.pairDevice,
  "About: What's new": V3MoreSettingsRow.about,
  'About: Roadmap and wishlist': V3MoreSettingsRow.roadmap,
  'About: How Cove keeps this private': V3MoreSettingsRow.howPrivate,
  'Account: Sign out': V3ProfileRow.signOut,
  'Account: Leave Home': V3ProfileRow.leaveHome,
  'Account: Delete local data': V3ProfileRow.deleteEverything,
};

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(<String, Object>{
      'cove_quiet_hours_on_v1': true,
    });
  });

  group('The frame (692:13188)', () {
    testWidgets('head, groups, rows and foot line', (tester) async {
      await _pump(tester, profileOverrides(), size: const Size(393, 2400));
      expect(find.text('Saba'), findsOneWidget);
      expect(
        tester.widget<V3InlineMonoText>(find.byKey(V3ProfilePage.sinceKey)).text,
        'On Cove with Ancy since Jun 2026',
      );
      expect(find.byKey(V3ProfilePhoto.pencilKey), findsOneWidget);
      for (final s in ['Cove', 'Money and time', 'Settings', 'Your data']) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
      // The "You" and "Home" groups are gone (changes 41, 51).
      for (final s in ['You', 'Home']) {
        expect(find.text(s), findsNothing, reason: s);
      }
      for (final t in [
        'You and Ancy',
        'Privacy',
        'Reminders',
        'Categories',
        'Month',
        'More settings',
        'Export',
        'Sign out',
        'Leave this Cove',
        'Delete everything',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(find.text('Invite by link or QR'), findsOneWidget);
      expect(find.text('What Ancy sees, document by document'), findsOneWidget);
      expect(find.text('Quiet from 10 PM to 7 AM'), findsOneWidget);
      expect(
        find.text('Notifications, devices, backup, about'),
        findsOneWidget,
      );
      expect(find.text(kV3ProfileFootLine), findsOneWidget);
      // The order of the frame.
      final y = tester.getTopLeft;
      double at(V3ProfileRow r) => y(find.byKey(V3ProfilePage.rowKey(r))).dy;
      final order = [
        V3ProfileRow.home,
        V3ProfileRow.privacy,
        V3ProfileRow.reminders,
        V3ProfileRow.categories,
        V3ProfileRow.month,
        V3ProfileRow.moreSettings,
        V3ProfileRow.export,
        V3ProfileRow.signOut,
        V3ProfileRow.leaveHome,
        V3ProfileRow.deleteEverything,
      ];
      for (var i = 1; i < order.length; i++) {
        expect(at(order[i]), greaterThan(at(order[i - 1])), reason: '${order[i]}');
      }
    });

    testWidgets('with no partner: Invite your partner, On Cove since', (
      tester,
    ) async {
      await _pump(
        tester,
        profileOverrides(partner: null),
        size: const Size(393, 2400),
      );
      expect(
        tester.widget<V3InlineMonoText>(find.byKey(V3ProfilePage.sinceKey)).text,
        'On Cove since Jun 2026',
      );
      expect(find.text('Invite your partner'), findsOneWidget);
      expect(find.text('Invite by link or QR'), findsOneWidget);
      expect(find.textContaining('Ancy'), findsNothing);
      expect(find.text('Our home'), findsNothing);
      expect(
        find.text('Removes the key and access to this Cove on this phone'),
        findsOneWidget,
      );
    });

    testWidgets('removed rows are gone (V3.20e item 3)', (tester) async {
      await _pump(tester, profileOverrides(homes: 2), size: const Size(393, 2600));
      for (final t in [
        'Your profile',
        'Name, photo, phone',
        'Edit profile',
        'Pair a new phone',
        'Switch home',
        'Notifications',
        'Currency',
        'Activity',
        'Backup and restore',
        'About Cove',
        'Roadmap and wishlist',
        'How Cove keeps this private',
      ]) {
        expect(find.text(t), findsNothing, reason: t);
      }
    });

    testWidgets('V3.14b: Sign out and Leave this Cove sit in Your data, '
        'above Delete everything, which has the bin (692:13181)', (
      tester,
    ) async {
      await _pump(tester, profileOverrides(), size: const Size(393, 2400));
      final signOut = find.byKey(V3ProfilePage.rowKey(V3ProfileRow.signOut));
      final leave = find.byKey(V3ProfilePage.rowKey(V3ProfileRow.leaveHome));
      final delete = find.byKey(
        V3ProfilePage.rowKey(V3ProfileRow.deleteEverything),
      );
      final export = find.byKey(V3ProfilePage.rowKey(V3ProfileRow.export));
      expect(signOut, findsOneWidget);
      expect(leave, findsOneWidget);
      expect(find.text('Sign out'), findsOneWidget);
      expect(find.text('Leave this Cove'), findsOneWidget);
      expect(find.text('Leave home'), findsNothing);
      expect(find.text('Your Cove stays on Ancy’s phone'), findsOneWidget);
      expect(find.text('Stop sharing with Ancy'), findsOneWidget);
      final y = tester.getTopLeft;
      expect(y(export).dy, lessThan(y(signOut).dy));
      expect(y(signOut).dy, lessThan(y(leave).dy));
      expect(y(leave).dy, lessThan(y(delete).dy));
      expect(y(delete).dy, lessThan(y(find.byKey(V3ProfilePage.footKey)).dy));
      expect(
        find.descendant(of: delete, matching: find.byType(V3Icon)),
        findsOneWidget,
      );
    });

    test('since line', () {
      expect(
        v3ProfileSinceLine(partnerName: 'Ancy', since: DateTime(2026, 6, 3)),
        'On Cove with Ancy since Jun 2026',
      );
      expect(
        v3ProfileSinceLine(since: DateTime(2026, 6, 3)),
        'On Cove since Jun 2026',
      );
      expect(
        v3MoreProfileLine('Ancy'),
        'You and Ancy, privacy, reminders',
      );
      expect(v3MoreProfileLine(null), 'Your profile, privacy, reminders');
      expect(v3MoreProfileLine(' '), 'Your profile, privacy, reminders');
      expect(v3DisplayVersion('3.0.0-alpha.7'), 'v3-alpha.7');
      expect(v3DisplayVersion('3.0.0-beta.3'), 'v3-beta.3');
      expect(v3DisplayVersion('3.0.0'), 'v3');
      expect(v3DisplayVersion('3.1.0'), 'v3.1');
      expect(v3DisplayVersion('3.1.2'), 'v3.1.2');
    });
  });

  group('Every v2 setting is reachable (item 3)', () {
    testWidgets('each v2 setting maps to Profile, More settings or the '
        'photo', (tester) async {
      await _pump(tester, profileOverrides(homes: 2), size: const Size(393, 2600));
      for (final e in kV2SettingsInV3.entries) {
        final v = e.value;
        if (v is V3ProfileRow) {
          expect(find.byKey(V3ProfilePage.rowKey(v)), findsOneWidget, reason: e.key);
        } else if (v is Key) {
          expect(find.byKey(v), findsOneWidget, reason: e.key);
        }
      }
      await _tapRow(tester, V3ProfileRow.moreSettings);
      expect(find.byKey(V3MoreSettingsPage.pageKey), findsOneWidget);
      for (final e in kV2SettingsInV3.entries) {
        final v = e.value;
        if (v is! V3MoreSettingsRow) continue;
        expect(
          find.byKey(V3MoreSettingsPage.rowKey(v)),
          findsOneWidget,
          reason: e.key,
        );
      }
      // Every row moved off Profile is on More settings (none lost).
      for (final r in V3MoreSettingsRow.values) {
        expect(find.byKey(V3MoreSettingsPage.rowKey(r)), findsOneWidget, reason: r.name);
      }
      expect(
        kV3MoreSettingsUnframedRows,
        {V3MoreSettingsRow.roadmap, V3MoreSettingsRow.howPrivate},
      );
    });

    testWidgets('walks the v3 pages and sheets behind the rows', (tester) async {
      await _pump(tester, profileOverrides());

      Future<void> back() async {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }

      await _tapRow(tester, V3ProfileRow.reminders);
      expect(find.byKey(V3RemindersPage.pageKey), findsOneWidget);
      expect(find.byKey(V3RemindersPage.moodKey), findsOneWidget);
      await back();

      await _tapRow(tester, V3ProfileRow.privacy);
      expect(find.byKey(V3PrivacyPage.pageKey), findsOneWidget);
      await back();

      await _tapRow(tester, V3ProfileRow.categories);
      expect(find.byKey(V3CategoriesPage.pageKey), findsOneWidget);
      await back();

      await _tapSetting(tester, V3MoreSettingsRow.notifications);
      for (final m in V3NotifArea.values) {
        expect(find.byKey(V3NotificationsPage.toggleKey(m)), findsOneWidget);
      }
      await back();
      await back();

      await _tapSetting(tester, V3MoreSettingsRow.roadmap);
      expect(find.byType(RoadmapScreen), findsOneWidget);
      await back();
      await back();

      await _tapSetting(tester, V3MoreSettingsRow.howPrivate);
      expect(find.byKey(V3HowPrivatePage.pageKey), findsOneWidget);
      await back();
      await back();

      await _tapSetting(tester, V3MoreSettingsRow.backup);
      for (final k in [
        V3BackupPage.driveKey,
        V3BackupPage.passphraseKey,
        V3BackupPage.cardKey,
        V3BackupPage.nightlyKey,
        V3BackupPage.restoreKey,
        V3BackupPage.backUpNowKey,
      ]) {
        expect(find.byKey(k), findsOneWidget);
      }
      await back();
      await back();

      // V3.21d: Edit sits in the header, under the pinned back row once
      // scrolled; go back to the top, where it is.
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(0);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3ProfilePage.editKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3EditProfileSheet.sheetKey), findsOneWidget);
    });

    testWidgets('the name opens Edit profile too', (tester) async {
      await _pump(tester, profileOverrides());
      await tester.tap(find.byKey(V3ProfilePage.nameKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3EditProfileSheet.sheetKey), findsOneWidget);
      expect(find.text('Edit profile'), findsOneWidget);
    });

    test('no route reaches Switch home or Pair a new phone from Profile', () {
      final src = File(
        'lib/v3/more/profile/v3_profile_page.dart',
      ).readAsStringSync();
      expect(src, isNot(contains('HomeSwitcherSheet')));
      expect(src, isNot(contains('openV3PairNewPhoneSheet')));
      expect(src, isNot(contains("'Switch home'")));
      expect(src, isNot(contains("'Pair a new phone'")));
      final settings = File(
        'lib/v3/more/profile/v3_more_settings_page.dart',
      ).readAsStringSync();
      expect(settings, isNot(contains('HomeSwitcherSheet')));
    });

    testWidgets('Export shows in release builds too (V3.8j ships it)', (
      tester,
    ) async {
      await _pump(
        tester,
        profileOverrides(showUnshipped: false),
        size: const Size(393, 2600),
      );
      expect(find.byKey(V3ProfilePage.rowKey(V3ProfileRow.export)), findsOneWidget);
    });
  });

  group('Light only (item 3)', () {
    testWidgets('no theme choice and no "Try the new Cove"', (tester) async {
      await _pump(tester, profileOverrides(), size: const Size(393, 2600));
      for (final t in ['Light', 'Dark', 'System', 'Try the new Cove', 'Appearance']) {
        expect(find.text(t), findsNothing, reason: t);
      }
    });
  });

  group('"The Nest" is nowhere in lib/v3 (item 2)', () {
    test('grep', () {
      final hits = <String>[];
      for (final f in Directory('lib/v3').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          if (lines[i].toLowerCase().contains('the nest')) {
            hits.add('${f.path}:${i + 1}');
          }
        }
      }
      expect(hits, isEmpty);
    });

    // V3.20e: no "Nest" at all, in any case, on Profile, More settings,
    // their sheets and More (change 41).
    test('no Nest on Profile and More (V3.20e)', () {
      final hits = <String>[];
      for (final path in [
        'lib/v3/more/profile/v3_profile_page.dart',
        'lib/v3/more/profile/v3_profile_sheets.dart',
        'lib/v3/more/profile/v3_profile_pages.dart',
        'lib/v3/more/profile/v3_more_settings_page.dart',
        'lib/v3/more/v3_more_page.dart',
      ]) {
        final lines = File(path).readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          if (RegExp(r'\bnest\b', caseSensitive: false).hasMatch(lines[i])) {
            hits.add('$path:${i + 1}');
          }
        }
      }
      expect(hits, isEmpty);
    });
  });

  group('How Cove keeps this private: the lists Privacy had (V3.20g)', () {
    testWidgets('shared, private by default, never uploaded', (tester) async {
      await _pump(
        tester,
        profileOverrides(),
        home: const V3HowPrivatePage(),
        size: const Size(393, 1600),
      );
      expect(find.text('How Cove keeps this private'), findsOneWidget);
      expect(find.text('Shared with Ancy'), findsOneWidget);
      expect(find.text(V3PrivacyCopy.privateLabel), findsOneWidget);
      expect(find.text(V3PrivacyCopy.neverLabel), findsOneWidget);
      for (final l in [
        ...V3PrivacyCopy.sharedLines,
        ...V3PrivacyCopy.privateLines,
        ...V3PrivacyCopy.neverLines,
      ]) {
        expect(find.text(l), findsOneWidget, reason: l);
      }
      // Mood and private papers are never listed as shared.
      expect(
        V3PrivacyCopy.sharedLines.any((l) => l.toLowerCase().contains('mood')),
        isFalse,
      );
      expect(V3PrivacyCopy.neverLines.join(' '), contains('Files on documents')); // V3.21y
      expect(V3PrivacyCopy.neverLines.join(' '), contains('voice notes'));
    });
  });

  group('Privacy switches (V3.20g, 692:47146)', () {
    testWidgets('the frame: four switches on, Papers, the same-switches line',
        (tester) async {
      await _pump(
        tester,
        profileOverrides(),
        home: const V3PrivacyPage(),
        size: const Size(393, 1200),
      );
      expect(find.text('Privacy'), findsOneWidget);
      expect(find.text('What Ancy sees'), findsOneWidget);
      for (final t in [
        V3ShareCopy.spendsLine,
        V3ShareCopy.savingsLine,
        V3ShareCopy.moodOn,
        V3ShareCopy.habitsLine,
        V3ShareCopy.papersLine,
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(
        find.text('Ancy has the same switches for Ancy\u2019s things.'),
        findsOneWidget,
      );
      expect(find.byKey(V3PrivacyPage.topLineKey), findsNothing);
    });

    testWidgets('turning Your spends off: the words under it, the top line, '
        'one silent event with the kind and the state', (tester) async {
      final sent = <(ShareKind, bool)>[];
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        [
          ...profileOverrides(),
          shareSettingWriterProvider.overrideWithValue(
            (k, on) async => sent.add((k, on)),
          ),
        ],
        home: const V3PrivacyPage(),
        size: const Size(393, 1200),
      );
      final row = find.byKey(V3PrivacyPage.switchKey(ShareKind.spends));
      expect(
        tester.getSemantics(row),
        matchesSemantics(
          label: 'Your spends. ${V3ShareCopy.spendsLine}',
          isToggled: true,
          hasToggledState: true,
          isEnabled: true,
          hasEnabledState: true,
          hasTapAction: true,
        ),
      );
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(sent, [(ShareKind.spends, false)]);
      expect(find.text(V3ShareCopy.spendsOff), findsOneWidget);
      expect(find.text(V3ShareCopy.someStayHere), findsOneWidget);
      expect(
        tester.getSemantics(row),
        matchesSemantics(
          label: 'Your spends. ${V3ShareCopy.spendsOff}',
          isToggled: false,
          hasToggledState: true,
          isEnabled: true,
          hasEnabledState: true,
          hasTapAction: true,
        ),
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(ShareSwitches.keyFor(ShareKind.spends)), isFalse);

      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(sent.last, (ShareKind.spends, true));
      expect(find.text(V3ShareCopy.someStayHere), findsNothing);
      handle.dispose();
    });

    testWidgets('Your mood and Your habits off (V3.20h): their words, read '
        'with the switch; each sends one silent event', (tester) async {
      final sent = <(ShareKind, bool)>[];
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        [
          ...profileOverrides(),
          shareSettingWriterProvider.overrideWithValue(
            (k, on) async => sent.add((k, on)),
          ),
        ],
        home: const V3PrivacyPage(),
        size: const Size(393, 1200),
      );
      expect(V3ShareCopy.moodOn,
          'New days start shared. Each day has a Just me switch.');
      for (final k in [ShareKind.mood, ShareKind.habits]) {
        await tester.tap(find.byKey(V3PrivacyPage.switchKey(k)));
        await tester.pumpAndSettle();
      }
      expect(sent, [(ShareKind.mood, false), (ShareKind.habits, false)]);
      expect(find.text('New days start as Just me.'), findsOneWidget);
      expect(find.text('Habits for both of you keep syncing.'), findsOneWidget);
      expect(
        tester.getSemantics(
          find.byKey(V3PrivacyPage.switchKey(ShareKind.habits)),
        ),
        matchesSemantics(
          label: 'Your habits. ${V3ShareCopy.habitsOff}',
          hasToggledState: true,
          isEnabled: true,
          hasEnabledState: true,
          hasTapAction: true,
        ),
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(ShareSwitches.keyFor(ShareKind.mood)), isFalse);
      expect(prefs.getBool(ShareSwitches.keyFor(ShareKind.habits)), isFalse);
      handle.dispose();
    });

    testWidgets('Papers opens Documents, as before', (tester) async {
      await _pump(
        tester,
        profileOverrides(),
        home: const V3PrivacyPage(),
        size: const Size(393, 1200),
      );
      expect(find.byKey(V3PrivacyPage.papersKey), findsOneWidget);
    });

    testWidgets('200 percent on 320 x 568 with spends off: nothing clips',
        (tester) async {
      await _pump(
        tester,
        [
          ...profileOverrides(),
          shareSwitchesProvider.overrideWith(
            () => ShareSwitchesNotifier(const ShareSwitches(spends: false)),
          ),
        ],
        home: const V3PrivacyPage(),
        size: const Size(320, 568),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Quiet hours', () {
    test('window across midnight and its line', () {
      const q = QuietHours(on: true);
      expect(q.isQuietAt(DateTime(2026, 1, 1, 22)), isTrue);
      expect(q.isQuietAt(DateTime(2026, 1, 1, 6, 59)), isTrue);
      expect(q.isQuietAt(DateTime(2026, 1, 1, 7)), isFalse);
      expect(q.isQuietAt(DateTime(2026, 1, 1, 12)), isFalse);
      expect(const QuietHours().isQuietAt(DateTime(2026, 1, 1, 23)), isFalse);
      const day = QuietHours(on: true, startMinutes: 13 * 60, endMinutes: 14 * 60 + 30);
      expect(day.isQuietAt(DateTime(2026, 1, 1, 14, 0)), isTrue);
      expect(quietHoursLine(q), 'Quiet from 10 PM to 7 AM');
      expect(quietHoursLine(day), 'Quiet from 1 PM to 2:30 PM');
      expect(quietHoursLine(const QuietHours()), 'Quiet hours off');
    });

    testWidgets('the switch saves and shows a toast', (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await _pump(tester, profileOverrides(), home: const V3RemindersPage());
      await tester.tap(find.byKey(V3RemindersPage.quietKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3RemindersPage.fromKey), findsOneWidget);
      // The page's line and the toast.
      expect(find.text('Quiet from 10 PM to 7 AM'), findsNWidgets(2));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('cove_quiet_hours_on_v1'), isTrue);
    });

    test('a partner push inside quiet hours is not shown', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final prefs = await SharedPreferences.getInstance();
      final sink = FakeNotificationSink();
      final pipeline = NotificationPipeline(
        database: db,
        sink: sink,
        sharedPreferences: prefs,
        getViewerUserId: () => 'user-saba',
        decryptEvent: ({
          required String homeId,
          required String eventId,
          required String eventType,
          required Map<String, dynamic> data,
        }) async => DecryptedEvent(
          id: eventId,
          homeId: homeId,
          eventType: eventType,
          actorId: 'user-ancy',
          payload: const <String, dynamic>{'title': 'Coffee', 'amount': 820},
        ),
      );
      final result = await withClock(
        Clock.fixed(DateTime(2026, 11, 14, 23, 15)),
        () => pipeline.handleRemoteMessage(
          const RemoteMessage(
            data: <String, dynamic>{
              'home_id': 'home-1',
              'event_id': 'ev-1',
              'event_type': 'expense_added',
            },
          ),
        ),
      );
      expect(result.kind, PipelineOutcomeKind.muted);
      expect(sink.shown, isEmpty);
    });
  });

  group('Sheets (item 7, rule 6)', () {
    testWidgets('Edit profile asks "Discard this?" when a name was typed', (
      tester,
    ) async {
      await _pump(tester, profileOverrides());
      await _openEdit(tester);
      await tester.enterText(find.byKey(V3EditProfileSheet.nameKey), 'Sab');
      await tester.pumpAndSettle();
      tester
          .widget<V3Sheet>(find.byKey(V3EditProfileSheet.sheetKey))
          .onDismiss!();
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      // V3.14a: Keep editing keeps the form and the name typed.
      await tester.tap(find.byKey(V3DiscardPopup.keepButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3EditProfileSheet.sheetKey), findsOneWidget);
      expect(find.text('Sab'), findsOneWidget);
      // A tap on the dim asks too; Discard closes it.
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3EditProfileSheet.sheetKey), findsNothing);
    });

    testWidgets('an untouched Edit profile closes silently (V3.14a)', (
      tester,
    ) async {
      await _pump(tester, profileOverrides());
      await _openEdit(tester);
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsNothing);
      expect(find.byKey(V3EditProfileSheet.sheetKey), findsNothing);
    });

    testWidgets('the profile confirm (Sign out, Leave home) is a pop-up '
        'and keeps its answer (V3.14a)', (tester) async {
      final answers = <bool>[];
      await _pump(
        tester,
        profileOverrides(),
        home: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () async => answers.add(
                await V3ProfileConfirmSheet.show(
                  context,
                  question: 'Sign out?',
                  name: 'Saba',
                  line: 'Signs out of your account on this phone.',
                  confirmLabel: 'Sign out',
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byKey(V3ProfileConfirmSheet.sheetKey), findsOneWidget);
      expect(find.byType(V3ConfirmPopup), findsOneWidget);
      expect(find.byType(V3Sheet), findsNothing);
      expect(find.text('SIGN OUT?'), findsOneWidget);
      expect(
        find.text('Signs out of your account on this phone.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(V3ProfileConfirmSheet.keepKey));
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3ProfileConfirmSheet.confirmKey));
      await tester.pumpAndSettle();
      expect(answers, [false, true]);
    });

    testWidgets('Delete everything needs the typed word and says no Undo', (
      tester,
    ) async {
      var wiped = 0;
      await _pump(
        tester,
        profileOverrides(),
        home: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => V3Popup.show<void>(
                context: context,
                builder: (_) => V3DeleteEverythingSheet(
                  onDelete: (_) async => wiped++,
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('This cannot be undone.'), findsOneWidget);
      await tester.tap(find.byKey(V3DeleteEverythingSheet.deleteKey));
      await tester.pumpAndSettle();
      expect(wiped, 0);
      await tester.enterText(find.byKey(V3DeleteEverythingSheet.fieldKey), 'delete');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3DeleteEverythingSheet.deleteKey));
      await tester.pumpAndSettle();
      expect(wiped, 1);
      expect(find.byKey(V3DeleteEverythingSheet.sheetKey), findsNothing);
    });

    testWidgets('a notification switch flips and toasts', (tester) async {
      await _pump(tester, profileOverrides(), home: const V3NotificationsPage());
      await tester.tap(
        find.byKey(V3NotificationsPage.toggleKey(V3NotifArea.money)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Money off'), findsOneWidget);
    });
  });

  group('States, sizes and access (item 8)', () {
    final states = <String, List<Override> Function()>{
      'today': profileOverrides,
      'day one (no partner)': () => profileOverrides(partner: null),
      'loading': () => profileOverrides(loading: true),
      'two homes (no Switch home)': () => profileOverrides(homes: 2),
      'notifications off': () => profileOverrides(
        notif: const NotificationPreferences(
          muteLists: true,
          muteExpenses: true,
          muteSubscriptions: true,
          muteHabits: true,
          muteCalendar: true,
        ),
      ),
    };
    for (final e in states.entries) {
      testWidgets('state: ${e.key}', (tester) async {
        await _pump(tester, e.value(), size: const Size(393, 2600));
        expect(find.byKey(V3ProfilePage.pageKey), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('loading: no since date yet', (tester) async {
      await _pump(tester, profileOverrides(loading: true));
      expect(
        tester.widget<V3InlineMonoText>(find.byKey(V3ProfilePage.sinceKey)).text,
        'On Cove with Ancy',
      );
    });

    for (final partner in ['Ancy', null]) {
      testWidgets('320 x 568 at 200%: scrolls, nothing clipped '
          '(partner: $partner)', (tester) async {
        final handle = tester.ensureSemantics();
        await _pump(
          tester,
          profileOverrides(partner: partner),
          size: const Size(320, 568),
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull);
        expect(
          find.bySemanticsLabel('Edit profile'),
          findsOneWidget,
        );
        final foot = find.byKey(V3ProfilePage.footKey);
        await tester.scrollUntilVisible(
          foot,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(foot, findsOneWidget);
        expect(tester.takeException(), isNull);
        handle.dispose();
      });
    }

    testWidgets('each row is one button with its line', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, profileOverrides(), size: const Size(393, 2600));
      for (final l in [
        'You and Ancy. Invite by link or QR',
        'Privacy. What Ancy sees, document by document',
        'Reminders. Quiet from 10 PM to 7 AM',
        'More settings. Notifications, devices, backup, about',
        'Export. Spends, bills and documents, as a file',
        'Sign out. Your Cove stays on Ancy’s phone',
        'Leave this Cove. Stop sharing with Ancy',
        'Delete everything',
      ]) {
        expect(find.bySemanticsLabel(l), findsOneWidget, reason: l);
      }
      handle.dispose();
    });

    for (final page in <String, Widget>{
      'profile': const V3ProfilePage(),
      'privacy': const V3PrivacyPage(),
      'how private': const V3HowPrivatePage(),
      'reminders': const V3RemindersPage(),
      'notifications': const V3NotificationsPage(),
      'backup': const V3BackupPage(),
      'more settings': const V3MoreSettingsPage(),
      'edit profile': const V3EditProfileSheet(
        readBirthday: profileTestBirthday,
        writeBirthday: profileTestWriteBirthday,
      ),
    }.entries) {
      testWidgets('${page.key} at 320 wide and 200% text', (tester) async {
        await _pump(
          tester,
          profileOverrides(),
          home: page.value,
          size: const Size(320, 700),
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('rows are at least 44 by 44', (tester) async {
      await _pump(tester, profileOverrides(), size: const Size(393, 2600));
      for (final r in V3ProfileRow.values) {
        final f = find.byKey(V3ProfilePage.rowKey(r));
        if (f.evaluate().isEmpty) continue;
        final s = tester.getSize(f);
        expect(s.height, greaterThanOrEqualTo(44), reason: r.name);
        expect(s.width, greaterThanOrEqualTo(44), reason: r.name);
      }
    });

    testWidgets('screen reader order: head, then sections top to bottom', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, profileOverrides(), size: const Size(393, 2600));
      final order = <String>[];
      void visit(SemanticsNode n) {
        if (n.label.isNotEmpty) order.add(n.label);
        for (final c in n.debugListChildrenInOrder(
          DebugSemanticsDumpOrder.traversalOrder,
        )) {
          visit(c);
        }
      }

      visit(tester.getSemantics(find.byKey(V3ProfilePage.pageKey)));
      int at(String start) => order.indexWhere((l) => l.startsWith(start));
      final seq = [
        at('Edit profile'),
        at('Saba'),
        at('You and Ancy'),
        at('Privacy'),
        at('Reminders'),
        at('Categories'),
        at('Month'),
        at('More settings'),
        at('Export'),
        at('Delete everything'),
        at('You add everything yourself'),
      ];
      expect(seq.every((i) => i >= 0), isTrue, reason: '$seq');
      for (var i = 1; i < seq.length; i++) {
        expect(seq[i], greaterThan(seq[i - 1]), reason: '$seq');
      }
      handle.dispose();
    });
  });

  group('Edit profile (692:13442, V3.20e)', () {
    Future<List<String>> pumpEdit(
      WidgetTester tester, {
      String? partner = 'Ancy',
      String? photo,
      List<DateTime?>? written,
      Future<DateTime?> Function(String userId) read = profileTestBirthday,
    }) async {
      final saved = <String>[];
      await _pump(
        tester,
        [
          ...profileOverrides(
            partner: partner,
            user: () => ProfileTestUser(saved: saved, photo: photo),
          ),
          profilePhotoUploaderProvider.overrideWithValue(
            (_, source) async => 'https://example.invalid/${source.name}.jpg',
          ),
        ],
        home: V3EditProfileSheet(
          readBirthday: read,
          writeBirthday: (_, d) async => written?.add(d),
        ),
        size: const Size(393, 1000),
      );
      return saved;
    }

    testWidgets('the frame: photo, Change photo, Name, Birthday, the '
        'reminder line, Save changes; no Phone', (tester) async {
      await pumpEdit(tester);
      expect(find.text('Edit profile'), findsOneWidget);
      expect(find.text('Ancy sees your name and photo.'), findsOneWidget);
      expect(find.text('Change photo'), findsOneWidget);
      expect(find.text('NAME'), findsOneWidget);
      expect(find.text('BIRTHDAY'), findsOneWidget);
      expect(find.text('14 Mar'), findsOneWidget);
      expect(
        find.text('Cove reminds Ancy a week before your birthday.'),
        findsOneWidget,
      );
      expect(find.text('Save changes'), findsOneWidget);
      expect(find.text('PHONE'), findsNothing);
      expect(find.byKey(V3ProfilePhoto.pencilKey), findsOneWidget);
    });

    testWidgets('no partner: no reminder line, no name', (tester) async {
      await pumpEdit(tester, partner: null);
      expect(find.byKey(V3EditProfileSheet.reminderLineKey), findsNothing);
      expect(find.text('Your partner sees your name and photo.'), findsOneWidget);
      expect(find.textContaining('Ancy'), findsNothing);
    });

    // V3.21i: the reminder line is true now; it holds at 320 wide, 200%.
    for (final partner in ['Ancy', null]) {
      testWidgets('320 x 568 at 200%: Edit profile, nothing clipped '
          '(partner: $partner)', (tester) async {
        await _pump(
          tester,
          profileOverrides(partner: partner),
          home: V3EditProfileSheet(
            readBirthday: profileTestBirthday,
            writeBirthday: (_, _) async {},
          ),
          size: const Size(320, 568),
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull);
        expect(
          find.byKey(V3EditProfileSheet.reminderLineKey),
          partner == null ? findsNothing : findsOneWidget,
        );
      });
    }

    testWidgets('save: the name and a new birthday', (tester) async {
      final written = <DateTime?>[];
      await withClock(Clock.fixed(DateTime(2026, 3, 20)), () async {
        final saved = await pumpEdit(tester, written: written);
        await tester.enterText(find.byKey(V3EditProfileSheet.nameKey), 'Sabu');
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3EditProfileSheet.birthdayKey));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(
            V3IncomeDatePickerSheet.dayCellKey(
              DateTime(V3ProfileBirthday.year, 3, 9),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3IncomeDatePickerSheet.doneButtonKey));
        await tester.pumpAndSettle();
        expect(find.text('9 Mar'), findsOneWidget);
        await tester.tap(find.byKey(V3EditProfileSheet.saveKey));
        await tester.pumpAndSettle();
        expect(saved, ['Sabu|-|true']);
        expect(written, [DateTime(V3ProfileBirthday.year, 3, 9)]);
      });
    });

    // V3.21a: a saved birthday reopens on its day and month, 29 Feb too,
    // in a year with no 29 Feb, and no year shows.
    for (final saved in [DateTime(2000, 3, 14), DateTime(2000, 2, 29)]) {
      testWidgets('a saved ${saved.day}/${saved.month} reopens on its day '
          'and month', (tester) async {
        await withClock(Clock.fixed(DateTime(2026, 12, 13)), () async {
          await pumpEdit(tester, read: (_) async => saved);
          await tester.tap(find.byKey(V3EditProfileSheet.birthdayKey));
          await tester.pumpAndSettle();
          final cell = find.byKey(V3IncomeDatePickerSheet.dayCellKey(saved));
          expect(cell, findsOneWidget);
          expect(tester.getSemantics(cell), isSemantics(isSelected: true));
          expect(find.textContaining(RegExp(r'\d{4}')), findsNothing);
          await tester.tap(find.byKey(V3IncomeDatePickerSheet.doneButtonKey));
          await tester.pumpAndSettle();
          expect(find.text(V3ProfileBirthday.label(saved)), findsOneWidget);
        });
      });
    }

    testWidgets('Save changes waits for a change', (tester) async {
      await pumpEdit(tester);
      final save = tester.widget<V3Button>(
        find.byKey(V3EditProfileSheet.saveKey),
      );
      expect(save.onPressed, isNull);
    });

    testWidgets('Change photo: pick one, then remove it', (tester) async {
      final saved = await pumpEdit(tester);
      await tester.tap(find.byKey(V3EditProfileSheet.changePhotoKey));
      await tester.pumpAndSettle();
      expect(find.text(V3EditProfileSheet.removeLabel), findsNothing);
      await tester.tap(
        find.byKey(V3PickerRows.rowKey(V3EditProfileSheet.pickLabel)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3EditProfileSheet.changePhotoKey));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(V3PickerRows.rowKey(V3EditProfileSheet.removeLabel)),
      );
      await tester.pumpAndSettle();
      // Removed again: nothing changed, so Save waits.
      expect(
        tester.widget<V3Button>(find.byKey(V3EditProfileSheet.saveKey)).onPressed,
        isNull,
      );
      await tester.tap(find.byKey(V3EditProfileSheet.changePhotoKey));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(V3PickerRows.rowKey(V3EditProfileSheet.pickLabel)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3EditProfileSheet.saveKey));
      await tester.pumpAndSettle();
      expect(saved, ['Saba|https://example.invalid/gallery.jpg|false']);
    });

    testWidgets('remove a photo that was there', (tester) async {
      final saved = await pumpEdit(tester, photo: 'https://example.invalid/a.jpg');
      await tester.tap(find.byKey(V3EditProfileSheet.changePhotoKey));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(V3PickerRows.rowKey(V3EditProfileSheet.removeLabel)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3EditProfileSheet.saveKey));
      await tester.pumpAndSettle();
      expect(saved, ['Saba|-|true']);
    });

    testWidgets('Back with a change asks Discard this?', (tester) async {
      final saved = await pumpEdit(tester);
      await tester.enterText(find.byKey(V3EditProfileSheet.nameKey), 'S');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3EditProfileSheet.backKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3DiscardPopup.popupKey), findsOneWidget);
      await tester.tap(find.byKey(V3DiscardPopup.discardButtonKey));
      await tester.pumpAndSettle();
      expect(saved, isEmpty);
    });

    testWidgets('an empty name says so', (tester) async {
      final saved = await pumpEdit(tester);
      await tester.enterText(find.byKey(V3EditProfileSheet.nameKey), ' ');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3EditProfileSheet.saveKey));
      await tester.pumpAndSettle();
      expect(find.text('Add your name'), findsOneWidget);
      expect(saved, isEmpty);
    });

    test('the birthday is kept as day and month', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await V3ProfileBirthday.write('u1', DateTime(2000, 2, 29));
      expect(await V3ProfileBirthday.read('u1'), DateTime(2000, 2, 29));
      expect(V3ProfileBirthday.label(DateTime(2000, 3, 14)), '14 Mar');
      await V3ProfileBirthday.write('u1', null);
      expect(await V3ProfileBirthday.read('u1'), isNull);
    });
  });

  group('Sign out and Leave lines (V3.20e item 5)', () {
    test('Sign out says Google, never a number', () {
      expect(
        V3SignOutSheet.lineFor('Ancy'),
        'Your Cove stays on Ancy’s phone. Sign back in with Google.',
      );
      expect(V3SignOutSheet.lineFor('Ancy'), isNot(contains('number')));
    });
  });
}
