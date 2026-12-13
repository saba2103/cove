import 'dart:async';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../add/v3_add_sheet_frame.dart';
import '../../add/v3_inline_mono_text.dart';
import '../../income/v3_income_pickers.dart' show V3IncomeUnderlineTextField;
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../asks/ask_data.dart' show nearestMoveFor;
import '../asks/ask_writer.dart';
import '../calendar/calendar_day_data.dart' show CalendarParsed;
import '../clashes.dart';
import '../free_together.dart';
import '../sheets/time_sheet_data.dart' show formatTimeReminder;
import '../../pickers/v3_choice_pickers.dart' show showV3MovePicker;
import '../../pickers/v3_row_pickers.dart';
import '../move_plan.dart' show movePlanOptions;
import '../time_picker_context.dart';
import '../sheets/time_sheet_widgets.dart';
import '../sheets/v3_plan_sheet.dart'
    show timeSheetNow, timeSheetPeople, showTimeSheetToast;
import '../time_format.dart';
import '../time_occurrences.dart';
import '../time_page_data.dart';
import '../time_page_providers.dart';
import 'add_plan_data.dart';
import 'add_plan_writer.dart';
import 'v3_own_clash_popup.dart';
import 'v3_pick_a_day_sheet.dart';
import '../../view/partner_words.dart';

/// The steps of Add plan.
enum V3AddPlanStep { what, when, clash }

/// Add a plan (`V3.7g`): step 1 "What's the plan?" (486:29787), step 2
/// "When?" for a once plan (486:29844) or one that repeats (486:30093), Pick a
/// day (486:29895) and the clash step (486:31241). A clash with only your own
/// plans opens Your own clash as a pop-up over When instead (692:42189,
/// V3.14a). Opened from the Add picker's Plan tile when the v3 shell is on.
class V3AddPlanFlow extends ConsumerStatefulWidget {
  static const ValueKey<String> flowKey = ValueKey<String>('v3_add_plan');
  static const ValueKey<String> nameKey = ValueKey<String>('v3_add_plan_name');
  static const ValueKey<String> bigDayKey = ValueKey<String>(
    'v3_add_plan_big_day',
  );
  static const ValueKey<String> nextKey = ValueKey<String>('v3_add_plan_next');
  static const ValueKey<String> anyDayKey = ValueKey<String>(
    'v3_add_plan_any_day',
  );
  static const ValueKey<String> timeKey = ValueKey<String>('v3_add_plan_time');
  static const ValueKey<String> remindKey = ValueKey<String>(
    'v3_add_plan_remind',
  );
  static const ValueKey<String> saveKey = ValueKey<String>('v3_add_plan_save');
  static const ValueKey<String> freeLabelKey = ValueKey<String>(
    'v3_add_plan_free_label',
  );
  static const ValueKey<String> weekLineKey = ValueKey<String>(
    'v3_add_plan_week_line',
  );
  static const ValueKey<String> noteKey = ValueKey<String>('v3_add_plan_note');
  static const ValueKey<String> moveKey = ValueKey<String>('v3_add_plan_move');
  static const ValueKey<String> anywayKey = ValueKey<String>(
    'v3_add_plan_anyway',
  );
  static const ValueKey<String> askKey = ValueKey<String>('v3_add_plan_ask');
  static const ValueKey<String> askFirstKey = ValueKey<String>(
    'v3_add_plan_ask_first',
  );
  static const ValueKey<String> askMoveKey = ValueKey<String>(
    'v3_add_plan_ask_move',
  );
  static ValueKey<String> whoKey(AddPlanWho w) =>
      ValueKey<String>('v3_add_plan_who_${w.name}');
  static ValueKey<String> repeatKey(AddPlanRepeat r) =>
      ValueKey<String>('v3_add_plan_repeat_${r.name}');
  static ValueKey<String> windowKey(int i) =>
      ValueKey<String>('v3_add_plan_window_$i');
  static ValueKey<String> altKey(int i) =>
      ValueKey<String>('v3_add_plan_alt_$i');

  /// The day the plan starts on (the Day page's selected day); null is today.
  final DateTime? initialDay;

  /// Where toasts go once the sheet has closed.
  final V3ToastHostState? toastHost;

  /// Closes the whole Add sheet (default: pop).
  final VoidCallback? onClose;

