import 'dart:io';
import 'dart:ui' show Tristate;

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/core/widgets/cove_sync_tick.dart';
import 'package:cove/features/activity/activity_models.dart';
import 'package:cove/features/backup/drive_backup_controller.dart';
import 'package:cove/features/changelog/changelog_screen.dart';
import 'package:cove/features/notifications/notification_copy.dart';
import 'package:cove/features/notifications/notification_models.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/reminder_switches.dart';
import 'package:cove/features/profile/preferences_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/brand/cove_logo.dart';
import 'package:cove/v3/more/profile/v3_about_page.dart';
import 'package:cove/v3/more/profile/v3_activity_page.dart';
import 'package:cove/v3/more/profile/v3_more_settings_page.dart';
import 'package:cove/v3/more/profile/v3_old_cove_switch.dart';
import 'package:cove/v3/more/profile/v3_profile_pages.dart';
import 'package:cove/v3/pickers/v3_time_picker.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/sheets/time_sheet_widgets.dart';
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
import '../golden/v3_profile_golden_test.dart'
    show ProfileTestBackup, profileOverrides;

final DateTime _now = DateTime(2026, 10, 21, 10, 30);

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  List<Override>? overrides,
  Size size = const Size(393, 1400),
  double textScale = 1.0,
}) async {
  await loadV3GoldenAssets(tester);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await withClock(Clock.fixed(_now), () async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: overrides ?? profileOverrides(),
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
  });
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

bool _switchOn(WidgetTester tester, Key rowKey) => tester
    .widget<V3TimeSwitch>(
      find.descendant(of: find.byKey(rowKey), matching: find.byType(V3TimeSwitch)),
    )
    .on;

FormattedActivityItem _item(
  String id,
  DateTime at, {
  String actor = 'Ancy',
  String type = 'expense_logged',
  Map<String, dynamic> payload = const {
    'title': 'Toit',
    'category': 'Eating out',
    'amount': 2491,
    'currency': 'INR',
  },
  String action = 'logged',
}) => FormattedActivityItem(
  id: id,
  homeId: 'home_profile',
  actorId: actor == 'You' ? 'user_saba' : 'user_ancy',
  actorName: actor,
  actionText: action,
  eventType: type,
  module: ActivityModule.all,
  icon: Icons.circle,
  timestamp: at,
  timeAgo: '',
  syncStatus: CoveSyncStatus.syncedToPartner,
  isPrivate: false,
  isLocalActor: actor == 'You',
  rawPayload: payload,
);

List<Override> _activity(List<FormattedActivityItem> items) => [
  ...profileOverrides(),
  v3ActivityItemsProvider.overrideWith((ref) => Stream.value(items)),
];

/// Backup's controller held in memory, logging the nightly switch.
class _Backup extends ProfileTestBackup {
  final List<bool> nightly;
  _Backup(super.initial, this.nightly);

