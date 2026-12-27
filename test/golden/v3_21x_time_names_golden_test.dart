// V3.21x: the Time picker's event names (PROPOSED 2, NO-FRAME): one event,
// two back to back, two that overlap, three within two hours; each with the
// marker on a band and off it, at 393 and 320.
import 'package:cove/v3/pickers/picker_maths.dart';
import 'package:cove/v3/pickers/v3_time_picker.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

const _sizes = [Size(393, 852), Size(320, 568)];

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

int _t(int h, [int m = 0]) => h * 60 + m;

final _cases = <String, (List<V3BusyBand>, int on, int off)>{
  'one': (
    [V3BusyBand(_t(15), _t(16), 'Dentist')],
    _t(15, 30),
    _t(14),
  ),
  'back_to_back': (
    [
      V3BusyBand(_t(15), _t(16), 'Dentist'),
      V3BusyBand(_t(16), _t(17), 'Gym with Meera'),
    ],
    _t(15, 15),
    _t(14),
  ),
  'overlap': (
    [
      V3BusyBand(_t(15), _t(16), 'Dentist'),
      V3BusyBand(_t(15, 30), _t(16, 30), 'Call with Amma'),
    ],
    _t(15, 45),
    _t(14),
  ),
  'three': (
    [
      V3BusyBand(_t(15), _t(15, 30), 'Dentist'),
      V3BusyBand(_t(15, 30), _t(16, 15), 'Gym'),
      V3BusyBand(_t(16), _t(17), 'Call with Amma'),
    ],
    _t(16),
    _t(14),
  ),
};

void main() {
  for (final e in _cases.entries) {
    final (busy, on, off) = e.value;
    for (final (tag, m) in [('on', on), ('off', off)]) {
      testWidgets('${e.key}, marker $tag a band', (tester) async {
        await v3ScreenGoldenMatrix(
          tester,
          'v3_21x_time_names_${e.key}_$tag',
          _Opener((c) => showV3TimePicker(c, minutes: m, busy: busy)),
          widths: _sizes,
          textScales: const [1.0],
        );
      });
    }
  }
}
