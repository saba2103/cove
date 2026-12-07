// Frame-time benchmark for V3.12r item 2 (3.1.0-alpha.2), on the V3.12l method:
// every frame timed with the SceneBuilder at a Pixel 6 sized 411 x 914 @ 2.625.
// - Home with a stack of 5 missed payments, the stack swiped up and down by a
//   finger (V3.12o);
// - Home with Money left added (V3.12p), opened and scrolled.
// The launch (V3.12n) is timed by test/performance/v3_phase12_perf_test.dart.
// This is a DESKTOP figure (macOS, flutter test, debug JIT), not a phone
// figure. No device was used (see build/reports/V3.12r.md).
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/home/home_widget_registry.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/v3_home_layout_controller.dart';
import 'package:cove/v3/home/v3_home_missed_stack_data.dart';
import 'package:cove/v3/home/v3_home_money_left_data.dart';
import 'package:cove/v3/home/widgets/missed_stack.dart';
import 'package:cove/v3/home/widgets/money_left_widget.dart';
import 'package:cove/v3/shell/v3_shell.dart';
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
  print('V3_ALPHA2_PERF [$key] ${jsonEncode(value)}');
  Directory('build').createSync(recursive: true);
  File('build/v3_alpha2_desktop_timings.json').writeAsStringSync(jsonEncode(_summary));
}

void _expectSmooth(String key, Map<String, num> stats) {
  expect(stats['p90_ms']! as double, lessThan(16.0), reason: key);
}

void _scene(GlobalKey boundary) {
  final layer = (boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).debugLayer! as OffsetLayer;
  final builder = ui.SceneBuilder();
  layer.addToScene(builder);
  builder.build().dispose();
}

Future<List<double>> _frames(WidgetTester tester, GlobalKey boundary, int n) async {
  final out = <double>[];
  for (var i = 0; i < n; i++) {
    final sw = Stopwatch()..start();
    await tester.pump(const Duration(milliseconds: 16));
    _scene(boundary);
    out.add(sw.elapsedMicroseconds / 1000.0);
  }
  return out;
}

