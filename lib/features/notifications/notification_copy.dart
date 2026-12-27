import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:intl/intl.dart';

import '../../core/utils/cove_currency_formatter.dart';
import 'notification_models.dart';
import '../../sync/delete_ask.dart' show DeleteAsk;

/// A decrypted household sync event passed to [composeNotification].
class DecryptedEvent {
  final String id;
  final String homeId;
  final String eventType;
  final String actorId;
  final Map<String, dynamic> payload;
  final DateTime? createdAt;

  const DecryptedEvent({
    this.id = '',
    this.homeId = '',
    required this.eventType,
    this.actorId = '',
    this.payload = const <String, dynamic>{},
    this.createdAt,
  });
}

/// Context required by [composeNotification] that is not carried on the event
/// itself (`design/specs/15-notifications.md` §1–§3).
///
/// The caller fills this in from local read-only state; [composeNotification]
/// performs zero lookups.
class NotificationContext {
  final String partnerName;
  final String homeName;
  final String currencySymbol;
  final DateTime today;
  final String viewerUserId;
  final int? untickedItemsLeft;
  final int? habitStreak;
  final bool createdByViewer;

  /// Optional pre-resolved record fields when an event payload carries only an ID.
  final String? listId;
  final String? listName;
  final String? itemTitle;
  final String? habitName;
  final DateTime? eventStartTime;
  final bool? eventIsAllDay;
  final DateTime? previousEventStartTime;
  final bool? previousEventIsAllDay;
  final bool? calendarDateOrTimeChanged;
  final String? billingCycle;
  final DateTime? endDate;
  final bool isPrivate;

  const NotificationContext({
    required this.partnerName,
    required this.homeName,
    required this.currencySymbol,
    required this.today,
    required this.viewerUserId,
    this.untickedItemsLeft,
    this.habitStreak,
    this.createdByViewer = false,
    this.listId,
    this.listName,
    this.itemTitle,
    this.habitName,
    this.eventStartTime,
    this.eventIsAllDay,
    this.previousEventStartTime,
    this.previousEventIsAllDay,
    this.calendarDateOrTimeChanged,
    this.billingCycle,
    this.endDate,
    this.isPrivate = false,
  });
}

/// The pure data output of [composeNotification] (`design/specs/15-notifications.md`).
class NotificationCopy {
  final String title;
  final String body;

  /// The list ID for list item events (`list_item_added`, `list_item_toggled`,
  /// `list_item_deleted`); `null` for every other event.
  final String? batchKey;

  /// Module group key so Android stacks notifications by module (§6).
  final NotificationModule groupKey;

  /// The line this event contributes to a 90s list batch (`+ item`, `✓ item`,
  /// or `− item`); `null` for non-batched events.
  final String? batchLine;

  /// Whether this event can start a notification card on its own.
  ///
  /// False for `list_item_deleted` (§3: "A removal never starts a card. If a
  /// card for that same list is already out and still inside its window (§5),
  /// the removal rides along as a `−` line inside it. Otherwise it stays silent.").
  final bool canStartCard;

  /// Partner name carried forward for batch summary composition (`Ancy made two changes`).
  final String partnerName;
  final String eventId;
  final String homeId;
  final String eventType;
  final List<CoveNotificationAction> actions;

  const NotificationCopy({
    required this.title,
    required this.body,
    required this.groupKey,
    this.batchKey,
    this.batchLine,
    this.canStartCard = true,
    this.partnerName = '',
    this.eventId = '',
    this.homeId = '',
    this.eventType = '',
    this.actions = const <CoveNotificationAction>[],
  });

  NotificationModule get module => groupKey;
  String? get line => batchLine;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NotificationCopy &&
          runtimeType == other.runtimeType &&
          title == other.title &&
          body == other.body &&
          batchKey == other.batchKey &&
          groupKey == other.groupKey &&
          batchLine == other.batchLine &&
          canStartCard == other.canStartCard &&
          listEquals(actions, other.actions);

  @override
  int get hashCode => Object.hash(
    title,
    body,
    batchKey,
    groupKey,
    batchLine,
    canStartCard,
    Object.hashAll(actions),
  );

  @override
  String toString() =>
      'NotificationCopy(title: "$title", body: "$body", batchKey: $batchKey, '
      'groupKey: ${groupKey.name}, batchLine: $batchLine, canStartCard: $canStartCard)';
}

