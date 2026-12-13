import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_sync_tick.dart';
import 'package:cove/features/activity/activity_models.dart';
import 'package:cove/features/backup/drive_backup_controller.dart';
import 'package:cove/features/notifications/notification_controller.dart';
import 'package:cove/features/notifications/notification_models.dart';
import 'package:cove/features/profile/preferences_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/share_gate.dart';
import 'package:cove/v3/privacy/share_providers.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/more/more_page_providers.dart';
import 'package:cove/v3/more/profile/v3_profile_page.dart';
import 'package:cove/v3/more/profile/v3_about_page.dart';
import 'package:cove/v3/more/profile/v3_activity_page.dart';
import 'package:cove/v3/more/profile/v3_more_settings_page.dart';
import 'package:cove/v3/more/profile/v3_profile_pages.dart';
import 'package:cove/v3/more/profile/v3_profile_sheets.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

/// The frame's day (placeholder) and home (made in Jun 2026, placeholder).
final DateTime kProfileNow = DateTime(2026, 10, 21, 10, 30);
final LocalHome kProfileHome = LocalHome(
  id: 'home_profile',
  name: 'Our home',
  currency: 'INR',
  createdAt: DateTime(2026, 6, 12),
  createdBy: 'user_saba',
);

/// Notification switches held in memory.
class ProfileTestNotifPrefs extends NotificationPreferencesNotifier {
  final NotificationPreferences initial;
  ProfileTestNotifPrefs([this.initial = const NotificationPreferences()]);

  @override
  NotificationPreferences build() => initial;

  @override
  Future<void> toggleModule(NotificationModule module) =>
      setModuleMuted(module, !state.isMuted(module));

  @override
  Future<void> setModuleMuted(NotificationModule module, bool muted) async {
    state = switch (module) {
      NotificationModule.lists => state.copyWith(muteLists: muted),
      NotificationModule.expenses => state.copyWith(muteExpenses: muted),
      NotificationModule.subscriptions => state.copyWith(
        muteSubscriptions: muted,
      ),
      NotificationModule.habits => state.copyWith(muteHabits: muted),
      _ => state.copyWith(muteCalendar: muted),
    };
  }
}

/// Saba's own profile, no photo, held in memory; [saved] logs each save.
class ProfileTestUser extends UserProfileNotifier {
  final List<String> saved;
  final String? photo;
  ProfileTestUser({List<String>? saved, this.photo}) : saved = saved ?? [];

  @override
  UserProfileState build() => UserProfileState(
    displayName: 'Saba',
    avatarUrl: photo,
    email: 'saba@example.com',
  );

  @override
  Future<void> saveProfile({
    required String displayName,
    String? avatarUrl,
    required bool useInitials,
  }) async {
    saved.add('$displayName|${avatarUrl ?? '-'}|$useInitials');
    state = UserProfileState(
      displayName: displayName,
      avatarUrl: avatarUrl,
      email: state.email,
    );
  }
}

class ProfileTestHasPartner extends ActiveHomePartnerNotifier {
  final bool value;
  ProfileTestHasPartner(this.value);

  @override
  bool build() => value;
}

class _Inr extends CurrencyNotifier {
  @override
  CurrencyOption build() =>
      supportedCurrencies.firstWhere((c) => c.code == 'INR');
}

class ProfileTestBackup extends DriveBackupController {
  final DriveBackupState initial;
  ProfileTestBackup(this.initial);

  @override
  DriveBackupState build() => initial;
}

/// Profile and settings as Saba's phone sees it. [partner] null is day one
/// (nobody invited yet); [homes] above 1 shows Switch home; [loading] keeps
/// the home stream waiting.
List<Override> profileOverrides({
  String? partner = 'Ancy',
  bool? hasPartner,
  int homes = 1,
  bool loading = false,
  bool showUnshipped = true,
  ProfileTestUser Function()? user,
  NotificationPreferences notif = const NotificationPreferences(),
  DriveBackupState backup = const DriveBackupState(
    isLoaded: true,
    isConnected: true,
    accountEmail: 'saba@example.com',
    hasPassphrase: true,
  ),
  DriveBackupController Function()? backupController,
}) => [
  v3HomeHeaderProvider.overrideWithValue(
    V3HomeHeaderData(
      viewer: const V3AvatarPerson(name: 'Saba'),
      partner: partner == null ? null : V3AvatarPerson(name: partner),
      currentUserId: 'user_saba',
      partnerUserId: partner == null ? null : 'user_ancy',
    ),
  ),
  activeHomeProvider.overrideWith(
    (ref) => loading ? const Stream<LocalHome?>.empty() : Stream.value(kProfileHome),
  ),
  // V3.21g: a partner who joined with no name yet is [hasPartner] true with
  // [partner] null.
  activeHomeHasPartnerProvider.overrideWith(
    () => ProfileTestHasPartner(hasPartner ?? partner != null),
  ),
  userHomesProvider.overrideWith(
    (ref) => Stream.value([
      for (var i = 0; i < homes; i++)
        i == 0 ? kProfileHome : kProfileHome.copyWith(id: 'home_$i'),
    ]),
  ),
  notificationPreferencesProvider.overrideWith(
    () => ProfileTestNotifPrefs(notif),
  ),
  currencyPreferenceProvider.overrideWith(_Inr.new),
  driveBackupProvider.overrideWith(
    backupController ?? () => ProfileTestBackup(backup),
  ),
  v3MoreShowUnshippedProvider.overrideWithValue(showUnshipped),
  if (user != null) userProfileProvider.overrideWith(user),
];

