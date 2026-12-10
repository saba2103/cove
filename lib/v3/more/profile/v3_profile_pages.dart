import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../features/backup/drive_backup_controller.dart';
import '../../../features/backup/drive_backup_section.dart';
import '../../../features/backup/drive_backup_sheets.dart';
import '../../../features/notifications/notification_controller.dart';
import '../../../features/notifications/notification_models.dart';
import '../../../features/notifications/quiet_hours.dart';
import '../../../features/reminders/reminders_screen.dart';
import '../../documents/v3_documents_common.dart';
import '../../documents/v3_documents_page.dart';
import '../../home/v3_home_data.dart';
import '../../shell/v3_nav.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../time/sheets/time_sheet_widgets.dart' show V3TimeSwitch;
import '../../widgets/v3_widgets.dart';

// The pages behind Profile and settings rows that have no frame (`V3.8i`).
// Each is the Documents page shape (back, title, V3Section, V3Row) and rule 6.

/// One plain settings page: back, title, an optional line, then [children].
/// Shared with the Categories page (`V3.9g`).
class V3SettingsPageShell extends ConsumerStatefulWidget {
  final Key pageKey;
  final String title;
  final String? line;

  /// A sub-line with mono numbers, used instead of [line] ([lineChild]'s
  /// words go in [line] for the long sub-line rule).
  final Widget? lineChild;

  /// The header's right-hand button (Categories' +).
  final Widget? trailing;
  final List<Widget> children;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3SettingsPageShell({
    super.key,
    required this.pageKey,
    required this.title,
    this.line,
    this.lineChild,
    this.trailing,
    required this.children,
    this.onSelectNavPlace,
  });

  @override
  ConsumerState<V3SettingsPageShell> createState() =>
      _V3SettingsPageShellState();
}

class _V3SettingsPageShellState extends ConsumerState<V3SettingsPageShell> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomBar = v3DocumentsBottomBar(
      context,
      ref,
      hasBottomNav: true,
      scroll: _scroll,
      onSelectNavPlace: widget.onSelectNavPlace,
    );
    final header = Semantics(
      sortKey: const OrdinalSortKey(1),
      container: true,
      explicitChildNodes: true,
      child: V3PageHeader(
        title: widget.title,
        onBack: () => Navigator.of(context).maybePop(),
        subtitle: widget.lineChild == null ? widget.line : null,
        subtitleChild: widget.lineChild,
        subtitlePlain: widget.lineChild == null ? null : widget.line,
        subtitleStyle: V3Text.secondary,
        trailing: widget.trailing,
      ),
    );
    return V3Scaffold(
      key: widget.pageKey,
      controller: _scroll,
      topPadding: V3Scaffold.topPaddingFor(context) - V3Space.gridGap,
      headerGap: V3Space.lg,
      bottomBar: bottomBar,
      header: header,
      body: Semantics(
        sortKey: const OrdinalSortKey(2),
        container: true,
        explicitChildNodes: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: widget.children,
        ),
      ),
    );
  }
}

Widget _chevron() => V3Icons.of(
  V3IconKey.chevronRight,
  size: V3Size.chevron,
  color: V3Colors.graphite,
  excludeFromSemantics: true,
);

Widget _icon(V3IconKey key) => V3Icons.of(
  key,
  size: V3Space.pageMargin,
  color: V3Colors.ink,
  excludeFromSemantics: true,
);

String _partnerOr(WidgetRef ref, String fallback) {
  final name = ref.watch(v3HomeHeaderProvider).partner?.name.trim();
  return (name == null || name.isEmpty) ? fallback : name;
}

// --- Privacy: what Ancy sees ------------------------------------------------

/// The privacy page's lines, each from the Phase 8 decisions and the v3
/// decisions (rule 7). `{p}` is the partner's name.
class V3PrivacyCopy {
  static const String shared =
      'Money: spends, bills, income, savings and loans';
  static const String sharedPlans = 'Plans and routines';
  static const String sharedHabits = "Habits' streaks";
  static const String sharedTodos = 'To-do lists';
  // NO-FRAME (PROPOSED, V3.18i): a shared paper's files go too now.
  static const String sharedPapers =
      'Papers marked Both of you: the name, folder, dates, reminder and files';

  /// NO-FRAME (`V3.10d`, plural since `V3.11d`): the Home photos are the
  /// home's; Ancy to confirm.
  static const String sharedHomePhoto = 'The photos of you two on Home';

  static const String privateMood =
      'Mood. You share one day at a time, or none.';
  static const String privatePapers = 'Papers marked Just you';

