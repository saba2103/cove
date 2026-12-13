import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../features/notifications/notification_controller.dart';
import '../../../sync/providers/active_home_provider.dart';
import '../../time/time_page_providers.dart' show v3TimePeopleProvider;
import 'birthday.dart';

/// Keeps the partner's birthday reminder in step (V3.21i): scheduled from
/// the shared birthday and the partner's name, cancelled without either.
/// Called when the app opens, on resume, when either changes and when a
/// switch changes. Never throws; logs nothing about the birthday.
Future<void> syncPartnerBirthdayReminder(WidgetRef ref) async {
  try {
    final homeId = ref.read(activeHomeIdProvider) ?? '';
    final birthday = homeId.isEmpty
        ? null
        : await ref.read(partnerBirthdayStoreProvider).read(homeId);
    // Nothing to schedule and nothing scheduled: leave the plugin alone.
    if (birthday == null && !await partnerBirthdayReminderOn()) return;
    await ref
        .read(notificationServiceProvider)
        .syncPartnerBirthdayReminder(
          name: ref.read(v3TimePeopleProvider).partnerName,
          birthday: birthday,
          homeId: homeId,
        );
  } catch (_) {}
}
