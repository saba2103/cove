// V3.21e: the Mood day picker (PROPOSED 6, NO-FRAME) at 393 and 320 wide
// (and 200% text): December 2026 with today the 13th, future days disabled,
// the days with a mood dotted, no year in this year's header.
import 'package:cove/v3/income/v3_income_pickers.dart';
import 'package:cove/v3/more/mood/mood_day_pick.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

const _sizes = [Size(393, 852), Size(320, 568)];

class _Opener extends StatefulWidget {
  const _Opener();
  @override
  State<_Opener> createState() => _OpenerState();
}

class _OpenerState extends State<_Opener> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => V3IncomeDatePickerSheet.show(
        context: context,
        title: kMoodPickDayLabel,
        initialDate: DateTime(2026, 12, 13),
        today: DateTime(2026, 12, 13),
        earliestAllowedDate: DateTime(2026, 11, 2),
        latestAllowedDate: DateTime(2026, 12, 13),
        markedDays: {
          DateTime(2026, 12, 2),
          DateTime(2026, 12, 9),
          DateTime(2026, 12, 10),
          DateTime(2026, 12, 13),
        },
        markedLabel: kMoodPickDaySavedLabel,
        yearOnlyOutsideToday: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      const Scaffold(backgroundColor: V3Colors.bg, body: SizedBox.expand());
}

void main() {
  testWidgets('Mood day picker', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_21e_mood_day_picker',
      const _Opener(),
      widths: _sizes,
      textScales: const [1.0, 2.0],
    );
  });
}
