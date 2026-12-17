import 'dart:io';

import 'package:clock/clock.dart';
import 'package:cove/features/backup/backup_crypto.dart';
import 'package:cove/features/backup/backup_snapshot_service.dart';
import 'package:cove/features/subscriptions/subscription_controller.dart'
    show isSavingsCommitment;
import 'package:cove/features/notifications/notification_pipeline.dart';
import 'package:cove/features/notifications/notification_service.dart';
import 'package:cove/features/widgets/cove_widget_tick_service.dart';
import 'package:cove/sync/db/app_database.dart';
import 'package:cove/sync/db/local_state_store_impl.dart';
import 'package:cove/sync/key_management/home_key_store.dart';
import 'package:cove/v3/accounts/v3_accounts.dart';
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/savings/v3_savings.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'drift/generated/schema.dart';
import 'drift/generated/schema_v11.dart' as v11;
import 'drift/generated/schema_v12.dart' as v12;
import 'drift/generated/schema_v13.dart' as v13;
import 'drift/generated/schema_v14.dart' as v14;
import 'drift/generated/schema_v15.dart' as v15;
import 'drift/generated/schema_v16.dart' as v16;
import 'drift/generated/schema_v17.dart' as v17;
import 'drift/generated/schema_v18.dart' as v18;

class _FakeNotificationSink implements LocalNotificationSink {
  final List<RenderedNotification> shown = <RenderedNotification>[];
  final List<({RenderedNotification notification, DateTime scheduledAt})>
      scheduled = <({RenderedNotification notification, DateTime scheduledAt})>[];

  @override
  Future<void> show(RenderedNotification notification) async {
    shown.add(notification);
  }

  @override
  Future<void> schedule(
    RenderedNotification notification, {
    required DateTime scheduledAt,
  }) async {
    scheduled.add((notification: notification, scheduledAt: scheduledAt));
  }

  @override
  Future<void> cancel({required int id, String? tag}) async {}

  @override
  Future<void> cancelAll() async {}
}

/// Simulates a v11 `AppDatabase` instance (`schemaVersion == 11`, only the 17
/// v11 tables) so `BackupSnapshotService.export()` and `.restore()` can be run
/// against a real v11 schema without creating or querying v12+ tables.
class _AppDatabaseAtV11 extends AppDatabase {
  _AppDatabaseAtV11(super.executor);

  static const Set<String> _postV11Tables = <String>{
    'local_pets',
    'local_pet_tags',
    'local_home_layouts',
    'local_budget_months',
    'local_incomes',
    'local_income_amounts',
    'local_income_receipts',
    'local_money_date_marks',
    'local_pay_allocations',
    'local_commitment_payments',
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
  int get schemaVersion => 11;

  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      super.allTables.where((t) => !_postV11Tables.contains(t.actualTableName));

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {},
        onUpgrade: (m, from, to) async {},
      );
}

/// Simulates a v12 `AppDatabase` instance (`schemaVersion == 12`, only the 19
/// v12 tables) so `BackupSnapshotService.export()` and `.restore()` can be
/// verified across the `v12 <-> v13/v14/v15/v16/v17/v18` boundary.
class _AppDatabaseAtV12 extends AppDatabase {
  _AppDatabaseAtV12(super.executor);

  static const Set<String> _postV12Tables = <String>{
    'local_home_layouts',
    'local_budget_months',
    'local_incomes',
    'local_income_amounts',
    'local_income_receipts',
    'local_money_date_marks',
    'local_pay_allocations',
    'local_commitment_payments',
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
  int get schemaVersion => 12;

  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      super.allTables.where((t) => !_postV12Tables.contains(t.actualTableName));

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {},
        onUpgrade: (m, from, to) async {},
      );
}

/// Simulates a v13 `AppDatabase` instance (`schemaVersion == 13`, only the 20
/// v13 tables) so `BackupSnapshotService.export()` and `.restore()` can be
/// verified across the `v13 <-> v14/v15/v16/v17/v18` boundary.
class _AppDatabaseAtV13 extends AppDatabase {
  _AppDatabaseAtV13(super.executor);

  static const Set<String> _postV13Tables = <String>{
    'local_budget_months',
    'local_incomes',
    'local_income_amounts',
    'local_income_receipts',
    'local_money_date_marks',
    'local_pay_allocations',
    'local_commitment_payments',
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
  int get schemaVersion => 13;

  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      super.allTables.where((t) => !_postV13Tables.contains(t.actualTableName));

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {},
        onUpgrade: (m, from, to) async {},
      );
}

/// Simulates a v14 `AppDatabase` instance (`schemaVersion == 14`, only the 21
/// v14 tables) so `BackupSnapshotService.export()` and `.restore()` can be
/// verified across the `v14 <-> v15/v16/v17/v18` boundary.
class _AppDatabaseAtV14 extends AppDatabase {
  _AppDatabaseAtV14(super.executor);

  static const Set<String> _postV14Tables = <String>{
    'local_incomes',
    'local_income_amounts',
    'local_income_receipts',
    'local_money_date_marks',
    'local_pay_allocations',
    'local_commitment_payments',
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
  int get schemaVersion => 14;

  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      super.allTables.where((t) => !_postV14Tables.contains(t.actualTableName));

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {},
        onUpgrade: (m, from, to) async {},
      );
}

/// Simulates a v15 `AppDatabase` instance (`schemaVersion == 15`, only the 24
/// v15 tables) so `BackupSnapshotService.export()` and `.restore()` can be
/// verified across the `v15 <-> v16/v17/v18` boundary.
class _AppDatabaseAtV15 extends AppDatabase {
  _AppDatabaseAtV15(super.executor);

  static const Set<String> _postV15Tables = <String>{
    'local_money_date_marks',
    'local_pay_allocations',
    'local_commitment_payments',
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
  int get schemaVersion => 15;

  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      super.allTables.where((t) => !_postV15Tables.contains(t.actualTableName));

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {},
        onUpgrade: (m, from, to) async {},
      );
}

/// Simulates a v16 `AppDatabase` instance (`schemaVersion == 16`, only the 26
/// v16 tables) so `BackupSnapshotService.export()` and `.restore()` can be
/// verified across the `v16 <-> v17/v18` boundary.
class _AppDatabaseAtV16 extends AppDatabase {
  _AppDatabaseAtV16(super.executor);

  static const Set<String> _postV16Tables = <String>{
    'local_commitment_payments',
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
  int get schemaVersion => 16;

  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      super.allTables.where((t) => !_postV16Tables.contains(t.actualTableName));

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {},
        onUpgrade: (m, from, to) async {},
      );
}

/// Simulates a v17 `AppDatabase` instance (`schemaVersion == 17`, only the 27
/// v17 tables) so `BackupSnapshotService.export()` and `.restore()` can be
/// verified across the `v17 <-> v18` boundary.
class _AppDatabaseAtV17 extends AppDatabase {
  _AppDatabaseAtV17(super.executor);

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

/// Simulates a v18 `AppDatabase` instance (`schemaVersion == 18`, only the 29
/// v18 tables) so `BackupSnapshotService.export()` and `.restore()` can be
/// verified across the `v18 <-> v19` boundary.
class _AppDatabaseAtV18 extends AppDatabase {
  _AppDatabaseAtV18(super.executor);

