// Phase 8 (V3.8l) accessibility and text-scale surface definitions for Cove
// v3 More: the More page, To-do (General, Goa packing, day one), Add a to-do
// (General and a list), the to-do sheets, Mood (the frame, private, not yet
// checked in, a past day, day one), the Mood sheets, Mood insights (the frame,
// not enough, a year of data), Documents (coming up and folders, day one, the
// lock gate's locked / no screen lock / web states), a folder, a paper (yours
// and your partner's), Add a paper and the paper sheets, Profile and settings
// with its pages and sheets, Export, Delete everything, the Day one pages
// built in V3.8k (routines, habits; bills, loans and time are in phases 4 and
// 7) and the four Joining screens.
//
// Each surface runs the Flutter accessibility guidelines (tap targets, labelled
// tap targets, text contrast) via `screens_a11y_test.dart` /
// `sheets_a11y_test.dart`, and the 1.3x / 2.0x text-scale overflow, clipping,
// and ellipsis guard via `test/golden/text_scale_52_golden_test.dart`.
import 'dart:convert';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/v3/documents/documents_providers.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/widgets/v3_widgets.dart' show V3AvatarPerson;
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/documents/paper_lock.dart';
import 'package:cove/v3/documents/paper_media.dart';
import 'package:cove/v3/documents/v3_add_paper_sheet.dart';
import 'package:cove/v3/documents/v3_documents_common.dart';
import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:cove/v3/documents/v3_edit_folders_page.dart';
import 'package:cove/v3/documents/v3_folder_page.dart';
import 'package:cove/v3/documents/v3_paper_view.dart';
import 'package:cove/v3/home/home_headline.dart' show homeClockNowProvider;
import 'package:cove/v3/joining/v3_invite_screen.dart';
import 'package:cove/v3/joining/v3_join_screen.dart';
import 'package:cove/v3/joining/v3_joined_screen.dart';
import 'package:cove/v3/joining/v3_welcome_screen.dart';
import 'package:cove/v3/more/export/cove_export.dart';
import 'package:cove/v3/more/export/v3_export_sheet.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/more_page_providers.dart';
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/more/mood/v3_mood_insights_page.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/mood/v3_mood_sheets.dart';
import 'package:cove/v3/more/profile/v3_profile_page.dart';
import 'package:cove/v3/more/profile/v3_profile_pages.dart';
import 'package:cove/v3/more/profile/v3_profile_sheets.dart';
import 'package:cove/v3/more/v3_add_todo_sheet.dart';
import 'package:cove/v3/more/v3_more_page.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/more/v3_todo_sheets.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/routines/v3_routines_page.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart' show WidgetTester;

import '../golden/v3_mood_golden_test.dart'
    show moodFrameEntries, moodGoldenOverrides;
import '../golden/v3_profile_golden_test.dart'
    show kProfileNow, profileOverrides;
import '../golden/v3_todo_page_golden_test.dart' show todoGoldenOverrides;
import '../v3/joining_harness.dart';
import '../v3/time/habits_harness.dart';
import '../v3/time/routines_harness.dart';
import '../v3/time/time_page_harness.dart' show kTimePageNow;
import 'a11y_harness.dart';
import 'v3_phase6_a11y_surfaces.dart' show v3A11yScrollTo;
import 'v3_phase7_a11y_surfaces.dart' show wrapV3Phase7Card, wrapV3Phase7Sheet;
import '../v3/paper_sheet_harness.dart';

const String _today = '2026-10-21';
const String kV3A11yInsurance = 'doc_folder:${V3MoreFixture.homeId}:insurance';

A11ySurface _v3MoreSurface({
  required String id,
  required String title,
  required String category,
  required Widget Function() build,
  required List<Override> Function() overrides,
  Widget Function(Widget)? wrap,
  Clock? clock,
  Map<A11yCheckKey, String> skips = const <A11yCheckKey, String>{},
  Future<void> Function(WidgetTester tester)? afterPump,
}) {
  return A11ySurface(
    skips: skips,
    afterPump: afterPump,
    id: id,
    title: title,
    category: category,
    build: build,
    overrides: overrides,
    wrap: wrap,
    clock: clock ?? Clock.fixed(V3MoreFixture.now),
    modes: const <Brightness>[Brightness.light],
    themeOverride: buildV3GoldenTheme(),
  );
}

// --- Fixtures ----------------------------------------------------------------

