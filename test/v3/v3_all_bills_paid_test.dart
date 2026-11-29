import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/expenses/monthly_budget_controller.dart';
import 'package:cove/features/lists/list_controller.dart';
import 'package:cove/features/notifications/notification_controller.dart';
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/notification_service.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/features/profile/user_profile_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/pending_delete_service.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/v3/bills/v3_bills.dart';
import 'package:cove/v3/commitments/bills_celebration_maths.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/home_headline.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/income/income_data.dart';
import 'package:cove/v3/reports/report_data.dart';
import 'package:cove/v3/spends/budget_months.dart';
import 'package:cove/v3/home/widgets/bills_widget.dart';
import 'package:cove/v3/loans/v3_loans.dart';
import 'package:cove/v3/money/money_providers.dart';
import 'package:cove/v3/money/v3_money_page.dart';
import 'package:cove/v3/reports/report_providers.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/spends/v3_budget_held_celebration_page.dart';
import 'package:cove/v3/widgets/v3_celebration_queue.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../golden/golden_harness.dart';

// =============================================================================
// Fixtures: three October bills, built by hand so each figure is easy to check.
// =============================================================================

const String _homeId = 'home-bills-celebration';
const String _userId = 'user_saba';
final DateTime _now = DateTime(2026, 10, 22, 10, 0); // Thu 22 Oct 2026

LocalSubscription _bill({
  required String id,
  required String name,
  required double amount,
  required int dueDay,
  int month = 10,
  bool auto = false,
  int? remindDaysBefore,
  String whoPays = 'both',
}) {
  return LocalSubscription(
    id: id,
    homeId: _homeId,
    name: name,
    amount: amount,
    currency: 'INR',
    billingCycle: 'monthly',
    nextBillingDate: DateTime(2026, month, dueDay),
    category: 'Home',
    isActive: true,
    isPrivate: false,
    kind: CommitmentKind.bill.wireValue,
    dueDay: dueDay,
    markedHow: (auto ? CommitmentMarkedHow.auto : CommitmentMarkedHow.manual)
        .wireValue,
    whoPays: whoPays,
    remindDaysBefore: remindDaysBefore,
    createdBy: _userId,
    createdAt: DateTime(2026, 1, 1),
  );
}

LocalSubscription _loan({
  required String id,
  required String name,
  required double amount,
  required int dueDay,
}) {
  return LocalSubscription(
    id: id,
    homeId: _homeId,
    name: name,
    amount: amount,
    currency: 'INR',
    billingCycle: 'monthly',
    nextBillingDate: DateTime(2026, 10, dueDay),
    category: 'EMI',
    isActive: true,
    isPrivate: false,
    kind: CommitmentKind.loan.wireValue,
    loanType: CommitmentLoanType.bank.wireValue,
    dueDay: dueDay,
    totalInstallments: 24,
    paidInstallments: 6,
    firstEmiMonth: '2026-04',
    markedHow: CommitmentMarkedHow.manual.wireValue,
    whoPays: CommitmentWhoPays.both.wireValue,
    createdBy: _userId,
    createdAt: DateTime(2026, 1, 1),
  );
}

LocalCommitmentPayment _paid(String subscriptionId, String dueOn, double amount) {
  return LocalCommitmentPayment(
    id: 'pay_${subscriptionId}_$dueOn',
    subscriptionId: subscriptionId,
    dueOn: dueOn,
    state: CommitmentPaymentState.paid.wireValue,
    paidOn: dueOn,
    amount: amount,
    source: CommitmentPaymentSource.exact.wireValue,
    markedBy: _userId,
    markedAt: DateTime.utc(2026, 10, 22, 4, 0),
  );
}

LocalSubscription get _rent => _bill(
      id: 'b_rent',
      name: 'Rent',
      amount: 85000,
      dueDay: 2,
      remindDaysBefore: 2,
    );
LocalSubscription get _wifi =>
    _bill(id: 'b_wifi', name: 'Wi-Fi', amount: 1200, dueDay: 12);
LocalSubscription get _carInsurance =>
    _bill(id: 'b_car', name: 'Car insurance', amount: 3600, dueDay: 22);

/// Rent and Wi-Fi paid in October; Car insurance is the last bill.
List<LocalSubscription> _threeBills() => <LocalSubscription>[
      _rent.copyWith(nextBillingDate: DateTime(2026, 11, 2)),
      _wifi.copyWith(nextBillingDate: DateTime(2026, 11, 12)),
      _carInsurance,
    ];

List<LocalCommitmentPayment> _paidBeforeLast() => <LocalCommitmentPayment>[
      _paid('b_rent', '2026-10-02', 85000),
      _paid('b_wifi', '2026-10-12', 1200),
    ];

List<LocalCommitmentPayment> _allPaid() => <LocalCommitmentPayment>[
      ..._paidBeforeLast(),
      _paid('b_car', '2026-10-22', 3600),
    ];

const BillPaidMark _lastBillMark = (
  subscriptionId: 'b_car',
  dueOn: '2026-10-22',
);

AllBillsPaidCelebrationData? _compute({
  List<LocalSubscription>? subs,
  List<LocalCommitmentPayment>? payments,
  List<BillPaidMark> marks = const <BillPaidMark>[_lastBillMark],
  bool remindersActive = true,
  bool hasPartner = true,
  DateTime? now,
}) {
  return computeAllBillsPaidCelebrationData(
    subscriptions: subs ?? _threeBills(),
    payments: payments ?? _allPaid(),
    marks: marks,
    now: now ?? _now,
    remindersActive: remindersActive,
    hasPartner: hasPartner,
  );
}

// =============================================================================
// Provider overrides / live database harness
// =============================================================================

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
  @override
  String? build() => _homeId;
}