  /// Where the flow opens, with what step 1 holds (goldens and tests; the
  /// clash step runs the Save check first).
  final V3AddPlanStep initialStep;
  final String initialName;
  final AddPlanWho initialWho;
  final AddPlanRepeat initialRepeat;

  /// Ask Ancy first, on (goldens).
  final bool initialAskFirst;

  const V3AddPlanFlow({
    super.key,
    this.initialDay,
    this.toastHost,
    this.onClose,
    this.initialStep = V3AddPlanStep.what,
    this.initialName = '',
    this.initialWho = AddPlanWho.both,
    this.initialRepeat = AddPlanRepeat.once,
    this.initialAskFirst = false,
  });

  /// Opens the flow on its own.
  static Future<void> show(BuildContext context, {DateTime? day}) {
    final host = V3ToastHost.maybeOf(context);
    return V3Sheet.show<void>(
      context: context,
      barrierLabel: 'Dismiss sheet',
      builder: (_) => V3AddPlanFlow(initialDay: day, toastHost: host),
    );
  }

  @override
  ConsumerState<V3AddPlanFlow> createState() => _V3AddPlanFlowState();
}

class _V3AddPlanFlowState extends ConsumerState<V3AddPlanFlow> {
  final GlobalKey<V3ToastHostState> _toastKey = GlobalKey<V3ToastHostState>();
  final TextEditingController _name = TextEditingController();
  final FocusNode _nameFocus = FocusNode();

  late V3AddPlanStep _step = widget.initialStep == V3AddPlanStep.what
      ? V3AddPlanStep.what
      : V3AddPlanStep.when;
  late AddPlanWho _who = widget.initialWho;
  late AddPlanRepeat _repeat = widget.initialRepeat;
  late bool _opening = widget.initialStep != V3AddPlanStep.what;
  bool _bigDay = false;

  /// Ask Ancy first (change 54). Off by default: Save plan saves as before.
  late bool _askFirst = widget.initialAskFirst;
  int? _reminder = kAddPlanDefaultReminder;

  /// The chosen time; null until step 2 opens.
  AddPlanSlot? _slot;

  /// Which suggested window is picked; null when the time came from Pick a
  /// day or the Time row.
  int? _window = 0;
  late int _weeklyDay;

