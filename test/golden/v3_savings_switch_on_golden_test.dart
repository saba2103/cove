import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/money/v3_money_page.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

/// Home's layout reads the database; a stub (as in the V3.1 Home tests)
/// keeps the goldens off the platform channels and on the default layout.
class _StubAppDatabase extends Fake implements AppDatabase {
  @override
  Future<int> purgeOrphanedAndArchivedListItems([String? activeHomeId]) async =>
      0;

  @override
  Future<int> clearProfileActivityEvents() async => 0;

  @override
  Future<void> close() async {}
}

Override _memoryDb() =>
    appDatabaseProvider.overrideWithValue(_StubAppDatabase());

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
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(goldenPath),
      );
    };

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('1. Money with savings (486:12083) at 320/411/840 (1x + 2x)',
      (tester) async {
    final f = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_money_with_savings',
      const V3MoneyPage(),
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
    );
  });

  testWidgets('2. Money, Saved so far card at 320/411/840 (1x + 2x)',
      (tester) async {
    final f = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_money_saved_so_far',
      const V3MoneyPage(),
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
      onCapture: _captureAt(V3MoneyPage.savedSoFarCardKey),
    );
  });

  testWidgets(
      '3. Home, missed saving on top (486:11462 order) at 320/411/840 (1x + 2x)',
      (tester) async {
    final f = V3SavingsFixtures.missedPayment();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_home_missed_saving',
      const V3Home(),
      overrides: [
        // The slipped EMI (`e1`) is sorted, so the missed saving is on top.
        ...f.providerOverrides(pendingDeleteCommitmentIds: {'e1'}),
        _memoryDb(),
      ],
      clock: Clock.fixed(f.now),
    );
  });

  testWidgets('4. Home, Goal and Savings widgets (486:11462) at 320/411/840',
      (tester) async {
    final f = V3SavingsFixtures.missedPayment();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_home_goal_widget',
      const V3Home(),
      overrides: [
        // The slipped EMI (`e1`) is sorted, so the missed saving is on top.
        ...f.providerOverrides(pendingDeleteCommitmentIds: {'e1'}),
        _memoryDb(),
      ],
      clock: Clock.fixed(f.now),
      onCapture: _captureAt(V3GoalWidget.cardKey),
    );
  });

  testWidgets('5. Home, Savings widget at 320/411/840 (1x + 2x)',
      (tester) async {
    final f = V3SavingsFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_home_savings_widget',
      const V3Home(),
      overrides: [...f.providerOverrides(), _memoryDb()],
      clock: Clock.fixed(f.now),
      onCapture: _captureAt(V3SavingsWidget.cardKey),
    );
  });
}
