import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/notifications/notification_copy.dart' show DecryptedEvent;
import 'package:cove/features/notifications/notification_models.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/quiet_hours.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/add/v3_inline_mono_text.dart';
import 'package:flutter/rendering.dart'
    show DebugSemanticsDumpOrder, SemanticsNode;
import 'package:cove/v3/more/profile/v3_profile_page.dart';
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

Future<void> _tapRow(WidgetTester tester, V3ProfileRow row) async {
  final f = find.byKey(V3ProfilePage.rowKey(row));
  await tester.scrollUntilVisible(
    f,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Every v2 setting (`ProfileScreen`, v2) and where it lives now. The v3
/// rows each open the page or sheet that holds it.
const Map<String, V3ProfileRow> kV2SettingsInV3 = {
  'Edit profile (name and photo)': V3ProfileRow.profile,
  'Currency': V3ProfileRow.currency,
  'Monthly budget': V3ProfileRow.month,
  'Notifications: Lists': V3ProfileRow.notifications,
  'Notifications: Expenses': V3ProfileRow.notifications,
  'Notifications: Commitments': V3ProfileRow.notifications,
  'Notifications: Habits': V3ProfileRow.notifications,
  'Notifications: Calendar': V3ProfileRow.notifications,
  'Check-in reminders': V3ProfileRow.reminders,
  'Backup: Google Drive': V3ProfileRow.backup,
  'Backup: Recovery passphrase': V3ProfileRow.backup,
  'Backup: Last backup': V3ProfileRow.backup,
  'Backup: Backup window': V3ProfileRow.backup,
  'Backup: Restore': V3ProfileRow.backup,
  'Backup: Back up now': V3ProfileRow.backup,
  'Household: Our home (and Pets)': V3ProfileRow.home,
  'Household: Switch Home': V3ProfileRow.switchHome,
  'Household: Pair a new phone': V3ProfileRow.pairPhone,
  "About: What's new": V3ProfileRow.about,
  'About: Roadmap and wishlist': V3ProfileRow.roadmap,
  'About: How Cove keeps this private': V3ProfileRow.howPrivate,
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

  group('The frame (486:11950)', () {
    testWidgets('head, sections, rows and foot line', (tester) async {
      await _pump(tester, profileOverrides(), size: const Size(393, 2400));
      expect(find.text('Saba'), findsOneWidget);
      expect(
        tester.widget<V3InlineMonoText>(find.byKey(V3ProfilePage.sinceKey)).text,
        'At home with Ancy since Jun 2026',
      );
      for (final s in ['You', 'Home', 'Money and time', 'Your data', 'More settings']) {
        expect(find.text(s), findsWidgets, reason: s);
      }
      for (final t in [
        'Your profile',
        'Reminders',
        'Privacy',
        'Categories',
        'Month',
        'Export',
        'Delete everything',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(find.text('Quiet from 10 PM to 7 AM'), findsOneWidget);
      expect(find.text('You and Ancy · invite by link or QR'), findsOneWidget);
      expect(find.text(kV3ProfileFootLine), findsOneWidget);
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
      final backup = find.byKey(V3ProfilePage.rowKey(V3ProfileRow.backup));
      expect(signOut, findsOneWidget);
      expect(leave, findsOneWidget);
      expect(find.text('Sign out'), findsOneWidget);
      expect(find.text('Leave this Cove'), findsOneWidget);
      expect(find.text('Leave home'), findsNothing);
      expect(find.text('Your Cove stays on Ancy’s phone'), findsOneWidget);
      expect(find.text('Stop sharing with Ancy'), findsOneWidget);
      final y = tester.getTopLeft;
      expect(y(backup).dy, lessThan(y(signOut).dy));
      expect(y(signOut).dy, lessThan(y(leave).dy));
      expect(y(leave).dy, lessThan(y(delete).dy));
      expect(y(delete).dy, lessThan(y(find.text('More settings')).dy));
      expect(
        find.descendant(of: delete, matching: find.byType(V3Icon)),
        findsOneWidget,
      );
      expect(kV3ProfileUnframedRows, isNot(contains(V3ProfileRow.signOut)));
      expect(kV3ProfileUnframedRows, isNot(contains(V3ProfileRow.leaveHome)));
    });

    test('since line', () {
      expect(
        v3ProfileSinceLine(partnerName: 'Ancy', since: DateTime(2026, 6, 3)),
        'At home with Ancy since Jun 2026',
      );
      expect(
        v3ProfileSinceLine(since: DateTime(2026, 6, 3)),
        'At home since Jun 2026',
      );
      expect(v3DisplayVersion('3.0.0-alpha.7'), 'v3-alpha.7');
      expect(v3DisplayVersion('3.0.0-beta.3'), 'v3-beta.3');
      expect(v3DisplayVersion('3.0.0'), 'v3');
      expect(v3DisplayVersion('3.1.0'), 'v3.1');
      expect(v3DisplayVersion('3.1.2'), 'v3.1.2');
    });
  });

  group('Every v2 setting is reachable (item 3)', () {
    testWidgets('each v2 setting maps to a row on the page', (tester) async {
      await _pump(tester, profileOverrides(homes: 2), size: const Size(393, 2600));
      for (final e in kV2SettingsInV3.entries) {
        expect(
          find.byKey(V3ProfilePage.rowKey(e.value)),
          findsOneWidget,
          reason: e.key,
        );
      }
    });

    testWidgets('walks the v3 pages and sheets behind the rows', (tester) async {
      await _pump(tester, profileOverrides());

      Future<void> back() async {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }

      await _tapRow(tester, V3ProfileRow.reminders);
      expect(find.byKey(V3RemindersPage.pageKey), findsOneWidget);
      expect(find.byKey(V3RemindersPage.checkInKey), findsOneWidget);
      await back();

      await _tapRow(tester, V3ProfileRow.privacy);
      expect(find.byKey(V3PrivacyPage.pageKey), findsOneWidget);
      await back();

      await _tapRow(tester, V3ProfileRow.notifications);
      for (final m in V3NotificationsPage.areas) {
        expect(find.byKey(V3NotificationsPage.toggleKey(m)), findsOneWidget);
      }
      await back();

      await _tapRow(tester, V3ProfileRow.backup);
      for (final k in [
        V3BackupPage.driveKey,
        V3BackupPage.passphraseKey,
        V3BackupPage.lastKey,
        V3BackupPage.windowKey,
        V3BackupPage.restoreKey,
        V3BackupPage.backUpNowKey,
      ]) {
        expect(find.byKey(k), findsOneWidget);
      }
      await back();

      await _tapRow(tester, V3ProfileRow.profile);
      expect(find.byKey(V3EditProfileSheet.sheetKey), findsOneWidget);
    });

    testWidgets('Switch home shows only with two homes, as in v2', (tester) async {
      await _pump(tester, profileOverrides(), size: const Size(393, 2600));
      expect(find.byKey(V3ProfilePage.rowKey(V3ProfileRow.switchHome)), findsNothing);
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
  });

  group('Privacy page from the Decisions (item 4)', () {
    testWidgets('shared, private by default, never uploaded', (tester) async {
      await _pump(
        tester,
        profileOverrides(),
        home: const V3PrivacyPage(),
        size: const Size(393, 1600),
      );
      expect(find.text('What Ancy sees'), findsOneWidget);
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
      expect(V3PrivacyCopy.neverLines.join(' '), contains('Paper files'));
      expect(V3PrivacyCopy.neverLines.join(' '), contains('voice notes'));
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
      expect(find.text('Quiet from 10 PM to 7 AM'), findsOneWidget);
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
      await _tapRow(tester, V3ProfileRow.profile);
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
      await _tapRow(tester, V3ProfileRow.profile);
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
        find.byKey(V3NotificationsPage.toggleKey(NotificationModule.expenses)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Spends off'), findsOneWidget);
    });
  });

  group('States, sizes and access (item 8)', () {
    final states = <String, List<Override> Function()>{
      'today': profileOverrides,
      'day one (no partner)': () => profileOverrides(partner: null),
      'loading': () => profileOverrides(loading: true),
      'two homes': () => profileOverrides(homes: 2),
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
        'At home with Ancy',
      );
    });

    for (final page in <String, Widget>{
      'profile': const V3ProfilePage(),
      'privacy': const V3PrivacyPage(),
      'reminders': const V3RemindersPage(),
      'notifications': const V3NotificationsPage(),
      'backup': const V3BackupPage(),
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
        at('Saba'),
        at('Your profile'),
        at('Reminders'),
        at('Privacy'),
        at('Categories'),
        at('Month'),
        at('Delete everything'),
        at('Notifications'),
        at('You add everything yourself'),
      ];
      expect(seq.every((i) => i >= 0), isTrue, reason: '$seq');
      for (var i = 1; i < seq.length; i++) {
        expect(seq[i], greaterThan(seq[i - 1]), reason: '$seq');
      }
      handle.dispose();
    });
  });
}