FormattedActivityItem _act(
  String id,
  DateTime at,
  String actor,
  String type,
  Map<String, dynamic> payload, {
  String action = '',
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

/// Activity as the frame (692:47105) shows it, on the frame's day.
List<FormattedActivityItem> profileActivityFixture() => [
  _act('a1', DateTime(2026, 10, 21, 10, 28), 'Ancy', 'expense_logged', {
    'title': 'Toit',
    'category': 'Eating out',
    'amount': 2491,
    'currency': 'INR',
  }),
  _act(
    'a2',
    DateTime(2026, 10, 21, 9, 12),
    'You',
    'commitment_payment_updated',
    {},
    action: 'ticked Rent paid',
  ),
  _act(
    'a3',
    DateTime(2026, 10, 21, 8, 40),
    'Ancy',
    'calendar_event_updated',
    {},
    action: 'moved Movie night',
  ),
  _act(
    'a4',
    DateTime(2026, 10, 20, 18, 5),
    'You',
    'expense_logged',
    {'title': 'Car service', 'category': 'Fuel', 'amount': 4200},
  ),
  _act('a5', DateTime(2026, 10, 20, 11), 'Ancy', 'device_paired', {}),
];

/// A birthday for the Edit profile goldens (placeholder, 14 Mar).
Future<DateTime?> profileTestBirthday(String _) async => DateTime(2000, 3, 14);
Future<void> profileTestWriteBirthday(String _, DateTime? _) async {}

/// Profile and settings (`V3.8i`, Figma `486:11950`) and its unframed pages,
/// at 393 and 320, 1x and 2x.
void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{
      'cove_quiet_hours_on_v1': true,
    });
  });

  const widths = [Size(393, 852), Size(320, 700)];
  final cases = <String, (Widget, List<Override> Function())>{
    // 692:13188
    'v3_profile': (const V3ProfilePage(), profileOverrides),
    // 692:13188 with nobody invited yet.
    'v3_profile_day_one': (
      const V3ProfilePage(),
      () => profileOverrides(partner: null),
    ),
    // No frame: Privacy, Reminders, Notifications, Backup and restore.
    // 692:47146 (V3.20g): the switches all on, and Your spends off (the
    // off words and the top line are NO-FRAME).
    'v3_profile_privacy': (const V3PrivacyPage(), profileOverrides),
    'v3_profile_privacy_spends_off': (
      const V3PrivacyPage(),
      () => [
        ...profileOverrides(),
        shareSwitchesProvider.overrideWith(
          () => ShareSwitchesNotifier(const ShareSwitches(spends: false)),
        ),
      ],
    ),
    // NO-FRAME (V3.20h): Your mood and Your habits off, their words.
    'v3_profile_privacy_mood_habits_off': (
      const V3PrivacyPage(),
      () => [
        ...profileOverrides(),
        shareSwitchesProvider.overrideWith(
          () => ShareSwitchesNotifier(
            const ShareSwitches(mood: false, habits: false),
          ),
        ),
      ],
    ),
    // NO-FRAME (V3.20g): the lists Privacy had, behind More settings.
    'v3_how_private': (const V3HowPrivatePage(), profileOverrides),
    'v3_profile_reminders': (const V3RemindersPage(), profileOverrides),
    'v3_profile_notifications': (
      const V3NotificationsPage(),
      () => profileOverrides(
        notif: const NotificationPreferences(muteCalendar: true),
      ),
    ),
    'v3_profile_backup': (
      const V3BackupPage(),
      () => profileOverrides(
        backup: DriveBackupState(
          isLoaded: true,
          isConnected: true,
          accountEmail: 'saba@example.com',
          hasPassphrase: true,
          lastBackupAt: DateTime(2026, 10, 21, 2, 14),
        ),
      ),
    ),
    // 692:13442 (V3.20e), with and without a partner.
    'v3_profile_edit': (
      const V3EditProfileSheet(
        readBirthday: profileTestBirthday,
        writeBirthday: profileTestWriteBirthday,
      ),
      () => profileOverrides(user: ProfileTestUser.new),
    ),
    'v3_profile_edit_no_partner': (
      const V3EditProfileSheet(
        readBirthday: profileTestBirthday,
        writeBirthday: profileTestWriteBirthday,
      ),
      () => profileOverrides(partner: null, user: ProfileTestUser.new),
    ),
    // V3.20f: More settings 692:47062, Activity 692:47105, About 692:47332,
    // Reminders 692:47195, Notifications 692:47252, Backup 692:47298.
    'v3_more_settings': (const V3MoreSettingsPage(), profileOverrides),
    'v3_activity': (
      const V3ActivityPage(),
      () => [
        ...profileOverrides(),
        v3ActivityItemsProvider.overrideWith(
          (ref) => Stream.value(profileActivityFixture()),
        ),
      ],
    ),
    'v3_activity_empty': (
      const V3ActivityPage(),
      () => [
        ...profileOverrides(),
        v3ActivityItemsProvider.overrideWith(
          (ref) => Stream.value(const <FormattedActivityItem>[]),
        ),
      ],
    ),
    'v3_about': (const V3AboutPage(), profileOverrides),
    // NO-FRAME: Terms and privacy policy.
    'v3_terms': (const V3TermsPage(), profileOverrides),
  };
  // The whole page in one image, to set beside the frame (rule 10).
  testWidgets('v3_profile_full', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_profile_full',
      const V3ProfilePage(),
      widths: const [Size(393, 2000)],
      textScales: const [1.0],
      overrides: profileOverrides(),
      clock: Clock.fixed(kProfileNow),
    );
  });
  for (final entry in cases.entries) {
    testWidgets(entry.key, (tester) async {
      await v3ScreenGoldenMatrix(
        tester,
        entry.key,
        entry.value.$1,
        widths: widths,
        overrides: entry.value.$2(),
        clock: Clock.fixed(kProfileNow),
      );
    });
  }
}
