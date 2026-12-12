import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:cove/features/auth/auth_controller.dart';
import 'package:cove/features/backup/backup_crypto.dart';
import 'package:cove/features/backup/backup_snapshot_service.dart';
import 'package:cove/features/expenses/expense_controller.dart';
import 'package:cove/features/profile/partner_profile_controller.dart';
import 'package:cove/sync/crypto/sodium_crypto_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/event_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/sync/providers/active_home_provider.dart';
import 'package:cove/sync/providers/cove_sync_providers.dart';
import 'package:cove/sync/sync_engine_impl.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/income/income_data.dart';
import 'package:cove/v3/money/money_maths.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../drift/generated/schema.dart';
import '../drift/generated/schema_v17.dart' as v17;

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

class _TestPartnerProfileNotifier extends PartnerProfileNotifier {
  final PartnerProfileState _profile;
  _TestPartnerProfileNotifier(this._profile);

  @override
  PartnerProfileState build() => _profile;
}

/// Simulates a schema-v17 `AppDatabase` (`schemaVersion == 17`) so
/// `BackupSnapshotService.restore` can be exercised on a v17 build.
class _SimulatedAppDatabaseAtV17 extends AppDatabase {
  _SimulatedAppDatabaseAtV17(super.executor);

  static const Set<String> _postV17Tables = <String>{
    'local_accounts',
    'local_statement_checks',
    'local_saving_kinds',
    'local_saving_goals',
    'local_saving_plans',
    'local_saving_entries',
    'local_saving_values',
    'local_time_asks',
    'local_routine_ticks',
    'local_routine_skips',
    'local_routine_owner_overrides',
    'local_habit_rest_days',
    'local_mood_entries',
    'local_good_things',
    'local_mood_attachments',
    'local_doc_folders',
    'local_papers',
    'local_paper_versions',
    'local_paper_files',
    'local_file_transfers',
    'local_unshared_entries',
  };

  @override
  int get schemaVersion => 17;

  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      super.allTables.where((t) => !_postV17Tables.contains(t.actualTableName));

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {},
        onUpgrade: (m, from, to) async {},
      );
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
  String partnerUserId = 'user_ancy',
  String partnerName = 'Ancy',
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
      partnerProfileProvider.overrideWith(
        () => _TestPartnerProfileNotifier(
          PartnerProfileState(
            userId: partnerUserId,
            displayName: partnerName,
          ),
        ),
      ),
    ],
  );
}

