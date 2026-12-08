import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../sync/db/app_database.dart';
import '../../../sync/pending_delete_service.dart';
import '../../add/v3_add_sheet_frame.dart';
import '../../income/v3_income_pickers.dart' show V3IncomeUnderlineTextField;
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../add_plan/v3_pick_a_day_sheet.dart'
    show AddPlanRow, showAddPlanClockPicker;
import '../sheets/time_sheet_data.dart';
import '../sheets/time_sheet_pickers.dart';
import '../sheets/time_sheet_widgets.dart';
import '../sheets/v3_plan_sheet.dart' show showTimeSheetToast;
import '../time_format.dart';
import '../time_occurrences.dart';
import '../time_page_data.dart';
import '../time_page_providers.dart';
import 'routine_reminder_sync.dart';
import 'routine_writer.dart';
import 'routines_data.dart';

/// New routine and Edit routine (`V3.7i`, Figma 486:31760): the name, one
/// owner, how often (with the day circles, the weekday or the day of the
/// month), the time, how long it takes and the reminder, then Save routine.
/// Editing adds "Stop this routine" at the foot.
class V3RoutineForm extends ConsumerStatefulWidget {
  static const ValueKey<String> formKey = ValueKey<String>('v3_routine_form');
  static const ValueKey<String> nameKey = ValueKey<String>(
    'v3_routine_form_name',
  );
  static const ValueKey<String> timeKey = ValueKey<String>(
    'v3_routine_form_time',
  );
  static const ValueKey<String> takesKey = ValueKey<String>(
    'v3_routine_form_takes',
  );
  static const ValueKey<String> remindKey = ValueKey<String>(
    'v3_routine_form_remind',
  );
  static const ValueKey<String> dayOfMonthKey = ValueKey<String>(
    'v3_routine_form_day_of_month',
  );
  static const ValueKey<String> saveKey = ValueKey<String>(
    'v3_routine_form_save',
  );
  static const ValueKey<String> stopKey = ValueKey<String>(
    'v3_routine_form_stop',
  );
  static const ValueKey<String> deleteKey = ValueKey<String>(
    'v3_routine_form_delete',
  );
  static ValueKey<String> whoKey(RoutineWho w) =>
      ValueKey<String>('v3_routine_form_who_${w.name}');
  static ValueKey<String> oftenKey(RoutineHowOften o) =>
      ValueKey<String>('v3_routine_form_often_${o.name}');
  static ValueKey<String> dayKey(int d) =>
      ValueKey<String>('v3_routine_form_day_$d');

  /// The routine to edit; null adds one.
  final String? routineEventId;

  /// Where toasts go once the form has closed.
  final V3ToastHostState? toastHost;

  /// What a new form holds (goldens and tests).
  final RoutineDraft initialDraft;

  /// Set when Edit routine sits inside the routine's item sheet (V3.14f):
  /// the sheet's bar has Cancel and Save; Stop this routine and Delete this
  /// routine end the form.
  final V3ItemForm? form;

  const V3RoutineForm({
    super.key,
    this.routineEventId,
    this.toastHost,
    this.initialDraft = const RoutineDraft(),
    this.form,
  });

  static Future<void> show(
    BuildContext context, {
    String? routineEventId,
    V3ToastHostState? toastHost,
  }) {
    final host = toastHost ?? V3ToastHost.maybeOf(context);
    return V3Sheet.show<void>(
      context: context,
      barrierLabel: 'Dismiss sheet',
      builder: (_) =>
          V3RoutineForm(routineEventId: routineEventId, toastHost: host),
    );
  }

  @override
  ConsumerState<V3RoutineForm> createState() => _V3RoutineFormState();
}

class _V3RoutineFormState extends ConsumerState<V3RoutineForm> {
  final GlobalKey<V3ToastHostState> _toastKey = GlobalKey<V3ToastHostState>();
  final TextEditingController _name = TextEditingController();
  final FocusNode _nameFocus = FocusNode();

  /// Null until the routine being edited has loaded.
  RoutineDraft? _initial;
  late RoutineDraft _draft;
  LocalRoutineEvent? _was;
  LocalRoutine? _parent;
  int _siblings = 1;
  bool _saving = false;

  bool get _editing => widget.routineEventId != null;
  bool get _embedded => widget.form != null;

  V3ToastHostState? get _formToasts =>
      _toastKey.currentState ?? V3ToastHost.maybeOf(context);

