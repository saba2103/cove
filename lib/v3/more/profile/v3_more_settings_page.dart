import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/activity/activity_screen.dart';
import '../../../features/changelog/changelog_screen.dart';
import '../../../features/home/about_cove_screen.dart';
import '../../../features/notifications/notification_controller.dart';
import '../../../features/profile/currency_selector_sheet.dart';
import '../../../features/profile/preferences_controller.dart';
import '../../../features/roadmap/roadmap_screen.dart';
import '../../home/v3_home_actions.dart' show openV3PairingInvite;
import '../../shell/v3_nav.dart';
import '../../theme/v3_tokens.dart';
import '../../widgets/v3_widgets.dart';
import 'v3_old_cove_switch.dart';
import 'v3_profile_page.dart' show v3DisplayVersion, v3ProfileRow;
import 'v3_profile_pages.dart';

/// Every row on More settings.
enum V3MoreSettingsRow {
  notifications,
  currency,
  pairDevice,
  activity,
  backup,
  about,
  // NO-FRAME rows moved here from Profile by V3.20e.
  roadmap,
  howPrivate,
}

/// Rows the frame (692:47062) does not show: moved from Profile (V3.20e).
const Set<V3MoreSettingsRow> kV3MoreSettingsUnframedRows = {
  V3MoreSettingsRow.roadmap,
  V3MoreSettingsRow.howPrivate,
};

/// Profile › Settings › **More settings** (change 56). V3.20e moves the
/// Profile rows the 5 Dec frame does not show here, so none is lost; V3.20f
/// builds this page to its frame (692:47062).
// NO-FRAME (until V3.20f): the settings page shell with today's rows.
class V3MoreSettingsPage extends ConsumerWidget {
  static const String routeName = '/v3/more/profile/settings';
  static const ValueKey<String> pageKey = ValueKey('v3_more_settings_page');
  static ValueKey<String> rowKey(V3MoreSettingsRow row) =>
      ValueKey('v3_more_settings_row_${row.name}');

  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3MoreSettingsPage({super.key, this.onSelectNavPlace});

  static Future<void> push(
    BuildContext context, {
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) => Navigator.of(context).push<void>(
    CupertinoPageRoute<void>(
      settings: const RouteSettings(name: routeName),
      builder: (_) => V3MoreSettingsPage(onSelectNavPlace: onSelectNavPlace),
    ),
  );

  Future<void> _push(BuildContext context, Widget page) =>
      Navigator.of(context).push<void>(
        CupertinoPageRoute<void>(builder: (_) => page),
      );

  void _open(BuildContext context, WidgetRef ref, V3MoreSettingsRow row) {
    final nav = onSelectNavPlace;
    final Future<void> f = switch (row) {
      V3MoreSettingsRow.notifications => _push(
        context,
        V3NotificationsPage(onSelectNavPlace: nav),
      ),
      V3MoreSettingsRow.currency => CurrencySelectorSheet.show(context),
      // V3.20b: one page pairs a phone, the partner's or another of yours.
      V3MoreSettingsRow.pairDevice => openV3PairingInvite(context, ref),
      V3MoreSettingsRow.activity => _push(context, const ActivityScreen()),
      V3MoreSettingsRow.backup => _push(
        context,
        V3BackupPage(onSelectNavPlace: nav),
      ),
      // `V3.10g`: its own toast host, so the tap counter always shows.
      V3MoreSettingsRow.about => _push(
        context,
        V3ToastHost(
          child: ChangelogScreen(onVersionTap: V3OldCoveSwitch().tap),
        ),
      ),
      V3MoreSettingsRow.roadmap => _push(context, const RoadmapScreen()),
      V3MoreSettingsRow.howPrivate => _push(context, const AboutCoveScreen()),
    };
    unawaited(f);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(notificationPreferencesProvider);
    final currency = ref.watch(currencyPreferenceProvider);
    final notifOn = [
      !prefs.muteLists,
      !prefs.muteExpenses,
      !prefs.muteSubscriptions,
      !prefs.muteHabits,
      !prefs.muteCalendar,
    ].where((on) => on).length;

    Widget row(
      V3MoreSettingsRow r, {
      required String title,
      String? line,
      required V3IconKey icon,
      bool last = false,
    }) => v3ProfileRow(
      key: rowKey(r),
      title: title,
      line: line,
      icon: icon,
      last: last,
      onTap: () => _open(context, ref, r),
    );

    return V3SettingsPageShell(
      pageKey: pageKey,
      title: 'More settings',
      onSelectNavPlace: onSelectNavPlace,
      children: [
        row(
          V3MoreSettingsRow.notifications,
          title: 'Notifications',
          line: '$notifOn of 5 on',
          icon: V3IconKey.bell,
        ),
        row(
          V3MoreSettingsRow.currency,
          title: 'Currency',
          line: '${currency.symbol} ${currency.code}',
          icon: V3IconKey.money,
        ),
        row(
          V3MoreSettingsRow.pairDevice,
          title: 'Pair a device',
          line: "Your partner's phone, or another of yours",
          icon: V3IconKey.lock,
        ),
        row(
          V3MoreSettingsRow.activity,
          title: 'Activity',
          icon: V3IconKey.clock,
        ),
        row(
          V3MoreSettingsRow.backup,
          title: 'Backup and restore',
          line: kIsWeb
              ? 'Available in the Cove Android app'
              : 'End-to-end encrypted',
          icon: V3IconKey.savings,
        ),
        row(
          V3MoreSettingsRow.about,
          title: 'About Cove',
          line: "${v3DisplayVersion()} · What's fresh",
          icon: V3IconKey.note,
        ),
        row(
          V3MoreSettingsRow.roadmap,
          title: 'Roadmap and wishlist',
          icon: V3IconKey.flag,
        ),
        row(
          V3MoreSettingsRow.howPrivate,
          title: 'How Cove keeps this private',
          line: 'One page, plain words',
          icon: V3IconKey.shield,
          last: true,
        ),
        const SizedBox(height: V3Space.lg),
      ],
    );
  }
}
