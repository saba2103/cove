import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shape/cove_shape.dart';
import '../../../sync/db/app_database.dart';
import '../../../sync/pending_delete_service.dart';
import '../../add/v3_add_sheet_frame.dart';
import '../../income/v3_income_pickers.dart' show V3IncomeUnderlineTextField;
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../add_plan/v3_pick_a_day_sheet.dart'
    show AddPlanRow, showAddPlanClockPicker;
import '../sheets/time_sheet_pickers.dart' show V3TimePickerKeys;
import '../sheets/time_sheet_widgets.dart';
import '../sheets/v3_plan_sheet.dart' show showTimeSheetToast, timeSheetNow;
import '../time_occurrences.dart';
import '../time_page_data.dart';
import '../time_page_providers.dart';
import 'habit_form_data.dart';
import 'habit_reminders.dart';
import 'habit_writer.dart';
import 'habit_marks.dart' show V3HabitMonoText;
import 'habits_data.dart';

/// Add habit and Edit habit (`V3.7l`, Figma 486:32722 Weekdays, 486:32808
/// Custom days, 486:32884 Times a week): the name, how often (the day
/// circles or the times-a-week stepper), when, the reminder, who with, when
/// it starts, then Save habit. Edit habit is the same form over a habit.
class V3HabitForm extends ConsumerStatefulWidget {
  static const ValueKey<String> formKey = ValueKey<String>('v3_habit_form');
  static const ValueKey<String> nameKey = ValueKey<String>(
    'v3_habit_form_name',
  );
  static const ValueKey<String> oftenLineKey = ValueKey<String>(
    'v3_habit_form_often_line',
  );
  static const ValueKey<String> fewerKey = ValueKey<String>(
    'v3_habit_form_fewer',
  );
  static const ValueKey<String> moreKey = ValueKey<String>(
    'v3_habit_form_more',
  );
  static const ValueKey<String> timesKey = ValueKey<String>(
    'v3_habit_form_times',
  );
  static const ValueKey<String> whenKey = ValueKey<String>(
    'v3_habit_form_when',
  );
  static const ValueKey<String> remindKey = ValueKey<String>(
    'v3_habit_form_remind',
  );
  static const ValueKey<String> startKey = ValueKey<String>(
    'v3_habit_form_start',
  );
  static const ValueKey<String> saveKey = ValueKey<String>(
    'v3_habit_form_save',
  );
  static const ValueKey<String> streakStaysKey = ValueKey<String>(
    'v3_habit_form_streak_stays',
  );
  static const ValueKey<String> deleteKey = ValueKey<String>(
    'v3_habit_form_delete',
  );
  static ValueKey<String> oftenKey(HabitOften o) =>
      ValueKey<String>('v3_habit_form_often_${o.name}');
  static ValueKey<String> dayKey(int d) =>
      ValueKey<String>('v3_habit_form_day_$d');
  static const ValueKey<String> justYouKey = ValueKey<String>(
    'v3_habit_form_just_you',
  );
  static const ValueKey<String> withPartnerKey = ValueKey<String>(
    'v3_habit_form_with_partner',
  );

  /// The habit to edit; null adds one.
  final String? habitId;

  /// Where toasts go once the form has closed.
  final V3ToastHostState? toastHost;

  /// What a new form holds (goldens, tests, "Start the next one on Monday").
  final HabitFormDraft initialDraft;

  /// Set when Edit habit sits inside the habit's item sheet (V3.14f): the
  /// sheet's bar has Cancel and Save, and Delete this habit ends the form.
  final V3ItemForm? form;

  const V3HabitForm({
    super.key,
    this.habitId,
    this.toastHost,
    this.initialDraft = const HabitFormDraft(),
    this.form,
  });

  /// Opens the form over [context]; [startOn] presets the first day.
  static Future<void> show(
    BuildContext context, {
    String? habitId,
    DateTime? startOn,
    V3ToastHostState? toastHost,
  }) {
    final host = toastHost ?? V3ToastHost.maybeOf(context);
    return V3Sheet.show<void>(
      context: context,
      barrierLabel: 'Dismiss sheet',
      builder: (_) => V3HabitForm(
        habitId: habitId,
        toastHost: host,
        initialDraft: const HabitFormDraft().startingOn(startOn),
      ),
    );
  }

