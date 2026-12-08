import 'package:flutter/material.dart';

import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';

// The Who picker of Edit plan (`V3.7f`). Time, Repeats and Reminder moved to
// the one picker anatomy in V3.14h (`lib/v3/pickers/`); Who moves in V3.14i.

/// Keys shared by the pickers.
abstract final class V3TimePickerKeys {
  static const ValueKey<String> done = ValueKey<String>('v3_time_picker_done');
  static const ValueKey<String> sharedNote = ValueKey<String>(
    'v3_time_picker_shared_note',
  );
  static ValueKey<String> choice(String label) =>
      ValueKey<String>('v3_time_picker_choice_$label');
}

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

/// One choice out of a few chips.
// NO-FRAME: the Who picker of a plan (until V3.14i).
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
