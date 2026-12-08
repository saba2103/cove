import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../sync/db/app_database.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../calendar/calendar_day_data.dart' show CalendarParsed;
import '../handover/v3_hand_over_sheet.dart';
import '../time_format.dart';
import '../time_occurrences.dart';
import '../time_page_data.dart';
import '../time_page_providers.dart';
import '../routines/v3_routine_form.dart';
import 'time_sheet_data.dart';
import 'time_sheet_widgets.dart';
import 'time_sheet_writer.dart';
import 'v3_plan_sheet.dart'
    show showTimeSheetToast, timeSheetNow, timeSheetPeople;

/// The routine as an item sheet (V3.14f, changes 27 and 44; Figma
/// `692:35715` Calendar 6, `692:39034` Evening walk (yours), `692:42355`
/// Edit routine). The view is read only; the pencil turns the same sheet into
/// Edit routine. A routine you can't change (Ancy's) or a stopped one has no
/// pencil.
abstract final class V3RoutineItem {
  static const String editTitle = 'Edit routine';

  static V3ItemPage page(
    String routineEventId, {
    String? name,
    DateTime? day,
    bool fromList = false,
    void Function(BuildContext, String)? onHandOver,
  }) {
    final n = name?.trim() ?? '';
    return V3ItemPage(
      id: 'routine:$routineEventId',
      name: n.isEmpty ? 'Routine' : n,
      tall: false,
      editTitle: editTitle,
      editKey: V3RoutineSheet.editKey,
      leading: _V3RoutineLeading(
        routineEventId: routineEventId,
        fromList: fromList,
      ),
      editGate: (_, pencil) =>
          _V3RoutineEditGate(routineEventId: routineEventId, child: pencil),
      view: (_) => V3RoutineSheet(
        routineEventId: routineEventId,
        day: day,
        fromList: fromList,
        onHandOver: onHandOver,
      ),
      edit: (_, form) => V3RoutineForm(
        key: ValueKey<String>('v3_routine_edit_form_$routineEventId'),
        routineEventId: routineEventId,
        toastHost: form.pageToastHost,
        form: form,
      ),
    );
  }
}

LocalRoutineEvent? _routineRow(WidgetRef ref, String id) {
  for (final e
      in ref.watch(v3TimeSourcesProvider).value?.routineEvents ??
          const <LocalRoutineEvent>[]) {
    if (e.id == id) return e;
  }
  return null;
}

/// The pencil only on a routine you can change, while it runs.
class _V3RoutineEditGate extends ConsumerWidget {
  final String routineEventId;
  final Widget child;
  const _V3RoutineEditGate({required this.routineEventId, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = _routineRow(ref, routineEventId);
    if (e == null || !(e.isActive ?? true)) return const SizedBox.shrink();
    final owner = timeOwnerOf(
      e.owner ?? kOwnerBoth,
      ref.watch(v3TimePeopleProvider),
    );
    if (!canChange(owner)) return const SizedBox.shrink();
    return child;
  }
}

/// The top row's left: the routine swatch and "ROUTINE" (calendar), or
/// "ROUTINE · YOURS" (the Routines list).
class _V3RoutineLeading extends ConsumerWidget {
  final String routineEventId;
  final bool fromList;
  const _V3RoutineLeading({
    required this.routineEventId,
    required this.fromList,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!fromList) return const V3TimeSheetTag(label: 'Routine', routine: true);
    final e = _routineRow(ref, routineEventId);
    if (e == null) return const SizedBox.shrink();
    final people = ref.watch(v3TimePeopleProvider);
    final owner = timeOwnerOf(e.owner ?? kOwnerBoth, people);
    return Text(
      routineOwnerCaps(owner, people).toUpperCase(),
      style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
    );
  }
}

/// The routine's read-only view. From the calendar (Calendar 6) it shows the
/// time, the days, who, the reminder and "Show on calendar", then "Skip
/// tonight" and "Ask Ancy". From the Routines list (frame 21) it is the
/// owner variant: whose it is, the days, Remind me, "Done for today" and
/// "Can you take this?". Edit routine is the pencil.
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

  /// "Ask Ancy" / "Can you take this?"; Hand it over (V3.7j) when null.
  final void Function(BuildContext context, String routineEventId)? onHandOver;

  const V3RoutineSheet({
    super.key,
    required this.routineEventId,
    this.day,
    this.fromList = false,
    this.onHandOver,
  });

  /// Opens the routine's item sheet over the page [context] is on
  /// (PROPOSED 1), or in place inside an item sheet.
  static Future<void> show(
    BuildContext context, {
    required String routineEventId,
    DateTime? day,
    bool fromList = false,
    V3ToastHostState? toastHost,
    void Function(BuildContext, String)? onHandOver,
  }) {
    final container = ProviderScope.containerOf(context, listen: false);
    String? name;
    for (final e
        in container.read(v3TimeSourcesProvider).value?.routineEvents ??
            const <LocalRoutineEvent>[]) {
      if (e.id == routineEventId) name = e.title;
    }
    return V3ItemSheet.open(
      context,
      V3RoutineItem.page(
        routineEventId,
        name: name,
        day: day,
        fromList: fromList,
        onHandOver: onHandOver,
      ),
      pageToastHost: toastHost,
    );
  }

