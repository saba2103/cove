import 'dart:typed_data';

import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/lists/list_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/features/subscriptions/subscription_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/charts/v3_split_bars.dart';
import 'package:cove/v3/gallery/v3_gallery_screen.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/income/v3_income.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/spends/v3_spends.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

class _FixedSavingsSource implements MoneySavingsSource {
  final MoneySavingsSnapshot snapshot;
  const _FixedSavingsSource(this.snapshot);

  @override
  MoneySavingsSnapshot savingsForMonth({
    required String month,
    required DateTime now,
  }) =>
      snapshot;
}

class _InMemoryHomeKeyStore extends HomeKeyStore {
  final Map<String, Uint8List> _keys = <String, Uint8List>{};

  @override
  Future<void> saveKey(String homeId, Uint8List key) async {
    _keys[homeId] = Uint8List.fromList(key);
  }

  @override
  Future<Uint8List?> getKey(String homeId) async => _keys[homeId];

  @override
  Future<List<String>> getAllHomeIds() async => _keys.keys.toList();
}

class _FixedShellFlag extends V3ShellFlagNotifier {
  @override
  bool build() => true;
}

class _FixedHomeId extends ActiveHomeNotifier {
  final String id;
  _FixedHomeId(this.id);

  @override
  String? build() => id;
}

class _FixedHasPartner extends ActiveHomePartnerNotifier {
  final bool value;
  _FixedHasPartner(this.value);

  @override
  bool build() => value;
}

class _FixedAuth extends AuthNotifier {
  final CoveUser user;
  _FixedAuth(this.user);

  @override
  AsyncValue<CoveUser?> build() => AsyncData<CoveUser?>(user);
}

class _FixedUserProfile extends UserProfileNotifier {
  final UserProfileState initial;
  _FixedUserProfile(this.initial);

  @override
  UserProfileState build() => initial;
}

class _FixedPartnerProfile extends PartnerProfileNotifier {
  final PartnerProfileState initial;
  _FixedPartnerProfile(this.initial);

  @override
  PartnerProfileState build() => initial;
}

class _FixedMonthlyBudget extends MonthlyBudgetNotifier {
  final double? initial;
  _FixedMonthlyBudget(this.initial);

  @override
  double? build() => initial;
}

class _NoopExpenseController extends Fake implements ExpenseController {}

class _NoopSubscriptionController extends Fake
    implements SubscriptionController {}

class _NoopListController extends Fake implements ListController {
  @override
  Future<void> ensureDefaultLists() async {}
}

