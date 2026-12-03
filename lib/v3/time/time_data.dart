import '../../sync/db/app_database.dart';

/// Outbox and relay event kinds for Cove v3 Time (`V3.7a`, schema v20).
///
/// A v19 build ignores these through `LocalStateStoreImpl`'s `default: break;`
/// and replays them once after upgrading
/// (`SyncEngineImpl.reconcileUnprojectedV20TimeEvents`).
///
/// The new columns on plans, routines, habits and bills travel on the existing
/// kinds (`calendar_event_*`, `routine_event_*`, `habit_*`, `subscription_*`)
/// under the keys in [TimePayloadKeys]; a v19 build drops those keys and keeps
/// the rest of the record.
abstract final class TimeEventTypes {
  static const String askCreated = 'time_ask_created';
  static const String askAnswered = 'time_ask_answered';
  static const String askClosed = 'time_ask_closed';
  static const String askDeleted = 'time_ask_deleted';
  static const String routineTickSet = 'routine_tick_set';
  static const String routineTickCleared = 'routine_tick_cleared';
  static const String routineSkipSet = 'routine_skip_set';
  static const String routineSkipCleared = 'routine_skip_cleared';
  static const String routineOwnerOverrideSet = 'routine_owner_override_set';
  static const String routineOwnerOverrideCleared =
      'routine_owner_override_cleared';
  static const String habitRestDayUsed = 'habit_rest_day_used';
  static const String habitRestDayCleared = 'habit_rest_day_cleared';

  static const List<String> all = <String>[
    askCreated,
    askAnswered,
    askClosed,
    askDeleted,
    routineTickSet,
    routineTickCleared,
    routineSkipSet,
    routineSkipCleared,
    routineOwnerOverrideSet,
    routineOwnerOverrideCleared,
    habitRestDayUsed,
    habitRestDayCleared,
  ];

  /// Existing kinds that carry v20 fields (re-read once after upgrading).
  static const List<String> extendedV2Kinds = <String>[
    'calendar_event_added',
    'calendar_event_updated',
    'routine_event_created',
    'routine_event_updated',
    'habit_created',
    'habit_updated',
    'subscription_added',
    'subscription_updated',
  ];
}

/// Wire keys for the v20 columns on existing kinds.
abstract final class TimePayloadKeys {
  // Plans (`calendar_event_*`).
  static const String isBigDay = 'is_big_day';
  static const String planReminderMinutes = 'reminder_minutes';
  static const String planDaysJson = 'days_json';
  // Routines (`routine_event_*`).
  static const String frequency = 'frequency';
  static const String dayOfMonth = 'day_of_month';
  static const String routineReminderMinutes = 'reminder_minutes';
  static const String reminderBoth = 'reminder_both';
  static const String showOnCalendar = 'show_on_calendar';
  static const String isActive = 'is_active';
  // Habits (`habit_*`).
  static const String whenKind = 'when_kind';
  static const String whenMinutes = 'when_minutes';
  static const String habitReminderMinutes = 'reminder_minutes';
  static const String withBoth = 'with_both';
  static const String customDaysJson = 'custom_days_json';
  static const String startedOn = 'started_on';
  static const String pausedUntil = 'paused_until';
  static const String stoppedAt = 'stopped_at';
  // Bills (`subscription_*`).
  static const String timeBoughtMinutesPerMonth =
      'time_bought_minutes_per_month';
}

/// Allowed values (`V3.7a`). Anything else on the wire is ignored.
abstract final class TimeValues {
  static const Set<String> askKinds = {'plan', 'handover'};
  static const Set<String> askScopes = {'tonight', 'fromNowOn'};
  static const Set<String> askStatuses = {
    'waiting',
    'accepted',
    'declined',
    'closed',
  };
  static const Set<String> routineFrequencies = {
    'daily',
    'days',
    'weekly',
    'monthly',
  };
  static const Set<String> habitWhenKinds = {
    'morning',
    'evening',
    'night',
    'anytime',
  };
}

String timeAskTombstoneId(String askId) => 'time_ask:$askId';
String routineTickTombstoneId(String routineEventId, String date, String memberId) =>
    'routine_tick:$routineEventId:$date:$memberId';
