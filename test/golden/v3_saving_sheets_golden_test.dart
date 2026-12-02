import 'package:clock/clock.dart';
import 'package:cove/core/widgets/cove_max_width.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/accounts/account_fixtures.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'golden_harness.dart';

final List<LocalAccount> _kFrameAccounts = <LocalAccount>[
  LocalAccount(
    id: V3AccountFixture.bank7781Id,
    homeId: V3SavingsFixture.homeId,
    kind: 'bank',
    nickname: 'Bank',
    last4: '7781',
    ownerUserId: V3SavingsFixture.viewerUserId,
    topUpDay: 28,
    createdAt: DateTime.utc(2026, 1, 5),
    createdBy: V3SavingsFixture.viewerUserId,
    updatedAt: DateTime.utc(2026, 1, 5),
  ),
  LocalAccount(
    id: V3AccountFixture.cardRegaliaId,
    homeId: V3SavingsFixture.homeId,
    kind: 'card',
    nickname: 'Card',
    last4: '4521',
    ownerUserId: V3SavingsFixture.viewerUserId,
    statementDay: 12,
    dueDay: 2,
    topUpDay: 28,
    createdAt: DateTime.utc(2026, 1, 5),
    createdBy: V3SavingsFixture.viewerUserId,
    updatedAt: DateTime.utc(2026, 1, 5),
  ),
];

Widget _sheetBackdropHost(Widget sheet) {
  return Scaffold(
    backgroundColor: V3Colors.bg,
    body: Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: V3Colors.bg),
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
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  testWidgets(
    '1a. Add · SIP top (486:25574) at 320/411/840 (1x + 2x light)',
    (tester) async {
      final fixture = V3SavingsFixtures.today();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_savings_add_sip',
        _sheetBackdropHost(
          V3SavingSheet(
            initialTab: V3SavingTab.sip,
            accountsOverride: _kFrameAccounts,
            initialDraft: const V3AddSavingDraft(
              kindKey: 'mutual_funds',
              heldWith: 'Groww',
              rawAmount: '10000',
              dueDay: 25,
              howItGoesIn: SavingHowItGoesIn.auto,
              accountRef: V3AccountFixture.bank7781Id,
              whoPutsIn: SavingPutInBy.both,
              startsOn: '2026-11-25',
              remindDaysBefore: 1,
              goalId: V3SavingsFixture.goaGoalId,
            ),
          ),
        ),
        overrides: fixture.providerOverrides(),
        clock: Clock.fixed(fixture.now),
      );
    },
  );

  testWidgets(
    '1b. Add · SIP scrolled to Save SIP (486:25574) at 320/411/840 (1x + 2x light)',
    (tester) async {
      final fixture = V3SavingsFixtures.today();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_savings_add_sip_bottom',
        _sheetBackdropHost(
          V3SavingSheet(
            initialTab: V3SavingTab.sip,
            accountsOverride: _kFrameAccounts,
            initialDraft: const V3AddSavingDraft(
              kindKey: 'mutual_funds',
              heldWith: 'Groww',
              rawAmount: '10000',
              dueDay: 25,
              howItGoesIn: SavingHowItGoesIn.auto,
              accountRef: V3AccountFixture.bank7781Id,
              whoPutsIn: SavingPutInBy.both,
              startsOn: '2026-11-25',
              remindDaysBefore: 1,
              goalId: V3SavingsFixture.goaGoalId,
            ),
          ),
        ),
        overrides: fixture.providerOverrides(),
        clock: Clock.fixed(fixture.now),
        onCapture: (tester, goldenPath, size, textScale) async {
          await Scrollable.ensureVisible(
            tester.element(find.byKey(V3SavingSheet.saveButtonKey)),
            duration: Duration.zero,
          );
          await tester.pumpAndSettle();
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile(goldenPath),
          );
        },
      );
    },
  );

  testWidgets(
    '2a. Add · One-time top (486:25715) at 320/411/840 (1x + 2x light)',
    (tester) async {
      final fixture = V3SavingsFixtures.today();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_savings_add_one_time',
        _sheetBackdropHost(
          V3SavingSheet(
            initialTab: V3SavingTab.oneTime,
            accountsOverride: _kFrameAccounts,
            initialDraft: const V3AddSavingDraft(
              kindKey: 'fixed_deposit',
              heldWith: 'SBI',
              rawAmount: '25000',
              onDate: '2026-10-21',
              accountRef: V3AccountFixture.bank7781Id,
              whoPutsIn: SavingPutInBy.both,
              goalId: V3SavingsFixture.emergencyGoalId,
            ),
          ),
        ),
        overrides: fixture.providerOverrides(),
        clock: Clock.fixed(fixture.now),
      );
    },
  );

  testWidgets(
    '2b. Add · One-time scrolled to Save saving (486:25715) at 320/411/840 (1x + 2x light)',
    (tester) async {
      final fixture = V3SavingsFixtures.today();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_savings_add_one_time_bottom',
        _sheetBackdropHost(
          V3SavingSheet(
            initialTab: V3SavingTab.oneTime,
            accountsOverride: _kFrameAccounts,
            initialDraft: const V3AddSavingDraft(
              kindKey: 'fixed_deposit',
              heldWith: 'SBI',
              rawAmount: '25000',
              onDate: '2026-10-21',
              accountRef: V3AccountFixture.bank7781Id,
              whoPutsIn: SavingPutInBy.both,
              goalId: V3SavingsFixture.emergencyGoalId,
            ),
          ),
        ),
        overrides: fixture.providerOverrides(),
        clock: Clock.fixed(fixture.now),
        onCapture: (tester, goldenPath, size, textScale) async {
          await Scrollable.ensureVisible(
            tester.element(find.byKey(V3SavingSheet.saveButtonKey)),
            duration: Duration.zero,
          );
          await tester.pumpAndSettle();
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile(goldenPath),
          );
        },
      );
    },
  );

  testWidgets(
    '3a. Add · New goal top (486:25831) at 320/411/840 (1x + 2x light)',
    (tester) async {
      final fixture = V3SavingsFixtures.today();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_savings_add_new_goal',
        _sheetBackdropHost(
          const V3GoalSheet(
            initialDraft: V3AddGoalDraft(
              name: 'Europe trip',
              rawAmount: '300000',
              targetMonth: '2027-12',
              whoPutsIn: SavingPutInBy.both,
            ),
          ),
        ),
        overrides: fixture.providerOverrides(),
        clock: Clock.fixed(fixture.now),
      );
    },
  );

  testWidgets(
    '3b. Add · New goal scrolled to Save goal & link (486:25831) at 320/411/840 (1x + 2x light)',
    (tester) async {
      final fixture = V3SavingsFixtures.today();
      await v3ScreenGoldenMatrix(
        tester,
        'v3_savings_add_new_goal_bottom',
        _sheetBackdropHost(
          const V3GoalSheet(
            initialDraft: V3AddGoalDraft(
              name: 'Europe trip',
              rawAmount: '300000',
              targetMonth: '2027-12',
              whoPutsIn: SavingPutInBy.both,
            ),
          ),
        ),
        overrides: fixture.providerOverrides(),
        clock: Clock.fixed(fixture.now),
        onCapture: (tester, goldenPath, size, textScale) async {
          await Scrollable.ensureVisible(
            tester.element(find.byKey(V3GoalSheet.saveAndSetupSipLinkKey)),
            duration: Duration.zero,
          );
          await tester.pumpAndSettle();
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile(goldenPath),
          );
        },
      );
    },
  );
}