class _FixedHasPartner extends ActiveHomePartnerNotifier {
  @override
  bool build() => true;
}

class _FixedAuth extends AuthNotifier {
  @override
  AsyncValue<CoveUser?> build() => const AsyncData<CoveUser?>(
        CoveUser(id: _userId, email: 'saba@cove.test', displayName: 'Saba'),
      );
}

class _FixedUserProfile extends UserProfileNotifier {
  @override
  UserProfileState build() => const UserProfileState(displayName: 'Saba', email: 'saba@cove.test');
}

class _FixedPartnerProfile extends PartnerProfileNotifier {
  @override
  PartnerProfileState build() => const PartnerProfileState(
        displayName: 'Ancy',
        userId: 'user_ancy',
      );
}

class _FixedMonthlyBudget extends MonthlyBudgetNotifier {
  @override
  double? build() => 50000;
}

class _NoopExpenseController extends Fake implements ExpenseController {}

class _NoopListController extends Fake implements ListController {
  @override
  Future<void> ensureDefaultLists() async {}
}

class _QuietNotificationSink implements LocalNotificationSink {
  @override
  Future<void> show(RenderedNotification notification) async {}

  @override
  Future<void> schedule(
    RenderedNotification notification, {
    required DateTime scheduledAt,
  }) async {}

  @override
  Future<void> cancel({required int id, String? tag}) async {}

  @override
  Future<void> cancelAll() async {}
}

LocalHome _home() => LocalHome(
      id: _homeId,
      name: 'Home',
      createdBy: _userId,
      createdAt: DateTime(2026, 1, 1),
      currency: 'INR',
      monthlyBudget: 50000,
    );

/// Overrides that feed the three-bill household straight to the providers.
List<Override> _providerOverrides({
  List<LocalSubscription>? subs,
  List<LocalCommitmentPayment>? payments,
  bool hasPartner = true,
}) {
  return <Override>[
    homeClockNowProvider.overrideWithValue(_now),
    homeTimeZoneOffsetProvider.overrideWithValue(null),
    v3ShellProvider.overrideWith(_FixedShellFlag.new),
    activeHomeIdProvider.overrideWith(_FixedHomeId.new),
    activeHomeProvider.overrideWithValue(AsyncData<LocalHome?>(_home())),
    activeHomeHasPartnerProvider.overrideWith(
      hasPartner ? _FixedHasPartner.new : _FixedNoPartner.new,
    ),
    authProvider.overrideWith(_FixedAuth.new),
    userProfileProvider.overrideWith(_FixedUserProfile.new),
    partnerProfileProvider.overrideWith(_FixedPartnerProfile.new),
    monthlyBudgetProvider.overrideWith(_FixedMonthlyBudget.new),
    activeHomeSubscriptionsProvider.overrideWithValue(
      AsyncData<List<LocalSubscription>>(subs ?? _threeBills()),
    ),
    activeHomeCommitmentPaymentsProvider.overrideWithValue(
      AsyncData<List<LocalCommitmentPayment>>(payments ?? _allPaid()),
    ),
    activeHomeExpensesProvider.overrideWithValue(
      const AsyncData<List<LocalExpense>>(<LocalExpense>[]),
    ),
    activeHomeBudgetMonthsProvider.overrideWithValue(
      const AsyncData<List<LocalBudgetMonth>>(<LocalBudgetMonth>[]),
    ),
    activeHomeIncomesProvider.overrideWithValue(
      const AsyncData<List<LocalIncome>>(<LocalIncome>[]),
    ),
    activeHomeIncomeAmountsProvider.overrideWithValue(
      const AsyncData<List<LocalIncomeAmount>>(<LocalIncomeAmount>[]),
    ),
    activeHomeIncomeReceiptsProvider.overrideWithValue(
      const AsyncData<List<LocalIncomeReceipt>>(<LocalIncomeReceipt>[]),
    ),
    activeHomeMoneyDateMarksProvider.overrideWithValue(
      const AsyncData<List<LocalMoneyDateMark>>(<LocalMoneyDateMark>[]),
    ),
    activeHomePayAllocationsProvider.overrideWithValue(
      const AsyncData<List<LocalPayAllocation>>(<LocalPayAllocation>[]),
    ),
    expenseControllerProvider.overrideWithValue(_NoopExpenseController()),
    listControllerProvider.overrideWithValue(_NoopListController()),
  ];
}

class _FixedNoPartner extends ActiveHomePartnerNotifier {
  @override
  bool build() => false;
}

Future<void> _pumpApp(
  WidgetTester tester, {
  required List<Override> overrides,
  required Widget home,
  Size size = const Size(393, 852),
  bool disableAnimations = true,
}) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  await withClock(Clock.fixed(_now), () async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: overrides,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildV3GoldenTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: disableAnimations,
            ),
            child: child ?? const SizedBox.shrink(),
          ),
          home: V3ToastHost(autoDismiss: false, child: home),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}

/// A plain page that gives the test a [BuildContext] and the container.
class _Host extends StatelessWidget {
  const _Host();

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: Text('host page')));
}

String _allText(WidgetTester tester) {
  final buffer = StringBuffer();
  for (final ro in tester.allRenderObjects) {
    if (ro is RenderParagraph) {
      buffer.writeln(ro.text.toPlainText());
    }
  }
  return buffer.toString();
}

/// A seeded in-memory SQLite household (the presenter reads fresh rows from the
/// database, as the loan celebrations do) plus every override the pages need.
class _Live {
  final AppDatabase db;
  final _InMemoryHomeKeyStore keyStore;
  final SodiumCryptoService crypto;
  final NotificationService notifService;

