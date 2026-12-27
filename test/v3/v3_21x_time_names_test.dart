// V3.21x (finding 24, PROPOSED 2): the Time picker's busy names never paint
// over each other; where a name under the marker is clipped or hidden, the
// line under the ruler names the bands there.
import 'package:cove/v3/add/v3_inline_mono_text.dart';
import 'package:cove/v3/pickers/picker_maths.dart';
import 'package:cove/v3/pickers/v3_time_picker.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

int _t(int h, [int m = 0]) => h * 60 + m;

/// One minute is 16/15 px; the ruler's x for a minute with 0 at 12 AM.
double _x(int m) => m / kPickerTimeStep * kPickerTimeStepPx;

class _Host extends StatelessWidget {
  final Future<Object?> Function(BuildContext) open;
  const _Host(this.open);

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (c) => Center(
          child: TextButton(
            onPressed: () => open(c),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
}

Future<void> _open(
  WidgetTester tester,
  int minutes,
  List<V3BusyBand> busy, {
  Size size = const Size(393, 852),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _Host((c) => showV3TimePicker(c, minutes: minutes, busy: busy)),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

String _note(WidgetTester tester) =>
    tester.widget<V3InlineMonoText>(find.byKey(V3TimePicker.noteKey)).text;

const _dentist = V3BusyBand(900, 960, 'Dentist');

void main() {
  group('the room rule', () {
    test('a name fits with 4 px to spare, clips from 32 px, hides below', () {
      expect(pickerNameFit(40, 44), V3RulerNameFit.whole);
      expect(pickerNameFit(40, 43.9), V3RulerNameFit.clipped);
      expect(pickerNameFit(80, 32), V3RulerNameFit.clipped);
      expect(pickerNameFit(80, 31.9), V3RulerNameFit.hidden);
    });

    test('the room runs to the next band that starts after it', () {
      final busy = [
        const V3BusyBand(900, 960, 'Dentist'),
        const V3BusyBand(960, 1020, 'Gym'),
      ];
      final rooms = pickerNameRooms(busy, _x, 99999);
      expect(rooms[0], _x(960) - _x(900));
      // The last band runs to the ruler's visible end.
      expect(rooms[1], 99999 - _x(960));
    });

    test('overlapping bands: the later start limits the earlier room', () {
      final busy = [
        const V3BusyBand(930, 990, 'Call with Amma'),
        const V3BusyBand(900, 960, 'Dentist'),
      ];
      final rooms = pickerNameRooms(busy, _x, 99999);
      expect(rooms[1], _x(930) - _x(900)); // 32 px
      expect(rooms[0], 99999 - _x(930));
    });

    test('bands that start together: the first keeps the room', () {
      final busy = [
        const V3BusyBand(900, 960, 'Dentist'),
        const V3BusyBand(900, 930, 'Gym'),
      ];
      final rooms = pickerNameRooms(busy, _x, 99999);
      expect(rooms[0], 99999 - _x(900));
      expect(rooms[1], 0);
    });

    test('a band at the ruler\'s edge has only the room left on screen', () {
      final rooms = pickerNameRooms(
        [_dentist],
        (m) => _x(m) - _x(900) + 300,
        320,
      );
      expect(rooms.single, 20);
      expect(pickerNameFit(50, rooms.single), V3RulerNameFit.hidden);
      // Starting off the left edge, the room still counts from its start.
      final left = pickerNameRooms(
        [_dentist],
        (m) => _x(m) - _x(900) - 10,
        320,
      );
      expect(left.single, 330);
    });
  });

  group('laid out on the ruler', () {
    final cases = <List<V3BusyBand>>[
      [_dentist],
      [_dentist, const V3BusyBand(960, 1020, 'Gym with Meera')],
      [_dentist, const V3BusyBand(930, 990, 'Call with Amma')],
      [
        const V3BusyBand(900, 930, 'Dentist'),
        const V3BusyBand(930, 975, 'Gym'),
        const V3BusyBand(960, 1020, 'Call with Amma'),
      ],
      [
        const V3BusyBand(900, 915, 'A very long name for a short thing'),
        const V3BusyBand(900, 960, 'Same start'),
        const V3BusyBand(915, 930, 'Next quarter'),
        const V3BusyBand(920, 1000, 'Off the steps'),
      ],
    ];

    test('two names never paint over the same pixels', () {
      for (final busy in cases) {
        for (final width in [320.0, 393.0, 240.0]) {
          for (final bold in [false, true]) {
            for (var m = 600; m <= 1200; m += 5) {
              final names = layoutV3RulerNames(
                busy: busy,
                offset: _x(m),
                width: width,
                boldText: bold,
              ).where((n) => n.fit != V3RulerNameFit.hidden).toList();
              for (var i = 0; i < names.length; i++) {
                for (var j = i + 1; j < names.length; j++) {
                  expect(
                    names[i].rect.overlaps(names[j].rect),
                    isFalse,
                    reason:
                        '${names[i].band.name} / ${names[j].band.name} '
                        'at $m, $width wide, bold $bold',
                  );
                }
              }
            }
          }
        }
      }
    });

    test('one event: the name is whole, as before', () {
      final n = layoutV3RulerNames(
        busy: [_dentist],
        offset: _x(_t(15, 30)),
        width: 313,
        boldText: false,
      ).single;
      expect(n.fit, V3RulerNameFit.whole);
    });

    test('back to back: the first is clipped to its room, never past it', () {
      final names = layoutV3RulerNames(
        busy: [
          const V3BusyBand(900, 930, 'Dentist appointment'),
          const V3BusyBand(930, 960, 'Gym'),
        ],
        offset: _x(_t(15)),
        width: 393,
        boldText: false,
      );
      expect(names[0].fit, V3RulerNameFit.clipped);
      expect(names[0].rect.right, lessThanOrEqualTo(names[1].rect.left - 4));
    });
  });

  group('the line under the ruler', () {
    test('names one, two and three bands with the overlap of their times', () {
      expect(pickerBusyLine([_dentist]), 'Dentist, 3 to 4 PM');
      expect(
        pickerBusyLine([_dentist, const V3BusyBand(930, 990, 'Gym')]),
        'Dentist and Gym, 3:30 to 4 PM',
      );
      expect(
        pickerBusyLine([
          _dentist,
          const V3BusyBand(930, 990, 'Gym'),
          const V3BusyBand(940, 1000, 'Call'),
        ]),
        'Dentist, Gym and Call, 3:40 to 4 PM',
      );
      expect(
        pickerBusyLine([_dentist], use24Hour: true),
        'Dentist, 15:00 to 16:00',
      );
    });

    testWidgets('a hidden name under the marker is named below', (
      tester,
    ) async {
      await _open(tester, _t(15), const [
        V3BusyBand(900, 915, 'Dentist'),
        V3BusyBand(915, 960, 'Gym'),
      ]);
      expect(_note(tester), 'Dentist, 3 to 3:15 PM');
    });

    testWidgets('two bands under the marker, one clipped', (tester) async {
      await _open(tester, _t(15, 45), const [
        _dentist,
        V3BusyBand(930, 990, 'Call with Amma'),
      ]);
      expect(_note(tester), 'Dentist and Call with Amma, 3:30 to 4 PM');
      final note = tester.widget<V3InlineMonoText>(
        find.byKey(V3TimePicker.noteKey),
      );
      expect(note.maxLines, 1);
      expect(note.overflow, TextOverflow.ellipsis);
      expect(note.proseStyle.color, V3Colors.burnt);
    });

    testWidgets('three bands under the marker', (tester) async {
      await _open(tester, _t(15, 45), const [
        _dentist,
        V3BusyBand(915, 990, 'Gym'),
        V3BusyBand(930, 975, 'Call'),
      ]);
      expect(_note(tester), 'Dentist, Gym and Call, 3:30 to 4 PM');
    });

    testWidgets('no band under the marker keeps the grey line', (tester) async {
      await _open(tester, _t(14), const [
        _dentist,
        V3BusyBand(930, 990, 'Call with Amma'),
      ]);
      expect(_note(tester), V3TimePicker.greyLine);
    });

    testWidgets('nothing hidden under the marker keeps the clash line', (
      tester,
    ) async {
      await _open(tester, _t(15, 30), const [_dentist]);
      expect(_note(tester), 'Clashes with Dentist, 3 to 4 PM.');
    });

    testWidgets('a 24-hour phone gets 24-hour times', (tester) async {
      tester.platformDispatcher.alwaysUse24HourFormatTestValue = true;
      addTearDown(tester.platformDispatcher.clearAlwaysUse24HourTestValue);
      await _open(tester, _t(15, 45), const [
        _dentist,
        V3BusyBand(930, 990, 'Call with Amma'),
      ]);
      expect(_note(tester), 'Dentist and Call with Amma, 15:30 to 16:00');
    });

    testWidgets('the line is a live region; the ruler label is unchanged', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _open(tester, _t(15, 45), const [
        _dentist,
        V3BusyBand(930, 990, 'Call with Amma'),
      ]);
      final node = tester.getSemantics(find.byKey(V3TimePicker.noteKey));
      var live = false;
      SemanticsNode? n = node;
      while (n != null && !live) {
        live = n.flagsCollection.isLiveRegion;
        n = n.parent;
      }
      expect(live, isTrue);
      expect(
        tester.getSemantics(find.byKey(V3TimePicker.rulerKey)).label,
        'Time',
      );
      handle.dispose();
    });

    testWidgets('320 wide, bold and 200% text: nothing overflows', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(boldText: true);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await _open(tester, _t(15, 45), const [
        _dentist,
        V3BusyBand(930, 990, 'Call with Amma'),
        V3BusyBand(990, 1000, 'Gym'),
      ], size: const Size(320, 568));
      expect(tester.takeException(), isNull);
      expect(_note(tester), 'Dentist and Call with Amma, 3:30 to 4 PM');
    });
  });
}
