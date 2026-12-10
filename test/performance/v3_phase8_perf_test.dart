// Deterministic SceneBuilder frame-time benchmark for V3.8l item 4. It runs on
// the macOS desktop (darwin-arm64) inside ./tool/check.sh at a Pixel 6 sized
// 411 x 914 @ 2.625 DPR. It is a DESKTOP figure, not a phone figure: the
// profile-mode FrameTiming run on a device is
// integration_test/v3_phase8_perf_test.dart.
//
//   1. The To-do page with 300 items (cold mount, scroll),
//   2. The Mood page with a year of check-ins (mount, scroll),
//   3. Mood insights with a year of check-ins (mount, scroll),
//   4. Documents with 100 papers, and the Insurance folder with 37 of them
//      (mount, scroll; the lock is overridden to open),
//   5. The export of a year (CSV files and the zip, ms per run).
import 'dart:async' show Timer;
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:cove/v3/documents/v3_documents_stack.dart';
import 'package:cove/v3/documents/v3_folder_page.dart';
import 'package:cove/v3/more/export/cove_export.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/more_perf_fixtures.dart';
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/more/mood/v3_mood_insights_page.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/mood/v3_mood_widgets.dart';
import 'package:cove/v3/more/more_writer.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
import 'package:drift/native.dart';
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

Map<String, num> _stats(List<double> samples) {
  final sorted = List<double>.from(samples)..sort();
  double pct(double p) {
    final idx = ((sorted.length - 1) * p).round().clamp(0, sorted.length - 1);
    return double.parse(sorted[idx].toStringAsFixed(2));
  }

  return <String, num>{
    'frames': sorted.length,
    'p50_ms': pct(0.50),
    'p90_ms': pct(0.90),
    'p95_ms': pct(0.95),
    'p99_ms': pct(0.99),
    'worst_ms': double.parse(sorted.last.toStringAsFixed(2)),
    'over_16ms_count': sorted.where((ms) => ms >= 16.0).length,
  };
}

final Map<String, Object> _summary = <String, Object>{
  'platform': 'macos_desktop_darwin_arm64_scene_builder',
  'viewport': '411x914 @ 2.625 DPR',
};

final List<String> _slowFrames = <String>[];

void _record(String key, Map<String, num> stats) {
  _summary[key] = stats;
  _summary['${key}_frames_over_16ms'] = List<String>.of(_slowFrames);
  _slowFrames.clear();
  // ignore: avoid_print
  print('V3_PHASE8_PERF [$key] ${jsonEncode(stats)}');
  Directory('build').createSync(recursive: true);
  File(
    'build/v3_phase8_desktop_timings.json',
  ).writeAsStringSync(jsonEncode(_summary));
}

double _ms(double v) => double.parse(v.toStringAsFixed(2));

List<Override> _insightsOverrides(V3MoreFixture f) => [
  ...moodGoldenOverrides(f.moodEntries, goods: f.goodThings),
  v3MoodInsightGoodThingsProvider.overrideWith((ref, ids) {
    final want = ids.split('|').toSet();
    return Stream.value([
      for (final g in f.goodThings)
        if (want.contains(g.entryId)) g,
    ]);
  }),
  activeHomeHabitsProvider.overrideWith(
    (ref) => Stream.value(const <LocalHabit>[]),
  ),
  activeHomeAllHabitCheckinsProvider.overrideWith(
    (ref) => Stream.value(const <LocalHabitCheckin>[]),
  ),
];

/// Counts mood saves; writes nothing.
class _CountingWriter extends MoreWriter {
  int saves = 0;
  _CountingWriter()
    : super(
        db: AppDatabase(NativeDatabase.memory()),
        dispatch: ({required eventType, required payload, homeId}) async {},
      );

  @override
  Future<void> saveMoodEntry(
    LocalMoodEntry entry, {
    List<String> goodThings = const <String>[],
  }) async => saves++;
}

class _Bench {
  final WidgetTester tester;
  final GlobalKey boundaryKey = GlobalKey();
  String label = 'idle';

  _Bench(this.tester);

