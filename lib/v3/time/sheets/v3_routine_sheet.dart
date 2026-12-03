import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../sync/db/app_database.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../calendar/calendar_day_data.dart' show CalendarParsed;
import '../time_format.dart';
import '../time_occurrences.dart';
import '../time_page_data.dart';
import '../time_page_providers.dart';
import '../routines/v3_routine_form.dart';
import 'time_sheet_data.dart';
import 'time_sheet_pickers.dart';
import 'time_sheet_widgets.dart';
import 'time_sheet_writer.dart';
import 'v3_plan_sheet.dart'
    show showTimeSheetToast, timeSheetNow, timeSheetPeople;

/// The routine sheet. From the calendar (Calendar 6, 486:28637) it shows the
/// time, the days, who, the reminder and "Show on calendar", then "Skip
/// tonight" and "Ask Ancy". From the Routines list (frame 21, 486:31426) it
/// is the owner variant: whose it is, the days, Remind me, "Done for today",
/// "Can you take this?" and "Edit routine".
class V3RoutineSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey<String>('v3_routine_sheet');
  static const ValueKey<String> timeRowKey = ValueKey<String>(
    'v3_routine_time',
  );
  static const ValueKey<String> repeatsRowKey = ValueKey<String>(
    'v3_routine_repeats',
  );
  static const ValueKey<String> whoRowKey = ValueKey<String>('v3_routine_who');
  static const ValueKey<String> reminderRowKey = ValueKey<String>(
    'v3_routine_reminder',
  );
  static const ValueKey<String> showRowKey = ValueKey<String>(
    'v3_routine_show_on_calendar',
  );
  static const ValueKey<String> skipKey = ValueKey<String>('v3_routine_skip');
  static const ValueKey<String> askKey = ValueKey<String>('v3_routine_ask');
  static const ValueKey<String> doneKey = ValueKey<String>('v3_routine_done');
  static const ValueKey<String> editKey = ValueKey<String>('v3_routine_edit');
  static const ValueKey<String> freeLineKey = ValueKey<String>(
    'v3_routine_free_line',
  );

  final String routineEventId;

  /// The day the routine was tapped on (civil date); today when null.
  final DateTime? day;

  /// The Routines list variant (frame 21).
  final bool fromList;

  final V3ToastHostState? pageToastHost;

  /// "Edit routine"; the routine form (V3.7i) when null.
  final void Function(BuildContext context, String routineEventId)? onEdit;

  /// "Ask Ancy" / "Can you take this?" (Hand it over is V3.7j); until then
  /// the ask is made for "Just tonight" straight away.
  final void Function(BuildContext context, String routineEventId)? onHandOver;

  const V3RoutineSheet({
    super.key,
    required this.routineEventId,
    this.day,
    this.fromList = false,
    this.pageToastHost,
    this.onEdit,
    this.onHandOver,
  });

  static Future<void> show(
    BuildContext context, {
    required String routineEventId,
    DateTime? day,
    bool fromList = false,
    V3ToastHostState? toastHost,
    void Function(BuildContext, String)? onEdit,
    void Function(BuildContext, String)? onHandOver,
  }) {
    final host = toastHost ?? V3ToastHost.maybeOf(context);
    return V3Sheet.show<void>(
      context: context,
      barrierLabel: 'Close routine',
      builder: (_) => V3RoutineSheet(
        routineEventId: routineEventId,
        day: day,
        fromList: fromList,
        pageToastHost: host,
        onEdit: onEdit,
        onHandOver: onHandOver,
      ),
    );
  }

  @override
  ConsumerState<V3RoutineSheet> createState() => _V3RoutineSheetState();
}

class _V3RoutineSheetState extends ConsumerState<V3RoutineSheet> {
  final GlobalKey<V3ToastHostState> _toastKey = GlobalKey<V3ToastHostState>();

  V3TimeSheetWriter get _writer => ref.read(v3TimeSheetWriterProvider);

  Future<void> _save(
    LocalRoutineEvent was,
    LocalRoutineEvent next, {
    LocalRoutine? parent,
    String? daysJson,
    String? oldDaysJson,
  }) async {
    await _writer.updateRoutine(next, parent: parent, daysJson: daysJson);
    showTimeSheetToast(
      _toastKey.currentState,
      'Saved',
      onUndo: () => unawaited(
        _writer.updateRoutine(was, parent: parent, daysJson: oldDaysJson),
      ),
    );
  }

