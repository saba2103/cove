import 'package:clock/clock.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/auth/auth_controller.dart';
import '../../../sync/db/app_database.dart';
import '../../../sync/providers/active_home_provider.dart';
import '../../../sync/providers/cove_sync_providers.dart';
import '../../../core/utils/uuid_generator.dart';
import '../time_data.dart';
import '../time_occurrences.dart' show isoDate;
import 'habit_form_data.dart';

/// The writes of the Habits pages (`V3.7k`), on the existing outbox kinds:
/// a keep is `habit_checkin_toggled` (attributed to the person who tapped,
/// so a habit done with Ancy keeps a tick each), pause and stop are
/// `habit_updated` with the v20 `paused_until` and `stopped_at`. A v2 habit
/// marked private (negative target) stays on this phone.
abstract class V3HabitWriter {
  /// Keeps [habit] on [date] for the person on this phone, or undoes it.
  Future<void> keep(LocalHabit habit, DateTime date, {required bool kept});

  /// Pauses [habit] until [until] (the civil date it counts again); null
  /// ends the pause.
  Future<void> pause(LocalHabit habit, DateTime? until);

  /// Stops [habit] now; [stopped] false is the Undo.
  Future<void> stop(LocalHabit habit, {required bool stopped});

  /// Start again (V3.17g): sets the habit's run, its [startedOn]
  /// (`yyyy-MM-dd`) and [stoppedAt]. Start again is today and no stop; the
  /// Undo writes the old two back.
  Future<void> setRun(
    LocalHabit habit, {
    required String? startedOn,
    required DateTime? stoppedAt,
  });

  /// Add habit (`V3.7l`): writes [draft] as a new shared habit starting on
  /// [startOn], or over [was] (Edit habit). Returns the habit's id.
  Future<String> save(
    HabitFormDraft draft, {
    LocalHabit? was,
    required DateTime startOn,
  });
}

class _EmitHabitWriter implements V3HabitWriter {
  final Ref ref;
  _EmitHabitWriter(this.ref);

  AppDatabase get _db => ref.read(appDatabaseProvider);

  String _home() {
    final h = ref.read(activeHomeIdProvider)?.trim();
    if (h == null || h.isEmpty) throw StateError('No active home selected.');
    return h;
  }

  String get _me => ref.read(authProvider).value?.id ?? 'local_user';

  static bool _private(LocalHabit h) => h.targetDaysPerWeek < 0;

  @override
  Future<void> keep(
    LocalHabit habit,
    DateTime date, {
    required bool kept,
  }) async {
    final home = _home();
    final day = isoDate(date);
    final me = _me;
    if (_private(habit)) {
      if (kept) {
        await _db
            .into(_db.localHabitCheckins)
            .insertOnConflictUpdate(
              LocalHabitCheckinsCompanion.insert(
                id: '${habit.id}-$day-$me',
                homeId: home,
                habitId: habit.id,
                checkinDate: day,
                memberId: me,
                createdAt: clock.now().toUtc(),
              ),
            );
      } else {
        await (_db.delete(_db.localHabitCheckins)..where(
              (t) =>
                  t.habitId.equals(habit.id) &
                  t.checkinDate.equals(day) &
                  t.memberId.equals(me),
            ))
            .go();
      }
      return;
    }
    await ref.read(coveEmitActionProvider)(
      eventType: 'habit_checkin_toggled',
      targetHomeId: home,
      payload: {
        'habit_id': habit.id,
        'habit_name': habit.name,
        'name': habit.name,
        'title': habit.name,
        'checkin_date': day,
        'checked': kept,
        'home_id': home,
      },
    );
  }

  Future<void> _patch(LocalHabit habit, Map<String, dynamic> fields) async {
    if (_private(habit)) {
      await (_db.update(
        _db.localHabits,
      )..where((t) => t.id.equals(habit.id))).write(
        LocalHabitsCompanion(
          pausedUntil: fields.containsKey(TimePayloadKeys.pausedUntil)
              ? Value(fields[TimePayloadKeys.pausedUntil] as String?)
              : const Value.absent(),
          startedOn: fields.containsKey(TimePayloadKeys.startedOn)
              ? Value(fields[TimePayloadKeys.startedOn] as String?)
              : const Value.absent(),
          stoppedAt: fields.containsKey(TimePayloadKeys.stoppedAt)
              ? Value(
                  DateTime.tryParse(
                    fields[TimePayloadKeys.stoppedAt] as String? ?? '',
                  ),
                )
              : const Value.absent(),
        ),
      );
      return;
    }
    await ref.read(coveEmitActionProvider)(
      eventType: 'habit_updated',
      targetHomeId: habit.homeId,
      payload: {'id': habit.id, 'home_id': habit.homeId, ...fields},
    );
  }

  @override
  Future<void> pause(LocalHabit habit, DateTime? until) => _patch(habit, {
    TimePayloadKeys.pausedUntil: until == null ? null : isoDate(until),
  });

  @override
  Future<void> stop(LocalHabit habit, {required bool stopped}) =>
      _patch(habit, {
        TimePayloadKeys.stoppedAt: stopped
            ? clock.now().toUtc().toIso8601String()
            : null,
      });

  @override
  Future<void> setRun(
    LocalHabit habit, {
    required String? startedOn,
    required DateTime? stoppedAt,
  }) => _patch(habit, {
    TimePayloadKeys.startedOn: startedOn,
    TimePayloadKeys.stoppedAt: stoppedAt?.toUtc().toIso8601String(),
  });

  @override
  Future<String> save(
    HabitFormDraft draft, {
    LocalHabit? was,
    required DateTime startOn,
  }) async {
    final fields = draft.payload();
    if (was == null) {
      final home = _home();
      final id = generateCoveUuid();
      await ref.read(coveEmitActionProvider)(
        eventType: 'habit_created',
        targetHomeId: home,
        payload: {
          'id': id,
          'home_id': home,
          ...fields,
          TimePayloadKeys.startedOn: isoDate(startOn),
          'created_by': _me,
          'created_at': clock.now().toUtc().toIso8601String(),
        },
      );
      return id;
    }
    if (_private(was)) {
      // A v2 habit kept on this phone stays here (decision "Shared by
      // default": existing private rows stay private).
      await (_db.update(
        _db.localHabits,
      )..where((t) => t.id.equals(was.id))).write(
        LocalHabitsCompanion(
          name: Value(draft.name.trim()),
          cadence: Value(draft.cadence),
          targetDaysPerWeek: Value(-draft.target.abs()),
          whenKind: Value(draft.when.name),
          whenMinutes: Value(draft.whenMinutes),
          reminderMinutes: Value(
            draft.whenMinutes == null ? null : draft.reminderMinutes,
          ),
          withBoth: Value(draft.withBoth),
          customDaysJson: Value(draft.customDaysJson),
        ),
      );
      return was.id;
    }
    await ref.read(coveEmitActionProvider)(
      eventType: 'habit_updated',
      targetHomeId: was.homeId,
      payload: {'id': was.id, 'home_id': was.homeId, ...fields},
    );
    return was.id;
  }
}

final v3HabitWriterProvider = Provider<V3HabitWriter>(_EmitHabitWriter.new);
