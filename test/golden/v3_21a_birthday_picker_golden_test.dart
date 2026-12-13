// V3.21a: the birthday picker, day and month only, at 393 and 320 wide (and
// 200% text), and its twelve months (PROPOSED 5, NO-FRAME). Edit profile
// opens it on the saved 14 March.
import 'package:cove/v3/income/v3_income_pickers.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

const _sizes = [Size(393, 852), Size(320, 568)];

/// A grey page that opens the birthday picker once it is on screen.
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
        title: 'Birthday',
        initialDate: DateTime(2000, 3, 14),
        today: DateTime(2026, 12, 13),
        dayAndMonth: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      const Scaffold(backgroundColor: V3Colors.bg, body: SizedBox.expand());
}

void main() {
  testWidgets('Birthday, day and month', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_21a_birthday_picker',
      const _Opener(),
      widths: _sizes,
      textScales: const [1.0, 2.0],
    );
  });

  // One test per width: the popup's state would carry over between widths.
  for (final size in _sizes) {
    testWidgets('Birthday, the twelve months, ${size.width.toInt()} wide',
        (tester) async {
      await v3ScreenGoldenMatrix(
        tester,
        'v3_21a_birthday_picker_months',
        const _Opener(),
        widths: [size],
        textScales: const [1.0],
        onCapture: (tester, goldenPath, size, scale) async {
          await tester.tap(find.byKey(V3IncomeDatePickerSheet.monthHeaderKey));
          await tester.pumpAndSettle();
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile(goldenPath),
          );
        },
      );
    });
  }
}
