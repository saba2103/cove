// Profile-mode FrameTiming benchmark for V3.10i item 6 (the V3.1g-fix
// methodology of integration_test/v3_home_perf_test.dart): Home with the
// shared photo, Categories with 40 categories, a paper with a 10 page photo
// file, Spends and Loans with the Back row. Each page is pushed on a
// MaterialPageRoute and then flung; the frame timings of both are reported.
//
// IMPORTANT: run ONLY on a dedicated test device or emulator, or pass
// `--keep-app-running` AFTER "Back up now" AND installing `app-release.apk`.
// Without `--keep-app-running`, `flutter drive` uninstalls `com.app.cove` when
// it finishes, which wipes the SQLite database and Android Keystore E2EE key on
// that device. A profile build signed with another key can also force an
// uninstall. Never point it at a phone that holds real data:
//   flutter drive --no-dds --keep-app-running \
//     --driver=test_driver/perf_driver.dart \
//     --target=integration_test/v3_phase10_perf_test.dart \
//     --profile -d <test_device_or_emulator_id>
import 'dart:convert' show jsonEncode;

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/documents/v3_paper_page.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/more/more_fixtures.dart';
import 'package:cove/v3/more/profile/v3_categories_page.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:integration_test/integration_test.dart';

import '../test/golden/v3_documents_golden_test.dart' show documentsGoldenOverrides;
import '../test/golden/v3_home_golden_test.dart'
    show buildPopulatedHomeOverrides, createSharedHomePhotoFixture, kHomeEveningClock;
import '../test/performance/v3_phase10_scenarios.dart';

double _pct(List<double> sorted, double p) =>
    sorted.isEmpty ? 0 : double.parse(sorted[((sorted.length - 1) * p).round()].toStringAsFixed(2));

Map<String, dynamic> _summarize(List<FrameTiming> t) {
  if (t.isEmpty) return {'frames': 0};
  List<double> ms(Duration Function(FrameTiming) pick) => t.map((f) => pick(f).inMicroseconds / 1000.0).toList()..sort();
  final build = ms((f) => f.buildDuration);
  final raster = ms((f) => f.rasterDuration);
  final total = ms((f) => f.totalSpan);
  return {
    'frames': t.length,
    'build_p50_ms': _pct(build, 0.5),
    'build_p99_ms': _pct(build, 0.99),
    'raster_p50_ms': _pct(raster, 0.5),
    'raster_p99_ms': _pct(raster, 0.99),
    'total_p50_ms': _pct(total, 0.5),
    'total_p90_ms': _pct(total, 0.9),
    'total_p99_ms': _pct(total, 0.99),
    'total_worst_ms': _pct(total, 1.0),
    'over_16_7ms_count': total.where((v) => v > 16.7).length,
  };
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('V3.10i profile FrameTiming: push and scroll (p99 < 16ms)', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await V3Icons.precacheAll();
    final photo = await createSharedHomePhotoFixture(tester);
    final spends = V3SpendFixtures.today();
    final loans = V3CommitmentFixtures.today();
    final pages = <(String, Widget Function(), List<Override> Function(), Clock)>[
      (
        'home_shared_photo',
        () => V3Shell(selected: V3NavPlace.home, onSelect: (_) {}, onAdd: () {}, enableAutoReport: false),
        () => buildPopulatedHomeOverrides(couplePhoto: photo),
        kHomeEveningClock,
      ),
      (
        'categories_40',
        () => const V3CategoriesPage(),
        () => [...spends.providerOverrides(), v3CategorySettingsProvider.overrideWith(V3FortyCategories.new)],
        Clock.fixed(spends.now),
      ),
      (
        'paper_10_pages',
        () => const V3PaperPage(paperId: 'paper_car_insurance', hasBottomNav: false),
        () => documentsGoldenOverrides(v3PaperWithTenPages(), filesMime: 'image/png'),
        Clock.fixed(V3MoreFixture.now),
      ),
      ('spends', () => const V3SpendsPage(), spends.providerOverrides, Clock.fixed(spends.now)),
      ('loans', () => const V3LoansPage(), loans.providerOverrides, Clock.fixed(loans.now)),
    ];
    final report = <String, dynamic>{};

    for (final (key, page, overrides, clock) in pages) {
      final nav = GlobalKey<NavigatorState>();
      await withClock(clock, () async {
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: overrides(),
            child: MaterialApp(
              navigatorKey: nav,
              debugShowCheckedModeBanner: false,
              theme: CoveTheme.lightTheme,
              home: const SizedBox.shrink(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (final phase in ['push', 'scroll']) {
          final frames = <FrameTiming>[];
          void onTimings(List<FrameTiming> l) => frames.addAll(l);
          await binding.traceAction(() async {
            SchedulerBinding.instance.addTimingsCallback(onTimings);
            try {
              if (phase == 'push') {
                nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => page()));
              } else {
                await tester.fling(find.byType(Scrollable).first, const Offset(0, -900), 2400);
              }
              await tester.pumpAndSettle();
              await Future<void>.delayed(const Duration(milliseconds: 100));
            } finally {
              SchedulerBinding.instance.removeTimingsCallback(onTimings);
            }
          }, reportKey: 'v3_${key}_$phase');
          report['v3_${key}_$phase'] = _summarize(frames);
        }
      });
    }

    (binding.reportData ??= <String, dynamic>{})['v3_phase10_profile_timings'] = report;
    // ignore: avoid_print
    print('V3_PHASE10_PROFILE_TIMINGS:${jsonEncode(report)}');
    for (final e in report.entries) {
      expect((e.value as Map<String, dynamic>)['total_p99_ms'] as double, lessThan(16.0), reason: e.key);
    }
  });
}