  /// Pumps [home] and returns the first frame's ms (mount, build, layout).
  Future<double> start(List<Override> overrides, Widget home) async {
    tester.view
      ..physicalSize = const Size(411 * 2.625, 914 * 2.625)
      ..devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await loadV3GoldenAssets(tester);
    final mountSw = Stopwatch()..start();
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: RepaintBoundary(
          key: boundaryKey,
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(411, 914),
              textScaler: TextScaler.linear(1.0),
            ),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildV3GoldenTheme(),
              home: home,
            ),
          ),
        ),
      ),
    );
    mountSw.stop();
    await tester.pumpAndSettle();
    return mountSw.elapsedMicroseconds / 1000.0;
  }

  void _scene(Stopwatch sw) {
    final boundary =
        boundaryKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    final layer = boundary.debugLayer! as OffsetLayer;
    final builder = ui.SceneBuilder();
    layer.addToScene(builder);
    builder.build().dispose();
    sw.stop();
    final ms = sw.elapsedMicroseconds / 1000.0;
    if (ms >= 16.0) _slowFrames.add('$label ${ms.toStringAsFixed(1)}ms');
  }

  Future<double> frame([
    Duration delta = const Duration(milliseconds: 16),
  ]) async {
    final sw = Stopwatch()..start();
    await tester.pump(delta);
    _scene(sw);
    return sw.elapsedMicroseconds / 1000.0;
  }

  /// The page's own (vertical) scroll view, not a chip strip.
  ScrollPosition position() => tester
      .state<ScrollableState>(
        find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
      )
      .position;

  Future<List<double>> flingRoundTrips({
    double stepPx = 96.0,
    int steps = 45,
    int trips = 2,
  }) async {
    final frames = <double>[];
    final pos = position();
    final max = pos.maxScrollExtent;
    for (var t = 0; t < trips; t++) {
      for (var i = 1; i <= steps; i++) {
        label = 'trip ${t + 1} down $i/$steps';
        pos.jumpTo((stepPx * i).clamp(0.0, max));
        frames.add(await frame());
      }
      for (var i = steps - 1; i >= 0; i--) {
        label = 'trip ${t + 1} up $i/$steps';
        pos.jumpTo((stepPx * i).clamp(0.0, max));
        frames.add(await frame());
      }
    }
    await tester.pumpAndSettle();
    return frames;
  }

  /// One untimed pass down and back (as the device run discards its first
  /// round trip): every row has been built once, so debug-mode JIT warm-up
  /// is not counted as a frame.
  Future<void> warmScroll() async {
    final pos = position();
    for (var y = 0.0; y < pos.maxScrollExtent; y += 96.0) {
      pos.jumpTo(y);
      await tester.pump(const Duration(milliseconds: 16));
    }
    pos.jumpTo(pos.maxScrollExtent);
    await frame();
    pos.jumpTo(0.0);
    await tester.pumpAndSettle();
  }

  /// Scrolls the page, records it under [key] and checks the Phase 7 bars.
  Future<void> scroll(String key, {int steps = 45, int trips = 2}) async {
    final pos = position();
    _summary['${key}_scroll_extent_px'] = _ms(pos.maxScrollExtent);
    await warmScroll();
    _slowFrames.clear();
    // Never step past the end: a step that does not move is not a frame.
    final fit = (pos.maxScrollExtent / 96.0).ceil().clamp(1, steps);
    final stats = _stats(await flingRoundTrips(steps: fit, trips: trips));
    _record(key, stats);
    expect(stats['p90_ms']! as double, lessThan(16.0), reason: key);
    expect(stats['p95_ms']! as double, lessThan(25.0), reason: key);
  }
}