/// Composes the Quiet Ledger notification copy for [event] in [ctx]
/// (`design/specs/15-notifications.md` §1–§3).
///
/// Returns `null` when the event is never sent (§3).
/// For `list_item_deleted`, returns a [NotificationCopy] with
/// `canStartCard: false` and `batchLine: '− {item}'` so the batcher (§5) can
/// ride it along into an open list batch or drop it if no batch is open.
NotificationCopy? composeNotification(
  DecryptedEvent event,
  NotificationContext ctx,
) {
  final p = event.payload;

  // Household-wide v3 scheduled / 1st-of-month notifications go to BOTH people
  // (`V3.3h` Part 4 & `04-states-and-reminders.md`), so evaluate them before
  // the partner-only self-actor filter.
  if (event.eventType == 'month_report_ready') {
    if (_isPrivatePayload(p, ctx)) return null;
    final monthName =
        _extractString(p, const ['month_name', 'month_label', 'month']) ?? '';
    if (monthName.isEmpty) return null;
    return composeMonthReportReadyNotification(
      monthName: monthName,
      homeName: ctx.homeName,
      homeId: event.homeId,
      monthKey: _extractString(p, const ['month_key', 'month']) ?? event.id,
    );
  }
  if (event.eventType == 'payday_give_it_a_job') {
    if (_isPrivatePayload(p, ctx)) return null;
    final hasGoals =
        (p['has_goals'] as bool?) ?? ((p['goal_count'] as num? ?? 0) > 0);
    final unplannedAmount =
        (p['unplanned_amount'] as num?)?.toDouble() ??
        (p['amount'] as num?)?.toDouble() ??
        0.0;
    return composePaydayGiveItAJobNotification(
      unplannedAmount: unplannedAmount,
      hasGoals: hasGoals,
      currencySymbol: ctx.currencySymbol,
      homeName: ctx.homeName,
      homeId: event.homeId,
      monthKey: _extractString(p, const ['month_key', 'month']) ?? event.id,
    );
  }
  if (event.eventType == 'commitment_advance_reminder') {
    if (_isPrivatePayload(p, ctx)) return null;
    if ((p['marked_how'] as String?) == 'auto') return null;
    final name = _extractString(p, const ['name', 'title']) ?? '';
    if (name.isEmpty) return null;
    final amount = (p['amount'] as num?)?.toDouble() ?? 0.0;
    final daysBefore = (p['days_before'] as num?)?.toInt() ?? 1;
    final subId =
        _extractString(p, const ['subscription_id', 'id']) ?? event.id;
    final dueOn = _extractString(p, const ['due_on']) ?? '';
    return composeCommitmentAdvanceReminder(
      name: name,
      amount: amount,
      daysBefore: daysBefore,
      currencySymbol: ctx.currencySymbol,
      homeName: ctx.homeName,
      homeId: event.homeId,
      subscriptionId: subId,
      dueOn: dueOn,
    );
  }
  if (event.eventType == 'commitment_due_today_reminder') {
    if (_isPrivatePayload(p, ctx)) return null;
    if ((p['marked_how'] as String?) == 'auto') return null;
    if ((p['is_marked'] as bool?) == true) return null;
    final name = _extractString(p, const ['name', 'title']) ?? '';
    if (name.isEmpty) return null;
    final subId =
        _extractString(p, const ['subscription_id', 'id']) ?? event.id;
    final dueOn = _extractString(p, const ['due_on']) ?? '';
    return composeCommitmentDueTodayEveningReminder(
      name: name,
      homeName: ctx.homeName,
      homeId: event.homeId,
      subscriptionId: subId,
      dueOn: dueOn,
    );
  }
  if (event.eventType == 'card_statement_in_reminder') {
    if (_isPrivatePayload(p, ctx)) return null;
    final ownerId = _extractString(p, const ['owner_user_id']);
    if (ownerId != null &&
        ctx.viewerUserId.isNotEmpty &&
        ownerId != ctx.viewerUserId) {
      return null;
    }
    if ((p['is_checked'] as bool?) == true) return null;
    final cardName =
        _extractString(p, const ['card_name', 'nickname', 'name']) ?? '';
    if (cardName.isEmpty) return null;
    final amount =
        (p['amount'] as num?)?.toDouble() ??
        (p['cove_total'] as num?)?.toDouble() ??
        0.0;
    final accountId = _extractString(p, const ['account_id', 'id']) ?? event.id;
    final statementOn = _extractString(p, const ['statement_on']) ?? '';
    return composeCardStatementInReminder(
      cardName: cardName,
      amount: amount,
      currencySymbol: ctx.currencySymbol,
      homeName: ctx.homeName,
      homeId: event.homeId,
      accountId: accountId,
      statementOn: statementOn,
    );
  }
  if (event.eventType == 'card_bill_due_reminder') {
    if (_isPrivatePayload(p, ctx)) return null;
    final ownerId = _extractString(p, const ['owner_user_id']);
    if (ownerId != null &&
        ctx.viewerUserId.isNotEmpty &&
        ownerId != ctx.viewerUserId) {
      return null;
    }
    final cardName =
        _extractString(p, const ['card_name', 'nickname', 'name']) ?? '';
    if (cardName.isEmpty) return null;
    final amount =
        (p['amount'] as num?)?.toDouble() ??
        (p['cove_total'] as num?)?.toDouble() ??
        0.0;
    final accountId = _extractString(p, const ['account_id', 'id']) ?? event.id;
    final payByOn = _extractString(p, const ['pay_by_on', 'due_on']) ?? '';
    return composeCardBillDueReminder(
      cardName: cardName,
      amount: amount,
      currencySymbol: ctx.currencySymbol,
      homeName: ctx.homeName,
      homeId: event.homeId,
      accountId: accountId,
      payByOn: payByOn,
    );
  }
  if (event.eventType == 'bank_top_up_reminder') {
    if (_isPrivatePayload(p, ctx)) return null;
    final ownerId = _extractString(p, const ['owner_user_id']);
    if (ownerId != null &&
        ctx.viewerUserId.isNotEmpty &&
        ownerId != ctx.viewerUserId) {
      return null;
    }
    final accountLabel =
        _extractString(p, const ['account_label', 'display_label', 'name']) ??
        '';
    final monthName =
        _extractString(p, const ['month_name', 'month_label', 'month']) ?? '';
    if (accountLabel.isEmpty || monthName.isEmpty) return null;
    final autoDebitCount = (p['auto_debit_count'] as num?)?.toInt() ?? 0;
    final amount =
        (p['amount'] as num?)?.toDouble() ??
        (p['keep_in_here'] as num?)?.toDouble() ??
        0.0;
    final accountId = _extractString(p, const ['account_id', 'id']) ?? event.id;
    final monthKey = _extractString(p, const ['month_key', 'month']) ?? '';
    return composeBankTopUpReminder(
      accountLabel: accountLabel,
      monthName: monthName,
      autoDebitCount: autoDebitCount,
      amount: amount,
      currencySymbol: ctx.currencySymbol,
      homeName: ctx.homeName,
      homeId: event.homeId,
      accountId: accountId,
      monthKey: monthKey,
    );
  }

  // §3: Anything the user did themselves on another device -> never sent.
  if (ctx.createdByViewer) return null;
  if (ctx.viewerUserId.isNotEmpty) {
    if (event.actorId.isNotEmpty && event.actorId == ctx.viewerUserId) {
      return null;
    }
    final payloadActor = (p['actor_id'] ?? p['created_by']) as String?;
    if (payloadActor != null &&
        payloadActor.isNotEmpty &&
        payloadActor == ctx.viewerUserId &&
        event.actorId.isEmpty) {
      return null;
    }
  }

  // §3: Anything about a private record -> never sent.
  if (_isPrivatePayload(p, ctx)) {
    return null;
  }

  final partner = ctx.partnerName.trim();

  // A shared goal reached by the partner's put in (`V3.6f` item 4). The person
  // who put it in sees it in the app; this copy says who.
  if (event.eventType == 'saving_goal_reached') {
    if (p['closed_at'] != null) return null;
    final goalName = _extractString(p, const ['name', 'goal_name']) ?? '';
    final putIn =
        (p['put_in_amount'] as num?)?.toDouble() ??
        (p['target_amount'] as num?)?.toDouble() ??
        0.0;
    return composeSavingGoalReachedNotification(
      goalName: goalName,
      putInAmount: putIn,
      byName: partner.isNotEmpty ? partner : null,
      currencySymbol: ctx.currencySymbol,
      homeName: ctx.homeName,
      homeId: event.homeId,
      goalId: _extractString(p, const ['id', 'goal_id']) ?? event.id,
    );
  }

  switch (event.eventType) {
    // -------------------------------------------------------------------------
    // SHARED LISTS (§2 & §3)
    // -------------------------------------------------------------------------
    case 'list_item_added':
      {
        final item =
            _extractString(p, const ['title', 'name', 'item']) ??
            ctx.itemTitle ??
            '';
        if (item.isEmpty) return null;
        final listName =
            _extractString(p, const ['list_name']) ??
            ctx.listName ??
            'Shared lists';
        final listId = _extractString(p, const ['list_id']) ?? ctx.listId;
        return NotificationCopy(
          title: listName,
          body: '$partner added $item',
          batchKey: listId,
          groupKey: NotificationModule.lists,
          batchLine: '+ $item',
          canStartCard: true,
          partnerName: partner,
          eventId: event.id,
          homeId: event.homeId,
          eventType: event.eventType,
        );
      }

    case 'list_item_toggled':
      {
        final isDone =
            (p['is_completed'] as bool?) ?? (p['checked'] as bool?) ?? true;
        // §3: An item put back on a list (toggled to not done) -> never sent.
        if (!isDone) return null;

        final item =
            _extractString(p, const ['title', 'name', 'item']) ??
            ctx.itemTitle ??
            '';
        if (item.isEmpty) return null;
        final listName =
            _extractString(p, const ['list_name']) ??
            ctx.listName ??
            'Shared lists';
        final listId = _extractString(p, const ['list_id']) ?? ctx.listId;
        final remaining =
            ctx.untickedItemsLeft ?? (p['unticked_left'] as num?)?.toInt() ?? 0;
        final leftPhrase = formatItemsLeftPhrase(remaining);

        return NotificationCopy(
          title: listName,
          body: '$partner ticked off $item — $leftPhrase',
          batchKey: listId,
          groupKey: NotificationModule.lists,
          batchLine: '✓ $item',
          canStartCard: true,
          partnerName: partner,
          eventId: event.id,
          homeId: event.homeId,
          eventType: event.eventType,
        );
      }

    case 'list_item_deleted':
      {
        // §3: A removal never starts a card. Rides along as `− {item}` if a batch
        // for that list is open; otherwise dropped by the batcher.
        final item =
            _extractString(p, const ['title', 'name', 'item']) ??
            ctx.itemTitle ??
            '';
        if (item.isEmpty) return null;
        final listName =
            _extractString(p, const ['list_name']) ??
            ctx.listName ??
            'Shared lists';
        final listId = _extractString(p, const ['list_id']) ?? ctx.listId;

        return NotificationCopy(
          title: listName,
          body: '',
          batchKey: listId,
          groupKey: NotificationModule.lists,
          batchLine: '− $item',
          canStartCard: false,
          partnerName: partner,
          eventId: event.id,
          homeId: event.homeId,
          eventType: event.eventType,
        );
      }

    case 'list_created':
      {
        final name =
            _extractString(p, const ['name', 'title', 'list_name']) ??
            ctx.listName ??
            '';
        if (name.isEmpty) return null;
        return NotificationCopy(
          title: 'Shared lists',
          body: '$partner started a new list — $name',
          batchKey: null,
          groupKey: NotificationModule.lists,
          batchLine: null,
          canStartCard: true,
          partnerName: partner,
          eventId: event.id,
          homeId: event.homeId,
          eventType: event.eventType,
        );
      }

    // -------------------------------------------------------------------------
    // EXPENSES (§2 & §3)
    // -------------------------------------------------------------------------
    case 'expense_logged':
    case 'expense_added':
      {
        final title = _extractString(p, const ['title', 'name']) ?? '';
        if (title.isEmpty) return null;
        final amount = (p['amount'] as num?)?.toDouble() ?? 0.0;
        final formattedAmount =
            '${ctx.currencySymbol}${formatCoveAmount(amount)}';
        return NotificationCopy(
          title: 'Expenses',
          body: '$partner logged $formattedAmount for $title',
          batchKey: null,
          groupKey: NotificationModule.expenses,
          batchLine: null,
          canStartCard: true,
          partnerName: partner,
          eventId: event.id,
          homeId: event.homeId,
          eventType: event.eventType,
        );
      }

    // -------------------------------------------------------------------------
    // HABITS (§2 & §3)
    // -------------------------------------------------------------------------
    case 'habit_checkin_toggled':
      {
        final checked =
            (p['checked'] as bool?) ?? (p['is_completed'] as bool?) ?? true;
        // §3: A habit unchecked -> never sent.
        if (!checked) return null;

        final habitName =
            _extractString(p, const ['habit_name', 'name', 'title']) ??
            ctx.habitName ??
            '';
        if (habitName.isEmpty) return null;

        final streak = ctx.habitStreak ?? (p['streak'] as num?)?.toInt() ?? 1;
        final body = streak >= 2
            ? '$partner kept it. ${formatStreakCount(streak)} days running.'
            : '$partner kept it.';

        return NotificationCopy(
          title: habitName,
          body: body,
          batchKey: null,
          groupKey: NotificationModule.habits,
          batchLine: null,
          canStartCard: true,
          partnerName: partner,
          eventId: event.id,
          homeId: event.homeId,
          eventType: event.eventType,
        );
      }

    case 'habit_created':
      {
        final name =
            _extractString(p, const ['name', 'habit_name', 'title']) ??
            ctx.habitName ??
            '';
        if (name.isEmpty) return null;
        return NotificationCopy(
          title: 'Habits',
          body: '$partner added a habit — $name',
          batchKey: null,
          groupKey: NotificationModule.habits,
          batchLine: null,
          canStartCard: true,
          partnerName: partner,
          eventId: event.id,
          homeId: event.homeId,
          eventType: event.eventType,
        );
      }

    // -------------------------------------------------------------------------
    // CALENDAR (§2 & §3)
    // -------------------------------------------------------------------------
    case 'calendar_event_added':
      {
        final title = _extractString(p, const ['title', 'name']) ?? '';
        if (title.isEmpty) return null;
        final startTime = _parseDateTime(p['start_time']) ?? ctx.eventStartTime;
        if (startTime == null) return null;
        final isAllDay =
            (p['is_all_day'] as bool?) ?? ctx.eventIsAllDay ?? false;
        final whenStr = formatCalendarWhen(
          startTime,
          today: ctx.today,
          isAllDay: isAllDay,
        );
        return NotificationCopy(
          title: title,
          body: '$partner put it in for $whenStr',
          batchKey: null,
          groupKey: NotificationModule.calendar,
          batchLine: null,
          canStartCard: true,
          partnerName: partner,
          eventId: event.id,
          homeId: event.homeId,
          eventType: event.eventType,
        );
      }

    case 'calendar_event_updated':
      {
        final title = _extractString(p, const ['title', 'name']) ?? '';
        if (title.isEmpty) return null;
        final startTime = _parseDateTime(p['start_time']) ?? ctx.eventStartTime;
        if (startTime == null) return null;
        final isAllDay =
            (p['is_all_day'] as bool?) ?? ctx.eventIsAllDay ?? false;

        // §2 & §3: Only sent when date or time changed.
        final bool dateOrTimeChanged;
        if (ctx.calendarDateOrTimeChanged != null) {
          dateOrTimeChanged = ctx.calendarDateOrTimeChanged!;
        } else if (p['date_or_time_changed'] is bool) {
          dateOrTimeChanged = p['date_or_time_changed'] as bool;
        } else {
          final prevStart =
              _parseDateTime(p['previous_start_time']) ??
              ctx.previousEventStartTime;
          final prevAllDay =
              (p['previous_is_all_day'] as bool?) ?? ctx.previousEventIsAllDay;
          if (prevStart != null) {
            final stLocal = startTime.toLocal();
            final prevLocal = prevStart.toLocal();
            final sameInstant =
                stLocal.year == prevLocal.year &&
                stLocal.month == prevLocal.month &&
                stLocal.day == prevLocal.day &&
                stLocal.hour == prevLocal.hour &&
                stLocal.minute == prevLocal.minute;
            final sameAllDay = prevAllDay == null || isAllDay == prevAllDay;
            dateOrTimeChanged = !(sameInstant && sameAllDay);
          } else {
            dateOrTimeChanged = true;
          }
        }

        if (!dateOrTimeChanged) return null;

        final whenStr = formatCalendarWhen(
          startTime,
          today: ctx.today,
          isAllDay: isAllDay,
        );
        return NotificationCopy(
          title: title,
          body: '$partner moved it to $whenStr',
          batchKey: null,
          groupKey: NotificationModule.calendar,
          batchLine: null,
          canStartCard: true,
          partnerName: partner,
          eventId: event.id,
          homeId: event.homeId,
          eventType: event.eventType,
        );
      }

    case 'calendar_event_deleted':
      {
        final title = _extractString(p, const ['title', 'name']) ?? '';
        if (title.isEmpty) return null;
        final startTime =
            _parseDateTime(p['start_time'] ?? p['date']) ?? ctx.eventStartTime;
        if (startTime == null) return null;
        final dayStr = formatCalendarDay(startTime, today: ctx.today);
        return NotificationCopy(
          title: title,
          body: '$partner cancelled it — $dayStr',
          batchKey: null,
          groupKey: NotificationModule.calendar,
          batchLine: null,
          canStartCard: true,
          partnerName: partner,
          eventId: event.id,
          homeId: event.homeId,
          eventType: event.eventType,
        );
      }

    // -------------------------------------------------------------------------
    // COMMITMENTS / SUBSCRIPTIONS (§2 & §3)
    // -------------------------------------------------------------------------
    case 'subscription_added':
      {
        final amount = (p['amount'] as num?)?.toDouble() ?? 0.0;
        final formattedAmount =
            '${ctx.currencySymbol}${formatCoveAmount(amount)}';
        final endDate = _parseDateTime(p['end_date']) ?? ctx.endDate;
        final totalInstallments = (p['total_installments'] as num?)?.toInt();
        final paidInstallments = (p['paid_installments'] as num?)?.toInt() ?? 0;
        final isEmi =
            (p['is_emi'] == true) ||
            endDate != null ||
            (totalInstallments != null && totalInstallments > 0);

        if (isEmi) {
          final DateTime lastInstalmentDate;
          if (endDate != null) {
            lastInstalmentDate = endDate;
          } else {
            final nextBilling =
                _parseDateTime(p['next_billing_date']) ?? ctx.today;
            final total = totalInstallments ?? 1;
            final remaining = (total - paidInstallments).clamp(1, total);
            lastInstalmentDate = DateTime(
              nextBilling.year,
              nextBilling.month + remaining - 1,
              1,
            );
          }
          final lastMonthStr = DateFormat(
            'MMM yyyy',
          ).format(lastInstalmentDate);
          return NotificationCopy(
            title: 'Commitments',
            body:
                '$partner added an EMI — $formattedAmount a month to $lastMonthStr',
            batchKey: null,
            groupKey: NotificationModule.subscriptions,
            batchLine: null,
            canStartCard: true,
            partnerName: partner,
            eventId: event.id,
            homeId: event.homeId,
            eventType: event.eventType,
          );
        }

        final name = _extractString(p, const ['name', 'title']) ?? '';
        if (name.isEmpty) return null;
        final cycle =
            _extractString(p, const ['billing_cycle']) ??
            ctx.billingCycle ??
            'monthly';
        final cyclePhrase = formatBillingCyclePhrase(cycle);
        return NotificationCopy(
          title: 'Commitments',
          body: '$partner added $name — $formattedAmount $cyclePhrase',
          batchKey: null,
          groupKey: NotificationModule.subscriptions,
          batchLine: null,
          canStartCard: true,
          partnerName: partner,
          eventId: event.id,
          homeId: event.homeId,
          eventType: event.eventType,
        );
      }

    case 'subscription_cancelled':
      {
        final name = _extractString(p, const ['name', 'title']) ?? '';
        if (name.isEmpty) return null;
        final amount = (p['amount'] as num?)?.toDouble() ?? 0.0;
        final formattedAmount =
            '${ctx.currencySymbol}${formatCoveAmount(amount)}';
        final cycle =
            _extractString(p, const ['billing_cycle']) ??
            ctx.billingCycle ??
            'monthly';
        final cyclePhrase = formatBillingCyclePhrase(cycle);
        return NotificationCopy(
          title: 'Commitments',
          body: '$partner paused $name — $formattedAmount $cyclePhrase back',
          batchKey: null,
          groupKey: NotificationModule.subscriptions,
          batchLine: null,
          canStartCard: true,
          partnerName: partner,
          eventId: event.id,
          homeId: event.homeId,
          eventType: event.eventType,
        );
      }

    // -------------------------------------------------------------------------
    // HOME & CHECK-IN REMINDER (§2)
    // -------------------------------------------------------------------------
    case 'member_joined':
      {
        final homeTitle = ctx.homeName.trim().isNotEmpty
            ? ctx.homeName.trim()
            : (_extractString(p, const ['home_name', 'name']) ?? 'Home');
        return NotificationCopy(
          title: homeTitle,
          body: '$partner joined. You are both in.',
          batchKey: null,
          groupKey: NotificationModule.home,
          batchLine: null,
          canStartCard: true,
          partnerName: partner,
          eventId: event.id,
          homeId: event.homeId,
          eventType: event.eventType,
        );
      }

    case 'checkin_reminder':
    case 'check_in_reminder':
      {
        final label =
            _extractString(p, const ['label', 'title', 'name']) ?? 'Evening';
        return NotificationCopy(
          title: label,
          body: 'A quiet moment, together.',
          batchKey: null,
          groupKey: NotificationModule.activity,
          batchLine: null,
          canStartCard: true,
          partnerName: partner,
          eventId: event.id,
          homeId: event.homeId,
          eventType: event.eventType,
        );
      }

    case 'missed_payment_tonight_reminder':
      {
        final name = _extractString(p, const ['name', 'title']) ?? 'Payment';
        final amount = (p['amount'] as num?)?.toDouble() ?? 0.0;
        final extra = (p['additional_count'] as num?)?.toInt() ?? 0;
        return composeMissedPaymentTonightReminder(
          name: name,
          amount: amount,
          currencySymbol: ctx.currencySymbol,
          additionalCount: extra,
          homeId: event.homeId,
          subscriptionId: event.id,
        );
      }

    case 'commitment_advance_reminder':
      {
        final name = _extractString(p, const ['name', 'title']) ?? '';
        if (name.isEmpty) return null;
        final amount = (p['amount'] as num?)?.toDouble() ?? 0.0;
        final daysBefore = (p['days_before'] as num?)?.toInt() ?? 1;
        final dueOn = _extractString(p, const ['due_on']) ?? '';
        final subId =
            _extractString(p, const ['subscription_id', 'id']) ?? event.id;
        return composeCommitmentAdvanceReminder(
          name: name,
          amount: amount,
          daysBefore: daysBefore,
          currencySymbol: ctx.currencySymbol,
          homeName: ctx.homeName,
          homeId: event.homeId,
          subscriptionId: subId,
          dueOn: dueOn,
        );
      }

    case 'commitment_due_today_reminder':
      {
        final name = _extractString(p, const ['name', 'title']) ?? '';
        if (name.isEmpty) return null;
        final dueOn = _extractString(p, const ['due_on']) ?? '';
        final subId =
            _extractString(p, const ['subscription_id', 'id']) ?? event.id;
        return composeCommitmentDueTodayEveningReminder(
          name: name,
          homeName: ctx.homeName,
          homeId: event.homeId,
          subscriptionId: subId,
          dueOn: dueOn,
        );
      }

    // -------------------------------------------------------------------------
    // TIME ASKS (`V3.7h`)
    // -------------------------------------------------------------------------
    case 'time_ask_created':
    case 'time_ask_answered':
      return composeTimeAskNotification(
        eventType: event.eventType,
        payload: p,
        partnerName: partner,
        viewerUserId: ctx.viewerUserId,
        homeName: ctx.homeName,
        homeId: event.homeId,
        eventId: event.id,
      );

    // -------------------------------------------------------------------------
    // DELETE EVERYTHING ASK (`V3.20i`, PROPOSED 7, words flagged)
    // -------------------------------------------------------------------------
    case 'home_delete_asked':
      // V3.21z: an ask 7 days old or more is ignored, so it does not notify.
      final relayAt = event.createdAt;
      if (p['asked_at'] is int || relayAt != null) {
        final now = clock.now();
        final asked = DeleteAsk(
          id: '',
          askerId: '',
          at: DeleteAsk.askedAt(p, relayAt: relayAt ?? now, now: now),
        );
        if (asked.isExpiredAt(now)) return null;
      }
      return composeDeleteAskNotification(
        partnerName: partner,
        homeName: ctx.homeName,
        homeId: event.homeId,
        eventId: event.id,
      );

    // -------------------------------------------------------------------------
    // NEVER SENT (§3)
    // -------------------------------------------------------------------------
    default:
      return null;
  }
}