  static const Set<String> _postV18Tables = <String>{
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
  int get schemaVersion => 18;

  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      super.allTables.where((t) => !_postV18Tables.contains(t.actualTableName));

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {},
        onUpgrade: (m, from, to) async {},
      );
}

const Set<String> _v17SubscriptionAddedColumns = <String>{
  'kind',
  'loan_type',
  'lender',
  'due_day',
  'marked_how',
  'who_pays',
  'split_json',
  'remind_days_before',
  'first_emi_month',
  'loan_amount',
  'interest_rate',
  'interest_kind',
  'bought_for',
  'loan_account_last4',
  'order_number',
  'last_checked_at',
  'last_amount',
  'account_ref',
  'closed_at',
  'closed_how',
};

const List<String> _v11TableNames = <String>[
  'local_homes',
  'local_lists',
  'local_list_items',
  'local_subscriptions',
  'local_expenses',
  'local_habits',
  'local_habit_checkins',
  'local_calendar_events',
  'local_outbox_events',
  'local_activity_events',
  'local_notification_preferences',
  'local_roadmap_items',
  'local_routines',
  'local_routine_events',
  'local_applied_events',
  'local_deleted_tombstones',
  'local_checkin_reminders',
];

// Timestamps at whole-second precision (Drift stores DateTime as Unix seconds by default).
final DateTime _t1 = DateTime.utc(2026, 9, 19, 8, 30, 15);
final DateTime _t2 = DateTime.utc(2026, 10, 22, 14, 45, 0);
final DateTime _t3 = DateTime.utc(2027, 3, 15, 0, 0, 0);
int _sec(DateTime dt) => dt.millisecondsSinceEpoch ~/ 1000;

/// Populates every one of the 17 v11 tables with multiple realistic rows,
/// including private records, EMIs, check-ins, and pending outbox events.
Future<void> _populateV11Database(v11.DatabaseAtV11 oldDb) async {
  expect(oldDb.allTables.length, 17);

  await oldDb.batch((b) {
    // 1. local_homes (2 rows)
    b.insertAll(oldDb.localHomes, [
      v11.LocalHomesCompanion.insert(
        id: 'home_cove_1',
        name: 'Bandra Sanctuary',
        description: const Value('Saba & Ancy household'),
        icon: const Value('house_heart'),
        currency: const Value('INR'),
        monthlyBudget: const Value(85000.50),
        anniversaryDate: Value(_sec(_t1)),
        createdAt: _sec(_t1),
        createdBy: 'user_saba',
      ),
      v11.LocalHomesCompanion.insert(
        id: 'home_cove_2',
        name: 'Goa Monsoon House',
        description: const Value(null),
        icon: const Value(null),
        currency: const Value('USD'),
        monthlyBudget: const Value(null),
        anniversaryDate: const Value(null),
        createdAt: _sec(_t2),
        createdBy: 'user_ancy',
      ),
    ]);

    // 2. local_lists (2 rows)
    b.insertAll(oldDb.localLists, [
      v11.LocalListsCompanion.insert(
        id: 'list_groceries_1',
        homeId: 'home_cove_1',
        name: 'Farmers Market',
        isArchived: const Value(1),
        createdAt: _sec(_t1),
        createdBy: 'user_saba',
      ),
      v11.LocalListsCompanion.insert(
        id: 'list_active_2',
        homeId: 'home_cove_1',
        name: 'Grocery',
        isArchived: const Value(0),
        createdAt: _sec(_t2),
        createdBy: 'user_ancy',
      ),
    ]);

    // 3. local_list_items (3 rows: completed + open with due date + open without due date)
    b.insertAll(oldDb.localListItems, [
      v11.LocalListItemsCompanion.insert(
        id: 'item_coffee_1',
        homeId: 'home_cove_1',
        listId: 'list_groceries_1',
        title: 'Blue Tokai Attikan Estate 250g',
        notes: const Value('Whole beans, medium-dark roast'),
        dueDate: Value(_sec(_t2)),
        isCompleted: const Value(1),
        completedAt: Value(_sec(_t2)),
        completedBy: const Value('user_ancy'),
        createdAt: _sec(_t1),
        createdBy: 'user_saba',
      ),
      v11.LocalListItemsCompanion.insert(
        id: 'item_open_2',
        homeId: 'home_cove_1',
        listId: 'list_active_2',
        title: 'Get sourdough loaf',
        notes: const Value(null),
        dueDate: Value(_sec(_t2)),
        isCompleted: const Value(0),
        completedAt: const Value(null),
        completedBy: const Value(null),
        createdAt: _sec(_t2),
        createdBy: 'user_ancy',
      ),
      v11.LocalListItemsCompanion.insert(
        id: 'item_open_3',
        homeId: 'home_cove_1',
        listId: 'list_active_2',
        title: 'Pick up dry cleaning',
        notes: const Value('Before 7pm'),
        dueDate: const Value(null),
        isCompleted: const Value(0),
        completedAt: const Value(null),
        completedBy: const Value(null),
        createdAt: _sec(_t2),
        createdBy: 'user_saba',
      ),
    ]);

    // 4. local_subscriptions (3 rows: private EMI, shared EMI, shared recurring bill)
    b.insertAll(oldDb.localSubscriptions, [
      v11.LocalSubscriptionsCompanion.insert(
        id: 'sub_car_loan_1',
        homeId: 'home_cove_1',
        name: 'Home Solar EMI',
        amount: 14250.75,
        currency: const Value('INR'),
        billingCycle: const Value('annual'),
        nextBillingDate: _sec(_t2),
        category: const Value('Utilities'),
        isActive: const Value(0),
        isPrivate: const Value(1),
        createdBy: const Value('user_saba'),
        createdAt: _sec(_t1),
        endDate: Value(_sec(_t3)),
        paidBy: const Value('user_ancy'),
        financedThrough: const Value('HDFC Regalia'),
        totalInstallments: const Value(24),
        paidInstallments: const Value(9),
      ),
      v11.LocalSubscriptionsCompanion.insert(
        id: 'sub_emi_fridge_2',
        homeId: 'home_cove_1',
        name: 'Espresso Machine EMI',
        amount: 4500.00,
        currency: const Value('INR'),
        billingCycle: const Value('monthly'),
        nextBillingDate: _sec(_t3),
        category: const Value('Appliances'),
        isActive: const Value(1),
        isPrivate: const Value(0),
        createdBy: const Value('user_ancy'),
        createdAt: _sec(_t2),
        endDate: const Value(null),
        paidBy: const Value('user_saba'),
        financedThrough: const Value('ICICI Amazon Pay'),
        totalInstallments: const Value(12),
        paidInstallments: const Value(3),
      ),
      v11.LocalSubscriptionsCompanion.insert(
        id: 'sub_rent_3',
        homeId: 'home_cove_1',
        name: 'Bandra Rent',
        amount: 65000.00,
        currency: const Value('INR'),
        billingCycle: const Value('monthly'),
        nextBillingDate: _sec(_t2),
        category: const Value('Housing'),
        isActive: const Value(1),
        isPrivate: const Value(0),
        createdBy: const Value('user_saba'),
        createdAt: _sec(_t1),
        endDate: const Value(null),
        paidBy: const Value('user_saba'),
        financedThrough: const Value(null),
        totalInstallments: const Value(null),
        paidInstallments: const Value(null),
      ),
    ]);

    // 5. local_expenses (3 rows: transfer, private expense, shared expense)
    b.insertAll(oldDb.localExpenses, [
      v11.LocalExpensesCompanion.insert(
        id: 'exp_dinner_1',
        homeId: 'home_cove_1',
        title: 'Bastian Bandra Dinner',
        amount: 6420.25,
        currency: const Value('INR'),
        paidBy: 'user_saba',
        splitRatio: const Value(0.65),
        expenseDate: _sec(_t2),
        category: const Value('Dining'),
        paymentMethod: const Value('upi'),
        isTransfer: const Value(1),
        createdAt: _sec(_t2),
      ),
      v11.LocalExpensesCompanion.insert(
        id: 'exp_private_2',
        homeId: 'home_cove_1',
        title: 'Anniversary Watch Gift',
        amount: 18500.00,
        currency: const Value('INR'),
        paidBy: 'user_saba',
        splitRatio: const Value(-1.0), // private expense
        expenseDate: _sec(_t1),
        category: const Value('Personal'),
        paymentMethod: const Value('card'),
        isTransfer: const Value(0),
        createdAt: _sec(_t1),
      ),
      v11.LocalExpensesCompanion.insert(
        id: 'exp_shared_3',
        homeId: 'home_cove_1',
        title: 'Electricity Bill',
        amount: 2340.00,
        currency: const Value('INR'),
        paidBy: 'user_ancy',
        splitRatio: const Value(0.5),
        expenseDate: _sec(_t2),
        category: const Value('Utilities'),
        paymentMethod: const Value('upi'),
        isTransfer: const Value(0),
        createdAt: _sec(_t2),
      ),
    ]);

    // 6. local_habits (3 rows: archived weekly, active daily shared, active private)
    b.insertAll(oldDb.localHabits, [
      v11.LocalHabitsCompanion.insert(
        id: 'habit_read_1',
        homeId: 'home_cove_1',
        name: 'Evening Reading',
        cadence: const Value('weekly'),
        targetDaysPerWeek: const Value(4),
        isArchived: const Value(1),
        createdAt: _sec(_t1),
        createdBy: 'user_ancy',
      ),
      v11.LocalHabitsCompanion.insert(
        id: 'habit_shared_2',
        homeId: 'home_cove_1',
        name: 'Morning Walk',
        cadence: const Value('daily'),
        targetDaysPerWeek: const Value(7),
        isArchived: const Value(0),
        createdAt: _sec(_t1),
        createdBy: 'user_saba',
      ),
      v11.LocalHabitsCompanion.insert(
        id: 'habit_private_3',
        homeId: 'home_cove_1',
        name: 'Private Journal',
        cadence: const Value('daily'),
        targetDaysPerWeek: const Value(-1), // private habit encoding
        isArchived: const Value(0),
        createdAt: _sec(_t2),
        createdBy: 'user_saba',
      ),
    ]);

    // 7. local_habit_checkins (3 rows)
    b.insertAll(oldDb.localHabitCheckins, [
      v11.LocalHabitCheckinsCompanion.insert(
        id: 'checkin_1',
        homeId: 'home_cove_1',
        habitId: 'habit_read_1',
        checkinDate: '2026-10-21',
        memberId: 'user_ancy',
        createdAt: _sec(_t2),
      ),
      v11.LocalHabitCheckinsCompanion.insert(
        id: 'checkin_2',
        homeId: 'home_cove_1',
        habitId: 'habit_shared_2',
        checkinDate: '2026-10-22',
        memberId: 'user_saba',
        createdAt: _sec(_t2),
      ),
      v11.LocalHabitCheckinsCompanion.insert(
        id: 'checkin_3',
        homeId: 'home_cove_1',
        habitId: 'habit_private_3',
        checkinDate: '2026-10-22',
        memberId: 'user_saba',
        createdAt: _sec(_t2),
      ),
    ]);

    // 8. local_calendar_events (2 rows)
    b.insertAll(oldDb.localCalendarEvents, [
      v11.LocalCalendarEventsCompanion.insert(
        id: 'cal_anniv_1',
        homeId: 'home_cove_1',
        title: 'Alibaug Weekend Trip',
        description: const Value('Ferry from Mandwa jetty'),
        startTime: _sec(_t2),
        endTime: _sec(_t3),
        isAllDay: const Value(1),
        location: const Value('Alibaug, Maharashtra'),
        createdAt: _sec(_t1),
        createdBy: 'user_saba',
        recurrence: const Value('yearly'),
      ),
      v11.LocalCalendarEventsCompanion.insert(
        id: 'cal_dinner_2',
        homeId: 'home_cove_1',
        title: 'Dinner with Parents',
        description: const Value(null),
        startTime: _sec(_t2),
        endTime: _sec(_t2) + 7200,
        isAllDay: const Value(0),
        location: const Value(null),
        createdAt: _sec(_t2),
        createdBy: 'user_ancy',
        recurrence: const Value(null),
      ),
    ]);

    // 9. local_outbox_events (3 rows: synced + 2 pending savedLocally)
    b.insertAll(oldDb.localOutboxEvents, [
      v11.LocalOutboxEventsCompanion.insert(
        id: 'outbox_evt_1',
        homeId: 'home_cove_1',
        actorId: 'user_saba',
        eventType: 'expense_added',
        payloadJson: '{"id":"exp_dinner_1","amount":6420.25}',
        encryptedPayload: 'nonce_b64:ciphertext_b64',
        createdAt: _sec(_t2),
        syncStatus: const Value('syncedToPartner'),
        retryCount: const Value(3),
        lastAttemptAt: Value(_sec(_t2)),
      ),
      v11.LocalOutboxEventsCompanion.insert(
        id: 'outbox_pending_2',
        homeId: 'home_cove_1',
        actorId: 'user_saba',
        eventType: 'list_item_added',
        payloadJson: '{"id":"item_open_3","title":"Pick up dry cleaning"}',
        encryptedPayload: 'nonce_pending_2:cipher_pending_2',
        createdAt: _sec(_t2),
        syncStatus: const Value('savedLocally'),
        retryCount: const Value(0),
        lastAttemptAt: const Value(null),
      ),
      v11.LocalOutboxEventsCompanion.insert(
        id: 'outbox_pending_3',
        homeId: 'home_cove_1',
        actorId: 'user_ancy',
        eventType: 'calendar_event_added',
        payloadJson: '{"id":"cal_dinner_2","title":"Dinner with Parents"}',
        encryptedPayload: 'nonce_pending_3:cipher_pending_3',
        createdAt: _sec(_t2),
        syncStatus: const Value('savedLocally'),
        retryCount: const Value(2),
        lastAttemptAt: Value(_sec(_t2)),
      ),
    ]);

    // 10. local_activity_events (2 rows: private + shared)
    b.insertAll(oldDb.localActivityEvents, [
      v11.LocalActivityEventsCompanion.insert(
        id: 'activity_evt_1',
        homeId: 'home_cove_1',
        actorId: 'user_ancy',
        eventType: 'habit_checked_in',
        payloadJson: '{"habitId":"habit_read_1","date":"2026-10-21"}',
        createdAt: _sec(_t2),
        syncStatus: const Value('syncedToPartner'),
        isPrivate: const Value(1),
      ),
      v11.LocalActivityEventsCompanion.insert(
        id: 'activity_evt_2',
        homeId: 'home_cove_1',
        actorId: 'user_saba',
        eventType: 'expense_logged',
        payloadJson: '{"id":"exp_shared_3","amount":2340.0}',
        createdAt: _sec(_t2),
        syncStatus: const Value('savedLocally'),
        isPrivate: const Value(0),
      ),
    ]);

    // 11. local_notification_preferences (2 rows)
    b.insertAll(oldDb.localNotificationPreferences, [
      v11.LocalNotificationPreferencesCompanion.insert(
        id: const Value('custom_prefs'),
        muteSubscriptions: const Value(1),
        muteLists: const Value(1),
        muteExpenses: const Value(1),
        muteHabits: const Value(1),
        muteCalendar: const Value(1),
        updatedAt: _sec(_t2),
      ),
      v11.LocalNotificationPreferencesCompanion.insert(
        id: const Value('default'),
        muteSubscriptions: const Value(0),
        muteLists: const Value(0),
        muteExpenses: const Value(1),
        muteHabits: const Value(0),
        muteCalendar: const Value(0),
        updatedAt: _sec(_t1),
      ),
    ]);

    // 12. local_roadmap_items (2 rows)
    b.insertAll(oldDb.localRoadmapItems, [
      v11.LocalRoadmapItemsCompanion.insert(
        id: 'roadmap_1',
        homeId: 'home_cove_1',
        title: 'Refinance Home Loan',
        description: const Value('Compare SBI vs HDFC rates'),
        isCompleted: const Value(1),
        createdAt: _sec(_t1),
        createdBy: 'user_saba',
        completedAt: Value(_sec(_t2)),
      ),
      v11.LocalRoadmapItemsCompanion.insert(
        id: 'roadmap_2',
        homeId: 'home_cove_1',
        title: 'Paint Balcony Wall',
        description: const Value(null),
        isCompleted: const Value(0),
        createdAt: _sec(_t2),
        createdBy: 'user_ancy',
        completedAt: const Value(null),
      ),
    ]);

    // 13. local_routines (2 rows)
    b.insertAll(oldDb.localRoutines, [
      v11.LocalRoutinesCompanion.insert(
        id: 'routine_weekday_1',
        homeId: 'home_cove_1',
        name: 'Weekday Reset',
        daysJson: '[1,2,3,4,5]',
        createdAt: _sec(_t1),
      ),
      v11.LocalRoutinesCompanion.insert(
        id: 'routine_weekend_2',
        homeId: 'home_cove_1',
        name: 'Slow Sunday',
        daysJson: '[6,7]',
        createdAt: _sec(_t2),
      ),
    ]);

    // 14. local_routine_events (2 rows)
    b.insertAll(oldDb.localRoutineEvents, [
      v11.LocalRoutineEventsCompanion.insert(
        id: 'routine_evt_1',
        routineId: 'routine_weekday_1',
        homeId: 'home_cove_1',
        title: 'Brew Morning Pourover',
        startMinutes: 450,
        endMinutes: 470,
        category: const Value('Morning'),
        notes: const Value('15g coffee to 250g water at 93C'),
        createdAt: _sec(_t1),
      ),
      v11.LocalRoutineEventsCompanion.insert(
        id: 'routine_evt_2',
        routineId: 'routine_weekend_2',
        homeId: 'home_cove_1',
        title: 'Evening Tea on Balcony',
        startMinutes: 1050,
        endMinutes: 1095,
        category: const Value(null),
        notes: const Value(null),
        createdAt: _sec(_t2),
      ),
    ]);

    // 15. local_applied_events (2 rows)
    b.insertAll(oldDb.localAppliedEvents, [
      v11.LocalAppliedEventsCompanion.insert(
        id: 'applied_evt_1',
        appliedAt: _sec(_t2),
      ),
      v11.LocalAppliedEventsCompanion.insert(
        id: 'applied_evt_2',
        appliedAt: _sec(_t1),
      ),
    ]);

    // 16. local_deleted_tombstones (2 rows)
    b.insertAll(oldDb.localDeletedTombstones, [
      v11.LocalDeletedTombstonesCompanion.insert(
        id: 'tombstone_1',
        entityType: 'expense',
        deletedAt: _sec(_t2),
      ),
      v11.LocalDeletedTombstonesCompanion.insert(
        id: 'tombstone_2',
        entityType: 'subscription',
        deletedAt: _sec(_t1),
      ),
    ]);

    // 17. local_checkin_reminders (2 rows)
    b.insertAll(oldDb.localCheckinReminders, [
      v11.LocalCheckinRemindersCompanion.insert(
        id: 'reminder_1',
        homeId: 'home_cove_1',
        hour: 21,
        minute: 15,
        message: 'Log today expenses & check in on habits',
        isEnabled: const Value(0),
        createdAt: _sec(_t1),
      ),
      v11.LocalCheckinRemindersCompanion.insert(
        id: 'reminder_2',
        homeId: 'home_cove_1',
        hour: 9,
        minute: 0,
        message: 'Morning check-in',
        isEnabled: const Value(1),
        createdAt: _sec(_t2),
      ),
    ]);
  });
}

/// Columns schema v20 (`V3.7a`) added to existing tables. Pre-v20 tests dump
/// without them; the V3.7a tests check them on their own.
const Map<String, Set<String>> _v20AddedColumns = <String, Set<String>>{
  'local_calendar_events': {'is_big_day', 'reminder_minutes', 'days_json'},
  'local_routine_events': {
    'frequency',
    'day_of_month',
    'reminder_minutes',
    'reminder_both',
    'show_on_calendar',
    'is_active',
  },
  'local_habits': {
    'when_kind',
    'when_minutes',
    'reminder_minutes',
    'with_both',
    'custom_days_json',
    'started_on',
    'paused_until',
    'stopped_at',
  },
  'local_subscriptions': {'time_bought_minutes_per_month'},
  // v21 (`V3.8a`): checked on their own in `v3_more_data_test.dart`.
  'local_lists': {'sort_order'},
  'local_list_items': {'estimate_minutes', 'sort_order'},
  // v22 (`V3.10c`): checked on their own in `v3_salary_paid_for_test.dart`.
  'local_incomes': {'paid_for', 'paid_for_from'},
};

Future<Map<String, List<Map<String, Object?>>>> _dumpRawTables(
  GeneratedDatabase db,
  Iterable<String> tableNames, {
  bool withV20Columns = false,
}) async {
  final result = <String, List<Map<String, Object?>>>{};
  for (final name in tableNames) {
    final String orderBy;
    switch (name) {
      case 'local_budget_months':
        orderBy = '"home_id" ASC, "month" ASC';
        break;
      case 'local_income_amounts':
        orderBy = '"income_id" ASC, "effective_from" ASC';
        break;
      case 'local_income_receipts':
        orderBy = '"income_id" ASC, "month" ASC';
        break;
      case 'local_money_date_marks':
        orderBy = '"home_id" ASC, "month" ASC, "user_id" ASC';
        break;
      case 'local_commitment_payments':
        orderBy = '"subscription_id" ASC, "due_on" ASC';
        break;
      case 'local_statement_checks':
        orderBy = '"account_id" ASC, "statement_on" ASC';
        break;
      case 'local_saving_plans':
        orderBy = '"subscription_id" ASC';
        break;
      case 'local_routine_ticks':
        orderBy = '"routine_event_id" ASC, "date" ASC, "member_id" ASC';
        break;
      case 'local_routine_skips':
      case 'local_routine_owner_overrides':
        orderBy = '"routine_event_id" ASC, "date" ASC';
        break;
      case 'local_habit_rest_days':
        orderBy = '"home_id" ASC, "member_id" ASC, "date" ASC';
        break;
      case 'local_file_transfers':
        orderBy = '"file_id" ASC';
        break;
      default:
        orderBy = '"id" ASC';
    }
    final rows = await db
        .customSelect('SELECT * FROM "$name" ORDER BY $orderBy;')
        .get();
    final hidden = withV20Columns
        ? const <String>{}
        : (_v20AddedColumns[name] ?? const <String>{});
    // V3.21q (schema v25): the account columns are null on every row an
    // older schema wrote; leave them out so older rows compare as before.
    if (name == 'local_accounts') {
      for (final r in rows) {
        for (final c in const ['account_type', 'account_note', 'is_joint']) {
          expect(r.data[c], isNull, reason: 'local_accounts.$c');
        }
      }
    }
    final hiddenV25 = name == 'local_accounts'
        ? const {'account_type', 'account_note', 'is_joint'}
        : const <String>{};
    result[name] = rows
        .map(
          (r) => Map<String, Object?>.from(r.data)
            ..removeWhere(
              (key, _) => hidden.contains(key) || hiddenV25.contains(key),
            ),
        )
        .toList(growable: false);
  }
  return result;
}

void _assertV11ToV12RowsAndDefaults({
  required Map<String, List<Map<String, Object?>>> beforeV11,
  required Map<String, List<Map<String, Object?>>> afterV12,
}) {
  for (final tableName in _v11TableNames) {
    final beforeRows = beforeV11[tableName]!;
    final afterRows = afterV12[tableName]!;
    expect(
      afterRows.length,
      beforeRows.length,
      reason: 'Row count for $tableName must be identical after migration.',
    );
    expect(
      beforeRows.length,
      greaterThanOrEqualTo(2),
      reason: 'Every v11 table must be populated with multiple rows ($tableName).',
    );

    if (tableName == 'local_calendar_events' ||
        tableName == 'local_routine_events') {
      for (var i = 0; i < afterRows.length; i++) {
        final copy = Map<String, Object?>.from(afterRows[i]);
        expect(
          copy.containsKey('owner'),
          isTrue,
          reason: '$tableName must have the new owner column.',
        );
        final ownerVal = copy.remove('owner');
        expect(
          ownerVal,
          'both',
          reason: 'Existing rows in $tableName must default owner to "both".',
        );
        expect(
          copy,
          equals(beforeRows[i]),
          reason: 'Every pre-existing column in $tableName row $i must be untouched.',
        );
      }
    } else if (tableName == 'local_list_items') {
      for (var i = 0; i < afterRows.length; i++) {
        final copy = Map<String, Object?>.from(afterRows[i]);
        expect(
          copy.containsKey('owner'),
          isTrue,
          reason: 'local_list_items must have the new owner column.',
        );
        final ownerVal = copy.remove('owner');
        expect(
          ownerVal,
          isNull,
          reason: 'Existing rows in local_list_items must default owner to NULL.',
        );
        expect(
          copy,
          equals(beforeRows[i]),
          reason: 'Every pre-existing column in local_list_items row $i must be untouched.',
        );
      }
    } else if (tableName == 'local_subscriptions') {
      for (var i = 0; i < afterRows.length; i++) {
        final copy = Map<String, Object?>.from(afterRows[i]);
        for (final col in _v17SubscriptionAddedColumns) {
          expect(
            copy.containsKey(col),
            isTrue,
            reason: 'local_subscriptions must have schema v17 column $col.',
          );
          copy.remove(col);
        }
        expect(
          copy,
          equals(beforeRows[i]),
          reason:
              'Every pre-existing v2 column in local_subscriptions row $i must be untouched.',
        );
      }
    } else if (tableName == 'local_expenses') {
      for (var i = 0; i < afterRows.length; i++) {
        final copy = Map<String, Object?>.from(afterRows[i]);
        expect(
          copy.containsKey('account_ref'),
          isTrue,
          reason: 'local_expenses must have schema v18 account_ref column.',
        );
        expect(
          copy.remove('account_ref'),
          isNull,
          reason: 'Existing local_expenses rows must keep account_ref NULL.',
        );
        expect(
          copy,
          equals(beforeRows[i]),
          reason:
              'Every pre-existing column in local_expenses row $i must be untouched.',
        );
      }
    } else {
      expect(
        afterRows,
        equals(beforeRows),
        reason: 'Table $tableName must be 100% identical before and after migration.',
      );
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  group('Drift schema & migration safety (v11 -> v12)', () {
    test(
        'schema snapshot ratchet: AppDatabase.schemaVersion has a matching snapshot in drift_schemas/',
        () async {
      final schemaDir = Directory('drift_schemas');
      expect(
        schemaDir.existsSync(),
        isTrue,
        reason: 'drift_schemas/ directory must exist at the repo root.',
      );

      final versionPattern = RegExp(r'drift_schema_v(\d+)\.json$');
      final snapshotVersions = schemaDir
          .listSync()
          .whereType<File>()
          .map((f) => versionPattern.firstMatch(f.path))
          .whereType<RegExpMatch>()
          .map((m) => int.parse(m.group(1)!))
          .toList()
        ..sort();

      expect(
        snapshotVersions,
        isNotEmpty,
        reason: 'No drift_schema_vN.json files found in drift_schemas/.',
      );

      final newestSnapshot = snapshotVersions.last;
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      expect(db.schemaVersion, 25);
      expect(
        db.schemaVersion,
        lessThanOrEqualTo(newestSnapshot),
        reason:
            'AppDatabase.schemaVersion (${db.schemaVersion}) is ahead of the newest '
            'snapshot in drift_schemas/ (v$newestSnapshot).',
      );
      expect(
        GeneratedHelper.versions,
        contains(db.schemaVersion),
        reason:
            'test/drift/generated/schema.dart does not include v${db.schemaVersion}.',
      );
    });

    test('SchemaVerifier validates v11 -> v19 migration and v19 snapshot',
        () async {
      final connection = await verifier.startAt(11);
      final db = AppDatabase(connection);
      addTearDown(db.close);

      await verifier.migrateAndValidate(
        db,
        20,
        options: const ValidationOptions(validateDropped: true),
      );
    });

    test(
        'v11 database populated with every table filled (multiple rows, private records, EMIs, check-ins, pending outbox) -> migrate to v19 -> identical rows, defaults set, outbox untouched, user_version = 19',
        () async {
      final schema = await verifier.schemaAt(11);

      // 1. Populate v11 database with multiple rows in all 17 tables.
      final oldDb = v11.DatabaseAtV11(schema.newConnection());
      await _populateV11Database(oldDb);
      final beforeV11 = await _dumpRawTables(oldDb, _v11TableNames);
      await oldDb.close();

      // 2. Run migration from v11 to v19 and validate schema.
      final migratedDb = AppDatabase(schema.newConnection());
      await verifier.migrateAndValidate(
        migratedDb,
        20,
        options: const ValidationOptions(validateDropped: true),
      );
      await migratedDb.close();

      // 3. Re-open with AppDatabase and verify user_version = 19, all 17 v11 tables,
      //    the new defaults, the untouched outbox, and the post-v11 tables.
      final db = AppDatabase(schema.newConnection());
      addTearDown(db.close);

      final userVersionRow =
          await db.customSelect('PRAGMA user_version;').getSingle();
      expect(userVersionRow.read<int>('user_version'), 25);
      expect(db.allTables.length, 48);

      final afterV12 = await _dumpRawTables(db, _v11TableNames);
      _assertV11ToV12RowsAndDefaults(
        beforeV11: beforeV11,
        afterV12: afterV12,
      );

      // Explicitly verify outbox rows (including pending savedLocally events) are untouched.
      expect(afterV12['local_outbox_events'], equals(beforeV11['local_outbox_events']));
      final outboxRows = await db.select(db.localOutboxEvents).get();
      expect(outboxRows, hasLength(3));
      expect(
        outboxRows.where((e) => e.syncStatus == 'savedLocally').map((e) => e.id),
        containsAll(['outbox_pending_2', 'outbox_pending_3']),
      );

      // Verify typed Drift getters on the migrated columns.
      final events = await db.select(db.localCalendarEvents).get();
      expect(events.map((e) => e.owner).toList(), ['both', 'both']);

      final routineEvents = await db.select(db.localRoutineEvents).get();
      expect(routineEvents.map((e) => e.owner).toList(), ['both', 'both']);

      final listItems = await db.select(db.localListItems).get();
      expect(listItems.map((i) => i.owner).toList(), [null, null, null]);

      // Verify the two new tables exist and are empty.
      final pets = await db.select(db.localPets).get();
      expect(pets, isEmpty);
      final petTags = await db.select(db.localPetTags).get();
      expect(petTags, isEmpty);
    });

    test('migrate twice (an idempotent second open on disk) -> no change',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('cove_v12_idempotent_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
      final dbFile = File('${tempDir.path}/cove_db.sqlite');

      // 1. Create and populate a real v11 database file on disk.
      final schema11 = await verifier.schemaAt(11);
      schema11.rawDatabase.execute(
        "VACUUM INTO '${dbFile.path.replaceAll("'", "''")}';",
      );
      schema11.rawDatabase.close();

      final v11OnDisk = v11.DatabaseAtV11(NativeDatabase(dbFile));
      await _populateV11Database(v11OnDisk);
      final beforeV11 = await _dumpRawTables(v11OnDisk, _v11TableNames);
      await v11OnDisk.close();

      // 2. First open with AppDatabase -> migrates 11 -> 19.
      final firstOpenDb = AppDatabase(NativeDatabase(dbFile));
      final verAfterFirst =
          await firstOpenDb.customSelect('PRAGMA user_version;').getSingle();
      expect(verAfterFirst.read<int>('user_version'), 25);

      // Also insert a pet and a custom owner on one event after first migration
      // to prove a second open doesn't overwrite or reset anything.
      final allTableNames =
          firstOpenDb.allTables.map((t) => t.actualTableName).toList();
      final snapshotAfterFirstMigrate =
          await _dumpRawTables(firstOpenDb, allTableNames);
      _assertV11ToV12RowsAndDefaults(
        beforeV11: beforeV11,
        afterV12: snapshotAfterFirstMigrate,
      );
      await firstOpenDb.close();

      // 3. Second open (idempotent open) on the same SQLite file.
      final secondOpenDb = AppDatabase(NativeDatabase(dbFile));
      addTearDown(secondOpenDb.close);

      final verAfterSecond =
          await secondOpenDb.customSelect('PRAGMA user_version;').getSingle();
      expect(verAfterSecond.read<int>('user_version'), 25);

      final snapshotAfterSecondOpen =
          await _dumpRawTables(secondOpenDb, allTableNames);
      expect(
        snapshotAfterSecondOpen,
        equals(snapshotAfterFirstMigrate),
        reason: 'Opening an already-migrated v12 database a second time must not alter any table or row.',
      );
    });

    test(
        'a v11 backup file (made with existing backup code from populated v11 DB) restored into v12 app -> identical rows, defaults filled',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('cove_v11_backup_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });

      // Fast Argon2id parameters for unit test speed while exercising full BackupCrypto seal/open.
      final fastKdf = BackupKdfParams(
        salt: BackupCrypto.randomBytes(BackupKdfParams.saltLength),
        memoryKiB: 64,
        iterations: 1,
        parallelism: 1,
      );
      const passphrase = 'correct horse battery staple';

      // 1. Populate a v11 database and export a backup using the real BackupSnapshotService + BackupCrypto.
      final schema11 = await verifier.schemaAt(11);
      final oldDb = v11.DatabaseAtV11(schema11.newConnection());
      await _populateV11Database(oldDb);
      final beforeV11 = await _dumpRawTables(oldDb, _v11TableNames);
      await oldDb.close();

      final v11KeyStore = HomeKeyStore();
      final homeKey = BackupCrypto.randomBytes(32);
      await v11KeyStore.saveKey('home_cove_1', homeKey);

      final v11AppDb = _AppDatabaseAtV11(schema11.newConnection());
      final v11Exporter = BackupSnapshotService(
        db: v11AppDb,
        keyStore: v11KeyStore,
      );
      final exportedV11Payload = await v11Exporter.export();
      expect(exportedV11Payload['schemaVersion'], 11);
      await v11AppDb.close();

      final kek = await BackupCrypto.deriveKey(passphrase, fastKdf);
      final sealedV11Bytes = BackupCrypto.seal(
        payload: exportedV11Payload,
        kek: kek,
        kdf: fastKdf,
        schemaVersion: 11,
        appVersion: '2.0.2+31',
        createdAt: _t2,
      );

      final backupFile = File('${tempDir.path}/cove_v11.covebackup');
      await backupFile.writeAsBytes(sealedV11Bytes, flush: true);

      // 2. Open the v11 backup file and restore it into a fresh v12 AppDatabase.
      final opened = await BackupCrypto.open(
        envelopeBytes: await backupFile.readAsBytes(),
        passphrase: passphrase,
      );
      expect(opened.envelope.schemaVersion, 11);

      final v12Db = AppDatabase(NativeDatabase.memory());
      addTearDown(v12Db.close);
      final v12KeyStore = HomeKeyStore();
      final v12Restorer = BackupSnapshotService(
        db: v12Db,
        keyStore: v12KeyStore,
      );
      await v12Restorer.restore(opened.payload);

      // 3. Verify every row across all 17 v11 tables is identical and the new v12
      //    columns hold their defaults (owner = 'both' on events & routine events, NULL on list items).
      final afterRestoreV12 = await _dumpRawTables(v12Db, _v11TableNames);
      _assertV11ToV12RowsAndDefaults(
        beforeV11: beforeV11,
        afterV12: afterRestoreV12,
      );

      expect(await v12Db.select(v12Db.localPets).get(), isEmpty);
      expect(await v12Db.select(v12Db.localPetTags).get(), isEmpty);
      expect(await v12KeyStore.getKey('home_cove_1'), equals(homeKey));
    });

    test(
        'a v12 backup restored into a v11 app is refused with the existing "newer version of Cove" message',
        () async {
      final fastKdf = BackupKdfParams(
        salt: BackupCrypto.randomBytes(BackupKdfParams.saltLength),
        memoryKiB: 64,
        iterations: 1,
        parallelism: 1,
      );
      const passphrase = 'correct horse battery staple';

      // 1. Export and seal a backup from a current AppDatabase (v17).
      final v13Db = AppDatabase(NativeDatabase.memory());
      addTearDown(v13Db.close);
      final keyStore = HomeKeyStore();
      final v13Exporter = BackupSnapshotService(
        db: v13Db,
        keyStore: keyStore,
      );
      final v13Payload = await v13Exporter.export();
      expect(v13Payload['schemaVersion'], 25);

      final kek = await BackupCrypto.deriveKey(passphrase, fastKdf);
      final sealedV13Bytes = BackupCrypto.seal(
        payload: v13Payload,
        kek: kek,
        kdf: fastKdf,
        schemaVersion: 25,
        appVersion: '3.0.0-alpha.1+3',
        createdAt: _t2,
      );

      final openedV13 = await BackupCrypto.open(
        envelopeBytes: sealedV13Bytes,
        passphrase: passphrase,
      );
      expect(openedV13.envelope.schemaVersion, 25);

      // 2. Attempt to restore the v13 backup into a v11 app -> refused.
      final schema11 = await verifier.schemaAt(11);
      final v11AppDb = _AppDatabaseAtV11(schema11.newConnection());
      addTearDown(v11AppDb.close);

      final v11Restorer = BackupSnapshotService(
        db: v11AppDb,
        keyStore: keyStore,
      );

      await expectLater(
        () => v11Restorer.restore(openedV13.payload),
        throwsA(
          isA<BackupFormatException>().having(
            (e) => e.message,
            'message',
            'This backup was made by a newer version of Cove. Update the app to restore it.',
          ),
        ),
      );
    });

    test(
        'background paths: a v11 file and a v12 app make both widget tick and read-only notification connection refuse, and the app applies the intent after it migrates to v12',
        () async {
      await withClock(Clock.fixed(_t2), () async {
        final tempDir = await Directory.systemTemp.createTemp('cove_v11_bg_refuse_');
        addTearDown(() async {
          if (tempDir.existsSync()) {
            await tempDir.delete(recursive: true);
          }
        });
        final dbFile = File('${tempDir.path}/cove_db.sqlite');

        // 1. Create a real v11 database file on disk (PRAGMA user_version = 11)
        //    with populated rows, including uncompleted list item 'item_open_2'.
        final schema11 = await verifier.schemaAt(11);
        schema11.rawDatabase.execute(
          "VACUUM INTO '${dbFile.path.replaceAll("'", "''")}';",
        );
        schema11.rawDatabase.close();

        final v11OnDisk = v11.DatabaseAtV11(NativeDatabase(dbFile));
        await _populateV11Database(v11OnDisk);
        final verBefore =
            await v11OnDisk.customSelect('PRAGMA user_version;').getSingle();
        expect(verBefore.read<int>('user_version'), 11);
        await v11OnDisk.close();

        final prefs = await SharedPreferences.getInstance();
        final keyStore = HomeKeyStore();
        await keyStore.saveKey('home_cove_1', BackupCrypto.randomBytes(32));

        // 2. Direct helper checks: both background open helpers refuse the v11 file.
        final writableBgDb =
            await AppDatabase.openBackgroundWritableIfSchemaMatches(
          file: dbFile,
        );
        expect(writableBgDb, isNull);

        final readOnlyBgDb =
            await AppDatabase.openBackgroundReadOnlyIfSchemaMatches(
          file: dbFile,
        );
        expect(readOnlyBgDb, isNull);

        // 3. Background notification path refuses to open the mismatched v11 DB.
        var notifDbOpenedCount = 0;
        var notifDbRefusedCount = 0;
        final notifSink = _FakeNotificationSink();

        await NotificationService.handleBackgroundRemoteMessage(
          RemoteMessage(
            data: <String, dynamic>{
              'home_id': 'home_cove_1',
              'event_id': 'activity_evt_2',
              'event_type': 'expense_logged',
            },
          ),
          databaseFile: dbFile,
          onReadOnlyDatabaseOpened: () => notifDbOpenedCount += 1,
          onReadOnlyDatabaseRefusedSchemaMismatch: () =>
              notifDbRefusedCount += 1,
          sinkOverride: notifSink,
          sharedPreferencesOverride: prefs,
          keyStoreOverride: keyStore,
          viewerUserIdOverride: 'user_ancy',
        );
        expect(notifDbOpenedCount, 0);
        expect(notifDbRefusedCount, 1);

        // 4. Background widget tick refuses to touch the v11 DB and queues the intent.
        var widgetBgDbOpenedCount = 0;
        final bgTickResult = await CoveWidgetTickService.handleWidgetTick(
          kind: WidgetTickKind.listItem,
          recordId: 'item_open_2',
          databaseFile: dbFile,
          sharedPreferencesOverride: prefs,
          keyStoreOverride: keyStore,
          viewerUserIdOverride: 'user_saba',
          onBackgroundDatabaseOpened: () => widgetBgDbOpenedCount += 1,
        );
        expect(bgTickResult.outcome, WidgetTickOutcome.refusedSchemaMismatch);
        expect(bgTickResult.wroteToDatabase, isFalse);
        expect(widgetBgDbOpenedCount, 0);

        final queuedIntents =
            await WidgetTickIntentLog(prefs).getUnappliedIntents();
        expect(queuedIntents, hasLength(1));
        expect(queuedIntents.single.recordId, 'item_open_2');

        // Confirm the SQLite file is still at user_version = 11 and 'item_open_2' is still open.
        final v11Check = v11.DatabaseAtV11(NativeDatabase(dbFile));
        final verStill11 =
            await v11Check.customSelect('PRAGMA user_version;').getSingle();
        expect(verStill11.read<int>('user_version'), 11);
        final itemStillOpen = await (v11Check.select(v11Check.localListItems)
              ..where((t) => t.id.equals('item_open_2')))
            .getSingle();
        expect(itemStillOpen.isCompleted, 0);
        await v11Check.close();

        // 5. Now the current app opens the file -> migrates 11 -> 18 -> replays the queued intent.
        final appDb = AppDatabase(NativeDatabase(dbFile));
        addTearDown(appDb.close);

        final verAfterMigrate =
            await appDb.customSelect('PRAGMA user_version;').getSingle();
        expect(verAfterMigrate.read<int>('user_version'), 25);

        final mainTickService = CoveWidgetTickService(
          appDatabase: appDb,
          sharedPreferences: prefs,
          homeKeyStore: keyStore,
          getCurrentUserId: () => 'user_saba',
        );
        final replayed =
            await mainTickService.replayUnappliedIntentsOnAppStart();
        expect(replayed, hasLength(1));
        expect(replayed.single.outcome, WidgetTickOutcome.appliedOnAppStart);
        expect(replayed.single.wroteToDatabase, isTrue);

        // Verify 'item_open_2' is now completed in the v12 DB and the intent log is cleared.
        final completedItem = await (appDb.select(appDb.localListItems)
              ..where((t) => t.id.equals('item_open_2')))
            .getSingle();
        expect(completedItem.isCompleted, isTrue);
        expect(completedItem.completedBy, 'user_saba');
        expect(completedItem.owner, isNull);

        expect(
          await WidgetTickIntentLog(prefs).getUnappliedIntents(),
          isEmpty,
        );
      });
    });

    test(
        'two devices tag the same pet on the same record offline -> after both sync, exactly one tag (whichever device id arrives second is a no-op)',
        () async {
      // Simulate two devices (Saba's Fold and Ancy's Pixel), each migrated from v11 -> v12.
      final schemaA = await verifier.schemaAt(11);
      final oldDbA = v11.DatabaseAtV11(schemaA.newConnection());
      await _populateV11Database(oldDbA);
      await oldDbA.close();
      final dbA = AppDatabase(schemaA.newConnection());
      addTearDown(dbA.close);

      final schemaB = await verifier.schemaAt(11);
      final oldDbB = v11.DatabaseAtV11(schemaB.newConnection());
      await _populateV11Database(oldDbB);
      await oldDbB.close();
      final dbB = AppDatabase(schemaB.newConnection());
      addTearDown(dbB.close);

      final storeA = LocalStateStoreImpl(dbA);
      final storeB = LocalStateStoreImpl(dbB);

      // Verify the lookup index on (record_kind, record_id) and unique index on
      // (pet_id, record_kind, record_id) exist on both migrated v12 databases.
      for (final db in [dbA, dbB]) {
        final indexRows = await db
            .customSelect("PRAGMA index_list('local_pet_tags');")
            .get();
        final indexNames =
            indexRows.map((r) => r.read<String>('name')).toList();
        expect(indexNames, contains('idx_local_pet_tags_record'));
        expect(
          indexRows.where((r) => r.read<int>('unique') == 1).length,
          greaterThanOrEqualTo(2), // PK (id) + UNIQUE (pet_id, record_kind, record_id)
        );
      }

      // Both devices have the same pet ('pet_milo') and expense ('exp_dinner_1').
      final petPayload = <String, dynamic>{
        'id': 'pet_milo',
        'home_id': 'home_cove_1',
        'name': 'Milo',
        'created_by': 'user_saba',
        'created_at': _t1.toIso8601String(),
        'is_archived': false,
      };
      await storeA.applyEvent(
        eventId: 'evt_pet_created_1',
        homeId: 'home_cove_1',
        eventType: 'pet_created',
        payload: petPayload,
        timestamp: _t1,
        authorId: 'user_saba',
      );
      await storeB.applyEvent(
        eventId: 'evt_pet_created_1',
        homeId: 'home_cove_1',
        eventType: 'pet_created',
        payload: petPayload,
        timestamp: _t1,
        authorId: 'user_saba',
      );

      // Offline: Saba tags Milo on 'exp_dinner_1' on Device A with id 'tag_saba_fold'.
      final tagEventA = <String, dynamic>{
        'id': 'tag_saba_fold',
        'home_id': 'home_cove_1',
        'pet_id': 'pet_milo',
        'record_kind': 'expense',
        'record_id': 'exp_dinner_1',
        'created_at': _t2.toIso8601String(),
      };
      await storeA.applyEvent(
        eventId: 'evt_tag_a',
        homeId: 'home_cove_1',
        eventType: 'pet_tag_added',
        payload: tagEventA,
        timestamp: _t2,
        authorId: 'user_saba',
      );

      // Offline: Ancy tags Milo on the same 'exp_dinner_1' on Device B with a DIFFERENT id 'tag_ancy_pixel'.
      final tagEventB = <String, dynamic>{
        'id': 'tag_ancy_pixel',
        'home_id': 'home_cove_1',
        'pet_id': 'pet_milo',
        'record_kind': 'expense',
        'record_id': 'exp_dinner_1',
        'created_at': _t2.add(const Duration(seconds: 15)).toIso8601String(),
      };
      await storeB.applyEvent(
        eventId: 'evt_tag_b',
        homeId: 'home_cove_1',
        eventType: 'pet_tag_added',
        payload: tagEventB,
        timestamp: _t2.add(const Duration(seconds: 15)),
        authorId: 'user_ancy',
      );

      // Both devices now come online and sync each other's pet_tag_added event:
      // - On Device A, Ancy's 'tag_ancy_pixel' arrives second -> no-op.
      await storeA.applyEvent(
        eventId: 'evt_tag_b',
        homeId: 'home_cove_1',
        eventType: 'pet_tag_added',
        payload: tagEventB,
        timestamp: _t2.add(const Duration(seconds: 15)),
        authorId: 'user_ancy',
      );
      // - On Device B, Saba's 'tag_saba_fold' arrives second -> no-op.
      await storeB.applyEvent(
        eventId: 'evt_tag_a',
        homeId: 'home_cove_1',
        eventType: 'pet_tag_added',
        payload: tagEventA,
        timestamp: _t2,
        authorId: 'user_saba',
      );

      final tagsOnA = await (dbA.select(dbA.localPetTags)
            ..where((t) =>
                t.recordKind.equals('expense') &
                t.recordId.equals('exp_dinner_1')))
          .get();
      expect(tagsOnA, hasLength(1));
      expect(tagsOnA.single.petId, 'pet_milo');
      expect(tagsOnA.single.id, 'tag_saba_fold');

      final tagsOnB = await (dbB.select(dbB.localPetTags)
            ..where((t) =>
                t.recordKind.equals('expense') &
                t.recordId.equals('exp_dinner_1')))
          .get();
      expect(tagsOnB, hasLength(1));
      expect(tagsOnB.single.petId, 'pet_milo');
      expect(tagsOnB.single.id, 'tag_ancy_pixel');
    });
  });

  group('Drift schema & migration safety (v12 -> v17, LocalHomeLayouts, LocalBudgetMonths, Income, Reports & Commitments)', () {
    test('SchemaVerifier validates v12 -> v17 migration and v17 snapshot',
        () async {
      final connection = await verifier.startAt(12);
      final db = AppDatabase(connection);
      addTearDown(db.close);

      await verifier.migrateAndValidate(
        db,
        17,
        options: const ValidationOptions(validateDropped: true),
      );
    });

    test(
        'populated v12 database (including pets, pet tags, and pending outbox) -> migrate to v15 -> identical rows, local_home_layouts & local_budget_months created',
        () async {
      final schema12 = await verifier.schemaAt(12);
      final oldV12 = v12.DatabaseAtV12(schema12.newConnection());

      await oldV12.into(oldV12.localHomes).insert(
            v12.LocalHomesCompanion.insert(
              id: 'home_cove_1',
              name: 'Bandra Sanctuary',
              monthlyBudget: const Value(50000.0),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
            ),
          );
      await oldV12.into(oldV12.localPets).insert(
            v12.LocalPetsCompanion.insert(
              id: 'pet_lyla',
              homeId: 'home_cove_1',
              name: 'Lyla',
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
            ),
          );
      await oldV12.into(oldV12.localPetTags).insert(
            v12.LocalPetTagsCompanion.insert(
              id: 'ptag_1',
              homeId: 'home_cove_1',
              petId: 'pet_lyla',
              recordKind: 'expense',
              recordId: 'exp_vet_1',
              createdAt: _sec(_t2),
            ),
          );
      await oldV12.into(oldV12.localOutboxEvents).insert(
            v12.LocalOutboxEventsCompanion.insert(
              id: 'outbox_v12_pending',
              homeId: 'home_cove_1',
              actorId: 'user_saba',
              eventType: 'expense_logged',
              payloadJson: '{"id":"exp_vet_1"}',
              encryptedPayload: 'nonce_v12:cipher_v12',
              createdAt: _sec(_t2),
              syncStatus: const Value('savedLocally'),
            ),
          );

      final v12TableNames =
          oldV12.allTables.map((t) => t.actualTableName).toList();
      expect(v12TableNames, hasLength(19));
      final beforeV12 = await _dumpRawTables(oldV12, v12TableNames);
      await oldV12.close();

      // Migrate v12 -> v19 and validate schema.
      final migratedDb = AppDatabase(schema12.newConnection());
      await verifier.migrateAndValidate(
        migratedDb,
        20,
        options: const ValidationOptions(validateDropped: true),
      );
      await migratedDb.close();

      final db = AppDatabase(schema12.newConnection());
      addTearDown(db.close);

      final verRow = await db.customSelect('PRAGMA user_version;').getSingle();
      expect(verRow.read<int>('user_version'), 25);
      expect(db.allTables.length, 48);

      final afterV14 = await _dumpRawTables(db, v12TableNames);
      expect(afterV14, equals(beforeV12));
      expect(await db.select(db.localHomeLayouts).get(), isEmpty);
      expect(await db.select(db.localBudgetMonths).get(), isEmpty);

      // Legacy monthlyBudget column on LocalHomes remains untouched.
      final homeAfter = await (db.select(db.localHomes)
            ..where((t) => t.id.equals('home_cove_1')))
          .getSingle();
      expect(homeAfter.monthlyBudget, 50000.0);

      // Verify unique constraint on (home_id, member_id) and local-only upsert
      // leaving local_outbox_events untouched.
      await db.upsertHomeLayout(
        id: 'layout_saba_1',
        homeId: 'home_cove_1',
        memberId: 'user_saba',
        layoutJson: '[{"kind":"spent","size":"half","options":{}}]',
        updatedAt: _t2,
      );
      await db.upsertHomeLayout(
        id: 'layout_saba_second_id',
        homeId: 'home_cove_1',
        memberId: 'user_saba',
        layoutJson: '[{"kind":"bills","size":"half","options":{}}]',
        updatedAt: _t3,
      );

      final layouts = await db.select(db.localHomeLayouts).get();
      expect(layouts, hasLength(1));
      expect(layouts.single.id, 'layout_saba_1');
      expect(
        layouts.single.layoutJson,
        '[{"kind":"bills","size":"half","options":{}}]',
      );

      // Outbox is completely untouched by LocalHomeLayouts writes.
      final outboxAfter = await db.select(db.localOutboxEvents).get();
      expect(outboxAfter, hasLength(1));
      expect(outboxAfter.single.id, 'outbox_v12_pending');
    });

    test(
        'v12 backup restores cleanly into v14 app; v14 backup with LocalHomeLayouts round-trips to v14 and is refused by v12 app',
        () async {
      final fastKdf = BackupKdfParams(
        salt: BackupCrypto.randomBytes(BackupKdfParams.saltLength),
        memoryKiB: 64,
        iterations: 1,
        parallelism: 1,
      );
      const passphrase = 'two lives one calm home';

      // 1. Export a v12 backup and restore into v14 -> succeeds with empty LocalHomeLayouts & LocalBudgetMonths.
      final schema12 = await verifier.schemaAt(12);
      final v12RawDb = v12.DatabaseAtV12(schema12.newConnection());
      await v12RawDb.into(v12RawDb.localHomes).insert(
            v12.LocalHomesCompanion.insert(
              id: 'home_cove_1',
              name: 'Our Cove',
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
            ),
          );
      await v12RawDb.close();

      final v12KeyStore = HomeKeyStore();
      final homeKey = BackupCrypto.randomBytes(32);
      await v12KeyStore.saveKey('home_cove_1', homeKey);

      final v12AppDb = _AppDatabaseAtV12(schema12.newConnection());
      final v12Payload = await BackupSnapshotService(
        db: v12AppDb,
        keyStore: v12KeyStore,
      ).export();
      expect(v12Payload['schemaVersion'], 12);
      expect(
        (v12Payload['tables'] as Map).containsKey('local_home_layouts'),
        isFalse,
      );
      expect(
        (v12Payload['tables'] as Map).containsKey('local_budget_months'),
        isFalse,
      );

      final v14TargetFromV12 = AppDatabase(NativeDatabase.memory());
      addTearDown(v14TargetFromV12.close);
      await BackupSnapshotService(
        db: v14TargetFromV12,
        keyStore: HomeKeyStore(),
      ).restore(v12Payload);
      expect(
        await v14TargetFromV12.select(v14TargetFromV12.localHomes).get(),
        hasLength(1),
      );
      expect(
        await v14TargetFromV12.select(v14TargetFromV12.localHomeLayouts).get(),
        isEmpty,
      );
      expect(
        await v14TargetFromV12.select(v14TargetFromV12.localBudgetMonths).get(),
        isEmpty,
      );

      // 2. Populate LocalHomeLayouts on v14, seal backup, restore into fresh v14,
      //    and verify full round-trip + refusal on v12.
      await v14TargetFromV12.upsertHomeLayout(
        id: 'home_layout_home_cove_1_user_saba',
        homeId: 'home_cove_1',
        memberId: 'user_saba',
        layoutJson:
            '[{"kind":"bills","size":"half","options":{}},{"kind":"habit","size":"half","options":{"habitId":"hab_walk"}}]',
        updatedAt: _t2,
      );
      await v14TargetFromV12.upsertHomeLayout(
        id: 'home_layout_home_cove_1_user_ancy',
        homeId: 'home_cove_1',
        memberId: 'user_ancy',
        layoutJson: '[{"kind":"spent","size":"half","options":{}}]',
        updatedAt: _t3,
      );

      final v14Payload = await BackupSnapshotService(
        db: v14TargetFromV12,
        keyStore: v12KeyStore,
      ).export();
      expect(v14Payload['schemaVersion'], 25);
      expect(
        (v14Payload['tables'] as Map)['local_home_layouts'],
        hasLength(2),
      );

      final kek = await BackupCrypto.deriveKey(passphrase, fastKdf);
      final sealedV14 = BackupCrypto.seal(
        payload: v14Payload,
        kek: kek,
        kdf: fastKdf,
        schemaVersion: 25,
        appVersion: '3.0.0-alpha.1+3',
        createdAt: _t3,
      );
      final openedV14 = await BackupCrypto.open(
        envelopeBytes: sealedV14,
        passphrase: passphrase,
      );

      final freshV14 = AppDatabase(NativeDatabase.memory());
      addTearDown(freshV14.close);
      await BackupSnapshotService(
        db: freshV14,
        keyStore: HomeKeyStore(),
      ).restore(openedV14.payload);

      final sabaRestored =
          await freshV14.getHomeLayout('home_cove_1', 'user_saba');
      final ancyRestored =
          await freshV14.getHomeLayout('home_cove_1', 'user_ancy');
      expect(sabaRestored, isNotNull);
      expect(
        sabaRestored!.layoutJson,
        '[{"kind":"bills","size":"half","options":{}},{"kind":"habit","size":"half","options":{"habitId":"hab_walk"}}]',
      );
      expect(ancyRestored, isNotNull);
      expect(
        ancyRestored!.layoutJson,
        '[{"kind":"spent","size":"half","options":{}}]',
      );

      await expectLater(
        () => BackupSnapshotService(
          db: v12AppDb,
          keyStore: HomeKeyStore(),
        ).restore(openedV14.payload),
        throwsA(
          isA<BackupFormatException>().having(
            (e) => e.message,
            'message',
            'This backup was made by a newer version of Cove. Update the app to restore it.',
          ),
        ),
      );
      await v12AppDb.close();
    });
  });

  group('Drift schema & migration safety (v13 -> v17, LocalBudgetMonths, Income, Reports & Commitments)', () {
    test('SchemaVerifier validates v13 -> v17 migration and v17 snapshot',
        () async {
      final connection = await verifier.startAt(13);
      final db = AppDatabase(connection);
      addTearDown(db.close);

      await verifier.migrateAndValidate(
        db,
        17,
        options: const ValidationOptions(validateDropped: true),
      );
    });

    test(
        'populated v13 database (including monthlyBudget, LocalHomeLayouts, pets, and pending outbox) -> migrate to v15 -> identical rows, local_budget_months & income tables created',
        () async {
      final schema13 = await verifier.schemaAt(13);
      final oldV13 = v13.DatabaseAtV13(schema13.newConnection());

      await oldV13.into(oldV13.localHomes).insert(
            v13.LocalHomesCompanion.insert(
              id: 'home_cove_1',
              name: 'Bandra Sanctuary',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
            ),
          );
      await oldV13.into(oldV13.localHomeLayouts).insert(
            v13.LocalHomeLayoutsCompanion.insert(
              id: 'home_layout_home_cove_1_user_saba',
              homeId: 'home_cove_1',
              memberId: 'user_saba',
              layoutJson: '[{"kind":"spent","size":"half","options":{}}]',
              updatedAt: _sec(_t2),
            ),
          );
      await oldV13.into(oldV13.localPets).insert(
            v13.LocalPetsCompanion.insert(
              id: 'pet_lyla',
              homeId: 'home_cove_1',
              name: 'Lyla',
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
            ),
          );
      await oldV13.into(oldV13.localOutboxEvents).insert(
            v13.LocalOutboxEventsCompanion.insert(
              id: 'outbox_v13_pending',
              homeId: 'home_cove_1',
              actorId: 'user_saba',
              eventType: 'expense_logged',
              payloadJson: '{"id":"exp_1"}',
              encryptedPayload: 'nonce_v13:cipher_v13',
              createdAt: _sec(_t2),
              syncStatus: const Value('savedLocally'),
            ),
          );

      final v13TableNames =
          oldV13.allTables.map((t) => t.actualTableName).toList();
      expect(v13TableNames, hasLength(20));
      final beforeV13 = await _dumpRawTables(oldV13, v13TableNames);
      await oldV13.close();

      // Migrate v13 -> v19 and validate against drift_schema_v19.json.
      final migratedDb = AppDatabase(schema13.newConnection());
      await verifier.migrateAndValidate(
        migratedDb,
        20,
        options: const ValidationOptions(validateDropped: true),
      );
      await migratedDb.close();

      final db = AppDatabase(schema13.newConnection());
      addTearDown(db.close);

      final verRow = await db.customSelect('PRAGMA user_version;').getSingle();
      expect(verRow.read<int>('user_version'), 25);
      expect(db.allTables.length, 48);

      final afterV14 = await _dumpRawTables(db, v13TableNames);
      expect(afterV14, equals(beforeV13));
      expect(await db.select(db.localBudgetMonths).get(), isEmpty);
      expect(await db.select(db.localIncomes).get(), isEmpty);
      expect(await db.select(db.localIncomeAmounts).get(), isEmpty);
      expect(await db.select(db.localIncomeReceipts).get(), isEmpty);

      // Composite PK (home_id, month): insertOnConflictUpdate updates in place
      // for the same (homeId, month) and keeps distinct months separate.
      await db.into(db.localBudgetMonths).insertOnConflictUpdate(
            LocalBudgetMonthsCompanion.insert(
              homeId: 'home_cove_1',
              month: '2026-10',
              total: const Value(50000.0),
              categoryJson: const Value('{"groceries":12000.0}'),
              updatedAt: _t2,
              updatedBy: 'user_saba',
            ),
          );
      await db.into(db.localBudgetMonths).insertOnConflictUpdate(
            LocalBudgetMonthsCompanion.insert(
              homeId: 'home_cove_1',
              month: '2026-10',
              total: const Value(54000.0),
              categoryJson: const Value('{"eatingOut":4000.0,"groceries":12000.0}'),
              updatedAt: _t3,
              updatedBy: 'user_ancy',
            ),
          );
      await db.into(db.localBudgetMonths).insertOnConflictUpdate(
            LocalBudgetMonthsCompanion.insert(
              homeId: 'home_cove_1',
              month: '2026-11',
              total: const Value(null),
              categoryJson: const Value('{}'),
              updatedAt: _t3,
              updatedBy: 'user_saba',
            ),
          );

      final budgetRows = await db.getBudgetMonths('home_cove_1');
      expect(budgetRows, hasLength(2));
      expect(budgetRows[0].month, '2026-10');
      expect(budgetRows[0].total, 54000.0);
      expect(budgetRows[0].updatedBy, 'user_ancy');
      expect(budgetRows[1].month, '2026-11');
      expect(budgetRows[1].total, isNull);
    });

    test(
        'v13 backup restores cleanly into v14; v14 backup with LocalBudgetMonths round-trips on v14 and is refused cleanly on v13 leaving v13 untouched',
        () async {
      final fastKdf = BackupKdfParams(
        salt: BackupCrypto.randomBytes(BackupKdfParams.saltLength),
        memoryKiB: 64,
        iterations: 1,
        parallelism: 1,
      );
      const passphrase = 'budget history stays true';

      // 1. Create a populated v13 database and export a v13 backup.
      final schema13 = await verifier.schemaAt(13);
      final v13Seed = v13.DatabaseAtV13(schema13.newConnection());
      await v13Seed.into(v13Seed.localHomes).insert(
            v13.LocalHomesCompanion.insert(
              id: 'home_cove_1',
              name: 'Our Cove',
              currency: const Value('INR'),
              monthlyBudget: const Value(48000.0),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
            ),
          );
      await v13Seed.into(v13Seed.localHomeLayouts).insert(
            v13.LocalHomeLayoutsCompanion.insert(
              id: 'home_layout_home_cove_1_user_saba',
              homeId: 'home_cove_1',
              memberId: 'user_saba',
              layoutJson: '[{"kind":"spent","size":"half","options":{}}]',
              updatedAt: _sec(_t2),
            ),
          );
      await v13Seed.close();

      final v13KeyStore = HomeKeyStore();
      final homeKey = BackupCrypto.randomBytes(32);
      await v13KeyStore.saveKey('home_cove_1', homeKey);

      final v13AppDb = _AppDatabaseAtV13(schema13.newConnection());
      final v13Payload = await BackupSnapshotService(
        db: v13AppDb,
        keyStore: v13KeyStore,
      ).export();
      expect(v13Payload['schemaVersion'], 13);
      expect(
        (v13Payload['tables'] as Map).containsKey('local_budget_months'),
        isFalse,
      );

      // 2. Restore v13 backup into v14 -> succeeds with empty LocalBudgetMonths.
      final v14FromV13 = AppDatabase(NativeDatabase.memory());
      addTearDown(v14FromV13.close);
      await BackupSnapshotService(
        db: v14FromV13,
        keyStore: HomeKeyStore(),
      ).restore(v13Payload);
      final restoredHome = await (v14FromV13.select(v14FromV13.localHomes)
            ..where((t) => t.id.equals('home_cove_1')))
          .getSingle();
      expect(restoredHome.monthlyBudget, 48000.0);
      expect(await v14FromV13.getBudgetMonths('home_cove_1'), isEmpty);

      // 3. Populate LocalBudgetMonths on v14, seal encrypted .covebackup, and
      //    verify v14 -> v14 restore round-trips every budget month row.
      await v14FromV13.into(v14FromV13.localBudgetMonths).insert(
            LocalBudgetMonthsCompanion.insert(
              homeId: 'home_cove_1',
              month: '2026-09',
              total: const Value(48000.0),
              categoryJson: const Value('{"groceries":10000.0}'),
              updatedAt: _t1,
              updatedBy: 'user_saba',
            ),
          );
      await v14FromV13.into(v14FromV13.localBudgetMonths).insert(
            LocalBudgetMonthsCompanion.insert(
              homeId: 'home_cove_1',
              month: '2026-10',
              total: const Value(50000.0),
              categoryJson:
                  const Value('{"eatingOut":4000.0,"groceries":12000.0}'),
              updatedAt: _t2,
              updatedBy: 'user_ancy',
            ),
          );

      final v14Payload = await BackupSnapshotService(
        db: v14FromV13,
        keyStore: v13KeyStore,
      ).export();
      expect(v14Payload['schemaVersion'], 25);
      expect(
        (v14Payload['tables'] as Map)['local_budget_months'],
        hasLength(2),
      );

      final kek = await BackupCrypto.deriveKey(passphrase, fastKdf);
      final sealedV14 = BackupCrypto.seal(
        payload: v14Payload,
        kek: kek,
        kdf: fastKdf,
        schemaVersion: 25,
        appVersion: '3.0.0-alpha.1+3',
        createdAt: _t3,
      );
      final openedV14 = await BackupCrypto.open(
        envelopeBytes: sealedV14,
        passphrase: passphrase,
      );
      expect(openedV14.envelope.schemaVersion, 25);

      final freshV14 = AppDatabase(NativeDatabase.memory());
      addTearDown(freshV14.close);
      final freshV14Keys = HomeKeyStore();
      await BackupSnapshotService(
        db: freshV14,
        keyStore: freshV14Keys,
      ).restore(openedV14.payload);

      final restoredMonths = await freshV14.getBudgetMonths('home_cove_1');
      expect(restoredMonths, hasLength(2));
      expect(restoredMonths[0].month, '2026-09');
      expect(restoredMonths[0].total, 48000.0);
      expect(restoredMonths[0].categoryJson, '{"groceries":10000.0}');
      expect(restoredMonths[1].month, '2026-10');
      expect(restoredMonths[1].total, 50000.0);
      expect(
        restoredMonths[1].categoryJson,
        '{"eatingOut":4000.0,"groceries":12000.0}',
      );
      expect(restoredMonths[1].updatedBy, 'user_ancy');
      expect(await freshV14Keys.getKey('home_cove_1'), equals(homeKey));

      // 4. Attempting to restore the v14 backup onto the v13 build throws
      //    BackupFormatException before touching v13's SQLite data.
      await expectLater(
        () => BackupSnapshotService(
          db: v13AppDb,
          keyStore: HomeKeyStore(),
        ).restore(openedV14.payload),
        throwsA(
          isA<BackupFormatException>().having(
            (e) => e.message,
            'message',
            'This backup was made by a newer version of Cove. Update the app to restore it.',
          ),
        ),
      );

      final v13HomeStillIntact = await (v13AppDb.select(v13AppDb.localHomes)
            ..where((t) => t.id.equals('home_cove_1')))
          .getSingle();
      expect(v13HomeStillIntact.monthlyBudget, 48000.0);
      await v13AppDb.close();
    });
  });

  group(
      'Drift schema & migration safety (v14 -> v15, LocalIncomes, LocalIncomeAmounts, LocalIncomeReceipts)',
      () {
    test('SchemaVerifier validates v14 -> v15 migration and v15 snapshot',
        () async {
      final connection = await verifier.startAt(14);
      final db = AppDatabase(connection);
      addTearDown(db.close);

      await verifier.migrateAndValidate(
        db,
        15,
        options: const ValidationOptions(validateDropped: true),
      );
    });

    test(
        'populated v14 database (including LocalBudgetMonths, LocalHomeLayouts, pets, and pending outbox) -> migrate to v15 -> identical rows, three income tables & index created',
        () async {
      final schema14 = await verifier.schemaAt(14);
      final oldV14 = v14.DatabaseAtV14(schema14.newConnection());

      await oldV14.into(oldV14.localHomes).insert(
            v14.LocalHomesCompanion.insert(
              id: 'home_cove_1',
              name: 'Bandra Sanctuary',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
            ),
          );
      await oldV14.into(oldV14.localHomeLayouts).insert(
            v14.LocalHomeLayoutsCompanion.insert(
              id: 'home_layout_home_cove_1_user_saba',
              homeId: 'home_cove_1',
              memberId: 'user_saba',
              layoutJson: '[{"kind":"spent","size":"half","options":{}}]',
              updatedAt: _sec(_t2),
            ),
          );
      await oldV14.into(oldV14.localBudgetMonths).insert(
            v14.LocalBudgetMonthsCompanion.insert(
              homeId: 'home_cove_1',
              month: '2026-10',
              total: const Value(50000.0),
              categoryJson:
                  const Value('{"eatingOut":4000.0,"groceries":12000.0}'),
              updatedAt: _sec(_t2),
              updatedBy: 'user_saba',
            ),
          );
      await oldV14.into(oldV14.localOutboxEvents).insert(
            v14.LocalOutboxEventsCompanion.insert(
              id: 'outbox_v14_pending',
              homeId: 'home_cove_1',
              actorId: 'user_saba',
              eventType: 'budget_month_updated',
              payloadJson: '{"month":"2026-10","total":50000.0}',
              encryptedPayload: 'nonce_v14:cipher_v14',
              createdAt: _sec(_t2),
              syncStatus: const Value('savedLocally'),
            ),
          );

      final v14TableNames =
          oldV14.allTables.map((t) => t.actualTableName).toList();
      expect(v14TableNames, hasLength(21));
      final beforeV14 = await _dumpRawTables(oldV14, v14TableNames);
      await oldV14.close();

      final migratedDb = AppDatabase(schema14.newConnection());
      await verifier.migrateAndValidate(
        migratedDb,
        20,
        options: const ValidationOptions(validateDropped: true),
      );
      await migratedDb.close();

      final db = AppDatabase(schema14.newConnection());
      addTearDown(db.close);

      final verRow = await db.customSelect('PRAGMA user_version;').getSingle();
      expect(verRow.read<int>('user_version'), 25);
      expect(db.allTables.length, 48);

      final afterV15 = await _dumpRawTables(db, v14TableNames);
      expect(afterV15, equals(beforeV14));
      expect(await db.getIncomes('home_cove_1'), isEmpty);
      expect(await db.getIncomeAmountsForHome('home_cove_1'), isEmpty);
      expect(await db.getIncomeReceiptsForHome('home_cove_1'), isEmpty);

      // Verify idx_local_incomes_home exists.
      final idxRows = await db
          .customSelect("PRAGMA index_list('local_incomes');")
          .get();
      expect(
        idxRows.map((r) => r.read<String>('name')).toList(),
        contains('idx_local_incomes_home'),
      );

      // Verify inserts and composite PKs on LocalIncomeAmounts (incomeId+effectiveFrom)
      // and LocalIncomeReceipts (incomeId+month), with accountRef/goalRef null.
      await db.into(db.localIncomes).insert(
            LocalIncomesCompanion.insert(
              id: 'inc_sal_1',
              homeId: 'home_cove_1',
              name: 'Salary',
              kind: 'monthly',
              category: 'Salary',
              source: const Value('Studio Nine'),
              whoUserId: 'user_saba',
              dayOfMonth: const Value(1),
              markedHow: const Value('auto'),
              startsOn: const Value('2026-06-01'),
              visibility: const Value('amount'),
              createdAt: _t1,
              createdBy: 'user_saba',
              updatedAt: _t2,
              updatedBy: 'user_saba',
            ),
          );
      await db.into(db.localIncomeAmounts).insertOnConflictUpdate(
            LocalIncomeAmountsCompanion.insert(
              incomeId: 'inc_sal_1',
              effectiveFrom: '2026-06-01',
              amount: 320000.0,
              updatedAt: Value(_t1),
              updatedBy: const Value('user_saba'),
            ),
          );
      await db.into(db.localIncomeAmounts).insertOnConflictUpdate(
            LocalIncomeAmountsCompanion.insert(
              incomeId: 'inc_sal_1',
              effectiveFrom: '2026-11-01',
              amount: 340000.0,
              updatedAt: Value(_t2),
              updatedBy: const Value('user_saba'),
            ),
          );
      await db.into(db.localIncomeReceipts).insertOnConflictUpdate(
            LocalIncomeReceiptsCompanion.insert(
              incomeId: 'inc_sal_1',
              month: '2026-10',
              state: 'landed',
              landedOn: const Value('2026-10-01'),
              amount: const Value(320000.0),
              markedBy: const Value('user_saba'),
              updatedAt: Value(_t2),
            ),
          );

      final incomes = await db.getIncomes('home_cove_1');
      expect(incomes, hasLength(1));
      expect(incomes.single.accountRef, isNull);
      expect(incomes.single.goalRef, isNull);
      expect(await db.getIncomeAmounts('inc_sal_1'), hasLength(2));
      expect(await db.getIncomeReceipts('inc_sal_1'), hasLength(1));
    });

    test(
        'v14 backup restores cleanly into v15; v15 backup with all three income tables round-trips on v15 and is refused cleanly on v14 leaving v14 untouched',
        () async {
      final fastKdf = BackupKdfParams(
        salt: BackupCrypto.randomBytes(BackupKdfParams.saltLength),
        memoryKiB: 64,
        iterations: 1,
        parallelism: 1,
      );
      const passphrase = 'two salaries one calm home';

      // 1. Create a populated v14 database and export a v14 backup.
      final schema14 = await verifier.schemaAt(14);
      final v14Seed = v14.DatabaseAtV14(schema14.newConnection());
      await v14Seed.into(v14Seed.localHomes).insert(
            v14.LocalHomesCompanion.insert(
              id: 'home_cove_1',
              name: 'Our Cove',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
            ),
          );
      await v14Seed.into(v14Seed.localBudgetMonths).insert(
            v14.LocalBudgetMonthsCompanion.insert(
              homeId: 'home_cove_1',
              month: '2026-10',
              total: const Value(50000.0),
              categoryJson: const Value('{"groceries":12000.0}'),
              updatedAt: _sec(_t2),
              updatedBy: 'user_saba',
            ),
          );
      await v14Seed.close();

      final v14KeyStore = HomeKeyStore();
      final homeKey = BackupCrypto.randomBytes(32);
      await v14KeyStore.saveKey('home_cove_1', homeKey);

      final v14AppDb = _AppDatabaseAtV14(schema14.newConnection());
      final v14Payload = await BackupSnapshotService(
        db: v14AppDb,
        keyStore: v14KeyStore,
      ).export();
      expect(v14Payload['schemaVersion'], 14);
      expect(
        (v14Payload['tables'] as Map).containsKey('local_incomes'),
        isFalse,
      );
      expect(
        (v14Payload['tables'] as Map).containsKey('local_income_amounts'),
        isFalse,
      );
      expect(
        (v14Payload['tables'] as Map).containsKey('local_income_receipts'),
        isFalse,
      );

      // 2. Restore v14 backup into v15 -> succeeds with empty income tables.
      final v15FromV14 = AppDatabase(NativeDatabase.memory());
      addTearDown(v15FromV14.close);
      await BackupSnapshotService(
        db: v15FromV14,
        keyStore: HomeKeyStore(),
      ).restore(v14Payload);
      expect(await v15FromV14.getBudgetMonths('home_cove_1'), hasLength(1));
      expect(await v15FromV14.getIncomes('home_cove_1'), isEmpty);
      expect(await v15FromV14.getIncomeAmountsForHome('home_cove_1'), isEmpty);
      expect(
        await v15FromV14.getIncomeReceiptsForHome('home_cove_1'),
        isEmpty,
      );

      // 3. Populate all 3 income tables on v15, seal encrypted .covebackup,
      //    and verify v15 -> v15 round-trip.
      await v15FromV14.into(v15FromV14.localIncomes).insert(
            LocalIncomesCompanion.insert(
              id: 'inc_sal_saba',
              homeId: 'home_cove_1',
              name: 'Salary',
              kind: 'monthly',
              category: 'Salary',
              source: const Value('Studio Nine'),
              whoUserId: 'user_saba',
              dayOfMonth: const Value(1),
              markedHow: const Value('auto'),
              startsOn: const Value('2026-06-01'),
              visibility: const Value('total'),
              createdAt: _t1,
              createdBy: 'user_saba',
              updatedAt: _t2,
              updatedBy: 'user_saba',
            ),
          );
      await v15FromV14.into(v15FromV14.localIncomeAmounts).insert(
            LocalIncomeAmountsCompanion.insert(
              incomeId: 'inc_sal_saba',
              effectiveFrom: '2026-06-01',
              amount: 320000.0,
              updatedAt: Value(_t1),
              updatedBy: const Value('user_saba'),
            ),
          );
      await v15FromV14.into(v15FromV14.localIncomeAmounts).insert(
            LocalIncomeAmountsCompanion.insert(
              incomeId: 'inc_sal_saba',
              effectiveFrom: '2026-11-01',
              amount: 340000.0,
              updatedAt: Value(_t2),
              updatedBy: const Value('user_saba'),
            ),
          );
      await v15FromV14.into(v15FromV14.localIncomeReceipts).insert(
            LocalIncomeReceiptsCompanion.insert(
              incomeId: 'inc_sal_saba',
              month: '2026-10',
              state: 'landed',
              landedOn: const Value('2026-10-01'),
              amount: const Value(320000.0),
              markedBy: const Value('user_saba'),
              updatedAt: Value(_t2),
            ),
          );

      final v15Payload = await BackupSnapshotService(
        db: v15FromV14,
        keyStore: v14KeyStore,
      ).export();
      expect(v15Payload['schemaVersion'], 25);
      expect((v15Payload['tables'] as Map)['local_incomes'], hasLength(1));
      expect(
        (v15Payload['tables'] as Map)['local_income_amounts'],
        hasLength(2),
      );
      expect(
        (v15Payload['tables'] as Map)['local_income_receipts'],
        hasLength(1),
      );

      final kek = await BackupCrypto.deriveKey(passphrase, fastKdf);
      final sealedV15 = BackupCrypto.seal(
        payload: v15Payload,
        kek: kek,
        kdf: fastKdf,
        schemaVersion: 25,
        appVersion: '3.0.0-alpha.2+4',
        createdAt: _t3,
      );
      final openedV15 = await BackupCrypto.open(
        envelopeBytes: sealedV15,
        passphrase: passphrase,
      );
      expect(openedV15.envelope.schemaVersion, 25);

      final freshV15 = AppDatabase(NativeDatabase.memory());
      addTearDown(freshV15.close);
      final freshV15Keys = HomeKeyStore();
      await BackupSnapshotService(
        db: freshV15,
        keyStore: freshV15Keys,
      ).restore(openedV15.payload);

      final restoredIncomes = await freshV15.getIncomes('home_cove_1');
      final restoredAmounts = await freshV15.getIncomeAmounts('inc_sal_saba');
      final restoredReceipts = await freshV15.getIncomeReceipts('inc_sal_saba');
      expect(restoredIncomes, hasLength(1));
      expect(restoredIncomes.single.visibility, 'total');
      expect(restoredAmounts, hasLength(2));
      expect(restoredAmounts[0].amount, 320000.0);
      expect(restoredAmounts[1].amount, 340000.0);
      expect(restoredReceipts, hasLength(1));
      expect(restoredReceipts.single.amount, 320000.0);
      expect(await freshV15Keys.getKey('home_cove_1'), equals(homeKey));

      // 4. Attempting to restore the v16 backup onto the v14 build throws
      //    BackupFormatException before touching v14's SQLite data.
      await expectLater(
        () => BackupSnapshotService(
          db: v14AppDb,
          keyStore: HomeKeyStore(),
        ).restore(openedV15.payload),
        throwsA(
          isA<BackupFormatException>().having(
            (e) => e.message,
            'message',
            'This backup was made by a newer version of Cove. Update the app to restore it.',
          ),
        ),
      );

      final v14BudgetStillIntact =
          await v14AppDb.getBudgetMonth('home_cove_1', '2026-10');
      expect(v14BudgetStillIntact, isNotNull);
      expect(v14BudgetStillIntact!.total, 50000.0);
      await v14AppDb.close();
    });
  });

  group(
      'Drift schema & migration safety (v14 -> v16 and v15 -> v16, LocalMoneyDateMarks, LocalPayAllocations)',
      () {
    test('SchemaVerifier validates v15 -> v16 migration and v16 snapshot',
        () async {
      final connection = await verifier.startAt(15);
      final db = AppDatabase(connection);
      addTearDown(db.close);

      await verifier.migrateAndValidate(
        db,
        16,
        options: const ValidationOptions(validateDropped: true),
      );
    });

    test('SchemaVerifier validates v14 -> v16 migration and v16 snapshot',
        () async {
      final connection = await verifier.startAt(14);
      final db = AppDatabase(connection);
      addTearDown(db.close);

      await verifier.migrateAndValidate(
        db,
        16,
        options: const ValidationOptions(validateDropped: true),
      );
    });

    test(
        'populated v14 database -> migrate directly to v16 -> identical v14 rows, plus all v15 income and v16 report/allocation tables created',
        () async {
      final schema14 = await verifier.schemaAt(14);
      final oldV14 = v14.DatabaseAtV14(schema14.newConnection());
      await oldV14.into(oldV14.localHomes).insert(
            v14.LocalHomesCompanion.insert(
              id: 'home_cove_1',
              name: 'Bandra Sanctuary',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
            ),
          );
      await oldV14.into(oldV14.localBudgetMonths).insert(
            v14.LocalBudgetMonthsCompanion.insert(
              homeId: 'home_cove_1',
              month: '2026-10',
              total: const Value(50000.0),
              categoryJson: const Value('{"groceries":12000.0}'),
              updatedAt: _sec(_t2),
              updatedBy: 'user_saba',
            ),
          );
      final v14TableNames =
          oldV14.allTables.map((t) => t.actualTableName).toList();
      final beforeV14 = await _dumpRawTables(oldV14, v14TableNames);
      await oldV14.close();

      final migratedDb = AppDatabase(schema14.newConnection());
      await verifier.migrateAndValidate(
        migratedDb,
        20,
        options: const ValidationOptions(validateDropped: true),
      );
      await migratedDb.close();

      final db = AppDatabase(schema14.newConnection());
      addTearDown(db.close);
      expect(db.allTables.length, 48);
      expect(await _dumpRawTables(db, v14TableNames), equals(beforeV14));
      expect(await db.getIncomes('home_cove_1'), isEmpty);
      expect(await db.getMoneyDateMarks('home_cove_1'), isEmpty);
      expect(await db.getPayAllocations('home_cove_1'), isEmpty);
    });

    test(
        'populated v15 database (including LocalIncomes, LocalIncomeAmounts, LocalIncomeReceipts, LocalBudgetMonths, and pending outbox) -> migrate to v16 -> identical rows, LocalMoneyDateMarks & LocalPayAllocations + index created',
        () async {
      final schema15 = await verifier.schemaAt(15);
      final oldV15 = v15.DatabaseAtV15(schema15.newConnection());

      await oldV15.into(oldV15.localHomes).insert(
            v15.LocalHomesCompanion.insert(
              id: 'home_cove_1',
              name: 'Bandra Sanctuary',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
            ),
          );
      await oldV15.into(oldV15.localBudgetMonths).insert(
            v15.LocalBudgetMonthsCompanion.insert(
              homeId: 'home_cove_1',
              month: '2026-10',
              total: const Value(50000.0),
              categoryJson:
                  const Value('{"eatingOut":4000.0,"groceries":12000.0}'),
              updatedAt: _sec(_t2),
              updatedBy: 'user_saba',
            ),
          );
      await oldV15.into(oldV15.localIncomes).insert(
            v15.LocalIncomesCompanion.insert(
              id: 'inc_sal_1',
              homeId: 'home_cove_1',
              name: 'Salary',
              kind: 'monthly',
              category: 'Salary',
              source: const Value('Studio Nine'),
              whoUserId: 'user_saba',
              dayOfMonth: const Value(1),
              markedHow: const Value('auto'),
              startsOn: const Value('2026-06-01'),
              visibility: const Value('amount'),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
              updatedAt: _sec(_t2),
              updatedBy: 'user_saba',
            ),
          );
      await oldV15.into(oldV15.localIncomeAmounts).insert(
            v15.LocalIncomeAmountsCompanion.insert(
              incomeId: 'inc_sal_1',
              effectiveFrom: '2026-06-01',
              amount: 320000.0,
              updatedAt: Value(_sec(_t1)),
              updatedBy: const Value('user_saba'),
            ),
          );
      await oldV15.into(oldV15.localIncomeReceipts).insert(
            v15.LocalIncomeReceiptsCompanion.insert(
              incomeId: 'inc_sal_1',
              month: '2026-10',
              state: 'landed',
              landedOn: const Value('2026-10-01'),
              amount: const Value(320000.0),
              markedBy: const Value('user_saba'),
              updatedAt: Value(_sec(_t2)),
            ),
          );
      await oldV15.into(oldV15.localOutboxEvents).insert(
            v15.LocalOutboxEventsCompanion.insert(
              id: 'outbox_v15_pending',
              homeId: 'home_cove_1',
              actorId: 'user_saba',
              eventType: 'income_created',
              payloadJson: '{"id":"inc_sal_1"}',
              encryptedPayload: 'nonce_v15:cipher_v15',
              createdAt: _sec(_t2),
              syncStatus: const Value('savedLocally'),
            ),
          );

      final v15TableNames =
          oldV15.allTables.map((t) => t.actualTableName).toList();
      expect(v15TableNames, hasLength(24));
      final beforeV15 = await _dumpRawTables(oldV15, v15TableNames);
      await oldV15.close();

      final migratedDb = AppDatabase(schema15.newConnection());
      await verifier.migrateAndValidate(
        migratedDb,
        20,
        options: const ValidationOptions(validateDropped: true),
      );
      await migratedDb.close();

      final db = AppDatabase(schema15.newConnection());
      addTearDown(db.close);

      final verRow = await db.customSelect('PRAGMA user_version;').getSingle();
      expect(verRow.read<int>('user_version'), 25);
      expect(db.allTables.length, 48);

      final afterV16 = await _dumpRawTables(db, v15TableNames);
      expect(afterV16, equals(beforeV15));
      expect(await db.getMoneyDateMarks('home_cove_1'), isEmpty);
      expect(await db.getPayAllocations('home_cove_1'), isEmpty);

      // Verify idx_local_pay_allocations_home exists.
      final idxRows = await db
          .customSelect("PRAGMA index_list('local_pay_allocations');")
          .get();
      expect(
        idxRows.map((r) => r.read<String>('name')).toList(),
        contains('idx_local_pay_allocations_home'),
      );

      // Verify composite PK (homeId, month, userId) on LocalMoneyDateMarks
      // and nullable goalRef on LocalPayAllocations.
      await db.into(db.localMoneyDateMarks).insertOnConflictUpdate(
            LocalMoneyDateMarksCompanion.insert(
              homeId: 'home_cove_1',
              month: '2026-10',
              userId: 'user_saba',
              seenAt: _t2,
            ),
          );
      await db.into(db.localMoneyDateMarks).insertOnConflictUpdate(
            LocalMoneyDateMarksCompanion.insert(
              homeId: 'home_cove_1',
              month: '2026-10',
              userId: 'user_saba',
              seenAt: _t3,
            ),
          );
      await db.into(db.localMoneyDateMarks).insertOnConflictUpdate(
            LocalMoneyDateMarksCompanion.insert(
              homeId: 'home_cove_1',
              month: '2026-10',
              userId: 'user_ancy',
              seenAt: _t3,
            ),
          );
      await db.into(db.localPayAllocations).insert(
            LocalPayAllocationsCompanion.insert(
              id: 'alloc_1',
              homeId: 'home_cove_1',
              month: '2026-10',
              goalRef: const Value(null),
              label: 'Emergency buffer',
              amountPerMonth: 25000.0,
              status: const Value('active'),
              createdAt: _t2,
              createdBy: 'user_saba',
              updatedAt: Value(_t2),
              updatedBy: const Value('user_saba'),
            ),
          );

      final marks = await db.getMoneyDateMarksForMonth('home_cove_1', '2026-10');
      expect(marks, hasLength(2));
      expect(
        (await db.getMoneyDateMark('home_cove_1', '2026-10', 'user_saba'))!
            .seenAt
            .toUtc(),
        _t3,
      );
      final allocs = await db.getPayAllocations('home_cove_1');
      expect(allocs, hasLength(1));
      expect(allocs.single.goalRef, isNull);
      expect(allocs.single.status, 'active');
    });

    test(
        'v15 backup restores cleanly into v16; v16 backup with LocalMoneyDateMarks and LocalPayAllocations round-trips on v16 and is refused cleanly on v15 leaving v15 untouched',
        () async {
      final fastKdf = BackupKdfParams(
        salt: BackupCrypto.randomBytes(BackupKdfParams.saltLength),
        memoryKiB: 64,
        iterations: 1,
        parallelism: 1,
      );
      const passphrase = 'money date and allocations';

      // 1. Create a populated v15 database and export a v15 backup.
      final schema15 = await verifier.schemaAt(15);
      final v15Seed = v15.DatabaseAtV15(schema15.newConnection());
      await v15Seed.into(v15Seed.localHomes).insert(
            v15.LocalHomesCompanion.insert(
              id: 'home_cove_1',
              name: 'Our Cove',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
            ),
          );
      await v15Seed.into(v15Seed.localIncomes).insert(
            v15.LocalIncomesCompanion.insert(
              id: 'inc_sal_1',
              homeId: 'home_cove_1',
              name: 'Salary',
              kind: 'monthly',
              category: 'Salary',
              source: const Value('Studio Nine'),
              whoUserId: 'user_saba',
              dayOfMonth: const Value(1),
              startsOn: const Value('2026-06-01'),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
              updatedAt: _sec(_t2),
              updatedBy: 'user_saba',
            ),
          );
      await v15Seed.close();

      final v15KeyStore = HomeKeyStore();
      final homeKey = BackupCrypto.randomBytes(32);
      await v15KeyStore.saveKey('home_cove_1', homeKey);

      final v15AppDb = _AppDatabaseAtV15(schema15.newConnection());
      final v15Payload = await BackupSnapshotService(
        db: v15AppDb,
        keyStore: v15KeyStore,
      ).export();
      expect(v15Payload['schemaVersion'], 15);
      expect(
        (v15Payload['tables'] as Map).containsKey('local_money_date_marks'),
        isFalse,
      );
      expect(
        (v15Payload['tables'] as Map).containsKey('local_pay_allocations'),
        isFalse,
      );

      // 2. Restore v15 backup into v16 -> succeeds with empty v16 tables.
      final v16FromV15 = AppDatabase(NativeDatabase.memory());
      addTearDown(v16FromV15.close);
      await BackupSnapshotService(
        db: v16FromV15,
        keyStore: HomeKeyStore(),
      ).restore(v15Payload);
      expect(await v16FromV15.getIncomes('home_cove_1'), hasLength(1));
      expect(await v16FromV15.getMoneyDateMarks('home_cove_1'), isEmpty);
      expect(await v16FromV15.getPayAllocations('home_cove_1'), isEmpty);

      // 3. Populate both v16 tables, seal encrypted .covebackup, and verify v16 -> v16 round-trip.
      await v16FromV15.into(v16FromV15.localMoneyDateMarks).insert(
            LocalMoneyDateMarksCompanion.insert(
              homeId: 'home_cove_1',
              month: '2026-10',
              userId: 'user_saba',
              seenAt: _t2,
            ),
          );
      await v16FromV15.into(v16FromV15.localPayAllocations).insert(
            LocalPayAllocationsCompanion.insert(
              id: 'alloc_v16_1',
              homeId: 'home_cove_1',
              month: '2026-10',
              goalRef: const Value(null),
              label: 'Emergency buffer',
              amountPerMonth: 25000.0,
              status: const Value('active'),
              createdAt: _t2,
              createdBy: 'user_saba',
              updatedAt: Value(_t2),
              updatedBy: const Value('user_saba'),
            ),
          );

      final v16Payload = await BackupSnapshotService(
        db: v16FromV15,
        keyStore: v15KeyStore,
      ).export();
      expect(v16Payload['schemaVersion'], 25);
      expect(
        (v16Payload['tables'] as Map)['local_money_date_marks'],
        hasLength(1),
      );
      expect(
        (v16Payload['tables'] as Map)['local_pay_allocations'],
        hasLength(1),
      );

      final kek = await BackupCrypto.deriveKey(passphrase, fastKdf);
      final sealedV16 = BackupCrypto.seal(
        payload: v16Payload,
        kek: kek,
        kdf: fastKdf,
        schemaVersion: 25,
        appVersion: '3.0.0-alpha.2+4',
        createdAt: _t3,
      );
      final openedV16 = await BackupCrypto.open(
        envelopeBytes: sealedV16,
        passphrase: passphrase,
      );
      expect(openedV16.envelope.schemaVersion, 25);

      final freshV16 = AppDatabase(NativeDatabase.memory());
      addTearDown(freshV16.close);
      final freshV16Keys = HomeKeyStore();
      await BackupSnapshotService(
        db: freshV16,
        keyStore: freshV16Keys,
      ).restore(openedV16.payload);

      final restoredMarks = await freshV16.getMoneyDateMarks('home_cove_1');
      final restoredAllocs = await freshV16.getPayAllocations('home_cove_1');
      expect(restoredMarks, hasLength(1));
      expect(restoredMarks.single.month, '2026-10');
      expect(restoredMarks.single.userId, 'user_saba');
      expect(restoredAllocs, hasLength(1));
      expect(restoredAllocs.single.label, 'Emergency buffer');
      expect(restoredAllocs.single.amountPerMonth, 25000.0);
      expect(restoredAllocs.single.goalRef, isNull);
      expect(await freshV16Keys.getKey('home_cove_1'), equals(homeKey));

      // 4. Attempting to restore the v16 backup onto the v15 build throws
      //    BackupFormatException before touching v15's SQLite data.
      await expectLater(
        () => BackupSnapshotService(
          db: v15AppDb,
          keyStore: HomeKeyStore(),
        ).restore(openedV16.payload),
        throwsA(
          isA<BackupFormatException>().having(
            (e) => e.message,
            'message',
            'This backup was made by a newer version of Cove. Update the app to restore it.',
          ),
        ),
      );

      expect(await v15AppDb.getIncomes('home_cove_1'), hasLength(1));
      await v15AppDb.close();
    });
  });

  group(
      'V3.3i Phase 3 Data Safety — encrypted v13 & v14 .covebackup restores on v16, and v16 backup boundary on v15',
      () {
    test(
        'encrypted v13 backup (alpha.1) and encrypted v14 backup (alpha.2) both restore cleanly onto v16 (alpha.3), while an encrypted v16 backup is refused cleanly on a v15 build',
        () async {
      final fastKdf = BackupKdfParams(
        salt: BackupCrypto.randomBytes(BackupKdfParams.saltLength),
        memoryKiB: 64,
        iterations: 1,
        parallelism: 1,
      );
      const passphrase = 'alpha three data safety';

      // 1. Seal an encrypted schemaVersion=13 .covebackup and restore onto v16.
      final schema13 = await verifier.schemaAt(13);
      final v13Seed = v13.DatabaseAtV13(schema13.newConnection());
      await v13Seed.into(v13Seed.localHomes).insert(
            v13.LocalHomesCompanion.insert(
              id: 'home_alpha1',
              name: 'Alpha 1 Home',
              currency: const Value('INR'),
              monthlyBudget: const Value(48000.0),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
            ),
          );
      await v13Seed.into(v13Seed.localHomeLayouts).insert(
            v13.LocalHomeLayoutsCompanion.insert(
              id: 'home_layout_home_alpha1_user_saba',
              homeId: 'home_alpha1',
              memberId: 'user_saba',
              layoutJson: '[{"kind":"spent","size":"half","options":{}}]',
              updatedAt: _sec(_t2),
            ),
          );
      await v13Seed.close();

      final v13KeyStore = HomeKeyStore();
      final v13HomeKey = BackupCrypto.randomBytes(32);
      await v13KeyStore.saveKey('home_alpha1', v13HomeKey);
      final v13AppDb = _AppDatabaseAtV13(schema13.newConnection());
      final v13Payload = await BackupSnapshotService(
        db: v13AppDb,
        keyStore: v13KeyStore,
      ).export();
      expect(v13Payload['schemaVersion'], 13);
      await v13AppDb.close();

      final kek = await BackupCrypto.deriveKey(passphrase, fastKdf);
      final sealedV13 = BackupCrypto.seal(
        payload: v13Payload,
        kek: kek,
        kdf: fastKdf,
        schemaVersion: 13,
        appVersion: '3.0.0-alpha.1+3',
        createdAt: _t2,
      );
      final openedV13 = await BackupCrypto.open(
        envelopeBytes: sealedV13,
        passphrase: passphrase,
      );
      expect(openedV13.envelope.schemaVersion, 13);

      final v16FromV13 = AppDatabase(NativeDatabase.memory());
      addTearDown(v16FromV13.close);
      final v16FromV13Keys = HomeKeyStore();
      await BackupSnapshotService(
        db: v16FromV13,
        keyStore: v16FromV13Keys,
      ).restore(openedV13.payload);

      expect(v16FromV13.schemaVersion, 25);
      final restoredAlpha1Home = await (v16FromV13.select(v16FromV13.localHomes)
            ..where((t) => t.id.equals('home_alpha1')))
          .getSingle();
      expect(restoredAlpha1Home.name, 'Alpha 1 Home');
      expect(restoredAlpha1Home.monthlyBudget, 48000.0);
      expect(await v16FromV13Keys.getKey('home_alpha1'), equals(v13HomeKey));
      expect(await v16FromV13.getBudgetMonths('home_alpha1'), isEmpty);
      expect(await v16FromV13.getIncomes('home_alpha1'), isEmpty);
      expect(await v16FromV13.getIncomeAmountsForHome('home_alpha1'), isEmpty);
      expect(await v16FromV13.getIncomeReceiptsForHome('home_alpha1'), isEmpty);
      expect(await v16FromV13.getMoneyDateMarks('home_alpha1'), isEmpty);
      expect(await v16FromV13.getPayAllocations('home_alpha1'), isEmpty);

      // 2. Seal an encrypted schemaVersion=14 .covebackup and restore onto v16.
      final schema14 = await verifier.schemaAt(14);
      final v14Seed = v14.DatabaseAtV14(schema14.newConnection());
      await v14Seed.into(v14Seed.localHomes).insert(
            v14.LocalHomesCompanion.insert(
              id: 'home_alpha2',
              name: 'Alpha 2 Home',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
            ),
          );
      await v14Seed.into(v14Seed.localBudgetMonths).insert(
            v14.LocalBudgetMonthsCompanion.insert(
              homeId: 'home_alpha2',
              month: '2026-10',
              total: const Value(50000.0),
              categoryJson:
                  const Value('{"eatingOut":4000.0,"groceries":12000.0}'),
              updatedAt: _sec(_t2),
              updatedBy: 'user_saba',
            ),
          );
      await v14Seed.close();

      final v14KeyStore = HomeKeyStore();
      final v14HomeKey = BackupCrypto.randomBytes(32);
      await v14KeyStore.saveKey('home_alpha2', v14HomeKey);
      final v14AppDb = _AppDatabaseAtV14(schema14.newConnection());
      final v14Payload = await BackupSnapshotService(
        db: v14AppDb,
        keyStore: v14KeyStore,
      ).export();
      expect(v14Payload['schemaVersion'], 14);
      await v14AppDb.close();

      final sealedV14 = BackupCrypto.seal(
        payload: v14Payload,
        kek: kek,
        kdf: fastKdf,
        schemaVersion: 14,
        appVersion: '3.0.0-alpha.2+4',
        createdAt: _t2,
      );
      final openedV14 = await BackupCrypto.open(
        envelopeBytes: sealedV14,
        passphrase: passphrase,
      );
      expect(openedV14.envelope.schemaVersion, 14);

      final v16FromV14 = AppDatabase(NativeDatabase.memory());
      addTearDown(v16FromV14.close);
      final v16FromV14Keys = HomeKeyStore();
      await BackupSnapshotService(
        db: v16FromV14,
        keyStore: v16FromV14Keys,
      ).restore(openedV14.payload);

      expect(v16FromV14.schemaVersion, 25);
      final restoredBudgets = await v16FromV14.getBudgetMonths('home_alpha2');
      expect(restoredBudgets, hasLength(1));
      expect(restoredBudgets.single.total, 50000.0);
      expect(await v16FromV14Keys.getKey('home_alpha2'), equals(v14HomeKey));
      expect(await v16FromV14.getIncomes('home_alpha2'), isEmpty);
      expect(await v16FromV14.getMoneyDateMarks('home_alpha2'), isEmpty);
      expect(await v16FromV14.getPayAllocations('home_alpha2'), isEmpty);

      // 3. Populate v16 with incomes, report seen marks, and pay allocations,
      //    seal an encrypted schemaVersion=16 .covebackup, and verify a v15
      //    build refuses it cleanly before touching SQLite.
      await v16FromV14.into(v16FromV14.localIncomes).insert(
            LocalIncomesCompanion.insert(
              id: 'inc_alpha3',
              homeId: 'home_alpha2',
              name: 'Salary',
              kind: 'monthly',
              category: 'Salary',
              source: const Value('Studio Nine'),
              whoUserId: 'user_saba',
              dayOfMonth: const Value(1),
              startsOn: const Value('2026-06-01'),
              createdAt: _t1,
              createdBy: 'user_saba',
              updatedAt: _t2,
              updatedBy: 'user_saba',
            ),
          );
      await v16FromV14.into(v16FromV14.localMoneyDateMarks).insert(
            LocalMoneyDateMarksCompanion.insert(
              homeId: 'home_alpha2',
              month: '2026-10',
              userId: 'user_saba',
              seenAt: _t3,
            ),
          );
      await v16FromV14.into(v16FromV14.localPayAllocations).insert(
            LocalPayAllocationsCompanion.insert(
              id: 'alloc_alpha3',
              homeId: 'home_alpha2',
              month: '2026-11',
              label: 'Emergency fund',
              amountPerMonth: 50000.0,
              createdAt: _t3,
              createdBy: 'user_saba',
            ),
          );

      final v16Payload = await BackupSnapshotService(
        db: v16FromV14,
        keyStore: v16FromV14Keys,
      ).export();
      expect(v16Payload['schemaVersion'], 25);

      final sealedV16 = BackupCrypto.seal(
        payload: v16Payload,
        kek: kek,
        kdf: fastKdf,
        schemaVersion: 25,
        appVersion: '3.0.0-alpha.3+5',
        createdAt: _t3,
      );
      final openedV16 = await BackupCrypto.open(
        envelopeBytes: sealedV16,
        passphrase: passphrase,
      );
      expect(openedV16.envelope.schemaVersion, 25);

      final schema15 = await verifier.schemaAt(15);
      final v15Seed = v15.DatabaseAtV15(schema15.newConnection());
      await v15Seed.into(v15Seed.localHomes).insert(
            v15.LocalHomesCompanion.insert(
              id: 'home_v15_existing',
              name: 'Existing v15 Home',
              currency: const Value('INR'),
              monthlyBudget: const Value(42000.0),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
            ),
          );
      await v15Seed.close();

      final v15AppDb = _AppDatabaseAtV15(schema15.newConnection());
      final v15KeyStore = HomeKeyStore();
      final existingV15Key = BackupCrypto.randomBytes(32);
      await v15KeyStore.saveKey('home_v15_existing', existingV15Key);

      await expectLater(
        () => BackupSnapshotService(
          db: v15AppDb,
          keyStore: v15KeyStore,
        ).restore(openedV16.payload),
        throwsA(
          isA<BackupFormatException>().having(
            (e) => e.message,
            'message',
            'This backup was made by a newer version of Cove. Update the app to restore it.',
          ),
        ),
      );

      final preservedV15Homes = await v15AppDb.select(v15AppDb.localHomes).get();
      expect(preservedV15Homes, hasLength(1));
      expect(preservedV15Homes.single.id, 'home_v15_existing');
      expect(
        await v15KeyStore.getKey('home_v15_existing'),
        equals(existingV15Key),
      );
      await v15AppDb.close();
    });
  });

  group(
      'V3.4a Drift schema v17 & commitment back-fill safety (v15 -> v17, v16 -> v17, 22 bills + 19 loans + 3 savings, and .covebackup boundary)',
      () {
    Future<void> seedV16CommitmentFixture(v16.DatabaseAtV16 db) async {
      await db.into(db.localHomes).insert(
            v16.LocalHomesCompanion.insert(
              id: 'home_cove_1',
              name: 'Bandra Sanctuary',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
            ),
          );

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

      await db.batch((b) {
        for (final (id, name, amt, dueDay, cat) in bills) {
          final nextDate = dueDay <= 21
              ? DateTime(2026, 11, dueDay)
              : DateTime(2026, 10, dueDay);
          b.insert(
            db.localSubscriptions,
            v16.LocalSubscriptionsCompanion.insert(
              id: id,
              homeId: 'home_cove_1',
              name: name,
              amount: amt,
              currency: const Value('INR'),
              billingCycle: const Value('monthly'),
              nextBillingDate: _sec(nextDate),
              category: Value(cat),
              isActive: const Value(1),
              isPrivate: const Value(0),
              createdBy: const Value('user_saba'),
              createdAt: _sec(_t1),
              paidBy: const Value('user_saba'),
            ),
          );
        }

        for (final (id, name, amt, lender, left, total, dueDay, byViewer)
            in emis) {
          // Wedding loan missed Oct 25; others next due in Nov 2026.
          final nextDate = id == 'e1'
              ? DateTime(2026, 10, dueDay)
              : DateTime(2026, 11, dueDay);
          b.insert(
            db.localSubscriptions,
            v16.LocalSubscriptionsCompanion.insert(
              id: id,
              homeId: 'home_cove_1',
              name: name,
              amount: amt,
              currency: const Value('INR'),
              billingCycle: const Value('monthly'),
              nextBillingDate: _sec(nextDate),
              category: const Value('EMI'),
              isActive: const Value(1),
              isPrivate: const Value(0),
              createdBy: const Value('user_saba'),
              createdAt: _sec(_t1),
              paidBy: Value(byViewer ? 'user_saba' : 'user_ancy'),
              financedThrough: Value(lender),
              totalInstallments: Value(total),
              paidInstallments: Value(total - left),
            ),
          );
        }

        for (final (id, name, amt, dueDay, cat) in savings) {
          b.insert(
            db.localSubscriptions,
            v16.LocalSubscriptionsCompanion.insert(
              id: id,
              homeId: 'home_cove_1',
              name: name,
              amount: amt,
              currency: const Value('INR'),
              billingCycle: const Value('monthly'),
              nextBillingDate: _sec(DateTime(2026, 11, dueDay)),
              category: Value(cat),
              isActive: const Value(1),
              isPrivate: const Value(0),
              createdBy: const Value('user_saba'),
              createdAt: _sec(_t1),
              paidBy: const Value('user_saba'),
            ),
          );
        }
      });
    }

    test('SchemaVerifier validates v16 -> v17 migration and v17 snapshot',
        () async {
      final connection = await verifier.startAt(16);
      final db = AppDatabase(connection);
      addTearDown(db.close);

      await verifier.migrateAndValidate(
        db,
        17,
        options: const ValidationOptions(validateDropped: true),
      );
    });

    test('SchemaVerifier validates v15 -> v17 migration and v17 snapshot',
        () async {
      final connection = await verifier.startAt(15);
      final db = AppDatabase(connection);
      addTearDown(db.close);

      await verifier.migrateAndValidate(
        db,
        17,
        options: const ValidationOptions(validateDropped: true),
      );
    });

    test(
        'populated v15 database with commitments -> migrate directly to v17 -> preserves v2 columns, back-fills v17 fields & inferred loan payments, and creates v16 + v17 tables',
        () async {
      final schema15 = await verifier.schemaAt(15);
      final oldV15 = v15.DatabaseAtV15(schema15.newConnection());

      await oldV15.into(oldV15.localHomes).insert(
            v15.LocalHomesCompanion.insert(
              id: 'home_cove_1',
              name: 'Bandra Sanctuary',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
            ),
          );
      await oldV15.into(oldV15.localSubscriptions).insert(
            v15.LocalSubscriptionsCompanion.insert(
              id: 'sub_netflix_v15',
              homeId: 'home_cove_1',
              name: 'Netflix',
              amount: 649.0,
              currency: const Value('INR'),
              billingCycle: const Value('monthly'),
              nextBillingDate: _sec(DateTime(2026, 11, 11)),
              category: const Value('Streaming'),
              createdBy: const Value('user_saba'),
              createdAt: _sec(_t1),
              paidBy: const Value('user_saba'),
            ),
          );
      await oldV15.into(oldV15.localSubscriptions).insert(
            v15.LocalSubscriptionsCompanion.insert(
              id: 'loan_car_v15',
              homeId: 'home_cove_1',
              name: 'Car loan',
              amount: 18400.0,
              currency: const Value('INR'),
              billingCycle: const Value('monthly'),
              nextBillingDate: _sec(DateTime(2026, 11, 5)),
              category: const Value('EMI'),
              createdBy: const Value('user_saba'),
              createdAt: _sec(_t1),
              paidBy: const Value('user_saba'),
              financedThrough: const Value('HDFC Bank'),
              totalInstallments: const Value(60),
              paidInstallments: const Value(4),
            ),
          );
      await oldV15.into(oldV15.localSubscriptions).insert(
            v15.LocalSubscriptionsCompanion.insert(
              id: 'sip_v15',
              homeId: 'home_cove_1',
              name: 'Index SIP',
              amount: 10000.0,
              currency: const Value('INR'),
              billingCycle: const Value('monthly'),
              nextBillingDate: _sec(DateTime(2026, 11, 10)),
              category: const Value('SIP'),
              createdBy: const Value('user_saba'),
              createdAt: _sec(_t1),
              paidBy: const Value('user_saba'),
            ),
          );

      final beforeSubs =
          await _dumpRawTables(oldV15, const <String>['local_subscriptions']);
      await oldV15.close();

      final migratedDb = AppDatabase(schema15.newConnection());
      await verifier.migrateAndValidate(
        migratedDb,
        17,
        options: const ValidationOptions(validateDropped: true),
      );
      await migratedDb.close();

      final db = AppDatabase(schema15.newConnection());
      addTearDown(db.close);
      expect(db.allTables.length, 48);

      final afterSubs =
          await _dumpRawTables(db, const <String>['local_subscriptions']);
      for (var i = 0; i < beforeSubs['local_subscriptions']!.length; i++) {
        final copy =
            Map<String, Object?>.from(afterSubs['local_subscriptions']![i]);
        for (final col in _v17SubscriptionAddedColumns) {
          expect(copy.containsKey(col), isTrue);
          copy.remove(col);
        }
        expect(copy, equals(beforeSubs['local_subscriptions']![i]));
      }

      final netflix = await db.getSubscriptionById('sub_netflix_v15');
      expect(netflix!.kind, 'subscription');
      expect(netflix.dueDay, 11);
      expect(netflix.markedHow, 'manual');
      expect(netflix.whoPays, 'you');

      final carLoan = await db.getSubscriptionById('loan_car_v15');
      expect(carLoan!.kind, 'loan');
      expect(carLoan.loanType, 'bank');
      expect(carLoan.lender, 'HDFC Bank');
      expect(carLoan.dueDay, 5);
      expect(carLoan.markedHow, 'manual');
      expect(carLoan.firstEmiMonth, '2026-07');
      final carPayments = await db.getCommitmentPayments('loan_car_v15');
      expect(carPayments, hasLength(4));
      expect(
        carPayments.map((p) => p.dueOn).toList(),
        <String>['2026-07-05', '2026-08-05', '2026-09-05', '2026-10-05'],
      );
      expect(carPayments.every((p) => p.source == 'inferred'), isTrue);

      final sip = await db.getSubscriptionById('sip_v15');
      expect(sip!.kind, isNull);
      expect(sip.dueDay, isNull);
      expect(await db.getCommitmentPayments('sip_v15'), isEmpty);
    });

    test(
        'populated v16 database with 22 bills, 19 loans (16 yours, 3 Ancy) and 3 savings commitments -> migrate to v17 -> preserves all v2 columns, back-fills exact counts & 198 inferred loan payments, leaves savings untouched',
        () async {
      final schema16 = await verifier.schemaAt(16);
      final oldV16 = v16.DatabaseAtV16(schema16.newConnection());
      await seedV16CommitmentFixture(oldV16);

      final v16TableNames =
          oldV16.allTables.map((t) => t.actualTableName).toList();
      expect(v16TableNames, hasLength(26));
      final beforeV16 = await _dumpRawTables(oldV16, v16TableNames);
      expect(beforeV16['local_subscriptions'], hasLength(44));
      await oldV16.close();

      final migratedDb = AppDatabase(schema16.newConnection());
      await verifier.migrateAndValidate(
        migratedDb,
        17,
        options: const ValidationOptions(validateDropped: true),
      );
      await migratedDb.close();

      final db = AppDatabase(schema16.newConnection());
      addTearDown(db.close);

      final verRow = await db.customSelect('PRAGMA user_version;').getSingle();
      expect(verRow.read<int>('user_version'), 25);
      expect(db.allTables.length, 48);

      // Verify idx_local_commitment_payments_sub and UNIQUE(subscription_id, due_on).
      final idxRows = await db
          .customSelect("PRAGMA index_list('local_commitment_payments');")
          .get();
      expect(
        idxRows.map((r) => r.read<String>('name')).toList(),
        contains('idx_local_commitment_payments_sub'),
      );
      expect(
        idxRows.where((r) => r.read<int>('unique') == 1).length,
        greaterThanOrEqualTo(2), // PK (id) + UNIQUE (subscription_id, due_on)
      );

      // Every single pre-existing v2 column across all 26 v16 tables (including
      // nextBillingDate, paidInstallments, amount on all 44 LocalSubscriptions)
      // must be 100% untouched!
      final afterV17 = await _dumpRawTables(db, v16TableNames);
      for (final tableName in v16TableNames) {
        if (tableName == 'local_subscriptions') {
          final beforeSubs = beforeV16[tableName]!;
          final afterSubs = afterV17[tableName]!;
          expect(afterSubs, hasLength(44));
          for (var i = 0; i < 44; i++) {
            final stripped = Map<String, Object?>.from(afterSubs[i]);
            for (final col in _v17SubscriptionAddedColumns) {
              expect(stripped.containsKey(col), isTrue);
              stripped.remove(col);
            }
            expect(stripped, equals(beforeSubs[i]));
          }
        } else {
          expect(afterV17[tableName], equals(beforeV16[tableName]));
        }
      }

      // Inspect back-filled rows & counts:
      final subs = await (db.select(db.localSubscriptions)
            ..orderBy([(t) => OrderingTerm.asc(t.id)]))
          .get();
      expect(subs, hasLength(44));

      final billsOnly = subs.where((s) => s.kind == 'bill').toList();
      final subscriptionsOnly =
          subs.where((s) => s.kind == 'subscription').toList();
      final loansOnly = subs.where((s) => s.kind == 'loan').toList();
      final savingsLeftAlone = subs.where((s) => s.kind == null).toList();

      expect(billsOnly, hasLength(17));
      expect(
        subscriptionsOnly.map((s) => s.name).toSet(),
        equals(<String>{
          'Cult gym',
          'Netflix',
          'iCloud',
          'Spotify',
          'YouTube Premium',
        }),
      );
      expect(loansOnly, hasLength(19));
      expect(
        savingsLeftAlone.map((s) => s.id).toSet(),
        equals(<String>{'s1', 's2', 's3'}),
      );
      for (final sav in savingsLeftAlone) {
        expect(sav.loanType, isNull);
        expect(sav.dueDay, isNull);
        expect(sav.markedHow, isNull);
        expect(sav.whoPays, isNull);
        expect(sav.firstEmiMonth, isNull);
        expect(await db.getCommitmentPayments(sav.id), isEmpty);
      }

      // Loan type & payer counts:
      expect(loansOnly.where((s) => s.loanType == 'bank'), hasLength(7));
      expect(loansOnly.where((s) => s.loanType == 'card_emi'), hasLength(8));
      expect(
        loansOnly.where((s) => s.loanType == 'merchant_emi'),
        hasLength(4),
      );
      expect(loansOnly.where((s) => s.whoPays == 'you'), hasLength(16));
      expect(loansOnly.where((s) => s.whoPays == 'ancy'), hasLength(3));

      // All 41 non-savings rows default markedHow to 'manual' and set dueDay
      // from nextBillingDate; accountRef is null everywhere.
      for (final s in subs.where((r) => r.kind != null)) {
        expect(s.markedHow, 'manual');
        expect(s.dueDay, s.nextBillingDate.toLocal().day);
        expect(s.accountRef, isNull);
      }

      // Specific loan back-fill anchors:
      final weddingLoan = subs.firstWhere((s) => s.id == 'e1');
      expect(weddingLoan.loanType, 'bank');
      expect(weddingLoan.lender, 'Cred');
      expect(weddingLoan.firstEmiMonth, '2025-08');
      expect(weddingLoan.paidInstallments, 14);

      final iphoneEmi = subs.firstWhere((s) => s.id == 'e7');
      expect(iphoneEmi.loanType, 'card_emi');
      expect(iphoneEmi.lender, 'Amex card');
      expect(iphoneEmi.firstEmiMonth, '2026-02');
      expect(iphoneEmi.paidInstallments, 9);

      final acInstalment = subs.firstWhere((s) => s.id == 'e10');
      expect(acInstalment.loanType, 'merchant_emi');
      expect(acInstalment.lender, 'Bajaj Finserv');

      final renoLoan = subs.firstWhere((s) => s.id == 'e5');
      expect(renoLoan.loanType, 'bank');
      expect(renoLoan.lender, 'Bajaj Finance');

      // Inferred payment records across all 19 loans = 198 total!
      final allPayments =
          await db.getCommitmentPaymentsForHome('home_cove_1');
      expect(allPayments, hasLength(198));
      expect(allPayments.every((p) => p.state == 'paid'), isTrue);
      expect(allPayments.every((p) => p.source == 'inferred'), isTrue);
      expect(allPayments.every((p) => p.paidOn == p.dueOn), isTrue);

      final weddingPayments = await db.getCommitmentPayments('e1');
      expect(weddingPayments, hasLength(14));
      expect(weddingPayments.first.dueOn, '2025-08-25');
      expect(weddingPayments.last.dueOn, '2026-09-25');
      expect(weddingPayments.first.amount, 25201.0);
    });

    test(
        'v16 backup restores cleanly onto v17; v17 backup with all 20 commitment columns and LocalCommitmentPayments round-trips on v17 and throws BackupFormatException on v16 before touching SQLite',
        () async {
      final fastKdf = BackupKdfParams(
        salt: BackupCrypto.randomBytes(BackupKdfParams.saltLength),
        memoryKiB: 64,
        iterations: 1,
        parallelism: 1,
      );
      const passphrase = 'bills and loans calm and true';

      // 1. Seed a v16 database and export a v16 backup.
      final schema16 = await verifier.schemaAt(16);
      final v16Seed = v16.DatabaseAtV16(schema16.newConnection());
      await seedV16CommitmentFixture(v16Seed);
      await v16Seed.close();

      final v16KeyStore = HomeKeyStore();
      final homeKey = BackupCrypto.randomBytes(32);
      await v16KeyStore.saveKey('home_cove_1', homeKey);

      final v16AppDb = _AppDatabaseAtV16(schema16.newConnection());
      final v16Payload = await BackupSnapshotService(
        db: v16AppDb,
        keyStore: v16KeyStore,
      ).export();
      expect(v16Payload['schemaVersion'], 16);
      expect(
        (v16Payload['tables'] as Map).containsKey('local_commitment_payments'),
        isFalse,
      );

      // 2. Restore v16 backup onto v17 -> succeeds with all 44 subscriptions intact.
      final v17FromV16 = AppDatabase(NativeDatabase.memory());
      addTearDown(v17FromV16.close);
      await BackupSnapshotService(
        db: v17FromV16,
        keyStore: HomeKeyStore(),
      ).restore(v16Payload);
      expect(
        await (v17FromV16.select(v17FromV16.localSubscriptions)).get(),
        hasLength(44),
      );
      expect(
        await v17FromV16.getCommitmentPaymentsForHome('home_cove_1'),
        isEmpty,
      );

      // 3. Populate v17 commitment fields + LocalCommitmentPayments, seal
      //    encrypted .covebackup, and verify v17 -> v17 round-trip.
      await v17FromV16
          .into(v17FromV16.localSubscriptions)
          .insertOnConflictUpdate(
            LocalSubscription(
              id: 'loan_full_v17',
              homeId: 'home_cove_1',
              name: 'Car loan',
              amount: 18400.0,
              currency: 'INR',
              billingCycle: 'monthly',
              nextBillingDate: DateTime(2026, 11, 5),
              category: 'EMI',
              isActive: false,
              isPrivate: false,
              createdBy: 'user_saba',
              createdAt: _t1,
              endDate: DateTime(2028, 10, 5),
              paidBy: 'split',
              financedThrough: 'HDFC Bank',
              totalInstallments: 60,
              paidInstallments: 36,
              kind: 'loan',
              loanType: 'bank',
              lender: 'HDFC Bank',
              dueDay: 5,
              markedHow: 'auto',
              whoPays: 'both',
              splitJson: '{"you":10000.0,"ancy":8400.0}',
              remindDaysBefore: 3,
              firstEmiMonth: '2023-11',
              loanAmount: 900000.0,
              interestRate: 8.75,
              interestKind: 'rate',
              boughtFor: 1150000.0,
              loanAccountLast4: '4821',
              orderNumber: 'ORD-HDFC-99',
              lastCheckedAt: _t2,
              lastAmount: 18000.0,
              accountRef: null,
              closedAt: _t3,
              closedHow: 'early',
            ),
          );
      await v17FromV16.into(v17FromV16.localCommitmentPayments).insert(
            LocalCommitmentPaymentsCompanion.insert(
              id: 'cpay_v17_1',
              subscriptionId: 'loan_full_v17',
              dueOn: '2026-10-05',
              state: 'paid',
              paidOn: const Value('2026-10-05'),
              amount: const Value(18400.0),
              source: 'auto',
              markedBy: const Value('user_saba'),
              markedAt: _t2,
            ),
          );
      await v17FromV16.into(v17FromV16.localCommitmentPayments).insert(
            LocalCommitmentPaymentsCompanion.insert(
              id: 'cpay_v17_2',
              subscriptionId: 'u16',
              dueOn: '2026-10-14',
              state: 'paid',
              paidOn: const Value('2026-10-15'),
              amount: const Value(6120.0), // variable electricity bill paid amount
              source: 'exact',
              markedBy: const Value('user_ancy'),
              markedAt: _t2,
            ),
          );

      final v17Payload = await BackupSnapshotService(
        db: v17FromV16,
        keyStore: v16KeyStore,
      ).export();
      expect(v17Payload['schemaVersion'], 25);
      expect(
        (v17Payload['tables'] as Map)['local_commitment_payments'],
        hasLength(2),
      );

      final kek = await BackupCrypto.deriveKey(passphrase, fastKdf);
      final sealedV17 = BackupCrypto.seal(
        payload: v17Payload,
        kek: kek,
        kdf: fastKdf,
        schemaVersion: 25,
        appVersion: '3.0.0-alpha.3+5',
        createdAt: _t3,
      );
      final openedV17 = await BackupCrypto.open(
        envelopeBytes: sealedV17,
        passphrase: passphrase,
      );
      expect(openedV17.envelope.schemaVersion, 25);

      final freshV17 = AppDatabase(NativeDatabase.memory());
      addTearDown(freshV17.close);
      final freshV17Keys = HomeKeyStore();
      await BackupSnapshotService(
        db: freshV17,
        keyStore: freshV17Keys,
      ).restore(openedV17.payload);

      final restoredLoan = await freshV17.getSubscriptionById('loan_full_v17');
      expect(restoredLoan, isNotNull);
      expect(restoredLoan!.kind, 'loan');
      expect(restoredLoan.loanType, 'bank');
      expect(restoredLoan.lender, 'HDFC Bank');
      expect(restoredLoan.dueDay, 5);
      expect(restoredLoan.markedHow, 'auto');
      expect(restoredLoan.whoPays, 'both');
      expect(restoredLoan.splitJson, '{"you":10000.0,"ancy":8400.0}');
      expect(restoredLoan.remindDaysBefore, 3);
      expect(restoredLoan.firstEmiMonth, '2023-11');
      expect(restoredLoan.loanAmount, 900000.0);
      expect(restoredLoan.interestRate, 8.75);
      expect(restoredLoan.interestKind, 'rate');
      expect(restoredLoan.boughtFor, 1150000.0);
      expect(restoredLoan.loanAccountLast4, '4821');
      expect(restoredLoan.orderNumber, 'ORD-HDFC-99');
      expect(restoredLoan.lastCheckedAt?.toUtc(), _t2);
      expect(restoredLoan.lastAmount, 18000.0);
      expect(restoredLoan.accountRef, isNull);
      expect(restoredLoan.closedAt?.toUtc(), _t3);
      expect(restoredLoan.closedHow, 'early');

      final restoredPayments =
          await freshV17.getCommitmentPaymentsForHome('home_cove_1');
      expect(restoredPayments, hasLength(2));
      final elecPay =
          restoredPayments.firstWhere((p) => p.subscriptionId == 'u16');
      expect(elecPay.amount, 6120.0);
      expect(elecPay.paidOn, '2026-10-15');
      expect(elecPay.source, 'exact');
      expect(await freshV17Keys.getKey('home_cove_1'), equals(homeKey));

      // 4. Attempting to restore the v17 backup onto a v16 build throws
      //    BackupFormatException BEFORE touching v16's SQLite tables or keys.
      await expectLater(
        () => BackupSnapshotService(
          db: v16AppDb,
          keyStore: HomeKeyStore(),
        ).restore(openedV17.payload),
        throwsA(
          isA<BackupFormatException>().having(
            (e) => e.message,
            'message',
            'This backup was made by a newer version of Cove. Update the app to restore it.',
          ),
        ),
      );

      final v16SubsStillIntact =
          await v16AppDb.customSelect('SELECT COUNT(*) AS c FROM local_subscriptions;').getSingle();
      expect(v16SubsStillIntact.read<int>('c'), 44);
      await v16AppDb.close();
    });
  });

  group(
      'V3.4l Phase 4 data safety on a realistic household (hundreds of spends, 22 bills, 19 loans, 3 savings commitments)',
      () {
    const homeId = 'home_cove_1';
    // The same 44 commitments the Phase 4 fixture uses (22 bills and
    // subscriptions, 19 loans, 3 savings), written as a v16 phone stores them:
    // only the v2 columns, none of the v17 ones.
    final fixtureSubs = V3CommitmentFixtures.today().subscriptions;

    /// Seeds a v15 or v16 database with raw SQL (both schemas share these
    /// tables and columns): 420 spends over 12 months, 44 commitments and a
    /// household. Returns the sum of the spend amounts.
    Future<double> seedRealistic(GeneratedDatabase db) async {
      await db.customStatement(
        'INSERT INTO local_homes (id, name, currency, monthly_budget, created_at, created_by) '
        "VALUES ('$homeId', 'Bandra Sanctuary', 'INR', 50000.0, ${_sec(_t1)}, 'user_saba')",
      );
      var total = 0.0;
      await db.batch((b) {
        for (var i = 0; i < 420; i++) {
          final amount = 180.0 + (i % 23) * 97.5;
          total += amount;
          final day = DateTime.utc(2025, 11 + (i % 12), 1 + (i % 27), 9 + (i % 10));
          b.customStatement(
            'INSERT INTO local_expenses (id, home_id, title, amount, currency, paid_by, split_ratio, expense_date, category, payment_method, is_transfer, created_at) '
            'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            <Object?>[
              'exp_$i',
              homeId,
              'Spend $i',
              amount,
              'INR',
              i.isEven ? 'user_saba' : 'user_ancy',
              i % 7 == 0 ? -1.0 : 0.5,
              _sec(day),
              <String>['Groceries', 'Eating out', 'Fuel', 'Home', 'Pets'][i % 5],
              <String>['upi', 'card', 'cash'][i % 3],
              0,
              _sec(day),
            ],
          );
        }
        for (final s in fixtureSubs) {
          b.customStatement(
            'INSERT INTO local_subscriptions (id, home_id, name, amount, currency, billing_cycle, next_billing_date, category, is_active, is_private, created_by, created_at, end_date, paid_by, financed_through, total_installments, paid_installments) '
            'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            <Object?>[
              s.id,
              homeId,
              s.name,
              s.amount,
              'INR',
              s.billingCycle,
              _sec(s.nextBillingDate),
              s.category,
              1,
              0,
              s.createdBy,
              _sec(_t1),
              s.endDate == null ? null : _sec(s.endDate!),
              s.paidBy,
              s.financedThrough,
              s.totalInstallments,
              s.paidInstallments,
            ],
          );
        }
      });
      return total;
    }

    String describeInference(List<LocalSubscription> rows) {
      final out = StringBuffer()
        ..writeln('id | name | kind | loan type | lender | who pays | guessed');
      final audit = auditLegacyCommitmentBackfill(
        rows.map(
          (s) => LegacySubscriptionBackfillInput(
            id: s.id,
            homeId: s.homeId,
            name: s.name,
            amount: s.amount,
            billingCycle: s.billingCycle,
            nextBillingDate: s.nextBillingDate,
            category: s.category,
            isActive: s.isActive,
            isPrivate: s.isPrivate,
            createdBy: s.createdBy,
            createdAt: s.createdAt,
            endDate: s.endDate,
            paidBy: s.paidBy,
            financedThrough: s.financedThrough,
            totalInstallments: s.totalInstallments,
            paidInstallments: s.paidInstallments,
            homeCreatorId: 'user_saba',
          ),
        ),
      );
      for (final s in rows) {
        out.writeln(
          '${s.id} | ${s.name} | ${s.kind ?? 'none (savings SIP)'} | '
          '${s.loanType ?? '-'} | ${s.lender ?? s.financedThrough ?? '-'} | '
          '${s.whoPays ?? '-'} | '
          '${audit.guessedRows.any((p) => p.id == s.id) ? 'guessed' : '-'}',
        );
      }
      return out.toString();
    }

    test(
        'v16 -> v17 on the realistic copy: spends and every v2 column untouched, exact kind and loan-type counts, inferred payments only on loans, savings left alone, second open changes nothing',
        () async {
      final schema16 = await verifier.schemaAt(16);
      final oldV16 = v16.DatabaseAtV16(schema16.newConnection());
      final spendTotal = await seedRealistic(oldV16);
      final tableNames = oldV16.allTables.map((t) => t.actualTableName).toList();
      final before = await _dumpRawTables(oldV16, tableNames);
      expect(before['local_expenses'], hasLength(420));
      expect(before['local_subscriptions'], hasLength(44));
      await oldV16.close();

      final migrating = AppDatabase(schema16.newConnection());
      await verifier.migrateAndValidate(
        migrating,
        17,
        options: const ValidationOptions(validateDropped: true),
      );
      await migrating.close();

      final db = AppDatabase(schema16.newConnection());
      addTearDown(db.close);
      final after = await _dumpRawTables(db, tableNames);

      // Hundreds of spends: every pre-existing column is byte-for-byte identical,
      // the new schema v18 `account_ref` column is NULL on all 420 rows (zero back-fill),
      // and the total spend sum is unchanged.
      expect(after['local_expenses'], hasLength(420));
      for (var i = 0; i < 420; i++) {
        final strippedExp =
            Map<String, Object?>.from(after['local_expenses']![i]);
        expect(strippedExp.containsKey('account_ref'), isTrue);
        expect(strippedExp.remove('account_ref'), isNull);
        expect(strippedExp, equals(before['local_expenses']![i]));
      }
      final sumRow = await db
          .customSelect('SELECT SUM(amount) AS s, COUNT(*) AS c FROM local_expenses')
          .getSingle();
      expect(sumRow.read<int>('c'), 420);
      expect(sumRow.read<double>('s'), closeTo(spendTotal, 0.001));
      for (final t in tableNames.where(
        (t) => t != 'local_subscriptions' && t != 'local_expenses',
      )) {
        expect(after[t], equals(before[t]), reason: 'table $t changed');
      }

      // Every v2 column of every commitment is untouched.
      for (var i = 0; i < 44; i++) {
        final stripped = Map<String, Object?>.from(after['local_subscriptions']![i]);
        for (final col in _v17SubscriptionAddedColumns) {
          stripped.remove(col);
        }
        expect(stripped, equals(before['local_subscriptions']![i]));
      }

      final subs = await (db.select(db.localSubscriptions)
            ..orderBy([(t) => OrderingTerm.asc(t.id)]))
          .get();
      final byKind = <String?, int>{};
      for (final s in subs) {
        byKind[s.kind] = (byKind[s.kind] ?? 0) + 1;
      }
      expect(byKind, <String?, int>{
        'bill': 17,
        'subscription': 5,
        'loan': 19,
        null: 3,
      });
      final byLoanType = <String?, int>{};
      for (final s in subs.where((s) => s.kind == 'loan')) {
        byLoanType[s.loanType] = (byLoanType[s.loanType] ?? 0) + 1;
      }
      expect(byLoanType, <String?, int>{
        'bank': 7,
        'card_emi': 8,
        'merchant_emi': 4,
      });

      // The kind the migration chose equals the kind the Phase 4 fixture
      // (which the pages are tested with) carries for the same row.
      for (final fixtureRow in fixtureSubs) {
        final migrated = subs.firstWhere((s) => s.id == fixtureRow.id);
        expect(migrated.kind, fixtureRow.kind, reason: fixtureRow.name);
        expect(migrated.loanType, fixtureRow.loanType, reason: fixtureRow.name);
      }

      // Inferred history only for loans, labelled as inferred.
      final payments = await db.getCommitmentPaymentsForHome(homeId);
      expect(payments, isNotEmpty);
      expect(payments.every((p) => p.source == 'inferred'), isTrue);
      final loanIds = subs.where((s) => s.kind == 'loan').map((s) => s.id).toSet();
      expect(payments.every((p) => loanIds.contains(p.subscriptionId)), isTrue);
      final expectedInferred = subs
          .where((s) => s.kind == 'loan')
          .fold<int>(0, (sum, s) => sum + (s.paidInstallments ?? 0));
      expect(payments.length, expectedInferred);

      // Savings commitments never become bills or loans.
      for (final id in <String>['sav_1', 'sav_2', 'sav_3']) {
        expect(subs.firstWhere((s) => s.id == id).kind, isNull);
        expect(await db.getCommitmentPayments(id), isEmpty);
      }

      // The v3 readers see 22 bills and subscriptions (₹1,45,907 a month) and
      // 19 loans (₹1,39,310 a month) on the migrated rows.
      final now = DateTime(2026, 10, 21, 18, 30);
      final bills = computeBillsOverview(
        subscriptions: subs,
        payments: payments,
        month: '2026-10',
        now: now,
        homeCreatorId: 'user_saba',
      );
      expect(bills.totalThisMonth, closeTo(145907, 0.01));
      final loans = computeLoansOverview(
        subscriptions: subs,
        payments: payments,
        now: now,
        regularPay: 510000,
        viewerLabel: 'You',
        partnerLabel: 'Ancy',
        homeCreatorId: 'user_saba',
      );
      expect(loans.activeLoanCount, 19);
      expect(loans.monthlyEmis, closeTo(139310, 0.01));

      // Opening the migrated file again changes nothing (no second back-fill).
      final reopened = AppDatabase(schema16.newConnection());
      addTearDown(reopened.close);
      final again = await _dumpRawTables(reopened, tableNames);
      expect(again, equals(after));

      // The list Saba can check against his own bills (written for the report).
      Directory('build/reports').createSync(recursive: true);
      File('build/reports/V3.4l_inferred_kinds.txt').writeAsStringSync(
        'Inferred kind and loan type for the 44 commitments in the realistic copy.\n'
        'Counts: bills 17, subscriptions 5, loans 19 (bank 7, card EMI 8, merchant EMI 4), savings left alone 3.\n\n'
        '${describeInference(subs)}',
      );
    });

    test(
        'v15 and v16 backups restore on v17 with every spend and commitment, the Phase 4 pages still read them, and the v17 backup is refused on a v16 build with the plain message and nothing changed',
        () async {
      final fastKdf = BackupKdfParams(
        salt: BackupCrypto.randomBytes(BackupKdfParams.saltLength),
        memoryKiB: 64,
        iterations: 1,
        parallelism: 1,
      );
      const passphrase = 'bills and loans stay put';
      final now = DateTime(2026, 10, 21, 18, 30);

      Future<Map<String, dynamic>> sealAndOpen({
        required int schema,
        required GeneratedDatabase seed,
        required AppDatabase exportingDb,
      }) async {
        final keys = HomeKeyStore();
        await keys.saveKey(homeId, BackupCrypto.randomBytes(32));
        final payload = await BackupSnapshotService(
          db: exportingDb,
          keyStore: keys,
        ).export();
        expect(payload['schemaVersion'], schema);
        final kek = await BackupCrypto.deriveKey(passphrase, fastKdf);
        final sealed = BackupCrypto.seal(
          payload: payload,
          kek: kek,
          kdf: fastKdf,
          schemaVersion: schema,
          appVersion: schema == 15 ? '3.0.0-alpha.2+4' : '3.0.0-alpha.3+5',
          createdAt: _t2,
        );
        final opened = await BackupCrypto.open(
          envelopeBytes: sealed,
          passphrase: passphrase,
        );
        expect(opened.envelope.schemaVersion, schema);
        return opened.payload;
      }

      Future<void> restoreAndCheck(Map<String, dynamic> payload, String label) async {
        final v17 = AppDatabase(NativeDatabase.memory());
        addTearDown(v17.close);
        await BackupSnapshotService(db: v17, keyStore: HomeKeyStore())
            .restore(payload);
        final subs = await v17.select(v17.localSubscriptions).get();
        expect(subs, hasLength(44), reason: label);
        expect(await v17.select(v17.localExpenses).get(), hasLength(420),
            reason: label);
        // Old backups carry no v17 columns, so no kind is stored. The pages
        // work out the kind when they read, and show the same 22 and 19.
        expect(subs.where((s) => s.kind != null), isEmpty, reason: label);
        final payments = await v17.getCommitmentPaymentsForHome(homeId);
        final bills = computeBillsOverview(
          subscriptions: subs,
          payments: payments,
          month: '2026-10',
          now: now,
          homeCreatorId: 'user_saba',
        );
        expect(bills.totalThisMonth, closeTo(145907, 0.01), reason: label);
        final loans = computeLoansOverview(
          subscriptions: subs,
          payments: payments,
          now: now,
          regularPay: 510000,
          viewerLabel: 'You',
          partnerLabel: 'Ancy',
          homeCreatorId: 'user_saba',
        );
        expect(loans.activeLoanCount, 19, reason: label);
        expect(loans.monthlyEmis, closeTo(139310, 0.01), reason: label);
      }

      // v15 backup.
      final schema15 = await verifier.schemaAt(15);
      final v15Seed = v15.DatabaseAtV15(schema15.newConnection());
      await seedRealistic(v15Seed);
      await v15Seed.close();
      final v15Db = _AppDatabaseAtV15(schema15.newConnection());
      final v15Payload = await sealAndOpen(
        schema: 15,
        seed: v15Db,
        exportingDb: v15Db,
      );
      await v15Db.close();
      await restoreAndCheck(v15Payload, 'v15 backup');

      // v16 backup.
      final schema16 = await verifier.schemaAt(16);
      final v16Seed = v16.DatabaseAtV16(schema16.newConnection());
      await seedRealistic(v16Seed);
      await v16Seed.close();
      final v16Db = _AppDatabaseAtV16(schema16.newConnection());
      final v16Payload = await sealAndOpen(
        schema: 16,
        seed: v16Db,
        exportingDb: v16Db,
      );
      await restoreAndCheck(v16Payload, 'v16 backup');

      // v17 backup of the migrated copy, refused on a v16 build.
      final v17Source = AppDatabase(NativeDatabase.memory());
      addTearDown(v17Source.close);
      await BackupSnapshotService(db: v17Source, keyStore: HomeKeyStore())
          .restore(v16Payload);
      await v17Source.into(v17Source.localCommitmentPayments).insert(
            LocalCommitmentPaymentsCompanion.insert(
              id: 'cpay_l_1',
              subscriptionId: 'u1',
              dueOn: '2026-10-02',
              state: 'paid',
              paidOn: const Value('2026-10-02'),
              amount: const Value(85000.0),
              source: 'exact',
              markedBy: const Value('user_saba'),
              markedAt: _t2,
            ),
          );
      final v17Keys = HomeKeyStore();
      await v17Keys.saveKey(homeId, BackupCrypto.randomBytes(32));
      final v17Payload = await BackupSnapshotService(
        db: v17Source,
        keyStore: v17Keys,
      ).export();
      expect(v17Payload['schemaVersion'], 25);

      final v16Payload2 = Map<String, dynamic>.from(v16Payload);
      final guardDb = _AppDatabaseAtV16(schema16.newConnection());
      addTearDown(guardDb.close);
      final subsBefore = await guardDb.select(guardDb.localSubscriptions).get();
      final spendsBefore = await guardDb.select(guardDb.localExpenses).get();
      expect(subsBefore, hasLength(44));
      expect(spendsBefore, hasLength(420));
      expect(v16Payload2['schemaVersion'], 16);
      await expectLater(
        () => BackupSnapshotService(db: guardDb, keyStore: HomeKeyStore())
            .restore(v17Payload),
        throwsA(
          isA<BackupFormatException>().having(
            (e) => e.message,
            'message',
            'This backup was made by a newer version of Cove. Update the app to restore it.',
          ),
        ),
      );
      expect(
        await guardDb.select(guardDb.localSubscriptions).get(),
        hasLength(44),
      );
      expect(await guardDb.select(guardDb.localExpenses).get(), hasLength(420));
    });
  });

  group(
      'V3.5a Drift schema v18 & Accounts migration safety (v17 -> v18, v16 -> v18, zero back-fill, SQLite CHECK/UNIQUE, and v18 <-> v17 .covebackup boundary)',
      () {
    test('SchemaVerifier validates v17 -> v18 migration and v18 snapshot',
        () async {
      final connection = await verifier.startAt(17);
      final db = AppDatabase(connection);
      addTearDown(db.close);

      await verifier.migrateAndValidate(
        db,
        18,
        options: const ValidationOptions(validateDropped: true),
      );
    });

    test('SchemaVerifier validates v16 -> v18 migration and v18 snapshot',
        () async {
      final connection = await verifier.startAt(16);
      final db = AppDatabase(connection);
      addTearDown(db.close);

      await verifier.migrateAndValidate(
        db,
        18,
        options: const ValidationOptions(validateDropped: true),
      );
    });

    test(
        'populated v17 database (spends, bills, loans, card EMIs, SIPs, incomes, payments, outbox) -> migrate v17 -> v18 -> zero back-fill (all account_ref NULL), SQLite CHECK on last4, and UNIQUE(account_id, statement_on)',
        () async {
      final schema17 = await verifier.schemaAt(17);
      final oldV17 = v17.DatabaseAtV17(schema17.newConnection());

      await oldV17.into(oldV17.localHomes).insert(
            v17.LocalHomesCompanion.insert(
              id: 'home_cove_1',
              name: 'Bandra Sanctuary',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
            ),
          );
      await oldV17.into(oldV17.localExpenses).insert(
            v17.LocalExpensesCompanion.insert(
              id: 'exp_card_v17',
              homeId: 'home_cove_1',
              title: 'Toit',
              amount: 620.0,
              currency: const Value('INR'),
              paidBy: 'user_saba',
              splitRatio: const Value(0.5),
              expenseDate: _sec(_t2),
              category: const Value('Eating out'),
              paymentMethod: const Value('card'),
              createdAt: _sec(_t2),
            ),
          );
      await oldV17.into(oldV17.localExpenses).insert(
            v17.LocalExpensesCompanion.insert(
              id: 'exp_priv_v17',
              homeId: 'home_cove_1',
              title: 'Private gift',
              amount: 1400.0,
              currency: const Value('INR'),
              paidBy: 'user_saba',
              splitRatio: const Value(-1.0),
              expenseDate: _sec(_t2),
              category: const Value('Gifts'),
              paymentMethod: const Value('upi'),
              createdAt: _sec(_t2),
            ),
          );
      await oldV17.into(oldV17.localSubscriptions).insert(
            v17.LocalSubscriptionsCompanion.insert(
              id: 'emi_fridge_v17',
              homeId: 'home_cove_1',
              name: 'Fridge EMI',
              amount: 4999.0,
              currency: const Value('INR'),
              billingCycle: const Value('monthly'),
              nextBillingDate: _sec(DateTime(2026, 11, 12)),
              category: const Value('Loan'),
              createdBy: const Value('user_saba'),
              createdAt: _sec(_t1),
              paidBy: const Value('user_saba'),
              financedThrough: const Value('HDFC card'),
              totalInstallments: const Value(12),
              paidInstallments: const Value(6),
              kind: const Value('loan'),
              loanType: const Value('card_emi'),
              lender: const Value('HDFC card'),
              dueDay: const Value(12),
              markedHow: const Value('manual'),
              whoPays: const Value('you'),
              firstEmiMonth: const Value('2026-05'),
            ),
          );
      await oldV17.into(oldV17.localSubscriptions).insert(
            v17.LocalSubscriptionsCompanion.insert(
              id: 'bill_elec_v17',
              homeId: 'home_cove_1',
              name: 'Electricity',
              amount: 5736.0,
              currency: const Value('INR'),
              billingCycle: const Value('monthly'),
              nextBillingDate: _sec(DateTime(2026, 11, 14)),
              category: const Value('Home'),
              createdBy: const Value('user_saba'),
              createdAt: _sec(_t1),
              paidBy: const Value('split'),
              kind: const Value('bill'),
              dueDay: const Value(14),
              markedHow: const Value('auto'),
              whoPays: const Value('both'),
            ),
          );
      await oldV17.into(oldV17.localIncomes).insert(
            v17.LocalIncomesCompanion.insert(
              id: 'inc_sal_v17',
              homeId: 'home_cove_1',
              name: 'Salary',
              kind: 'monthly',
              category: 'Salary',
              source: const Value('Studio Nine'),
              whoUserId: 'user_saba',
              dayOfMonth: const Value(1),
              markedHow: const Value('auto'),
              startsOn: const Value('2026-06-01'),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
              updatedAt: _sec(_t2),
              updatedBy: 'user_saba',
            ),
          );
      await oldV17.into(oldV17.localOutboxEvents).insert(
            v17.LocalOutboxEventsCompanion.insert(
              id: 'outbox_v17_pending',
              homeId: 'home_cove_1',
              actorId: 'user_saba',
              eventType: 'subscription_updated',
              payloadJson: '{"id":"bill_elec_v17"}',
              encryptedPayload: 'nonce_v17:cipher_v17',
              createdAt: _sec(_t2),
              syncStatus: const Value('savedLocally'),
            ),
          );

      final v17TableNames =
          oldV17.allTables.map((t) => t.actualTableName).toList();
      expect(v17TableNames, hasLength(27));
      final beforeV17 = await _dumpRawTables(oldV17, v17TableNames);
      await oldV17.close();

      // Migrate v17 -> v18 and validate snapshot.
      final migratedDb = AppDatabase(schema17.newConnection());
      await verifier.migrateAndValidate(
        migratedDb,
        18,
        options: const ValidationOptions(validateDropped: true),
      );
      await migratedDb.close();

      final db = AppDatabase(schema17.newConnection());
      addTearDown(db.close);

      final verRow = await db.customSelect('PRAGMA user_version;').getSingle();
      expect(verRow.read<int>('user_version'), 25);
      expect(db.allTables.length, 48);

      // Every pre-existing table is byte-for-byte identical, and ZERO rows in
      // local_expenses, local_subscriptions, or local_incomes were back-filled!
      final afterV18 = await _dumpRawTables(db, v17TableNames);
      for (final tableName in v17TableNames) {
        if (tableName == 'local_expenses') {
          final beforeExps = beforeV17[tableName]!;
          final afterExps = afterV18[tableName]!;
          expect(afterExps, hasLength(beforeExps.length));
          for (var i = 0; i < afterExps.length; i++) {
            final stripped = Map<String, Object?>.from(afterExps[i]);
            expect(stripped.containsKey('account_ref'), isTrue);
            expect(stripped.remove('account_ref'), isNull);
            expect(stripped, equals(beforeExps[i]));
          }
        } else {
          expect(afterV18[tableName], equals(beforeV17[tableName]));
        }
      }

      final expenses = await db.getExpenses('home_cove_1', currentUserId: 'user_saba');
      expect(expenses, hasLength(2));
      expect(expenses.every((e) => e.accountRef == null), isTrue);

      final subs = await db.getSubscriptions('home_cove_1', currentUserId: 'user_saba');
      expect(subs, hasLength(2));
      expect(subs.every((s) => s.accountRef == null), isTrue);

      final incomes = await db.getIncomes('home_cove_1');
      expect(incomes, hasLength(1));
      expect(incomes.single.accountRef, isNull);

      expect(await db.getAccounts('home_cove_1'), isEmpty);
      expect(await db.getStatementChecksForHome('home_cove_1'), isEmpty);

      // Verify indexes on local_accounts and local_statement_checks:
      final accIdx = await db
          .customSelect("PRAGMA index_list('local_accounts');")
          .get();
      expect(
        accIdx.map((r) => r.read<String>('name')).toList(),
        contains('idx_local_accounts_home'),
      );
      final chkIdx = await db
          .customSelect("PRAGMA index_list('local_statement_checks');")
          .get();
      expect(
        chkIdx.map((r) => r.read<String>('name')).toList(),
        contains('idx_local_statement_checks_account'),
      );
      expect(
        chkIdx.where((r) => r.read<int>('unique') == 1).length,
        greaterThanOrEqualTo(2), // PK (id) + UNIQUE(account_id, statement_on)
      );

      // Verify SQLite CHECK constraint on `last4` rejects non-4-digit values even via raw SQL!
      for (final badLast4 in <String>['', '123', '12345', '12a4', '··12']) {
        await expectLater(
          () => db.customStatement(
            'INSERT INTO local_accounts (id, home_id, kind, nickname, last4, owner_user_id, top_up_day, created_at, created_by, updated_at) '
            'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            <Object?>[
              'bad_acc_$badLast4',
              'home_cove_1',
              'card',
              'Bad Card',
              badLast4,
              'user_saba',
              28,
              _sec(_t1),
              'user_saba',
              _sec(_t1),
            ],
          ),
          throwsA(anything),
          reason: 'SQLite CHECK must reject last4="$badLast4"',
        );
      }

      // Valid 4-digit account + UNIQUE(account_id, statement_on) check:
      await db.into(db.localAccounts).insert(
            LocalAccountsCompanion.insert(
              id: 'k1',
              homeId: 'home_cove_1',
              kind: 'card',
              nickname: 'HDFC Regalia',
              last4: '4821',
              ownerUserId: 'user_saba',
              statementDay: const Value(12),
              dueDay: const Value(2),
              createdAt: _t1,
              createdBy: 'user_saba',
              updatedAt: _t2,
            ),
          );
      final insertedCard = await db.getAccountById('k1');
      expect(insertedCard, isNotNull);
      expect(insertedCard!.topUpDay, kDefaultBankTopUpDay); // default 28

      await db.into(db.localStatementChecks).insert(
            LocalStatementChecksCompanion.insert(
              id: 'sc_1',
              accountId: 'k1',
              statementOn: '2026-10-12',
              cycleFrom: '2026-09-13',
              cycleTo: '2026-10-12',
              coveTotal: 26872.0,
              spendCount: 11,
              emiCount: 2,
              result: 'matches',
              checkedAt: _t2,
              checkedBy: 'user_saba',
            ),
          );

      // Duplicate (account_id, statement_on) with a different id is rejected by SQLite UNIQUE:
      await expectLater(
        () => db.into(db.localStatementChecks).insert(
              LocalStatementChecksCompanion.insert(
                id: 'sc_duplicate_id',
                accountId: 'k1',
                statementOn: '2026-10-12',
                cycleFrom: '2026-09-13',
                cycleTo: '2026-10-12',
                coveTotal: 26872.0,
                spendCount: 11,
                emiCount: 2,
                result: 'off',
                checkedAt: _t3,
                checkedBy: 'user_ancy',
              ),
            ),
        throwsA(anything),
      );
    });

    test(
        'populated v16 database -> migrate directly v16 -> v18 -> back-fills v17 commitment fields & payments while keeping every account_ref NULL across expenses, subscriptions, and incomes',
        () async {
      final schema16 = await verifier.schemaAt(16);
      final oldV16 = v16.DatabaseAtV16(schema16.newConnection());

      await oldV16.into(oldV16.localHomes).insert(
            v16.LocalHomesCompanion.insert(
              id: 'home_cove_1',
              name: 'Bandra Sanctuary',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
            ),
          );
      await oldV16.into(oldV16.localExpenses).insert(
            v16.LocalExpensesCompanion.insert(
              id: 'exp_v16_1',
              homeId: 'home_cove_1',
              title: 'Flight tickets',
              amount: 9200.0,
              currency: const Value('INR'),
              paidBy: 'user_saba',
              expenseDate: _sec(_t2),
              paymentMethod: const Value('card'),
              createdAt: _sec(_t2),
            ),
          );
      await oldV16.into(oldV16.localSubscriptions).insert(
            v16.LocalSubscriptionsCompanion.insert(
              id: 'emi_v16_1',
              homeId: 'home_cove_1',
              name: 'iPhone EMI',
              amount: 5000.0,
              currency: const Value('INR'),
              billingCycle: const Value('monthly'),
              nextBillingDate: _sec(DateTime(2026, 11, 18)),
              category: const Value('EMI'),
              createdBy: const Value('user_saba'),
              createdAt: _sec(_t1),
              paidBy: const Value('user_saba'),
              financedThrough: const Value('Amex card'),
              totalInstallments: const Value(24),
              paidInstallments: const Value(9),
            ),
          );
      await oldV16.into(oldV16.localIncomes).insert(
            v16.LocalIncomesCompanion.insert(
              id: 'inc_v16_1',
              homeId: 'home_cove_1',
              name: 'Salary',
              kind: 'monthly',
              category: 'Salary',
              whoUserId: 'user_saba',
              dayOfMonth: const Value(1),
              startsOn: const Value('2026-06-01'),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
              updatedAt: _sec(_t2),
              updatedBy: 'user_saba',
            ),
          );
      await oldV16.close();

      final migratedDb = AppDatabase(schema16.newConnection());
      await verifier.migrateAndValidate(
        migratedDb,
        18,
        options: const ValidationOptions(validateDropped: true),
      );
      await migratedDb.close();

      final db = AppDatabase(schema16.newConnection());
      addTearDown(db.close);

      expect(db.schemaVersion, 25);
      expect(db.allTables.length, 48);

      final exp = await db.getExpenseById('exp_v16_1');
      expect(exp, isNotNull);
      expect(exp!.accountRef, isNull);
      expect(exp.paymentMethod, 'card');

      final sub = await db.getSubscriptionById('emi_v16_1');
      expect(sub, isNotNull);
      expect(sub!.kind, 'loan');
      expect(sub.loanType, 'card_emi');
      expect(sub.lender, 'Amex card');
      expect(sub.accountRef, isNull);
      expect(await db.getCommitmentPayments('emi_v16_1'), hasLength(9));

      final inc = await db.getIncome('inc_v16_1');
      expect(inc, isNotNull);
      expect(inc!.accountRef, isNull);

      expect(await db.getAccounts('home_cove_1'), isEmpty);
      expect(await db.getStatementChecksForHome('home_cove_1'), isEmpty);
    });

    test(
        'v17 backup restores cleanly onto v18; v18 backup with LocalAccounts, LocalStatementChecks, and account_ref links round-trips on v18 and is refused cleanly on v17 leaving v17 untouched',
        () async {
      final fastKdf = BackupKdfParams(
        salt: BackupCrypto.randomBytes(BackupKdfParams.saltLength),
        memoryKiB: 64,
        iterations: 1,
        parallelism: 1,
      );
      const passphrase = 'accounts and cards stay safe';

      // 1. Seed a real v17 database and export a v17 backup.
      final schema17 = await verifier.schemaAt(17);
      final v17Seed = v17.DatabaseAtV17(schema17.newConnection());
      await v17Seed.into(v17Seed.localHomes).insert(
            v17.LocalHomesCompanion.insert(
              id: 'home_cove_1',
              name: 'Our Cove',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
            ),
          );
      await v17Seed.into(v17Seed.localExpenses).insert(
            v17.LocalExpensesCompanion.insert(
              id: 'exp_v17_1',
              homeId: 'home_cove_1',
              title: 'Pizza night',
              amount: 700.0,
              currency: const Value('INR'),
              paidBy: 'user_ancy',
              expenseDate: _sec(_t2),
              paymentMethod: const Value('card'),
              createdAt: _sec(_t2),
            ),
          );
      await v17Seed.close();

      final v17KeyStore = HomeKeyStore();
      final homeKey = BackupCrypto.randomBytes(32);
      await v17KeyStore.saveKey('home_cove_1', homeKey);

      final v17AppDb = _AppDatabaseAtV17(schema17.newConnection());
      final v17Payload = await BackupSnapshotService(
        db: v17AppDb,
        keyStore: v17KeyStore,
      ).export();
      expect(v17Payload['schemaVersion'], 17);
      expect(
        (v17Payload['tables'] as Map).containsKey('local_accounts'),
        isFalse,
      );
      expect(
        (v17Payload['tables'] as Map).containsKey('local_statement_checks'),
        isFalse,
      );

      // 2. Restore v17 backup onto v18 -> succeeds with account_ref == null and empty account tables.
      final v18FromV17 = AppDatabase(NativeDatabase.memory());
      addTearDown(v18FromV17.close);
      await BackupSnapshotService(
        db: v18FromV17,
        keyStore: HomeKeyStore(),
      ).restore(v17Payload);
      final restoredV17Exp = await v18FromV17.getExpenseById('exp_v17_1');
      expect(restoredV17Exp, isNotNull);
      expect(restoredV17Exp!.accountRef, isNull);
      expect(await v18FromV17.getAccounts('home_cove_1'), isEmpty);
      expect(await v18FromV17.getStatementChecksForHome('home_cove_1'), isEmpty);

      // 3. Populate v18 accounts, statement checks, and account_ref on expenses,
      //    subscriptions, and incomes; seal encrypted .covebackup and round-trip onto fresh v18.
      await v18FromV17.into(v18FromV17.localAccounts).insert(
            LocalAccountsCompanion.insert(
              id: 'bank_7781',
              homeId: 'home_cove_1',
              kind: 'bank',
              nickname: 'Bank',
              last4: '7781',
              ownerUserId: 'user_saba',
              topUpDay: const Value(28),
              createdAt: _t1,
              createdBy: 'user_saba',
              updatedAt: _t2,
            ),
          );
      await v18FromV17.into(v18FromV17.localAccounts).insert(
            LocalAccountsCompanion.insert(
              id: 'k1',
              homeId: 'home_cove_1',
              kind: 'card',
              nickname: 'HDFC Regalia',
              last4: '4821',
              ownerUserId: 'user_saba',
              statementDay: const Value(12),
              dueDay: const Value(2),
              createdAt: _t1,
              createdBy: 'user_saba',
              updatedAt: _t2,
              closedAt: Value(_t3),
            ),
          );
      await v18FromV17.into(v18FromV17.localStatementChecks).insert(
            LocalStatementChecksCompanion.insert(
              id: 'sc_k1_oct',
              accountId: 'k1',
              statementOn: '2026-10-12',
              cycleFrom: '2026-09-13',
              cycleTo: '2026-10-12',
              coveTotal: 26872.0,
              spendCount: 11,
              emiCount: 2,
              result: 'matches',
              checkedAt: _t2,
              checkedBy: 'user_saba',
            ),
          );
      await (v18FromV17.update(v18FromV17.localExpenses)
            ..where((t) => t.id.equals('exp_v17_1')))
          .write(const LocalExpensesCompanion(accountRef: Value('k1')));
      await v18FromV17.into(v18FromV17.localSubscriptions).insert(
            LocalSubscriptionsCompanion.insert(
              id: 'bill_bank_linked',
              homeId: 'home_cove_1',
              name: 'Electricity',
              amount: 5736.0,
              nextBillingDate: DateTime(2026, 11, 14),
              createdAt: _t1,
              kind: const Value('bill'),
              dueDay: const Value(14),
              markedHow: const Value('auto'),
              accountRef: const Value('bank_7781'),
            ),
          );
      await v18FromV17.into(v18FromV17.localIncomes).insert(
            LocalIncomesCompanion.insert(
              id: 'inc_bank_linked',
              homeId: 'home_cove_1',
              name: 'Salary',
              kind: 'monthly',
              category: 'Salary',
              whoUserId: 'user_saba',
              dayOfMonth: const Value(1),
              startsOn: const Value('2026-06-01'),
              accountRef: const Value('bank_7781'),
              createdAt: _t1,
              createdBy: 'user_saba',
              updatedAt: _t2,
              updatedBy: 'user_saba',
            ),
          );

      final v18Payload = await BackupSnapshotService(
        db: v18FromV17,
        keyStore: v17KeyStore,
      ).export();
      expect(v18Payload['schemaVersion'], 25);
      expect((v18Payload['tables'] as Map)['local_accounts'], hasLength(2));
      expect(
        (v18Payload['tables'] as Map)['local_statement_checks'],
        hasLength(1),
      );

      final kek = await BackupCrypto.deriveKey(passphrase, fastKdf);
      final sealedV18 = BackupCrypto.seal(
        payload: v18Payload,
        kek: kek,
        kdf: fastKdf,
        schemaVersion: 25,
        appVersion: '3.0.0-alpha.4+6',
        createdAt: _t3,
      );
      final openedV18 = await BackupCrypto.open(
        envelopeBytes: sealedV18,
        passphrase: passphrase,
      );
      expect(openedV18.envelope.schemaVersion, 25);

      final freshV18 = AppDatabase(NativeDatabase.memory());
      addTearDown(freshV18.close);
      final freshV18Keys = HomeKeyStore();
      await BackupSnapshotService(
        db: freshV18,
        keyStore: freshV18Keys,
      ).restore(openedV18.payload);

      final restoredAccounts = await freshV18.getAccounts('home_cove_1');
      expect(restoredAccounts, hasLength(2));
      final restoredRegalia =
          restoredAccounts.firstWhere((a) => a.id == 'k1');
      expect(restoredRegalia.last4, '4821');
      expect(restoredRegalia.statementDay, 12);
      expect(restoredRegalia.dueDay, 2);
      expect(restoredRegalia.closedAt?.toUtc(), _t3);

      final restoredChecks =
          await freshV18.getStatementChecksForHome('home_cove_1');
      expect(restoredChecks, hasLength(1));
      expect(restoredChecks.single.coveTotal, 26872.0);
      expect(restoredChecks.single.spendCount, 11);
      expect(restoredChecks.single.emiCount, 2);
      expect(restoredChecks.single.result, 'matches');

      expect((await freshV18.getExpenseById('exp_v17_1'))?.accountRef, 'k1');
      expect(
        (await freshV18.getSubscriptionById('bill_bank_linked'))?.accountRef,
        'bank_7781',
      );
      expect(
        (await freshV18.getIncome('inc_bank_linked'))?.accountRef,
        'bank_7781',
      );
      expect(await freshV18Keys.getKey('home_cove_1'), equals(homeKey));

      // 4. Attempting to restore the v18 backup onto a v17 build throws
      //    BackupFormatException BEFORE touching any v17 SQLite table or key.
      await expectLater(
        () => BackupSnapshotService(
          db: v17AppDb,
          keyStore: HomeKeyStore(),
        ).restore(openedV18.payload),
        throwsA(
          isA<BackupFormatException>().having(
            (e) => e.message,
            'message',
            'This backup was made by a newer version of Cove. Update the app to restore it.',
          ),
        ),
      );
      final v17ExpsStillIntact = await v17AppDb
          .customSelect('SELECT COUNT(*) AS c FROM local_expenses;')
          .getSingle();
      expect(v17ExpsStillIntact.read<int>('c'), 1);
      await v17AppDb.close();
    });
  });