  ProposedPlanCheck? _check;
  int _alt = 0;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _weeklyDay = (widget.initialDay ?? clock.now()).weekday;
    _name.text = widget.initialName;
  }

  /// Opening on step 2 or the clash step: set the time, then run Save's check.
  /// Your own clash opens over When once the sheet is up.
  void _open(CalendarParsed parsed) {
    _opening = false;
    _initSlot();
    if (widget.initialStep != V3AddPlanStep.clash) return;
    final check = _checkNow(parsed);
    if (!check.hasClash) return;
    if (_isOwnClash(check)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_askOwnClash(check));
      });
      return;
    }
    _check = check;
    _step = V3AddPlanStep.clash;
  }

  /// Only you are busy: the clash is with your own plans.
  bool _isOwnClash(ProposedPlanCheck check) {
    final viewer = ref.read(v3TimePeopleProvider).viewerId;
    return check.busyPeople.length == 1 && check.busyPeople.contains(viewer);
  }

  /// Your own clash (692:42189): Keep both saves; Move one opens Move it to
  /// for the new plan; the dim or back stays on When.
  Future<void> _askOwnClash(ProposedPlanCheck check) async {
    final people = ref.read(v3TimePeopleProvider);
    final o = check.clashesWith.first;
    final name = _name.text.trim();
    final theirOwner = timeOwnerOf(o.owner, people);
    final choice = await V3OwnClashPopup.show(
      context,
      title: ownClashTitle(o),
      line: ownClashLine(o, name),
      theirs: OwnClashPlan(
        title: o.title,
        startMinute: o.startMinute,
        people: timeSheetPeople(ref, theirOwner),
        both: theirOwner == V3TimeOwner.both,
      ),
      mine: OwnClashPlan(
        title: name,
        startMinute: _slot!.startMinute,
        people: timeSheetPeople(
          ref,
          timeOwnerOf(addPlanOwner(_who, people), people),
        ),
        both: _who == AddPlanWho.both,
      ),
    );
    if (choice == null || !mounted) return;
    if (choice) {
      await _write(_draft());
    } else {
      await _moveOne();
    }
  }

  // NO-FRAME: Move one moves the new plan, never the one already saved.
  /// Move one (change 52, 692:46070): the Move picker for the new plan, with
  /// each way's time and who is free. A way picked moves the plan there and
  /// saves it (Save's check runs again); Pick a day and time opens Pick a
  /// day; closing it stays on When.
  Future<void> _moveOne() async {
    final c = _ctx();
    final parsed = c.parsed;
    final s = _slot!;
    final name = _name.text.trim();
    final options = movePlanOptions(
      planId: '',
      owner: addPlanOwner(_who, c.people),
      day: s.day,
      start: s.startMinute,
      length: s.lengthMinutes,
      plans: parsed?.plans ?? const [],
      routines: parsed?.routines ?? const [],
      people: c.people,
      now: c.now.instant,
      zone: c.now.zone,
    );
    final pick = await showV3MovePicker(
      context,
      name: name,
      day: s.day,
      start: s.startMinute,
      options: options,
    );
    if (pick == null || !mounted) return;
    final o = pick.option;
    if (o == null) {
      await _pickDay();
      return;
    }
    setState(() {
      _slot = AddPlanSlot(
        day: o.day,
        startMinute: o.start,
        endMinute: o.start + s.lengthMinutes,
      );
      _window = null;
    });
    await _save();
  }

  /// Save's check (V3.7b): what the plan overlaps and the windows nearby.
  ProposedPlanCheck _checkNow(CalendarParsed parsed) {
    final c = _ctx();
    return checkProposedPlan(
      proposal: addPlanProposal(_draft(), c.people),
      plans: parsed.plans,
      routines: parsed.routines,
      household: addPlanHousehold(c.people),
      now: c.now.instant,
      zone: c.now.zone,
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  bool get _dirty => _name.text.trim().isNotEmpty;

  void _close() {
    if (widget.onClose != null) {
      widget.onClose!();
    } else {
      Navigator.of(context).pop();
    }
  }

  ({
    CalendarParsed? parsed,
    V3TimePeople people,
    ({DateTime instant, CoveTimeZone zone}) now,
  })
  _ctx() => (
    parsed: switch (ref.read(v3TimeSourcesProvider).value) {
      final s? => CalendarParsed(s),
      null => null,
    },
    people: ref.read(v3TimePeopleProvider),
    now: timeSheetNow(ref),
  );

  List<FreeWindow> _suggestions(
    CalendarParsed? parsed,
    V3TimePeople people,
    ({DateTime instant, CoveTimeZone zone}) now,
  ) => parsed == null
      ? const <FreeWindow>[]
      : addPlanSuggestions(
          now: now.instant,
          plans: parsed.plans,
          routines: parsed.routines,
          members: addPlanMembers(_who, people),
          zone: now.zone,
        );

  /// The time step 2 starts with: the Day page's day (its first window, or
  /// 7 to 9 PM), else the first suggested window.
  void _initSlot() {
    final c = _ctx();
    final today = civilDate(c.now.zone.toWall(c.now.instant));
    final windows = _suggestions(c.parsed, c.people, c.now);
    final day = widget.initialDay == null
        ? null
        : civilDate(widget.initialDay!);
    if (day != null && day != today) {
      final i = windows.indexWhere((w) => civilDate(w.day!) == day);
      if (i >= 0) {
        _window = i;
        _slot = AddPlanSlot.ofWindow(windows[i]);
      } else {
        _window = null;
        _slot = AddPlanSlot(
          day: day,
          startMinute: kAddPlanDefaultStart,
          endMinute: kAddPlanDefaultStart + kAddPlanDefaultMinutes,
        );
      }
      return;
    }
    if (windows.isNotEmpty) {
      _window = 0;
      _slot = AddPlanSlot.ofWindow(windows.first);
    } else {
      _window = null;
      _slot = AddPlanSlot(
        day: today,
        startMinute: kAddPlanDefaultStart,
        endMinute: kAddPlanDefaultStart + kAddPlanDefaultMinutes,
      );
    }
  }

  void _next() {
    if (_name.text.trim().isEmpty) {
      showTimeSheetToast(_toastKey.currentState, 'Name the plan first');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      if (_slot == null || _window != null) _initSlot();
      _step = V3AddPlanStep.when;
    });
  }

  void _back() {
    setState(
      () => _step = _step == V3AddPlanStep.clash
          ? V3AddPlanStep.when
          : V3AddPlanStep.what,
    );
  }

  Future<void> _pickDay() async {
    final picked = await V3PickADaySheet.show(
      context,
      initial: _slot!,
      who: _who,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _slot = picked;
      _window = null;
    });
  }

  Future<void> _pickTime() async {
    final s = _slot!;
    final picked = await pickTimeFor(
      context,
      ref,
      minutes: s.startMinute,
      day: s.day,
      kind: TimePickerKind.plan,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _slot = s.copyWith(
        startMinute: picked,
        endMinute: picked + s.lengthMinutes.clamp(kAddPlanStep, kMinutesPerDay),
      );
      _window = null;
    });
  }

  Future<void> _pickReminder() async {
    final picked = await showV3RemindPicker(
      context,
      label: 'Remind me',
      minutes: _reminder,
      start: _slot!.startMinute,
      bothPhones: _who == AddPlanWho.both,
    );
    if (picked == null || !mounted) return;
    setState(() => _reminder = picked.minutes);
  }

  AddPlanDraft _draft([AddPlanSlot? slot]) => AddPlanDraft(
    name: _name.text,
    who: _who,
    repeat: _repeat,
    bigDay: _bigDay,
    slot: slot ?? _slot!,
    weeklyDay: _weeklyDay,
    reminderMinutes: _reminder,
  );

  Future<void> _save() async {
    if (_saving || !_slot!.isValid) return;
    if (_repeat == AddPlanRepeat.once) {
      final parsed = _ctx().parsed;
      if (parsed != null) {
        final check = _checkNow(parsed);
        if (check.hasClash && _isOwnClash(check)) {
          await _askOwnClash(check);
          return;
        }
        if (check.hasClash) {
          setState(() {
            _check = check;
            _alt = 0;
            _step = V3AddPlanStep.clash;
          });
          return;
        }
      }
    }
    await _write(_draft());
  }

  /// Whether "Ask Ancy" sits next to Save plan: a plan for both of you.
  bool _canAsk(V3TimePeople people) =>
      _who == AddPlanWho.both && people.partnerId != null;

  /// The partner's own plan the new plan clashes with, if any.
  TimeOccurrence? _theirClash(V3TimePeople people) {
    final check = _check;
    if (check == null || !_canAsk(people)) return null;
    for (final o in check.clashesWith) {
      if (o.owner == people.partnerId) return o;
    }
    return null;
  }

  /// Ask Ancy first (change 54, 692:42114): a switch above the button on a
  /// plan for both. On, the button reads Ask Ancy and the plan waits for
  /// Ancy; off, Save plan saves it for both as before.
  Widget _saveButtons(V3TimePeople people, AddPlanSlot s) {
    final ready = s.isValid && !_saving;
    if (!_canAsk(people)) {
      return V3Button.primary(
        key: V3AddPlanFlow.saveKey,
        label: 'Save plan',
        expand: true,
        onPressed: ready ? () => unawaited(_save()) : null,
      );
    }
    final name = people.partnerName ?? 'your partner';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _AskFirstRow(
          name: name,
          on: _askFirst,
          onChanged: () => setState(() => _askFirst = !_askFirst),
        ),
        const SizedBox(height: V3Space.md),
        if (_askFirst)
          V3Button.primary(
            key: V3AddPlanFlow.askKey,
            label: 'Ask $name',
            expand: true,
            onPressed: ready
                ? () => unawaited(_write(_draft(), askJoin: true))
                : null,
          )
        else
          V3Button.primary(
            key: V3AddPlanFlow.saveKey,
            label: 'Save plan',
            expand: true,
            onPressed: ready ? () => unawaited(_save()) : null,
          ),
      ],
    );
  }

  Future<void> _write(
    AddPlanDraft draft, {
    bool askJoin = false,
    TimeOccurrence? askMove,
  }) async {
    setState(() => _saving = true);
    final writer = ref.read(v3AddPlanWriterProvider);
    final c = _ctx();
    final host = widget.toastHost;
    try {
      var row = addPlanRow(
        draft: draft,
        id: writer.newId(),
        homeId: writer.homeId(),
        people: c.people,
        zone: c.now.zone,
        createdAt: clock.now().toUtc(),
      );
      final partnerId = c.people.partnerId;
      final partner = c.people.partnerName ?? 'your partner';
      // Asked, not added: the plan is yours until Ancy says yes.
      if (askJoin) row = row.copyWith(owner: Value(c.people.viewerId));
      final owner = timeOwnerOf(row.owner ?? kOwnerBoth, c.people);
      await writer.addPlan(
        row,
        remindHere: owner == V3TimeOwner.both || owner == V3TimeOwner.viewer,
        startWallMinute: draft.slot.startMinute,
      );
      final asks = ref.read(v3AskWriterProvider);
      var toast = '${row.title} is on the calendar';
      if (askJoin && partnerId != null) {
        await asks.askToJoin(plan: row, toMember: partnerId);
        toast = 'Asked $partner';
      } else if (askMove != null && partnerId != null && c.parsed != null) {
        // "Ask Ancy" in the clash step: ask her to move hers, to the nearest
        // window that also clears the plan just added.
        final parsed = c.parsed!..plans.add(PlanInput.fromRow(row));
        final move = nearestMoveFor(
          plan: askMove,
          owner: partnerId,
          parsed: parsed,
          people: c.people,
          now: c.now.instant,
          zone: c.now.zone,
        );
        if (move != null) {
          await asks.askToMove(
            planId: askMove.sourceId,
            title: askMove.title,
            fromMember: c.people.viewerId,
            toMember: partnerId,
            start: move.start,
            end: move.end,
          );
          toast = 'Asked $partner to move ${askMove.title}';
        }
      }
      if (!mounted) return;
      _close();
      showTimeSheetToast(host, toast);
    } catch (_) {
      if (mounted) setState(() => _saving = false);
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    final sources = ref.watch(v3TimeSourcesProvider).value;
    final people = ref.watch(v3TimePeopleProvider);
    final now = timeSheetNow(ref);
    final parsed = sources == null ? null : CalendarParsed(sources);
    if (_opening) {
      if (parsed == null) return const SizedBox.shrink();
      _open(parsed);
    }

    final body = switch (_step) {
      V3AddPlanStep.what => _what(people),
      V3AddPlanStep.when when _repeat == AddPlanRepeat.once => _whenOnce(
        people,
        _suggestions(parsed, people, now),
      ),
      V3AddPlanStep.when => _whenRepeats(people),
      V3AddPlanStep.clash => _clash(people),
    };

    final frame = V3AddSheetFrame(
      key: V3AddPlanFlow.flowKey,
      headerTitle: 'New plan',
      stepLabel: _step == V3AddPlanStep.what ? '1/2' : '2/2',
      stepAtEnd: true,
      hasUnsavedInput: _dirty,
      onBack: _step == V3AddPlanStep.what ? null : _back,
      onTryStepBack: () {
        if (_step == V3AddPlanStep.what) return false;
        _back();
        return true;
      },
      onCloseConfirmed: _close,
      child: body,
    );
    return V3ToastHost(
      key: _toastKey,
      aboveNavBar: false,
      child: Align(alignment: Alignment.bottomCenter, child: frame),
    );
  }

  // ---------------------------------------------------------------------------
  // Step 1
  // ---------------------------------------------------------------------------

  Widget _what(V3TimePeople people) {
    final whoChoices = [
      if (people.partnerId != null) AddPlanWho.both,
      AddPlanWho.you,
      if (people.partnerId != null) AddPlanWho.partner,
    ];
    if (!whoChoices.contains(_who)) _who = AddPlanWho.you;
    String whoLabel(AddPlanWho w) => switch (w) {
      AddPlanWho.both => 'Both of you',
      AddPlanWho.you => 'You',
      AddPlanWho.partner => people.partnerName ?? kYourPartner,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const V3TimeSheetTitle("What's the plan?"),
        const SizedBox(height: V3Space.md),
        V3IncomeUnderlineTextField(
          fieldKey: V3AddPlanFlow.nameKey,
          capsLabel: 'NAME',
          semanticLabel: 'Name',
          hintText: '',
          controller: _name,
          focusNode: _nameFocus,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: V3Space.md),
        _Caps('Who'),
        const SizedBox(height: V3Space.sm),
        Wrap(
          spacing: V3Space.sm,
          runSpacing: V3Space.sm,
          children: [
            for (final w in whoChoices)
              V3Chip(
                key: V3AddPlanFlow.whoKey(w),
                label: whoLabel(w),
                selected: _who == w,
                onSelected: (_) => setState(() => _who = w),
              ),
          ],
        ),
        const SizedBox(height: V3Space.md),
        _Caps('Repeats'),
        const SizedBox(height: V3Space.sm),
        Wrap(
          spacing: V3Space.sm,
          runSpacing: V3Space.sm,
          children: [
            for (final r in AddPlanRepeat.values)
              V3Chip(
                key: V3AddPlanFlow.repeatKey(r),
                label: r.label,
                selected: _repeat == r,
                onSelected: (_) => setState(() => _repeat = r),
              ),
          ],
        ),
        const SizedBox(height: V3Space.gridGap),
        _BigDayRow(
          on: _bigDay,
          onChanged: () => setState(() => _bigDay = !_bigDay),
        ),
        const SizedBox(height: V3Space.cardPadding),
        Text(
          'Repeats show as a routine. Big days stand out on your month.',
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.lg),
        V3Button.primary(
          key: V3AddPlanFlow.nextKey,
          label: 'Next',
          expand: true,
          onPressed: _next,
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Step 2
  // ---------------------------------------------------------------------------

  Widget _head(V3TimePeople people) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const V3TimeSheetTitle('When?'),
      Text(
        addPlanSubtitle(_name.text.trim(), _who, _repeat, people),
        style: V3Text.secondary.copyWith(color: V3Colors.graphite),
      ),
      const SizedBox(height: V3Space.md),
    ],
  );

  Widget? _note(V3TimePeople people) {
    if (!_slot!.isValid) {
      return Text(
        kAddPlanRefusedLine,
        key: V3AddPlanFlow.noteKey,
        style: V3Text.secondary.copyWith(color: V3Colors.burnt),
      );
    }
    if (_who == AddPlanWho.partner && people.partnerName != null) {
      // NO-FRAME: the line for a plan for Ancy alone.
      return Text(
        '${people.partnerName} will see it.',
        key: V3AddPlanFlow.noteKey,
        style: V3Text.secondary.copyWith(color: V3Colors.graphite),
      );
    }
    return null;
  }

  Widget _whenOnce(V3TimePeople people, List<FreeWindow> windows) {
    final s = _slot!;
    final note = _note(people);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _head(people),
        if (windows.isNotEmpty) ...[
          _FreeLabel(
            addPlanFreeLabel(_who, people),
            key: V3AddPlanFlow.freeLabelKey,
          ),
          for (var i = 0; i < windows.length; i++)
            _RadioRow(
              key: V3AddPlanFlow.windowKey(i),
              text: windows[i].label,
              on: _window == i,
              rule: i == 0 ? V3Colors.ink : V3Colors.line,
              onTap: () => setState(() {
                _window = i;
                _slot = AddPlanSlot.ofWindow(windows[i]);
              }),
            ),
        ],
        _RadioRow(
          key: V3AddPlanFlow.anyDayKey,
          // NO-FRAME: the row once a day is picked shows that day and time.
          text: _window == null
              ? '${formatDayShort(s.day)} · '
                    '${addPlanTimeLabel(s.startMinute, s.endMinute)}'
              : 'Any day, any time',
          on: _window == null,
          chevron: true,
          rule: windows.isEmpty ? V3Colors.ink : V3Colors.line,
          onTap: () => unawaited(_pickDay()),
        ),
        AddPlanRow(
          key: V3AddPlanFlow.timeKey,
          label: 'Time',
          value: addPlanTimeLabel(s.startMinute, s.endMinute),
          firstRule: true,
          onTap: () => unawaited(_pickTime()),
        ),
        AddPlanRow(
          key: V3AddPlanFlow.remindKey,
          label: 'Remind me',
          value: formatTimeReminder(_reminder, start: _slot!.startMinute),
          onTap: () => unawaited(_pickReminder()),
        ),
        if (note != null) ...[const SizedBox(height: V3Space.sm), note],
        const SizedBox(height: V3Space.pageMargin),
        _saveButtons(people, s),
      ],
    );
  }

  Widget _whenRepeats(V3TimePeople people) {
    final s = _slot!;
    final days = addPlanDays(_repeat, _weeklyDay);
    final note = _note(people);
    final circles = V3DayCircles(
      on: days,
      ringed: true,
      onToggle: _repeat == AddPlanRepeat.weekly
          ? (d) => setState(() => _weeklyDay = d)
          : null,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _head(people),
        Container(
          padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
          decoration: const BoxDecoration(
            border: Border(
              top: BorderSide(color: V3Colors.ink, width: V3Size.hairline),
            ),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: V3Space.sm,
            children: [
              Text(
                'On',
                style: V3Text.cardTitle.copyWith(
                  fontWeight: FontWeight.w500,
                  color: V3Colors.ink,
                ),
              ),
              if (_repeat == AddPlanRepeat.weekly)
                circles
              else
                Semantics(
                  label: _repeat == AddPlanRepeat.weekdays
                      ? 'Monday to Friday'
                      : 'Every day',
                  excludeSemantics: true,
                  child: circles,
                ),
            ],
          ),
        ),
        AddPlanRow(
          key: V3AddPlanFlow.timeKey,
          label: 'Time',
          value: addPlanTimeLabel(s.startMinute, s.endMinute),
          onTap: () => unawaited(_pickTime()),
        ),
        AddPlanRow(
          key: V3AddPlanFlow.remindKey,
          label: 'Remind me',
          value: formatTimeReminder(_reminder, start: _slot!.startMinute),
          onTap: () => unawaited(_pickReminder()),
        ),
        const SizedBox(height: V3Space.cardPadding),
        if (s.isValid)
          V3TimeSheetMeta(
            addPlanWeekLine(_repeat, _weeklyDay, s.lengthMinutes),
            key: V3AddPlanFlow.weekLineKey,
          ),
        if (note != null) ...[const SizedBox(height: V3Space.sm), note],
        const SizedBox(height: V3Space.pageMargin),
        _saveButtons(people, s),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Clash
  // ---------------------------------------------------------------------------

  Widget _clash(V3TimePeople people) {
    final check = _check!;
    final alts = check.nearestFree;
    final picked = alts.isEmpty ? null : alts[_alt.clamp(0, alts.length - 1)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        V3TimeSheetTitle(addPlanBusyTitle(check.busyPeople, people)),
        V3TimeSheetMeta(addPlanOverlapLine(check.clashesWith.first)),
        const SizedBox(height: V3Space.md),
        if (alts.isNotEmpty) ...[
          _FreeLabel(addPlanFreeLabel(_who, people)),
          for (var i = 0; i < alts.length; i++)
            _RadioRow(
              key: V3AddPlanFlow.altKey(i),
              text: alts[i].label,
              on: _alt == i,
              rule: V3Colors.line,
              onTap: () => setState(() => _alt = i),
            ),
          const SizedBox(height: V3Space.lg),
          V3Button.primary(
            key: V3AddPlanFlow.moveKey,
            label: addPlanMoveLabel(picked!, _slot!.day),
            monoFigures: true,
            expand: true,
            onPressed: _saving
                ? null
                : () => unawaited(
                    _write(
                      _draft(
                        AddPlanSlot.ofWindow(
                          picked,
                          length: _slot!.lengthMinutes,
                        ),
                      ),
                    ),
                  ),
          ),
        ],
        if (_theirClash(people) case final theirs?) ...[
          const SizedBox(height: V3Space.sm),
          V3Button.secondary(
            key: V3AddPlanFlow.askMoveKey,
            label: 'Ask ${people.partnerName ?? 'your partner'}',
            outlined: true,
            expand: true,
            onPressed: _saving
                ? null
                : () => unawaited(_write(_draft(), askMove: theirs)),
          ),
        ],
        const SizedBox(height: V3Space.xs),
        V3Button.quiet(
          key: V3AddPlanFlow.anywayKey,
          label: 'Add it anyway',
          expand: true,
          foregroundColor: V3Colors.ink,
          onPressed: _saving ? null : () => unawaited(_write(_draft())),
        ),
      ],
    );
  }
}