  _Live._(this.db, this.keyStore, this.crypto, this.notifService);

  static Future<_Live> create({
    List<LocalCommitmentPayment>? payments,
    List<LocalSubscription>? subs,
  }) async {
    PendingDeleteService.resetBackgroundIsolateMarkForTest();
    final db = AppDatabase(NativeDatabase.memory());
    final crypto = SodiumCryptoService();
    final keyStore = _InMemoryHomeKeyStore();
    await keyStore.saveKey(_homeId, crypto.generateHomeKey());
    await db.into(db.localHomes).insert(_home());
    for (final s in subs ?? _threeBills()) {
      await db.into(db.localSubscriptions).insert(s);
    }
    for (final p in payments ?? _paidBeforeLast()) {
      await db.into(db.localCommitmentPayments).insert(p);
    }
    final notifService = NotificationService(
      appDatabase: db,
      notificationSink: _QuietNotificationSink(),
      getCurrencySymbol: () => '₹',
    );
    return _Live._(db, keyStore, crypto, notifService);
  }

  List<Override> overrides() => <Override>[
        appDatabaseProvider.overrideWithValue(db),
        homeKeyStoreProvider.overrideWithValue(keyStore),
        sodiumCryptoServiceProvider.overrideWithValue(crypto),
        notificationServiceProvider.overrideWithValue(notifService),
        homeClockNowProvider.overrideWithValue(_now),
        homeTimeZoneOffsetProvider.overrideWithValue(null),
        v3ShellProvider.overrideWith(_FixedShellFlag.new),
        activeHomeIdProvider.overrideWith(_FixedHomeId.new),
        activeHomeHasPartnerProvider.overrideWith(_FixedHasPartner.new),
        authProvider.overrideWith(_FixedAuth.new),
        userProfileProvider.overrideWith(_FixedUserProfile.new),
        partnerProfileProvider.overrideWith(_FixedPartnerProfile.new),
        monthlyBudgetProvider.overrideWith(_FixedMonthlyBudget.new),
        expenseControllerProvider.overrideWithValue(_NoopExpenseController()),
        listControllerProvider.overrideWithValue(_NoopListController()),
      ];

  Future<void> close(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(db.close);
    notifService.dispose();
  }
}

