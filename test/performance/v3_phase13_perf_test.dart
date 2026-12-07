// Frame-time benchmark for V3.13h item 5, on the V3.1g-fix method: every
// frame timed with the SceneBuilder at a Pixel 6 sized 411 x 914 @ 2.625 DPR.
// - Home with every widget (the caps titles, the burnt Bills) and 3 photos,
//   the carousel running;
// - Spends with the month menu opening and closing (and the menu must not
//   rebuild the page under it);
// - the Which day? picker on Add a spend, opening and picking a day;
// - a page push with the new header (Spends pushed over a page).
// This is a DESKTOP figure (macOS, flutter test, debug JIT), not a phone
// figure. No device was used (see build/reports/V3.13h.md).
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/v3/add/v3_spend_when_picker_sheet.dart';
import 'package:cove/v3/home/home_widget_registry.dart';
import 'package:cove/v3/home/v3_home_layout_controller.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/widgets/v3_dropdown_menu.dart';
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
import '../golden/v3_spends_search_filter_month_picker_golden_test.dart' show buildFiveMonthMenuFixture;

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
  print('V3_PHASE13_PERF [$key] ${jsonEncode(value)}');
  Directory('build').createSync(recursive: true);
  File('build/v3_phase13_desktop_timings.json').writeAsStringSync(jsonEncode(_summary));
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

Future<void> _app(
  WidgetTester tester,
  GlobalKey boundary,
  List<Override> overrides,
  Widget home, {
  GlobalKey<NavigatorState>? nav,
}) async {
  tester.view
    ..physicalSize = const Size(411 * 2.625, 914 * 2.625)
    ..devicePixelRatio = 2.625
    ..padding = const FakeViewPadding(top: 24 * 2.625);
  addTearDown(tester.view.reset);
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
          home: home,
        ),
      ),
    ),
  );
}

/// Every widget on Home, as a 3.1 phone holds it after Add a widget.
class _EveryWidgetLayout extends V3HomeLayoutNotifier {
  @override
  HomeLayoutState build() => HomeLayoutState(
    items: [
      for (final k in HomeWidgetKind.values)
        HomeLayoutItem(kind: k, size: HomeWidgetRegistry.specFor(k).size),
    ],
    hasPersistedRow: true,
  );
}

