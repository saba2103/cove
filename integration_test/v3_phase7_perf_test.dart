// Profile-mode FrameTiming benchmark for V3.7n item 6 (the V3.1g-fix
// methodology of integration_test/v3_home_perf_test.dart, as in V3.6j):
//   1. The Calendar Day page with 30 timed items (scroll, swipe a week),
//   2. The Calendar Week page with 60 plans (scroll),
//   3. The Calendar Month page with 150 plans (scroll, change month),
//   4. The Habits page with 15 habits and a year of check-ins (scroll),
//   5. The free-time maths for a month (ms per run, no frames).
//
// IMPORTANT: run ONLY on a dedicated test device or emulator, or pass
// `--keep-app-running` AFTER "Back up now" AND installing `app-release.apk`.
// Without `--keep-app-running`, `flutter drive` uninstalls `com.app.cove` when
// it finishes, which wipes the SQLite database and Android Keystore E2EE key on
// that device. Never point it at a phone that holds real data without
// `--keep-app-running`:
//   flutter drive --no-dds --keep-app-running \
//     --driver=test_driver/perf_driver.dart \
//     --target=integration_test/v3_phase7_perf_test.dart \
//     --profile -d <test_device_or_emulator_id>
import 'dart:async' show unawaited;
import 'dart:convert' show jsonEncode;
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/spends/spend_fixtures.dart' show kV3FixtureAvatarImage;
import 'package:cove/v3/time/asks/ask_providers.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/calendar/calendar_providers.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_month_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/time/free_together.dart';
import 'package:cove/v3/time/habits/habit_form_data.dart';
import 'package:cove/v3/time/habits/habit_writer.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:cove/v3/time/time_perf_fixtures.dart';
import 'package:cove/v3/widgets/v3_avatar_stack.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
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

class _NoGapWriter implements V3GapPlanWriter {
  @override
  Future<String> add({
    required String title,
    required DateTime start,
    required DateTime end,
    required String owner,
  }) async => 'perf_gap';

  @override
  Future<void> remove(String id) async {}
}

class _NoHabitWriter implements V3HabitWriter {
  @override
  Future<void> keep(LocalHabit habit, DateTime date, {required bool kept}) =>
      Future<void>.value();

  @override
  Future<void> pause(LocalHabit habit, DateTime? until) => Future<void>.value();

  @override
  Future<void> stop(LocalHabit habit, {required bool stopped}) =>
      Future<void>.value();

  @override
  Future<void> setRun(
    LocalHabit habit, {
    required String? startedOn,
    required DateTime? stoppedAt,
  }) => Future<void>.value();

  @override
  Future<String> save(
    HabitFormDraft draft, {
    LocalHabit? was,
    required DateTime startOn,
  }) async => 'perf_habit';
}

const V3TimePeople _people = V3TimePeople(
  viewerId: V3TimeFixture.youId,
  partnerId: V3TimeFixture.ancyId,
  partnerName: 'Ancy',
);

