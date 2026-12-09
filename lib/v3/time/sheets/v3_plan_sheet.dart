import 'dart:async';

import '../asks/ask_data.dart' show askSentAbout, askWhenLabel;
import '../asks/ask_providers.dart'
    show V3AskReminders, v3AskClockProvider, v3AsksNowProvider;
import '../asks/ask_writer.dart' show v3AskWriterProvider;
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../sync/db/app_database.dart';
import '../../home/home_headline.dart'
    show homeClockNowProvider, homeTimeZoneOffsetProvider;
import '../../home/v3_home_data.dart' show v3HomeHeaderProvider;
import '../../../core/shape/cove_shape.dart';
import '../../income/v3_income_pickers.dart' show V3IncomeUnderlineTextField;
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../calendar/calendar_day_data.dart' show CalendarParsed;
import '../time_format.dart';
import '../time_occurrences.dart';
import '../time_page_data.dart';
import '../time_page_providers.dart';
import 'time_sheet_data.dart';
import '../../pickers/picker_maths.dart' show PickerRepeat;
import '../../pickers/v3_row_pickers.dart';
import '../time_picker_context.dart';
import '../../pickers/v3_choice_pickers.dart';
import '../add_plan/add_plan_data.dart' show AddPlanSlot, AddPlanWho;
import '../add_plan/v3_pick_a_day_sheet.dart' show V3PickADaySheet;
import '../move_plan.dart';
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

LocalCalendarEvent? _planRow(WidgetRef ref, String id) {
  for (final p
      in ref.watch(v3TimeSourcesProvider).value?.plans ??
          const <LocalCalendarEvent>[]) {
    if (p.id == id) return p;
  }
  return null;
}

/// "Ancy will see this change" on a shared plan's pickers.
String? _sharedNote(V3TimeOwner owner, V3TimePeople people) =>
    owner == V3TimeOwner.both && people.partnerName != null
    ? '${people.partnerName} will see this change'
    : null;

/// Cancel plan: asks once (V3.14b's confirm), then the plan leaves the
/// calendar with Undo in the toast on [host].
Future<bool> _cancelPlan(
  BuildContext context,
  WidgetRef ref,
  LocalCalendarEvent p,
  V3TimePeople people, {
  required V3ToastHostState? host,
  required VoidCallback close,
}) async {
  final owner = timeOwnerOf(p.owner ?? kOwnerBoth, people);
  final shared = owner == V3TimeOwner.both && people.partnerName != null;
  final ok = await V3CancelPlanConfirmSheet.show(
    context,
    planTitle: p.title,
    partnerName: shared ? people.partnerName : null,
  );
  if (!ok || !context.mounted) return false;
  final writer = ref.read(v3TimeSheetWriterProvider);
  close();
  await writer.cancelPlan(p.id);
  showTimeSheetToast(
    host,
    '${p.title} cancelled',
    onUndo: () => unawaited(writer.undoCancelPlan(p.id)),
  );
  return true;
}

/// The plan as an item sheet (V3.14f, changes 27 and 44; Figma `692:35666`
/// Calendar 5, `692:42161` waiting for Ancy). The "Plan" tag sits on the
/// left of the top row; the pencil turns the same sheet into Edit plan.
/// A plan waiting for Ancy, or one you can't change, has no pencil.
abstract final class V3PlanSheetItem {
  static const String editTitle = 'Edit plan';

  static V3ItemPage page(String planId, {String? name}) {
    final n = name?.trim() ?? '';
    return V3ItemPage(
      id: 'plan:$planId',
      name: n.isEmpty ? 'Plan' : n,
      editTitle: editTitle,
      editKey: V3PlanSheet.editKey,
      leading: _V3PlanTag(planId: planId),
      editGate: (_, pencil) => _V3PlanEditGate(planId: planId, child: pencil),
      view: (_) => V3PlanSheet(planId: planId),
      edit: (_, form) => V3EditPlanForm(
        key: ValueKey<String>('v3_plan_edit_form_$planId'),
        planId: planId,
        form: form,
      ),
    );
  }
}

/// The waiting ask you sent about [planId], if any.
LocalTimeAsk? _waitingAsk(WidgetRef ref, String planId) {
  final people = ref.watch(v3TimePeopleProvider);
  return askSentAbout(
    ref.watch(v3AsksNowProvider),
    planId,
    people.viewerId,
    timeSheetNow(ref).instant,
  );
}

