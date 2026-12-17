import 'dart:convert';
import 'package:clock/clock.dart';
import 'package:drift/drift.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../features/expenses/monthly_budget_controller.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../features/profile/user_profile_controller.dart';
import '../../v3/accounts/account_data.dart';
import '../../v3/accounts/account_maths.dart';
import '../../v3/commitments/commitment_backfill.dart';
import '../../v3/commitments/commitment_data.dart';
import '../../v3/income/income_data.dart';
import '../../v3/reports/report_data.dart';
import '../../v3/savings/saving_data.dart';
import '../../v3/savings/saving_models.dart';
import '../../v3/spends/budget_months.dart';
import '../../v3/time/time_data.dart';
import '../../v3/time/time_projection.dart';
import '../../v3/more/more_data.dart';
import '../../v3/more/more_files.dart';
import '../../v3/more/more_projection.dart';
import '../../v3/home/home_photo_store.dart';
import '../../v3/more/profile/birthday.dart'
    show
        PartnerBirthdayNotifier,
        PartnerBirthdayStore,
        decodeBirthday,
        kBirthdayPayloadKey;
import '../local_state_store.dart';
import '../delete_ask.dart';
import '../share_gate.dart';
import 'app_database.dart';

class LocalStateStoreImpl implements LocalStateStore {
  final AppDatabase db;
  final FlutterSecureStorage storage;

  /// Where a received Home photo goes (`V3.10d`). Null: the events are
  /// recorded and ignored, as on a v21 phone.
  final HomePhotoStore? homePhotoStore;

  /// Where an ask to delete everything is kept (`V3.20i`).
  final DeleteAskStore? deleteAskStore;

  /// Where paper files and mood attachments live (`V3.18c`): a `file_removed`
  /// deletes the bytes here after the commit. Null (tests, web): only the
  /// rows change.
  final MoreFilesRoot? moreFilesRoot;

  /// Called after a `file_stored` or `file_received` is applied, so the file
  /// sync engine runs (`V3.18d`). Set by `fileSyncServiceProvider`.
  void Function()? onFileEvent;

  LocalStateStoreImpl(
    this.db, {
    this.storage = const FlutterSecureStorage(),
    this.homePhotoStore,
    this.moreFilesRoot,
    this.deleteAskStore,
  });

  @override
  Future<void> initialize() async {
    // Purge legacy profile events from activity log
    try {
      await db.clearProfileActivityEvents();
    } catch (_) {}
    // Purge any orphaned or deleted list items
    try {
      await db.purgeOrphanedAndArchivedListItems();
    } catch (_) {}
  }

  @override
  Future<void> applyEvent({
    String? eventId,
    required String homeId,
    required String eventType,
    required Map<String, dynamic> payload,
    required DateTime timestamp,
    required String authorId,
  }) async {
    final postCommit = await db.transaction(
      () => applyEventInTransaction(
        eventId: eventId,
        homeId: homeId,
        eventType: eventType,
        payload: payload,
        timestamp: timestamp,
        authorId: authorId,
      ),
    );
    if (postCommit != null) {
      await postCommit();
    }
  }

