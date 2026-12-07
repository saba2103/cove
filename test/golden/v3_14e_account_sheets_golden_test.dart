import 'package:clock/clock.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

/// V3.14e goldens at 393 and 320: the tall Card view (692:44807 HDFC
/// Regalia) and Edit card (692:32715), the tall Account view (692:45081
/// Bank ••7781) and Edit account (692:32767).
void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const widths = [Size(393, 852), Size(320, 568)];
  const behind = ColoredBox(color: V3Colors.bg);

  Future<void> capture(
    WidgetTester tester,
    String path, {
    Finder? pencil,
  }) async {
    if (pencil != null) {
      await tester.tap(pencil);
      await tester.pumpAndSettle();
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile(path));
    await tester.pumpWidget(const SizedBox());
  }

  final today = V3AccountFixtures.today();
  final regalia = today.accountById(V3AccountFixture.cardRegaliaId)!;
  final bank = today.accountById(V3AccountFixture.bank7781Id)!;

  Future<void> sheet(
    WidgetTester tester,
    String name,
    V3ItemPage page, {
    Finder? pencil,
  }) => v3ScreenGoldenMatrix(
    tester,
    name,
    V3ToastHost(
      child: V3ItemSheetPreview(background: behind, page: page),
    ),
    widths: widths,
    textScales: const [1.0],
    overrides: today.providerOverrides(),
    clock: Clock.fixed(today.now),
    onCapture: (t, path, _, _) => capture(t, path, pencil: pencil),
  );

  testWidgets('Card view (HDFC Regalia)', (tester) async {
    await sheet(tester, 'v3_14e_card_view', V3AccountItem.page(regalia));
  });

  testWidgets('Edit card (HDFC Regalia)', (tester) async {
    await sheet(
      tester,
      'v3_14e_edit_card',
      V3AccountItem.page(regalia),
      pencil: find.byKey(V3CardView.editButtonKey),
    );
  });

  testWidgets('Account view (Bank ··7781)', (tester) async {
    await sheet(tester, 'v3_14e_account_view', V3AccountItem.page(bank));
  });

  testWidgets('Edit account (Bank ··7781)', (tester) async {
    await sheet(
      tester,
      'v3_14e_edit_account',
      V3AccountItem.page(bank),
      pencil: find.byKey(V3BankAccountView.editButtonKey),
    );
  });
}
