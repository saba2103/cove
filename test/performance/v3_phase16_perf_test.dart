// Frame-time benchmark for V3.16j item 7, on the V3.1g-fix method: every
// frame timed with the SceneBuilder at a Pixel 6 sized 411 x 914 @ 2.625 DPR.
// - New spend step 1: typing a name, key by key, over 5,000 spends of
//   history (Cove's category guess on each key);
// - Bills with a Skipped list (60 bills, 8 skipped in October): the scroll
//   down to the list and the view switch;
// - Loans with 19 loans: Get loan-free sooner's No extra / +₹2K / +₹5K /
//   +₹10K chips tapped through.
// This is a DESKTOP figure (macOS, flutter test, debug JIT), not a phone
// figure. No device was used.
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/view/v3_view.dart';
import 'package:cove/v3/view/v3_view_pill.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override, ProviderListenable;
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
  print('V3_PHASE16_PERF [$key] ${jsonEncode(value)}');
  Directory('build').createSync(recursive: true);
  File(
    'build/v3_phase16_desktop_timings.json',
  ).writeAsStringSync(jsonEncode(_summary));
}

/// The V3.7n budget for a tap that changes what a page shows: the median
/// frame inside 16 ms, the slow tail inside 40 ms (loose enough for a busy
/// Mac; check.sh retries perf three times).
void _expectBudget(String key, Map<String, num> stats) {
  expect(stats['p50_ms']! as double, lessThan(16.0), reason: key);
  expect(stats['p90_ms']! as double, lessThan(40.0), reason: key);
}

class _Bench {
  final WidgetTester tester;
  final GlobalKey boundary = GlobalKey();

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

  /// Opens the pill's menu and picks [view]: the open, the pick and the new
  /// view's frames, timed.
  Future<List<double>> pick(V3View view) async {
    final out = <double>[];
    await tester.ensureVisible(find.byKey(V3ViewKeys.pill));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(V3ViewKeys.pill));
    out.addAll(await frames(14));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(V3ViewKeys.row(view)));
    out.addAll(await frames(14));
    await tester.pumpAndSettle();
    expect(container.read(v3ViewProvider), view);
    return out;
  }
}

/// Keeps [p] alive and counts how often it produced a new value.
int Function() _countUpdates(
  ProviderContainer c,
  ProviderListenable<Object?> p,
) {
  var n = 0;
  c.listen<Object?>(p, (_, _) => n++);
  return () => n;
}

const _categories = <String>[
  'Groceries', 'Eating out', 'Fuel', 'Home', 'Pets', 'Health', 'Travel', 'Gifts', //
];

/// Today's spends plus [count] spends over the 18 months before, from 240
/// distinct names.
V3SpendFixture _longHistory({int count = 5000}) {
  final base = V3SpendFixtures.today();
  const stems = [
    'Namdhari', 'Swiggy', 'Petrol', 'Vet', 'Toit', 'Apollo', 'IKEA', 'Uber',
    'Blinkit', 'Cake', 'Coffee', 'Dinner', 'Zepto', 'Rapido', 'Flight',
    'Plumber', 'Gift', 'Gym', 'Bakery', 'Laundry', 'Market', 'Chemist',
    'Barber', 'Tailor',
  ];
  const methods = ['upi', 'card', 'cash', 'bank_transfer'];
  final start = DateTime(2025, 4, 1);
  return V3SpendFixture(
    scenario: base.scenario,
    now: base.now,
    activeMonth: base.activeMonth,
    home: base.home,
    authUser: base.authUser,
    viewerProfile: base.viewerProfile,
    partnerProfile: base.partnerProfile,
    hasPartner: base.hasPartner,
    viewerAvatar: base.viewerAvatar,
    partnerAvatar: base.partnerAvatar,
    budgetRows: base.budgetRows,
    subscriptions: base.subscriptions,
    expenses: [
      ...base.expenses,
      ...List<LocalExpense>.generate(count, (i) {
        final dt = start.add(Duration(minutes: i * 157));
        return LocalExpense(
          id: 'perf16_exp_$i',
          homeId: V3SpendFixture.homeId,
          title: '${stems[i % stems.length]} ${(i ~/ stems.length) % 10}',
          amount: 145.0 + ((i % 20) * 60.0),
          currency: 'INR',
          paidBy: i.isEven
              ? V3SpendFixture.viewerUserId
              : V3SpendFixture.partnerUserId,
          splitRatio: 0.5,
          expenseDate: dt,
          category: _categories[(i * 3) % _categories.length],
          paymentMethod: methods[i % methods.length],
          isTransfer: false,
          createdAt: dt,
        );
      }),
    ],
  );
}