String routineSkipTombstoneId(String routineEventId, String date) =>
    'routine_skip:$routineEventId:$date';
String routineOwnerOverrideTombstoneId(String routineEventId, String date) =>
    'routine_owner_override:$routineEventId:$date';
String habitRestDayTombstoneId(String homeId, String memberId, String date) =>
    'habit_rest_day:$homeId:$memberId:$date';

/// Payload encoders shared by later writers and the tests (`V3.7a`).
abstract final class TimePayloadCodec {
  static String? _iso(DateTime? d) => d?.toUtc().toIso8601String();

  static Map<String, dynamic> encodeAsk(LocalTimeAsk ask) => <String, dynamic>{
        'id': ask.id,
        'home_id': ask.homeId,
        'kind': ask.kind,
        'subject_id': ask.subjectId,
        'from_member': ask.fromMember,
        'to_member': ask.toMember,
        'scope': ask.scope,
        'proposed_start': _iso(ask.proposedStart),
        'proposed_end': _iso(ask.proposedEnd),
        'status': ask.status,
        'created_at': _iso(ask.createdAt),
        'answered_at': _iso(ask.answeredAt),
      };

  static Map<String, dynamic> encodeTick(LocalRoutineTick t) =>
      <String, dynamic>{
        'routine_event_id': t.routineEventId,
        'date': t.date,
        'member_id': t.memberId,
        'done_at': _iso(t.doneAt),
      };

  static Map<String, dynamic> encodeSkip(LocalRoutineSkip s) =>
      <String, dynamic>{
        'routine_event_id': s.routineEventId,
        'date': s.date,
        'skipped_by': s.skippedBy,
        'skipped_at': _iso(s.skippedAt),
      };

  static Map<String, dynamic> encodeOwnerOverride(
    LocalRoutineOwnerOverride o,
  ) =>
      <String, dynamic>{
        'routine_event_id': o.routineEventId,
        'date': o.date,
        'member_id': o.memberId,
        'set_at': _iso(o.setAt),
      };

  static Map<String, dynamic> encodeRestDay(LocalHabitRestDay r) =>
      <String, dynamic>{
        'habit_id': r.habitId,
        'member_id': r.memberId,
        'date': r.date,
        'used_at': _iso(r.usedAt),
      };

  /// v20 fields of a plan, merged into a `calendar_event_*` payload.
  static Map<String, dynamic> planFields(LocalCalendarEvent e) =>
      <String, dynamic>{
        TimePayloadKeys.isBigDay: e.isBigDay,
        TimePayloadKeys.planReminderMinutes: e.reminderMinutes,
        TimePayloadKeys.planDaysJson: e.daysJson,
      };

  /// v20 fields of a routine, merged into a `routine_event_*` payload.
  static Map<String, dynamic> routineFields(LocalRoutineEvent e) =>
      <String, dynamic>{
        TimePayloadKeys.frequency: e.frequency,
        TimePayloadKeys.dayOfMonth: e.dayOfMonth,
        TimePayloadKeys.routineReminderMinutes: e.reminderMinutes,
        TimePayloadKeys.reminderBoth: e.reminderBoth,
        TimePayloadKeys.showOnCalendar: e.showOnCalendar,
        TimePayloadKeys.isActive: e.isActive,
      };

  /// v20 fields of a habit, merged into a `habit_*` payload.
  static Map<String, dynamic> habitFields(LocalHabit h) => <String, dynamic>{
        TimePayloadKeys.whenKind: h.whenKind,
        TimePayloadKeys.whenMinutes: h.whenMinutes,
        TimePayloadKeys.habitReminderMinutes: h.reminderMinutes,
        TimePayloadKeys.withBoth: h.withBoth,
        TimePayloadKeys.customDaysJson: h.customDaysJson,
        TimePayloadKeys.startedOn: h.startedOn,
        TimePayloadKeys.pausedUntil: h.pausedUntil,
        TimePayloadKeys.stoppedAt: _iso(h.stoppedAt),
      };
}
