// V3.8l compare renders (rule 10). Not a test: no `_test` suffix, so
// tool/check.sh never runs it. Run by hand:
//   flutter test --update-goldens test/compare/v3_phase8_compare_render.dart
// It writes 393-wide light renders to build/compare/V3.8l/built/, named by
// frame node, then build/compare/V3.8l/make_sheets.py puts each beside its
// frame PNG.
import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/documents/paper_media.dart';
import 'package:cove/v3/documents/v3_add_paper_sheet.dart';
import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:cove/v3/documents/v3_folder_page.dart';
import 'package:cove/v3/documents/v3_paper_page.dart';
import 'package:cove/v3/joining/v3_invite_screen.dart';
import 'package:cove/v3/joining/v3_join_screen.dart';
import 'package:cove/v3/joining/v3_joined_screen.dart';
import 'package:cove/v3/joining/v3_welcome_screen.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/more_page_providers.dart';
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/more/mood/v3_mood_insights_page.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/profile/v3_profile_page.dart';
import 'package:cove/v3/more/v3_add_todo_sheet.dart';
import 'package:cove/v3/more/v3_more_page.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_documents_golden_test.dart' show documentsGoldenOverrides;
import '../golden/v3_mood_golden_test.dart'
    show moodFrameEntries, moodGoldenOverrides;
import '../golden/v3_profile_golden_test.dart' show kProfileNow, profileOverrides;
import '../golden/v3_todo_page_golden_test.dart' show todoGoldenOverrides;
import '../v3/joining_harness.dart';
import '../v3/time/time_sheets_harness.dart';

const String kBuilt = '../../build/compare/V3.8l/built';