/// Before V3.16j: every key sorted all the spends, newest first, and
/// normalised each title until one started with the typed name.
String? _guessByFullScan(String name, List<LocalExpense> all) {
  final q = name.trim().toLowerCase();
  if (q.length < 3) return null;
  final norm = normalizeSpendTitleForComparison(q);
  for (final e in sortSpendsByDateDesc(all)) {
    if (normalizeSpendTitleForComparison(e.title).startsWith(norm)) {
      return resolveSpendCategoryLabel(e.category);
    }
  }
  return null;
}

/// The heavy household with the first [skips] monthly bills skipped for
/// October instead of paid (their next due date is in November already).
V3CommitmentFixture _billsWithSkips({int skips = 8}) {
  final b = V3CommitmentFixtures.heavyHousehold();
  final skipped = <String, String>{};
  for (final s in b.subscriptions) {
    if (skipped.length == skips) break;
    if (s.kind != CommitmentKind.bill.wireValue) continue;
    final day = s.dueDay ?? 5;
    if (day >= 21 || s.billingCycle != 'monthly') continue;
    skipped[s.id] = resolveCommitmentDueDateKey(month: '2026-10', dueDay: day);
  }
  return V3CommitmentFixture(
    scenario: b.scenario,
    now: b.now,
    activeMonth: b.activeMonth,
    home: b.home,
    authUser: b.authUser,
    viewerProfile: b.viewerProfile,
    partnerProfile: b.partnerProfile,
    hasPartner: b.hasPartner,
    viewerAvatar: b.viewerAvatar,
    partnerAvatar: b.partnerAvatar,
    budgetRows: b.budgetRows,
    expenses: b.expenses,
    subscriptions: b.subscriptions,
    payments: [
      for (final p in b.payments)
        if (skipped[p.subscriptionId] != p.dueOn) p,
      for (final e in skipped.entries)
        LocalCommitmentPayment(
          id: 'perf16_skip_${e.key}',
          subscriptionId: e.key,
          dueOn: e.value,
          state: 'skipped',
          source: 'exact',
          markedBy: b.home.createdBy,
          markedAt: DateTime.utc(2026, 10, 21, 4),
        ),
    ],
    incomes: b.incomes,
    incomeAmounts: b.incomeAmounts,
    incomeReceipts: b.incomeReceipts,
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
    CustomBillCategoriesNotifier.storage = const FlutterSecureStorage();
    CustomSubscriptionCategoriesNotifier.storage = const FlutterSecureStorage();
    V3AutoPaymentOpenGate.resetTestState();
    V3SelectedLoanPlanStrategyNotifier.resetTestState();
  });

  testWidgets('V3.16j New spend step 1 (5,000 spends of history): typing a '
      'name, key by key', (tester) async {
    final f = _longHistory();
    const name = 'Namdhari 3, weekly veg';
    await withClock(Clock.fixed(f.now), () async {
      final bench = _Bench(tester);
      await bench.start(
        f.providerOverrides(),
        const Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: V3AddSpendStep1Sheet(),
          ),
        ),
      );
      final c = bench.container;
      final all = c.read(v3AllDayToDaySpendsProvider);
      expect(all.length, greaterThan(5000));
      final indexBuilds = _countUpdates(c, v3SpendNameIndexProvider);
      final index = c.read(v3SpendNameIndexProvider);

      Future<List<double>> typeAll() async {
        final out = <double>[];
        for (var i = 1; i <= name.length; i++) {
          await tester.enterText(
            find.byKey(V3AddSpendStep1Sheet.nameFieldKey),
            name.substring(0, i),
          );
          out.addAll(await bench.frames(4));
        }
        await tester.pumpAndSettle();
        return out;
      }

      await typeAll(); // warm the JIT
      final frames = await typeAll();
      expect(find.byKey(V3AddSpendStep1Sheet.guessLineKey), findsOneWidget);
      expect(indexBuilds(), 0, reason: 'a key must not rebuild the index');
      expect(identical(c.read(v3SpendNameIndexProvider), index), isTrue);

      // The guess alone, per key: the old full scan against the index.
      final available = c.read(v3RankedSpendCategoriesProvider);
      final prefixes = [
        for (var i = 1; i <= name.length; i++) name.substring(0, i),
      ];
      double perKeyUs(void Function(String) guess) {
        for (final p in prefixes) {
          guess(p);
        }
        final sw = Stopwatch()..start();
        const rounds = 5;
        for (var r = 0; r < rounds; r++) {
          for (final p in prefixes) {
            guess(p);
          }
        }
        return sw.elapsedMicroseconds / (rounds * prefixes.length);
      }

      for (final p in prefixes) {
        expect(
          guessV3SpendCategoryFromIndex(
            name: p,
            index: index,
            available: _categories,
          )?.reason == V3SpendCategoryGuessReason.name,
          _guessByFullScan(p, all) != null,
          reason: p,
        );
      }
      final before = perKeyUs((p) => _guessByFullScan(p, all));
      final after = perKeyUs(
        (p) => guessV3SpendCategoryFromIndex(
          name: p,
          index: index,
          available: available,
        ),
      );
      final buildSw = Stopwatch()..start();
      V3SpendNameIndex.build(all);
      final buildMs = buildSw.elapsedMicroseconds / 1000.0;

      final s = _stats(frames);
      _record('spend_step1_typing_5000', {
        ...s,
        'spends': all.length,
        'distinct_names': index.length,
        'keys': name.length,
        'guess_per_key_full_scan_us': _r(before),
        'guess_per_key_index_us': _r(after),
        'index_build_once_ms': _r(buildMs),
      });
      expect(after, lessThan(before), reason: 'the index must beat a scan');
      expect(tester.takeException(), isNull);
      _expectBudget('spend step 1 typing', s);
    });
  });

  testWidgets('V3.16j Bills with a Skipped list (60 bills, 8 skipped): the '
      'scroll to the list and the view switch', (tester) async {
    final f = _billsWithSkips();
    await withClock(Clock.fixed(f.now), () async {
      final bench = _Bench(tester);
      await bench.start(
        f.providerOverrides(),
        const V3BillsPage(hasBottomNav: false),
      );
      final scrollable = find
          .descendant(
            of: find.byKey(V3BillsPage.pageKey),
            matching: find.byType(Scrollable),
          )
          .first;

      Future<List<double>> scrollDown() async {
        final out = <double>[];
        for (var i = 0; i < 12; i++) {
          await tester.drag(scrollable, const Offset(0, -600));
          out.addAll(await bench.frames(4));
        }
        await tester.pumpAndSettle();
        return out;
      }

      Future<List<double>> scrollUp() async {
        await tester.fling(scrollable, const Offset(0, 20000), 8000);
        await tester.pumpAndSettle();
        return const [];
      }

      await scrollDown(); // warm
      await scrollUp();
      final scroll = await scrollDown();
      await tester.ensureVisible(find.byKey(V3BillsPage.skippedSectionKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3BillsPage.skippedSectionKey), findsOneWidget);
      final undo = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith(
              'v3_bills_skipped_undo_',
            ),
      );
      expect(undo, findsNWidgets(8));
      await scrollUp();

      await bench.pick(V3View.viewer); // warm
      await bench.pick(V3View.together);
      final view = <double>[];
      for (final v in [V3View.viewer, V3View.partner, V3View.together]) {
        view.addAll(await bench.pick(v));
      }

      final ss = _stats(scroll);
      _record('bills_skipped_scroll', {...ss, 'skipped': 8});
      final sv = _stats(view);
      _record('bills_skipped_view_switch', {...sv, 'skipped': 8});
      expect(tester.takeException(), isNull);
      _expectBudget('bills skipped scroll', ss);
      _expectBudget('bills skipped view switch', sv);
    });
  });

  testWidgets('V3.16j Loans (19 loans): Get loan-free sooner\'s chips',
      (tester) async {
    final f = V3CommitmentFixtures.today();
    expect(f.loansOverview().runningLoans, hasLength(19));
    await withClock(Clock.fixed(f.now), () async {
      final bench = _Bench(tester);
      await bench.start(
        f.providerOverrides(),
        const V3LoansPage(hasBottomNav: false),
      );
      await tester.ensureVisible(find.byKey(V3LoansPage.extraChipsRowKey));
      await tester.pumpAndSettle();

      Future<List<double>> round() async {
        final out = <double>[];
        for (final extra in const [2000, 5000, 10000, 0]) {
          await tester.tap(find.byKey(V3LoansPage.extraChipKey(extra)));
          out.addAll(await bench.frames(12));
          await tester.pumpAndSettle();
          if (extra == 5000) {
            expect(find.byKey(V3LoansPage.whichLoanLineKey), findsOneWidget);
          }
        }
        return out;
      }

      await round(); // warm
      final frames = [...await round(), ...await round()];
      final s = _stats(frames);
      _record('loans_19_extra_chips', {...s, 'loans': 19, 'taps': 8});
      expect(tester.takeException(), isNull);
      _expectBudget('loans extra chips', s);
    });
  });
}