Future<void> _pumpIncomePage(
  WidgetTester tester, {
  required V3MoneyFixture fixture,
  List<Override> extraOverrides = const <Override>[],
  List<MoneyGoalSummary>? goals,
  MoneySavingsSource? savingsSource,
  String? selectedMonth,
  Size size = const Size(393, 852),
  double textScale = 1.0,
  bool boldText = false,
  Widget? child,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);

  final scaler = TextScaler.linear(textScale);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: <Override>[
        ...fixture.providerOverrides(
          selectedMonth: selectedMonth,
          goals: goals,
          savingsSource: savingsSource,
        ),
        ...extraOverrides,
      ],
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: scaler,
          boldText: boldText,
          disableAnimations: true,
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          builder: (context, navChild) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              size: size,
              textScaler: scaler,
              boldText: boldText,
              disableAnimations: true,
            ),
            child: navChild ?? const SizedBox.shrink(),
          ),
          home: child ?? const V3IncomePage(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void _assertZeroClippedParagraphs(WidgetTester tester, {required String tag}) {
  final clipped = <String>[];
  for (final ro in tester.allRenderObjects) {
    if (ro is RenderParagraph && ro.didExceedMaxLines) {
      clipped.add(ro.text.toPlainText());
    }
  }
  expect(
    clipped,
    isEmpty,
    reason: 'Expected zero clipped/ellipsed paragraphs in $tag, got: $clipped',
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    CustomIncomeCategoriesNotifier.storage = const FlutterSecureStorage();
    await loadCoveFonts();
  });

  group('V3IncomePage — five canonical states (Rule 5 & V3.3d item 7)', () {
    testWidgets(
        '1. Today (486:12890): hero ₹5,50,000, count line, Payday in 11 days, 3 rows, 4-slice staircase (Savings omitted), and gated Change budget button',
        (tester) async {
      final handle = tester.ensureSemantics();
      try {
        final fixture = V3IncomeFixtures.today();
        await _pumpIncomePage(
          tester,
          fixture: fixture,
          size: const Size(393, 1100),
        );

        // 1. Header + shell nav + detached burnt +.
        expect(find.text('Income'), findsOneWidget);
        expect(find.byKey(V3IncomePage.headerAddButtonKey), findsOneWidget);
        expect(find.byKey(V3Nav.barKey), findsOneWidget);
        expect(find.byKey(V3Nav.addKey), findsOneWidget);
        expect(find.text('Money'), findsOneWidget);

        // 2. V3.16f: the Unplanned card leads (692:14620).
        final plan = fixture.payPlanForMonth();
        expect(find.text('UNPLANNED · OCTOBER'), findsOneWidget);
        expect(
          find.text('₹${formatCoveAmount(plan.noJobYet)}', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('/₹5,10,000'), findsOneWidget);
        expect(
          find.text(
            'Of the salaries, this has no plan yet. Plan it before it blends '
            'into the month. Savings first.',
            findRichText: true,
          ),
          findsOneWidget,
        );
        expect(find.text('Payday in 11 days', findRichText: true), findsOneWidget);
        expect(
          find.text('₹5,50,000 this month', findRichText: true),
          findsOneWidget,
        );

        // 3. WHERE IT CAME FROM rows.
        expect(find.text('WHERE IT CAME FROM'), findsOneWidget);
        expect(find.byKey(V3IncomePage.incomeRowKey('i1')), findsOneWidget);
        expect(find.byKey(V3IncomePage.incomeRowKey('i2')), findsOneWidget);
        expect(find.byKey(V3IncomePage.incomeRowKey('i3')), findsOneWidget);
        expect(find.text('Salary · You', findRichText: true), findsOneWidget);
        expect(
          find.text('1 Oct · Studio Nine · Every month', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('₹3,20,000', findRichText: true), findsOneWidget);
        expect(find.text('Salary · Ancy', findRichText: true), findsOneWidget);
        expect(
          find.text('1 Oct · Every month', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('₹1,90,000', findRichText: true), findsOneWidget);
        expect(
          find.text('Logo for Ria’s café · You', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.text('21 Oct · Freelance · One-time', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('₹40,000', findRichText: true), findsOneWidget);

        // 4 & 5. WHERE THE PAY GOES: ₹5.1L salaries a month, Savings omitted.
        expect(find.text('WHERE THE PAY GOES'), findsOneWidget);
        expect(
          find.text('₹5.1L salaries a month', findRichText: true),
          findsOneWidget,
        );
        final splitBars = tester.widget<V3SplitBars>(find.byType(V3SplitBars));
        expect(
          splitBars.items.map((e) => e.label).toList(),
          equals(<String>['Unplanned', 'Spend budget', 'Loans', 'Bills']),
        );
        // Staircase closes up cleanly (3 * 42 + 40 = 166dp instead of 208dp).
        expect(tester.getSize(find.byType(V3SplitBars)).height, 166.0);

        // V3.16f: the nudge under the graph is gone (it is on the card).
        expect(
          find.text(
            'Give it a job before it blends into the month. Savings first.',
          ),
          findsNothing,
        );

        // No goals yet -> "Plan it" absent; "Change budget" is primary burnt.
        expect(find.byKey(V3IncomePage.giveItAJobButtonKey), findsNothing);
        final changeBtn = tester.widget<V3Button>(
          find.byKey(V3IncomePage.changeBudgetButtonKey),
        );
        expect(changeBtn.variant, V3ButtonVariant.primary);
        expect(changeBtn.label, 'Change budget');
      } finally {
        handle.dispose();
      }
    });

    testWidgets(
        '2. Day one (692:48135): exact copy, two steps (no partner step), the income illustration',
        (tester) async {
      final handle = tester.ensureSemantics();
      try {
        final fixture = V3IncomeFixtures.dayOne();
        await _pumpIncomePage(tester, fixture: fixture);

        // Header omits round + on Day one; nav + burnt + remain.
        expect(find.text('Income'), findsOneWidget);
        expect(find.byKey(V3IncomePage.headerAddButtonKey), findsNothing);
        expect(find.byKey(V3Nav.barKey), findsOneWidget);
        expect(find.byKey(V3Nav.addKey), findsOneWidget);

        expect(find.text('Your pay plans the month'), findsOneWidget);
        expect(
          find.text(
            'A fixed salary or money that varies. Cove plans around both.',
          ),
          findsOneWidget,
        );
        expect(find.text('START HERE'), findsOneWidget);

        // Isometric PrimaryIcons are not on the sheet; v3 line icons used.
        // V3.9b: the Day one picture is the income illustration.
        expect(
          find.byWidgetPredicate((w) => w is V3Illustration && w.name == V3Art.income),
          findsOneWidget,
        );
        expect(find.byType(V3PrimaryIcon), findsNothing);

        expect(find.text('Add your income'), findsOneWidget);
        expect(find.text('Fixed salary, or money that varies.'), findsOneWidget);
        // V3.12h (change 06): no partner step.
        expect(find.textContaining('adds hers'), findsNothing);
        expect(find.text('From her phone, once she joins.'), findsNothing);
        expect(find.byKey(V3IncomePage.dayOneStepKey(2)), findsNothing);
        expect(find.text('STEP 1 OF 2'), findsOneWidget);

        // Card 01 asks How do you get paid? (V3.16f), then Fixed salary
        // opens New income in "Every month" mode.
        await tester.tap(find.byKey(V3IncomePage.dayOneStepKey(1)));
        await tester.pumpAndSettle();
        expect(find.byKey(V3HowDoYouGetPaidPopup.popupKey), findsOneWidget);
        await tester.tap(
          find.byKey(V3HowDoYouGetPaidPopup.rowKey(V3HowPaid.salary)),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(V3AddIncomeSheet.sheetKey), findsOneWidget);
        expect(
          tester.widget<Text>(find.byKey(V3AddIncomeSheet.titleKey)).data,
          'New income',
        );
        Navigator.of(tester.element(find.byKey(V3AddIncomeSheet.sheetKey))).pop();
        await tester.pumpAndSettle();

        // Card 03 opens New income in "One-time" mode.
        await tester.tap(find.byKey(V3IncomePage.dayOneStepKey(3)));
        await tester.pumpAndSettle();
        expect(find.byKey(V3AddIncomeSheet.sheetKey), findsOneWidget);
        expect(
          tester.widget<Text>(find.byKey(V3AddIncomeSheet.titleKey)).data,
          'One-time income',
        );
      } finally {
        handle.dispose();
      }
    });

    testWidgets(
        '3. Missed a payment: overdue EMI has no effect on Income (shows normal Today layout with Payday in 6 days)',
        (tester) async {
      final fixture = V3IncomeFixtures.missedPayment();
      await _pumpIncomePage(tester, fixture: fixture);

      expect(find.text('UNPLANNED · OCTOBER'), findsOneWidget);
      expect(
        find.text('₹5,50,000 this month', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Payday in 6 days', findRichText: true), findsOneWidget);
      expect(find.textContaining('Wedding loan'), findsNothing);
    });

    testWidgets(
        '4. Over budget (pay plan overshoots regular pay): Unplanned shows −₹25.2K in burnt; the card says the overshoot and offers Plan it',
        (tester) async {
      final handle = tester.ensureSemantics();
      try {
        final fixture = V3IncomeFixtures.overBudget();
        final plan = fixture.payPlanForMonth();
        expect(plan.isOverPay, isTrue);
        expect(plan.overshoot, 25217.0);

        await _pumpIncomePage(
          tester,
          fixture: fixture,
          goals: V3IncomeFixtures.sampleGoals,
          size: const Size(393, 1100),
        );

        final splitBars = tester.widget<V3SplitBars>(find.byType(V3SplitBars));
        expect(splitBars.items.first.label, 'Unplanned');
        expect(splitBars.items.first.amount, -25217.0);
        expect(splitBars.items.first.barColor, V3Colors.burnt);
        expect(splitBars.items.first.amountColor, V3Colors.burnt);

        expect(
          find.bySemanticsLabel(RegExp(r'Unplanned −₹25\.2K')),
          findsOneWidget,
        );

        // V3.16f (NO-FRAME): the card says the overshoot in words, burnt,
        // and Plan it opens the plan with its Over by card.
        expect(find.text('UNPLANNED · OCTOBER'), findsOneWidget);
        expect(
          find.text(
            'Trim a part, or let a SIP skip October. Nothing moves till you '
            'pick.',
            findRichText: true,
          ),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel('over by ₹25,217'), findsOneWidget);
        expect(find.text('Every rupee has a job.'), findsNothing);
        expect(
          tester
              .widget<V3Button>(find.byKey(V3IncomePage.giveItAJobButtonKey))
              .label,
          'Plan it',
        );

        final changeBtn = tester.widget<V3Button>(
          find.byKey(V3IncomePage.changeBudgetButtonKey),
        );
        expect(changeBtn.variant, V3ButtonVariant.secondary);
      } finally {
        handle.dispose();
      }
    });

    testWidgets(
        '5. Month end: shows completed October ("OCTOBER", ₹5,50,000, 3 rows) with next payday readout',
        (tester) async {
      // On Sun 1 Nov 2026 viewing completed October: payday is Today (1 Nov).
      final octAtNov1 = V3IncomeFixtures.monthEnd();
      await _pumpIncomePage(tester, fixture: octAtNov1);

      expect(find.textContaining('· OCTOBER'), findsOneWidget);
      expect(
        find.text('₹5,50,000 this month', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Payday in · Today', findRichText: true), findsOneWidget);

      // On Mon 2 Nov 2026 viewing completed October: next payday is 1 Dec (29 days).
      final octAtNov2 = V3IncomeFixtures.monthEnd(
        nowOverride: DateTime(2026, 11, 2, 10, 20),
      );
      await _pumpIncomePage(tester, fixture: octAtNov2);
      expect(find.textContaining('· OCTOBER'), findsOneWidget);
      expect(find.text('Payday in 29 days', findRichText: true), findsOneWidget);
    });
  });

  group('Rows, visibility, gated buttons, Savings bar, and entry points', () {
    testWidgets(
        'tapping header + opens New income; tapping salary & one-time rows open their edit sheets',
        (tester) async {
      final fixture = V3IncomeFixtures.today();
      await _pumpIncomePage(
        tester,
        fixture: fixture,
        size: const Size(393, 1100),
      );

      // Header + -> How do you get paid? -> New income (Every month).
      await tester.tap(find.byKey(V3IncomePage.headerAddButtonKey));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(V3HowDoYouGetPaidPopup.rowKey(V3HowPaid.salary)),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(V3AddIncomeSheet.sheetKey), findsOneWidget);
      Navigator.of(tester.element(find.byKey(V3AddIncomeSheet.sheetKey))).pop();
      await tester.pumpAndSettle();

      // V3.14d: the salary row opens its view; the pencil opens Edit salary.
      await tester.tap(find.byKey(V3IncomePage.incomeRowKey('i1')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3IncomeItem.viewKey), findsOneWidget);
      await tester.tap(find.byKey(V3IncomeItem.editKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3EditSalarySheet.sheetKey), findsOneWidget);
      await tester.tap(find.byKey(V3ItemSheet.cancelKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3ItemSheet.closeKey));
      await tester.pumpAndSettle();

      // One-time freelance row -> view -> Edit one-time income.
      await tester.tap(find.byKey(V3IncomePage.incomeRowKey('i3')));
      await tester.pumpAndSettle();
      expect(find.byKey(V3IncomeItem.viewKey), findsOneWidget);
      await tester.tap(find.byKey(V3IncomeItem.editKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3EditOneTimeIncomeSheet.sheetKey), findsOneWidget);
    });

    testWidgets(
        'partner visibility == total shows share-only 35%, hides ₹1,90,000 and the month total, and disables edit tap',
        (tester) async {
      final handle = tester.ensureSemantics();
      try {
        final fixture = V3IncomeFixtures.today(
          partnerSalaryVisibility: IncomeVisibility.total,
        );
        await _pumpIncomePage(
          tester,
          fixture: fixture,
          size: const Size(393, 1100),
        );

        // V3.16f: the total sits on Where it came from; with a withheld
        // amount it is not shown (it would give the amount away).
        expect(find.textContaining('this month'), findsNothing);
        expect(find.text('Salary · Ancy', findRichText: true), findsOneWidget);
        expect(find.text('35%'), findsOneWidget);
        expect(find.text('₹1,90,000', findRichText: true), findsNothing);
        expect(find.bySemanticsLabel(RegExp(r'1,90,000')), findsNothing);
        expect(
          find.bySemanticsLabel('Salary · Ancy, 1 Oct · Every month, 35%'),
          findsOneWidget,
        );

        // Tapping Ancy's withheld salary row must NOT open the edit sheet.
        await tester.tap(
          find.byKey(V3IncomePage.incomeRowKey('i2')),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();
        expect(find.byKey(V3EditSalarySheet.sheetKey), findsNothing);
        expect(find.byKey(V3IncomeItem.viewKey), findsNothing);
      } finally {
        handle.dispose();
      }
    });

    testWidgets(
        'gated buttons: with goals present, "Plan it" is burnt primary and "Change budget" is white secondary opening V3BudgetSetupSheet',
        (tester) async {
      final fixture = V3IncomeFixtures.today();
      await _pumpIncomePage(
        tester,
        fixture: fixture,
        goals: V3IncomeFixtures.sampleGoals,
        size: const Size(393, 1100),
      );

      final giveBtn = tester.widget<V3Button>(
        find.byKey(V3IncomePage.giveItAJobButtonKey),
      );
      final changeBtn = tester.widget<V3Button>(
        find.byKey(V3IncomePage.changeBudgetButtonKey),
      );
      expect(giveBtn.variant, V3ButtonVariant.primary);
      expect(giveBtn.label, 'Plan it');
      expect(changeBtn.variant, V3ButtonVariant.secondary);
      expect(changeBtn.label, 'Change budget');

      // Rule 3: at most one burnt primary V3Button on screen.
      final primaryButtons = tester
          .widgetList<V3Button>(find.byType(V3Button))
          .where((b) => b.variant == V3ButtonVariant.primary)
          .toList();
      expect(primaryButtons.length, 1);

      // Tapping Change budget opens V3BudgetSetupSheet from V3.2k.
      await tester.tap(find.byKey(V3IncomePage.changeBudgetButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3BudgetSetupSheet.sheetKey), findsOneWidget);
    });

    testWidgets(
        'Savings row appears automatically once MoneySavingsSource reports hasData == true, and the card reads Planned when unplanned pay is 0',
        (tester) async {
      // Exact allocation: 510000 - (145907 + 139310 + 19000 + 205783) = 0.
      final fixture = V3IncomeFixtures.overBudget(spendBudgetOverride: 205783);
      await _pumpIncomePage(
        tester,
        fixture: fixture,
        goals: V3IncomeFixtures.sampleGoals,
        savingsSource: const _FixedSavingsSource(
          MoneySavingsSnapshot(
            savedThisMonth: 19000,
            savedSoFar: 648500,
            hasData: true,
          ),
        ),
        size: const Size(393, 1100),
      );

      final splitBars = tester.widget<V3SplitBars>(find.byType(V3SplitBars));
      expect(
        splitBars.items.map((e) => e.label).toList(),
        equals(<String>[
          'Unplanned',
          'Savings',
          'Spend budget',
          'Loans',
          'Bills',
        ]),
      );
      expect(tester.getSize(find.byType(V3SplitBars)).height, 208.0);
      expect(find.text('PLANNED · OCTOBER'), findsOneWidget);
      expect(
        find.text('Every rupee of the salaries has a job.', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Every rupee has a job.'), findsNothing);
      expect(find.byKey(V3IncomePage.giveItAJobButtonKey), findsNothing);
      expect(find.byKey(V3IncomePage.changeBudgetButtonKey), findsNothing);
    });

    testWidgets(
        'one-time income only + upcoming expected payment shows EXPECTED IN, ON THE WAY, and "Add expected money" action',
        (tester) async {
      final fixture = V3MoneyFixtures.oneTimeIncomeOnly(
        upcomingExpectedDate: '2026-10-28',
        upcomingExpectedAmount: 25000,
      );
      await _pumpIncomePage(
        tester,
        fixture: fixture,
        size: const Size(393, 1100),
      );

      // V3.16f: no fixed salary, so the card reads This month.
      expect(find.text('THIS MONTH'), findsOneWidget);
      expect(find.text('Expected in 7 days', findRichText: true), findsOneWidget);
      expect(find.text('ON THE WAY'), findsOneWidget);
      expect(
        find.text('₹25,000 not counted yet', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Website sprint · You', findRichText: true), findsOneWidget);
      expect(
        find.text(
          'No fixed salary, so Cove plans from money that has landed. Tell it when the next payment should come.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(V3IncomePage.addExpectedMoneyButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3AddIncomeSheet.sheetKey), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(V3AddIncomeSheet.titleKey)).data,
        'One-time income',
      );
      // V3.16f: it opens with Expected picked.
      expect(
        tester.widget<V3Chip>(find.byKey(V3AddIncomeSheet.expectedChipKey))
            .selected,
        isTrue,
      );
    });

    testWidgets(
        'entry points: Money tab opens V3MoneyPage (INCOME > opens V3IncomePage); Spends day-one & debug entries also work',
        (tester) async {
      // 1. Money tab on populated Today -> opens V3MoneyPage; tapping INCOME > pushes V3IncomePage.
      final today = V3IncomeFixtures.today();
      await _pumpIncomePage(
        tester,
        fixture: today,
        child: V3Shell(
          selected: V3NavPlace.money,
          onSelect: (_) {},
          onAdd: () {},
        ),
      );
      expect(find.byType(V3MoneyPage), findsOneWidget);
      expect(find.byType(V3IncomePage), findsNothing);

      await tester.tap(find.text('INCOME'));
      await tester.pumpAndSettle();
      expect(find.byType(V3IncomePage), findsOneWidget);
      expect(find.text('UNPLANNED · OCTOBER'), findsOneWidget);

      // Pop back via Money nav tap -> returns to V3MoneyPage.
      await tester.tap(find.byKey(V3Nav.placeKey(V3NavPlace.money)).last);
      await tester.pumpAndSettle();
      expect(find.byType(V3IncomePage), findsNothing);
      expect(find.byType(V3MoneyPage), findsOneWidget);

      // 2. Spends Day-one step 01 also pushes V3IncomePage.
      final dayOne = V3IncomeFixtures.dayOne();
      await _pumpIncomePage(
        tester,
        fixture: dayOne,
        child: const V3SpendsPage(),
      );
      await tester.tap(find.byKey(V3SpendsPage.dayOneStepKey(1)));
      await tester.pumpAndSettle();
      expect(find.byType(V3IncomePage), findsOneWidget);
      expect(find.text('Your pay plans the month'), findsOneWidget);

      // 3. Debug entry on V3SpendsPage opens V3IncomePage in debug,
      //    blocked when isDebugBuildOverride: false.
      await _pumpIncomePage(
        tester,
        fixture: today,
        child: const V3SpendsPage(isDebugBuildOverride: false),
      );
      await tester.longPress(find.byKey(V3SpendsPage.debugIncomeEntryKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3IncomePage), findsNothing);
      expect(
        V3DebugIncome.pushIfDebug(
          tester.element(find.byType(V3SpendsPage)),
          isDebugOverride: false,
        ),
        isFalse,
      );

      await _pumpIncomePage(
        tester,
        fixture: today,
        child: const V3SpendsPage(isDebugBuildOverride: true),
      );
      await tester.longPress(find.byKey(V3SpendsPage.debugIncomeEntryKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3IncomePage), findsOneWidget);
      expect(find.text('UNPLANNED · OCTOBER'), findsOneWidget);

      // 3. Debug gallery button also pushes V3IncomePage.
      await _pumpIncomePage(
        tester,
        fixture: today,
        child: const V3GalleryScreen(isDebugOverride: true),
      );
      await tester.scrollUntilVisible(
        find.byKey(V3GalleryScreen.openIncomePageButtonKey),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3GalleryScreen.openIncomePageButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3IncomePage), findsOneWidget);
    });

    testWidgets(
        'live SQLite Day-one -> Add your income saves encrypted salary and updates V3IncomePage immediately',
        (tester) async {
      PendingDeleteService.resetBackgroundIsolateMarkForTest();
      final seed = V3IncomeFixtures.dayOne();
      final db = AppDatabase(NativeDatabase.memory());
      final crypto = SodiumCryptoService();
      final keyStore = _InMemoryHomeKeyStore();
      await keyStore.saveKey(seed.home.id, crypto.generateHomeKey());
      await db.into(db.localHomes).insert(seed.home);

      await loadV3GoldenAssets(tester);
      tester.view
        ..physicalSize = const Size(393, 950) * 2
        ..devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            appDatabaseProvider.overrideWithValue(db),
            homeKeyStoreProvider.overrideWithValue(keyStore),
            sodiumCryptoServiceProvider.overrideWithValue(crypto),
            homeClockNowProvider.overrideWithValue(seed.now),
            homeTimeZoneOffsetProvider.overrideWithValue(null),
            v3ShellProvider.overrideWith(_FixedShellFlag.new),
            activeHomeIdProvider.overrideWith(() => _FixedHomeId(seed.home.id)),
            activeHomeHasPartnerProvider.overrideWith(
              () => _FixedHasPartner(seed.hasPartner),
            ),
            authProvider.overrideWith(() => _FixedAuth(seed.authUser)),
            userProfileProvider.overrideWith(
              () => _FixedUserProfile(seed.viewerProfile),
            ),
            partnerProfileProvider.overrideWith(
              () => _FixedPartnerProfile(seed.partnerProfile),
            ),
            monthlyBudgetProvider.overrideWith(
              () => _FixedMonthlyBudget(seed.home.monthlyBudget),
            ),
            expenseControllerProvider.overrideWithValue(
              _NoopExpenseController(),
            ),
            subscriptionControllerProvider.overrideWithValue(
              _NoopSubscriptionController(),
            ),
            listControllerProvider.overrideWithValue(_NoopListController()),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildV3GoldenTheme(),
            home: const V3IncomePage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Your pay plans the month'), findsOneWidget);

      await tester.tap(find.byKey(V3IncomePage.dayOneStepKey(1)));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(V3HowDoYouGetPaidPopup.rowKey(V3HowPaid.salary)),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(V3AddIncomeSheet.amountInputKey),
        '320000',
      );
      await tester.pump();
      await tester.ensureVisible(find.byKey(V3AddIncomeSheet.saveButtonKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3AddIncomeSheet.saveButtonKey));
      await tester.pumpAndSettle();

      expect(find.text('/₹3,20,000'), findsOneWidget);
      expect(
        find.text('₹3,20,000 this month', findRichText: true),
        findsOneWidget,
      );

      // Flush 3.2s toast timer and Drift StreamQueryStore zero-duration close timers.
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(db.close);
    });
  });

  group('Accessibility: >= 48x48dp tap targets and 200% text scaling', () {
    testWidgets('all interactive targets meet >= 48x48dp on Today and Day one',
        (tester) async {
      await _pumpIncomePage(
        tester,
        fixture: V3IncomeFixtures.today(),
        goals: V3IncomeFixtures.sampleGoals,
        size: const Size(393, 1100),
      );

      for (final key in <Key>[
        V3IncomePage.headerAddButtonKey,
        V3IncomePage.incomeRowKey('i1'),
        V3IncomePage.incomeRowKey('i2'),
        V3IncomePage.incomeRowKey('i3'),
        V3IncomePage.giveItAJobButtonKey,
        V3IncomePage.changeBudgetButtonKey,
        V3Nav.placeKey(V3NavPlace.home),
        V3Nav.placeKey(V3NavPlace.money),
        V3Nav.placeKey(V3NavPlace.time),
        V3Nav.placeKey(V3NavPlace.more),
        V3Nav.addKey,
      ]) {
        final sz = tester.getSize(find.byKey(key));
        expect(sz.width, greaterThanOrEqualTo(48.0), reason: '$key width');
        expect(sz.height, greaterThanOrEqualTo(48.0), reason: '$key height');
      }

      await _pumpIncomePage(
        tester,
        fixture: V3IncomeFixtures.dayOne(),
        size: const Size(393, 900),
      );
      for (final key in <Key>[
        V3IncomePage.dayOneStepKey(1),
        V3IncomePage.dayOneStepKey(3),
      ]) {
        final sz = tester.getSize(find.byKey(key));
        expect(sz.width, greaterThanOrEqualTo(48.0), reason: '$key width');
        expect(sz.height, greaterThanOrEqualTo(48.0), reason: '$key height');
      }
    });

    testWidgets(
        'survives 200% text scaling + boldText across 320 / 411 / 840dp without overflow or clipped text',
        (tester) async {
      for (final width in <double>[320, 411, 840]) {
        final size = Size(width, 1200);

        await _pumpIncomePage(
          tester,
          fixture: V3IncomeFixtures.today(),
          goals: V3IncomeFixtures.sampleGoals,
          size: size,
          textScale: 2.0,
          boldText: true,
        );
        expect(tester.takeException(), isNull);
        _assertZeroClippedParagraphs(tester, tag: 'Today @ ${width}dp 2.0x');

        await _pumpIncomePage(
          tester,
          fixture: V3IncomeFixtures.overBudget(),
          size: size,
          textScale: 2.0,
          boldText: true,
        );
        expect(tester.takeException(), isNull);
        _assertZeroClippedParagraphs(
          tester,
          tag: 'OverBudget @ ${width}dp 2.0x',
        );

        await _pumpIncomePage(
          tester,
          fixture: V3IncomeFixtures.dayOne(),
          size: size,
          textScale: 2.0,
          boldText: true,
        );
        expect(tester.takeException(), isNull);
        _assertZeroClippedParagraphs(tester, tag: 'DayOne @ ${width}dp 2.0x');
      }
    });
  });

  group('V3.13a — Where the pay goes never says Others', () {
    testWidgets('labels and semantics keep Spend budget (Figma 692:14685)',
        (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await _pumpIncomePage(
          tester,
          fixture: V3IncomeFixtures.today(),
          size: const Size(393, 1100),
        );
        final bars = tester.widget<V3SplitBars>(find.byType(V3SplitBars));
        expect(bars.items.map((i) => i.label), contains('Spend budget'));
        expect(
          find.bySemanticsLabel(RegExp(r'^Where the pay goes: .*Spend budget ₹')),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel(RegExp(r'\bOthers?\b')), findsNothing);
      } finally {
        handle.dispose();
      }
    });
  });
}
