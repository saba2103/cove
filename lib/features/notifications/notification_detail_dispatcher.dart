import 'dart:async';
import 'dart:convert';
import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../../v3/accounts/account_data.dart';
import '../../v3/accounts/account_label_format.dart';
import '../../v3/accounts/v3_accounts_and_cards_page.dart';
import '../../v3/bills/v3_bill_item_sheet.dart';
import '../../v3/commitments/commitment_backfill.dart';
import '../../v3/commitments/commitment_data.dart'
    show resolveEffectiveCommitmentKind;
import '../../v3/commitments/commitment_providers.dart'
    show v3SafeActiveHomeCreatorIdProvider;
import '../../v3/commitments/v3_did_you_pay_sheet.dart';
import '../../v3/loans/v3_loan_view.dart';
import '../../v3/home/v3_home_actions.dart';
import '../../v3/savings/saving_providers.dart' show findSavingSipItem;
import '../../v3/savings/saving_reminders.dart';
import '../../v3/savings/v3_did_you_put_it_in_sheet.dart';
import '../../v3/savings/v3_goal_view.dart';
import '../../v3/savings/v3_holding_view.dart';
import '../../v3/savings/v3_update_values_sheet.dart';
import '../../v3/home/home_headline.dart' show homeTimeZoneOffsetProvider;
import '../../v3/shell/v3_shell.dart';
import '../../v3/time/asks/ask_notifications.dart';
import '../../v3/time/time_notifications.dart';
import 'reminder_switches.dart';
import '../../v3/time/time_occurrences.dart' show CoveTimeZone;
import '../app_shell.dart';
import '../auth/auth_controller.dart';
import '../calendar/calendar_event_form_sheet.dart';
import '../expenses/expense_detail_sheet.dart';
import '../habits/habit_detail_sheet.dart';
import '../lists/list_controller.dart';
import '../lists/list_item_detail_sheet.dart';
import '../subscriptions/commitment_detail_sheet.dart';
import 'notification_controller.dart';
import 'notification_models.dart';

/// Dispatches push notification deep links directly to the corresponding
/// entity detail bottom sheet (Expense, Commitment, List Item, Calendar Event, Habit).
class NotificationDetailDispatcher {
  static bool _isOpening = false;
  static String? _lastDispatchedEntityId;
  static DateTime? _lastDispatchedTime;

  @visibleForTesting
  static void resetState() {
    _isOpening = false;
    _lastDispatchedEntityId = null;
    _lastDispatchedTime = null;
  }

  static bool isAccountNotificationPayload(CoveNotificationPayload payload) {
    final rawPayload = payload.payload;
    final rawAccountId = rawPayload?['account_id'] as String?;
    final eventType = payload.eventType.isNotEmpty
        ? payload.eventType
        : (rawPayload?['event_type'] as String?);
    return (rawAccountId != null && rawAccountId.trim().isNotEmpty) ||
        (eventType != null &&
            (AccountEventTypes.all.contains(eventType) ||
                eventType.startsWith('card_statement') ||
                eventType.startsWith('card_bill_due') ||
                eventType.startsWith('statement_') ||
                eventType.startsWith('bank_top_up') ||
                eventType.startsWith('account_')));
  }

  /// `true` for Savings reminders and events (`saving_*`), which open the
  /// v3 Savings page (`V3.6d` item 9).
  static bool isSavingNotificationPayload(CoveNotificationPayload payload) {
    final eventType = payload.eventType.isNotEmpty
        ? payload.eventType
        : (payload.payload?['event_type'] as String?);
    return eventType != null && eventType.startsWith('saving_');
  }