/// The ask notifications (`V3.7h`; new wording, Ancy confirms):
/// - asked: `Ancy asked you: Movie night at home, Thu 8 PM`
///   (`04-states-and-reminders.md`, "Partner asks"), to the person asked only;
/// - said yes: `Ancy said yes to Movie night at home`, to the asker only;
/// - said no: `Ancy can't this time`, to the asker only.
/// A closed (stale) ask is never sent. Returns null when the payload lacks
/// the plan's name or the viewer is not the one it is for.
NotificationCopy? composeTimeAskNotification({
  required String eventType,
  required Map<String, dynamic> payload,
  required String partnerName,
  String viewerUserId = '',
  String homeName = 'Home',
  String homeId = '',
  String eventId = '',
}) {
  final title = _extractString(payload, const ['subject_title']) ?? '';
  final status = _extractString(payload, const ['status']) ?? 'waiting';
  final from = _extractString(payload, const ['from_member']) ?? '';
  final to = _extractString(payload, const ['to_member']) ?? '';
  final who = partnerName.trim().isNotEmpty
      ? partnerName.trim()
      : 'Your partner';
  bool isFor(String member) =>
      viewerUserId.isEmpty || member.isEmpty || member == viewerUserId;
  final String body;
  if (eventType == 'time_ask_created') {
    if (title.isEmpty || !isFor(to)) return null;
    final start = _parseDateTime(payload['proposed_start'])?.toLocal();
    final when = start == null
        ? ''
        : ', ${DateFormat('EEE').format(start)} ${_askClock(start)}';
    body = '$who asked you: $title$when';
  } else if (eventType == 'time_ask_answered') {
    if (!isFor(from)) return null;
    if (status == 'accepted') {
      if (title.isEmpty) return null;
      body = '$who said yes to $title';
    } else if (status == 'declined') {
      body = '$who can’t this time';
    } else {
      return null;
    }
  } else {
    return null;
  }
  final cleanHome = homeName.trim().isNotEmpty ? homeName.trim() : 'Home';
  return NotificationCopy(
    title: cleanHome,
    body: body,
    groupKey: NotificationModule.calendar,
    canStartCard: true,
    partnerName: partnerName,
    eventId: eventId,
    homeId: homeId,
    eventType: eventType,
  );
}