  group(
      'V3.5g Phase 5 data safety on a realistic household (420 spends, 22 bills, 19 loans, 3 savings, 3 incomes; v15/v16/v17 -> v18 backups; v18 -> v17 boundary)',
      () {
    const homeId = 'home_cove_1';
    final fixtureToday = V3CommitmentFixtures.today();

    Future<double> seedRealisticV17(v17.DatabaseAtV17 db) async {
      await db.into(db.localHomes).insert(
            v17.LocalHomesCompanion.insert(
              id: homeId,
              name: 'Bandra Sanctuary',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
            ),
          );

      var spendSum = 0.0;
      await db.batch((b) {
        // 1. 420 spends across 12 months (upi, card, cash, bank_transfer):
        for (var i = 0; i < 420; i++) {
          final amount = 180.0 + (i % 23) * 97.5;
          spendSum += amount;
          final day =
              DateTime.utc(2025, 11 + (i % 12), 1 + (i % 27), 9 + (i % 10));
          b.insert(
            db.localExpenses,
            v17.LocalExpensesCompanion.insert(
              id: 'exp_r17_$i',
              homeId: homeId,
              title: i % 10 == 0 ? 'Toit $i' : 'Spend $i',
              amount: amount,
              currency: const Value('INR'),
              paidBy: i.isEven ? 'user_saba' : 'user_ancy',
              splitRatio: Value(i % 7 == 0 ? -1.0 : 0.5),
              expenseDate: _sec(day),
              category: Value(
                <String>['Groceries', 'Eating out', 'Fuel', 'Home', 'Pets'][i % 5],
              ),
              paymentMethod: Value(
                <String>['upi', 'card', 'cash', 'bank_transfer'][i % 4],
              ),
              createdAt: _sec(day),
            ),
          );
        }

        // 2. 12 budget months:
        for (var m = 0; m < 12; m++) {
          final dt = DateTime.utc(2025, 11 + m, 1);
          final ym =
              '${dt.year}-${dt.month.toString().padLeft(2, '0')}';
          b.insert(
            db.localBudgetMonths,
            v17.LocalBudgetMonthsCompanion.insert(
              homeId: homeId,
              month: ym,
              total: const Value(50000.0),
              categoryJson:
                  const Value('{"eatingOut":4000.0,"groceries":12000.0}'),
              updatedAt: _sec(_t2),
              updatedBy: 'user_saba',
            ),
          );
        }

        // 3. 44 commitments (22 bills & subscriptions + 19 loans + 3 savings) withaccountRef == null:
        for (final s in fixtureToday.subscriptions) {
          b.insert(
            db.localSubscriptions,
            v17.LocalSubscriptionsCompanion.insert(
              id: s.id,
              homeId: homeId,
              name: s.name,
              amount: s.amount,
              currency: const Value('INR'),
              billingCycle: Value(s.billingCycle),
              nextBillingDate: _sec(s.nextBillingDate),
              category: Value(s.category),
              isActive: Value(s.isActive ? 1 : 0),
              isPrivate: Value(s.isPrivate ? 1 : 0),
              createdBy: Value(s.createdBy),
              createdAt: _sec(_t1),
              endDate:
                  Value(s.endDate == null ? null : _sec(s.endDate!)),
              paidBy: Value(s.paidBy),
              financedThrough: Value(s.financedThrough),
              totalInstallments: Value(s.totalInstallments),
              paidInstallments: Value(s.paidInstallments),
              kind: Value(s.kind),
              loanType: Value(s.loanType),
              lender: Value(s.lender),
              dueDay: Value(s.dueDay),
              markedHow: Value(s.markedHow),
              whoPays: Value(s.whoPays),
              remindDaysBefore: Value(s.remindDaysBefore),
              firstEmiMonth: Value(s.firstEmiMonth),
              accountRef: const Value(null),
            ),
          );
        }

        // 4. All commitment payment rows:
        for (final p in fixtureToday.payments) {
          b.insert(
            db.localCommitmentPayments,
            v17.LocalCommitmentPaymentsCompanion.insert(
              id: p.id,
              subscriptionId: p.subscriptionId,
              dueOn: p.dueOn,
              state: p.state,
              paidOn: Value(p.paidOn),
              amount: Value(p.amount),
              source: p.source,
              markedBy: Value(p.markedBy),
              markedAt: _sec(p.markedAt),
            ),
          );
        }

        // 5. 3 incomes (2 monthly salaries + 1 one-time freelance) + amounts + receipts (accountRef == null):
        for (final inc in fixtureToday.incomes) {
          b.insert(
            db.localIncomes,
            v17.LocalIncomesCompanion.insert(
              id: inc.id,
              homeId: homeId,
              name: inc.name,
              kind: inc.kind,
              category: inc.category,
              source: Value(inc.source),
              whoUserId: inc.whoUserId,
              dayOfMonth: Value(inc.dayOfMonth),
              markedHow: Value(inc.markedHow),
              startsOn: Value(inc.startsOn),
              stoppedOn: Value(inc.stoppedOn),
              receivedOn: Value(inc.receivedOn),
              visibility: Value(inc.visibility),
              accountRef: const Value(null),
              createdAt: _sec(_t1),
              createdBy: inc.createdBy,
              updatedAt: _sec(_t2),
              updatedBy: inc.updatedBy,
            ),
          );
        }
        for (final amt in fixtureToday.incomeAmounts) {
          b.insert(
            db.localIncomeAmounts,
            v17.LocalIncomeAmountsCompanion.insert(
              incomeId: amt.incomeId,
              effectiveFrom: amt.effectiveFrom,
              amount: amt.amount,
              updatedAt: Value(_sec(_t2)),
              updatedBy: Value(amt.updatedBy),
            ),
          );
        }
        for (final rec in fixtureToday.incomeReceipts) {
          b.insert(
            db.localIncomeReceipts,
            v17.LocalIncomeReceiptsCompanion.insert(
              incomeId: rec.incomeId,
              month: rec.month,
              state: rec.state,
              landedOn: Value(rec.landedOn),
              amount: Value(rec.amount),
              markedBy: Value(rec.markedBy),
              updatedAt: Value(_sec(_t2)),
            ),
          );
        }
      });

      return spendSum;
    }

    Future<void> seedRealisticV15OrV16(GeneratedDatabase db) async {
      await db.customStatement(
        'INSERT INTO local_homes (id, name, currency, monthly_budget, created_at, created_by) '
        "VALUES ('$homeId', 'Bandra Sanctuary', 'INR', 50000.0, ${_sec(_t1)}, 'user_saba')",
      );
      await db.batch((b) {
        for (var i = 0; i < 420; i++) {
          final amount = 180.0 + (i % 23) * 97.5;
          final day =
              DateTime.utc(2025, 11 + (i % 12), 1 + (i % 27), 9 + (i % 10));
          b.customStatement(
            'INSERT INTO local_expenses (id, home_id, title, amount, currency, paid_by, split_ratio, expense_date, category, payment_method, is_transfer, created_at) '
            'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            <Object?>[
              'exp_old_$i',
              homeId,
              'Spend $i',
              amount,
              'INR',
              i.isEven ? 'user_saba' : 'user_ancy',
              0.5,
              _sec(day),
              <String>['Groceries', 'Eating out', 'Fuel', 'Home', 'Pets'][i % 5],
              <String>['upi', 'card', 'cash'][i % 3],
              0,
              _sec(day),
            ],
          );
        }
        for (final s in fixtureToday.subscriptions) {
          b.customStatement(
            'INSERT INTO local_subscriptions (id, home_id, name, amount, currency, billing_cycle, next_billing_date, category, is_active, is_private, created_by, created_at, end_date, paid_by, financed_through, total_installments, paid_installments) '
            'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            <Object?>[
              s.id,
              homeId,
              s.name,
              s.amount,
              'INR',
              s.billingCycle,
              _sec(s.nextBillingDate),
              s.category,
              1,
              0,
              s.createdBy,
              _sec(_t1),
              s.endDate == null ? null : _sec(s.endDate!),
              s.paidBy,
              s.financedThrough,
              s.totalInstallments,
              s.paidInstallments,
            ],
          );
        }
        for (final inc in fixtureToday.incomes) {
          b.customStatement(
            'INSERT INTO local_incomes (id, home_id, name, kind, category, source, who_user_id, day_of_month, marked_how, starts_on, stopped_on, received_on, visibility, account_ref, created_at, created_by, updated_at, updated_by) '
            'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL, ?, ?, ?, ?)',
            <Object?>[
              inc.id,
              homeId,
              inc.name,
              inc.kind,
              inc.category,
              inc.source,
              inc.whoUserId,
              inc.dayOfMonth,
              inc.markedHow,
              inc.startsOn,
              inc.stoppedOn,
              inc.receivedOn,
              inc.visibility,
              _sec(_t1),
              inc.createdBy,
              _sec(_t2),
              inc.updatedBy,
            ],
          );
        }
      });
    }