  // NO-FRAME (PROPOSED, V3.18i): only private files never leave the phone
  // now; shared papers' files and shared days' photos and voice notes go.
  static const String neverPaperFiles = 'Paper files on papers marked Just you';
  static const String neverMoodMedia =
      'Mood photos and voice notes on days only you see';

  static const String sharedLabel = 'Shared with {p}';
  static const String privateLabel = 'Only you, unless you share';
  static const String neverLabel = 'Never leaves this phone';

  static const List<String> sharedLines = [
    shared,
    sharedPlans,
    sharedHabits,
    sharedTodos,
    sharedPapers,
    sharedHomePhoto,
  ];
  static const List<String> privateLines = [privateMood, privatePapers];
  static const List<String> neverLines = [neverPaperFiles, neverMoodMedia];
}

/// NO-FRAME: Privacy page, "What Ancy sees" (Profile and settings › Privacy).
class V3PrivacyPage extends ConsumerWidget {
  static const ValueKey<String> pageKey = ValueKey('v3_privacy_page');
  static const ValueKey<String> papersKey = ValueKey('v3_privacy_papers');
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3PrivacyPage({super.key, this.onSelectNavPlace});

  Widget _line(String text, {bool last = false}) =>
      V3Row(title: text, showSeparator: !last);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = _partnerOr(ref, 'your partner');
    List<Widget> block(String label, List<String> lines) => [
      V3Section(label: label),
      for (var i = 0; i < lines.length; i++)
        _line(lines[i], last: i == lines.length - 1),
      const SizedBox(height: V3Space.lg),
    ];
    return V3SettingsPageShell(
      pageKey: pageKey,
      title: 'What $p sees',
      onSelectNavPlace: onSelectNavPlace,
      children: [
        ...block(
          V3PrivacyCopy.sharedLabel.replaceAll('{p}', p),
          V3PrivacyCopy.sharedLines,
        ),
        ...block(V3PrivacyCopy.privateLabel, V3PrivacyCopy.privateLines),
        ...block(V3PrivacyCopy.neverLabel, V3PrivacyCopy.neverLines),
        V3Row(
          key: papersKey,
          title: 'Documents',
          subLine: "You pick who sees each paper.",
          leadingIcon: _icon(V3IconKey.folder),
          trailing: _chevron(),
          showSeparator: false,
          semanticLabel: 'Documents. You pick who sees each paper.',
          excludeSemanticsWhenLabeled: true,
          onTap: () => unawaited(
            V3DocumentsPage.push(context, onSelectNavPlace: onSelectNavPlace),
          ),
        ),
      ],
    );
  }
}

// --- Reminders: quiet hours ---------------------------------------------------

/// NO-FRAME: Reminders page (Profile and settings › Reminders): quiet hours
/// and the check-in reminders.
class V3RemindersPage extends ConsumerWidget {
  static const ValueKey<String> pageKey = ValueKey('v3_reminders_page');
  static const ValueKey<String> quietKey = ValueKey('v3_reminders_quiet');
  static const ValueKey<String> fromKey = ValueKey('v3_reminders_from');
  static const ValueKey<String> toKey = ValueKey('v3_reminders_to');
  static const ValueKey<String> checkInKey = ValueKey('v3_reminders_check_in');
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3RemindersPage({super.key, this.onSelectNavPlace});

