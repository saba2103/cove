// Frame-time benchmark for V3.17j item 6, on the V3.1g-fix method: every
// frame timed with the SceneBuilder at a Pixel 6 sized 411 x 914 @ 2.625 DPR.
// - The Day view (Time tab) with 30 timed items, Habits today and the
//   Routines line: open, scroll, swipe the Routines line;
// - The Week view with 60 plans: open, the week arrows;
// - The Month view with 150 plans: open, scroll, the month arrows.
// Plus a structure check: the Routines line's ticks are one painted layer
// (one CustomPainter), not a widget per tick.
// This is a DESKTOP figure (macOS, flutter test, debug JIT), not a phone
// figure. No device was used.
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
import 'package:cove/v3/time/calendar/routines_foot.dart';
import 'package:cove/v3/time/calendar/v3_calendar_day_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_month_page.dart';
import 'package:cove/v3/time/calendar/v3_calendar_week_page.dart';
import 'package:cove/v3/time/habits/habit_form_data.dart';
import 'package:cove/v3/time/habits/habit_writer.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:cove/v3/time/time_perf_fixtures.dart';
import 'package:cove/v3/widgets/v3_avatar_stack.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
import 'package:cove/v3/widgets/v3_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../v3/time/calendar_day_harness.dart';
import '../v3/time/routines_foot_harness.dart';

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
  print('V3_PHASE17_PERF [$key] ${jsonEncode(value)}');
  Directory('build').createSync(recursive: true);
  File(
    'build/v3_phase17_desktop_timings.json',
  ).writeAsStringSync(jsonEncode(_summary));
}

/// Steady frames (scroll, swipe): median and tail inside a frame, the worst
/// loose for a busy Mac (check.sh retries perf three times).
void _expectSteady(String key, Map<String, num> s) {
  expect(s['p50_ms']! as double, lessThan(16.0), reason: key);
  expect(s['p90_ms']! as double, lessThan(25.0), reason: key);
  expect(s['worst_ms']! as double, lessThan(120.0), reason: key);
}

/// A tap that changes what a page shows (V3.7n): the first frame works the
/// new range out once.
void _expectChange(String key, Map<String, num> s) {
  expect(s['p50_ms']! as double, lessThan(16.0), reason: key);
  expect(s['p90_ms']! as double, lessThan(40.0), reason: key);
  expect(s['worst_ms']! as double, lessThan(250.0), reason: key);
}

/// Opening a page (warm JIT): its first frames.
void _expectOpen(String key, Map<String, num> s) {
  expect(s['worst_ms']! as double, lessThan(400.0), reason: key);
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

/// The 150-plan calendar plus the first [habitCount] perf habits (a year of
/// check-ins each), so the Day view shows Habits today.
V3TimeSources _calendarWithHabits({int habitCount = 5}) {
  final c = V3TimePerfFixtures.calendar();
  final h = V3TimePerfFixtures.habits();
  final habits = h.habits.take(habitCount).toList();
  final ids = {for (final x in habits) x.id};
  return V3TimeSources(
    plans: c.plans,
    routines: c.routines,
    routineEvents: c.routineEvents,
    ticks: c.ticks,
    skips: c.skips,
    ownerOverrides: c.ownerOverrides,
    habits: habits,
    checkins: [
      for (final k in h.checkins)
        if (ids.contains(k.habitId)) k,
    ],
  );
}

class _Bench {
  final WidgetTester tester;
  final GlobalKey boundary = GlobalKey();
  late V3TimeSources _sources;
  late Widget _home;

  _Bench(this.tester);

  Widget _tree() => ProviderScope(
    overrides: _overrides(_sources),
    child: RepaintBoundary(
      key: boundary,
      child: MediaQuery(
        data: const MediaQueryData(
          size: Size(411, 914),
          textScaler: TextScaler.linear(1.0),
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          home: V3ToastHost(child: _home),
        ),
      ),
    ),
  );

  Future<void> start(V3TimeSources sources, Widget home) async {
    _sources = sources;
    _home = home;
    tester.view
      ..physicalSize = const Size(411, 914) * 2.625
      ..devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await loadV3GoldenAssets(tester);
    await tester.pumpWidget(_tree());
    await tester.pumpAndSettle();
  }

  /// Takes the page down and opens it again: the open's first [n] frames.
  Future<List<double>> reopen({int n = 6}) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    final out = <double>[];
    final sw = Stopwatch()..start();
    await tester.pumpWidget(_tree());
    out.add(_scene(sw));
    out.addAll(await frames(n - 1));
    await tester.pumpAndSettle();
    return out;
  }

  ProviderContainer get container =>
      ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

  double _scene(Stopwatch sw) {
    final layer =
        (boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary)
                .debugLayer!
            as OffsetLayer;
    final builder = ui.SceneBuilder();
    layer.addToScene(builder);
    builder.build().dispose();
    return sw.elapsedMicroseconds / 1000.0;
  }

  Future<List<double>> frames(int n) async {
    final out = <double>[];
    for (var i = 0; i < n; i++) {
      final sw = Stopwatch()..start();
      await tester.pump(const Duration(milliseconds: 16));
      out.add(_scene(sw));
    }
    return out;
  }

  ScrollPosition position() =>
      tester.state<ScrollableState>(find.byType(Scrollable).first).position;

  /// Jumps down and up the page in [stepPx] steps, a frame each.
  Future<List<double>> scrollTrips({
    double stepPx = 96,
    int steps = 30,
    int trips = 2,
  }) async {
    final out = <double>[];
    final pos = position();
    final max = pos.maxScrollExtent;
    for (var t = 0; t < trips; t++) {
      for (var i = 1; i <= steps; i++) {
        pos.jumpTo((stepPx * i).clamp(0.0, max));
        out.addAll(await frames(1));
      }
      for (var i = steps - 1; i >= 0; i--) {
        pos.jumpTo((stepPx * i).clamp(0.0, max));
        out.addAll(await frames(1));
      }
    }
    await tester.pumpAndSettle();
    return out;
  }

  Future<List<double>> tapFrames(Finder target, int n) async {
    await tester.tap(target);
    final out = await frames(n);
    await tester.pumpAndSettle();
    return out;
  }
}

