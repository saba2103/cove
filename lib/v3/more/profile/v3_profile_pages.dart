import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/shape/cove_shape.dart';
import '../../../features/backup/drive_backup_controller.dart';
import '../../../features/backup/drive_backup_section.dart';
import '../../../features/backup/drive_backup_sheets.dart';
import '../../../features/notifications/notification_controller.dart';
import '../../../features/notifications/notification_models.dart';
import '../../../features/notifications/quiet_hours.dart';
import '../../../features/notifications/reminder_switches.dart';
import '../../../sync/share_gate.dart' show ShareKind;
import '../../add/v3_inline_mono_text.dart';
import '../../documents/documents_providers.dart'
    show syncPaperRemindersFromWidget;
import '../../documents/v3_documents_common.dart';
import '../../documents/v3_documents_page.dart';
import '../../home/v3_home_data.dart';
import '../../pickers/v3_time_picker.dart';
import '../../privacy/share_providers.dart';
import '../../savings/saving_reminder_sync.dart';
import '../../savings/saving_reminders.dart';
import 'birthday_reminder_sync.dart';
import '../../time/habits/habit_reminders.dart';
import '../../time/routines/routine_reminder_sync.dart';
import '../mood/mood_reminder.dart';
import '../../shell/v3_nav.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../time/sheets/time_sheet_widgets.dart'
    show V3TimeSheetActions, V3TimeSwitch;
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

  /// Builds [children] only as they scroll into view (Activity's 90 days,
  /// V3.20j). Same layout as the plain column.
  final bool lazy;

  const V3SettingsPageShell({
    super.key,
    required this.pageKey,
    required this.title,
    this.line,
    this.lineChild,
    this.trailing,
    required this.children,
    this.onSelectNavPlace,
    this.lazy = false,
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
    if (widget.lazy) {
      return V3Scaffold.slivers(
        key: widget.pageKey,
        controller: _scroll,
        topPadding: V3Scaffold.topPaddingFor(context) - V3Space.gridGap,
        headerGap: V3Space.lg,
        bottomBar: bottomBar,
        header: header,
        bodySlivers: [
          SliverSemantics(
            sortKey: const OrdinalSortKey(2),
            container: true,
            explicitChildNodes: true,
            sliver: SliverList.list(children: widget.children),
          ),
        ],
      );
    }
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
      'Documents marked Both of you: the name, folder, dates, reminder and files';

  /// NO-FRAME (`V3.10d`, plural since `V3.11d`): the Home photos are the
  /// home's; Ancy to confirm.
  static const String sharedHomePhoto = 'The photos of you two on Home';

  static const String privateMood =
      'Mood. You share one day at a time, or none.';
  static const String privatePapers = 'Documents marked Just you';

  // NO-FRAME (PROPOSED, V3.18i): only private files never leave the phone
  // now; shared papers' files and shared days' photos and voice notes go.
  static const String neverPaperFiles = 'Document files on documents marked Just you';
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

/// The page "How Cove keeps this private" opens (More settings; NO-FRAME,
/// `V3.20g`): the read-only lists Privacy showed before its switches.
// NO-FRAME: How Cove keeps this private (More settings › How Cove keeps this
// private), the old Privacy lists unchanged.
class V3HowPrivatePage extends ConsumerWidget {
  static const ValueKey<String> pageKey = ValueKey('v3_how_private_page');
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3HowPrivatePage({super.key, this.onSelectNavPlace});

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
      title: 'How Cove keeps this private',
      onSelectNavPlace: onSelectNavPlace,
      children: [
        ...block(
          V3PrivacyCopy.sharedLabel.replaceAll('{p}', p),
          V3PrivacyCopy.sharedLines,
        ),
        ...block(V3PrivacyCopy.privateLabel, V3PrivacyCopy.privateLines),
        ...block(V3PrivacyCopy.neverLabel, V3PrivacyCopy.neverLines),
      ],
    );
  }
}