  /// Applies the SQLite record projection inside the caller's open transaction
  /// and returns an optional [postCommit] callback for non-database side
  /// effects (e.g. [FlutterSecureStorage] or profile/budget notifier caches)
  /// so secure-storage I/O never holds a SQLite write transaction open.
  Future<Future<void> Function()?> applyEventInTransaction({
    String? eventId,
    required String homeId,
    required String eventType,
    required Map<String, dynamic> payload,
    required DateTime timestamp,
    required String authorId,
  }) async {
    Future<void> Function()? postCommit;
    {
      // 1. Idempotently record event in applied events ledger
      if (eventId != null && eventId.isNotEmpty) {
        await db.recordAppliedEvent(eventId);
      }

      // Record in local activity log (excluding silent profile/avatar/settings updates)
      const silentActivityEvents = {
        'member_profile_updated',
        'profile_updated',
        'user_profile_updated',
        'avatar_updated',
        'avatar_changed',
        'name_updated',
        'display_name_updated',
        'home_currency_updated',
        'home_updated',
        'preferences_updated',
        'settings_updated',
        'pet_created',
        'pet_renamed',
        'pet_archived',
        'pet_tag_added',
        'pet_tag_removed',
        'budget_month_updated',
        'budget_month_deleted',
        'income_created',
        'income_updated',
        'income_deleted',
        'income_amount_deleted',
        'income_receipt_updated',
        'income_receipt_deleted',
        'money_date_mark_updated',
        'money_date_mark_deleted',
        'pay_allocation_created',
        'pay_allocation_updated',
        'pay_allocation_deleted',
        'commitment_payment_updated',
        'commitment_payment_deleted',
        'account_added',
        'account_updated',
        'account_stopped',
        'account_deleted',
        'statement_checked',
        'statement_check_deleted',
        'saving_kind_upserted',
        'saving_kind_archived',
        'saving_goal_added',
        'saving_goal_updated',
        'saving_goal_closed',
        'saving_goal_deleted',
        'saving_goal_reached',
        'saving_plan_upserted',
        'saving_plan_deleted',
        'saving_entry_upserted',
        'saving_entry_deleted',
        'saving_values_updated',
        'saving_value_deleted',
        'saving_bring_in_recorded',
        ...TimeEventTypes.all,
        // Mood and papers never enter the activity log (`V3.8a`).
        ...MoreEventTypes.all,
        // Nor do the Home photos (`V3.10d`, `V3.11d`).
        ...HomePhotoEventTypes.all,
        // Nor does a privacy switch change (`V3.20g`).
        ShareGate.settingChangedEvent,
        // Nor an ask to delete everything (`V3.20i`).
        ...DeleteAskEvents.all,
      };

      if (!silentActivityEvents.contains(eventType)) {
        final activityEventId = eventId ??
            (payload['event_id'] as String?) ??
            '${eventType}_${payload['id'] ?? ''}_${timestamp.millisecondsSinceEpoch}';

        final isPrivate = (payload['is_private'] as bool?) ??
            (payload['split_ratio'] == -1.0);

        await db.recordActivityEvent(
          LocalActivityEventsCompanion.insert(
            id: activityEventId,
            homeId: homeId,
            actorId: authorId,
            eventType: eventType,
            payloadJson: jsonEncode(payload),
            createdAt: timestamp,
            syncStatus: const Value('savedLocally'),
            isPrivate: Value(isPrivate),
          ),
        );
      }

      switch (eventType) {
        // --- HOMES ---
        case 'home_created':
        case 'home_updated':
          final id = (payload['id'] as String?) ?? homeId;
          final existing = await (db.select(db.localHomes)..where((t) => t.id.equals(id))).getSingleOrNull();
          final rawPayloadCurrency = payload['currency'] as String?;
          final currencyVal = (rawPayloadCurrency != null && rawPayloadCurrency.isNotEmpty)
              ? rawPayloadCurrency
              : (existing?.currency ?? 'USD');

          final rawPayloadBudget = (payload['monthly_budget'] as num?)?.toDouble() ??
              (payload['budget'] as num?)?.toDouble();
          final rawPayloadAnniversary = payload['anniversary_date'] as String?;
          final parsedAnniversary = rawPayloadAnniversary != null
              ? DateTime.tryParse(rawPayloadAnniversary)
              : null;

          await db.into(db.localHomes).insertOnConflictUpdate(
                LocalHomesCompanion(
                  id: Value(id),
                  name: Value((payload['name'] as String?) ?? existing?.name ?? 'Home'),
                  description: Value(payload.containsKey('description') ? payload['description'] as String? : existing?.description),
                  icon: Value(payload.containsKey('icon') ? payload['icon'] as String? : existing?.icon),
                  currency: Value(currencyVal),
                  monthlyBudget: Value(rawPayloadBudget ?? existing?.monthlyBudget),
                  anniversaryDate: Value(parsedAnniversary ?? existing?.anniversaryDate),
                  createdAt: Value(existing?.createdAt ?? timestamp),
                  createdBy: Value(existing?.createdBy ?? authorId),
                ),
              );
          await db.ensureDefaultDocFolders(id);
          break;

        case 'home_currency_updated':
          final id = (payload['id'] as String?) ?? homeId;
          final currency = (payload['currency'] as String?) ?? 'USD';
          await (db.update(db.localHomes)..where((t) => t.id.equals(id))).write(
            LocalHomesCompanion(
              currency: Value(currency),
            ),
          );
          await (db.update(db.localExpenses)..where((t) => t.homeId.equals(id))).write(
            LocalExpensesCompanion(
              currency: Value(currency),
            ),
          );
          await (db.update(db.localSubscriptions)..where((t) => t.homeId.equals(id))).write(
            LocalSubscriptionsCompanion(
              currency: Value(currency),
            ),
          );
          break;

        case 'home_anniversary_updated':
          final id = (payload['id'] as String?) ?? homeId;
          final rawDate = payload['anniversary_date'] as String?;
          final parsedDate = rawDate != null ? DateTime.tryParse(rawDate) : null;
          await (db.update(db.localHomes)..where((t) => t.id.equals(id))).write(
            LocalHomesCompanion(
              anniversaryDate: Value(parsedDate),
            ),
          );
          break;

        // --- LISTS ---
        case 'list_created':
          final listId = payload['id'] as String;
          if (await db.isTombstoned(listId)) {
            break;
          }
          await db.into(db.localLists).insertOnConflictUpdate(
                LocalListsCompanion.insert(
                  id: listId,
                  homeId: homeId,
                  name: (payload['name'] as String?) ?? 'List',
                  isArchived: const Value(false),
                  createdAt: timestamp,
                  createdBy: authorId,
                ),
              );
          await applyMoreListFieldPatch(db, eventType: eventType, payload: payload);
          break;

        case 'list_archived':
        case 'list_deleted':
          final listId = (payload['id'] ?? payload['list_id']) as String?;
          if (listId != null && listId.isNotEmpty) {
            await db.recordTombstone(listId, 'list');
            final list = await (db.select(db.localLists)..where((t) => t.id.equals(listId))).getSingleOrNull();
            if (list != null) {
              final normName = list.name.trim().toLowerCase();
              await db.recordTombstone('default_${normName}_$homeId', 'list');
              await db.recordTombstone('default_name_${normName}_$homeId', 'list');
            }
            final items = await (db.select(db.localListItems)..where((t) => t.listId.equals(listId))).get();
            for (final item in items) {
              await db.recordTombstone(item.id, 'list_item');
              await db.deletePetTagsForRecord('task', item.id);
            }
            await (db.delete(db.localListItems)..where((t) => t.listId.equals(listId))).go();
            await (db.delete(db.localLists)..where((t) => t.id.equals(listId))).go();
            postCommit = () async {
              try {
                final rawOrder = await storage
                    .read(key: 'cove_lists_tab_order_$homeId')
                    .timeout(const Duration(milliseconds: 400));
                if (rawOrder != null && rawOrder.contains(listId)) {
                  final updated = rawOrder
                      .split(',')
                      .where((id) => id.isNotEmpty && id != listId)
                      .join(',');
                  await storage
                      .write(
                        key: 'cove_lists_tab_order_$homeId',
                        value: updated,
                      )
                      .timeout(const Duration(milliseconds: 400));
                }
              } catch (_) {}
            };
          }
          break;

        case 'list_renamed':
          final listId = (payload['id'] ?? payload['list_id']) as String;
          if (await db.isTombstoned(listId)) break;
          final newName = payload['name'] as String? ?? 'List';
          await (db.update(db.localLists)..where((t) => t.id.equals(listId)))
              .write(LocalListsCompanion(name: Value(newName)));
          break;

        case 'list_updated':
          // V3.8c: archive or bring back a list without deleting its items.
          final updatedListId = payload['id'] as String?;
          final archived = payload['is_archived'];
          if (updatedListId == null || await db.isTombstoned(updatedListId)) {
            break;
          }
          if (archived is bool) {
            await (db.update(db.localLists)
                  ..where((t) => t.id.equals(updatedListId)))
                .write(LocalListsCompanion(isArchived: Value(archived)));
          }
          break;

        case 'lists_reordered':
          final orderList = (payload['order'] as List<dynamic>?)?.map((e) => e.toString()).toList();
          if (orderList != null && orderList.isNotEmpty) {
            postCommit = () async {
              try {
                await storage
                    .write(
                      key: 'cove_lists_tab_order_$homeId',
                      value: orderList.join(','),
                    )
                    .timeout(const Duration(milliseconds: 500));
              } catch (_) {}
            };
          }
          await applyMoreListFieldPatch(db, eventType: eventType, payload: payload);
          break;

        // --- LIST ITEMS ---
        case 'list_item_added':
          final itemId = (payload['id'] as String?) ?? 'item_${timestamp.millisecondsSinceEpoch}';
          final listId = (payload['list_id'] as String?) ?? 'default_list';

          if (await db.isTombstoned(itemId) || await db.isTombstoned(listId)) {
            break;
          }

          // Auto-heal: Ensure the parent list exists in localLists and is unarchived ONLY IF NOT TOMBSTONED!
          final existingParent = await (db.select(db.localLists)..where((t) => t.id.equals(listId))).getSingleOrNull();
          if (existingParent == null) {
            if (await db.isTombstoned(listId)) {
              break;
            }
            final listName = (payload['list_name'] as String?) ??
                (listId.toLowerCase().contains('grocery')
                    ? 'Grocery'
                    : (listId.toLowerCase().contains('travel')
                        ? 'Travel'
                        : (listId.toLowerCase().contains('planning')
                            ? 'Planning'
                            : 'List')));
            if (await db.isTombstoned('default_name_${listName.toLowerCase()}_$homeId')) {
              break;
            }
            await db.into(db.localLists).insertOnConflictUpdate(
              LocalListsCompanion.insert(
                id: listId,
                homeId: homeId,
                name: listName,
                isArchived: const Value(false),
                createdAt: timestamp,
                createdBy: authorId,
              ),
            );
          } else if (existingParent.isArchived) {
            await (db.update(db.localLists)..where((t) => t.id.equals(listId)))
                .write(const LocalListsCompanion(isArchived: Value(false)));
          }

          DateTime? dueDate;
          if (payload['due_date'] != null) {
            dueDate = DateTime.tryParse(payload['due_date'].toString());
          }

          final existingListItem = await (db.select(db.localListItems)
                ..where((t) => t.id.equals(itemId)))
              .getSingleOrNull();
          final hasItemOwner = payload.containsKey('owner');
          final resolvedItemOwner = hasItemOwner
              ? payload['owner'] as String?
              : existingListItem?.owner;

          await db.into(db.localListItems).insertOnConflictUpdate(
                LocalListItemsCompanion.insert(
                  id: itemId,
                  homeId: homeId,
                  listId: listId,
                  title: (payload['title'] as String?) ?? '',
                  notes: Value(payload['notes'] as String?),
                  dueDate: Value(dueDate),
                  owner: Value(resolvedItemOwner),
                  isCompleted: const Value(false),
                  createdAt: timestamp,
                  createdBy: authorId,
                ),
              );
          await applyMoreListFieldPatch(db, eventType: eventType, payload: payload);
          break;

        case 'list_item_updated':
          final itemId = payload['id'] as String;
          if (await db.isTombstoned(itemId)) break;
          final title = payload['title'] as String?;
          final notes = payload['notes'] as String?;
          DateTime? updatedDueDate;
          final hasDueDate = payload.containsKey('due_date');
          if (hasDueDate && payload['due_date'] != null) {
            updatedDueDate = DateTime.tryParse(payload['due_date'].toString());
          }
          final hasOwner = payload.containsKey('owner');
          final updatedOwner = payload['owner'] as String?;
          // V3.8c: "Move to another list". Only to a live list.
          final movedTo = payload['list_id'] as String?;
          var moveTo = const Value<String>.absent();
          if (movedTo != null &&
              movedTo.isNotEmpty &&
              !await db.isTombstoned(movedTo) &&
              await (db.select(db.localLists)
                        ..where((t) => t.id.equals(movedTo)))
                      .getSingleOrNull() !=
                  null) {
            moveTo = Value(movedTo);
          }
          await (db.update(db.localListItems)..where((t) => t.id.equals(itemId))).write(
            LocalListItemsCompanion(
              title: title != null ? Value(title) : const Value.absent(),
              notes: notes != null ? Value(notes) : const Value.absent(),
              dueDate: hasDueDate ? Value(updatedDueDate) : const Value.absent(),
              owner: hasOwner ? Value(updatedOwner) : const Value.absent(),
              listId: moveTo,
            ),
          );
          await applyMoreListFieldPatch(db, eventType: eventType, payload: payload);
          break;

        case 'list_item_toggled':
          final itemId = payload['id'] as String;
          if (await db.isTombstoned(itemId)) break;
          final isCompleted = payload['is_completed'] as bool? ?? true;
          await (db.update(db.localListItems)
                ..where((t) => t.id.equals(itemId)))
              .write(
            LocalListItemsCompanion(
              isCompleted: Value(isCompleted),
              completedAt: Value(isCompleted ? timestamp : null),
              completedBy: Value(isCompleted ? authorId : null),
            ),
          );
          break;

        case 'list_item_deleted':
          final itemId = payload['id'] as String;
          await db.recordTombstone(itemId, 'list_item');
          await db.deletePetTagsForRecord('task', itemId);
          await (db.delete(db.localListItems)
                ..where((t) => t.id.equals(itemId)))
              .go();
          break;

        case 'list_completed_cleared':
          final targetListId = payload['list_id'] as String;
          final completedItems = await (db.select(db.localListItems)
                ..where((t) => t.homeId.equals(homeId) & t.listId.equals(targetListId) & t.isCompleted.equals(true)))
              .get();
          for (final item in completedItems) {
            await db.recordTombstone(item.id, 'list_item');
            await db.deletePetTagsForRecord('task', item.id);
          }
          await db.clearCompletedListItems(homeId, targetListId);
          break;

        // --- SUBSCRIPTIONS & V3 COMMITMENTS (schema v17) ---
        case 'subscription_added':
        case 'subscription_updated':
          final subId = payload['id'] as String?;
          if (subId == null || subId.isEmpty) break;

          final rawUpdatedAt = payload['updated_at'] as String?;
          final incomingUpdatedAt = (rawUpdatedAt != null
                      ? DateTime.tryParse(rawUpdatedAt)
                      : null)
                  ?.toUtc() ??
              timestamp.toUtc();
          final incomingUpdatedBy =
              (payload['updated_by'] as String?)?.trim().isNotEmpty == true
                  ? (payload['updated_by'] as String).trim()
                  : authorId;

          final existingSubTomb = await db.getTombstone(subId);
          if (existingSubTomb != null) {
            final allowRestore = payload['restored_after_delete'] == true &&
                !isCommitmentBlockedByTombstone(
                  tombstoneDeletedAt: existingSubTomb.deletedAt,
                  incomingUpdatedAt: incomingUpdatedAt,
                );
            if (!allowRestore) break;
            await db.clearTombstone(subId);
          }

          final existingSub = await db.getSubscriptionById(subId);
          var subRowWins = true;
          if (existingSub != null && rawUpdatedAt != null) {
            final latestApplied = await _latestSubscriptionUpdatedMeta(
              homeId: homeId,
              subscriptionId: subId,
              excludeEventId: eventId,
            );
            if (latestApplied != null &&
                !shouldIncomingCommitmentWin(
                  existingUpdatedAt: latestApplied.updatedAt,
                  existingUpdatedBy: latestApplied.updatedBy,
                  incomingUpdatedAt: incomingUpdatedAt,
                  incomingUpdatedBy: incomingUpdatedBy,
                )) {
              subRowWins = false;
            }
          }

          if (subRowWins) {
            final nextDateStr = payload['next_billing_date'] as String?;
            final nextDate = nextDateStr != null
                ? DateTime.tryParse(nextDateStr) ??
                    (existingSub?.nextBillingDate ?? timestamp)
                : (existingSub?.nextBillingDate ?? timestamp);
            final hasEndDate = payload.containsKey('end_date');
            final endDateStr = payload['end_date'] as String?;
            final endDate = hasEndDate
                ? (endDateStr != null ? DateTime.tryParse(endDateStr) : null)
                : existingSub?.endDate;

            var currencyVal = (payload['currency'] as String?)?.trim();
            if (currencyVal == null ||
                currencyVal.isEmpty ||
                currencyVal == 'USD') {
              final home = await (db.select(db.localHomes)
                    ..where((t) => t.id.equals(homeId)))
                  .getSingleOrNull();
              if (home != null && home.currency.isNotEmpty) {
                currencyVal = home.currency;
              } else {
                currencyVal ??= existingSub?.currency ?? 'USD';
              }
            }

            final rawCreatedAt = payload['created_at'] as String?;
            final createdAt = (rawCreatedAt != null
                        ? DateTime.tryParse(rawCreatedAt)
                        : null) ??
                existingSub?.createdAt ??
                timestamp;

            final hasKind = payload.containsKey('kind');
            final resolvedKind = hasKind
                ? CommitmentKind.tryFromWire(payload['kind'] as String?)
                    ?.wireValue
                : existingSub?.kind;
            final hasLoanType = payload.containsKey('loan_type');
            final resolvedLoanType = hasLoanType
                ? CommitmentLoanType.tryFromWire(
                    payload['loan_type'] as String?,
                  )?.wireValue
                : existingSub?.loanType;
            final resolvedLender = payload.containsKey('lender')
                ? (payload['lender'] as String?)?.trim()
                : existingSub?.lender;
            final resolvedDueDay = payload.containsKey('due_day')
                ? (payload['due_day'] as num?)?.toInt()
                : existingSub?.dueDay;
            final resolvedMarkedHow = payload.containsKey('marked_how')
                ? CommitmentMarkedHow.tryFromWire(
                    payload['marked_how'] as String?,
                  )?.wireValue
                : existingSub?.markedHow;
            final resolvedWhoPays = payload.containsKey('who_pays')
                ? CommitmentWhoPays.tryFromWire(
                    payload['who_pays'] as String?,
                  )?.wireValue
                : existingSub?.whoPays;
            final resolvedSplitJson = payload.containsKey('split_json')
                ? payload['split_json'] as String?
                : existingSub?.splitJson;
            final resolvedRemindDays = payload.containsKey('remind_days_before')
                ? (payload['remind_days_before'] as num?)?.toInt()
                : existingSub?.remindDaysBefore;
            final resolvedFirstEmiMonth =
                payload.containsKey('first_emi_month')
                    ? payload['first_emi_month'] as String?
                    : existingSub?.firstEmiMonth;
            final resolvedLoanAmount = payload.containsKey('loan_amount')
                ? (payload['loan_amount'] as num?)?.toDouble()
                : existingSub?.loanAmount;
            final resolvedInterestRate = payload.containsKey('interest_rate')
                ? (payload['interest_rate'] as num?)?.toDouble()
                : existingSub?.interestRate;
            final resolvedInterestKind = payload.containsKey('interest_kind')
                ? CommitmentInterestKind.tryFromWire(
                    payload['interest_kind'] as String?,
                  )?.wireValue
                : existingSub?.interestKind;
            final resolvedBoughtFor = payload.containsKey('bought_for')
                ? (payload['bought_for'] as num?)?.toDouble()
                : existingSub?.boughtFor;
            String? resolvedLast4 = existingSub?.loanAccountLast4;
            if (payload.containsKey('loan_account_last4')) {
              final rawL4 = payload['loan_account_last4'] as String?;
              try {
                resolvedLast4 = sanitizeLoanAccountLast4(rawL4);
              } catch (_) {
                resolvedLast4 = null;
              }
            }
            final resolvedOrderNumber = payload.containsKey('order_number')
                ? payload['order_number'] as String?
                : existingSub?.orderNumber;
            final resolvedLastCheckedAt = payload.containsKey('last_checked_at')
                ? (payload['last_checked_at'] != null
                    ? DateTime.tryParse(payload['last_checked_at'].toString())
                    : null)
                : existingSub?.lastCheckedAt;
            final resolvedLastAmount = payload.containsKey('last_amount')
                ? (payload['last_amount'] as num?)?.toDouble()
                : existingSub?.lastAmount;
            final String? resolvedAccountRef;
            final rawSubAccountRef = payload['account_ref'];
            if (rawSubAccountRef is String &&
                rawSubAccountRef.trim().isNotEmpty) {
              resolvedAccountRef = rawSubAccountRef.trim();
            } else if (payload['account_ref_cleared'] == true) {
              resolvedAccountRef = null;
            } else {
              resolvedAccountRef = existingSub?.accountRef;
            }
            final resolvedClosedAt = payload.containsKey('closed_at')
                ? (payload['closed_at'] != null
                    ? DateTime.tryParse(payload['closed_at'].toString())
                    : null)
                : existingSub?.closedAt;
            final resolvedClosedHow = payload.containsKey('closed_how')
                ? CommitmentClosedHow.tryFromWire(
                    payload['closed_how'] as String?,
                  )?.wireValue
                : existingSub?.closedHow;

            await db.into(db.localSubscriptions).insertOnConflictUpdate(
                  LocalSubscriptionsCompanion.insert(
                    id: subId,
                    homeId: homeId,
                    name: (payload['name'] as String?) ??
                        existingSub?.name ??
                        '',
                    amount: (payload['amount'] as num?)?.toDouble() ??
                        existingSub?.amount ??
                        0.0,
                    currency: Value(currencyVal),
                    billingCycle: Value(
                      (payload['billing_cycle'] as String?) ??
                          existingSub?.billingCycle ??
                          'monthly',
                    ),
                    nextBillingDate: nextDate,
                    category: Value(
                      payload.containsKey('category')
                          ? payload['category'] as String?
                          : existingSub?.category,
                    ),
                    isActive: Value(
                      (payload['is_active'] as bool?) ??
                          existingSub?.isActive ??
                          true,
                    ),
                    isPrivate: Value(
                      (payload['is_private'] as bool?) ??
                          existingSub?.isPrivate ??
                          false,
                    ),
                    createdBy: Value(
                      (payload['created_by'] as String?) ??
                          existingSub?.createdBy ??
                          authorId,
                    ),
                    createdAt: createdAt,
                    endDate: Value(endDate),
                    paidBy: Value(
                      (payload['paid_by'] as String?) ??
                          existingSub?.paidBy ??
                          (payload['created_by'] as String?) ??
                          authorId,
                    ),
                    financedThrough: Value(
                      payload.containsKey('financed_through')
                          ? payload['financed_through'] as String?
                          : existingSub?.financedThrough,
                    ),
                    totalInstallments: Value(
                      payload.containsKey('total_installments')
                          ? (payload['total_installments'] as num?)?.toInt()
                          : existingSub?.totalInstallments,
                    ),
                    paidInstallments: Value(
                      payload.containsKey('paid_installments')
                          ? (payload['paid_installments'] as num?)?.toInt()
                          : existingSub?.paidInstallments,
                    ),
                    kind: Value(resolvedKind),
                    loanType: Value(resolvedLoanType),
                    lender: Value(
                      (resolvedLender != null && resolvedLender.isNotEmpty)
                          ? resolvedLender
                          : null,
                    ),
                    dueDay: Value(resolvedDueDay),
                    markedHow: Value(resolvedMarkedHow),
                    whoPays: Value(resolvedWhoPays),
                    splitJson: Value(resolvedSplitJson),
                    remindDaysBefore: Value(resolvedRemindDays),
                    firstEmiMonth: Value(resolvedFirstEmiMonth),
                    loanAmount: Value(resolvedLoanAmount),
                    interestRate: Value(resolvedInterestRate),
                    interestKind: Value(resolvedInterestKind),
                    boughtFor: Value(resolvedBoughtFor),
                    loanAccountLast4: Value(resolvedLast4),
                    orderNumber: Value(resolvedOrderNumber),
                    lastCheckedAt: Value(resolvedLastCheckedAt),
                    lastAmount: Value(resolvedLastAmount),
                    accountRef: Value(resolvedAccountRef),
                    closedAt: Value(resolvedClosedAt),
                    closedHow: Value(resolvedClosedHow),
                  ),
                );
            await applyTimeFieldPatch(
              db,
              eventType: eventType,
              payload: payload,
            );
          }

          if (subRowWins) {
            final rawDeletedDueOns = payload['deleted_payment_due_ons'];
            if (rawDeletedDueOns is List) {
              for (final rawDueOn in rawDeletedDueOns) {
                if (rawDueOn is! String ||
                    !isValidCommitmentDateKey(rawDueOn)) {
                  continue;
                }
                final existingPay = await db.getCommitmentPaymentByDueOn(
                  subId,
                  rawDueOn,
                );
                if (!shouldCommitmentDeleteApply(
                  existingUpdatedAt: existingPay?.markedAt,
                  incomingDeletedAt: incomingUpdatedAt,
                )) {
                  continue;
                }
                final payTombId = commitmentPaymentTombstoneId(subId, rawDueOn);
                final existingTomb = await db.getTombstone(payTombId);
                final effectiveDelAt = (existingTomb != null &&
                        existingTomb.deletedAt
                            .toUtc()
                            .isAfter(incomingUpdatedAt))
                    ? existingTomb.deletedAt.toUtc()
                    : incomingUpdatedAt;
                await db.recordTombstone(
                  payTombId,
                  'commitment_payment',
                  deletedAt: effectiveDelAt,
                );
                await (db.delete(db.localCommitmentPayments)
                      ..where(
                        (t) =>
                            t.subscriptionId.equals(subId) &
                            t.dueOn.equals(rawDueOn),
                      ))
                    .go();
              }
            }
          }

          final rawPayments = payload['upserted_payments'];
          if (rawPayments is List) {
            for (final rawItem in rawPayments) {
              if (rawItem is! Map) continue;
              await _applyCommitmentPaymentUpsertPayload(
                payload: Map<String, dynamic>.from(rawItem),
                fallbackSubscriptionId: subId,
                timestamp: timestamp,
                authorId: authorId,
              );
            }
          }
          break;

        case 'subscription_cancelled':
          final subId = payload['id'] as String;
          if (await db.isTombstoned(subId)) break;
          await (db.update(db.localSubscriptions)
                ..where((t) => t.id.equals(subId)))
              .write(const LocalSubscriptionsCompanion(isActive: Value(false)));
          break;

        case 'subscription_reactivated':
          final reactivateId = payload['id'] as String;
          if (await db.isTombstoned(reactivateId)) break;
          await (db.update(db.localSubscriptions)
                ..where((t) => t.id.equals(reactivateId)))
              .write(const LocalSubscriptionsCompanion(isActive: Value(true)));
          break;

        case 'subscription_deleted':
          final deleteId = payload['id'] as String;
          final rawSubDelAt = payload['deleted_at'] as String?;
          final subDelAt = (rawSubDelAt != null
                      ? DateTime.tryParse(rawSubDelAt)
                      : null)
                  ?.toUtc() ??
              timestamp.toUtc();
          await db.recordTombstone(
            deleteId,
            'subscription',
            deletedAt: subDelAt,
          );
          await db.deletePetTagsForRecord('commitment', deleteId);
          await db.recordTombstone(
            savingPlanTombstoneId(deleteId),
            'saving_plan',
            deletedAt: subDelAt,
          );
          await (db.delete(db.localSavingPlans)
                ..where((t) => t.subscriptionId.equals(deleteId)))
              .go();
          await (db.delete(db.localCommitmentPayments)
                ..where((t) => t.subscriptionId.equals(deleteId)))
              .go();
          await (db.delete(db.localSubscriptions)
                ..where((t) => t.id.equals(deleteId)))
              .go();
          break;

        case 'commitment_payment_updated':
          await _applyCommitmentPaymentUpsertPayload(
            payload: payload,
            timestamp: timestamp,
            authorId: authorId,
          );
          break;

        case 'commitment_payment_deleted':
          final pSubId = payload['subscription_id'] as String?;
          final pDueOn = payload['due_on'] as String?;
          if (pSubId == null ||
              pSubId.isEmpty ||
              pDueOn == null ||
              !isValidCommitmentDateKey(pDueOn)) {
            break;
          }
          final rawDelAt =
              (payload['deleted_at'] ?? payload['marked_at']) as String?;
          final deletedAt = (rawDelAt != null
                      ? DateTime.tryParse(rawDelAt)
                      : null)
                  ?.toUtc() ??
              timestamp.toUtc();

          final existingPay = await db.getCommitmentPaymentByDueOn(
            pSubId,
            pDueOn,
          );
          if (!shouldCommitmentDeleteApply(
            existingUpdatedAt: existingPay?.markedAt,
            incomingDeletedAt: deletedAt,
          )) {
            break;
          }

          final payTombId = commitmentPaymentTombstoneId(pSubId, pDueOn);
          final existingTomb = await db.getTombstone(payTombId);
          final effectiveDeletedAt = (existingTomb != null &&
                  existingTomb.deletedAt.toUtc().isAfter(deletedAt))
              ? existingTomb.deletedAt.toUtc()
              : deletedAt;
          await db.recordTombstone(
            payTombId,
            'commitment_payment',
            deletedAt: effectiveDeletedAt,
          );
          await (db.delete(db.localCommitmentPayments)
                ..where(
                  (t) =>
                      t.subscriptionId.equals(pSubId) & t.dueOn.equals(pDueOn),
                ))
              .go();
          break;

        // --- EXPENSES ---
        case 'expense_logged':
        case 'expense_updated':
          final dateStr = payload['expense_date'] as String?;
          final expenseDate = dateStr != null
              ? DateTime.tryParse(dateStr) ?? timestamp
              : timestamp;

          final visibility = payload['visibility'] as String? ?? 'shared';
          // Split ratio conventions:
          // 0.5 = shared 50/50
          // 0.0 = partner_can_see (disclosed, but not part of joint split)
          // -1.0 = private_to_me (only stored locally, but if encountered)
          double defaultRatio = 0.5;
          if (visibility == 'partner_can_see') {
            defaultRatio = 0.0;
          } else if (visibility == 'private_to_me') {
            defaultRatio = -1.0;
          }

          final splitRatioVal = (payload['split_ratio'] as num?)?.toDouble() ?? defaultRatio;

          // Combine category and notes if notes present: "Category • Notes" or clean category
          String? categoryVal = payload['category'] as String?;
          final noteVal = payload['notes'] as String?;
          if (noteVal != null && noteVal.trim().isNotEmpty) {
            if (categoryVal != null && categoryVal.isNotEmpty) {
              categoryVal = '$categoryVal • ${noteVal.trim()}';
            } else {
              categoryVal = noteVal.trim();
            }
          }

          final isTransfer = (payload['is_transfer'] as bool?) ?? false;
          final expenseId = payload['id'] as String;

          // Drop replayed or out-of-order inserts for expenses that have already been deleted
          if (await db.isTombstoned(expenseId)) {
            break;
          }

          final existingExp = await db.getExpenseById(expenseId);
          final String? resolvedExpAccountRef;
          final rawExpAccountRef = payload['account_ref'];
          if (rawExpAccountRef is String &&
              rawExpAccountRef.trim().isNotEmpty) {
            resolvedExpAccountRef = rawExpAccountRef.trim();
          } else if (payload['account_ref_cleared'] == true) {
            resolvedExpAccountRef = null;
          } else {
            resolvedExpAccountRef = existingExp?.accountRef;
          }

          var currencyVal = (payload['currency'] as String?)?.trim();
          if (currencyVal == null || currencyVal.isEmpty || currencyVal == 'USD') {
            final home = await (db.select(db.localHomes)..where((t) => t.id.equals(homeId))).getSingleOrNull();
            if (home != null && home.currency.isNotEmpty) {
              currencyVal = home.currency;
            } else {
              currencyVal ??= 'USD';
            }
          }

          await db.into(db.localExpenses).insertOnConflictUpdate(
                LocalExpensesCompanion.insert(
                  id: expenseId,
                  homeId: homeId,
                  title: (payload['title'] as String?) ?? '',
                  amount: (payload['amount'] as num?)?.toDouble() ?? 0.0,
                  currency: Value(currencyVal),
                  paidBy: (payload['paid_by'] as String?) ?? authorId,
                  splitRatio: Value(splitRatioVal),
                  expenseDate: expenseDate,
                  category: Value(categoryVal),
                  paymentMethod: Value(payload['payment_method'] as String?),
                  accountRef: Value(resolvedExpAccountRef),
                  isTransfer: Value(isTransfer),
                  createdAt: timestamp,
                ),
              );
          break;

        case 'expense_deleted':
          final expenseId = payload['id'] as String;
          await db.deletePetTagsForRecord('expense', expenseId);
          await (db.delete(db.localExpenses)
                ..where((t) => t.id.equals(expenseId)))
              .go();
          await db.recordTombstone(expenseId, 'expense');
          break;

        // --- HABITS ---
        case 'habit_created':
          final habitId = payload['id'] as String;
          if (await db.isTombstoned(habitId)) break;
          final rawDays = (payload['target_days_per_week'] as num?)?.toInt() ?? 7;
          final isPrivate = payload['is_private'] as bool? ?? false;
          // Negative target days signifies privateToMe locally
          final effectiveTarget = isPrivate ? -rawDays.abs() : rawDays.abs();

          await db.into(db.localHabits).insertOnConflictUpdate(
                LocalHabitsCompanion.insert(
                  id: habitId,
                  homeId: homeId,
                  name: (payload['name'] as String?) ?? '',
                  cadence: Value((payload['cadence'] as String?) ?? 'daily'),
                  targetDaysPerWeek: Value(effectiveTarget),
                  isArchived: const Value(false),
                  createdAt: timestamp,
                  createdBy: authorId,
                ),
              );
          await applyTimeFieldPatch(db, eventType: eventType, payload: payload);
          await db.backfillHabitStartedOnV20(habitId: habitId);
          break;

        case 'habit_updated':
          final habitId = payload['id'] as String;
          if (await db.isTombstoned(habitId)) break;
          final name = payload['name'] as String?;
          final cadence = payload['cadence'] as String?;
          final rawDays = (payload['target_days_per_week'] as num?)?.toInt();
          final isPrivate = payload['is_private'] as bool?;

          int? effectiveTarget;
          if (rawDays != null) {
            effectiveTarget = (isPrivate == true) ? -rawDays.abs() : rawDays.abs();
          }

          await (db.update(db.localHabits)..where((t) => t.id.equals(habitId))).write(
            LocalHabitsCompanion(
              name: name != null ? Value(name) : const Value.absent(),
              cadence: cadence != null ? Value(cadence) : const Value.absent(),
              targetDaysPerWeek:
                  effectiveTarget != null ? Value(effectiveTarget) : const Value.absent(),
            ),
          );
          await applyTimeFieldPatch(db, eventType: eventType, payload: payload);
          break;

        case 'habit_checkin_toggled':
          final habitId = payload['habit_id'] as String;
          if (await db.isTombstoned(habitId)) break;
          final checkinDate = payload['checkin_date'] as String; // YYYY-MM-DD
          final checked = payload['checked'] as bool? ?? true;

          // STRICT ACTOR ENFORCEMENT:
          // A user can ONLY emit check-in events for their own habits!
          // An event's actor_id must match the habit's owner (createdBy).
          final habitList = await (db.select(db.localHabits)
                ..where((t) => t.id.equals(habitId)))
              .get();
          if (habitList.isNotEmpty) {
            final habit = habitList.first;
            // V3.7k: a habit done together ("With Ancy") keeps a tick for
            // each of you, so the other person may keep it too.
            if (habit.createdBy != authorId && habit.withBoth != true) {
              // Actor is NOT the habit owner. Drop/reject the check-in event.
              break;
            }
          }

          final checkinId = '$habitId-$checkinDate-$authorId';

          if (checked) {
            await db.into(db.localHabitCheckins).insertOnConflictUpdate(
                  LocalHabitCheckinsCompanion.insert(
                    id: checkinId,
                    homeId: homeId,
                    habitId: habitId,
                    checkinDate: checkinDate,
                    memberId: authorId,
                    createdAt: timestamp,
                  ),
                );
          } else {
            await (db.delete(db.localHabitCheckins)
                  ..where((t) =>
                      t.habitId.equals(habitId) &
                      t.checkinDate.equals(checkinDate) &
                      t.memberId.equals(authorId)))
                .go();
          }
          break;

        case 'habit_checkin_acknowledged':
          final habitId = payload['habit_id'] as String;
          if (await db.isTombstoned(habitId)) break;
          final checkinDate = payload['checkin_date'] as String;
          final ownerId = payload['owner_id'] as String? ?? '';

          // If checkin exists, mark or update acknowledgment in checkin id or record
          // The checkin record ID format is '$habitId-$checkinDate-$ownerId'
          // We can record an acknowledgment entry:
          final checkinId = '$habitId-$checkinDate-$ownerId';
          final checkinAckId = '$checkinId-ack-$authorId';

          // Insert or update check-in record so partner can see the quiet acknowledgment
          await db.into(db.localHabitCheckins).insertOnConflictUpdate(
                LocalHabitCheckinsCompanion.insert(
                  id: checkinAckId,
                  homeId: homeId,
                  habitId: habitId,
                  checkinDate: checkinDate,
                  memberId: 'ack:$authorId', // Ack marker tag
                  createdAt: timestamp,
                ),
              );
          break;

        case 'habit_archived':
        case 'habit_deleted':
          final habitId = payload['id'] as String;
          await db.recordTombstone(habitId, 'habit');
          await db.deletePetTagsForRecord('habit', habitId);
          await db.deleteHabit(habitId);
          break;

        // --- CALENDAR EVENTS ---
        case 'calendar_event_added':
        case 'calendar_event_updated':
          final eventId = payload['id'] as String;
          if (await db.isTombstoned(eventId)) break;

          final existingEvent = await (db.select(db.localCalendarEvents)
                ..where((t) => t.id.equals(eventId)))
              .getSingleOrNull();
          final resolvedEventOwner = payload.containsKey('owner')
              ? ((payload['owner'] as String?) ?? 'both')
              : (existingEvent?.owner ?? 'both');

          final startStr = payload['start_time'] as String?;
          final endStr = payload['end_time'] as String?;
          final start = startStr != null
              ? DateTime.tryParse(startStr) ?? timestamp
              : timestamp;
          final end = endStr != null
              ? DateTime.tryParse(endStr) ?? start.add(const Duration(hours: 1))
              : start.add(const Duration(hours: 1));

          await db.into(db.localCalendarEvents).insertOnConflictUpdate(
                LocalCalendarEventsCompanion.insert(
                  id: eventId,
                  homeId: homeId,
                  title: (payload['title'] as String?) ?? '',
                  description: Value(payload['description'] as String?),
                  startTime: start,
                  endTime: end,
                  isAllDay: Value(payload['is_all_day'] as bool? ?? false),
                  location: Value(payload['location'] as String?),
                  owner: Value(resolvedEventOwner),
                  createdAt: existingEvent?.createdAt ?? timestamp,
                  createdBy: existingEvent?.createdBy ?? authorId,
                  recurrence: Value(payload['recurrence'] as String?),
                ),
              );
          await applyTimeFieldPatch(db, eventType: eventType, payload: payload);
          break;

        case 'calendar_event_deleted':
          final eventId = payload['id'] as String;
          await db.recordTombstone(eventId, 'calendar_event');
          await db.deletePetTagsForRecord('event', eventId);
          await (db.delete(db.localCalendarEvents)
                ..where((t) => t.id.equals(eventId)))
              .go();
          break;

        // --- ROADMAP ITEMS ---
        case 'roadmap_item_added':
          final rAddId = payload['id'] as String;
          if (await db.isTombstoned(rAddId)) break;
          await db.into(db.localRoadmapItems).insertOnConflictUpdate(
                LocalRoadmapItemsCompanion.insert(
                  id: rAddId,
                  homeId: homeId,
                  title: (payload['title'] as String?) ?? '',
                  description: Value(payload['description'] as String?),
                  isCompleted: Value(payload['is_completed'] as bool? ?? false),
                  createdAt: timestamp,
                  createdBy: authorId,
                  completedAt: Value(payload['completed_at'] != null
                      ? DateTime.tryParse(payload['completed_at'] as String)
                      : null),
                ),
              );
          break;

        case 'roadmap_item_toggled':
          final rTogId = payload['id'] as String;
          if (await db.isTombstoned(rTogId)) break;
          final isCompleted = payload['is_completed'] as bool? ?? false;
          final completedAtStr = payload['completed_at'] as String?;
          final completedAt = isCompleted
              ? (completedAtStr != null ? DateTime.tryParse(completedAtStr) : timestamp)
              : null;
          await (db.update(db.localRoadmapItems)
                ..where((t) => t.id.equals(rTogId)))
              .write(
            LocalRoadmapItemsCompanion(
              isCompleted: Value(isCompleted),
              completedAt: Value(completedAt),
            ),
          );
          break;

        case 'roadmap_item_deleted':
          final rId = payload['id'] as String;
          await db.recordTombstone(rId, 'roadmap_item');
          await db.deleteRoadmapItem(rId);
          break;

        case 'roadmap_item_updated':
          final updateId = payload['id'] as String;
          if (await db.isTombstoned(updateId)) break;
          final updateTitle = payload['title'] as String?;
          final updateDesc = payload['description'] as String?;
          await (db.update(db.localRoadmapItems)..where((t) => t.id.equals(updateId))).write(
            LocalRoadmapItemsCompanion(
              title: updateTitle != null ? Value(updateTitle) : const Value.absent(),
              description: Value(updateDesc),
            ),
          );
          break;

        case 'roadmap_items_reordered':
          final rawOrder = payload['order'];
          if (rawOrder is List) {
            final orderList = rawOrder.map((e) => e.toString()).toList();
            postCommit = () async {
              try {
                await storage
                    .write(
                      key: 'cove_roadmap_order_$homeId',
                      value: jsonEncode(orderList),
                    )
                    .timeout(const Duration(milliseconds: 500));
              } catch (_) {}
            };
          }
          break;

        // --- ROUTINES ---
        case 'routine_created':
        case 'routine_updated':
          final rId = payload['id'] as String;
          if (await db.isTombstoned(rId)) break;
          final rName = (payload['name'] as String?) ?? 'Routine';
          final rDaysJson = (payload['days_json'] as String?) ?? jsonEncode([1, 2, 3, 4, 5]);
          await db.into(db.localRoutines).insertOnConflictUpdate(
            LocalRoutinesCompanion(
              id: Value(rId),
              homeId: Value(homeId),
              name: Value(rName),
              daysJson: Value(rDaysJson),
              createdAt: Value(timestamp),
            ),
          );
          break;

        case 'routine_deleted':
          final delRoutineId = payload['id'] as String;
          await db.recordTombstone(delRoutineId, 'routine');
          final routineEvents = await (db.select(db.localRoutineEvents)
                ..where((t) => t.routineId.equals(delRoutineId)))
              .get();
          for (final ev in routineEvents) {
            await db.deletePetTagsForRecord('routine_event', ev.id);
            await deleteRoutineDayRows(db, ev.id);
          }
          await (db.delete(db.localRoutineEvents)..where((t) => t.routineId.equals(delRoutineId))).go();
          await (db.delete(db.localRoutines)..where((t) => t.id.equals(delRoutineId))).go();
          break;

        case 'routine_event_created':
        case 'routine_event_updated':
          final eId = payload['id'] as String;
          final existingRoutineEvent = await (db.select(db.localRoutineEvents)
                ..where((t) => t.id.equals(eId)))
              .getSingleOrNull();
          final resolvedRoutineOwner = payload.containsKey('owner')
              ? ((payload['owner'] as String?) ?? 'both')
              : (existingRoutineEvent?.owner ?? 'both');
          final eRoutineId = (payload['routine_id'] as String?) ?? '';
          final eTitle = (payload['title'] as String?) ?? '';
          final eStart = (payload['start_minutes'] as num?)?.toInt() ?? 0;
          final eEnd = (payload['end_minutes'] as num?)?.toInt() ?? 60;
          final eCategory = payload['category'] as String?;
          final eNotes = payload['notes'] as String?;
          await db.into(db.localRoutineEvents).insertOnConflictUpdate(
            LocalRoutineEventsCompanion(
              id: Value(eId),
              routineId: Value(eRoutineId),
              homeId: Value(homeId),
              title: Value(eTitle),
              startMinutes: Value(eStart),
              endMinutes: Value(eEnd),
              category: Value(eCategory),
              notes: Value(eNotes),
              owner: Value(resolvedRoutineOwner),
              createdAt: Value(existingRoutineEvent?.createdAt ?? timestamp),
            ),
          );
          await applyTimeFieldPatch(db, eventType: eventType, payload: payload);
          await db.backfillRoutineFrequenciesV20(routineEventId: eId);
          break;

        case 'routine_event_deleted':
          final delEventId = payload['id'] as String;
          await db.recordTombstone(delEventId, 'routine_event');
          await deleteRoutineDayRows(db, delEventId);
          await db.deletePetTagsForRecord('routine_event', delEventId);
          await (db.delete(db.localRoutineEvents)..where((t) => t.id.equals(delEventId))).go();
          break;

        case 'member_profile_updated':
          final dName = (payload['display_name'] ?? payload['actor_name']) as String?;
          final avatar = payload['avatar_url'] as String?;
          final pUserId = (payload['user_id'] as String?) ?? authorId;

          // Guard against self-overwrite: do not update partner profile if this is the current user
          String? currentUserId;
          try {
            currentUserId = Supabase.instance.client.auth.currentUser?.id;
          } catch (_) {}

          if (currentUserId != null && currentUserId.isNotEmpty) {
            if (pUserId == currentUserId || authorId == currentUserId) {
              // Same account on another device: sync local user profile!
              final useInitials = payload['use_initials'] == true;
              if (dName != null && dName.trim().isNotEmpty) {
                final trimmedSelf = dName.trim();
                postCommit = () async {
                  await UserProfileNotifier.updateUserFromRemote(
                    name: trimmedSelf,
                    avatarUrl: useInitials ? null : avatar,
                    useInitials: useInitials,
                  );
                };
              }
              break;
            }
          }

          // V3.21i: the partner's birthday ("MM-DD", or null once cleared).
          // A payload without the key (an older phone) changes nothing.
          Future<void> Function()? birthdayCommit;
          if (payload.containsKey(kBirthdayPayloadKey)) {
            final raw = payload[kBirthdayPayloadKey];
            final day = decodeBirthday(raw);
            if (raw == null || day != null) {
              birthdayCommit = () async {
                await PartnerBirthdayStore(storage).write(homeId, day);
                PartnerBirthdayNotifier.refreshAll();
              };
            }
          }
          postCommit = birthdayCommit;

          if (dName != null &&
              dName.trim().isNotEmpty &&
              dName.trim() != 'Partner' &&
              dName.trim() != 'You') {
            final trimmed = dName.trim();
            postCommit = () async {
              await birthdayCommit?.call();
              try {
                final writes = <Future<void>>[
                  storage.write(key: 'cove_partner_name_$homeId', value: trimmed),
                  storage.write(key: 'cove_partner_name_default', value: trimmed),
                  if (avatar != null && avatar.isNotEmpty) ...[
                    storage.write(key: 'cove_partner_avatar_$homeId', value: avatar),
                    storage.write(key: 'cove_partner_avatar_default', value: avatar),
                  ],
                  if (pUserId.isNotEmpty) ...[
                    storage.write(key: 'cove_partner_id_$homeId', value: pUserId),
                    storage.write(key: 'cove_partner_id_default', value: pUserId),
                  ],
                ];
                await Future.wait(writes)
                    .timeout(const Duration(milliseconds: 500));
              } catch (_) {}
              await PartnerProfileNotifier.updatePartnerFromRemote(
                homeId: homeId,
                name: trimmed,
                avatarUrl: avatar,
                userId: pUserId,
                persistToStorage: false,
              );
            };
          }
          break;

        case 'monthly_budget_updated':
          final bAmt = (payload['amount'] as num?)?.toDouble();
          final bHomeId = (payload['home_id'] as String?) ?? homeId;
          if (bAmt != null && bAmt > 0) {
            await (db.update(db.localHomes)..where((t) => t.id.equals(bHomeId))).write(
              LocalHomesCompanion(
                monthlyBudget: Value(bAmt),
              ),
            );
            postCommit = () async {
              await MonthlyBudgetNotifier.updateFromRemote(homeId: bHomeId, amount: bAmt);
            };
          }
          break;

        case 'monthly_budget_cleared':
          final bHomeId = (payload['home_id'] as String?) ?? homeId;
          await (db.update(db.localHomes)..where((t) => t.id.equals(bHomeId))).write(
            const LocalHomesCompanion(
              monthlyBudget: Value(null),
            ),
          );
          postCommit = () async {
            await MonthlyBudgetNotifier.updateFromRemote(homeId: bHomeId, amount: null);
          };
          break;

        // --- PER-MONTH & PER-CATEGORY BUDGETS (schema v14) ---
        case 'budget_month_updated':
          final bHomeId = (payload['home_id'] as String?) ?? homeId;
          final bMonth = payload['month'] as String?;
          if (bHomeId.isEmpty || bMonth == null || !isValidBudgetMonthKey(bMonth)) {
            break;
          }

          final rawUpdatedAt = payload['updated_at'] as String?;
          final updatedAt = (rawUpdatedAt != null
                  ? DateTime.tryParse(rawUpdatedAt)
                  : null)
              ?.toUtc() ??
              timestamp.toUtc();
          final updatedBy =
              (payload['updated_by'] as String?)?.trim().isNotEmpty == true
                  ? (payload['updated_by'] as String).trim()
                  : authorId;

          final tombId = budgetMonthTombstoneId(bHomeId, bMonth);
          final existingTomb = await db.getTombstone(tombId);
          if (existingTomb != null) {
            if (isBudgetMonthBlockedByTombstone(
              tombstoneDeletedAt: existingTomb.deletedAt,
              incomingUpdatedAt: updatedAt,
            )) {
              break;
            }
            await db.clearTombstone(tombId);
          }

          final existingBudget = await db.getBudgetMonth(bHomeId, bMonth);
          if (existingBudget != null &&
              !shouldIncomingBudgetMonthWin(
                existingUpdatedAt: existingBudget.updatedAt,
                existingUpdatedBy: existingBudget.updatedBy,
                incomingUpdatedAt: updatedAt,
                incomingUpdatedBy: updatedBy,
              )) {
            break;
          }

          final rawTotal = (payload['total'] as num?)?.toDouble();
          final effectiveTotal = normalizeBudgetTotal(rawTotal);
          final categories = decodeBudgetCategoriesFromPayload(payload);
          final encodedCategories = encodeBudgetCategoryMap(categories);

          await db.into(db.localBudgetMonths).insertOnConflictUpdate(
                LocalBudgetMonthsCompanion.insert(
                  homeId: bHomeId,
                  month: bMonth,
                  total: Value(effectiveTotal),
                  categoryJson: Value(encodedCategories),
                  updatedAt: updatedAt,
                  updatedBy: updatedBy,
                ),
              );

          if (payload['mirror_legacy_monthly_budget'] == true) {
            final targetLegacyMonth =
                payload['legacy_monthly_budget_month'] as String?;
            final mirrorMonth = (targetLegacyMonth != null &&
                    isValidBudgetMonthKey(targetLegacyMonth))
                ? targetLegacyMonth
                : formatBudgetMonthKey(clock.now());
            final rowsAfter = await db.getBudgetMonths(bHomeId);
            final hasNewerExplicitMonth = rowsAfter.any(
              (r) =>
                  isValidBudgetMonthKey(r.month) &&
                  r.month.compareTo(mirrorMonth) > 0,
            );
            if (!hasNewerExplicitMonth) {
              final homeRow = await (db.select(db.localHomes)
                    ..where((t) => t.id.equals(bHomeId)))
                  .getSingleOrNull();
              final resolvedLegacyTotal = resolveBudgetForMonth(
                month: mirrorMonth,
                rows: rowsAfter,
                legacyMonthlyBudget: homeRow?.monthlyBudget,
              ).effectiveTotal;
              await (db.update(db.localHomes)
                    ..where((t) => t.id.equals(bHomeId)))
                  .write(
                LocalHomesCompanion(
                  monthlyBudget: Value(resolvedLegacyTotal),
                ),
              );
              postCommit = () async {
                await MonthlyBudgetNotifier.updateFromRemote(
                  homeId: bHomeId,
                  amount: resolvedLegacyTotal,
                );
              };
            }
          }
          break;

        case 'budget_month_deleted':
          final bHomeId = (payload['home_id'] as String?) ?? homeId;
          final bMonth = payload['month'] as String?;
          if (bHomeId.isEmpty || bMonth == null || !isValidBudgetMonthKey(bMonth)) {
            break;
          }

          final rawDeletedAt =
              (payload['deleted_at'] ?? payload['updated_at']) as String?;
          final deletedAt = (rawDeletedAt != null
                  ? DateTime.tryParse(rawDeletedAt)
                  : null)
              ?.toUtc() ??
              timestamp.toUtc();

          final existingBudget = await db.getBudgetMonth(bHomeId, bMonth);
          if (!shouldBudgetMonthDeleteApply(
            existingUpdatedAt: existingBudget?.updatedAt,
            incomingDeletedAt: deletedAt,
          )) {
            break;
          }

          final tombId = budgetMonthTombstoneId(bHomeId, bMonth);
          final existingTomb = await db.getTombstone(tombId);
          final effectiveDeletedAt = (existingTomb != null &&
                  existingTomb.deletedAt.toUtc().isAfter(deletedAt))
              ? existingTomb.deletedAt.toUtc()
              : deletedAt;

          await db.recordTombstone(
            tombId,
            'budget_month',
            deletedAt: effectiveDeletedAt,
          );
          await (db.delete(db.localBudgetMonths)
                ..where(
                  (t) => t.homeId.equals(bHomeId) & t.month.equals(bMonth),
                ))
              .go();

          if (payload['mirror_legacy_monthly_budget'] == true) {
            final targetLegacyMonth =
                payload['legacy_monthly_budget_month'] as String?;
            final mirrorMonth = (targetLegacyMonth != null &&
                    isValidBudgetMonthKey(targetLegacyMonth))
                ? targetLegacyMonth
                : formatBudgetMonthKey(clock.now());
            final rowsAfter = await db.getBudgetMonths(bHomeId);
            final hasNewerExplicitMonth = rowsAfter.any(
              (r) =>
                  isValidBudgetMonthKey(r.month) &&
                  r.month.compareTo(mirrorMonth) > 0,
            );
            if (!hasNewerExplicitMonth) {
              final homeRow = await (db.select(db.localHomes)
                    ..where((t) => t.id.equals(bHomeId)))
                  .getSingleOrNull();
              final fallbackTotal = payload.containsKey('legacy_monthly_budget')
                  ? normalizeBudgetTotal(
                      (payload['legacy_monthly_budget'] as num?)?.toDouble(),
                    )
                  : homeRow?.monthlyBudget;
              final resolvedLegacyTotal = resolveBudgetForMonth(
                month: mirrorMonth,
                rows: rowsAfter,
                legacyMonthlyBudget: fallbackTotal,
              ).effectiveTotal;
              await (db.update(db.localHomes)
                    ..where((t) => t.id.equals(bHomeId)))
                  .write(
                LocalHomesCompanion(
                  monthlyBudget: Value(resolvedLegacyTotal),
                ),
              );
              postCommit = () async {
                await MonthlyBudgetNotifier.updateFromRemote(
                  homeId: bHomeId,
                  amount: resolvedLegacyTotal,
                );
              };
            }
          }
          break;

        // --- HOUSEHOLD INCOMES, AMOUNTS & RECEIPTS (schema v15) ---
        case 'income_created':
        case 'income_updated':
          final incId = payload['id'] as String?;
          final incHomeId = (payload['home_id'] as String?) ?? homeId;
          if (incId == null || incId.isEmpty || incHomeId.isEmpty) {
            break;
          }

          final rawUpdatedAt = payload['updated_at'] as String?;
          final updatedAt =
              (rawUpdatedAt != null ? DateTime.tryParse(rawUpdatedAt) : null)
                      ?.toUtc() ??
                  timestamp.toUtc();
          final updatedBy =
              (payload['updated_by'] as String?)?.trim().isNotEmpty == true
                  ? (payload['updated_by'] as String).trim()
                  : authorId;

          final incomeTombId = incomeTombstoneId(incId);
          final existingIncTomb = await db.getTombstone(incomeTombId);
          if (existingIncTomb != null) {
            // V3.11c: the tombstone wins. Only a restore (`income_created`,
            // sent by Undo) written at or after the delete brings an income
            // back; an edit never does, however late its stamp.
            if (eventType != 'income_created' ||
                isIncomeBlockedByTombstone(
                  tombstoneDeletedAt: existingIncTomb.deletedAt,
                  incomingUpdatedAt: updatedAt,
                )) {
              break;
            }
            await db.clearTombstone(incomeTombId);
          }

          final existingInc = await db.getIncome(incId);
          final incomeRowWins = existingInc == null ||
              shouldIncomingIncomeWin(
                existingUpdatedAt: existingInc.updatedAt,
                existingUpdatedBy: existingInc.updatedBy,
                incomingUpdatedAt: updatedAt,
                incomingUpdatedBy: updatedBy,
              );

          final kindRaw =
              (payload['kind'] as String?) ?? existingInc?.kind ?? 'monthly';
          final resolvedKind =
              IncomeKind.tryFromWire(kindRaw) ?? IncomeKind.monthly;

          if (incomeRowWins) {
            final rawCreatedAt = payload['created_at'] as String?;
            final createdAt = (rawCreatedAt != null
                        ? DateTime.tryParse(rawCreatedAt)
                        : null)
                    ?.toUtc() ??
                existingInc?.createdAt.toUtc() ??
                updatedAt;
            final createdBy =
                (payload['created_by'] as String?)?.trim().isNotEmpty == true
                    ? (payload['created_by'] as String).trim()
                    : (existingInc?.createdBy ?? updatedBy);

            final rawCat =
                (payload['category'] as String?) ?? existingInc?.category ?? '';
            final cleanCat = normalizeIncomeCategory(
              rawCat,
              fallbackKind: resolvedKind,
            );
            final rawName =
                (payload['name'] as String?) ?? existingInc?.name ?? '';
            final cleanName =
                rawName.trim().isNotEmpty ? rawName.trim() : cleanCat;
            final cleanSource = payload.containsKey('source')
                ? ((payload['source'] as String?)?.trim() ?? '')
                : (existingInc?.source ?? '');
            final cleanWho =
                (payload['who_user_id'] as String?)?.trim().isNotEmpty == true
                    ? (payload['who_user_id'] as String).trim()
                    : (existingInc?.whoUserId ?? createdBy);

            int? resolvedDayOfMonth;
            if (resolvedKind == IncomeKind.monthly) {
              final rawDay = (payload['day_of_month'] as num?)?.toInt() ??
                  existingInc?.dayOfMonth ??
                  1;
              resolvedDayOfMonth = rawDay.clamp(1, 31);
            }

            final resolvedMarkedHow = IncomeMarkedHow.fromWire(
              (payload['marked_how'] as String?) ?? existingInc?.markedHow,
            );
            final resolvedVisibility = IncomeVisibility.fromWire(
              (payload['visibility'] as String?) ?? existingInc?.visibility,
            );

            final rawStartsOn = payload.containsKey('starts_on')
                ? payload['starts_on'] as String?
                : existingInc?.startsOn;
            final cleanStartsOn =
                (rawStartsOn != null && isValidIncomeDateKey(rawStartsOn))
                    ? rawStartsOn
                    : null;

            final rawStoppedOn = payload.containsKey('stopped_on')
                ? payload['stopped_on'] as String?
                : existingInc?.stoppedOn;
            final cleanStoppedOn =
                (rawStoppedOn != null && isValidIncomeDateKey(rawStoppedOn))
                    ? rawStoppedOn
                    : null;

            final rawReceivedOn = payload.containsKey('received_on')
                ? payload['received_on'] as String?
                : existingInc?.receivedOn;
            final cleanReceivedOn =
                (rawReceivedOn != null && isValidIncomeDateKey(rawReceivedOn))
                    ? rawReceivedOn
                    : null;

            final rawNote = payload.containsKey('note')
                ? payload['note'] as String?
                : existingInc?.note;
            final cleanNote =
                (rawNote != null && rawNote.trim().isNotEmpty)
                    ? rawNote.trim()
                    : null;

            final String? rawAccountRef;
            final incomingIncAccountRef = payload['account_ref'];
            if (incomingIncAccountRef is String &&
                incomingIncAccountRef.trim().isNotEmpty) {
              rawAccountRef = incomingIncAccountRef.trim();
            } else if (payload['account_ref_cleared'] == true) {
              rawAccountRef = null;
            } else {
              rawAccountRef = existingInc?.accountRef;
            }
            final rawGoalRef = payload.containsKey('goal_ref')
                ? payload['goal_ref'] as String?
                : existingInc?.goalRef;

            // V3.10c (schema v22): a payload without `paid_for` (an older
            // phone) keeps what this phone has; one-time is always same month.
            final String resolvedPaidFor;
            final String? resolvedPaidForFrom;
            if (resolvedKind != IncomeKind.monthly) {
              resolvedPaidFor = IncomePaidFor.sameMonth.wireValue;
              resolvedPaidForFrom = null;
            } else if (payload.containsKey('paid_for')) {
              resolvedPaidFor = IncomePaidFor.fromWire(
                payload['paid_for'] as String?,
              ).wireValue;
              final rawFrom = payload['paid_for_from'];
              resolvedPaidForFrom =
                  rawFrom is String && isValidIncomeMonthKey(rawFrom)
                      ? rawFrom
                      : null;
            } else {
              resolvedPaidFor = existingInc?.paidFor ??
                  IncomePaidFor.sameMonth.wireValue;
              resolvedPaidForFrom = existingInc?.paidForFrom;
            }

            await db.into(db.localIncomes).insertOnConflictUpdate(
                  LocalIncomesCompanion.insert(
                    id: incId,
                    homeId: incHomeId,
                    name: cleanName,
                    kind: resolvedKind.wireValue,
                    category: cleanCat,
                    source: Value(cleanSource),
                    whoUserId: cleanWho,
                    dayOfMonth: Value(resolvedDayOfMonth),
                    markedHow: Value(resolvedMarkedHow.wireValue),
                    startsOn: Value(cleanStartsOn),
                    stoppedOn: Value(cleanStoppedOn),
                    receivedOn: Value(cleanReceivedOn),
                    visibility: Value(resolvedVisibility.wireValue),
                    note: Value(cleanNote),
                    accountRef: Value(rawAccountRef),
                    goalRef: Value(rawGoalRef),
                    paidFor: Value(resolvedPaidFor),
                    paidForFrom: Value(resolvedPaidForFrom),
                    createdAt: createdAt,
                    createdBy: createdBy,
                    updatedAt: updatedAt,
                    updatedBy: updatedBy,
                  ),
                );
          }

          final rawAmounts = payload['upserted_amounts'];
          final amountEntries = <Map<String, dynamic>>[];
          if (rawAmounts is List) {
            for (final entry in rawAmounts) {
              if (entry is Map) {
                amountEntries.add(Map<String, dynamic>.from(entry));
              }
            }
          } else if (payload['amount'] is num) {
            final fallbackDate = (payload['effective_from'] ??
                    payload['received_on'] ??
                    payload['starts_on']) as String?;
            if (fallbackDate != null) {
              amountEntries.add(<String, dynamic>{
                'effective_from': fallbackDate,
                'amount': payload['amount'],
                'updated_at': updatedAt.toIso8601String(),
                'updated_by': updatedBy,
              });
            }
          }

          if (resolvedKind == IncomeKind.oneTime) {
            if (incomeRowWins && amountEntries.isNotEmpty) {
              final single = amountEntries.last;
              final effDate = single['effective_from'] as String?;
              final amtVal = (single['amount'] as num?)?.toDouble();
              if (effDate != null &&
                  isValidIncomeDateKey(effDate) &&
                  amtVal != null &&
                  amtVal.isFinite &&
                  amtVal > 0) {
                await (db.delete(db.localIncomeAmounts)
                      ..where((t) => t.incomeId.equals(incId)))
                    .go();
                await db.into(db.localIncomeAmounts).insertOnConflictUpdate(
                      LocalIncomeAmountsCompanion.insert(
                        incomeId: incId,
                        effectiveFrom: effDate,
                        amount: amtVal,
                        updatedAt: Value(updatedAt),
                        updatedBy: Value(updatedBy),
                      ),
                    );
              }
            }
          } else {
            for (final entry in amountEntries) {
              final effDate = entry['effective_from'] as String?;
              final amtVal = (entry['amount'] as num?)?.toDouble();
              if (effDate == null ||
                  !isValidIncomeDateKey(effDate) ||
                  amtVal == null ||
                  !amtVal.isFinite ||
                  amtVal <= 0) {
                continue;
              }
              final rawEntryAt = entry['updated_at'] as String?;
              final entryUpdatedAt = (rawEntryAt != null
                          ? DateTime.tryParse(rawEntryAt)
                          : null)
                      ?.toUtc() ??
                  updatedAt;
              final entryUpdatedBy =
                  (entry['updated_by'] as String?)?.trim().isNotEmpty == true
                      ? (entry['updated_by'] as String).trim()
                      : updatedBy;

              final amtTombId = incomeAmountTombstoneId(incId, effDate);
              final existingAmtTomb = await db.getTombstone(amtTombId);
              if (existingAmtTomb != null) {
                if (isIncomeBlockedByTombstone(
                  tombstoneDeletedAt: existingAmtTomb.deletedAt,
                  incomingUpdatedAt: entryUpdatedAt,
                )) {
                  continue;
                }
                await db.clearTombstone(amtTombId);
              }

              final existingAmt = await db.getIncomeAmount(incId, effDate);
              if (existingAmt != null &&
                  !shouldIncomingIncomeWin(
                    existingUpdatedAt:
                        existingAmt.updatedAt ?? existingInc?.updatedAt,
                    existingUpdatedBy:
                        existingAmt.updatedBy ?? existingInc?.updatedBy,
                    incomingUpdatedAt: entryUpdatedAt,
                    incomingUpdatedBy: entryUpdatedBy,
                  )) {
                continue;
              }

              await db.into(db.localIncomeAmounts).insertOnConflictUpdate(
                    LocalIncomeAmountsCompanion.insert(
                      incomeId: incId,
                      effectiveFrom: effDate,
                      amount: amtVal,
                      updatedAt: Value(entryUpdatedAt),
                      updatedBy: Value(entryUpdatedBy),
                    ),
                  );
            }
          }

          final restoredReceipts = payload['restored_receipts'];
          if (restoredReceipts is List) {
            for (final rawRec in restoredReceipts) {
              if (rawRec is! Map) continue;
              final rec = Map<String, dynamic>.from(rawRec);
              final rMonth = rec['month'] as String?;
              final rState = rec['state'] as String?;
              if (rMonth == null ||
                  !isValidIncomeMonthKey(rMonth) ||
                  IncomeReceiptState.tryFromWire(rState) == null) {
                continue;
              }
              final recTombId = incomeReceiptTombstoneId(incId, rMonth);
              final existingRecTomb = await db.getTombstone(recTombId);
              if (existingRecTomb != null) {
                if (isIncomeBlockedByTombstone(
                  tombstoneDeletedAt: existingRecTomb.deletedAt,
                  incomingUpdatedAt: updatedAt,
                )) {
                  continue;
                }
                await db.clearTombstone(recTombId);
              }
              final rLandedOn = rec['landed_on'] as String?;
              final cleanLandedOn =
                  (rLandedOn != null && isValidIncomeDateKey(rLandedOn))
                      ? rLandedOn
                      : null;
              final rAmt = (rec['amount'] as num?)?.toDouble();
              final rMarkedBy =
                  (rec['marked_by'] as String?)?.trim().isNotEmpty == true
                      ? (rec['marked_by'] as String).trim()
                      : updatedBy;
              await db.into(db.localIncomeReceipts).insertOnConflictUpdate(
                    LocalIncomeReceiptsCompanion.insert(
                      incomeId: incId,
                      month: rMonth,
                      state: rState!,
                      landedOn: Value(cleanLandedOn),
                      amount: Value(rAmt),
                      markedBy: Value(rMarkedBy),
                      updatedAt: Value(updatedAt),
                    ),
                  );
            }
          }
          break;

        case 'income_deleted':
          final incId = payload['id'] as String?;
          if (incId == null || incId.isEmpty) break;

          final rawDeletedAt =
              (payload['deleted_at'] ?? payload['updated_at']) as String?;
          final deletedAt =
              (rawDeletedAt != null ? DateTime.tryParse(rawDeletedAt) : null)
                      ?.toUtc() ??
                  timestamp.toUtc();

          // V3.11c: a delete always applies (the tombstone wins over any
          // edit, newer or not), so both phones end without the income.
          final incTombId = incomeTombstoneId(incId);
          final existingTomb = await db.getTombstone(incTombId);
          final effectiveDeletedAt = (existingTomb != null &&
                  existingTomb.deletedAt.toUtc().isAfter(deletedAt))
              ? existingTomb.deletedAt.toUtc()
              : deletedAt;

          await db.recordTombstone(
            incTombId,
            'income',
            deletedAt: effectiveDeletedAt,
          );
          await (db.delete(db.localIncomeReceipts)
                ..where((t) => t.incomeId.equals(incId)))
              .go();
          await (db.delete(db.localIncomeAmounts)
                ..where((t) => t.incomeId.equals(incId)))
              .go();
          await (db.delete(db.localIncomes)
                ..where((t) => t.id.equals(incId)))
              .go();
          break;

        case 'income_amount_deleted':
          final incId = payload['income_id'] as String?;
          final effFrom = payload['effective_from'] as String?;
          if (incId == null ||
              incId.isEmpty ||
              effFrom == null ||
              !isValidIncomeDateKey(effFrom)) {
            break;
          }

          final rawDeletedAt =
              (payload['deleted_at'] ?? payload['updated_at']) as String?;
          final deletedAt =
              (rawDeletedAt != null ? DateTime.tryParse(rawDeletedAt) : null)
                      ?.toUtc() ??
                  timestamp.toUtc();

          final existingAmt = await db.getIncomeAmount(incId, effFrom);
          if (!shouldIncomeDeleteApply(
            existingUpdatedAt: existingAmt?.updatedAt,
            incomingDeletedAt: deletedAt,
          )) {
            break;
          }

          final amtTombId = incomeAmountTombstoneId(incId, effFrom);
          final existingTomb = await db.getTombstone(amtTombId);
          final effectiveDeletedAt = (existingTomb != null &&
                  existingTomb.deletedAt.toUtc().isAfter(deletedAt))
              ? existingTomb.deletedAt.toUtc()
              : deletedAt;

          await db.recordTombstone(
            amtTombId,
            'income_amount',
            deletedAt: effectiveDeletedAt,
          );
          await (db.delete(db.localIncomeAmounts)
                ..where(
                  (t) =>
                      t.incomeId.equals(incId) &
                      t.effectiveFrom.equals(effFrom),
                ))
              .go();
          break;

        case 'income_receipt_updated':
          final incId = payload['income_id'] as String?;
          final rMonth = payload['month'] as String?;
          final rState = payload['state'] as String?;
          if (incId == null ||
              incId.isEmpty ||
              rMonth == null ||
              !isValidIncomeMonthKey(rMonth) ||
              IncomeReceiptState.tryFromWire(rState) == null) {
            break;
          }

          final rawUpdatedAt = payload['updated_at'] as String?;
          final updatedAt =
              (rawUpdatedAt != null ? DateTime.tryParse(rawUpdatedAt) : null)
                      ?.toUtc() ??
                  timestamp.toUtc();
          final markedBy =
              (payload['marked_by'] as String?)?.trim().isNotEmpty == true
                  ? (payload['marked_by'] as String).trim()
                  : authorId;

          // V3.11c: no mark for a deleted income (the tombstone wins).
          final parentTomb = await db.getTombstone(incomeTombstoneId(incId));
          if (parentTomb != null) {
            break;
          }

          final recTombId = incomeReceiptTombstoneId(incId, rMonth);
          final existingRecTomb = await db.getTombstone(recTombId);
          if (existingRecTomb != null) {
            if (isIncomeBlockedByTombstone(
              tombstoneDeletedAt: existingRecTomb.deletedAt,
              incomingUpdatedAt: updatedAt,
            )) {
              break;
            }
            await db.clearTombstone(recTombId);
          }

          final existingRec = await db.getIncomeReceipt(incId, rMonth);
          if (existingRec != null &&
              !shouldIncomingIncomeWin(
                existingUpdatedAt: existingRec.updatedAt,
                existingUpdatedBy: existingRec.markedBy,
                incomingUpdatedAt: updatedAt,
                incomingUpdatedBy: markedBy,
              )) {
            break;
          }

          final rawLandedOn = payload['landed_on'] as String?;
          final cleanLandedOn =
              (rawLandedOn != null && isValidIncomeDateKey(rawLandedOn))
                  ? rawLandedOn
                  : null;
          final rawAmt = (payload['amount'] as num?)?.toDouble();
          final cleanAmt =
              (rawAmt != null && rawAmt.isFinite && rawAmt > 0) ? rawAmt : null;

          await db.into(db.localIncomeReceipts).insertOnConflictUpdate(
                LocalIncomeReceiptsCompanion.insert(
                  incomeId: incId,
                  month: rMonth,
                  state: rState!,
                  landedOn: Value(cleanLandedOn),
                  amount: Value(cleanAmt),
                  markedBy: Value(markedBy),
                  updatedAt: Value(updatedAt),
                ),
              );
          break;

        case 'income_receipt_deleted':
          final incId = payload['income_id'] as String?;
          final rMonth = payload['month'] as String?;
          if (incId == null ||
              incId.isEmpty ||
              rMonth == null ||
              !isValidIncomeMonthKey(rMonth)) {
            break;
          }

          final rawDeletedAt =
              (payload['deleted_at'] ?? payload['updated_at']) as String?;
          final deletedAt =
              (rawDeletedAt != null ? DateTime.tryParse(rawDeletedAt) : null)
                      ?.toUtc() ??
                  timestamp.toUtc();

          final existingRec = await db.getIncomeReceipt(incId, rMonth);
          if (!shouldIncomeDeleteApply(
            existingUpdatedAt: existingRec?.updatedAt,
            incomingDeletedAt: deletedAt,
          )) {
            break;
          }

          final recTombId = incomeReceiptTombstoneId(incId, rMonth);
          final existingTomb = await db.getTombstone(recTombId);
          final effectiveDeletedAt = (existingTomb != null &&
                  existingTomb.deletedAt.toUtc().isAfter(deletedAt))
              ? existingTomb.deletedAt.toUtc()
              : deletedAt;

          await db.recordTombstone(
            recTombId,
            'income_receipt',
            deletedAt: effectiveDeletedAt,
          );
          await (db.delete(db.localIncomeReceipts)
                ..where(
                  (t) => t.incomeId.equals(incId) & t.month.equals(rMonth),
                ))
              .go();
          break;

        // --- V3 MONEY DATE MARKS & PAY ALLOCATIONS (schema v16) ---
        case 'money_date_mark_updated':
          final markHomeId = (payload['home_id'] as String?) ?? homeId;
          final markMonth = payload['month'] as String?;
          final markUserId =
              (payload['user_id'] as String?)?.trim().isNotEmpty == true
                  ? (payload['user_id'] as String).trim()
                  : authorId;
          if (markHomeId.isEmpty ||
              markMonth == null ||
              !isValidBudgetMonthKey(markMonth) ||
              markUserId.isEmpty) {
            break;
          }

          final rawSeenAt = payload['seen_at'] as String?;
          final seenAt =
              (rawSeenAt != null ? DateTime.tryParse(rawSeenAt) : null)
                      ?.toUtc() ??
                  timestamp.toUtc();

          final markTombId = moneyDateMarkTombstoneId(
            markHomeId,
            markMonth,
            markUserId,
          );
          final existingMarkTomb = await db.getTombstone(markTombId);
          if (existingMarkTomb != null) {
            if (isMoneyDateMarkBlockedByTombstone(
              tombstoneDeletedAt: existingMarkTomb.deletedAt,
              incomingSeenAt: seenAt,
            )) {
              break;
            }
            await db.clearTombstone(markTombId);
          }

          final existingMark = await db.getMoneyDateMark(
            markHomeId,
            markMonth,
            markUserId,
          );
          if (!shouldIncomingMoneyDateMarkWin(
            existingSeenAt: existingMark?.seenAt,
            incomingSeenAt: seenAt,
          )) {
            break;
          }

          await db.into(db.localMoneyDateMarks).insertOnConflictUpdate(
                LocalMoneyDateMarksCompanion.insert(
                  homeId: markHomeId,
                  month: markMonth,
                  userId: markUserId,
                  seenAt: seenAt,
                ),
              );
          break;

        case 'money_date_mark_deleted':
          final markHomeId = (payload['home_id'] as String?) ?? homeId;
          final markMonth = payload['month'] as String?;
          final markUserId =
              (payload['user_id'] as String?)?.trim().isNotEmpty == true
                  ? (payload['user_id'] as String).trim()
                  : authorId;
          if (markHomeId.isEmpty ||
              markMonth == null ||
              !isValidBudgetMonthKey(markMonth) ||
              markUserId.isEmpty) {
            break;
          }

          final rawDeletedAt =
              (payload['deleted_at'] ?? payload['updated_at']) as String?;
          final deletedAt =
              (rawDeletedAt != null ? DateTime.tryParse(rawDeletedAt) : null)
                      ?.toUtc() ??
                  timestamp.toUtc();

          final existingMark = await db.getMoneyDateMark(
            markHomeId,
            markMonth,
            markUserId,
          );
          if (!shouldMoneyDateMarkDeleteApply(
            existingSeenAt: existingMark?.seenAt,
            incomingDeletedAt: deletedAt,
          )) {
            break;
          }

          final markTombId = moneyDateMarkTombstoneId(
            markHomeId,
            markMonth,
            markUserId,
          );
          final existingTomb = await db.getTombstone(markTombId);
          final effectiveDeletedAt = (existingTomb != null &&
                  existingTomb.deletedAt.toUtc().isAfter(deletedAt))
              ? existingTomb.deletedAt.toUtc()
              : deletedAt;

          await db.recordTombstone(
            markTombId,
            'money_date_mark',
            deletedAt: effectiveDeletedAt,
          );
          await (db.delete(db.localMoneyDateMarks)
                ..where(
                  (t) =>
                      t.homeId.equals(markHomeId) &
                      t.month.equals(markMonth) &
                      t.userId.equals(markUserId),
                ))
              .go();
          break;

        case 'pay_allocation_created':
        case 'pay_allocation_updated':
          final allocId = payload['id'] as String?;
          final allocHomeId = (payload['home_id'] as String?) ?? homeId;
          if (allocId == null || allocId.isEmpty || allocHomeId.isEmpty) {
            break;
          }

          final rawUpdatedAt =
              (payload['updated_at'] ?? payload['created_at']) as String?;
          final updatedAt =
              (rawUpdatedAt != null ? DateTime.tryParse(rawUpdatedAt) : null)
                      ?.toUtc() ??
                  timestamp.toUtc();
          final updatedBy =
              (payload['updated_by'] as String?)?.trim().isNotEmpty == true
                  ? (payload['updated_by'] as String).trim()
                  : ((payload['created_by'] as String?)?.trim().isNotEmpty ==
                          true
                      ? (payload['created_by'] as String).trim()
                      : authorId);

          final allocTombId = payAllocationTombstoneId(allocId);
          final existingAllocTomb = await db.getTombstone(allocTombId);
          if (existingAllocTomb != null) {
            if (isPayAllocationBlockedByTombstone(
              tombstoneDeletedAt: existingAllocTomb.deletedAt,
              incomingUpdatedAt: updatedAt,
            )) {
              break;
            }
            await db.clearTombstone(allocTombId);
          }

          final existingAlloc = await db.getPayAllocation(allocId);
          if (existingAlloc != null &&
              !shouldIncomingPayAllocationWin(
                existingUpdatedAt:
                    existingAlloc.updatedAt ?? existingAlloc.createdAt,
                existingUpdatedBy:
                    existingAlloc.updatedBy ?? existingAlloc.createdBy,
                incomingUpdatedAt: updatedAt,
                incomingUpdatedBy: updatedBy,
              )) {
            break;
          }

          final allocMonth =
              (payload['month'] as String?) ?? existingAlloc?.month;
          if (allocMonth == null || !isValidIncomeMonthKey(allocMonth)) {
            break;
          }

          final rawLabel =
              (payload['label'] as String?) ?? existingAlloc?.label ?? '';
          final cleanLabel = rawLabel.trim();
          if (cleanLabel.isEmpty) break;

          final rawAmt = (payload['amount_per_month'] as num?)?.toDouble() ??
              existingAlloc?.amountPerMonth;
          if (rawAmt == null || !rawAmt.isFinite || rawAmt <= 0) {
            break;
          }

          final rawGoalRef = payload.containsKey('goal_ref')
              ? payload['goal_ref'] as String?
              : existingAlloc?.goalRef;
          final cleanGoalRef =
              (rawGoalRef != null && rawGoalRef.trim().isNotEmpty)
                  ? rawGoalRef.trim()
                  : null;

          final resolvedStatus = PayAllocationStatus.fromWire(
            (payload['status'] as String?) ?? existingAlloc?.status,
          );

          final rawCreatedAt = payload['created_at'] as String?;
          final createdAt = existingAlloc?.createdAt.toUtc() ??
              ((rawCreatedAt != null ? DateTime.tryParse(rawCreatedAt) : null)
                      ?.toUtc() ??
                  updatedAt);
          final createdBy = existingAlloc?.createdBy ??
              ((payload['created_by'] as String?)?.trim().isNotEmpty == true
                  ? (payload['created_by'] as String).trim()
                  : authorId);

          await db.into(db.localPayAllocations).insertOnConflictUpdate(
                LocalPayAllocationsCompanion.insert(
                  id: allocId,
                  homeId: allocHomeId,
                  month: allocMonth,
                  goalRef: Value(cleanGoalRef),
                  label: cleanLabel,
                  amountPerMonth: rawAmt,
                  status: Value(resolvedStatus.wireValue),
                  createdAt: createdAt,
                  createdBy: createdBy,
                  updatedAt: Value(updatedAt),
                  updatedBy: Value(updatedBy),
                ),
              );
          break;

        case 'pay_allocation_deleted':
          final allocId = payload['id'] as String?;
          if (allocId == null || allocId.isEmpty) break;

          final rawDeletedAt =
              (payload['deleted_at'] ?? payload['updated_at']) as String?;
          final deletedAt =
              (rawDeletedAt != null ? DateTime.tryParse(rawDeletedAt) : null)
                      ?.toUtc() ??
                  timestamp.toUtc();

          final existingAlloc = await db.getPayAllocation(allocId);
          if (!shouldPayAllocationDeleteApply(
            existingUpdatedAt: existingAlloc == null
                ? null
                : (existingAlloc.updatedAt ?? existingAlloc.createdAt),
            incomingDeletedAt: deletedAt,
          )) {
            break;
          }

          final allocTombId = payAllocationTombstoneId(allocId);
          final existingTomb = await db.getTombstone(allocTombId);
          final effectiveDeletedAt = (existingTomb != null &&
                  existingTomb.deletedAt.toUtc().isAfter(deletedAt))
              ? existingTomb.deletedAt.toUtc()
              : deletedAt;

          await db.recordTombstone(
            allocTombId,
            'pay_allocation',
            deletedAt: effectiveDeletedAt,
          );
          await (db.delete(db.localPayAllocations)
                ..where((t) => t.id.equals(allocId)))
              .go();
          break;

        // --- CHECK-IN REMINDERS ---
        case 'checkin_reminder_added':
        case 'checkin_reminder_updated':
          final remId = payload['id'] as String;
          final remHomeId = (payload['home_id'] as String?) ?? homeId;
          final hour = (payload['hour'] as num).toInt();
          final minute = (payload['minute'] as num).toInt();
          final message = (payload['message'] as String?) ?? 'A quiet moment for us • Check in on our sanctuary';
          final isEnabled = (payload['is_enabled'] as bool?) ?? true;
          final remCreatedAt = payload['created_at'] != null
              ? (DateTime.tryParse(payload['created_at'] as String) ?? timestamp)
              : timestamp;

          await db.into(db.localCheckinReminders).insertOnConflictUpdate(
            LocalCheckinRemindersCompanion(
              id: Value(remId),
              homeId: Value(remHomeId),
              hour: Value(hour),
              minute: Value(minute),
              message: Value(message),
              isEnabled: Value(isEnabled),
              createdAt: Value(remCreatedAt),
            ),
          );
          break;

        case 'checkin_reminder_toggled':
          final remId = payload['id'] as String;
          final isEnabled = (payload['is_enabled'] as bool?) ?? true;
          await (db.update(db.localCheckinReminders)..where((t) => t.id.equals(remId))).write(
            LocalCheckinRemindersCompanion(
              isEnabled: Value(isEnabled),
            ),
          );
          break;

        case 'checkin_reminder_deleted':
          final remId = payload['id'] as String;
          await (db.delete(db.localCheckinReminders)..where((t) => t.id.equals(remId))).go();
          break;

        // --- PETS & PET TAGS (schema v12) ---
        case 'pet_created':
          final petId = payload['id'] as String?;
          if (petId == null || petId.isEmpty) break;
          final petHomeId = (payload['home_id'] as String?) ?? homeId;
          final petName = (payload['name'] as String?) ?? 'Pet';
          final petCreatedBy = (payload['created_by'] as String?) ?? authorId;
          final petCreatedAt = payload['created_at'] != null
              ? (DateTime.tryParse(payload['created_at'] as String) ?? timestamp)
              : timestamp;
          final isArchived = (payload['is_archived'] as bool?) ?? false;
          await db.into(db.localPets).insertOnConflictUpdate(
                LocalPetsCompanion.insert(
                  id: petId,
                  homeId: petHomeId,
                  name: petName,
                  createdAt: petCreatedAt,
                  createdBy: petCreatedBy,
                  isArchived: Value(isArchived),
                ),
              );
          break;

        case 'pet_renamed':
          final petId = payload['id'] as String?;
          final newName = payload['name'] as String?;
          if (petId != null &&
              petId.isNotEmpty &&
              newName != null &&
              newName.trim().isNotEmpty) {
            await (db.update(db.localPets)..where((t) => t.id.equals(petId)))
                .write(
              LocalPetsCompanion(name: Value(newName.trim())),
            );
          }
          break;

        case 'pet_archived':
          final petId = payload['id'] as String?;
          if (petId != null && petId.isNotEmpty) {
            final isArchived = (payload['is_archived'] as bool?) ?? true;
            await (db.update(db.localPets)..where((t) => t.id.equals(petId)))
                .write(
              LocalPetsCompanion(isArchived: Value(isArchived)),
            );
          }
          break;

        case 'pet_tag_added':
          final tagId = payload['id'] as String?;
          final petId = payload['pet_id'] as String?;
          final recordKind = payload['record_kind'] as String?;
          final recordId = payload['record_id'] as String?;
          if (tagId == null ||
              tagId.isEmpty ||
              petId == null ||
              petId.isEmpty ||
              recordKind == null ||
              recordKind.isEmpty ||
              recordId == null ||
              recordId.isEmpty) {
            break;
          }
          final tagHomeId = (payload['home_id'] as String?) ?? homeId;
          final tagCreatedAt = payload['created_at'] != null
              ? (DateTime.tryParse(payload['created_at'] as String) ?? timestamp)
              : timestamp;
          await db.insertPetTagIfAbsent(
            LocalPetTagsCompanion.insert(
              id: tagId,
              homeId: tagHomeId,
              petId: petId,
              recordKind: recordKind,
              recordId: recordId,
              createdAt: tagCreatedAt,
            ),
          );
          break;

        case 'pet_tag_removed':
          final tagId = payload['id'] as String?;
          final petId = payload['pet_id'] as String?;
          final recordKind = payload['record_kind'] as String?;
          final recordId = payload['record_id'] as String?;
          if (petId != null &&
              petId.isNotEmpty &&
              recordKind != null &&
              recordKind.isNotEmpty &&
              recordId != null &&
              recordId.isNotEmpty) {
            await (db.delete(db.localPetTags)
                  ..where((t) =>
                      t.petId.equals(petId) &
                      t.recordKind.equals(recordKind) &
                      t.recordId.equals(recordId)))
                .go();
          } else if (tagId != null && tagId.isNotEmpty) {
            await (db.delete(db.localPetTags)
                  ..where((t) => t.id.equals(tagId)))
                .go();
          }
          break;

        // --- ACCOUNTS, CARDS & STATEMENT CHECKS (schema v18, `V3.5a`) ---
        case 'account_added':
        case 'account_updated':
        case 'account_stopped':
          final accId = (payload['id'] as String?)?.trim();
          final accHomeId = (payload['home_id'] as String?)?.trim().isNotEmpty ==
                  true
              ? (payload['home_id'] as String).trim()
              : homeId;
          if (accId == null || accId.isEmpty || accHomeId.isEmpty) {
            break;
          }

          final rawUpdatedAt =
              (payload['updated_at'] ?? payload['created_at']) as String?;
          final updatedAt =
              (rawUpdatedAt != null ? DateTime.tryParse(rawUpdatedAt) : null)
                      ?.toUtc() ??
                  timestamp.toUtc();
          final updatedBy =
              (payload['updated_by'] as String?)?.trim().isNotEmpty == true
                  ? (payload['updated_by'] as String).trim()
                  : ((payload['created_by'] as String?)?.trim().isNotEmpty ==
                          true
                      ? (payload['created_by'] as String).trim()
                      : authorId);

          final accTombId = accountTombstoneId(accId);
          final existingAccTomb = await db.getTombstone(accTombId);
          if (existingAccTomb != null) {
            final allowRestore = payload['restored_after_delete'] == true &&
                !isAccountBlockedByTombstone(
                  tombstoneDeletedAt: existingAccTomb.deletedAt,
                  incomingUpdatedAt: updatedAt,
                );
            final strictlyNewer = !isAccountBlockedByTombstone(
              tombstoneDeletedAt: existingAccTomb.deletedAt,
              incomingUpdatedAt: updatedAt,
            );
            if (!allowRestore && !strictlyNewer) {
              break;
            }
            await db.clearTombstone(accTombId);
          }

          final existingAcc = await db.getAccountById(accId);
          final accountRowWins = existingAcc == null ||
              shouldIncomingAccountWin(
                existingUpdatedAt: existingAcc.updatedAt,
                existingUpdatedBy: existingAcc.createdBy,
                incomingUpdatedAt: updatedAt,
                incomingUpdatedBy: updatedBy,
              );

          if (accountRowWins) {
            final kindRaw =
                (payload['kind'] as String?) ?? existingAcc?.kind;
            final resolvedKind = AccountKind.tryFromWire(kindRaw);
            if (resolvedKind == null) break;

            final rawNickname =
                (payload['nickname'] as String?) ?? existingAcc?.nickname ?? '';
            final cleanNickname = rawNickname.trim();
            if (cleanNickname.isEmpty) break;

            final rawLast4 =
                (payload['last4'] as String?) ?? existingAcc?.last4;
            // Enforce the strict four-digit rule (`0000`..`9999`) at the sync
            // projection boundary too (`V3.5a` item 1 & item 7).
            if (!isValidAccountLast4(rawLast4)) {
              break;
            }
            final cleanLast4 = rawLast4!.trim();

            final rawCreatedAt = payload['created_at'] as String?;
            final createdAt = existingAcc?.createdAt.toUtc() ??
                ((rawCreatedAt != null ? DateTime.tryParse(rawCreatedAt) : null)
                        ?.toUtc() ??
                    updatedAt);
            final createdBy = existingAcc?.createdBy ??
                ((payload['created_by'] as String?)?.trim().isNotEmpty == true
                    ? (payload['created_by'] as String).trim()
                    : authorId);
            final ownerUserId =
                (payload['owner_user_id'] as String?)?.trim().isNotEmpty == true
                    ? (payload['owner_user_id'] as String).trim()
                    : (existingAcc?.ownerUserId ?? createdBy);

            int? resolvedStatementDay;
            int? resolvedDueDay;
            int resolvedTopUpDay = kDefaultBankTopUpDay;

            if (resolvedKind == AccountKind.card) {
              final rawStmtDay = payload.containsKey('statement_day')
                  ? (payload['statement_day'] as num?)?.toInt()
                  : existingAcc?.statementDay;
              if (!isValidCardStatementDay(rawStmtDay)) break;
              resolvedStatementDay = rawStmtDay;

              final rawDueDay = payload.containsKey('due_day')
                  ? (payload['due_day'] as num?)?.toInt()
                  : existingAcc?.dueDay;
              if (!isValidCardDueDay(rawDueDay)) break;
              resolvedDueDay = rawDueDay;
              resolvedTopUpDay = existingAcc?.topUpDay ?? kDefaultBankTopUpDay;
            } else {
              final rawTopUp = payload.containsKey('top_up_day')
                  ? (payload['top_up_day'] as num?)?.toInt()
                  : existingAcc?.topUpDay;
              resolvedTopUpDay = isValidBankTopUpDay(rawTopUp)
                  ? rawTopUp!
                  : (existingAcc?.topUpDay ?? kDefaultBankTopUpDay);
            }

            DateTime? resolvedClosedAt = existingAcc?.closedAt;
            if (eventType == AccountEventTypes.accountStopped) {
              final rawClosed = payload['closed_at'] as String?;
              resolvedClosedAt =
                  (rawClosed != null ? DateTime.tryParse(rawClosed) : null)
                          ?.toUtc() ??
                      updatedAt;
            } else if (payload.containsKey('closed_at')) {
              final rawClosed = payload['closed_at'];
              resolvedClosedAt = rawClosed is String
                  ? DateTime.tryParse(rawClosed)?.toUtc()
                  : null;
            }

            // Schema v25 (`V3.21q`): Type, Note and Joint owner. A payload
            // from an older build has no such keys and keeps what is here.
            final v25 = readAccountV25Fields(
              payload,
              existingType: existingAcc?.accountType,
              existingNote: existingAcc?.accountNote,
              existingJoint: existingAcc?.isJoint,
            );

            await db.into(db.localAccounts).insertOnConflictUpdate(
                  LocalAccountsCompanion.insert(
                    id: accId,
                    homeId: accHomeId,
                    kind: resolvedKind.wireValue,
                    nickname: cleanNickname,
                    last4: cleanLast4,
                    ownerUserId: ownerUserId,
                    statementDay: Value(resolvedStatementDay),
                    dueDay: Value(resolvedDueDay),
                    topUpDay: Value(resolvedTopUpDay),
                    createdAt: createdAt,
                    createdBy: createdBy,
                    updatedAt: updatedAt,
                    closedAt: Value(resolvedClosedAt),
                    accountType: Value(v25.accountType),
                    accountNote: Value(v25.accountNote),
                    isJoint: Value(v25.isJoint),
                  ),
                );
          }

          final restoredChecks = payload['restored_checks'];
          if (restoredChecks is List) {
            for (final rawCheck in restoredChecks) {
              if (rawCheck is! Map) continue;
              await _applyStatementCheckUpsertPayload(
                payload: Map<String, dynamic>.from(rawCheck),
                fallbackAccountId: accId,
                timestamp: timestamp,
                authorId: authorId,
              );
            }
          }
          break;

        case 'account_deleted':
          final accId = (payload['id'] as String?)?.trim();
          if (accId == null || accId.isEmpty) break;

          final rawDeletedAt =
              (payload['deleted_at'] ?? payload['updated_at']) as String?;
          final deletedAt =
              (rawDeletedAt != null ? DateTime.tryParse(rawDeletedAt) : null)
                      ?.toUtc() ??
                  timestamp.toUtc();

          final existingAcc = await db.getAccountById(accId);
          if (!shouldAccountDeleteApply(
            existingUpdatedAt: existingAcc?.updatedAt,
            incomingDeletedAt: deletedAt,
          )) {
            break;
          }

          final accTombId = accountTombstoneId(accId);
          final existingTomb = await db.getTombstone(accTombId);
          final effectiveDeletedAt = (existingTomb != null &&
                  existingTomb.deletedAt.toUtc().isAfter(deletedAt))
              ? existingTomb.deletedAt.toUtc()
              : deletedAt;

          await db.recordTombstone(
            accTombId,
            'account',
            deletedAt: effectiveDeletedAt,
          );
          await (db.delete(db.localStatementChecks)
                ..where((t) => t.accountId.equals(accId)))
              .go();
          await (db.delete(db.localAccounts)
                ..where((t) => t.id.equals(accId)))
              .go();
          break;

        case 'statement_checked':
          await _applyStatementCheckUpsertPayload(
            payload: payload,
            timestamp: timestamp,
            authorId: authorId,
          );
          break;

        case 'statement_check_deleted':
          final chkAccId = (payload['account_id'] as String?)?.trim();
          final chkStatementOn = (payload['statement_on'] as String?)?.trim();
          if (chkAccId == null ||
              chkAccId.isEmpty ||
              chkStatementOn == null ||
              !isValidAccountDateKey(chkStatementOn)) {
            break;
          }

          final rawDeletedAt =
              (payload['deleted_at'] ?? payload['checked_at']) as String?;
          final deletedAt =
              (rawDeletedAt != null ? DateTime.tryParse(rawDeletedAt) : null)
                      ?.toUtc() ??
                  timestamp.toUtc();

          final existingCheck = await db.getStatementCheckByStatementOn(
            chkAccId,
            chkStatementOn,
          );
          if (!shouldStatementCheckDeleteApply(
            existingCheckedAt: existingCheck?.checkedAt,
            incomingDeletedAt: deletedAt,
          )) {
            break;
          }

          final chkTombId = statementCheckTombstoneId(chkAccId, chkStatementOn);
          final existingTomb = await db.getTombstone(chkTombId);
          final effectiveDeletedAt = (existingTomb != null &&
                  existingTomb.deletedAt.toUtc().isAfter(deletedAt))
              ? existingTomb.deletedAt.toUtc()
              : deletedAt;

          await db.recordTombstone(
            chkTombId,
            'statement_check',
            deletedAt: effectiveDeletedAt,
          );
          await (db.delete(db.localStatementChecks)
                ..where(
                  (t) =>
                      t.accountId.equals(chkAccId) &
                      t.statementOn.equals(chkStatementOn),
                ))
              .go();
          break;

        // --- V3 SAVINGS (schema v19, `V3.6a`) ---
        case 'saving_kind_upserted':
        case 'saving_kind_archived':
          await _applySavingKindPayload(
            homeId: homeId,
            eventType: eventType,
            payload: payload,
            timestamp: timestamp,
            authorId: authorId,
          );
          break;

        case 'saving_goal_added':
        case 'saving_goal_updated':
        case 'saving_goal_closed':
        case 'saving_goal_reached':
          await _applySavingGoalUpsertPayload(
            homeId: homeId,
            payload: payload,
            timestamp: timestamp,
            authorId: authorId,
          );
          break;

        case 'saving_goal_deleted':
          await _applySavingGoalDeletedPayload(
            payload: payload,
            timestamp: timestamp,
          );
          break;

        case 'saving_plan_upserted':
          await _applySavingPlanUpsertPayload(
            payload: payload,
            timestamp: timestamp,
            authorId: authorId,
          );
          break;

        case 'saving_plan_deleted':
          await _applySavingPlanDeletedPayload(
            payload: payload,
            timestamp: timestamp,
          );
          break;

        case 'saving_entry_upserted':
          await _applySavingEntryUpsertPayload(
            homeId: homeId,
            payload: payload,
            timestamp: timestamp,
            authorId: authorId,
          );
          break;

        case 'saving_entry_deleted':
          await _applySavingEntryDeletedPayload(
            payload: payload,
            timestamp: timestamp,
          );
          break;

        case 'saving_values_updated':
          final rawList = payload['values'];
          if (rawList is List) {
            for (final rawItem in rawList) {
              if (rawItem is! Map) continue;
              await _applySavingValueUpsertPayload(
                homeId: homeId,
                payload: Map<String, dynamic>.from(rawItem),
                timestamp: timestamp,
                authorId: authorId,
              );
            }
          } else {
            await _applySavingValueUpsertPayload(
              homeId: homeId,
              payload: payload,
              timestamp: timestamp,
              authorId: authorId,
            );
          }
          break;

        case 'saving_value_deleted':
          await _applySavingValueDeletedPayload(
            payload: payload,
            timestamp: timestamp,
          );
          break;

        case 'saving_bring_in_recorded':
          final rawKinds = payload['kinds'];
          if (rawKinds is List) {
            for (final rawKind in rawKinds) {
              if (rawKind is! Map) continue;
              await _applySavingKindPayload(
                homeId: homeId,
                eventType: SavingEventTypes.kindUpserted,
                payload: Map<String, dynamic>.from(rawKind),
                timestamp: timestamp,
                authorId: authorId,
              );
            }
          }
          final rawEntries = payload['entries'];
          if (rawEntries is List) {
            for (final rawEntry in rawEntries) {
              if (rawEntry is! Map) continue;
              await _applySavingEntryUpsertPayload(
                homeId: homeId,
                payload: Map<String, dynamic>.from(rawEntry),
                timestamp: timestamp,
                authorId: authorId,
              );
            }
          }
          final rawVals = payload['values'];
          if (rawVals is List) {
            for (final rawVal in rawVals) {
              if (rawVal is! Map) continue;
              await _applySavingValueUpsertPayload(
                homeId: homeId,
                payload: Map<String, dynamic>.from(rawVal),
                timestamp: timestamp,
                authorId: authorId,
              );
            }
          }
          break;

        case MoreEventTypes.moodEntrySaved:
        case MoreEventTypes.moodEntryWithdrawn:
        case MoreEventTypes.paperSaved:
        case MoreEventTypes.paperWithdrawn:
          final withdrawnFiles = <String>[];
          await applyMoreEvent(
            db,
            homeId: homeId,
            eventType: eventType,
            payload: payload,
            timestamp: timestamp,
            authorId: authorId,
            filesGone: withdrawnFiles,
          );
          // V3.18f / V3.18g: a paper's or a mood entry's files that came
          // before it are picked up now. V3.18h: a withdrawal deletes the
          // dropped files' bytes and starts the removal of stored copies.
          final kickFiles = onFileEvent;
          final filesRoot = moreFilesRoot;
          postCommit = () async {
            if (withdrawnFiles.isNotEmpty && filesRoot != null) {
              await _deleteMoreFiles(filesRoot, withdrawnFiles);
            }
            kickFiles?.call();
          };
          break;

        case MoreEventTypes.fileStored:
        case MoreEventTypes.fileRemoved:
        case MoreEventTypes.fileReceived:
          final gone = await applyMoreFileEvent(
            db,
            homeId: homeId,
            eventType: eventType,
            payload: payload,
            timestamp: timestamp,
          );
          final root = moreFilesRoot;
          final kick = onFileEvent;
          if (kick != null && eventType != MoreEventTypes.fileRemoved) {
            postCommit = () async => kick();
          }
          if (gone.isNotEmpty && root != null) {
            postCommit = () => _deleteMoreFiles(root, gone);
          }
          break;

        case TimeEventTypes.askCreated:
        case TimeEventTypes.askAnswered:
        case TimeEventTypes.askClosed:
        case TimeEventTypes.askDeleted:
        case TimeEventTypes.routineTickSet:
        case TimeEventTypes.routineTickCleared:
        case TimeEventTypes.routineSkipSet:
        case TimeEventTypes.routineSkipCleared:
        case TimeEventTypes.routineOwnerOverrideSet:
        case TimeEventTypes.routineOwnerOverrideCleared:
        case TimeEventTypes.habitRestDayUsed:
        case TimeEventTypes.habitRestDayCleared:
          await applyTimeEvent(
            db,
            homeId: homeId,
            eventType: eventType,
            payload: payload,
            timestamp: timestamp,
            authorId: authorId,
          );
          break;

        // --- HOME PHOTOS (V3.10d, order V3.11d) --- Files, not rows: after the commit.
        case HomePhotoEventTypes.set:
        case HomePhotoEventTypes.removed:
        case HomePhotoEventTypes.order:
          final store = homePhotoStore;
          if (store != null) {
            postCommit = () async {
              try {
                await store.applyInbound(
                  homeId: homeId,
                  eventType: eventType,
                  payload: payload,
                );
              } catch (_) {}
            };
          }
          break;

        // --- PRIVACY SWITCHES (`V3.20g`) ---
        case ShareGate.settingChangedEvent:
          final kind = ShareKind.fromWire(payload['kind']);
          final on = payload['on'];
          if (kind != null && on is bool) {
            postCommit = () =>
                PartnerShareStates.record(authorId, kind, on, timestamp);
          }
          break;

        // --- DELETE EVERYTHING ASKS (`V3.20i`) ---
        case DeleteAskEvents.asked:
        case DeleteAskEvents.answered:
        case DeleteAskEvents.cancelled:
          postCommit = () => (deleteAskStore ?? DeleteAskStore.shared).apply(
            eventType: eventType,
            payload: payload,
            authorId: authorId,
            at: timestamp,
          );
          break;

        default:
          // Unknown or custom event: silently accepted into event log
          break;
      }
    }
    return postCommit;
  }