  Future<void> _pickTime(
    BuildContext context,
    WidgetRef ref,
    QuietHours q, {
    required bool start,
  }) async {
    final m = start ? q.startMinutes : q.endMinutes;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
    );
    if (picked == null) return;
    final next = picked.hour * 60 + picked.minute;
    await ref
        .read(quietHoursProvider.notifier)
        .set(
          start ? q.copyWith(startMinutes: next) : q.copyWith(endMinutes: next),
        );
    if (context.mounted) {
      V3ToastHost.maybeOf(context)?.show(
        CoveToastEntry(message: quietHoursLine(ref.read(quietHoursProvider))),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final q = ref.watch(quietHoursProvider);
    final p = _partnerOr(ref, 'your partner');
    void toggle() {
      final next = q.copyWith(on: !q.on);
      unawaited(ref.read(quietHoursProvider.notifier).set(next));
      V3ToastHost.maybeOf(
        context,
      )?.show(CoveToastEntry(message: quietHoursLine(next)));
    }

    return V3SettingsPageShell(
      pageKey: pageKey,
      title: 'Reminders',
      onSelectNavPlace: onSelectNavPlace,
      children: [
        const V3Section(label: 'Quiet hours'),
        V3Row(
          key: quietKey,
          title: 'Quiet hours',
          subLine: "$p's activity waits in Activity, without a sound",
          trailing: V3TimeSwitch(on: q.on),
          showSeparator: q.on,
          semanticLabel: 'Quiet hours, ${q.on ? 'on' : 'off'}',
          excludeSemanticsWhenLabeled: true,
          onTap: toggle,
        ),
        if (q.on) ...[
          V3Row(
            key: fromKey,
            title: 'From',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  quietHoursTimeLabel(q.startMinutes),
                  style: V3Text.monoRow.copyWith(color: V3Colors.graphite),
                ),
                _chevron(),
              ],
            ),
            semanticLabel: 'From ${quietHoursTimeLabel(q.startMinutes)}',
            excludeSemanticsWhenLabeled: true,
            onTap: () => unawaited(_pickTime(context, ref, q, start: true)),
          ),
          V3Row(
            key: toKey,
            title: 'To',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  quietHoursTimeLabel(q.endMinutes),
                  style: V3Text.monoRow.copyWith(color: V3Colors.graphite),
                ),
                _chevron(),
              ],
            ),
            showSeparator: false,
            semanticLabel: 'To ${quietHoursTimeLabel(q.endMinutes)}',
            excludeSemanticsWhenLabeled: true,
            onTap: () => unawaited(_pickTime(context, ref, q, start: false)),
          ),
        ],
        const SizedBox(height: V3Space.lg),
        const V3Section(label: 'Check-ins'),
        V3Row(
          key: checkInKey,
          title: 'Check-in reminders',
          subLine: 'Warm daily nudges to log and stay in sync',
          leadingIcon: _icon(V3IconKey.bell),
          trailing: _chevron(),
          showSeparator: false,
          semanticLabel: 'Check-in reminders',
          onTap: () => unawaited(
            Navigator.of(context).push<void>(
              CupertinoPageRoute<void>(builder: (_) => const RemindersScreen()),
            ),
          ),
        ),
      ],
    );
  }
}

// --- Notifications: per area ---------------------------------------------------

/// NO-FRAME: Notifications page (Profile and settings › More settings): the
/// v2 per-area switches, in v3 words.
class V3NotificationsPage extends ConsumerWidget {
  static const ValueKey<String> pageKey = ValueKey('v3_notifications_page');
  static ValueKey<String> toggleKey(NotificationModule m) =>
      ValueKey('v3_notifications_${m.name}');

  /// The five areas, in v2's order.
  static const List<NotificationModule> areas = [
    NotificationModule.lists,
    NotificationModule.expenses,
    NotificationModule.subscriptions,
    NotificationModule.habits,
    NotificationModule.calendar,
  ];

  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3NotificationsPage({super.key, this.onSelectNavPlace});

  static (String, String) copyFor(NotificationModule m, String p) =>
      switch (m) {
        NotificationModule.lists => (
          'To-do lists',
          '$p adds or checks off a to-do',
        ),
        NotificationModule.expenses => ('Spends', 'A spend $p adds'),
        NotificationModule.subscriptions => (
          'Bills and EMIs',
          'A new or renewed bill or EMI',
        ),
        NotificationModule.habits => ('Habits', "$p's check-ins"),
        _ => ('Calendar', 'Plans $p adds or changes'),
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(notificationPreferencesProvider);
    final p = _partnerOr(ref, 'Your partner');
    return V3SettingsPageShell(
      pageKey: pageKey,
      title: 'Notifications',
      onSelectNavPlace: onSelectNavPlace,
      children: [
        for (var i = 0; i < areas.length; i++)
          Builder(
            builder: (context) {
              final m = areas[i];
              final (title, line) = copyFor(m, p);
              final on = !prefs.isMuted(m);
              return V3Row(
                key: toggleKey(m),
                title: title,
                subLine: line,
                trailing: V3TimeSwitch(on: on),
                showSeparator: i < areas.length - 1,
                semanticLabel: '$title, ${on ? 'on' : 'off'}. $line',
                excludeSemanticsWhenLabeled: true,
                onTap: () {
                  unawaited(
                    ref
                        .read(notificationPreferencesProvider.notifier)
                        .toggleModule(m),
                  );
                  V3ToastHost.maybeOf(context)?.show(
                    CoveToastEntry(message: '$title ${on ? 'off' : 'on'}'),
                  );
                },
              );
            },
          ),
      ],
    );
  }
}

// --- Backup and restore ---------------------------------------------------------