    test(
        'realistic v17 -> v18 migration: all 420 spends, 22 bills, 19 loans, 3 savings, and 3 incomes survive intact, ZERO old rows gain an account by themselves, and reopening changes nothing',
        () async {
      final schema17 = await verifier.schemaAt(17);
      final oldV17 = v17.DatabaseAtV17(schema17.newConnection());
      final spendTotal = await seedRealisticV17(oldV17);
      final v17TableNames =
          oldV17.allTables.map((t) => t.actualTableName).toList();
      final before = await _dumpRawTables(oldV17, v17TableNames);
      expect(before['local_expenses'], hasLength(420));
      expect(before['local_subscriptions'], hasLength(44));
      expect(before['local_incomes'], hasLength(3));
      await oldV17.close();

      final migrating = AppDatabase(schema17.newConnection());
      await verifier.migrateAndValidate(
        migrating,
        18,
        options: const ValidationOptions(validateDropped: true),
      );
      await migrating.close();

      final db = AppDatabase(schema17.newConnection());
      addTearDown(db.close);
      expect(db.schemaVersion, 25);
      expect(db.allTables.length, 48);

      final after = await _dumpRawTables(db, v17TableNames);
      for (final tableName in v17TableNames) {
        if (tableName == 'local_expenses') {
          final afterExps = after[tableName]!;
          expect(afterExps, hasLength(420));
          for (var i = 0; i < 420; i++) {
            final copy = Map<String, Object?>.from(afterExps[i]);
            expect(copy.containsKey('account_ref'), isTrue);
            expect(copy.remove('account_ref'), isNull);
            expect(copy, equals(before[tableName]![i]));
          }
        } else {
          expect(
            after[tableName],
            equals(before[tableName]),
            reason: 'v17 table $tableName changed on v18 upgrade',
          );
        }
      }

      // Confirm zero old rows gained an account by themselves:
      final exps = await db.select(db.localExpenses).get();
      expect(exps, hasLength(420));
      expect(exps.every((e) => e.accountRef == null), isTrue);
      final sumRow = await db
          .customSelect('SELECT SUM(amount) AS s FROM local_expenses')
          .getSingle();
      expect(sumRow.read<double>('s'), closeTo(spendTotal, 0.001));

      final subs = await db.select(db.localSubscriptions).get();
      expect(subs, hasLength(44));
      expect(subs.every((s) => s.accountRef == null), isTrue);

      final incs = await db.select(db.localIncomes).get();
      expect(incs, hasLength(3));
      expect(incs.every((i) => i.accountRef == null), isTrue);

      expect(await db.getAccounts(homeId), isEmpty);
      expect(await db.getStatementChecksForHome(homeId), isEmpty);

      // Phase 4 readers see exact unchanged figures:
      final payments = await db.getCommitmentPaymentsForHome(homeId);
      final now = DateTime(2026, 10, 21, 18, 30);
      final bills = computeBillsOverview(
        subscriptions: subs,
        payments: payments,
        month: '2026-10',
        now: now,
        homeCreatorId: 'user_saba',
      );
      expect(bills.billsPerMonth, closeTo(145907, 0.01));
      expect(bills.totalThisMonth, closeTo(145907, 0.01));
      final loans = computeLoansOverview(
        subscriptions: subs,
        payments: payments,
        now: now,
        regularPay: 510000,
        viewerLabel: 'You',
        partnerLabel: 'Ancy',
        homeCreatorId: 'user_saba',
      );
      expect(loans.activeLoanCount, 19);

      // Second open is completely idempotent:
      final reopened = AppDatabase(schema17.newConnection());
      addTearDown(reopened.close);
      expect(await _dumpRawTables(reopened, v17TableNames), equals(after));
    });

