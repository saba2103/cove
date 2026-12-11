// Frame-time benchmark for V3.19b item 7, on the V3.1g-fix method: every
// frame timed with the SceneBuilder at a Pixel 6 sized 411 x 914 @ 2.625 DPR.
// Documents with 12 folders and 40 papers (16 in the folder that opens):
// open a folder in place, close it, open the last one, close it. Plus a
// structure check: during the move the page above the stack and the papers
// are not rebuilt (the same widgets every frame).
// V3.19j item 6 adds, on the same method: Mood with a year of check-ins
// (the page that opens on insights, and the insights page, scrolled), To-do
// with 30 lists (switching lists, the chip strip, the list, Archived lists)
// and Accounts & cards with 12 accounts and 12 cards in each of the three
// views (scrolled).
// This is a DESKTOP figure (macOS, flutter test, debug JIT), not a phone
// figure. No device was used.
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:cove/v3/documents/v3_documents_stack.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/more_perf_fixtures.dart';
import 'package:cove/v3/more/mood/v3_mood_insights_page.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/todo_data.dart';
import 'package:cove/v3/more/todo_providers.dart';
import 'package:cove/v3/more/v3_todo_archived_page.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
import 'package:cove/v3/widgets/v3_page_header.dart';
import 'package:cove/v3/widgets/v3_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_documents_golden_test.dart' show documentsGoldenOverrides;
import '../golden/v3_mood_golden_test.dart' show moodGoldenOverrides;
import '../golden/v3_todo_page_golden_test.dart' show todoGoldenOverrides;

const String _home = V3MoreFixture.homeId;

final Map<String, Object> _summary = <String, Object>{
  'platform': 'macos_desktop_darwin_arm64_flutter_test_debug',
  'viewport': '411x914 @ 2.625 DPR',
  'note': 'desktop figure, not a phone; run beside other test runs',
};

double _r(double v) => double.parse(v.toStringAsFixed(2));

Map<String, num> _stats(List<double> samples) {
  final s = List<double>.from(samples)..sort();
  double pct(double p) => _r(s[((s.length - 1) * p).round()]);
  return {
    'frames': s.length,
    'p50_ms': pct(0.5),
    'p90_ms': pct(0.9),
    'worst_ms': _r(s.last),
    'over_16ms_count': s.where((v) => v >= 16.0).length,
  };
}

void _record(String key, Object value) {
  _summary[key] = value;
  // ignore: avoid_print
  print('V3_PHASE19_PERF [$key] ${jsonEncode(value)}');
  Directory('build').createSync(recursive: true);
  File('build/v3_phase19_desktop_timings.json').writeAsStringSync(jsonEncode(_summary));
}

/// A move's frames: the median and tail inside a frame, the worst loose for
/// a busy Mac (check.sh retries perf three times).
void _expectMove(String key, Map<String, num> s) {
  expect(s['p50_ms']! as double, lessThan(16.0), reason: key);
  expect(s['p90_ms']! as double, lessThan(25.0), reason: key);
  expect(s['worst_ms']! as double, lessThan(120.0), reason: key);
}

/// 12 folders (the eight, then four more) and 40 papers: 16 in Insurance,
/// the rest round the others; every third ends within 30 days.
V3MoreFixture _fixture() {
  final t = V3MoreFixture.today();
  final folders = [
    ...t.folders,
    for (var i = 0; i < 4; i++)
      LocalDocFolder(
        id: 'doc_folder:$_home:extra$i',
        homeId: _home,
        name: 'More papers $i',
        sortOrder: t.folders.length + i,
        isDefault: false,
      ),
  ];
  final added = DateTime(2025, 12, 2, 10);
  final papers = [
    for (var i = 0; i < 40; i++)
      LocalPaper(
        id: 'perf_paper_$i',
        homeId: _home,
        folderId: i < 16 ? defaultDocFolderId(_home, 'insurance') : folders[i % folders.length].id,
        name: 'Paper number $i',
        ownerMemberId: V3MoreFixture.youId,
        visibility: i % 5 == 0 ? 'justOwner' : 'both',
        endsOn: i % 3 == 0 ? '2026-11-${(i % 28 + 1).toString().padLeft(2, '0')}' : '2028-01-01',
        kind: i.isEven ? 'renews' : 'ends',
        remindDaysJson: jsonEncode(const [30, 7]),
        detailsJson: jsonEncode(const <String, Object?>{}),
        createdAt: added,
        updatedAt: added,
      ),
  ];
  return V3MoreFixture(
    lists: t.lists,
    items: t.items,
    moodEntries: t.moodEntries,
    goodThings: t.goodThings,
    moodAttachments: t.moodAttachments,
    folders: folders,
    papers: papers,
    paperVersions: const [],
    paperFiles: const [],
  );
}

