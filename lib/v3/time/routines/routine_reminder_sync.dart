import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/notifications/notification_controller.dart';
import '../../../sync/providers/active_home_provider.dart';
import '../../home/home_headline.dart'
    show homeClockNowProvider, homeTimeZoneOffsetProvider;
import '../time_occurrences.dart' show CoveTimeZone;
import '../time_page_providers.dart';
import 'routine_reminders.dart';

/// Keeps this phone's routine reminders in step with the records (`V3.7i`
/// item 6). Called on app resume and when the Routines page sees a change.
/// Safe no-op without a home, the rows or the service.
Future<void> syncActiveHomeRoutineReminders(WidgetRef ref) async {
  try {
    final homeId = ref.read(activeHomeIdProvider);
    final sources = ref.read(v3TimeSourcesProvider).value;
    if (homeId == null || homeId.isEmpty || sources == null) return;
    final wall = ref.read(homeClockNowProvider);
    final offset = ref.read(homeTimeZoneOffsetProvider);
    final now = (
      instant: offset == null ? wall : wall.subtract(offset),
      zone: offset == null ? CoveTimeZone.device : CoveTimeZone.fixed(offset),
    );
    await ref
        .read(notificationServiceProvider)
        .syncRoutineReminders(
          plans: planRoutineReminders(
            sources: sources,
            people: ref.read(v3TimePeopleProvider),
            now: now.instant,
            zone: now.zone,
          ),
          allRoutineEventIds: allRoutineEventIds(sources.routineEvents),
          homeId: homeId,
        );
  } catch (_) {}
}