class _Caps extends StatelessWidget {
  final String text;
  const _Caps(this.text);

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
  );
}

/// The green free mark and `YOU'RE BOTH FREE`.
class _FreeLabel extends StatelessWidget {
  final String text;
  const _FreeLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: V3Space.xs),
    child: Semantics(
      header: true,
      label: text,
      excludeSemantics: true,
      child: Row(
        children: [
          V3Icons.of(
            V3IconKey.free,
            size: V3Size.chevron,
            excludeFromSemantics: true,
          ),
          const SizedBox(width: V3Space.navPadding),
          Flexible(
            child: Text(
              text.toUpperCase(),
              style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
            ),
          ),
        ],
      ),
    ),
  );
}

/// A free window with its radio on the right.
class _RadioRow extends StatelessWidget {
  final String text;
  final bool on;
  final Color rule;
  final VoidCallback onTap;

  /// A chevron instead of the radio ("Any day, any time").
  final bool chevron;

  const _RadioRow({
    super.key,
    required this.text,
    required this.on,
    required this.rule,
    required this.onTap,
    this.chevron = false,
  });

  @override
  Widget build(BuildContext context) {
    final prose = V3Text.cardTitle.copyWith(
      fontWeight: on ? FontWeight.w600 : FontWeight.w500,
      color: V3Colors.ink,
    );
    final radio = Container(
      width: V3Size.navIcon,
      height: V3Size.navIcon,
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        shape: CircleBorder(
          side: BorderSide(
            color: on ? V3Colors.ink : V3Colors.midMark,
            width: V3Size.iconStroke,
          ),
        ),
      ),
      child: on
          ? Container(
              width: V3Space.gridGap,
              height: V3Space.gridGap,
              decoration: const BoxDecoration(
                color: V3Colors.ink,
                shape: BoxShape.circle,
              ),
            )
          : null,
    );
    return Semantics(
      inMutuallyExclusiveGroup: !chevron,
      checked: chevron ? null : on,
      selected: chevron ? on : null,
      button: true,
      label: text,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        excludeFromSemantics: true,
        child: Container(
          constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
          padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: rule, width: V3Size.hairline),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: V3InlineMonoText(
                  text: text,
                  proseStyle: prose,
                  monoStyle: V3Text.monoAmount.copyWith(color: V3Colors.ink),
                ),
              ),
              const SizedBox(width: V3Space.sheetTopPadding),
              if (chevron)
                V3Icons.of(
                  V3IconKey.chevronRight,
                  size: V3Size.addHeaderChevron,
                  color: V3Colors.midMark,
                  excludeFromSemantics: true,
                )
              else
                radio,
            ],
          ),
        ),
      ),
    );
  }
}

