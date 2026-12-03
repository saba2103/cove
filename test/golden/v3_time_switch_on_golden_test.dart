import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/time/asks/ask_providers.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

// V3.7m: the Home states that changed when Time switched on (486:11462).

class _StubAppDatabase extends Fake implements AppDatabase {
  @override
  Future<int> purgeOrphanedAndArchivedListItems([String? activeHomeId]) async =>
      0;

  @override
  Future<int> clearProfileActivityEvents() async => 0;

  @override
  Future<void> close() async {}
}

List<Override> _time({List<LocalTimeAsk> asks = const []}) => [
  appDatabaseProvider.overrideWithValue(_StubAppDatabase()),
  v3TimeSourcesProvider.overrideWithValue(
    AsyncValue.data(V3TimeFixture.today().toSources()),
  ),
  v3TimePeopleProvider.overrideWithValue(
    const V3TimePeople(
      viewerId: V3TimeFixture.youId,
      partnerId: V3TimeFixture.ancyId,
      partnerName: 'Ancy',
    ),
  ),
  v3TimeAsksProvider.overrideWith((ref) => Stream.value(asks)),
];

/// Scrolls the first scrollable until [key] is on screen, then captures.
V3GoldenCaptureCallback _captureAt(Key key) =>
    (tester, goldenPath, size, textScale) async {
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      position.jumpTo(0);
      await tester.pump();
      while (find.byKey(key).evaluate().isEmpty &&
          position.pixels < position.maxScrollExtent) {
        position.jumpTo(position.pixels + 300);
        await tester.pump();
      }
      await Scrollable.ensureVisible(
        tester.element(find.byKey(key)),
        duration: Duration.zero,
      );
      await tester.pumpAndSettle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile(goldenPath));
    };

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('1. Home, Next plan from Time (486:11462) at 320/411/840', (
    tester,
  ) async {
    final f = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_home_time_next_plan',
      const V3Home(),
      overrides: [...f.providerOverrides(), ..._time()],
      clock: Clock.fixed(f.now),
    );
  });

  testWidgets('2. Home, Habit and Big days (486:11462) at 320/411/840', (
    tester,
  ) async {
    final f = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_home_time_big_days',
      const V3Home(),
      overrides: [...f.providerOverrides(), ..._time()],
      clock: Clock.fixed(f.now),
      onCapture: _captureAt(V3BigDaysWidget.cardKey),
    );
  });

  testWidgets('3. Home, a waiting ask on top at 320/411/840', (tester) async {
    final f = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_home_time_ask_card',
      const V3Home(),
      overrides: [
        ...f.providerOverrides(),
        ..._time(asks: V3TimeFixture.today().asks),
      ],
      clock: Clock.fixed(f.now),
    );
  });
}