  @override
  ConsumerState<V3RoutineSheet> createState() => _V3RoutineSheetState();
}

class _V3RoutineSheetState extends ConsumerState<V3RoutineSheet> {
  V3TimeSheetWriter get _writer => ref.read(v3TimeSheetWriterProvider);

  V3ItemSheetState? get _sheet => V3ItemSheet.maybeOf(context);

  /// The page's toast host (the toast outlives the sheet).
  V3ToastHostState? get _pageHost =>
      _sheet?.widget.pageToastHost ?? V3ToastHost.maybeOf(context);

  /// Closes the sheet after an action (Skip, Done, Hand over).
  Future<void> _closeSheet() async {
    final sheet = _sheet;
    if (sheet != null && sheet.mounted) {
      await sheet.close();
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _save(
    LocalRoutineEvent was,
    LocalRoutineEvent next, {
    LocalRoutine? parent,
    String? daysJson,
    String? oldDaysJson,
  }) async {
    await _writer.updateRoutine(next, parent: parent, daysJson: daysJson);
    if (!mounted) return;
    showTimeSheetToast(
      V3ToastHost.maybeOf(context),
      'Saved',
      onUndo: () => unawaited(
        _writer.updateRoutine(was, parent: parent, daysJson: oldDaysJson),
      ),
    );
  }

  Future<void> _toggleShow(LocalRoutineEvent e) =>
      _save(e, e.copyWith(showOnCalendar: Value(!(e.showOnCalendar ?? true))));

  Future<void> _skip(LocalRoutineEvent e, String date, String me) async {
    final writer = _writer;
    final host = _pageHost;
    await _closeSheet();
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
    final host = _pageHost;
    await _closeSheet();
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
    // Hand it over (V3.7j): the sheet asks for tonight or from now on.
    final nav = Navigator.of(context);
    final host = _pageHost;
    await _closeSheet();
    if (!nav.mounted) return;
    await V3HandOverSheet.show(
      nav.context,
      routineEventId: e.id,
      day: day,
      toastHost: host,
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
    final canAsk = owner == V3TimeOwner.viewer && people.partnerId != null;

    VoidCallback? tap(Future<void> Function() f) =>
        editable ? () => unawaited(f()) : null;

    return widget.fromList
        ? _listBody(e, r, owner, people, editable, canAsk, date, day, now.zone)
        : _calendarBody(
            e: e,
            r: r,
            parent: parent,
            owner: owner,
            people: people,
            editable: editable,
            canAsk: canAsk,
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
  }

  Widget _calendarBody({
    required LocalRoutineEvent e,
    required RoutineInput r,
    required LocalRoutine? parent,
    required V3TimeOwner owner,
    required V3TimePeople people,
    required bool editable,
    required bool canAsk,
    required VoidCallback? Function(Future<void> Function()) tap,
    required String date,
    required DateTime day,
    required int? gained,
    required CoveTimeZone zone,
  }) {
    final takes = routineTakes(r);
    final monthly = r.frequency == RoutineFrequency.monthly;
    // The swatch and ROUTINE sit in the item sheet's top row (44).
    return Padding(
      key: V3RoutineSheet.sheetKey,
      padding: const EdgeInsets.only(bottom: V3Space.pageMargin),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          V3TimeSheetTitle(e.title),
          const SizedBox(height: V3Space.xs),
          V3TimeSheetMeta(routineLoadLine(r)),
          const SizedBox(height: V3Space.pageMargin),
          V3TimeDetailRow(
            key: V3RoutineSheet.timeRowKey,
            label: 'Time',
            value: formatClockRangeFull(r.startMinute, r.startMinute + takes),
            firstRule: true,
          ),
          V3TimeDetailRow(
            key: V3RoutineSheet.repeatsRowKey,
            label: 'Repeats',
            value: monthly
                ? routineFrequencyLabel(r)
                : weekdayList(routineRunDays(r)),
            trailing: monthly ? null : V3DayCircles(on: routineRunDays(r)),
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
          ),
          V3TimeDetailRow(
            key: V3RoutineSheet.reminderRowKey,
            label: 'Reminder',
            value: formatTimeReminder(e.reminderMinutes, start: r.startMinute),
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
    // "ROUTINE · YOURS" sits in the item sheet's top row (44); Edit routine
    // is the pencil.
    return Padding(
      key: V3RoutineSheet.sheetKey,
      padding: const EdgeInsets.only(bottom: V3Space.pageMargin),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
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
            value: formatTimeReminder(e.reminderMinutes, start: r.startMinute),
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
        ],
      ),
    );
  }
}
