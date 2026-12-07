import 'dart:async';

import '../asks/ask_data.dart' show askSentAbout;
import '../asks/ask_providers.dart' show v3AsksNowProvider;
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../sync/db/app_database.dart';
import '../../home/home_headline.dart'
    show homeClockNowProvider, homeTimeZoneOffsetProvider;
import '../../home/v3_home_data.dart' show v3HomeHeaderProvider;
import '../../../core/shape/cove_shape.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../calendar/calendar_day_data.dart' show CalendarParsed;
import '../time_format.dart';
import '../time_occurrences.dart';
import '../time_page_data.dart';
import '../time_page_providers.dart';
import 'time_sheet_data.dart';
import 'time_sheet_pickers.dart';
import 'time_sheet_widgets.dart';
import 'time_sheet_writer.dart';

/// Undo window of Cancel plan, Skip tonight and Done for today.
const Duration kTimeSheetUndo = Duration(seconds: 5);

/// Shows [message] on [host], with an optional 5-second Undo.
void showTimeSheetToast(
  V3ToastHostState? host,
  String message, {
  VoidCallback? onUndo,
}) {
  if (host == null || !host.mounted) return;
  host.show(
    CoveToastEntry(
      message: message,
      undoLabel: 'Undo',
      onUndo: onUndo,
      duration: onUndo == null ? null : kTimeSheetUndo,
    ),
  );
}

/// The instant "now" and the zone, as the Time pages read them.
({DateTime instant, CoveTimeZone zone}) timeSheetNow(WidgetRef ref) {
  final wall = ref.watch(homeClockNowProvider);
  final offset = ref.watch(homeTimeZoneOffsetProvider);
  return (
    instant: offset == null ? wall : wall.subtract(offset),
    zone: offset == null ? CoveTimeZone.device : CoveTimeZone.fixed(offset),
  );
}

/// The avatars of [owner].
List<V3AvatarPerson> timeSheetPeople(WidgetRef ref, V3TimeOwner owner) {
  final header = ref.watch(v3HomeHeaderProvider);
  return switch (owner) {
    V3TimeOwner.both => header.people,
    V3TimeOwner.viewer => [header.viewer],
    _ => [header.partner ?? header.viewer],
  };
}

/// The plan sheet (Calendar 5, 486:28588): the plan's time, repeat, who and
/// reminder, each opening its own picker, then "Move it" and "Cancel plan".
/// A plan for one person is changed by that person only; the other sees it
/// read only.
class V3PlanSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> waitingKey = ValueKey<String>(
    'v3_plan_sheet_waiting',
  );
  static const ValueKey<String> sheetKey = ValueKey<String>('v3_plan_sheet');
  static const ValueKey<String> timeRowKey = ValueKey<String>('v3_plan_time');
  static const ValueKey<String> repeatsRowKey = ValueKey<String>(
    'v3_plan_repeats',
  );
  static const ValueKey<String> whoRowKey = ValueKey<String>('v3_plan_who');
  static const ValueKey<String> reminderRowKey = ValueKey<String>(
    'v3_plan_reminder',
  );
  static const ValueKey<String> moveKey = ValueKey<String>('v3_plan_move');
  static const ValueKey<String> cancelKey = ValueKey<String>('v3_plan_cancel');
  static const ValueKey<String> freeLineKey = ValueKey<String>(
    'v3_plan_free_line',
  );

  final String planId;

  /// Where toasts go once the sheet has closed (the page's host).
  final V3ToastHostState? pageToastHost;

  const V3PlanSheet({super.key, required this.planId, this.pageToastHost});

  static Future<void> show(
    BuildContext context, {
    required String planId,
    V3ToastHostState? toastHost,
  }) {
    final host = toastHost ?? V3ToastHost.maybeOf(context);
    return V3Sheet.show<void>(
      context: context,
      barrierLabel: 'Close plan',
      builder: (_) => V3PlanSheet(planId: planId, pageToastHost: host),
    );
  }

  @override
  ConsumerState<V3PlanSheet> createState() => _V3PlanSheetState();
}

