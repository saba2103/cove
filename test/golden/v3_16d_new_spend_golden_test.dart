// V3.16d goldens at 393 and 320: New spend step 1 empty (692:18504, the
// time-of-day guess), typed with a guess ("Namdhari's" style, the name picked
// last time), More: every category (692:19155), and step 2 led by the name
// (692:18587).
import 'package:clock/clock.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

void _noop() {}
void _noopClose(String? _) {}
void _noopDraft(V3SpendStep1Draft _) {}

const _sizes = [Size(393, 852), Size(320, 852)];

Widget _host({required Widget sheet, Widget? background}) => Scaffold(
  backgroundColor: V3Colors.bg,
  body: Stack(
    fit: StackFit.expand,
    children: [
      const ColoredBox(color: V3Colors.bg),
      if (background != null) ...[
        const ColoredBox(color: V3Colors.scrim),
        Align(
          alignment: Alignment.bottomCenter,
          child: IgnorePointer(child: background),
        ),
      ],
      const ColoredBox(color: V3Colors.scrim),
      Align(alignment: Alignment.bottomCenter, child: sheet),
    ],
  ),
);

V3AddSpendStep1Sheet _step1({String raw = '', String name = ''}) =>
    V3AddSpendStep1Sheet(
      initialRawAmount: raw,
      initialName: name,
      onBack: _noop,
      onClose: _noop,
      onNext: _noopDraft,
    );

void main() {
  setUpAll(TestWidgetsFlutterBinding.ensureInitialized);

  testWidgets('step 1, empty: Cove picks for the time of day', (tester) async {
    final f = V3SpendFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_16d_step1_empty',
      const SizedBox.shrink(),
      widths: _sizes,
      textScales: const [1.0],
      clock: Clock.fixed(f.now),
      overrides: f.providerOverrides(),
      wrap: (_) => _host(sheet: _step1()),
    );
    expect(find.byKey(V3AddSpendStep1Sheet.guessLineKey), findsOneWidget);
  });

  testWidgets('step 1, typed with a guess from the name', (tester) async {
    final f = V3SpendFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_16d_step1_guess',
      const SizedBox.shrink(),
      widths: _sizes,
      textScales: const [1.0],
      clock: Clock.fixed(f.now),
      overrides: f.providerOverrides(),
      wrap: (_) => _host(sheet: _step1(raw: '842', name: 'Blinkit, milk')),
    );
    expect(
      find.text('Picked from “Blinkit, milk” last time. Tap to change.'),
      findsOneWidget,
    );
  });

  testWidgets('More: every category', (tester) async {
    final f = V3SpendFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_16d_more',
      const SizedBox.shrink(),
      widths: _sizes,
      textScales: const [1.0],
      clock: Clock.fixed(f.now),
      overrides: f.providerOverrides(),
      wrap: (_) => _host(
        background: _step1(raw: '842', name: 'Blinkit, milk'),
        sheet: const V3SpendCategoryMoreSheet(selected: 'Groceries'),
      ),
    );
  });

  testWidgets('step 2 leads with the name', (tester) async {
    final now = DateTime(2026, 10, 21, 14, 14);
    final f = V3SpendFixtures.today();
    await v3ScreenGoldenMatrix(
      tester,
      'v3_16d_step2',
      const SizedBox.shrink(),
      widths: _sizes,
      textScales: const [1.0],
      clock: Clock.fixed(now),
      overrides: f.providerOverrides(),
      wrap: (_) => _host(
        sheet: V3AddSpendStep2Sheet(
          step1Draft: const V3SpendStep1Draft(
            rawAmount: '842',
            amount: 842,
            category: 'Groceries',
            name: 'Namdhari’s',
          ),
          initialStep2Draft: V3SpendStep2Draft(
            whose: V3SpendWhose.both,
            paymentMethod: V3SpendPaymentMethod.upi,
            when: now,
          ),
          onBack: _noop,
          onClose: _noopClose,
        ),
      ),
    );
  });
}