/// The ask to delete everything (`V3.20i`, PROPOSED 7): "Ancy asked to
/// delete everything." Nothing from the payload is shown.
NotificationCopy composeDeleteAskNotification({
  required String partnerName,
  String homeName = 'Home',
  String homeId = '',
  String eventId = '',
}) {
  final who = partnerName.trim().isNotEmpty
      ? partnerName.trim()
      : 'Your partner';
  final cleanHome = homeName.trim().isNotEmpty ? homeName.trim() : 'Home';
  return NotificationCopy(
    title: cleanHome,
    body: '$who asked to delete everything.',
    groupKey: NotificationModule.home,
    partnerName: partnerName,
    eventId: eventId,
    homeId: homeId,
    eventType: 'home_delete_asked',
  );
}

/// `8 PM`, `7:30 PM`.
String _askClock(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute == 0 ? '' : ':${t.minute.toString().padLeft(2, '0')}';
  return '$h$m ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// Composes the §4 fallback notification when the phone cannot decrypt or
/// compose the event within the 8-second budget.
NotificationCopy composeFallbackNotification({
  required String homeName,
  required String partnerName,
  String homeId = '',
  String eventId = '',
  String eventType = 'fallback',
}) {
  final cleanHome = homeName.trim().isNotEmpty ? homeName.trim() : 'Home';
  final cleanPartner = partnerName.trim().isNotEmpty
      ? partnerName.trim()
      : 'Partner';
  return NotificationCopy(
    title: cleanHome,
    body: '$cleanPartner made a change. Open to see it.',
    batchKey: null,
    groupKey: NotificationModule.activity,
    batchLine: null,
    canStartCard: true,
    partnerName: cleanPartner,
    eventId: eventId,
    homeId: homeId,
    eventType: eventType,
  );
}

/// Composes the §2 local scheduled check-in reminder notification.
NotificationCopy composeCheckinReminder({String? label}) {
  final cleanLabel = (label != null && label.trim().isNotEmpty)
      ? label.trim()
      : 'Evening';
  return NotificationCopy(
    title: cleanLabel,
    body: 'A quiet moment, together.',
    batchKey: null,
    groupKey: NotificationModule.activity,
    batchLine: null,
    canStartCard: true,
    eventType: 'checkin_reminder',
  );
}

/// Local 24-hour clock hour (`21` = `9:00 PM`) at which Home's missed-payment
/// card (`"Remind me tonight"`, `486:11689`, prototype `ACT.remind`) schedules
/// its local notification.
const int kMissedPaymentTonightReminderHour = 21;

/// Local 24-hour clock hour (`9` = `9:00 AM`) at which advance commitment
/// reminders (`dueDate - remindDaysBefore`) are scheduled (`V3.4i` item 4).
const int kCommitmentAdvanceReminderHour = 9;

/// Local 24-hour clock hour (`19` = `7:00 PM`) at which due-day commitment
/// reminders (`"Did you pay the rent?"`) fire when still unmarked (`04-states-and-reminders.md`
/// line 38 & `V3.4i` item 4).
const int kCommitmentDueDayEveningReminderHour = 19;

/// Composes the calm advance reminder before a by-you bill, subscription, or
/// EMI (`04-states-and-reminders.md` line 37 — Ancy confirms wording):
/// - `daysBefore == 1`: `"<Name> is due tomorrow · ₹3,600"`
/// - `daysBefore >= 2`: `"<Name> is due in <N> days · ₹3,600"`
///
/// Calm voice (`05-copy.md`): no `"overdue"`, no `"late"`, no long dashes, and
/// amounts formatted through [formatCoveAmount]. Returns `null` when
/// `daysBefore <= 0` (`"On the day"`).
NotificationCopy? composeCommitmentAdvanceReminder({
  required String name,
  required double amount,
  int daysBefore = 1,
  String currencySymbol = '₹',
  String homeName = 'Home',
  String homeId = '',
  String subscriptionId = '',
  String dueOn = '',
}) {
  if (daysBefore <= 0 || !amount.isFinite || amount <= 0) return null;
  final cleanName = name.trim().isNotEmpty ? name.trim() : 'Payment';
  final cleanHome = homeName.trim().isNotEmpty ? homeName.trim() : 'Home';
  final cleanSymbol = currencySymbol.isNotEmpty ? currencySymbol : '₹';
  final amountText = '$cleanSymbol${formatCoveAmount(amount)}';
  final whenPhrase = daysBefore == 1 ? 'tomorrow' : 'in $daysBefore days';
  final eventKey = dueOn.isNotEmpty
      ? '${subscriptionId}_$dueOn'
      : subscriptionId;
  return NotificationCopy(
    title: cleanHome,
    body: '$cleanName is due $whenPhrase · $amountText',
    batchKey: null,
    groupKey: NotificationModule.subscriptions,
    batchLine: null,
    canStartCard: true,
    eventId: eventKey,
    homeId: homeId,
    eventType: 'commitment_advance_reminder',
  );
}

/// Composes the calm due-day `19:00` (`7:00 PM`) reminder when a by-you bill,
/// subscription, or EMI is still unmarked on its due day
/// (`04-states-and-reminders.md` line 38 — Ancy confirms wording):
/// - `"Did you pay the rent?"` (when [name] is `'Rent'` / `'the rent'`, or
///   `"Did you pay <Name>?"` otherwise), carrying the `"Mark it paid"` and
///   `"Remind me tonight"` notification actions.
NotificationCopy composeCommitmentDueTodayEveningReminder({
  required String name,
  String homeName = 'Home',
  String homeId = '',
  String subscriptionId = '',
  String dueOn = '',
}) {
  final cleanName = name.trim().isNotEmpty ? name.trim() : 'Payment';
  final lower = cleanName.toLowerCase();
  final targetPhrase = (lower == 'rent' || lower == 'the rent')
      ? 'the rent'
      : cleanName;
  final eventKey = dueOn.isNotEmpty
      ? '${subscriptionId}_$dueOn'
      : subscriptionId;
  return NotificationCopy(
    title: cleanName,
    body: 'Did you pay $targetPhrase?',
    batchKey: null,
    groupKey: NotificationModule.subscriptions,
    batchLine: null,
    canStartCard: true,
    actions: const <CoveNotificationAction>[
      CoveNotificationAction.markItPaid,
      CoveNotificationAction.remindMeTonight,
    ],
    eventId: eventKey,
    homeId: homeId,
    eventType: 'commitment_due_today_reminder',
  );
}

/// Returns the confirmation toast copy (`"Cove reminds you at 9 PM"`) derived
/// from [kMissedPaymentTonightReminderHour].
String composeMissedPaymentTonightToastMessage() {
  final rawHour = kMissedPaymentTonightReminderHour % 24;
  final hour12 = rawHour % 12 == 0 ? 12 : rawHour % 12;
  final meridiem = rawHour >= 12 ? 'PM' : 'AM';
  return 'Cove reminds you at $hour12 $meridiem';
}

/// Composes the calm `21:00` (`9:00 PM`, [kMissedPaymentTonightReminderHour])
/// local reminder scheduled by Home's missed-payment card
/// (`"Remind me tonight"`, `486:11689`).
///
/// Calm voice (`05-copy.md`, `04-states-and-reminders.md`): no `"overdue"`,
/// no `"late"`, no `"missed"`, no long dashes, and amounts formatted through
/// [formatCoveAmount].
NotificationCopy composeMissedPaymentTonightReminder({
  required String name,
  required double amount,
  String currencySymbol = '₹',
  int additionalCount = 0,
  String homeId = '',
  String subscriptionId = '',
}) {
  final cleanName = name.trim().isNotEmpty ? name.trim() : 'Payment';
  final cleanSymbol = currencySymbol.isNotEmpty ? currencySymbol : '₹';
  final amountText = '$cleanSymbol${formatCoveAmount(amount)}';
  final title = additionalCount > 0
      ? '$cleanName · +$additionalCount more'
      : cleanName;
  final body = additionalCount > 0
      ? 'Did you pay $cleanName? $amountText and ${formatCountWordUpToTen(additionalCount)} more to sort tonight.'
      : 'Did you pay $cleanName? $amountText is ready to mark paid.';
  return NotificationCopy(
    title: title,
    body: body,
    batchKey: null,
    groupKey: NotificationModule.subscriptions,
    batchLine: null,
    canStartCard: true,
    eventId: subscriptionId,
    homeId: homeId,
    eventType: 'missed_payment_tonight_reminder',
  );
}

/// Composes the 1st-of-the-month household report notification (`V3.3h` Part 4,
/// `04-states-and-reminders.md`: sent to **both** people).
///
/// Copy verbatim: `"<Month>'s report is ready. Ten minutes, both of you."`
/// A plan's reminder (`V3.7g`): `Coffee with Meera in 1 hour`, `... in
/// 10 minutes`, `... tomorrow at 4 PM`. New wording: Ancy confirms it.
// NO-FRAME: the plan reminder notification text.
NotificationCopy composePlanReminder({
  required String title,
  required int minutesBefore,
  required String startLabel,
  String homeId = '',
  String planId = '',
}) {
  final name = title.trim().isEmpty ? 'Plan' : title.trim();
  final String when;
  if (minutesBefore >= 1440) {
    when = 'tomorrow at $startLabel';
  } else if (minutesBefore >= 60 && minutesBefore % 60 == 0) {
    final h = minutesBefore ~/ 60;
    when = 'in $h ${h == 1 ? 'hour' : 'hours'}';
  } else {
    when = 'in $minutesBefore minutes';
  }
  return NotificationCopy(
    title: name,
    body: '$name $when',
    groupKey: NotificationModule.calendar,
    eventId: planId,
    homeId: homeId,
    eventType: 'plan_reminder',
  );
}

/// The partner's birthday a week before (V3.21i): "Ancy's birthday is in a
/// week." PROPOSED wording, no pronoun: Ancy confirms it.
// NO-FRAME: the birthday reminder notification text.
NotificationCopy composePartnerBirthdayReminder({
  required String name,
  String homeId = '',
}) => NotificationCopy(
  title: "${name.trim()}'s birthday is in a week.",
  body: '',
  groupKey: NotificationModule.calendar,
  homeId: homeId,
  eventType: 'birthday_reminder',
);

/// A routine's reminder (`V3.7i`): `Evening walk in 10 minutes`, `... in
/// 1 hour`. New wording: Ancy confirms it.
// NO-FRAME: the routine reminder notification text.
NotificationCopy composeRoutineReminder({
  required String title,
  required int minutesBefore,
  required String startLabel,
  String homeId = '',
  String routineEventId = '',
}) {
  final plan = composePlanReminder(
    title: title.trim().isEmpty ? 'Routine' : title,
    minutesBefore: minutesBefore,
    startLabel: startLabel,
  );
  return NotificationCopy(
    title: plan.title,
    body: minutesBefore == 0 ? plan.title : plan.body,
    groupKey: NotificationModule.calendar,
    eventId: routineEventId,
    homeId: homeId,
    eventType: 'routine_reminder',
  );
}

/// A habit's reminder (`V3.7l`): `Morning walk at 7:00 AM`, or `Morning walk
/// in 10 minutes`. New wording: Ancy confirms it.
// NO-FRAME: the habit reminder notification text.
NotificationCopy composeHabitReminder({
  required String title,
  required int minutesBefore,
  required String startLabel,
  String homeId = '',
  String habitId = '',
}) {
  final name = title.trim().isEmpty ? 'Habit' : title.trim();
  final plan = composePlanReminder(
    title: name,
    minutesBefore: minutesBefore,
    startLabel: startLabel,
  );
  return NotificationCopy(
    title: name,
    body: minutesBefore == 0 ? '$name at $startLabel' : plan.body,
    groupKey: NotificationModule.habits,
    eventId: habitId,
    homeId: homeId,
    eventType: 'habit_reminder',
  );
}

/// The Mood check-in reminder (`V3.8e`, handoff 04-states-and-reminders:
/// "End of day (set time, default 9:30 PM) · How was today? · each person").
/// It never carries anything from a mood entry: the words are fixed.
NotificationCopy composeMoodReminder({String homeId = ''}) => NotificationCopy(
  title: 'End of day',
  body: 'How was today?',
  groupKey: NotificationModule.habits,
  homeId: homeId,
  eventType: 'mood_reminder',
);

NotificationCopy composeMonthReportReadyNotification({
  required String monthName,
  String homeName = 'Home',
  String homeId = '',
  String monthKey = '',
}) {
  final cleanMonth = monthName.trim().isNotEmpty
      ? monthName.trim()
      : 'Last month';
  final cleanHome = homeName.trim().isNotEmpty ? homeName.trim() : 'Home';
  return NotificationCopy(
    title: cleanHome,
    body: "$cleanMonth's report is ready. Ten minutes, both of you.",
    batchKey: null,
    groupKey: NotificationModule.home,
    batchLine: null,
    canStartCard: true,
    eventId: monthKey,
    homeId: homeId,
    eventType: 'month_report_ready',
  );
}

/// Gate for the payday `"Give it a job"` notification (`V3.3h` Part 4):
/// returns `true` **only** when at least one savings goal exists ([hasGoals])
/// and [unplannedAmount] (`noJobYet`) is strictly positive.
bool shouldSendPaydayGiveItAJobNotification({
  required bool hasGoals,
  required double unplannedAmount,
}) {
  if (!hasGoals || !unplannedAmount.isFinite) return false;
  return (unplannedAmount * 100.0).round() > 0;
}

/// Composes the payday household `"Give it a job"` notification (`V3.3h` Part 4,
/// `04-states-and-reminders.md`: sent to **both** people **only** when goals
/// exist and unplanned monthly pay is positive).
///
/// Copy verbatim: `"Payday! Give ₹1.56L a job."` (compact Indian grouping via
/// [formatCoveCurrency]). Returns `null` when gated off.
NotificationCopy? composePaydayGiveItAJobNotification({
  required double unplannedAmount,
  required bool hasGoals,
  String currencySymbol = '₹',
  String homeName = 'Home',
  String homeId = '',
  String monthKey = '',
  String? forMonthName,
}) {
  if (!shouldSendPaydayGiveItAJobNotification(
    hasGoals: hasGoals,
    unplannedAmount: unplannedAmount,
  )) {
    return null;
  }
  final cleanSymbol = currencySymbol.isNotEmpty ? currencySymbol : '₹';
  final cleanHome = homeName.trim().isNotEmpty ? homeName.trim() : 'Home';
  final compactAmount = formatCoveCurrency(
    unplannedAmount,
    cleanSymbol,
    compact: true,
  );
  return NotificationCopy(
    title: cleanHome,
    // V3.10c: a salary paid for the month after names that month.
    // NO-FRAME wording ("a job for December."), for Ancy to confirm.
    body: forMonthName == null
        ? 'Payday! Give $compactAmount a job.'
        : 'Payday! Give $compactAmount a job for $forMonthName.',
    batchKey: null,
    groupKey: NotificationModule.home,
    batchLine: null,
    canStartCard: true,
    eventId: monthKey,
    homeId: homeId,
    eventType: 'payday_give_it_a_job',
  );
}

/// Local 24-hour clock hour (`9` = `9:00 AM`) at which card statement-in,
/// card bill-due, and bank top-up reminders fire (`V3.5f` item 4).
const int kAccountReminderHour = 9;

/// Composes the calm reminder on the day after a card's statement closing day
/// (`V3.5f` item 4 & `04-states-and-reminders.md` line 45 — Ancy confirms
/// wording):
/// - `"<Card>'s statement is in. Does Cove's ₹26,872 match?"`
///
/// Sent only to the card's owner. Returns `null` when [amount] is zero or
/// negative (`"none when the amount is zero"`).
NotificationCopy? composeCardStatementInReminder({
  required String cardName,
  required double amount,
  String currencySymbol = '₹',
  String homeName = 'Home',
  String homeId = '',
  String accountId = '',
  String statementOn = '',
}) {
  if (!amount.isFinite || (amount * 100.0).round() <= 0) return null;
  final cleanCard = cardName.trim().isNotEmpty ? cardName.trim() : 'Card';
  final cleanHome = homeName.trim().isNotEmpty ? homeName.trim() : 'Home';
  final cleanSymbol = currencySymbol.isNotEmpty ? currencySymbol : '₹';
  final amountText = '$cleanSymbol${formatCoveAmount(amount)}';
  final eventKey = statementOn.isNotEmpty
      ? '${accountId}_$statementOn'
      : accountId;
  return NotificationCopy(
    title: cleanHome,
    body: "$cleanCard's statement is in. Does Cove's $amountText match?",
    batchKey: null,
    groupKey: NotificationModule.subscriptions,
    batchLine: null,
    canStartCard: true,
    eventId: eventKey,
    homeId: homeId,
    eventType: 'card_statement_in_reminder',
  );
}

/// Composes the calm reminder on the day before a card's pay-by date (`V3.5f`
/// item 4 — Ancy confirms wording):
/// - `"<Card>'s bill is due tomorrow · ₹26,872"`
///
/// Sent only to the card's owner. Calm voice (`05-copy.md`): no `"overdue"`,
/// no `"late"`, no long dashes, and Indian grouping via [formatCoveAmount].
/// Returns `null` when [amount] is zero or negative.
NotificationCopy? composeCardBillDueReminder({
  required String cardName,
  required double amount,
  String currencySymbol = '₹',
  String homeName = 'Home',
  String homeId = '',
  String accountId = '',
  String payByOn = '',
}) {
  if (!amount.isFinite || (amount * 100.0).round() <= 0) return null;
  final cleanCard = cardName.trim().isNotEmpty ? cardName.trim() : 'Card';
  final cleanHome = homeName.trim().isNotEmpty ? homeName.trim() : 'Home';
  final cleanSymbol = currencySymbol.isNotEmpty ? currencySymbol : '₹';
  final amountText = '$cleanSymbol${formatCoveAmount(amount)}';
  final eventKey = payByOn.isNotEmpty ? '${accountId}_$payByOn' : accountId;
  return NotificationCopy(
    title: cleanHome,
    body: "$cleanCard's bill is due tomorrow · $amountText",
    batchKey: null,
    groupKey: NotificationModule.subscriptions,
    batchLine: null,
    canStartCard: true,
    eventId: eventKey,
    homeId: homeId,
    eventType: 'card_bill_due_reminder',
  );
}

/// Composes the calm bank top-up reminder on a bank account's `topUpDay`
/// (`V3.5f` item 4 & `486:34200` — Ancy confirms wording):
/// - `"Top up Bank ··7781 for November's 19 auto-debits · ₹1,14,459"`
/// - Singular: `"Top up Bank ··2290 for November's 1 auto-debit · ₹16,511"`
///
/// Sent only to the bank account's owner using `V3.5a`'s `"Keep in here"`
/// amount (SIPs excluded). Returns `null` when [autoDebitCount] is `<= 0` or
/// [amount] is zero (`"none when the amount is zero"`).
NotificationCopy? composeBankTopUpReminder({
  required String accountLabel,
  required String monthName,
  required int autoDebitCount,
  required double amount,
  String currencySymbol = '₹',
  String homeName = 'Home',
  String homeId = '',
  String accountId = '',
  String monthKey = '',
}) {
  if (autoDebitCount <= 0 ||
      !amount.isFinite ||
      (amount * 100.0).round() <= 0) {
    return null;
  }
  final cleanAccount = accountLabel.trim().isNotEmpty
      ? accountLabel.trim()
      : 'Account';
  final cleanMonth = monthName.trim().isNotEmpty
      ? monthName.trim()
      : 'this month';
  final cleanHome = homeName.trim().isNotEmpty ? homeName.trim() : 'Home';
  final cleanSymbol = currencySymbol.isNotEmpty ? currencySymbol : '₹';
  final amountText = '$cleanSymbol${formatCoveAmount(amount)}';
  final countWord = autoDebitCount == 1 ? 'auto-debit' : 'auto-debits';
  final eventKey = monthKey.isNotEmpty ? '${accountId}_$monthKey' : accountId;
  return NotificationCopy(
    title: cleanHome,
    body:
        "Top up $cleanAccount for $cleanMonth's $autoDebitCount $countWord · $amountText",
    batchKey: null,
    groupKey: NotificationModule.subscriptions,
    batchLine: null,
    canStartCard: true,
    eventId: eventKey,
    homeId: homeId,
    eventType: 'bank_top_up_reminder',
  );
}

/// Local 24-hour clock hour (`9` = `9:00 AM`) for Savings reminders: the
/// goal page says "Reminder that morning" (`486:24632`, `V3.6f` item 4).
const int kSavingReminderHour = 9;

NotificationCopy _savingReminderCopy({
  required String body,
  required String eventType,
  required String eventId,
  String homeName = 'Home',
  String homeId = '',
}) {
  final cleanHome = homeName.trim().isNotEmpty ? homeName.trim() : 'Home';
  return NotificationCopy(
    title: cleanHome,
    body: body,
    groupKey: NotificationModule.subscriptions,
    canStartCard: true,
    eventId: eventId,
    homeId: homeId,
    eventType: eventType,
  );
}

/// SIP day for a by-you saving (`04-states-and-reminders.md`, "SIP day for a
/// by-you saving"): `"₹5,000 for Goa today"`, named for the goal, else the
/// SIP or its kind. Returns `null` when [amount] is not above zero.
NotificationCopy? composeSavingSipDueReminder({
  required double amount,
  required String targetName,
  String currencySymbol = '₹',
  String homeName = 'Home',
  String homeId = '',
  String subscriptionId = '',
  String dueOn = '',
}) {
  if (!amount.isFinite || (amount * 100.0).round() <= 0) return null;
  final symbol = currencySymbol.isNotEmpty ? currencySymbol : '₹';
  return _savingReminderCopy(
    body: '$symbol${formatCoveAmount(amount)} for ${targetName.trim()} today',
    eventType: 'saving_sip_due_reminder',
    eventId: '${subscriptionId}_$dueOn',
    homeName: homeName,
    homeId: homeId,
  );
}

/// The day after "Not yet" on Did you put it in (`V3.6f` item 4; new wording,
/// Ancy confirms): `"Did you put in ₹4,000 for Amma & Appa’s gift?"`.
NotificationCopy? composeSavingSipNotYetReminder({
  required double amount,
  required String targetName,
  String currencySymbol = '₹',
  String homeName = 'Home',
  String homeId = '',
  String subscriptionId = '',
  String dueOn = '',
}) {
  if (!amount.isFinite || (amount * 100.0).round() <= 0) return null;
  final symbol = currencySymbol.isNotEmpty ? currencySymbol : '₹';
  return _savingReminderCopy(
    body:
        'Did you put in $symbol${formatCoveAmount(amount)} '
        'for ${targetName.trim()}?',
    eventType: 'saving_sip_not_yet_reminder',
    eventId: '${subscriptionId}_$dueOn',
    homeName: homeName,
    homeId: homeId,
  );
}

/// The optional "1 day before" an auto-debit SIP (`V3.6c` SIP sheet, `V3.6f`
/// item 4; new wording, Ancy confirms):
/// `"₹15,000 for Emergency fund goes in tomorrow"` (`"in 3 days"` for 2..7).
NotificationCopy? composeSavingSipAdvanceReminder({
  required double amount,
  required String targetName,
  required int daysBefore,
  String currencySymbol = '₹',
  String homeName = 'Home',
  String homeId = '',
  String subscriptionId = '',
  String dueOn = '',
}) {
  if (daysBefore <= 0) return null;
  if (!amount.isFinite || (amount * 100.0).round() <= 0) return null;
  final symbol = currencySymbol.isNotEmpty ? currencySymbol : '₹';
  final when = daysBefore == 1 ? 'tomorrow' : 'in $daysBefore days';
  return _savingReminderCopy(
    body:
        '$symbol${formatCoveAmount(amount)} for ${targetName.trim()} '
        'goes in $when',
    eventType: 'saving_sip_advance_reminder',
    eventId: '${subscriptionId}_$dueOn',
    homeName: homeName,
    homeId: homeId,
  );
}

/// Monthly Update values reminder (`V3.6f` item 4).
NotificationCopy composeSavingValuesReminder({
  String homeName = 'Home',
  String homeId = '',
  String dateKey = '',
}) => _savingReminderCopy(
  body:
      'What are your savings worth today? '
      'Update values when you have a minute.',
  eventType: 'saving_values_reminder',
  eventId: dateKey,
  homeName: homeName,
  homeId: homeId,
);

/// A goal is reached (`V3.6f` item 4): `"Amma & Appa’s gift is ready. ₹40,000
/// put in."`. The partner's copy says who put in the last of it (new wording,
/// Ancy confirms): `"Amma & Appa’s gift is ready. Saba put in the last of the
/// ₹40,000."`.
NotificationCopy? composeSavingGoalReachedNotification({
  required String goalName,
  required double putInAmount,
  String? byName,
  String currencySymbol = '₹',
  String homeName = 'Home',
  String homeId = '',
  String goalId = '',
}) {
  final cleanGoal = goalName.trim();
  if (cleanGoal.isEmpty) return null;
  if (!putInAmount.isFinite || (putInAmount * 100.0).round() <= 0) return null;
  final symbol = currencySymbol.isNotEmpty ? currencySymbol : '₹';
  final amountText = '$symbol${formatCoveAmount(putInAmount)}';
  final who = byName?.trim() ?? '';
  final body = who.isEmpty
      ? '$cleanGoal is ready. $amountText put in.'
      : '$cleanGoal is ready. $who put in the last of the $amountText.';
  return _savingReminderCopy(
    body: body,
    eventType: 'saving_goal_reached',
    eventId: goalId,
    homeName: homeName,
    homeId: homeId,
  );
}

/// Resolves a currency code (`INR`, `USD`, `EUR`, etc.) to its symbol,
/// preferring [fallbackSymbol] when [code] is null/empty or default `'USD'`.
String resolveNotificationCurrencySymbol(
  String? code, {
  String? fallbackSymbol,
}) {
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
    default:
      return fallbackSymbol ?? '\$';
  }
}

