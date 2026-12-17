import 'dart:convert';
import 'package:clock/clock.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../core/widgets/cove_sync_tick.dart';
import '../../sync/db/app_database.dart';
import '../profile/preferences_controller.dart';
import 'activity_models.dart';

class ActivityFormatter {
  static String getCurrencySymbol(String? code, {String? fallbackSymbol}) {
    if (fallbackSymbol != null && fallbackSymbol.isNotEmpty) {
      if (code == null || code.isEmpty || code.toUpperCase() == 'USD') {
        return fallbackSymbol;
      }
    }
    switch (code?.toUpperCase()) {
      case 'INR':
        return '₹';
      case 'EUR':
        return '€';
      case 'GBP':
        return '£';
      case 'CAD':
        return 'CA\$';
      case 'AUD':
        return 'AU\$';
      case 'JPY':
        return '¥';
      case 'CHF':
        return 'CHF ';
      case 'USD':
        return fallbackSymbol ?? '\$';
      default:
        return fallbackSymbol ?? '\$';
    }
  }

  /// Synchronous format for fast rendering and tests.
  static FormattedActivityItem format({
    required LocalActivityEvent rawEvent,
    required String? currentUserId,
    String? partnerName,
    String? preferredCurrencySymbol,
    bool spendDayOnly = false,
  }) {
    Map<String, dynamic> payload = {};
    try {
      payload = jsonDecode(rawEvent.payloadJson) as Map<String, dynamic>;
    } catch (_) {}

    final resolvedSymbol = (preferredCurrencySymbol != null && preferredCurrencySymbol.isNotEmpty)
        ? preferredCurrencySymbol
        : (CurrencyNotifier.cachedInitialCurrency != null
            ? getCurrencySymbol(CurrencyNotifier.cachedInitialCurrency)
            : null);

    return formatFromPayload(
      rawEvent: rawEvent,
      payload: payload,
      currentUserId: currentUserId,
      partnerName: partnerName,
      preferredCurrencySymbol: resolvedSymbol,
      spendDayOnly: spendDayOnly,
    );
  }