  @override
  ConsumerState<V3HabitForm> createState() => _V3HabitFormState();
}

class _V3HabitFormState extends ConsumerState<V3HabitForm> {
  final GlobalKey<V3ToastHostState> _toastKey = GlobalKey<V3ToastHostState>();
  final TextEditingController _name = TextEditingController();
  final FocusNode _nameFocus = FocusNode();

  /// Null until the habit being edited has loaded.
  HabitFormDraft? _initial;
  late HabitFormDraft _draft;
  LocalHabit? _was;
  bool _whenTouched = false;
  bool _saving = false;

  bool get _editing => widget.habitId != null;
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

  void _start(HabitFormDraft d) {
    _initial = d;
    _draft = d;
    _name.text = d.name;
  }

  void _load(V3TimeSources s) {
    for (final h in s.habits) {
      if (h.id != widget.habitId) continue;
      _was = h;
      _whenTouched = true;
      _start(HabitFormDraft.of(h));
    }
  }

  HabitFormDraft get _current => _draft.copyWith(name: _name.text);

  bool get _dirty => _initial != null && _current != _initial;

  void _set(HabitFormDraft d) => setState(() => _draft = d);

  DateTime _today() {
    final now = timeSheetNow(ref);
    return civilDate(now.zone.toWall(now.instant));
  }

  Future<void> _pickWhen() async {
    final picked = await V3Sheet.show<HabitFormDraft>(
      context: context,
      barrierLabel: 'Dismiss picker',
      builder: (_) => _WhenPicker(draft: _draft),
    );
    if (picked != null && mounted) {
      _whenTouched = true;
      _set(picked);
    }
  }

  Future<void> _pickRemind() async {
    final picked = await V3Sheet.show<({int? minutes})>(
      context: context,
      barrierLabel: 'Dismiss picker',
      builder: (_) => _RemindPicker(draft: _draft),
    );
    if (picked != null && mounted) {
      _whenTouched = true;
      _set(_draft.copyWith(reminder: picked));
    }
  }

  Future<void> _save() async {
    final d = _current;
    if (d.name.trim().isEmpty) {
      showTimeSheetToast(_formToasts, 'Name the habit first');
      _nameFocus.requestFocus();
      return;
    }
    if (!d.hasDays) {
      // NO-FRAME: the refusal for Custom with no day picked.
      showTimeSheetToast(_formToasts, 'Pick a day first');
      return;
    }
    if (_saving) return;
    setState(() => _saving = true);
    final today = _today();
    final writer = ref.read(v3HabitWriterProvider);
    final host = widget.toastHost;
    final nav = Navigator.of(context);
    try {
      await writer.save(d, was: _was, startOn: habitStartOn(d, today));
    } catch (_) {
      if (mounted) setState(() => _saving = false);
      rethrow;
    }
    final form = widget.form;
    if (form != null) {
      // V3.14f: Save lands on the view with "Saved changes" (44).
      final sheetHost = form.toastHost;
      if (mounted) unawaited(syncActiveHomeHabitReminders(ref));
      form.saved();
      showTimeSheetToast(sheetHost, 'Saved changes');
      return;
    }
    if (mounted) nav.pop();
    showTimeSheetToast(host, habitSavedToast(d, today, editing: _editing));
    if (mounted) unawaited(syncActiveHomeHabitReminders(ref));
  }

  /// Delete this habit (34): asks once (V3.14b's NO-FRAME confirm), then
  /// hides it at once with Undo in the toast; the delete itself goes when
  /// the toast does.
  Future<void> _delete() async {
    final was = _was;
    final form = widget.form;
    if (was == null || form == null) return;
    final ok = await V3DeleteConfirm.ask(
      context,
      kind: V3DeleteKind.habit,
      name: was.name,
    );
    if (!ok || !mounted) return;
    final pending = ref.read(pendingDeleteServiceProvider);
    final host = form.pageToastHost;
    await pending.scheduleDelete(
      kind: PendingDeleteKind.habit,
      id: was.id,
      habit: was,
    );
    form.closeSheet();
    showTimeSheetToast(
      host,
      '${was.name} deleted',
      onUndo: () => unawaited(
        pending.undoDelete(kind: PendingDeleteKind.habit, id: was.id),
      ),
    );
    if (mounted) unawaited(syncActiveHomeHabitReminders(ref));
  }