  @override
  void initState() {
    super.initState();
    if (!_editing) _start(widget.initialDraft);
  }

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  void _start(RoutineDraft d) {
    _initial = d;
    _draft = d;
    _name.text = d.name;
  }

  void _load(V3TimeSources s, V3TimePeople people) {
    for (final e in s.routineEvents) {
      if (e.id != widget.routineEventId) continue;
      _was = e;
      for (final r in s.routines) {
        if (r.id == e.routineId) _parent = r;
      }
      _siblings = s.routineEvents
          .where((x) => x.routineId == e.routineId)
          .length;
      _start(
        RoutineDraft.of(
          RoutineInput.fromRows(e, parent: _parent),
          people,
          reminderMinutes: e.reminderMinutes,
          reminderBoth: e.reminderBoth ?? false,
        ),
      );
    }
  }

  RoutineDraft get _current => _draft.copyWith(name: _name.text);

  bool get _dirty => _initial != null && _current != _initial;

  void _set(RoutineDraft d) => setState(() => _draft = d);

  Future<void> _pickTime() async {
    final picked = await showAddPlanClockPicker(
      context,
      title: 'Time',
      value: _draft.startMinute,
      min: 0,
      max: kMinutesPerDay - kTimePickerStep,
      label: formatClockFull,
    );
    if (picked != null && mounted) _set(_draft.copyWith(startMinute: picked));
  }

  Future<void> _pickTakes() async {
    final choices = {...kRoutineTakesChoices, _draft.takes}.toList()..sort();
    final picked = await showChoicePicker<int>(
      context,
      title: 'Takes',
      choices: [for (final m in choices) (m, formatDuration(m))],
      selected: _draft.takes,
    );
    if (picked != null && mounted) _set(_draft.copyWith(takes: picked));
  }

  Future<void> _pickDayOfMonth() async {
    final picked = await showChoicePicker<int>(
      context,
      title: 'Day',
      choices: [for (var d = 1; d <= 31; d++) (d, '$d')],
      selected: _draft.dayOfMonth,
    );
    if (picked != null && mounted) _set(_draft.copyWith(dayOfMonth: picked));
  }

  Future<void> _pickRemind(V3TimePeople people) async {
    final picked = await V3Sheet.show<RoutineDraft>(
      context: context,
      barrierLabel: 'Dismiss picker',
      builder: (_) => _RemindPicker(draft: _draft, people: people),
    );
    if (picked != null && mounted) _set(picked);
  }

  void _toggleDay(int d) {
    switch (_draft.howOften) {
      case RoutineHowOften.someDays:
        final on = {..._draft.days};
        if (on.contains(d)) {
          if (on.length == 1) return; // at least one day
          on.remove(d);
        } else {
          on.add(d);
        }
        _set(_draft.copyWith(days: on.toList()..sort()));
      case RoutineHowOften.everyWeek:
        _set(_draft.copyWith(weekday: d));
      case _:
        break;
    }
  }

  Future<void> _save(V3TimePeople people) async {
    final d = _current;
    if (d.name.trim().isEmpty) {
      showTimeSheetToast(_formToasts, 'Name the routine first');
      _nameFocus.requestFocus();
      return;
    }
    if (_saving) return;
    setState(() => _saving = true);
    final writer = ref.read(v3RoutineWriterProvider);
    final host = widget.toastHost;
    final nav = Navigator.of(context);
    try {
      if (_was == null) {
        await writer.create(d, people);
      } else {
        await writer.update(
          _was!,
          d,
          people,
          parent: _parent,
          siblings: _siblings,
        );
      }
    } catch (_) {
      if (mounted) setState(() => _saving = false);
      rethrow;
    }
    final form = widget.form;
    if (form != null) {
      // V3.14f: Save lands on the view with "Saved changes" (44).
      final sheetHost = form.toastHost;
      if (mounted) unawaited(syncActiveHomeRoutineReminders(ref));
      form.saved();
      showTimeSheetToast(sheetHost, 'Saved changes');
      return;
    }
    if (mounted) nav.pop();
    showTimeSheetToast(host, routineSavedToast(d.name.trim(), d.who, people));
    if (mounted) unawaited(syncActiveHomeRoutineReminders(ref));
  }

