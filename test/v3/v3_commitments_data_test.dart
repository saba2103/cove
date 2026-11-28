import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/subscriptions/subscription_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../drift/generated/schema.dart';
import '../drift/generated/schema_v16.dart' as v16;

class _TestAuthNotifier extends AuthNotifier {
  final CoveUser? _user;
  _TestAuthNotifier(this._user);

  @override
  AsyncValue<CoveUser?> build() => AsyncValue.data(_user);
}

class _TestActiveHomeNotifier extends ActiveHomeNotifier {
  final String? _homeId;
  _TestActiveHomeNotifier(this._homeId);

  @override
  String? build() => _homeId;
}

Future<void> _seedHome(
  AppDatabase db, {
  String homeId = 'home_1',
  String createdBy = 'user_saba',
}) async {
  await db.into(db.localHomes).insertOnConflictUpdate(
        LocalHomesCompanion.insert(
          id: homeId,
          name: 'Our Cove',
          currency: const Value('INR'),
          monthlyBudget: const Value(50000.0),
          createdAt: DateTime.utc(2026, 1, 1),
          createdBy: createdBy,
        ),
      );
}

ProviderContainer _buildContainer({
  required AppDatabase db,
  required HomeKeyStore keyStore,
  required SodiumCryptoService crypto,
  String homeId = 'home_1',
  String userId = 'user_saba',
  String userName = 'Saba',
}) {
  final eventStore = EventStoreImpl(db: db, cryptoService: crypto);
  final stateStore = LocalStateStoreImpl(db);
  final engine = SyncEngineImpl(
    eventStore: eventStore,
    localStateStore: stateStore,
    encryptionService: crypto,
    keyStore: keyStore,
    getCurrentUserId: () => userId,
    getActiveHomeId: () => homeId,
  );

  return ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      homeKeyStoreProvider.overrideWithValue(keyStore),
      sodiumCryptoServiceProvider.overrideWithValue(crypto),
      eventStoreProvider.overrideWithValue(eventStore),
      localStateStoreProvider.overrideWithValue(stateStore),
      syncEngineProvider.overrideWithValue(engine),
      activeHomeIdProvider.overrideWith(() => _TestActiveHomeNotifier(homeId)),
      authProvider.overrideWith(
        () => _TestAuthNotifier(
          CoveUser(
            id: userId,
            email: '$userId@cove.app',
            displayName: userName,
          ),
        ),
      ),
    ],
  );
}

/// Builds the 44-row household fixture required by `V3.4a` item 7:
/// 22 bills (17 `'bill'`, 5 `'subscription'`), 19 loans (16 yours, 3 Ancy's),
/// and 3 savings commitments.
List<LegacySubscriptionBackfillInput> _build44RowHouseholdLegacyInputs() {
  final createdAt = DateTime.utc(2026, 1, 1);
  const bills = <(String, String, double, int, String)>[
    ('u1', 'Rent', 85000, 2, 'Rent'),
    ('u2', 'Car parking', 2500, 2, 'Car'),
    ('u3', "Lyla & Cabo's food", 6800, 4, 'Pets'),
    ('u4', 'Home Wi-Fi', 1178, 5, 'Internet'),
    ('u5', 'Dog walker', 4000, 6, 'Pets'),
    ('u6', 'Milk', 2700, 6, 'Home'),
    ('u7', 'Newspaper', 450, 6, 'Home'),
    ('u8', 'House help', 9000, 7, 'Home'),
    ('u9', 'Cook', 7500, 7, 'Home'),
    ('u10', 'Mobile plans', 1198, 9, 'Phone'),
    ('u11', 'Cult gym', 2999, 9, 'Fitness'),
    ('u12', 'Water cans', 600, 10, 'Home'),
    ('u13', 'Netflix', 649, 11, 'Streaming'),
    ('u14', 'Car wash', 900, 12, 'Car'),
    ('u15', 'iCloud', 219, 13, 'Cloud'),
    ('u16', 'Electricity', 5736, 14, 'Home'),
    ('u17', 'Piped gas', 900, 14, 'Home'),
    ('u18', 'Spotify', 179, 16, 'Music'),
    ('u19', 'YouTube Premium', 299, 19, 'Streaming'),
    ('u20', 'Laundry', 1500, 20, 'Home'),
    ('u21', 'Pet daycare', 8000, 20, 'Pets'),
    ('u22', 'Car insurance', 3600, 22, 'Insurance'),
  ];

  const emis = <(String, String, double, String, int, int, int, bool)>[
    ('e1', 'Wedding loan', 25201, 'Cred', 34, 48, 25, true),
    ('e2', 'Moneyview', 13141, 'Moneyview app', 5, 18, 3, true),
    ('e3', 'Personal loan', 12350, 'HDFC', 14, 36, 1, true),
    ('e4', 'Gold loan', 12019, 'HDFC', 15, 24, 7, true),
    ('e5', 'Renovation loan', 12000, 'Bajaj Finance', 22, 36, 2, true),
    ('e6', 'Bike loan', 6870, 'Hero FinCorp', 11, 24, 10, true),
    ('e7', 'iPhone EMI', 5000, 'Amex card', 15, 24, 18, true),
    ('e8', 'Fridge EMI', 4999, 'HDFC card', 6, 12, 12, true),
    ('e9', 'Sofa EMI', 4000, 'Pepperfry', 22, 24, 20, true),
    ('e10', 'AC instalment', 3974, 'Bajaj Finserv', 3, 12, 22, true),
    ('e11', 'TV EMI', 3749, 'HDFC card', 6, 12, 12, true),
    ('e12', 'Camera EMI', 3000, 'SBI card', 11, 12, 15, true),
    ('e13', 'Watch EMI', 3000, 'Amex card', 15, 18, 18, true),
    ('e14', 'Mattress EMI', 2250, 'Amazon Pay Later', 6, 9, 15, true),
    ('e15', 'Merchant loan', 1300, 'Paytm', 4, 24, 22, true),
    ('e16', 'Earbuds EMI', 1247, 'SBI card', 6, 9, 15, true),
    ('e17', 'Education loan', 16511, 'SBI', 20, 60, 7, false),
    ('e18', 'Laptop EMI', 6200, 'ICICI card', 5, 12, 8, false),
    ('e19', 'Phone EMI', 2499, 'HDFC card', 8, 12, 5, false),
  ];

  const savings = <(String, String, double, int, String)>[
    ('s1', 'Emergency SIP', 25000, 5, 'SIP'),
    ('s2', 'Nifty 50 Mutual Fund', 15000, 10, 'Mutual_Funds'),
    ('s3', 'Gold SIP', 5000, 15, 'Savings'),
  ];

  return <LegacySubscriptionBackfillInput>[
    for (final (id, name, amt, dueDay, cat) in bills)
      LegacySubscriptionBackfillInput(
        id: id,
        homeId: 'home_1',
        name: name,
        amount: amt,
        billingCycle: 'monthly',
        nextBillingDate: dueDay <= 21
            ? DateTime(2026, 11, dueDay)
            : DateTime(2026, 10, dueDay),
        category: cat,
        isActive: true,
        isPrivate: false,
        createdBy: 'user_saba',
        createdAt: createdAt,
        paidBy: 'user_saba',
        homeCreatorId: 'user_saba',
      ),
    for (final (id, name, amt, lender, left, total, dueDay, byViewer) in emis)
      LegacySubscriptionBackfillInput(
        id: id,
        homeId: 'home_1',
        name: name,
        amount: amt,
        billingCycle: 'monthly',
        nextBillingDate: id == 'e1'
            ? DateTime(2026, 10, dueDay)
            : DateTime(2026, 11, dueDay),
        category: 'EMI',
        isActive: true,
        isPrivate: false,
        createdBy: 'user_saba',
        createdAt: createdAt,
        paidBy: byViewer ? 'user_saba' : 'user_ancy',
        financedThrough: lender,
        totalInstallments: total,
        paidInstallments: total - left,
        homeCreatorId: 'user_saba',
      ),
    for (final (id, name, amt, dueDay, cat) in savings)
      LegacySubscriptionBackfillInput(
        id: id,
        homeId: 'home_1',
        name: name,
        amount: amt,
        billingCycle: 'monthly',
        nextBillingDate: DateTime(2026, 11, dueDay),
        category: cat,
        isActive: true,
        isPrivate: false,
        createdBy: 'user_saba',
        createdAt: createdAt,
        paidBy: 'user_saba',
        homeCreatorId: 'user_saba',
      ),
  ];
}