/// One finger on the stack: [n] frames moving [dy] each, timed with the move.
Future<List<double>> _dragFrames(WidgetTester tester, GlobalKey boundary, TestGesture g, double dy, int n) async {
  final out = <double>[];
  for (var i = 0; i < n; i++) {
    final sw = Stopwatch()..start();
    await g.moveBy(Offset(0, dy));
    await tester.pump(const Duration(milliseconds: 16));
    _scene(boundary);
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

Future<GlobalKey<NavigatorState>> _home(WidgetTester tester, GlobalKey boundary, List<Override> overrides) async {
  final nav = GlobalKey<NavigatorState>();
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
          home: const ColoredBox(color: Color(0xFFE8E8E8)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  nav.currentState!.push(
    MaterialPageRoute<void>(
      builder: (_) => V3Shell(selected: V3NavPlace.home, onSelect: (_) {}, onAdd: () {}, enableAutoReport: false),
    ),
  );
  return nav;
}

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

final _weddingEmi = LocalSubscription(
  id: 'emi_wedding',
  homeId: 'home_golden',
  name: 'Wedding loan',
  amount: 25201,
  currency: 'INR',
  billingCycle: 'monthly',
  nextBillingDate: DateTime(2026, 10, 25),
  category: 'EMI',
  isActive: true,
  isPrivate: false,
  totalInstallments: 60,
  paidInstallments: 26,
  createdBy: 'user_priya',
  createdAt: DateTime(2026, 1, 1),
);

class _MoneyLeftLayout extends V3HomeLayoutNotifier {
  @override
  HomeLayoutState build() => HomeLayoutState(
    items: [
      ...HomeLayoutState.defaultItems(),
      HomeLayoutItem(
        kind: HomeWidgetKind.moneyLeft,
        size: HomeWidgetSize.wide,
        options: const {kMoneyLeftAddedOption: true},
      ),
    ],
    hasPersistedRow: true,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  testWidgets('V3.12r Home with a stack of 5, swiped up and down', (tester) async {
    final photo = await createSharedHomePhotoFixture(tester);
    final boundary = GlobalKey();
    await withClock(kHomeEveningClock, () async {
      await _home(tester, boundary, [
        ...buildPopulatedHomeOverrides(couplePhoto: photo),
        v3HomeMissedPaymentProvider.overrideWithValue(
          V3MissedPaymentCardData(oldestCommitment: _weddingEmi, dueDate: DateTime(2026, 10, 25), totalCount: 5),
        ),
        v3HomeMissedStackProvider.overrideWithValue(_five),
      ]);
      final open = await _frames(tester, boundary, 30);
      await tester.pump(const Duration(seconds: 1));
      final stack = find.byType(V3MissedStack);
      expect(stack, findsOneWidget);
      await tester.ensureVisible(stack);
      await tester.pumpAndSettle();
      final at = tester.getCenter(stack);

      // Up: a slow drag past a third, let go, the spring to the next card.
      var g = await tester.startGesture(at);
      final up = await _dragFrames(tester, boundary, g, -6, 15);
      await g.up();
      up.addAll(await _frames(tester, boundary, 30));
      expect(find.textContaining('Gift fund'), findsOneWidget, reason: 'the next card is on top');
      // Down: the previous card back.
      g = await tester.startGesture(at);
      final down = await _dragFrames(tester, boundary, g, 6, 15);
      await g.up();
      down.addAll(await _frames(tester, boundary, 30));
      expect(find.textContaining('Wedding loan'), findsOneWidget, reason: 'the previous card is back');
      // A little (24 px: past the touch slop, under the 45 px commit) and
      // let go: the spring back.
      g = await tester.startGesture(at);
      final back = await _dragFrames(tester, boundary, g, -4, 6);
      await g.up();
      back.addAll(await _frames(tester, boundary, 30));
      // A flick up.
      await tester.flingFrom(at, const Offset(0, -40), 1200);
      final flick = await _frames(tester, boundary, 30);

      final o = {..._stats(open), 'first_frame_ms': _r(open.first)};
      _record('home_stack_5_push', o);
      _record('home_stack_5_swipe_up', _stats(up));
      _record('home_stack_5_swipe_down', _stats(down));
      _record('home_stack_5_spring_back', _stats(back));
      _record('home_stack_5_flick', _stats(flick));
      expect(tester.takeException(), isNull);
      _expectSmooth('push', o);
      _expectSmooth('up', _stats(up));
      _expectSmooth('down', _stats(down));
      _expectSmooth('back', _stats(back));
      _expectSmooth('flick', _stats(flick));
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('V3.12r Home with Money left added', (tester) async {
    final photo = await createSharedHomePhotoFixture(tester);
    final boundary = GlobalKey();
    await withClock(kHomeEveningClock, () async {
      await _home(tester, boundary, [
        ...buildPopulatedHomeOverrides(couplePhoto: photo),
        v3HomeLayoutProvider.overrideWith(_MoneyLeftLayout.new),
        v3MoneyLeftWidgetDataProvider.overrideWithValue(
          const V3MoneyLeftWidgetData(left: 207363, hasIncome: true, expenses: 300000, saved: 20000, daysToPayday: 12),
        ),
      ]);
      final open = await _frames(tester, boundary, 30);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(V3MoneyLeftWidget), findsOneWidget);
      await tester.fling(find.byType(Scrollable).first, const Offset(0, -900), 2400);
      final scroll = await _frames(tester, boundary, 40);
      final o = {..._stats(open), 'first_frame_ms': _r(open.first)};
      _record('home_money_left_push', o);
      _record('home_money_left_scroll', _stats(scroll));
      expect(tester.takeException(), isNull);
      _expectSmooth('open', o);
      _expectSmooth('scroll', _stats(scroll));
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