  @override
  Widget build(BuildContext context) {
    final people = ref.watch(v3TimePeopleProvider);
    if (_initial == null) {
      final sources = ref.watch(v3TimeSourcesProvider).value;
      if (sources != null) _load(sources);
      if (_initial == null) return const SizedBox.shrink();
    }
    final form = widget.form;
    if (form != null) {
      form.isChanged = () => _dirty;
      form.setSave(_saving ? null : () => unawaited(_save()));
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin),
        child: KeyedSubtree(key: V3HabitForm.formKey, child: _body(people)),
      );
    }
    final frame = V3AddSheetFrame(
      key: V3HabitForm.formKey,
      headerTitle: _editing ? 'Edit habit' : 'New habit',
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
    final startLine = _editing ? null : habitStartLine(d, _today());
    final hasTime = d.whenMinutes != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!_embedded) ...[
          const V3TimeSheetTitle("What's the habit?"),
          const SizedBox(height: V3Space.md),
        ],
        V3IncomeUnderlineTextField(
          fieldKey: V3HabitForm.nameKey,
          capsLabel: 'NAME',
          semanticLabel: 'Name',
          hintText: 'Stretch',
          controller: _name,
          focusNode: _nameFocus,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: V3Space.md),
        const _Caps('How often'),
        const SizedBox(height: V3Space.sm),
        Wrap(
          spacing: V3Space.sm,
          runSpacing: V3Space.sm,
          children: [
            for (final o in HabitOften.values)
              V3Chip(
                key: V3HabitForm.oftenKey(o),
                label: o.label,
                selected: d.often == o,
                onSelected: (_) =>
                    _set(d.withOften(o, whenTouched: _whenTouched)),
              ),
          ],
        ),
        const SizedBox(height: V3Space.gridGap),
        if (d.isWeek)
          _TimesStepper(times: d.times, onStep: (by) => _set(d.step(by)))
        else
          _DayCircles(on: d.days, onToggle: (day) => _set(d.toggleDay(day))),
        const SizedBox(height: V3Space.sm),
        V3TimeSheetMeta(habitOftenLine(d), key: V3HabitForm.oftenLineKey),
        const SizedBox(height: V3Space.gridGap),
        AddPlanRow(
          key: V3HabitForm.whenKey,
          label: 'When',
          value: habitFormWhenLine(d),
          onTap: () => unawaited(_pickWhen()),
        ),
        AddPlanRow(
          key: V3HabitForm.remindKey,
          label: 'Remind me',
          value: habitFormRemindLine(d),
          onTap: hasTime ? () => unawaited(_pickRemind()) : null,
        ),
        if (people.partnerId != null) ...[
          const SizedBox(height: V3Space.md),
          const _Caps('With'),
          const SizedBox(height: V3Space.sm),
          Wrap(
            spacing: V3Space.sm,
            runSpacing: V3Space.sm,
            children: [
              V3Chip(
                key: V3HabitForm.justYouKey,
                label: 'Just you',
                selected: !d.withBoth,
                onSelected: (_) => _set(d.copyWith(withBoth: false)),
              ),
              V3Chip(
                key: V3HabitForm.withPartnerKey,
                label: habitWithLabel(people),
                selected: d.withBoth,
                onSelected: (_) => _set(d.copyWith(withBoth: true)),
              ),
            ],
          ),
        ],
        if (startLine != null) ...[
          const SizedBox(height: V3Space.md),
          V3TimeSheetMeta(startLine, key: V3HabitForm.startKey),
        ],
        if (_embedded) ...[
          if (_streakStays() case final line?) ...[
            const SizedBox(height: V3Space.md),
            V3HabitMonoText(
              line,
              key: V3HabitForm.streakStaysKey,
              style: V3Text.secondary.copyWith(color: V3Colors.graphite),
            ),
          ],
          const SizedBox(height: V3Space.sm),
          V3DeleteLink(
            buttonKey: V3HabitForm.deleteKey,
            label: 'Delete this habit',
            onPressed: _saving ? null : () => unawaited(_delete()),
          ),
          const SizedBox(height: V3Space.pageMargin),
        ] else ...[
          const SizedBox(height: V3Space.pageMargin),
          V3Button.primary(
            key: V3HabitForm.saveKey,
            label: 'Save habit',
            expand: true,
            onPressed: _saving ? null : () => unawaited(_save()),
          ),
        ],
      ],
    );
  }

  /// "The 23-day streak stays." (692:42410); nothing with no streak.
  String? _streakStays() {
    final sources = ref.watch(v3TimeSourcesProvider).value;
    final id = widget.habitId;
    if (sources == null || id == null) return null;
    final people = ref.watch(v3TimePeopleProvider);
    final d = computeHabitDetail(
      sources: sources,
      people: people,
      habitId: id,
      member: people.viewerId,
      today: _today(),
    );
    if (d == null || d.streak.current <= 0) return null;
    return 'The ${d.streak.current}-${d.isWeek ? 'week' : 'day'} streak stays.';
  }
}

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