  /// Asynchronous format that enriches missing titles and names from SQLite.
  static Future<FormattedActivityItem> formatWithDb({
    required LocalActivityEvent rawEvent,
    required String? currentUserId,
    String? partnerName,
    String? preferredCurrencySymbol,
    required AppDatabase db,
    bool spendDayOnly = false,
  }) async {
    Map<String, dynamic> payload = {};
    try {
      payload = jsonDecode(rawEvent.payloadJson) as Map<String, dynamic>;
    } catch (_) {}

    String? resolvedCurrencySymbol = preferredCurrencySymbol;
    if (resolvedCurrencySymbol == null || resolvedCurrencySymbol.isEmpty || resolvedCurrencySymbol == '\$') {
      try {
        final home = await (db.select(db.localHomes)
              ..where((t) => t.id.equals(rawEvent.homeId)))
            .getSingleOrNull();
        if (home != null && home.currency.isNotEmpty) {
          resolvedCurrencySymbol = getCurrencySymbol(home.currency);
        }
      } catch (_) {}
    }

    String? resolvedPartnerName = partnerName;
    if (resolvedPartnerName == null ||
        resolvedPartnerName.trim().isEmpty ||
        resolvedPartnerName.trim() == 'Partner') {
      if (payload['actor_name'] is String &&
          (payload['actor_name'] as String).trim().isNotEmpty &&
          (payload['actor_name'] as String).trim() != 'Partner') {
        resolvedPartnerName = (payload['actor_name'] as String).trim();
      } else if (payload['display_name'] is String &&
          (payload['display_name'] as String).trim().isNotEmpty &&
          (payload['display_name'] as String).trim() != 'Partner') {
        resolvedPartnerName = (payload['display_name'] as String).trim();
      } else {
        try {
          final profileEvent = await (db.select(db.localActivityEvents)
                ..where((t) =>
                    t.homeId.equals(rawEvent.homeId) &
                    t.eventType.equals('member_profile_updated') &
                    (currentUserId != null
                        ? t.actorId.isNotValue(currentUserId)
                        : const Constant(true)))
                ..orderBy([(t) => OrderingTerm.desc(t.createdAt)])
                ..limit(1))
              .getSingleOrNull();
          if (profileEvent != null) {
            final pMap = jsonDecode(profileEvent.payloadJson) as Map<String, dynamic>;
            final dName = (pMap['display_name'] ?? pMap['actor_name']) as String?;
            if (dName != null && dName.trim().isNotEmpty && dName.trim() != 'Partner') {
              resolvedPartnerName = dName.trim();
            }
          }
        } catch (_) {}
      }
    }

    final id = payload['id'] as String? ??
        payload['item_id'] as String? ??
        payload['habit_id'] as String?;

    if (rawEvent.eventType.startsWith('list_item_')) {
      if (payload['title'] == null ||
          payload['title'] == 'an item' ||
          payload['list_name'] == null) {
        if (id != null) {
          final item = await (db.select(db.localListItems)
                ..where((t) => t.id.equals(id)))
              .getSingleOrNull();
          if (item != null) {
            payload['title'] ??= item.title;
            final list = await (db.select(db.localLists)
                  ..where((t) => t.id.equals(item.listId)))
                .getSingleOrNull();
            if (list != null) {
              payload['list_name'] ??= list.name;
              payload['list_id'] ??= list.id;
            }
          }
        }
      }
    } else if (rawEvent.eventType.startsWith('habit_')) {
      if (payload['habit_name'] == null &&
          payload['title'] == null &&
          payload['name'] == null) {
        final habitId = payload['habit_id'] as String? ?? id;
        if (habitId != null) {
          final habit = await (db.select(db.localHabits)
                ..where((t) => t.id.equals(habitId)))
              .getSingleOrNull();
          if (habit != null) {
            payload['habit_name'] = habit.name;
            payload['name'] = habit.name;
            payload['title'] = habit.name;
          }
        }
      }
    } else if (rawEvent.eventType.startsWith('expense_')) {
      if (payload['title'] == null && id != null) {
        final exp = await (db.select(db.localExpenses)
              ..where((t) => t.id.equals(id)))
            .getSingleOrNull();
        if (exp != null) {
          payload['title'] = exp.title;
          payload['amount'] ??= exp.amount;
          payload['currency'] ??= exp.currency;
          payload['category'] ??= exp.category;
          payload['paid_by'] ??= exp.paidBy;
        }
      }
    } else if (rawEvent.eventType.startsWith('calendar_')) {
      if (payload['title'] == null && id != null) {
        final cal = await (db.select(db.localCalendarEvents)
              ..where((t) => t.id.equals(id)))
            .getSingleOrNull();
        if (cal != null) {
          payload['title'] = cal.title;
          payload['start_time'] ??= cal.startTime.toIso8601String();
          payload['is_all_day'] ??= cal.isAllDay;
        }
      }
    } else if (rawEvent.eventType.startsWith('subscription_')) {
      if (payload['name'] == null && id != null) {
        final sub = await (db.select(db.localSubscriptions)
              ..where((t) => t.id.equals(id)))
            .getSingleOrNull();
        if (sub != null) {
          payload['name'] = sub.name;
          payload['amount'] ??= sub.amount;
          payload['currency'] ??= sub.currency;
          payload['billing_cycle'] ??= sub.billingCycle;
          payload['end_date'] ??= sub.endDate?.toIso8601String();
        }
      }
    }

    return formatFromPayload(
      rawEvent: rawEvent,
      payload: payload,
      currentUserId: currentUserId,
      partnerName: resolvedPartnerName,
      preferredCurrencySymbol: resolvedCurrencySymbol,
      spendDayOnly: spendDayOnly,
    );
  }

  /// Whether [actorId] is this phone's own user (the row reads "You").
  static bool isLocalActorId(String actorId, String? currentUserId) =>
      currentUserId != null &&
      (actorId == currentUserId ||
          actorId == 'local_user' ||
          actorId == 'user_alex' ||
          actorId == 'demo-user-alex');

