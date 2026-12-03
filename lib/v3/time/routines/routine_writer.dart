import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/uuid_generator.dart';
import '../../../sync/db/app_database.dart';
import '../../../sync/providers/active_home_provider.dart';
import '../../../sync/providers/cove_sync_providers.dart';
import '../sheets/time_sheet_writer.dart' show routinePayload;
import '../time_page_data.dart';
import 'routines_data.dart';

/// The writes of the routine form (`V3.7i`), on the existing outbox kinds
/// (`routine_*`, `routine_event_*`) with the v20 fields.
///
/// A v3 routine is one job ([LocalRoutineEvent]) under its own parent
/// ([LocalRoutines], which holds the weekdays). A v2 job that shares its
/// parent with other jobs gets a parent of its own when its days change, so
/// the other jobs keep theirs.
abstract class V3RoutineWriter {
  /// Adds a routine; returns the job's id.
  Future<String> create(RoutineDraft draft, V3TimePeople people);

  /// Saves [draft] over [was]. [siblings] is how many jobs share its parent.
  Future<void> update(
    LocalRoutineEvent was,
    RoutineDraft draft,
    V3TimePeople people, {
    LocalRoutine? parent,
    int siblings = 1,
  });

  /// "Stop this routine": the job stops running (kept, so Undo brings it
  /// back). [active] false stops it, true is the Undo.
  Future<void> setActive(LocalRoutineEvent routine, {required bool active});
}

class _EmitRoutineWriter implements V3RoutineWriter {
  final Ref ref;
  _EmitRoutineWriter(this.ref);

  String _home() {
    final h = ref.read(activeHomeIdProvider)?.trim();
    if (h == null || h.isEmpty) throw StateError('No active home selected.');
    return h;
  }

  Future<void> _emit(String type, Map<String, dynamic> payload) => ref.read(
    coveEmitActionProvider,
  )(eventType: type, payload: payload, targetHomeId: _home());

  Future<void> _parent(
    String id,
    String name,
    List<int> days, {
    required bool created,
    String? createdBy,
  }) => _emit(created ? 'routine_created' : 'routine_updated', {
    'id': id,
    'home_id': _home(),
    'name': name,
    'days_json': jsonEncode(days),
    'created_by': ?createdBy,
  });

  LocalRoutineEvent _event(
    RoutineDraft d,
    V3TimePeople people, {
    required String id,
    required String routineId,
    LocalRoutineEvent? was,
  }) => LocalRoutineEvent(
    id: id,
    routineId: routineId,
    homeId: _home(),
    title: d.name.trim(),
    startMinutes: d.startMinute,
    endMinutes: d.endMinute,
    category: was?.category,
    notes: was?.notes,
    createdAt: was?.createdAt ?? clock.now().toUtc(),
    owner: d.ownerValue(people),
    frequency: d.frequency,
    dayOfMonth: d.storedDayOfMonth,
    reminderMinutes: d.reminderMinutes,
    reminderBoth: d.reminderBoth,
    showOnCalendar: was?.showOnCalendar ?? true,
    isActive: true,
  );

  @override
  Future<String> create(RoutineDraft d, V3TimePeople people) async {
    final parentId = generateCoveUuid();
    final id = generateCoveUuid();
    await _parent(
      parentId,
      d.name.trim(),
      d.storedDays,
      created: true,
      createdBy: people.viewerId,
    );
    await _emit('routine_event_created', {
      ...routinePayload(_event(d, people, id: id, routineId: parentId)),
      'created_by': people.viewerId,
    });
    return id;
  }

  @override
  Future<void> update(
    LocalRoutineEvent was,
    RoutineDraft d,
    V3TimePeople people, {
    LocalRoutine? parent,
    int siblings = 1,
  }) async {
    var routineId = was.routineId;
    final days = jsonEncode(d.storedDays);
    if (parent == null || siblings > 1) {
      if (parent?.daysJson != days) {
        routineId = generateCoveUuid();
        await _parent(
          routineId,
          d.name.trim(),
          d.storedDays,
          created: true,
          createdBy: people.viewerId,
        );
      }
    } else if (parent.daysJson != days || parent.name != d.name.trim()) {
      await _parent(parent.id, d.name.trim(), d.storedDays, created: false);
    }
    await _emit(
      'routine_event_updated',
      routinePayload(
        _event(d, people, id: was.id, routineId: routineId, was: was),
      ),
    );
  }

  @override
  Future<void> setActive(LocalRoutineEvent r, {required bool active}) => _emit(
    'routine_event_updated',
    routinePayload(r.copyWith(isActive: Value(active))),
  );
}

final v3RoutineWriterProvider = Provider<V3RoutineWriter>(
  (ref) => _EmitRoutineWriter(ref),
);