/// The words on Privacy's switches (Figma `692:47146`, prototype `wave9.js`
/// batch 6). The off lines and the top line are NO-FRAME, PROPOSED (V3.20g).
class V3ShareCopy {
  static const String spends = 'Your spends';
  static const String savings = 'Your savings';
  static const String mood = 'Your mood';
  static const String habits = 'Your habits';
  static const String spendsLine = 'Every spend you add';
  static const String savingsLine = 'What you put in and what it’s worth';
  static const String moodLine = 'Each day has a Just me switch';
  static const String habitsLine = 'Streaks and today’s ticks';
  static const String papersLabel = 'Documents';
  static const String papers = 'Documents';
  static const String papersLine = 'You pick who sees each document';

  // NO-FRAME (PROPOSED, V3.20g): under a switch that is off, and the top line.
  static const String spendsOff =
      'New spends stay on this phone. Together totals leave them out.';
  static const String savingsOff =
      'New savings stay on this phone. Together totals leave them out.';
  static const String someStayHere =
      'Some of what you add stays on this phone.';

  // NO-FRAME (PROPOSED, V3.20h): Your mood is the default for new days;
  // under Your habits while off.
  static const String moodOn =
      'New days start shared. Each day has a Just me switch.';
  static const String moodOff = 'New days start as Just me.';
  static const String habitsOff = 'Habits for both of you keep syncing.';

  /// "Ancy has the same switches for Ancy's things."
  static String sameSwitches(String name) =>
      '$name has the same switches for $name’s things.';
}

/// Privacy (Profile › Cove › Privacy; Figma `692:47146`): what the partner
/// sees. Four switches, kept on this phone; off stops new entries being
/// sent (`V3.20g`, decision 8). Papers open Documents, as before.
class V3PrivacyPage extends ConsumerWidget {
  static const ValueKey<String> pageKey = ValueKey('v3_privacy_page');
  static const ValueKey<String> papersKey = ValueKey('v3_privacy_papers');
  static const ValueKey<String> topLineKey = ValueKey('v3_privacy_top_line');
  static ValueKey<String> switchKey(ShareKind k) =>
      ValueKey('v3_privacy_${k.name}');
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3PrivacyPage({super.key, this.onSelectNavPlace});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final partner = ref.watch(v3HomeHeaderProvider).partner?.name.trim();
    final hasName = partner != null && partner.isNotEmpty;
    final sw = ref.watch(shareSwitchesProvider);

    void flip(ShareKind kind, String title) {
      final on = !sw.isOn(kind);
      unawaited(ref.read(shareSwitchesProvider.notifier).set(kind, on));
      // NO-FRAME: the toast, in the Reminders page's "<title> on/off" words.
      V3ToastHost.maybeOf(
        context,
      )?.show(CoveToastEntry(message: '$title ${on ? 'on' : 'off'}'));
    }

    Widget row(ShareKind kind, String title, String line, {String? offLine}) =>
        v3SwitchRow(
          key: switchKey(kind),
          title: title,
          line: !sw.isOn(kind) && offLine != null ? offLine : line,
          on: sw.isOn(kind),
          onTap: () => flip(kind, title),
        );