  static FormattedActivityItem formatFromPayload({
    required LocalActivityEvent rawEvent,
    required Map<String, dynamic> payload,
    required String? currentUserId,
    String? partnerName,
    String? preferredCurrencySymbol,
    bool spendDayOnly = false,
  }) {
    final isLocalActor = isLocalActorId(rawEvent.actorId, currentUserId);

    final effectivePartnerName = (partnerName != null &&
            partnerName.trim().isNotEmpty &&
            partnerName.trim() != 'Partner')
        ? partnerName.trim()
        : ((payload['actor_name'] is String &&
                (payload['actor_name'] as String).trim().isNotEmpty &&
                (payload['actor_name'] as String).trim() != 'Partner')
            ? (payload['actor_name'] as String).trim()
            : ((payload['display_name'] is String &&
                    (payload['display_name'] as String).trim().isNotEmpty &&
                    (payload['display_name'] as String).trim() != 'Partner')
                ? (payload['display_name'] as String).trim()
                : (partnerName ?? 'Partner')));

    final actorName = isLocalActor ? 'You' : effectivePartnerName;

    final syncStatus = rawEvent.syncStatus == 'syncedToPartner'
        ? CoveSyncStatus.syncedToPartner
        : CoveSyncStatus.savedLocally;

    // V3.13b (change 28): with the v3 shell on, a spend's activity shows the
    // day, never a time. V3.13h: v2 (flag off) keeps its time ago.
    final timeAgo = spendDayOnly && rawEvent.eventType.startsWith('expense_')
        ? formatDayAgo(rawEvent.createdAt)
        : formatTimeAgo(rawEvent.createdAt);

    switch (rawEvent.eventType) {
      // --- LISTS ---
      case 'list_item_added':
        final item = payload['title'] ?? payload['name'] ?? 'an item';
        final list = payload['list_name'] ?? 'the list';
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: "added '$item' to $list",
          eventType: rawEvent.eventType,
          module: ActivityModule.lists,
          icon: Icons.checklist_rounded,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          entityId: payload['id'] as String?,
          targetTitle: item.toString(),
          detailSubtitle: 'List: $list',
        );

      case 'list_item_toggled':
        final item = payload['title'] ?? payload['name'] ?? 'an item';
        final isCompleted = payload['is_completed'] as bool? ?? true;
        final verb = isCompleted ? 'checked off' : 'unchecked';
        final list = payload['list_name'];
        final action = (list != null && list.toString().trim().isNotEmpty)
            ? "$verb '$item' in $list"
            : "$verb '$item'";
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: action,
          eventType: rawEvent.eventType,
          module: ActivityModule.lists,
          icon: isCompleted
              ? Icons.check_circle_outline_rounded
              : Icons.radio_button_unchecked_rounded,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          entityId: payload['id'] as String?,
          targetTitle: item.toString(),
          detailSubtitle: list != null ? 'List: $list' : null,
        );