/// The seven 40dp day circles, 6 apart across the width (486:32756).
class _DayCircles extends StatelessWidget {
  final List<int> on;
  final ValueChanged<int> onToggle;
  const _DayCircles({required this.on, required this.onToggle});

  static const List<String> _names = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  static const List<String> _letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    Widget day(int d) {
      final picked = on.contains(d);
      return Expanded(
        child: Semantics(
          button: true,
          toggled: picked,
          label: _names[d - 1],
          excludeSemantics: true,
          child: GestureDetector(
            key: V3HabitForm.dayKey(d),
            behavior: HitTestBehavior.opaque,
            onTap: () => onToggle(d),
            child: SizedBox(
              height: V3Size.minTapTarget,
              child: Center(
                child: Container(
                  height: V3Size.iconPlate,
                  alignment: Alignment.center,
                  decoration: ShapeDecoration(
                    color: picked ? V3Colors.paper : Colors.transparent,
                    shape: StadiumBorder(
                      side: picked
                          ? const BorderSide(
                              color: V3Colors.ink,
                              width: V3Size.iconStroke,
                            )
                          : const BorderSide(color: V3Colors.ghost),
                    ),
                  ),
                  child: Text(
                    _letters[d - 1],
                    textScaler: TextScaler.noScaling,
                    style: V3Text.secondary.copyWith(
                      fontWeight: FontWeight.w600,
                      color: picked ? V3Colors.ink : V3Colors.graphite,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        for (var d = 1; d <= 7; d++) ...[
          if (d > 1) const SizedBox(width: V3Space.navPadding),
          day(d),
        ],
      ],
    );
  }
}

/// "Times a week" with the white stepper: minus, the number, plus
/// (486:32918).
class _TimesStepper extends StatelessWidget {
  final int times;
  final ValueChanged<int> onStep;
  const _TimesStepper({required this.times, required this.onStep});

  @override
  Widget build(BuildContext context) {
    Widget step(Key key, String glyph, String label, int by, bool enabled) =>
        Semantics(
          button: true,
          enabled: enabled,
          label: label,
          excludeSemantics: true,
          child: InkWell(
            key: key,
            customBorder: const StadiumBorder(),
            onTap: enabled ? () => onStep(by) : null,
            child: SizedBox(
              width: V3Size.minTapTarget,
              height: V3Size.minTapTarget,
              child: Center(
                child: Text(
                  glyph,
                  textScaler: TextScaler.noScaling,
                  style: V3Text.planTitle.copyWith(
                    fontWeight: FontWeight.w600,
                    color: enabled ? V3Colors.ink : V3Colors.midText,
                  ),
                ),
              ),
            ),
          ),
        );

    final stepper = Material(
      color: V3Colors.paper,
      shape: CoveShape.border(V3Radius.pill, smoothing: V3Radius.smoothing),
      clipBehavior: Clip.antiAlias,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          step(V3HabitForm.fewerKey, '−', 'Fewer', -1, times > kHabitTimesMin),
          Semantics(
            liveRegion: true,
            label: '$times times a week',
            excludeSemantics: true,
            child: SizedBox(
              key: V3HabitForm.timesKey,
              width: V3Size.iconPlate - V3Space.xs,
              child: Text(
                '$times',
                textAlign: TextAlign.center,
                style: V3Text.monoAmount.copyWith(
                  fontWeight: FontWeight.w400,
                  color: V3Colors.ink,
                ),
              ),
            ),
          ),
          step(V3HabitForm.moreKey, '+', 'More', 1, times < kHabitTimesMax),
        ],
      ),
    );

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      runSpacing: V3Space.sm,
      children: [
        Text(
          'Times a week',
          style: V3Text.cardTitle.copyWith(
            fontWeight: FontWeight.w500,
            color: V3Colors.ink,
          ),
        ),
        stepper,
      ],
    );
  }
}

/// When: Morning, Evening, Night or Anytime, with a time or any time.
// NO-FRAME: the When picker of Add habit (the V3.7f chip picker).
class _WhenPicker extends StatefulWidget {
  final HabitFormDraft draft;
  const _WhenPicker({required this.draft});

  @override
  State<_WhenPicker> createState() => _WhenPickerState();
}

class _WhenPickerState extends State<_WhenPicker> {
  late HabitFormDraft _d = widget.draft;

  Future<void> _pickTime() async {
    final picked = await showAddPlanClockPicker(
      context,
      title: 'Time',
      value: _d.whenMinutes ?? habitDefaultMinutes(_d.when),
      min: 0,
      max: kMinutesPerDay - 15,
      label: habitClock,
    );
    if (picked != null && mounted) {
      setState(() => _d = _d.copyWith(whenMinutes: (minutes: picked)));
    }
  }

  @override
  Widget build(BuildContext context) => V3Sheet(
    title: 'When',
    onDismiss: () => Navigator.of(context).pop(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: V3Space.sm,
          runSpacing: V3Space.sm,
          children: [
            for (final w in HabitWhen.values)
              V3Chip(
                key: V3TimePickerKeys.choice('when_${w.name}'),
                label: habitWhenLabel(w),
                selected: _d.when == w,
                onSelected: (_) => setState(() => _d = _d.copyWith(when: w)),
              ),
          ],
        ),
        const SizedBox(height: V3Space.sm),
        Wrap(
          spacing: V3Space.sm,
          runSpacing: V3Space.sm,
          children: [
            V3Chip(
              key: V3TimePickerKeys.choice('when_any_time'),
              label: 'Any time',
              selected: _d.whenMinutes == null,
              onSelected: (_) => setState(
                () => _d = _d.copyWith(
                  whenMinutes: (minutes: null),
                  reminder: (minutes: null),
                ),
              ),
            ),
            V3Chip(
              key: V3TimePickerKeys.choice('when_time'),
              label: _d.whenMinutes == null
                  ? habitClock(habitDefaultMinutes(_d.when))
                  : habitClock(_d.whenMinutes!),
              monoFigures: true,
              selected: _d.whenMinutes != null,
              onSelected: (_) => unawaited(_pickTime()),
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

/// Remind me: Off, at the time, or minutes before.
// NO-FRAME: the Remind me picker of Add habit (the V3.7f chip picker).
class _RemindPicker extends StatefulWidget {
  final HabitFormDraft draft;
  const _RemindPicker({required this.draft});

  @override
  State<_RemindPicker> createState() => _RemindPickerState();
}

class _RemindPickerState extends State<_RemindPicker> {
  late int? _m = widget.draft.reminderMinutes;

  @override
  Widget build(BuildContext context) => V3Sheet(
    title: 'Remind me',
    onDismiss: () => Navigator.of(context).pop(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: V3Space.sm,
          runSpacing: V3Space.sm,
          children: [
            for (final m in kHabitReminderChoices)
              V3Chip(
                key: V3TimePickerKeys.choice('remind_${m ?? 'off'}'),
                label: habitRemindLine(m, widget.draft.whenMinutes),
                monoFigures: true,
                selected: _m == m,
                onSelected: (_) => setState(() => _m = m),
              ),
          ],
        ),
        const SizedBox(height: V3Space.pageMargin),
        V3Button.primary(
          key: V3TimePickerKeys.done,
          label: 'Done',
          expand: true,
          onPressed: () => Navigator.of(context).pop((minutes: _m)),
        ),
      ],
    ),
  );
}