Future<void> _withNow(Future<void> Function() body) =>
    withClock(Clock.fixed(V3MoreFixture.now), body);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadCoveFonts();
    await V3Icons.precacheAll();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('V3.8l To-do page (300 items): scroll under 16ms per frame', (
    tester,
  ) async {
    await _withNow(() async {
      final bench = _Bench(tester);
      final coldMs = await bench.start(
        todoGoldenOverrides(V3MorePerfFixtures.todos()),
        const V3TodoPage(),
      );
      // First mount in this run, including first-run JIT warm-up.
      _summary['todo_page_cold_mount_ms'] = _ms(coldMs);
      _summary['todo_items'] = V3MorePerfFixtures.todoCount;
      expect(find.byKey(V3TodoPage.rowKey('perf_todo_0')), findsOneWidget);
      // Rows are built lazily: far fewer than 300 exist at once.
      final built = find.byWidgetPredicate(
        (w) => w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('drag_perf_todo_'),
      );
      _summary['todo_rows_built_at_mount'] = built.evaluate().length;
      expect(built.evaluate().length, lessThan(40));
      // 300 rows at about 64 each: the page runs well past 6000 px.
      await bench.scroll('todo_page_scroll_300_items', steps: 120);
    });
  });

  testWidgets('V3.8l Mood page (a year of check-ins): scroll under 16ms', (
    tester,
  ) async {
    await _withNow(() async {
      final f = V3MorePerfFixtures.moodYear();
      expect(f.moodEntries.length, V3MorePerfFixtures.moodDays * 2);
      _summary['mood_entries'] = f.moodEntries.length;
      final bench = _Bench(tester);
      final writer = _CountingWriter();
      final mountMs = await bench.start(
        [
          ...moodGoldenOverrides(f.moodEntries, goods: f.goodThings),
          v3MoodWriterProvider.overrideWithValue(writer),
        ],
        const V3MoodPage(),
      );
      _summary['mood_page_mount_ms'] = _ms(mountMs);
      expect(find.byKey(V3MoodPage.mostlyKey), findsOneWidget);
      await bench.scroll('mood_page_scroll_year');

      // Drag the ruler end to end and back: each move redraws the page.
      final ruler = tester.getRect(find.byKey(V3MoodControl.rulerKey));
      final gesture = await tester.startGesture(ruler.centerLeft);
      final drag = <double>[];
      for (var i = 1; i <= 60; i++) {
        final dx = (i <= 30 ? i : 60 - i) * ruler.width / 30;
        bench.label = 'ruler drag $i';
        await gesture.moveTo(Offset(ruler.left + dx, ruler.center.dy));
        drag.add(await bench.frame());
      }
      await gesture.up();
      await tester.pumpAndSettle();
      _summary['mood_ruler_drag_writes'] = writer.saves;
      final dragStats = _stats(drag);
      _record('mood_page_ruler_drag', dragStats);
      expect(dragStats['p90_ms']! as double, lessThan(16.0));
      // One save for the whole drag, not one per move.
      expect(writer.saves, lessThanOrEqualTo(2));
    });
  });

  testWidgets(
    'V3.8l Mood insights (a year of check-ins): scroll under 16ms per frame',
    (tester) async {
      await _withNow(() async {
        final f = V3MorePerfFixtures.moodYear();
        final bench = _Bench(tester);
        final mountMs = await bench.start(
          _insightsOverrides(f),
          const V3MoodInsightsPage(),
        );
        _summary['mood_insights_mount_ms'] = _ms(mountMs);
        expect(find.byKey(V3MoodInsightsPage.mostlyKey), findsOneWidget);
        await bench.scroll('mood_insights_scroll_year');
      });
    },
  );

  testWidgets(
    'V3.8l Documents (100 papers) and a folder of 37: scroll under 16ms',
    (tester) async {
      await _withNow(() async {
        final f = V3MorePerfFixtures.papers();
        _summary['papers'] = f.papers.length;
        final bench = _Bench(tester);
        final mountMs = await bench.start(
          documentsGoldenOverrides(f),
          const V3DocumentsPage(),
        );
        _summary['documents_page_mount_ms'] = _ms(mountMs);
        expect(
          find.textContaining('${V3MorePerfFixtures.paperCount} papers'),
          findsWidgets,
        );
        expect(find.byKey(V3DocStack.stackKey), findsOneWidget);
        await bench.scroll('documents_page_scroll_100_papers');
      });
    },
  );

  testWidgets('V3.8l Insurance folder (37 papers): scroll under 16ms', (
    tester,
  ) async {
    await _withNow(() async {
      final bench = _Bench(tester);
      final mountMs = await bench.start(
        documentsGoldenOverrides(V3MorePerfFixtures.papers()),
        V3FolderPage(
          folderId: defaultDocFolderId(V3MoreFixture.homeId, 'insurance'),
        ),
      );
      _summary['folder_page_mount_ms'] = _ms(mountMs);
      expect(
        find.byKey(V3FolderPage.paperRowKey('perf_paper_0')),
        findsOneWidget,
      );
      await bench.scroll('folder_page_scroll_37_papers');
    });
  });

  test('V3.8l Export of a year: CSV files and the zip, ms per run', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await V3MorePerfFixtures.insertExportYear(db);
    final builder = CoveExportBuilder(
      db: db,
      homeId: V3MoreFixture.homeId,
      viewerId: V3MoreFixture.youId,
      now: V3MorePerfFixtures.exportNow,
      names: const {V3MoreFixture.youId: 'Saba', V3MoreFixture.ancyId: 'Ancy'},
      // In the app the zip is packed in a background isolate; here it runs
      // in line so its cost is counted.
      pack: (e) async => packZip(e),
    );

    final csvRuns = <double>[];
    final zipRuns = <double>[];
    var rows = 0;
    var zipBytes = 0;
    final perFile = <String, num>{};
    // The first 3 runs warm the JIT and are not counted.
    for (var run = 0; run < 13; run++) {
      final s1 = Stopwatch()..start();
      final lap = Stopwatch()..start();
      final steps = <double>[];
      final files = await builder.csvFiles(
        ExportRange.thisYear,
        onStep: (_, _) {
          steps.add(lap.elapsedMicroseconds / 1000.0);
          lap.reset();
        },
      );
      s1.stop();
      final s2 = Stopwatch()..start();
      final zip = await builder.build(ExportRange.thisYear);
      s2.stop();
      if (run < 3) continue;
      csvRuns.add(s1.elapsedMicroseconds / 1000.0);
      zipRuns.add(s2.elapsedMicroseconds / 1000.0);
      rows = files.values.fold<int>(0, (n, csv) => n + csvRowCount(csv));
      zipBytes = zip.length;
      if (run == 12) {
        var i = 0;
        for (final name in files.keys) {
          perFile['${name}_rows'] = csvRowCount(files[name]!);
          perFile['${name}_ms'] = _ms(steps[i++]);
        }
      }
    }
    _summary['export_year_rows'] = rows;
    _summary['export_year_zip_bytes'] = zipBytes;
    _summary['export_year_last_run_per_file'] = perFile;
    final csv = _stats(csvRuns);
    final zip = _stats(zipRuns);
    _record('export_year_csv_files', csv);
    _record('export_year_full_zip', zip);
    // 1460 spends, 12 bills, 144 payments, 28 incomes, 48 savings, 300
    // to-dos, 730 plans, 100 papers.
    expect(rows, 2822);
    expect(perFile['${ExportFiles.papers}_rows'], V3MorePerfFixtures.paperCount);
    expect(perFile['${ExportFiles.todos}_rows'], V3MorePerfFixtures.todoCount);
    // A sheet with a progress line, not a frame: well under a second.
    expect(zip['p50_ms']! as double, lessThan(1000.0));
  });

  test(
    'V3.8l Export of a year as the app runs it: the UI isolate never stalls a frame',
    () async {
      // As on the phone: SQLite in a background isolate, the zip packed in
      // another. A 1 ms timer on this (the UI) isolate measures the longest
      // stretch the export holds it, which is the frame a person would see
      // drop under the progress line.
      final dir = Directory.systemTemp.createTempSync('cove_perf_export_');
      final db = AppDatabase(
        NativeDatabase.createInBackground(File('${dir.path}/perf.sqlite')),
      );
      addTearDown(() async {
        await db.close();
        dir.deleteSync(recursive: true);
      });
      await V3MorePerfFixtures.insertExportYear(db);
      final builder = CoveExportBuilder(
        db: db,
        homeId: V3MoreFixture.homeId,
        viewerId: V3MoreFixture.youId,
        now: V3MorePerfFixtures.exportNow,
        names: const {
          V3MoreFixture.youId: 'Saba',
          V3MoreFixture.ancyId: 'Ancy',
        },
      );
      final runs = <double>[];
      final stalls = <double>[];
      for (var run = 0; run < 13; run++) {
        final tick = Stopwatch()..start();
        var longest = 0.0;
        final timer = Timer.periodic(const Duration(milliseconds: 1), (_) {
          final gap = tick.elapsedMicroseconds / 1000.0;
          if (gap > longest) longest = gap;
          tick.reset();
        });
        final sw = Stopwatch()..start();
        await builder.build(ExportRange.thisYear);
        sw.stop();
        timer.cancel();
        if (run < 3) continue;
        runs.add(sw.elapsedMicroseconds / 1000.0);
        stalls.add(longest);
      }
      final total = _stats(runs);
      final stall = _stats(stalls);
      _record('export_year_app_like_total', total);
      _record('export_year_ui_isolate_longest_stall', stall);
      expect(total['p50_ms']! as double, lessThan(1000.0));
      expect(stall['p50_ms']! as double, lessThan(16.0));
    },
  );
}
