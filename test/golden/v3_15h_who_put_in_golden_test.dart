// V3.15h: each holding says who put in what (change log 24). The Mutual funds
// sheet (692:30542), Edit Mutual funds (692:31175) and Bring in › one kind
// with each Who put it in choice (692:32156), at 393 and 320.
import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/v3/accounts/account_fixtures.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

const _tall = <Size>[Size(393, 2000), Size(320, 2400)];

Widget _sheetHost(Widget sheet) => Scaffold(
      backgroundColor: V3Colors.bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: V3Colors.scrim),
          Align(
            alignment: Alignment.bottomCenter,
            child: Builder(
              builder: (context) => ConstrainedBox(
                constraints: CoveMaxWidth.constraintsFor(context),
                child: sheet,
              ),
            ),
          ),
        ],
      ),
    );

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    V3SavingCelebrationActedNotifier.resetTestState();
  });

  final f = V3SavingsFixtures.today();
  const behind = ColoredBox(color: V3Colors.bg);

  Future<void> holding(WidgetTester tester, String name, {Key? pencil}) =>
      v3ScreenGoldenMatrix(
        tester,
        name,
        V3ToastHost(
          child: V3ItemSheetPreview(
            background: behind,
            page: V3HoldingItem.pageById('mutual_funds', name: 'Mutual funds'),
          ),
        ),
        widths: _tall,
        textScales: const [1.0],
        overrides: f.providerOverrides(),
        clock: Clock.fixed(f.now),
        onCapture: (t, path, _, _) async {
          if (pencil != null) {
            await t.tap(find.byKey(pencil));
            await t.pumpAndSettle();
          }
          await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
          await t.pumpWidget(const SizedBox());
        },
      );

  testWidgets('Mutual funds sheet', (tester) async {
    await holding(tester, 'v3_15h_mutual_funds');
  });

  testWidgets('Edit Mutual funds', (tester) async {
    await holding(tester, 'v3_15h_edit_mutual_funds',
        pencil: V3HoldingView.editKey);
  });

  final choices = <String, V3WhoPutInDraft>{
    'you': const V3WhoPutInDraft(who: SavingPutInBy.you),
    'ancy': const V3WhoPutInDraft(who: SavingPutInBy.ancy),
    'both_half': const V3WhoPutInDraft(),
    'both_set': const V3WhoPutInDraft(
      split: V3PutInSplit.setAmounts,
      rawYours: '70,000',
    ),
  };
  for (final c in choices.entries) {
    testWidgets('Bring in one kind, ${c.key}', (tester) async {
      final drafts = V3BringInSamples.drafts(
        accountRef: V3AccountFixture.bank7781Id,
      );
      drafts['mutual_funds'] = [
        drafts['mutual_funds']!.first.copyWith(who: c.value),
      ];
      await v3ScreenGoldenMatrix(
        tester,
        'v3_15h_bring_in_${c.key}',
        _sheetHost(
          V3BringInSheet(
            initialStep: 2,
            initialPicks: V3BringInSamples.picks,
            initialDrafts: drafts,
          ),
        ),
        widths: _tall,
        textScales: const [1.0],
        overrides: f.providerOverrides(),
        clock: Clock.fixed(f.now),
      );
    });
  }
}
