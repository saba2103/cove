// Profile-mode FrameTiming benchmark for V3.5g item 6 (the V3.1g-fix
// methodology of integration_test/v3_home_perf_test.dart, as in V3.4l):
//   1. Accounts and cards list with 15 accounts,
//   2. Card page with 400 spends (plus 60 card EMIs),
//   3. Bank page with 40 auto-debits,
//   4. Add a spend Step 2 with six cards.
//
// IMPORTANT: run ONLY on a dedicated test device or emulator, or pass
// `--keep-app-running` AFTER "Back up now" AND installing `app-release.apk`.
// Without `--keep-app-running`, `flutter drive` uninstalls `com.app.cove` when
// it finishes, which wipes the SQLite database and Android Keystore E2EE key on
// that device. Never point it at a phone that holds real data without
// `--keep-app-running`:
//   flutter drive --no-dds --keep-app-running \
//     --driver=test_driver/perf_driver.dart \
//     --target=integration_test/v3_phase5_perf_test.dart \
//     --profile -d <test_device_or_emulator_id>
import 'dart:async' show unawaited;
import 'dart:convert' show jsonEncode;
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:cove/core/theme/cove_theme.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:integration_test/integration_test.dart';

double _percentile(List<double> sorted, double p) {
  if (sorted.isEmpty) return 0.0;
  final idx = ((sorted.length - 1) * p).round().clamp(0, sorted.length - 1);
  return double.parse(sorted[idx].toStringAsFixed(2));
}

