// V3.15a: the Bills rows and the Loans groups on each phone, at 393 and 320.
// Saba created the home; on Ancy's phone her own bills read "by you" and her
// loans sit in the "You" group, Saba's in "Saba".
import 'dart:ui';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

// Tall, so every row and group is in the picture.
const _widths = <Size>[Size(393, 3200), Size(320, 3600)];

/// The same household, seen from Ancy's phone.
V3CommitmentFixture _onAncysPhone(V3CommitmentFixture f) {
  return V3CommitmentFixture(
    scenario: f.scenario,
    now: f.now,
    activeMonth: f.activeMonth,
    home: f.home,
    authUser: CoveUser(
      id: V3CommitmentFixture.partnerUserId,
      email: 'ancy@cove.app',
      displayName: f.partnerProfile.displayName,
    ),
    viewerProfile: UserProfileState(
      displayName: f.partnerProfile.displayName,
      email: 'ancy@cove.app',
    ),
    partnerProfile: PartnerProfileState(
      displayName: f.viewerProfile.displayName,
      userId: V3CommitmentFixture.viewerUserId,
    ),
    hasPartner: f.hasPartner,
    viewerAvatar: f.partnerAvatar ?? f.viewerAvatar,
    partnerAvatar: f.viewerAvatar,
    budgetRows: f.budgetRows,
    expenses: f.expenses,
    subscriptions: f.subscriptions,
    payments: f.payments,
    incomes: f.incomes,
    incomeAmounts: f.incomeAmounts,
    incomeReceipts: f.incomeReceipts,
  );
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3AutoPaymentOpenGate.resetTestState();
    V3SelectedLoanSortNotifier.resetTestState();
  });

  for (final (phone, build) in <(String, V3CommitmentFixture Function())>[
    ('saba', V3CommitmentFixtures.today),
    ('ancy', () => _onAncysPhone(V3CommitmentFixtures.today())),
  ]) {
    testWidgets('Bills rows on $phone\'s phone at 393 and 320', (tester) async {
      final fixture = build();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_15a_bills_$phone',
        const V3BillsPage(),
        widths: _widths,
        textScales: const [1.0],
        overrides: fixture.providerOverrides(),
        clock: Clock.fixed(fixture.now),
      );
    });

    testWidgets('Loans groups on $phone\'s phone at 393 and 320',
        (tester) async {
      final fixture = build();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_15a_loans_by_who_$phone',
        const V3AllLoansPage(),
        widths: _widths,
        textScales: const [1.0],
        overrides: fixture.providerOverrides(loanSort: LoanSortMode.byWho),
        clock: Clock.fixed(fixture.now),
      );
    });
  }
}