  static Future<void> openDetailForNotification(
    BuildContext context,
    WidgetRef ref,
    CoveNotificationPayload payload, {
    Duration delay = const Duration(milliseconds: 200),
  }) async {
    final db = ref.read(appDatabaseProvider);
    final syncEngine = ref.read(syncEngineProvider);

    // 1. Resolve raw payload map and event ID
    Map<String, dynamic>? rawPayload = payload.payload;
    final eventId = payload.eventId;

    // If payload is empty or not enriched, look up decrypted event from localActivityEvents
    if ((rawPayload == null || rawPayload.isEmpty) &&
        eventId != null &&
        eventId.isNotEmpty) {
      var ev = await (db.select(db.localActivityEvents)
            ..where((t) => t.id.equals(eventId)))
          .getSingleOrNull();

      // If not yet in local SQLite, pull latest events from cloud
      if (ev == null && payload.homeId.isNotEmpty) {
        try {
          await syncEngine.pullLatestEvents(homeId: payload.homeId);
          ev = await (db.select(db.localActivityEvents)
                ..where((t) => t.id.equals(eventId)))
              .getSingleOrNull();
        } catch (_) {}
      }

      if (ev != null && ev.payloadJson.isNotEmpty) {
        try {
          rawPayload = jsonDecode(ev.payloadJson) as Map<String, dynamic>;
        } catch (_) {}
      }
    }

    if (payload.module == NotificationModule.lists) {
      final listId = payload.listId ?? (rawPayload?['list_id'] as String?);
      final isBatch = payload.isBatch || (rawPayload?['is_batch'] == true);
      if (listId != null && listId.isNotEmpty) {
        ref.read(selectedListIdProvider.notifier).selectList(listId);
        unawaited(ref.read(notificationServiceProvider).onListOpened(listId));
      }
      if (isBatch) {
        return;
      }
    }

    final askType = payload.eventType.isNotEmpty
        ? payload.eventType
        : (rawPayload?['event_type'] as String?);
    if (ref.read(v3ShellProvider) && isTimeAskEventType(askType)) {
      final offset = ref.read(homeTimeZoneOffsetProvider);
      final day = timeAskNotificationDay(
        rawPayload,
        offset == null ? CoveTimeZone.device : CoveTimeZone.fixed(offset),
      );
      if (delay > Duration.zero) await Future.delayed(delay);
      if (!context.mounted) return;
      await openTimeAskNotification(context, day);
      return;
    }

    // V3.21i: the partner's birthday reminder opens the Calendar on the day.
    if (ref.read(v3ShellProvider) &&
        askType == ReminderSwitches.birthdayEvent) {
      final raw = rawPayload?['day'];
      final day = raw is String ? DateTime.tryParse(raw) : null;
      if (delay > Duration.zero) await Future.delayed(delay);
      if (!context.mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
      await openTimeAskNotification(context, day);
      return;
    }

    // V3.7m: plan, routine and habit taps open the v3 Time page or sheet.
    if (ref.read(v3ShellProvider) &&
        (payload.module == NotificationModule.calendar ||
            payload.module == NotificationModule.habits)) {
      final target = timeNotificationTarget(
        isHabits: payload.module == NotificationModule.habits,
        eventType: askType,
      );
      final id = timeNotificationRecordId(target, rawPayload);
      if (delay > Duration.zero) await Future.delayed(delay);
      if (!context.mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
      await openV3TimeNotification(context, db, target: target, id: id);
      return;
    }

    if (ref.read(v3ShellProvider) && isSavingNotificationPayload(payload)) {
      if (!context.mounted) return;
      await _openSavingTarget(context, ref, payload, rawPayload, delay: delay);
      return;
    }

    final rawAccountId = rawPayload?['account_id'] as String?;
    final eventType = payload.eventType.isNotEmpty
        ? payload.eventType
        : (rawPayload?['event_type'] as String?);
    final isAccountNotification =
        (rawAccountId != null && rawAccountId.trim().isNotEmpty) ||
            (eventType != null &&
                (AccountEventTypes.all.contains(eventType) ||
                    eventType.startsWith('card_statement') ||
                    eventType.startsWith('card_bill_due') ||
                    eventType.startsWith('statement_') ||
                    eventType.startsWith('bank_top_up') ||
                    eventType.startsWith('account_')));

    if (isAccountNotification && ref.read(v3ShellProvider)) {
      final targetAccountId = (rawAccountId ?? rawPayload?['id'] as String?)?.trim();
      final dedupeKey = 'account:${targetAccountId ?? 'overview'}';
      final now = clock.now();
      if (_isOpening && _lastDispatchedEntityId == dedupeKey) return;
      if (_lastDispatchedEntityId == dedupeKey &&
          _lastDispatchedTime != null &&
          now.difference(_lastDispatchedTime!) <
              const Duration(milliseconds: 1500)) {
        return;
      }
      _isOpening = true;
      _lastDispatchedEntityId = dedupeKey;
      _lastDispatchedTime = now;
      try {
        if (delay > Duration.zero) {
          await Future.delayed(delay);
        }
        if (!context.mounted) return;
        Navigator.of(context).popUntil((route) => route.isFirst);
        AppShell.maybeNavigateTo(context, 'more');
        final rawKind = rawPayload?['kind'] as String?;
        unawaited(
          openAccountsFromNotification(
            context,
            accountId: targetAccountId,
            fallbackKind: AccountKind.tryFromWire(rawKind),
          ),
        );
      } finally {
        _isOpening = false;
      }
      return;
    }

    final entityId = rawPayload?['id'] as String? ??
        rawPayload?['item_id'] as String? ??
        rawPayload?['expense_id'] as String? ??
        rawPayload?['subscription_id'] as String? ??
        rawPayload?['habit_id'] as String? ??
        rawPayload?['event_id'] as String?;

    // If there is no specific entity associated with this notification,
    // the user has already navigated to the module screen.
    if (entityId == null) return;

    final now = clock.now();
    if (_isOpening && _lastDispatchedEntityId == entityId) {
      debugPrint('[NotificationDetailDispatcher] Already opening detail for $entityId, skipping duplicate');
      return;
    }
    if (_lastDispatchedEntityId == entityId &&
        _lastDispatchedTime != null &&
        now.difference(_lastDispatchedTime!) < const Duration(milliseconds: 1500)) {
      debugPrint('[NotificationDetailDispatcher] Dropping duplicate sheet open for $entityId within 1500ms');
      return;
    }

    _isOpening = true;
    _lastDispatchedEntityId = entityId;
    _lastDispatchedTime = now;

    try {
      // Allow UI tab switch to render and settle before opening the modal sheet
      if (delay > Duration.zero) {
        await Future.delayed(delay);
      }
      if (!context.mounted) return;

      // Ensure any existing sheet is popped before opening to prevent stacking
      Navigator.of(context).popUntil((route) => route.isFirst);

      switch (payload.module) {
        case NotificationModule.expenses:
          var expense = await (db.select(db.localExpenses)
                ..where((t) => t.id.equals(entityId)))
              .getSingleOrNull();

          if (expense == null && payload.homeId.isNotEmpty) {
            try {
              await syncEngine.pullLatestEvents(homeId: payload.homeId);
              expense = await (db.select(db.localExpenses)
                    ..where((t) => t.id.equals(entityId)))
                  .getSingleOrNull();
            } catch (_) {}
          }

          if (expense != null && context.mounted) {
            ExpenseDetailSheet.show(context, expense);
          }
          break;

        case NotificationModule.subscriptions:
          var sub = await (db.select(db.localSubscriptions)
                ..where((t) => t.id.equals(entityId)))
              .getSingleOrNull();

          if (sub == null && payload.homeId.isNotEmpty) {
            try {
              await syncEngine.pullLatestEvents(homeId: payload.homeId);
              sub = await (db.select(db.localSubscriptions)
                    ..where((t) => t.id.equals(entityId)))
                  .getSingleOrNull();
            } catch (_) {}
          }

          if (sub != null && context.mounted) {
            if (ref.read(v3ShellProvider)) {
              final resolvedSub = sub;
              if (payload.actionId == CoveNotificationAction.remindTonightId) {
                await remindV3MissedPaymentTonight(context, ref, resolvedSub);
              } else if (payload.actionId == CoveNotificationAction.markPaidId ||
                  payload.eventType == 'commitment_due_today_reminder' ||
                  payload.eventType == 'commitment_advance_reminder' ||
                  payload.eventType == 'missed_payment_tonight_reminder') {
                await openDidYouPaySheet(
                  context,
                  subscription: resolvedSub,
                  dueOn: rawPayload?['due_on'] as String?,
                );
              } else {
                // V3.14d (PROPOSED 1): the bill or loan's item sheet opens
                // over the page you were on.
                final kind = resolveEffectiveCommitmentKind(
                  resolvedSub,
                  homeCreatorId: ref.read(v3SafeActiveHomeCreatorIdProvider),
                );
                if (kind == CommitmentKind.loan) {
                  await V3LoanItem.open(
                    context,
                    resolvedSub.id,
                    fallback: resolvedSub,
                  );
                } else {
                  await V3BillItem.open(
                    context,
                    resolvedSub.id,
                    fallback: resolvedSub,
                  );
                }
              }
            } else {
              CommitmentDetailSheet.show(context, sub);
            }
          }
          break;

        case NotificationModule.lists:
          var item = await (db.select(db.localListItems)
                ..where((t) => t.id.equals(entityId)))
              .getSingleOrNull();

          if (item == null && payload.homeId.isNotEmpty) {
            try {
              await syncEngine.pullLatestEvents(homeId: payload.homeId);
              item = await (db.select(db.localListItems)
                    ..where((t) => t.id.equals(entityId)))
                  .getSingleOrNull();
            } catch (_) {}
          }

          final resolvedItem = item;
          if (resolvedItem != null && context.mounted) {
            ref
                .read(selectedListIdProvider.notifier)
                .selectList(resolvedItem.listId);
            unawaited(
              ref
                  .read(notificationServiceProvider)
                  .onListOpened(resolvedItem.listId),
            );
            final list = await (db.select(db.localLists)
                  ..where((t) => t.id.equals(resolvedItem.listId)))
                .getSingleOrNull();
            final listName = list?.name ??
                rawPayload?['list_name'] as String? ??
                'Shared List';
            // V3.8c: the v3 To-do page opens on the item's list; the v2
            // item sheet stays with the v2 shell.
            if (context.mounted && !ref.read(v3ShellProvider)) {
              ListItemDetailSheet.show(
                context,
                item: resolvedItem,
                listName: listName,
              );
            }
          }
          break;

        case NotificationModule.calendar:
          var event = await (db.select(db.localCalendarEvents)
                ..where((t) => t.id.equals(entityId)))
              .getSingleOrNull();

          if (event == null && payload.homeId.isNotEmpty) {
            try {
              await syncEngine.pullLatestEvents(homeId: payload.homeId);
              event = await (db.select(db.localCalendarEvents)
                    ..where((t) => t.id.equals(entityId)))
                  .getSingleOrNull();
            } catch (_) {}
          }

          if (event != null && context.mounted) {
            CalendarEventFormSheet.show(context, existing: event);
          }
          break;

        case NotificationModule.habits:
          var habit = await (db.select(db.localHabits)
                ..where((t) => t.id.equals(entityId)))
              .getSingleOrNull();

          if (habit == null && payload.homeId.isNotEmpty) {
            try {
              await syncEngine.pullLatestEvents(homeId: payload.homeId);
              habit = await (db.select(db.localHabits)
                    ..where((t) => t.id.equals(entityId)))
                  .getSingleOrNull();
            } catch (_) {}
          }

          final resolvedHabit = habit;
          if (resolvedHabit != null && context.mounted) {
            final checkins = await (db.select(db.localHabitCheckins)
                  ..where((t) => t.habitId.equals(resolvedHabit.id)))
                .get();
            final currentUserId = ref.read(authProvider).value?.id;
            if (context.mounted) {
              HabitDetailSheet.show(
                context,
                habit: resolvedHabit,
                checkins: checkins,
                isPartnerHabit: resolvedHabit.createdBy != currentUserId,
              );
            }
          }
          break;

        case NotificationModule.activity:
        case NotificationModule.home:
          break;
      }
    } finally {
      _isOpening = false;
    }
  }

  /// Savings taps (`V3.6f` item 4). The shell has already pushed the Savings
  /// page; this opens the sheet or page on top of it:
  /// - SIP day and "Not yet": the Did you put it in sheet for that instalment.
  /// - Auto-debit "1 day before": the goal page (or the kind page).
  /// - Update values: the Update values sheet.
  /// - Goal reached: the goal page.
  static Future<void> _openSavingTarget(
    BuildContext context,
    WidgetRef ref,
    CoveNotificationPayload payload,
    Map<String, dynamic>? rawPayload, {
    required Duration delay,
  }) async {
    final eventType = payload.eventType.isNotEmpty
        ? payload.eventType
        : (rawPayload?['event_type'] as String? ?? '');
    final subId = rawPayload?['subscription_id'] as String?;
    final dueOn = rawPayload?['due_on'] as String?;
    final goalId = (rawPayload?['goal_id'] as String?) ??
        (eventType == SavingReminderKind.goalReached.eventType
            ? (rawPayload?['id'] as String?)
            : null);
    final kindKey = rawPayload?['kind_key'] as String?;
    final dedupeKey = 'saving:$eventType:${subId ?? goalId ?? ''}:${dueOn ?? ''}';
    final now = clock.now();
    if (_isOpening && _lastDispatchedEntityId == dedupeKey) return;
    if (_lastDispatchedEntityId == dedupeKey &&
        _lastDispatchedTime != null &&
        now.difference(_lastDispatchedTime!) <
            const Duration(milliseconds: 1500)) {
      return;
    }
    _isOpening = true;
    _lastDispatchedEntityId = dedupeKey;
    _lastDispatchedTime = now;
    try {
      if (delay > Duration.zero) await Future.delayed(delay);
      if (!context.mounted) return;
      final kind = SavingReminderKind.tryFromEventType(eventType);
      switch (kind) {
        case SavingReminderKind.sipDue:
        case SavingReminderKind.sipNotYet:
          if (subId == null || dueOn == null) return;
          final item = findSavingSipItem(ref, subscriptionId: subId, dueOn: dueOn);
          if (item == null || item.isPutIn || item.isSkipped) return;
          await openDidYouPutItInSheet(context, item: item);
        case SavingReminderKind.updateValues:
          await openUpdateValuesSheet(context);
        case SavingReminderKind.sipAdvance:
        case SavingReminderKind.goalReached:
          // V3.14e, PROPOSED 1: the goal or holding opens as its sheet
          // over the page you are on.
          if (goalId != null) {
            await V3GoalItem.open(context, goalId);
          } else if (kindKey != null) {
            await V3HoldingItem.open(context, kindKey);
          }
        case null:
          break;
      }
    } finally {
      _isOpening = false;
    }
  }
}
