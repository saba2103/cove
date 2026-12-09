// V3.16g goldens at 393 and 320: Add a card (692:32584), Add an account
// (692:32663), Link EMIs (692:32631), Edit card (692:32715), Edit account
// (692:32767), Accounts and cards with Stopped at the foot (692:32843) and
// a stopped account, read only (692:32876).
import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../v3/account_sheet_harness.dart';
import 'golden_harness.dart';

const _phone = [Size(393, 852), Size(320, 568)];
const _tall = [Size(393, 1400), Size(320, 1700)];

Widget _over(Widget child, {bool popup = false}) => Stack(
  fit: StackFit.expand,
  children: [
    const IgnorePointer(child: V3AccountsAndCardsPage()),
    const ColoredBox(color: V3Colors.scrim),
    Align(
      alignment: popup ? Alignment.center : Alignment.bottomCenter,
      child: Builder(
        builder: (context) => ConstrainedBox(
          constraints: CoveMaxWidth.constraintsFor(context),
          child: popup
              ? Padding(
                  padding: const EdgeInsets.all(V3Space.pageMargin),
                  child: child,
                )
              : child,
        ),
      ),
    ),
  ],
);

final DateTime _t0 = DateTime.utc(2026, 10, 1, 9);

LocalSubscription _emi(
  String id,
  String name,
  double amount,
  int total,
  int paid,
) => LocalSubscription(
  id: id,
  homeId: V3AccountFixture.homeId,
  name: name,
  amount: amount,
  currency: 'INR',
  billingCycle: 'monthly',
  nextBillingDate: DateTime.utc(2026, 11, 18),
  isActive: true,
  isPrivate: false,
  kind: 'loan',
  loanType: 'card_emi',
  lender: 'Amazon Pay ICICI',
  dueDay: 18,
  markedHow: 'manual',
  whoPays: 'you',
  totalInstallments: total,
  paidInstallments: paid,
  createdAt: _t0,
  createdBy: V3AccountFixture.viewerUserId,
);

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3Sheet.resetTestState();
    V3AutoPaymentOpenGate.resetTestState();
  });

  Future<void> shot(
    WidgetTester tester,
    String name,
    Widget screen, {
    V3AccountFixture? fixture,
    List<Size> widths = _phone,
  }) {
    final f = fixture ?? V3AccountFixtures.today();
    return v3ScreenGoldenMatrix(
      tester,
      name,
      screen,
      widths: widths,
      textScales: const [1.0],
      overrides: f.providerOverrides(),
      clock: Clock.fixed(f.now),
    );
  }

  LocalAccount account(V3AccountFixture f, String id) =>
      f.accounts.firstWhere((a) => a.id == id);

  testWidgets('Add a card', (tester) async {
    await shot(
      tester,
      'v3_16g_add_card',
      _over(
        const V3AccountSheet(
          initialKind: AccountKind.card,
          initialDraft: V3AddAccountDraft(
            nickname: 'Amazon Pay ICICI',
            last4: '3390',
            whose: V3AccountWhose.you,
            statementDay: 12,
            dueDay: 2,
          ),
        ),
      ),
    );
  });

  testWidgets('Add an account', (tester) async {
    await shot(
      tester,
      'v3_16g_add_account',
      _over(const V3AccountSheet(initialKind: AccountKind.bank)),
    );
  });

  testWidgets('Link EMIs to this card?', (tester) async {
    final f = V3AccountFixtures.today();
    await shot(
      tester,
      'v3_16g_link_emis',
      _over(
        V3EmiLinkOfferSheet(
          offer: CardEmiLinkOffer(
            card: account(
              f,
              V3AccountFixture.cardRegaliaId,
            ).copyWith(nickname: 'Amazon Pay ICICI', last4: '3390'),
            matchingEmis: [
              _emi('emi_phone', 'Phone EMI', 4165, 12, 4),
              _emi('emi_sofa', 'Sofa EMI', 2500, 10, 5),
            ],
          ),
          onLink: (_) {},
          onNotNow: () {},
        ),
        popup: true,
      ),
      fixture: f,
    );
  });

  testWidgets('Edit card', (tester) async {
    final f = V3AccountFixtures.today();
    await shot(
      tester,
      'v3_16g_edit_card',
      _over(
        V3AccountSheet(
          existingAccount: account(f, V3AccountFixture.cardRegaliaId),
        ),
      ),
      fixture: f,
      widths: _tall,
    );
  });

  testWidgets('Edit account', (tester) async {
    final f = V3AccountFixtures.today();
    await shot(
      tester,
      'v3_16g_edit_account',
      _over(
        V3AccountSheet(
          existingAccount: account(f, V3AccountFixture.bank7781Id),
        ),
      ),
      fixture: f,
      widths: _tall,
    );
  });

  testWidgets('Accounts and cards, Stopped at the foot', (tester) async {
    await shot(
      tester,
      'v3_16g_accounts_stopped',
      const V3AccountsAndCardsPage(),
      fixture: V3AccountFixtures.stoppedAccounts(),
      widths: _tall,
    );
  });

  testWidgets('A stopped account, read only', (tester) async {
    await shot(
      tester,
      'v3_16g_stopped_account',
      bankSheetHost(V3AccountFixture.bank2290Id),
      fixture: V3AccountFixtures.stoppedAccounts(),
    );
  });
}