class _V3PlanSheetState extends ConsumerState<V3PlanSheet> {
  final GlobalKey<V3ToastHostState> _toastKey = GlobalKey<V3ToastHostState>();

  V3TimeSheetWriter get _writer => ref.read(v3TimeSheetWriterProvider);

  Future<void> _save(LocalCalendarEvent was, LocalCalendarEvent next) async {
    await _writer.updatePlan(next);
    showTimeSheetToast(
      _toastKey.currentState,
      'Saved',
      onUndo: () => unawaited(_writer.updatePlan(was)),
    );
  }

  Future<void> _pickTime(
    LocalCalendarEvent p,
    CoveTimeZone zone,
    String? note, {
    bool move = false,
  }) async {
    final ws = zone.toWall(p.startTime);
    final we = zone.toWall(p.endTime);
    final start = ws.hour * 60 + ws.minute;
    final end = start + we.difference(ws).inMinutes;
    final picked = await showTimeRangePicker(
      context,
      start: start,
      end: end,
      move: move,
      sharedNote: note,
    );
    if (picked == null || !mounted) return;
    if (picked.$1 == start && picked.$2 == end) return;
    final newStart = zone.toInstant(
      DateTime.utc(ws.year, ws.month, ws.day, picked.$1 ~/ 60, picked.$1 % 60),
    );
    await _save(
      p,
      p.copyWith(
        startTime: newStart,
        endTime: newStart.add(Duration(minutes: picked.$2 - picked.$1)),
      ),
    );
  }

  Future<void> _pickRepeat(LocalCalendarEvent p, String? note) async {
    final picked = await showChoicePicker<PlanRepeatChoice?>(
      context,
      title: 'Repeats',
      choices: [for (final c in PlanRepeatChoice.values) (c, c.label)],
      selected: PlanRepeatChoice.of(p),
      sharedNote: note,
    );
    if (picked == null || picked == PlanRepeatChoice.of(p) || !mounted) {
      return;
    }
    await _save(
      p,
      p.copyWith(
        recurrence: Value(picked.recurrence),
        daysJson: Value(picked.daysJson),
      ),
    );
  }

  Future<void> _pickWho(
    LocalCalendarEvent p,
    V3TimePeople people,
    String? note,
  ) async {
    final current = p.owner ?? kOwnerBoth;
    final picked = await showChoicePicker<String>(
      context,
      title: 'Who',
      choices: [
        (people.viewerId, 'You'),
        if (people.partnerId != null)
          (people.partnerId!, people.partnerName ?? 'Ancy'),
        if (people.partnerId != null) (kOwnerBoth, 'Both of you'),
      ],
      selected: current,
      sharedNote: note,
    );
    if (picked == null || picked == current || !mounted) return;
    await _save(p, p.copyWith(owner: Value(picked)));
  }

  Future<void> _pickReminder(LocalCalendarEvent p, String? note) async {
    final picked = await showReminderPicker(
      context,
      title: 'Reminder',
      selected: p.reminderMinutes,
      sharedNote: note,
    );
    if (picked == null || picked.minutes == p.reminderMinutes || !mounted) {
      return;
    }
    await _save(p, p.copyWith(reminderMinutes: Value(picked.minutes)));
  }

