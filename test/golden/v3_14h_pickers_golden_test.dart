// V3.14h: the six pickers on the one anatomy at 393 and 320 (Figma
// "Pickers (from the developer)" 692:45435; How long, Remind, Repeats and
// By when as change 63 drew them). Time also at 200% text.
import 'package:cove/v3/pickers/picker_maths.dart';
import 'package:cove/v3/pickers/v3_day_picker.dart';
import 'package:cove/v3/pickers/v3_row_pickers.dart';
import 'package:cove/v3/pickers/v3_time_picker.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

const _sizes = [Size(393, 852), Size(320, 568)];

/// A grey page that opens [open] once it is on screen.
class _Opener extends StatefulWidget {
  final void Function(BuildContext context) open;
  const _Opener(this.open);
  @override
  State<_Opener> createState() => _OpenerState();
}

class _OpenerState extends State<_Opener> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.open(context));
  }

  @override
  Widget build(BuildContext context) =>
      const Scaffold(backgroundColor: V3Colors.bg, body: SizedBox.expand());
}

const int _half7 = 19 * 60 + 30;

void main() {
  testWidgets('Time, landing on a clash', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_14h_picker_time',
      _Opener(
        (c) => showV3TimePicker(
          c,
          minutes: 19 * 60 + 15,
          busy: const [V3BusyBand(19 * 60, _half7, 'Call with Amma')],
        ),
      ),
      widths: _sizes,
      textScales: const [1.0, 2.0],
    );
  });

  testWidgets('Day of the month', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_14h_picker_day',
      _Opener(
        (c) => showV3DayOfMonthPicker(c, day: 12, today: DateTime(2026, 12, 8)),
      ),
      widths: _sizes,
      textScales: const [1.0],
    );
  });

  testWidgets('How long it takes', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_14h_picker_takes',
      _Opener((c) => showV3TakesPicker(c, minutes: 15, start: _half7)),
      widths: _sizes,
      textScales: const [1.0],
    );
  });

  testWidgets('Remind', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_14h_picker_remind',
      _Opener(
        (c) => showV3RemindPicker(
          c,
          minutes: 10,
          start: _half7,
          bothPhones: true,
        ),
      ),
      widths: _sizes,
      textScales: const [1.0],
    );
  });

  testWidgets('Repeats', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_14h_picker_repeats',
      _Opener(
        (c) => showV3RepeatsPicker(
          c,
          current: PickerRepeat.everyWeek,
          day: DateTime(2026, 10, 24),
        ),
      ),
      widths: _sizes,
      textScales: const [1.0],
    );
  });

  testWidgets('By when', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_14h_picker_by_when',
      _Opener(
        (c) => showV3ByWhenPicker(
          c,
          monthKey: '2027-06',
          left: 120000,
          today: DateTime(2026, 10, 21),
        ),
      ),
      widths: _sizes,
      textScales: const [1.0],
    );
  });
}
