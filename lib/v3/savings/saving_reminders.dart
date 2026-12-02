import 'package:flutter/foundation.dart' show immutable, visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/notifications/notification_copy.dart';
import '../../sync/db/app_database.dart';
import '../commitments/commitment_backfill.dart';
import 'saving_maths.dart';
import 'saving_models.dart';
import 'saving_put_in.dart';

/// Kind of Savings reminder (`V3.6f` item 4). The wire value is the
/// notification's `eventType`; every one starts with `saving_` so a tap opens
/// Savings (`NotificationDetailDispatcher.isSavingNotificationPayload`).
enum SavingReminderKind {
  /// SIP day for a by-you saving, 9 AM: "₹5,000 for Goa today".
  sipDue('saving_sip_due_reminder'),

  /// The morning after "Not yet": "Did you put in ₹4,000 for …?".
  sipNotYet('saving_sip_not_yet_reminder'),

  /// The optional "1 day before" an auto-debit SIP.
  sipAdvance('saving_sip_advance_reminder'),

  /// The 1st of the month (or the chosen day): "What are your savings worth
  /// today? Update values when you have a minute."
  updateValues('saving_values_reminder'),

  /// A goal reached: "Amma & Appa’s gift is ready. ₹40,000 put in."
  goalReached('saving_goal_reached');

  final String eventType;
  const SavingReminderKind(this.eventType);

  static SavingReminderKind? tryFromEventType(String? raw) {
    for (final k in SavingReminderKind.values) {
      if (k.eventType == raw) return k;
    }
    return null;
  }
}

/// Per-reminder switches for Savings, on this phone, under Reminders settings
/// (`V3.6f` item 4), plus the day of the month for the Update values reminder
/// ("1st of every month" on `486:25491`; `31` means the last day).
@immutable
class SavingReminderPreferences {
  static const String sipPrefKey = 'cove_v3_reminder_saving_sip';
  static const String valuesPrefKey = 'cove_v3_reminder_saving_values';
  static const String valuesDayPrefKey = 'cove_v3_reminder_saving_values_day';
  static const String goalReachedPrefKey =
      'cove_v3_reminder_saving_goal_reached';

  /// SIP day, the day after "Not yet", and the auto-debit "1 day before".
  final bool sipEnabled;
  final bool valuesEnabled;
  final int valuesDay;
  final bool goalReachedEnabled;

  const SavingReminderPreferences({
    this.sipEnabled = true,
    this.valuesEnabled = true,
    this.valuesDay = 1,
    this.goalReachedEnabled = true,
  });

  bool isKindEnabled(SavingReminderKind kind) => switch (kind) {
        SavingReminderKind.sipDue ||
        SavingReminderKind.sipNotYet ||
        SavingReminderKind.sipAdvance =>
          sipEnabled,
        SavingReminderKind.updateValues => valuesEnabled,
        SavingReminderKind.goalReached => goalReachedEnabled,
      };

  /// `true` unless [eventType] is a Savings reminder that has been switched off.
  bool isEventTypeEnabled(String eventType) {
    final kind = SavingReminderKind.tryFromEventType(eventType);
    return kind == null || isKindEnabled(kind);
  }

  SavingReminderPreferences copyWith({
    bool? sipEnabled,
    bool? valuesEnabled,
    int? valuesDay,
    bool? goalReachedEnabled,
  }) =>
      SavingReminderPreferences(
        sipEnabled: sipEnabled ?? this.sipEnabled,
        valuesEnabled: valuesEnabled ?? this.valuesEnabled,
        valuesDay: (valuesDay ?? this.valuesDay).clamp(1, 31),
        goalReachedEnabled: goalReachedEnabled ?? this.goalReachedEnabled,
      );

  static Future<SavingReminderPreferences> load([
    SharedPreferences? prefs,
  ]) async {
    try {
      final p = prefs ?? await SharedPreferences.getInstance();
      return SavingReminderPreferences(
        sipEnabled: p.getBool(sipPrefKey) ?? true,
        valuesEnabled: p.getBool(valuesPrefKey) ?? true,
        valuesDay: (p.getInt(valuesDayPrefKey) ?? 1).clamp(1, 31),
        goalReachedEnabled: p.getBool(goalReachedPrefKey) ?? true,
      );
    } catch (_) {
      return const SavingReminderPreferences();
    }
  }

