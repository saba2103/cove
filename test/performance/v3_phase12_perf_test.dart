// Frame-time benchmark for V3.12l item 5, on the V3.1g-fix method: every
// frame timed with the SceneBuilder at a Pixel 6 sized 411 x 914 @ 2.625 DPR.
// - Home with the four new widgets (Mood, Documents, Routines, Free together)
//   and 3 photos, the carousel running (frames across one slide);
// - the Welcome wheel turning on its own;
// - the launch (motion A, the hold) and the flight into Home with the rise;
// - the missed stack with 5 missed, the next card brought up from the edge.
// This is a DESKTOP figure (macOS, flutter test, debug JIT), not a phone
// figure. No device was used (see build/reports/V3.12l.md).
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_gate.dart' show coveAppReadyProvider;
import 'package:cove/v3/home/home_widget_registry.dart';
import 'package:cove/v3/home/v3_home_layout_controller.dart';
import 'package:cove/v3/home/v3_home_missed_stack_data.dart';
import 'package:cove/v3/home/v3_home_more_widgets_data.dart';
import 'package:cove/v3/home/v3_home_time_widgets_data.dart';
import 'package:cove/v3/home/widgets/missed_stack.dart';
import 'package:cove/v3/joining/v3_welcome_screen.dart';
import 'package:cove/v3/joining/v3_welcome_wheel.dart';
import 'package:cove/v3/launch/v3_launch.dart';
import 'package:cove/v3/launch/v3_launch_handoff.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';
import '../golden/v3_home_golden_test.dart'
    show buildPopulatedHomeOverrides, createSharedHomePhotoFixture, kHomeEveningClock;
import '../v3/joining_harness.dart';

final Map<String, Object> _summary = <String, Object>{
  'platform': 'macos_desktop_darwin_arm64_flutter_test_debug',
  'viewport': '411x914 @ 2.625 DPR',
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

void _record(String key, Map<String, num> value) {
  _summary[key] = value;
  // ignore: avoid_print
  print('V3_PHASE12_PERF [$key] ${jsonEncode(value)}');
  Directory('build').createSync(recursive: true);
  File('build/v3_phase12_desktop_timings.json').writeAsStringSync(jsonEncode(_summary));
}

void _expectSmooth(String key, Map<String, num> stats) {
  expect(stats['p90_ms']! as double, lessThan(16.0), reason: key);
}

Future<List<double>> _frames(WidgetTester tester, GlobalKey boundary, int n) async {
  final out = <double>[];
  for (var i = 0; i < n; i++) {
    final sw = Stopwatch()..start();
    await tester.pump(const Duration(milliseconds: 16));
    final layer = (boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).debugLayer! as OffsetLayer;
    final builder = ui.SceneBuilder();
    layer.addToScene(builder);
    builder.build().dispose();
    out.add(sw.elapsedMicroseconds / 1000.0);
  }
  return out;
}

void _phone(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(411 * 2.625, 914 * 2.625)
    ..devicePixelRatio = 2.625
    ..padding = const FakeViewPadding(top: 24 * 2.625);
  addTearDown(tester.view.reset);
}

Future<void> _app(
  WidgetTester tester,
  GlobalKey boundary,
  List<Override> overrides,
  Widget home, {
  TransitionBuilder? builder,
  GlobalKey<NavigatorState>? nav,
}) async {
  _phone(tester);
  await loadV3GoldenAssets(tester);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          navigatorKey: nav,
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          builder: builder,
          home: home,
        ),
      ),
    ),
  );
}

/// The default Home plus the four new widgets, as a 3.1 phone holds it after
/// Add a widget.
class _FourNewWidgetsLayout extends V3HomeLayoutNotifier {
  @override
  HomeLayoutState build() => HomeLayoutState(
    items: [
      ...HomeLayoutState.defaultItems(),
      for (final k in const [
        HomeWidgetKind.mood,
        HomeWidgetKind.documents,
        HomeWidgetKind.routines,
        HomeWidgetKind.freeTogether,
      ])
        HomeLayoutItem(kind: k, size: HomeWidgetSize.half),
    ],
    hasPersistedRow: true,
  );
}

