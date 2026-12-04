// Profile-mode FrameTiming benchmark for V3.8l item 4 (the V3.1g-fix
// methodology of integration_test/v3_home_perf_test.dart, as in V3.7n):
//   1. The To-do page with 300 items (scroll),
//   2. The Mood page with a year of check-ins (scroll, drag the ruler),
//   3. Mood insights with a year of check-ins (scroll),
//   4. Documents with 100 papers and the Insurance folder of 37 (scroll; the
//      lock is overridden to open),
//   5. The export of a year (ms per run, no frames).
//
// IMPORTANT: run ONLY on a dedicated test device or emulator, or pass
// `--keep-app-running` AFTER "Back up now" AND installing `app-release.apk`.
// Without `--keep-app-running`, `flutter drive` uninstalls `com.app.cove` when
// it finishes, which wipes the SQLite database and Android Keystore E2EE key on
// that device. Never point it at a phone that holds real data without
// `--keep-app-running`:
//   flutter drive --no-dds --keep-app-running \
//     --driver=test_driver/perf_driver.dart \
//     --target=integration_test/v3_phase8_perf_test.dart \
//     --profile -d <test_device_or_emulator_id>
import 'dart:async' show unawaited;
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/documents/documents_providers.dart';
import 'package:cove/v3/documents/paper_lock.dart';
import 'package:cove/v3/documents/v3_documents_page.dart';
import 'package:cove/v3/documents/v3_folder_page.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/more/export/cove_export.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/more_page_providers.dart';
import 'package:cove/v3/more/more_perf_fixtures.dart';
import 'package:cove/v3/more/more_writer.dart';
import 'package:cove/v3/more/mood/mood_providers.dart';
import 'package:cove/v3/more/mood/v3_mood_insights_page.dart';
import 'package:cove/v3/more/mood/v3_mood_page.dart';
import 'package:cove/v3/more/mood/v3_mood_widgets.dart';
import 'package:cove/v3/more/v3_todo_page.dart';
import 'package:cove/v3/widgets/v3_avatar_stack.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:integration_test/integration_test.dart';

double _percentile(List<double> sorted, double p) {
  if (sorted.isEmpty) return 0.0;
  final idx = ((sorted.length - 1) * p).round().clamp(0, sorted.length - 1);
  return double.parse(sorted[idx].toStringAsFixed(2));
}

Map<String, dynamic> _summarize(List<FrameTiming> timings) {
  if (timings.isEmpty) {
    return <String, dynamic>{'frames': 0};
  }
  List<double> ms(Duration Function(FrameTiming) pick) =>
      (timings.map((t) => pick(t).inMicroseconds / 1000.0).toList()..sort());
  final build = ms((t) => t.buildDuration);
  final raster = ms((t) => t.rasterDuration);
  final total = ms((t) => t.totalSpan);
  final over16 = total.where((v) => v > 16.7).length;
  return <String, dynamic>{
    'frames': timings.length,
    'build_p50_ms': _percentile(build, 0.50),
    'build_p90_ms': _percentile(build, 0.90),
    'build_p99_ms': _percentile(build, 0.99),
    'build_worst_ms': double.parse(build.last.toStringAsFixed(2)),
    'raster_p50_ms': _percentile(raster, 0.50),
    'raster_p90_ms': _percentile(raster, 0.90),
    'raster_p99_ms': _percentile(raster, 0.99),
    'raster_worst_ms': double.parse(raster.last.toStringAsFixed(2)),
    'total_p50_ms': _percentile(total, 0.50),
    'total_p90_ms': _percentile(total, 0.90),
    'total_p99_ms': _percentile(total, 0.99),
    'total_worst_ms': double.parse(total.last.toStringAsFixed(2)),
    'over_16_7ms_count': over16,
    'over_16_7ms_pct': double.parse(
      (over16 * 100.0 / total.length).toStringAsFixed(2),
    ),
  };
}

class _Auth extends AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() => const AsyncData<CoveUser?>(
    CoveUser(id: V3MoreFixture.youId, email: 'you@example.com'),
  );
}

class _HomeId extends ActiveHomeNotifier {
  @override
  String? build() => V3MoreFixture.homeId;
}

/// The Documents lock already open (the gate has its own tests).
class _Unlocked extends PaperLockController {
  @override
  PaperLockState build() => PaperLockState.unlocked;
}

/// Mood saves go nowhere.
class _NoMoodWriter extends MoreWriter {
  _NoMoodWriter(AppDatabase db)
    : super(
        db: db,
        dispatch: ({required eventType, required payload, homeId}) async {},
      );

  @override
  Future<void> saveMoodEntry(
    LocalMoodEntry entry, {
    List<String> goodThings = const <String>[],
  }) async {}
}