  @override
  Future<void> setAutoEnabled(bool enabled) async {
    nightly.add(enabled);
    state = state.copyWith(autoEnabled: enabled);
  }
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('More settings (692:47062)', () {
    testWidgets('the frame rows and their lines, then the NO-FRAME rows', (
      tester,
    ) async {
      await _pump(tester, const V3MoreSettingsPage());
      expect(find.text('Settings'), findsOneWidget);
      final lines = {
        V3MoreSettingsRow.notifications: 'Five areas, on or off',
        V3MoreSettingsRow.currency: '₹ Indian rupee',
        V3MoreSettingsRow.pairDevice:
            "Your partner's phone, or another of yours",
        V3MoreSettingsRow.activity: 'What changed, and who changed it',
        V3MoreSettingsRow.about: 'Version v3.1-alpha.11',
      };
      for (final e in lines.entries) {
        expect(
          find.descendant(
            of: find.byKey(V3MoreSettingsPage.rowKey(e.key)),
            matching: find.textContaining(e.value, findRichText: true),
          ),
          findsOneWidget,
          reason: e.key.name,
        );
      }
      // The frame's rows come first, in its order.
      final ys = [
        for (final r in V3MoreSettingsRow.values)
          tester.getTopLeft(find.byKey(V3MoreSettingsPage.rowKey(r))).dy,
      ];
      expect([...ys]..sort(), ys);
    });

    test('the Backup row says when it last backed up', () {
      final now = DateTime(2026, 10, 21, 10);
      expect(
        v3BackupRowLine(
          DriveBackupState(lastBackupAt: DateTime(2026, 10, 21, 2, 14)),
          now,
        ),
        'Google Drive · backed up today',
      );
      expect(
        v3BackupRowLine(
          DriveBackupState(lastBackupAt: DateTime(2026, 10, 20, 2, 14)),
          now,
        ),
        'Google Drive · backed up yesterday',
      );
      expect(
        v3BackupRowLine(const DriveBackupState(isSupported: false), now),
        'Available in the Cove Android app',
      );
    });

    testWidgets('each row opens its page; Currency is a pop-up picker', (
      tester,
    ) async {
      await _pump(tester, const V3MoreSettingsPage());
      Future<void> back() async {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }

      final opens = <V3MoreSettingsRow, Key>{
        V3MoreSettingsRow.notifications: V3NotificationsPage.pageKey,
        V3MoreSettingsRow.activity: V3ActivityPage.pageKey,
        V3MoreSettingsRow.backup: V3BackupPage.pageKey,
        V3MoreSettingsRow.about: V3AboutPage.pageKey,
      };
      for (final e in opens.entries) {
        await _tap(tester, find.byKey(V3MoreSettingsPage.rowKey(e.key)));
        expect(find.byKey(e.value), findsOneWidget, reason: e.key.name);
        await back();
      }
      await _tap(
        tester,
        find.byKey(V3MoreSettingsPage.rowKey(V3MoreSettingsRow.currency)),
      );
      expect(find.byType(V3Popup), findsOneWidget);
      expect(find.text('CURRENCY'), findsOneWidget);
      expect(find.text('₹ Indian rupee'), findsWidgets);
    });

    test('currency lines are sentence case', () {
      final inr = supportedCurrencies.firstWhere((c) => c.code == 'INR');
      final usd = supportedCurrencies.firstWhere((c) => c.code == 'USD');
      expect(v3CurrencyLine(inr), '₹ Indian rupee');
      expect(v3CurrencyLine(usd), r'$ US dollar');
    });
  });

