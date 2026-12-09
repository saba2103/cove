// V3.16i goldens at 393 and 320: Close early with 3 picked and the interest
// you skip (692:23488), the October report's top with the Spent card
// (692:17405), and a search with no results (692:32509).
import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/reports/v3_reports.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const tall = [Size(393, 1400), Size(320, 1700)];
  const phone = [Size(393, 852), Size(320, 568)];

  Future<void> shot(
    WidgetTester tester,
    String name,
    Widget screen,
    List<Override> overrides,
    DateTime now, {
    List<Size> widths = phone,
  }) =>
      v3ScreenGoldenMatrix(
        tester,
        name,
        V3ToastHost(child: screen),
        widths: widths,
        textScales: const [1.0],
        overrides: overrides,
        clock: Clock.fixed(now),
      );

  testWidgets('Close early, 3 picked', (tester) async {
    final f = V3CommitmentFixtures.today();
    await shot(
      tester,
      'v3_16i_close_early',
      const V3CloseEarlyPage(),
      f.providerOverrides(
        closeEarlyPickedIds: V3CommitmentFixture.defaultCloseEarlyPickedIds,
      ),
      f.now,
      widths: tall,
    );
  });

  testWidgets('October report, the top', (tester) async {
    final f = V3ReportFixtures.octoberOverBudget();
    await shot(
      tester,
      'v3_16i_october_report',
      Stack(
        fit: StackFit.expand,
        children: [
          const IgnorePointer(
            child: V3SpendsPage(enableAutoCelebration: false),
          ),
          const ColoredBox(color: V3Colors.scrim),
          Align(
            alignment: Alignment.bottomCenter,
            child: Builder(
              builder: (context) => ConstrainedBox(
                constraints: CoveMaxWidth.constraintsFor(context),
                child: V3MonthReportSheet(
                  month: f.reportMonth,
                  onDismiss: () {},
                ),
              ),
            ),
          ),
        ],
      ),
      f.providerOverrides(),
      f.moneyBase.now,
    );
  });

  testWidgets('Search, no results', (tester) async {
    final f = V3SpendFixtures.today();
    await shot(
      tester,
      'v3_16i_search_no_results',
      const V3SpendsSearchPage(
        initialQuery: 'pottery class',
        debounceDuration: Duration.zero,
      ),
      f.providerOverrides(),
      f.now,
    );
  });
}