    return V3SettingsPageShell(
      pageKey: pageKey,
      title: 'Privacy',
      line: 'What ${hasName ? partner : 'your partner'} sees',
      onSelectNavPlace: onSelectNavPlace,
      children: [
        // NO-FRAME (PROPOSED, V3.20g): the top line while a switch is off.
        if (sw.anyOff) ...[
          v3SettingsLine(V3ShareCopy.someStayHere, key: topLineKey),
          const SizedBox(height: V3Space.md),
        ],
        row(
          ShareKind.spends,
          V3ShareCopy.spends,
          V3ShareCopy.spendsLine,
          offLine: V3ShareCopy.spendsOff,
        ),
        row(
          ShareKind.savings,
          V3ShareCopy.savings,
          V3ShareCopy.savingsLine,
          offLine: V3ShareCopy.savingsOff,
        ),
        row(
          ShareKind.mood,
          V3ShareCopy.mood,
          V3ShareCopy.moodOn,
          offLine: V3ShareCopy.moodOff,
        ),
        row(
          ShareKind.habits,
          V3ShareCopy.habits,
          V3ShareCopy.habitsLine,
          offLine: V3ShareCopy.habitsOff,
        ),
        const SizedBox(height: V3Space.lg),
        const V3Section(label: V3ShareCopy.papersLabel),
        V3Row(
          key: papersKey,
          title: V3ShareCopy.papers,
          subLine: V3ShareCopy.papersLine,
          trailing: _chevron(),
          semanticLabel: '${V3ShareCopy.papers}. ${V3ShareCopy.papersLine}',
          excludeSemanticsWhenLabeled: true,
          onTap: () => unawaited(
            V3DocumentsPage.push(context, onSelectNavPlace: onSelectNavPlace),
          ),
        ),
        if (hasName) v3SettingsFoot(V3ShareCopy.sameSwitches(partner)),
        const SizedBox(height: V3Space.lg),
      ],
    );
  }
}

// --- Shared rows (V3.20f) ----------------------------------------------------

TextStyle get _lineProse => V3Text.secondary.copyWith(color: V3Colors.graphite);
TextStyle get _lineMono => V3Text.monoRow.copyWith(
  fontWeight: FontWeight.w400,
  color: V3Colors.graphite,
);

/// A grey line with its digits in mono.
Widget v3SettingsLine(String text, {Key? key, TextStyle? style}) =>
    V3InlineMonoText(
      key: key,
      text: text,
      proseStyle: style ?? _lineProse,
      monoStyle: _lineMono,
    );

/// The quiet line under a settings page ("Nothing buzzes in quiet hours…").
Widget v3SettingsFoot(String text, {Key? key}) => Padding(
  padding: const EdgeInsets.only(top: V3Space.md),
  child: v3SettingsLine(text, key: key),
);

/// A row with a switch: the title, its line, the switch. Read as one switch
/// with its state; the switch itself is decorative.
Widget v3SwitchRow({
  required Key key,
  required String title,
  String? line,
  required bool on,
  required VoidCallback? onTap,
}) => Semantics(
  key: key,
  container: true,
  toggled: on,
  enabled: onTap != null,
  label: line == null ? title : '$title. $line',
  onTap: onTap,
  excludeSemantics: true,
  child: V3Row(
    title: title,
    subLineWidget: line == null ? null : v3SettingsLine(line),
    trailing: V3TimeSwitch(on: on),
    showSeparator: false,
    onTap: onTap,
  ),
);

/// A row with a value and a chevron ("From · 10 PM ›").
Widget v3ValueRow({
  required Key key,
  required String title,
  required String value,
  bool last = false,
  required VoidCallback onTap,
}) => V3Row(
  key: key,
  title: title,
  trailing: Row(
    mainAxisSize: MainAxisSize.min,
    children: [v3SettingsLine(value), _chevron()],
  ),
  showSeparator: !last,
  semanticLabel: '$title, $value',
  excludeSemanticsWhenLabeled: true,
  onTap: onTap,
);

/// After a switch on Notifications or Reminders: every local reminder goes
/// through the switches and quiet hours again (bills on the next app open).
void v3ResyncReminders(WidgetRef ref) {
  try {
    ref.read(notificationServiceProvider).forgetScheduledReminders();
  } catch (_) {}
  unawaited(syncActiveHomeRoutineReminders(ref));
  unawaited(syncActiveHomeSavingReminders(ref));
  unawaited(syncActiveHomeHabitReminders(ref));
  unawaited(syncMoodReminderFromWidget(ref));
  unawaited(syncPaperRemindersFromWidget(ref));
  unawaited(syncPartnerBirthdayReminder(ref));
}

// --- Reminders (Figma 692:47195) ------------------------------------------------