/// NO-FRAME: Backup and restore (Profile and settings › Your data): the v2
/// Drive backup, passphrase and restore, in v3 rows.
class V3BackupPage extends ConsumerWidget {
  static const ValueKey<String> pageKey = ValueKey('v3_backup_page');
  static const ValueKey<String> driveKey = ValueKey('v3_backup_drive');
  static const ValueKey<String> passphraseKey = ValueKey(
    'v3_backup_passphrase',
  );
  static const ValueKey<String> lastKey = ValueKey('v3_backup_last');
  static const ValueKey<String> windowKey = ValueKey('v3_backup_window');
  static const ValueKey<String> restoreKey = ValueKey('v3_backup_restore');
  static const ValueKey<String> backUpNowKey = ValueKey('v3_backup_now');

  final ValueChanged<V3NavPlace>? onSelectNavPlace;
  final DriveBackupState? initialState;

  const V3BackupPage({super.key, this.onSelectNavPlace, this.initialState});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DriveBackupState state =
        initialState ?? ref.watch(driveBackupProvider);
    if (!state.isSupported) {
      return V3SettingsPageShell(
        pageKey: pageKey,
        title: 'Backup and restore',
        line: 'Available in the Cove Android app',
        onSelectNavPlace: onSelectNavPlace,
        children: const [],
      );
    }
    final notifier = ref.read(driveBackupProvider.notifier);
    final busy = state.isBusy;
    final connecting = state.activity == DriveBackupActivity.connecting;
    final backingUp = state.activity == DriveBackupActivity.backingUp;
    final last = state.lastBackupAt == null
        ? 'No backups yet'
        : [
            DateFormat('d MMM, h:mm a').format(state.lastBackupAt!),
            if (state.lastBackupSizeBytes != null)
              formatBackupSize(state.lastBackupSizeBytes!),
          ].join(' · ');
    final window = state.autoEnabled
        ? 'Nightly at ${state.autoTime.format(context)}'
        : 'Off · back up by hand';
    final driveAction = connecting
        ? 'Connecting…'
        : (state.isConnected ? 'Disconnect' : 'Connect');

    return V3SettingsPageShell(
      pageKey: pageKey,
      title: 'Backup and restore',
      line: 'End-to-end encrypted',
      onSelectNavPlace: onSelectNavPlace,
      children: [
        V3Row(
          key: driveKey,
          title: 'Google Drive',
          subLine: state.isConnected
              ? (state.accountEmail ?? 'Connected')
              : 'Not connected',
          leadingIcon: _icon(V3IconKey.savings),
          trailing: Text(
            driveAction,
            style: V3Text.secondary.copyWith(
              fontWeight: FontWeight.w600,
              color: state.isConnected ? V3Colors.graphite : V3Colors.ink,
            ),
          ),
          semanticLabel: 'Google Drive. $driveAction',
          excludeSemanticsWhenLabeled: true,
          onTap: busy
              ? null
              : () => unawaited(
                  state.isConnected
                      ? notifier.disconnect()
                      : notifier.connect(),
                ),
        ),
        V3Row(
          key: passphraseKey,
          title: 'Recovery passphrase',
          subLine: state.hasPassphrase
              ? 'Set · needed to restore on a new phone'
              : 'Not set',
          leadingIcon: _icon(V3IconKey.lock),
          trailing: _chevron(),
          onTap: busy
              ? null
              : () => unawaited(BackupPassphraseSheet.show(context)),
        ),
        V3Row(
          key: lastKey,
          title: 'Last backup',
          subLine: last,
          leadingIcon: _icon(V3IconKey.clock),
        ),
        V3Row(
          key: windowKey,
          title: 'Backup window',
          subLine: window,
          leadingIcon: _icon(V3IconKey.repeat),
          trailing: _chevron(),
          onTap: busy
              ? null
              : () async {
                  if (!state.autoEnabled) await notifier.setAutoEnabled(true);
                  if (!context.mounted) return;
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: state.autoTime,
                  );
                  if (picked != null) await notifier.setAutoTime(picked);
                },
        ),
        V3Row(
          key: restoreKey,
          title: 'Restore',
          subLine: 'From an encrypted Drive backup',
          leadingIcon: _icon(V3IconKey.download),
          trailing: _chevron(),
          showSeparator: false,
          onTap: busy
              ? null
              : () => unawaited(DriveBackupSection.runRestoreFlow(context)),
        ),
        const SizedBox(height: V3Space.lg),
        V3Button.secondary(
          key: backUpNowKey,
          label: backingUp ? 'Backing up…' : 'Back up now',
          expand: true,
          onPressed: busy
              ? null
              : () => unawaited(DriveBackupSection.runBackupFlow(context, ref)),
        ),
      ],
    );
  }
}
