import 'package:clock/clock.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/add/v3_add.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

void _noop() {}
void _noopClose(String? _) {}
void _noopDate(DateTime _) {}
void _noopNote(String _) {}

V3SpendFixture _todayAt(DateTime now) {
  final base = V3SpendFixtures.today();
  return V3SpendFixture(
    scenario: base.scenario,
    now: now,
    activeMonth: base.activeMonth,
    home: base.home,
    authUser: base.authUser,
    viewerProfile: base.viewerProfile,
    partnerProfile: base.partnerProfile,
    hasPartner: base.hasPartner,
    viewerAvatar: base.viewerAvatar,
    partnerAvatar: base.partnerAvatar,
    budgetRows: base.budgetRows,
    expenses: base.expenses,
    subscriptions: base.subscriptions,
  );
}

Widget _sheetHost({required Widget sheet, Widget? backgroundSheet}) {
  return Scaffold(
    backgroundColor: V3Colors.bg,
    body: Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: V3Colors.bg),
        if (backgroundSheet != null) ...[
          const ColoredBox(color: V3Colors.scrim),
          Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: V3Size.maxContent),
              child: IgnorePointer(child: backgroundSheet),
            ),
          ),
        ],
        const ColoredBox(color: V3Colors.scrim),
        Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: V3Size.maxContent),
            child: sheet,
          ),
        ),
      ],
    ),
  );
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  testWidgets(
    'V3AddSpendStep2Sheet Both + UPI (486:15535) golden across 320, 411, and 840 at 1.0x and 2.0x',
    (tester) async {
      final twoFourteenPm = DateTime(2026, 10, 21, 14, 14);
      final fixture = _todayAt(twoFourteenPm);
      await v3ScreenGoldenMatrix(
        tester,
        'v3_add_spend_step2_both',
        const SizedBox.shrink(),
        clock: Clock.fixed(twoFourteenPm),
        overrides: fixture.providerOverrides(),
        wrap: (_) => _sheetHost(
          sheet: V3AddSpendStep2Sheet(
            step1Draft: const V3SpendStep1Draft(
              rawAmount: '842',
              amount: 842,
              category: 'Groceries',
            ),
            initialStep2Draft: V3SpendStep2Draft(
              whose: V3SpendWhose.both,
              paymentMethod: V3SpendPaymentMethod.upi,
              when: twoFourteenPm,
              note: 'Namdhari’s',
            ),
            onBack: _noop,
            onClose: _noopClose,
          ),
        ),
      );
    },
  );

  testWidgets(
    'V3AddSpendStep2Sheet Partner + Gifts ready to save (486:16147) golden across 320, 411, and 840 at 1.0x and 2.0x',
    (tester) async {
      final fixture = V3SpendFixtures.today();
      final sixThirtyPm = DateTime(2026, 10, 21, 18, 30);
      await v3ScreenGoldenMatrix(
        tester,
        'v3_add_spend_step2_partner',
        const SizedBox.shrink(),
        clock: Clock.fixed(sixThirtyPm),
        overrides: fixture.providerOverrides(),
        wrap: (_) => _sheetHost(
          sheet: V3AddSpendStep2Sheet(
            step1Draft: const V3SpendStep1Draft(
              rawAmount: '2491',
              amount: 2491,
              category: 'Gifts',
            ),
            initialStep2Draft: V3SpendStep2Draft(
              whose: V3SpendWhose.partner,
              paymentMethod: V3SpendPaymentMethod.upi,
              when: sixThirtyPm,
              note: 'Diwali gifts for Amma, Appa',
            ),
            onBack: _noop,
            onClose: _noopClose,
          ),
        ),
      );
    },
  );

  testWidgets(
    'V3SpendWhenPickerSheet (486:15590) golden across 320, 411, and 840 at 1.0x and 2.0x',
    (tester) async {
      final twoFourteenPm = DateTime(2026, 10, 21, 14, 14);
      final fixture = _todayAt(twoFourteenPm);
      await v3ScreenGoldenMatrix(
        tester,
        'v3_add_spend_when_picker',
        const SizedBox.shrink(),
        clock: Clock.fixed(twoFourteenPm),
        overrides: fixture.providerOverrides(),
        wrap: (_) => _sheetHost(
          backgroundSheet: V3AddSpendStep2Sheet(
            step1Draft: const V3SpendStep1Draft(
              rawAmount: '842',
              amount: 842,
              category: 'Groceries',
            ),
            initialStep2Draft: V3SpendStep2Draft(
              whose: V3SpendWhose.both,
              paymentMethod: V3SpendPaymentMethod.upi,
              when: twoFourteenPm,
              note: 'Namdhari’s',
            ),
            onBack: _noop,
            onClose: _noopClose,
          ),
          sheet: V3SpendWhenPickerSheet(
            initialDateTime: twoFourteenPm,
            now: twoFourteenPm,
            onDone: _noopDate,
            onCancel: _noop,
          ),
        ),
      );
    },
  );

  testWidgets(
    'V3SpendNoteSheet (486:15713 / 486:15769) golden across 320, 411, and 840 at 1.0x and 2.0x',
    (tester) async {
      final fixture = V3SpendFixtures.today();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_add_spend_note',
        const SizedBox.shrink(),
        clock: Clock.fixed(fixture.now),
        overrides: fixture.providerOverrides(),
        wrap: (_) => _sheetHost(
          backgroundSheet: V3AddSpendStep2Sheet(
            step1Draft: const V3SpendStep1Draft(
              rawAmount: '842',
              amount: 842,
              category: 'Groceries',
            ),
            initialStep2Draft: V3SpendStep2Draft(
              whose: V3SpendWhose.both,
              paymentMethod: V3SpendPaymentMethod.upi,
              when: fixture.now,
              note: 'Namdhari’s',
            ),
            onBack: _noop,
            onClose: _noopClose,
          ),
          sheet: const V3SpendNoteSheet(
            initialNote: 'Namdhari’s',
            category: 'Groceries',
            autofocus: false,
            onSubmit: _noopNote,
          ),
        ),
      );
    },
  );

  testWidgets(
    'V3SameSpendSheet Added already? (486:16202) golden across 320, 411, and 840 at 1.0x and 2.0x',
    (tester) async {
      final fixture = V3SpendFixtures.today();
      final existing = LocalExpense(
        id: 'same_gifts_1',
        homeId: V3SpendFixture.homeId,
        title: 'Diwali gifts for Amma, Appa',
        amount: 2491,
        currency: 'INR',
        paidBy: V3SpendFixture.partnerUserId,
        splitRatio: 0.0,
        expenseDate: DateTime.utc(2026, 10, 21, 18, 18),
        category: 'Gifts',
        paymentMethod: 'upi',
        isTransfer: false,
        createdAt: DateTime.utc(2026, 10, 21, 18, 18),
      );

      await v3ScreenGoldenMatrix(
        tester,
        'v3_add_spend_added_already',
        const SizedBox.shrink(),
        clock: Clock.fixed(DateTime(2026, 10, 21, 18, 30)),
        overrides: fixture.providerOverrides(),
        wrap: (_) => _sheetHost(
          sheet: V3SameSpendSheet(
            existingSpend: existing,
            header: V3HomeHeaderData(
              viewer: fixture.viewerAvatar,
              partner: fixture.partnerAvatar,
              currentUserId: V3SpendFixture.viewerUserId,
              partnerUserId: V3SpendFixture.partnerUserId,
            ),
            timeZoneOffset: Duration.zero,
            onAddAgain: _noop,
            onDontAdd: _noop,
          ),
        ),
      );
    },
  );
}