class _Bench {
  final WidgetTester tester;
  final GlobalKey boundary = GlobalKey();
  _Bench(this.tester);

  Future<void> start() async {
    tester.view
      ..physicalSize = const Size(411, 914) * 2.625
      ..devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await loadV3GoldenAssets(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: documentsGoldenOverrides(_fixture()),
        child: RepaintBoundary(
          key: boundary,
          child: MediaQuery(
            data: const MediaQueryData(size: Size(411, 914), textScaler: TextScaler.linear(1.0)),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildV3GoldenTheme(),
              home: const V3ToastHost(child: V3DocumentsPage(hasBottomNav: false)),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  double _scene(Stopwatch sw) {
    final layer = (boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).debugLayer! as OffsetLayer;
    final builder = ui.SceneBuilder();
    layer.addToScene(builder);
    builder.build().dispose();
    return sw.elapsedMicroseconds / 1000.0;
  }

  /// The move's frames, 16 ms apart, from the tap until it settles.
  Future<List<double>> move(Future<void> Function() tap) async {
    await tap();
    final out = <double>[];
    while (out.isEmpty || tester.binding.hasScheduledFrame) {
      final sw = Stopwatch()..start();
      await tester.pump(const Duration(milliseconds: 16));
      out.add(_scene(sw));
      if (out.length > 200) break;
    }
    return out;
  }
}


/// A page on the same frame method: mounted at 411 x 914 @ 2.625, every
/// frame timed until the SceneBuilder has the scene.
class _Page {
  final WidgetTester tester;
  final GlobalKey boundary = GlobalKey();
  _Page(this.tester);

  Future<void> start(List<Override> overrides, Widget home) async {
    tester.view
      ..physicalSize = const Size(411, 914) * 2.625
      ..devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await loadV3GoldenAssets(tester);
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: overrides,
        child: RepaintBoundary(
          key: boundary,
          child: MediaQuery(
            data: const MediaQueryData(size: Size(411, 914), textScaler: TextScaler.linear(1.0)),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildV3GoldenTheme(),
              home: V3ToastHost(child: home),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<double> frame() async {
    final sw = Stopwatch()..start();
    await tester.pump(const Duration(milliseconds: 16));
    final layer = (boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).debugLayer! as OffsetLayer;
    final builder = ui.SceneBuilder();
    layer.addToScene(builder);
    builder.build().dispose();
    return sw.elapsedMicroseconds / 1000.0;
  }

  /// Frames from a tap until the page settles.
  Future<List<double>> move(Future<void> Function() tap) async {
    await tap();
    final out = <double>[];
    while (out.isEmpty || tester.binding.hasScheduledFrame) {
      out.add(await frame());
      if (out.length > 200) break;
    }
    return out;
  }

  ScrollPosition position(AxisDirection axis) => tester
      .state<ScrollableState>(
        find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == axis).first,
      )
      .position;

  /// One untimed pass (debug JIT warm-up), then two timed round trips in
  /// 96 px steps, never past the end.
  Future<Map<String, num>> scroll(String key, {AxisDirection axis = AxisDirection.down}) async {
    final pos = position(axis);
    final max = pos.maxScrollExtent;
    for (var y = 0.0; y < max; y += 96.0) {
      pos.jumpTo(y);
      await tester.pump(const Duration(milliseconds: 16));
    }
    pos.jumpTo(0);
    await tester.pumpAndSettle();
    final steps = (max / 96.0).ceil().clamp(1, 60);
    final out = <double>[];
    for (var t = 0; t < 2; t++) {
      for (var i = 1; i <= steps; i++) {
        pos.jumpTo((96.0 * i).clamp(0.0, max));
        out.add(await frame());
      }
      for (var i = steps - 1; i >= 0; i--) {
        pos.jumpTo((96.0 * i).clamp(0.0, max));
        out.add(await frame());
      }
    }
    await tester.pumpAndSettle();
    final s = {..._stats(out), 'extent_px': _r(max)};
    _record(key, s);
    _expectMove(key, s);
    return s;
  }
}

/// 30 to-do lists (6 to-dos each, every third done) and 8 archived ones.
V3MoreFixture _thirtyLists() {
  final t = V3MoreFixture.today();
  final created = DateTime(2026, 9, 1, 9);
  final lists = [
    for (var i = 0; i < 38; i++)
      LocalList(
        id: 'perf_list_$i',
        homeId: _home,
        name: i < 30 ? 'List number $i' : 'Old list $i',
        isArchived: i >= 30,
        createdAt: created.add(Duration(minutes: i)),
        createdBy: V3MoreFixture.youId,
        sortOrder: i,
      ),
  ];
  final items = [
    for (final l in lists)
      for (var j = 0; j < 6; j++)
        LocalListItem(
          id: '${l.id}_item_$j',
          homeId: _home,
          listId: l.id,
          title: 'To-do $j on ${l.name}',
          isCompleted: j % 3 == 2,
          completedAt: j % 3 == 2 ? created : null,
          completedBy: j % 3 == 2 ? V3MoreFixture.youId : null,
          createdAt: created.add(Duration(hours: j)),
          createdBy: j.isEven ? V3MoreFixture.youId : V3MoreFixture.ancyId,
          sortOrder: j,
        ),
  ];
  return V3MoreFixture(
    lists: lists,
    items: items,
    moodEntries: t.moodEntries,
    goodThings: t.goodThings,
    moodAttachments: t.moodAttachments,
    folders: t.folders,
    papers: t.papers,
    paperVersions: t.paperVersions,
    paperFiles: t.paperFiles,
  );
}

/// The passbooks household (4 accounts, 6 cards) grown to 12 accounts and
/// 12 cards, both people's.
V3AccountFixture _twelveAndTwelve() {
  final f = V3AccountFixtures.passbooks();
  final bank = f.accountById(V3AccountFixture.bank7781Id)!;
  final card = f.accounts.firstWhere((a) => a.kind == 'card');
  final banks = f.accounts.where((a) => a.kind == 'bank').length;
  final cards = f.accounts.where((a) => a.kind == 'card').length;
  final accounts = [
    ...f.accounts,
    for (var i = banks; i < 12; i++)
      bank.copyWith(
        id: 'perf_bank_$i',
        nickname: 'Bank $i',
        last4: (5100 + i).toString(),
        ownerUserId: i.isEven ? V3AccountFixture.partnerUserId : V3AccountFixture.viewerUserId,
      ),
    for (var i = cards; i < 12; i++)
      card.copyWith(
        id: 'perf_card_$i',
        nickname: 'Card $i',
        last4: (6100 + i).toString(),
        ownerUserId: i.isEven ? V3AccountFixture.partnerUserId : V3AccountFixture.viewerUserId,
      ),
  ];
  return V3AccountFixture(
    scenario: f.scenario,
    base: f.base,
    accounts: accounts,
    statementChecks: f.statementChecks,
    expenses: f.expenses,
    subscriptions: f.subscriptions,
    payments: f.payments,
    incomes: f.incomes,
    incomeAmounts: f.incomeAmounts,
    incomeReceipts: f.incomeReceipts,
  );
}

Future<void> _tapFolder(WidgetTester tester, String id) async {
  final r = tester.getRect(find.byKey(V3DocStack.folderKey(id)));
  await tester.tapAt(Offset(r.left + 200, r.top + 50));
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadCoveFonts();
    await V3Icons.precacheAll();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('V3.19b Documents (12 folders, 40 papers): open and close in place', (tester) async {
    await withClock(Clock.fixed(DateTime(2026, 10, 25, 9)), () async {
      final bench = _Bench(tester);
      await bench.start();
      final insurance = defaultDocFolderId(_home, 'insurance');
      const last = 'doc_folder:$_home:extra3';

      // One warm-up open and close (debug JIT), not counted.
      await _tapFolder(tester, insurance);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3DocumentsPage.backKey));
      await tester.pumpAndSettle();

      final open = await bench.move(() => _tapFolder(tester, insurance));
      expect(find.byKey(V3DocStack.paperRowKey('perf_paper_15')), findsOneWidget);
      _record('open_insurance_16_papers', _stats(open));
      _expectMove('open', _stats(open));

      // During a move nothing above the stack, and none of the papers, is
      // rebuilt: the same widgets every frame.
      await tester.tap(find.byKey(V3DocumentsPage.backKey));
      await tester.pump();
      final header = tester.widget(find.byType(V3PageHeader));
      final papers = tester.widget(find.byType(V3DocFolderPapers));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        if (find.byType(V3DocFolderPapers).evaluate().isEmpty) break;
        expect(tester.widget(find.byType(V3PageHeader)), same(header));
        expect(tester.widget(find.byType(V3DocFolderPapers)), same(papers));
      }
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.byKey(V3DocStack.folderKey(last)), 300, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      final openLast = await bench.move(() => _tapFolder(tester, last));
      _record('open_last_of_12', _stats(openLast));
      _expectMove('open last', _stats(openLast));

      final close = await bench.move(() => tester.tap(find.byKey(V3DocumentsPage.backKey)));
      _record('close_last_of_12', _stats(close));
      _expectMove('close', _stats(close));
    });
  });

  testWidgets('V3.19j Mood (a year of check-ins): the page that opens on insights, and insights, scrolled', (tester) async {
    await withClock(Clock.fixed(V3MoreFixture.now), () async {
      final f = V3MorePerfFixtures.moodYear();
      expect(f.moodEntries.length, V3MorePerfFixtures.moodDays * 2);
      final overrides = moodGoldenOverrides(f.moodEntries, goods: f.goodThings);
      final page = _Page(tester);
      await page.start(overrides, const V3MoodPage(hasBottomNav: false));
      expect(find.byKey(V3MoodInsightsPage.mostlyKey), findsOneWidget);
      await page.scroll('mood_page_year');
      await page.start(overrides, const V3MoodInsightsPage());
      await page.scroll('mood_insights_year');
    });
  });

  testWidgets('V3.19j To-do (30 lists, 8 archived): switch lists, the chips, the list, Archived lists', (tester) async {
    await withClock(Clock.fixed(V3MoreFixture.now), () async {
      final overrides = todoGoldenOverrides(_thirtyLists());
      final page = _Page(tester);
      await page.start(overrides, const V3TodoPage());
      expect(find.byKey(V3TodoPage.chipKey('perf_list_0')), findsOneWidget);
      await page.scroll('todo_30_lists_chip_strip', axis: AxisDirection.right);

      // Switch lists: bring the chip into view (not timed), then time the
      // switch from the tap; one warm-up switch first.
      final chips = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.right).first;
      Future<void> show(String id) async {
        await tester.scrollUntilVisible(find.byKey(V3TodoPage.chipKey(id)), 120, scrollable: chips);
        await tester.pumpAndSettle();
      }

      await show('perf_list_1');
      await tester.tap(find.byKey(V3TodoPage.chipKey('perf_list_1')));
      await tester.pumpAndSettle();
      final switches = <double>[];
      for (final id in ['perf_list_2', 'perf_list_15', 'perf_list_29']) {
        await show(id);
        switches.addAll(await page.move(() => tester.tap(find.byKey(V3TodoPage.chipKey(id)))));
        expect(find.byKey(V3TodoPage.rowKey('${id}_item_0')), findsOneWidget);
      }
      _record('todo_30_lists_switch', _stats(switches));
      _expectMove('todo switch', _stats(switches));

      final fixture = _thirtyLists();
      await page.start(
        [
          ...overrides,
          v3TodoArchivedListsProvider.overrideWithValue(
            AsyncData<List<V3ArchivedTodoList>>([
              for (final l in fixture.lists.where((l) => l.isArchived))
                V3ArchivedTodoList(list: l, done: 2, archivedAt: DateTime(2026, 10, 1)),
            ]),
          ),
        ],
        const V3TodoArchivedPage(),
      );
      expect(
        find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('v3_todo_archived_row_perf_list_')),
        findsWidgets,
      );
      final archived = page.position(AxisDirection.down).maxScrollExtent;
      _summary['todo_archived_8_extent_px'] = _r(archived);
      if (archived > 0) await page.scroll('todo_archived_8');
    });
  });

  testWidgets('V3.19j Accounts & cards (12 accounts, 12 cards): each of the three views, scrolled', (tester) async {
    final f = _twelveAndTwelve();
    expect(f.accounts.where((a) => a.kind == 'bank'), hasLength(12));
    expect(f.accounts.where((a) => a.kind == 'card'), hasLength(12));
    await withClock(Clock.fixed(f.now), () async {
      final page = _Page(tester);
      for (final view in V3View.values) {
        await page.start(
          [...f.providerOverrides(), v3ViewProvider.overrideWith(() => V3ViewController(view))],
          const V3AccountsAndCardsPage(hasBottomNav: false),
        );
        expect(find.byType(V3Passbook), findsWidgets);
        await page.scroll('accounts_12_12_${view.name}');
      }
    });
  });
}
