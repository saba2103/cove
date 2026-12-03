import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/more/mood/v3_mood_insights_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';
import 'v3_mood_golden_test.dart' show moodGoldenOverrides;

List<Override> _insights(V3MoreFixture f) => [
  ...moodGoldenOverrides(f.moodEntries),
  v3MoodInsightGoodThingsProvider.overrideWith(
    (ref, ids) => Stream.value([
      for (final g in f.goodThings)
        if (ids.split('|').contains(g.entryId)) g,
    ]),
  ),
  activeHomeHabitsProvider.overrideWith(
    (ref) => Stream.value(const <LocalHabit>[]),
  ),
  activeHomeAllHabitCheckinsProvider.overrideWith(
    (ref) => Stream.value(const <LocalHabitCheckin>[]),
  ),
];

/// Mood insights (`V3.8f`, 486:33348): the frame's week and a week with
/// fewer than 3 check-ins, at 393 and 320, 1x and 2x text.
void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const widths = [Size(393, 852), Size(320, 700)];
  // The frame is 1405 high: the whole page, to set beside it.
  const tall = [Size(393, 1405), Size(320, 1600)];
  final first = V3MoreFixture.today();
  final cases = <String, (List<Size>, List<Override>)>{
    'v3_mood_insights': (tall, _insights(V3MoreFixture.moodInsights())),
    'v3_mood_insights_not_enough': (
      widths,
      _insights(
        V3MoreFixture(
          lists: const [],
          items: const [],
          moodEntries: [
            for (final e in first.moodEntries)
              if (e.memberId == V3MoreFixture.youId &&
                  e.date.compareTo('2026-10-20') >= 0)
                e,
          ],
          goodThings: const [],
          moodAttachments: const [],
          folders: const [],
          papers: const [],
          paperVersions: const [],
          paperFiles: const [],
        ),
      ),
    ),
  };
  for (final e in cases.entries) {
    testWidgets(e.key, (tester) async {
      final (sizes, overrides) = e.value;
      await v3ScreenGoldenMatrix(
        tester,
        e.key,
        const V3MoodInsightsPage(),
        widths: sizes,
        overrides: overrides,
        clock: Clock.fixed(V3MoreFixture.now),
      );
    });
  }
}
