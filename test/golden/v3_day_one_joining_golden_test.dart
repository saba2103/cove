// V3.8k goldens (V3.9b: with their illustrations): the five Day one frames and the four Joining frames at
// 393 and 320 wide, 1x and 2x text (rule 10 compare at 393).
import 'package:clock/clock.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/joining/v3_invite_screen.dart';
import 'package:cove/v3/joining/v3_join_screen.dart';
import 'package:cove/v3/joining/v3_joined_screen.dart';
import 'package:cove/v3/joining/v3_welcome_screen.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/time/v3_time_tab.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/joining_harness.dart';
import '../v3/time/habits_harness.dart';
import '../v3/time/routines_harness.dart';
import '../v3/time/calendar_day_harness.dart';
import '../v3/time/time_page_harness.dart';
import 'golden_harness.dart';

// 320 by 568: the short screen (V3.9b).
const List<Size> _sizes = [Size(393, 852), Size(320, 568)];

Future<void> _matrix(
  WidgetTester tester,
  String name,
  Widget screen,
  List<Override> overrides, {
  DateTime? now,
  V3GoldenCaptureCallback? onCapture,
}) => v3ScreenGoldenMatrix(
  tester,
  name,
  screen,
  widths: _sizes,
  overrides: overrides,
  clock: Clock.fixed(now ?? kTimePageNow),
  onCapture: onCapture,
);

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3AutoPaymentOpenGate.resetTestState();
  });

  testWidgets('Bills, day one (486:35777)', (tester) async {
    final f = V3CommitmentFixtures.dayOne();
    await _matrix(
      tester,
      'v3k_bills_day_one',
      const V3BillsPage(hasBottomNav: false),
      f.providerOverrides(),
      now: f.now,
    );
  });

  testWidgets('Loans, day one (486:35826)', (tester) async {
    final f = V3CommitmentFixtures.dayOne();
    await _matrix(
      tester,
      'v3k_loans_day_one',
      const V3LoansPage(hasBottomNav: false),
      f.providerOverrides(),
      now: f.now,
    );
  });

  testWidgets('Time, day one (486:35924)', (tester) async {
    await _matrix(
      tester,
      'v3k_time_day_one',
      const V3TimeTab(),
      calendarDayOverrides(
        sources: AsyncValue.data(V3TimeFixture.dayOne().toSources()),
      ),
    );
  });

  testWidgets('Routines, day one (486:35973)', (tester) async {
    await _matrix(
      tester,
      'v3k_routines_day_one',
      const V3RoutinesPage(hasBottomNav: false),
      routinesOverrides(sources: const V3TimeSources()),
    );
  });

  testWidgets('Habits, day one (486:36024)', (tester) async {
    await _matrix(
      tester,
      'v3k_habits_day_one',
      const V3HabitsPage(hasBottomNav: false),
      habitsOverrides(sources: const V3TimeSources()),
    );
  });

  testWidgets('Join, open Cove for the first time (486:35319)', (
    tester,
  ) async {
    await _matrix(
      tester,
      'v3k_join_welcome',
      const V3WelcomeScreen(),
      joiningOverrides(JoinScript()),
    );
  });

  testWidgets('Join, Invite your partner, no link yet (692:47890)', (tester) async {
    await _matrix(
      tester,
      'v3k_join_invite',
      V3InviteScreen(payload: kJoinPayload),
      joiningOverrides(JoinScript()),
    );
  });

  testWidgets("Join, on Ancy's phone (486:35448)", (tester) async {
    await _matrix(
      tester,
      'v3k_join_accept',
      const V3JoinScreen(initialShowManualInput: true),
      joiningOverrides(JoinScript()),
      onCapture: (tester, path, size, scale) async {
        // The page's state carries over between sizes; type once.
        final field = find.byKey(V3JoinScreen.codeFieldKey);
        if (field.evaluate().isNotEmpty) {
          await tester.enterText(field, kJoinCode);
          await tester.pumpAndSettle();
        }
        await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
      },
    );
  });

  testWidgets('Join, Ancy is in (486:35512)', (tester) async {
    await _matrix(
      tester,
      'v3k_join_ancy_is_in',
      const V3JoinedScreen(name: 'Ancy'),
      joiningOverrides(JoinScript()),
    );
  });
}