  Future<void> _cancel(LocalCalendarEvent p, String? partnerName) async {
    final ok = await V3CancelPlanConfirmSheet.show(
      context,
      planTitle: p.title,
      partnerName: partnerName,
    );
    if (!ok || !mounted) return;
    final writer = _writer;
    final host = widget.pageToastHost;
    Navigator.of(context).pop();
    await writer.cancelPlan(p.id);
    showTimeSheetToast(
      host,
      '${p.title} cancelled',
      onUndo: () => unawaited(writer.undoCancelPlan(p.id)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sources = ref.watch(v3TimeSourcesProvider).value;
    final people = ref.watch(v3TimePeopleProvider);
    final now = timeSheetNow(ref);
    LocalCalendarEvent? plan;
    for (final p in sources?.plans ?? const <LocalCalendarEvent>[]) {
      if (p.id == widget.planId) plan = p;
    }
    if (plan == null) return const SizedBox.shrink();
    final p = plan;

    final owner = timeOwnerOf(p.owner ?? kOwnerBoth, people);
    final waiting =
        askSentAbout(
          ref.watch(v3AsksNowProvider),
          p.id,
          people.viewerId,
          now.instant,
        ) !=
        null;
    final editable = canChange(owner);
    final shared = owner == V3TimeOwner.both && people.partnerName != null;
    final note = shared ? '${people.partnerName} will see this change' : null;

    final ws = now.zone.toWall(p.startTime);
    final we = now.zone.toWall(p.endTime);
    final start = ws.hour * 60 + ws.minute;
    final timeValue = p.isAllDay
        ? 'All day'
        : formatClockRangeFull(start, start + we.difference(ws).inMinutes);
    final input = PlanInput.fromRow(p);

    final gained = editable
        ? freeGainedTonight(
            parsed: CalendarParsed(sources!),
            kind: TimeSourceKind.plan,
            sourceId: p.id,
            instant: now.instant,
            zone: now.zone,
            members: owner == V3TimeOwner.both ? null : {p.owner!},
          )
        : null;

    VoidCallback? tap(Future<void> Function() f) =>
        editable ? () => unawaited(f()) : null;

    final sheet = V3Sheet(
      key: V3PlanSheet.sheetKey,
      onDismiss: () => Navigator.of(context).pop(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const V3TimeSheetTag(label: 'Plan'),
          const SizedBox(height: V3Space.sm),
          if (p.isBigDay ?? false) ...[
            const Align(
              alignment: Alignment.centerLeft,
              child: V3BigDayLabel(),
            ),
            const SizedBox(height: V3Space.xs),
          ],
          V3TimeSheetTitle(p.title),
          const SizedBox(height: V3Space.lg),
          V3TimeDetailRow(
            key: V3PlanSheet.timeRowKey,
            label: 'Time',
            value: timeValue,
            firstRule: true,
            onTap: p.isAllDay ? null : tap(() => _pickTime(p, now.zone, note)),
          ),
          V3TimeDetailRow(
            key: V3PlanSheet.repeatsRowKey,
            label: 'Repeats',
            value: planRepeatLabel(input.repeat, input.days),
            onTap: tap(() => _pickRepeat(p, note)),
          ),
          V3TimeDetailRow(
            key: V3PlanSheet.whoRowKey,
            label: 'Who',
            value: timeWhoLabel(owner, people),
            leading: V3AvatarStack(
              people: timeSheetPeople(ref, owner),
              size: V3AvatarSize.s24,
              ringColor: V3Colors.paper,
            ),
            onTap: tap(() => _pickWho(p, people, note)),
          ),
          V3TimeDetailRow(
            key: V3PlanSheet.reminderRowKey,
            label: 'Reminder',
            value: formatTimeReminder(p.reminderMinutes),
            onTap: tap(() => _pickReminder(p, note)),
          ),
          // "Waiting for Ancy" as a white card (Plan · waiting for Ancy,
          // 692:42161; change 78: banners are white).
          if (waiting) ...[
            const SizedBox(height: V3Space.lg),
            V3WaitingCard(
              key: V3PlanSheet.waitingKey,
              partnerName: people.partnerName,
              partner: timeSheetPeople(ref, V3TimeOwner.partner).first,
            ),
          ] else if (editable) ...[
            const SizedBox(height: V3Space.lg),
            V3TimeSheetActions(
              first: V3Button.secondary(
                key: V3PlanSheet.moveKey,
                label: 'Move it',
                size: V3ButtonSize.compact,
                expand: true,
                onPressed: p.isAllDay
                    ? null
                    : () => unawaited(_pickTime(p, now.zone, note, move: true)),
              ),
              second: V3Button.secondary(
                key: V3PlanSheet.cancelKey,
                label: 'Cancel plan',
                size: V3ButtonSize.compact,
                expand: true,
                onPressed: () =>
                    unawaited(_cancel(p, shared ? people.partnerName : null)),
              ),
            ),
            if (gained != null) ...[
              const SizedBox(height: V3Space.gridGap),
              V3TimeSheetMeta(
                freeTonightLine(
                  verb: 'Cancel',
                  both: owner == V3TimeOwner.both && people.partnerId != null,
                  minutes: gained,
                ),
                key: V3PlanSheet.freeLineKey,
              ),
            ],
          ],
        ],
      ),
    );
    return V3ToastHost(
      key: _toastKey,
      aboveNavBar: false,
      child: Align(alignment: Alignment.bottomCenter, child: sheet),
    );
  }
}

/// "Cancel plan" asks once (rule 6), as a centred pop-up (change 49,
/// V3.14a): the plan's name, and for a shared plan who gets told.
class V3CancelPlanConfirmSheet extends StatelessWidget {
  static const ValueKey<String> confirmKey = ValueKey<String>(
    'v3_cancel_plan_confirm',
  );
  static const ValueKey<String> keepKey = ValueKey<String>(
    'v3_cancel_plan_keep',
  );