  Future<void> save([SharedPreferences? prefs]) async {
    try {
      final p = prefs ?? await SharedPreferences.getInstance();
      await p.setBool(sipPrefKey, sipEnabled);
      await p.setBool(valuesPrefKey, valuesEnabled);
      await p.setInt(valuesDayPrefKey, valuesDay);
      await p.setBool(goalReachedPrefKey, goalReachedEnabled);
    } catch (_) {}
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SavingReminderPreferences &&
          sipEnabled == other.sipEnabled &&
          valuesEnabled == other.valuesEnabled &&
          valuesDay == other.valuesDay &&
          goalReachedEnabled == other.goalReachedEnabled;

  @override
  int get hashCode =>
      Object.hash(sipEnabled, valuesEnabled, valuesDay, goalReachedEnabled);
}

class SavingReminderPreferencesNotifier
    extends Notifier<SavingReminderPreferences> {
  static SavingReminderPreferences? cachedInitialValue;

  @visibleForTesting
  static void resetTestState() {
    cachedInitialValue = null;
  }

  @override
  SavingReminderPreferences build() {
    _load();
    return cachedInitialValue ?? const SavingReminderPreferences();
  }

  Future<void> _load() async {
    final loaded = await SavingReminderPreferences.load();
    cachedInitialValue = loaded;
    if (ref.mounted && state != loaded) state = loaded;
  }

  Future<void> _set(SavingReminderPreferences next) async {
    state = next;
    cachedInitialValue = next;
    await next.save();
  }

  Future<void> setSipEnabled(bool v) => _set(state.copyWith(sipEnabled: v));
  Future<void> setValuesEnabled(bool v) =>
      _set(state.copyWith(valuesEnabled: v));
  Future<void> setValuesDay(int day) => _set(state.copyWith(valuesDay: day));
  Future<void> setGoalReachedEnabled(bool v) =>
      _set(state.copyWith(goalReachedEnabled: v));
}

final savingReminderPreferencesProvider = NotifierProvider<
    SavingReminderPreferencesNotifier, SavingReminderPreferences>(
  SavingReminderPreferencesNotifier.new,
);

String savingSipDueReminderTag(String subscriptionId, String dueOn) =>
    'cove_saving_sip_due_${subscriptionId}_$dueOn';
String savingSipNotYetReminderTag(String subscriptionId, String dueOn) =>
    'cove_saving_sip_not_yet_${subscriptionId}_$dueOn';
String savingSipAdvanceReminderTag(String subscriptionId, String dueOn) =>
    'cove_saving_sip_advance_${subscriptionId}_$dueOn';
String savingValuesReminderTag(String dateKey) =>
    'cove_saving_values_$dateKey';
String savingGoalReachedReminderTag(String goalId) =>
    'cove_saving_goal_reached_$goalId';

/// Deterministic 31-bit notification ID derived from [tag].
int savingReminderNotificationId(String tag) => tag.hashCode & 0x7fffffff;

/// `true` when [viewerRole] puts in for a SIP whose "Who puts in" is [who].
bool isSavingPutInByViewer(SavingPutInBy who, CommitmentWhoPays viewerRole) =>
    switch (who) {
      SavingPutInBy.both => true,
      SavingPutInBy.you => viewerRole != CommitmentWhoPays.ancy,
      SavingPutInBy.ancy => viewerRole == CommitmentWhoPays.ancy,
    };

/// The member writing a put in: the person who tapped (`V3.6f` item 1).
SavingPutInBy savingPutInByForViewer(CommitmentWhoPays viewerRole) =>
    viewerRole == CommitmentWhoPays.ancy ? SavingPutInBy.ancy : SavingPutInBy.you;

/// One planned local Savings reminder.
@immutable
class SavingReminderPlan {
  final SavingReminderKind kind;
  final DateTime scheduledAt;
  final NotificationCopy copy;
  final String tag;
  final String? subscriptionId;
  final String? dueOn;
  final String? goalId;
  final String? kindKey;

  const SavingReminderPlan({
    required this.kind,
    required this.scheduledAt,
    required this.copy,
    required this.tag,
    this.subscriptionId,
    this.dueOn,
    this.goalId,
    this.kindKey,
  });

  int get notificationId => savingReminderNotificationId(tag);

