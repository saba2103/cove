// V3.14b (change 49, change 57): Stop this bill (692:20359), Stop the
// monthly put-in with its rows (692:30491), Delete this document (692:44595),
// Sign out (692:13488), Delete everything untyped and typed (692:13524), and
// Edit bill with the ink Stop link above Delete (692:20082), at 393 and 320.
import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/documents/v3_documents_common.dart';
import 'package:cove/v3/more/profile/v3_profile_sheets.dart';
import 'package:cove/v3/savings/v3_saving_pickers.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

const _sizes = [Size(393, 852), Size(320, 568)];

class _Partner extends PartnerProfileNotifier {
  @override
  PartnerProfileState build() =>
      const PartnerProfileState(displayName: 'Ancy', hasCustomName: true);
}

/// A grey page that opens [open] once it is on screen.
class _Opener extends StatefulWidget {
  final void Function(BuildContext context) open;
  const _Opener(this.open);
  @override
  State<_Opener> createState() => _OpenerState();
}

class _OpenerState extends State<_Opener> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.open(context));
  }

  @override
  Widget build(BuildContext context) =>
      const Scaffold(backgroundColor: V3Colors.bg, body: SizedBox.expand());
}

Widget _sheetBackdropHost(Widget sheet) => Stack(
  fit: StackFit.expand,
  children: [
    const IgnorePointer(child: V3BillsPage()),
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
);

Future<void> _popup(
  WidgetTester tester,
  String name,
  void Function(BuildContext c) open, {
  V3GoldenCaptureCallback? onCapture,
}) => v3ScreenGoldenMatrix(
  tester,
  name,
  _Opener(open),
  widths: _sizes,
  textScales: const [1.0],
  overrides: [partnerProfileProvider.overrideWith(_Partner.new)],
  onCapture: onCapture,
);

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomBillCategoriesNotifier.storage = const FlutterSecureStorage();
    CustomSubscriptionCategoriesNotifier.storage =
        const FlutterSecureStorage();
  });

  testWidgets('Stop this bill?', (tester) async {
    await _popup(
      tester,
      'v3_14b_stop_bill',
      (c) => V3StopBillConfirmSheet.show(
        context: c,
        kind: CommitmentKind.bill,
        name: 'Rent',
      ),
    );
  });

  testWidgets('Stop the monthly put-in? with its rows', (tester) async {
    await _popup(
      tester,
      'v3_14b_stop_put_in',
      (c) => V3StopSipConfirmSheet.show(
        c,
        name: 'Emergency fund',
        rows: const [
          V3ConfirmRow('Stops', '₹15,000 a month'),
          V3ConfirmRow('Stays in it', '₹1,80,000'),
        ],
      ),
    );
  });

  testWidgets('Delete this document?', (tester) async {
    await _popup(
      tester,
      'v3_14b_delete_paper',
      (c) => V3DeletePaperSheet.show(
        c,
        name: 'Car insurance',
        body: V3DeletePaperSheet.sharedLine,
      ),
    );
  });

  testWidgets('Sign out?', (tester) async {
    await _popup(
      tester,
      'v3_14b_sign_out',
      (c) => V3ProfileConfirmSheet.show(
        c,
        question: 'Sign out?',
        name: 'Saba',
        line: V3SignOutSheet.lineFor('Ancy'),
        confirmLabel: 'Sign out',
      ),
    );
  });

  Widget deleteEverything() => V3DeleteEverythingSheet(
    onDelete: (_) async {},
    hasOpenLink: (_) async => false,
  );

  testWidgets('Delete everything? untyped (Yes at 40%)', (tester) async {
    await _popup(
      tester,
      'v3_14b_delete_everything',
      (c) => V3Popup.show<void>(context: c, builder: (_) => deleteEverything()),
    );
  });

  testWidgets('Delete everything? with DELETE typed', (tester) async {
    await _popup(
      tester,
      'v3_14b_delete_everything_typed',
      (c) => V3Popup.show<void>(context: c, builder: (_) => deleteEverything()),
      onCapture: (tester, goldenPath, size, textScale) async {
        await tester.enterText(
          find.byKey(V3DeleteEverythingSheet.fieldKey),
          'DELETE',
        );
        await tester.pumpAndSettle();
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(goldenPath),
        );
      },
    );
  });

  testWidgets('Edit bill: Stop this bill above Delete this bill', (
    tester,
  ) async {
    final fixture = V3CommitmentFixtures.today();
    final bill = fixture.subscriptions.firstWhere((s) => s.id == 'u22');
    await v3ScreenGoldenMatrix(
      tester,
      'v3_14b_edit_bill_links',
      _sheetBackdropHost(V3BillSheet(existingSubscription: bill)),
      widths: _sizes,
      textScales: const [1.0],
      overrides: fixture.providerOverrides(),
      clock: Clock.fixed(fixture.now),
      onCapture: (tester, goldenPath, size, textScale) async {
        await Scrollable.ensureVisible(
          tester.element(find.byKey(V3BillSheet.deleteButtonKey)),
          duration: Duration.zero,
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(goldenPath),
        );
      },
    );
  });
}
