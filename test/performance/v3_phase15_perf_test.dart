// Frame-time benchmark for V3.15j item 7, on the V3.1g-fix method: every
// frame timed with the SceneBuilder at a Pixel 6 sized 411 x 914 @ 2.625 DPR.
// - the view switch (Together, Saba, Ancy, Together) through the pill and its
//   menu on the longest pages: Bills and Loans over the heavy household
//   (40 loans, 60 bills, 60 months of history), Savings over 15 goals and
//   400 entries, Calendar Month over 150 plans;
// - the Who spent cards picked and cleared over 360 spends on the All tab.
// Each case also proves a view change (or a pick) does not rebuild what does
// not read it: the widgets and the household providers (Home's) stay put.
// This is a DESKTOP figure (macOS, flutter test, debug JIT), not a phone
// figure. No device was used (see build/reports/V3.15j.md).
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/time/asks/ask_providers.dart';
import 'package:cove/v3/time/calendar/calendar_day_data.dart';
import 'package:cove/v3/time/calendar/calendar_providers.dart';
import 'package:cove/v3/time/calendar/v3_calendar_month_page.dart';
import 'package:cove/v3/time/time_fixtures.dart';
import 'package:cove/v3/time/time_page_data.dart';
import 'package:cove/v3/time/time_page_providers.dart';
import 'package:cove/v3/time/time_perf_fixtures.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/view/v3_view_pill.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart'
    show Override, ProviderBase, ProviderListenable;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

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
  print('V3_PHASE15_PERF [$key] ${jsonEncode(value)}');
  Directory('build').createSync(recursive: true);
  File(
    'build/v3_phase15_desktop_timings.json',
  ).writeAsStringSync(jsonEncode(_summary));
}

/// The V3.7n budget for a tap that changes what a page shows (a month
/// change there, a view change here): the median frame inside 16 ms, the
/// slow tail (the first frame of the new view) inside 40 ms.
void _expectBudget(String key, Map<String, num> stats) {
  expect(stats['p50_ms']! as double, lessThan(16.0), reason: key);
  expect(stats['p90_ms']! as double, lessThan(40.0), reason: key);
}

/// Every provider that produced a new value while it was listening.
final class _Updates extends ProviderObserver {
  final Set<String> names = <String>{};
  bool on = false;

  @override
  void didUpdateProvider(
    ProviderObserverContext context,
    Object? previousValue,
    Object? newValue,
  ) {
    if (on) names.add(_name(context.provider));
  }
}

String _name(ProviderBase<Object?> p) => p.name ?? p.runtimeType.toString();

class _Bench {
  final WidgetTester tester;
  final GlobalKey boundary = GlobalKey();
  final _Updates updates = _Updates();

  _Bench(this.tester);