/// Simulates a schema-v17 `LocalStateStore` receiving inbound relay events from
/// a schema-v18 partner phone:
/// - Records every inbound `eventId` in `local_applied_events` (matching
///   `LocalStateStoreImpl.applyEventInTransaction`).
/// - Ignores unknown `account_*` and `statement_check*` events cleanly via
///   `default: break;`.
/// - Projects `expense_logged`, `expense_updated`, `subscription_added`,
///   `subscription_updated`, `commitment_payment_updated`, and
///   `income_created`/`income_updated` into v17's schema (where
///   `local_expenses` lacks `account_ref`, while `local_subscriptions` and
///   `local_incomes` already carry the reserved nullable `account_ref` column).
Future<void> _applyEventAsSimulatedV17Store({
  required v17.DatabaseAtV17 db17,
  required String eventId,
  required String homeId,
  required String eventType,
  required Map<String, dynamic> payload,
  required DateTime timestamp,
  required String authorId,
}) async {
  final already = await (db17.select(db17.localAppliedEvents)
        ..where((t) => t.id.equals(eventId)))
      .getSingleOrNull();
  if (already != null) return;

  await db17.into(db17.localAppliedEvents).insertOnConflictUpdate(
        v17.LocalAppliedEventsCompanion.insert(
          id: eventId,
          appliedAt: timestamp.toUtc().millisecondsSinceEpoch ~/ 1000,
        ),
      );

  final tombstones = await db17.select(db17.localDeletedTombstones).get();
  final tombstonedIds = tombstones.map((t) => t.id).toSet();

  switch (eventType) {
    case 'expense_logged':
    case 'expense_updated':
      final expId = payload['id'] as String?;
      if (expId == null || tombstonedIds.contains(expId)) break;
      final expDate =
          DateTime.tryParse(payload['expense_date']?.toString() ?? '') ??
              timestamp;
      final created =
          DateTime.tryParse(payload['created_at']?.toString() ?? '') ??
              timestamp;
      await db17.into(db17.localExpenses).insertOnConflictUpdate(
            v17.LocalExpensesCompanion.insert(
              id: expId,
              homeId: homeId,
              title: (payload['title'] as String?) ?? 'Spend',
              amount: (payload['amount'] as num?)?.toDouble() ?? 0.0,
              currency: Value((payload['currency'] as String?) ?? 'INR'),
              paidBy: (payload['paid_by'] as String?) ?? authorId,
              splitRatio: Value(
                (payload['split_ratio'] as num?)?.toDouble() ?? 0.5,
              ),
              expenseDate: expDate.toUtc().millisecondsSinceEpoch ~/ 1000,
              category: Value(payload['category'] as String?),
              paymentMethod: Value(payload['payment_method'] as String?),
              isTransfer:
                  Value((payload['is_transfer'] as bool? ?? false) ? 1 : 0),
              createdAt: created.toUtc().millisecondsSinceEpoch ~/ 1000,
            ),
          );
      break;

    case 'subscription_added':
    case 'subscription_updated':
      final subId = payload['id'] as String?;
      if (subId == null || tombstonedIds.contains(subId)) break;
      final nextDate =
          DateTime.tryParse(payload['next_billing_date']?.toString() ?? '') ??
              timestamp;
      final created =
          DateTime.tryParse(payload['created_at']?.toString() ?? '') ??
              timestamp;
      await db17.into(db17.localSubscriptions).insertOnConflictUpdate(
            v17.LocalSubscriptionsCompanion.insert(
              id: subId,
              homeId: homeId,
              name: (payload['name'] as String?) ?? 'Commitment',
              amount: (payload['amount'] as num?)?.toDouble() ?? 0.0,
              currency: Value((payload['currency'] as String?) ?? 'INR'),
              billingCycle:
                  Value((payload['billing_cycle'] as String?) ?? 'monthly'),
              nextBillingDate: nextDate.toUtc().millisecondsSinceEpoch ~/ 1000,
              category: Value(payload['category'] as String?),
              isActive: Value((payload['is_active'] as bool? ?? true) ? 1 : 0),
              isPrivate: const Value(0),
              createdBy: Value((payload['created_by'] as String?) ?? authorId),
              createdAt: created.toUtc().millisecondsSinceEpoch ~/ 1000,
              paidBy: Value(payload['paid_by'] as String?),
              financedThrough: Value(payload['financed_through'] as String?),
              totalInstallments: Value(
                (payload['total_installments'] as num?)?.toInt(),
              ),
              paidInstallments: Value(
                (payload['paid_installments'] as num?)?.toInt() ?? 0,
              ),
              kind: Value(payload['kind'] as String?),
              loanType: Value(payload['loan_type'] as String?),
              lender: Value(payload['lender'] as String?),
              dueDay: Value((payload['due_day'] as num?)?.toInt()),
              markedHow: Value(payload['marked_how'] as String?),
              whoPays: Value(payload['who_pays'] as String?),
              firstEmiMonth: Value(payload['first_emi_month'] as String?),
              accountRef: Value(payload['account_ref'] as String?),
            ),
          );
      break;

    case 'commitment_payment_updated':
      final payId = payload['id'] as String?;
      final subId = payload['subscription_id'] as String?;
      final dueOn = payload['due_on'] as String?;
      if (payId == null || subId == null || dueOn == null) break;
      final markedAt =
          DateTime.tryParse(payload['marked_at']?.toString() ?? '') ??
              timestamp;
      await db17.into(db17.localCommitmentPayments).insertOnConflictUpdate(
            v17.LocalCommitmentPaymentsCompanion.insert(
              id: payId,
              subscriptionId: subId,
              dueOn: dueOn,
              state: (payload['state'] as String?) ?? 'paid',
              paidOn: Value(payload['paid_on'] as String?),
              amount: Value((payload['amount'] as num?)?.toDouble()),
              source: (payload['source'] as String?) ?? 'exact',
              markedBy: Value((payload['marked_by'] as String?) ?? authorId),
              markedAt: markedAt.toUtc().millisecondsSinceEpoch ~/ 1000,
            ),
          );
      break;

    case 'income_created':
    case 'income_updated':
      final incId = payload['id'] as String?;
      if (incId == null || tombstonedIds.contains(incId)) break;
      final created =
          DateTime.tryParse(payload['created_at']?.toString() ?? '') ??
              timestamp;
      final updated =
          DateTime.tryParse(payload['updated_at']?.toString() ?? '') ??
              timestamp;
      await db17.into(db17.localIncomes).insertOnConflictUpdate(
            v17.LocalIncomesCompanion.insert(
              id: incId,
              homeId: homeId,
              name: (payload['name'] as String?) ?? 'Income',
              kind: (payload['kind'] as String?) ?? 'monthly',
              category: (payload['category'] as String?) ?? 'Salary',
              whoUserId: (payload['who_user_id'] as String?) ?? authorId,
              dayOfMonth: Value((payload['day_of_month'] as num?)?.toInt()),
              startsOn: Value(payload['starts_on'] as String?),
              receivedOn: Value(payload['received_on'] as String?),
              accountRef: Value(payload['account_ref'] as String?),
              createdAt: created.toUtc().millisecondsSinceEpoch ~/ 1000,
              createdBy: (payload['created_by'] as String?) ?? authorId,
              updatedAt: updated.toUtc().millisecondsSinceEpoch ~/ 1000,
              updatedBy: (payload['updated_by'] as String?) ?? authorId,
            ),
          );
      break;

    default:
      // v17 ignores `account_added`, `account_updated`, `account_stopped`,
      // `account_deleted`, `statement_checked`, `statement_check_deleted`
      // without crashing.
      break;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SchemaVerifier verifier;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    verifier = SchemaVerifier(GeneratedHelper());
  });

  setUp(() {
    PartnerProfileNotifier.resetCache();
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  // ===========================================================================
  // 1. PURE READING RULES (`V3.5a` item 2 & item 7)
  // ===========================================================================
  group('V3.5a item 2: pure reading rules (card cycles, pay-by, statement-in, paise totals, bank Keep in here)', () {
    test('card cycle for a date handles statement day 12, day 31 in 28/29/30/31-day months, and 0 ("last day") with zero gaps or overlaps', () {
      // 1. Statement day 12 (`13 Sep to 12 Oct`, then `13 Oct to 12 Nov`):
      final c13Sep = computeCardCycleForDate(
        statementDay: 12,
        date: DateTime(2026, 9, 13),
      );
      expect(c13Sep.cycleFromKey, '2026-09-13');
      expect(c13Sep.cycleToKey, '2026-10-12');
      expect(c13Sep.rangeLabel, '13 Sep to 12 Oct');

      final c12Oct = computeCardCycleForDate(
        statementDay: 12,
        date: DateTime(2026, 10, 12),
      );
      expect(c12Oct, c13Sep);

      final c13Oct = computeCardCycleForDate(
        statementDay: 12,
        date: DateTime(2026, 10, 13),
      );
      expect(c13Oct.cycleFromKey, '2026-10-13');
      expect(c13Oct.cycleToKey, '2026-11-12');
      expect(c13Oct.rangeLabel, '13 Oct to 12 Nov');

      // Year boundary (`13 Dec 2026 to 12 Jan 2027`):
      final cJan = computeCardCycleForDate(
        statementDay: 12,
        date: DateTime(2027, 1, 5),
      );
      expect(cJan.cycleFromKey, '2026-12-13');
      expect(cJan.cycleToKey, '2027-01-12');
      expect(cJan.rangeLabel, '13 Dec to 12 Jan');

      // 2. Statement day 31 across 28-day Feb (2026), 31-day Mar, 30-day Apr,
      //    and 29-day leap Feb (2028):
      final feb2026 = computeCardCycleForDate(
        statementDay: 31,
        date: DateTime(2026, 2, 15),
      );
      expect(feb2026.cycleFromKey, '2026-02-01');
      expect(feb2026.cycleToKey, '2026-02-28');

      final mar1_2026 = computeCardCycleForDate(
        statementDay: 31,
        date: DateTime(2026, 3, 1),
      );
      expect(mar1_2026.cycleFromKey, '2026-03-01');
      expect(mar1_2026.cycleToKey, '2026-03-31');

      final apr2026 = computeCardCycleForDate(
        statementDay: 31,
        date: DateTime(2026, 4, 30),
      );
      expect(apr2026.cycleFromKey, '2026-04-01');
      expect(apr2026.cycleToKey, '2026-04-30');

      final leapFeb2028 = computeCardCycleForDate(
        statementDay: 31,
        date: DateTime(2028, 2, 29),
      );
      expect(leapFeb2028.cycleFromKey, '2028-02-01');
      expect(leapFeb2028.cycleToKey, '2028-02-29');

      // 3. Statement day 0 ("Last day") across 28-, 29-, 30-, and 31-day months:
      for (final (date, expectedFrom, expectedTo) in <(DateTime, String, String)>[
        (DateTime(2026, 1, 20), '2026-01-01', '2026-01-31'),
        (DateTime(2026, 2, 1), '2026-02-01', '2026-02-28'),
        (DateTime(2028, 2, 29), '2028-02-01', '2028-02-29'),
        (DateTime(2026, 9, 30), '2026-09-01', '2026-09-30'),
      ]) {
        final cycle = computeCardCycleForDate(statementDay: 0, date: date);
        expect(cycle.cycleFromKey, expectedFrom);
        expect(cycle.cycleToKey, expectedTo);
      }

      // 4. Exhaustive contiguity invariant across all days of 2026 (non-leap)
      //    and 2028 (leap): every day belongs to its cycle, and when a cycle
      //    ends on day D, day D+1 starts a brand-new cycle on D+1 (0 gaps, 0 overlaps):
      for (final year in <int>[2026, 2028]) {
        for (final stmtDay in <int>[0, 1, 12, 15, 28, 29, 30, 31]) {
          final daysInYear = year == 2028 ? 366 : 365;
          CardCycleWindow? prev;
          for (var offset = 0; offset < daysInYear; offset++) {
            final dUtc = DateTime.utc(year, 1, 1 + offset);
            final day = DateTime(dUtc.year, dUtc.month, dUtc.day);
            final cycle = computeCardCycleForDate(
              statementDay: stmtDay,
              date: day,
            );
            expect(cycle.containsDate(day), isTrue);
            if (prev != null && cycle != prev) {
              expect(
                prev.cycleToKey,
                formatAccountDateKey(
                  DateTime.utc(day.year, day.month, day.day - 1),
                ),
              );
              expect(cycle.cycleFromKey, formatAccountDateKey(day));
            }
            prev = cycle;
          }
        }
      }
    });

    test('next statement date, "In 22 days." countdown, and explicit vs inferred (+20 days) pay-by dates', () {
      // Frame 486:34073: HDFC Regalia (statementDay: 12, dueDay: 2) on 21 Oct 2026:
      final regaliaExplicit = computeCardNextStatement(
        statementDay: 12,
        dueDay: 2,
        today: DateTime(2026, 10, 21),
      );
      expect(regaliaExplicit.nextStatementDateKey, '2026-11-12');
      expect(regaliaExplicit.nextStatementShortLabel, '12 Nov');
      expect(regaliaExplicit.listRowStatementLabel, 'Statement 12 Nov');
      expect(regaliaExplicit.daysUntil, 22);
      expect(regaliaExplicit.countdownLabel, 'In 22 days.');
      expect(regaliaExplicit.payBy.payByDateKey, '2026-12-02');
      expect(regaliaExplicit.payByLabel, 'Pay by 2 Dec');
      expect(regaliaExplicit.isDueDayInferred, isFalse);

      // Inferred +20 days when optional `dueDay` is null (`12 Nov + 20d = 2 Dec`):
      final regaliaInferred = computeCardNextStatement(
        statementDay: 12,
        dueDay: null,
        today: DateTime(2026, 10, 21),
      );
      expect(regaliaInferred.payBy.payByDateKey, '2026-12-02');
      expect(regaliaInferred.payByLabel, 'Pay by 2 Dec');
      expect(regaliaInferred.isDueDayInferred, isTrue);

      // Same-month pay-by when dueDay > statementDay (`stmt 8 Nov, due 26 -> 26 Nov`):
      final amazonIcici = computeCardNextStatement(
        statementDay: 8,
        dueDay: 26,
        today: DateTime(2026, 10, 21),
      );
      expect(amazonIcici.nextStatementDateKey, '2026-11-08');
      expect(amazonIcici.payBy.payByDateKey, '2026-11-26');
      expect(amazonIcici.isDueDayInferred, isFalse);

      // Short-month clamping on dueDay 31 / 0:
      final janStmtFebDue = computeCardPayByDate(
        statementDate: DateTime(2026, 1, 31),
        dueDay: 31,
      );
      expect(janStmtFebDue.payByDateKey, '2026-02-28');

      // Countdown edge cases (`In 1 day.` and `Today.`):
      expect(
        computeCardNextStatement(
          statementDay: 12,
          today: DateTime(2026, 11, 11),
        ).countdownLabel,
        'In 1 day.',
      );
      expect(
        computeCardNextStatement(
          statementDay: 12,
          today: DateTime(2026, 11, 12),
        ).countdownLabel,
        'Today.',
      );
    });

    test('statement "in" handles passed unchecked cycle, statement day not come yet, matches/off checks, off fix re-open, and stopped cards', () {
      final fixture = V3AccountFixtures.today();
      final regalia = fixture.accountById(V3AccountFixture.cardRegaliaId)!;

      // 1. Statement date 12 Oct passed on 21 Oct with no check -> `isIn == true`:
      final statusUnchecked = evaluateCardStatementIn(
        card: regalia,
        today: DateTime(2026, 10, 21),
        checks: const <LocalStatementCheck>[],
        expenses: fixture.expenses,
        subscriptions: fixture.subscriptions,
        payments: fixture.payments,
      );
      expect(statusUnchecked.isIn, isTrue);
      expect(statusUnchecked.statementOnKey, '2026-10-12');
      expect(statusUnchecked.reopenedAfterOffFix, isFalse);

      // 2. Statement day that has NOT come yet:
      //    (a) Newly added card on 15 Oct with statementDay 28 evaluated on 21 Oct:
      final futureStmtCard = LocalAccount(
        id: 'card_new_oct',
        homeId: V3AccountFixture.homeId,
        kind: AccountKind.card.wireValue,
        nickname: 'Axis Atlas',
        last4: '9012',
        ownerUserId: V3AccountFixture.viewerUserId,
        statementDay: 28,
        dueDay: 17,
        topUpDay: kDefaultBankTopUpDay,
        createdAt: DateTime.utc(2026, 10, 15, 10),
        createdBy: V3AccountFixture.viewerUserId,
        updatedAt: DateTime.utc(2026, 10, 15, 10),
        closedAt: null,
      );
      final notYetStatus = evaluateCardStatementIn(
        card: futureStmtCard,
        today: DateTime(2026, 10, 21),
        checks: const <LocalStatementCheck>[],
        expenses: const <LocalExpense>[],
        subscriptions: const <LocalSubscription>[],
      );
      expect(notYetStatus.isIn, isFalse);

      //    (b) On the statement day itself (`12 Oct` for a card created `1 Oct`),
      //        `12 Oct` has not strictly passed yet -> `isIn == false`:
      final created1Oct = regalia.copyWith(
        createdAt: DateTime.utc(2026, 10, 1, 9),
      );
      expect(
        isCardStatementIn(
          card: created1Oct,
          today: DateTime(2026, 10, 12),
          checks: const <LocalStatementCheck>[],
        ),
        isFalse,
      );

      // 3. Recorded `'matches'` check -> `isIn == false`:
      final matchesCheck = LocalStatementCheck(
        id: 'chk_matches',
        accountId: regalia.id,
        statementOn: '2026-10-12',
        cycleFrom: '2026-09-13',
        cycleTo: '2026-10-12',
        coveTotal: 26872,
        spendCount: 11,
        emiCount: 2,
        result: StatementCheckResult.matches.wireValue,
        checkedAt: DateTime.utc(2026, 10, 14, 10),
        checkedBy: V3AccountFixture.viewerUserId,
      );
      expect(
        isCardStatementIn(
          card: regalia,
          today: DateTime(2026, 10, 21),
          checks: <LocalStatementCheck>[matchesCheck],
          expenses: fixture.expenses,
        ),
        isFalse,
      );

      // 4. Recorded `'off'` check -> `isIn == false` until a newer linked spend
      //    is logged inside `13 Sep .. 12 Oct`, which re-opens `isIn == true`:
      final offCheck = matchesCheck.copyWith(
        result: StatementCheckResult.off.wireValue,
        checkedAt: DateTime.utc(2026, 10, 14, 10),
      );
      final beforeFix = evaluateCardStatementIn(
        card: regalia,
        today: DateTime(2026, 10, 21),
        checks: <LocalStatementCheck>[offCheck],
        expenses: fixture.expenses,
      );
      expect(beforeFix.isIn, isFalse);

      final missingSpend = LocalExpense(
        id: 'exp_missing_oct10',
        homeId: V3AccountFixture.homeId,
        title: 'Forgotten airport coffee',
        amount: 420.0,
        currency: 'INR',
        category: 'Eating out',
        paidBy: V3AccountFixture.viewerUserId,
        splitRatio: 0.5,
        expenseDate: DateTime(2026, 10, 10, 14),
        paymentMethod: 'card',
        isTransfer: false,
        createdAt: DateTime.utc(2026, 10, 15, 9), // > offCheck.checkedAt
        accountRef: regalia.id,
      );
      final afterFix = evaluateCardStatementIn(
        card: regalia,
        today: DateTime(2026, 10, 21),
        checks: <LocalStatementCheck>[offCheck],
        expenses: <LocalExpense>[...fixture.expenses, missingSpend],
      );
      expect(afterFix.isIn, isTrue);
      expect(afterFix.reopenedAfterOffFix, isTrue);

      // 5. Stopped card (`closedAt != null`) is never "in":
      final stoppedRegalia = regalia.copyWith(
        closedAt: Value<DateTime?>(DateTime.utc(2026, 10, 19)),
      );
      expect(
        isCardStatementIn(
          card: stoppedRegalia,
          today: DateTime(2026, 10, 21),
          checks: const <LocalStatementCheck>[],
        ),
        isFalse,
      );
    });

    test('card cycle total & counts match frame numbers in paise, exclude transfers/unlinked/skipped EMIs, and handle "Nothing yet"', () {
      final fixture = V3AccountFixtures.today();
      final regalia = fixture.accountById(V3AccountFixture.cardRegaliaId)!;

      // Frame 486:34128 (`13 Sep to 12 Oct`): ₹26,872 (`11 spends and 2 EMIs.`):
      final pastCycle = computeCardCycleForDate(
        statementDay: regalia.statementDay!,
        date: DateTime(2026, 10, 12),
      );
      final pastSummary = computeCardCycleSummary(
        card: regalia,
        cycle: pastCycle,
        expenses: fixture.expenses,
        subscriptions: fixture.subscriptions,
        payments: fixture.payments,
        today: fixture.now,
        homeCreatorId: fixture.home.createdBy,
      );
      expect(pastSummary.spendCount, 11);
      expect(pastSummary.emiCount, 2);
      expect(pastSummary.spendTotalPaise, 1812400); // ₹18,124
      expect(pastSummary.emiTotalPaise, 874800); // ₹4,999 + ₹3,749 = ₹8,748
      expect(pastSummary.totalPaise, 2687200); // ₹26,872
      expect(pastSummary.countsLabel, '11 spends and 2 EMIs.');
      expect(pastSummary.isNothingYet, isFalse);

      // Frame 486:34073 (`13 Oct to 12 Nov` as of 21 Oct): ₹17,039 (`4 spends and 2 EMIs.`):
      final currentCycle = computeCardCycleForDate(
        statementDay: regalia.statementDay!,
        date: fixture.now,
      );
      final currentSummary = computeCardCycleSummary(
        card: regalia,
        cycle: currentCycle,
        expenses: fixture.expenses,
        subscriptions: fixture.subscriptions,
        payments: fixture.payments,
        today: fixture.now,
        homeCreatorId: fixture.home.createdBy,
      );
      expect(currentSummary.spendCount, 4);
      expect(currentSummary.emiCount, 2);
      expect(currentSummary.spendTotalPaise, 829100); // ₹8,291
      expect(currentSummary.emiTotalPaise, 874800); // ₹8,748
      expect(currentSummary.totalPaise, 1703900); // ₹17,039
      expect(currentSummary.countsLabel, '4 spends and 2 EMIs.');

      // Transfers (`isTransfer: true`), skipped EMIs, and decimal paise precision:
      final transferRow = LocalExpense(
        id: 'exp_card_bill_transfer',
        homeId: V3AccountFixture.homeId,
        title: 'Card bill payment',
        amount: 26872.0,
        currency: 'INR',
        category: 'Settlement',
        paidBy: V3AccountFixture.viewerUserId,
        splitRatio: 0.0,
        expenseDate: DateTime(2026, 10, 15),
        paymentMethod: 'bank',
        isTransfer: true,
        createdAt: DateTime.utc(2026, 10, 15),
        accountRef: regalia.id,
      );
      final paiseA = transferRow.copyWith(
        id: 'exp_paise_a',
        amount: 0.10,
        isTransfer: false,
      );
      final paiseB = transferRow.copyWith(
        id: 'exp_paise_b',
        amount: 0.20,
        isTransfer: false,
      );
      final skippedFridgeEmi = LocalCommitmentPayment(
        id: 'skip_e8_nov',
        subscriptionId: 'e8',
        dueOn: '2026-11-12',
        state: CommitmentPaymentState.skipped.wireValue,
        paidOn: null,
        amount: null,
        source: CommitmentPaymentSource.exact.wireValue,
        markedBy: V3AccountFixture.viewerUserId,
        markedAt: DateTime.utc(2026, 10, 20),
      );
      final precisionSummary = computeCardCycleSummary(
        card: regalia,
        cycle: currentCycle,
        expenses: <LocalExpense>[transferRow, paiseA, paiseB],
        subscriptions: fixture.subscriptions,
        payments: <LocalCommitmentPayment>[...fixture.payments, skippedFridgeEmi],
        today: fixture.now,
        homeCreatorId: fixture.home.createdBy,
      );
      expect(precisionSummary.spendCount, 2);
      expect(precisionSummary.spendTotalPaise, 30); // exact 0.10 + 0.20 = 30 paise
      expect(precisionSummary.emiCount, 1); // only TV EMI ₹3,749 remains
      expect(precisionSummary.emiTotalPaise, 374900);

      // Card with zero spends and zero EMIs (`IndusInd ··6631` -> "Nothing yet"):
      final indusInd = fixture.accountById(V3AccountFixture.cardIndusIndId)!;
      final indusCycle = computeCardCycleForDate(
        statementDay: indusInd.statementDay!,
        date: fixture.now,
      );
      final indusSummary = computeCardCycleSummary(
        card: indusInd,
        cycle: indusCycle,
        expenses: fixture.expenses,
        subscriptions: fixture.subscriptions,
        payments: fixture.payments,
        today: fixture.now,
        homeCreatorId: fixture.home.createdBy,
      );
      expect(indusSummary.isNothingYet, isTrue);
      expect(indusSummary.totalPaise, 0);
      expect(indusSummary.countsLabel, 'Nothing yet.');
    });

    test('bank "Keep in here" sums auto bills, auto-debit EMIs and auto-debit SIPs (V3.6i), excludes manual bills, orders by date, computes dark days, and evaluates covered', () {
      final fixture = V3AccountFixtures.today();
      final bank7781 = fixture.accountById(V3AccountFixture.bank7781Id)!;

      // Verify all 19 LocalSubscriptions rows (`17` auto bills/subs/loans + `2` SIPs)
      // are linked to `bank_7781`, and since V3.6i `computeBankAutoDebitsForMonth`
      // also counts the 2 auto-debit SIPs (`sav_1 ₹15,000`, `sav_2 ₹10,000`):
      final linkedRowsCount = fixture.subscriptions
          .where((s) => s.accountRef == bank7781.id)
          .length;
      expect(linkedRowsCount, 19);

      final planMonth = resolveBankPlanningMonth(
        account: bank7781,
        subscriptions: fixture.subscriptions,
        payments: fixture.payments,
        today: fixture.now,
        homeCreatorId: fixture.home.createdBy,
      );
      expect(planMonth, '2026-11');

      final novSummary = computeBankAutoDebitsForMonth(
        account: bank7781,
        month: '2026-11',
        subscriptions: fixture.subscriptions,
        payments: fixture.payments,
        incomes: fixture.incomes,
        incomeAmounts: fixture.incomeAmounts,
        incomeReceipts: fixture.incomeReceipts,
        today: fixture.now,
        homeCreatorId: fixture.home.createdBy,
      );

      // 5 bank loans (₹56,380) + 7 auto bills (₹28,734) + 5 auto subs (₹4,345)
      // + 2 auto-debit SIPs (₹25,000) = ₹1,14,459 across 19 auto-debits (486:34200):
      expect(novSummary.autoDebitCount, 19);
      expect(novSummary.keepInHerePaise, 11445900);
      expect(novSummary.keepInHere, 114459.0);
      expect(novSummary.firstAutoDebitDateKey, '2026-11-01');
      expect(novSummary.byFirstAutoDebitLabel, 'By 1 Nov');
      final sipRows = novSummary.autoDebits
          .where((i) => i.isSip)
          .toList(growable: false);
      expect(
        sipRows.map((i) => i.subscription.id),
        <String>['sav_1', 'sav_2'],
      );
      expect(sipRows.every((i) => i.subtitle == 'SIP'), isTrue);
      expect(sipRows.every((i) => i.dueOn == '2026-11-25'), isTrue);
      expect(novSummary.autoDebits.last.subscription.id, 'sav_2');

      // Date order ascending, same-day ties broken by amount descending:
      expect(novSummary.autoDebits[0].subscription.name, 'Personal loan'); // 1 Nov, ₹12,350
      expect(novSummary.autoDebits[1].subscription.name, 'Renovation loan'); // 2 Nov, ₹12,000
      expect(novSummary.autoDebits[2].subscription.name, 'Car parking'); // 2 Nov, ₹2,500
      for (var i = 1; i < novSummary.autoDebits.length; i++) {
        final prev = novSummary.autoDebits[i - 1];
        final curr = novSummary.autoDebits[i];
        expect(prev.dueOn.compareTo(curr.dueOn) <= 0, isTrue);
        if (prev.dueOn == curr.dueOn) {
          expect(prev.amountPaise >= curr.amountPaise, isTrue);
        }
      }

      // Dark days & Monday-first calendar grid (`1 Nov 2026` is Sunday -> 6 empty cells;
      // day 25, the SIP day, is a dark day since V3.6i):
      expect(
        novSummary.darkDays,
        <int>[1, 2, 3, 4, 7, 9, 10, 11, 13, 14, 16, 19, 20, 22, 25],
      );
      expect(novSummary.calendar.days[24].totalPaise, 2500000); // ₹25,000
      expect(novSummary.calendar.daysInMonth, 30);
      expect(novSummary.calendar.leadingEmptyCells, 6);
      expect(novSummary.calendar.days[1].day, 2);
      expect(novSummary.calendar.days[1].isDarkDay, isTrue);
      expect(novSummary.calendar.days[1].autoDebitCount, 2);
      expect(novSummary.calendar.days[1].totalPaise, 1450000); // ₹14,500

      // Covered: salary `i1` (`dayOfMonth: 1`, `accountRef: bank_7781`) lands on
      // `2026-11-01` (`<= 2026-11-01` first auto-debit) -> `isCovered == true`:
      expect(novSummary.isCovered, isTrue);
      expect(novSummary.firstCoveringIncome?.income.id, 'i1');

      // Not covered when salary lands AFTER first auto-debit (`dayOfMonth: 5 > 1 Nov`):
      final lateSalaryIncomes = fixture.incomes
          .map(
            (inc) => inc.id == 'i1'
                ? inc.copyWith(dayOfMonth: const Value<int?>(5))
                : inc,
          )
          .toList(growable: false);
      final uncoveredLate = computeBankAutoDebitsForMonth(
        account: bank7781,
        month: '2026-11',
        subscriptions: fixture.subscriptions,
        payments: fixture.payments,
        incomes: lateSalaryIncomes,
        incomeAmounts: fixture.incomeAmounts,
        incomeReceipts: fixture.incomeReceipts,
        today: fixture.now,
        homeCreatorId: fixture.home.createdBy,
      );
      expect(uncoveredLate.isCovered, isFalse);

      // Not covered when salary is skipped in November:
      final skippedNovSalary = LocalIncomeReceipt(
        incomeId: 'i1',
        month: '2026-11',
        state: IncomeReceiptState.skipped.wireValue,
        landedOn: null,
        amount: null,
        markedBy: V3AccountFixture.viewerUserId,
        updatedAt: DateTime.utc(2026, 10, 28),
      );
      final uncoveredSkipped = computeBankAutoDebitsForMonth(
        account: bank7781,
        month: '2026-11',
        subscriptions: fixture.subscriptions,
        payments: fixture.payments,
        incomes: fixture.incomes,
        incomeAmounts: fixture.incomeAmounts,
        incomeReceipts: <LocalIncomeReceipt>[
          ...fixture.incomeReceipts,
          skippedNovSalary,
        ],
        today: fixture.now,
        homeCreatorId: fixture.home.createdBy,
      );
      expect(uncoveredSkipped.isCovered, isFalse);
    });
  });

  // ===========================================================================
  // 2. FOUR-DIGIT `last4` ENFORCEMENT AT EVERY LAYER (`V3.5a` item 1 & item 7)
  // ===========================================================================
  group('V3.5a item 1 & 7: strict four-digit last4 enforcement at every layer', () {
    test('validator, AccountsController, LocalStateStoreImpl, and SQLite CHECK constraint reject non-4-digit last4 strings', () async {
      const invalidSamples = <String>[
        '',
        '7',
        '123',
        '12345',
        '4821999912345678',
        '12a4',
        '··48',
        '••••',
        '-123',
      ];

      // Layer 1: pure validator
      expect(isValidAccountLast4('0000'), isTrue);
      expect(isValidAccountLast4(' 4821 '), isTrue);
      expect(validateAccountLast4(' 0079 '), '0079');
      for (final bad in invalidSamples) {
        expect(isValidAccountLast4(bad), isFalse, reason: 'Expected "$bad" invalid');
        expect(() => validateAccountLast4(bad), throwsArgumentError);
      }

      // Layer 2: AccountsController (`addAccount` & `editAccount`)
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await _seedHome(db);
      final keys = HomeKeyStore();
      final crypto = SodiumCryptoService();
      await keys.saveKey('home_1', crypto.generateHomeKey());
      final container = _buildContainer(db: db, keyStore: keys, crypto: crypto);
      addTearDown(container.dispose);

      final ctrl = container.read(accountsControllerProvider);
      for (final bad in invalidSamples) {
        await expectLater(
          () => ctrl.addAccount(
            kind: AccountKind.card,
            nickname: 'Bad Card',
            last4: bad,
            statementDay: 12,
          ),
          throwsArgumentError,
        );
      }
      expect(await db.getAccounts('home_1'), isEmpty);
      expect(await db.select(db.localOutboxEvents).get(), isEmpty);

      final good = await ctrl.addAccount(
        id: 'acc_valid_1',
        kind: AccountKind.card,
        nickname: 'HDFC Regalia',
        last4: '4821',
        statementDay: 12,
      );
      for (final bad in invalidSamples) {
        await expectLater(
          () => ctrl.editAccount(id: good.accountId, last4: bad),
          throwsArgumentError,
        );
      }
      expect((await db.getAccountById('acc_valid_1'))!.last4, '4821');

      // Layer 3: LocalStateStoreImpl (`account_added`, `account_updated`, `account_stopped`)
      final store = LocalStateStoreImpl(db);
      for (final bad in invalidSamples) {
        await store.applyEvent(
          eventId: 'evt_bad_add_$bad',
          homeId: 'home_1',
          eventType: AccountEventTypes.accountAdded,
          payload: <String, dynamic>{
            'id': 'acc_remote_bad',
            'home_id': 'home_1',
            'kind': 'card',
            'nickname': 'Remote Bad',
            'last4': bad,
            'owner_user_id': 'user_ancy',
            'statement_day': 10,
            'created_at': DateTime.utc(2026, 10, 21).toIso8601String(),
            'created_by': 'user_ancy',
            'updated_at': DateTime.utc(2026, 10, 21).toIso8601String(),
            'updated_by': 'user_ancy',
          },
          timestamp: DateTime.utc(2026, 10, 21),
          authorId: 'user_ancy',
        );
        await store.applyEvent(
          eventId: 'evt_bad_upd_$bad',
          homeId: 'home_1',
          eventType: AccountEventTypes.accountUpdated,
          payload: <String, dynamic>{
            'id': 'acc_valid_1',
            'home_id': 'home_1',
            'kind': 'card',
            'nickname': 'HDFC Regalia',
            'last4': bad,
            'owner_user_id': 'user_saba',
            'statement_day': 12,
            'created_at': DateTime.utc(2026, 10, 21).toIso8601String(),
            'created_by': 'user_saba',
            'updated_at': DateTime.utc(2026, 10, 22).toIso8601String(),
            'updated_by': 'user_ancy',
          },
          timestamp: DateTime.utc(2026, 10, 22),
          authorId: 'user_ancy',
        );
      }
      expect(await db.getAccountById('acc_remote_bad'), isNull);
      expect((await db.getAccountById('acc_valid_1'))!.last4, '4821');

      // Layer 4: SQLite `CHECK (last4 GLOB '[0-9][0-9][0-9][0-9]')`
      await expectLater(
        () => db.customStatement(
          "INSERT INTO local_accounts (id, home_id, kind, nickname, last4, owner_user_id, top_up_day, created_at, created_by, updated_at) "
          "VALUES ('sql_bad', 'home_1', 'bank', 'SQL Bad', '4821999912345678', 'user_saba', 28, 1700000000, 'user_saba', 1700000000)",
        ),
        throwsA(isA<SqliteException>()),
      );
    });
  });

  // ===========================================================================
  // 3. WRITING, LINK/UNLINK, STOP TRACKING & DELETE, EMI OFFER, STATEMENT CHECK
  // ===========================================================================
  group('V3.5a item 3 & 7: writing, linking/unlinking, stop tracking, delete rules, EMI offer, and statement check', () {
    test('add, edit, link/unlink (spend, bill, loan, income), private-path zero-outbox invariant, stop tracking vs delete rules, and Undo', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await _seedHome(db);
      final keys = HomeKeyStore();
      final crypto = SodiumCryptoService();
      await keys.saveKey('home_1', crypto.generateHomeKey());
      final container = _buildContainer(db: db, keyStore: keys, crypto: crypto);
      addTearDown(container.dispose);

      final acctCtrl = container.read(accountsControllerProvider);
      final expCtrl = container.read(expenseControllerProvider);
      final commCtrl = container.read(commitmentsControllerProvider);
      final incCtrl = container.read(incomeControllerProvider);

      // 1. Add bank & card, edit, and undo edit:
      final bankRes = await acctCtrl.addAccount(
        id: 'bank_main',
        kind: AccountKind.bank,
        nickname: 'Bank',
        last4: '7781',
        nowOverride: DateTime.utc(2026, 10, 1, 9),
      );
      expect((await db.getAccountById(bankRes.accountId))!.topUpDay, 28);

      final cardRes = await acctCtrl.addAccount(
        id: 'card_regalia',
        kind: AccountKind.card,
        nickname: 'HDFC Regalia',
        last4: '4821',
        statementDay: 12,
        dueDay: 2,
        nowOverride: DateTime.utc(2026, 10, 1, 9, 5),
      );
      final editCard = await acctCtrl.editAccount(
        id: cardRes.accountId,
        nickname: 'HDFC Infinia',
        statementDay: kCardStatementLastDay,
        clearDueDay: true,
        nowOverride: DateTime.utc(2026, 10, 2, 10),
      );
      final afterEdit = await db.getAccountById('card_regalia');
      expect(afterEdit!.nickname, 'HDFC Infinia');
      expect(afterEdit.statementDay, 0);
      expect(afterEdit.dueDay, isNull);
      await editCard.undo();
      final afterUndoEdit = await db.getAccountById('card_regalia');
      expect(afterUndoEdit!.nickname, 'HDFC Regalia');
      expect(afterUndoEdit.statementDay, 12);
      expect(afterUndoEdit.dueDay, 2);

      // 2. Link & unlink a SPEND (shared + private-to-me):
      final expSharedId = await expCtrl.logExpense(
        title: 'Whole Foods',
        amount: 2450,
        category: 'Groceries',
        paidBy: 'user_saba',
        expenseDate: DateTime(2026, 10, 18),
        paymentMethod: 'card',
      );
      final linkSpend = await acctCtrl.linkSpendAccount(
        expenseId: expSharedId,
        accountId: 'card_regalia',
      );
      expect((await db.getExpenseById(expSharedId))!.accountRef, 'card_regalia');
      final unlinkSpend = await acctCtrl.unlinkSpendAccount(
        expenseId: expSharedId,
      );
      expect((await db.getExpenseById(expSharedId))!.accountRef, isNull);
      await unlinkSpend.undo();
      expect((await db.getExpenseById(expSharedId))!.accountRef, 'card_regalia');
      await linkSpend.undo();
      expect((await db.getExpenseById(expSharedId))!.accountRef, isNull);
      // Relink for stop-tracking verification below:
      await acctCtrl.linkSpendAccount(
        expenseId: expSharedId,
        accountId: 'card_regalia',
      );

      // Private spend (`visibility: ExpenseVisibility.privateToMe`) links &
      // unlinks locally with 0 outbox events:
      final outboxCountBeforePrivate =
          (await db.select(db.localOutboxEvents).get()).length;
      final expPrivId = await expCtrl.logExpense(
        title: 'Surprise gift',
        amount: 1800,
        category: 'Gifts',
        paidBy: 'user_saba',
        expenseDate: DateTime(2026, 10, 19),
        visibility: ExpenseVisibility.privateToMe,
        accountRef: 'card_regalia',
      );
      expect((await db.getExpenseById(expPrivId))!.accountRef, 'card_regalia');
      await acctCtrl.unlinkSpendAccount(expenseId: expPrivId);
      expect((await db.getExpenseById(expPrivId))!.accountRef, isNull);
      expect(
        (await db.select(db.localOutboxEvents).get()).length,
        outboxCountBeforePrivate,
      );

      // 3. Link & unlink a BILL (`auto` requires bank; `manual` accepts card or bank):
      await commCtrl.addBill(
        id: 'bill_auto_elec',
        name: 'Electricity',
        amount: 5736,
        dueDay: 14,
        nextBillingDate: DateTime(2026, 11, 14),
        markedHow: CommitmentMarkedHow.auto,
      );
      await expectLater(
        () => acctCtrl.linkBillAccount(
          subscriptionId: 'bill_auto_elec',
          accountId: 'card_regalia',
        ),
        throwsArgumentError,
      );
      final linkAutoBill = await acctCtrl.linkBillAccount(
        subscriptionId: 'bill_auto_elec',
        accountId: 'bank_main',
      );
      expect(
        (await db.getSubscriptionById('bill_auto_elec'))!.accountRef,
        'bank_main',
      );

      await commCtrl.addBill(
        id: 'bill_manual_wifi',
        name: 'Home Wi-Fi',
        amount: 1178,
        dueDay: 5,
        nextBillingDate: DateTime(2026, 11, 5),
        markedHow: CommitmentMarkedHow.manual,
      );
      await acctCtrl.linkBillAccount(
        subscriptionId: 'bill_manual_wifi',
        accountId: 'card_regalia',
      );
      expect(
        (await db.getSubscriptionById('bill_manual_wifi'))!.accountRef,
        'card_regalia',
      );
      final unlinkManualBill = await acctCtrl.unlinkBillAccount(
        subscriptionId: 'bill_manual_wifi',
      );
      expect(
        (await db.getSubscriptionById('bill_manual_wifi'))!.accountRef,
        isNull,
      );
      await unlinkManualBill.undo();
      expect(
        (await db.getSubscriptionById('bill_manual_wifi'))!.accountRef,
        'card_regalia',
      );
      await acctCtrl.unlinkBillAccount(subscriptionId: 'bill_manual_wifi');

      // 4. Link & unlink LOANS (`card_emi` -> card only; `bank` -> bank only):
      await commCtrl.addLoan(
        id: 'loan_card_fridge',
        name: 'Fridge EMI',
        loanType: CommitmentLoanType.cardEmi,
        lender: 'HDFC card',
        amount: 4999,
        dueDay: 12,
        nextBillingDate: DateTime(2026, 11, 12),
        totalInstallments: 12,
        paidInstallments: 6,
      );
      await expectLater(
        () => acctCtrl.linkLoanAccount(
          subscriptionId: 'loan_card_fridge',
          accountId: 'bank_main',
        ),
        throwsArgumentError,
      );
      await acctCtrl.linkLoanAccount(
        subscriptionId: 'loan_card_fridge',
        accountId: 'card_regalia',
      );

      await commCtrl.addLoan(
        id: 'loan_bank_personal',
        name: 'Personal loan',
        loanType: CommitmentLoanType.bank,
        lender: 'HDFC',
        amount: 12350,
        dueDay: 1,
        nextBillingDate: DateTime(2026, 11, 1),
        totalInstallments: 36,
        paidInstallments: 22,
      );
      await expectLater(
        () => acctCtrl.linkLoanAccount(
          subscriptionId: 'loan_bank_personal',
          accountId: 'card_regalia',
        ),
        throwsArgumentError,
      );
      await acctCtrl.linkLoanAccount(
        subscriptionId: 'loan_bank_personal',
        accountId: 'bank_main',
      );

      // 5. Link & unlink an INCOME (`Goes into` -> bank only):
      final incRes = await incCtrl.addMonthlyIncome(
        name: 'Salary',
        amount: 185000,
        dayOfMonth: 1,
        whoUserId: 'user_saba',
        startsOn: '2026-06-01',
      );
      await expectLater(
        () => acctCtrl.linkIncomeAccount(
          incomeId: incRes.incomeId,
          accountId: 'card_regalia',
        ),
        throwsArgumentError,
      );
      await acctCtrl.linkIncomeAccount(
        incomeId: incRes.incomeId,
        accountId: 'bank_main',
      );
      expect((await db.getIncome(incRes.incomeId))!.accountRef, 'bank_main');

      // 6. Delete vs Stop tracking (`V3.5a` item 3):
      //    `bank_main` has 1 bill, 1 loan, and 1 income linked -> `deleteAccount`
      //    MUST refuse to delete, emit 0 outbox events, and offer stop tracking!
      final outboxBeforeBlockedDelete =
          (await db.select(db.localOutboxEvents).get()).length;
      final blockedDel = await acctCtrl.deleteAccount(id: 'bank_main');
      expect(blockedDel.didDelete, isFalse);
      expect(blockedDel.shouldOfferStopTracking, isTrue);
      expect(blockedDel.linkCounts.billCount, 1);
      expect(blockedDel.linkCounts.loanCount, 1);
      expect(blockedDel.linkCounts.incomeCount, 1);
      expect(blockedDel.linkCounts.totalCount, 3);
      expect(await db.getAccountById('bank_main'), isNotNull);
      expect(
        (await db.select(db.localOutboxEvents).get()).length,
        outboxBeforeBlockedDelete,
      );

      //    Choosing `stopTrackingInstead()` sets `closedAt`, keeps `accountRef`
      //    on every linked record, and shows the account as stopped when selected:
      final stopRes = await blockedDel.stopTrackingInstead(
        nowOverride: DateTime.utc(2026, 10, 21, 12),
      );
      final stoppedBank = await db.getAccountById('bank_main');
      expect(stoppedBank!.closedAt, isNotNull);
      expect(
        (await db.getSubscriptionById('bill_auto_elec'))!.accountRef,
        'bank_main',
      );
      expect(
        (await db.getSubscriptionById('loan_bank_personal'))!.accountRef,
        'bank_main',
      );
      expect((await db.getIncome(incRes.incomeId))!.accountRef, 'bank_main');

      final allAccountsNow = await db.getAccounts('home_1');
      final newIncomeChips = buildAccountChipsForPlace(
        place: AccountChipPlace.income,
        accounts: allAccountsNow,
        selectedAccountId: null,
      );
      // Unselected stopped bank is hidden from new-record chips, leaving only `+ Add account`:
      expect(newIncomeChips, hasLength(1));
      expect(newIncomeChips.single.isAddAccountChip, isTrue);

      final linkedIncomeChips = buildAccountChipsForPlace(
        place: AccountChipPlace.income,
        accounts: allAccountsNow,
        selectedAccountId: 'bank_main',
      );
      // Editing a linked record still shows its stopped account chip (`isStopped == true`):
      expect(linkedIncomeChips, hasLength(2));
      expect(linkedIncomeChips.first.account?.id, 'bank_main');
      expect(linkedIncomeChips.first.isStopped, isTrue);
      expect(linkedIncomeChips.first.isSelected, isTrue);
      expect(
        linkedIncomeChips.first.semanticsLabel,
        'Bank, ending 7781, stopped, selected',
      );
      expect(linkedIncomeChips.last.isAddAccountChip, isTrue);

      await stopRes.undo();
      expect((await db.getAccountById('bank_main'))!.closedAt, isNull);

      //    Unlink all 3 records from `bank_main`, then `deleteAccount` succeeds
      //    and `.undo()` restores it:
      await linkAutoBill.undo();
      await acctCtrl.unlinkLoanAccount(subscriptionId: 'loan_bank_personal');
      await acctCtrl.unlinkIncomeAccount(incomeId: incRes.incomeId);

      final cleanDelete = await acctCtrl.deleteAccount(id: 'bank_main');
      expect(cleanDelete.didDelete, isTrue);
      expect(await db.getAccountById('bank_main'), isNull);
      expect(await db.isTombstoned(accountTombstoneId('bank_main')), isTrue);

      await cleanDelete.undo();
      expect((await db.getAccountById('bank_main'))!.last4, '7781');
    });

    test('"Link N EMIs to <card>?" offer matches brand & owner without auto-linking, links only when told, and supports Undo', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await _seedHome(db);
      final keys = HomeKeyStore();
      final crypto = SodiumCryptoService();
      await keys.saveKey('home_1', crypto.generateHomeKey());
      final container = _buildContainer(db: db, keyStore: keys, crypto: crypto);
      addTearDown(container.dispose);

      final commCtrl = container.read(commitmentsControllerProvider);
      final acctCtrl = container.read(accountsControllerProvider);

      // Seed unlinked card EMIs matching the household fixture:
      // - `e7` (`iPhone EMI`, `Amex card`, You) & `e13` (`Watch EMI`, `Amex card`, You)
      // - `e8` (`Fridge EMI`, `HDFC card`, You) & `e11` (`TV EMI`, `HDFC card`, You)
      // - `e19` (`Phone EMI`, `HDFC card`, Ancy)
      await commCtrl.addLoan(
        id: 'e7',
        name: 'iPhone EMI',
        loanType: CommitmentLoanType.cardEmi,
        lender: 'Amex card',
        amount: 5000,
        dueDay: 18,
        nextBillingDate: DateTime(2026, 11, 18),
        totalInstallments: 24,
        paidInstallments: 9,
        whoPays: CommitmentWhoPays.you,
      );
      await commCtrl.addLoan(
        id: 'e13',
        name: 'Watch EMI',
        loanType: CommitmentLoanType.cardEmi,
        lender: 'Amex card',
        amount: 3000,
        dueDay: 18,
        nextBillingDate: DateTime(2026, 11, 18),
        totalInstallments: 18,
        paidInstallments: 3,
        whoPays: CommitmentWhoPays.you,
      );
      await commCtrl.addLoan(
        id: 'e8',
        name: 'Fridge EMI',
        loanType: CommitmentLoanType.cardEmi,
        lender: 'HDFC card',
        amount: 4999,
        dueDay: 12,
        nextBillingDate: DateTime(2026, 11, 12),
        totalInstallments: 12,
        paidInstallments: 6,
        whoPays: CommitmentWhoPays.you,
      );
      await commCtrl.addLoan(
        id: 'e11',
        name: 'TV EMI',
        loanType: CommitmentLoanType.cardEmi,
        lender: 'HDFC card',
        amount: 3749,
        dueDay: 12,
        nextBillingDate: DateTime(2026, 11, 12),
        totalInstallments: 12,
        paidInstallments: 6,
        whoPays: CommitmentWhoPays.you,
      );
      await commCtrl.addLoan(
        id: 'e19',
        name: 'Phone EMI',
        loanType: CommitmentLoanType.cardEmi,
        lender: 'HDFC card',
        amount: 2499,
        dueDay: 5,
        nextBillingDate: DateTime(2026, 11, 5),
        totalInstallments: 12,
        paidInstallments: 4,
        whoPays: CommitmentWhoPays.ancy,
      );

      // 1. Adding `Amex` returns `"Link 2 EMIs to Amex?"` WITHOUT linking `e7` or `e13`:
      final amexRes = await acctCtrl.addAccount(
        id: 'k2',
        kind: AccountKind.card,
        nickname: 'Amex',
        last4: '1009',
        statementDay: 18,
        dueDay: 7,
      );
      expect(amexRes.emiLinkOffer, isNotNull);
      expect(amexRes.emiLinkOffer!.promptTitle, 'Link 2 EMIs to Amex?');
      expect(amexRes.emiLinkOffer!.subscriptionIds, <String>['e7', 'e13']);
      expect((await db.getSubscriptionById('e7'))!.accountRef, isNull);
      expect((await db.getSubscriptionById('e13'))!.accountRef, isNull);

      // 2. Confirming `acceptEmiLinkOffer` links both EMIs; `.undo()` unlinks both:
      final batchLink = await acctCtrl.acceptEmiLinkOffer(cardAccountId: 'k2');
      expect(batchLink.linkedSubscriptionIds, <String>['e7', 'e13']);
      expect((await db.getSubscriptionById('e7'))!.accountRef, 'k2');
      expect((await db.getSubscriptionById('e13'))!.accountRef, 'k2');

      await batchLink.undo();
      expect((await db.getSubscriptionById('e7'))!.accountRef, isNull);
      expect((await db.getSubscriptionById('e13'))!.accountRef, isNull);

      // 3. Owner disambiguation: adding your `HDFC Regalia` offers only `e8` & `e11`
      //    (excluding Ancy's `e19`), while adding Ancy's `HDFC Millennia` offers only `e19`:
      final regaliaRes = await acctCtrl.addAccount(
        id: 'k1',
        kind: AccountKind.card,
        nickname: 'HDFC Regalia',
        last4: '4821',
        ownerUserId: 'user_saba',
        statementDay: 12,
      );
      expect(regaliaRes.emiLinkOffer!.subscriptionIds, <String>['e8', 'e11']);

      final millenniaRes = await acctCtrl.addAccount(
        id: 'k5',
        kind: AccountKind.card,
        nickname: 'HDFC Millennia',
        last4: '2207',
        ownerUserId: 'user_ancy',
        statementDay: 5,
      );
      expect(millenniaRes.emiLinkOffer!.promptTitle, 'Link 1 EMI to HDFC Millennia?');
      expect(millenniaRes.emiLinkOffer!.subscriptionIds, <String>['e19']);
    });

    test('recordStatementCheck snapshots cycle totals & counts, enforces UNIQUE(accountId, statementOn), and supports Undo', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await _seedHome(db);
      final keys = HomeKeyStore();
      final crypto = SodiumCryptoService();
      await keys.saveKey('home_1', crypto.generateHomeKey());
      final container = _buildContainer(db: db, keyStore: keys, crypto: crypto);
      addTearDown(container.dispose);

      final acctCtrl = container.read(accountsControllerProvider);
      final expCtrl = container.read(expenseControllerProvider);
      final commCtrl = container.read(commitmentsControllerProvider);

      await withClock(Clock.fixed(DateTime(2026, 10, 21, 18)), () async {
        await acctCtrl.addAccount(
          id: 'k1',
          kind: AccountKind.card,
          nickname: 'HDFC Regalia',
          last4: '4821',
          statementDay: 12,
          dueDay: 2,
          nowOverride: DateTime.utc(2026, 6, 1, 9),
        );
        await expCtrl.logExpense(
          title: 'Amazon Fresh',
          amount: 2150,
          category: 'Groceries',
          paidBy: 'user_saba',
          expenseDate: DateTime(2026, 10, 3),
          paymentMethod: 'card',
          accountRef: 'k1',
        );
        await commCtrl.addLoan(
          id: 'e8',
          name: 'Fridge EMI',
          loanType: CommitmentLoanType.cardEmi,
          lender: 'HDFC card',
          amount: 4999,
          dueDay: 12,
          nextBillingDate: DateTime(2026, 11, 12),
          totalInstallments: 12,
          paidInstallments: 6,
          firstEmiMonth: '2026-05',
          accountRef: 'k1',
        );

        // 1. Record `'off'` check on `2026-10-12` (`13 Sep to 12 Oct`):
        final checkOff = await acctCtrl.recordStatementCheck(
          id: 'chk_1',
          accountId: 'k1',
          result: StatementCheckResult.off,
        );
        expect(checkOff.statementOn, '2026-10-12');
        final storedOff = await db.getStatementCheckByStatementOn('k1', '2026-10-12');
        expect(storedOff, isNotNull);
        expect(storedOff!.cycleFrom, '2026-09-13');
        expect(storedOff.cycleTo, '2026-10-12');
        expect(storedOff.coveTotal, 7149.0); // ₹2,150 + ₹4,999
        expect(storedOff.spendCount, 1);
        expect(storedOff.emiCount, 1);
        expect(storedOff.result, 'off');

        // 2. Re-record `'matches'` on the same `(accountId, statementOn)` ->
        //    updates in place (still 1 row) and `.undo()` restores `'off'`:
        final checkMatches = await acctCtrl.recordStatementCheck(
          accountId: 'k1',
          statementOn: '2026-10-12',
          result: StatementCheckResult.matches,
        );
        expect(await db.getStatementChecks('k1'), hasLength(1));
        expect(
          (await db.getStatementCheckByStatementOn('k1', '2026-10-12'))!.result,
          'matches',
        );

        await checkMatches.undo();
        expect(
          (await db.getStatementCheckByStatementOn('k1', '2026-10-12'))!.result,
          'off',
        );

        // 3. Undoing the initial check removes the row and records a tombstone:
        await checkOff.undo();
        expect(await db.getStatementChecks('k1'), isEmpty);
        expect(
          await db.isTombstoned(statementCheckTombstoneId('k1', '2026-10-12')),
          isTrue,
        );
      });
    });
  });

  // ===========================================================================
  // 4. SYNC OUTBOX, BACKUP, TWO-DEVICE MERGE & v17 PHONE RECEIVING v18 EVENTS
  // ===========================================================================
  group('V3.5a items 4, 5 & 7: sync outbox, backup round-trip, two-device LWW merge, and v17 phone receiving v18 events', () {
    test('outbox AEAD round-trip encrypts & projects account_added, account_updated, account_stopped, account_deleted, statement_checked, and account_ref links cleanly', () async {
      final dbA = AppDatabase(NativeDatabase.memory());
      final dbB = AppDatabase(NativeDatabase.memory());
      addTearDown(dbA.close);
      addTearDown(dbB.close);
      await _seedHome(dbA);
      await _seedHome(dbB);

      final crypto = SodiumCryptoService();
      final sharedKey = crypto.generateHomeKey();
      final keysA = HomeKeyStore();
      await keysA.saveKey('home_1', sharedKey);

      final containerA = _buildContainer(
        db: dbA,
        keyStore: keysA,
        crypto: crypto,
        userId: 'user_saba',
      );
      addTearDown(containerA.dispose);

      final acctCtrl = containerA.read(accountsControllerProvider);
      final expCtrl = containerA.read(expenseControllerProvider);

      await acctCtrl.addAccount(
        id: 'card_sync_1',
        kind: AccountKind.card,
        nickname: 'HDFC Regalia',
        last4: '4821',
        statementDay: 12,
        dueDay: 2,
        nowOverride: DateTime.utc(2026, 9, 1, 9),
      );
      await acctCtrl.editAccount(
        id: 'card_sync_1',
        nickname: 'Regalia Gold',
        nowOverride: DateTime.utc(2026, 9, 2, 9),
      );
      final expSyncId = await expCtrl.logExpense(
        title: 'Blue Tokai',
        amount: 640,
        category: 'Eating out',
        paidBy: 'user_saba',
        expenseDate: DateTime(2026, 10, 5),
        paymentMethod: 'card',
        accountRef: 'card_sync_1',
      );
      await acctCtrl.recordStatementCheck(
        id: 'chk_sync_1',
        accountId: 'card_sync_1',
        statementOn: '2026-10-12',
        result: StatementCheckResult.matches,
        nowOverride: DateTime.utc(2026, 10, 14, 18),
      );
      await acctCtrl.stopTrackingAccount(
        id: 'card_sync_1',
        nowOverride: DateTime.utc(2026, 10, 20, 10),
      );
      await acctCtrl.addAccount(
        id: 'bank_temp_1',
        kind: AccountKind.bank,
        nickname: 'Old Bank',
        last4: '1122',
        nowOverride: DateTime.utc(2026, 10, 20, 11),
      );
      await acctCtrl.deleteAccount(
        id: 'bank_temp_1',
        nowOverride: DateTime.utc(2026, 10, 20, 12),
      );

      final outboxA = await (dbA.select(dbA.localOutboxEvents)
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .get();
      expect(
        outboxA.map((e) => e.eventType).toSet(),
        containsAll(<String>[
          AccountEventTypes.accountAdded,
          AccountEventTypes.accountUpdated,
          AccountEventTypes.accountStopped,
          AccountEventTypes.accountDeleted,
          AccountEventTypes.statementChecked,
          'expense_logged',
        ]),
      );

      // Decrypt and apply every outbox event onto Device B's LocalStateStoreImpl:
      final storeB = LocalStateStoreImpl(dbB);
      for (final row in outboxA) {
        final enc = crypto.deserializeFromTransportString(row.encryptedPayload);
        final plain = await crypto.decrypt(payload: enc, homeKey: sharedKey);
        await storeB.applyEvent(
          eventId: row.id,
          homeId: row.homeId,
          eventType: row.eventType,
          payload: jsonDecode(plain) as Map<String, dynamic>,
          timestamp: row.createdAt,
          authorId: row.actorId,
        );
      }

      final syncedCardB = await dbB.getAccountById('card_sync_1');
      expect(syncedCardB, isNotNull);
      expect(syncedCardB!.nickname, 'Regalia Gold');
      expect(syncedCardB.last4, '4821');
      expect(syncedCardB.closedAt, isNotNull);
      expect(await dbB.getAccountById('bank_temp_1'), isNull);
      expect(await dbB.isTombstoned(accountTombstoneId('bank_temp_1')), isTrue);

      final syncedExpB = await dbB.getExpenseById(expSyncId);
      expect(syncedExpB!.accountRef, 'card_sync_1');

      final syncedCheckB =
          await dbB.getStatementCheckByStatementOn('card_sync_1', '2026-10-12');
      expect(syncedCheckB, isNotNull);
      expect(syncedCheckB!.coveTotal, 640.0);
      expect(syncedCheckB.result, 'matches');
      final appliedRowB = await (dbB.select(dbB.localAppliedEvents)
            ..where((t) => t.id.equals(outboxA.last.id)))
          .getSingleOrNull();
      expect(appliedRowB, isNotNull);
    });

    test('encrypted .covebackup round-trip preserves v18 accounts, statement checks & accountRef, and v18 backup on v17 build throws BackupFormatException cleanly', () async {
      final srcDb = AppDatabase(NativeDatabase.memory());
      addTearDown(srcDb.close);
      await _seedHome(srcDb);
      final srcKeys = HomeKeyStore();
      final crypto = SodiumCryptoService();
      final homeKey = crypto.generateHomeKey();
      await srcKeys.saveKey('home_1', homeKey);

      final container = _buildContainer(
        db: srcDb,
        keyStore: srcKeys,
        crypto: crypto,
      );
      addTearDown(container.dispose);

      final acctCtrl = container.read(accountsControllerProvider);
      final expCtrl = container.read(expenseControllerProvider);
      await acctCtrl.addAccount(
        id: 'bank_7781',
        kind: AccountKind.bank,
        nickname: 'Bank',
        last4: '7781',
        nowOverride: DateTime.utc(2026, 6, 1),
      );
      await acctCtrl.addAccount(
        id: 'k1',
        kind: AccountKind.card,
        nickname: 'HDFC Regalia',
        last4: '4821',
        statementDay: 12,
        dueDay: 2,
        nowOverride: DateTime.utc(2026, 6, 1),
      );
      final expBkpId = await expCtrl.logExpense(
        title: 'Flight tickets',
        amount: 14200,
        category: 'Travel',
        paidBy: 'user_saba',
        expenseDate: DateTime(2026, 10, 4),
        paymentMethod: 'card',
        accountRef: 'k1',
      );
      await acctCtrl.recordStatementCheck(
        id: 'chk_bkp_1',
        accountId: 'k1',
        statementOn: '2026-10-12',
        result: StatementCheckResult.matches,
        nowOverride: DateTime.utc(2026, 10, 15),
      );

      final srcService = BackupSnapshotService(db: srcDb, keyStore: srcKeys);
      final payload = await srcService.export();
      expect(payload['schemaVersion'], AppDatabase.currentSchemaVersion);

      final fastKdf = BackupKdfParams(
        salt: BackupCrypto.randomBytes(BackupKdfParams.saltLength),
        memoryKiB: 64,
        iterations: 1,
        parallelism: 1,
      );
      const passphrase = 'correct-horse-battery-staple';
      final kek = await BackupCrypto.deriveKey(passphrase, fastKdf);
      final sealedBytes = BackupCrypto.seal(
        payload: payload,
        kek: kek,
        kdf: fastKdf,
        schemaVersion: AppDatabase.currentSchemaVersion,
        appVersion: '3.0.0-alpha.4+6',
      );

      // 1. Restore onto a fresh database:
      final opened = await BackupCrypto.open(
        envelopeBytes: sealedBytes,
        passphrase: passphrase,
      );
      expect(opened.envelope.schemaVersion, AppDatabase.currentSchemaVersion);

      FlutterSecureStorage.setMockInitialValues(<String, String>{});
      final dstDb = AppDatabase(NativeDatabase.memory());
      addTearDown(dstDb.close);
      final dstKeys = HomeKeyStore();
      final dstService = BackupSnapshotService(db: dstDb, keyStore: dstKeys);
      await dstService.restore(opened.payload);

      expect(BackupSnapshotService.homeIdsIn(opened.payload), <String>['home_1']);
      expect(await dstDb.getAccounts('home_1'), hasLength(2));
      expect((await dstDb.getExpenseById(expBkpId))!.accountRef, 'k1');
      final restoredCheck =
          await dstDb.getStatementCheckByStatementOn('k1', '2026-10-12');
      expect(restoredCheck!.coveTotal, 14200.0);
      expect(restoredCheck.result, 'matches');
      expect(await dstKeys.getKey('home_1'), equals(homeKey));

      // 2. Restore the same v18 backup onto a v17 build (`schemaVersion == 17`):
      //    throws `BackupFormatException` BEFORE touching existing v17 rows!
      final schema17 = await verifier.schemaAt(17);
      final rawV17 = v17.DatabaseAtV17(schema17.newConnection());
      await rawV17.into(rawV17.localHomes).insert(
            v17.LocalHomesCompanion.insert(
              id: 'existing_v17_home',
              name: 'Untouched V17 Home',
              createdAt: 1700000000,
              createdBy: 'user_ancy',
            ),
          );
      await rawV17.close();

      final simV17Db = _SimulatedAppDatabaseAtV17(schema17.newConnection());
      addTearDown(simV17Db.close);
      final v17BackupService = BackupSnapshotService(
        db: simV17Db,
        keyStore: HomeKeyStore(),
      );
      await expectLater(
        () => v17BackupService.restore(opened.payload),
        throwsA(isA<BackupFormatException>()),
      );
      final survivingHomes = await simV17Db.select(simV17Db.localHomes).get();
      expect(survivingHomes.single.id, 'existing_v17_home');
    });

    test('two-device concurrent offline edits & statement checks arriving in opposite orders converge identically via LWW and tombstones', () async {
      final db1 = AppDatabase(NativeDatabase.memory());
      final db2 = AppDatabase(NativeDatabase.memory());
      addTearDown(db1.close);
      addTearDown(db2.close);
      await _seedHome(db1);
      await _seedHome(db2);
      final store1 = LocalStateStoreImpl(db1);
      final store2 = LocalStateStoreImpl(db2);

      final t0 = DateTime.utc(2026, 10, 1, 9);
      final tEarly = DateTime.utc(2026, 10, 14, 10, 0);
      final tLate = DateTime.utc(2026, 10, 14, 10, 5);

      final addPayload = <String, dynamic>{
        'id': 'k1',
        'home_id': 'home_1',
        'kind': 'card',
        'nickname': 'HDFC Regalia',
        'last4': '4821',
        'owner_user_id': 'user_saba',
        'statement_day': 12,
        'due_day': 2,
        'top_up_day': 28,
        'created_at': t0.toIso8601String(),
        'created_by': 'user_saba',
        'updated_at': t0.toIso8601String(),
        'updated_by': 'user_saba',
      };
      for (final s in <LocalStateStoreImpl>[store1, store2]) {
        await s.applyEvent(
          eventId: 'evt_add_k1',
          homeId: 'home_1',
          eventType: AccountEventTypes.accountAdded,
          payload: addPayload,
          timestamp: t0,
          authorId: 'user_saba',
        );
      }

      // Saba edits nickname at tEarly; Ancy edits due_day & nickname at tLate:
      final editSaba = <String, dynamic>{
        ...addPayload,
        'nickname': 'Saba Regalia',
        'updated_at': tEarly.toIso8601String(),
        'updated_by': 'user_saba',
      };
      final editAncy = <String, dynamic>{
        ...addPayload,
        'nickname': 'Household Regalia',
        'due_day': 4,
        'updated_at': tLate.toIso8601String(),
        'updated_by': 'user_ancy',
      };

      // Concurrent offline statement checks on `(k1, 2026-10-12)` with DIFFERENT UUIDs:
      final checkSabaOff = <String, dynamic>{
        'id': 'uuid_check_saba',
        'home_id': 'home_1',
        'account_id': 'k1',
        'statement_on': '2026-10-12',
        'cycle_from': '2026-09-13',
        'cycle_to': '2026-10-12',
        'cove_total': 26452.0,
        'spend_count': 10,
        'emi_count': 2,
        'result': 'off',
        'checked_at': tEarly.toIso8601String(),
        'checked_by': 'user_saba',
      };
      final checkAncyMatches = <String, dynamic>{
        'id': 'uuid_check_ancy',
        'home_id': 'home_1',
        'account_id': 'k1',
        'statement_on': '2026-10-12',
        'cycle_from': '2026-09-13',
        'cycle_to': '2026-10-12',
        'cove_total': 26872.0,
        'spend_count': 11,
        'emi_count': 2,
        'result': 'matches',
        'checked_at': tLate.toIso8601String(),
        'checked_by': 'user_ancy',
      };

      // Device 1 applies Saba -> Ancy; Device 2 applies Ancy -> Saba:
      await store1.applyEvent(
        eventId: 'evt_edit_saba',
        homeId: 'home_1',
        eventType: AccountEventTypes.accountUpdated,
        payload: editSaba,
        timestamp: tEarly,
        authorId: 'user_saba',
      );
      await store1.applyEvent(
        eventId: 'evt_edit_ancy',
        homeId: 'home_1',
        eventType: AccountEventTypes.accountUpdated,
        payload: editAncy,
        timestamp: tLate,
        authorId: 'user_ancy',
      );
      await store1.applyEvent(
        eventId: 'evt_chk_saba',
        homeId: 'home_1',
        eventType: AccountEventTypes.statementChecked,
        payload: checkSabaOff,
        timestamp: tEarly,
        authorId: 'user_saba',
      );
      await store1.applyEvent(
        eventId: 'evt_chk_ancy',
        homeId: 'home_1',
        eventType: AccountEventTypes.statementChecked,
        payload: checkAncyMatches,
        timestamp: tLate,
        authorId: 'user_ancy',
      );

      await store2.applyEvent(
        eventId: 'evt_edit_ancy',
        homeId: 'home_1',
        eventType: AccountEventTypes.accountUpdated,
        payload: editAncy,
        timestamp: tLate,
        authorId: 'user_ancy',
      );
      await store2.applyEvent(
        eventId: 'evt_edit_saba',
        homeId: 'home_1',
        eventType: AccountEventTypes.accountUpdated,
        payload: editSaba,
        timestamp: tEarly,
        authorId: 'user_saba',
      );
      await store2.applyEvent(
        eventId: 'evt_chk_ancy',
        homeId: 'home_1',
        eventType: AccountEventTypes.statementChecked,
        payload: checkAncyMatches,
        timestamp: tLate,
        authorId: 'user_ancy',
      );
      await store2.applyEvent(
        eventId: 'evt_chk_saba',
        homeId: 'home_1',
        eventType: AccountEventTypes.statementChecked,
        payload: checkSabaOff,
        timestamp: tEarly,
        authorId: 'user_saba',
      );

      final k1On1 = await db1.getAccountById('k1');
      final k1On2 = await db2.getAccountById('k1');
      expect(k1On1!.nickname, 'Household Regalia');
      expect(k1On2!.nickname, 'Household Regalia');
      expect(k1On1.dueDay, 4);
      expect(k1On2.dueDay, 4);

      final c1 = await db1.getStatementChecks('k1');
      final c2 = await db2.getStatementChecks('k1');
      expect(c1, hasLength(1));
      expect(c2, hasLength(1));
      expect(c1.single.result, 'matches');
      expect(c2.single.result, 'matches');
      expect(c1.single.coveTotal, 26872.0);
      expect(c2.single.coveTotal, 26872.0);

      // Tombstone blocks stale account update after deletion:
      final tDel = tLate.add(const Duration(minutes: 10));
      await store1.applyEvent(
        eventId: 'evt_del_k1',
        homeId: 'home_1',
        eventType: AccountEventTypes.accountDeleted,
        payload: <String, dynamic>{
          'id': 'k1',
          'home_id': 'home_1',
          'deleted_at': tDel.toIso8601String(),
        },
        timestamp: tDel,
        authorId: 'user_saba',
      );
      expect(await db1.getAccountById('k1'), isNull);
      expect(await db1.getStatementChecks('k1'), isEmpty);

      await store1.applyEvent(
        eventId: 'evt_stale_edit',
        homeId: 'home_1',
        eventType: AccountEventTypes.accountUpdated,
        payload: editAncy,
        timestamp: tDel.add(const Duration(minutes: 1)),
        authorId: 'user_ancy',
      );
      expect(await db1.getAccountById('k1'), isNull);
    });

    test('v17 phone receiving v18 events ignores account/check events without crashing, still shows & marks bills/loans/spends without wiping v18 accountRef, and converges on v18 upgrade', () async {
      // Device A: schema v18 phone (Saba)
      final dbA = AppDatabase(NativeDatabase.memory());
      addTearDown(dbA.close);
      await _seedHome(dbA);

      // Device B: schema v17 phone (Ancy) backed by Drift's generated v17 schema
      final schema17 = await verifier.schemaAt(17);
      final dbB17 = v17.DatabaseAtV17(schema17.newConnection());
      await dbB17.into(dbB17.localHomes).insert(
            v17.LocalHomesCompanion.insert(
              id: 'home_1',
              name: 'Our Cove',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt: DateTime.utc(2026, 1, 1).millisecondsSinceEpoch ~/ 1000,
              createdBy: 'user_saba',
            ),
          );

      final crypto = SodiumCryptoService();
      final sharedHomeKey = crypto.generateHomeKey();
      final keysA = HomeKeyStore();
      await keysA.saveKey('home_1', sharedHomeKey);

      final containerA = _buildContainer(
        db: dbA,
        keyStore: keysA,
        crypto: crypto,
        userId: 'user_saba',
      );
      addTearDown(containerA.dispose);

      final acctCtrlA = containerA.read(accountsControllerProvider);
      final expCtrlA = containerA.read(expenseControllerProvider);
      final commCtrlA = containerA.read(commitmentsControllerProvider);
      final incCtrlA = containerA.read(incomeControllerProvider);

      // Saba on v18 adds a bank & card, logs a card spend, adds a linked bill &
      // card EMI & salary, and records a statement check:
      await acctCtrlA.addAccount(
        id: 'bank_7781',
        kind: AccountKind.bank,
        nickname: 'Bank',
        last4: '7781',
        nowOverride: DateTime.utc(2026, 9, 1, 9),
      );
      await acctCtrlA.addAccount(
        id: 'k1',
        kind: AccountKind.card,
        nickname: 'HDFC Regalia',
        last4: '4821',
        statementDay: 12,
        dueDay: 2,
        nowOverride: DateTime.utc(2026, 9, 1, 9, 5),
      );
      final expV18Id = await expCtrlA.logExpense(
        title: 'Namdhari groceries',
        amount: 1420,
        category: 'Groceries',
        paidBy: 'user_saba',
        expenseDate: DateTime(2026, 10, 8),
        paymentMethod: 'card',
        accountRef: 'k1',
      );
      await commCtrlA.addBill(
        id: 'bill_v18_elec',
        name: 'Electricity',
        amount: 5736,
        dueDay: 14,
        nextBillingDate: DateTime(2026, 10, 14),
        markedHow: CommitmentMarkedHow.auto,
        accountRef: 'bank_7781',
        nowOverride: DateTime.utc(2026, 10, 1, 10),
      );
      await commCtrlA.addLoan(
        id: 'loan_v18_fridge',
        name: 'Fridge EMI',
        loanType: CommitmentLoanType.cardEmi,
        lender: 'HDFC card',
        amount: 4999,
        dueDay: 12,
        nextBillingDate: DateTime(2026, 10, 12),
        totalInstallments: 12,
        paidInstallments: 5,
        firstEmiMonth: '2026-05',
        accountRef: 'k1',
        nowOverride: DateTime.utc(2026, 10, 1, 10, 5),
      );
      await incCtrlA.addMonthlyIncome(
        name: 'Salary',
        amount: 185000,
        dayOfMonth: 1,
        whoUserId: 'user_saba',
        startsOn: '2026-06-01',
        accountRef: 'bank_7781',
      );
      await acctCtrlA.recordStatementCheck(
        id: 'chk_v18_oct',
        accountId: 'k1',
        statementOn: '2026-10-12',
        result: StatementCheckResult.matches,
        nowOverride: DateTime.utc(2026, 10, 14, 18),
      );

      final outboxA = await (dbA.select(dbA.localOutboxEvents)
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .get();
      final relayEvents = <Map<String, dynamic>>[
        for (final row in outboxA)
          <String, dynamic>{
            'id': row.id,
            'home_id': row.homeId,
            'actor_id': row.actorId,
            'event_type': row.eventType,
            'encrypted_payload': row.encryptedPayload,
            'created_at': row.createdAt.toUtc().toIso8601String(),
          },
      ];

      // 1. Replay every encrypted v18 event onto Ancy's v17 phone:
      //    zero crashes, and v17 shows the spend, Electricity bill, Fridge EMI, and Salary!
      for (final record in relayEvents) {
        final enc = crypto.deserializeFromTransportString(
          record['encrypted_payload'] as String,
        );
        final plain = await crypto.decrypt(payload: enc, homeKey: sharedHomeKey);
        await _applyEventAsSimulatedV17Store(
          db17: dbB17,
          eventId: record['id'] as String,
          homeId: 'home_1',
          eventType: record['event_type'] as String,
          payload: jsonDecode(plain) as Map<String, dynamic>,
          timestamp: DateTime.parse(record['created_at'] as String),
          authorId: record['actor_id'] as String,
        );
      }

      final expOnV17 = await (dbB17.select(dbB17.localExpenses)
            ..where((t) => t.id.equals(expV18Id)))
          .getSingle();
      expect(expOnV17.title, 'Namdhari groceries');
      expect(expOnV17.amount, 1420.0);

      final billOnV17 = await (dbB17.select(dbB17.localSubscriptions)
            ..where((t) => t.id.equals('bill_v18_elec')))
          .getSingle();
      expect(billOnV17.name, 'Electricity');
      expect(billOnV17.accountRef, 'bank_7781');

      final loanOnV17 = await (dbB17.select(dbB17.localSubscriptions)
            ..where((t) => t.id.equals('loan_v18_fridge')))
          .getSingle();
      expect(loanOnV17.name, 'Fridge EMI');
      expect(loanOnV17.paidInstallments, 5);

      // 2. Ancy on v17 marks Fridge EMI paid (`subscription_updated` emitted by
      //    a v17 build where `'account_ref'` is `null` and `'account_ref_cleared'`
      //    is absent) -> Saba's v18 store applies the 6/12 mark WITHOUT wiping `accountRef: 'k1'`!
      final storeA = LocalStateStoreImpl(dbA);
      await storeA.applyEvent(
        eventId: 'evt_v17_ancy_mark_paid',
        homeId: 'home_1',
        eventType: 'subscription_updated',
        payload: <String, dynamic>{
          'id': 'loan_v18_fridge',
          'home_id': 'home_1',
          'name': 'Fridge EMI',
          'amount': 4999.0,
          'currency': 'INR',
          'billing_cycle': 'monthly',
          'next_billing_date': DateTime(2026, 11, 12).toIso8601String(),
          'category': 'EMI',
          'is_active': true,
          'is_private': false,
          'created_by': 'user_saba',
          'paid_by': 'user_saba',
          'kind': 'loan',
          'loan_type': 'card_emi',
          'lender': 'HDFC card',
          'due_day': 12,
          'marked_how': 'auto',
          'who_pays': 'you',
          'total_installments': 12,
          'paid_installments': 6,
          'first_emi_month': '2026-05',
          'account_ref': null, // v17 hardcoded null!
          'updated_at': DateTime.utc(2026, 10, 15, 9).toIso8601String(),
          'updated_by': 'user_ancy',
        },
        timestamp: DateTime.utc(2026, 10, 15, 9),
        authorId: 'user_ancy',
      );
      final fridgeOnV18AfterV17Mark =
          await dbA.getSubscriptionById('loan_v18_fridge');
      expect(fridgeOnV18AfterV17Mark!.paidInstallments, 6);
      expect(fridgeOnV18AfterV17Mark.accountRef, 'k1');

      await dbB17.close();

      // 3. Ancy's phone upgrades from v17 -> v18 and runs
      //    `reconcileUnprojectedV18AccountEvents`: all accounts, statement checks,
      //    and `local_expenses.account_ref` converge even though their event IDs
      //    were already recorded in `local_applied_events` while on v17!
      final dbB18 = AppDatabase(schema17.newConnection());
      addTearDown(dbB18.close);
      final keysB = HomeKeyStore();
      await keysB.saveKey('home_1', sharedHomeKey);
      final engineB = SyncEngineImpl(
        eventStore: EventStoreImpl(db: dbB18, cryptoService: crypto),
        localStateStore: LocalStateStoreImpl(dbB18),
        encryptionService: crypto,
        keyStore: keysB,
        getCurrentUserId: () => 'user_ancy',
        getActiveHomeId: () => 'home_1',
        fetchRemoteV18AccountEvents: (_) async => relayEvents,
      );

      final reconciled =
          await engineB.reconcileUnprojectedV18AccountEvents(homeId: 'home_1');
      expect(reconciled, greaterThanOrEqualTo(4));

      expect(await dbB18.getAccounts('home_1'), hasLength(2));
      expect((await dbB18.getAccountById('k1'))!.nickname, 'HDFC Regalia');
      expect((await dbB18.getExpenseById(expV18Id))!.accountRef, 'k1');
      final convergedCheck =
          await dbB18.getStatementCheckByStatementOn('k1', '2026-10-12');
      expect(convergedCheck, isNotNull);
      expect(convergedCheck!.result, 'matches');
    });
  });

  // ===========================================================================
  // 5. PROVIDERS & ALL 11 DETERMINISTIC FIXTURES (`V3.5a` item 6)
  // ===========================================================================
  group('V3.5a item 6: providers & all 11 deterministic fixtures', () {
    test('household / today fixture matches frame accounts, card totals, Ancy badge, bank Keep in here, statement-in, chips, and preserves September spends total', () {
      final fixture = V3AccountFixtures.household();
      final container = ProviderContainer(
        overrides: fixture.providerOverrides(),
      );
      addTearDown(container.dispose);

      final overview = container.read(v3AccountsOverviewProvider);
      expect(overview.activeBankEntries, hasLength(2));
      expect(overview.activeCardEntries, hasLength(6));
      expect(overview.stoppedEntries, isEmpty);

      // Frame 486:33983: 6 cards total ₹39,300 so far:
      expect(overview.totalCardsSoFarPaise, 3930000);
      expect(overview.totalCardsSoFar, 39300.0);

      // Individual card cycles via `v3CardCycleProvider`:
      final regaliaCycle =
          container.read(v3CardCycleProvider(V3AccountFixture.cardRegaliaId))!;
      expect(regaliaCycle.currentCycle.totalPaise, 1703900); // ₹17,039
      expect(regaliaCycle.schedule.countdownLabel, 'In 22 days.');
      expect(regaliaCycle.schedule.payByLabel, 'Pay by 2 Dec');
      expect(regaliaCycle.isStatementIn, isTrue);
      expect(regaliaCycle.lastPassedCycle.totalPaise, 2687200); // ₹26,872
      expect(regaliaCycle.lastPassedCycle.countsLabel, '11 spends and 2 EMIs.');

      final indusCycle =
          container.read(v3CardCycleProvider(V3AccountFixture.cardIndusIndId))!;
      expect(indusCycle.currentCycle.isNothingYet, isTrue);
      expect(indusCycle.isStatementIn, isFalse);

      // Arbitrary-date cycle provider (`v3CardCycleForDateProvider`):
      final sepOctRegalia = container.read(
        v3CardCycleForDateProvider((
          accountId: V3AccountFixture.cardRegaliaId,
          date: DateTime(2026, 10, 5),
        )),
      )!;
      expect(sepOctRegalia.totalPaise, 2687200);

      // Bank providers (`Bank ··7781` You & `Bank ··2290` Ancy's):
      final bank7781Entry =
          container.read(v3AccountByIdProvider(V3AccountFixture.bank7781Id))!;
      expect(bank7781Entry.displayLabel, 'Bank ··7781');
      expect(bank7781Entry.isPartnerOwned, isFalse);
      expect(bank7781Entry.ownerBadgeLabel, 'You');

      final bank7781Debits = container
          .read(v3BankAutoDebitsProvider(V3AccountFixture.bank7781Id))!;
      expect(bank7781Debits.month, '2026-11');
      // 17 bills/loans + 2 auto-debit SIPs since V3.6i (was 17 / ₹89,459):
      expect(bank7781Debits.autoDebitCount, 19);
      expect(bank7781Debits.keepInHerePaise, 11445900);
      expect(bank7781Debits.isCovered, isTrue);

      final bank2290Entry =
          container.read(v3AccountByIdProvider(V3AccountFixture.bank2290Id))!;
      expect(bank2290Entry.displayLabel, 'Bank ··2290');
      expect(bank2290Entry.isPartnerOwned, isTrue);
      expect(bank2290Entry.ownerBadgeLabel, "Ancy's");
      expect(bank2290Entry.bankAutoDebits!.autoDebitCount, 1);
      expect(bank2290Entry.bankAutoDebits!.keepInHerePaise, 1651100); // ₹16,511

      // Chips provider (`v3AccountChipsProvider`) always ends with `+ Add account`
      // and filters by place:
      final spendChips = container.read(
        v3AccountChipsProvider((
          place: AccountChipPlace.spend,
          selectedAccountId: V3AccountFixture.cardRegaliaId,
        )),
      );
      expect(spendChips, hasLength(9)); // 6 cards + 2 banks + `+ Add account`
      expect(spendChips.first.label, 'HDFC Regalia ··4821');
      expect(spendChips.first.isSelected, isTrue);
      expect(spendChips.last.isAddAccountChip, isTrue);
      expect(spendChips.last.label, '+ Add account');

      final cardEmiChips = container.read(
        v3AccountChipsProvider((
          place: AccountChipPlace.cardEmi,
          selectedAccountId: null,
        )),
      );
      expect(cardEmiChips, hasLength(7)); // 6 cards + `+ Add account`

      final incomeChips = container.read(
        v3AccountChipsProvider((
          place: AccountChipPlace.income,
          selectedAccountId: V3AccountFixture.bank7781Id,
        )),
      );
      expect(incomeChips, hasLength(3)); // 2 banks + `+ Add account`

      // September spends invariant: splitting `sep_5`, `sep_7`, `sep_8`, `sep_10`
      // preserved exact September total `₹46,180` (`4618000` paise):
      final sepPaise = fixture.expenses
          .where(
            (e) =>
                !e.isTransfer &&
                e.expenseDate.year == 2026 &&
                e.expenseDate.month == 9,
          )
          .fold<int>(0, (sum, e) => sum + moneyAmountInPaise(e.amount));
      expect(sepPaise, 4618000);
    });

    test('all remaining scenarios (dayOne, missedPayment, overBudget, monthEnd, none, oneCardOnly, oneBankOnly, cardWithNoSpendsYet, statementIn, statementNotIn) resolve cleanly', () {
      for (final scenario in V3AccountScenario.values) {
        final fixture = V3AccountFixtures.forScenario(scenario);
        final container = ProviderContainer(
          overrides: fixture.providerOverrides(),
        );
        addTearDown(container.dispose);

        final overview = container.read(v3AccountsOverviewProvider);
        final list = container.read(v3AccountsListProvider);
        expect(list.length, fixture.accounts.length);

        final chips = container.read(
          v3AccountChipsProvider((
            place: AccountChipPlace.spend,
            selectedAccountId: null,
          )),
        );
        expect(chips.last.isAddAccountChip, isTrue);

        switch (scenario) {
          case V3AccountScenario.dayOne:
          case V3AccountScenario.none:
            expect(overview.isEmpty, isTrue);
            expect(chips, hasLength(1));
          case V3AccountScenario.oneCardOnly:
            expect(overview.activeCardEntries, hasLength(1));
            expect(overview.activeBankEntries, isEmpty);
          case V3AccountScenario.oneBankOnly:
            expect(overview.activeBankEntries, hasLength(1));
            expect(overview.activeCardEntries, isEmpty);
          case V3AccountScenario.cardWithNoSpendsYet:
            expect(overview.activeCardEntries, hasLength(1));
            expect(
              overview.activeCardEntries.single.currentCycleSummary!.isNothingYet,
              isTrue,
            );
          case V3AccountScenario.statementIn:
            expect(overview.cardsWithStatementIn, hasLength(1));
            expect(
              overview.cardsWithStatementIn.single.statementCycleSummary!.totalPaise,
              2687200,
            );
          case V3AccountScenario.statementNotIn:
            expect(overview.activeCardEntries, hasLength(2));
            expect(overview.cardsWithStatementIn, isEmpty);
          case V3AccountScenario.today:
          case V3AccountScenario.missedPayment:
          case V3AccountScenario.overBudget:
          case V3AccountScenario.monthEnd:
            expect(overview.activeBankEntries, hasLength(2));
            expect(overview.activeCardEntries, hasLength(6));
        }
      }
    });
  });
}