  group('Activity (692:47105)', () {
    test('a spend reads as the frame; a pairing reads "paired a new phone"', () {
      final now = DateTime(2026, 10, 21, 10, 30);
      final (t1, l1) = v3ActivityLines(
        _item('a', now.subtract(const Duration(minutes: 2))),
        now,
        symbol: '₹',
      );
      expect(t1, 'Ancy added Toit');
      expect(l1, '₹2,491 · Eating out · 2 min ago');
      final (t2, l2) = v3ActivityLines(
        _item(
          'b',
          DateTime(2026, 10, 20, 18, 5),
          type: kDevicePairedEventType,
          payload: const {},
        ),
        now,
      );
      expect(t2, 'Ancy paired a new phone');
      expect(l2, '6:05 PM');
      expect(
        v3ActivityLines(
          _item(
            'c',
            DateTime(2026, 10, 21, 9, 12),
            actor: 'You',
            type: 'habit_checkin_toggled',
            payload: const {},
            action: 'ticked Rent paid',
          ),
          now,
        ).$1,
        'You ticked Rent paid',
      );
    });

    testWidgets('0 days: no activity yet, and the line', (tester) async {
      await _pump(tester, const V3ActivityPage(), overrides: _activity([]));
      expect(find.byKey(V3ActivityPage.emptyKey), findsOneWidget);
      expect(
        find.textContaining(
          'Only the two of you see this. It keeps',
          findRichText: true,
        ),
        findsOneWidget,
      );
    });

    testWidgets('1 day: Today, its rows', (tester) async {
      await _pump(
        tester,
        const V3ActivityPage(),
        overrides: _activity([
          _item('a', _now.subtract(const Duration(minutes: 2))),
          _item('b', DateTime(2026, 10, 21, 9, 12), actor: 'You'),
        ]),
      );
      expect(find.byKey(V3ActivityPage.dayKey('Today')), findsOneWidget);
      expect(find.text('Ancy added Toit'), findsOneWidget);
      expect(find.text('You added Toit'), findsOneWidget);
      expect(find.byKey(V3ActivityPage.emptyKey), findsNothing);
    });

    testWidgets('many days: Today, Yesterday, then dates, newest first', (
      tester,
    ) async {
      await _pump(
        tester,
        const V3ActivityPage(),
        overrides: _activity([
          _item('a', _now.subtract(const Duration(minutes: 2))),
          _item(
            'b',
            DateTime(2026, 10, 20, 18),
            type: kDevicePairedEventType,
            payload: const {},
          ),
          _item('c', DateTime(2026, 10, 14, 8)),
        ]),
      );
      final labels = ['Today', 'Yesterday', 'Wed, 14 Oct'];
      final ys = [
        for (final l in labels)
          tester.getTopLeft(find.byKey(V3ActivityPage.dayKey(l))).dy,
      ];
      expect([...ys]..sort(), ys);
      expect(find.text('Ancy paired a new phone'), findsOneWidget);
    });
  });

  group('Notifications (692:47252)', () {
    testWidgets('five areas, the asks line', (tester) async {
      await _pump(tester, const V3NotificationsPage());
      for (final a in V3NotifArea.values) {
        expect(find.byKey(V3NotificationsPage.toggleKey(a)), findsOneWidget);
        expect(_switchOn(tester, V3NotificationsPage.toggleKey(a)), isTrue);
      }
      expect(find.text('Five areas'), findsOneWidget);
      expect(
        find.text('Asks from Ancy always come through.'),
        findsOneWidget,
      );
    });

    testWidgets('Money turns spends and bills off together', (tester) async {
      final container = ProviderContainer(overrides: profileOverrides());
      addTearDown(container.dispose);
      await _pump(tester, const V3NotificationsPage());
      await _tap(
        tester,
        find.byKey(V3NotificationsPage.toggleKey(V3NotifArea.money)),
      );
      expect(find.text('Money off'), findsOneWidget);
      expect(
        _switchOn(tester, V3NotificationsPage.toggleKey(V3NotifArea.money)),
        isFalse,
      );
    });

    testWidgets('Routines and Documents save and come back', (tester) async {
      await _pump(tester, const V3NotificationsPage());
      await _tap(
        tester,
        find.byKey(V3NotificationsPage.toggleKey(V3NotifArea.routines)),
      );
      await _tap(
        tester,
        find.byKey(V3NotificationsPage.toggleKey(V3NotifArea.documents)),
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(ReminderSwitches.routinesKey), isFalse);
      expect(prefs.getBool(ReminderSwitches.documentsKey), isFalse);
      // A fresh page reads them back.
      await _pump(tester, const V3NotificationsPage());
      expect(
        _switchOn(tester, V3NotificationsPage.toggleKey(V3NotifArea.routines)),
        isFalse,
      );
      expect(
        _switchOn(tester, V3NotificationsPage.toggleKey(V3NotifArea.plans)),
        isTrue,
      );
    });

    test('isOn reads the mutes and the switches', () {
      const p = NotificationPreferences(muteSubscriptions: true);
      const s = ReminderSwitches(documents: false);
      expect(V3NotificationsPage.isOn(V3NotifArea.money, p, s), isFalse);
      expect(V3NotificationsPage.isOn(V3NotifArea.documents, p, s), isFalse);
      expect(V3NotificationsPage.onCount(p, s), 3);
    });
  });