  Map<String, dynamic> toPayloadMap() => <String, dynamic>{
        'event_type': kind.eventType,
        'reminder_kind': kind.name,
        if (subscriptionId != null) 'subscription_id': subscriptionId,
        if (dueOn != null) 'due_on': dueOn,
        if (goalId != null) 'goal_id': goalId,
        if (kindKey != null) 'kind_key': kindKey,
      };
}

DateTime _at(String dateKey, int hour) {
  final d = parseCommitmentDateKey(dateKey);
  return DateTime(d.year, d.month, d.day, hour);
}

/// The next Update values reminder date on or after [now]'s date for
/// [day] (`31` = the last day, clamped in short months).
String nextSavingValuesReminderDateKey({
  required DateTime now,
  required int day,
}) {
  final today = DateTime(now.year, now.month, now.day);
  final thisMonth = formatSavingMonthKey(today);
  final thisDue = resolveCommitmentDueDateKey(month: thisMonth, dueDay: day);
  final atThis = _at(thisDue, kSavingReminderHour);
  if (!atThis.isBefore(now)) return thisDue;
  return resolveCommitmentDueDateKey(
    month: addCommitmentMonths(thisMonth, 1),
    dueDay: day,
  );
}

/// Calm Savings reminders for one phone (`V3.6f` item 4):
/// 1. **SIP day** for a by-you SIP, 9 AM on the due day, only to the member(s)
///    who put in. Nothing once it is put in or skipped.
/// 2. **Auto-debit SIPs** get nothing except the optional "1 day before" the
///    SIP sheet offers (`remindDaysBefore` 1..7).
/// 3. **Update values** on the chosen day (default the 1st), 9 AM, to each
///    person, only when a typed (not rate-based) kind holds money.
/// 4. **Goal reached** on the day an auto-debit instalment takes a goal to its
///    amount (a by-you tick sends it through the relay instead).
/// Returns nothing when reminders are off or muted, and honours each switch.
List<SavingReminderPlan> evaluateSavingRemindersForViewer({
  required Iterable<ResolvedSavingSip> sips,
  required Iterable<LocalCommitmentPayment> payments,
  required Iterable<LocalSavingEntry> entries,
  required Iterable<LocalSavingGoal> goals,
  Iterable<V3GoalMaths> goalMaths = const <V3GoalMaths>[],
  bool hasTypedKindsWithMoney = false,
  required DateTime now,
  required CommitmentWhoPays viewerRole,
  SavingReminderPreferences preferences = const SavingReminderPreferences(),
  bool remindersEnabled = true,
  bool notificationsMuted = false,
  bool onlyFutureFromNow = false,
  String homeName = 'Home',
  String homeId = '',
  String currencySymbol = '₹',
  int horizonDays = 62,
}) {
  if (!remindersEnabled || notificationsMuted) {
    return const <SavingReminderPlan>[];
  }
  final today = DateTime(now.year, now.month, now.day);
  final todayKey = formatSavingDateKey(today);
  final thisMonth = formatSavingMonthKey(today);
  final nextMonth = addCommitmentMonths(thisMonth, 1);
  final horizonKey =
      formatSavingDateKey(today.add(Duration(days: horizonDays)));
  final goalNameById = <String, String>{for (final g in goals) g.id: g.name};
  final paymentByKey = <String, LocalCommitmentPayment>{
    for (final p in payments) '${p.subscriptionId}|${p.dueOn}': p,
  };
  final sipEntryByKey = <String, LocalSavingEntry>{
    for (final e in entries)
      if (e.subscriptionRef != null && e.dueOn != null)
        '${e.subscriptionRef}|${e.dueOn}': e,
  };
  final plans = <SavingReminderPlan>[];
  bool keep(DateTime at) => !onlyFutureFromNow || !at.isBefore(now);

  // 1 & 2. SIPs.
  if (preferences.sipEnabled) {
    for (final sip in sips) {
      if (!sip.isActive) continue;
      if (!isSavingPutInByViewer(sip.whoPutsIn, viewerRole)) continue;
      for (var i = 0; i < 3; i++) {
        final month = addCommitmentMonths(thisMonth, i);
        final item = buildSavingSipItemForMonth(
          sip: sip,
          month: month,
          todayKey: todayKey,
          thisMonth: thisMonth,
          nextMonth: nextMonth,
          paymentByKey: paymentByKey,
          sipEntryByKey: sipEntryByKey,
          goalNameById: goalNameById,
        );
        if (item == null || item.isSkipped) continue;
        if (item.dueOn.compareTo(todayKey) < 0) continue;
        if (item.dueOn.compareTo(horizonKey) > 0) continue;
        final target = savingItemTargetName(item);
        if (!sip.isAutoDebit) {
          if (item.isPutIn) continue;
          final at = _at(item.dueOn, kSavingReminderHour);
          if (!keep(at)) continue;
          final copy = composeSavingSipDueReminder(
            amount: item.amount,
            targetName: target,
            currencySymbol: currencySymbol,
            homeName: homeName,
            homeId: homeId,
            subscriptionId: sip.subscriptionId,
            dueOn: item.dueOn,
          );
          if (copy == null) continue;
          plans.add(SavingReminderPlan(
            kind: SavingReminderKind.sipDue,
            scheduledAt: at,
            copy: copy,
            tag: savingSipDueReminderTag(sip.subscriptionId, item.dueOn),
            subscriptionId: sip.subscriptionId,
            dueOn: item.dueOn,
            goalId: item.goalId,
            kindKey: item.kindKey,
          ));
        } else {
          final daysBefore = sip.subscription.remindDaysBefore;
          if (daysBefore == null || daysBefore <= 0) continue;
          final due = parseCommitmentDateKey(item.dueOn);
          final at = DateTime(
            due.year,
            due.month,
            due.day - daysBefore.clamp(1, 7),
            kSavingReminderHour,
          );
          if (at.isBefore(today) || !keep(at)) continue;
          final copy = composeSavingSipAdvanceReminder(
            amount: item.amount,
            targetName: target,
            daysBefore: daysBefore.clamp(1, 7),
            currencySymbol: currencySymbol,
            homeName: homeName,
            homeId: homeId,
            subscriptionId: sip.subscriptionId,
            dueOn: item.dueOn,
          );
          if (copy == null) continue;
          plans.add(SavingReminderPlan(
            kind: SavingReminderKind.sipAdvance,
            scheduledAt: at,
            copy: copy,
            tag: savingSipAdvanceReminderTag(sip.subscriptionId, item.dueOn),
            subscriptionId: sip.subscriptionId,
            dueOn: item.dueOn,
            goalId: item.goalId,
            kindKey: item.kindKey,
          ));
        }
      }
    }
  }

  // 3. Update values.
  if (preferences.valuesEnabled && hasTypedKindsWithMoney) {
    final dateKey =
        nextSavingValuesReminderDateKey(now: now, day: preferences.valuesDay);
    final at = _at(dateKey, kSavingReminderHour);
    if (keep(at)) {
      plans.add(SavingReminderPlan(
        kind: SavingReminderKind.updateValues,
        scheduledAt: at,
        copy: composeSavingValuesReminder(
          homeName: homeName,
          homeId: homeId,
          dateKey: dateKey,
        ),
        tag: savingValuesReminderTag(dateKey),
      ));
    }
  }

  // 4. Goal reached on an auto-debit day.
  if (preferences.goalReachedEnabled) {
    for (final g in goalMaths) {
      if (g.isClosed || g.isReached || g.targetPaise <= 0) continue;
      final active = g.linkedSips.where((s) => s.isActive).toList();
      if (active.isEmpty || active.any((s) => !s.isAutoDebit)) continue;
      var running = g.putInPaise;
      String? reachedOn;
      for (var i = 0; i < 3 && reachedOn == null; i++) {
        final month = addCommitmentMonths(thisMonth, i);
        final due = <({String dueOn, int paise})>[];
        for (final s in active) {
          final item = buildSavingSipItemForMonth(
            sip: s,
            month: month,
            todayKey: todayKey,
            thisMonth: thisMonth,
            nextMonth: nextMonth,
            paymentByKey: paymentByKey,
            sipEntryByKey: sipEntryByKey,
            goalNameById: goalNameById,
          );
          if (item == null || item.isPutIn || item.isSkipped) continue;
          if (item.dueOn.compareTo(todayKey) <= 0) continue;
          due.add((dueOn: item.dueOn, paise: item.amountPaise));
        }
        due.sort((a, b) => a.dueOn.compareTo(b.dueOn));
        for (final d in due) {
          running += d.paise;
          if (running >= g.targetPaise) {
            reachedOn = d.dueOn;
            break;
          }
        }
      }
      if (reachedOn == null || reachedOn.compareTo(horizonKey) > 0) continue;
      final at = _at(reachedOn, kSavingReminderHour);
      if (!keep(at)) continue;
      final copy = composeSavingGoalReachedNotification(
        goalName: g.name,
        putInAmount: paiseToSavingRupees(running),
        currencySymbol: currencySymbol,
        homeName: homeName,
        homeId: homeId,
        goalId: g.id,
      );
      if (copy == null) continue;
      plans.add(SavingReminderPlan(
        kind: SavingReminderKind.goalReached,
        scheduledAt: at,
        copy: copy,
        tag: savingGoalReachedReminderTag(g.id),
        goalId: g.id,
      ));
    }
  }

  plans.sort((a, b) {
    final c = a.scheduledAt.compareTo(b.scheduledAt);
    return c != 0 ? c : a.tag.compareTo(b.tag);
  });
  return List<SavingReminderPlan>.unmodifiable(plans);
}
