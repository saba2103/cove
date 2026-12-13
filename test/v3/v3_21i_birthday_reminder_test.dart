// V3.21i: the birthday reaches the partner's phone, and a reminder a week
// before. Two phones on a fake relay, the reminder maths, the switches and
// quiet hours, the Calendar's gift row and Home's next big day, Leave and
// Delete everything, and no birthday or name in a log.

import 'dart:io';

import 'package:cove/core/storage/app_file_stores.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/profile/delete_data_dialog.dart' show appFileRootsProvider;
import 'package:cove/features/home/home_controller.dart';
import 'package:cove/features/notifications/notification_controller.dart';
import 'package:cove/features/notifications/notification_copy.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/notification_service.dart';
import 'package:cove/features/notifications/quiet_hours.dart';
import 'package:cove/features/notifications/reminder_switches.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/documents/documents_providers.dart' show v3PaperFilesRootProvider;
import 'package:cove/v3/home/v3_home_time.dart';
import 'package:cove/v3/more/files/file_sync_providers.dart';
import 'package:cove/v3/more/profile/birthday.dart';
import 'package:cove/v3/more/profile/delete_ask_flow.dart';
import 'package:cove/v3/more/profile/v3_profile_sheets.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/calendar/calendar_range_data.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _home = 'home_21i';

/// One phone's secure storage.
class _Storage extends FlutterSecureStorage {
  final Map<String, String> map = {};

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      map.remove(key);
    } else {
      map[key] = value;
    }
  }

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => map[key];

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => map.remove(key);
}

class _Sink implements LocalNotificationSink {
  final scheduled = <({RenderedNotification n, DateTime at})>[];
  final cancelled = <({int id, String? tag})>[];

  @override
  Future<void> show(RenderedNotification notification) async {}

  @override
  Future<void> schedule(
    RenderedNotification notification, {
    required DateTime scheduledAt,
  }) async => scheduled.add((n: notification, at: scheduledAt));

  @override
  Future<void> cancel({required int id, String? tag}) async =>
      cancelled.add((id: id, tag: tag));

  @override
  Future<void> cancelAll() async {}
}

/// A phone: its database and secure storage. The relay hands the other
/// phone the payload as the engine opens it.
class _Phone {
  _Phone(this.userId);
  final String userId;
  final db = AppDatabase(NativeDatabase.memory());
  final storage = _Storage();
  late final store = LocalStateStoreImpl(db, storage: storage);

  Future<DateTime?> partnerBirthday() =>
      PartnerBirthdayStore(storage).read(_home);

  Future<void> receive(String from, Map<String, dynamic> payload) =>
      store.applyEvent(
        eventId: 'ev_${payload.hashCode}_${DateTime.now().microsecond}',
        homeId: _home,
        eventType: 'member_profile_updated',
        payload: payload,
        timestamp: DateTime.utc(2026, 12, 13),
        authorId: from,
      );
}

Map<String, dynamic> _profile(String name, DateTime? birthday) => {
  'display_name': name,
  'avatar_url': null,
  'use_initials': true,
  'user_id': 'u_saba',
  kBirthdayPayloadKey: encodeBirthday(birthday),
};

class _Auth extends AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() =>
      const AsyncValue.data(CoveUser(id: 'u_saba', email: 'x@y.z'));
}

