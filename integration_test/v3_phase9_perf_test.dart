// Profile-mode FrameTiming benchmark for V3.9i item 4 (the V3.1g-fix
// methodology of integration_test/v3_home_perf_test.dart): the three pages
// with the largest SVGs open on a MaterialPageRoute, first with the SVG cache
// empty (cold, the parse runs in an isolate) and then warm. For each it
// reports the frame timings of the open and the time from the push to the
// first frame that draws the picture.
//
// IMPORTANT: run ONLY on a dedicated test device or emulator, or pass
// `--keep-app-running` AFTER "Back up now" AND installing `app-release.apk`.
// Without `--keep-app-running`, `flutter drive` uninstalls `com.app.cove` when
// it finishes, which wipes the SQLite database and Android Keystore E2EE key on
// that device. Never point it at a phone that holds real data without
// `--keep-app-running`:
//   flutter drive --no-dds --keep-app-running \
//     --driver=test_driver/perf_driver.dart \
//     --target=integration_test/v3_phase9_perf_test.dart \
//     --profile -d <test_device_or_emulator_id>
import 'dart:convert' show jsonEncode;

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/v3/joining/v3_welcome_screen.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
import 'package:cove/v3/widgets/v3_illustration.dart';
import 'package:cove/v3/widgets/v3_illustration_names.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:integration_test/integration_test.dart';

import '../test/golden/v3_celebration_illustrations_golden_test.dart'
    show celebrationFrames;
import '../test/v3/joining_harness.dart';

double _pct(List<double> sorted, double p) => sorted.isEmpty
    ? 0
    : double.parse(
        sorted[((sorted.length - 1) * p).round()].toStringAsFixed(2),
      );

Map<String, dynamic> _summarize(List<FrameTiming> t) {
  if (t.isEmpty) return {'frames': 0};
  List<double> ms(Duration Function(FrameTiming) pick) =>
      t.map((f) => pick(f).inMicroseconds / 1000.0).toList()..sort();
  final build = ms((f) => f.buildDuration);
  final raster = ms((f) => f.rasterDuration);
  final total = ms((f) => f.totalSpan);
  final over = total.where((v) => v > 16.7).length;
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
    'over_16_7ms_count': over,
  };
}

class _Page {
  final String key;
  final String art;
  final Widget Function() page;
  final List<Override> Function() overrides;
  final DateTime now;
  const _Page(this.key, this.art, this.page, this.overrides, this.now);
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets(
    'V3.9i profile FrameTiming: Savings day one, Welcome, Fund full open (p99 < 16ms)',
    (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      await V3Icons.precacheAll();
      final savings = V3SavingsFixtures.dayOne();
      final fund = celebrationFrames().firstWhere(
        (c) => c.art == V3Art.fundFull,
      );
      final pages = [
        _Page('savings_day_one', V3Art.savings, () => const V3SavingsPage(),
            savings.providerOverrides, savings.now),
        _Page('welcome', V3Art.welcome, () => const V3WelcomeScreen(),
            () => joiningOverrides(JoinScript()), DateTime(2026, 6, 1, 9)),
        _Page('fund_full', V3Art.fundFull, fund.page, fund.overrides, fund.now),
      ];
      final report = <String, dynamic>{};

      for (final p in pages) {
        for (final warm in [false, true]) {
          if (!warm) svg.cache.clear();
          final nav = GlobalKey<NavigatorState>();
          await withClock(Clock.fixed(p.now), () async {
            await tester.pumpWidget(
              ProviderScope(
                key: UniqueKey(),
                overrides: p.overrides(),
                child: MaterialApp(
                  navigatorKey: nav,
                  debugShowCheckedModeBanner: false,
                  theme: CoveTheme.lightTheme,
                  home: const SizedBox.shrink(),
                ),
              ),
            );
            await tester.pumpAndSettle();
            final drawn = find.descendant(
              of: find.byWidgetPredicate(
                (w) => w is V3Illustration && w.name == p.art,
              ),
              matching: find.byWidgetPredicate(
                (w) => w.runtimeType.toString().startsWith('_Raw'),
              ),
            );
            final frames = <FrameTiming>[];
            void onTimings(List<FrameTiming> l) => frames.addAll(l);
            double? firstPaintMs;
            final key = 'v3_${p.key}_${warm ? 'warm' : 'cold'}';
            await binding.traceAction(() async {
              SchedulerBinding.instance.addTimingsCallback(onTimings);
              try {
                final sw = Stopwatch()..start();
                nav.currentState!.push(
                  MaterialPageRoute<void>(builder: (_) => p.page()),
                );
                while (sw.elapsedMilliseconds < 1500) {
                  await tester.pump();
                  if (firstPaintMs == null && drawn.evaluate().isNotEmpty) {
                    firstPaintMs = sw.elapsedMicroseconds / 1000.0;
                  }
                }
                await tester.pumpAndSettle();
                await Future<void>.delayed(const Duration(milliseconds: 100));
              } finally {
                SchedulerBinding.instance.removeTimingsCallback(onTimings);
              }
            }, reportKey: key);
            report[key] = {
              ..._summarize(frames),
              'first_paint_ms': firstPaintMs,
            };
          });
        }
      }

      (binding.reportData ??= <String, dynamic>{})['v3_phase9_profile_timings'] =
          report;
      // ignore: avoid_print
      print('V3_PHASE9_PROFILE_TIMINGS:${jsonEncode(report)}');
      for (final entry in report.entries) {
        final s = entry.value as Map<String, dynamic>;
        expect(s['first_paint_ms'], isNotNull, reason: entry.key);
        if (entry.key.endsWith('warm')) {
          expect(s['total_p99_ms'] as double, lessThan(16.0), reason: entry.key);
        }
      }
    },
  );
}
