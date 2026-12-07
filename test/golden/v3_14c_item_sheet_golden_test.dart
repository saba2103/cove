import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/mood/mood_data.dart';
import 'package:cove/v3/more/mood/v3_mood_day_sheet.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';
import 'v3_mood_golden_test.dart' show moodFrameEntries, moodGoldenOverrides;

/// V3.14c goldens: the Spend view (692:16547), Edit spend in the same sheet
/// (692:16751, with the new bar), the Category view, tall (692:16264), the
/// Mood day view (692:43826), and a spend swapped in with ‹ Eating out; at
/// 393 and 320.
void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const widths = [Size(393, 852), Size(320, 568)];
  final spends = V3SpendFixtures.today();
  const behind = IgnorePointer(child: V3SpendsPage());

  Future<void> capture(
    WidgetTester tester,
    String path, {
    Future<void> Function(WidgetTester)? before,
  }) async {
    if (before != null) await before(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
    // Each width starts from a fresh sheet.
    await tester.pumpWidget(const SizedBox());
  }

  testWidgets('Spend view (Toit)', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_14c_spend_view',
      V3ItemSheetPreview(
        background: behind,
        page: V3SpendSheet.pageById('s35', name: 'Toit'),
      ),
      widths: widths,
      textScales: const [1.0],
      overrides: spends.providerOverrides(),
      clock: Clock.fixed(spends.now),
      onCapture: (t, path, _, _) => capture(t, path),
    );
  });

  testWidgets('Edit spend: the same sheet under Cancel · Edit spend · Save',
      (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_14c_edit_spend',
      V3ItemSheetPreview(
        background: behind,
        page: V3SpendSheet.pageById('s35', name: 'Toit'),
      ),
      widths: widths,
      textScales: const [1.0],
      overrides: spends.providerOverrides(),
      clock: Clock.fixed(spends.now),
      onCapture: (t, path, _, _) => capture(
        t,
        path,
        before: (t) async {
          await t.tap(find.byKey(V3SpendSheet.editButtonKey));
          await t.pumpAndSettle();
        },
      ),
    );
  });

  testWidgets('Category view, tall (Eating out)', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_14c_category_view',
      V3ItemSheetPreview(
        background: behind,
        page: V3SpendCategorySheet.page(categoryLabel: 'Eating out'),
      ),
      widths: widths,
      textScales: const [1.0],
      overrides: spends.providerOverrides(),
      clock: Clock.fixed(spends.now),
      onCapture: (t, path, _, _) => capture(t, path),
    );
  });

  testWidgets('A spend swapped in with ‹ Eating out', (tester) async {
    await v3ScreenGoldenMatrix(
      tester,
      'v3_14c_swapped_spend',
      V3ItemSheetPreview(
        background: behind,
        page: V3SpendCategorySheet.page(categoryLabel: 'Eating out'),
      ),
      widths: widths,
      textScales: const [1.0],
      overrides: spends.providerOverrides(),
      clock: Clock.fixed(spends.now),
      onCapture: (t, path, _, _) => capture(
        t,
        path,
        before: (t) async {
          final row = find.byKey(V3SpendCategorySheet.spendRowKey('s35'));
          await t.ensureVisible(row);
          await t.pumpAndSettle();
          await t.tap(row);
          await t.pumpAndSettle();
        },
      ),
    );
  });

  testWidgets('Mood day view (Today)', (tester) async {
    final today = moodDateKey(V3MoreFixture.now);
    final entryId = moodEntryId(V3MoreFixture.youId, today);
    final entries = [
      for (final e in moodFrameEntries())
        if (e.id == entryId)
          e.copyWith(
            feelingsJson: '["Calm","Grateful"]',
            line: const Value('Long walk with Lyla after work.'),
          )
        else
          e,
    ];
    await v3ScreenGoldenMatrix(
      tester,
      'v3_14c_mood_view',
      V3ItemSheetPreview(
        background: const IgnorePointer(
          child: V3MoodPage(hasBottomNav: false),
        ),
        page: V3MoodDaySheet.page(
          day: V3MoreFixture.now,
          today: V3MoreFixture.now,
          canEdit: true,
        ),
      ),
      widths: widths,
      textScales: const [1.0],
      overrides: moodGoldenOverrides(
        entries,
        goods: [
          LocalGoodThing(
            id: '${entryId}_1',
            entryId: entryId,
            position: 1,
            body: 'Walk with Lyla',
          ),
          LocalGoodThing(
            id: '${entryId}_2',
            entryId: entryId,
            position: 2,
            body: 'Amma called',
          ),
        ],
      ),
      clock: Clock.fixed(V3MoreFixture.now),
      onCapture: (t, path, _, _) => capture(t, path),
    );
  });
}