/// Reminders (Profile › Cove › Reminders; Figma `692:47195`): quiet hours
/// From and Till (the Time picker), then the four check-ins and the line.
class V3RemindersPage extends ConsumerWidget {
  static const ValueKey<String> pageKey = ValueKey('v3_reminders_page');
  static const ValueKey<String> quietKey = ValueKey('v3_reminders_quiet');
  static const ValueKey<String> fromKey = ValueKey('v3_reminders_from');
  static const ValueKey<String> toKey = ValueKey('v3_reminders_to');
  static const ValueKey<String> moodKey = ValueKey('v3_reminders_mood');
  static const ValueKey<String> billsKey = ValueKey('v3_reminders_bills');
  static const ValueKey<String> sipsKey = ValueKey('v3_reminders_sips');
  static const ValueKey<String> plansKey = ValueKey('v3_reminders_plans');
  static const ValueKey<String> footKey = ValueKey('v3_reminders_foot');

  static const String foot =
      'Nothing buzzes in quiet hours, except a bill due that day.';

  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3RemindersPage({super.key, this.onSelectNavPlace});

  Future<void> _pickTime(
    BuildContext context,
    WidgetRef ref,
    QuietHours q, {
    required bool start,
  }) async {
    final picked = await showV3TimePicker(
      context,
      minutes: start ? q.startMinutes : q.endMinutes,
      label: start ? 'Quiet from' : 'Quiet till',
    );
    if (picked == null) return;
    // Picking a time turns quiet hours on.
    final next = start
        ? q.copyWith(on: true, startMinutes: picked)
        : q.copyWith(on: true, endMinutes: picked);
    await ref.read(quietHoursProvider.notifier).set(next);
    v3ResyncReminders(ref);
    if (context.mounted) {
      V3ToastHost.maybeOf(
        context,
      )?.show(CoveToastEntry(message: quietHoursLine(next)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final q = ref.watch(quietHoursProvider);
    final sw = ref.watch(reminderSwitchesProvider);
    final mood = ref.watch(v3MoodReminderProvider).value;
    final sips = ref.watch(savingReminderPreferencesProvider).sipEnabled;

    void toast(String m) =>
        V3ToastHost.maybeOf(context)?.show(CoveToastEntry(message: m));

    // NO-FRAME: the frame shows no off switch for quiet hours; the switch
    // stays so they can be turned off (they start off on a new phone).
    void toggleQuiet() {
      final next = q.copyWith(on: !q.on);
      unawaited(ref.read(quietHoursProvider.notifier).set(next));
      v3ResyncReminders(ref);
      toast(quietHoursLine(next));
    }

    void setSwitches(ReminderSwitches next, String title, bool on) {
      unawaited(
        ref.read(reminderSwitchesProvider.notifier).set(next).then((_) {
          v3ResyncReminders(ref);
        }),
      );
      toast('$title ${on ? 'on' : 'off'}');
    }

    final moodLine =
        '${quietHoursTimeLabel(mood ?? kMoodReminderDefaultMinutes)}, '
        'a gentle nudge';

    return V3SettingsPageShell(
      pageKey: pageKey,
      title: 'Reminders',
      line: quietHoursLine(q),
      lineChild: v3SettingsLine(quietHoursLine(q)),
      onSelectNavPlace: onSelectNavPlace,
      children: [
        const V3Section(label: 'Quiet hours'),
        v3SwitchRow(
          key: quietKey,
          title: 'Quiet hours',
          on: q.on,
          onTap: toggleQuiet,
        ),
        v3ValueRow(
          key: fromKey,
          title: 'From',
          value: quietHoursTimeLabel(q.startMinutes),
          onTap: () => unawaited(_pickTime(context, ref, q, start: true)),
        ),
        v3ValueRow(
          key: toKey,
          title: 'Till',
          value: quietHoursTimeLabel(q.endMinutes),
          last: true,
          onTap: () => unawaited(_pickTime(context, ref, q, start: false)),
        ),
        const SizedBox(height: V3Space.lg),
        const V3Section(label: 'Check-ins'),
        v3SwitchRow(
          key: moodKey,
          title: 'Evening mood',
          line: moodLine,
          on: mood != null,
          onTap: () {
            final on = mood == null;
            unawaited(
              ref
                  .read(v3MoodReminderProvider.notifier)
                  .set(on ? kMoodReminderDefaultMinutes : null),
            );
            toast('Evening mood ${on ? 'on' : 'off'}');
          },
        ),
        v3SwitchRow(
          key: billsKey,
          title: 'Bills',
          line: 'Two days before',
          on: sw.bills,
          onTap: () =>
              setSwitches(sw.copyWith(bills: !sw.bills), 'Bills', !sw.bills),
        ),
        v3SwitchRow(
          key: sipsKey,
          title: 'SIPs',
          line: 'On the day',
          on: sips,
          onTap: () {
            unawaited(
              ref
                  .read(savingReminderPreferencesProvider.notifier)
                  .setSipEnabled(!sips)
                  .then((_) => v3ResyncReminders(ref)),
            );
            toast('SIPs ${!sips ? 'on' : 'off'}');
          },
        ),
        v3SwitchRow(
          key: plansKey,
          title: 'Plans',
          line: 'One hour before',
          on: sw.plans,
          onTap: () =>
              setSwitches(sw.copyWith(plans: !sw.plans), 'Plans', !sw.plans),
        ),
        v3SettingsFoot(foot, key: footKey),
        const SizedBox(height: V3Space.lg),
      ],
    );
  }
}

// --- Notifications (Figma 692:47252) ---------------------------------------------

/// The five areas on Notifications.
enum V3NotifArea { money, plans, routines, habits, documents }

/// Notifications (Profile › More settings; Figma `692:47252`): five areas,
/// each on or off, and asks that always come through.
///
/// Money holds spends and bills (the `expenses` and `subscriptions` mutes),
/// Plans the calendar mute, Habits the habits mute; Routines and Documents
/// hold back their local reminders ([ReminderSwitches]).
class V3NotificationsPage extends ConsumerWidget {
  static const ValueKey<String> pageKey = ValueKey('v3_notifications_page');
  static const ValueKey<String> footKey = ValueKey('v3_notifications_foot');
  static ValueKey<String> toggleKey(V3NotifArea a) =>
      ValueKey('v3_notifications_${a.name}');

  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3NotificationsPage({super.key, this.onSelectNavPlace});

  static (String, String) copyFor(V3NotifArea a) => switch (a) {
    V3NotifArea.money => ('Money', 'Spends, bills, budgets'),
    V3NotifArea.plans => ('Plans', 'New plans, moves, clashes'),
    V3NotifArea.routines => ('Routines', 'Your jobs for the day'),
    V3NotifArea.habits => ('Habits', 'Streaks and rest days'),
    V3NotifArea.documents => ('Documents', 'Documents about to run out'),
  };

  /// "Asks from Ancy always come through." (no partner: PROPOSED).
  static String footFor(String? partner) =>
      'Asks from ${partner ?? 'your partner'} always come through.';

  static bool isOn(
    V3NotifArea a,
    NotificationPreferences p,
    ReminderSwitches s,
  ) => switch (a) {
    V3NotifArea.money => !p.muteExpenses && !p.muteSubscriptions,
    V3NotifArea.plans => !p.muteCalendar,
    V3NotifArea.routines => s.routines,
    V3NotifArea.habits => !p.muteHabits,
    V3NotifArea.documents => s.documents,
  };

  /// How many of the five are on (More settings' row).
  static int onCount(NotificationPreferences p, ReminderSwitches s) =>
      V3NotifArea.values.where((a) => isOn(a, p, s)).length;

  Future<void> _set(WidgetRef ref, V3NotifArea a, bool on) async {
    final prefs = ref.read(notificationPreferencesProvider.notifier);
    final sw = ref.read(reminderSwitchesProvider);
    final switches = ref.read(reminderSwitchesProvider.notifier);
    switch (a) {
      case V3NotifArea.money:
        await prefs.setModuleMuted(NotificationModule.expenses, !on);
        await prefs.setModuleMuted(NotificationModule.subscriptions, !on);
      case V3NotifArea.plans:
        await prefs.setModuleMuted(NotificationModule.calendar, !on);
      case V3NotifArea.habits:
        await prefs.setModuleMuted(NotificationModule.habits, !on);
      case V3NotifArea.routines:
        await switches.set(sw.copyWith(routines: on));
      case V3NotifArea.documents:
        await switches.set(sw.copyWith(documents: on));
    }
    v3ResyncReminders(ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(notificationPreferencesProvider);
    final sw = ref.watch(reminderSwitchesProvider);
    final name = ref.watch(v3HomeHeaderProvider).partner?.name.trim();
    final partner = (name == null || name.isEmpty) ? null : name;
    return V3SettingsPageShell(
      pageKey: pageKey,
      title: 'Notifications',
      line: 'Five areas',
      onSelectNavPlace: onSelectNavPlace,
      children: [
        for (final a in V3NotifArea.values)
          Builder(
            builder: (context) {
              final (title, line) = copyFor(a);
              final on = isOn(a, prefs, sw);
              return v3SwitchRow(
                key: toggleKey(a),
                title: title,
                line: line,
                on: on,
                onTap: () {
                  unawaited(_set(ref, a, !on));
                  V3ToastHost.maybeOf(context)?.show(
                    CoveToastEntry(message: '$title ${on ? 'off' : 'on'}'),
                  );
                },
              );
            },
          ),
        v3SettingsFoot(footFor(partner), key: footKey),
        const SizedBox(height: V3Space.lg),
      ],
    );
  }
}

// --- Backup and restore (Figma 692:47298) ------------------------------------------

/// "Today, 2:14 AM", "Yesterday, 2:14 AM", else "12 Dec, 2:14 AM".
String v3BackupWhen(DateTime at, DateTime now) {
  final day = DateTime(at.year, at.month, at.day);
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(day).inDays;
  final time = DateFormat('h:mm a').format(at);
  if (diff == 0) return 'Today, $time';
  if (diff == 1) return 'Yesterday, $time';
  return '${DateFormat('d MMM').format(at)}, $time';
}

/// Backup and restore (Profile › More settings; Figma `692:47298`): when it
/// last backed up and where, Back up every night, Back up now and Restore.
class V3BackupPage extends ConsumerWidget {
  static const ValueKey<String> pageKey = ValueKey('v3_backup_page');
  static const ValueKey<String> cardKey = ValueKey('v3_backup_card');
  static const ValueKey<String> nightlyKey = ValueKey('v3_backup_nightly');
  static const ValueKey<String> restoreKey = ValueKey('v3_backup_restore');
  static const ValueKey<String> backUpNowKey = ValueKey('v3_backup_now');
  static const ValueKey<String> driveKey = ValueKey('v3_backup_drive');
  static const ValueKey<String> passphraseKey = ValueKey(
    'v3_backup_passphrase',
  );

  static const String webLine = 'Available in the Cove Android app';
  static const String foot =
      "Restoring replaces what's on this phone with the backup.";

  final ValueChanged<V3NavPlace>? onSelectNavPlace;
  final DriveBackupState? initialState;

  /// Back up now and Restore; tests pass fakes so no real Drive is touched.
  final Future<void> Function(BuildContext context, WidgetRef ref)? onBackUp;
  final Future<void> Function(BuildContext context)? onRestore;

  const V3BackupPage({
    super.key,
    this.onSelectNavPlace,
    this.initialState,
    this.onBackUp,
    this.onRestore,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DriveBackupState state =
        initialState ?? ref.watch(driveBackupProvider);
    if (!state.isSupported) {
      return V3SettingsPageShell(
        pageKey: pageKey,
        title: 'Backup and restore',
        line: webLine,
        onSelectNavPlace: onSelectNavPlace,
        children: const [],
      );
    }
    final notifier = ref.read(driveBackupProvider.notifier);
    final busy = state.isBusy;
    final backingUp = state.activity == DriveBackupActivity.backingUp;
    final me = ref.watch(v3HomeHeaderProvider).viewer.name.trim();
    final last = state.lastBackupAt;
    final now = clock.now();

    final caps = V3Text.widgetCaps.copyWith(color: V3Colors.goodText);
    final card = Container(
      key: cardKey,
      padding: const EdgeInsets.all(V3Space.md),
      decoration: CoveShape.decoration(
        V3Radius.card,
        color: V3Colors.paper,
        smoothing: V3Radius.smoothing,
      ),
      child: Semantics(
        container: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (last != null)
              Row(
                children: [
                  V3Icons.of(
                    V3IconKey.check,
                    size: V3Space.md,
                    color: V3Colors.goodText,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(width: V3Space.xs),
                  Flexible(child: Text('BACKED UP', style: caps)),
                ],
              ),
            if (last != null) const SizedBox(height: V3Space.xs),
            v3SettingsLine(
              // NO-FRAME (PROPOSED): before the first backup.
              last == null ? 'No backups yet' : v3BackupWhen(last, now),
              style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
            ),
            const SizedBox(height: V3Space.xxs),
            Text(
              state.isConnected
                  ? "To ${me.isEmpty ? 'your' : "$me's"} Google Drive. "
                        'Only Cove can read it.'
                  // NO-FRAME (PROPOSED): Drive not linked yet.
                  : 'Google Drive is not connected yet.',
              style: _lineProse,
            ),
          ],
        ),
      ),
    );

    Widget button({
      required Key key,
      required String label,
      required V3IconKey icon,
      required VoidCallback? onPressed,
    }) => V3Button.secondary(
      key: key,
      label: label,
      expand: true,
      leading: V3Icons.of(
        icon,
        size: V3Space.pageMargin,
        color: V3Colors.ink,
        excludeFromSemantics: true,
      ),
      onPressed: onPressed,
    );

    return V3SettingsPageShell(
      pageKey: pageKey,
      title: 'Backup and restore',
      line: 'Google Drive',
      onSelectNavPlace: onSelectNavPlace,
      children: [
        card,
        const SizedBox(height: V3Space.md),
        v3SwitchRow(
          key: nightlyKey,
          title: 'Back up every night',
          line: 'While your phone charges',
          on: state.autoEnabled,
          onTap: busy
              ? null
              : () => unawaited(notifier.setAutoEnabled(!state.autoEnabled)),
        ),
        const SizedBox(height: V3Space.lg),
        // Side by side; stacked when the text is large.
        V3TimeSheetActions(
          first: button(
            key: backUpNowKey,
            label: backingUp ? 'Backing up…' : 'Back up now',
            icon: V3IconKey.upload,
            onPressed: busy
                ? null
                : () => unawaited(
                    (onBackUp ?? DriveBackupSection.runBackupFlow)(
                      context,
                      ref,
                    ),
                  ),
          ),
          second: button(
            key: restoreKey,
            label: 'Restore',
            icon: V3IconKey.restore,
            onPressed: busy
                ? null
                : () => unawaited(
                    (onRestore ?? DriveBackupSection.runRestoreFlow)(context),
                  ),
          ),
        ),
        v3SettingsFoot(foot),
        const SizedBox(height: V3Space.lg),
        // NO-FRAME: the Drive account and the recovery passphrase, which the
        // frame leaves out; without them nothing can be backed up.
        V3Row(
          key: driveKey,
          title: 'Google Drive',
          subLine: state.isConnected
              ? (state.accountEmail ?? 'Connected')
              : 'Not connected',
          trailing: Text(
            state.activity == DriveBackupActivity.connecting
                ? 'Connecting…'
                : (state.isConnected ? 'Disconnect' : 'Connect'),
            style: V3Text.secondary.copyWith(
              fontWeight: FontWeight.w600,
              color: state.isConnected ? V3Colors.graphite : V3Colors.ink,
            ),
          ),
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
          trailing: _chevron(),
          showSeparator: false,
          onTap: busy
              ? null
              : () => unawaited(BackupPassphraseSheet.show(context)),
        ),
      ],
    );
  }
}