  Future<({DateTime updatedAt, String updatedBy})?>
      _latestSubscriptionUpdatedMeta({
    required String homeId,
    required String subscriptionId,
    String? excludeEventId,
  }) async {
    final rows = await (db.select(db.localActivityEvents)
          ..where(
            (t) =>
                t.homeId.equals(homeId) &
                t.eventType.isIn(const [
                  'subscription_added',
                  'subscription_updated',
                ]),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
    ({DateTime updatedAt, String updatedBy})? best;
    for (final row in rows) {
      if (excludeEventId != null && row.id == excludeEventId) continue;
      try {
        final decoded = jsonDecode(row.payloadJson);
        if (decoded is! Map) continue;
        if (decoded['id'] != subscriptionId) continue;
        final rawAt = decoded['updated_at'] as String?;
        if (rawAt == null) continue;
        final parsedAt = DateTime.tryParse(rawAt)?.toUtc();
        if (parsedAt == null) continue;
        final by = (decoded['updated_by'] as String?)?.trim().isNotEmpty == true
            ? (decoded['updated_by'] as String).trim()
            : row.actorId;
        if (best == null ||
            shouldIncomingCommitmentWin(
              existingUpdatedAt: best.updatedAt,
              existingUpdatedBy: best.updatedBy,
              incomingUpdatedAt: parsedAt,
              incomingUpdatedBy: by,
            )) {
          best = (updatedAt: parsedAt, updatedBy: by);
        }
      } catch (_) {}
    }
    return best;
  }

  Future<void> _applyCommitmentPaymentUpsertPayload({
    required Map<String, dynamic> payload,
    String? fallbackSubscriptionId,
    required DateTime timestamp,
    required String authorId,
  }) async {
    final subId =
        (payload['subscription_id'] as String?) ?? fallbackSubscriptionId;
    final dueOn = payload['due_on'] as String?;
    final stateObj =
        CommitmentPaymentState.tryFromWire(payload['state'] as String?);
    if (subId == null ||
        subId.isEmpty ||
        dueOn == null ||
        !isValidCommitmentDateKey(dueOn) ||
        stateObj == null) {
      return;
    }

    // Never resurrect payments on a deleted parent subscription.
    if (await db.isTombstoned(subId)) return;

    final rawMarkedAt =
        (payload['marked_at'] ?? payload['updated_at']) as String?;
    final markedAt = (rawMarkedAt != null
                ? DateTime.tryParse(rawMarkedAt)
                : null)
            ?.toUtc() ??
        timestamp.toUtc();
    final markedBy =
        (payload['marked_by'] as String?)?.trim().isNotEmpty == true
            ? (payload['marked_by'] as String).trim()
            : authorId;

    final payTombId = commitmentPaymentTombstoneId(subId, dueOn);
    final existingTomb = await db.getTombstone(payTombId);
    if (existingTomb != null) {
      if (isCommitmentBlockedByTombstone(
        tombstoneDeletedAt: existingTomb.deletedAt,
        incomingUpdatedAt: markedAt,
      )) {
        return;
      }
      await db.clearTombstone(payTombId);
    }

    final existingRow = await db.getCommitmentPaymentByDueOn(subId, dueOn);
    if (existingRow != null &&
        !shouldIncomingCommitmentWin(
          existingUpdatedAt: existingRow.markedAt,
          existingUpdatedBy: existingRow.markedBy,
          incomingUpdatedAt: markedAt,
          incomingUpdatedBy: markedBy,
        )) {
      return;
    }

    final rawPaidOn = payload['paid_on'] as String?;
    final cleanPaidOn =
        (rawPaidOn != null && isValidCommitmentDateKey(rawPaidOn))
            ? rawPaidOn
            : null;
    final rawAmt = (payload['amount'] as num?)?.toDouble();
    final cleanAmt =
        (rawAmt != null && rawAmt.isFinite && rawAmt > 0) ? rawAmt : null;
    final sourceObj =
        CommitmentPaymentSource.tryFromWire(payload['source'] as String?) ??
            CommitmentPaymentSource.exact;
    final incomingId = (payload['id'] as String?)?.trim();
    final effectiveId = existingRow?.id ??
        ((incomingId != null && incomingId.isNotEmpty)
            ? incomingId
            : 'cp_${subId}_$dueOn');

    await db.into(db.localCommitmentPayments).insertOnConflictUpdate(
          LocalCommitmentPaymentsCompanion.insert(
            id: effectiveId,
            subscriptionId: subId,
            dueOn: dueOn,
            state: stateObj.wireValue,
            paidOn: Value(cleanPaidOn),
            amount: Value(cleanAmt),
            source: sourceObj.wireValue,
            markedBy: Value(markedBy),
            markedAt: markedAt,
          ),
        );
  }

  Future<void> _applyStatementCheckUpsertPayload({
    required Map<String, dynamic> payload,
    String? fallbackAccountId,
    required DateTime timestamp,
    required String authorId,
  }) async {
    final accountId =
        ((payload['account_id'] as String?) ?? fallbackAccountId)?.trim();
    final statementOn = (payload['statement_on'] as String?)?.trim();
    final cycleFrom = (payload['cycle_from'] as String?)?.trim();
    final cycleTo = (payload['cycle_to'] as String?)?.trim();
    final resultObj =
        StatementCheckResult.tryFromWire(payload['result'] as String?);

    if (accountId == null ||
        accountId.isEmpty ||
        statementOn == null ||
        !isValidAccountDateKey(statementOn) ||
        cycleFrom == null ||
        !isValidAccountDateKey(cycleFrom) ||
        cycleTo == null ||
        !isValidAccountDateKey(cycleTo) ||
        resultObj == null) {
      return;
    }

    final rawCheckedAt = payload['checked_at'] as String?;
    final checkedAt =
        (rawCheckedAt != null ? DateTime.tryParse(rawCheckedAt) : null)
                ?.toUtc() ??
            timestamp.toUtc();
    final checkedBy =
        (payload['checked_by'] as String?)?.trim().isNotEmpty == true
            ? (payload['checked_by'] as String).trim()
            : authorId;

    final parentTomb = await db.getTombstone(accountTombstoneId(accountId));
    if (parentTomb != null &&
        isAccountBlockedByTombstone(
          tombstoneDeletedAt: parentTomb.deletedAt,
          incomingUpdatedAt: checkedAt,
        )) {
      return;
    }

    final chkTombId = statementCheckTombstoneId(accountId, statementOn);
    final existingChkTomb = await db.getTombstone(chkTombId);
    if (existingChkTomb != null) {
      if (isStatementCheckBlockedByTombstone(
        tombstoneDeletedAt: existingChkTomb.deletedAt,
        incomingCheckedAt: checkedAt,
      )) {
        return;
      }
      await db.clearTombstone(chkTombId);
    }

    final existingRow = await db.getStatementCheckByStatementOn(
      accountId,
      statementOn,
    );
    if (existingRow != null &&
        !shouldIncomingStatementCheckWin(
          existingCheckedAt: existingRow.checkedAt,
          existingCheckedBy: existingRow.checkedBy,
          incomingCheckedAt: checkedAt,
          incomingCheckedBy: checkedBy,
        )) {
      return;
    }

    final rawTotal = (payload['cove_total'] as num?)?.toDouble() ?? 0.0;
    final cleanTotal = rawTotal.isFinite && rawTotal >= 0 ? rawTotal : 0.0;
    final spendCount = ((payload['spend_count'] as num?)?.toInt() ?? 0)
        .clamp(0, 1 << 30);
    final emiCount =
        ((payload['emi_count'] as num?)?.toInt() ?? 0).clamp(0, 1 << 30);
    final incomingId = (payload['id'] as String?)?.trim();
    final restoreExactId = payload['restore_exact_id'] == true;
    final payloadWasOffFixed = payload['was_off_fixed'] == true ||
        (incomingId != null && isStatementCheckOffFixedId(incomingId));

    if (existingRow != null) {
      final String nextId;
      if (restoreExactId && incomingId != null && incomingId.isNotEmpty) {
        nextId = incomingId;
      } else {
        final priorWasOff =
            existingRow.result == StatementCheckResult.off.wireValue ||
                isStatementCheckOffFixedId(existingRow.id);
        final markFixed = resultObj == StatementCheckResult.matches &&
            (priorWasOff || payloadWasOffFixed);
        if (markFixed && !isStatementCheckOffFixedId(existingRow.id)) {
          nextId = '$kStatementCheckOffFixedIdPrefix${existingRow.id}';
        } else {
          nextId = existingRow.id;
        }
      }

      await (db.update(db.localStatementChecks)
            ..where(
              (t) =>
                  t.accountId.equals(accountId) &
                  t.statementOn.equals(statementOn),
            ))
          .write(
            LocalStatementChecksCompanion(
              id: Value(nextId),
              cycleFrom: Value(cycleFrom),
              cycleTo: Value(cycleTo),
              coveTotal: Value(cleanTotal),
              spendCount: Value(spendCount),
              emiCount: Value(emiCount),
              result: Value(resultObj.wireValue),
              checkedAt: Value(checkedAt),
              checkedBy: Value(checkedBy),
            ),
          );
      return;
    }

    var effectiveId = (incomingId != null && incomingId.isNotEmpty)
        ? incomingId
        : 'sc_${accountId}_$statementOn';
    if (resultObj == StatementCheckResult.matches &&
        payloadWasOffFixed &&
        !isStatementCheckOffFixedId(effectiveId)) {
      effectiveId = '$kStatementCheckOffFixedIdPrefix$effectiveId';
    }

      await db.into(db.localStatementChecks).insertOnConflictUpdate(
            LocalStatementChecksCompanion.insert(
              id: effectiveId,
              accountId: accountId,
              statementOn: statementOn,
              cycleFrom: cycleFrom,
              cycleTo: cycleTo,
              coveTotal: cleanTotal,
              spendCount: spendCount,
              emiCount: emiCount,
              result: resultObj.wireValue,
              checkedAt: checkedAt,
              checkedBy: checkedBy,
            ),
          );
    }

  Future<({DateTime updatedAt, String updatedBy})?> _readSavingLwwMeta(
    String namespace,
    String id,
  ) async {
    final tomb = await db.getTombstone(savingLwwMetaKey(namespace, id));
    if (tomb == null) return null;
    final actor = tomb.entityType.startsWith(kSavingLwwEntityTypePrefix)
        ? tomb.entityType.substring(kSavingLwwEntityTypePrefix.length)
        : '';
    return (updatedAt: tomb.deletedAt.toUtc(), updatedBy: actor);
  }

  Future<void> _writeSavingLwwMeta(
    String namespace,
    String id, {
    required DateTime updatedAtUtc,
    required String updatedBy,
  }) async {
    await db.recordTombstone(
      savingLwwMetaKey(namespace, id),
      '$kSavingLwwEntityTypePrefix$updatedBy',
      deletedAt: updatedAtUtc.toUtc(),
    );
  }

  Future<void> _applySavingKindPayload({
    required String homeId,
    required String eventType,
    required Map<String, dynamic> payload,
    required DateTime timestamp,
    required String authorId,
  }) async {
    final kHomeId =
        (payload['home_id'] as String?)?.trim().isNotEmpty == true
            ? (payload['home_id'] as String).trim()
            : homeId;
    final key = (payload['key'] as String?)?.trim();
    if (kHomeId.isEmpty || key == null || key.isEmpty) return;

    final rawUpdatedAt =
        (payload['updated_at'] ?? payload['archived_at'] ?? payload['created_at'])
            as String?;
    final updatedAt =
        (rawUpdatedAt != null ? DateTime.tryParse(rawUpdatedAt) : null)
                ?.toUtc() ??
            timestamp.toUtc();
    final updatedBy =
        (payload['updated_by'] as String?)?.trim().isNotEmpty == true
            ? (payload['updated_by'] as String).trim()
            : ((payload['created_by'] as String?)?.trim().isNotEmpty == true
                ? (payload['created_by'] as String).trim()
                : authorId);

    final existing = await db.getSavingKindByKey(kHomeId, key);
    final lwwId = '$kHomeId:$key';
    final lwwMeta = await _readSavingLwwMeta('kind', lwwId);
    final existingAt =
        lwwMeta?.updatedAt ?? existing?.archivedAt ?? existing?.createdAt;
    final existingBy = lwwMeta?.updatedBy ?? existing?.createdBy;

    if (existing != null &&
        !shouldIncomingSavingWin(
          existingUpdatedAt: existingAt,
          existingUpdatedBy: existingBy,
          incomingUpdatedAt: updatedAt,
          incomingUpdatedBy: updatedBy,
        )) {
      return;
    }

    final builtIn = BuiltInSavingKind.tryFromKey(key);
    final rawName =
        (payload['name'] as String?)?.trim() ?? existing?.name ?? '';
    final resolvedName = rawName.isNotEmpty
        ? rawName
        : (builtIn?.defaultName ?? key);

    double? resolvedRate = existing?.ratePct;
    if (payload.containsKey('rate_pct')) {
      final rawRate = (payload['rate_pct'] as num?)?.toDouble();
      if (rawRate == null) {
        resolvedRate = null;
      } else if (rawRate.isFinite && rawRate > 0 && rawRate <= 100) {
        resolvedRate = (rawRate * 10000.0).round() / 10000.0;
      } else {
        return;
      }
    }

    DateTime? resolvedArchivedAt = existing?.archivedAt;
    if (eventType == SavingEventTypes.kindArchived) {
      final rawArch = payload['archived_at'] as String?;
      resolvedArchivedAt =
          (rawArch != null ? DateTime.tryParse(rawArch) : null)?.toUtc() ??
              updatedAt;
    } else if (payload.containsKey('archived_at')) {
      final rawArch = payload['archived_at'] as String?;
      resolvedArchivedAt =
          rawArch != null ? DateTime.tryParse(rawArch)?.toUtc() : null;
    }

    final rawCreatedAt = payload['created_at'] as String?;
    final createdAt = existing?.createdAt.toUtc() ??
        ((rawCreatedAt != null ? DateTime.tryParse(rawCreatedAt) : null)
                ?.toUtc() ??
            updatedAt);
    final createdBy = existing?.createdBy ??
        ((payload['created_by'] as String?)?.trim().isNotEmpty == true
            ? (payload['created_by'] as String).trim()
            : authorId);
    final resolvedId = existing?.id ??
        ((payload['id'] as String?)?.trim().isNotEmpty == true
            ? (payload['id'] as String).trim()
            : (builtIn != null
                ? builtInSavingKindRowId(kHomeId, key)
                : key));

    await db.into(db.localSavingKinds).insertOnConflictUpdate(
          LocalSavingKindsCompanion.insert(
            id: resolvedId,
            homeId: kHomeId,
            key: key,
            name: resolvedName,
            ratePct: Value(resolvedRate),
            createdAt: createdAt,
            createdBy: createdBy,
            archivedAt: Value(resolvedArchivedAt),
          ),
        );
    await _writeSavingLwwMeta(
      'kind',
      lwwId,
      updatedAtUtc: updatedAt,
      updatedBy: updatedBy,
    );
  }

  Future<void> _applySavingGoalUpsertPayload({
    required String homeId,
    required Map<String, dynamic> payload,
    required DateTime timestamp,
    required String authorId,
  }) async {
    final goalId = (payload['id'] as String?)?.trim();
    final gHomeId =
        (payload['home_id'] as String?)?.trim().isNotEmpty == true
            ? (payload['home_id'] as String).trim()
            : homeId;
    if (goalId == null || goalId.isEmpty || gHomeId.isEmpty) return;

    final rawUpdatedAt =
        (payload['updated_at'] ?? payload['created_at']) as String?;
    final updatedAt =
        (rawUpdatedAt != null ? DateTime.tryParse(rawUpdatedAt) : null)
                ?.toUtc() ??
            timestamp.toUtc();
    final updatedBy =
        (payload['updated_by'] as String?)?.trim().isNotEmpty == true
            ? (payload['updated_by'] as String).trim()
            : ((payload['created_by'] as String?)?.trim().isNotEmpty == true
                ? (payload['created_by'] as String).trim()
                : authorId);

    final tombId = savingGoalTombstoneId(goalId);
    final existingTomb = await db.getTombstone(tombId);
    if (existingTomb != null) {
      final strictlyNewer = !isSavingBlockedByTombstone(
        tombstoneDeletedAt: existingTomb.deletedAt,
        incomingUpdatedAt: updatedAt,
      );
      if (!strictlyNewer) return;
      await db.clearTombstone(tombId);
    }

    final existing = await db.getSavingGoalById(goalId);
    final lwwMeta = await _readSavingLwwMeta('goal', goalId);
    if (existing != null &&
        !shouldIncomingSavingWin(
          existingUpdatedAt: existing.updatedAt,
          existingUpdatedBy: lwwMeta?.updatedBy ?? existing.createdBy,
          incomingUpdatedAt: updatedAt,
          incomingUpdatedBy: updatedBy,
        )) {
      return;
    }

    final rawName =
        (payload['name'] as String?)?.trim() ?? existing?.name ?? '';
    if (rawName.isEmpty) return;

    final rawTarget =
        (payload['target_amount'] as num?)?.toDouble() ?? existing?.targetAmount;
    if (rawTarget == null ||
        !rawTarget.isFinite ||
        savingAmountInPaise(rawTarget) <= 0) {
      return;
    }
    final cleanTarget = paiseToSavingRupees(savingAmountInPaise(rawTarget));

    String? resolvedTargetMonth = existing?.targetMonth;
    if (payload.containsKey('target_month')) {
      final rawTm = (payload['target_month'] as String?)?.trim();
      if (rawTm == null || rawTm.isEmpty) {
        resolvedTargetMonth = null;
      } else if (isValidSavingMonthKey(rawTm)) {
        resolvedTargetMonth = rawTm;
      } else {
        return;
      }
    }

    final resolvedPutInBy = SavingPutInBy.fromWire(
      (payload['put_in_by'] as String?) ?? existing?.putInBy,
    );
    final resolvedIsEf = (payload['is_emergency_fund'] as bool?) ??
        existing?.isEmergencyFund ??
        false;

    final rawStartedOn =
        (payload['started_on'] as String?)?.trim() ?? existing?.startedOn;
    if (rawStartedOn == null || !isValidSavingDateKey(rawStartedOn)) return;

    final resolvedNote = payload.containsKey('note')
        ? ((payload['note'] as String?)?.trim().isNotEmpty == true
            ? (payload['note'] as String).trim()
            : null)
        : existing?.note;

    String? resolvedReachedOn = existing?.reachedOn;
    if (payload.containsKey('reached_on')) {
      final rawR = (payload['reached_on'] as String?)?.trim();
      resolvedReachedOn =
          (rawR != null && isValidSavingDateKey(rawR)) ? rawR : null;
    }

    String? resolvedUsedOn = existing?.usedOn;
    if (payload.containsKey('used_on')) {
      final rawU = (payload['used_on'] as String?)?.trim();
      resolvedUsedOn =
          (rawU != null && isValidSavingDateKey(rawU)) ? rawU : null;
    }

    DateTime? resolvedClosedAt = existing?.closedAt;
    if (payload.containsKey('closed_at')) {
      final rawC = payload['closed_at'] as String?;
      resolvedClosedAt = rawC != null ? DateTime.tryParse(rawC)?.toUtc() : null;
    }

    final rawCreatedAt = payload['created_at'] as String?;
    final createdAt = existing?.createdAt.toUtc() ??
        ((rawCreatedAt != null ? DateTime.tryParse(rawCreatedAt) : null)
                ?.toUtc() ??
            updatedAt);
    final createdBy = existing?.createdBy ??
        ((payload['created_by'] as String?)?.trim().isNotEmpty == true
            ? (payload['created_by'] as String).trim()
            : authorId);

    await db.into(db.localSavingGoals).insertOnConflictUpdate(
          LocalSavingGoalsCompanion.insert(
            id: goalId,
            homeId: gHomeId,
            name: rawName,
            targetAmount: cleanTarget,
            targetMonth: Value(resolvedTargetMonth),
            putInBy: Value(resolvedPutInBy.wireValue),
            isEmergencyFund: Value(resolvedIsEf),
            startedOn: rawStartedOn,
            note: Value(resolvedNote),
            reachedOn: Value(resolvedReachedOn),
            usedOn: Value(resolvedUsedOn),
            closedAt: Value(resolvedClosedAt),
            createdAt: createdAt,
            createdBy: createdBy,
            updatedAt: updatedAt,
          ),
        );
    await _writeSavingLwwMeta(
      'goal',
      goalId,
      updatedAtUtc: updatedAt,
      updatedBy: updatedBy,
    );
  }

  Future<void> _applySavingGoalDeletedPayload({
    required Map<String, dynamic> payload,
    required DateTime timestamp,
  }) async {
    final goalId = (payload['id'] as String?)?.trim();
    if (goalId == null || goalId.isEmpty) return;

    final rawDeletedAt =
        (payload['deleted_at'] ?? payload['updated_at']) as String?;
    final deletedAt =
        (rawDeletedAt != null ? DateTime.tryParse(rawDeletedAt) : null)
                ?.toUtc() ??
            timestamp.toUtc();

    final existing = await db.getSavingGoalById(goalId);
    if (!shouldSavingDeleteApply(
      existingUpdatedAt: existing?.updatedAt,
      incomingDeletedAt: deletedAt,
    )) {
      return;
    }

    final tombId = savingGoalTombstoneId(goalId);
    final existingTomb = await db.getTombstone(tombId);
    final effectiveDeletedAt = (existingTomb != null &&
            existingTomb.deletedAt.toUtc().isAfter(deletedAt))
        ? existingTomb.deletedAt.toUtc()
        : deletedAt;

    await db.recordTombstone(tombId, 'saving_goal', deletedAt: effectiveDeletedAt);
    await (db.delete(db.localSavingGoals)..where((t) => t.id.equals(goalId)))
        .go();
  }

  Future<void> _applySavingPlanUpsertPayload({
    required Map<String, dynamic> payload,
    required DateTime timestamp,
    required String authorId,
  }) async {
    final subId = (payload['subscription_id'] as String?)?.trim();
    if (subId == null || subId.isEmpty) return;

    final rawUpdatedAt = payload['updated_at'] as String?;
    final updatedAt =
        (rawUpdatedAt != null ? DateTime.tryParse(rawUpdatedAt) : null)
                ?.toUtc() ??
            timestamp.toUtc();
    final updatedBy =
        (payload['updated_by'] as String?)?.trim().isNotEmpty == true
            ? (payload['updated_by'] as String).trim()
            : authorId;

    // Never resurrect a plan for a deleted parent subscription.
    final parentSubTomb = await db.getTombstone(subId);
    if (parentSubTomb != null &&
        isSavingBlockedByTombstone(
          tombstoneDeletedAt: parentSubTomb.deletedAt,
          incomingUpdatedAt: updatedAt,
        )) {
      return;
    }

    final planTombId = savingPlanTombstoneId(subId);
    final existingPlanTomb = await db.getTombstone(planTombId);
    if (existingPlanTomb != null) {
      if (isSavingBlockedByTombstone(
        tombstoneDeletedAt: existingPlanTomb.deletedAt,
        incomingUpdatedAt: updatedAt,
      )) {
        return;
      }
      await db.clearTombstone(planTombId);
    }

    final existing = await db.getSavingPlanBySubscriptionId(subId);
    final lwwMeta = await _readSavingLwwMeta('plan', subId);
    if (existing != null &&
        lwwMeta != null &&
        !shouldIncomingSavingWin(
          existingUpdatedAt: lwwMeta.updatedAt,
          existingUpdatedBy: lwwMeta.updatedBy,
          incomingUpdatedAt: updatedAt,
          incomingUpdatedBy: updatedBy,
        )) {
      return;
    }

    final kindKey =
        (payload['kind_key'] as String?)?.trim() ?? existing?.kindKey ?? '';
    if (kindKey.isEmpty) return;

    final startsOn =
        (payload['starts_on'] as String?)?.trim() ?? existing?.startsOn;
    if (startsOn == null || !isValidSavingDateKey(startsOn)) return;

    // Enforce the strict four-digit folio rule (`^\d{4}$` or `null`) at the
    // sync projection boundary (`V3.6a` items 1 & 6).
    String? resolvedFolio = existing?.folio;
    if (payload.containsKey('folio')) {
      final rawFolio = (payload['folio'] as String?)?.trim();
      if (rawFolio == null || rawFolio.isEmpty) {
        resolvedFolio = null;
      } else if (isValidSavingFolioLast4(rawFolio)) {
        resolvedFolio = rawFolio;
      } else {
        return;
      }
    }

    final resolvedHeldWith = payload.containsKey('held_with')
        ? ((payload['held_with'] as String?)?.trim() ?? '')
        : (existing?.heldWith ?? '');
    final resolvedGoalRef = payload.containsKey('goal_ref')
        ? ((payload['goal_ref'] as String?)?.trim().isNotEmpty == true
            ? (payload['goal_ref'] as String).trim()
            : null)
        : existing?.goalRef;
    final resolvedHow = SavingHowItGoesIn.fromWire(
      (payload['how_it_goes_in'] as String?) ?? existing?.howItGoesIn,
    );
    final resolvedFundName = payload.containsKey('fund_name')
        ? ((payload['fund_name'] as String?)?.trim() ?? '')
        : (existing?.fundName ?? '');
    final resolvedWho = SavingPutInBy.fromWire(
      (payload['who_puts_in'] as String?) ?? existing?.whoPutsIn,
    );

    await db.into(db.localSavingPlans).insertOnConflictUpdate(
          LocalSavingPlansCompanion.insert(
            subscriptionId: subId,
            kindKey: kindKey,
            heldWith: Value(resolvedHeldWith),
            goalRef: Value(resolvedGoalRef),
            howItGoesIn: Value(resolvedHow.wireValue),
            startsOn: startsOn,
            fundName: Value(resolvedFundName),
            folio: Value(resolvedFolio),
            whoPutsIn: Value(resolvedWho.wireValue),
          ),
        );
    await _writeSavingLwwMeta(
      'plan',
      subId,
      updatedAtUtc: updatedAt,
      updatedBy: updatedBy,
    );
  }

  Future<void> _applySavingPlanDeletedPayload({
    required Map<String, dynamic> payload,
    required DateTime timestamp,
  }) async {
    final subId = (payload['subscription_id'] as String?)?.trim();
    if (subId == null || subId.isEmpty) return;

    final rawDeletedAt =
        (payload['deleted_at'] ?? payload['updated_at']) as String?;
    final deletedAt =
        (rawDeletedAt != null ? DateTime.tryParse(rawDeletedAt) : null)
                ?.toUtc() ??
            timestamp.toUtc();

    final lwwMeta = await _readSavingLwwMeta('plan', subId);
    if (!shouldSavingDeleteApply(
      existingUpdatedAt: lwwMeta?.updatedAt,
      incomingDeletedAt: deletedAt,
    )) {
      return;
    }

    final tombId = savingPlanTombstoneId(subId);
    final existingTomb = await db.getTombstone(tombId);
    final effectiveDeletedAt = (existingTomb != null &&
            existingTomb.deletedAt.toUtc().isAfter(deletedAt))
        ? existingTomb.deletedAt.toUtc()
        : deletedAt;

    await db.recordTombstone(tombId, 'saving_plan', deletedAt: effectiveDeletedAt);
    await (db.delete(db.localSavingPlans)
          ..where((t) => t.subscriptionId.equals(subId)))
        .go();
  }

  Future<void> _applySavingEntryUpsertPayload({
    required String homeId,
    required Map<String, dynamic> payload,
    required DateTime timestamp,
    required String authorId,
  }) async {
    final incomingId = (payload['id'] as String?)?.trim();
    final eHomeId =
        (payload['home_id'] as String?)?.trim().isNotEmpty == true
            ? (payload['home_id'] as String).trim()
            : homeId;
    final sourceObj =
        SavingEntrySource.tryFromWire(payload['source'] as String?);
    if (incomingId == null ||
        incomingId.isEmpty ||
        eHomeId.isEmpty ||
        sourceObj == null) {
      return;
    }

    final rawUpdatedAt =
        (payload['updated_at'] ?? payload['created_at']) as String?;
    final updatedAt =
        (rawUpdatedAt != null ? DateTime.tryParse(rawUpdatedAt) : null)
                ?.toUtc() ??
            timestamp.toUtc();
    final updatedBy =
        (payload['updated_by'] as String?)?.trim().isNotEmpty == true
            ? (payload['updated_by'] as String).trim()
            : ((payload['created_by'] as String?)?.trim().isNotEmpty == true
                ? (payload['created_by'] as String).trim()
                : authorId);

    String? cleanSubRef = (payload['subscription_ref'] as String?)?.trim();
    if (cleanSubRef != null && cleanSubRef.isEmpty) cleanSubRef = null;
    String? cleanDueOn = (payload['due_on'] as String?)?.trim();
    if (cleanDueOn != null && cleanDueOn.isEmpty) cleanDueOn = null;

    if (sourceObj == SavingEntrySource.sip) {
      if (cleanSubRef == null ||
          cleanDueOn == null ||
          !isValidSavingDateKey(cleanDueOn)) {
        return;
      }
      if (await db.isTombstoned(cleanSubRef)) return;
    } else {
      cleanSubRef = null;
      cleanDueOn = null;
    }

    final entryTomb = await db.getTombstone(savingEntryTombstoneId(incomingId));
    if (entryTomb != null) {
      if (isSavingBlockedByTombstone(
        tombstoneDeletedAt: entryTomb.deletedAt,
        incomingUpdatedAt: updatedAt,
      )) {
        return;
      }
      await db.clearTombstone(entryTomb.id);
    }

    if (cleanSubRef != null && cleanDueOn != null) {
      final sipTomb = await db.getTombstone(
        savingSipInstalmentEntryTombstoneId(cleanSubRef, cleanDueOn),
      );
      if (sipTomb != null) {
        if (isSavingBlockedByTombstone(
          tombstoneDeletedAt: sipTomb.deletedAt,
          incomingUpdatedAt: updatedAt,
        )) {
          return;
        }
        await db.clearTombstone(sipTomb.id);
      }
    }

    final existingById = await db.getSavingEntryById(incomingId);
    final existingBySip = (cleanSubRef != null && cleanDueOn != null)
        ? await db.getSavingEntryBySipDueOn(cleanSubRef, cleanDueOn)
        : null;
    final existing = existingBySip ?? existingById;

    if (existing != null) {
      final lwwMeta = await _readSavingLwwMeta('entry', existing.id);
      if (!shouldIncomingSavingWin(
        existingUpdatedAt: lwwMeta?.updatedAt ?? existing.createdAt,
        existingUpdatedBy: lwwMeta?.updatedBy ?? existing.createdBy,
        incomingUpdatedAt: updatedAt,
        incomingUpdatedBy: updatedBy,
      )) {
        return;
      }
    }

    final kindKey =
        (payload['kind_key'] as String?)?.trim() ?? existing?.kindKey ?? '';
    if (kindKey.isEmpty) return;

    final rawAmount =
        (payload['amount'] as num?)?.toDouble() ?? existing?.amount;
    if (rawAmount == null || !rawAmount.isFinite) return;
    final amtPaise = savingAmountInPaise(rawAmount);
    if (sourceObj == SavingEntrySource.used) {
      if (amtPaise >= 0) return;
    } else {
      if (amtPaise <= 0) return;
    }
    final cleanAmount = paiseToSavingRupees(amtPaise);

    final onDate =
        (payload['on_date'] as String?)?.trim() ?? existing?.onDate;
    if (onDate == null || !isValidSavingDateKey(onDate)) return;

    String? cleanMaturesOn = existing?.maturesOn;
    if (payload.containsKey('matures_on')) {
      final rawMat = (payload['matures_on'] as String?)?.trim();
      if (rawMat == null || rawMat.isEmpty) {
        cleanMaturesOn = null;
      } else if (isValidSavingDateKey(rawMat)) {
        cleanMaturesOn = rawMat;
      } else {
        return;
      }
    }

    final resolvedHeldWith = payload.containsKey('held_with')
        ? ((payload['held_with'] as String?)?.trim() ?? '')
        : (existing?.heldWith ?? '');
    final resolvedAccountRef = payload.containsKey('account_ref')
        ? ((payload['account_ref'] as String?)?.trim().isNotEmpty == true
            ? (payload['account_ref'] as String).trim()
            : null)
        : existing?.accountRef;
    final resolvedGoalRef = payload.containsKey('goal_ref')
        ? ((payload['goal_ref'] as String?)?.trim().isNotEmpty == true
            ? (payload['goal_ref'] as String).trim()
            : null)
        : existing?.goalRef;
    final resolvedPutInBy = SavingPutInBy.fromWire(
      (payload['put_in_by'] as String?) ?? existing?.putInBy,
    );
    final resolvedNote = payload.containsKey('note')
        ? ((payload['note'] as String?)?.trim().isNotEmpty == true
            ? (payload['note'] as String).trim()
            : null)
        : existing?.note;

    final rawCreatedAt = payload['created_at'] as String?;
    final createdAt = existing?.createdAt.toUtc() ??
        ((rawCreatedAt != null ? DateTime.tryParse(rawCreatedAt) : null)
                ?.toUtc() ??
            updatedAt);
    final createdBy = existing?.createdBy ??
        ((payload['created_by'] as String?)?.trim().isNotEmpty == true
            ? (payload['created_by'] as String).trim()
            : authorId);

    // Preserve the existing primary key when merging two concurrent SIP put-in
    // ticks on `(subscription_ref, due_on)`.
    final effectiveId = existing?.id ?? incomingId;
    if (existingById != null &&
        existingBySip != null &&
        existingById.id != existingBySip.id) {
      await (db.delete(db.localSavingEntries)
            ..where((t) => t.id.equals(existingById.id)))
          .go();
    }

    await db.into(db.localSavingEntries).insertOnConflictUpdate(
          LocalSavingEntriesCompanion.insert(
            id: effectiveId,
            homeId: eHomeId,
            kindKey: kindKey,
            heldWith: Value(resolvedHeldWith),
            amount: cleanAmount,
            onDate: onDate,
            source: sourceObj.wireValue,
            subscriptionRef: Value(cleanSubRef),
            dueOn: Value(cleanDueOn),
            accountRef: Value(resolvedAccountRef),
            goalRef: Value(resolvedGoalRef),
            putInBy: Value(resolvedPutInBy.wireValue),
            maturesOn: Value(cleanMaturesOn),
            note: Value(resolvedNote),
            createdAt: createdAt,
            createdBy: createdBy,
          ),
        );
    await _writeSavingLwwMeta(
      'entry',
      effectiveId,
      updatedAtUtc: updatedAt,
      updatedBy: updatedBy,
    );
  }

  Future<void> _applySavingEntryDeletedPayload({
    required Map<String, dynamic> payload,
    required DateTime timestamp,
  }) async {
    final entryId = (payload['id'] as String?)?.trim();
    final subRef = (payload['subscription_ref'] as String?)?.trim();
    final dueOn = (payload['due_on'] as String?)?.trim();

    final rawDeletedAt =
        (payload['deleted_at'] ?? payload['updated_at']) as String?;
    final deletedAt =
        (rawDeletedAt != null ? DateTime.tryParse(rawDeletedAt) : null)
                ?.toUtc() ??
            timestamp.toUtc();

    LocalSavingEntry? existing;
    if (entryId != null && entryId.isNotEmpty) {
      existing = await db.getSavingEntryById(entryId);
    }
    if (existing == null &&
        subRef != null &&
        subRef.isNotEmpty &&
        dueOn != null &&
        dueOn.isNotEmpty) {
      existing = await db.getSavingEntryBySipDueOn(subRef, dueOn);
    }

    if (existing != null) {
      final lwwMeta = await _readSavingLwwMeta('entry', existing.id);
      if (!shouldSavingDeleteApply(
        existingUpdatedAt: lwwMeta?.updatedAt ?? existing.createdAt,
        incomingDeletedAt: deletedAt,
      )) {
        return;
      }
    }

    final targetId = existing?.id ?? entryId;
    if (targetId != null && targetId.isNotEmpty) {
      final tombId = savingEntryTombstoneId(targetId);
      final existingTomb = await db.getTombstone(tombId);
      final effectiveDeletedAt = (existingTomb != null &&
              existingTomb.deletedAt.toUtc().isAfter(deletedAt))
          ? existingTomb.deletedAt.toUtc()
          : deletedAt;
      await db.recordTombstone(
        tombId,
        'saving_entry',
        deletedAt: effectiveDeletedAt,
      );
      await (db.delete(db.localSavingEntries)
            ..where((t) => t.id.equals(targetId)))
          .go();
    }

    final effectiveSubRef = existing?.subscriptionRef ?? subRef;
    final effectiveDueOn = existing?.dueOn ?? dueOn;
    if (effectiveSubRef != null &&
        effectiveSubRef.isNotEmpty &&
        effectiveDueOn != null &&
        isValidSavingDateKey(effectiveDueOn)) {
      final sipTombId = savingSipInstalmentEntryTombstoneId(
        effectiveSubRef,
        effectiveDueOn,
      );
      final existingTomb = await db.getTombstone(sipTombId);
      final effectiveDeletedAt = (existingTomb != null &&
              existingTomb.deletedAt.toUtc().isAfter(deletedAt))
          ? existingTomb.deletedAt.toUtc()
          : deletedAt;
      await db.recordTombstone(
        sipTombId,
        'saving_entry_sip',
        deletedAt: effectiveDeletedAt,
      );
      await (db.delete(db.localSavingEntries)
            ..where(
              (t) =>
                  t.subscriptionRef.equals(effectiveSubRef) &
                  t.dueOn.equals(effectiveDueOn),
            ))
          .go();
    }
  }

  Future<void> _applySavingValueUpsertPayload({
    required String homeId,
    required Map<String, dynamic> payload,
    required DateTime timestamp,
    required String authorId,
  }) async {
    final valId = (payload['id'] as String?)?.trim();
    final vHomeId =
        (payload['home_id'] as String?)?.trim().isNotEmpty == true
            ? (payload['home_id'] as String).trim()
            : homeId;
    final kindKey = (payload['kind_key'] as String?)?.trim();
    final asOn = (payload['as_on'] as String?)?.trim();
    if (valId == null ||
        valId.isEmpty ||
        vHomeId.isEmpty ||
        kindKey == null ||
        kindKey.isEmpty ||
        asOn == null ||
        !isValidSavingDateKey(asOn)) {
      return;
    }

    final rawWorth = (payload['worth'] as num?)?.toDouble();
    if (rawWorth == null ||
        !rawWorth.isFinite ||
        savingAmountInPaise(rawWorth) <= 0) {
      return;
    }
    final cleanWorth = paiseToSavingRupees(savingAmountInPaise(rawWorth));

    final rawUpdatedAt =
        (payload['updated_at'] ?? payload['created_at']) as String?;
    final updatedAt =
        (rawUpdatedAt != null ? DateTime.tryParse(rawUpdatedAt) : null)
                ?.toUtc() ??
            timestamp.toUtc();
    final updatedBy =
        (payload['updated_by'] as String?)?.trim().isNotEmpty == true
            ? (payload['updated_by'] as String).trim()
            : ((payload['created_by'] as String?)?.trim().isNotEmpty == true
                ? (payload['created_by'] as String).trim()
                : authorId);

    final tombId = savingValueTombstoneId(valId);
    final existingTomb = await db.getTombstone(tombId);
    if (existingTomb != null) {
      if (isSavingBlockedByTombstone(
        tombstoneDeletedAt: existingTomb.deletedAt,
        incomingUpdatedAt: updatedAt,
      )) {
        return;
      }
      await db.clearTombstone(tombId);
    }

    final existing = await db.getSavingValueById(valId);
    final lwwMeta = await _readSavingLwwMeta('value', valId);
    if (existing != null &&
        !shouldIncomingSavingWin(
          existingUpdatedAt: lwwMeta?.updatedAt ?? existing.createdAt,
          existingUpdatedBy: lwwMeta?.updatedBy ?? existing.createdBy,
          incomingUpdatedAt: updatedAt,
          incomingUpdatedBy: updatedBy,
        )) {
      return;
    }

    final rawCreatedAt = payload['created_at'] as String?;
    final createdAt = existing?.createdAt.toUtc() ??
        ((rawCreatedAt != null ? DateTime.tryParse(rawCreatedAt) : null)
                ?.toUtc() ??
            updatedAt);
    final createdBy = existing?.createdBy ??
        ((payload['created_by'] as String?)?.trim().isNotEmpty == true
            ? (payload['created_by'] as String).trim()
            : authorId);

    await db.into(db.localSavingValues).insertOnConflictUpdate(
          LocalSavingValuesCompanion.insert(
            id: valId,
            homeId: vHomeId,
            kindKey: kindKey,
            worth: cleanWorth,
            asOn: asOn,
            createdAt: createdAt,
            createdBy: createdBy,
          ),
        );
    await _writeSavingLwwMeta(
      'value',
      valId,
      updatedAtUtc: updatedAt,
      updatedBy: updatedBy,
    );
  }

  Future<void> _applySavingValueDeletedPayload({
    required Map<String, dynamic> payload,
    required DateTime timestamp,
  }) async {
    final valId = (payload['id'] as String?)?.trim();
    if (valId == null || valId.isEmpty) return;

    final rawDeletedAt =
        (payload['deleted_at'] ?? payload['updated_at']) as String?;
    final deletedAt =
        (rawDeletedAt != null ? DateTime.tryParse(rawDeletedAt) : null)
                ?.toUtc() ??
            timestamp.toUtc();

    final existing = await db.getSavingValueById(valId);
    final lwwMeta = await _readSavingLwwMeta('value', valId);
    if (!shouldSavingDeleteApply(
      existingUpdatedAt: lwwMeta?.updatedAt ?? existing?.createdAt,
      incomingDeletedAt: deletedAt,
    )) {
      return;
    }

    final tombId = savingValueTombstoneId(valId);
    final existingTomb = await db.getTombstone(tombId);
    final effectiveDeletedAt = (existingTomb != null &&
            existingTomb.deletedAt.toUtc().isAfter(deletedAt))
        ? existingTomb.deletedAt.toUtc()
        : deletedAt;

    await db.recordTombstone(
      tombId,
      'saving_value',
      deletedAt: effectiveDeletedAt,
    );
    await (db.delete(db.localSavingValues)..where((t) => t.id.equals(valId)))
        .go();
  }

  /// Deletes files under the private root by their relative paths; quiet.
  static Future<void> _deleteMoreFiles(
    MoreFilesRoot root,
    List<String> paths,
  ) async {
    try {
      final dir = await root();
      if (dir == null) return;
      for (final raw in paths) {
        final rel = safeMoreRelativePath(raw);
        if (rel == null) continue;
        final f = moreFileAt(dir, rel);
        if (await f.exists()) await f.delete();
      }
    } catch (_) {}
  }

  @override
  Future<void> clearAll() async {
    await db.transaction(() async {
      await db.delete(db.localSavingValues).go();
      await db.delete(db.localSavingEntries).go();
      await db.delete(db.localSavingPlans).go();
      await db.delete(db.localSavingGoals).go();
      await db.delete(db.localSavingKinds).go();
      await db.delete(db.localStatementChecks).go();
      await db.delete(db.localAccounts).go();
      await db.delete(db.localCommitmentPayments).go();
      await db.delete(db.localMoneyDateMarks).go();
      await db.delete(db.localPayAllocations).go();
      await db.delete(db.localIncomeReceipts).go();
      await db.delete(db.localIncomeAmounts).go();
      await db.delete(db.localIncomes).go();
      await db.delete(db.localBudgetMonths).go();
      await db.delete(db.localPetTags).go();
      await db.delete(db.localPets).go();
      await db.delete(db.localCalendarEvents).go();
      await db.delete(db.localHabitCheckins).go();
      await db.delete(db.localHabits).go();
      await db.delete(db.localExpenses).go();
      await db.delete(db.localSubscriptions).go();
      await db.delete(db.localListItems).go();
      await db.delete(db.localLists).go();
      await db.delete(db.localHomes).go();
      await db.delete(db.localOutboxEvents).go();
      await db.delete(db.localActivityEvents).go();
      await db.delete(db.localAppliedEvents).go();
      await db.delete(db.localDeletedTombstones).go();
      await db.delete(db.localCheckinReminders).go();
      await db.delete(db.localGoodThings).go();
      await db.delete(db.localMoodAttachments).go();
      await db.delete(db.localMoodEntries).go();
      await db.delete(db.localPaperFiles).go();
      await db.delete(db.localPaperVersions).go();
      await db.delete(db.localPapers).go();
      await db.delete(db.localDocFolders).go();
    });
  }

  @override
  Future<bool> hasEvent(String eventId) async {
    final hasApplied = await db.hasAppliedEvent(eventId);
    if (hasApplied) return true;
    return db.hasActivityEvent(eventId);
  }

  @override
  Future<void> close() async {
    await db.close();
  }
}