/// Formats numbers of things: words up to ten (`one`..`ten`), digits after (`11`, ...).
String formatCountWordUpToTen(int n) {
  const words = <String>[
    'zero',
    'one',
    'two',
    'three',
    'four',
    'five',
    'six',
    'seven',
    'eight',
    'nine',
    'ten',
  ];
  if (n >= 0 && n <= 10) return words[n];
  return '$n';
}

/// Formats `{n} left` for `list_item_toggled`:
/// `nothing left` at 0, `one left`..`ten left` for 1..10, `11 left` for >= 11.
String formatItemsLeftPhrase(int remaining) {
  if (remaining <= 0) return 'nothing left';
  return '${formatCountWordUpToTen(remaining)} left';
}

/// Formats habit streak counts (`{N} days running.`):
/// Sentence-cased number words up to 99 (`Two`, `Twenty-three`, `Ninety-nine`),
/// digits for 100 and beyond (`100`).
String formatStreakCount(int n) {
  if (n < 0 || n >= 100) return '$n';
  const underTwenty = <String>[
    'Zero',
    'One',
    'Two',
    'Three',
    'Four',
    'Five',
    'Six',
    'Seven',
    'Eight',
    'Nine',
    'Ten',
    'Eleven',
    'Twelve',
    'Thirteen',
    'Fourteen',
    'Fifteen',
    'Sixteen',
    'Seventeen',
    'Eighteen',
    'Nineteen',
  ];
  if (n < 20) return underTwenty[n];

  const tensWords = <int, String>{
    20: 'Twenty',
    30: 'Thirty',
    40: 'Forty',
    50: 'Fifty',
    60: 'Sixty',
    70: 'Seventy',
    80: 'Eighty',
    90: 'Ninety',
  };
  const ones = <String>[
    '',
    'one',
    'two',
    'three',
    'four',
    'five',
    'six',
    'seven',
    'eight',
    'nine',
  ];
  final tens = (n ~/ 10) * 10;
  final rem = n % 10;
  final tensWord = tensWords[tens]!;
  if (rem == 0) return tensWord;
  return '$tensWord-${ones[rem]}';
}