  Future<void> _pickTime(LocalRoutineEvent e, String? note) async {
    final len = e.endMinutes > e.startMinutes
        ? e.endMinutes - e.startMinutes
        : e.endMinutes + 1440 - e.startMinutes;
    final picked = await showTimeRangePicker(
      context,
      start: e.startMinutes,
      end: e.startMinutes + len,
      sharedNote: note,
    );
    if (picked == null || !mounted) return;
    if (picked.$1 == e.startMinutes && picked.$2 == e.startMinutes + len) {
      return;
    }
    await _save(
      e,
      e.copyWith(startMinutes: picked.$1, endMinutes: picked.$2 % 1440),
    );
  }

  Future<void> _pickDays(
    LocalRoutineEvent e,
    RoutineInput r,
    LocalRoutine? parent,
    String? note,
  ) async {
    final was = routineRunDays(r);
    final picked = await showDaysPicker(context, days: was, sharedNote: note);
    if (picked == null || !mounted) return;
    if (picked.join() == was.join()) return;
    await _save(
      e,
      e.copyWith(
        frequency: Value(routineFrequencyForDays(picked, r.frequency)),
      ),
      parent: parent,
      daysJson: encodeWeekdays(picked),
      oldDaysJson: parent?.daysJson,
    );
  }

  Future<void> _pickWho(
    LocalRoutineEvent e,
    V3TimePeople people,
    String? note,
  ) async {
    final current = e.owner ?? kOwnerBoth;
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
    await _save(e, e.copyWith(owner: Value(picked)));
  }

  Future<void> _pickReminder(LocalRoutineEvent e, String? note) async {
    final picked = await showReminderPicker(
      context,
      title: widget.fromList ? 'Remind me' : 'Reminder',
      selected: e.reminderMinutes,
      sharedNote: note,
    );
    if (picked == null || picked.minutes == e.reminderMinutes || !mounted) {
      return;
    }
    await _save(e, e.copyWith(reminderMinutes: Value(picked.minutes)));
  }

  Future<void> _toggleShow(LocalRoutineEvent e) =>
      _save(e, e.copyWith(showOnCalendar: Value(!(e.showOnCalendar ?? true))));

  Future<void> _skip(LocalRoutineEvent e, String date, String me) async {
    final writer = _writer;
    final host = widget.pageToastHost;
    Navigator.of(context).pop();
    await writer.skipRoutine(routineEventId: e.id, date: date, memberId: me);
    showTimeSheetToast(
      host,
      'Skipped for tonight',
      onUndo: () =>
          unawaited(writer.unskipRoutine(routineEventId: e.id, date: date)),
    );
  }

  Future<void> _done(LocalRoutineEvent e, String date, String me) async {
    final tick = ref.read(v3RoutineTickWriterProvider);
    final host = widget.pageToastHost;
    Navigator.of(context).pop();
    await tick.tick(routineEventId: e.id, date: date, memberId: me);
    showTimeSheetToast(
      host,
      '${e.title}, done',
      onUndo: () => unawaited(
        tick.untick(routineEventId: e.id, date: date, memberId: me),
      ),
    );
  }

  Future<void> _handOver(
    LocalRoutineEvent e,
    DateTime day,
    V3TimePeople people,
    CoveTimeZone zone,
  ) async {
    if (widget.onHandOver != null) {
      return widget.onHandOver!(context, e.id);
    }
    // Until Hand it over (V3.7j): ask for "Just tonight" straight away.
    final writer = _writer;
    final host = widget.pageToastHost;
    Navigator.of(context).pop();
    DateTime at(int minutes) => zone.toInstant(
      DateTime.utc(
        day.year,
        day.month,
        day.day,
      ).add(Duration(minutes: minutes)),
    );
    final len = e.endMinutes > e.startMinutes
        ? e.endMinutes - e.startMinutes
        : e.endMinutes + 1440 - e.startMinutes;
    await writer.askHandoverTonight(
      routineEventId: e.id,
      fromMember: people.viewerId,
      toMember: people.partnerId!,
      proposedStart: at(e.startMinutes),
      proposedEnd: at(e.startMinutes + len),
    );
    showTimeSheetToast(host, 'Asked ${people.partnerName} to take it tonight');
  }