/// "Big day" with its switch.
/// `Ask Ancy first` with its line and the switch (692:42114; prototype
/// `askFirst`). The off line is the prototype's.
class _AskFirstRow extends StatelessWidget {
  final String name;
  final bool on;
  final VoidCallback onChanged;
  const _AskFirstRow({
    required this.name,
    required this.on,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final title = 'Ask $name first';
    final line = on
        ? 'It shows as Waiting for $name till $name says yes.'
        // NO-FRAME: the line with Ask first off (prototype `addPlan2`).
        : 'Off: it goes on both calendars now.';
    return Semantics(
      key: V3AddPlanFlow.askFirstKey,
      toggled: on,
      button: true,
      label: '$title. $line',
      excludeSemantics: true,
      child: InkWell(
        onTap: onChanged,
        excludeFromSemantics: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: V3Space.sm),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: V3Text.cardTitle.copyWith(
                          fontWeight: FontWeight.w500,
                          color: V3Colors.ink,
                        ),
                      ),
                      const SizedBox(height: V3Space.xxs),
                      Text(
                        line,
                        style: V3Text.small.copyWith(color: V3Colors.graphite),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: V3Space.gridGap),
                V3TimeSwitch(on: on),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BigDayRow extends StatelessWidget {
  final bool on;
  final VoidCallback onChanged;
  const _BigDayRow({required this.on, required this.onChanged});

  @override
  Widget build(BuildContext context) => Semantics(
    key: V3AddPlanFlow.bigDayKey,
    toggled: on,
    button: true,
    label: 'Big day',
    excludeSemantics: true,
    child: InkWell(
      onTap: onChanged,
      excludeFromSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: V3Colors.line, width: V3Size.hairline),
            bottom: BorderSide(color: V3Colors.line, width: V3Size.hairline),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Big day',
                style: V3Text.cardTitle.copyWith(
                  fontWeight: FontWeight.w500,
                  color: V3Colors.ink,
                ),
              ),
            ),
            V3TimeSwitch(on: on),
          ],
        ),
      ),
    ),
  );
}