/// Formats `{day}` for calendar events (`design/specs/15-notifications.md` §2):
/// - Within the next six days (`0 <= diffDays <= 6`): full weekday (`Saturday`).
/// - Further out: `EEE d MMM` (`Sat 14 Nov`).
String formatCalendarDay(DateTime eventStart, {required DateTime today}) {
  final todayLocal = today.toLocal();
  final eventLocal = eventStart.toLocal();
  final todayDate = DateTime(todayLocal.year, todayLocal.month, todayLocal.day);
  final eventDate = DateTime(eventLocal.year, eventLocal.month, eventLocal.day);
  final diffDays = eventDate.difference(todayDate).inDays;
  if (diffDays >= 0 && diffDays <= 6) {
    return DateFormat('EEEE').format(eventLocal);
  }
  return DateFormat('EEE d MMM').format(eventLocal);
}

/// Formats `{when}` for calendar events (`design/specs/15-notifications.md` §2):
/// - All-day events have no time (`Saturday` or `Sat 14 Nov`).
/// - Timed events append `, h:mm a` (`Saturday, 7:30 PM` or `Sat 14 Nov, 7:30 PM`).
String formatCalendarWhen(
  DateTime eventStart, {
  required DateTime today,
  required bool isAllDay,
}) {
  final eventLocal = eventStart.toLocal();
  final dayStr = formatCalendarDay(eventLocal, today: today);
  if (isAllDay) return dayStr;
  final timeStr = DateFormat('h:mm a').format(eventLocal);
  return '$dayStr, $timeStr';
}