  Future<void> _stop() async {
    final was = _was;
    if (was == null) return;
    final ok = await V3StopRoutineConfirmSheet.show(
      context,
      routineName: was.title,
    );
    if (!ok || !mounted) return;
    final writer = ref.read(v3RoutineWriterProvider);
    final form = widget.form;
    final host = form?.pageToastHost ?? widget.toastHost;
    if (form != null) {
      form.closeSheet();
    } else {
      Navigator.of(context).pop();
    }
    await writer.setActive(was, active: false);
    showTimeSheetToast(
      host,
      '${was.title} stopped',
      onUndo: () => unawaited(writer.setActive(was, active: true)),
    );
  }

  /// Delete this routine (34): asks once (V3.14b's NO-FRAME confirm), then
  /// hides it at once with Undo in the toast; the delete itself goes when
  /// the toast does.
  Future<void> _delete() async {
    final was = _was;
    final form = widget.form;
    if (was == null || form == null) return;
    final ok = await V3DeleteConfirm.ask(
      context,
      kind: V3DeleteKind.routine,
      name: was.title,
    );
    if (!ok || !mounted) return;
    final pending = ref.read(pendingDeleteServiceProvider);
    final host = form.pageToastHost;
    await pending.scheduleDelete(
      kind: PendingDeleteKind.routineEvent,
      id: was.id,
    );
    form.closeSheet();
    showTimeSheetToast(
      host,
      '${was.title} deleted',
      onUndo: () => unawaited(
        pending.undoDelete(kind: PendingDeleteKind.routineEvent, id: was.id),
      ),
    );
    if (mounted) unawaited(syncActiveHomeRoutineReminders(ref));
  }