const _saba = V3AvatarPerson(name: 'Saba');
const _ancy = V3AvatarPerson(name: 'Ancy');

List<Override> _fourWidgetData() => [
  v3HomeLayoutProvider.overrideWith(_FourNewWidgetsLayout.new),
  v3MoodWidgetDataProvider.overrideWithValue(
    const V3MoodWidgetData(viewer: _saba, partner: _ancy, myLevel: 4, partnerLevel: 4),
  ),
  v3DocumentsWidgetDataProvider.overrideWithValue(
    V3DocumentsWidgetData(
      papers: 3,
      dueSoon: 2,
      nextName: 'Car insurance',
      nextDate: DateTime.utc(2026, 11, 22),
      nextDaysLeft: 32,
      nextVerbCaps: 'RENEWS',
    ),
  ),
  v3RoutinesWidgetDataProvider.overrideWithValue(
    buildRoutinesWidgetData(
      hasRoutines: true,
      left: const [
        V3RoutineToday(
          routineEventId: 'r1',
          title: "Lyla and Cabo's dinner",
          startMinute: 20 * 60 + 35,
          owner: V3TimeOwner.partner,
        ),
        V3RoutineToday(routineEventId: 'r2', title: 'Lights out', startMinute: 22 * 60 + 30, owner: V3TimeOwner.both),
      ],
      doneToday: 2,
      nowMinute: 19 * 60,
      viewer: _saba,
      partner: _ancy,
      partnerName: 'Ancy',
    ),
  ),
  v3FreeTogetherWidgetDataProvider.overrideWithValue(
    const V3FreeTogetherWidgetData(hasCalendar: true, windowsToday: [60, 30, 45], startMinute: 19 * 60, endMinute: 20 * 60, weekMinutes: 23 * 60 + 20),
  ),
];

V3MissedStackItem _item(V3MissedStackKind kind, String name, double amount, int day) => V3MissedStackItem(
  kind: kind,
  id: '$name|2026-10-$day',
  name: name,
  amount: amount,
  dueDate: DateTime(2026, 10, day),
  dueOn: '2026-10-$day',
);