/// Maps a billing cycle code to the §2 phrase (`a month`, `a year`, `every 3 months`).
String formatBillingCyclePhrase(String rawCycle) {
  final norm = rawCycle.trim().toLowerCase();
  switch (norm) {
    case 'monthly':
    case 'month':
    case 'a month':
      return 'a month';
    case 'annual':
    case 'yearly':
    case 'year':
    case 'a year':
      return 'a year';
    case 'every_3_months':
    case 'quarterly':
    case 'quarter':
    case 'every 3 months':
      return 'every 3 months';
    case 'weekly':
    case 'week':
      return 'a week';
    case 'biweekly':
    case 'every_2_weeks':
      return 'every 2 weeks';
    default:
      final match = RegExp(r'^every_(\d+)_months$').firstMatch(norm);
      if (match != null) {
        return 'every ${match.group(1)} months';
      }
      return 'a month';
  }
}

bool _isPrivatePayload(Map<String, dynamic> p, NotificationContext ctx) {
  if (ctx.isPrivate) return true;
  if (p['is_private'] == true) return true;
  if (p['visibility'] == 'private_to_me') return true;
  final splitRatio = p['split_ratio'];
  if (splitRatio is num && splitRatio < 0) return true;
  final targetDays = p['target_days_per_week'];
  if (targetDays is num && targetDays < 0) return true;
  return false;
}

String? _extractString(Map<String, dynamic> p, List<String> keys) {
  for (final k in keys) {
    final val = p[k];
    if (val is String && val.trim().isNotEmpty) {
      return val.trim();
    }
  }
  return null;
}

DateTime? _parseDateTime(Object? raw) {
  if (raw == null) return null;
  if (raw is DateTime) return raw;
  if (raw is String && raw.trim().isNotEmpty) {
    return DateTime.tryParse(raw.trim());
  }
  return null;
}
