import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../sync/db/app_database.dart';
import '../../../sync/pending_delete_service.dart';
import '../../../sync/providers/active_home_provider.dart';
import '../../../sync/providers/cove_sync_providers.dart';
import '../time_data.dart';

/// The writes of the plan and routine sheets (`V3.7f`). Edits go out on the
/// same outbox kinds as adding (`calendar_event_*`, `routine_event_*`,
/// `routine_*`), carrying the v20 fields.
abstract class V3TimeSheetWriter {
  /// Saves [plan] as it now is (`calendar_event_updated`).
  Future<void> updatePlan(LocalCalendarEvent plan);

  /// Hides the plan now and deletes it when the 5-second Undo runs out.
  Future<void> cancelPlan(String planId);
  Future<void> undoCancelPlan(String planId);

  /// Saves [routine] as it now is (`routine_event_updated`), and its parent's
  /// weekdays when [daysJson] is given (`routine_updated`).
  Future<void> updateRoutine(
    LocalRoutineEvent routine, {
    LocalRoutine? parent,
    String? daysJson,
  });

  /// "Skip tonight": records [date] (`yyyy-MM-dd`) as skipped.
  Future<void> skipRoutine({
    required String routineEventId,
    required String date,
    required String memberId,
  });
  Future<void> unskipRoutine({
    required String routineEventId,
    required String date,
  });

  /// Asks the partner to take a routine for one date ("Just tonight").
  Future<String> askHandoverTonight({
    required String routineEventId,
    required String fromMember,
    required String toMember,
    required DateTime proposedStart,
    required DateTime proposedEnd,
  });
}

class _EmitTimeSheetWriter implements V3TimeSheetWriter {
  final Ref ref;
  _EmitTimeSheetWriter(this.ref);

  String _home() {
    final h = ref.read(activeHomeIdProvider)?.trim();
    if (h == null || h.isEmpty) throw StateError('No active home selected.');
    return h;
  }

  Future<void> _emit(String type, Map<String, dynamic> payload) => ref.read(
    coveEmitActionProvider,
  )(eventType: type, payload: payload, targetHomeId: _home());

  String _id(String prefix) =>
      '$prefix-${clock.now().microsecondsSinceEpoch.toRadixString(36)}';

  @override
  Future<void> updatePlan(LocalCalendarEvent p) =>
      _emit('calendar_event_updated', planPayload(p));

  @override
  Future<void> cancelPlan(String planId) async {
    await ref
        .read(pendingDeleteServiceProvider)
        .scheduleDelete(kind: PendingDeleteKind.event, id: planId);
  }

  @override
  Future<void> undoCancelPlan(String planId) => ref
      .read(pendingDeleteServiceProvider)
      .undoDelete(kind: PendingDeleteKind.event, id: planId);

  @override
  Future<void> updateRoutine(
    LocalRoutineEvent r, {
    LocalRoutine? parent,
    String? daysJson,
  }) async {
    if (parent != null && daysJson != null) {
      await _emit('routine_updated', {
        'id': parent.id,
        'home_id': parent.homeId,
        'name': parent.name,
        'days_json': daysJson,
      });
    }
    await _emit('routine_event_updated', routinePayload(r));
  }

  @override
  Future<void> skipRoutine({
    required String routineEventId,
    required String date,
    required String memberId,
  }) => _emit(TimeEventTypes.routineSkipSet, {
    'routine_event_id': routineEventId,
    'date': date,
    'skipped_by': memberId,
    'skipped_at': clock.now().toUtc().toIso8601String(),
  });

  @override
  Future<void> unskipRoutine({
    required String routineEventId,
    required String date,
  }) => _emit(TimeEventTypes.routineSkipCleared, {
    'routine_event_id': routineEventId,
    'date': date,
  });

  @override
  Future<String> askHandoverTonight({
    required String routineEventId,
    required String fromMember,
    required String toMember,
    required DateTime proposedStart,
    required DateTime proposedEnd,
  }) async {
    final id = _id('ask');
    await _emit(
      TimeEventTypes.askCreated,
      TimePayloadCodec.encodeAsk(
        LocalTimeAsk(
          id: id,
          homeId: _home(),
          kind: 'handover',
          subjectId: routineEventId,
          fromMember: fromMember,
          toMember: toMember,
          scope: 'tonight',
          proposedStart: proposedStart,
          proposedEnd: proposedEnd,
          status: 'waiting',
          createdAt: clock.now().toUtc(),
        ),
      ),
    );
    return id;
  }
}

/// The full `calendar_event_*` payload of [p], with its v20 fields.
Map<String, dynamic> planPayload(LocalCalendarEvent p) => {
  'id': p.id,
  'home_id': p.homeId,
  'title': p.title,
  'description': p.description,
  'start_time': p.startTime.toUtc().toIso8601String(),
  'end_time': p.endTime.toUtc().toIso8601String(),
  'is_all_day': p.isAllDay,
  'location': p.location,
  'recurrence': p.recurrence,
  'owner': p.owner,
  ...TimePayloadCodec.planFields(p),
};

/// The full `routine_event_*` payload of [r], with its v20 fields.
Map<String, dynamic> routinePayload(LocalRoutineEvent r) => {
  'id': r.id,
  'routine_id': r.routineId,
  'home_id': r.homeId,
  'title': r.title,
  'start_minutes': r.startMinutes,
  'end_minutes': r.endMinutes,
  'category': r.category,
  'notes': r.notes,
  'owner': r.owner,
  ...TimePayloadCodec.routineFields(r),
};

final v3TimeSheetWriterProvider = Provider<V3TimeSheetWriter>(
  (ref) => _EmitTimeSheetWriter(ref),
);
