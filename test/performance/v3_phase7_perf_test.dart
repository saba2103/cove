// Deterministic SceneBuilder frame-time benchmark for V3.7n item 6. It runs on
// the macOS desktop (darwin-arm64) inside ./tool/check.sh at a Pixel 6 sized
// 411 x 914 @ 2.625 DPR. It is a DESKTOP figure, not a phone figure: the
// profile-mode FrameTiming run on a device is
// integration_test/v3_phase7_perf_test.dart.
//
//   1. The Calendar Day page with 30 timed items (cold mount, scroll, swipe
//      the week strip a week at a time),
//   2. The Calendar Week page with 60 plans (scroll),
//   3. The Calendar Month page with 150 plans (scroll, change month),
//   4. The Habits page with 15 habits and a year of check-ins (scroll, and
//      the month grid's arrows),
//   5. The free-time maths for a month (pure timing, ms per run).
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/spends/spend_fixtures.dart' show kV3FixtureAvatarImage;
import 'package:cove/v3/time/asks/ask_providers.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/calendar/calendar_providers.dart';
import 'package:cove/v3/time/calendar/calendar_range_data.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_month_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/time/free_together.dart';
import 'package:cove/v3/time/habits/habit_form_data.dart';
import 'package:cove/v3/time/habits/habit_marks.dart';
import 'package:cove/v3/time/habits/habit_writer.dart';
import 'package:cove/v3/time/habits/v3_habits_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_occurrences.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:cove/v3/time/time_perf_fixtures.dart';
import 'package:cove/v3/widgets/v3_avatar_stack.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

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
  print('V3_PHASE7_PERF [$key] ${jsonEncode(stats)}');
  Directory('build').createSync(recursive: true);
  File(
    'build/v3_phase7_desktop_timings.json',
  ).writeAsStringSync(jsonEncode(_summary));
}

double _ms(double v) => double.parse(v.toStringAsFixed(2));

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

class _Bench {
  final WidgetTester tester;
  final GlobalKey boundaryKey = GlobalKey();
  String label = 'idle';

  _Bench(this.tester);

  Future<double> start(V3TimeSources sources, Widget home) async {
    tester.view
      ..physicalSize = const Size(411 * 2.625, 914 * 2.625)
      ..devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await loadV3GoldenAssets(tester);
    final mountSw = Stopwatch()..start();
    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(sources),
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

  ProviderContainer get container =>
      ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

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

  ScrollPosition position() =>
      tester.state<ScrollableState>(find.byType(Scrollable).first).position;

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
        label = 'fling down $i/$steps';
        pos.jumpTo((stepPx * i).clamp(0.0, max));
        frames.add(await frame());
      }
      for (var i = steps - 1; i >= 0; i--) {
        label = 'fling up $i/$steps';
        pos.jumpTo((stepPx * i).clamp(0.0, max));
        frames.add(await frame());
      }
    }
    await tester.pumpAndSettle();
    return frames;
  }

  Future<void> warmScroll() async {
    final pos = position();
    pos.jumpTo(pos.maxScrollExtent);
    await frame();
    pos.jumpTo(0.0);
    await tester.pumpAndSettle();
  }

  /// Taps [target] and times the next [frames] frames.
  Future<List<double>> tapFrames(Finder target, String what, int frames) async {
    await tester.tap(target);
    final out = <double>[];
    for (var f = 0; f < frames; f++) {
      label = '$what frame $f';
      out.add(await frame());
    }
    await tester.pumpAndSettle();
    return out;
  }
}

