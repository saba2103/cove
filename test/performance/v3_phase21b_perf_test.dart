// Frame-time benchmark for V3.21t item 7, on the V3.1g-fix method: every
// frame timed with the SceneBuilder at a Pixel 6 sized 411 x 914 @ 2.625 DPR.
// - Home with the new header (the bell with its dot, V3.21p) and the Free
//   together widget showing a range (V3.21o): open, scrolled, and the widget
//   moving to the next window;
// - Accounts & cards with 50 accounts (30 banks, some joint, typed and with
//   a Note, and 20 cards, V3.21r): each of the three views, scrolled.
// The web first frame is timed in headless Chrome (build/reports/V3.21t).
// This is a DESKTOP figure (macOS, flutter test, debug JIT), not a phone
// figure. No device was used.
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/features/activity/activity_models.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/home/v3_home_time_widgets_data.dart';
import 'package:cove/v3/more/profile/v3_activity_page.dart';
import 'package:cove/v3/more/profile/v3_activity_seen.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
import 'package:cove/v3/widgets/v3_toast.dart';
import 'package:drift/drift.dart' show Value;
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
    'avg_ms': _r(s.fold<double>(0, (a, b) => a + b) / s.length),
    'over_16ms_count': s.where((v) => v >= 16.0).length,
  };
}

void _record(String key, Object value) {
  _summary[key] = value;
  // ignore: avoid_print
  print('V3_PHASE21B_PERF [$key] ${jsonEncode(value)}');
  Directory('build').createSync(recursive: true);
  File('build/v3_phase21b_desktop_timings.json').writeAsStringSync(jsonEncode(_summary));
}

/// The median and tail inside a frame, the worst loose for a busy Mac
/// (check.sh retries perf three times). The same limits as Phase 20.
void _expectMove(String key, Map<String, num> s) {
  expect(s['p50_ms']! as double, lessThan(16.0), reason: key);
  expect(s['p90_ms']! as double, lessThan(25.0), reason: key);
  expect(s['worst_ms']! as double, lessThan(120.0), reason: key);
}

/// A page on the frame method: mounted at 411 x 914 @ 2.625 under a plain
/// first route, then pushed (the open), every frame timed until the
/// SceneBuilder has the scene.
class _Page {
  final WidgetTester tester;
  final GlobalKey boundary = GlobalKey();
  final GlobalKey<NavigatorState> nav = GlobalKey<NavigatorState>();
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
              navigatorKey: nav,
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

  Future<double> frame([Duration step = const Duration(milliseconds: 16)]) async {
    final sw = Stopwatch()..start();
    await tester.pump(step);
    final layer = (boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary).debugLayer! as OffsetLayer;
    final builder = ui.SceneBuilder();
    layer.addToScene(builder);
    builder.build().dispose();
    return sw.elapsedMicroseconds / 1000.0;
  }

  Future<List<double>> frames(int n) async => [for (var i = 0; i < n; i++) await frame()];

  /// Frames from a tap until the page settles (at most [cap]).
  Future<List<double>> move(Future<void> Function() tap, {int cap = 200}) async {
    await tap();
    final out = <double>[];
    while (out.isEmpty || tester.binding.hasScheduledFrame) {
      out.add(await frame());
      if (out.length >= cap) break;
    }
    return out;
  }

