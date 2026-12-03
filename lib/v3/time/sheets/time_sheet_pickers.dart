import 'package:flutter/material.dart';

import '../../add/v3_inline_mono_text.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../time_format.dart';
import 'time_sheet_data.dart';
import 'time_sheet_widgets.dart';

// The small pickers each row of the plan and routine sheets opens (`V3.7f`).
// None has a frame; each is the V3.2c sheet with chips or steppers and Done.

/// Keys shared by the pickers.
abstract final class V3TimePickerKeys {
  static const ValueKey<String> done = ValueKey<String>('v3_time_picker_done');
  static const ValueKey<String> sharedNote = ValueKey<String>(
    'v3_time_picker_shared_note',
  );
  static ValueKey<String> earlier(String which) =>
      ValueKey<String>('v3_time_picker_${which}_earlier');
  static ValueKey<String> later(String which) =>
      ValueKey<String>('v3_time_picker_${which}_later');
  static ValueKey<String> choice(String label) =>
      ValueKey<String>('v3_time_picker_choice_$label');
}

/// Steps of the time steppers.
const int kTimePickerStep = 15;

/// The frame of every picker: title, content, the shared-change line and Done.
class _PickerFrame extends StatelessWidget {
  final String title;
  final Widget child;
  final String? sharedNote;
  final VoidCallback onDone;

  const _PickerFrame({
    required this.title,
    required this.child,
    required this.sharedNote,
    required this.onDone,
  });

  @override
  Widget build(BuildContext context) => V3Sheet(
    title: title,
    onDismiss: () => Navigator.of(context).pop(),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        child,
        const SizedBox(height: V3Space.pageMargin),
        if (sharedNote != null) ...[
          Text(
            sharedNote!,
            key: V3TimePickerKeys.sharedNote,
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.gridGap),
        ],
        V3Button.primary(
          key: V3TimePickerKeys.done,
          label: 'Done',
          expand: true,
          onPressed: onDone,
        ),
      ],
    ),
  );
}

Future<T?> _show<T>(BuildContext context, WidgetBuilder builder) =>
    V3Sheet.show<T>(
      context: context,
      barrierLabel: 'Dismiss picker',
      builder: builder,
    );

/// Time: a start and an end, in 15-minute steps. With [move] only the start
/// moves and the length stays ("Move it").
// NO-FRAME: the time picker and the "Move it" picker (also Add plan's Time
// row since V3.7g; the one picker for every Time sheet).
Future<(int, int)?> showTimeRangePicker(
  BuildContext context, {
  required int start,
  required int end,
  bool move = false,
  String? sharedNote,
}) => _show<(int, int)>(
  context,
  (ctx) => _TimeRangePicker(
    start: start,
    end: end,
    move: move,
    sharedNote: sharedNote,
  ),
);

class _TimeRangePicker extends StatefulWidget {
  final int start;
  final int end;
  final bool move;
  final String? sharedNote;
  const _TimeRangePicker({
    required this.start,
    required this.end,
    required this.move,
    required this.sharedNote,
  });

  @override
  State<_TimeRangePicker> createState() => _TimeRangePickerState();
}

class _TimeRangePickerState extends State<_TimeRangePicker> {
  late int _start = widget.start;
  late int _end = widget.end;

  int get _length => widget.end - widget.start;

  void _shiftStart(int by) => setState(() {
    final next = (_start + by).clamp(0, kMinutesPerDayMinusStep);
    if (widget.move) {
      _start = next;
      _end = next + _length;
    } else if (next < _end) {
      _start = next;
    }
  });

  void _shiftEnd(int by) => setState(() {
    final next = (_end + by).clamp(kTimePickerStep, 24 * 60);
    if (next > _start) _end = next;
  });