/// Every widget type that rebuilt while [body] ran.
Future<Set<String>> _rebuilt(Future<void> Function() body) async {
  final seen = <String>{};
  final old = debugOnRebuildDirtyWidget;
  debugOnRebuildDirtyWidget = (e, builtOnce) => seen.add(e.widget.runtimeType.toString());
  try {
    await body();
  } finally {
    debugOnRebuildDirtyWidget = old;
  }
  return seen;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  testWidgets('V3.13h Home with every widget and the carousel', (tester) async {
    final photo = await createSharedHomePhotoFixture(tester);
    final boundary = GlobalKey();
    final nav = GlobalKey<NavigatorState>();
    await withClock(kHomeEveningClock, () async {
      await _app(
        tester,
        boundary,
        [
          ...buildPopulatedHomeOverrides(couplePhoto: photo, photoCount: 3),
          v3HomeLayoutProvider.overrideWith(_EveryWidgetLayout.new),
        ],
        const ColoredBox(color: Color(0xFFE8E8E8)),
        nav: nav,
      );
      await tester.pumpAndSettle();
      nav.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => V3Shell(selected: V3NavPlace.home, onSelect: (_) {}, onAdd: () {}, enableAutoReport: false),
        ),
      );
      final open = await _frames(tester, boundary, 30);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('BILLS'), findsOneWidget);
      await tester.fling(find.byType(Scrollable).first, const Offset(0, -900), 2400);
      final scroll = await _frames(tester, boundary, 40);
      await tester.pump(const Duration(milliseconds: 3900));
      final slide = await _frames(tester, boundary, 40);
      final o = {..._stats(open), 'first_frame_ms': _r(open.first)};
      _record('home_every_widget_push', o);
      _record('home_every_widget_scroll', _stats(scroll));
      _record('home_every_widget_carousel_slide', _stats(slide));
      expect(tester.takeException(), isNull);
      _expectSmooth('open', o);
      _expectSmooth('scroll', _stats(scroll));
      _expectSmooth('slide', _stats(slide));
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('V3.13h Spends: the month menu opens and closes without rebuilding the page', (tester) async {
    final fixture = buildFiveMonthMenuFixture();
    final boundary = GlobalKey();
    await withClock(Clock.fixed(fixture.now), () async {
      await _app(tester, boundary, fixture.providerOverrides(), const V3SpendsPage());
      await tester.pumpAndSettle();
      late List<double> open;
      final rebuiltOnOpen = await _rebuilt(() async {
        await tester.tap(find.byKey(V3SpendsPage.monthPillKey));
        open = await _frames(tester, boundary, 24);
      });
      expect(find.byKey(V3MonthMenu.menuKey), findsOneWidget);
      // The page and its sections stay as they are; only the pill (its
      // chevron and expanded state) and the menu route build.
      for (final page in ['V3SpendsPage', 'V3SpendsBudgetCard', 'V3SpendsCategoriesTab', 'V3SpendsBillsSection', 'V3SpendsDailyTab', 'V3SpendsAllTab']) {
        expect(rebuiltOnOpen, isNot(contains(page)), reason: '$page rebuilt when the menu opened: $rebuiltOnOpen');
      }
      expect(rebuiltOnOpen.any((t) => t.startsWith('V3Month')), isTrue, reason: '$rebuiltOnOpen');
      late List<double> close;
      final rebuiltOnClose = await _rebuilt(() async {
        V3MenuHost.close();
        close = await _frames(tester, boundary, 24);
      });
      await tester.pumpAndSettle();
      expect(find.byKey(V3MonthMenu.menuKey), findsNothing);
      expect(rebuiltOnClose, isNot(contains('V3SpendsPage')));
      final o = {..._stats(open), 'first_frame_ms': _r(open.first)};
      _record('spends_month_menu_open', o);
      _record('spends_month_menu_close', _stats(close));
      _record('spends_month_menu_rebuilt_on_open', {'widget_types': rebuiltOnOpen.length});
      File('build/v3_phase13_menu_rebuilt.txt').writeAsStringSync((rebuiltOnOpen.toList()..sort()).join('\n'));
      expect(tester.takeException(), isNull);
      _expectSmooth('menu open', o);
      _expectSmooth('menu close', _stats(close));
    });
  });

  testWidgets('V3.13h the Which day? picker: open, pick a day, Done', (tester) async {
    final now = DateTime(2026, 10, 21, 18, 30);
    final boundary = GlobalKey();
    await withClock(Clock.fixed(now), () async {
      DateTime? picked;
      await _app(
        tester,
        boundary,
        const [],
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async =>
                    picked = await V3SpendWhenPickerSheet.show(context: context, initialDateTime: now, now: now),
                child: const Text('When'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('When'));
      final open = await _frames(tester, boundary, 30);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3SpendWhenPickerSheet.dayTileKey(DateTime(2026, 10, 19))));
      final pick = await _frames(tester, boundary, 10);
      await tester.tap(find.byKey(V3SpendWhenPickerSheet.doneButtonKey));
      final done = await _frames(tester, boundary, 30);
      await tester.pumpAndSettle();
      expect(picked, isNotNull);
      expect(DateTime(picked!.year, picked!.month, picked!.day), DateTime(2026, 10, 19));
      final o = {..._stats(open), 'first_frame_ms': _r(open.first)};
      _record('which_day_picker_open', o);
      _record('which_day_picker_pick', _stats(pick));
      _record('which_day_picker_done', _stats(done));
      expect(tester.takeException(), isNull);
      _expectSmooth('picker open', o);
      _expectSmooth('picker pick', _stats(pick));
      _expectSmooth('picker done', _stats(done));
    });
  });

  testWidgets('V3.13h a page push with the new header (Spends over a page)', (tester) async {
    final fixture = buildFiveMonthMenuFixture();
    final boundary = GlobalKey();
    final nav = GlobalKey<NavigatorState>();
    await withClock(Clock.fixed(fixture.now), () async {
      await _app(tester, boundary, fixture.providerOverrides(), const ColoredBox(color: Color(0xFFE8E8E8)), nav: nav);
      await tester.pumpAndSettle();
      nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => const V3SpendsPage()));
      final push = await _frames(tester, boundary, 30);
      await tester.pumpAndSettle();
      expect(find.byKey(V3SpendsPage.backButtonKey), findsOneWidget);
      await tester.tap(find.byKey(V3SpendsPage.backButtonKey));
      final pop = await _frames(tester, boundary, 30);
      await tester.pumpAndSettle();
      final o = {..._stats(push), 'first_frame_ms': _r(push.first)};
      _record('header_page_push', o);
      _record('header_page_pop', _stats(pop));
      expect(tester.takeException(), isNull);
      _expectSmooth('push', o);
      _expectSmooth('pop', _stats(pop));
    });
  });
}
