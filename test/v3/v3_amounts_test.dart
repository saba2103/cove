import 'package:cove/core/utils/cove_currency_formatter.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/theme/v3_type.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';

void main() {
  group('formatCoveAmount — table-driven full and compact modes (68 cases)', () {
    // (input, expectedFull, expectedCompact, expectedCompactWithRupee)
    const cases = <(num, String, String, String)>[
      // Zero and sub-paise boundaries (never negative zero)
      (0, '0', '0', '₹0'),
      (-0.0, '0', '0', '₹0'),
      (0.004, '0', '0', '₹0'),
      (-0.004, '0', '0', '₹0'),
      (0.005, '0.01', '0', '₹0'),
      (0.49, '0.49', '0', '₹0'),
      (0.5, '0.50', '1', '₹1'),

      // Below ₹1,000 (compact shows whole number rounded half up)
      (1, '1', '1', '₹1'),
      (12.5, '12.50', '13', '₹13'),
      (42, '42', '42', '₹42'),
      (42.49, '42.49', '42', '₹42'),
      (42.5, '42.50', '43', '₹43'),
      (42.555, '42.56', '43', '₹43'),
      (100.005, '100.01', '100', '₹100'),
      (500, '500', '500', '₹500'),
      (842, '842', '842', '₹842'),
      (999, '999', '999', '₹999'),
      (999.49, '999.49', '999', '₹999'),
      (999.5, '999.50', '1K', '₹1K'),

      // Thousands tier: ₹1,000 to ₹99,999 (1 decimal, trailing .0 dropped)
      (1000, '1,000', '1K', '₹1K'),
      (1001, '1,001', '1K', '₹1K'),
      (1049, '1,049', '1K', '₹1K'),
      (1049.99, '1,049.99', '1K', '₹1K'),
      (1050, '1,050', '1.1K', '₹1.1K'),
      (1099, '1,099', '1.1K', '₹1.1K'),
      (1100, '1,100', '1.1K', '₹1.1K'),
      (1550, '1,550', '1.6K', '₹1.6K'),
      (1600, '1,600', '1.6K', '₹1.6K'),
      (1950, '1,950', '2K', '₹2K'),
      (2300, '2,300', '2.3K', '₹2.3K'),
      (3600, '3,600', '3.6K', '₹3.6K'),
      (9949, '9,949', '9.9K', '₹9.9K'),
      (9950, '9,950', '10K', '₹10K'),
      (10000, '10,000', '10K', '₹10K'),
      (11600, '11,600', '11.6K', '₹11.6K'),
      (19000, '19,000', '19K', '₹19K'),
      (38420, '38,420', '38.4K', '₹38.4K'),
      (38449, '38,449', '38.4K', '₹38.4K'),
      (38450, '38,450', '38.5K', '₹38.5K'),
      (50000, '50,000', '50K', '₹50K'),
      (99900, '99,900', '99.9K', '₹99.9K'),
      (99949, '99,949', '99.9K', '₹99.9K'),
      (99950, '99,950', '1L', '₹1L'),
      (99999, '99,999', '1L', '₹1L'),

      // Lakh tier: ₹1,00,000 to ₹9,99,999 (2 decimals, trailing zeros dropped)
      (100000, '1,00,000', '1L', '₹1L'),
      (100499, '1,00,499', '1L', '₹1L'),
      (100500, '1,00,500', '1.01L', '₹1.01L'),
      (105000, '1,05,000', '1.05L', '₹1.05L'),
      (145907, '1,45,907', '1.46L', '₹1.46L'),
      (146000, '1,46,000', '1.46L', '₹1.46L'),
      (146499, '1,46,499', '1.46L', '₹1.46L'),
      (146500, '1,46,500', '1.47L', '₹1.47L'),
      (510000, '5,10,000', '5.1L', '₹5.1L'),
      (550000, '5,50,000', '5.5L', '₹5.5L'),
      (649000, '6,49,000', '6.49L', '₹6.49L'),
      (999000, '9,99,000', '9.99L', '₹9.99L'),
      (999499, '9,99,499', '9.99L', '₹9.99L'),
      (999500, '9,99,500', '10L', '₹10L'),
      (999999, '9,99,999', '10L', '₹10L'),

      // 10 Lakh and up: 1 decimal, trailing .0 dropped
      (1000000, '10,00,000', '10L', '₹10L'),
      (1049999, '10,49,999', '10.5L', '₹10.5L'),
      (1050000, '10,50,000', '10.5L', '₹10.5L'),
      (2330000, '23,30,000', '23.3L', '₹23.3L'),
      (2334999, '23,34,999', '23.3L', '₹23.3L'),
      (2335000, '23,35,000', '23.4L', '₹23.4L'),
      (4390000, '43,90,000', '43.9L', '₹43.9L'),
      (9995000, '99,95,000', '100L', '₹100L'),
      (10000000, '1,00,00,000', '100L', '₹100L'),
      (100000000, '10,00,00,000', '1,000L', '₹1,000L'),

      // Negatives across every tier (true minus U+2212 before symbol)
      (-1, '−1', '−1', '−₹1'),
      (-42.5, '−42.50', '−43', '−₹43'),
      (-999, '−999', '−999', '−₹999'),
      (-999.5, '−999.50', '−1K', '−₹1K'),
      (-1000, '−1,000', '−1K', '−₹1K'),
      (-1049, '−1,049', '−1K', '−₹1K'),
      (-1050, '−1,050', '−1.1K', '−₹1.1K'),
      (-2300, '−2,300', '−2.3K', '−₹2.3K'),
      (-38420, '−38,420', '−38.4K', '−₹38.4K'),
      (-99999, '−99,999', '−1L', '−₹1L'),
      (-100000, '−1,00,000', '−1L', '−₹1L'),
      (-146000, '−1,46,000', '−1.46L', '−₹1.46L'),
      (-999999, '−9,99,999', '−10L', '−₹10L'),
      (-1000000, '−10,00,000', '−10L', '−₹10L'),
      (-2330000, '−23,30,000', '−23.3L', '−₹23.3L'),
      (-10000000, '−1,00,00,000', '−100L', '−₹100L'),
    ];

    test('covers at least 50 table-driven cases', () {
      expect(cases.length, greaterThanOrEqualTo(50));
    });

    for (final (input, expectedFull, expectedCompact, expectedRupee) in cases) {
      test('amount $input -> full "$expectedFull", compact "$expectedCompact"', () {
        final full = formatCoveAmount(input);
        final compact = formatCoveAmount(input, compact: true);
        final compactRupee =
            formatCoveAmount(input, compact: true, symbol: '₹');
        final currencyCompact =
            formatCoveCurrency(input, '₹', compact: true);

        expect(full, expectedFull);
        expect(compact, expectedCompact);
        expect(compactRupee, expectedRupee);
        expect(currencyCompact, expectedRupee);

        // Never emit ASCII hyphen-minus or double-decimal artefacts like 38.4.4K
        expect(full.contains('-'), isFalse);
        expect(compact.contains('-'), isFalse);
        expect(RegExp(r'\..*\.').hasMatch(compact), isFalse);
      });
    }
  });

  group('largestRemainderShares', () {
    test('sums to 100 across side-by-side shares and handles edge cases', () {
      expect(largestRemainderShares(const []), isEmpty);
      expect(largestRemainderShares(const [0, 0, 0]), [0, 0, 0]);
      expect(largestRemainderShares(const [-10, 0]), [0, 0]);
      expect(largestRemainderShares(const [42]), [100]);
      expect(largestRemainderShares(const [50, 50]), [50, 50]);
      expect(largestRemainderShares(const [1, 1, 1]), [34, 33, 33]);
      expect(largestRemainderShares(const [21560, 16860]), [56, 44]);
      expect(
        largestRemainderShares(const [10, 10, 10, 10, 10, 10]),
        [17, 17, 17, 17, 16, 16],
      );

      final catShares = largestRemainderShares(
        const [9200, 8630, 4480, 4350, 3780, 3180, 2491, 2309],
      );
      expect(catShares.fold<int>(0, (a, b) => a + b), 100);
      expect(catShares, [24, 22, 12, 11, 10, 8, 7, 6]);
    });
  });

  group('CoveAmount widget', () {
    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      await loadCoveFonts();
    });

    testWidgets(
      'renders ₹ at 50% size when digits >= 40dp and 100% below 40dp, always in SpaceMonoCove',
      (tester) async {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Column(
              children: const [
                CoveAmount(
                  key: Key('hero'),
                  amount: 38420,
                  style: V3Text.monoHero,
                  color: V3Colors.ink,
                ),
                CoveAmount(
                  key: Key('big'),
                  amount: 649000,
                  compact: true,
                  style: V3Text.monoBig,
                  color: V3Colors.ink,
                ),
                CoveAmount(
                  key: Key('widget'),
                  amount: 38420,
                  compact: true,
                  style: V3Text.monoWidget,
                  color: V3Colors.burnt,
                ),
                CoveAmount(
                  key: Key('neg_urbanist'),
                  amount: -2300,
                  compact: true,
                  style: V3Text.rowTitle,
                  color: V3Colors.burnt,
                ),
              ],
            ),
          ),
        );

        RichText richOf(String key) => tester.widget<RichText>(
              find.descendant(
                of: find.byKey(Key(key)),
                matching: find.byType(RichText),
              ),
            );

        // 1. Hero (42dp >= 40): ₹ at 21dp (50%), digits at 42dp
        final heroRoot = richOf('hero').text as TextSpan;
        expect(heroRoot.toPlainText(), '₹38,420');
        expect(heroRoot.style!.fontFamily, V3Text.monoFamily);
        expect(heroRoot.style!.fontSize, 42.0);
        final heroInner = heroRoot.children!.single as TextSpan;
        final heroRupee = heroInner.children!.first as TextSpan;
        expect(heroRupee.text, '₹');
        expect(heroRupee.style!.fontSize, 21.0);
        expect(heroRupee.style!.fontFamily, V3Text.monoFamily);

        // 2. Big (44dp >= 40): ₹ at 22dp (50%), compact 6.49L
        final bigRoot = richOf('big').text as TextSpan;
        expect(bigRoot.toPlainText(), '₹6.49L');
        final bigInner = bigRoot.children!.single as TextSpan;
        final bigRupee = bigInner.children!.first as TextSpan;
        expect(bigRupee.style!.fontSize, 22.0);

        // 3. Widget (32dp < 40): ₹ at same size (32dp)
        final widgetRoot = richOf('widget').text as TextSpan;
        expect(widgetRoot.toPlainText(), '₹38.4K');
        expect(widgetRoot.style!.fontSize, 32.0);
        final widgetInner = widgetRoot.children!.single as TextSpan;
        final widgetRupee = widgetInner.children!.first as TextSpan;
        expect(widgetRupee.text, '₹');
        expect(widgetRupee.style, isNull); // inherits 32dp root style

        // 4. Negative with Urbanist style passed in: forced to SpaceMonoCove + true minus
        final negRoot = richOf('neg_urbanist').text as TextSpan;
        expect(negRoot.toPlainText(), '−₹2.3K');
        expect(negRoot.style!.fontFamily, V3Text.monoFamily);
      },
    );

    testWidgets('respects system TextScaler without clamping', (tester) async {
      Future<double> measureHeight(double scale) async {
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: const Directionality(
              textDirection: TextDirection.ltr,
              child: Center(
                child: CoveAmount(
                  key: Key('scaled_amt'),
                  amount: 38420,
                  style: V3Text.monoHero,
                ),
              ),
            ),
          ),
        );
        return tester.getSize(find.byKey(const Key('scaled_amt'))).height;
      }

      final h1 = await measureHeight(1.0);
      final h2 = await measureHeight(2.0);
      expect(h2, closeTo(h1 * 2.0, 2.0));
    });
  });
}
