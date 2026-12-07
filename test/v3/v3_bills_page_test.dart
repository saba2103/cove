import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/lists/list_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home.dart';
import 'package:cove/v3/money/v3_money.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show DebugSemanticsDumpOrder, RenderParagraph, SemanticsNode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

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
  final bool enabled;
  _FixedShellFlag([this.enabled = true]);

  @override
  bool build() => enabled;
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

class _NoopListController extends Fake implements ListController {
  @override
  Future<void> ensureDefaultLists() async {}
}

Future<void> _pumpBillsPage(
  WidgetTester tester, {
  required V3CommitmentFixture fixture,
  List<Override> extraOverrides = const <Override>[],
  BillsTabFilter? billsTab,
  Size size = const Size(393, 1934),
  double textScale = 1.0,
  bool boldText = false,
  Widget? home,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);

  final scaler = TextScaler.linear(textScale);
  await withClock(Clock.fixed(fixture.now), () async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: <Override>[
          ...fixture.providerOverrides(billsTab: billsTab),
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
            home: home ?? const V3BillsPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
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

List<String> _collectTraversalSemanticLabels(SemanticsNode root) {
  final labels = <String>[];
  void walk(SemanticsNode node) {
    if (node.isInvisible || node.flagsCollection.isHidden) return;
    final trimmed = node.label.trim();
    if (trimmed.isNotEmpty) {
      labels.add(trimmed);
    }
    for (final child in node.debugListChildrenInOrder(
      DebugSemanticsDumpOrder.traversalOrder,
    )) {
      walk(child);
    }
  }

  walk(root);
  return labels;
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3AutoPaymentOpenGate.resetTestState();
  });

  group('V3BillsPage — Sections 1 to 6 from fixtures (486:16726)', () {
    testWidgets(
        'renders header, chips without month pill, burnt hero, day-dot calendar, Still using Cult gym, Still to go, Paid in October + expand, and Yearly set aside',
        (tester) async {
      final fixture = V3CommitmentFixtures.today(
        includeYearlySetAsideBills: true,
      );
      await _pumpBillsPage(
        tester,
        fixture: fixture,
        size: const Size(393, 2100),
      );

      // 1. Header & chips (no month pill!)
      expect(find.text('Bills'), findsOneWidget);
      expect(find.byType(V3HeaderMonthPill), findsNothing);
      expect(
        find.text('₹1,50,157 a month', findRichText: true),
        findsOneWidget,
      );
      expect(find.byKey(V3BillsPage.backButtonKey), findsOneWidget);
      expect(find.byKey(V3BillsPage.headerAddButtonKey), findsOneWidget);

      for (final tab in BillsTabFilter.values) {
        expect(find.byKey(V3BillsPage.tabChipKey(tab)), findsOneWidget);
      }
      expect(find.text('All'), findsOneWidget);
      expect(find.text('22'), findsWidgets);
      expect(find.text('Monthly bills'), findsOneWidget);
      expect(find.text('17'), findsOneWidget);
      expect(find.text('Subscriptions'), findsOneWidget);
      expect(find.text('5'), findsWidgets);

      // 2. Hero & day-dot calendar
      expect(find.text('LEFT IN OCTOBER'), findsOneWidget);
      expect(find.text('1 OF 22 TO GO', findRichText: true), findsOneWidget);
      final heroWidget =
          tester.widget<CoveAmount>(find.byKey(V3BillsPage.heroAmountKey));
      expect(heroWidget.amount, 3600.0);
      expect(heroWidget.compact, isFalse);
      expect(heroWidget.color, V3Colors.burnt);
      expect(
        find.text('Car insurance tomorrow, then October is done.',
            findRichText: true),
        findsOneWidget,
      );

      expect(find.byKey(V3BillsPage.calendarKey), findsOneWidget);
      for (var d = 1; d <= 31; d++) {
        expect(find.byKey(V3BillsPage.calendarCellKey(d)), findsOneWidget);
      }
      expect(find.text('21 of 22 paid', findRichText: true), findsOneWidget);
      final calFootRich = tester.widget<RichText>(
        find.descendant(
          of: find.byKey(V3BillsPage.calendarKey),
          matching: find.byWidgetPredicate(
            (w) =>
                w is RichText &&
                w.text.toPlainText() == 'Car insurance, tomorrow',
          ),
        ),
      );
      final rootSpan = calFootRich.text as TextSpan;
      TextSpan? tomorrowSpan;
      rootSpan.visitChildren((span) {
        if (span is TextSpan && span.style?.color == V3Colors.burnt) {
          tomorrowSpan = span;
          return false;
        }
        return true;
      });
      expect(tomorrowSpan, isNotNull);
      expect(tomorrowSpan!.toPlainText(), 'tomorrow');

      // 3. "Still using Cult gym?" card
      expect(find.byKey(V3BillsPage.stillUsingCardKey), findsOneWidget);
      expect(find.text('Still using Cult gym?'), findsOneWidget);
      expect(
        find.text(
          '₹2,999 a month. Last checked in July. One tap, every three months.',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(find.byKey(V3BillsPage.stillUsingKeepButtonKey), findsOneWidget);
      expect(find.byKey(V3BillsPage.stillUsingCancelButtonKey), findsOneWidget);

      // 4. "Still to go" section
      expect(find.byKey(V3BillsPage.stillToGoSectionKey), findsOneWidget);
      expect(find.text('Still to go'), findsOneWidget);
      expect(
        find.text('22 OCT · TOMORROW', findRichText: true),
        findsOneWidget,
      );
      expect(find.byKey(V3BillsPage.billRowKey('u22')), findsOneWidget);
      expect(find.text('Insurance'), findsOneWidget);

      // 5. "Paid in October" section (3 collapsed date groups + "All 21 paid")
      expect(find.byKey(V3BillsPage.paidSectionKey), findsOneWidget);
      expect(find.text('Paid in October'), findsOneWidget);
      expect(find.text('₹1,42,307', findRichText: true), findsOneWidget);
      expect(find.text('20 OCT · PAID', findRichText: true), findsOneWidget);
      expect(find.text('₹9,500', findRichText: true), findsOneWidget);
      expect(find.text('Home · by you'), findsOneWidget);
      expect(find.text('Lyla & Cabo'), findsOneWidget);
      expect(find.text('19 OCT · PAID', findRichText: true), findsOneWidget);
      expect(find.text('YouTube Premium'), findsOneWidget);
      expect(find.text('16 OCT · PAID', findRichText: true), findsOneWidget);
      expect(find.text('Spotify'), findsOneWidget);
      // Earlier date groups (e.g. 2 Oct Rent) are collapsed initially:
      expect(find.byKey(V3BillsPage.billRowKey('u1')), findsNothing);
      expect(find.byKey(V3BillsPage.expandAllPaidButtonKey), findsOneWidget);
      expect(find.text('All 21 paid', findRichText: true), findsOneWidget);

      // 6. "Yearly, set aside monthly" section
      expect(find.byKey(V3BillsPage.yearlySectionKey), findsOneWidget);
      expect(find.text('Yearly, set aside monthly'), findsOneWidget);
      expect(find.text('₹4,250 a month', findRichText: true), findsOneWidget);
      expect(
        find.text(
          'Cove puts a little aside each month, so the big ones are ready.',
        ),
        findsOneWidget,
      );
      expect(find.text('Health insurance'), findsOneWidget);
      expect(find.text('₹1,500 a month', findRichText: true), findsOneWidget);
      expect(find.text('Ready by Mar'), findsOneWidget);
      expect(find.text('Car service'), findsOneWidget);
      expect(find.text('₹750 a month', findRichText: true), findsOneWidget);
      expect(find.text('Ready by Feb'), findsOneWidget);
      expect(find.text('Diwali gifts'), findsOneWidget);
      expect(find.text('₹2,000 a month', findRichText: true), findsOneWidget);
      expect(find.text('Ready by Oct'), findsOneWidget);

      // Expand "All 21 paid" -> reveals all paid bills including Rent & Netflix price change
      await tester.tap(find.byKey(V3BillsPage.expandAllPaidButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3BillsPage.expandAllPaidButtonKey), findsNothing);
      expect(find.byKey(V3BillsPage.billRowKey('u1')), findsOneWidget);
      expect(find.text('Rent · by you'), findsOneWidget);
      expect(
        find.text('Streaming · up ₹150 from ₹499', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets(
        'yearly set-aside progress bar renders green when nearly ready (>= 70%) and grey while still filling',
        (tester) async {
      final todayWithYearly = V3CommitmentFixtures.today(
        includeYearlySetAsideBills: true,
      );
      final yearlySubs = todayWithYearly.subscriptions
          .where((s) => s.id.startsWith('y'))
          .toList(growable: false);
      final novBase = V3CommitmentFixtures.monthEnd();
      final novWithYearly = V3CommitmentFixture(
        scenario: novBase.scenario,
        now: novBase.now,
        activeMonth: novBase.activeMonth,
        home: novBase.home,
        authUser: novBase.authUser,
        viewerProfile: novBase.viewerProfile,
        partnerProfile: novBase.partnerProfile,
        hasPartner: novBase.hasPartner,
        viewerAvatar: novBase.viewerAvatar,
        partnerAvatar: novBase.partnerAvatar,
        budgetRows: novBase.budgetRows,
        expenses: novBase.expenses,
        subscriptions: <LocalSubscription>[
          ...novBase.subscriptions,
          ...yearlySubs,
        ],
        payments: novBase.payments,
        incomes: novBase.incomes,
        incomeAmounts: novBase.incomeAmounts,
        incomeReceipts: novBase.incomeReceipts,
      );

      await _pumpBillsPage(
        tester,
        fixture: novWithYearly,
        size: const Size(393, 2200),
      );

      // In Nov 2026, Car service (`y3`, Ready by Feb) has 9/12 = 75% >= 70% -> green!
      final readyText = tester.widget<Text>(find.text('Ready by Feb'));
      expect(readyText.style?.color, V3Colors.goodTextOnBg);
      final readyFill = tester.widget<AnimatedContainer>(
        find.descendant(
          of: find.byKey(V3BillsPage.yearlyProgressBarKey('y3')),
          matching: find.byType(AnimatedContainer),
        ),
      );
      final readyDeco = readyFill.decoration as ShapeDecoration;
      expect(readyDeco.color, V3Colors.good);

      // Diwali gifts (`y2`, Ready by Oct) has 2/12 = 16.7% < 70% -> grey!
      final fillingText = tester.widget<Text>(find.text('Ready by Oct'));
      expect(fillingText.style?.color, V3Colors.graphite);
      final fillingFill = tester.widget<AnimatedContainer>(
        find.descendant(
          of: find.byKey(V3BillsPage.yearlyProgressBarKey('y2')),
          matching: find.byType(AnimatedContainer),
        ),
      );
      final fillingDeco = fillingFill.decoration as ShapeDecoration;
      expect(fillingDeco.color, V3Colors.midMark);
    });

    testWidgets(
        'tab chips filter Monthly bills vs Subscriptions and route + / row taps cleanly',
        (tester) async {
      final openedAdds = <CommitmentKind>[];
      final openedDetails = <String>[];
      final fixture = V3CommitmentFixtures.today(
        includeYearlySetAsideBills: true,
      );

      await _pumpBillsPage(
        tester,
        fixture: fixture,
        size: const Size(393, 1800),
        home: V3BillsPage(
          onOpenAddBill: openedAdds.add,
          onOpenBillDetail: (sub) => openedDetails.add(sub.id),
        ),
      );

      // Default All tab: + opens monthly bill, row tap opens detail
      await tester.tap(find.byKey(V3BillsPage.headerAddButtonKey));
      await tester.pumpAndSettle();
      expect(openedAdds, <CommitmentKind>[CommitmentKind.bill]);

      await tester.tap(find.byKey(V3BillsPage.billRowKey('u22')));
      await tester.pumpAndSettle();
      expect(openedDetails, <String>['u22']);

      // Monthly bills tab -> 1 of 17 to go, hides Still using Cult gym
      await tester.tap(
        find.byKey(V3BillsPage.tabChipKey(BillsTabFilter.monthlyBills)),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 OF 17 TO GO', findRichText: true), findsOneWidget);
      expect(find.byKey(V3BillsPage.stillUsingCardKey), findsNothing);
      expect(find.byKey(V3BillsPage.yearlySectionKey), findsOneWidget);

      // Subscriptions tab -> 0 of 5 to go (hero ₹0 in ink, not burnt), shows Still using, hides Yearly
      await tester.tap(
        find.byKey(V3BillsPage.tabChipKey(BillsTabFilter.subscriptions)),
      );
      await tester.pumpAndSettle();
      expect(find.text('0 OF 5 TO GO', findRichText: true), findsOneWidget);
      final heroOnSubs =
          tester.widget<CoveAmount>(find.byKey(V3BillsPage.heroAmountKey));
      expect(heroOnSubs.amount, 0.0);
      expect(heroOnSubs.color, V3Colors.ink);
      expect(find.byKey(V3BillsPage.stillUsingCardKey), findsOneWidget);
      expect(find.byKey(V3BillsPage.yearlySectionKey), findsNothing);

      await tester.tap(find.byKey(V3BillsPage.headerAddButtonKey));
      await tester.pumpAndSettle();
      expect(openedAdds.last, CommitmentKind.subscription);
    });

    testWidgets(
        'header + button and bill rows open real V3BillSheet add and edit sheets',
        (tester) async {
      final fixture = V3CommitmentFixtures.today();
      await _pumpBillsPage(
        tester,
        fixture: fixture,
        size: const Size(393, 1200),
        home: const V3BillsPage(),
      );

      await tester.tap(find.byKey(V3BillsPage.headerAddButtonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3BillSheet.sheetKey), findsOneWidget);
      expect(find.text('New monthly bill'), findsOneWidget);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.byKey(V3BillSheet.sheetKey), findsNothing);

      await tester.tap(find.byKey(V3BillsPage.billRowKey('u22')));
      await tester.pumpAndSettle();
      // V3.14d: the row opens the bill's read-only view first.
      expect(find.byKey(V3BillItem.viewKey), findsOneWidget);
      expect(find.byKey(V3BillSheet.sheetKey), findsNothing);
      await tester.tap(find.byKey(V3BillItem.editKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3BillSheet.sheetKey), findsOneWidget);
      expect(find.byKey(V3ItemSheet.saveKey), findsOneWidget);
      await tester.tap(find.byKey(V3ItemSheet.cancelKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3BillItem.viewKey), findsOneWidget);
      await tester.tap(find.byKey(V3ItemSheet.closeKey));
      await tester.pumpAndSettle();
      expect(find.byKey(V3BillSheet.sheetKey), findsNothing);
    });
  });

  group('V3BillsPage — One-nudge rule, Keep it & Cancel it with Undo', () {
    testWidgets(
        'enforces one nudge at a time: suppresses Still using when a loan or bill is missed, and shows V3MissedPaymentCard for a missed by-you bill',
        (tester) async {
      // 1. Multiple subscriptions due -> only ONE Still using card renders (oldest first)
      final todayBase = V3CommitmentFixtures.today();
      final multiDueSubs = todayBase.subscriptions.map((s) {
        if (s.id == 'u18') {
          return s.copyWith(
            lastCheckedAt: Value<DateTime?>(DateTime.utc(2026, 6, 10)),
          );
        }
        return s;
      }).toList(growable: false);
      final multiDueFixture = V3CommitmentFixture(
        scenario: todayBase.scenario,
        now: todayBase.now,
        activeMonth: todayBase.activeMonth,
        home: todayBase.home,
        authUser: todayBase.authUser,
        viewerProfile: todayBase.viewerProfile,
        partnerProfile: todayBase.partnerProfile,
        hasPartner: todayBase.hasPartner,
        viewerAvatar: todayBase.viewerAvatar,
        partnerAvatar: todayBase.partnerAvatar,
        budgetRows: todayBase.budgetRows,
        expenses: todayBase.expenses,
        subscriptions: multiDueSubs,
        payments: todayBase.payments,
        incomes: todayBase.incomes,
        incomeAmounts: todayBase.incomeAmounts,
        incomeReceipts: todayBase.incomeReceipts,
      );

      await _pumpBillsPage(
        tester,
        fixture: multiDueFixture,
        size: const Size(393, 1200),
      );
      expect(find.byKey(V3BillsPage.stillUsingCardKey), findsOneWidget);
      expect(find.text('Still using Spotify?'), findsOneWidget);
      expect(find.text('Still using Cult gym?'), findsNothing);

      // 2. Missed loan EMI (`V3CommitmentFixtures.missedPayment`) -> suppresses Still using
      await _pumpBillsPage(
        tester,
        fixture: V3CommitmentFixtures.missedPayment(),
        size: const Size(393, 1200),
      );
      expect(find.byKey(V3BillsPage.stillUsingCardKey), findsNothing);
      expect(find.byKey(V3BillsPage.missedBillSlotKey), findsNothing);

      // 3. Missed by-you bill -> shows V3MissedPaymentCard on top and suppresses Still using
      final missedBillSubs = todayBase.subscriptions.map((s) {
        if (s.id == 'u20') {
          // Laundry (`manual`, `you`, due 20 Oct): unpaid on 21 Oct -> missed!
          return s.copyWith(nextBillingDate: DateTime(2026, 10, 20));
        }
        return s;
      }).toList(growable: false);
      final missedBillPayments = todayBase.payments
          .where((p) => !(p.subscriptionId == 'u20' && p.dueOn == '2026-10-20'))
          .toList(growable: false);
      final missedBillFixture = V3CommitmentFixture(
        scenario: V3CommitmentScenario.missedPayment,
        now: todayBase.now,
        activeMonth: todayBase.activeMonth,
        home: todayBase.home,
        authUser: todayBase.authUser,
        viewerProfile: todayBase.viewerProfile,
        partnerProfile: todayBase.partnerProfile,
        hasPartner: todayBase.hasPartner,
        viewerAvatar: todayBase.viewerAvatar,
        partnerAvatar: todayBase.partnerAvatar,
        budgetRows: todayBase.budgetRows,
        expenses: todayBase.expenses,
        subscriptions: missedBillSubs,
        payments: missedBillPayments,
        incomes: todayBase.incomes,
        incomeAmounts: todayBase.incomeAmounts,
        incomeReceipts: todayBase.incomeReceipts,
      );

      await _pumpBillsPage(
        tester,
        fixture: missedBillFixture,
        size: const Size(393, 1400),
      );
      expect(find.byKey(V3BillsPage.missedBillSlotKey), findsOneWidget);
      expect(find.byKey(V3MissedPaymentCard.cardKey), findsOneWidget);
      expect(
        find.text('Missed ₹1,500 for Laundry', findRichText: true),
        findsOneWidget,
      );
      expect(find.byKey(V3BillsPage.stillUsingCardKey), findsNothing);
    });

    testWidgets(
        'live SQLite: "Keep it" writes lastCheckedAt with Undo, and "Cancel it" runs existing cancel flow with Undo',
        (tester) async {
      PendingDeleteService.resetBackgroundIsolateMarkForTest();
      final seed = V3CommitmentFixtures.today();
      final db = AppDatabase(NativeDatabase.memory());
      final crypto = SodiumCryptoService();
      final keyStore = _InMemoryHomeKeyStore();
      await keyStore.saveKey(seed.home.id, crypto.generateHomeKey());
      await db.into(db.localHomes).insert(seed.home);
      for (final sub in seed.subscriptions) {
        await db.into(db.localSubscriptions).insert(sub);
      }
      for (final pay in seed.payments) {
        await db.into(db.localCommitmentPayments).insert(pay);
      }

      await loadV3GoldenAssets(tester);
      tester.view
        ..physicalSize = const Size(393, 1200) * 2
        ..devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      await withClock(Clock.fixed(seed.now), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: <Override>[
              appDatabaseProvider.overrideWithValue(db),
              homeKeyStoreProvider.overrideWithValue(keyStore),
              sodiumCryptoServiceProvider.overrideWithValue(crypto),
              homeClockNowProvider.overrideWithValue(seed.now),
              homeTimeZoneOffsetProvider.overrideWithValue(null),
              v3ShellProvider.overrideWith(() => _FixedShellFlag(true)),
              activeHomeIdProvider
                  .overrideWith(() => _FixedHomeId(seed.home.id)),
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
              expenseControllerProvider
                  .overrideWithValue(_NoopExpenseController()),
              listControllerProvider.overrideWithValue(_NoopListController()),
            ],
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildV3GoldenTheme(),
              home: const V3BillsPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Still using Cult gym?'), findsOneWidget);

        // 1. Tap "Keep it" -> writes lastCheckedAt, dismisses card, shows toast
        await tester.tap(find.byKey(V3BillsPage.stillUsingKeepButtonKey));
        await tester.pumpAndSettle();

        expect(find.text('Still using Cult gym?'), findsNothing);
        expect(find.text('Kept. Cove asks again in January'), findsOneWidget);
        final keptRow = await db.getSubscriptionById('u11');
        expect(keptRow?.lastCheckedAt, isNotNull);
        expect(
          keptRow!.lastCheckedAt!.isAfter(DateTime.utc(2026, 10, 1)),
          isTrue,
        );

        // Undo "Keep it" -> restores July lastCheckedAt and brings card back
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(find.text('Still using Cult gym?'), findsOneWidget);

        // 2. Tap "Cancel it" -> deactivates Cult gym via SubscriptionController + Undo
        await tester.tap(find.byKey(V3BillsPage.stillUsingCancelButtonKey));
        await tester.pumpAndSettle();

        expect(find.text('Still using Cult gym?'), findsNothing);
        expect(
          find.text('Cancel it with Cult gym, then Cove stops counting it'),
          findsOneWidget,
        );
        final cancelledRow = await db.getSubscriptionById('u11');
        expect(cancelledRow?.isActive, isFalse);

        // Undo "Cancel it" -> reactivates Cult gym
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        final reactivatedRow = await db.getSubscriptionById('u11');
        expect(reactivatedRow?.isActive, isTrue);
        expect(find.text('Still using Cult gym?'), findsOneWidget);

        await tester.pump(const Duration(seconds: 4));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 50));
      });
      await tester.runAsync(db.close);
    });
  });

  group('V3BillsPage — Five canonical states, Day one, and Home/Money wiring',
      () {
    testWidgets(
        'renders all five canonical states plus noBills and allBillsPaid with the bills illustration on Day one',
        (tester) async {
      // 1. Today
      await _pumpBillsPage(tester, fixture: V3CommitmentFixtures.today());
      expect(find.text('LEFT IN OCTOBER'), findsOneWidget);
      expect(find.text('1 OF 22 TO GO', findRichText: true), findsOneWidget);

      // 2. Day one (and noBills) -> Money day-one pattern, the bills illustration, line icons on the rows
      final openedDayOneKinds = <CommitmentKind>[];
      for (final emptyFixture in <V3CommitmentFixture>[
        V3CommitmentFixtures.dayOne(),
        V3CommitmentFixtures.noBills(),
      ]) {
        openedDayOneKinds.clear();
        await _pumpBillsPage(
          tester,
          fixture: emptyFixture,
          size: const Size(393, 900),
          home: V3BillsPage(onOpenAddBill: openedDayOneKinds.add),
        );

        expect(find.byKey(V3BillsPage.dayOneBodyKey), findsOneWidget);
        expect(find.byKey(V3BillsPage.backButtonKey), findsOneWidget);
        expect(find.byKey(V3BillsPage.headerAddButtonKey), findsNothing);
        expect(find.text('Bills'), findsOneWidget);
        expect(find.text('Every bill, never late'), findsOneWidget);
        expect(
          find.text('Add them once. Cove reminds you before each one.'),
          findsOneWidget,
        );
        expect(find.text('START HERE'), findsOneWidget);
        expect(find.text('Add a monthly bill'), findsOneWidget);
        expect(
          find.text('Rent, the cook, house help, Wi-Fi.'),
          findsOneWidget,
        );
        expect(find.text('Add a subscription'), findsOneWidget);
        expect(find.text('Netflix, Spotify, the gym.'), findsOneWidget);
        expect(
          find.text('Bills stay out of your spends budget.'),
          findsOneWidget,
        );
        // V3.9b: the Day one picture is the bills illustration.
        expect(
          find.byWidgetPredicate((w) => w is V3Illustration && w.name == V3Art.bills),
          findsOneWidget,
        );
        expect(find.byType(V3PrimaryIcon), findsNothing);

        await tester.tap(find.byKey(V3BillsPage.dayOneStepKey(1)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(V3BillsPage.dayOneStepKey(2)));
        await tester.pumpAndSettle();
        expect(openedDayOneKinds, <CommitmentKind>[
          CommitmentKind.bill,
          CommitmentKind.subscription,
        ]);
      }

      // 3. Missed a payment (Mon 26 Oct)
      await _pumpBillsPage(
        tester,
        fixture: V3CommitmentFixtures.missedPayment(),
      );
      expect(find.text('0 OF 22 TO GO', findRichText: true), findsOneWidget);
      expect(find.text('October is done.'), findsOneWidget);
      expect(find.text('All paid'), findsOneWidget);
      expect(find.byKey(V3BillsPage.stillUsingCardKey), findsNothing);

      // 4. Over budget (Fri 30 Oct)
      await _pumpBillsPage(tester, fixture: V3CommitmentFixtures.overBudget());
      expect(find.text('0 OF 22 TO GO', findRichText: true), findsOneWidget);
      expect(find.text('22 of 22 paid', findRichText: true), findsOneWidget);
      expect(find.byKey(V3BillsPage.stillUsingCardKey), findsOneWidget);

      // 5. Month end (Sun 1 Nov)
      await _pumpBillsPage(tester, fixture: V3CommitmentFixtures.monthEnd());
      expect(find.text('LEFT IN NOVEMBER'), findsOneWidget);
      expect(find.text('22 OF 22 TO GO', findRichText: true), findsOneWidget);
      expect(find.text('Paid in November'), findsOneWidget);
      expect(
        find.text('2 NOV · TOMORROW', findRichText: true),
        findsOneWidget,
      );

      // 6. All bills paid (Fri 23 Oct)
      await _pumpBillsPage(
        tester,
        fixture: V3CommitmentFixtures.allBillsPaid(),
      );
      expect(find.text('0 OF 22 TO GO', findRichText: true), findsOneWidget);
      expect(find.text('All paid'), findsOneWidget);
      expect(find.byKey(V3BillsPage.stillToGoSectionKey), findsNothing);
    });

    testWidgets(
        'reached from Money overview "BILLS LEFT" card and Home Bills widget, with back returning cleanly',
        (tester) async {
      final fixture = V3CommitmentFixtures.today();

      // From Money overview "BILLS LEFT" card
      await _pumpBillsPage(
        tester,
        fixture: fixture,
        size: const Size(393, 1200),
        home: const V3MoneyPage(),
      );
      await tester.tap(find.byKey(V3MoneyPage.billsLeftCardKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3BillsPage), findsOneWidget);

      await tester.tap(find.byKey(V3BillsPage.backButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3BillsPage), findsNothing);
      expect(find.byType(V3MoneyPage), findsOneWidget);

      // From Home's V3BillsWidget
      await _pumpBillsPage(
        tester,
        fixture: fixture,
        size: const Size(393, 1200),
        home: const V3Home(),
      );
      await tester.tap(find.byKey(V3BillsWidget.cardKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3BillsPage), findsOneWidget);

      await tester.tap(find.byKey(V3BillsPage.backButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3BillsPage), findsNothing);
      expect(find.byType(V3Home), findsOneWidget);
    });
  });

  group('Accessibility: tap targets, 200% text scale, contrast & screen reader order',
      () {
    testWidgets(
        'all interactive controls meet >= 48x48dp (>= 44x44 rule) and pass textContrastGuideline',
        (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        await _pumpBillsPage(
          tester,
          fixture: V3CommitmentFixtures.today(
            includeYearlySetAsideBills: true,
          ),
          size: const Size(393, 2100),
        );

        for (final key in <Key>[
          V3BillsPage.backButtonKey,
          V3BillsPage.headerAddButtonKey,
          V3BillsPage.tabChipKey(BillsTabFilter.all),
          V3BillsPage.tabChipKey(BillsTabFilter.monthlyBills),
          V3BillsPage.tabChipKey(BillsTabFilter.subscriptions),
          V3BillsPage.stillUsingKeepButtonKey,
          V3BillsPage.stillUsingCancelButtonKey,
          V3BillsPage.billRowKey('u22'),
          V3BillsPage.billRowKey('u20'),
          V3BillsPage.expandAllPaidButtonKey,
          V3BillsPage.yearlyRowKey('y1'),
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

        await expectLater(tester, meetsGuideline(textContrastGuideline));

        await _pumpBillsPage(
          tester,
          fixture: V3CommitmentFixtures.dayOne(),
          size: const Size(393, 950),
        );
        for (final key in <Key>[
          V3BillsPage.backButtonKey,
          V3BillsPage.dayOneStepKey(1),
          V3BillsPage.dayOneStepKey(2),
        ]) {
          final sz = tester.getSize(find.byKey(key));
          expect(sz.width, greaterThanOrEqualTo(48.0), reason: '$key width');
          expect(sz.height, greaterThanOrEqualTo(48.0), reason: '$key height');
        }
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      } finally {
        semanticsHandle.dispose();
      }
    });

    testWidgets(
        'screen reader traversal order follows exact top-to-bottom section sequence',
        (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        await _pumpBillsPage(
          tester,
          fixture: V3CommitmentFixtures.today(
            includeYearlySetAsideBills: true,
          ),
          size: const Size(393, 2200),
        );

        SemanticsNode rootNode = tester.getSemantics(
          find.byKey(V3BillsPage.pageKey),
        );
        while (rootNode.parent != null) {
          rootNode = rootNode.parent!;
        }
        final labels = _collectTraversalSemanticLabels(rootNode);

        int idxContaining(String needle) {
          final idx = labels.indexWhere((l) => l.contains(needle));
          expect(
            idx,
            greaterThanOrEqualTo(0),
            reason: 'Expected "$needle" in semantics labels: $labels',
          );
          return idx;
        }

        final backIdx = idxContaining('Back');
        final titleIdx = idxContaining('Bills');
        final chipIdx = idxContaining('All, 22');
        final heroIdx = idxContaining('Left in October:');
        final calIdx = idxContaining('October bills calendar:');
        final nudgeIdx = idxContaining('Still using Cult gym?');
        final stillToGoIdx = idxContaining('Still to go');
        final paidIdx = idxContaining('Paid in October');
        final yearlyIdx = idxContaining('Yearly, set aside monthly');
        final navIdx = idxContaining('Money');

        expect(backIdx, lessThan(titleIdx));
        expect(titleIdx, lessThan(chipIdx));
        expect(chipIdx, lessThan(heroIdx));
        expect(heroIdx, lessThan(calIdx));
        expect(calIdx, lessThan(nudgeIdx));
        expect(nudgeIdx, lessThan(stillToGoIdx));
        expect(stillToGoIdx, lessThan(paidIdx));
        expect(paidIdx, lessThan(yearlyIdx));
        expect(yearlyIdx, lessThan(navIdx));
      } finally {
        semanticsHandle.dispose();
      }
    });

    testWidgets(
        'survives 200% text scaling + boldText across 320 / 411 / 840dp without overflow or clipped text',
        (tester) async {
      for (final width in <double>[320, 411, 840]) {
        final size = Size(width, 2600);

        for (final (tag, fixture) in <(String, V3CommitmentFixture)>[
          (
            'Today+Yearly',
            V3CommitmentFixtures.today(includeYearlySetAsideBills: true),
          ),
          ('DayOne', V3CommitmentFixtures.dayOne()),
          ('MissedPayment', V3CommitmentFixtures.missedPayment()),
          ('MonthEnd', V3CommitmentFixtures.monthEnd()),
        ]) {
          await _pumpBillsPage(
            tester,
            fixture: fixture,
            size: size,
            textScale: 2.0,
            boldText: true,
          );
          expect(tester.takeException(), isNull, reason: '$tag @ ${width}dp');
          _assertZeroClippedParagraphs(
            tester,
            tag: '$tag @ ${width}dp 2.0x',
          );
        }
      }
    });
  });
}