    test(
        'encrypted v15, v16, and v17 realistic backups all restore cleanly on v18 with zero auto-linked rows, while an encrypted v18 backup is refused on a v17 build leaving v17 untouched',
        () async {
      final fastKdf = BackupKdfParams(
        salt: BackupCrypto.randomBytes(BackupKdfParams.saltLength),
        memoryKiB: 64,
        iterations: 1,
        parallelism: 1,
      );
      const passphrase = 'alpha five realistic backup';

      Future<Map<String, dynamic>> sealAndDecrypt({
        required int schema,
        required AppDatabase exportingDb,
        required String appVersion,
      }) async {
        final keys = HomeKeyStore();
        await keys.saveKey(homeId, BackupCrypto.randomBytes(32));
        final payload = await BackupSnapshotService(
          db: exportingDb,
          keyStore: keys,
        ).export();
        expect(payload['schemaVersion'], schema);
        final kek = await BackupCrypto.deriveKey(passphrase, fastKdf);
        final sealed = BackupCrypto.seal(
          payload: payload,
          kek: kek,
          kdf: fastKdf,
          schemaVersion: schema,
          appVersion: appVersion,
          createdAt: _t2,
        );
        final opened = await BackupCrypto.open(
          envelopeBytes: sealed,
          passphrase: passphrase,
        );
        expect(opened.envelope.schemaVersion, schema);
        return opened.payload;
      }

      Future<void> assertCleanRestoreOnV18(
        Map<String, dynamic> payload,
        String label,
      ) async {
        final targetV18 = AppDatabase(NativeDatabase.memory());
        addTearDown(targetV18.close);
        await BackupSnapshotService(
          db: targetV18,
          keyStore: HomeKeyStore(),
        ).restore(payload);

        expect(targetV18.schemaVersion, 25, reason: label);
        final exps = await targetV18.select(targetV18.localExpenses).get();
        final subs = await targetV18.select(targetV18.localSubscriptions).get();
        final incs = await targetV18.select(targetV18.localIncomes).get();
        expect(exps, hasLength(420), reason: label);
        expect(subs, hasLength(44), reason: label);
        expect(incs, hasLength(3), reason: label);
        expect(exps.every((e) => e.accountRef == null), isTrue, reason: label);
        expect(subs.every((s) => s.accountRef == null), isTrue, reason: label);
        expect(incs.every((i) => i.accountRef == null), isTrue, reason: label);
        expect(await targetV18.getAccounts(homeId), isEmpty, reason: label);
        expect(
          await targetV18.getStatementChecksForHome(homeId),
          isEmpty,
          reason: label,
        );
      }

      // 1. v15 realistic backup -> restores on v18
      final schema15 = await verifier.schemaAt(15);
      final v15Seed = v15.DatabaseAtV15(schema15.newConnection());
      await seedRealisticV15OrV16(v15Seed);
      await v15Seed.close();
      final v15ExportDb = _AppDatabaseAtV15(schema15.newConnection());
      final v15Payload = await sealAndDecrypt(
        schema: 15,
        exportingDb: v15ExportDb,
        appVersion: '3.0.0-alpha.2+4',
      );
      await v15ExportDb.close();
      await assertCleanRestoreOnV18(v15Payload, 'v15 -> v18');

      // 2. v16 realistic backup -> restores on v18
      final schema16 = await verifier.schemaAt(16);
      final v16Seed = v16.DatabaseAtV16(schema16.newConnection());
      await seedRealisticV15OrV16(v16Seed);
      await v16Seed.close();
      final v16ExportDb = _AppDatabaseAtV16(schema16.newConnection());
      final v16Payload = await sealAndDecrypt(
        schema: 16,
        exportingDb: v16ExportDb,
        appVersion: '3.0.0-alpha.3+5',
      );
      await v16ExportDb.close();
      await assertCleanRestoreOnV18(v16Payload, 'v16 -> v18');

      // 3. v17 realistic backup -> restores on v18
      final schema17 = await verifier.schemaAt(17);
      final v17Seed = v17.DatabaseAtV17(schema17.newConnection());
      await seedRealisticV17(v17Seed);
      await v17Seed.close();
      final v17ExportDb = _AppDatabaseAtV17(schema17.newConnection());
      final v17Payload = await sealAndDecrypt(
        schema: 17,
        exportingDb: v17ExportDb,
        appVersion: '3.0.0-alpha.4+6',
      );
      await assertCleanRestoreOnV18(v17Payload, 'v17 -> v18');

      // 4. v18 backup (with accounts, statement check, and accountRef links)
      //    refused cleanly on the v17 build (`18 > 17`), leaving all 420 spends,
      //    44 commitments, 3 incomes, and keys on v17 completely untouched!
      final v18Source = AppDatabase(NativeDatabase.memory());
      addTearDown(v18Source.close);
      await BackupSnapshotService(
        db: v18Source,
        keyStore: HomeKeyStore(),
      ).restore(v17Payload);
      await v18Source.into(v18Source.localAccounts).insert(
            LocalAccountsCompanion.insert(
              id: 'bank_7781',
              homeId: homeId,
              kind: 'bank',
              nickname: 'Bank',
              last4: '7781',
              ownerUserId: 'user_saba',
              createdAt: _t1,
              createdBy: 'user_saba',
              updatedAt: _t2,
            ),
          );
      await (v18Source.update(v18Source.localSubscriptions)
            ..where((t) => t.id.equals('u16')))
          .write(const LocalSubscriptionsCompanion(accountRef: Value('bank_7781')));

      final v18Payload = await sealAndDecrypt(
        schema: 25,
        exportingDb: v18Source,
        appVersion: '3.0.0-alpha.5+7',
      );
      expect((v18Payload['tables'] as Map)['local_accounts'], hasLength(1));

      final v17ExistingKeyStore = HomeKeyStore();
      final preservedKey = BackupCrypto.randomBytes(32);
      await v17ExistingKeyStore.saveKey(homeId, preservedKey);

      await expectLater(
        () => BackupSnapshotService(
          db: v17ExportDb,
          keyStore: v17ExistingKeyStore,
        ).restore(v18Payload),
        throwsA(
          isA<BackupFormatException>().having(
            (e) => e.message,
            'message',
            'This backup was made by a newer version of Cove. Update the app to restore it.',
          ),
        ),
      );

      final v17SpendCount = await v17ExportDb
          .customSelect('SELECT COUNT(*) AS c FROM local_expenses')
          .getSingle();
      final v17SubCount = await v17ExportDb
          .customSelect('SELECT COUNT(*) AS c FROM local_subscriptions')
          .getSingle();
      final v17IncCount = await v17ExportDb
          .customSelect('SELECT COUNT(*) AS c FROM local_incomes')
          .getSingle();
      expect(v17SpendCount.read<int>('c'), 420);
      expect(v17SubCount.read<int>('c'), 44);
      expect(v17IncCount.read<int>('c'), 3);
      expect(await v17ExistingKeyStore.getKey(homeId), equals(preservedKey));
      await v17ExportDb.close();
    });
  });

  group(
      'V3.6a Drift schema v19 & Savings migration safety (v18 -> v19, v17 -> v19, zero back-fill, SQLite CHECK/UNIQUE, and v19 <-> v18 .covebackup boundary)',
      () {
    test('SchemaVerifier validates v18 -> v19 migration and v19 snapshot',
        () async {
      final connection = await verifier.startAt(18);
      final db = AppDatabase(connection);
      addTearDown(db.close);

      await verifier.migrateAndValidate(
        db,
        20,
        options: const ValidationOptions(validateDropped: true),
      );
    });

    test('SchemaVerifier validates v17 -> v19 migration and v19 snapshot',
        () async {
      final connection = await verifier.startAt(17);
      final db = AppDatabase(connection);
      addTearDown(db.close);

      await verifier.migrateAndValidate(
        db,
        20,
        options: const ValidationOptions(validateDropped: true),
      );
    });

    test(
        'populated v18 database (accounts, statement checks, spends, bills, loans, 3 legacy SIP commitments, incomes with goalRef, pay allocations with goalRef, outbox) -> migrate v18 -> v19 -> zero back-fill, legacy SIP reading rule, SQLite CHECK on folio, and UNIQUE constraints',
        () async {
      final schema18 = await verifier.schemaAt(18);
      final oldV18 = v18.DatabaseAtV18(schema18.newConnection());

      await oldV18.into(oldV18.localHomes).insert(
            v18.LocalHomesCompanion.insert(
              id: 'home_cove_1',
              name: 'Bandra Sanctuary',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
            ),
          );
      await oldV18.into(oldV18.localAccounts).insert(
            v18.LocalAccountsCompanion.insert(
              id: 'bank_7781',
              homeId: 'home_cove_1',
              kind: 'bank',
              nickname: 'Bank',
              last4: '7781',
              ownerUserId: 'user_saba',
              topUpDay: const Value(28),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
              updatedAt: _sec(_t2),
            ),
          );
      await oldV18.into(oldV18.localStatementChecks).insert(
            v18.LocalStatementChecksCompanion.insert(
              id: 'sc_oct_v18',
              accountId: 'bank_7781',
              statementOn: '2026-10-12',
              cycleFrom: '2026-09-13',
              cycleTo: '2026-10-12',
              coveTotal: 26872.0,
              spendCount: 11,
              emiCount: 2,
              result: 'matches',
              checkedAt: _sec(_t2),
              checkedBy: 'user_saba',
            ),
          );
      await oldV18.into(oldV18.localExpenses).insert(
            v18.LocalExpensesCompanion.insert(
              id: 'exp_v18_1',
              homeId: 'home_cove_1',
              title: 'Toit',
              amount: 620.0,
              currency: const Value('INR'),
              paidBy: 'user_saba',
              expenseDate: _sec(_t2),
              paymentMethod: const Value('card'),
              accountRef: const Value('bank_7781'),
              createdAt: _sec(_t2),
            ),
          );
      // Seed 1 bill, 1 loan, and the 3 legacy savings commitments (sav_1, sav_2, sav_3)
      await oldV18.into(oldV18.localSubscriptions).insert(
            v18.LocalSubscriptionsCompanion.insert(
              id: 'u16',
              homeId: 'home_cove_1',
              name: 'Electricity',
              amount: 5736.0,
              nextBillingDate: _sec(DateTime(2026, 11, 14)),
              category: const Value('Home'),
              createdAt: _sec(_t1),
              kind: const Value('bill'),
              dueDay: const Value(14),
              markedHow: const Value('auto'),
              accountRef: const Value('bank_7781'),
            ),
          );
      await oldV18.into(oldV18.localSubscriptions).insert(
            v18.LocalSubscriptionsCompanion.insert(
              id: 'sav_1',
              homeId: 'home_cove_1',
              name: 'Nifty 50 SIP',
              amount: 10000.0,
              nextBillingDate: _sec(DateTime(2026, 11, 5)),
              category: const Value('SIP'),
              createdBy: const Value('user_saba'),
              createdAt: _sec(_t1),
              paidBy: const Value('user_saba'),
            ),
          );
      await oldV18.into(oldV18.localSubscriptions).insert(
            v18.LocalSubscriptionsCompanion.insert(
              id: 'sav_2',
              homeId: 'home_cove_1',
              name: 'Emergency fund transfer',
              amount: 15000.0,
              nextBillingDate: _sec(DateTime(2026, 10, 25)),
              category: const Value('SIP'),
              createdBy: const Value('user_saba'),
              createdAt: _sec(_t1),
              paidBy: const Value('split'),
            ),
          );
      await oldV18.into(oldV18.localSubscriptions).insert(
            v18.LocalSubscriptionsCompanion.insert(
              id: 'sav_3',
              homeId: 'home_cove_1',
              name: 'Gold SIP',
              amount: 4000.0,
              nextBillingDate: _sec(DateTime(2026, 11, 12)),
              category: const Value('Savings'),
              createdBy: const Value('user_ancy'),
              createdAt: _sec(_t1),
              paidBy: const Value('user_ancy'),
            ),
          );
      await oldV18.into(oldV18.localIncomes).insert(
            v18.LocalIncomesCompanion.insert(
              id: 'inc_bonus_v18',
              homeId: 'home_cove_1',
              name: 'Annual bonus',
              kind: 'one_off',
              category: 'Bonus',
              whoUserId: 'user_saba',
              receivedOn: const Value('2026-10-10'),
              goalRef: const Value('goal_goa'),
              accountRef: const Value('bank_7781'),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
              updatedAt: _sec(_t2),
              updatedBy: 'user_saba',
            ),
          );
      await oldV18.into(oldV18.localPayAllocations).insert(
            v18.LocalPayAllocationsCompanion.insert(
              id: 'alloc_goal_v18',
              homeId: 'home_cove_1',
              month: '2026-10',
              goalRef: const Value('goal_emergency'),
              label: 'Emergency fund',
              amountPerMonth: 15000.0,
              createdAt: _sec(_t2),
              createdBy: 'user_saba',
            ),
          );
      await oldV18.into(oldV18.localOutboxEvents).insert(
            v18.LocalOutboxEventsCompanion.insert(
              id: 'outbox_v18_pending',
              homeId: 'home_cove_1',
              actorId: 'user_saba',
              eventType: 'account_updated',
              payloadJson: '{"id":"bank_7781"}',
              encryptedPayload: 'nonce_v18:cipher_v18',
              createdAt: _sec(_t2),
              syncStatus: const Value('savedLocally'),
            ),
          );

      final v18TableNames =
          oldV18.allTables.map((t) => t.actualTableName).toList();
      expect(v18TableNames, hasLength(29));
      final beforeV18 = await _dumpRawTables(oldV18, v18TableNames);
      await oldV18.close();

      // Migrate v18 -> v19 and validate against drift_schema_v19.json.
      final migratedDb = AppDatabase(schema18.newConnection());
      await verifier.migrateAndValidate(
        migratedDb,
        20,
        options: const ValidationOptions(validateDropped: true),
      );
      await migratedDb.close();

      final db = AppDatabase(schema18.newConnection());
      addTearDown(db.close);

      final verRow = await db.customSelect('PRAGMA user_version;').getSingle();
      expect(verRow.read<int>('user_version'), 25);
      expect(db.allTables.length, 48);

      // Every pre-existing v18 table is 100% byte-for-byte identical, and
      // ZERO rows were back-filled into any of the 5 new v19 savings tables!
      final afterV19 = await _dumpRawTables(db, v18TableNames);
      expect(afterV19, equals(beforeV18));
      expect(await db.getSavingKinds('home_cove_1'), isEmpty);
      expect(await db.getSavingGoals('home_cove_1'), isEmpty);
      expect(await db.getSavingPlansForHome('home_cove_1'), isEmpty);
      expect(await db.getSavingEntries('home_cove_1'), isEmpty);
      expect(await db.getSavingValues('home_cove_1'), isEmpty);

      // Existing LocalIncomes.goalRef & LocalPayAllocations.goalRef survive intact:
      expect((await db.getIncome('inc_bonus_v18'))?.goalRef, 'goal_goa');
      expect(
        (await db.getPayAllocations('home_cove_1')).single.goalRef,
        'goal_emergency',
      );

      // Legacy SIP reading rule: the 3 unconfigured savings commitments read
      // as "SIP, kind not set" and still count in "Saved from pay" & "Coming up".
      final subs = await db.select(db.localSubscriptions).get();
      final sips = resolveAllSavingSips(
        subscriptions: subs,
        plans: const <LocalSavingPlan>[],
        kindRows: const <LocalSavingKind>[],
        homeCreatorId: 'user_saba',
      );
      expect(sips, hasLength(3));
      for (final sip in sips) {
        expect(sip.isKindUnset, isTrue);
        expect(sip.kindDisplayLabel, kUnsetSipKindLabel);
      }
      final savedOctPaise = computeSavedFromPayMonthPaise(
        month: '2026-10',
        sips: sips,
        payments: const <LocalCommitmentPayment>[],
        entries: const <LocalSavingEntry>[],
      );
      // 10,000 + 15,000 + 4,000 = ₹29,000 (29,00,000 paise)
      expect(savedOctPaise, 2900000);
      final upcoming = computeUpcomingSipItems(
        sips: sips,
        payments: const <LocalCommitmentPayment>[],
        entries: const <LocalSavingEntry>[],
        goals: const <LocalSavingGoal>[],
        now: DateTime(2026, 10, 21),
      );
      expect(upcoming, hasLength(3));
      expect(
        upcoming.where((u) => !u.isMissed).single.sip.subscriptionId,
        'sav_2',
      );
      expect(
        upcoming.where((u) => !u.isMissed).single.dueOn,
        '2026-10-25',
      );

      // SQLite CHECK constraint on local_saving_plans.folio: only NULL or exact 4 ASCII digits.
      for (final invalidFolio in <String>['', '123', '12345', 'abcd', '••12']) {
        await expectLater(
          () => db.customStatement(
            'INSERT INTO local_saving_plans '
            '(subscription_id, kind_key, held_with, how_it_goes_in, starts_on, fund_name, folio, who_puts_in) '
            'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
            <Object?>[
              'sav_1',
              'mutual_funds',
              'Zerodha Coin',
              'auto',
              '2026-01-05',
              'UTI Nifty 50',
              invalidFolio,
              'you',
            ],
          ),
          throwsA(anything),
          reason: 'SQLite CHECK must reject invalid folio "$invalidFolio"',
        );
      }
      await db.into(db.localSavingPlans).insert(
            LocalSavingPlansCompanion.insert(
              subscriptionId: 'sav_1',
              kindKey: 'mutual_funds',
              heldWith: const Value('Zerodha Coin'),
              howItGoesIn: const Value('auto'),
              startsOn: '2026-01-05',
              fundName: const Value('UTI Nifty 50'),
              folio: const Value('4829'),
              whoPutsIn: const Value('you'),
            ),
          );
      expect((await db.getSavingPlanBySubscriptionId('sav_1'))?.folio, '4829');

      // SQLite UNIQUE(subscription_ref, due_on) on local_saving_entries rejects
      // duplicate SIP instalments while permitting multiple NULL one-time rows.
      await db.into(db.localSavingEntries).insert(
            LocalSavingEntriesCompanion.insert(
              id: 'se_sip_oct',
              homeId: 'home_cove_1',
              kindKey: 'mutual_funds',
              amount: 10000.0,
              onDate: '2026-10-05',
              source: 'sip',
              subscriptionRef: const Value('sav_1'),
              dueOn: const Value('2026-10-05'),
              putInBy: const Value('you'),
              createdAt: _t2,
              createdBy: 'user_saba',
            ),
          );
      await expectLater(
        () => db.into(db.localSavingEntries).insert(
              LocalSavingEntriesCompanion.insert(
                id: 'se_sip_oct_dup',
                homeId: 'home_cove_1',
                kindKey: 'mutual_funds',
                amount: 10000.0,
                onDate: '2026-10-05',
                source: 'sip',
                subscriptionRef: const Value('sav_1'),
                dueOn: const Value('2026-10-05'),
                putInBy: const Value('you'),
                createdAt: _t2,
                createdBy: 'user_saba',
              ),
            ),
        throwsA(anything),
      );
      await db.into(db.localSavingEntries).insert(
            LocalSavingEntriesCompanion.insert(
              id: 'se_onetime_1',
              homeId: 'home_cove_1',
              kindKey: 'gold',
              amount: 12000.0,
              onDate: '2026-10-10',
              source: 'one_time',
              createdAt: _t2,
              createdBy: 'user_saba',
            ),
          );
      await db.into(db.localSavingEntries).insert(
            LocalSavingEntriesCompanion.insert(
              id: 'se_onetime_2',
              homeId: 'home_cove_1',
              kindKey: 'gold',
              amount: 8000.0,
              onDate: '2026-10-10',
              source: 'one_time',
              createdAt: _t2,
              createdBy: 'user_ancy',
            ),
          );
      expect(await db.getSavingEntries('home_cove_1'), hasLength(3));

      // SQLite UNIQUE(home_id, key) on local_saving_kinds:
      await db.into(db.localSavingKinds).insert(
            LocalSavingKindsCompanion.insert(
              id: 'kind_ppf_1',
              homeId: 'home_cove_1',
              key: 'ppf',
              name: 'PPF',
              ratePct: const Value(7.1),
              createdAt: _t1,
              createdBy: 'user_saba',
            ),
          );
      await expectLater(
        () => db.into(db.localSavingKinds).insert(
              LocalSavingKindsCompanion.insert(
                id: 'kind_ppf_dup',
                homeId: 'home_cove_1',
                key: 'ppf',
                name: 'PPF duplicate',
                createdAt: _t2,
                createdBy: 'user_ancy',
              ),
            ),
        throwsA(anything),
      );
    });

    test(
        'populated v17 database -> migrate directly v17 -> v19 -> creates v18 account tables + all 5 v19 savings tables, preserves all rows with zero back-fill, and reopens idempotently',
        () async {
      final schema17 = await verifier.schemaAt(17);
      final oldV17 = v17.DatabaseAtV17(schema17.newConnection());

      await oldV17.into(oldV17.localHomes).insert(
            v17.LocalHomesCompanion.insert(
              id: 'home_cove_1',
              name: 'Bandra Sanctuary',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
            ),
          );
      await oldV17.into(oldV17.localExpenses).insert(
            v17.LocalExpensesCompanion.insert(
              id: 'exp_v17_direct',
              homeId: 'home_cove_1',
              title: 'Blue Tokai',
              amount: 450.0,
              paidBy: 'user_saba',
              expenseDate: _sec(_t2),
              paymentMethod: const Value('upi'),
              createdAt: _sec(_t2),
            ),
          );
      await oldV17.into(oldV17.localSubscriptions).insert(
            v17.LocalSubscriptionsCompanion.insert(
              id: 'sav_v17_direct',
              homeId: 'home_cove_1',
              name: 'Nifty 50 SIP',
              amount: 10000.0,
              nextBillingDate: _sec(DateTime(2026, 11, 5)),
              category: const Value('SIP'),
              createdAt: _sec(_t1),
            ),
          );
      final v17TableNames =
          oldV17.allTables.map((t) => t.actualTableName).toList();
      final beforeV17 = await _dumpRawTables(oldV17, v17TableNames);
      await oldV17.close();

      final migratedDb = AppDatabase(schema17.newConnection());
      await verifier.migrateAndValidate(
        migratedDb,
        20,
        options: const ValidationOptions(validateDropped: true),
      );
      await migratedDb.close();

      final db = AppDatabase(schema17.newConnection());
      addTearDown(db.close);
      expect(db.schemaVersion, 25);
      expect(db.allTables.length, 48);

      final afterV19 = await _dumpRawTables(db, v17TableNames);
      for (final tableName in v17TableNames) {
        if (tableName == 'local_expenses') {
          final copy =
              Map<String, Object?>.from(afterV19['local_expenses']!.single);
          expect(copy.remove('account_ref'), isNull);
          expect(copy, equals(beforeV17['local_expenses']!.single));
        } else {
          expect(afterV19[tableName], equals(beforeV17[tableName]));
        }
      }
      expect(await db.getAccounts('home_cove_1'), isEmpty);
      expect(await db.getStatementChecksForHome('home_cove_1'), isEmpty);
      expect(await db.getSavingKinds('home_cove_1'), isEmpty);
      expect(await db.getSavingGoals('home_cove_1'), isEmpty);
      expect(await db.getSavingPlansForHome('home_cove_1'), isEmpty);
      expect(await db.getSavingEntries('home_cove_1'), isEmpty);
      expect(await db.getSavingValues('home_cove_1'), isEmpty);

      final all34Names = db.allTables.map((t) => t.actualTableName).toList();
      final snapshotAfterFirst = await _dumpRawTables(db, all34Names);
      final reopened = AppDatabase(schema17.newConnection());
      addTearDown(reopened.close);
      expect(await _dumpRawTables(reopened, all34Names), equals(snapshotAfterFirst));
    });

    test(
        'v18 backup restores cleanly onto v19; v19 backup with all 5 savings tables round-trips on v19 and is refused cleanly on a v18 build leaving v18 SQLite tables and HomeKeyStore untouched',
        () async {
      final fastKdf = BackupKdfParams(
        salt: BackupCrypto.randomBytes(BackupKdfParams.saltLength),
        memoryKiB: 64,
        iterations: 1,
        parallelism: 1,
      );
      const passphrase = 'savings goals and holdings safe';

      // 1. Seed a real v18 database and export a v18 backup.
      final schema18 = await verifier.schemaAt(18);
      final v18Seed = v18.DatabaseAtV18(schema18.newConnection());
      await v18Seed.into(v18Seed.localHomes).insert(
            v18.LocalHomesCompanion.insert(
              id: 'home_cove_1',
              name: 'Our Cove',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
            ),
          );
      await v18Seed.into(v18Seed.localAccounts).insert(
            v18.LocalAccountsCompanion.insert(
              id: 'bank_7781',
              homeId: 'home_cove_1',
              kind: 'bank',
              nickname: 'Bank',
              last4: '7781',
              ownerUserId: 'user_saba',
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
              updatedAt: _sec(_t2),
            ),
          );
      await v18Seed.into(v18Seed.localSubscriptions).insert(
            v18.LocalSubscriptionsCompanion.insert(
              id: 'sav_1',
              homeId: 'home_cove_1',
              name: 'Nifty 50 SIP',
              amount: 10000.0,
              nextBillingDate: _sec(DateTime(2026, 11, 5)),
              category: const Value('SIP'),
              createdAt: _sec(_t1),
              accountRef: const Value('bank_7781'),
            ),
          );
      await v18Seed.close();

      final v18KeyStore = HomeKeyStore();
      final homeKey = BackupCrypto.randomBytes(32);
      await v18KeyStore.saveKey('home_cove_1', homeKey);

      final v18AppDb = _AppDatabaseAtV18(schema18.newConnection());
      final v18Payload = await BackupSnapshotService(
        db: v18AppDb,
        keyStore: v18KeyStore,
      ).export();
      expect(v18Payload['schemaVersion'], 18);
      for (final table in <String>[
        'local_saving_kinds',
        'local_saving_goals',
        'local_saving_plans',
        'local_saving_entries',
        'local_saving_values',
      ]) {
        expect((v18Payload['tables'] as Map).containsKey(table), isFalse);
      }

      // 2. Restore v18 backup onto v19 -> succeeds with empty savings tables.
      final v19FromV18 = AppDatabase(NativeDatabase.memory());
      addTearDown(v19FromV18.close);
      await BackupSnapshotService(
        db: v19FromV18,
        keyStore: HomeKeyStore(),
      ).restore(v18Payload);
      expect(await v19FromV18.getAccounts('home_cove_1'), hasLength(1));
      expect(await v19FromV18.getSavingKinds('home_cove_1'), isEmpty);
      expect(await v19FromV18.getSavingGoals('home_cove_1'), isEmpty);
      expect(await v19FromV18.getSavingPlansForHome('home_cove_1'), isEmpty);
      expect(await v19FromV18.getSavingEntries('home_cove_1'), isEmpty);
      expect(await v19FromV18.getSavingValues('home_cove_1'), isEmpty);

      // 3. Populate all 5 new v19 tables, seal encrypted .covebackup, and
      //    verify v19 -> v19 restore preserves every column & row.
      await v19FromV18.into(v19FromV18.localSavingKinds).insert(
            LocalSavingKindsCompanion.insert(
              id: 'kind_reit',
              homeId: 'home_cove_1',
              key: 'custom_reit',
              name: 'REITs',
              ratePct: const Value(null),
              createdAt: _t1,
              createdBy: 'user_saba',
            ),
          );
      await v19FromV18.into(v19FromV18.localSavingGoals).insert(
            LocalSavingGoalsCompanion.insert(
              id: 'goal_goa',
              homeId: 'home_cove_1',
              name: 'Goa trip',
              targetAmount: 40000.0,
              targetMonth: const Value('2026-12'),
              putInBy: const Value('both'),
              isEmergencyFund: const Value(false),
              startedOn: '2026-06-01',
              note: const Value('Monsoon break'),
              createdAt: _t1,
              createdBy: 'user_saba',
              updatedAt: _t2,
            ),
          );
      await v19FromV18.into(v19FromV18.localSavingPlans).insert(
            LocalSavingPlansCompanion.insert(
              subscriptionId: 'sav_1',
              kindKey: 'mutual_funds',
              heldWith: const Value('Zerodha Coin'),
              goalRef: const Value('goal_goa'),
              howItGoesIn: const Value('auto'),
              startsOn: '2026-01-05',
              fundName: const Value('UTI Nifty 50 Index'),
              folio: const Value('4829'),
              whoPutsIn: const Value('you'),
            ),
          );
      await v19FromV18.into(v19FromV18.localSavingEntries).insert(
            LocalSavingEntriesCompanion.insert(
              id: 'entry_oct_sip',
              homeId: 'home_cove_1',
              kindKey: 'mutual_funds',
              heldWith: const Value('Zerodha Coin'),
              amount: 10000.0,
              onDate: '2026-10-05',
              source: 'sip',
              subscriptionRef: const Value('sav_1'),
              dueOn: const Value('2026-10-05'),
              accountRef: const Value('bank_7781'),
              goalRef: const Value('goal_goa'),
              putInBy: const Value('you'),
              note: const Value('October SIP'),
              createdAt: _t2,
              createdBy: 'user_saba',
            ),
          );
      await v19FromV18.into(v19FromV18.localSavingValues).insert(
            LocalSavingValuesCompanion.insert(
              id: 'val_oct_mf',
              homeId: 'home_cove_1',
              kindKey: 'mutual_funds',
              worth: 196200.0,
              asOn: '2026-10-01',
              createdAt: _t2,
              createdBy: 'user_saba',
            ),
          );

      final v19Payload = await BackupSnapshotService(
        db: v19FromV18,
        keyStore: v18KeyStore,
      ).export();
      expect(v19Payload['schemaVersion'], 25);
      for (final table in <String>[
        'local_saving_kinds',
        'local_saving_goals',
        'local_saving_plans',
        'local_saving_entries',
        'local_saving_values',
      ]) {
        expect((v19Payload['tables'] as Map)[table], hasLength(1));
      }

      final kek = await BackupCrypto.deriveKey(passphrase, fastKdf);
      final sealedV19 = BackupCrypto.seal(
        payload: v19Payload,
        kek: kek,
        kdf: fastKdf,
        schemaVersion: 25,
        appVersion: '3.0.0-alpha.5+7',
        createdAt: _t3,
      );
      final openedV19 = await BackupCrypto.open(
        envelopeBytes: sealedV19,
        passphrase: passphrase,
      );
      expect(openedV19.envelope.schemaVersion, 25);

      final freshV19 = AppDatabase(NativeDatabase.memory());
      addTearDown(freshV19.close);
      final freshV19Keys = HomeKeyStore();
      await BackupSnapshotService(
        db: freshV19,
        keyStore: freshV19Keys,
      ).restore(openedV19.payload);

      expect(await freshV19.getSavingKinds('home_cove_1'), hasLength(1));
      expect((await freshV19.getSavingGoalById('goal_goa'))?.name, 'Goa trip');
      expect(
        (await freshV19.getSavingPlanBySubscriptionId('sav_1'))?.folio,
        '4829',
      );
      expect(
        (await freshV19.getSavingEntryById('entry_oct_sip'))?.amount,
        10000.0,
      );
      expect((await freshV19.getSavingValues('home_cove_1')).single.worth, 196200.0);
      expect(await freshV19Keys.getKey('home_cove_1'), equals(homeKey));

      // 4. Attempting to restore a v19 backup onto a v18 build throws
      //    BackupFormatException BEFORE opening any SQLite transaction or
      //    modifying HomeKeyStore!
      final v18PreservedKeys = HomeKeyStore();
      final preservedV18Key = BackupCrypto.randomBytes(32);
      await v18PreservedKeys.saveKey('home_cove_1', preservedV18Key);

      await expectLater(
        () => BackupSnapshotService(
          db: v18AppDb,
          keyStore: v18PreservedKeys,
        ).restore(openedV19.payload),
        throwsA(
          isA<BackupFormatException>().having(
            (e) => e.message,
            'message',
            'This backup was made by a newer version of Cove. Update the app to restore it.',
          ),
        ),
      );

      final v18AccountsStillIntact = await v18AppDb
          .customSelect('SELECT COUNT(*) AS c FROM local_accounts;')
          .getSingle();
      final v18SubsStillIntact = await v18AppDb
          .customSelect('SELECT COUNT(*) AS c FROM local_subscriptions;')
          .getSingle();
      expect(v18AccountsStillIntact.read<int>('c'), 1);
      expect(v18SubsStillIntact.read<int>('c'), 1);
      expect(
        await v18PreservedKeys.getKey('home_cove_1'),
        equals(preservedV18Key),
      );
      await v18AppDb.close();
    });
  });

  group(
      'V3.6j Phase 6 data safety on a realistic household (420 spends, 22 bills, 19 loans, 3 SIPs, incomes, accounts; v18 -> v19; v15..v18 backups on v19; v19 backup on a v18 build)',
      () {
    const homeId = 'home_cove_1';
    final accountsToday = V3AccountFixtures.today();
    const savingsNames = <String>{
      'Emergency SIP',
      'Nifty 50 Mutual Fund',
      'Gold SIP',
    };

    /// Seeds a realistic v18 household through the generated v18 schema:
    /// 420 spends (every third linked to an account), 12 budget months, every
    /// fixture commitment (22 bills and subscriptions, 19 loans, the three
    /// savings commitments), their payments, incomes with amounts and
    /// receipts, 8 accounts, statement checks, and 3 pay allocations. Every
    /// `goal_ref` is NULL, as on a real v18 phone.
    Future<void> seedRealisticV18(v18.DatabaseAtV18 db) async {
      await db.into(db.localHomes).insert(
            v18.LocalHomesCompanion.insert(
              id: homeId,
              name: 'Bandra Sanctuary',
              currency: const Value('INR'),
              monthlyBudget: const Value(50000.0),
              createdAt: _sec(_t1),
              createdBy: 'user_saba',
            ),
          );
      final accountIds = accountsToday.accounts.map((a) => a.id).toList();
      await db.batch((b) {
        for (final a in accountsToday.accounts) {
          b.insert(
            db.localAccounts,
            v18.LocalAccountsCompanion.insert(
              id: a.id,
              homeId: homeId,
              kind: a.kind,
              nickname: a.nickname,
              last4: a.last4,
              ownerUserId: a.ownerUserId,
              statementDay: Value(a.statementDay),
              dueDay: Value(a.dueDay),
              topUpDay: Value(a.topUpDay),
              createdAt: _sec(_t1),
              createdBy: a.createdBy,
              updatedAt: _sec(_t2),
            ),
          );
        }
        for (final c in accountsToday.statementChecks) {
          b.insert(
            db.localStatementChecks,
            v18.LocalStatementChecksCompanion.insert(
              id: c.id,
              accountId: c.accountId,
              statementOn: c.statementOn,
              cycleFrom: c.cycleFrom,
              cycleTo: c.cycleTo,
              coveTotal: c.coveTotal,
              spendCount: c.spendCount,
              emiCount: c.emiCount,
              result: c.result,
              checkedAt: _sec(_t2),
              checkedBy: c.checkedBy,
            ),
          );
        }
        for (var i = 0; i < 420; i++) {
          final day =
              DateTime.utc(2025, 11 + (i % 12), 1 + (i % 27), 9 + (i % 10));
          b.insert(
            db.localExpenses,
            v18.LocalExpensesCompanion.insert(
              id: 'exp_r18_$i',
              homeId: homeId,
              title: i % 10 == 0 ? 'Toit $i' : 'Spend $i',
              amount: 180.0 + (i % 23) * 97.5,
              currency: const Value('INR'),
              paidBy: i.isEven ? 'user_saba' : 'user_ancy',
              splitRatio: Value(i % 7 == 0 ? -1.0 : 0.5),
              expenseDate: _sec(day),
              category: Value(
                <String>['Groceries', 'Eating out', 'Fuel', 'Home', 'Pets'][i % 5],
              ),
              paymentMethod: Value(
                <String>['upi', 'card', 'cash', 'bank_transfer'][i % 4],
              ),
              createdAt: _sec(day),
              accountRef:
                  Value(i % 3 == 0 ? accountIds[i % accountIds.length] : null),
            ),
          );
        }
        for (var m = 0; m < 12; m++) {
          final dt = DateTime.utc(2025, 11 + m, 1);
          b.insert(
            db.localBudgetMonths,
            v18.LocalBudgetMonthsCompanion.insert(
              homeId: homeId,
              month: '${dt.year}-${dt.month.toString().padLeft(2, '0')}',
              total: const Value(50000.0),
              categoryJson:
                  const Value('{"eatingOut":4000.0,"groceries":12000.0}'),
              updatedAt: _sec(_t2),
              updatedBy: 'user_saba',
            ),
          );
        }
        for (final s in accountsToday.subscriptions) {
          b.insert(
            db.localSubscriptions,
            v18.LocalSubscriptionsCompanion.insert(
              id: s.id,
              homeId: homeId,
              name: s.name,
              amount: s.amount,
              currency: const Value('INR'),
              billingCycle: Value(s.billingCycle),
              nextBillingDate: _sec(s.nextBillingDate),
              category: Value(s.category),
              isActive: Value(s.isActive ? 1 : 0),
              isPrivate: Value(s.isPrivate ? 1 : 0),
              createdBy: Value(s.createdBy),
              createdAt: _sec(_t1),
              endDate: Value(s.endDate == null ? null : _sec(s.endDate!)),
              paidBy: Value(s.paidBy),
              financedThrough: Value(s.financedThrough),
              totalInstallments: Value(s.totalInstallments),
              paidInstallments: Value(s.paidInstallments),
              kind: Value(s.kind),
              loanType: Value(s.loanType),
              lender: Value(s.lender),
              dueDay: Value(s.dueDay),
              markedHow: Value(s.markedHow),
              whoPays: Value(s.whoPays),
              remindDaysBefore: Value(s.remindDaysBefore),
              firstEmiMonth: Value(s.firstEmiMonth),
              loanAccountLast4: Value(s.loanAccountLast4),
              accountRef: Value(s.accountRef),
            ),
          );
        }
        for (final p in accountsToday.payments) {
          b.insert(
            db.localCommitmentPayments,
            v18.LocalCommitmentPaymentsCompanion.insert(
              id: p.id,
              subscriptionId: p.subscriptionId,
              dueOn: p.dueOn,
              state: p.state,
              paidOn: Value(p.paidOn),
              amount: Value(p.amount),
              source: p.source,
              markedBy: Value(p.markedBy),
              markedAt: _sec(p.markedAt),
            ),
          );
        }
        for (final inc in accountsToday.incomes) {
          b.insert(
            db.localIncomes,
            v18.LocalIncomesCompanion.insert(
              id: inc.id,
              homeId: homeId,
              name: inc.name,
              kind: inc.kind,
              category: inc.category,
              source: Value(inc.source),
              whoUserId: inc.whoUserId,
              dayOfMonth: Value(inc.dayOfMonth),
              markedHow: Value(inc.markedHow),
              startsOn: Value(inc.startsOn),
              stoppedOn: Value(inc.stoppedOn),
              receivedOn: Value(inc.receivedOn),
              visibility: Value(inc.visibility),
              goalRef: const Value(null),
              accountRef: Value(inc.accountRef),
              createdAt: _sec(_t1),
              createdBy: inc.createdBy,
              updatedAt: _sec(_t2),
              updatedBy: inc.updatedBy,
            ),
          );
        }
        for (final amt in accountsToday.incomeAmounts) {
          b.insert(
            db.localIncomeAmounts,
            v18.LocalIncomeAmountsCompanion.insert(
              incomeId: amt.incomeId,
              effectiveFrom: amt.effectiveFrom,
              amount: amt.amount,
              updatedAt: Value(_sec(_t2)),
              updatedBy: Value(amt.updatedBy),
            ),
          );
        }
        for (final rec in accountsToday.incomeReceipts) {
          b.insert(
            db.localIncomeReceipts,
            v18.LocalIncomeReceiptsCompanion.insert(
              incomeId: rec.incomeId,
              month: rec.month,
              state: rec.state,
              landedOn: Value(rec.landedOn),
              amount: Value(rec.amount),
              markedBy: Value(rec.markedBy),
              updatedAt: Value(_sec(_t2)),
            ),
          );
        }
        for (var i = 0; i < 3; i++) {
          b.insert(
            db.localPayAllocations,
            v18.LocalPayAllocationsCompanion.insert(
              id: 'alloc_r18_$i',
              homeId: homeId,
              month: '2026-1${i % 3}',
              goalRef: const Value(null),
              label: <String>['Loans', 'Bills', 'Spend budget'][i],
              amountPerMonth: 10000.0 * (i + 1),
              createdAt: _sec(_t2),
              createdBy: 'user_saba',
            ),
          );
        }
      });
    }

    /// Seeds the realistic household on v15, v16 or v17 with raw SQL that
    /// only touches columns every one of those schemas has.
    Future<void> seedRealisticOlder(GeneratedDatabase db) async {
      await db.customStatement(
        'INSERT INTO local_homes (id, name, currency, monthly_budget, created_at, created_by) '
        "VALUES ('$homeId', 'Bandra Sanctuary', 'INR', 50000.0, ${_sec(_t1)}, 'user_saba')",
      );
      await db.batch((b) {
        for (var i = 0; i < 420; i++) {
          final day =
              DateTime.utc(2025, 11 + (i % 12), 1 + (i % 27), 9 + (i % 10));
          b.customStatement(
            'INSERT INTO local_expenses (id, home_id, title, amount, currency, paid_by, split_ratio, expense_date, category, payment_method, is_transfer, created_at) '
            'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            <Object?>[
              'exp_old_$i',
              homeId,
              'Spend $i',
              180.0 + (i % 23) * 97.5,
              'INR',
              i.isEven ? 'user_saba' : 'user_ancy',
              0.5,
              _sec(day),
              'Groceries',
              'upi',
              0,
              _sec(day),
            ],
          );
        }
        for (final s in accountsToday.subscriptions) {
          b.customStatement(
            'INSERT INTO local_subscriptions (id, home_id, name, amount, currency, billing_cycle, next_billing_date, category, is_active, is_private, created_by, created_at, paid_by, financed_through, total_installments, paid_installments) '
            'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            <Object?>[
              s.id,
              homeId,
              s.name,
              s.amount,
              'INR',
              s.billingCycle,
              _sec(s.nextBillingDate),
              s.category,
              1,
              0,
              s.createdBy,
              _sec(_t1),
              s.paidBy,
              s.financedThrough,
              s.totalInstallments,
              s.paidInstallments,
            ],
          );
        }
        for (final inc in accountsToday.incomes) {
          b.customStatement(
            'INSERT INTO local_incomes (id, home_id, name, kind, category, source, who_user_id, day_of_month, marked_how, starts_on, stopped_on, received_on, visibility, goal_ref, created_at, created_by, updated_at, updated_by) '
            'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL, ?, ?, ?, ?)',
            <Object?>[
              inc.id,
              homeId,
              inc.name,
              inc.kind,
              inc.category,
              inc.source,
              inc.whoUserId,
              inc.dayOfMonth,
              inc.markedHow,
              inc.startsOn,
              inc.stoppedOn,
              inc.receivedOn,
              inc.visibility,
              _sec(_t1),
              inc.createdBy,
              _sec(_t2),
              inc.updatedBy,
            ],
          );
        }
      });
    }

    Future<void> expectNoSavingDetailGained(AppDatabase db, String label) async {
      expect(await db.getSavingKinds(homeId), isEmpty, reason: label);
      expect(await db.getSavingGoals(homeId), isEmpty, reason: label);
      expect(await db.getSavingPlansForHome(homeId), isEmpty, reason: label);
      expect(await db.getSavingEntries(homeId), isEmpty, reason: label);
      expect(await db.getSavingValues(homeId), isEmpty, reason: label);
      final subs = await db.select(db.localSubscriptions).get();
      final sips = subs.where(isSavingsCommitment).toList();
      expect(sips.map((s) => s.name).toSet(), savingsNames, reason: label);
      // The reading rule: each old SIP reads as "SIP, kind not set", with no
      // kind and no goal of its own.
      final resolved = resolveAllSavingSips(
        subscriptions: subs,
        plans: await db.getSavingPlansForHome(homeId),
        homeCreatorId: 'user_saba',
      );
      expect(resolved, hasLength(3), reason: label);
      for (final sip in resolved) {
        expect(sip.plan, isNull, reason: label);
        expect(sip.kindKey, isNull, reason: label);
        expect(sip.goalRef, isNull, reason: label);
      }
      final incs = await db.select(db.localIncomes).get();
      expect(incs.every((i) => i.goalRef == null), isTrue, reason: label);
      final allocs = await db.select(db.localPayAllocations).get();
      expect(allocs.every((a) => a.goalRef == null), isTrue, reason: label);
    }

    test(
        'realistic v18 -> v19 migration: every row of every v18 table survives byte for byte, the five savings tables start empty, no old SIP gains a kind, goal or plan, no goalRef is filled in, Bills and Loans read the same, and reopening changes nothing',
        () async {
      final schema18 = await verifier.schemaAt(18);
      final oldV18 = v18.DatabaseAtV18(schema18.newConnection());
      await seedRealisticV18(oldV18);
      final v18TableNames =
          oldV18.allTables.map((t) => t.actualTableName).toList();
      final before = await _dumpRawTables(oldV18, v18TableNames);
      expect(before['local_expenses'], hasLength(420));
      expect(
        before['local_subscriptions'],
        hasLength(accountsToday.subscriptions.length),
      );
      expect(before['local_accounts'], isNotEmpty);
      await oldV18.close();

      final migrating = AppDatabase(schema18.newConnection());
      await verifier.migrateAndValidate(
        migrating,
        20,
        options: const ValidationOptions(validateDropped: true),
      );
      await migrating.close();

      final db = AppDatabase(schema18.newConnection());
      addTearDown(db.close);
      expect(db.schemaVersion, 25);
      expect(db.allTables.length, 48);

      final after = await _dumpRawTables(db, v18TableNames);
      for (final t in v18TableNames) {
        expect(after[t], equals(before[t]), reason: 'v18 table $t changed');
      }

      final subs = await db.select(db.localSubscriptions).get();
      final kinds = subs
          .map((s) => resolveEffectiveCommitmentKind(s, homeCreatorId: 'user_saba'))
          .toList();
      expect(kinds.where((k) => k == CommitmentKind.loan), hasLength(19));
      expect(
        kinds.where(
          (k) => k == CommitmentKind.bill || k == CommitmentKind.subscription,
        ),
        hasLength(22),
      );
      expect(kinds.where((k) => k == null), hasLength(3));
      await expectNoSavingDetailGained(db, 'v18 -> v19');

      // Bills and loans read exactly what they read on v18.
      final payments = await db.getCommitmentPaymentsForHome(homeId);
      final now = DateTime(2026, 10, 21, 18, 30);
      final bills = computeBillsOverview(
        subscriptions: subs,
        payments: payments,
        month: '2026-10',
        now: now,
        homeCreatorId: 'user_saba',
      );
      expect(bills.billsPerMonth, closeTo(145907, 0.01));
      final loans = computeLoansOverview(
        subscriptions: subs,
        payments: payments,
        now: now,
        regularPay: 510000,
        viewerLabel: 'You',
        partnerLabel: 'Ancy',
        homeCreatorId: 'user_saba',
      );
      expect(loans.activeLoanCount, 19);

      final all = db.allTables.map((t) => t.actualTableName).toList();
      final snapshot = await _dumpRawTables(db, all);
      final reopened = AppDatabase(schema18.newConnection());
      addTearDown(reopened.close);
      expect(await _dumpRawTables(reopened, all), equals(snapshot));
    });

    test(
        'encrypted v15, v16, v17 and v18 realistic backups restore on v19 with every spend, bill, loan, SIP and income, and no SIP gains a kind or goal',
        () async {
      final fastKdf = BackupKdfParams(
        salt: BackupCrypto.randomBytes(BackupKdfParams.saltLength),
        memoryKiB: 64,
        iterations: 1,
        parallelism: 1,
      );
      const passphrase = 'alpha six realistic backup';

      Future<Map<String, dynamic>> sealAndOpen(
        AppDatabase exporting,
        int schema,
        String appVersion,
      ) async {
        final keys = HomeKeyStore();
        await keys.saveKey(homeId, BackupCrypto.randomBytes(32));
        final payload =
            await BackupSnapshotService(db: exporting, keyStore: keys).export();
        expect(payload['schemaVersion'], schema);
        final kek = await BackupCrypto.deriveKey(passphrase, fastKdf);
        final sealed = BackupCrypto.seal(
          payload: payload,
          kek: kek,
          kdf: fastKdf,
          schemaVersion: schema,
          appVersion: appVersion,
          createdAt: _t2,
        );
        final opened = await BackupCrypto.open(
          envelopeBytes: sealed,
          passphrase: passphrase,
        );
        expect(opened.envelope.schemaVersion, schema);
        return opened.payload;
      }

      Future<void> restoreOnV19(Map<String, dynamic> payload, String label) async {
        final target = AppDatabase(NativeDatabase.memory());
        addTearDown(target.close);
        await BackupSnapshotService(db: target, keyStore: HomeKeyStore())
            .restore(payload);
        expect(target.schemaVersion, 25, reason: label);
        expect(
          await target.select(target.localExpenses).get(),
          hasLength(420),
          reason: label,
        );
        expect(
          await target.select(target.localSubscriptions).get(),
          hasLength(accountsToday.subscriptions.length),
          reason: label,
        );
        expect(
          await target.select(target.localIncomes).get(),
          hasLength(accountsToday.incomes.length),
          reason: label,
        );
        await expectNoSavingDetailGained(target, label);
      }

      final cases = <(int, String, AppDatabase Function(QueryExecutor))>[
        (15, '3.0.0-alpha.2+4', _AppDatabaseAtV15.new),
        (16, '3.0.0-alpha.3+5', _AppDatabaseAtV16.new),
        (17, '3.0.0-alpha.4+6', _AppDatabaseAtV17.new),
      ];
      for (final (schema, appVersion, open) in cases) {
        final initial = await verifier.schemaAt(schema);
        final seedDb = switch (schema) {
          15 => v15.DatabaseAtV15(initial.newConnection()) as GeneratedDatabase,
          16 => v16.DatabaseAtV16(initial.newConnection()),
          _ => v17.DatabaseAtV17(initial.newConnection()),
        };
        await seedRealisticOlder(seedDb);
        await seedDb.close();
        final exporting = open(initial.newConnection());
        final payload = await sealAndOpen(exporting, schema, appVersion);
        await exporting.close();
        await restoreOnV19(payload, 'v$schema -> v19');
      }

      final schema18 = await verifier.schemaAt(18);
      final seed18 = v18.DatabaseAtV18(schema18.newConnection());
      await seedRealisticV18(seed18);
      await seed18.close();
      final exporting18 = _AppDatabaseAtV18(schema18.newConnection());
      final payload18 =
          await sealAndOpen(exporting18, 18, '3.0.0-alpha.5+7');
      await exporting18.close();
      await restoreOnV19(payload18, 'v18 -> v19');
    });

    test(
        'a realistic v19 backup (goals, SIP plans, entries, values) on a v18 build is refused before anything is touched, with "This backup was made by a newer version of Cove. Update the app to restore it."',
        () async {
      final schema18 = await verifier.schemaAt(18);
      final seed18 = v18.DatabaseAtV18(schema18.newConnection());
      await seedRealisticV18(seed18);
      await seed18.close();
      final v18Build = _AppDatabaseAtV18(schema18.newConnection());
      final v18Tables = v18Build.allTables.map((t) => t.actualTableName).toList();
      final v18Before = await _dumpRawTables(v18Build, v18Tables);

      // The same household after the v19 upgrade, with Phase 6 records added.
      final v19Db = AppDatabase(NativeDatabase.memory());
      addTearDown(v19Db.close);
      final v18Payload = await BackupSnapshotService(
        db: v18Build,
        keyStore: HomeKeyStore(),
      ).export();
      await BackupSnapshotService(db: v19Db, keyStore: HomeKeyStore())
          .restore(v18Payload);
      await v19Db.into(v19Db.localSavingGoals).insert(
            LocalSavingGoalsCompanion.insert(
              id: 'g1',
              homeId: homeId,
              name: 'Emergency fund',
              targetAmount: 300000.0,
              isEmergencyFund: const Value(true),
              startedOn: '2025-11-01',
              createdAt: _t1,
              createdBy: 'user_saba',
              updatedAt: _t2,
            ),
          );
      await v19Db.into(v19Db.localSavingPlans).insert(
            LocalSavingPlansCompanion.insert(
              subscriptionId: 'sav_1',
              kindKey: 'mutual_funds',
              goalRef: const Value('g1'),
              startsOn: '2025-12-25',
              folio: const Value('4829'),
            ),
          );
      await v19Db.into(v19Db.localSavingEntries).insert(
            LocalSavingEntriesCompanion.insert(
              id: 'e_oct',
              homeId: homeId,
              kindKey: 'mutual_funds',
              amount: 15000.0,
              onDate: '2026-09-25',
              source: 'sip',
              subscriptionRef: const Value('sav_1'),
              dueOn: const Value('2026-09-25'),
              goalRef: const Value('g1'),
              createdAt: _t2,
              createdBy: 'user_saba',
            ),
          );
      await v19Db.into(v19Db.localSavingValues).insert(
            LocalSavingValuesCompanion.insert(
              id: 'v_oct',
              homeId: homeId,
              kindKey: 'mutual_funds',
              worth: 242500.0,
              asOn: '2026-10-01',
              createdAt: _t2,
              createdBy: 'user_saba',
            ),
          );
      final keys19 = HomeKeyStore();
      await keys19.saveKey(homeId, BackupCrypto.randomBytes(32));
      final v19Payload =
          await BackupSnapshotService(db: v19Db, keyStore: keys19).export();
      expect(v19Payload['schemaVersion'], 25);

      final v18Keys = HomeKeyStore();
      final v18Key = BackupCrypto.randomBytes(32);
      await v18Keys.saveKey(homeId, v18Key);
      await expectLater(
        () => BackupSnapshotService(db: v18Build, keyStore: v18Keys)
            .restore(v19Payload),
        throwsA(
          isA<BackupFormatException>().having(
            (e) => e.message,
            'message',
            'This backup was made by a newer version of Cove. Update the app to restore it.',
          ),
        ),
      );
      expect(await _dumpRawTables(v18Build, v18Tables), equals(v18Before));
      expect(await v18Keys.getKey(homeId), equals(v18Key));
      await v18Build.close();
    });
  });
}
