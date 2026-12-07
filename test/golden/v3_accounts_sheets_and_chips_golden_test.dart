import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

Widget _sheetBackdropHost(Widget sheet) {
  return Stack(
    fit: StackFit.expand,
    children: [
      const IgnorePointer(
        child: V3LoansPage(),
      ),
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
}

/// A pop-up over the dim, centred 20 from each side (change 59), the way
/// `V3PopupRoute` lays it out.
Widget _popupBackdropHost(Widget popup) {
  return Stack(
    fit: StackFit.expand,
    children: [
      const IgnorePointer(
        child: V3LoansPage(),
      ),
      const ColoredBox(color: V3Colors.scrim),
      SafeArea(
        child: Center(
          child: Builder(
            builder: (context) => ConstrainedBox(
              constraints: CoveMaxWidth.constraintsFor(context),
              child: Padding(
                padding: const EdgeInsets.all(V3Space.pageMargin),
                child: popup,
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

final DateTime _kGoldenAnchorUtc = DateTime.utc(2026, 6, 1, 9, 0);

final LocalAccount _kBank7781 = LocalAccount(
  id: 'g_bank_7781',
  homeId: V3AccountFixture.homeId,
  kind: AccountKind.bank.wireValue,
  nickname: 'Bank',
  last4: '7781',
  ownerUserId: V3AccountFixture.viewerUserId,
  topUpDay: 28,
  createdAt: _kGoldenAnchorUtc,
  createdBy: V3AccountFixture.viewerUserId,
  updatedAt: _kGoldenAnchorUtc,
);

final LocalAccount _kBank2290 = LocalAccount(
  id: 'g_bank_2290',
  homeId: V3AccountFixture.homeId,
  kind: AccountKind.bank.wireValue,
  nickname: 'Bank',
  last4: '2290',
  ownerUserId: V3AccountFixture.partnerUserId,
  topUpDay: 28,
  createdAt: _kGoldenAnchorUtc,
  createdBy: V3AccountFixture.partnerUserId,
  updatedAt: _kGoldenAnchorUtc,
);

final LocalAccount _kCardRegalia = LocalAccount(
  id: 'g_card_4521',
  homeId: V3AccountFixture.homeId,
  kind: AccountKind.card.wireValue,
  nickname: 'HDFC Regalia',
  last4: '4521',
  ownerUserId: V3AccountFixture.viewerUserId,
  statementDay: 12,
  topUpDay: 28,
  createdAt: _kGoldenAnchorUtc,
  createdBy: V3AccountFixture.viewerUserId,
  updatedAt: _kGoldenAnchorUtc,
);

final LocalAccount _kCardAmex = LocalAccount(
  id: 'g_card_1009',
  homeId: V3AccountFixture.homeId,
  kind: AccountKind.card.wireValue,
  nickname: 'Amex',
  last4: '1009',
  ownerUserId: V3AccountFixture.viewerUserId,
  statementDay: 18,
  topUpDay: 28,
  createdAt: _kGoldenAnchorUtc,
  createdBy: V3AccountFixture.viewerUserId,
  updatedAt: _kGoldenAnchorUtc,
);

final LocalAccount _kLongBank = LocalAccount(
  id: 'g_long_bank',
  homeId: V3AccountFixture.homeId,
  kind: AccountKind.bank.wireValue,
  nickname: 'Joint Household Salary and Auto-Debit Bank Account',
  last4: '7781',
  ownerUserId: V3AccountFixture.viewerUserId,
  topUpDay: 28,
  createdAt: _kGoldenAnchorUtc,
  createdBy: V3AccountFixture.viewerUserId,
  updatedAt: _kGoldenAnchorUtc,
);

final LocalAccount _kLongCard = LocalAccount(
  id: 'g_long_card',
  homeId: V3AccountFixture.homeId,
  kind: AccountKind.card.wireValue,
  nickname: 'HDFC Diners Club Black Metal Edition',
  last4: '4521',
  ownerUserId: V3AccountFixture.viewerUserId,
  statementDay: 12,
  topUpDay: 28,
  createdAt: _kGoldenAnchorUtc,
  createdBy: V3AccountFixture.viewerUserId,
  updatedAt: _kGoldenAnchorUtc,
);

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    V3Sheet.resetTestState();
    V3SelectedLoanSortNotifier.resetTestState();
    V3SelectedLoanPlanStrategyNotifier.resetTestState();
  });

  testWidgets(
    '1. Add account sheet — Bank account at 320/411/840 (1x + 2x light)',
    (tester) async {
      final fixture = V3AccountFixtures.today();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_accounts_add_bank_sheet',
        _sheetBackdropHost(
          const V3AccountSheet(
            initialKind: AccountKind.bank,
            initialDraft: V3AddAccountDraft(
              nickname: 'Bank',
              last4: '7781',
              whose: V3AccountWhose.you,
              topUpDay: 28,
            ),
          ),
        ),
        overrides: fixture.providerOverrides(),
        clock: Clock.fixed(fixture.now),
      );
    },
  );

  testWidgets(
    '2. Add account sheet — Card at 320/411/840 (1x + 2x light)',
    (tester) async {
      final fixture = V3AccountFixtures.today();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_accounts_add_card_sheet',
        _sheetBackdropHost(
          const V3AccountSheet(
            initialKind: AccountKind.card,
            initialDraft: V3AddAccountDraft(
              nickname: 'HDFC Regalia',
              last4: '4521',
              whose: V3AccountWhose.you,
              statementDay: 12,
            ),
          ),
        ),
        overrides: fixture.providerOverrides(),
        clock: Clock.fixed(fixture.now),
      );
    },
  );

  testWidgets(
    '3. EMI link offer sheet ("Link 2 EMIs to Amex?") at 320/411/840 (1x + 2x light)',
    (tester) async {
      final fixture = V3AccountFixtures.today();
      final offer = CardEmiLinkOffer(
        card: _kCardAmex,
        matchingEmis: <LocalSubscription>[
          LocalSubscription(
            id: 'emi_amex_1',
            homeId: V3AccountFixture.homeId,
            name: 'MacBook EMI',
            amount: 5500,
            currency: 'INR',
            billingCycle: 'monthly',
            nextBillingDate: DateTime.utc(2026, 11, 18),
            isActive: true,
            isPrivate: false,
            kind: 'loan',
            loanType: 'card_emi',
            lender: 'Amex card',
            dueDay: 18,
            markedHow: 'manual',
            whoPays: 'you',
            totalInstallments: 12,
            paidInstallments: 4,
            createdAt: _kGoldenAnchorUtc,
            createdBy: V3AccountFixture.viewerUserId,
          ),
          LocalSubscription(
            id: 'emi_amex_2',
            homeId: V3AccountFixture.homeId,
            name: 'Camera lens EMI',
            amount: 2500,
            currency: 'INR',
            billingCycle: 'monthly',
            nextBillingDate: DateTime.utc(2026, 11, 18),
            isActive: true,
            isPrivate: false,
            kind: 'loan',
            loanType: 'card_emi',
            lender: 'Amex card',
            dueDay: 18,
            markedHow: 'manual',
            whoPays: 'you',
            totalInstallments: 6,
            paidInstallments: 2,
            createdAt: _kGoldenAnchorUtc,
            createdBy: V3AccountFixture.viewerUserId,
          ),
        ],
      );

      await v3ScreenGoldenMatrix(
        tester,
        'v3_accounts_emi_link_offer_sheet',
        _popupBackdropHost(
          V3EmiLinkOfferSheet(
            offer: offer,
            onLinkThem: () {},
            onNotNow: () {},
          ),
        ),
        overrides: fixture.providerOverrides(),
        clock: Clock.fixed(fixture.now),
      );
    },
  );

  testWidgets(
    '4. V3AccountChips states (none, one bank, many + selected, card EMI, long nicknames) at 320/411/840 (1x + 2x light)',
    (tester) async {
      final fixture = V3AccountFixtures.today();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_account_chips_states',
        V3Scaffold(
          hasBottomNav: false,
          header: const V3PageHeader(title: 'Account chips'),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. None
              const V3AccountChips(
                place: AccountChipPlace.spend,
                accountsOverride: <LocalAccount>[],
              ),
              const SizedBox(height: V3Space.md),
              // 2. One bank (selected)
              V3AccountChips(
                place: AccountChipPlace.income,
                accountsOverride: <LocalAccount>[_kBank7781],
                selectedAccountId: _kBank7781.id,
                onSelected: (_) {},
              ),
              const SizedBox(height: V3Space.md),
              // 3. Many (cards + banks, Regalia selected)
              V3AccountChips(
                place: AccountChipPlace.spend,
                accountsOverride: <LocalAccount>[
                  _kCardRegalia,
                  _kCardAmex,
                  _kBank7781,
                  _kBank2290,
                ],
                selectedAccountId: _kCardRegalia.id,
                onSelected: (_) {},
              ),
              const SizedBox(height: V3Space.md),
              // 4. Card EMI (cards only)
              V3AccountChips(
                place: AccountChipPlace.cardEmi,
                accountsOverride: <LocalAccount>[
                  _kCardRegalia,
                  _kCardAmex,
                  _kBank7781,
                ],
                selectedAccountId: _kCardAmex.id,
                onSelected: (_) {},
              ),
              const SizedBox(height: V3Space.md),
              // 5. Long nicknames
              V3AccountChips(
                place: AccountChipPlace.spend,
                label: 'PAID FROM',
                accountsOverride: <LocalAccount>[
                  _kLongBank,
                  _kLongCard,
                ],
                selectedAccountId: _kLongBank.id,
                onSelected: (_) {},
              ),
            ],
          ),
        ),
        overrides: fixture.providerOverrides(),
        clock: Clock.fixed(fixture.now),
      );
    },
  );
}