  final String planTitle;

  /// The partner told when a shared plan is cancelled; `null` for a solo
  /// home or a plan for one person.
  final String? partnerName;
  final VoidCallback onConfirm;
  final VoidCallback onKeep;
  const V3CancelPlanConfirmSheet({
    super.key,
    required this.planTitle,
    this.partnerName,
    required this.onConfirm,
    required this.onKeep,
  });

  static Future<bool> show(
    BuildContext context, {
    required String planTitle,
    String? partnerName,
  }) async {
    final r = await V3Popup.show<bool>(
      context: context,
      barrierLabel: 'Keep it',
      builder: (ctx) => V3CancelPlanConfirmSheet(
        planTitle: planTitle,
        partnerName: partnerName,
        onConfirm: () => Navigator.of(ctx).pop(true),
        onKeep: () => Navigator.of(ctx).pop(false),
      ),
    );
    return r == true;
  }

  @override
  Widget build(BuildContext context) => V3ConfirmPopup(
    question: 'Cancel this plan?',
    title: planTitle,
    line: partnerName == null
        ? null
        : 'It leaves both calendars, and $partnerName gets told.',
    yesLabel: 'Cancel plan',
    noLabel: 'Keep it',
    yesKey: confirmKey,
    noKey: keepKey,
    onYes: onConfirm,
    onNo: onKeep,
  );
}

/// The white "Waiting for Ancy" card (692:42161): the partner's face, the
/// line, and what happens when she says yes.
class V3WaitingCard extends StatelessWidget {
  final String? partnerName;
  final V3AvatarPerson partner;

  const V3WaitingCard({
    super.key,
    required this.partnerName,
    required this.partner,
  });

  @override
  Widget build(BuildContext context) {
    final name = partnerName ?? 'your partner';
    final line = 'Waiting for $name';
    final meta = 'It goes on both calendars once $name says yes.';
    return Semantics(
      container: true,
      label: '$line. $meta',
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        decoration: CoveShape.decoration(
          V3Radius.card,
          color: V3Colors.paper,
          smoothing: V3Radius.smoothing,
        ),
        padding: const EdgeInsets.all(V3Space.md),
        child: Row(
          children: [
            V3AvatarStack(people: [partner], size: V3AvatarSize.s28),
            const SizedBox(width: V3Space.gridGap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    line,
                    style: V3Text.cardTitle.copyWith(color: V3Colors.ink),
                  ),
                  const SizedBox(height: V3Space.xxs),
                  Text(
                    meta,
                    style: V3Text.small.copyWith(color: V3Colors.graphite),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