  @override
  Widget build(BuildContext context) {
    final people = ref.watch(v3TimePeopleProvider);
    if (_initial == null) {
      final sources = ref.watch(v3TimeSourcesProvider).value;
      if (sources != null) _load(sources, people);
      if (_initial == null) return const SizedBox.shrink();
    }
    final form = widget.form;
    if (form != null) {
      form.isChanged = () => _dirty;
      form.setSave(_saving ? null : () => unawaited(_save(people)));
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
        child: KeyedSubtree(key: V3RoutineForm.formKey, child: _body(people)),
      );
    }
    // ARTWORK MISSING: 486:31760, the frame's header is an isometric
    // icon (not on the illustration sheet) with a right-hand mono label, so the
    // shared Add sheet header (V3.7i) stays.
    final frame = V3AddSheetFrame(
      key: V3RoutineForm.formKey,
      headerTitle: _editing ? 'Edit routine' : 'New routine',
      hasUnsavedInput: _dirty,
      onCloseConfirmed: () => Navigator.of(context).pop(),
      child: _body(people),
    );
    return V3ToastHost(
      key: _toastKey,
      aboveNavBar: false,
      child: Align(alignment: Alignment.bottomCenter, child: frame),
    );
  }

  Widget _body(V3TimePeople people) {
    final d = _draft;
    final hasPartner = people.partnerId != null;
    final whoChoices = [
      RoutineWho.you,
      if (hasPartner) RoutineWho.partner,
      if (hasPartner) RoutineWho.together,
    ];
    String whoLabel(RoutineWho w) => switch (w) {
      RoutineWho.you => 'You',
      RoutineWho.partner => people.partnerName ?? 'Partner',
      RoutineWho.together => 'Together',
    };
    final showDays =
        d.howOften == RoutineHowOften.someDays ||
        d.howOften == RoutineHowOften.everyWeek;
    final daysOn = d.howOften == RoutineHowOften.everyWeek
        ? [d.weekday]
        : d.days;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!_embedded) ...[
          V3TimeSheetTitle(
            _editing ? (_initial?.name ?? '') : 'What needs doing?',
          ),
          const SizedBox(height: V3Space.md),
        ],
        V3IncomeUnderlineTextField(
          fieldKey: V3RoutineForm.nameKey,
          capsLabel: 'NAME',
          semanticLabel: 'Name',
          hintText: 'Take out the recycling',
          controller: _name,
          focusNode: _nameFocus,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: V3Space.md),
        const _Caps('Who owns it'),
        const SizedBox(height: V3Space.xs),
        Wrap(
          spacing: V3Space.sm,
          children: [
            for (final w in whoChoices)
              V3Chip(
                key: V3RoutineForm.whoKey(w),
                label: whoLabel(w),
                selected: d.who == w,
                onSelected: (_) => _set(d.copyWith(who: w)),
              ),
          ],
        ),
        Text(
          routineWhoLine(d.who),
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.md),
        const _Caps('How often'),
        const SizedBox(height: V3Space.xs),
        Wrap(
          spacing: V3Space.sm,
          children: [
            for (final o in RoutineHowOften.values)
              V3Chip(
                key: V3RoutineForm.oftenKey(o),
                label: o.label,
                selected: d.howOften == o,
                onSelected: (_) => _set(d.copyWith(howOften: o)),
              ),
          ],
        ),
        if (showDays) ...[
          const SizedBox(height: V3Space.xs),
          _DayButtons(
            on: daysOn,
            single: d.howOften == RoutineHowOften.everyWeek,
            onToggle: _toggleDay,
          ),
        ],
        const SizedBox(height: V3Space.xs),
        if (d.howOften == RoutineHowOften.everyMonth)
          // NO-FRAME: the day-of-the-month row for Every month.
          AddPlanRow(
            key: V3RoutineForm.dayOfMonthKey,
            label: 'Day',
            value: 'On the ${ordinalOf(d.dayOfMonth)}',
            onTap: () => unawaited(_pickDayOfMonth()),
          ),
        AddPlanRow(
          key: V3RoutineForm.timeKey,
          label: 'Time',
          value: formatClockFull(d.startMinute),
          onTap: () => unawaited(_pickTime()),
        ),
        AddPlanRow(
          key: V3RoutineForm.takesKey,
          label: 'Takes',
          value: formatDuration(d.takes),
          onTap: () => unawaited(_pickTakes()),
        ),
        AddPlanRow(
          key: V3RoutineForm.remindKey,
          label: 'Remind',
          value: routineRemindLine(d, people),
          onTap: () => unawaited(_pickRemind(people)),
        ),
        const SizedBox(height: V3Space.gridGap),
        Text(
          'Shows on both calendars on the day.',
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        if (_embedded) ...[
          const SizedBox(height: V3Space.sm),
          V3ConfirmLink(
            buttonKey: V3RoutineForm.stopKey,
            label: 'Stop this routine',
            onPressed: _saving ? null : () => unawaited(_stop()),
          ),
          V3DeleteLink(
            buttonKey: V3RoutineForm.deleteKey,
            label: 'Delete this routine',
            onPressed: _saving ? null : () => unawaited(_delete()),
          ),
          const SizedBox(height: V3Space.pageMargin),
        ] else ...[
          const SizedBox(height: V3Space.lg),
          V3Button.primary(
            key: V3RoutineForm.saveKey,
            label: _editing ? 'Save changes' : 'Save routine',
            expand: true,
            onPressed: _saving ? null : () => unawaited(_save(people)),
          ),
        ],
        if (_editing && !_embedded) ...[
          const SizedBox(height: V3Space.xs),
          // NO-FRAME: "Stop this routine" (prototype `addRoutine`).
          V3Button.quiet(
            key: V3RoutineForm.stopKey,
            label: 'Stop this routine',
            foregroundColor: V3Colors.burnt,
            expand: true,
            onPressed: _saving ? null : () => unawaited(_stop()),
          ),
        ],
      ],
    );
  }
}

/// `1st`, `22nd`.
String ordinalOf(int n) => '$n${ordinalSuffix(n).toLowerCase()}';

class _Caps extends StatelessWidget {
  final String text;
  const _Caps(this.text);

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text.toUpperCase(),
      style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
    ),
  );
}

/// The seven 40dp day circles, spread across the width (486:31760).
class _DayButtons extends StatelessWidget {
  final List<int> on;
  final bool single;
  final ValueChanged<int> onToggle;

  const _DayButtons({
    required this.on,
    required this.single,
    required this.onToggle,
  });