/// Fixture data only: the database is an empty one in memory, so nothing
/// reads or writes the phone's own data, and nothing is sent.
List<Override> _overrides(V3MoreFixture f, AppDatabase memory) => [
  appDatabaseProvider.overrideWithValue(memory),
  authProvider.overrideWith(_Auth.new),
  activeHomeIdProvider.overrideWith(_HomeId.new),
  homeClockNowProvider.overrideWithValue(V3MoreFixture.now),
  v3MoreShowUnshippedProvider.overrideWithValue(true),
  v3HomeHeaderProvider.overrideWithValue(
    const V3HomeHeaderData(
      viewer: V3AvatarPerson(name: 'Saba'),
      partner: V3AvatarPerson(name: 'Ancy'),
      currentUserId: V3MoreFixture.youId,
      partnerUserId: V3MoreFixture.ancyId,
    ),
  ),
  activeHomeListsProvider.overrideWithValue(
    AsyncData<List<LocalList>>(f.lists),
  ),
  activeHomeAllListItemsProvider.overrideWithValue(
    AsyncData<List<LocalListItem>>(f.items),
  ),
  v3MoodEntriesProvider.overrideWithValue(
    AsyncData<List<LocalMoodEntry>>(f.moodEntries),
  ),
  v3MoodGoodThingsProvider.overrideWith(
    (ref, id) => Stream.value([
      for (final g in f.goodThings)
        if (g.entryId == id) g,
    ]),
  ),
  v3MoodAttachmentsProvider.overrideWith(
    (ref, id) => Stream.value(const <LocalMoodAttachment>[]),
  ),
  v3MoodInsightGoodThingsProvider.overrideWith((ref, ids) {
    final want = ids.split('|').toSet();
    return Stream.value([
      for (final g in f.goodThings)
        if (want.contains(g.entryId)) g,
    ]);
  }),
  v3MoodWriterProvider.overrideWithValue(_NoMoodWriter(memory)),
  activeHomeHabitsProvider.overrideWith(
    (ref) => Stream.value(const <LocalHabit>[]),
  ),
  activeHomeAllHabitCheckinsProvider.overrideWith(
    (ref) => Stream.value(const <LocalHabitCheckin>[]),
  ),
  paperLockProvider.overrideWith(_Unlocked.new),
  v3MorePapersProvider.overrideWithValue(AsyncData<List<LocalPaper>>(f.papers)),
  v3DocFoldersProvider.overrideWithValue(
    AsyncData<List<LocalDocFolder>>(f.folders),
  ),
];

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets(
    'V3.8l profile FrameTiming benchmark: To-do (300), Mood and insights (a year), Documents (100 papers), export of a year (p99 < 16ms, > 16.7ms < 1%)',
    (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      await V3Icons.precacheAll();
      final memory = AppDatabase(NativeDatabase.memory());
      final todos = V3MorePerfFixtures.todos();
      final mood = V3MorePerfFixtures.moodYear();
      final papers = V3MorePerfFixtures.papers();

      Future<void> open(V3MoreFixture f, Widget home) async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: _overrides(f, memory),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: CoveTheme.lightTheme,
              home: Center(
                child: SizedBox(width: 411, height: 760, child: home),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      Finder pageScrollable(Key pageKey) => find
          .descendant(
            of: find.byKey(pageKey),
            matching: find.byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            ),
          )
          .first;

      Future<void> scrollRoundTrips(int trips, Finder scrollable) async {
        final pos = tester.state<ScrollableState>(scrollable).position;
        final target = math.min(pos.maxScrollExtent, 6000.0);
        for (var pass = 0; pass < trips; pass++) {
          unawaited(
            pos.animateTo(
              target,
              duration: const Duration(milliseconds: 800),
              curve: Curves.easeInOut,
            ),
          );
          await tester.pumpAndSettle();
          unawaited(
            pos.animateTo(
              0.0,
              duration: const Duration(milliseconds: 800),
              curve: Curves.easeInOut,
            ),
          );
          await tester.pumpAndSettle();
        }
      }

      Future<Map<String, dynamic>> measure(
        String key,
        Future<void> Function() body,
      ) async {
        final frames = <FrameTiming>[];
        void onTimings(List<FrameTiming> list) => frames.addAll(list);
        await binding.traceAction(() async {
          SchedulerBinding.instance.addTimingsCallback(onTimings);
          try {
            await body();
            await Future<void>.delayed(const Duration(milliseconds: 100));
          } finally {
            SchedulerBinding.instance.removeTimingsCallback(onTimings);
          }
        }, reportKey: key);
        return _summarize(frames);
      }

      Future<Map<String, dynamic>> scrolled(
        String key,
        V3MoreFixture f,
        Widget page,
        Key pageKey,
      ) async {
        await open(f, page);
        final s = pageScrollable(pageKey);
        await scrollRoundTrips(1, s); // warm-up, discarded
        return measure('v3_$key', () => scrollRoundTrips(3, s));
      }

      final report = <String, dynamic>{
        'todo_items': todos.items.length,
        'mood_entries': mood.moodEntries.length,
        'papers': papers.papers.length,
      };
      final insurance = defaultDocFolderId(V3MoreFixture.homeId, 'insurance');

      await withClock(Clock.fixed(V3MoreFixture.now), () async {
        report['todo_page_scroll'] = await scrolled(
          'todo_page_scroll',
          todos,
          const V3TodoPage(),
          V3TodoPage.pageKey,
        );
        report['mood_page_scroll'] = await scrolled(
          'mood_page_scroll',
          mood,
          const V3MoodPage(),
          V3MoodPage.pageKey,
        );
        report['mood_page_ruler_drag'] = await measure(
          'v3_mood_page_ruler_drag',
          () async {
            final ruler = tester.getRect(find.byKey(V3MoodControl.rulerKey));
            for (var i = 0; i < 4; i++) {
              await tester.timedDragFrom(
                i.isEven ? ruler.centerLeft : ruler.centerRight,
                Offset(i.isEven ? ruler.width : -ruler.width, 0),
                const Duration(milliseconds: 800),
              );
              await tester.pumpAndSettle();
            }
          },
        );
        report['mood_insights_scroll'] = await scrolled(
          'mood_insights_scroll',
          mood,
          const V3MoodInsightsPage(),
          V3MoodInsightsPage.pageKey,
        );
        report['documents_page_scroll'] = await scrolled(
          'documents_page_scroll',
          papers,
          const V3DocumentsPage(),
          V3DocumentsPage.pageKey,
        );
        report['folder_page_scroll'] = await scrolled(
          'folder_page_scroll',
          papers,
          V3FolderPage(folderId: insurance),
          V3FolderPage.pageKey,
        );
        await tester.pumpWidget(const SizedBox.shrink());
      });

      // 5. The export of a year, as the app runs it (SQLite and the zip in
      // background isolates), from a throwaway database in the temp folder.
      final dir = Directory.systemTemp.createTempSync('cove_perf_export_');
      final exportDb = AppDatabase(
        NativeDatabase.createInBackground(File('${dir.path}/perf.sqlite')),
      );
      try {
        await V3MorePerfFixtures.insertExportYear(exportDb);
        final builder = CoveExportBuilder(
          db: exportDb,
          homeId: V3MoreFixture.homeId,
          viewerId: V3MoreFixture.youId,
          now: V3MorePerfFixtures.exportNow,
          names: const {
            V3MoreFixture.youId: 'Saba',
            V3MoreFixture.ancyId: 'Ancy',
          },
        );
        final runs = <double>[];
        for (var run = 0; run < 13; run++) {
          final sw = Stopwatch()..start();
          await builder.build(ExportRange.thisYear);
          sw.stop();
          if (run >= 3) runs.add(sw.elapsedMicroseconds / 1000.0);
        }
        runs.sort();
        report['export_year_ms'] = <String, dynamic>{
          'runs': runs.length,
          'rows': await builder.rowCount(ExportRange.thisYear),
          'p50_ms': _percentile(runs, 0.5),
          'p90_ms': _percentile(runs, 0.9),
          'worst_ms': double.parse(runs.last.toStringAsFixed(2)),
        };
      } finally {
        await exportDb.close();
        await memory.close();
        dir.deleteSync(recursive: true);
      }

      (binding.reportData ??=
              <String, dynamic>{})['v3_phase8_profile_timings'] =
          report;
      // ignore: avoid_print
      print('V3_PHASE8_PROFILE_TIMINGS:${jsonEncode(report)}');

      for (final key in <String>[
        'todo_page_scroll',
        'mood_page_scroll',
        'mood_page_ruler_drag',
        'mood_insights_scroll',
        'documents_page_scroll',
        'folder_page_scroll',
      ]) {
        final summary = report[key] as Map<String, dynamic>;
        expect(summary['frames'] as int, greaterThan(10), reason: key);
        expect(
          summary['total_p99_ms'] as double,
          lessThan(16.0),
          reason: '$key p99 total must stay under 16ms after warm-up',
        );
        expect(
          summary['over_16_7ms_pct'] as double,
          lessThan(1.0),
          reason: '$key frames over 16.7ms must stay under 1%',
        );
      }
      final export = report['export_year_ms'] as Map<String, dynamic>;
      expect(export['p50_ms'] as double, lessThan(1000.0));
    },
  );
}