  Future<void> start(List<Override> overrides, Widget home) async {
    tester.view
      ..physicalSize = const Size(411, 914) * 2.625
      ..devicePixelRatio = 2.625
      ..padding = const FakeViewPadding(top: 24 * 2.625);
    addTearDown(tester.view.reset);
    await loadV3GoldenAssets(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        observers: [updates],
        child: RepaintBoundary(
          key: boundary,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildV3GoldenTheme(),
            home: V3ToastHost(child: home),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  ProviderContainer get container =>
      ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

  Future<List<double>> frames(int n) async {
    final out = <double>[];
    for (var i = 0; i < n; i++) {
      final sw = Stopwatch()..start();
      await tester.pump(const Duration(milliseconds: 16));
      final layer =
          (boundary.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .debugLayer!
              as OffsetLayer;
      final builder = ui.SceneBuilder();
      layer.addToScene(builder);
      builder.build().dispose();
      out.add(sw.elapsedMicroseconds / 1000.0);
    }
    return out;
  }

  /// Widget types rebuilt while the menu opened (no view change yet).
  final Set<String> onOpen = <String>{};

  /// Widget types rebuilt while a row was picked and the new view drew.
  final Set<String> onPick = <String>{};
  Set<String>? _into;

  /// Opens the pill's menu and picks [view]: the open, the pick and the new
  /// view's frames, timed.
  Future<List<double>> pick(V3View view) async {
    final out = <double>[];
    await tester.ensureVisible(find.byKey(V3ViewKeys.pill));
    await tester.pumpAndSettle();
    _into = onOpen;
    await tester.tap(find.byKey(V3ViewKeys.pill));
    out.addAll(await frames(14));
    await tester.pumpAndSettle();
    expect(find.byKey(V3ViewKeys.menu), findsOneWidget);
    _into = onPick;
    await tester.tap(find.byKey(V3ViewKeys.row(view)));
    out.addAll(await frames(14));
    await tester.pumpAndSettle();
    _into = null;
    expect(find.byKey(V3ViewKeys.menu), findsNothing);
    expect(container.read(v3ViewProvider), view);
    return out;
  }

  /// Together, Saba, Ancy, Together: its frames, and the providers that
  /// produced a new value during the round. [onOpen] and [onPick] hold the
  /// widget types rebuilt.
  Future<(List<double>, Set<String>)> viewRound() async {
    onOpen.clear();
    onPick.clear();
    final old = debugOnRebuildDirtyWidget;
    debugOnRebuildDirtyWidget = (e, builtOnce) =>
        _into?.add(e.widget.runtimeType.toString());
    updates
      ..names.clear()
      ..on = true;
    final out = <double>[];
    try {
      for (final v in [V3View.viewer, V3View.partner, V3View.together]) {
        out.addAll(await pick(v));
      }
    } finally {
      debugOnRebuildDirtyWidget = old;
      updates.on = false;
    }
    return (out, Set<String>.of(updates.names));
  }
}

/// Keeps [providers] alive and counts how often each produced a new value.
Map<String, int> _countUpdates(
  ProviderContainer c,
  Map<String, ProviderListenable<Object?>> providers,
) {
  final counts = <String, int>{for (final k in providers.keys) k: 0};
  for (final e in providers.entries) {
    c.listen<Object?>(e.value, (_, _) => counts[e.key] = counts[e.key]! + 1);
  }
  return counts;
}

/// Spends with [count] spends in October (as `v3_spends_all_perf_test`).
V3SpendFixture _longMonth({int count = 360}) {
  final base = V3SpendFixtures.today();
  final now = DateTime(2026, 10, 30, 20, 0);
  const categories = [
    'Groceries',
    'Eating out',
    'Fuel',
    'Home',
    'Pets',
    'Health',
    'Travel',
    'Gifts',
  ];
  const methods = ['upi', 'card', 'cash', 'bank_transfer'];
  return V3SpendFixture(
    scenario: V3SpendScenario.overBudget,
    now: now,
    activeMonth: '2026-10',
    home: base.home,
    authUser: base.authUser,
    viewerProfile: base.viewerProfile,
    partnerProfile: base.partnerProfile,
    hasPartner: base.hasPartner,
    viewerAvatar: base.viewerAvatar,
    partnerAvatar: base.partnerAvatar,
    budgetRows: base.budgetRows,
    subscriptions: base.subscriptions,
    expenses: List<LocalExpense>.generate(count, (i) {
      final dt = DateTime(
        2026,
        10,
        ((i * 30) ~/ count) + 1,
        8 + (i % 12),
        (i * 7) % 60,
      );
      return LocalExpense(
        id: 'perf_exp_$i',
        homeId: V3SpendFixture.homeId,
        title: 'Household spend #${i + 1}',
        amount: 145.0 + ((i % 20) * 60.0),
        currency: 'INR',
        paidBy: i.isEven
            ? V3SpendFixture.viewerUserId
            : V3SpendFixture.partnerUserId,
        splitRatio: 0.5,
        expenseDate: dt,
        category: categories[i % categories.length],
        paymentMethod: methods[i % methods.length],
        isTransfer: false,
        createdAt: dt,
      );
    }),
  );
}

/// The Calendar's sources with Saba and Ancy (as `v3_phase7_perf_test`).
List<Override> _calendarOverrides() => [
  v3TimeSourcesProvider.overrideWithValue(
    AsyncValue.data(V3TimePerfFixtures.calendar()),
  ),
  v3TimePeopleProvider.overrideWithValue(
    const V3TimePeople(
      viewerId: V3TimeFixture.youId,
      partnerId: V3TimeFixture.ancyId,
      partnerName: 'Ancy',
    ),
  ),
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
];

void _expectNotRebuilt(String page, Set<String> rebuilt, List<String> types) {
  for (final t in types) {
    expect(
      rebuilt,
      isNot(contains(t)),
      reason: '$page: $t rebuilt on a view change: $rebuilt',
    );
  }
}

/// The rebuilt widget types and updated providers, for the report.
void _dump(String key, _Bench b) {
  _summary['${key}_rebuilt_on_menu_open'] = b.onOpen.toList()..sort();
  _summary['${key}_rebuilt_on_pick'] = b.onPick.toList()..sort();
  _summary['${key}_providers_updated'] = b.updates.names.toList()..sort();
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
    CustomBillCategoriesNotifier.storage = const FlutterSecureStorage();
    CustomSubscriptionCategoriesNotifier.storage = const FlutterSecureStorage();
    V3AutoPaymentOpenGate.resetTestState();
  });

  final heavy = V3CommitmentFixtures.heavyHousehold();

  testWidgets('V3.15j Bills (60 bills, a year of payments each): the view '
      'switch', (tester) async {
    await withClock(Clock.fixed(heavy.now), () async {
      final bench = _Bench(tester);
      await bench.start(
        heavy.providerOverrides(),
        const V3BillsPage(hasBottomNav: false),
      );
      final household = _countUpdates(bench.container, {
        'home loans (v3LoansOverviewProvider)': v3LoansOverviewProvider,
        'home bills (v3FilteredSubscriptionsProvider)':
            v3FilteredSubscriptionsProvider,
      });
      await bench.pick(V3View.viewer); // warm the JIT on each view once
      await bench.pick(V3View.partner);
      await bench.pick(V3View.together);
      household.updateAll((_, _) => 0);
      final (frames, providers) = await bench.viewRound();
      expect(providers, contains('NotifierProvider<V3ViewController, V3View>'));
      _dump('bills_view_switch', bench);
      final s = _stats(frames);
      _record('bills_view_switch', {
        ...s,
        'widget_types_on_pick': bench.onPick.length,
      });
      expect(
        household.values.every((n) => n == 0),
        isTrue,
        reason: 'Home\'s household figures moved: $household',
      );
      _expectNotRebuilt('Bills menu open', bench.onOpen, const ['V3BillsPage']);
      expect(tester.takeException(), isNull);
      _expectBudget('bills view switch', s);
    });
  });

  testWidgets('V3.15j Loans (40 loans, 60 months of EMIs each): the view '
      'switch', (tester) async {
    await withClock(Clock.fixed(heavy.now), () async {
      final bench = _Bench(tester);
      await bench.start(
        heavy.providerOverrides(),
        const V3LoansPage(hasBottomNav: false),
      );
      final household = _countUpdates(bench.container, {
        'home loans (v3LoansOverviewProvider)': v3LoansOverviewProvider,
      });
      await bench.pick(V3View.viewer);
      await bench.pick(V3View.partner);
      await bench.pick(V3View.together);
      household.updateAll((_, _) => 0);
      final (frames, providers) = await bench.viewRound();
      expect(providers, contains('NotifierProvider<V3ViewController, V3View>'));
      _dump('loans_view_switch', bench);
      final s = _stats(frames);
      _record('loans_view_switch', {
        ...s,
        'widget_types_on_pick': bench.onPick.length,
      });
      expect(
        household.values.every((n) => n == 0),
        isTrue,
        reason: 'Home\'s loans moved: $household',
      );
      _expectNotRebuilt('Loans menu open', bench.onOpen, const ['V3LoansPage']);
      expect(tester.takeException(), isNull);
      _expectBudget('loans view switch', s);
    });
  });

  testWidgets('V3.15j Savings (15 goals, 400 entries): the view switch', (
    tester,
  ) async {
    final f = V3SavingsFixtures.heavyPerformance();
    await withClock(Clock.fixed(f.now), () async {
      final bench = _Bench(tester);
      await bench.start(
        f.providerOverrides(),
        const V3SavingsPage(hasBottomNav: false),
      );
      final household = _countUpdates(bench.container, {
        'v3PortfolioSummaryProvider': v3PortfolioSummaryProvider,
        'v3ActiveGoalsMathsProvider': v3ActiveGoalsMathsProvider,
        'v3SavingsProjectionProvider': v3SavingsProjectionProvider,
      });
      await bench.pick(V3View.viewer);
      await bench.pick(V3View.partner);
      await bench.pick(V3View.together);
      final (frames, providers) = await bench.viewRound();
      expect(providers, contains('NotifierProvider<V3ViewController, V3View>'));
      _dump('savings_view_switch', bench);
      final s = _stats(frames);
      _record('savings_view_switch', {
        ...s,
        'widget_types_on_pick': bench.onPick.length,
      });
      expect(
        household.values.every((n) => n == 0),
        isTrue,
        reason: 'the household savings moved: $household',
      );
      _expectNotRebuilt('Savings menu open', bench.onOpen, const [
        'V3SavingsPage',
      ]);
      expect(tester.takeException(), isNull);
      _expectBudget('savings view switch', s);
    });
  });

  testWidgets('V3.15j Calendar Month (150 plans): the view switch', (
    tester,
  ) async {
    await withClock(Clock.fixed(V3TimeFixture.now), () async {
      final bench = _Bench(tester);
      await bench.start(_calendarOverrides(), const V3CalendarMonthPage());
      expect(
        bench.container
            .read(v3CalendarMonthDataProvider(DateTime.utc(2026, 10)))
            .requireValue
            .planCount,
        V3TimePerfFixtures.monthPlans,
      );
      final sources = _countUpdates(bench.container, {
        'v3TimeSourcesProvider': v3TimeSourcesProvider,
      });
      await bench.pick(V3View.viewer);
      await bench.pick(V3View.partner);
      await bench.pick(V3View.together);
      final (frames, providers) = await bench.viewRound();
      expect(providers, contains('NotifierProvider<V3ViewController, V3View>'));
      _dump('calendar_month_view_switch', bench);
      final s = _stats(frames);
      _record('calendar_month_view_switch', {
        ...s,
        'widget_types_on_pick': bench.onPick.length,
      });
      expect(sources.values.every((n) => n == 0), isTrue);
      _expectNotRebuilt('Calendar Month menu open', bench.onOpen, const [
        'V3CalendarMonthPage',
      ]);
      expect(tester.takeException(), isNull);
      _expectBudget('calendar month view switch', s);
    });
  });

  testWidgets('V3.15j Spends (360 spends, All tab): the Who spent pick', (
    tester,
  ) async {
    final fixture = _longMonth();
    await withClock(Clock.fixed(fixture.now), () async {
      final bench = _Bench(tester);
      await bench.start(
        fixture.providerOverrides(),
        const V3SpendsPage(initialTab: V3SpendsTab.all),
      );
      final card = find.byKey(V3SpendsPage.whoSpentPartnerCardKey);
      await tester.ensureVisible(card);
      await tester.pumpAndSettle();
      // Warm up: pick and clear once.
      for (var i = 0; i < 2; i++) {
        await tester.tap(card);
        await tester.pumpAndSettle();
      }
      final widgets = <String>{};
      final old = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (e, builtOnce) =>
          widgets.add(e.widget.runtimeType.toString());
      final frames = <double>[];
      try {
        for (var i = 0; i < 6; i++) {
          await tester.tap(card);
          frames.addAll(await bench.frames(12));
          await tester.pumpAndSettle();
        }
      } finally {
        debugOnRebuildDirtyWidget = old;
      }
      final s = _stats(frames);
      _record('spends_who_pick_360', {...s, 'widget_types': widgets.length});
      _summary['spends_who_pick_rebuilt'] = widgets.toList()..sort();
      // The pick filters the tabs and Biggest spends; the page, the hero,
      // Bills, the month pill and the nav do not read it.
      for (final t in [
        'V3SpendsPage',
        'V3SpendsBudgetCard',
        'V3SpendsBillsSection',
        'V3HeaderMonthPill',
        'V3Nav',
      ]) {
        expect(
          widgets,
          isNot(contains(t)),
          reason: '$t rebuilt on a Who spent pick: $widgets',
        );
      }
      expect(tester.takeException(), isNull);
      _expectBudget('spends who pick', s);
    });
  });
}