Map<String, dynamic> _summarize(List<FrameTiming> timings) {
  if (timings.isEmpty) {
    return <String, dynamic>{'frames': 0};
  }
  List<double> ms(Duration Function(FrameTiming) pick) =>
      (timings.map((t) => pick(t).inMicroseconds / 1000.0).toList()..sort());
  final build = ms((t) => t.buildDuration);
  final raster = ms((t) => t.rasterDuration);
  final total = ms((t) => t.totalSpan);
  final over16 = total.where((v) => v > 16.7).length;
  return <String, dynamic>{
    'frames': timings.length,
    'build_p50_ms': _percentile(build, 0.50),
    'build_p90_ms': _percentile(build, 0.90),
    'build_p99_ms': _percentile(build, 0.99),
    'build_worst_ms': double.parse(build.last.toStringAsFixed(2)),
    'raster_p50_ms': _percentile(raster, 0.50),
    'raster_p90_ms': _percentile(raster, 0.90),
    'raster_p99_ms': _percentile(raster, 0.99),
    'raster_worst_ms': double.parse(raster.last.toStringAsFixed(2)),
    'total_p50_ms': _percentile(total, 0.50),
    'total_p90_ms': _percentile(total, 0.90),
    'total_p99_ms': _percentile(total, 0.99),
    'total_worst_ms': double.parse(total.last.toStringAsFixed(2)),
    'over_16_7ms_count': over16,
    'over_16_7ms_pct':
        double.parse((over16 * 100.0 / total.length).toStringAsFixed(2)),
  };
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets(
    'V3.5g profile FrameTiming benchmark: Accounts list (15), Card page (400 spends), Bank page (40 auto-debits), Add spend (6 cards) (p99 < 16ms, > 16.7ms < 1%)',
    (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      await V3Icons.precacheAll();
      final heavy = V3AccountFixtures.heavyPerformance(bankAutoDebits: 40);
      final sixCards = V3AccountFixtures.today();

      Future<void> open(V3AccountFixture fixture, Widget home) async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: fixture.providerOverrides(),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: CoveTheme.lightTheme,
              home: Center(
                child: SizedBox(width: 411, height: 760, child: home),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      ScrollPosition position([Finder? scrollable]) =>
          tester
              .state<ScrollableState>(
                (scrollable ?? find.byType(Scrollable)).first,
              )
              .position;

      Future<void> scrollRoundTrips(
        int trips, [
        Finder? scrollable,
        double? maxTargetExtent,
      ]) async {
        final pos = position(scrollable);
        final target = maxTargetExtent == null
            ? pos.maxScrollExtent
            : math.min(pos.maxScrollExtent, maxTargetExtent);
        for (var pass = 0; pass < trips; pass++) {
          unawaited(
            pos.animateTo(
              target,
              duration: const Duration(milliseconds: 800),
              curve: Curves.easeInOut,
            ),
          );
          await tester.pumpAndSettle();
          unawaited(
            pos.animateTo(
              0.0,
              duration: const Duration(milliseconds: 800),
              curve: Curves.easeInOut,
            ),
          );
          await tester.pumpAndSettle();
        }
      }

      Future<Map<String, dynamic>> measure(
        String key,
        Future<void> Function() body,
      ) async {
        final frames = <FrameTiming>[];
        void onTimings(List<FrameTiming> list) => frames.addAll(list);
        await binding.traceAction(() async {
          SchedulerBinding.instance.addTimingsCallback(onTimings);
          try {
            await body();
            await Future<void>.delayed(const Duration(milliseconds: 100));
          } finally {
            SchedulerBinding.instance.removeTimingsCallback(onTimings);
          }
        }, reportKey: key);
        return _summarize(frames);
      }

      final report = <String, dynamic>{
        'accounts': 15,
        'card_spends': 400,
        'bank_auto_debits': 40,
        'add_spend_cards': 6,
      };

      await withClock(Clock.fixed(heavy.now), () async {
        // 1. Accounts and cards list with 15 accounts.
        await open(heavy, const V3AccountsAndCardsPage());
        await scrollRoundTrips(1); // warm-up, discarded
        report['accounts_list_15'] = await measure(
          'v3_accounts_list_15',
          () async {
            await scrollRoundTrips(3);
          },
        );

        // 2. Card page with 400 spends (6,000dp/sec brisk fling across 4,800dp).
        await open(
          heavy,
          V3ToastHost(
            // V3.14e: the card is a tall item sheet.
            child: V3ItemSheetPreview(
              background: const ColoredBox(color: Colors.white),
              page: V3AccountItem.pageById(
                V3AccountFixture.cardRegaliaId,
                isCard: true,
              ),
            ),
          ),
        );
        await scrollRoundTrips(1, null, 4800.0);
        report['card_page_400_spends'] = await measure(
          'v3_card_page_400_spends',
          () async {
            await scrollRoundTrips(3, null, 4800.0);
          },
        );

        // 3. Bank page with 40 auto-debits.
        await open(
          heavy,
          V3ToastHost(
            // V3.14e: the account is a tall item sheet.
            child: V3ItemSheetPreview(
              background: const ColoredBox(color: Colors.white),
              page: V3AccountItem.pageById(
                V3AccountFixture.bank7781Id,
                isCard: false,
              ),
            ),
          ),
        );
        await scrollRoundTrips(1);
        report['bank_page_40_auto_debits'] = await measure(
          'v3_bank_page_40_auto_debits',
          () async {
            await scrollRoundTrips(3);
          },
        );

        // 4. Add a spend Step 2 with six cards.
        await open(
          sixCards,
          Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: V3AddSpendStep2Sheet(
                step1Draft: const V3SpendStep1Draft(
                  rawAmount: '842',
                  amount: 842,
                  category: 'Groceries',
                ),
                onClose: (_) {},
              ),
            ),
          ),
        );
        final horizScrollable = find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.right,
        );
        await scrollRoundTrips(1, horizScrollable);
        final cardIds = sixCards.accounts
            .where((a) => a.kind == AccountKind.card.wireValue)
            .map((a) => a.id)
            .toList(growable: false);
        report['add_spend_6_cards'] = await measure(
          'v3_add_spend_6_cards',
          () async {
            await scrollRoundTrips(2, horizScrollable);
            for (final id in cardIds) {
              final chip = find.byKey(V3AddSpendStep2Sheet.cardChipKey(id));
              await tester.ensureVisible(chip);
              await tester.tap(chip);
              await tester.pumpAndSettle();
            }
          },
        );
      });

      (binding.reportData ??=
              <String, dynamic>{})['v3_phase5_profile_timings'] =
          report;
      // ignore: avoid_print
      print('V3_PHASE5_PROFILE_TIMINGS:${jsonEncode(report)}');

      for (final key in <String>[
        'accounts_list_15',
        'card_page_400_spends',
        'bank_page_40_auto_debits',
        'add_spend_6_cards',
      ]) {
        final summary = report[key] as Map<String, dynamic>;
        expect(summary['frames'] as int, greaterThan(15), reason: key);
        expect(
          summary['total_p99_ms'] as double,
          lessThan(16.0),
          reason: '$key p99 total must stay under 16ms after warm-up',
        );
        expect(
          summary['over_16_7ms_pct'] as double,
          lessThan(1.0),
          reason: '$key frames over 16.7ms must stay under 1%',
        );
      }
    },
  );
}