/// Simulates a schema-v16 `LocalStateStore` receiving inbound relay events from
/// a schema-v17 partner phone (projects only legacy v2 `LocalSubscriptions`
/// columns and ignores unknown `commitment_payment_*` events via `default:`).
Future<void> _applyEventAsSimulatedV16Store({
  required v16.DatabaseAtV16 db16,
  required String eventId,
  required String homeId,
  required String eventType,
  required Map<String, dynamic> payload,
  required DateTime timestamp,
}) async {
  final applied = await (db16.select(db16.localAppliedEvents)
        ..where((t) => t.id.equals(eventId)))
      .getSingleOrNull();
  if (applied != null) return;

  final tombstones = await db16.select(db16.localDeletedTombstones).get();
  final tombstonedIds = tombstones.map((t) => t.id).toSet();

  switch (eventType) {
    case 'subscription_added':
    case 'subscription_updated':
      final subId = payload['id'] as String?;
      if (subId == null || tombstonedIds.contains(subId)) break;
      final nextDate = DateTime.tryParse(
            payload['next_billing_date']?.toString() ?? '',
          ) ??
          timestamp;
      final endDateStr = payload['end_date']?.toString();
      final endDate = endDateStr != null ? DateTime.tryParse(endDateStr) : null;
      await db16.into(db16.localSubscriptions).insertOnConflictUpdate(
            v16.LocalSubscriptionsCompanion.insert(
              id: subId,
              homeId: homeId,
              name: (payload['name'] as String?) ?? 'Subscription',
              amount: (payload['amount'] as num?)?.toDouble() ?? 0.0,
              currency: Value((payload['currency'] as String?) ?? 'INR'),
              billingCycle:
                  Value((payload['billing_cycle'] as String?) ?? 'monthly'),
              nextBillingDate: nextDate.millisecondsSinceEpoch ~/ 1000,
              category: Value(payload['category'] as String?),
              isActive: Value((payload['is_active'] as bool? ?? true) ? 1 : 0),
              isPrivate: const Value(0),
              createdBy: Value(payload['created_by'] as String?),
              createdAt: timestamp.millisecondsSinceEpoch ~/ 1000,
              endDate: Value(
                endDate == null
                    ? null
                    : endDate.millisecondsSinceEpoch ~/ 1000,
              ),
              paidBy: Value(payload['paid_by'] as String?),
              financedThrough: Value(payload['financed_through'] as String?),
              totalInstallments: Value(payload['total_installments'] as int?),
              paidInstallments: Value(payload['paid_installments'] as int?),
            ),
          );
      break;
    case 'subscription_deleted':
      final subId = payload['id'] as String?;
      if (subId != null) {
        await db16.into(db16.localDeletedTombstones).insertOnConflictUpdate(
              v16.LocalDeletedTombstonesCompanion.insert(
                id: subId,
                entityType: 'subscription',
                deletedAt: timestamp.millisecondsSinceEpoch ~/ 1000,
              ),
            );
        await (db16.delete(db16.localSubscriptions)
              ..where((t) => t.id.equals(subId)))
            .go();
      }
      break;
    default:
      // v16 ignores commitment_payment_updated / commitment_payment_deleted!
      break;
  }

  await db16.into(db16.localAppliedEvents).insertOnConflictUpdate(
        v16.LocalAppliedEventsCompanion.insert(
          id: eventId,
          appliedAt: timestamp.millisecondsSinceEpoch ~/ 1000,
        ),
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  // ===========================================================================
  // 1. Back-fill & Audit on the 22-bill + 19-loan + 3-savings Household Fixture
  // ===========================================================================
  group('V3.4a Back-fill & Audit (22 bills, 19 loans, 3 savings)', () {
    test(
        'auditLegacyCommitmentBackfill reports exact counts per kind, per loanType, per payer, 198 inferred payments, and every guessed row',
        () {
      final report = auditLegacyCommitmentBackfill(
        _build44RowHouseholdLegacyInputs(),
      );

      expect(report.totalRows, 44);
      expect(report.savingsLeftAloneCount, 3);
      expect(report.billCount, 17);
      expect(report.subscriptionCount, 5);
      expect(report.loanCount, 19);
      expect(report.bankLoanCount, 7);
      expect(report.cardEmiCount, 8);
      expect(report.merchantEmiCount, 4);
      expect(
        report.plans
            .where((p) =>
                p.kind == CommitmentKind.loan &&
                p.whoPays == CommitmentWhoPays.you)
            .length,
        16,
      );
      expect(
        report.plans
            .where((p) =>
                p.kind == CommitmentKind.loan &&
                p.whoPays == CommitmentWhoPays.ancy)
            .length,
        3,
      );
      expect(report.inferredPaymentCount, 198);

      // Guessed rows on the 44-row household fixture:
      // - 3 'Pets' bills ('u3', 'u5', 'u21') whose category falls outside the
      //   6 canonical bill & 6 canonical subscription categories -> defaulted to 'bill'.
      // - 4 NBFC / fintech lenders ('e1' Cred, 'e2' Moneyview app,
      //   'e5' Bajaj Finance, 'e6' Hero FinCorp) that name neither a card nor a
      //   retail merchant nor an explicit bank -> defaulted loanType to 'bank'.
      expect(
        report.guessedRows.map((g) => g.id).toList(),
        <String>['u3', 'u5', 'u21', 'e1', 'e2', 'e5', 'e6'],
      );
      expect(
        report.guessedRows.map((g) => g.name).toList(),
        <String>[
          "Lyla & Cabo's food",
          'Dog walker',
          'Pet daycare',
          'Wedding loan',
          'Moneyview',
          'Renovation loan',
          'Bike loan',
        ],
      );
      expect(
        report.guessedRows
            .where((g) => g.id.startsWith('u'))
            .every((g) => g.kind == CommitmentKind.bill),
        isTrue,
      );
      expect(
        report.guessedRows
            .where((g) => g.id.startsWith('e'))
            .every((g) => g.loanType == CommitmentLoanType.bank),
        isTrue,
      );
    });

    test(
        'classifyLegacySubscriptionForV17 guesses bank when a loan has no lender or an ambiguous lender and records guessReasons',
        () {
      final noLenderLoan = classifyLegacySubscriptionForV17(
        LegacySubscriptionBackfillInput(
          id: 'loan_unknown_1',
          homeId: 'home_1',
          name: 'Appliance Loan',
          amount: 4500,
          billingCycle: 'monthly',
          nextBillingDate: DateTime(2026, 11, 10),
          category: 'Appliances',
          isActive: true,
          isPrivate: false,
          createdBy: 'user_saba',
          createdAt: DateTime.utc(2026, 1, 1),
          paidBy: 'split',
          totalInstallments: 12,
          paidInstallments: 3,
          homeCreatorId: 'user_saba',
        ),
      );

      expect(noLenderLoan.kind, CommitmentKind.loan);
      expect(noLenderLoan.loanType, CommitmentLoanType.bank);
      expect(noLenderLoan.whoPays, CommitmentWhoPays.both);
      expect(noLenderLoan.markedHow, CommitmentMarkedHow.manual);
      expect(noLenderLoan.firstEmiMonth, '2026-08');
      expect(noLenderLoan.hadToGuess, isTrue);
      expect(
        noLenderLoan.guessReasons.join(' '),
        contains('financedThrough is empty; defaulted loanType to bank'),
      );
    });
  });

  // ===========================================================================
  // 2. Pure Reading Rules
  // ===========================================================================
  group('V3.4a Pure Reading Rules', () {
    LocalSubscription makeSub({
      String id = 'sub_1',
      String name = 'Electricity',
      double amount = 5736,
      String billingCycle = 'monthly',
      DateTime? nextBillingDate,
      String? category = 'Home',
      bool isActive = true,
      String? kind = 'bill',
      String? loanType,
      int? dueDay = 14,
      String? markedHow = 'manual',
      String? whoPays = 'you',
      int? totalInstallments,
      int? paidInstallments,
      String? firstEmiMonth,
      DateTime? closedAt,
      String? closedHow,
    }) {
      return LocalSubscription(
        id: id,
        homeId: 'home_1',
        name: name,
        amount: amount,
        currency: 'INR',
        billingCycle: billingCycle,
        nextBillingDate: nextBillingDate ?? DateTime(2026, 10, dueDay ?? 14),
        category: category,
        isActive: isActive,
        isPrivate: false,
        createdBy: 'user_saba',
        createdAt: DateTime.utc(2026, 1, 1),
        paidBy: whoPays == 'ancy'
            ? 'user_ancy'
            : (whoPays == 'both' ? 'split' : 'user_saba'),
        totalInstallments: totalInstallments,
        paidInstallments: paidInstallments,
        kind: kind,
        loanType: loanType,
        dueDay: dueDay,
        markedHow: markedHow,
        whoPays: whoPays,
        firstEmiMonth: firstEmiMonth,
        closedAt: closedAt,
        closedHow: closedHow,
      );
    }

    test(
        'due date of a bill or EMI for a month clamps day 31 in Feb (28 non-leap, 29 leap), 30-day months, and supports "last day"',
        () {
      final day31Bill = makeSub(id: 'b31', dueDay: 31);

      expect(
        resolveSubscriptionDueDateKeyForMonth(
          subscription: day31Bill,
          month: '2026-02',
        ),
        '2026-02-28',
      );
      expect(
        resolveSubscriptionDueDateKeyForMonth(
          subscription: day31Bill,
          month: '2028-02', // leap year
        ),
        '2028-02-29',
      );
      expect(
        resolveSubscriptionDueDateKeyForMonth(
          subscription: day31Bill,
          month: '2026-04',
        ),
        '2026-04-30',
      );
      expect(
        resolveSubscriptionDueDateKeyForMonth(
          subscription: day31Bill,
          month: '2026-10',
        ),
        '2026-10-31',
      );

      // Explicit "last day" flag even when dueDay was originally 28:
      final explicitLastDay = makeSub(id: 'b_last', dueDay: 28);
      expect(
        resolveSubscriptionDueDateKeyForMonth(
          subscription: explicitLastDay,
          month: '2026-02',
          lastDay: true,
        ),
        '2026-02-28',
      );
      expect(
        resolveSubscriptionDueDateKeyForMonth(
          subscription: explicitLastDay,
          month: '2028-02',
          lastDay: true,
        ),
        '2028-02-29',
      );
      expect(
        resolveSubscriptionDueDateKeyForMonth(
          subscription: explicitLastDay,
          month: '2026-06',
          lastDay: true,
        ),
        '2026-06-30',
      );
      expect(
        resolveSubscriptionDueDateForMonth(
          subscription: explicitLastDay,
          month: '2026-10',
          lastDay: true,
        ),
        DateTime(2026, 10, 31),
      );

      // Loan outside [firstEmiMonth .. endMonth] returns null:
      final loan = makeSub(
        id: 'l1',
        kind: 'loan',
        loanType: 'bank',
        dueDay: 25,
        firstEmiMonth: '2025-08',
        totalInstallments: 48,
        paidInstallments: 14,
      );
      expect(
        resolveSubscriptionDueDateKeyForMonth(
          subscription: loan,
          month: '2025-07',
        ),
        isNull,
      );
      expect(
        resolveSubscriptionDueDateKeyForMonth(
          subscription: loan,
          month: '2029-07',
        ),
        '2029-07-25',
      );
      expect(
        resolveSubscriptionDueDateKeyForMonth(
          subscription: loan,
          month: '2029-08',
        ),
        isNull,
      );

      // Savings commitment returns null:
      final savings = makeSub(
        id: 'sav_1',
        name: 'Emergency SIP',
        category: 'SIP',
        kind: null,
      );
      expect(
        resolveSubscriptionDueDateKeyForMonth(
          subscription: savings,
          month: '2026-10',
        ),
        isNull,
      );
    });

    test(
        'yearly bill ready-by month resolves 1..12 and short label ("Mar"), and returns null for monthly bills, loans, and savings',
        () {
      final yearlyInsurance = makeSub(
        id: 'ins_yearly',
        name: 'Car insurance',
        billingCycle: 'annual',
        nextBillingDate: DateTime(2027, 3, 22),
        dueDay: 22,
        category: 'Insurance',
        kind: 'bill',
      );

      expect(resolveYearlyBillMonth(yearlyInsurance), 3);
      expect(resolveYearlyBillReadyByShortMonth(yearlyInsurance), 'Mar');
      expect(
        resolveSubscriptionDueDateKeyForMonth(
          subscription: yearlyInsurance,
          month: '2026-10',
        ),
        isNull,
      );
      expect(
        resolveSubscriptionDueDateKeyForMonth(
          subscription: yearlyInsurance,
          month: '2027-03',
        ),
        '2027-03-22',
      );

      expect(resolveYearlyBillMonth(makeSub(billingCycle: 'monthly')), isNull);
      expect(
        resolveYearlyBillMonth(
          makeSub(
            billingCycle: 'annual',
            kind: 'loan',
            totalInstallments: 12,
          ),
        ),
        isNull,
      );
      expect(
        resolveYearlyBillMonth(
          makeSub(
            name: 'Tax Saver SIP',
            billingCycle: 'annual',
            category: 'SIP',
            kind: null,
          ),
        ),
        isNull,
      );
    });

    test(
        'monthly payment state resolves paid, due, missed (due date passed, by-you, unmarked), auto (auto & due date arrived/passed), skipped, and inactive',
        () {
      final manualBill = makeSub(
        id: 'elec',
        amount: 5736,
        dueDay: 14,
        markedHow: 'manual',
        whoPays: 'you',
        nextBillingDate: DateTime(2026, 10, 14),
      );
      final autoBill = makeSub(
        id: 'wifi',
        amount: 1178,
        dueDay: 5,
        markedHow: 'auto',
        whoPays: 'you',
        nextBillingDate: DateTime(2026, 10, 5),
      );
      final ancyManualBill = makeSub(
        id: 'ancy_phone',
        amount: 799,
        dueDay: 9,
        markedHow: 'manual',
        whoPays: 'ancy',
        nextBillingDate: DateTime(2026, 10, 9),
      );

      // 1. Before due date -> 'due' for both manual and auto.
      expect(
        resolveCommitmentPaymentForMonth(
          subscription: manualBill,
          month: '2026-10',
          today: DateTime(2026, 10, 10),
        ).state,
        CommitmentMonthPaymentState.due,
      );
      expect(
        resolveCommitmentPaymentForMonth(
          subscription: autoBill,
          month: '2026-10',
          today: DateTime(2026, 10, 4),
        ).state,
        CommitmentMonthPaymentState.due,
      );

      // 2. On due date -> 'manual' stays 'due' (not missed yet), 'auto' becomes 'auto'.
      expect(
        resolveCommitmentPaymentForMonth(
          subscription: manualBill,
          month: '2026-10',
          today: DateTime(2026, 10, 14),
        ).state,
        CommitmentMonthPaymentState.due,
      );
      expect(
        resolveCommitmentPaymentForMonth(
          subscription: autoBill,
          month: '2026-10',
          today: DateTime(2026, 10, 5),
        ).state,
        CommitmentMonthPaymentState.auto,
      );

      // 3. Past due date without record -> 'manual' becomes 'missed', 'auto' stays 'auto'.
      expect(
        resolveCommitmentPaymentForMonth(
          subscription: manualBill,
          month: '2026-10',
          today: DateTime(2026, 10, 21),
        ).state,
        CommitmentMonthPaymentState.missed,
      );
      expect(
        resolveCommitmentPaymentForMonth(
          subscription: autoBill,
          month: '2026-10',
          today: DateTime(2026, 10, 21),
        ).state,
        CommitmentMonthPaymentState.auto,
      );

      // 4. Viewer-role filter ("by-you"): Ancy's manual bill is NOT 'missed'
      //    for viewer 'you' when onlyMissedWhenPayableByViewer is true.
      expect(
        resolveCommitmentPaymentForMonth(
          subscription: ancyManualBill,
          month: '2026-10',
          today: DateTime(2026, 10, 21),
          viewerRole: CommitmentWhoPays.you,
          onlyMissedWhenPayableByViewer: true,
        ).state,
        CommitmentMonthPaymentState.due,
      );
      expect(
        resolveCommitmentPaymentForMonth(
          subscription: ancyManualBill,
          month: '2026-10',
          today: DateTime(2026, 10, 21),
          viewerRole: CommitmentWhoPays.ancy,
          onlyMissedWhenPayableByViewer: true,
        ).state,
        CommitmentMonthPaymentState.missed,
      );

      // 5. Explicit 'paid' payment record (with differing actual amount):
      final paidRes = resolveCommitmentPaymentForMonth(
        subscription: manualBill,
        month: '2026-10',
        today: DateTime(2026, 10, 21),
        payments: <LocalCommitmentPayment>[
          LocalCommitmentPayment(
            id: 'p1',
            subscriptionId: 'elec',
            dueOn: '2026-10-14',
            state: 'paid',
            paidOn: '2026-10-15',
            amount: 6120.0,
            source: 'exact',
            markedBy: 'user_saba',
            markedAt: DateTime.utc(2026, 10, 15),
          ),
        ],
      );
      expect(paidRes.state, CommitmentMonthPaymentState.paid);
      expect(paidRes.scheduledAmount, 5736.0);
      expect(paidRes.paidAmount, 6120.0);
      expect(paidRes.paidOn, '2026-10-15');

      // 6. Explicit 'skipped' payment record:
      final skippedRes = resolveCommitmentPaymentForMonth(
        subscription: manualBill,
        month: '2026-10',
        today: DateTime(2026, 10, 21),
        payments: <LocalCommitmentPayment>[
          LocalCommitmentPayment(
            id: 'p2',
            subscriptionId: 'elec',
            dueOn: '2026-10-14',
            state: 'skipped',
            source: 'exact',
            markedBy: 'user_saba',
            markedAt: DateTime.utc(2026, 10, 15),
          ),
        ],
      );
      expect(skippedRes.state, CommitmentMonthPaymentState.skipped);
    });

    test(
        'loan EMI schedule computes paid, left, endMonth, and loanFreeMonth from firstEmiMonth and total across manual, auto, missed, early, single-month, and future loans',
        () {
      // 1. Wedding loan: firstEmiMonth = '2025-08', total = 48, dueDay = 25, manual.
      //    14 inferred paid rows ('2025-08' .. '2026-09'); Oct 25 missed on Nov 3 -> still 14 paid, 34 left!
      final inferred = buildInferredLoanPayments(
        subscriptionId: 'e1',
        paidCount: 14,
        dueDay: 25,
        amount: 25201,
        markedAtUtc: DateTime.utc(2026, 10, 1),
        markedBy: 'user_saba',
        firstEmiMonthKey: '2025-08',
      );
      final payments = <LocalCommitmentPayment>[
        for (final s in inferred)
          LocalCommitmentPayment(
            id: s.id,
            subscriptionId: s.subscriptionId,
            dueOn: s.dueOn,
            state: s.state,
            paidOn: s.paidOn,
            amount: s.amount,
            source: s.source,
            markedBy: s.markedBy,
            markedAt: s.markedAtUtc,
          ),
      ];

      final weddingMissed = computeLoanEmiSchedule(
        firstEmiMonth: '2025-08',
        totalInstallments: 48,
        dueDay: 25,
        today: DateTime(2026, 11, 3),
        markedHow: CommitmentMarkedHow.manual,
        payments: payments,
        subscriptionId: 'e1',
      );
      expect(weddingMissed.endMonth, '2029-07');
      expect(weddingMissed.loanFreeMonth, '2029-08');
      expect(weddingMissed.paidInstallments, 14);
      expect(weddingMissed.leftInstallments, 34);

      // 2. Auto-debit loan without payment rows counts elapsed due dates automatically:
      final carAuto = computeLoanEmiSchedule(
        firstEmiMonth: '2023-11',
        totalInstallments: 60,
        dueDay: 5,
        today: DateTime(2026, 10, 21), // Oct 5 has passed -> 36 elapsed months!
        markedHow: CommitmentMarkedHow.auto,
      );
      expect(carAuto.endMonth, '2028-10');
      expect(carAuto.loanFreeMonth, '2028-11');
      expect(carAuto.paidInstallments, 36);
      expect(carAuto.leftInstallments, 24);

      // 3. Single-installment loan (total = 1):
      final singleEmi = computeLoanEmiSchedule(
        firstEmiMonth: '2026-10',
        totalInstallments: 1,
        dueDay: 15,
        today: DateTime(2026, 10, 10),
        markedHow: CommitmentMarkedHow.auto,
      );
      expect(singleEmi.endMonth, '2026-10');
      expect(singleEmi.loanFreeMonth, '2026-11');
      expect(singleEmi.paidInstallments, 0);
      expect(singleEmi.leftInstallments, 1);

      // 4. Future-starting loan:
      final futureLoan = computeLoanEmiSchedule(
        firstEmiMonth: '2027-01',
        totalInstallments: 12,
        dueDay: 10,
        today: DateTime(2026, 10, 21),
        markedHow: CommitmentMarkedHow.auto,
      );
      expect(futureLoan.paidInstallments, 0);
      expect(futureLoan.leftInstallments, 12);
      expect(futureLoan.endMonth, '2027-12');

      // 5. Paid-off closed loan:
      final paidOff = computeLoanEmiSchedule(
        firstEmiMonth: '2026-01',
        totalInstallments: 12,
        dueDay: 10,
        today: DateTime(2026, 4, 15),
        closedHow: CommitmentClosedHow.paidOff,
      );
      expect(paidOff.paidInstallments, 12);
      expect(paidOff.leftInstallments, 0);
    });
  });

  // ===========================================================================
  // 3. Writing, Subscription Price Change, Unified v2/v3 Mark Paid & Undo
  // ===========================================================================
  group('V3.4a Writers, Undo & v2/v3 Unified Mark Paid', () {
    late AppDatabase db;
    late HomeKeyStore keyStore;
    late SodiumCryptoService crypto;
    late ProviderContainer container;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      await _seedHome(db);
      keyStore = HomeKeyStore();
      crypto = SodiumCryptoService();
      await keyStore.saveKey('home_1', crypto.generateHomeKey());
      container = _buildContainer(db: db, keyStore: keyStore, crypto: crypto);
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    test(
        'addBill, addSubscriptionCommitment, and addLoan validate inputs, enforce <=4-digit loanAccountLast4, keep accountRef null, emit 1 subscription_added event with inferred loan payments, and support undo',
        () async {
      final ctrl = container.read(commitmentsControllerProvider);

      // 1. Add bill with custom unequal split ("Both, ₹750 each" / custom amounts):
      final billRes = await ctrl.addBill(
        name: 'Home Wi-Fi',
        amount: 1500,
        dueDay: 5,
        category: 'Internet',
        markedHow: CommitmentMarkedHow.auto,
        whoPays: CommitmentWhoPays.both,
        customSplit: const CommitmentCustomSplit(
          youAmount: 900,
          ancyAmount: 600,
        ),
        remindDaysBefore: 2,
        nowOverride: DateTime(2026, 10, 1),
      );
      final wifi = await db.getSubscriptionById(billRes.subscriptionId);
      expect(wifi, isNotNull);
      expect(wifi!.kind, 'bill');
      expect(wifi.dueDay, 5);
      expect(wifi.markedHow, 'auto');
      expect(wifi.whoPays, 'both');
      expect(
        CommitmentCustomSplit.tryDecode(wifi.splitJson),
        const CommitmentCustomSplit(youAmount: 900, ancyAmount: 600),
      );
      expect(wifi.accountRef, isNull);

      // 2. Reject > 4 digits in loanAccountLast4 (Rule 7 privacy rail):
      await expectLater(
        () => ctrl.addLoan(
          name: 'Car loan',
          loanType: CommitmentLoanType.bank,
          lender: 'HDFC Bank',
          amount: 18400,
          dueDay: 5,
          totalInstallments: 60,
          loanAccountLast4: '123456789012',
        ),
        throwsArgumentError,
      );

      // 3. Add bank loan with 4 EMIs already paid -> writes 4 inferred rows & 1 outbox event:
      final outboxBefore = await db.select(db.localOutboxEvents).get();
      final loanRes = await ctrl.addLoan(
        name: 'Car loan',
        loanType: CommitmentLoanType.bank,
        lender: 'HDFC Bank',
        amount: 18400,
        dueDay: 5,
        markedHow: CommitmentMarkedHow.auto,
        totalInstallments: 60,
        paidInstallments: 4,
        loanAmount: 900000,
        interestRate: 8.75,
        interestKind: CommitmentInterestKind.rate,
        boughtFor: 1150000,
        loanAccountLast4: '••4821',
        nowOverride: DateTime(2026, 10, 21), // dueDay 5 <= 21 -> next is Nov 5
      );
      final outboxAfter = await db.select(db.localOutboxEvents).get();
      expect(outboxAfter.length - outboxBefore.length, 1);
      expect(outboxAfter.last.eventType, 'subscription_added');

      final car = await db.getSubscriptionById(loanRes.subscriptionId);
      expect(car!.kind, 'loan');
      expect(car.loanType, 'bank');
      expect(car.loanAccountLast4, '4821');
      expect(car.firstEmiMonth, '2026-07');
      expect(car.paidInstallments, 4);
      expect(car.accountRef, isNull);
      final carPayments = await db.getCommitmentPayments(car.id);
      expect(carPayments, hasLength(4));
      expect(carPayments.every((p) => p.source == 'inferred'), isTrue);

      // 4. Card EMI forces markedHow = 'manual' (no bank auto-debit):
      final cardLoanRes = await ctrl.addLoan(
        name: 'iPhone EMI',
        loanType: CommitmentLoanType.cardEmi,
        lender: 'Amex card',
        amount: 5000,
        dueDay: 18,
        markedHow: CommitmentMarkedHow.auto, // overridden to 'manual'
        totalInstallments: 24,
        paidInstallments: 9,
        boughtFor: 120000,
        interestKind: CommitmentInterestKind.noCost,
        nowOverride: DateTime(2026, 10, 21),
      );
      final iphone = await db.getSubscriptionById(cardLoanRes.subscriptionId);
      expect(iphone!.loanType, 'card_emi');
      expect(iphone.markedHow, 'manual');
      expect(iphone.interestKind, 'no_cost');

      // 5. Undo addLoan deletes both the loan and its 4 inferred payment rows:
      await loanRes.undo();
      expect(await db.getSubscriptionById(loanRes.subscriptionId), isNull);
      expect(await db.getCommitmentPayments(loanRes.subscriptionId), isEmpty);
    });

    test(
        'editCommitment writes previous amount to lastAmount when a subscription price changes, and undo restores both',
        () async {
      final ctrl = container.read(commitmentsControllerProvider);
      final added = await ctrl.addSubscriptionCommitment(
        name: 'Netflix',
        amount: 649,
        dueDay: 11,
        category: 'Streaming',
        nowOverride: DateTime(2026, 10, 1),
      );

      final before = await db.getSubscriptionById(added.subscriptionId);
      expect(before!.amount, 649.0);
      expect(before.lastAmount, isNull);

      // Renaming without changing amount leaves lastAmount null:
      await ctrl.editCommitment(
        id: added.subscriptionId,
        name: 'Netflix Standard',
        nowOverride: DateTime(2026, 10, 2),
      );
      expect(
        (await db.getSubscriptionById(added.subscriptionId))!.lastAmount,
        isNull,
      );

      // Changing subscription amount 649 -> 799 writes lastAmount = 649 first:
      final priceEdit = await ctrl.editCommitment(
        id: added.subscriptionId,
        amount: 799,
        nowOverride: DateTime(2026, 10, 3),
      );
      final afterRaise = await db.getSubscriptionById(added.subscriptionId);
      expect(afterRaise!.amount, 799.0);
      expect(afterRaise.lastAmount, 649.0);

      // Undo restores amount = 649 and lastAmount = null:
      await priceEdit.undo();
      final undone = await db.getSubscriptionById(added.subscriptionId);
      expect(undone!.amount, 649.0);
      expect(undone.lastAmount, isNull);
    });

    test(
        'markCommitmentPaid and v2 SubscriptionController.renewOrPaySubscription share the exact same write path and Undo reverses all three (payment row, nextBillingDate, paidInstallments)',
        () async {
      await withClock(Clock.fixed(DateTime(2026, 10, 21, 10, 0)), () async {
        final v3Ctrl = container.read(commitmentsControllerProvider);
        final v2Ctrl = container.read(subscriptionControllerProvider);

        // Create two identical EMIs at 11/12 paid due on 2026-10-15:
        final loanA = await v3Ctrl.addLoan(
          id: 'loan_v3_path',
          name: 'Camera EMI',
          loanType: CommitmentLoanType.cardEmi,
          lender: 'SBI card',
          amount: 3000,
          dueDay: 15,
          nextBillingDate: DateTime(2026, 10, 15),
          totalInstallments: 12,
          paidInstallments: 11,
          firstEmiMonth: '2025-11',
        );
        await v3Ctrl.addLoan(
          id: 'loan_v2_path',
          name: 'Camera EMI',
          loanType: CommitmentLoanType.cardEmi,
          lender: 'SBI card',
          amount: 3000,
          dueDay: 15,
          nextBillingDate: DateTime(2026, 10, 15),
          totalInstallments: 12,
          paidInstallments: 11,
          firstEmiMonth: '2025-11',
        );

        // Path A: v3 CommitmentsController.markCommitmentPaid
        final v3Mark = await v3Ctrl.markCommitmentPaid(id: loanA.subscriptionId);
        // Path B: v2 SubscriptionController.renewOrPaySubscription (with logExpense: true)
        final createdExpenseId = await v2Ctrl.renewOrPaySubscription(
          'loan_v2_path',
          isPrivate: false,
          logExpense: true,
        );
        expect(createdExpenseId, isNotNull);

        final subA = await db.getSubscriptionById('loan_v3_path');
        final subB = await db.getSubscriptionById('loan_v2_path');

        // Both paths produce identical commitment state:
        expect(subA!.nextBillingDate, DateTime(2026, 11, 15));
        expect(subB!.nextBillingDate, DateTime(2026, 11, 15));
        expect(subA.paidInstallments, 12);
        expect(subB.paidInstallments, 12);
        expect(subA.isActive, isFalse);
        expect(subB.isActive, isFalse);
        expect(subA.closedHow, 'paid_off');
        expect(subB.closedHow, 'paid_off');

        // Both paths wrote the exact '2026-10-15' payment record on top of the 11 inferred ones:
        final payA = await db.getCommitmentPaymentByDueOn(
          'loan_v3_path',
          '2026-10-15',
        );
        final payB = await db.getCommitmentPaymentByDueOn(
          'loan_v2_path',
          '2026-10-15',
        );
        expect(payA, isNotNull);
        expect(payB, isNotNull);
        expect(payA!.state, 'paid');
        expect(payB!.state, 'paid');
        expect(payA.source, 'exact');
        expect(payB.source, 'exact');
        expect(payA.paidOn, '2026-10-21');
        expect(payB.paidOn, '2026-10-21');

        // Undo on BOTH paths reverses all three (payment row removed,
        // nextBillingDate back to 2026-10-15, paidInstallments back to 11 & active!):
        await v3Mark.undo();
        await v2Ctrl.undoLastRenewOrPay('loan_v2_path');

        final undoneA = await db.getSubscriptionById('loan_v3_path');
        final undoneB = await db.getSubscriptionById('loan_v2_path');
        expect(undoneA!.nextBillingDate, DateTime(2026, 10, 15));
        expect(undoneB!.nextBillingDate, DateTime(2026, 10, 15));
        expect(undoneA.paidInstallments, 11);
        expect(undoneB.paidInstallments, 11);
        expect(undoneA.isActive, isTrue);
        expect(undoneB.isActive, isTrue);
        expect(undoneA.closedHow, isNull);
        expect(undoneB.closedHow, isNull);
        expect(
          await db.getCommitmentPaymentByDueOn('loan_v3_path', '2026-10-15'),
          isNull,
        );
        expect(
          await db.getCommitmentPaymentByDueOn('loan_v2_path', '2026-10-15'),
          isNull,
        );
      });
    });

    test(
        'skipCommitmentMonth, closeCommitment (paid_off vs early), and deleteCommitment + undo preserve all invariants',
        () async {
      final ctrl = container.read(commitmentsControllerProvider);

      // 1. Skip a month on a bill:
      final newspaper = await ctrl.addBill(
        name: 'Newspaper',
        amount: 450,
        dueDay: 6,
        nextBillingDate: DateTime(2026, 10, 6),
        nowOverride: DateTime(2026, 10, 1),
      );
      final skipRes = await ctrl.skipCommitmentMonth(
        id: newspaper.subscriptionId,
        nowOverride: DateTime(2026, 10, 7),
      );
      expect(
        (await db.getCommitmentPaymentByDueOn(
          newspaper.subscriptionId,
          '2026-10-06',
        ))!
            .state,
        'skipped',
      );
      expect(
        (await db.getSubscriptionById(newspaper.subscriptionId))!
            .nextBillingDate,
        DateTime(2026, 11, 6),
      );
      await skipRes.undo();
      expect(
        await db.getCommitmentPaymentByDueOn(
          newspaper.subscriptionId,
          '2026-10-06',
        ),
        isNull,
      );
      expect(
        (await db.getSubscriptionById(newspaper.subscriptionId))!
            .nextBillingDate,
        DateTime(2026, 10, 6),
      );

      // 2. Close early writes NO payment rows for remaining months, keeps paid history:
      final loan = await ctrl.addLoan(
        name: 'Bike loan',
        loanType: CommitmentLoanType.bank,
        lender: 'Hero FinCorp',
        amount: 6870,
        dueDay: 10,
        nextBillingDate: DateTime(2026, 11, 10),
        totalInstallments: 24,
        paidInstallments: 4,
        firstEmiMonth: '2026-07',
        nowOverride: DateTime(2026, 10, 15),
      );
      expect(await db.getCommitmentPayments(loan.subscriptionId), hasLength(4));

      final closeEarly = await ctrl.closeCommitment(
        id: loan.subscriptionId,
        how: CommitmentClosedHow.early,
        nowOverride: DateTime(2026, 10, 20),
      );
      final closedSub = await db.getSubscriptionById(loan.subscriptionId);
      expect(closedSub!.isActive, isFalse);
      expect(closedSub.closedHow, 'early');
      expect(closedSub.closedAt, isNotNull);
      expect(closedSub.paidInstallments, 4); // remaining 20 NOT marked paid
      expect(await db.getCommitmentPayments(loan.subscriptionId), hasLength(4));

      await closeEarly.undo();
      final reopened = await db.getSubscriptionById(loan.subscriptionId);
      expect(reopened!.isActive, isTrue);
      expect(reopened.closedHow, isNull);
      expect(reopened.closedAt, isNull);

      // 3. Delete cascades payment rows & writes tombstone; undo restores all:
      final delRes = await ctrl.deleteCommitment(
        id: loan.subscriptionId,
        nowOverride: DateTime(2026, 10, 22),
      );
      expect(await db.getSubscriptionById(loan.subscriptionId), isNull);
      expect(await db.getCommitmentPayments(loan.subscriptionId), isEmpty);
      expect(await db.isTombstoned(loan.subscriptionId), isTrue);

      await delRes.undo();
      expect(await db.isTombstoned(loan.subscriptionId), isFalse);
      expect(await db.getSubscriptionById(loan.subscriptionId), isNotNull);
      expect(await db.getCommitmentPayments(loan.subscriptionId), hasLength(4));
    });
  });

  // ===========================================================================
  // 4. Encrypted Outbox Round-Trip, Mixed v16/v17 Builds, Two-Device LWW & Privacy
  // ===========================================================================
  group('V3.4a Sync, Mixed v16/v17 Compatibility, Two-Device Merge & Privacy',
      () {
    test(
        'encrypted outbox round-trip syncs v17 commitment fields + payment rows, tolerates v16 partner builds without crashing, and converges after v16 -> v17 upgrade',
        () async {
      final verifier = SchemaVerifier(GeneratedHelper());
      final crypto = SodiumCryptoService();
      final sharedHomeKey = crypto.generateHomeKey();

      // Device A: Saba on v17
      final dbA = AppDatabase(NativeDatabase.memory());
      addTearDown(dbA.close);
      await _seedHome(dbA);
      final keysA = HomeKeyStore();
      await keysA.saveKey('home_1', sharedHomeKey);
      final containerA = _buildContainer(
        db: dbA,
        keyStore: keysA,
        crypto: crypto,
        userId: 'user_saba',
      );
      addTearDown(containerA.dispose);

      // Device B starts on schema v16!
      final schema16 = await verifier.schemaAt(16);
      final dbB16 = v16.DatabaseAtV16(schema16.newConnection());
      await dbB16.into(dbB16.localHomes).insert(
            v16.LocalHomesCompanion.insert(
              id: 'home_1',
              name: 'Our Cove',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt: DateTime.utc(2026, 1, 1).millisecondsSinceEpoch ~/ 1000,
              createdBy: 'user_saba',
            ),
          );

      // Saba (v17) adds a loan with 2 paid EMIs, then marks the 3rd EMI paid
      // with a custom amount:
      final ctrlA = containerA.read(commitmentsControllerProvider);
      final loanRes = await ctrlA.addLoan(
        id: 'loan_sync_1',
        name: 'Sofa EMI',
        loanType: CommitmentLoanType.merchantEmi,
        lender: 'Pepperfry',
        amount: 4000,
        dueDay: 20,
        nextBillingDate: DateTime(2026, 10, 20),
        totalInstallments: 24,
        paidInstallments: 2,
        firstEmiMonth: '2026-08',
        orderNumber: 'PEP-7741',
        nowOverride: DateTime(2026, 10, 10),
      );
      await ctrlA.markCommitmentPaid(
        id: loanRes.subscriptionId,
        dueOn: '2026-10-20',
        paidOn: '2026-10-20',
        amount: 4000,
        nowOverride: DateTime(2026, 10, 20, 12),
      );

      final outboxRowsA = await (dbA.select(dbA.localOutboxEvents)
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .get();
      expect(
        outboxRowsA.map((e) => e.eventType).toList(),
        <String>[
          'subscription_added',
          'subscription_updated',
          'commitment_payment_updated',
        ],
      );

      // Build simulated Supabase `home_events` relay log from Saba's encrypted outbox:
      final relayEvents = <Map<String, dynamic>>[
        for (final row in outboxRowsA)
          <String, dynamic>{
            'id': row.id,
            'home_id': row.homeId,
            'actor_id': row.actorId,
            'event_type': row.eventType,
            'encrypted_payload': row.encryptedPayload,
            'created_at': row.createdAt.toUtc().toIso8601String(),
          },
      ];

      // 1. Replay all v17 relay events onto Device B while it is still on v16:
      //    v16 must NOT crash, must ignore commitment_payment_updated, and must
      //    still project and show Sofa EMI at 3/24 paid!
      for (final record in relayEvents) {
        final enc = crypto.deserializeFromTransportString(
          record['encrypted_payload'] as String,
        );
        final plain = await crypto.decrypt(payload: enc, homeKey: sharedHomeKey);
        await _applyEventAsSimulatedV16Store(
          db16: dbB16,
          eventId: record['id'] as String,
          homeId: 'home_1',
          eventType: record['event_type'] as String,
          payload: jsonDecode(plain) as Map<String, dynamic>,
          timestamp: DateTime.parse(record['created_at'] as String),
        );
      }

      final v16SubOnB = await (dbB16.select(dbB16.localSubscriptions)
            ..where((t) => t.id.equals('loan_sync_1')))
          .getSingle();
      expect(v16SubOnB.name, 'Sofa EMI');
      expect(v16SubOnB.paidInstallments, 3);
      expect(v16SubOnB.financedThrough, 'Pepperfry');

      // 2. Ancy on v16 marks the 4th EMI paid (emitting a v16 subscription_updated
      //    WITHOUT any v17 keys) -> Saba's v17 store applies it WITHOUT losing
      //    loanType, orderNumber, firstEmiMonth, or dueDay!
      final storeA = LocalStateStoreImpl(dbA);
      await storeA.applyEvent(
        eventId: 'evt_from_v16_ancy',
        homeId: 'home_1',
        eventType: 'subscription_updated',
        payload: <String, dynamic>{
          'id': 'loan_sync_1',
          'home_id': 'home_1',
          'name': 'Sofa EMI',
          'amount': 4000.0,
          'currency': 'INR',
          'billing_cycle': 'monthly',
          'next_billing_date': DateTime(2026, 12, 20).toIso8601String(),
          'category': 'EMI',
          'is_active': true,
          'is_private': false,
          'created_by': 'user_saba',
          'paid_by': 'user_saba',
          'financed_through': 'Pepperfry',
          'total_installments': 24,
          'paid_installments': 4,
        },
        timestamp: DateTime.utc(2026, 11, 20, 9),
        authorId: 'user_ancy',
      );
      final afterV16MarkOnA = await dbA.getSubscriptionById('loan_sync_1');
      expect(afterV16MarkOnA!.paidInstallments, 4);
      expect(afterV16MarkOnA.loanType, 'merchant_emi');
      expect(afterV16MarkOnA.orderNumber, 'PEP-7741');
      expect(afterV16MarkOnA.firstEmiMonth, '2026-08');
      await dbB16.close();

      // 3. Device B now upgrades from v16 -> v17 and runs
      //    reconcileUnprojectedV17CommitmentEvents -> converges all v17 columns
      //    and all 3 payment rows (even though event IDs were already in
      //    local_applied_events on v16)!
      final dbB17 = AppDatabase(schema16.newConnection());
      addTearDown(dbB17.close);
      final keysB = HomeKeyStore();
      await keysB.saveKey('home_1', sharedHomeKey);
      final engineB = SyncEngineImpl(
        eventStore: EventStoreImpl(db: dbB17, cryptoService: crypto),
        localStateStore: LocalStateStoreImpl(dbB17),
        encryptionService: crypto,
        keyStore: keysB,
        getCurrentUserId: () => 'user_ancy',
        getActiveHomeId: () => 'home_1',
        fetchRemoteV17CommitmentEvents: (_) async => relayEvents,
      );

      final reconciled =
          await engineB.reconcileUnprojectedV17CommitmentEvents(homeId: 'home_1');
      expect(reconciled, 3);

      final convergedSubB = await dbB17.getSubscriptionById('loan_sync_1');
      expect(convergedSubB!.kind, 'loan');
      expect(convergedSubB.loanType, 'merchant_emi');
      expect(convergedSubB.orderNumber, 'PEP-7741');
      expect(convergedSubB.firstEmiMonth, '2026-08');
      final convergedPaymentsB =
          await dbB17.getCommitmentPayments('loan_sync_1');
      expect(convergedPaymentsB, hasLength(3));
      expect(
        convergedPaymentsB.map((p) => p.dueOn).toList(),
        <String>['2026-08-20', '2026-09-20', '2026-10-20'],
      );
    });

    test(
        'two-device concurrent edits & payment marks arriving in opposite orders converge identically via LWW, and tombstones block stale replays',
        () async {
      final db1 = AppDatabase(NativeDatabase.memory());
      final db2 = AppDatabase(NativeDatabase.memory());
      addTearDown(db1.close);
      addTearDown(db2.close);
      await _seedHome(db1);
      await _seedHome(db2);
      final store1 = LocalStateStoreImpl(db1);
      final store2 = LocalStateStoreImpl(db2);

      final tBase = DateTime.utc(2026, 10, 1, 8);
      final tEarly = DateTime.utc(2026, 10, 14, 10);
      final tLate = DateTime.utc(2026, 10, 14, 10, 5);

      final createPayload = <String, dynamic>{
        'id': 'bill_elec',
        'home_id': 'home_1',
        'name': 'Electricity',
        'amount': 5736.0,
        'currency': 'INR',
        'billing_cycle': 'monthly',
        'next_billing_date': DateTime(2026, 10, 14).toIso8601String(),
        'category': 'Home',
        'is_active': true,
        'is_private': false,
        'created_by': 'user_saba',
        'created_at': tBase.toIso8601String(),
        'paid_by': 'split',
        'kind': 'bill',
        'due_day': 14,
        'marked_how': 'manual',
        'who_pays': 'both',
        'updated_at': tBase.toIso8601String(),
        'updated_by': 'user_saba',
      };
      for (final s in [store1, store2]) {
        await s.applyEvent(
          eventId: 'evt_create',
          homeId: 'home_1',
          eventType: 'subscription_added',
          payload: createPayload,
          timestamp: tBase,
          authorId: 'user_saba',
        );
      }

      // Saba marks paid ₹5,736 at tEarly; Ancy marks paid ₹6,120 (actual bill) at tLate:
      final paySaba = <String, dynamic>{
        'id': 'pay_saba',
        'home_id': 'home_1',
        'subscription_id': 'bill_elec',
        'due_on': '2026-10-14',
        'state': 'paid',
        'paid_on': '2026-10-14',
        'amount': 5736.0,
        'source': 'exact',
        'marked_by': 'user_saba',
        'marked_at': tEarly.toIso8601String(),
      };
      final payAncy = <String, dynamic>{
        'id': 'pay_ancy',
        'home_id': 'home_1',
        'subscription_id': 'bill_elec',
        'due_on': '2026-10-14',
        'state': 'paid',
        'paid_on': '2026-10-14',
        'amount': 6120.0,
        'source': 'exact',
        'marked_by': 'user_ancy',
        'marked_at': tLate.toIso8601String(),
      };

      // Device 1 applies Saba then Ancy; Device 2 applies Ancy then Saba:
      await store1.applyEvent(
        eventId: 'evt_pay_saba',
        homeId: 'home_1',
        eventType: 'commitment_payment_updated',
        payload: paySaba,
        timestamp: tEarly,
        authorId: 'user_saba',
      );
      await store1.applyEvent(
        eventId: 'evt_pay_ancy',
        homeId: 'home_1',
        eventType: 'commitment_payment_updated',
        payload: payAncy,
        timestamp: tLate,
        authorId: 'user_ancy',
      );

      await store2.applyEvent(
        eventId: 'evt_pay_ancy',
        homeId: 'home_1',
        eventType: 'commitment_payment_updated',
        payload: payAncy,
        timestamp: tLate,
        authorId: 'user_ancy',
      );
      await store2.applyEvent(
        eventId: 'evt_pay_saba',
        homeId: 'home_1',
        eventType: 'commitment_payment_updated',
        payload: paySaba,
        timestamp: tEarly,
        authorId: 'user_saba',
      );

      final p1 =
          await db1.getCommitmentPaymentByDueOn('bill_elec', '2026-10-14');
      final p2 =
          await db2.getCommitmentPaymentByDueOn('bill_elec', '2026-10-14');
      expect(p1!.amount, 6120.0);
      expect(p2!.amount, 6120.0);
      expect(p1.markedBy, 'user_ancy');
      expect(p2.markedBy, 'user_ancy');

      // Tombstone blocks stale payment & subscription replays after deletion:
      await store1.applyEvent(
        eventId: 'evt_del_elec',
        homeId: 'home_1',
        eventType: 'subscription_deleted',
        payload: <String, dynamic>{'id': 'bill_elec', 'home_id': 'home_1'},
        timestamp: tLate.add(const Duration(minutes: 10)),
        authorId: 'user_saba',
      );
      expect(await db1.getSubscriptionById('bill_elec'), isNull);
      expect(await db1.getCommitmentPayments('bill_elec'), isEmpty);

      await store1.applyEvent(
        eventId: 'evt_stale_pay',
        homeId: 'home_1',
        eventType: 'commitment_payment_updated',
        payload: payAncy,
        timestamp: tLate.add(const Duration(minutes: 20)),
        authorId: 'user_ancy',
      );
      expect(await db1.getCommitmentPayments('bill_elec'), isEmpty);
    });

    test(
        'private path (isPrivate == true) writes commitments and payments strictly to local SQLite and emits 0 outbox events across add, edit, markPaid, undo, skip, close, and delete',
        () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await _seedHome(db);
      final keys = HomeKeyStore();
      final crypto = SodiumCryptoService();
      await keys.saveKey('home_1', crypto.generateHomeKey());
      final container = _buildContainer(
        db: db,
        keyStore: keys,
        crypto: crypto,
      );
      addTearDown(container.dispose);

      final ctrl = container.read(commitmentsControllerProvider);
      final v2Ctrl = container.read(subscriptionControllerProvider);

      // 1. Add private loan with 3 paid EMIs:
      final privLoan = await ctrl.addLoan(
        id: 'priv_loan_1',
        name: 'Private Therapy Loan',
        loanType: CommitmentLoanType.bank,
        lender: 'HDFC',
        amount: 5000,
        dueDay: 10,
        nextBillingDate: DateTime(2026, 10, 10),
        totalInstallments: 12,
        paidInstallments: 3,
        firstEmiMonth: '2026-07',
        isPrivate: true,
      );
      expect(await db.getCommitmentPayments('priv_loan_1'), hasLength(3));

      // 2. Edit, mark paid (both v3 and v2), undo, skip, close, delete + undo:
      await ctrl.editCommitment(
        id: privLoan.subscriptionId,
        lender: 'HDFC Personal',
      );
      final markRes = await ctrl.markCommitmentPaid(id: privLoan.subscriptionId);
      expect(await db.getCommitmentPayments('priv_loan_1'), hasLength(4));
      await markRes.undo();
      expect(await db.getCommitmentPayments('priv_loan_1'), hasLength(3));

      await v2Ctrl.renewOrPaySubscription('priv_loan_1', isPrivate: true);
      expect(await db.getCommitmentPayments('priv_loan_1'), hasLength(4));
      await v2Ctrl.undoLastRenewOrPay('priv_loan_1');
      expect(await db.getCommitmentPayments('priv_loan_1'), hasLength(3));

      final skipRes =
          await ctrl.skipCommitmentMonth(id: privLoan.subscriptionId);
      await skipRes.undo();

      final closeRes = await ctrl.closeCommitment(
        id: privLoan.subscriptionId,
        how: CommitmentClosedHow.early,
      );
      await closeRes.undo();

      final delRes = await ctrl.deleteCommitment(id: privLoan.subscriptionId);
      expect(await db.getSubscriptionById('priv_loan_1'), isNull);
      await delRes.undo();
      expect(await db.getSubscriptionById('priv_loan_1'), isNotNull);

      // ZERO outbox events were ever queued for the private commitment!
      expect(await db.select(db.localOutboxEvents).get(), isEmpty);
    });
  });
}
