// V3.14a: the pop-up surface, a confirm with rows (change 57), Discard this?
// (change 49, Figma 692:19283) at 393 and 320.
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/theme/v3_type.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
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

void main() {
  testWidgets('the pop-up surface', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_14a_popup',
      _Opener(
        (c) => V3Popup.show<void>(
          context: c,
          builder: (_) => V3Popup(
            child: Text(
              'A quick decision sits in the middle of the screen.',
              style: V3Text.secondary.copyWith(color: V3Colors.graphite),
            ),
          ),
        ),
      ),
      widths: _sizes,
      textScales: const [1.0],
    );
  });

  testWidgets('a confirm with rows', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_14a_confirm_rows',
      _Opener(
        (c) => V3ConfirmPopup.ask(
          c,
          question: 'Stop the monthly put-in?',
          title: 'Emergency fund',
          rows: const [
            V3ConfirmRow('Stops', '₹15,000 a month'),
            V3ConfirmRow('Stays in it', '₹1,80,000'),
          ],
          line: 'The goal date moves out. Start it again any time.',
          yesLabel: 'Stop it',
          noLabel: 'Keep it',
        ),
      ),
      widths: _sizes,
      textScales: const [1.0],
    );
  });

  testWidgets('Discard this?', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_14a_discard',
      _Opener((c) => V3DiscardPopup.ask(c)),
      widths: _sizes,
      textScales: const [1.0, 2.0],
    );
  });
}