/// Writes the last bill's payment row the way a tick does.
Future<void> _writeLastBillPaid(_Live live) =>
    live.db.into(live.db.localCommitmentPayments).insert(
          _paid('b_car', '2026-10-22', 3600),
        );

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    V3AutoPaymentOpenGate.resetTestState();
    V3CelebrationQueue.resetTestState();
    V3BudgetHeldCelebrationGate.resetTestState();
    V3SeenAllBillsPaidMonthsNotifier.resetTestState();
    V3SeenLoanClosedIdsNotifier.resetTestState();
    V3SeenLoanFreeKeysNotifier.resetTestState();
  });

  // ===========================================================================
  // 1. The rule and the words
  // ===========================================================================
  group('All bills paid: the rule and the words (486:16830)', () {
    test('the last bill marked paid gives the frame words and figures', () {
      final data = _compute()!;
      expect(data.month, '2026-10');
      expect(data.eyebrow, 'ALL PAID · OCTOBER');
      expect(data.title, 'Every bill is paid');
      expect(data.billCount, 3);
      expect(data.totalPaid, 89800);
      expect(
        data.proofLine,
        '3 bills, ₹89,800. Nothing more to pay till Mon 2 Nov.',
      );
      expect(data.cardTitle, 'Next up');
      expect(
        data.cardBody,
        'Rent, ₹85,000, on Mon 2 Nov. Cove reminds you on the 31st.',
      );
      expect(data.buttonLabel, 'See November’s bills');
      expect(data.partnerFootnote, 'Either of you can see it’s done.');
    });

    test('not the last bill: nothing to celebrate', () {
      expect(
        _compute(payments: _paidBeforeLast()),
        isNull,
        reason: 'Car insurance is still to pay',
      );
    });

    test('a loan EMI never triggers it, and neither does an old month', () {
      expect(
        _compute(
          subs: <LocalSubscription>[
            ..._threeBills(),
            _loan(id: 'l_car', name: 'Car loan', amount: 18400, dueDay: 22),
          ],
          payments: <LocalCommitmentPayment>[
            ..._allPaid(),
            _paid('l_car', '2026-10-22', 18400),
          ],
          marks: const <BillPaidMark>[
            (subscriptionId: 'l_car', dueOn: '2026-10-22'),
          ],
        ),
        isNull,
      );
      expect(
        _compute(
          marks: const <BillPaidMark>[
            (subscriptionId: 'b_car', dueOn: '2026-09-22'),
          ],
        ),
        isNull,
        reason: 'a late bill from September is not October finishing',
      );
      expect(_compute(marks: const <BillPaidMark>[]), isNull);
    });

    test('loans are not counted as bills in the month figures', () {
      final data = _compute(
        subs: <LocalSubscription>[
          ..._threeBills(),
          _loan(id: 'l_car', name: 'Car loan', amount: 18400, dueDay: 25),
        ],
      )!;
      expect(data.billCount, 3);
      expect(data.totalPaid, 89800);
    });

    test('reminder sentence only when Cove will really remind', () {
      // Reminders turned off.
      expect(
        _compute(remindersActive: false)!.cardBody,
        'Rent, ₹85,000, on Mon 2 Nov.',
      );
      // An auto bill never gets a reminder.
      final auto = _compute(
        subs: <LocalSubscription>[
          _rent.copyWith(
            nextBillingDate: DateTime(2026, 11, 2),
            markedHow: Value<String?>(CommitmentMarkedHow.auto.wireValue),
          ),
          _wifi.copyWith(nextBillingDate: DateTime(2026, 11, 12)),
          _carInsurance,
        ],
      )!;
      expect(auto.cardBody, 'Rent, ₹85,000, on Mon 2 Nov.');
      // The default is one day before.
      final dayBefore = _compute(
        subs: <LocalSubscription>[
          _rent.copyWith(
            nextBillingDate: DateTime(2026, 11, 2),
            remindDaysBefore: const Value<int?>(null),
          ),
          _wifi.copyWith(nextBillingDate: DateTime(2026, 11, 12)),
          _carInsurance,
        ],
      )!;
      expect(
        dayBefore.cardBody,
        'Rent, ₹85,000, on Mon 2 Nov. Cove reminds you on the 1st.',
      );
    });

    test('no later bill: the proof line stops at the total and no card', () {
      const data = AllBillsPaidCelebrationData(
        month: '2026-10',
        monthName: 'October',
        billCount: 3,
        totalPaid: 89800,
      );
      expect(data.proofLine, '3 bills, ₹89,800.');
      expect(data.cardBody, isNull);
      expect(data.buttonLabel, isNull);
    });

    test('a household without a partner drops the partner line', () {
      final data = _compute(hasPartner: false)!;
      expect(data.partnerFootnote, isNull);
    });

    test('one bill reads in the singular', () {
      final data = _compute(
        subs: <LocalSubscription>[_carInsurance],
        payments: <LocalCommitmentPayment>[_paid('b_car', '2026-10-22', 3600)],
      )!;
      expect(data.proofLine, startsWith('1 bill, ₹3,600.'));
    });
  });

  // ===========================================================================
  // 2. The page
  // ===========================================================================
  group('All bills paid page (486:16830)', () {
    testWidgets('shows the frame words, no artwork, Money selected', (tester) async {
      final data = _compute()!;
      await _pumpApp(
        tester,
        overrides: _providerOverrides(),
        home: V3AllBillsPaidCelebrationPage(data: data),
      );

      final text = _allText(tester);
      expect(text, contains('ALL PAID · OCTOBER'));
      expect(text, contains('Every bill is paid'));
      expect(
        text,
        contains('3 bills, ₹89,800. Nothing more to pay till Mon 2 Nov.'),
      );
      expect(text, contains('Next up'));
      expect(
        text,
        contains('Rent, ₹85,000, on Mon 2 Nov. Cove reminds you on the 31st.'),
      );
      expect(text, contains('See November’s bills'));
      expect(text, contains('Either of you can see it’s done.'));
      // The illustration slot is left out: no images on the page.
      expect(find.byType(Image), findsNothing);
      // Exactly one burnt (primary) button, and Money is the place in the nav.
      expect(find.byKey(V3AllBillsPaidCelebrationPage.seeBillsButtonKey),
          findsOneWidget);
      expect(find.byKey(V3Nav.placeKey(V3NavPlace.money)), findsWidgets);
    });

    testWidgets('leaves out the card without a later bill and the partner line when alone',
        (tester) async {
      const data = AllBillsPaidCelebrationData(
        month: '2026-10',
        monthName: 'October',
        billCount: 3,
        totalPaid: 89800,
        hasPartner: false,
      );
      await _pumpApp(
        tester,
        overrides: _providerOverrides(hasPartner: false),
        home: const V3AllBillsPaidCelebrationPage(data: data),
      );
      expect(find.byKey(V3AllBillsPaidCelebrationPage.nextUpCardKey),
          findsNothing);
      expect(find.byKey(V3AllBillsPaidCelebrationPage.partnerFootnoteKey),
          findsNothing);
      expect(_allText(tester), contains('3 bills, ₹89,800.'));
    });

    testWidgets('"See November’s bills" leads to the Bills page', (tester) async {
      await _pumpApp(
        tester,
        overrides: _providerOverrides(),
        home: const _Host(),
      );
      final context = tester.element(find.byType(_Host));
      unawaited(
        V3AllBillsPaidCelebrationPage.push(context, data: _compute()!),
      );
      await tester.pumpAndSettle();
      expect(find.byType(V3AllBillsPaidCelebrationPage), findsOneWidget);

      await tester.tap(find.byKey(V3AllBillsPaidCelebrationPage.seeBillsButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3AllBillsPaidCelebrationPage), findsNothing);
      expect(find.byType(V3BillsPage), findsOneWidget);
    });

    testWidgets('back leaves the page and marks the month seen', (tester) async {
      await _pumpApp(
        tester,
        overrides: _providerOverrides(),
        home: const _Host(),
      );
      final context = tester.element(find.byType(_Host));
      final container = ProviderScope.containerOf(context);
      unawaited(
        V3AllBillsPaidCelebrationPage.push(context, data: _compute()!),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(V3AllBillsPaidCelebrationPage.backButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(V3AllBillsPaidCelebrationPage), findsNothing);
      expect(container.read(v3SeenAllBillsPaidMonthsProvider), contains('2026-10'));
    });

    testWidgets('text at 200% and bold at 320, 411 and 840 clips nothing', (tester) async {
      for (final width in <double>[320, 411, 840]) {
        await _pumpApp(
          tester,
          overrides: _providerOverrides(),
          size: Size(width, 1400),
          home: MediaQuery(
            data: const MediaQueryData(
              textScaler: TextScaler.linear(2.0),
              boldText: true,
              disableAnimations: true,
            ),
            child: V3AllBillsPaidCelebrationPage(data: _compute()!),
          ),
        );
        expect(tester.takeException(), isNull, reason: '$width');
        final clipped = <String>[
          for (final ro in tester.allRenderObjects)
            if (ro is RenderParagraph && ro.didExceedMaxLines)
              ro.text.toPlainText(),
        ];
        expect(clipped, isEmpty, reason: 'width $width clipped: $clipped');
        final size = tester.getSize(
          find.byKey(V3AllBillsPaidCelebrationPage.seeBillsButtonKey),
        );
        expect(size.height, greaterThanOrEqualTo(36.0));
      }
    });
  });

  // ===========================================================================
  // 3. Once only and one at a time
  // ===========================================================================
  group('All bills paid: once, and one celebration at a time', () {
    testWidgets('shows once and not again', (tester) async {
      final live = await _Live.create();
      try {
        await _pumpApp(tester, overrides: live.overrides(), home: const _Host());
        await _writeLastBillPaid(live);
        final context = tester.element(find.byType(_Host));
        final container = ProviderScope.containerOf(context);

        late Future<bool> first;
        await tester.runAsync(() async {
          first = V3BillsCelebrationPresenter.presentAfterBillsPaid(
            context: context,
            container: container,
            marks: const <BillPaidMark>[_lastBillMark],
          );
          await Future<void>.delayed(const Duration(milliseconds: 300));
        });
        await tester.pumpAndSettle();
        expect(find.byType(V3AllBillsPaidCelebrationPage), findsOneWidget);
        await tester.tap(
          find.byKey(V3AllBillsPaidCelebrationPage.backButtonKey),
        );
        await tester.pumpAndSettle();
        expect(await tester.runAsync(() => first), isTrue);

        // The same month again (undo and mark again, reopen, another bill):
        late bool second;
        await tester.runAsync(() async {
          second = await V3BillsCelebrationPresenter.presentAfterBillsPaid(
            context: context,
            container: container,
            marks: const <BillPaidMark>[_lastBillMark],
          );
        });
        await tester.pumpAndSettle();
        expect(second, isFalse);
        expect(find.byType(V3AllBillsPaidCelebrationPage), findsNothing);
        expect(
          container.read(v3SeenAllBillsPaidMonthsProvider),
          <String>{'2026-10'},
        );
      } finally {
        await live.close(tester);
      }
    });

    testWidgets('nothing when the month still has a bill to pay', (tester) async {
      final live = await _Live.create();
      try {
        await _pumpApp(tester, overrides: live.overrides(), home: const _Host());
        final context = tester.element(find.byType(_Host));
        final container = ProviderScope.containerOf(context);
        late bool shown;
        await tester.runAsync(() async {
          shown = await V3BillsCelebrationPresenter.presentAfterBillsPaid(
            context: context,
            container: container,
            marks: const <BillPaidMark>[
              (subscriptionId: 'b_wifi', dueOn: '2026-10-12'),
            ],
          );
        });
        await tester.pumpAndSettle();
        expect(shown, isFalse, reason: 'Car insurance is still to pay');
        expect(find.byType(V3AllBillsPaidCelebrationPage), findsNothing);
        expect(container.read(v3SeenAllBillsPaidMonthsProvider), isEmpty);
      } finally {
        await live.close(tester);
      }
    });

    testWidgets('queued behind another celebration, then shown when it is done',
        (tester) async {
      final live = await _Live.create();
      try {
        await _pumpApp(tester, overrides: live.overrides(), home: const _Host());
        await _writeLastBillPaid(live);
        final context = tester.element(find.byType(_Host));
        final container = ProviderScope.containerOf(context);

        // Another celebration (a loan one) is on screen: model it as a queued
        // task that is still running.
        final otherDone = Completer<void>();
        final other = V3LoanCelebrationPresenter.enqueue<void>(
          () => otherDone.future,
        );
        expect(V3CelebrationQueue.isPresenting, isTrue);

        late Future<bool> bills;
        await tester.runAsync(() async {
          bills = V3BillsCelebrationPresenter.presentAfterBillsPaid(
            context: context,
            container: container,
            marks: const <BillPaidMark>[_lastBillMark],
          );
          await Future<void>.delayed(const Duration(milliseconds: 300));
        });
        await tester.pumpAndSettle();
        // Not at the same time: the bills page waits its turn.
        expect(find.byType(V3AllBillsPaidCelebrationPage), findsNothing);
        expect(V3CelebrationQueue.pendingCount, 2);

        otherDone.complete();
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 300));
        });
        unawaited(other);
        await tester.pumpAndSettle();
        expect(find.byType(V3AllBillsPaidCelebrationPage), findsOneWidget);
        expect(V3CelebrationQueue.pendingCount, 1);

        await tester.tap(
          find.byKey(V3AllBillsPaidCelebrationPage.backButtonKey),
        );
        await tester.pumpAndSettle();
        expect(await tester.runAsync(() => bills), isTrue);
        expect(V3CelebrationQueue.isPresenting, isFalse);
      } finally {
        await live.close(tester);
      }
    });

    testWidgets('Budget held and All bills paid share one queue, in order',
        (tester) async {
      final order = <String>[];
      final firstGate = Completer<void>();
      unawaited(V3CelebrationQueue.enqueue<void>(() async {
        order.add('budget:start');
        await firstGate.future;
        order.add('budget:end');
      }));
      unawaited(V3CelebrationQueue.enqueue<void>(() async {
        order.add('bills:start');
        order.add('bills:end');
      }));
      await tester.pump();
      expect(order, <String>['budget:start']);
      expect(V3CelebrationQueue.pendingCount, 2);
      firstGate.complete();
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }
      expect(order, <String>[
        'budget:start',
        'budget:end',
        'bills:start',
        'bills:end',
      ]);
      expect(V3CelebrationQueue.isPresenting, isFalse);
    });
  });

  // ===========================================================================
  // 4. Live: the last bill ticked on Home opens the page, once
  // ===========================================================================
  group('All bills paid: live SQLite, marked on Home', () {
    testWidgets('last tick opens the page once, undo and tick again does not',
        (tester) async {
      final live = await _Live.create();
      final db = live.db;
      await loadV3GoldenAssets(tester);
      tester.view
        ..physicalSize = const Size(393, 1400) * 2
        ..devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      try {
        await withClock(Clock.fixed(_now), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: live.overrides(),
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: buildV3GoldenTheme(),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(disableAnimations: true),
                  child: child!,
                ),
                home: V3ToastHost(
                  autoDismiss: false,
                  child: Scaffold(
                    body: Center(
                      child: SizedBox(
                        width: 171,
                        child: Consumer(
                          builder: (context, ref, _) => V3BillsWidget(
                            data: ref.watch(v3BillsWidgetDataProvider),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final container = ProviderScope.containerOf(
            tester.element(find.byType(V3BillsWidget)),
          );
          expect(container.read(v3BillsWidgetDataProvider).state,
              V3BillsState.toPay);
          expect(container.read(v3BillsWidgetDataProvider).leftAmount, 3600);

          await tester.tap(find.byKey(V3BillsWidget.markPaidButtonKey));
          await tester.pumpAndSettle();
          expect(find.byKey(V3DidYouPaySheet.sheetKey), findsOneWidget);
          await tester.tap(find.byKey(V3DidYouPaySheet.yesButtonKey));
          await tester.pumpAndSettle();

          // The month's last bill: the silent page opens by itself.
          expect(find.byType(V3AllBillsPaidCelebrationPage), findsOneWidget);
          expect(find.text('Every bill is paid', findRichText: true),
              findsOneWidget);
          expect(
            find.text(
              '3 bills, ₹89,800. Nothing more to pay till Mon 2 Nov.',
              findRichText: true,
            ),
            findsOneWidget,
          );
          expect(
            await db.getCommitmentPaymentByDueOn('b_car', '2026-10-22'),
            isNotNull,
          );

          await tester.tap(
            find.byKey(V3AllBillsPaidCelebrationPage.backButtonKey),
          );
          await tester.pumpAndSettle();
          expect(find.byType(V3AllBillsPaidCelebrationPage), findsNothing);
          // Home's widget reads the same records: all paid now.
          expect(
            container.read(v3BillsWidgetDataProvider).state,
            V3BillsState.allPaid,
          );

          // Undo, tick again: the page is not shown a second time.
          await tester.tap(find.text('Undo'));
          await tester.pumpAndSettle();
          expect(container.read(v3BillsWidgetDataProvider).state,
              V3BillsState.toPay);
          await tester.tap(find.byKey(V3BillsWidget.markPaidButtonKey));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(V3DidYouPaySheet.yesButtonKey));
          await tester.pumpAndSettle();
          expect(find.byType(V3AllBillsPaidCelebrationPage), findsNothing);
          expect(
            container.read(v3BillsWidgetDataProvider).state,
            V3BillsState.allPaid,
          );
        });
      } finally {
        await live.close(tester);
      }
    });
  });

  // ===========================================================================
  // 5. Home's Bills widget: every variant, from the v17 data
  // ===========================================================================
  group('Home Bills widget states come from the v17 data', () {
    V3BillsWidgetData homeBills(V3CommitmentFixture f) {
      final container = ProviderContainer(
        overrides: f.providerOverrides(),
      );
      addTearDown(container.dispose);
      return withClock(
        Clock.fixed(f.now),
        () => container.read(v3BillsWidgetDataProvider),
      );
    }

    test('to pay (Wed 21 Oct): 21 of 22 paid, Car insurance next', () {
      final data = homeBills(V3CommitmentFixtures.today());
      expect(data.state, V3BillsState.toPay);
      expect(data.leftAmount, 3600);
      expect(data.totalMonthAmount, 145907);
      expect(data.nextCommitment?.name, 'Car insurance');
      expect(data.dueDate, DateTime(2026, 10, 22));
    });

    test('all paid (Fri 23 Oct): "Nothing due till 2 Nov"', () {
      final data = homeBills(V3CommitmentFixtures.allBillsPaid());
      expect(data.state, V3BillsState.allPaid);
      expect(data.totalMonthAmount, 145907);
      expect(data.dueDate, DateTime(2026, 11, 2));
    });

    test('upcoming (Fri 30 Oct, four days before the month ends)', () {
      final data = homeBills(V3CommitmentFixtures.overBudget());
      expect(data.state, V3BillsState.upcoming);
      expect(data.totalMonthAmount, 145907);
      expect(data.upcomingBillCount, 22);
      expect(data.firstUpcomingBillName, isNotEmpty);
      expect(data.dueDate, DateTime(2026, 11, 2));
    });

    test('to pay again on the 1st: all of November is left', () {
      final data = homeBills(V3CommitmentFixtures.monthEnd());
      expect(data.state, V3BillsState.toPay);
      expect(data.monthName, 'November');
      expect(data.leftAmount, data.totalMonthAmount);
      expect(data.dueDate, DateTime(2026, 11, 2));
    });

    test('none: no bills at all', () {
      expect(
        homeBills(V3CommitmentFixtures.noBills()).state,
        V3BillsState.empty,
      );
      expect(
        homeBills(V3CommitmentFixtures.dayOne()).state,
        V3BillsState.empty,
      );
    });

    testWidgets('each variant paints the words from its frame (486:11196)',
        (tester) async {
      Future<String> textFor(V3BillsWidgetData data) async {
        await _pumpApp(
          tester,
          overrides: _providerOverrides(),
          home: Scaffold(
            body: Center(
              child: SizedBox(width: 171, child: V3BillsWidget(data: data)),
            ),
          ),
        );
        return _allText(tester);
      }

      final toPay = await textFor(
        V3BillsWidgetData(
          state: V3BillsState.toPay,
          leftAmount: 3600,
          totalMonthAmount: 145907,
          monthName: 'October',
          nextCommitment: _carInsurance,
          dueDate: DateTime(2026, 10, 22),
        ),
      );
      expect(toPay, contains('Bills'));
      expect(toPay, contains('₹3.6K left'));
      expect(toPay, contains('of ₹1.46L'));
      expect(toPay, contains('22'));
      expect(toPay, contains('CAR INSURANCE'));

      final paid = await textFor(
        V3BillsWidgetData(
          state: V3BillsState.paid,
          totalMonthAmount: 145907,
          monthName: 'October',
          nextCommitment: _carInsurance,
          dueDate: DateTime(2026, 10, 22),
        ),
      );
      expect(paid, contains('All ₹1.46L paid'));
      expect(paid, contains('CAR INSURANCE'));

      final allPaid = await textFor(
        V3BillsWidgetData(
          state: V3BillsState.allPaid,
          totalMonthAmount: 145907,
          monthName: 'October',
          dueDate: DateTime(2026, 11, 2),
        ),
      );
      expect(allPaid, contains('₹1.46L paid for October'));
      expect(allPaid, contains('All paid!'));
      expect(allPaid, contains('Nothing due till 2 Nov'));

      final upcoming = await textFor(
        V3BillsWidgetData(
          state: V3BillsState.upcoming,
          totalMonthAmount: 145907,
          monthName: 'November',
          dueDate: DateTime(2026, 11, 2),
          upcomingBillCount: 22,
          firstUpcomingBillName: 'Rent',
        ),
      );
      expect(upcoming, contains('Upcoming bills'));
      expect(upcoming, contains('1.46L'));
      expect(upcoming, contains('22 BILLS · RENT FIRST'));

      final none = await textFor(V3BillsWidgetData.empty(monthName: 'October'));
      expect(none, contains('Bills'));
      expect(none, contains('Add your bills'));
    });
  });

  // ===========================================================================
  // 6. The removed v2 reads
  // ===========================================================================
  group('No v2-only read or v2 subscription screen import is left in lib/v3', () {
    final v3Files = Directory('lib/v3')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList(growable: false);

    test('the v3 code does not import any v2 subscription screen or sheet', () {
      final v2UiFiles = Directory('lib/features/subscriptions')
          .listSync()
          .whereType<File>()
          .map((f) => f.uri.pathSegments.last)
          .where((n) => n.endsWith('_screen.dart') || n.endsWith('_sheet.dart'))
          .toSet();
      expect(v2UiFiles, isNotEmpty);
      expect(v2UiFiles, contains('subscriptions_screen.dart'));
      expect(v2UiFiles, contains('emi_tracker_screen.dart'));

      final offenders = <String>[];
      for (final file in v3Files) {
        final source = file.readAsStringSync();
        for (final v2 in v2UiFiles) {
          if (RegExp("import\\s+'[^']*features/subscriptions/$v2'")
              .hasMatch(source)) {
            offenders.add('${file.path} imports $v2');
          }
        }
      }
      expect(offenders, isEmpty);
    });

    test('the v3 code never builds a v2 subscription screen', () {
      final offenders = <String>[];
      for (final file in v3Files) {
        final source = file.readAsStringSync();
        for (final name in const <String>[
          'SubscriptionsScreen(',
          'EmiTrackerScreen(',
          'CommitmentsHelicopterScreen(',
        ]) {
          if (source.contains(name)) offenders.add('${file.path} builds $name');
        }
      }
      expect(offenders, isEmpty);
    });

    test('the v2 bills and loans readers are gone', () {
      final offenders = <String>[];
      for (final file in v3Files) {
        final source = file.readAsStringSync();
        for (final name in const <String>[
          'computeV3BillsWidgetData',
          'computeV3LoanFreeWidgetData',
          'computeV3ActiveLoansSummary',
          'LocalSubscriptionsBillsSource',
          'LocalSubscriptionsLoansSource',
          'isV3ActiveBillSubscription',
        ]) {
          if (source.contains(name)) offenders.add('${file.path} uses $name');
        }
      }
      expect(offenders, isEmpty);
    });

    test('Home and Money never choose a bills or loans source by the flag', () {
      final offenders = <String>[];
      for (final path in const <String>[
        'lib/v3/home/home_headline.dart',
        'lib/v3/home/v3_home_data.dart',
        'lib/v3/home/widgets/bills_widget.dart',
        'lib/v3/home/widgets/loan_free_widget.dart',
        'lib/v3/home/widgets/missed_payment_card.dart',
        'lib/v3/money/money_providers.dart',
        'lib/v3/money/v3_money_page.dart',
      ]) {
        if (File(path).readAsStringSync().contains('v3ShellProvider')) {
          offenders.add(path);
        }
      }
      expect(offenders, isEmpty);
    });
  });

  // ===========================================================================
  // 7. Money wiring with the flag off
  // ===========================================================================
  group('Money opens the v3 pages and sheets whatever the flag says', () {
    testWidgets('Bills left and Loan-free in open the v3 pages', (tester) async {
      final fixture = V3CommitmentFixtures.today();
      for (final flag in <bool>[true, false]) {
        await _pumpApp(
          tester,
          overrides: fixture.providerOverrides(v3ShellEnabled: flag),
          size: const Size(393, 2400),
          home: const V3MoneyPage(),
        );
        await tester.scrollUntilVisible(
          find.byKey(V3MoneyPage.billsLeftCardKey),
          180,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.byKey(V3MoneyPage.billsLeftCardKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3BillsPage), findsOneWidget, reason: 'flag $flag');
        Navigator.of(tester.element(find.byType(V3BillsPage))).pop();
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(V3MoneyPage.loanFreeCardKey));
        await tester.pumpAndSettle();
        expect(find.byType(V3LoansPage), findsOneWidget, reason: 'flag $flag');
      }
    });

    testWidgets('month-end Money shows the November bills and the loans', (tester) async {
      final fixture = V3CommitmentFixtures.monthEnd();
      await _pumpApp(
        tester,
        overrides: fixture.providerOverrides(),
        size: const Size(393, 2400),
        home: const V3MoneyPage(),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(V3MoneyPage)),
      );
      final bills = container.read(v3CurrentMonthBillsProvider);
      final loans = container.read(v3CurrentMonthLoansProvider);
      expect(bills.month, '2026-11');
      expect(bills.left, bills.total);
      expect(bills.total, closeTo(145907, 0.01));
      expect(loans.emisPerMonth, closeTo(139310, 0.01));
      expect(find.byKey(V3MoneyPage.billsLeftCardKey), findsOneWidget);
      expect(find.byKey(V3MoneyPage.loanFreeCardKey), findsOneWidget);
    });
  });

  // ===========================================================================
  // 8. Numbers agree
  // ===========================================================================
  group('Numbers agree across Home, Money, Bills, Loans, All loans, Income and the report', () {
    testWidgets('one fixture, every shared number compared', (tester) async {
      final fixture = V3CommitmentFixtures.today();
      await _pumpApp(
        tester,
        overrides: fixture.providerOverrides(),
        size: const Size(393, 2400),
        home: const _Host(),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(_Host)),
      );
      final month = fixture.activeMonth;

      // The numbers each screen reads.
      final homeBills = container.read(v3BillsWidgetDataProvider);
      final homeLoanFree = container.read(v3LoanFreeWidgetDataProvider)!;
      final moneyBills = container.read(v3CurrentMonthBillsProvider);
      final moneyLoans = container.read(v3CurrentMonthLoansProvider);
      final billsPage = container.read(v3CurrentBillsPageOverviewProvider);
      final loansOverview = container.read(v3LoansOverviewProvider);
      final split = container.read(v3CurrentMonthOverviewSplitProvider);
      final payPlan = container.read(v3PayPlanForMonthProvider(month));
      final report = container.read(v3ReportForMonthProvider(month));

      // Bills a month.
      expect(moneyBills.total, closeTo(billsPage.totalThisMonth, 0.01));
      expect(homeBills.totalMonthAmount, closeTo(billsPage.totalThisMonth, 0.01));
      expect(split.bills, closeTo(moneyBills.total, 0.01));
      expect(payPlan.bills, closeTo(moneyBills.total, 0.01));
      expect(
        report.incomeAndExpenses.bills,
        closeTo(moneyBills.total, 0.01),
      );

      // Bills left.
      expect(homeBills.leftAmount, closeTo(billsPage.leftThisMonth, 0.01));
      expect(moneyBills.left, closeTo(billsPage.leftThisMonth, 0.01));
      expect(billsPage.leftThisMonth, 3600);

      // Loans a month.
      expect(moneyLoans.emisPerMonth, closeTo(loansOverview.monthlyEmis, 0.01));
      expect(split.loans, closeTo(loansOverview.monthlyEmis, 0.01));
      expect(payPlan.loans, closeTo(loansOverview.monthlyEmis, 0.01));
      expect(
        report.incomeAndExpenses.loans,
        closeTo(loansOverview.monthlyEmis, 0.01),
      );

      // EMIs left and the loan-free month.
      expect(moneyLoans.emisLeft, loansOverview.maxEmisLeft);
      expect(moneyLoans.activeLoanCount, loansOverview.activeLoanCount);
      expect(
        homeLoanFree.remainingAmount,
        closeTo(loansOverview.leftToPay, 0.01),
      );
      final loanFree = loansOverview.loanFreeMonth!;
      expect(moneyLoans.loanFreeDate, isNotNull);
      expect(
        '${moneyLoans.loanFreeDate!.year}-'
        '${moneyLoans.loanFreeDate!.month.toString().padLeft(2, '0')}',
        loanFree,
      );
      expect(
        '${homeLoanFree.lastInstalmentMonth.year}-'
        '${homeLoanFree.lastInstalmentMonth.month.toString().padLeft(2, '0')}',
        loanFree,
      );

      // Share of pay: Loans page, Money split and the Income pay plan.
      if (loansOverview.shareOfPay.isKnown) {
        expect(payPlan.loansSharePercent, isNonNegative);
      }
      expect(split.loansSharePercent, isNonNegative);
      expect(
        split.billsSharePercent + split.loansSharePercent + split.otherSharePercent,
        100,
        reason: 'largest-remainder shares add to 100',
      );

      // What the pages paint matches the same figures.
      await _pumpApp(
        tester,
        overrides: fixture.providerOverrides(),
        size: const Size(393, 3000),
        home: const V3BillsPage(),
      );
      final billsHero =
          tester.widget<CoveAmount>(find.byKey(V3BillsPage.heroAmountKey));
      expect(billsHero.amount, closeTo(moneyBills.left, 0.01));

      await _pumpApp(
        tester,
        overrides: fixture.providerOverrides(),
        size: const Size(393, 5200),
        home: const V3AllLoansPage(isDebugBuildOverride: false),
      );
      final allLoansHero =
          tester.widget<CoveAmount>(find.byKey(V3AllLoansPage.heroAmountKey));
      expect(allLoansHero.amount, closeTo(moneyLoans.emisPerMonth, 0.01));
    });
  });
}
