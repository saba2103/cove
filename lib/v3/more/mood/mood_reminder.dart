import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../features/notifications/notification_controller.dart';
import '../../../sync/providers/active_home_provider.dart';
import '../../home/home_headline.dart' show homeClockNowProvider;
import 'mood_data.dart';
import 'mood_providers.dart';

// The Mood check-in reminder (`V3.8e` item 8). One per person, kept on this
// phone only (SharedPreferences), scheduled through the existing local
// reminder pipeline. It says only "How was today?".

const String kMoodReminderTag = 'mood_reminder';

/// SharedPreferences key: minutes after midnight, absent when off.
const String kMoodReminderPrefsKey = 'v3_mood_reminder_minutes';

/// 9:30 PM, "works for most" (Mood day one, 486:36124).
const int kMoodReminderDefaultMinutes = 21 * 60 + 30;

/// The next time the reminder should ring after [now]: today at [minutes]
/// unless that has passed or today's check-in is already in, else tomorrow.
DateTime planMoodReminder({
  required int minutes,
  required DateTime now,
  required bool checkedInToday,
}) {
  final today = DateTime(
    now.year,
    now.month,
    now.day,
    minutes ~/ 60,
    minutes % 60,
  );
  if (!checkedInToday && today.isAfter(now)) return today;
  return DateTime(
    now.year,
    now.month,
    now.day + 1,
    minutes ~/ 60,
    minutes % 60,
  );
}

/// The reminder time on this phone, or null when it is off.
class V3MoodReminderNotifier extends AsyncNotifier<int?> {
  @override
  Future<int?> build() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(kMoodReminderPrefsKey);
  }

  /// Turns the reminder on at [minutes] (null turns it off) and schedules it.
  Future<void> set(int? minutes) async {
    final prefs = await SharedPreferences.getInstance();
    if (minutes == null) {
      await prefs.remove(kMoodReminderPrefsKey);
    } else {
      await prefs.setInt(kMoodReminderPrefsKey, minutes);
    }
    state = AsyncData(minutes);
    await _sync(
      read: <T>(ProviderListenable<T> p) => ref.read(p),
      minutes: () async => minutes,
    );
  }
}

final v3MoodReminderProvider =
    AsyncNotifierProvider<V3MoodReminderNotifier, int?>(
      V3MoodReminderNotifier.new,
    );

/// Keeps the scheduled reminder in step: on app resume and after the day's
/// first check-in. Safe no-op without a home or the service.
Future<void> syncMoodReminderFromWidget(WidgetRef ref) => _sync(
  read: <T>(ProviderListenable<T> p) => ref.read(p),
  minutes: () => ref.read(v3MoodReminderProvider.future),
);

Future<void> _sync({
  required T Function<T>(ProviderListenable<T> p) read,
  required Future<int?> Function() minutes,
}) async {
  try {
    final homeId = read(activeHomeIdProvider);
    if (homeId == null || homeId.isEmpty) return;
    final service = read(notificationServiceProvider);
    final at = await minutes();
    if (at == null) {
      await service.cancelMoodReminder();
      return;
    }
    final now = read(homeClockNowProvider);
    final viewer = read(v3MoodPeopleProvider).viewerId;
    final entries = read(v3MoodEntriesProvider).value ?? const [];
    final todayKey = moodDateKey(now);
    final checkedIn = entries.any(
      (e) => e.memberId == viewer && e.date == todayKey,
    );
    await service.scheduleMoodReminder(
      at: planMoodReminder(minutes: at, now: now, checkedInToday: checkedIn),
      homeId: homeId,
    );
  } catch (_) {}
}