  Widget _stepper(String which, String label, int value, ValueChanged<int> by) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: V3Text.cardTitle.copyWith(
              fontWeight: FontWeight.w500,
              color: V3Colors.ink,
            ),
          ),
        ),
        V3Button.secondary(
          key: V3TimePickerKeys.earlier(which),
          label: '−',
          size: V3ButtonSize.small,
          semanticLabel: '$label earlier',
          onPressed: () => by(-kTimePickerStep),
        ),
        SizedBox(
          width: V3Size.iconPlate * 2.5,
          child: Text(
            formatClockFull(value),
            textAlign: TextAlign.center,
            style: V3Text.monoAmount.copyWith(color: V3Colors.ink),
          ),
        ),
        V3Button.secondary(
          key: V3TimePickerKeys.later(which),
          label: '+',
          size: V3ButtonSize.small,
          semanticLabel: '$label later',
          onPressed: () => by(kTimePickerStep),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => _PickerFrame(
    title: widget.move ? 'Move it' : 'Time',
    sharedNote: widget.sharedNote,
    onDone: () => Navigator.of(context).pop((_start, _end)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _stepper('start', 'Starts', _start, _shiftStart),
        if (!widget.move) ...[
          const SizedBox(height: V3Space.sm),
          _stepper('end', 'Ends', _end, _shiftEnd),
        ],
        const SizedBox(height: V3Space.gridGap),
        V3InlineMonoText(
          text: formatClockRangeFull(_start, _end),
          proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoRow.copyWith(color: V3Colors.graphite),
        ),
      ],
    ),
  );
}

const int kMinutesPerDayMinusStep = 24 * 60 - kTimePickerStep;

/// One choice out of a few chips.
// NO-FRAME: the Repeats, Who and Reminder pickers of a plan or routine.
Future<T?> showChoicePicker<T>(
  BuildContext context, {
  required String title,
  required List<(T, String)> choices,
  required T selected,
  String? sharedNote,
}) => _show<_Picked<T>>(
  context,
  (ctx) => _ChoicePicker<T>(
    title: title,
    choices: choices,
    selected: selected,
    sharedNote: sharedNote,
  ),
).then((p) => p?.value);

/// Wraps a picked value so a picked null ("None") differs from closing.
class _Picked<T> {
  final T value;
  const _Picked(this.value);
}

/// The reminder picker; returns a record so "None" differs from closing.
Future<({int? minutes})?> showReminderPicker(
  BuildContext context, {
  required int? selected,
  required String title,
  String? sharedNote,
}) => _show<_Picked<int?>>(
  context,
  (ctx) => _ChoicePicker<int?>(
    title: title,
    choices: [for (final m in kTimeReminderChoices) (m, formatTimeReminder(m))],
    selected: selected,
    sharedNote: sharedNote,
  ),
).then((p) => p == null ? null : (minutes: p.value));

class _ChoicePicker<T> extends StatefulWidget {
  final String title;
  final List<(T, String)> choices;
  final T selected;
  final String? sharedNote;
  const _ChoicePicker({
    required this.title,
    required this.choices,
    required this.selected,
    required this.sharedNote,
  });

  @override
  State<_ChoicePicker<T>> createState() => _ChoicePickerState<T>();
}

class _ChoicePickerState<T> extends State<_ChoicePicker<T>> {
  late T _value = widget.selected;

  @override
  Widget build(BuildContext context) => _PickerFrame(
    title: widget.title,
    sharedNote: widget.sharedNote,
    onDone: () => Navigator.of(context).pop(_Picked<T>(_value)),
    child: Wrap(
      spacing: V3Space.sm,
      runSpacing: 0,
      children: [
        for (final (v, label) in widget.choices)
          V3Chip(
            key: V3TimePickerKeys.choice(label),
            label: label,
            monoFigures: true,
            selected: v == _value,
            onSelected: (_) => setState(() => _value = v),
          ),
      ],
    ),
  );
}

/// The weekdays a routine runs.
// NO-FRAME: the routine's Repeats picker (the day circles, tappable).
Future<List<int>?> showDaysPicker(
  BuildContext context, {
  required List<int> days,
  String? sharedNote,
}) => _show<List<int>>(
  context,
  (ctx) => _DaysPicker(days: days, sharedNote: sharedNote),
);

class _DaysPicker extends StatefulWidget {
  final List<int> days;
  final String? sharedNote;
  const _DaysPicker({required this.days, required this.sharedNote});

  @override
  State<_DaysPicker> createState() => _DaysPickerState();
}

class _DaysPickerState extends State<_DaysPicker> {
  late final Set<int> _on = {...widget.days};

  @override
  Widget build(BuildContext context) => _PickerFrame(
    title: 'Repeats',
    sharedNote: widget.sharedNote,
    onDone: _on.isEmpty
        ? () {}
        : () => Navigator.of(context).pop([..._on]..sort()),
    child: V3DayCircles(
      on: [..._on],
      onToggle: (d) =>
          setState(() => _on.contains(d) ? _on.remove(d) : _on.add(d)),
    ),
  );
}