final _five = <V3MissedStackItem>[
  _item(V3MissedStackKind.emi, 'Wedding loan', 25201, 25),
  _item(V3MissedStackKind.saving, 'Gift fund', 4000, 25),
  _item(V3MissedStackKind.bill, 'Laundry', 1500, 20),
  _item(V3MissedStackKind.bill, 'Car insurance', 3600, 21),
  _item(V3MissedStackKind.bill, 'Pet daycare', 8000, 22),
];

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  testWidgets('V3.12l Home with the four new widgets, the carousel running', (tester) async {
    final photo = await createSharedHomePhotoFixture(tester);
    final boundary = GlobalKey();
    final nav = GlobalKey<NavigatorState>();
    await withClock(kHomeEveningClock, () async {
      await _app(
        tester,
        boundary,
        [...buildPopulatedHomeOverrides(couplePhoto: photo, photoCount: 3), ..._fourWidgetData()],
        const ColoredBox(color: Color(0xFFE8E8E8)),
        nav: nav,
      );
      await tester.pumpAndSettle();
      // The page push, as on the V3.1g-fix method.
      nav.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => V3Shell(selected: V3NavPlace.home, onSelect: (_) {}, onAdd: () {}, enableAutoReport: false),
        ),
      );
      final open = await _frames(tester, boundary, 30);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('FREE TOGETHER'), findsOneWidget);
      await tester.fling(find.byType(Scrollable).first, const Offset(0, -900), 2400);
      final scroll = await _frames(tester, boundary, 40);
      // Up to the next slide (5 s on screen), then every frame of it.
      await tester.pump(const Duration(milliseconds: 3900));
      final slide = await _frames(tester, boundary, 40);
      final o = {..._stats(open), 'first_frame_ms': _r(open.first)};
      _record('home_four_widgets_push', o);
      _record('home_four_widgets_scroll', _stats(scroll));
      _record('home_four_widgets_carousel_slide', _stats(slide));
      expect(tester.takeException(), isNull);
      _expectSmooth('open', o);
      _expectSmooth('scroll', _stats(scroll));
      _expectSmooth('slide', _stats(slide));
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('V3.12l the Welcome wheel turning', (tester) async {
    final boundary = GlobalKey();
    await _app(tester, boundary, joiningOverrides(JoinScript()), const V3WelcomeScreen());
    final open = await _frames(tester, boundary, 30);
    // The wheel turns on its own; time every frame of one turn.
    await tester.pump(V3WelcomeWheel.turnEvery - const Duration(milliseconds: 500));
    final turn = await _frames(tester, boundary, 60);
    final o = {..._stats(open), 'first_frame_ms': _r(open.first)};
    _record('welcome_open', o);
    _record('welcome_wheel_turn', _stats(turn));
    expect(tester.takeException(), isNull);
    _expectSmooth('welcome open', o);
    _expectSmooth('wheel turn', _stats(turn));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('V3.12l the launch and the flight into Home', (tester) async {
    final photo = await createSharedHomePhotoFixture(tester);
    V3Launch.resetForTest();
    V3Launch.enabled = true;
    addTearDown(V3Launch.resetForTest);
    final boundary = GlobalKey();
    await withClock(kHomeEveningClock, () async {
      await _app(
        tester,
        boundary,
        [
          ...buildPopulatedHomeOverrides(couplePhoto: photo),
          v3ShellProvider.overrideWith(_EnabledV3ShellFlag.new),
          coveAppReadyProvider.overrideWith((ref) => true),
        ],
        V3Shell(selected: V3NavPlace.home, onSelect: (_) {}, onAdd: () {}, enableAutoReport: false),
        builder: (context, child) => V3LaunchGate(
          exit: const V3LaunchHomeExit(),
          child: V3LaunchRise.page(child: child!),
        ),
      );
      // Motion A (1.4 s) and the hold (0.36 s): 110 frames.
      final draw = await _frames(tester, boundary, 110);
      // The flight and the rise.
      final flight = await _frames(tester, boundary, 80);
      final d = {..._stats(draw), 'first_frame_ms': _r(draw.first)};
      _record('launch_draw', d);
      _record('launch_flight_and_rise', _stats(flight));
      expect(tester.takeException(), isNull);
      _expectSmooth('draw', d);
      _expectSmooth('flight', _stats(flight));
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse, reason: 'the launch controllers stop after landing');
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('V3.12l the missed stack with 5, the next card up from the edge', (tester) async {
    final boundary = GlobalKey();
    await _app(
      tester,
      boundary,
      const [],
      Scaffold(
        backgroundColor: V3Colors.bg,
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(V3Space.pageMargin),
          child: V3MissedStack(items: _five, onOpen: (_) {}, onPrimary: (_) {}, onSecondary: (_) {}),
        ),
      ),
    );
    final open = await _frames(tester, boundary, 20);
    final rect = tester.getRect(find.byType(V3MissedStack));
    await tester.tapAt(Offset(rect.center.dx, rect.bottom - 4));
    final next = await _frames(tester, boundary, 30);
    final o = {..._stats(open), 'first_frame_ms': _r(open.first)};
    _record('missed_stack_5_open', o);
    _record('missed_stack_5_next', _stats(next));
    expect(tester.takeException(), isNull);
    _expectSmooth('stack open', o);
    _expectSmooth('stack next', _stats(next));
  });
}

class _EnabledV3ShellFlag extends V3ShellFlagNotifier {
  @override
  bool build() => true;
}
