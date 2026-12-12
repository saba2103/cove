import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/backup/drive_backup_controller.dart';
import '../../../features/home/about_cove_screen.dart';
import '../../../features/notifications/notification_controller.dart';
import '../../../features/notifications/reminder_switches.dart';
import '../../../features/profile/preferences_controller.dart';
import '../../../features/roadmap/roadmap_screen.dart';
import '../../home/v3_home_actions.dart' show openV3PairingInvite;
import '../../pickers/v3_choice_pickers.dart' show V3PickerTallRow;
import '../../shell/v3_nav.dart';
import '../../theme/v3_tokens.dart';
import '../../widgets/v3_widgets.dart';
import 'v3_about_page.dart';
import 'v3_activity_page.dart';
import 'v3_profile_page.dart' show v3DisplayVersion;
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

/// "₹ Indian rupee": the symbol and the name in sentence case.
String v3CurrencyLine(CurrencyOption c) {
  final words = c.name.split(' ');
  final rest = [
    for (final w in words.skip(1)) w.toUpperCase() == w ? w : w.toLowerCase(),
  ];
  return '${c.symbol} ${[words.first, ...rest].join(' ')}';
}

/// "Google Drive · backed up today"; web says where backup lives.
String v3BackupRowLine(DriveBackupState s, DateTime now) {
  if (kIsWeb || !s.isSupported) return 'Available in the Cove Android app';
  final at = s.lastBackupAt;
  // NO-FRAME (PROPOSED): before the first backup.
  if (at == null) return 'Google Drive · not backed up yet';
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(at.year, at.month, at.day);
  final diff = today.difference(day).inDays;
  final when = diff <= 0
      ? 'today'
      : (diff == 1 ? 'yesterday' : 'on ${at.day} ${_months[at.month - 1]}');
  return 'Google Drive · backed up $when';
}

const List<String> _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Currency as a Phase 14 pop-up picker: every currency, the one in use
/// ticked; a tap picks and closes.
Future<void> showV3CurrencyPicker(BuildContext context, WidgetRef ref) async {
  final current = ref.read(currencyPreferenceProvider);
  final r = await V3Picker.show<CurrencyOption>(
    context,
    builder: (c) => v3CurrencyPicker(c, current: current),
  );
  final picked = r?.value;
  if (picked == null || picked.code == current.code) return;
  await ref.read(currencyPreferenceProvider.notifier).setCurrency(picked);
  if (context.mounted) {
    V3ToastHost.maybeOf(
      context,
    )?.show(CoveToastEntry(message: v3CurrencyLine(picked)));
  }
}

/// The picker [showV3CurrencyPicker] shows, built for a pop-up or a golden.
Widget v3CurrencyPicker(BuildContext ctx, {required CurrencyOption current}) =>
    V3Picker(
      label: 'Currency',
      chooser: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < supportedCurrencies.length; i++)
            V3PickerTallRow(
              name: v3CurrencyLine(supportedCurrencies[i]),
              semantics: v3CurrencyLine(supportedCurrencies[i]),
              picked: supportedCurrencies[i].code == current.code,
              first: i == 0,
              onTap: () => Navigator.of(
                ctx,
              ).pop(V3Picked<CurrencyOption>(supportedCurrencies[i])),
            ),
        ],
      ),
    );

/// Profile › Settings › **More settings** (change 56, 58; Figma `692:47062`):
/// Notifications, Currency, Pair a device, Activity, Backup and restore,
/// About Cove, then the NO-FRAME rows V3.20e moved here from Profile.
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

  Future<void> _push(BuildContext context, Widget page) => Navigator.of(
    context,
  ).push<void>(CupertinoPageRoute<void>(builder: (_) => page));

  void _open(BuildContext context, WidgetRef ref, V3MoreSettingsRow row) {
    final nav = onSelectNavPlace;
    final Future<void> f = switch (row) {
      V3MoreSettingsRow.notifications => _push(
        context,
        V3NotificationsPage(onSelectNavPlace: nav),
      ),
      V3MoreSettingsRow.currency => showV3CurrencyPicker(context, ref),
      // V3.20b: one page pairs a phone, the partner's or another of yours.
      V3MoreSettingsRow.pairDevice => openV3PairingInvite(context, ref),
      V3MoreSettingsRow.activity => _push(
        context,
        V3ActivityPage(onSelectNavPlace: nav),
      ),
      V3MoreSettingsRow.backup => _push(
        context,
        V3BackupPage(onSelectNavPlace: nav),
      ),
      V3MoreSettingsRow.about => _push(
        context,
        V3AboutPage(onSelectNavPlace: nav),
      ),
      V3MoreSettingsRow.roadmap => _push(context, const RoadmapScreen()),
      V3MoreSettingsRow.howPrivate => _push(context, const AboutCoveScreen()),
    };
    unawaited(f);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currency = ref.watch(currencyPreferenceProvider);
    final backup = ref.watch(driveBackupProvider);
    // Kept warm so Notifications opens with its switches already read.
    ref.watch(notificationPreferencesProvider);
    ref.watch(reminderSwitchesProvider);

    Widget row(
      V3MoreSettingsRow r, {
      required String title,
      String? line,
      bool last = false,
    }) => V3Row(
      key: rowKey(r),
      title: title,
      subLineWidget: line == null ? null : v3SettingsLine(line),
      trailing: V3Icons.of(
        V3IconKey.chevronRight,
        size: V3Size.chevron,
        color: V3Colors.graphite,
        excludeFromSemantics: true,
      ),
      showSeparator: !last,
      semanticLabel: line == null ? title : '$title. $line',
      excludeSemanticsWhenLabeled: true,
      onTap: () => _open(context, ref, r),
    );

    return V3SettingsPageShell(
      pageKey: pageKey,
      title: 'More settings',
      onSelectNavPlace: onSelectNavPlace,
      children: [
        const V3Section(label: 'Settings'),
        row(
          V3MoreSettingsRow.notifications,
          title: 'Notifications',
          line: 'Five areas, on or off',
        ),
        row(
          V3MoreSettingsRow.currency,
          title: 'Currency',
          line: v3CurrencyLine(currency),
        ),
        row(
          V3MoreSettingsRow.pairDevice,
          title: 'Pair a device',
          line: "Your partner's phone, or another of yours",
        ),
        row(
          V3MoreSettingsRow.activity,
          title: 'Activity',
          line: 'What changed, and who changed it',
        ),
        row(
          V3MoreSettingsRow.backup,
          title: 'Backup and restore',
          line: v3BackupRowLine(backup, clock.now()),
        ),
        row(
          V3MoreSettingsRow.about,
          title: 'About Cove',
          line: 'Version ${v3DisplayVersion()}',
        ),
        // NO-FRAME rows (V3.20e moved them off Profile so none is lost).
        row(V3MoreSettingsRow.roadmap, title: 'Roadmap and wishlist'),
        row(
          V3MoreSettingsRow.howPrivate,
          title: 'How Cove keeps this private',
          line: 'One page, plain words',
          last: true,
        ),
        const SizedBox(height: V3Space.lg),
      ],
    );
  }
}
