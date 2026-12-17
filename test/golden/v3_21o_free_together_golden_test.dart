import 'package:clock/clock.dart';
import 'package:cove/v3/home/v3_home_time_widgets_data.dart';
import 'package:cove/v3/home/widgets/free_together_widget.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

// V3.21o: the Free together widget shows the current or next window as a
// range (NO-FRAME, PROPOSED 1), each state as a half-width Home widget at
// 393 and 320 wide. At 200% text Home stacks it full width (V3HomeGrid,
// from 150%), so that state is full width.

final _now = DateTime(2026, 10, 21, 12);

V3FreeTogetherWidgetData _w(int start, int end, List<int> windows) =>
    V3FreeTogetherWidgetData(
      hasCalendar: true,
      windowsToday: windows,
      startMinute: start,
      endMinute: end,
      weekMinutes: 23 * 60,
    );

void main() {
  final states = <String, (V3FreeTogetherWidgetData?, bool, double)>{
    'loading': (null, false, 1),
    'no_calendar': (const V3FreeTogetherWidgetData(hasCalendar: false), false, 1),
    'none_left': (
      const V3FreeTogetherWidgetData(hasCalendar: true, weekMinutes: 68 * 60),
      false,
      1,
    ),
    'next_1_to_5': (_w(13 * 60, 17 * 60, [240]), false, 1),
    'evening_6_to_9': (_w(18 * 60, 21 * 60, [180]), false, 1),
    'short_gaps': (_w(19 * 60, 19 * 60 + 30, [30, 30, 60]), false, 1),
    'long_range': (_w(10 * 60 + 30, 12 * 60 + 30, [120]), false, 1),
    'h24': (_w(13 * 60, 17 * 60, [240]), true, 1),
    'text_200': (_w(10 * 60 + 30, 12 * 60 + 30, [120]), false, 2),
  };

  group('V3.21o — Free together widget at 393 and 320', () {
    for (final e in states.entries) {
      testWidgets(e.key, (tester) async {
        final (data, use24, scale) = e.value;
        await v3AtomGoldenMatrix(
          tester,
          'v3_21o_free_together_${e.key}',
          () => Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                alwaysUse24HourFormat: use24,
                textScaler: TextScaler.linear(scale),
              ),
              child: scale >= 1.5
                  ? V3FreeTogetherWidget(data: data, onTap: () {})
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: V3FreeTogetherWidget(data: data, onTap: () {}),
                        ),
                        const SizedBox(width: V3Space.gridGap),
                        const Expanded(child: SizedBox()),
                      ],
                    ),
            ),
          ),
          widths: const <Size>[Size(393, 852), CoveWidth.cover],
          height: scale > 1 ? 480 : 240,
          clock: Clock.fixed(_now),
        );
      });
    }
  });
}
