// V3.21j goldens at 393 and 320 wide: Invite your partner (692:47890) with a
// web origin set, so the QR holds `<origin>/join#c=<code>`. The code comes
// from the joining fixture (a fixed 482913), as in the V3.20c goldens, so
// the QR is the same on every run.
import 'package:cove/v3/joining/v3_invite_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../v3/joining_harness.dart';
import 'golden_harness.dart';

const List<Size> _sizes = [Size(393, 852), Size(320, 568)];

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  testWidgets('Invite your partner with the QR as a link (692:47890)', (
    tester,
  ) async {
    await loadV3GoldenAssets(tester);
    for (final size in _sizes) {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: joiningOverrides(JoinScript()),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildV3GoldenTheme(),
            home: V3InviteScreen(
              payload: kJoinPayload,
              webOrigin: 'https://cove.example.app',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/v3m_invite_qr_link.${size.width.toInt()}dp.light.png',
        ),
      );
    }
    tester.view.reset();
  });
}