/// `Plan`, or `Plan · waiting for Ancy` (692:42161).
class _V3PlanTag extends ConsumerWidget {
  final String planId;
  const _V3PlanTag({required this.planId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (_waitingAsk(ref, planId) == null) {
      return const V3TimeSheetTag(label: 'Plan');
    }
    final name = ref.watch(v3TimePeopleProvider).partnerName ?? 'your partner';
    return V3TimeSheetTag(label: 'Plan · waiting for $name');
  }
}

/// `Just now`, `2 min ago`, `3 hours ago`, `2 days ago`: how long ago an ask
/// went (the waiting sheet's Asked row).
// NO-FRAME: every age but the frame's "2 min ago".
String askedAgo(DateTime asked, DateTime now) {
  final d = now.difference(asked);
  if (d.inMinutes < 1) return 'Just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) {
    return d.inHours == 1 ? '1 hour ago' : '${d.inHours} hours ago';
  }
  return d.inDays == 1 ? '1 day ago' : '${d.inDays} days ago';
}

/// The pencil only on a plan you can change that isn't waiting for Ancy.
class _V3PlanEditGate extends ConsumerWidget {
  final String planId;
  final Widget child;
  const _V3PlanEditGate({required this.planId, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = _planRow(ref, planId);
    if (p == null) return const SizedBox.shrink();
    final people = ref.watch(v3TimePeopleProvider);
    if (!canChange(timeOwnerOf(p.owner ?? kOwnerBoth, people))) {
      return const SizedBox.shrink();
    }
    if (_waitingAsk(ref, p.id) != null) return const SizedBox.shrink();
    return child;
  }
}

/// The plan's read-only view (Calendar 5, 692:35666): the plan's time,
/// repeat, who and reminder, then "Move it" and "Cancel plan". A plan for one
/// person is changed by that person only; the other sees it read only.
class V3PlanSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> waitingKey = ValueKey<String>(
    'v3_plan_sheet_waiting',
  );
  static const ValueKey<String> sheetKey = ValueKey<String>('v3_plan_sheet');
  static const ValueKey<String> askedRowKey = ValueKey<String>(
    'v3_plan_asked',
  );
  static const ValueKey<String> remindKey = ValueKey<String>('v3_plan_remind');
  static const ValueKey<String> cancelAskKey = ValueKey<String>(
    'v3_plan_cancel_ask',
  );
  static const ValueKey<String> editKey = ValueKey<String>('v3_plan_edit');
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

  const V3PlanSheet({super.key, required this.planId});

  /// Opens the plan's item sheet over the page [context] is on (PROPOSED 1:
  /// the calendar, Home, a notification), or in place inside an item sheet.
  static Future<void> show(
    BuildContext context, {
    required String planId,
    V3ToastHostState? toastHost,
  }) {
    final container = ProviderScope.containerOf(context, listen: false);
    String? name;
    for (final p
        in container.read(v3TimeSourcesProvider).value?.plans ??
            const <LocalCalendarEvent>[]) {
      if (p.id == planId) name = p.title;
    }
    return V3ItemSheet.open(
      context,
      V3PlanSheetItem.page(planId, name: name),
      pageToastHost: toastHost,
    );
  }

  @override
  ConsumerState<V3PlanSheet> createState() => _V3PlanSheetState();
}

class _V3PlanSheetState extends ConsumerState<V3PlanSheet> {
  V3TimeSheetWriter get _writer => ref.read(v3TimeSheetWriterProvider);