/// Fixture data only: nothing reads or writes the phone's database.
List<Override> _overrides(V3TimeSources sources) => [
  v3TimeSourcesProvider.overrideWithValue(AsyncValue.data(sources)),
  v3TimePeopleProvider.overrideWithValue(_people),
  v3HomeHeaderProvider.overrideWithValue(
    V3HomeHeaderData(
      viewer: V3AvatarPerson(
        name: 'Saba',
        imageProvider: kV3FixtureAvatarImage,
      ),
      partner: V3AvatarPerson(
        name: 'Ancy',
        imageProvider: kV3FixtureAvatarImage,
      ),
      currentUserId: V3TimeFixture.youId,
      partnerUserId: V3TimeFixture.ancyId,
    ),
  ),
  homeClockNowProvider.overrideWithValue(V3TimeFixture.now),
  v3TimeAsksProvider.overrideWith(
    (ref) => Stream.value(const <LocalTimeAsk>[]),
  ),
  v3CalendarBillsProvider.overrideWithValue(const <V3CalendarBill>[]),
  v3CalendarSpendsProvider.overrideWithValue(const <V3CalendarSpend>[]),
  v3GapPlanWriterProvider.overrideWithValue(_NoGapWriter()),
  v3HabitWriterProvider.overrideWithValue(_NoHabitWriter()),
];

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets(
    'V3.7n profile FrameTiming benchmark: Day (30 items), Week (60), Month (150 plans), Habits (15, a year of check-ins), free-time maths (p99 < 16ms, > 16.7ms < 1%)',
    (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      await V3Icons.precacheAll();
      final calendar = V3TimePerfFixtures.calendar();
      final habits = V3TimePerfFixtures.habits();

      Future<void> open(V3TimeSources sources, Widget home) async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: _overrides(sources),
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
            matching: find.byType(Scrollable),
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

      final report = <String, dynamic>{
        'month_plans': V3TimePerfFixtures.monthPlans,
        'week_plans': V3TimePerfFixtures.weekPlans,
        'habits': habits.habits.length,
        'habit_checkins': habits.checkins.length,
      };

      await withClock(Clock.fixed(V3TimeFixture.now), () async {
        // 1. Day page: scroll, then swipe the week strip.
        await open(calendar, const V3CalendarDayPage(initialEarlierOpen: true));
        final day = pageScrollable(V3CalendarDayPage.pageKey);
        await scrollRoundTrips(1, day); // warm-up, discarded
        report['day_page_scroll'] = await measure(
          'v3_day_page_scroll',
          () => scrollRoundTrips(3, day),
        );
        report['day_page_week_swipe'] = await measure(
          'v3_day_page_week_swipe',
          () async {
            for (var i = 0; i < 8; i++) {
              await tester.fling(
                find.byKey(V3CalendarDayPage.weekStripKey),
                Offset(i < 4 ? -300 : 300, 0),
                1000,
              );
              await tester.pumpAndSettle();
            }
          },
        );

        // 2. Week page.
        await open(calendar, const V3CalendarWeekPage());
        final week = pageScrollable(V3CalendarWeekPage.pageKey);
        await scrollRoundTrips(1, week);
        report['week_page_scroll'] = await measure(
          'v3_week_page_scroll',
          () => scrollRoundTrips(3, week),
        );

        // 3. Month page: scroll, then change month.
        await open(calendar, const V3CalendarMonthPage());
        final month = pageScrollable(V3CalendarMonthPage.pageKey);
        await scrollRoundTrips(1, month);
        report['month_page_scroll'] = await measure(
          'v3_month_page_scroll',
          () => scrollRoundTrips(3, month),
        );
        report['month_page_change_month'] = await measure(
          'v3_month_page_change_month',
          () async {
            for (var i = 0; i < 8; i++) {
              await tester.tap(
                find.byKey(
                  i % 4 < 2
                      ? V3CalendarMonthPage.nextKey
                      : V3CalendarMonthPage.prevKey,
                ),
              );
              await tester.pumpAndSettle();
            }
          },
        );

        // 4. Habits page.
        await open(habits, const V3HabitsPage());
        final habitsScroll = pageScrollable(V3HabitsPage.pageKey);
        await scrollRoundTrips(1, habitsScroll);
        report['habits_page_scroll'] = await measure(
          'v3_habits_page_scroll',
          () => scrollRoundTrips(3, habitsScroll),
        );

        // 5. Free-time maths for a month (31 days), ms per run.
        final parsed = CalendarParsed(calendar);
        final runs = <double>[];
        for (var run = 0; run < 25; run++) {
          final sw = Stopwatch()..start();
          freeDaysBetween(
            now: V3TimeFixture.now,
            from: DateTime.utc(2026, 10),
            days: 31,
            plans: parsed.plans,
            routines: parsed.routines,
          );
          sw.stop();
          if (run >= 5) runs.add(sw.elapsedMicroseconds / 1000.0);
        }
        runs.sort();
        report['free_maths_month_ms'] = <String, dynamic>{
          'runs': runs.length,
          'p50_ms': _percentile(runs, 0.5),
          'p90_ms': _percentile(runs, 0.9),
          'worst_ms': double.parse(runs.last.toStringAsFixed(2)),
        };
      });

      (binding.reportData ??=
              <String, dynamic>{})['v3_phase7_profile_timings'] =
          report;
      // ignore: avoid_print
      print('V3_PHASE7_PROFILE_TIMINGS:${jsonEncode(report)}');

      for (final key in <String>[
        'day_page_scroll',
        'day_page_week_swipe',
        'week_page_scroll',
        'month_page_scroll',
        'month_page_change_month',
        'habits_page_scroll',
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
      final maths = report['free_maths_month_ms'] as Map<String, dynamic>;
      expect(maths['p50_ms'] as double, lessThan(16.0));
    },
  );
}
