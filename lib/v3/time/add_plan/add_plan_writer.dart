import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/notifications/notification_controller.dart';
import '../../../sync/db/app_database.dart';
import '../../../sync/providers/active_home_provider.dart';
import '../../../sync/providers/cove_sync_providers.dart';
import '../sheets/time_sheet_writer.dart' show planPayload;
import '../time_format.dart';
import '../time_occurrences.dart';

/// The write of Add plan (`V3.7g`): `calendar_event_added` through the
/// outbox, with the v20 fields, then the reminder on this phone.
abstract class V3AddPlanWriter {
  /// The active home, or throws.
  String homeId();

  /// A fresh plan id.
  String newId();

  /// Writes [plan]; schedules its reminder when [remindHere] (the viewer is
  /// in it). [startWall] is the start in wall time, for the reminder's words.
  Future<void> addPlan(
    LocalCalendarEvent plan, {
    required bool remindHere,
    required int startWallMinute,
  });
}

class _EmitAddPlanWriter implements V3AddPlanWriter {
  final Ref ref;
  _EmitAddPlanWriter(this.ref);

  @override
  String homeId() {
    final h = ref.read(activeHomeIdProvider)?.trim();
    if (h == null || h.isEmpty) throw StateError('No active home selected.');
    return h;
  }

  @override
  String newId() =>
      'plan-${clock.now().microsecondsSinceEpoch.toRadixString(36)}';

  @override
  Future<void> addPlan(
    LocalCalendarEvent plan, {
    required bool remindHere,
    required int startWallMinute,
  }) async {
    await ref.read(coveEmitActionProvider)(
      eventType: 'calendar_event_added',
      payload: {...planPayload(plan), 'created_by': plan.createdBy},
      targetHomeId: plan.homeId,
    );
    final before = plan.reminderMinutes;
    if (!remindHere || before == null) return;
    await ref
        .read(notificationServiceProvider)
        .schedulePlanReminder(
          planId: plan.id,
          title: plan.title,
          start: plan.startTime,
          minutesBefore: before,
          startLabel: formatClock(startWallMinute % kMinutesPerDay),
          homeId: plan.homeId,
        );
  }
}

final v3AddPlanWriterProvider = Provider<V3AddPlanWriter>(
  (ref) => _EmitAddPlanWriter(ref),
);