  /// Move it (V3.14i, change 61): the Move picker with each way's real
  /// time and who is free; Pick a day and time opens Pick a day. Nothing is
  /// written, so Ancy hears nothing, until a way is picked.
  Future<void> _move(
    LocalCalendarEvent p,
    CoveTimeZone zone,
    String? note,
  ) async {
    final sources = ref.read(v3TimeSourcesProvider).value;
    final people = ref.read(v3TimePeopleProvider);
    final now = timeSheetNow(ref);
    final ws = zone.toWall(p.startTime);
    final we = zone.toWall(p.endTime);
    final day = DateTime.utc(ws.year, ws.month, ws.day);
    final start = ws.hour * 60 + ws.minute;
    final length = we.difference(ws).inMinutes;
    final owner = p.owner ?? kOwnerBoth;
    final options = movePlanOptions(
      planId: p.id,
      owner: owner,
      day: day,
      start: start,
      length: length,
      plans: sources == null ? const [] : CalendarParsed.of(sources).plans,
      routines: sources == null
          ? const []
          : CalendarParsed.of(sources).routines,
      people: people,
      now: now.instant,
      zone: zone,
    );
    final pick = await showV3MovePicker(
      context,
      name: p.title,
      day: day,
      start: start,
      options: options,
      tells: owner == kOwnerBoth && people.partnerId != null
          ? (people.partnerName ?? 'Ancy')
          : null,
    );
    if (pick == null || !mounted) return;
    var toDay = day;
    var toStart = start;
    var toLength = length;
    if (pick.option case final o?) {
      toDay = o.day;
      toStart = o.start;
    } else {
      final slot = await V3PickADaySheet.show(
        context,
        initial: AddPlanSlot(
          day: day,
          startMinute: start,
          endMinute: start + length,
        ),
        who: owner == kOwnerBoth
            ? AddPlanWho.both
            : owner == people.viewerId
            ? AddPlanWho.you
            : AddPlanWho.partner,
      );
      if (slot == null || !mounted) return;
      toDay = slot.day;
      toStart = slot.startMinute;
      toLength = slot.lengthMinutes;
    }
    final newStart = zone.toInstant(
      DateTime.utc(toDay.year, toDay.month, toDay.day, toStart ~/ 60, toStart % 60),
    );
    final moved = p.copyWith(
      startTime: newStart,
      endTime: newStart.add(Duration(minutes: toLength)),
    );
    await _writer.updatePlan(moved);
    if (!mounted) return;
    showTimeSheetToast(
      V3ToastHost.maybeOf(context),
      'Saved',
      onUndo: () => unawaited(_writer.updatePlan(p)),
    );
  }

  Future<void> _cancel(LocalCalendarEvent p, V3TimePeople people) {
    final sheet = V3ItemSheet.maybeOf(context);
    return _cancelPlan(
      context,
      ref,
      p,
      people,
      host: sheet?.widget.pageToastHost ?? V3ToastHost.maybeOf(context),
      close: () {
        if (sheet != null) {
          unawaited(sheet.close());
        } else if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      },
    );
  }

  V3ToastHostState? _host() =>
      V3ItemSheet.maybeOf(context)?.widget.pageToastHost ??
      V3ToastHost.maybeOf(context);

  /// Remind Ancy (PROPOSED 5): the ask's notification once more, at most
  /// once an hour per ask; inside the hour nothing is sent and the toast
  /// says so.
  Future<void> _remind(LocalTimeAsk ask, String title, String partner) async {
    final host = _host();
    final now = ref.read(v3AskClockProvider).instant;
    if (!await V3AskReminders.mayRemind(ask.id, now)) {
      // NO-FRAME: the toast when Remind Ancy is tapped again inside the hour.
      showTimeSheetToast(host, 'Already nudged $partner. Try again in an hour');
      return;
    }
    await ref.read(v3AskWriterProvider).remind(ask, title: title);
    await V3AskReminders.mark(ask.id, now);
    showTimeSheetToast(host, 'Nudged $partner');
  }

  // NO-FRAME: Cancel the ask asks first (the confirm guard).
  /// Cancel the ask: asks once (Cancel plan's confirm, V3.14b), then the
  /// waiting plan leaves the calendar with Undo. The ask itself is left as
  /// it is: with its plan gone it shows nowhere, and Undo brings both back.
  Future<void> _cancelAsk(LocalCalendarEvent p, V3TimePeople people) =>
      _cancel(p, people);

