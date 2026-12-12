// V3.10h goldens (V3.20b: Invite your partner, 692:47890): the invite page with the link, and every link
// state on Ancy's phone, at 393 and 320 wide, 1x and 2x text.
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/sync/key_management/invite_link.dart';
import 'package:cove/v3/joining/v3_invite_link_screens.dart';
import 'package:cove/v3/joining/v3_invite_screen.dart';
import 'package:cove/v3/joining/v3_join_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/joining_harness.dart';
import 'golden_harness.dart';

const List<Size> _sizes = [Size(393, 852), Size(320, 568)];

Future<void> _matrix(
  WidgetTester tester,
  String name,
  Widget screen,
  JoinScript script,
) => v3ScreenGoldenMatrix(
  tester,
  name,
  screen,
  widths: _sizes,
  overrides: joiningOverrides(script),
  clock: Clock.fixed(DateTime.utc(2026, 12, 5, 9)),
);

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('Invite your partner with the link (692:47890)', (tester) async {
    await _matrix(
      tester,
      'v3h_invite_link',
      V3InviteScreen(payload: kJoinPayload),
      JoinScript()..linkMade = true,
    );
  });

  testWidgets("link valid, on Ancy's phone (486:35448)", (tester) async {
    await _matrix(
      tester,
      'v3h_link_valid',
      const V3JoinScreen(inviteToken: kLinkToken),
      JoinScript(),
    );
  });

  for (final state in const [
    InviteLinkState.used,
    InviteLinkState.expired,
    InviteLinkState.cancelled,
    InviteLinkState.unknown,
  ]) {
    testWidgets('link ${state.name} (no frame)', (tester) async {
      await _matrix(
        tester,
        'v3h_link_${state.name}',
        const V3JoinScreen(inviteToken: kLinkToken),
        JoinScript()..linkPreviewError = InviteLinkException(state),
      );
    });
  }

  testWidgets('link, no connection (no frame)', (tester) async {
    await _matrix(
      tester,
      'v3h_link_no_connection',
      const V3JoinScreen(inviteToken: kLinkToken),
      JoinScript()
        ..linkPreviewError = const SocketException('Failed host lookup'),
    );
  });

  testWidgets('link on a phone already in a home (no frame)', (tester) async {
    await _matrix(
      tester,
      'v3h_link_already_home',
      const V3InviteAlreadyHomeScreen(),
      JoinScript(),
    );
  });

  testWidgets('link while signed out (no frame)', (tester) async {
    await _matrix(
      tester,
      'v3h_link_signed_out',
      const V3InviteSignedOutScreen(),
      JoinScript(),
    );
  });

  testWidgets('link landing page on the web (no frame)', (tester) async {
    await _matrix(
      tester,
      'v3h_link_landing',
      V3InviteLandingPage(token: kLinkToken, onUseHere: () {}),
      JoinScript(),
    );
  });
}