Future<void> _withNow(Future<void> Function() body) =>
    withClock(Clock.fixed(V3TimeFixture.now), body);

final DateTime _today = DateTime.utc(2026, 10, 21);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadCoveFonts();
    await V3Icons.precacheAll();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('V3.17j Day view (30 items, Habits today, the Routines line): '
      'open, scroll, swipe the line', (tester) async {
    await _withNow(() async {
      final bench = _Bench(tester);
      await bench.start(
        _calendarWithHabits(),
        const V3CalendarDayPage(hasBottomNav: false),
      );
      final data = bench.container
          .read(v3CalendarDayDataProvider(_today))
          .requireValue;
      final timed = data.items.length;
      expect(timed, greaterThanOrEqualTo(30));
      expect(data.habitsToday, isNotEmpty);
      expect(data.routineStops, isNotEmpty);
      expect(find.byKey(V3CalendarDayPage.habitsTodayKey), findsOneWidget);
      expect(find.byKey(V3CalendarDayPage.routinesFootKey), findsOneWidget);

      await bench.reopen(); // warm
      final open = _stats(await bench.reopen());

      await bench.scrollTrips(); // warm
      final scroll = _stats(await bench.scrollTrips());

      // The Routines line at the foot: swipe it left and right.
      await tester.ensureVisible(find.byKey(V3RoutinesFoot.lineKey));
      await tester.pumpAndSettle();
      final line = find.byKey(V3RoutinesFoot.lineKey);
      final lineScroll = find.descendant(
        of: line,
        matching: find.byType(Scrollable),
      );
      final linePos = tester.state<ScrollableState>(lineScroll).position;
      Future<List<double>> swipeRound() async {
        final out = <double>[];
        linePos.jumpTo(0);
        await tester.pumpAndSettle();
        for (final dx in const [-60.0, -60.0, -60.0, 60.0, 60.0, 60.0]) {
          await tester.drag(line, Offset(dx, 0));
          out.addAll(await bench.frames(4));
        }
        await tester.fling(line, const Offset(-300, 0), 1500);
        out.addAll(await bench.frames(20));
        await tester.pumpAndSettle();
        await tester.fling(line, const Offset(300, 0), 1500);
        out.addAll(await bench.frames(20));
        await tester.pumpAndSettle();
        return out;
      }

      await swipeRound(); // warm
      final swipe = _stats([...await swipeRound(), ...await swipeRound()]);
      expect(linePos.maxScrollExtent, greaterThan(0));

      _record('day_open', {
        ...open,
        'timed_items': timed,
        'habits_today': data.habitsToday.length,
        'routine_stops': data.routineStops.length,
      });
      _record('day_scroll', scroll);
      _record('day_routines_line_swipe', swipe);
      expect(tester.takeException(), isNull);
      _expectOpen('day open', open);
      _expectSteady('day scroll', scroll);
      _expectSteady('day routines line swipe', swipe);
    });
  });

  testWidgets('V3.17j Week view (60 plans): open, the week arrows', (
    tester,
  ) async {
    await _withNow(() async {
      final bench = _Bench(tester);
      await bench.start(
        _calendarWithHabits(),
        const V3CalendarWeekPage(hasBottomNav: false),
      );
      final week = bench.container
          .read(v3CalendarWeekDataProvider(_today))
          .requireValue;
      final plans = week.days.fold<int>(0, (n, d) => n + d.plans.length);
      expect(plans, V3TimePerfFixtures.weekPlans);

      await bench.reopen(); // warm
      final open = _stats(await bench.reopen());

      // Next, next, back, back, back, back, next, next: next weeks, last
      // weeks and back to this one.
      Future<List<double>> arrows() async {
        final out = <double>[];
        for (final next in const [
          true, true, false, false, false, false, true, true, //
        ]) {
          await tester.ensureVisible(
            find.byKey(
              next ? V3CalendarWeekPage.nextKey : V3CalendarWeekPage.prevKey,
            ),
          );
          await tester.pumpAndSettle();
          out.addAll(
            await bench.tapFrames(
              find.byKey(
                next ? V3CalendarWeekPage.nextKey : V3CalendarWeekPage.prevKey,
              ),
              6,
            ),
          );
        }
        return out;
      }

      await arrows(); // warm
      final step = _stats([...await arrows(), ...await arrows()]);
      expect(find.byKey(V3CalendarWeekPage.dateKey(_today)), findsOneWidget);

      _record('week_open', {...open, 'plans': plans});
      _record('week_arrows', step);
      expect(tester.takeException(), isNull);
      _expectOpen('week open', open);
      _expectChange('week arrows', step);
    });
  });

  testWidgets('V3.17j Month view (150 plans): open, scroll, the month arrows', (
    tester,
  ) async {
    await _withNow(() async {
      final bench = _Bench(tester);
      await bench.start(
        _calendarWithHabits(),
        const V3CalendarMonthPage(hasBottomNav: false),
      );
      final month = bench.container
          .read(v3CalendarMonthDataProvider(DateTime.utc(2026, 10)))
          .requireValue;
      expect(month.planCount, V3TimePerfFixtures.monthPlans);

      await bench.reopen(); // warm
      final open = _stats(await bench.reopen());

      await bench.scrollTrips(steps: 20); // warm
      final scroll = _stats(await bench.scrollTrips(steps: 20, trips: 3));

      bench.position().jumpTo(0);
      await tester.pumpAndSettle();
      Future<List<double>> arrows() async {
        final out = <double>[];
        for (final next in const [true, true, false, false]) {
          out.addAll(
            await bench.tapFrames(
              find.byKey(
                next
                    ? V3CalendarMonthPage.nextKey
                    : V3CalendarMonthPage.prevKey,
              ),
              6,
            ),
          );
        }
        return out;
      }

      await arrows(); // warm
      final step = _stats([...await arrows(), ...await arrows()]);
      expect(find.text('October'), findsOneWidget);

      _record('month_open', {...open, 'plans': month.planCount});
      _record('month_scroll', scroll);
      _record('month_arrows', step);
      expect(tester.takeException(), isNull);
      _expectOpen('month open', open);
      _expectSteady('month scroll', scroll);
      _expectChange('month arrows', step);
    });
  });

  group('V3.17j the Routines line\'s ticks are one painted layer', () {
    Future<({int tickPainters, int paintsOutsideStops, int stops})> line(
      WidgetTester tester,
      int n,
    ) async {
      SharedPreferences.setMockInitialValues(calendarPrefs());
      tester.view
        ..physicalSize = const Size(393, 3200) * 2
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final at = routinesFootNow(5);
      await withClock(Clock.fixed(at), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: calendarDayOverrides(
              now: at,
              sources: AsyncValue.data(manyRoutinesSources(n)),
            ),
            child: const MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(size: Size(393, 3200)),
                child: V3ToastHost(
                  child: V3CalendarDayPage(hasBottomNav: false),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      });
      final lineFinder = find.byKey(V3RoutinesFoot.lineKey);
      expect(lineFinder, findsOneWidget);
      final paints = find
          .descendant(of: lineFinder, matching: find.byType(CustomPaint))
          .evaluate()
          .map((e) => e.widget as CustomPaint)
          .toList();
      bool isStop(Element e) {
        final k = e.widget.key;
        return k is ValueKey<String> &&
            k.value.startsWith('v3_routines_foot_stop_');
      }

      final stopElements = find
          .descendant(of: lineFinder, matching: find.byElementPredicate(isStop))
          .evaluate()
          .toList();
      var insideStops = 0;
      for (final s in stopElements) {
        insideStops += find
            .descendant(
              of: find.byElementPredicate((e) => identical(e, s)),
              matching: find.byType(CustomPaint),
            )
            .evaluate()
            .length;
      }
      return (
        tickPainters: paints
            .where((p) => p.painter.runtimeType.toString() == '_TicksPainter')
            .length,
        paintsOutsideStops: paints.length - insideStops,
        stops: stopElements.length,
      );
    }

    testWidgets(
      '3 routines and 12 routines: one tick painter, no tick widgets',
      (tester) async {
        final few = await line(tester, 3);
        await tester.pumpWidget(const SizedBox());
        final many = await line(tester, 12);
        expect(few.stops, 3);
        expect(many.stops, 12);
        expect(few.tickPainters, 1);
        expect(many.tickPainters, 1);
        // Painted layers outside the stops (the ticks, the + circle) do not
        // grow with the routines.
        expect(many.paintsOutsideStops, few.paintsOutsideStops);
        _record('routines_line_tick_layers', {
          'routines_3_tick_painters': few.tickPainters,
          'routines_12_tick_painters': many.tickPainters,
          'routines_3_custom_paints_outside_stops': few.paintsOutsideStops,
          'routines_12_custom_paints_outside_stops': many.paintsOutsideStops,
        });
      },
    );
  });
}