  void _edit(String id) {
    if (widget.onEdit != null) return widget.onEdit!(context, id);
    final nav = Navigator.of(context);
    final host = widget.pageToastHost;
    nav.pop();
    unawaited(
      V3RoutineForm.show(nav.context, routineEventId: id, toastHost: host),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sources = ref.watch(v3TimeSourcesProvider).value;
    final people = ref.watch(v3TimePeopleProvider);
    final now = timeSheetNow(ref);
    LocalRoutineEvent? event;
    for (final e in sources?.routineEvents ?? const <LocalRoutineEvent>[]) {
      if (e.id == widget.routineEventId) event = e;
    }
    if (event == null) return const SizedBox.shrink();
    final e = event;
    LocalRoutine? parent;
    for (final r in sources!.routines) {
      if (r.id == e.routineId) parent = r;
    }
    final r = RoutineInput.fromRows(
      e,
      parent: parent,
      skips: sources.skips,
      overrides: sources.ownerOverrides,
    );
    final today = civilDate(now.zone.toWall(now.instant));
    final day = widget.day == null ? today : civilDate(widget.day!);
    final date = isoDate(day);

    final owner = timeOwnerOf(e.owner ?? kOwnerBoth, people);
    final editable = canChange(owner);
    final shared = owner == V3TimeOwner.both && people.partnerName != null;
    final note = shared ? '${people.partnerName} will see this change' : null;
    final canAsk = owner == V3TimeOwner.viewer && people.partnerId != null;

    VoidCallback? tap(Future<void> Function() f) =>
        editable ? () => unawaited(f()) : null;

    final sheet = widget.fromList
        ? _listBody(e, r, owner, people, editable, canAsk, date, day, now.zone)
        : _calendarBody(
            e: e,
            r: r,
            parent: parent,
            owner: owner,
            people: people,
            editable: editable,
            canAsk: canAsk,
            note: note,
            tap: tap,
            date: date,
            day: day,
            gained: editable && day == today
                ? freeGainedTonight(
                    parsed: CalendarParsed(sources),
                    kind: TimeSourceKind.routine,
                    sourceId: e.id,
                    instant: now.instant,
                    zone: now.zone,
                  )
                : null,
            zone: now.zone,
          );
    return V3ToastHost(
      key: _toastKey,
      aboveNavBar: false,
      child: Align(alignment: Alignment.bottomCenter, child: sheet),
    );
  }

  Widget _calendarBody({
    required LocalRoutineEvent e,
    required RoutineInput r,
    required LocalRoutine? parent,
    required V3TimeOwner owner,
    required V3TimePeople people,
    required bool editable,
    required bool canAsk,
    required String? note,
    required VoidCallback? Function(Future<void> Function()) tap,
    required String date,
    required DateTime day,
    required int? gained,
    required CoveTimeZone zone,
  }) {
    final takes = routineTakes(r);
    final monthly = r.frequency == RoutineFrequency.monthly;
    return V3Sheet(
      key: V3RoutineSheet.sheetKey,
      onDismiss: () => Navigator.of(context).pop(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const V3TimeSheetTag(label: 'Routine', routine: true),
          const SizedBox(height: V3Space.sm),
          V3TimeSheetTitle(e.title),
          const SizedBox(height: V3Space.xs),
          V3TimeSheetMeta(routineLoadLine(r)),
          const SizedBox(height: V3Space.pageMargin),
          V3TimeDetailRow(
            key: V3RoutineSheet.timeRowKey,
            label: 'Time',
            value: formatClockRangeFull(r.startMinute, r.startMinute + takes),
            firstRule: true,
            onTap: tap(() => _pickTime(e, note)),
          ),
          V3TimeDetailRow(
            key: V3RoutineSheet.repeatsRowKey,
            label: 'Repeats',
            value: monthly
                ? routineFrequencyLabel(r)
                : weekdayList(routineRunDays(r)),
            trailing: monthly ? null : V3DayCircles(on: routineRunDays(r)),
            onTap: monthly ? null : tap(() => _pickDays(e, r, parent, note)),
          ),
          V3TimeDetailRow(
            key: V3RoutineSheet.whoRowKey,
            label: 'Who',
            value: timeWhoLabel(owner, people),
            leading: V3AvatarStack(
              people: timeSheetPeople(ref, owner),
              size: V3AvatarSize.s24,
              ringColor: V3Colors.paper,
            ),
            onTap: tap(() => _pickWho(e, people, note)),
          ),
          V3TimeDetailRow(
            key: V3RoutineSheet.reminderRowKey,
            label: 'Reminder',
            value: formatTimeReminder(e.reminderMinutes),
            onTap: tap(() => _pickReminder(e, note)),
          ),
          Semantics(
            toggled: e.showOnCalendar ?? true,
            child: V3TimeDetailRow(
              key: V3RoutineSheet.showRowKey,
              label: 'Show on calendar',
              value: (e.showOnCalendar ?? true) ? 'On' : 'Off',
              trailing: V3TimeSwitch(on: e.showOnCalendar ?? true),
              lastRule: true,
              showChevron: false,
              onTap: tap(() => _toggleShow(e)),
            ),
          ),
          if (editable) ...[
            const SizedBox(height: V3Space.lg),
            V3TimeSheetActions(
              first: V3Button.secondary(
                key: V3RoutineSheet.skipKey,
                label: 'Skip tonight',
                size: V3ButtonSize.compact,
                expand: true,
                onPressed: () => unawaited(_skip(e, date, people.viewerId)),
              ),
              second: canAsk
                  ? V3Button.secondary(
                      key: V3RoutineSheet.askKey,
                      label: 'Ask ${people.partnerName}',
                      size: V3ButtonSize.compact,
                      expand: true,
                      onPressed: () =>
                          unawaited(_handOver(e, day, people, zone)),
                    )
                  : null,
            ),
            if (gained != null) ...[
              const SizedBox(height: V3Space.gridGap),
              V3TimeSheetMeta(
                freeTonightLine(
                  verb: 'Skip',
                  both: people.partnerId != null,
                  minutes: gained,
                ),
                key: V3RoutineSheet.freeLineKey,
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _listBody(
    LocalRoutineEvent e,
    RoutineInput r,
    V3TimeOwner owner,
    V3TimePeople people,
    bool editable,
    bool canAsk,
    String date,
    DateTime day,
    CoveTimeZone zone,
  ) {
    final (ownLine, ownSub) = routineOwnerLines(owner, people);
    final monthly = r.frequency == RoutineFrequency.monthly;
    return V3Sheet(
      key: V3RoutineSheet.sheetKey,
      onDismiss: () => Navigator.of(context).pop(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            routineOwnerCaps(owner, people).toUpperCase(),
            style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.xs),
          V3TimeSheetTitle(e.title, compact: true),
          const SizedBox(height: V3Space.xs),
          V3TimeSheetMeta(routineSummaryLine(r)),
          const SizedBox(height: V3Space.md),
          Container(
            padding: const EdgeInsets.symmetric(vertical: V3Space.md),
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(color: V3Colors.line, width: V3Size.hairline),
              ),
            ),
            child: MergeSemantics(
              child: Row(
                children: [
                  V3AvatarStack(
                    people: timeSheetPeople(ref, owner),
                    size: V3AvatarSize.s32,
                  ),
                  const SizedBox(width: V3Space.gridGap),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ownLine,
                          style: V3Text.cardTitle.copyWith(color: V3Colors.ink),
                        ),
                        Text(
                          ownSub,
                          style: V3Text.secondary.copyWith(
                            color: V3Colors.graphite,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          V3TimeDetailRow(
            label: 'Repeats',
            value: monthly
                ? routineFrequencyLabel(r)
                : weekdayList(routineRunDays(r)),
            trailing: monthly ? null : V3DayCircles(on: routineRunDays(r)),
          ),
          V3TimeDetailRow(
            label: 'Remind me',
            value: formatTimeReminder(e.reminderMinutes),
            lastRule: true,
          ),
          const SizedBox(height: V3Space.pageMargin),
          V3TimeSheetActions(
            first: V3Button.primary(
              key: V3RoutineSheet.doneKey,
              label: 'Done for today',
              expand: true,
              onPressed: () => unawaited(_done(e, date, people.viewerId)),
            ),
            second: canAsk
                ? V3Button.secondary(
                    key: V3RoutineSheet.askKey,
                    label: 'Can you take this?',
                    expand: true,
                    onPressed: () => unawaited(_handOver(e, day, people, zone)),
                  )
                : null,
          ),
          if (editable)
            V3Button(
              key: V3RoutineSheet.editKey,
              label: 'Edit routine',
              variant: V3ButtonVariant.quiet,
              foregroundColor: V3Colors.ink,
              expand: true,
              onPressed: () => _edit(e.id),
            ),
        ],
      ),
    );
  }
}