class _Fixed extends PartnerBirthdayNotifier {
  _Fixed(this.day);
  final DateTime? day;
  @override
  DateTime? build() => day;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late List<String> logs;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    logs = <String>[];
    final before = debugPrint;
    debugPrint = (String? m, {int? wrapWidth}) => logs.add(m ?? '');
    addTearDown(() => debugPrint = before);
  });

  void expectNoBirthdayInLogs() {
    final text = logs.join('\n');
    for (final s in ['Saba', 'Ancy', '12-20', '20 Dec', '02-29', 'birthday is']) {
      expect(text, isNot(contains(s)), reason: s);
    }
  }

  group('wire form', () {
    test('"MM-DD" both ways; junk is not a day', () {
      expect(encodeBirthday(DateTime(2000, 3, 9)), '03-09');
      expect(encodeBirthday(null), isNull);
      expect(decodeBirthday('02-29'), DateTime(2000, 2, 29));
      for (final bad in ['13-01', '02-30', '00-10', 'x', '1990-02-01', 7]) {
        expect(decodeBirthday(bad), isNull, reason: '$bad');
      }
    });
  });

  group('the reminder day', () {
    final now = DateTime(2026, 12, 13, 10); // 10:00, after 9:00
    DateTime? at(int m, int d, {DateTime? from, QuietHours? quiet}) =>
        nextBirthdayReminder(
          birthday: DateTime(2000, m, d),
          now: from ?? now,
          quiet: quiet ?? const QuietHours(),
        )?.at;

    test('a birthday today: next year, seven days before at 9:00', () {
      expect(at(12, 13), DateTime(2027, 12, 6, 9));
    });

    test('a birthday in a week: today at 9:00, or next year once 9:00 has gone',
        () {
      expect(at(12, 20, from: DateTime(2026, 12, 13, 8)), DateTime(2026, 12, 13, 9));
      expect(at(12, 20), DateTime(2027, 12, 13, 9));
    });

    test('a birthday tomorrow is inside the week: next year', () {
      expect(at(12, 14), DateTime(2027, 12, 7, 9));
    });

    test('a birthday in early January: late December', () {
      expect(at(1, 3), DateTime(2026, 12, 27, 9));
    });

    test('29 Feb: 28 Feb in a year without one (21 Feb), 29 Feb in a leap year',
        () {
      final next = nextBirthdayReminder(birthday: DateTime(2000, 2, 29), now: now)!;
      expect(next.day, DateTime(2027, 2, 28));
      expect(next.at, DateTime(2027, 2, 21, 9));
      expect(
        at(2, 29, from: DateTime(2027, 3, 1)),
        DateTime(2028, 2, 22, 9),
      );
    });

    test('quiet hours over 9:00 move it to when they end, the same day', () {
      const quiet = QuietHours(on: true, startMinutes: 22 * 60, endMinutes: 10 * 60);
      expect(at(12, 25, quiet: quiet), DateTime(2026, 12, 18, 10));
      // Quiet hours that end before 9:00 change nothing.
      expect(at(12, 25, quiet: const QuietHours(on: true)), DateTime(2026, 12, 18, 9));
    });
  });

  group('two phones (fake relay)', () {
    test('set, change and clear travel; the store follows each', () async {
      final ancy = _Phone('u_ancy');
      addTearDown(ancy.db.close);

      await ancy.receive('u_saba', _profile('Saba', DateTime(2000, 12, 20)));
      expect(await ancy.partnerBirthday(), DateTime(2000, 12, 20));
      expect(ancy.storage.map[partnerBirthdayKey(_home)], '12-20');

      await ancy.receive('u_saba', _profile('Saba', DateTime(2000, 2, 29)));
      expect(await ancy.partnerBirthday(), DateTime(2000, 2, 29));

      await ancy.receive('u_saba', _profile('Saba', null));
      expect(await ancy.partnerBirthday(), isNull);
      expect(ancy.storage.map.containsKey(partnerBirthdayKey(_home)), isFalse);
      // The name still travels as before.
      expect(ancy.storage.map['cove_partner_name_$_home'], 'Saba');
      expectNoBirthdayInLogs();
    });

    test('a payload from a phone without V3.21i (no key) changes nothing',
        () async {
      final ancy = _Phone('u_ancy');
      addTearDown(ancy.db.close);
      await ancy.receive('u_saba', _profile('Saba', DateTime(2000, 12, 20)));
      final old = _profile('Saba', null)..remove(kBirthdayPayloadKey);
      await ancy.receive('u_saba', old);
      expect(await ancy.partnerBirthday(), DateTime(2000, 12, 20));
      // A key that is not a day is ignored too.
      await ancy.receive('u_saba', _profile('Saba', null)..[kBirthdayPayloadKey] = '1990');
      expect(await ancy.partnerBirthday(), DateTime(2000, 12, 20));
    });

    test('a phone without the feature reads only the keys it knows', () {
      // The pre-V3.21i receiver reads display_name, actor_name, avatar_url,
      // user_id and use_initials; the new key sits beside them.
      final p = _profile('Saba', DateTime(2000, 12, 20));
      expect(p.keys.toSet().difference({
        'display_name',
        'avatar_url',
        'use_initials',
        'user_id',
      }), {kBirthdayPayloadKey});
      expect(p[kBirthdayPayloadKey], isA<String>());
    });

    test('Save on Edit profile sends the birthday with the profile', () async {
      final sent = <Map<String, dynamic>>[];
      final c = ProviderContainer(
        overrides: [
          authProvider.overrideWith(_Auth.new),
          supabaseClientProvider.overrideWithValue(null),
          coveEmitActionProvider.overrideWithValue(({
            required String eventType,
            required Map<String, dynamic> payload,
            String? targetHomeId,
          }) async {
            if (eventType == 'member_profile_updated') sent.add(payload);
          }),
        ],
      );
      addTearDown(c.dispose);
      c.read(activeHomeIdProvider.notifier).setActiveHome(_home);
      final profile = c.read(userProfileProvider.notifier);

      await V3ProfileBirthday.write('u_saba', DateTime(2000, 12, 20));
      await profile.saveProfile(displayName: 'Saba', useInitials: true);
      await V3ProfileBirthday.write('u_saba', DateTime(2000, 1, 5));
      await profile.saveProfile(displayName: 'Saba', useInitials: true);
      await V3ProfileBirthday.write('u_saba', null);
      await profile.saveProfile(displayName: 'Saba', useInitials: true);

      expect([for (final p in sent) p[kBirthdayPayloadKey]], ['12-20', '01-05', null]);
      expect(sent.every((p) => p.containsKey(kBirthdayPayloadKey)), isTrue);

      // The partner's phone follows each one.
      final ancy = _Phone('u_ancy');
      addTearDown(ancy.db.close);
      final seen = <DateTime?>[];
      for (final p in sent) {
        await ancy.receive('u_saba', p);
        seen.add(await ancy.partnerBirthday());
      }
      expect(seen, [DateTime(2000, 12, 20), DateTime(2000, 1, 5), null]);
      expectNoBirthdayInLogs();
    });
  });

  group('the reminder on the partner phone', () {
    late _Sink sink;
    late NotificationService service;
    setUp(() {
      sink = _Sink();
      service = NotificationService(notificationSink: sink);
    });

    test('scheduled seven days before at 9:00, words, tap target', () async {
      final next = await service.syncPartnerBirthdayReminder(
        name: 'Ancy',
        birthday: DateTime(2000, 12, 25),
        homeId: _home,
        now: DateTime(2026, 12, 13, 10),
      );
      expect(next?.at, DateTime(2026, 12, 18, 9));
      final s = sink.scheduled.single;
      expect(s.at, DateTime(2026, 12, 18, 9));
      expect(s.n.title, "Ancy's birthday is in a week.");
      expect(s.n.id, NotificationService.partnerBirthdayId);
      expect(s.n.tag, NotificationService.partnerBirthdayTag);
      expect(s.n.tapPayload.eventType, ReminderSwitches.birthdayEvent);
      expect(s.n.tapPayload.payload?['day'], '2026-12-25');
      expectNoBirthdayInLogs();
    });

    test('the Plans switch off: nothing scheduled, any earlier one cancelled',
        () async {
      SharedPreferences.setMockInitialValues({ReminderSwitches.plansKey: false});
      final next = await service.syncPartnerBirthdayReminder(
        name: 'Ancy',
        birthday: DateTime(2000, 12, 25),
        now: DateTime(2026, 12, 13, 10),
      );
      expect(next, isNull);
      expect(sink.scheduled, isEmpty);
      expect(
        sink.cancelled.map((c) => c.id),
        contains(NotificationService.partnerBirthdayId),
      );
    });

    test('quiet hours over 9:00: at their end', () async {
      await const QuietHours(on: true, startMinutes: 21 * 60, endMinutes: 9 * 60 + 30)
          .save();
      await service.syncPartnerBirthdayReminder(
        name: 'Ancy',
        birthday: DateTime(2000, 12, 25),
        now: DateTime(2026, 12, 13, 10),
      );
      expect(sink.scheduled.single.at, DateTime(2026, 12, 18, 9, 30));
    });

    test('cleared birthday or no partner name: cancelled, nothing scheduled',
        () async {
      // Nothing was scheduled: the plugin is not touched.
      await service.syncPartnerBirthdayReminder(name: 'Ancy', birthday: null);
      expect(sink.cancelled, isEmpty);
      await service.syncPartnerBirthdayReminder(
        name: 'Ancy',
        birthday: DateTime(2000, 12, 25),
        now: DateTime(2026, 12, 13, 10),
      );
      sink.scheduled.clear();
      await service.syncPartnerBirthdayReminder(name: 'Ancy', birthday: null);
      await service.syncPartnerBirthdayReminder(
        name: 'Ancy',
        birthday: DateTime(2000, 12, 25),
        now: DateTime(2026, 12, 13, 10),
      );
      sink.scheduled.clear();
      await service.syncPartnerBirthdayReminder(
        name: '',
        birthday: DateTime(2000, 12, 25),
      );
      expect(sink.scheduled, isEmpty);
      expect(sink.cancelled.length, 2);
      expect(composePartnerBirthdayReminder(name: 'Ancy').title,
          "Ancy's birthday is in a week.");
    });

    test('after a reboot or an update: the boot receiver is declared, and a '
        'fresh start schedules the same reminder again', () async {
      final manifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      for (final s in [
        'android.permission.RECEIVE_BOOT_COMPLETED',
        'com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver',
        'com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver',
        'android.intent.action.BOOT_COMPLETED',
        'android.intent.action.MY_PACKAGE_REPLACED',
      ]) {
        expect(manifest, contains(s));
      }
      final again = _Sink();
      await NotificationService(notificationSink: again)
          .syncPartnerBirthdayReminder(
            name: 'Ancy',
            birthday: DateTime(2000, 12, 25),
            now: DateTime(2026, 12, 13, 10),
          );
      await service.syncPartnerBirthdayReminder(
        name: 'Ancy',
        birthday: DateTime(2000, 12, 25),
        now: DateTime(2026, 12, 13, 10),
      );
      expect(again.scheduled.single.n.id, sink.scheduled.single.n.id);
      expect(again.scheduled.single.at, sink.scheduled.single.at);
    });
  });

  group('Calendar and Home', () {
    const people = V3TimePeople(
      viewerId: 'u_saba',
      partnerId: 'u_ancy',
      partnerName: 'Ancy',
    );
    final plan = partnerBirthdayPlan(
      homeId: _home,
      partnerId: 'u_ancy',
      name: 'Ancy',
      birthday: DateTime(2000, 12, 20),
    );

    test('the gift row on its day, every year', () {
      for (final year in [2026, 2027]) {
        final days = computeAgendaDays(
          inputs: V3CalendarInputs(
            sources: V3TimeSources(plans: [plan]),
            people: people,
          ),
          from: DateTime(year, 12, 19),
          days: 3,
          now: DateTime(2026, 12, 13, 10),
          who: V3CalendarWho.together,
          amount: (a) => '$a',
        );
        expect(days[0].gifts, isEmpty);
        expect(days[1].gifts.single.title, "Ancy's birthday");
        expect(days[1].plans, isEmpty);
      }
    });

    test("Home's next big day; a typed birthday is unchanged beside it", () {
      final typed = partnerBirthdayPlan(
        homeId: _home,
        partnerId: 'u_saba',
        name: 'Riya',
        birthday: DateTime(2000, 12, 30),
      ).copyWith(id: 'plan_riya');
      final next = homeNextBigDay(
        sources: V3TimeSources(plans: [typed, plan]),
        today: DateTime(2026, 12, 13),
        zone: CoveTimeZone.device,
      )!;
      expect(next.title, "Ancy's birthday");
      expect(next.daysAway, 7);
      final later = homeNextBigDay(
        sources: V3TimeSources(plans: [typed, plan]),
        today: DateTime(2026, 12, 21),
        zone: CoveTimeZone.device,
      )!;
      expect(later.planId, 'plan_riya');
      expect(later.title, "Riya's birthday");
    });

    test('the provider: only with a partner name and a shared birthday', () {
      DateTime? day;
      String? name = 'Ancy';
      ProviderContainer make() => ProviderContainer(
        overrides: [
          partnerBirthdayProvider.overrideWith(() => _Fixed(day)),
          v3TimePeopleProvider.overrideWithValue(
            V3TimePeople(viewerId: 'u_saba', partnerId: 'u_ancy', partnerName: name),
          ),
        ],
      );
      var c = make();
      expect(c.read(v3PartnerBirthdayPlanProvider), isNull);
      c.dispose();
      day = DateTime(2000, 12, 20);
      c = make();
      final p = c.read(v3PartnerBirthdayPlanProvider)!;
      expect(p.id, kPartnerBirthdayPlanId);
      expect((p.isBigDay, p.isAllDay, p.recurrence), (true, true, 'yearly'));
      c.dispose();
      name = null;
      c = make();
      expect(c.read(v3PartnerBirthdayPlanProvider), isNull);
      c.dispose();
    });
  });

  group('Leave and Delete everything', () {
    test('Leave this Cove removes the stored birthday and the reminder',
        () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final storage = _Storage();
      final sink = _Sink();
      await PartnerBirthdayStore(storage).write(_home, DateTime(2000, 12, 20));
      final c = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          supabaseClientProvider.overrideWithValue(null),
          homeKeyStoreProvider.overrideWithValue(HomeKeyStore(storage: _Storage())),
          fileSyncServiceProvider.overrideWithValue(null),
          partnerBirthdayStoreProvider.overrideWithValue(
            PartnerBirthdayStore(storage),
          ),
          notificationServiceProvider.overrideWithValue(
            NotificationService(notificationSink: sink),
          ),
        ],
      );
      addTearDown(c.dispose);
      await c.read(homeControllerProvider).leaveHome(_home);
      expect(storage.map.containsKey(partnerBirthdayKey(_home)), isFalse);
      expect(
        sink.cancelled.map((e) => e.id),
        contains(NotificationService.partnerBirthdayId),
      );
    });

    test('Delete everything cancels the reminder and empties secure storage',
        () async {
      await const FlutterSecureStorage().write(
        key: partnerBirthdayKey(_home),
        value: '12-20',
      );
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final tmp = Directory.systemTemp.createTempSync('v321i_');
      addTearDown(() {
        if (tmp.existsSync()) tmp.deleteSync(recursive: true);
      });
      final sink = _Sink();
      final c = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          v3PaperFilesRootProvider.overrideWithValue(() async => tmp),
          appFileRootsProvider.overrideWithValue(
            () async => <AppFileRoot, Directory>{},
          ),
          notificationServiceProvider.overrideWithValue(
            NotificationService(notificationSink: sink),
          ),
        ],
      );
      addTearDown(c.dispose);
      final steps = c.read(deleteStepsProvider);
      await steps.wipeThisPhone();
      await steps.deleteKeys();
      expect(await const PartnerBirthdayStore().read(_home), isNull);
      expect(
        sink.cancelled.map((e) => e.id),
        contains(NotificationService.partnerBirthdayId),
      );
    });
  });

  test('Edit profile keeps its reminder line only with a partner', () {
    expect(
      V3EditProfileSheet.reminderLine('Ancy'),
      'Cove reminds Ancy a week before your birthday.',
    );
    expect(V3EditProfileSheet.reminderLine(''), isNull);
  });

  test('the notification words are a calendar reminder, never a pipeline log',
      () {
    final copy = composePartnerBirthdayReminder(name: 'Ancy');
    expect(copy.eventType, ReminderSwitches.birthdayEvent);
    expect(const ReminderSwitches(plans: false).allows(copy.eventType), isFalse);
    expect(NotificationPipeline.unconditionallySilentEventTypes,
        contains('member_profile_updated'));
  });
}