  /// Pushes [page]: one untimed open and back (debug JIT warm-up), then the
  /// timed open.
  Future<List<double>> open(Widget page, {int cap = 200}) async {
    nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => page));
    await tester.pumpAndSettle();
    nav.currentState!.pop();
    await tester.pumpAndSettle();
    return move(() async {
      nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => page));
    }, cap: cap);
  }

  /// One finger: [n] frames moving [dy] each, timed with the move.
  Future<List<double>> drag(TestGesture g, double dy, int n) async {
    final out = <double>[];
    for (var i = 0; i < n; i++) {
      await g.moveBy(Offset(0, dy));
      out.add(await frame());
    }
    return out;
  }

  /// One untimed pass (debug JIT warm-up), then two timed round trips in
  /// [step] px steps from [from], never past the end.
  Future<Map<String, num>> scroll(ScrollPosition pos, String key, {double from = 0, double step = 96}) async {
    final max = pos.maxScrollExtent;
    for (var y = from; y < max; y += step) {
      pos.jumpTo(y);
      await tester.pump(const Duration(milliseconds: 16));
    }
    pos.jumpTo(from);
    await tester.pumpAndSettle();
    final steps = ((max - from) / step).ceil().clamp(1, 60);
    final out = <double>[];
    for (var t = 0; t < 2; t++) {
      for (var i = 1; i <= steps; i++) {
        pos.jumpTo((from + step * i).clamp(0.0, max));
        out.add(await frame());
      }
      for (var i = steps - 1; i >= 0; i--) {
        pos.jumpTo((from + step * i).clamp(0.0, max));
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


/// The default Home plus Free together, as a phone holds it after Add a
/// widget.
class _WithFreeTogether extends V3HomeLayoutNotifier {
  @override
  HomeLayoutState build() => HomeLayoutState(
        items: [
          ...HomeLayoutState.defaultItems(),
          HomeLayoutItem(kind: HomeWidgetKind.freeTogether, size: HomeWidgetSize.half),
          HomeLayoutItem(kind: HomeWidgetKind.routines, size: HomeWidgetSize.half),
        ],
        hasPersistedRow: true,
      );
}

class _FreeTogether extends Notifier<V3FreeTogetherWidgetData?> {
  @override
  V3FreeTogetherWidgetData? build() => const V3FreeTogetherWidgetData(
        hasCalendar: true,
        windowsToday: [240, 178],
        startMinute: 13 * 60,
        endMinute: 17 * 60,
        weekMinutes: 23 * 60 + 20,
      );
  void next() => state = const V3FreeTogetherWidgetData(
        hasCalendar: true,
        windowsToday: [178],
        startMinute: 18 * 60 + 5,
        endMinute: 21 * 60,
        weekMinutes: 19 * 60,
      );
}

final _freeState = NotifierProvider<_FreeTogether, V3FreeTogetherWidgetData?>(_FreeTogether.new);

/// The passbooks household grown to 30 banks and 20 cards (50 accounts),
/// both people's; every third bank joint, Types and Notes on many.
V3AccountFixture _fifty() {
  final f = V3AccountFixtures.passbooks();
  final bank = f.accountById(V3AccountFixture.bank7781Id)!;
  final card = f.accounts.firstWhere((a) => a.kind == 'card');
  final banks = f.accounts.where((a) => a.kind == 'bank').length;
  final cards = f.accounts.where((a) => a.kind == 'card').length;
  const types = ['savings', 'salary', 'current', null];
  final accounts = [
    ...f.accounts,
    for (var i = banks; i < 30; i++)
      bank.copyWith(
        id: 'perf_bank_$i',
        nickname: 'Bank $i',
        last4: (5100 + i).toString(),
        ownerUserId: i.isEven ? V3AccountFixture.partnerUserId : V3AccountFixture.viewerUserId,
        accountType: Value(types[i % 4]),
        accountNote: Value(i % 2 == 0 ? 'For the home' : null),
        isJoint: Value(i % 3 == 0 ? true : null),
      ),
    for (var i = cards; i < 20; i++)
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

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadCoveFonts();
    await V3Icons.precacheAll();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  testWidgets('V3.21t Home with the bell and Free together: open, scrolled, '
      'the next window', (tester) async {
    final photo = await createSharedHomePhotoFixture(tester);
    await withClock(kHomeEveningClock, () async {
      final page = _Page(tester);
      await page.start([
        ...buildPopulatedHomeOverrides(couplePhoto: photo),
        v3HomeLayoutProvider.overrideWith(_WithFreeTogether.new),
        v3FreeTogetherWidgetDataProvider.overrideWith((ref) => ref.watch(_freeState)),
        v3ActivityHasNewProvider.overrideWithValue(true),
        v3ActivityItemsProvider.overrideWith((ref) => Stream.value(const <FormattedActivityItem>[])),
      ], const ColoredBox(color: Color(0xFFE8E8E8)));
      final shell = V3Shell(selected: V3NavPlace.home, onSelect: (_) {}, onAdd: () {}, enableAutoReport: false);
      final open = await page.open(shell, cap: 60);
      final o = {..._stats(open), 'first_frame_ms': _r(open.first)};
      _record('home_bell_free_open', o);
      _expectMove('home open', o);
      expect(find.byKey(V3Home.bellDotKey), findsOneWidget);
      expect(find.text('FREE TOGETHER'), findsOneWidget);

      final pos = tester
          .state<ScrollableState>(find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first)
          .position;
      await page.scroll(pos, 'home_bell_free_scroll');

      // The window ends: the widget moves to the next one (warm-up, then timed).
      final c = ProviderScope.containerOf(tester.element(find.byType(V3Shell)));
      c.read(_freeState.notifier).next();
      await tester.pumpAndSettle();
      c.invalidate(_freeState);
      await tester.pumpAndSettle();
      final moved = await page.move(() async => c.read(_freeState.notifier).next(), cap: 30);
      expect(c.read(v3FreeTogetherWidgetDataProvider)!.startMinute, 18 * 60 + 5);
      _record('home_free_next_window', _stats(moved));
      _expectMove('free next window', _stats(moved));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('V3.21t Accounts & cards, 50 accounts: each of the three views, '
      'scrolled', (tester) async {
    final f = _fifty();
    expect(f.accounts, hasLength(50));
    expect(f.accounts.where((a) => a.isJoint ?? false), isNotEmpty);
    await withClock(Clock.fixed(f.now), () async {
      for (final view in V3View.values) {
        final page = _Page(tester);
        await page.start(
          [...f.providerOverrides(), v3ViewProvider.overrideWith(() => V3ViewController(view))],
          const SizedBox.shrink(),
        );
        final open = await page.open(const V3AccountsAndCardsPage(hasBottomNav: false));
        final o = {..._stats(open), 'first_frame_ms': _r(open.first)};
        _record('accounts_50_${view.name}_open', o);
        _expectMove('accounts open ${view.name}', o);
        expect(find.byType(V3Passbook), findsWidgets);
        final pos = tester
            .state<ScrollableState>(find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last)
            .position;
        await page.scroll(pos, 'accounts_50_${view.name}_scroll');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  });
}