  /// Plan · waiting for Ancy (692:42161): Time, Asked, the white card, then
  /// Remind Ancy and Cancel the ask.
  Widget _waiting(
    LocalCalendarEvent p,
    LocalTimeAsk ask,
    V3TimePeople people,
    ({DateTime instant, CoveTimeZone zone}) now,
  ) {
    final partner = people.partnerName ?? 'your partner';
    return Padding(
      key: V3PlanSheet.sheetKey,
      padding: const EdgeInsets.only(bottom: V3Space.pageMargin),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          V3TimeSheetTitle(p.title),
          const SizedBox(height: V3Space.lg),
          V3TimeDetailRow(
            key: V3PlanSheet.timeRowKey,
            label: 'Time',
            value: p.isAllDay
                ? planTimeValue(p, now.zone)
                : askWhenLabel(p.startTime, now.zone),
            firstRule: true,
          ),
          V3TimeDetailRow(
            key: V3PlanSheet.askedRowKey,
            label: 'Asked',
            value: askedAgo(ask.createdAt, now.instant),
          ),
          // "Waiting for Ancy" as a white card (change 78: banners are white).
          const SizedBox(height: V3Space.lg),
          V3WaitingCard(
            key: V3PlanSheet.waitingKey,
            partnerName: people.partnerName,
            partner: timeSheetPeople(ref, V3TimeOwner.partner).first,
          ),
          const SizedBox(height: V3Space.lg),
          V3TimeSheetActions(
            first: V3Button.secondary(
              key: V3PlanSheet.remindKey,
              label: 'Remind $partner',
              size: V3ButtonSize.compact,
              expand: true,
              onPressed: () => unawaited(_remind(ask, p.title, partner)),
            ),
            second: V3Button(
              key: V3PlanSheet.cancelAskKey,
              label: 'Cancel the ask',
              variant: V3ButtonVariant.secondary,
              foregroundColor: V3Colors.burnt,
              size: V3ButtonSize.compact,
              expand: true,
              onPressed: () => unawaited(_cancelAsk(p, people)),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sources = ref.watch(v3TimeSourcesProvider).value;
    final people = ref.watch(v3TimePeopleProvider);
    final now = timeSheetNow(ref);
    final p = _planRow(ref, widget.planId);
    if (p == null || sources == null) return const SizedBox.shrink();

    final owner = timeOwnerOf(p.owner ?? kOwnerBoth, people);
    final ask = _waitingAsk(ref, p.id);
    if (ask != null) return _waiting(p, ask, people, now);
    final editable = canChange(owner);
    final note = _sharedNote(owner, people);
    final input = PlanInput.fromRow(p);

    final gained = editable
        ? freeGainedTonight(
            parsed: CalendarParsed(sources),
            kind: TimeSourceKind.plan,
            sourceId: p.id,
            instant: now.instant,
            zone: now.zone,
            members: owner == V3TimeOwner.both ? null : {p.owner!},
          )
        : null;

    // Read only (27): the rows have no chevrons; the pencil edits.
    return Padding(
      key: V3PlanSheet.sheetKey,
      padding: const EdgeInsets.only(bottom: V3Space.pageMargin),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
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
            value: planTimeValue(p, now.zone),
            firstRule: true,
          ),
          V3TimeDetailRow(
            key: V3PlanSheet.repeatsRowKey,
            label: 'Repeats',
            value: planRepeatLabel(input.repeat, input.days),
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
          ),
          V3TimeDetailRow(
            key: V3PlanSheet.reminderRowKey,
            label: 'Reminder',
            value: formatTimeReminder(
              p.reminderMinutes,
              start: planStartMinute(p, now.zone),
            ),
          ),
          if (editable) ...[
            const SizedBox(height: V3Space.lg),
            V3TimeSheetActions(
              first: V3Button.secondary(
                key: V3PlanSheet.moveKey,
                label: 'Move it',
                size: V3ButtonSize.compact,
                expand: true,
                onPressed: p.isAllDay
                    ? null
                    : () => unawaited(_move(p, now.zone, note)),
              ),
              second: V3Button.secondary(
                key: V3PlanSheet.cancelKey,
                label: 'Cancel plan',
                size: V3ButtonSize.compact,
                expand: true,
                onPressed: () => unawaited(_cancel(p, people)),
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
  }
}

/// "7:00 to 7:30 PM", or "All day".
String planTimeValue(LocalCalendarEvent p, CoveTimeZone zone) {
  if (p.isAllDay) return 'All day';
  final ws = zone.toWall(p.startTime);
  final we = zone.toWall(p.endTime);
  final start = ws.hour * 60 + ws.minute;
  return formatClockRangeFull(start, start + we.difference(ws).inMinutes);
}

/// The plan's start in wall minutes.
int planStartMinute(LocalCalendarEvent p, CoveTimeZone zone) {
  final ws = zone.toWall(p.startTime);
  return ws.hour * 60 + ws.minute;
}

/// The Time picker (V3.14h) over [p]: the plan moved to the picked start,
/// keeping its length, or null.
Future<LocalCalendarEvent?> pickPlanTime(
  BuildContext context,
  WidgetRef ref,
  LocalCalendarEvent p,
  CoveTimeZone zone, [
  String? note,
]) async {
  final ws = zone.toWall(p.startTime);
  final we = zone.toWall(p.endTime);
  final start = ws.hour * 60 + ws.minute;
  final length = we.difference(ws).inMinutes;
  final picked = await pickTimeFor(
    context,
    ref,
    minutes: start,
    day: DateTime.utc(ws.year, ws.month, ws.day),
    kind: TimePickerKind.plan,
    exceptId: p.id,
    zone: zone,
    foot: note,
  );
  if (picked == null || picked == start) return null;
  final newStart = zone.toInstant(
    DateTime.utc(ws.year, ws.month, ws.day, picked ~/ 60, picked % 60),
  );
  return p.copyWith(
    startTime: newStart,
    endTime: newStart.add(Duration(minutes: length)),
  );
}

/// Edit plan inside the plan's sheet (V3.14f): the name, Time, Repeats, Who
/// and Reminder on a draft, written once on Save; Cancel plan at the end
/// (34; its confirm is V3.14b's).
// NO-FRAME: Edit plan. No frame shows it (the prototype's pencil opens the
// Move picker); built from the plan sheet's rows and the Edit routine
// layout (692:42355).
class V3EditPlanForm extends ConsumerStatefulWidget {
  static const ValueKey<String> formKey = ValueKey<String>('v3_plan_form');
  static const ValueKey<String> nameKey = ValueKey<String>('v3_plan_form_name');
  static const ValueKey<String> timeKey = ValueKey<String>('v3_plan_form_time');
  static const ValueKey<String> repeatsKey = ValueKey<String>(
    'v3_plan_form_repeats',
  );
  static const ValueKey<String> whoKey = ValueKey<String>('v3_plan_form_who');
  static const ValueKey<String> reminderKey = ValueKey<String>(
    'v3_plan_form_reminder',
  );
  static const ValueKey<String> cancelPlanKey = ValueKey<String>(
    'v3_plan_form_cancel_plan',
  );

  final String planId;
  final V3ItemForm form;

  const V3EditPlanForm({super.key, required this.planId, required this.form});

  @override
  ConsumerState<V3EditPlanForm> createState() => _V3EditPlanFormState();
}

class _V3EditPlanFormState extends ConsumerState<V3EditPlanForm> {
  final TextEditingController _name = TextEditingController();
  final FocusNode _nameFocus = FocusNode();
  LocalCalendarEvent? _was;
  LocalCalendarEvent? _draft;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  LocalCalendarEvent get _current => _draft!.copyWith(title: _name.text.trim());

  bool get _dirty {
    final was = _was;
    if (was == null) return false;
    final c = _current;
    return c.title != was.title ||
        c.startTime != was.startTime ||
        c.endTime != was.endTime ||
        c.recurrence != was.recurrence ||
        c.daysJson != was.daysJson ||
        c.owner != was.owner ||
        c.reminderMinutes != was.reminderMinutes;
  }

  void _set(LocalCalendarEvent next) => setState(() => _draft = next);

  Future<void> _pickTime(CoveTimeZone zone, String? note) async {
    final next = await pickPlanTime(context, ref, _draft!, zone, note);
    if (next != null && mounted) _set(next);
  }

  Future<void> _pickRepeat(CoveTimeZone zone, String? note) async {
    final p = _draft!;
    final now = PlanRepeatChoice.of(p);
    final ws = zone.toWall(p.startTime);
    final picked = await showV3RepeatsPicker(
      context,
      current: now == null ? null : PickerRepeat.values[now.index],
      day: DateTime.utc(ws.year, ws.month, ws.day),
      foot: note,
    );
    if (picked == null || !mounted) return;
    final c = PlanRepeatChoice.values[picked.index];
    _set(
      p.copyWith(recurrence: Value(c.recurrence), daysJson: Value(c.daysJson)),
    );
  }

  Future<void> _pickWho(V3TimePeople people, String? note) async {
    final p = _draft!;
    final partnerId = people.partnerId;
    if (partnerId == null) return;
    final current = p.owner ?? kOwnerBoth;
    final header = ref.read(v3HomeHeaderProvider);
    final picked = await showV3WhoPicker(
      context,
      current: current == kOwnerBoth
          ? V3WhoPick.both
          : current == people.viewerId
          ? V3WhoPick.you
          : V3WhoPick.partner,
      you: header.viewer,
      partner:
          header.partner ??
          V3AvatarPerson(name: people.partnerName ?? 'Ancy'),
      foot: note,
    );
    if (picked == null || !mounted) return;
    final owner = switch (picked) {
      V3WhoPick.you => people.viewerId,
      V3WhoPick.partner => partnerId,
      V3WhoPick.both => kOwnerBoth,
    };
    _set(p.copyWith(owner: Value(owner)));
  }

  Future<void> _pickReminder(CoveTimeZone zone, String? note) async {
    final p = _draft!;
    final ws = zone.toWall(p.startTime);
    final picked = await showV3RemindPicker(
      context,
      label: 'Reminder',
      minutes: p.reminderMinutes,
      start: ws.hour * 60 + ws.minute,
      bothPhones: (p.owner ?? kOwnerBoth) == kOwnerBoth,
      foot: note,
    );
    if (picked == null || !mounted) return;
    _set(p.copyWith(reminderMinutes: Value(picked.minutes)));
  }

  Future<void> _save() async {
    final was = _was;
    if (was == null || _saving) return;
    if (_name.text.trim().isEmpty) {
      // Add a plan's refusal for a plan with no name.
      showTimeSheetToast(V3ToastHost.maybeOf(context), 'Name the plan first');
      _nameFocus.requestFocus();
      return;
    }
    final next = _current;
    setState(() => _saving = true);
    final writer = ref.read(v3TimeSheetWriterProvider);
    try {
      await writer.updatePlan(next);
    } catch (_) {
      if (mounted) setState(() => _saving = false);
      rethrow;
    }
    final host = widget.form.toastHost;
    widget.form.saved();
    // V3.14f: Save lands on the view with "Saved changes" (44).
    showTimeSheetToast(
      host,
      'Saved changes',
      onUndo: () => unawaited(writer.updatePlan(was)),
    );
  }

  Future<void> _cancelThePlan(V3TimePeople people) async {
    final was = _was;
    if (was == null) return;
    await _cancelPlan(
      context,
      ref,
      was,
      people,
      host: widget.form.pageToastHost,
      close: widget.form.closeSheet,
    );
  }

  @override
  Widget build(BuildContext context) {
    final people = ref.watch(v3TimePeopleProvider);
    final now = timeSheetNow(ref);
    if (_was == null) {
      final row = _planRow(ref, widget.planId);
      if (row == null) return const SizedBox.shrink();
      _was = row;
      _draft = row;
      _name.text = row.title;
    }
    final form = widget.form;
    form.isChanged = () => _dirty;
    form.setSave(_saving ? null : () => unawaited(_save()));

    final p = _current;
    final owner = timeOwnerOf(p.owner ?? kOwnerBoth, people);
    final note = _sharedNote(
      timeOwnerOf(_was!.owner ?? kOwnerBoth, people),
      people,
    );
    final input = PlanInput.fromRow(p);
    return Padding(
      key: V3EditPlanForm.formKey,
      padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          V3IncomeUnderlineTextField(
            fieldKey: V3EditPlanForm.nameKey,
            capsLabel: 'NAME',
            semanticLabel: 'Name',
            hintText: '',
            controller: _name,
            focusNode: _nameFocus,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: V3Space.md),
          V3TimeDetailRow(
            key: V3EditPlanForm.timeKey,
            label: 'Time',
            value: planTimeValue(p, now.zone),
            onTap: p.isAllDay
                ? null
                : () => unawaited(_pickTime(now.zone, note)),
          ),
          V3TimeDetailRow(
            key: V3EditPlanForm.repeatsKey,
            label: 'Repeats',
            value: planRepeatLabel(input.repeat, input.days),
            onTap: () => unawaited(_pickRepeat(now.zone, note)),
          ),
          V3TimeDetailRow(
            key: V3EditPlanForm.whoKey,
            label: 'Who',
            value: timeWhoLabel(owner, people),
            leading: V3AvatarStack(
              people: timeSheetPeople(ref, owner),
              size: V3AvatarSize.s24,
              ringColor: V3Colors.paper,
            ),
            onTap: () => unawaited(_pickWho(people, note)),
          ),
          V3TimeDetailRow(
            key: V3EditPlanForm.reminderKey,
            label: 'Reminder',
            value: formatTimeReminder(
              p.reminderMinutes,
              start: planStartMinute(p, now.zone),
            ),
            lastRule: true,
            onTap: () => unawaited(_pickReminder(now.zone, note)),
          ),
          const SizedBox(height: V3Space.sm),
          V3DeleteLink(
            buttonKey: V3EditPlanForm.cancelPlanKey,
            label: 'Cancel plan',
            onPressed: _saving ? null : () => unawaited(_cancelThePlan(people)),
          ),
          const SizedBox(height: V3Space.pageMargin),
        ],
      ),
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