/// The More page as its golden builds it.
List<Override> v3A11yMoreOverrides({
  required V3AccountFixture accounts,
  required V3MoreFixture more,
  bool keepTodayEntry = true,
}) => <Override>[
  ...accounts.providerOverrides(),
  v3MoreShowUnshippedProvider.overrideWithValue(true),
  v3DocumentsAccessProvider.overrideWithValue(V3DocumentsAccess.available),
  activeHomeAllListItemsProvider.overrideWithValue(
    AsyncData<List<LocalListItem>>(more.items),
  ),
  v3MoreMoodEntriesProvider.overrideWithValue(
    AsyncData<List<LocalMoodEntry>>([
      for (final e in more.moodEntries)
        if (keepTodayEntry || e.id != 'mood_${V3MoreFixture.youId}_$_today') e,
    ]),
  ),
  v3MorePapersProvider.overrideWithValue(
    AsyncData<List<LocalPaper>>(more.papers),
  ),
];

/// [V3MoreFixture.today] with [lists] and [items] in place of its to-dos.
V3MoreFixture v3A11yWithTodos(
  List<LocalList> lists,
  List<LocalListItem> items,
) {
  final f = V3MoreFixture.today();
  return V3MoreFixture(
    lists: lists,
    items: items,
    moodEntries: f.moodEntries,
    goodThings: f.goodThings,
    moodAttachments: f.moodAttachments,
    folders: f.folders,
    papers: f.papers,
    paperVersions: f.paperVersions,
    paperFiles: f.paperFiles,
  );
}

/// [V3MoreFixture.today] with [papers] (each with one version) in place of
/// its papers.
V3MoreFixture v3A11yWithPapers(List<LocalPaper> papers) {
  final f = V3MoreFixture.today();
  return V3MoreFixture(
    lists: f.lists,
    items: f.items,
    moodEntries: f.moodEntries,
    goodThings: f.goodThings,
    moodAttachments: f.moodAttachments,
    folders: f.folders,
    papers: papers,
    paperVersions: [
      for (final p in papers)
        LocalPaperVersion(
          id: '${p.id}_v1',
          paperId: p.id,
          isCurrent: true,
          addedAt: p.createdAt,
          endsOn: p.endsOn,
        ),
    ],
    paperFiles: const [],
  );
}

/// A year of check-ins (22 Oct 2025 to 21 Oct 2026) for both of you, every
/// level and feeling, about one day in nine skipped.
List<LocalMoodEntry> v3A11yYearOfMood() {
  const feelings = [
    ['Calm'],
    ['Tired'],
    ['Grateful', 'Calm'],
    ['Motivated'],
    ['Anxious'],
  ];
  final out = <LocalMoodEntry>[];
  final from = DateTime(2025, 10, 22);
  for (var i = 0; i < 365; i++) {
    final day = DateTime(from.year, from.month, from.day + i);
    final date =
        '${day.year}-${day.month.toString().padLeft(2, '0')}-'
        '${day.day.toString().padLeft(2, '0')}';
    for (final (n, member) in [
      (0, V3MoreFixture.youId),
      (1, V3MoreFixture.ancyId),
    ]) {
      if ((i + n * 4) % 9 == 0) continue;
      final level = 1 + (i * 7 + n * 3) % 5;
      final at = DateTime(day.year, day.month, day.day, 21);
      out.add(
        LocalMoodEntry(
          id: 'mood_${member}_$date',
          homeId: V3MoreFixture.homeId,
          memberId: member,
          date: date,
          level: level,
          fine: level * 20 - 10,
          feelingsJson: jsonEncode(feelings[(i + n) % feelings.length]),
          line: i.isEven ? 'A line for the day, number $i' : null,
          isShared: (i + n) % 3 != 0,
          createdAt: at,
          updatedAt: at,
        ),
      );
    }
  }
  return out;
}