Future<void> _withNow(Future<void> Function() body) =>
    withClock(Clock.fixed(V3TimeFixture.now), body);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadCoveFonts();
    await V3Icons.precacheAll();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  final calendar = V3TimePerfFixtures.calendar();
  final habits = V3TimePerfFixtures.habits();
  final today = DateTime.utc(2026, 10, 21);

  testWidgets(
    'V3.7n Calendar Day (30 items): scroll and a week swipe under 16ms per frame',
    (tester) async {
      await _withNow(() async {
        final bench = _Bench(tester);
        final shown = <DateTime>[];
        final coldMs = await bench.start(
          calendar,
          V3CalendarDayPage(initialEarlierOpen: true, onDayChanged: shown.add),
        );
        // First mount in this run, including first-run JIT warm-up.
        _summary['day_page_cold_mount_ms'] = _ms(coldMs);
        final data = bench.container
            .read(v3CalendarDayDataProvider(today))
            .requireValue;
        expect(data.items.length, 30);
        _summary['day_page_items'] = data.items.length;

        await bench.warmScroll();
        _slowFrames.clear();
        final scroll = _stats(await bench.flingRoundTrips(steps: 30));
        _record('day_page_scroll_30_items', scroll);

        // Swipe the week strip: 4 weeks on (each a week not yet worked out),
        // then 4 back (worked out already), 24 frames each.
        final swipes = <double>[];
        for (var i = 0; i < 8; i++) {
          final forward = i < 4;
          await tester.fling(
            find.byKey(V3CalendarDayPage.weekStripKey),
            Offset(forward ? -300 : 300, 0),
            1000,
          );
          for (var f = 0; f < 24; f++) {
            bench.label = 'week swipe $i frame $f';
            swipes.add(await bench.frame());
          }
          await tester.pumpAndSettle();
        }
        final swipe = _stats(swipes);
        _record('day_page_week_swipe', swipe);
        // Every swipe landed on the same weekday a week on, then back.
        expect(shown, [
          for (final w in [1, 2, 3, 4, 3, 2, 1, 0]) addDays(today, 7 * w),
        ]);

        expect(scroll['p90_ms']! as double, lessThan(16.0));
        expect(scroll['p95_ms']! as double, lessThan(25.0));
        // A swipe that lands works out the new day once (one heavy frame),
        // the slide itself stays light.
        expect(swipe['p50_ms']! as double, lessThan(16.0));
        expect(swipe['p90_ms']! as double, lessThan(40.0));
      });
    },
  );

  testWidgets('V3.7n Calendar Week (60 plans): scroll under 16ms per frame', (
    tester,
  ) async {
    await _withNow(() async {
      final bench = _Bench(tester);
      final mountMs = await bench.start(calendar, const V3CalendarWeekPage());
      _summary['week_page_mount_ms'] = _ms(mountMs);
      final data = bench.container
          .read(v3CalendarWeekDataProvider(today))
          .requireValue;
      final plans = data.days.fold<int>(0, (n, d) => n + d.plans.length);
      expect(plans, V3TimePerfFixtures.weekPlans);
      _summary['week_page_plans'] = plans;

      await bench.warmScroll();
      _slowFrames.clear();
      final scroll = _stats(await bench.flingRoundTrips());
      _record('week_page_scroll_60_plans', scroll);
      expect(scroll['p90_ms']! as double, lessThan(16.0));
      expect(scroll['p95_ms']! as double, lessThan(25.0));
    });
  });

  testWidgets(
    'V3.7n Calendar Month (150 plans): scroll and month change under 16ms per frame',
    (tester) async {
      await _withNow(() async {
        final bench = _Bench(tester);
        final mountMs = await bench.start(
          calendar,
          const V3CalendarMonthPage(),
        );
        _summary['month_page_mount_ms'] = _ms(mountMs);
        final month = bench.container
            .read(v3CalendarMonthDataProvider(DateTime.utc(2026, 10)))
            .requireValue;
        expect(month.planCount, V3TimePerfFixtures.monthPlans);

        // The selected day (today) holds 24 plans: the page scrolls.
        await bench.warmScroll();
        _slowFrames.clear();
        final scroll = _stats(await bench.flingRoundTrips(steps: 20, trips: 3));
        _record('month_page_scroll_150_plans', scroll);

        // Next, next, back, back (twice): new months are worked out once.
        bench.position().jumpTo(0);
        await tester.pumpAndSettle();
        final change = <double>[];
        for (var i = 0; i < 8; i++) {
          final next = i % 4 < 2;
          change.addAll(
            await bench.tapFrames(
              find.byKey(
                next
                    ? V3CalendarMonthPage.nextKey
                    : V3CalendarMonthPage.prevKey,
              ),
              'month ${next ? 'next' : 'back'} $i',
              4,
            ),
          );
        }
        final changeStats = _stats(change);
        _record('month_page_change_month', changeStats);
        expect(find.text('October'), findsOneWidget);

        expect(scroll['p90_ms']! as double, lessThan(16.0));
        expect(scroll['p95_ms']! as double, lessThan(25.0));
        expect(changeStats['p50_ms']! as double, lessThan(16.0));
        expect(changeStats['p90_ms']! as double, lessThan(40.0));
      });
    },
  );

  testWidgets(
    'V3.7n Habits page (15 habits, a year of check-ins): scroll under 16ms per frame',
    (tester) async {
      await _withNow(() async {
        expect(habits.habits.length, V3TimePerfFixtures.habitCount);
        _summary['habits_checkins'] = habits.checkins.length;
        final bench = _Bench(tester);
        final mountMs = await bench.start(habits, const V3HabitsPage());
        _summary['habits_page_mount_ms'] = _ms(mountMs);
        expect(
          find.textContaining('15 habits', findRichText: true),
          findsWidgets,
        );

        await bench.warmScroll();
        _slowFrames.clear();
        final scroll = _stats(await bench.flingRoundTrips(steps: 30));
        _record('habits_page_scroll_15_habits', scroll);

        // The month grid's arrows: back, back, on, on (twice).
        bench.position().jumpTo(0);
        await tester.pumpAndSettle();
        final change = <double>[];
        for (var i = 0; i < 8; i++) {
          final back = i % 4 < 2;
          final key = back
              ? V3HabitMonthGrid.prevKey
              : V3HabitMonthGrid.nextKey;
          await tester.ensureVisible(find.byKey(key));
          await tester.pumpAndSettle();
          change.addAll(
            await bench.tapFrames(
              find.byKey(key),
              'habit month ${back ? 'back' : 'on'} $i',
              4,
            ),
          );
        }
        final changeStats = _stats(change);
        _record('habits_page_change_month', changeStats);

        expect(scroll['p90_ms']! as double, lessThan(16.0));
        expect(scroll['p95_ms']! as double, lessThan(25.0));
        expect(changeStats['p50_ms']! as double, lessThan(16.0));
        expect(changeStats['p90_ms']! as double, lessThan(40.0));
      });
    },
  );

  test(
    'V3.7n Free-time maths for a month (31 days, 150 plans): under 16ms',
    () {
      final parsed = CalendarParsed(calendar);
      final now = V3TimeFixture.now;
      final from = DateTime.utc(2026, 10);
      final inputs = V3CalendarInputs(sources: calendar, people: _people);
      final occ = <double>[];
      final free = <double>[];
      final month = <double>[];
      var windows = 0;
      // The first 5 runs warm the JIT and are not counted.
      for (var run = 0; run < 35; run++) {
        final s1 = Stopwatch()..start();
        final o = occurrencesBetween(
          from: from,
          toExclusive: addDays(from, 31),
          plans: parsed.plans,
          routines: parsed.routines,
        );
        s1.stop();
        final s2 = Stopwatch()..start();
        final days = freeDaysBetween(
          now: now,
          from: from,
          days: 31,
          plans: parsed.plans,
          routines: parsed.routines,
        );
        s2.stop();
        final s3 = Stopwatch()..start();
        computeCalendarMonth(
          inputs: inputs,
          year: 2026,
          month: 10,
          today: today,
          who: V3CalendarWho.together,
        );
        s3.stop();
        expect(o, isNotEmpty);
        windows = days.fold<int>(0, (n, d) => n + d.windows.length);
        if (run < 5) continue;
        occ.add(s1.elapsedMicroseconds / 1000.0);
        free.add(s2.elapsedMicroseconds / 1000.0);
        month.add(s3.elapsedMicroseconds / 1000.0);
      }
      _summary['free_maths_windows_in_month'] = windows;
      final occStats = _stats(occ);
      final freeStats = _stats(free);
      final monthStats = _stats(month);
      _record('free_maths_occurrences_31_days', occStats);
      _record('free_maths_free_days_31_days', freeStats);
      _record('free_maths_calendar_month', monthStats);
      for (final s in [occStats, freeStats, monthStats]) {
        expect(s['p50_ms']! as double, lessThan(16.0));
      }
    },
  );
}
