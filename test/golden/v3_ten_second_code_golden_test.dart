// V3.20c goldens at 393 and 320 wide: the code ring at start and near empty
// (692:47890), Type the code (692:47939), No connection (692:47462), and the
// two-word check (change 56, no own frame). Motion is on so the ring shows
// its seconds, as on a phone.
import 'dart:io';

import 'package:cove/v3/joining/v3_invite_screen.dart';
import 'package:cove/v3/joining/v3_join_screen.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../v3/joining_harness.dart';
import 'golden_harness.dart';

const List<Size> _sizes = [Size(393, 852), Size(320, 568)];

Future<void> _shot(
  WidgetTester tester,
  String name,
  Widget Function() page,
  JoinScript Function() script, {
  Future<void> Function(WidgetTester t)? after,
}) async {
  await loadV3GoldenAssets(tester);
  for (final size in _sizes) {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: joiningOverrides(script()),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          home: page(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    if (after != null) await after(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/$name.${size.width.toInt()}dp.light.png'),
    );
  }
  tester.view.reset();
}

void main() {
  setUp(TestWidgetsFlutterBinding.ensureInitialized);

  testWidgets('the code and its ring at start (692:47890)', (t) async {
    await _shot(
      t,
      'v3l_code_ring_start',
      () => V3InviteScreen(payload: kJoinPayload),
      JoinScript.new,
    );
  });

  testWidgets('the ring near empty (692:47890)', (t) async {
    await _shot(
      t,
      'v3l_code_ring_near_empty',
      () => V3InviteScreen(payload: kJoinPayload),
      JoinScript.new,
      after: (t) async {
        await t.pump(const Duration(milliseconds: 8600));
        await t.pump(const Duration(milliseconds: 400));
      },
    );
  });

  testWidgets('Type the code (692:47939)', (t) async {
    await _shot(
      t,
      'v3l_type_the_code',
      () => const V3JoinScreen(initialShowManualInput: true),
      JoinScript.new,
      after: (t) async {
        for (final d in const [4, 8, 2, 9]) {
          await t.tap(find.byKey(V3Keypad.digitKey(d)));
          await t.pump();
        }
      },
    );
  });

  testWidgets('No connection (692:47462)', (t) async {
    await _shot(
      t,
      'v3l_join_no_connection',
      () => const V3JoinScreen(initialShowManualInput: true),
      () => JoinScript()
        ..previewError = const SocketException('Failed host lookup'),
      after: (t) async {
        await typeJoinCode(t);
        await t.pump(const Duration(milliseconds: 400));
      },
    );
  });

  testWidgets('the two words (change 56)', (t) async {
    late JoinScript s;
    await _shot(
      t,
      'v3l_two_words',
      () => V3InviteScreen(payload: kJoinPayload),
      () => s = JoinScript(),
      after: (t) async {
        s.requests.add([joinRequest()]);
        await t.pump();
        await t.pump(const Duration(milliseconds: 400));
      },
    );
  });
}
