import 'package:clock/clock.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/paper_sheet_harness.dart';
import '../v3/v3_file_transfer_states_test.dart'
    show moodStateOverrides, paperRows, transferOverrides;
import 'golden_harness.dart';
import 'v3_documents_golden_test.dart' show documentsGoldenOverrides;

/// V3.18i goldens at 393 and 320 (NO-FRAME): the paper view with each file
/// state, and a shared Mood day with its photo and voice note states.
void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const widths = [Size(393, 852), Size(320, 568)];
  final today = V3MoreFixture.today();

  // NO-FRAME: each paper file state on the Car insurance paper.
  for (final (state, viewer) in [
    ('sending', V3MoreFixture.youId),
    ('failed', V3MoreFixture.youId),
    ('refused', V3MoreFixture.youId),
    ('coming', V3MoreFixture.ancyId),
  ]) {
    testWidgets('paper: $state', (tester) async {
      await v3ScreenGoldenMatrix(
        tester,
        'v3_18i_paper_$state',
        paperSheetPreview('paper_car_insurance', name: 'Car insurance'),
        widths: widths,
        textScales: const [1.0],
        overrides: [
          ...documentsGoldenOverrides(today, viewerId: viewer),
          ...transferOverrides(paperRows(state)),
        ],
        clock: Clock.fixed(V3MoreFixture.now),
      );
    });
  }

  // NO-FRAME: a shared Mood day, photo couldn't send, voice note sending.
  testWidgets('mood: a shared day', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_18i_mood_shared',
      const V3ToastHost(
        autoDismiss: false,
        child: V3MoodPage(hasBottomNav: false),
      ),
      widths: widths,
      overrides: moodStateOverrides(),
      clock: Clock.fixed(V3MoreFixture.now),
    );
  });
}