/// Mood insights as its golden builds it, for [entries] and [goods].
List<Override> v3A11yInsightsOverrides(
  List<LocalMoodEntry> entries, {
  List<LocalGoodThing> goods = const [],
}) => [
  ...moodGoldenOverrides(entries),
  v3MoodInsightGoodThingsProvider.overrideWith(
    (ref, ids) => Stream.value([
      for (final g in goods)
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

/// The lock held in one state; Unlock does nothing (no plugin in tests).
class V3A11yLock extends PaperLockController {
  final PaperLockState held;
  V3A11yLock(this.held);
  @override
  PaperLockState build() => held;
  @override
  Future<bool> unlock() async => false;
}

class _DocsAuth extends AuthNotifier {
  final String id;
  _DocsAuth(this.id);
  @override
  AsyncValue<CoveUser?> build() =>
      AsyncData<CoveUser?>(CoveUser(id: id, email: '$id@example.com'));
}

class _DocsHome extends ActiveHomeNotifier {
  @override
  String? build() => V3MoreFixture.homeId;
}

/// Documents as one phone sees it (as `v3_documents_golden_test.dart`
/// builds it), with the lock held in [lock] (open by default).
List<Override> documentsGoldenOverrides(
  V3MoreFixture f, {
  String viewerId = V3MoreFixture.youId,
  PaperLockState lock = PaperLockState.unlocked,
}) {
  final you = viewerId == V3MoreFixture.youId;
  return [
    authProvider.overrideWith(() => _DocsAuth(viewerId)),
    activeHomeIdProvider.overrideWith(_DocsHome.new),
    homeClockNowProvider.overrideWithValue(V3MoreFixture.now),
    v3HomeHeaderProvider.overrideWithValue(
      V3HomeHeaderData(
        viewer: V3AvatarPerson(name: you ? 'Saba' : 'Ancy'),
        partner: V3AvatarPerson(name: you ? 'Ancy' : 'Saba'),
        currentUserId: viewerId,
        partnerUserId: you ? V3MoreFixture.ancyId : V3MoreFixture.youId,
      ),
    ),
    paperLockProvider.overrideWith(() => V3A11yLock(lock)),
    // No PDF renderer unless a test injects one (pdfium is not in tests).
    v3PaperPdfRendererProvider.overrideWithValue(null),
    v3MorePapersProvider.overrideWithValue(
      AsyncData<List<LocalPaper>>([
        for (final p in f.papers)
          if (p.visibility == 'both' || p.ownerMemberId == viewerId) p,
      ]),
    ),
    v3DocFoldersProvider.overrideWithValue(
      AsyncData<List<LocalDocFolder>>(f.folders),
    ),
    v3PaperVersionsProvider.overrideWith(
      (ref, id) => Stream.value([
        for (final v in f.paperVersions)
          if (v.paperId == id) v,
      ]),
    ),
    v3PaperVersionFilesProvider.overrideWith(
      (ref, id) => Stream.value([
        for (final file in f.paperFiles)
          if (file.versionId == id) file,
      ]),
    ),
  ];
}

class _Media implements V3MoodMedia {
  @override
  Future<List<int>?> photo({required bool camera}) async => null;
  @override
  Future<bool> startRecording(String path) async => false;
  @override
  Future<void> stopRecording() async {}
  @override
  Future<void> play(String path) async {}
  @override
  Future<void> stopPlaying() async {}
  @override
  Stream<void> get playbackDone => const Stream<void>.empty();
}

class _Profile extends UserProfileNotifier {
  @override
  UserProfileState build() =>
      const UserProfileState(displayName: 'Saba', email: 'saba@example.com');
}

abstract final class _MemoryDb {
  static final AppDatabase instance = AppDatabase(NativeDatabase.memory());
}

final DateTime _exportNow = DateTime(2026, 12, 4, 10);

class _ExportBuilder extends CoveExportBuilder {
  final int rows;
  _ExportBuilder(this.rows)
    : super(
        db: _MemoryDb.instance,
        homeId: 'home_1',
        viewerId: 'user_saba',
        now: _exportNow,
      );
  @override
  Future<int> rowCount(ExportRange range) async => rows;
  @override
  Future<Uint8List> build(
    ExportRange range, {
    bool includePaperFiles = false,
    void Function(int done, int total)? onProgress,
    bool Function()? isCancelled,
  }) async => Uint8List(0);
}

List<Override> v3A11yExportOverrides(int rows) => [
  v3ExportBuilderProvider.overrideWithValue(_ExportBuilder(rows)),
  paperLockIsWebProvider.overrideWithValue(false),
  paperLockProvider.overrideWith(() => V3A11yLock(PaperLockState.locked)),
  homeClockNowProvider.overrideWithValue(_exportNow),
];

LocalListItem v3A11yTodo(String id) =>
    V3MoreFixture.today().items.firstWhere((i) => i.id == id);

/// The to-do item sheet for [item] as Saba's phone opens it.
Widget v3A11yTodoItemSheet(LocalListItem item, {List<LocalList>? lists}) =>
    V3TodoItemSheet(
      item: item,
      lists: lists ?? V3MoreFixture.today().lists,
      viewerId: V3MoreFixture.youId,
      partnerId: V3MoreFixture.ancyId,
      partnerName: 'Ancy',
      addedBy: 'you',
      today: DateTime(2026, 10, 21),
    );

/// The Add a paper sheet as the golden fills it.
Widget v3A11yAddPaper({bool filled = true}) => V3AddPaperSheet(
  initialFolderId: kV3A11yInsurance,
  initialName: filled ? 'Car insurance, 2027' : '',
  initialBoth: filled,
  initialPages: filled
      ? [
          PaperPick(
            Uint8List.fromList(utf8.encode('%PDF-1.7 placeholder')),
            photo: false,
          ),
        ]
      : const [],
);

List<A11ySurface> buildV3Phase8ScreenA11ySurfaces() {
  A11ySurface screen({
    required String id,
    required String title,
    required Widget Function() build,
    required List<Override> Function() overrides,
    Clock? clock,
    Future<void> Function(WidgetTester tester)? afterPump,
    Map<A11yCheckKey, String> skips = const <A11yCheckKey, String>{},
  }) => _v3MoreSurface(
    id: id,
    title: title,
    category: 'Screens',
    build: build,
    overrides: overrides,
    clock: clock,
    wrap: wrapInAppShellConstraint,
    afterPump: afterPump,
    skips: skips,
  );

  final today = V3MoreFixture.today();
  final insights = V3MoreFixture.moodInsights();
  List<Override> docs() => documentsGoldenOverrides(V3MoreFixture.today());
  List<Override> lock(PaperLockState s) =>
      documentsGoldenOverrides(V3MoreFixture.today(), lock: s);

  return <A11ySurface>[
    // --- More -------------------------------------------------------------
    screen(
      id: 'v3_more_page',
      title: 'V3MorePage (with data · 486:32987)',
      build: () => const V3MorePage(),
      overrides: () => v3A11yMoreOverrides(
        accounts: V3AccountFixtures.today(),
        more: today,
        keepTodayEntry: false,
      ),
    ),
    screen(
      id: 'v3_more_page_statement',
      title: 'V3MorePage (Statement check waiting)',
      build: () => const V3MorePage(),
      overrides: () => v3A11yMoreOverrides(
        accounts: V3AccountFixtures.statementIn(),
        more: today,
        keepTodayEntry: false,
      ),
    ),
    screen(
      id: 'v3_more_page_bottom',
      title: 'V3MorePage (Statement check · scrolled to Profile)',
      build: () => const V3MorePage(),
      overrides: () => v3A11yMoreOverrides(
        accounts: V3AccountFixtures.statementIn(),
        more: today,
      ),
      afterPump: v3A11yScrollTo(1.0),
    ),
    screen(
      id: 'v3_more_page_day_one',
      title: 'V3MorePage (Day one)',
      build: () => const V3MorePage(),
      overrides: () => v3A11yMoreOverrides(
        accounts: V3AccountFixtures.dayOne(),
        more: V3MoreFixture.dayOne(),
      ),
    ),
    // --- To-do ------------------------------------------------------------
    screen(
      id: 'v3_todo_general',
      title: 'V3TodoPage (General · 486:33064)',
      build: () => const V3TodoPage(hasBottomNav: false),
      overrides: () => todoGoldenOverrides(V3MoreFixture.today()),
    ),
    screen(
      id: 'v3_todo_goa_packing',
      title: 'V3TodoPage (Goa packing, progress · 486:33108)',
      build: () =>
          const V3TodoPage(initialListId: 'list_goa', hasBottomNav: false),
      overrides: () => todoGoldenOverrides(V3MoreFixture.today()),
    ),
    screen(
      id: 'v3_todo_goa_packing_bottom',
      title: 'V3TodoPage (Goa packing · scrolled to Done)',
      build: () =>
          const V3TodoPage(initialListId: 'list_goa', hasBottomNav: false),
      overrides: () => todoGoldenOverrides(V3MoreFixture.today()),
      afterPump: v3A11yScrollTo(1.0),
    ),
    screen(
      id: 'v3_todo_day_one',
      title: 'V3TodoPage (Day one · 486:36075)',
      build: () => const V3TodoPage(hasBottomNav: false),
      overrides: () => todoGoldenOverrides(V3MoreFixture.dayOne()),
    ),
    // --- Mood -------------------------------------------------------------
    screen(
      id: 'v3_mood_page',
      title: 'V3MoodPage (the frame · 486:33228)',
      build: () => const V3MoodPage(hasBottomNav: false),
      overrides: () => moodGoldenOverrides(moodFrameEntries()),
    ),
    screen(
      id: 'v3_mood_page_bottom',
      title: 'V3MoodPage (the frame · scrolled to This week)',
      build: () => const V3MoodPage(hasBottomNav: false),
      overrides: () => moodGoldenOverrides(moodFrameEntries()),
      afterPump: v3A11yScrollTo(1.0),
    ),
    screen(
      id: 'v3_mood_page_private',
      title: 'V3MoodPage (written, private, good things)',
      build: () => const V3MoodPage(hasBottomNav: false),
      overrides: () => moodGoldenOverrides([
        for (final e in today.moodEntries)
          e.date == _today ? e.copyWith(isShared: false) : e,
      ], goods: today.goodThings),
    ),
    screen(
      id: 'v3_mood_page_not_yet',
      title: 'V3MoodPage (not checked in today)',
      build: () => const V3MoodPage(hasBottomNav: false),
      overrides: () => moodGoldenOverrides([
        for (final e in today.moodEntries)
          if (!(e.date == _today && e.memberId == V3MoreFixture.youId)) e,
      ]),
    ),
    screen(
      id: 'v3_mood_page_past_day',
      title: 'V3MoodPage (a past day, read-only)',
      build: () =>
          V3MoodPage(date: DateTime(2026, 10, 19), hasBottomNav: false),
      overrides: () => moodGoldenOverrides(today.moodEntries),
    ),
    screen(
      id: 'v3_mood_day_one',
      title: 'V3MoodPage (Day one · 486:36124)',
      build: () => const V3MoodPage(hasBottomNav: false),
      overrides: () => moodGoldenOverrides(const []),
    ),
    screen(
      id: 'v3_mood_insights',
      title: 'V3MoodInsightsPage (the frame · 486:33348)',
      build: () => const V3MoodInsightsPage(hasBottomNav: false),
      overrides: () => v3A11yInsightsOverrides(
        insights.moodEntries,
        goods: insights.goodThings,
      ),
    ),
    screen(
      id: 'v3_mood_insights_bottom',
      title: 'V3MoodInsightsPage (scrolled to Stands out)',
      build: () => const V3MoodInsightsPage(hasBottomNav: false),
      overrides: () => v3A11yInsightsOverrides(
        insights.moodEntries,
        goods: insights.goodThings,
      ),
      afterPump: v3A11yScrollTo(1.0),
    ),
    screen(
      id: 'v3_mood_insights_not_enough',
      title: 'V3MoodInsightsPage (fewer than 3 check-ins)',
      build: () => const V3MoodInsightsPage(hasBottomNav: false),
      overrides: () => v3A11yInsightsOverrides([
        for (final e in today.moodEntries)
          if (e.memberId == V3MoreFixture.youId &&
              e.date.compareTo('2026-10-20') >= 0)
            e,
      ]),
    ),
    screen(
      id: 'v3_mood_insights_year',
      title: 'V3MoodInsightsPage (a year of check-ins)',
      build: () => const V3MoodInsightsPage(hasBottomNav: false),
      overrides: () => v3A11yInsightsOverrides(v3A11yYearOfMood()),
    ),
    // --- Documents --------------------------------------------------------
    screen(
      id: 'v3_documents_page',
      title: 'V3DocumentsPage (coming up, folders · 486:33563)',
      build: () => const V3DocumentsPage(hasBottomNav: false),
      overrides: docs,
    ),
    screen(
      id: 'v3_documents_page_bottom',
      title: 'V3DocumentsPage (scrolled to the folders)',
      build: () => const V3DocumentsPage(hasBottomNav: false),
      overrides: docs,
      afterPump: v3A11yScrollTo(1.0),
    ),
    screen(
      id: 'v3_documents_day_one',
      title: 'V3DocumentsPage (Day one · 486:36175)',
      build: () => const V3DocumentsPage(hasBottomNav: false),
      overrides: () => documentsGoldenOverrides(V3MoreFixture.dayOne()),
    ),
    screen(
      id: 'v3_documents_locked',
      title: 'V3DocumentsPage (lock gate: locked)',
      build: () => const V3DocumentsPage(hasBottomNav: false),
      overrides: () => lock(PaperLockState.locked),
    ),
    screen(
      id: 'v3_documents_no_screen_lock',
      title: 'V3DocumentsPage (lock gate: no screen lock)',
      build: () => const V3DocumentsPage(hasBottomNav: false),
      overrides: () => lock(PaperLockState.noScreenLock),
    ),
    screen(
      id: 'v3_documents_web',
      title: 'V3DocumentsPage (lock gate: web)',
      build: () => const V3DocumentsPage(hasBottomNav: false),
      overrides: () => lock(PaperLockState.web),
    ),
    screen(
      id: 'v3_edit_folders',
      title: 'V3EditFoldersPage (Edit folders · 692:46528)',
      build: () => const V3EditFoldersPage(hasBottomNav: false),
      overrides: docs,
    ),
    screen(
      id: 'v3_folder_insurance',
      title: 'V3FolderPage (Insurance · 486:33676)',
      build: () =>
          const V3FolderPage(folderId: kV3A11yInsurance, hasBottomNav: false),
      overrides: docs,
    ),
    screen(
      id: 'v3_paper_car_insurance',
      title: 'V3PaperView sheet (Car insurance · 486:33719)',
      build: () => paperSheetPreview('paper_car_insurance', name: 'Car insurance'),
      overrides: docs,
    ),
    screen(
      id: 'v3_paper_car_insurance_bottom',
      title: 'V3PaperView sheet (Car insurance · scrolled to the details)',
      build: () => paperSheetPreview('paper_car_insurance', name: 'Car insurance'),
      overrides: docs,
      afterPump: v3A11yScrollTo(1.0),
    ),
    screen(
      id: 'v3_paper_expired',
      title: 'V3PaperView sheet (Pollution certificate, ran out)',
      build: () => paperSheetPreview('paper_puc', name: 'Pollution certificate'),
      overrides: docs,
    ),
    screen(
      id: 'v3_paper_partner',
      title: "V3PaperView sheet (Car insurance on Ancy's phone)",
      build: () => paperSheetPreview('paper_car_insurance', name: 'Car insurance'),
      overrides: () => documentsGoldenOverrides(
        V3MoreFixture.today(),
        viewerId: V3MoreFixture.ancyId,
      ),
    ),
    // --- Profile and settings ---------------------------------------------
    screen(
      id: 'v3_profile_page',
      title: 'V3ProfilePage (486:11950)',
      build: () => const V3ProfilePage(),
      overrides: profileOverrides,
      clock: Clock.fixed(kProfileNow),
    ),
    screen(
      id: 'v3_profile_page_bottom',
      title: 'V3ProfilePage (scrolled to Your data)',
      build: () => const V3ProfilePage(),
      overrides: profileOverrides,
      clock: Clock.fixed(kProfileNow),
      afterPump: v3A11yScrollTo(1.0),
    ),
    screen(
      id: 'v3_profile_day_one',
      title: 'V3ProfilePage (nobody invited yet)',
      build: () => const V3ProfilePage(),
      overrides: () => profileOverrides(partner: null),
      clock: Clock.fixed(kProfileNow),
    ),
    screen(
      id: 'v3_profile_privacy',
      title: 'V3PrivacyPage (no frame)',
      build: () => const V3PrivacyPage(),
      overrides: profileOverrides,
      clock: Clock.fixed(kProfileNow),
    ),
    screen(
      id: 'v3_profile_reminders',
      title: 'V3RemindersPage (no frame)',
      build: () => const V3RemindersPage(),
      overrides: profileOverrides,
      clock: Clock.fixed(kProfileNow),
    ),
    screen(
      id: 'v3_profile_notifications',
      title: 'V3NotificationsPage (no frame)',
      build: () => const V3NotificationsPage(),
      overrides: profileOverrides,
      clock: Clock.fixed(kProfileNow),
    ),
    screen(
      id: 'v3_profile_backup',
      title: 'V3BackupPage (no frame)',
      build: () => const V3BackupPage(),
      overrides: profileOverrides,
      clock: Clock.fixed(kProfileNow),
    ),
    // --- Day one pages built in V3.8k --------------------------------------
    screen(
      id: 'v3_routines_day_one',
      title: 'V3RoutinesPage (Day one · 486:35973)',
      build: () => const V3RoutinesPage(hasBottomNav: false),
      overrides: () => routinesOverrides(sources: const V3TimeSources()),
      clock: Clock.fixed(kTimePageNow),
    ),
    screen(
      id: 'v3_habits_day_one',
      title: 'V3HabitsPage (Day one · 486:36024)',
      build: () => const V3HabitsPage(hasBottomNav: false),
      overrides: () => habitsOverrides(sources: const V3TimeSources()),
      clock: Clock.fixed(kTimePageNow),
    ),
    // --- Joining ------------------------------------------------------------
    screen(
      id: 'v3_join_welcome',
      title: 'V3WelcomeScreen (486:35319)',
      build: () => const V3WelcomeScreen(),
      overrides: () => joiningOverrides(JoinScript()),
    ),
    screen(
      id: 'v3_join_invite',
      title: 'V3InviteScreen (486:35379)',
      build: () => V3InviteScreen(payload: kJoinPayload),
      overrides: () => joiningOverrides(JoinScript()),
    ),
    screen(
      id: 'v3_join_accept',
      title: "V3JoinScreen (on Ancy's phone · 486:35448)",
      build: () => const V3JoinScreen(initialShowManualInput: true),
      overrides: () => joiningOverrides(JoinScript()),
    ),
    screen(
      id: 'v3_join_ancy_is_in',
      title: 'V3JoinedScreen (486:35512)',
      build: () => const V3JoinedScreen(name: 'Ancy'),
      overrides: () => joiningOverrides(JoinScript()),
    ),
  ];
}

List<A11ySurface> buildV3Phase8SheetA11ySurfaces() {
  A11ySurface sheet({
    required String id,
    required String title,
    required Widget Function() build,
    required List<Override> Function() overrides,
    Widget Function(Widget)? wrap,
    Clock? clock,
    Map<A11yCheckKey, String> skips = const <A11yCheckKey, String>{},
  }) => _v3MoreSurface(
    id: id,
    title: title,
    category: 'Sheets',
    build: build,
    overrides: overrides,
    clock: clock,
    wrap: wrap ?? wrapV3Phase7Sheet,
    skips: skips,
  );

  List<Override> todo() => todoGoldenOverrides(V3MoreFixture.today());
  // Edit folders reads the papers repository, which opens the database.
  List<Override> docs() => [
    ...documentsGoldenOverrides(V3MoreFixture.today()),
    appDatabaseProvider.overrideWithValue(_MemoryDb.instance),
  ];
  List<Override> mood() => [
    ...moodGoldenOverrides(moodFrameEntries()),
    v3MoodMediaProvider.overrideWithValue(_Media()),
  ];
  List<Override> profile() => [
    ...profileOverrides(),
    userProfileProvider.overrideWith(_Profile.new),
    appDatabaseProvider.overrideWithValue(_MemoryDb.instance),
  ];

  return <A11ySurface>[
    // --- To-do --------------------------------------------------------------
    sheet(
      id: 'v3_add_todo_general',
      title: 'V3AddTodoSheet (General · 486:33171)',
      build: () => const V3AddTodoSheet(
        initialListId: 'list_general',
        initialText: 'Buy Lyla and Cabo’s food',
      ),
      overrides: todo,
    ),
    sheet(
      id: 'v3_add_todo_a_list',
      title: 'V3AddTodoSheet (Groceries · 486:33197)',
      build: () => const V3AddTodoSheet(
        initialListId: 'list_groceries',
        initialText: 'Lyla and Cabo’s food',
      ),
      overrides: todo,
    ),
    sheet(
      id: 'v3_add_todo_empty',
      title: 'V3AddTodoSheet (empty)',
      build: () => const V3AddTodoSheet(initialListId: 'list_general'),
      overrides: todo,
    ),
    sheet(
      id: 'v3_todo_item_sheet',
      title: 'V3TodoItemSheet (Gas cylinder, yours, 5 min · no frame)',
      build: () => v3A11yTodoItemSheet(v3A11yTodo('todo_gas')),
      overrides: todo,
    ),
    sheet(
      id: 'v3_todo_item_sheet_ancy',
      title: "V3TodoItemSheet (Swimwear, Ancy's · no frame)",
      build: () => v3A11yTodoItemSheet(v3A11yTodo('todo_swimwear')),
      overrides: todo,
    ),
    sheet(
      id: 'v3_todo_new_list_sheet',
      title: 'V3TodoListNameSheet (New list · no frame)',
      build: () => const V3TodoListNameSheet(),
      overrides: todo,
    ),
    sheet(
      id: 'v3_todo_rename_list_sheet',
      title: 'V3TodoListNameSheet (Rename · no frame)',
      build: () => const V3TodoListNameSheet(initial: 'Goa packing'),
      overrides: todo,
    ),
    sheet(
      id: 'v3_todo_list_menu_sheet',
      title: 'V3TodoListMenuSheet (no frame)',
      build: () => const V3TodoListMenuSheet(listName: 'Goa packing'),
      overrides: todo,
    ),
    sheet(
      id: 'v3_todo_delete_list_sheet',
      title: 'V3TodoDeleteListSheet (no frame)',
      build: () => const V3TodoDeleteListSheet(
        listName: 'Goa packing',
        itemCount: 4,
        partnerName: 'Ancy',
      ),
      overrides: todo,
    ),
    // --- Mood ---------------------------------------------------------------
    sheet(
      id: 'v3_mood_photo_sheet',
      title: 'V3MoodPhotoSheet (no frame)',
      build: () => const V3MoodPhotoSheet(),
      overrides: mood,
    ),
    sheet(
      id: 'v3_mood_voice_sheet',
      title: 'V3MoodVoiceSheet (no frame)',
      build: () => V3MoodVoiceSheet(media: _Media(), path: 'voice.m4a'),
      overrides: mood,
    ),
    // --- Documents ----------------------------------------------------------
    sheet(
      id: 'v3_add_paper_sheet',
      title: 'V3AddPaperSheet (filled · 486:33795)',
      build: v3A11yAddPaper,
      overrides: docs,
    ),
    sheet(
      id: 'v3_add_paper_sheet_empty',
      title: 'V3AddPaperSheet (empty)',
      build: () => v3A11yAddPaper(filled: false),
      overrides: docs,
    ),
    sheet(
      id: 'v3_paper_choice_sheet',
      title: 'V3PaperChoiceSheet (Remind me · no frame)',
      build: () => const V3PaperChoiceSheet(
        title: 'Remind me',
        options: ['30 days before', '14 days before', '7 days before'],
        selected: 1,
      ),
      overrides: docs,
    ),
    sheet(
      id: 'v3_paper_text_sheet',
      title: 'V3PaperTextSheet (Rename · no frame)',
      build: () =>
          const V3PaperTextSheet(title: 'Rename', initial: 'Car insurance'),
      overrides: docs,
    ),
    sheet(
      id: 'v3_delete_paper_sheet',
      title: 'V3DeletePaperSheet (no frame)',
      build: () => const V3DeletePaperSheet(
        name: 'Car insurance',
        body: 'Its 3 pages go too.',
      ),
      overrides: docs,
    ),
    sheet(
      id: 'v3_documents_lock_gate_compact',
      title: 'V3DocumentsLockGate (compact, locked, inside a sheet)',
      wrap: wrapV3Phase7Card,
      build: () => V3DocumentsLockGate(
        compact: true,
        builder: (_) => const SizedBox.shrink(),
      ),
      overrides: () => documentsGoldenOverrides(
        V3MoreFixture.today(),
        lock: PaperLockState.locked,
      ),
    ),
    // --- Profile and settings -----------------------------------------------
    sheet(
      id: 'v3_edit_profile_sheet',
      title: 'V3EditProfileSheet (no frame)',
      build: () => const V3EditProfileSheet(),
      overrides: profile,
      clock: Clock.fixed(kProfileNow),
    ),
    sheet(
      id: 'v3_sign_out_sheet',
      title: 'V3ProfileConfirmSheet (Sign out? · 692:13488)',
      build: () => const V3ProfileConfirmSheet(
        question: 'Sign out?',
        name: 'Saba',
        line: 'Your Cove stays on Ancy’s phone. Sign back in with Google.',
        confirmLabel: 'Sign out',
      ),
      overrides: profile,
      clock: Clock.fixed(kProfileNow),
    ),
    sheet(
      id: 'v3_leave_home_sheet',
      title: 'V3ProfileConfirmSheet (Leave this Cove? · 692:13506)',
      build: () => const V3ProfileConfirmSheet(
        question: 'Leave this Cove?',
        name: 'You and Ancy',
        line: 'You stop sharing. This removes the key and access to this '
            'home from this phone. Ancy keeps the home.',
        confirmLabel: 'Leave',
      ),
      overrides: profile,
      clock: Clock.fixed(kProfileNow),
    ),
    sheet(
      id: 'v3_delete_everything_sheet',
      title: 'V3DeleteEverythingSheet (692:13524)',
      build: () => V3DeleteEverythingSheet(onDelete: (_) async {}),
      overrides: profile,
      clock: Clock.fixed(kProfileNow),
    ),
    // --- Export ---------------------------------------------------------------
    sheet(
      id: 'v3_export_sheet',
      title: 'V3ExportSheet (no frame)',
      build: () => const V3ExportSheet(),
      overrides: () => v3A11yExportOverrides(12),
      clock: Clock.fixed(_exportNow),
    ),
    sheet(
      id: 'v3_export_sheet_nothing',
      title: 'V3ExportSheet (nothing in the range)',
      build: () => const V3ExportSheet(),
      overrides: () => v3A11yExportOverrides(0),
      clock: Clock.fixed(_exportNow),
    ),
  ];
}