      case 'list_item_deleted':
        final item = payload['title'] ?? payload['name'] ?? 'an item';
        final list = payload['list_name'];
        final action = (list != null && list.toString().trim().isNotEmpty)
            ? "removed '$item' from $list"
            : "removed '$item'";
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: action,
          eventType: rawEvent.eventType,
          module: ActivityModule.lists,
          icon: Icons.delete_outline_rounded,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          entityId: payload['id'] as String?,
          targetTitle: item.toString(),
          detailSubtitle: list != null ? 'List: $list' : null,
        );

      case 'list_created':
        final name = payload['name'] ?? 'New List';
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: "created list '$name'",
          eventType: rawEvent.eventType,
          module: ActivityModule.lists,
          icon: Icons.format_list_bulleted_rounded,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          entityId: payload['id'] as String?,
          targetTitle: name.toString(),
          detailSubtitle: 'New shared list',
        );

      case 'list_archived':
        final name = payload['name'] ?? 'list';
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: "archived list '$name'",
          eventType: rawEvent.eventType,
          module: ActivityModule.lists,
          icon: Icons.archive_outlined,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          entityId: payload['id'] as String?,
          targetTitle: name.toString(),
          detailSubtitle: 'Archived list',
        );

      case 'list_completed_cleared':
        final list = payload['list_name'] ?? 'list';
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: "cleared completed items in $list",
          eventType: rawEvent.eventType,
          module: ActivityModule.lists,
          icon: Icons.cleaning_services_outlined,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          entityId: payload['list_id'] as String?,
          targetTitle: list.toString(),
          detailSubtitle: 'List cleaned up',
        );

      // --- EXPENSES ---
      case 'expense_logged':
        final amount = (payload['amount'] as num?)?.toDouble() ?? 0.0;
        final currencyCode = payload['currency'] as String?;
        final sym = getCurrencySymbol(currencyCode, fallbackSymbol: preferredCurrencySymbol);
        final formattedAmt = '$sym${formatCoveAmount(amount)}';
        final category = payload['category'] as String?;
        final title = payload['title'] as String?;

        String action;
        if (title != null &&
            title.isNotEmpty &&
            category != null &&
            category.isNotEmpty) {
          action = "logged $formattedAmt for '$title' ($category)";
        } else if (title != null && title.isNotEmpty) {
          action = "logged $formattedAmt for '$title'";
        } else if (category != null && category.isNotEmpty) {
          action = 'logged $formattedAmt under $category';
        } else {
          action = 'logged $formattedAmt';
        }

        String? detailSub;
        final paidBy = payload['paid_by'] as String?;
        if (paidBy != null && paidBy.isNotEmpty) {
          final bool isPaidByMe = (paidBy == currentUserId) ||
              (paidBy == 'me') ||
              (paidBy == 'user_alex') ||
              (paidBy == 'partner_user' && rawEvent.actorId != currentUserId);
          final paidByName = isPaidByMe ? 'You' : actorName;
          detailSub = 'Paid by $paidByName';
          if (category != null && category.isNotEmpty) {
            detailSub = '$detailSub • $category';
          }
        } else if (category != null && category.isNotEmpty) {
          detailSub = category;
        }

        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: action,
          eventType: rawEvent.eventType,
          module: ActivityModule.expenses,
          icon: Icons.account_balance_wallet_outlined,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          entityId: payload['id'] as String?,
          targetTitle: title ?? category ?? 'Expense',
          detailSubtitle: detailSub,
        );

      case 'expense_updated':
        final amount = (payload['amount'] as num?)?.toDouble() ?? 0.0;
        final currencyCode = payload['currency'] as String?;
        final sym = getCurrencySymbol(currencyCode, fallbackSymbol: preferredCurrencySymbol);
        final formattedAmt = '$sym${formatCoveAmount(amount)}';
        final category = payload['category'] as String?;
        final title = payload['title'] as String?;
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: "updated expense '${title ?? 'Expense'}' ($formattedAmt)",
          eventType: rawEvent.eventType,
          module: ActivityModule.expenses,
          icon: Icons.edit_outlined,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          entityId: payload['id'] as String?,
          targetTitle: title ?? category ?? 'Expense',
          detailSubtitle: 'Updated in ledger',
        );

      case 'expense_deleted':
        final title = payload['title'] ?? 'expense';
        final amount = (payload['amount'] as num?)?.toDouble();
        final sym = getCurrencySymbol(payload['currency'] as String?, fallbackSymbol: preferredCurrencySymbol);
        final amtStr =
            amount != null ? ' ($sym${formatCoveAmount(amount)})' : '';
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: "deleted expense '$title'$amtStr",
          eventType: rawEvent.eventType,
          module: ActivityModule.expenses,
          icon: Icons.delete_outline_rounded,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          entityId: payload['id'] as String?,
          targetTitle: title.toString(),
          detailSubtitle: 'Deleted from ledger',
        );

      // --- COMMITMENTS (SUBSCRIPTIONS & EMIS) ---
      case 'subscription_added':
        final name = payload['name'] ?? 'commitment';
        final isEmi = payload['end_date'] != null;
        final kind = isEmi ? 'EMI' : 'commitment';
        final amount = (payload['amount'] as num?)?.toDouble();
        final cycle = payload['billing_cycle'] ?? 'monthly';
        final sym = getCurrencySymbol(payload['currency'] as String?, fallbackSymbol: preferredCurrencySymbol);
        final financedThrough = payload['financed_through'] as String?;
        final viaStr = (financedThrough != null && financedThrough.trim().isNotEmpty)
            ? ' · via ${financedThrough.trim()}'
            : '';
        final costStr =
            amount != null ? ' ($sym${formatCoveAmount(amount)}/$cycle)' : '';
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: "added '$name' $kind$costStr",
          eventType: rawEvent.eventType,
          module: ActivityModule.subscriptions,
          icon: Icons.autorenew_rounded,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          entityId: payload['id'] as String?,
          targetTitle: name.toString(),
          detailSubtitle:
              amount != null ? '$sym${formatCoveAmount(amount)}/$cycle$viaStr' : null,
        );

      case 'subscription_updated':
        final name = payload['name'] ?? 'commitment';
        final isEmi = payload['end_date'] != null;
        final kind = isEmi ? 'EMI' : 'commitment';
        final financedThrough = payload['financed_through'] as String?;
        final viaStr = (financedThrough != null && financedThrough.trim().isNotEmpty)
            ? ' · via ${financedThrough.trim()}'
            : '';
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: "updated '$name' $kind",
          eventType: rawEvent.eventType,
          module: ActivityModule.subscriptions,
          icon: Icons.edit_outlined,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          entityId: payload['id'] as String?,
          targetTitle: name.toString(),
          detailSubtitle: '$kind updated$viaStr',
        );

      case 'subscription_cancelled':
        final name = payload['name'] ?? 'commitment';
        final isEmi = payload['end_date'] != null;
        final kind = isEmi ? 'EMI' : 'commitment';
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: "cancelled '$name' $kind",
          eventType: rawEvent.eventType,
          module: ActivityModule.subscriptions,
          icon: Icons.pause_circle_outline_rounded,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          entityId: payload['id'] as String?,
          targetTitle: name.toString(),
          detailSubtitle: 'Paused / Cancelled',
        );

      case 'subscription_reactivated':
        final name = payload['name'] ?? 'commitment';
        final isEmi = payload['end_date'] != null;
        final kind = isEmi ? 'EMI' : 'commitment';
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: "reactivated '$name' $kind",
          eventType: rawEvent.eventType,
          module: ActivityModule.subscriptions,
          icon: Icons.play_circle_outline_rounded,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          entityId: payload['id'] as String?,
          targetTitle: name.toString(),
          detailSubtitle: 'Reactivated',
        );

      // --- HABITS ---
      case 'habit_created':
        final name = payload['name'] ?? payload['title'] ?? 'habit';
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: "created habit '$name'",
          eventType: rawEvent.eventType,
          module: ActivityModule.habits,
          icon: Icons.repeat_rounded,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          entityId: payload['id'] as String? ?? payload['habit_id'] as String?,
          targetTitle: name.toString(),
          detailSubtitle: 'New shared habit',
        );

      case 'habit_checkin_toggled':
        final habit = payload['habit_name'] ??
            payload['title'] ??
            payload['name'] ??
            'habit';
        final checked = payload['checked'] as bool? ?? true;
        final action =
            checked ? "checked in on '$habit'" : "unchecked '$habit'";
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: action,
          eventType: rawEvent.eventType,
          module: ActivityModule.habits,
          icon: checked
              ? Icons.check_rounded
              : Icons.radio_button_unchecked_rounded,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          entityId: payload['habit_id'] as String? ?? payload['id'] as String?,
          targetTitle: habit.toString(),
          detailSubtitle: checked ? 'Completed check-in' : 'Unchecked check-in',
        );

      case 'habit_checkin_acknowledged':
        final habit = payload['habit_name'] ??
            payload['title'] ??
            payload['name'] ??
            'habit';
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: "acknowledged check-in for '$habit' 👏",
          eventType: rawEvent.eventType,
          module: ActivityModule.habits,
          icon: Icons.favorite_outline_rounded,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          entityId: payload['habit_id'] as String? ?? payload['id'] as String?,
          targetTitle: habit.toString(),
          detailSubtitle: isLocalActor ? 'Your cheer' : '$actorName cheer',
        );

      case 'habit_archived':
      case 'habit_deleted':
        final name = payload['name'] ?? payload['title'] ?? 'habit';
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: "deleted habit '$name'",
          eventType: rawEvent.eventType,
          module: ActivityModule.habits,
          icon: Icons.delete_outline_rounded,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          entityId: payload['habit_id'] as String? ?? payload['id'] as String?,
          targetTitle: name.toString(),
          detailSubtitle: 'Removed habit',
        );

      // --- CALENDAR ---
      case 'calendar_event_added':
        final title = payload['title'] ?? 'event';
        String? detailSub;
        if (payload['start_time'] != null) {
          final start = DateTime.tryParse(payload['start_time'] as String);
          if (start != null) {
            detailSub =
                DateFormat('EEE, MMM d • h:mm a').format(start.toLocal());
          }
        }
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: "scheduled '$title'",
          eventType: rawEvent.eventType,
          module: ActivityModule.calendar,
          icon: Icons.calendar_today_rounded,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          entityId: payload['id'] as String?,
          targetTitle: title.toString(),
          detailSubtitle: detailSub,
        );

      case 'calendar_event_updated':
        final title = payload['title'] ?? 'event';
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: "updated event '$title'",
          eventType: rawEvent.eventType,
          module: ActivityModule.calendar,
          icon: Icons.edit_calendar_rounded,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          entityId: payload['id'] as String?,
          targetTitle: title.toString(),
          detailSubtitle: 'Schedule updated',
        );

      case 'calendar_event_deleted':
        final title = payload['title'] ?? 'event';
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: "removed event '$title'",
          eventType: rawEvent.eventType,
          module: ActivityModule.calendar,
          icon: Icons.event_busy_rounded,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          entityId: payload['id'] as String?,
          targetTitle: title.toString(),
          detailSubtitle: 'Removed from calendar',
        );

      // --- HOME / MEMBERS ---
      case 'member_profile_updated':
        final displayName = payload['display_name'] as String?;
        final actionDesc = isLocalActor
            ? (displayName != null
                ? "updated your display name to '$displayName'"
                : 'updated your profile details')
            : (displayName != null
                ? "updated their display name to '$displayName'"
                : 'updated profile details');
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: actionDesc,
          eventType: rawEvent.eventType,
          module: ActivityModule.all,
          icon: Icons.person_outline,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          targetTitle: displayName ?? 'Profile',
        );

      case 'home_currency_updated':
        final currency = payload['currency'] as String? ?? 'USD';
        final sym = getCurrencySymbol(currency);
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: "changed home currency to '$currency ($sym)'",
          eventType: rawEvent.eventType,
          module: ActivityModule.all,
          icon: Icons.currency_exchange_rounded,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          targetTitle: 'Home Currency',
        );

      case 'member_joined':
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: 'joined the Home',
          eventType: rawEvent.eventType,
          module: ActivityModule.all,
          icon: Icons.person_add_outlined,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          targetTitle: 'Household Member',
        );

      case 'home_created':
        final name = payload['name'] ?? 'Our Home';
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: "created the Home '$name'",
          eventType: rawEvent.eventType,
          module: ActivityModule.all,
          icon: Icons.home_outlined,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          targetTitle: name.toString(),
        );

      case 'budget_month_updated':
        final month = payload['month'] as String? ?? 'this month';
        final total = (payload['total'] as num?)?.toDouble();
        final sym = getCurrencySymbol(
          payload['currency'] as String?,
          fallbackSymbol: preferredCurrencySymbol,
        );
        final actionDesc = (total != null && total > 0)
            ? 'updated $month budget to $sym${formatCoveAmount(total)}'
            : 'cleared $month budget';
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: actionDesc,
          eventType: rawEvent.eventType,
          module: ActivityModule.expenses,
          icon: Icons.account_balance_wallet_outlined,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          targetTitle: 'Monthly Budget',
        );

      case 'budget_month_deleted':
        final month = payload['month'] as String? ?? 'this month';
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: 'removed $month budget',
          eventType: rawEvent.eventType,
          module: ActivityModule.expenses,
          icon: Icons.account_balance_wallet_outlined,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          targetTitle: 'Monthly Budget',
        );

      case 'income_created':
      case 'income_updated':
        final title = (payload['name'] as String?)?.trim().isNotEmpty == true
            ? (payload['name'] as String).trim()
            : ((payload['category'] as String?) ?? 'Income');
        final hideAmount =
            !isLocalActor && (payload['visibility'] as String?) == 'total';
        final rawAmounts = payload['upserted_amounts'];
        double? amt;
        if (rawAmounts is List && rawAmounts.isNotEmpty) {
          final last = rawAmounts.last;
          if (last is Map) {
            amt = (last['amount'] as num?)?.toDouble();
          }
        }
        amt ??= (payload['amount'] as num?)?.toDouble();
        final sym = getCurrencySymbol(
          payload['currency'] as String?,
          fallbackSymbol: preferredCurrencySymbol,
        );
        final verb =
            rawEvent.eventType == 'income_created' ? 'added' : 'updated';
        final actionDesc = (!hideAmount && amt != null && amt > 0)
            ? '$verb $title ($sym${formatCoveAmount(amt)})'
            : '$verb $title';
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: actionDesc,
          eventType: rawEvent.eventType,
          module: ActivityModule.expenses,
          icon: Icons.payments_outlined,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          targetTitle: title,
        );

      case 'income_deleted':
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: 'removed an income',
          eventType: rawEvent.eventType,
          module: ActivityModule.expenses,
          icon: Icons.payments_outlined,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          targetTitle: 'Income',
        );

      case 'income_amount_deleted':
      case 'income_receipt_updated':
      case 'income_receipt_deleted':
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: 'updated income',
          eventType: rawEvent.eventType,
          module: ActivityModule.expenses,
          icon: Icons.payments_outlined,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          targetTitle: 'Income',
        );

      case 'money_date_mark_updated':
      case 'money_date_mark_deleted':
        final month = payload['month'] as String? ?? 'report';
        final actionDesc = rawEvent.eventType == 'money_date_mark_updated'
            ? 'marked $month report as seen'
            : 'unmarked $month report';
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: actionDesc,
          eventType: rawEvent.eventType,
          module: ActivityModule.expenses,
          icon: Icons.summarize_outlined,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          targetTitle: 'Monthly Report',
        );

      case 'pay_allocation_created':
      case 'pay_allocation_updated':
      case 'pay_allocation_deleted':
        final label = (payload['label'] as String?)?.trim().isNotEmpty == true
            ? (payload['label'] as String).trim()
            : 'Pay allocation';
        final amt = (payload['amount_per_month'] as num?)?.toDouble();
        final sym = getCurrencySymbol(
          payload['currency'] as String?,
          fallbackSymbol: preferredCurrencySymbol,
        );
        final String actionDesc;
        if (rawEvent.eventType == 'pay_allocation_deleted') {
          actionDesc = 'removed $label';
        } else if (amt != null && amt > 0) {
          final verb = rawEvent.eventType == 'pay_allocation_created'
              ? 'set aside'
              : 'updated';
          actionDesc = '$verb $sym${formatCoveAmount(amt)}/month for $label';
        } else {
          actionDesc = 'updated $label';
        }
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: actionDesc,
          eventType: rawEvent.eventType,
          module: ActivityModule.expenses,
          icon: Icons.savings_outlined,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          targetTitle: label,
        );

      case 'commitment_payment_updated':
      case 'commitment_payment_deleted':
        final dueOn = (payload['due_on'] as String?)?.trim();
        final state = (payload['state'] as String?)?.trim() ?? 'paid';
        final amt = (payload['amount'] as num?)?.toDouble();
        final sym = getCurrencySymbol(
          payload['currency'] as String?,
          fallbackSymbol: preferredCurrencySymbol,
        );
        final String actionDesc;
        if (rawEvent.eventType == 'commitment_payment_deleted') {
          actionDesc = dueOn != null && dueOn.isNotEmpty
              ? 'undid payment for $dueOn'
              : 'undid commitment payment';
        } else if (state == 'skipped') {
          actionDesc = dueOn != null && dueOn.isNotEmpty
              ? 'skipped payment for $dueOn'
              : 'skipped commitment payment';
        } else if (amt != null && amt > 0) {
          actionDesc = 'marked commitment paid ($sym${formatCoveAmount(amt)})';
        } else {
          actionDesc = 'marked commitment paid';
        }
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: actionDesc,
          eventType: rawEvent.eventType,
          module: ActivityModule.subscriptions,
          icon: Icons.receipt_long_outlined,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          targetTitle: 'Commitments',
        );

      case 'account_added':
      case 'account_updated':
      case 'account_stopped':
      case 'account_deleted':
      case 'statement_checked':
      case 'statement_check_deleted':
        final nickname = (payload['nickname'] as String?)?.trim();
        final last4 = (payload['last4'] as String?)?.trim();
        final label = (nickname != null && nickname.isNotEmpty)
            ? (last4 != null && last4.isNotEmpty
                ? '$nickname ··$last4'
                : nickname)
            : 'an account';
        final String actionDesc = switch (rawEvent.eventType) {
          'account_added' => 'added $label',
          'account_updated' => 'updated $label',
          'account_stopped' => 'stopped tracking $label',
          'account_deleted' => 'removed $label',
          'statement_checked' => 'checked statement',
          _ => 'undid statement check',
        };
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: actionDesc,
          eventType: rawEvent.eventType,
          module: ActivityModule.expenses,
          icon: Icons.credit_card_outlined,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          targetTitle: 'Accounts and cards',
        );

      case 'saving_kind_upserted':
      case 'saving_kind_archived':
      case 'saving_goal_added':
      case 'saving_goal_updated':
      case 'saving_goal_closed':
      case 'saving_goal_deleted':
      case 'saving_goal_reached':
      case 'saving_plan_upserted':
      case 'saving_plan_deleted':
      case 'saving_entry_upserted':
      case 'saving_entry_deleted':
      case 'saving_values_updated':
      case 'saving_value_deleted':
      case 'saving_bring_in_recorded':
        final goalOrKindName = (payload['name'] as String?)?.trim() ??
            (payload['fund_name'] as String?)?.trim() ??
            'savings';
        final rawSavAmt = (payload['amount'] as num?)?.toDouble();
        final savSym = getCurrencySymbol(
          payload['currency'] as String?,
          fallbackSymbol: preferredCurrencySymbol,
        );
        final String savActionDesc = switch (rawEvent.eventType) {
          'saving_goal_added' => 'added goal $goalOrKindName',
          'saving_goal_updated' => 'updated goal $goalOrKindName',
          'saving_goal_closed' => 'closed goal $goalOrKindName',
          'saving_goal_deleted' => 'removed a savings goal',
          'saving_goal_reached' => 'reached goal $goalOrKindName',
          'saving_entry_upserted' =>
            (rawSavAmt != null && rawSavAmt != 0)
                ? 'recorded saving ($savSym${formatCoveAmount(rawSavAmt.abs())})'
                : 'recorded a saving',
          'saving_entry_deleted' => 'removed a saving entry',
          'saving_values_updated' => 'updated savings values',
          'saving_bring_in_recorded' => 'brought in existing savings',
          _ => 'updated savings',
        };
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: savActionDesc,
          eventType: rawEvent.eventType,
          module: ActivityModule.subscriptions,
          icon: Icons.savings_outlined,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
          targetTitle: 'Savings',
        );

      default:
        return FormattedActivityItem(
          id: rawEvent.id,
          homeId: rawEvent.homeId,
          actorId: rawEvent.actorId,
          actorName: actorName,
          actionText: "updated ${rawEvent.eventType.replaceAll('_', ' ')}",
          eventType: rawEvent.eventType,
          module: ActivityModule.all,
          icon: Icons.update_rounded,
          timestamp: rawEvent.createdAt,
          timeAgo: timeAgo,
          syncStatus: syncStatus,
          isPrivate: rawEvent.isPrivate,
          isLocalActor: isLocalActor,
          rawPayload: payload,
        );
    }
  }

  static String formatTimeAgo(DateTime dt) {
    final now = clock.now();
    final diff = now.difference(dt);

    if (diff.inSeconds < 45) {
      return 'Just now';
    } else if (diff.inMinutes < 60) {
      return '${diff.inMinutes}m ago';
    } else if (diff.inHours < 24) {
      return '${diff.inHours}h ago';
    } else if (diff.inDays == 1) {
      return 'Yesterday';
    } else if (diff.inDays < 7) {
      return '${diff.inDays}d ago';
    } else {
      return DateFormat('MMM d').format(dt);
    }
  }

  /// Day-only age for spends (V3.13b): `Today`, `Yesterday`, else `MMM d`.
  static String formatDayAgo(DateTime dt) {
    final now = clock.now().toLocal();
    final dtLocal = dt.toLocal();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(dtLocal.year, dtLocal.month, dtLocal.day);
    final diff = today.difference(date).inDays;
    if (diff <= 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return DateFormat('MMM d').format(dtLocal);
  }

  static String formatDateHeading(DateTime dt) {
    final now = clock.now().toLocal();
    final dtLocal = dt.toLocal();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(dtLocal.year, dtLocal.month, dtLocal.day);
    final diff = today.difference(date).inDays;

    if (diff == 0) {
      return 'Today';
    } else if (diff == 1) {
      return 'Yesterday';
    } else if (diff > 1 && diff < 7) {
      return 'Earlier this week';
    } else {
      return DateFormat('MMMM yyyy').format(dtLocal);
    }
  }
}