  static const List<String> _names = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  @override
  Widget build(BuildContext context) {
    Widget day(int d) {
      final picked = on.contains(d);
      return Semantics(
        button: true,
        toggled: single ? null : picked,
        selected: single ? picked : null,
        inMutuallyExclusiveGroup: single,
        label: _names[d - 1],
        excludeSemantics: true,
        child: GestureDetector(
          key: V3RoutineForm.dayKey(d),
          behavior: HitTestBehavior.opaque,
          onTap: () => onToggle(d),
          child: SizedBox(
            width: V3Size.minTapTarget - V3Space.sm,
            height: V3Size.minTapTarget,
            child: Center(
              child: Container(
                width: V3Size.iconPlate,
                height: V3Size.iconPlate,
                alignment: Alignment.center,
                decoration: ShapeDecoration(
                  color: picked ? V3Colors.paper : Colors.transparent,
                  shape: CircleBorder(
                    side: picked
                        ? const BorderSide(
                            color: V3Colors.ink,
                            width: V3Size.iconStroke,
                          )
                        : const BorderSide(color: V3Colors.line),
                  ),
                ),
                child: Text(
                  kWeekdayLetters[d - 1],
                  textScaler: TextScaler.noScaling,
                  style: V3Text.cardTitle.copyWith(
                    color: picked ? V3Colors.ink : V3Colors.midText,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [for (var d = 1; d <= 7; d++) day(d)],
    );
  }
}

/// Remind: who gets it (Just you or Both) and how long before.
// NO-FRAME: the Remind picker of the routine form (the V3.7f chip picker).
class _RemindPicker extends StatefulWidget {
  final RoutineDraft draft;
  final V3TimePeople people;
  const _RemindPicker({required this.draft, required this.people});

  @override
  State<_RemindPicker> createState() => _RemindPickerState();
}

class _RemindPickerState extends State<_RemindPicker> {
  late RoutineDraft _d = widget.draft;

  @override
  Widget build(BuildContext context) {
    final people = widget.people;
    final canChooseWho =
        people.partnerId != null && _d.who != RoutineWho.together;
    final just = _d.copyWith(reminderBoth: false);
    return V3Sheet(
      title: 'Remind',
      onDismiss: () => Navigator.of(context).pop(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (canChooseWho) ...[
            Wrap(
              spacing: V3Space.sm,
              children: [
                V3Chip(
                  key: V3TimePickerKeys.choice('remind_just'),
                  label: routineRemindWho(just, people),
                  selected: !_d.reminderBoth,
                  onSelected: (_) => setState(() => _d = just),
                ),
                V3Chip(
                  key: V3TimePickerKeys.choice('remind_both'),
                  label: 'Both of you',
                  selected: _d.reminderBoth,
                  onSelected: (_) =>
                      setState(() => _d = _d.copyWith(reminderBoth: true)),
                ),
              ],
            ),
            const SizedBox(height: V3Space.sm),
          ],
          Wrap(
            spacing: V3Space.sm,
            children: [
              for (final m in kTimeReminderChoices)
                V3Chip(
                  key: V3TimePickerKeys.choice(formatTimeReminder(m)),
                  label: formatTimeReminder(m),
                  monoFigures: true,
                  selected: _d.reminderMinutes == m,
                  onSelected: (_) =>
                      setState(() => _d = _d.copyWith(reminder: (minutes: m))),
                ),
            ],
          ),
          const SizedBox(height: V3Space.pageMargin),
          V3Button.primary(
            key: V3TimePickerKeys.done,
            label: 'Done',
            expand: true,
            onPressed: () => Navigator.of(context).pop(_d),
          ),
        ],
      ),
    );
  }
}

/// "Stop this routine" asks once (rule 6), as a centred pop-up (change 49,
/// V3.14a): the routine's name and what stopping it means.
class V3StopRoutineConfirmSheet extends StatelessWidget {
  static const ValueKey<String> confirmKey = ValueKey<String>(
    'v3_stop_routine_confirm',
  );
  static const ValueKey<String> keepKey = ValueKey<String>(
    'v3_stop_routine_keep',
  );
  static const String line = 'Nobody gets reminded anymore. Its history stays.';

  final String routineName;
  final VoidCallback onConfirm;
  final VoidCallback onKeep;
  const V3StopRoutineConfirmSheet({
    super.key,
    required this.routineName,
    required this.onConfirm,
    required this.onKeep,
  });

  static Future<bool> show(
    BuildContext context, {
    required String routineName,
  }) async {
    final r = await V3Popup.show<bool>(
      context: context,
      barrierLabel: 'Keep it',
      builder: (ctx) => V3StopRoutineConfirmSheet(
        routineName: routineName,
        onConfirm: () => Navigator.of(ctx).pop(true),
        onKeep: () => Navigator.of(ctx).pop(false),
      ),
    );
    return r == true;
  }

  @override
  Widget build(BuildContext context) => V3ConfirmPopup(
    question: 'Stop this routine?',
    title: routineName,
    line: line,
    yesLabel: 'Stop routine',
    noLabel: 'Keep it',
    yesKey: confirmKey,
    noKey: keepKey,
    onYes: onConfirm,
    onNo: onKeep,
  );
}