  group('Reminders (692:47195)', () {
    testWidgets('Quiet hours From and Till, the four check-ins, the line', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'cove_quiet_hours_on_v1': true,
      });
      await _pump(tester, const V3RemindersPage());
      expect(find.text('Till'), findsOneWidget);
      expect(find.text('To'), findsNothing);
      for (final k in [
        V3RemindersPage.moodKey,
        V3RemindersPage.billsKey,
        V3RemindersPage.sipsKey,
        V3RemindersPage.plansKey,
      ]) {
        expect(find.byKey(k), findsOneWidget);
      }
      expect(
        find.textContaining('9:30 PM, a gentle nudge', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Two days before'), findsOneWidget);
      expect(find.text('On the day'), findsOneWidget);
      expect(find.text('One hour before'), findsOneWidget);
      expect(find.text(V3RemindersPage.foot), findsOneWidget);
    });

    testWidgets('From opens the Time picker', (tester) async {
      await _pump(tester, const V3RemindersPage());
      await _tap(tester, find.byKey(V3RemindersPage.fromKey));
      expect(find.byType(V3TimePicker), findsOneWidget);
      await _tap(tester, find.byKey(V3TimePicker.doneKey));
      final prefs = await SharedPreferences.getInstance();
      // Picking a time turns quiet hours on.
      expect(prefs.getBool('cove_quiet_hours_on_v1'), isTrue);
    });

    testWidgets('a saved window comes back', (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'cove_quiet_hours_on_v1': true,
        'cove_quiet_hours_start_v1': 21 * 60,
        'cove_quiet_hours_end_v1': 6 * 60 + 30,
      });
      await _pump(tester, const V3RemindersPage());
      expect(
        find.textContaining('Quiet from 9 PM to 6:30 AM', findRichText: true),
        findsWidgets,
      );
    });

    testWidgets('Bills, SIPs and Plans save and come back', (tester) async {
      await _pump(tester, const V3RemindersPage());
      for (final k in [
        V3RemindersPage.billsKey,
        V3RemindersPage.sipsKey,
        V3RemindersPage.plansKey,
      ]) {
        expect(_switchOn(tester, k), isTrue);
        await _tap(tester, find.byKey(k));
      }
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(ReminderSwitches.billsKey), isFalse);
      expect(prefs.getBool(ReminderSwitches.plansKey), isFalse);
      await _pump(tester, const V3RemindersPage());
      for (final k in [
        V3RemindersPage.billsKey,
        V3RemindersPage.sipsKey,
        V3RemindersPage.plansKey,
      ]) {
        expect(_switchOn(tester, k), isFalse);
      }
    });

    testWidgets('Evening mood on sets 9:30 PM', (tester) async {
      await _pump(tester, const V3RemindersPage());
      expect(_switchOn(tester, V3RemindersPage.moodKey), isFalse);
      await _tap(tester, find.byKey(V3RemindersPage.moodKey));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('v3_mood_reminder_minutes'), 21 * 60 + 30);
    });
  });

  group('The switches and quiet hours hold back local reminders', () {
    Future<(NotificationPipeline, FakeNotificationSink)> pipeline() async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final sink = FakeNotificationSink();
      return (
        NotificationPipeline(
          database: db,
          sink: sink,
          sharedPreferences: await SharedPreferences.getInstance(),
          getViewerUserId: () => 'user-saba',
        ),
        sink,
      );
    }

    final plan = composePlanReminder(
      title: 'Movie night',
      minutesBefore: 60,
      startLabel: '7 PM',
      planId: 'p1',
    );

    test('Plans off: not scheduled, and any earlier copy is cancelled', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        ReminderSwitches.plansKey: false,
      });
      final (p, sink) = await pipeline();
      final r = await p.scheduleLocalReminder(
        copy: plan,
        scheduledAt: DateTime(2026, 10, 21, 18),
        tag: 'plan_reminder:p1',
      );
      expect(r, isNull);
      expect(sink.scheduled, isEmpty);
      expect(sink.cancelled.single.tag, 'plan_reminder:p1');
    });

    test('inside quiet hours nothing buzzes, except a bill due that day', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'cove_quiet_hours_on_v1': true,
      });
      final (p, sink) = await pipeline();
      expect(
        await p.scheduleLocalReminder(
          copy: plan,
          scheduledAt: DateTime(2026, 10, 21, 23),
        ),
        isNull,
      );
      expect(
        await p.scheduleLocalReminder(
          copy: plan,
          scheduledAt: DateTime(2026, 10, 21, 18),
        ),
        isNotNull,
      );
      final bill = composeCommitmentDueTodayEveningReminder(name: 'Rent');
      expect(bill.eventType, ReminderSwitches.billDueTodayEvent);
      expect(
        await p.scheduleLocalReminder(
          copy: bill,
          scheduledAt: DateTime(2026, 10, 21, 23),
        ),
        isNotNull,
      );
      expect(sink.scheduled, hasLength(2));
    });

    test('an ask comes through quiet hours and a muted Plans', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'cove_quiet_hours_on_v1': true,
      });
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await db.saveNotificationPreferences(
        muteSubscriptions: false,
        muteLists: false,
        muteExpenses: false,
        muteHabits: false,
        muteCalendar: true,
      );
      final sink = FakeNotificationSink();
      final p = NotificationPipeline(
        database: db,
        sink: sink,
        sharedPreferences: await SharedPreferences.getInstance(),
        getViewerUserId: () => 'user-saba',
        decryptEvent:
            ({
              required String homeId,
              required String eventId,
              required String eventType,
              required Map<String, dynamic> data,
            }) async => DecryptedEvent(
              id: eventId,
              homeId: homeId,
              eventType: eventType,
              actorId: 'user-ancy',
              payload: const <String, dynamic>{'title': 'Dinner'},
            ),
      );
      final result = await withClock(
        Clock.fixed(DateTime(2026, 11, 14, 23, 15)),
        () => p.handleRemoteMessage(
          const RemoteMessage(
            data: <String, dynamic>{
              'home_id': 'home-1',
              'event_id': 'ev-ask',
              'event_type': 'time_ask_created',
            },
          ),
        ),
      );
      expect(result.kind, isNot(PipelineOutcomeKind.muted));
      expect(isAlwaysThroughEventType('time_ask_answered'), isTrue);
      expect(isAlwaysThroughEventType('calendar_event_added'), isFalse);
    });
  });

  group('Backup and restore (692:47298), with a fake backup service', () {
    final backed = DriveBackupState(
      isLoaded: true,
      isConnected: true,
      accountEmail: 'saba@example.com',
      hasPassphrase: true,
      lastBackupAt: DateTime(2026, 10, 21, 2, 14),
    );

    testWidgets('BACKED UP, the real time, where; the switch; two buttons', (
      tester,
    ) async {
      final nightly = <bool>[];
      var backUps = 0;
      var restores = 0;
      await _pump(
        tester,
        V3BackupPage(
          onBackUp: (_, _) async => backUps++,
          onRestore: (_) async => restores++,
        ),
        overrides: profileOverrides(
          backupController: () => _Backup(backed, nightly),
        ),
      );
      expect(find.text('BACKED UP'), findsOneWidget);
      expect(
        find.textContaining('Today, 2:14 AM', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text("To Saba's Google Drive. Only Cove can read it."),
        findsOneWidget,
      );
      expect(find.text(V3BackupPage.foot), findsOneWidget);
      expect(_switchOn(tester, V3BackupPage.nightlyKey), isTrue);
      await _tap(tester, find.byKey(V3BackupPage.nightlyKey));
      expect(nightly, [false]);
      await _tap(tester, find.byKey(V3BackupPage.backUpNowKey));
      await _tap(tester, find.byKey(V3BackupPage.restoreKey));
      expect(backUps, 1);
      expect(restores, 1);
    });

    testWidgets('the buttons carry the new icons, 20 and ink', (tester) async {
      await _pump(
        tester,
        const V3BackupPage(),
        overrides: profileOverrides(backup: backed),
      );
      for (final e in {
        V3BackupPage.backUpNowKey: V3IconKey.upload,
        V3BackupPage.restoreKey: V3IconKey.restore,
      }.entries) {
        final icon = tester.widget<V3Icon>(
          find.descendant(of: find.byKey(e.key), matching: find.byType(V3Icon)),
        );
        expect(icon.icon, e.value);
        expect(icon.size, 20);
        expect(icon.color, V3Colors.ink);
      }
    });

    testWidgets('web keeps "Available in the Cove Android app"', (
      tester,
    ) async {
      await _pump(
        tester,
        const V3BackupPage(),
        overrides: profileOverrides(
          backup: const DriveBackupState(isSupported: false),
        ),
      );
      expect(find.text(V3BackupPage.webLine), findsOneWidget);
      expect(find.byKey(V3BackupPage.backUpNowKey), findsNothing);
    });

    test('the time reads Today, Yesterday or a date', () {
      final now = DateTime(2026, 10, 21, 10);
      expect(v3BackupWhen(DateTime(2026, 10, 21, 2, 14), now), 'Today, 2:14 AM');
      expect(
        v3BackupWhen(DateTime(2026, 10, 20, 2, 14), now),
        'Yesterday, 2:14 AM',
      );
      expect(v3BackupWhen(DateTime(2026, 10, 2, 2, 14), now), '2 Oct, 2:14 AM');
    });
  });

  group('About Cove (692:47332)', () {
    testWidgets('burnt lockup, the real version, rows, Use the old Cove', (
      tester,
    ) async {
      await _pump(tester, const V3AboutPage());
      final logo = tester.widget<CoveLogo>(find.byKey(V3AboutPage.logoKey));
      expect(logo.color, V3Colors.burnt);
      expect(
        find.textContaining('Version v3.1-alpha.11 (25)', findRichText: true),
        findsOneWidget,
      );
      expect(find.text(V3AboutPage.tagline), findsOneWidget);
      expect(find.text("What's new"), findsOneWidget);
      expect(find.text('Terms'), findsOneWidget);
      expect(find.text('Privacy policy'), findsOneWidget);
      expect(find.text(V3AboutPage.oldCoveFoot), findsOneWidget);
    });

    testWidgets('each row opens a page that exists', (tester) async {
      await _pump(tester, const V3AboutPage());
      Future<void> back() async {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }

      await _tap(tester, find.byKey(V3AboutPage.rowKey(V3AboutRow.whatsNew)));
      expect(find.byType(ChangelogScreen), findsOneWidget);
      await back();
      for (final r in [V3AboutRow.terms, V3AboutRow.privacy]) {
        await _tap(tester, find.byKey(V3AboutPage.rowKey(r)));
        expect(find.byKey(V3TermsPage.pageKey), findsOneWidget);
        expect(find.text(V3TermsPage.title), findsOneWidget);
        await back();
      }
    });

    testWidgets('Use the old Cove asks with the frame words', (tester) async {
      await _pump(tester, const V3AboutPage());
      await _tap(tester, find.byKey(V3AboutPage.oldCoveKey));
      expect(find.byType(V3Popup), findsOneWidget);
      expect(find.text(V3OldCoveSwitch.line), findsOneWidget);
      expect(find.text('Stay'), findsOneWidget);
    });
  });

  group('Accessibility: 320 x 568 at 200%', () {
    final pages = <String, (Widget, List<Override> Function())>{
      'more settings': (const V3MoreSettingsPage(), profileOverrides),
      'activity': (
        const V3ActivityPage(),
        () => _activity([_item('a', _now)]),
      ),
      'notifications': (const V3NotificationsPage(), profileOverrides),
      'reminders': (const V3RemindersPage(), profileOverrides),
      'backup': (const V3BackupPage(), profileOverrides),
      'about': (const V3AboutPage(), profileOverrides),
      'terms': (const V3TermsPage(), profileOverrides),
    };
    for (final e in pages.entries) {
      testWidgets('${e.key} scrolls and nothing overflows', (tester) async {
        await _pump(
          tester,
          e.value.$1,
          overrides: e.value.$2(),
          size: const Size(320, 568),
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('every switch has a label and a state', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, const V3NotificationsPage());
      for (final a in V3NotifArea.values) {
        final node = tester.getSemantics(
          find.byKey(V3NotificationsPage.toggleKey(a)),
        );
        final data = node.getSemanticsData();
        expect(data.flagsCollection.isToggled, Tristate.isTrue);
        expect(data.label, startsWith(V3NotificationsPage.copyFor(a).$1));
      }
      handle.dispose();
    });
  });

  group('Icons and words', () {
    test('upload and restore are in the icon set, drawn as in the pack', () {
      String path(String svg) => RegExp(
        r'<path d="([^"]+)"',
      ).allMatches(svg).map((m) => m.group(1)).join('|');
      final proto = File(
        'docs/cove-v2-handoff/03-prototype/src/icons.js',
      ).readAsStringSync();
      for (final e in {
        V3IconKey.upload: 'upload',
        V3IconKey.restore: 'restore',
      }.entries) {
        final asset = e.key.spec.assetPath!;
        expect(File(asset).existsSync(), isTrue, reason: asset);
        final svg = File(asset).readAsStringSync();
        expect(svg, contains('viewBox="0 0 24 24"'));
        expect(svg, contains('stroke-width="1.5"'));
        final want = RegExp(
          "'${e.value}':\\[24,'<path d=\"([^\"]+)\"",
        ).firstMatch(proto)!.group(1);
        expect(path(svg), want);
      }
    });

    testWidgets('the icons draw at 20 in ink', (tester) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              V3Icons.of(V3IconKey.upload, size: 20, excludeFromSemantics: true),
              V3Icons.of(V3IconKey.restore, size: 20, excludeFromSemantics: true),
            ],
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });

    test('no "laptop" and no "cove.app/pair" in any pairing or settings '
        'string', () {
      // Loans ("Phones, laptops, no-cost EMIs.") and fixtures may say laptop;
      // nothing about pairing a device may.
      final literal = RegExp('\'[^\'\\n]*\'|"[^"\\n]*"');
      for (final dir in [
        'lib/v3/joining',
        'lib/v3/more/profile',
        'lib/sync/key_management',
        'lib/v3/home',
      ]) {
        for (final f in Directory(dir).listSync(recursive: true)) {
          if (f is! File || !f.path.endsWith('.dart')) continue;
          final src = f.readAsStringSync();
          for (final m in literal.allMatches(src)) {
            final s = m.group(0)!.toLowerCase();
            expect(s.contains('laptop'), isFalse, reason: '${f.path}: $s');
            expect(s.contains('cove.app/pair'), isFalse, reason: f.path);
          }
        }
      }
    });

    test('export and the pages here never log', () {
      for (final path in [
        'lib/v3/more/export/v3_export_sheet.dart',
        'lib/v3/more/export/cove_export.dart',
        'lib/v3/more/profile/v3_activity_page.dart',
        'lib/v3/more/profile/v3_about_page.dart',
        'lib/v3/more/profile/v3_more_settings_page.dart',
      ]) {
        final src = File(path).readAsStringSync();
        for (final banned in ['debugPrint', 'print(', 'log(']) {
          expect(src.contains(banned), isFalse, reason: '$path: $banned');
        }
      }
    });
  });
}