Future<void> shot(
  WidgetTester tester,
  String node,
  Widget screen, {
  required List<Override> overrides,
  double height = 852,
  DateTime? now,
  Map<String, Object> prefs = const {},
  V3GoldenCaptureCallback? onCapture,
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  await v3ScreenGoldenMatrix(
    tester,
    node,
    screen,
    // Twice: the first pass lets avatars settle into monograms.
    widths: [Size(393, height), Size(393, height)],
    textScales: const [1.0],
    overrides: overrides,
    clock: Clock.fixed(now ?? V3MoreFixture.now),
    goldenDirectory: kBuilt,
    onCapture: onCapture,
  );
}

/// More: the frame shows a statement waiting and today's mood not yet in.
List<Override> moreOverrides() {
  final m = V3MoreFixture.today();
  const todayId = 'mood_${V3MoreFixture.youId}_2026-10-21';
  return [
    ...V3AccountFixtures.statementIn().providerOverrides(),
    v3MoreShowUnshippedProvider.overrideWithValue(true),
    v3DocumentsAccessProvider.overrideWithValue(V3DocumentsAccess.available),
    activeHomeAllListItemsProvider.overrideWithValue(
      AsyncData<List<LocalListItem>>(m.items),
    ),
    v3MoreMoodEntriesProvider.overrideWithValue(
      AsyncData<List<LocalMoodEntry>>([
        for (final e in m.moodEntries)
          if (e.id != todayId) e,
      ]),
    ),
    v3MorePapersProvider.overrideWithValue(
      AsyncData<List<LocalPaper>>(m.papers),
    ),
  ];
}

List<Override> insightsOverrides() {
  final f = V3MoreFixture.moodInsights();
  return [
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
}

Widget sheet(Widget child) =>
    timeSheetBackdrop(Align(alignment: Alignment.bottomCenter, child: child));

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    V3AutoPaymentOpenGate.resetTestState();
    V3MoreStatementLaterNotifier.resetTestState();
  });

  final today = V3MoreFixture.today();
  const insurance = 'doc_folder:${V3MoreFixture.homeId}:insurance';

  testWidgets('486-32987 More', (t) async {
    await shot(t, '486-32987', const V3MorePage(), overrides: moreOverrides());
  });
  testWidgets('486-33064 To-do General', (t) async {
    await shot(
      t,
      '486-33064',
      const V3TodoPage(),
      overrides: todoGoldenOverrides(today),
    );
  });
  testWidgets('486-33108 To-do Goa packing', (t) async {
    await shot(
      t,
      '486-33108',
      const V3TodoPage(initialListId: 'list_goa'),
      overrides: todoGoldenOverrides(today),
      height: 794,
    );
  });
  testWidgets('486-33171 Add a to-do General', (t) async {
    await shot(
      t,
      '486-33171',
      sheet(
        const V3AddTodoSheet(
          initialListId: 'list_general',
          initialText: 'Buy Lyla and Cabo’s food',
        ),
      ),
      overrides: todoGoldenOverrides(today),
    );
  });
  testWidgets('486-33197 Add a to-do A list', (t) async {
    await shot(
      t,
      '486-33197',
      sheet(
        const V3AddTodoSheet(
          initialListId: 'list_groceries',
          initialText: 'Lyla and Cabo’s food',
        ),
      ),
      overrides: todoGoldenOverrides(today),
    );
  });
  testWidgets('486-33228 Mood', (t) async {
    await shot(
      t,
      '486-33228',
      const V3MoodPage(),
      overrides: moodGoldenOverrides(moodFrameEntries()),
      height: 1025,
    );
  });
  testWidgets('486-33348 Mood insights', (t) async {
    await shot(
      t,
      '486-33348',
      const V3MoodInsightsPage(),
      overrides: insightsOverrides(),
      height: 1405,
    );
  });
  testWidgets('486-33563 Documents', (t) async {
    await shot(
      t,
      '486-33563',
      const V3DocumentsPage(),
      overrides: documentsGoldenOverrides(today),
      height: 1292,
    );
  });
  testWidgets('486-33676 Insurance', (t) async {
    await shot(
      t,
      '486-33676',
      const V3FolderPage(folderId: insurance),
      overrides: documentsGoldenOverrides(today),
    );
  });
  testWidgets('486-33719 Car insurance', (t) async {
    await shot(
      t,
      '486-33719',
      const V3PaperPage(paperId: 'paper_car_insurance'),
      overrides: documentsGoldenOverrides(today),
      height: 1156,
    );
  });
  testWidgets('486-33795 Add a paper', (t) async {
    await shot(
      t,
      '486-33795',
      sheet(
        V3AddPaperSheet(
          initialFolderId: insurance,
          initialName: 'Car insurance, 2027',
          initialBoth: true,
          initialPages: [
            PaperPick(
              Uint8List.fromList(utf8.encode('%PDF-1.7 placeholder')),
              photo: false,
            ),
          ],
        ),
      ),
      overrides: documentsGoldenOverrides(today),
      height: 942,
    );
  });
  testWidgets('486-11950 Profile and settings', (t) async {
    await shot(
      t,
      '486-11950',
      const V3ProfilePage(),
      overrides: profileOverrides(),
      now: kProfileNow,
      height: 1172,
      prefs: const {'cove_quiet_hours_on_v1': true},
    );
  });
  testWidgets('486-36075 To-do day one', (t) async {
    await shot(
      t,
      '486-36075',
      const V3TodoPage(),
      overrides: todoGoldenOverrides(V3MoreFixture.dayOne()),
    );
  });
  testWidgets('486-36124 Mood day one', (t) async {
    await shot(
      t,
      '486-36124',
      const V3MoodPage(),
      overrides: moodGoldenOverrides(const []),
    );
  });
  testWidgets('486-36175 Documents day one', (t) async {
    await shot(
      t,
      '486-36175',
      const V3DocumentsPage(),
      overrides: documentsGoldenOverrides(V3MoreFixture.dayOne()),
    );
  });
  testWidgets('486-35319 Welcome', (t) async {
    await shot(
      t,
      '486-35319',
      const V3WelcomeScreen(),
      overrides: joiningOverrides(JoinScript()),
      now: V3TimeFixture.now,
    );
  });
  testWidgets('486-35379 Invite', (t) async {
    await shot(
      t,
      '486-35379',
      V3InviteScreen(payload: kJoinPayload),
      overrides: joiningOverrides(JoinScript()),
      now: V3TimeFixture.now,
    );
  });
  testWidgets('486-35448 On Ancy phone', (t) async {
    await shot(
      t,
      '486-35448',
      const V3JoinScreen(initialShowManualInput: true),
      overrides: joiningOverrides(JoinScript()),
      now: V3TimeFixture.now,
      onCapture: (tester, path, size, scale) async {
        final field = find.byKey(V3JoinScreen.codeFieldKey);
        if (field.evaluate().isNotEmpty) {
          await tester.enterText(field, kJoinCode);
          await tester.pumpAndSettle();
        }
        await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
      },
    );
  });
  testWidgets('486-35512 Ancy is in', (t) async {
    await shot(
      t,
      '486-35512',
      const V3JoinedScreen(name: 'Ancy'),
      overrides: joiningOverrides(JoinScript()),
      now: V3TimeFixture.now,
    );
  });
}
