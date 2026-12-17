import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../features/activity/activity_formatter.dart';
import '../../../features/auth/auth_controller.dart';
import '../../../sync/providers/active_home_provider.dart';
import '../../../sync/providers/cove_sync_providers.dart';
import 'v3_activity_page.dart' show kV3ActivityKeeps;

/// When this phone last opened Activity (V3.21p, PROPOSED 3). One timestamp,
/// in shared preferences on this phone only: never synced, logged or sent.
const String kV3ActivitySeenKey = 'cove_v3_activity_seen_at';

/// When Activity was last opened here; `null` if never. Loading counts as
/// "not known yet", so the bell shows no dot until the value is read.
class V3ActivitySeenNotifier extends AsyncNotifier<DateTime?> {
  @override
  Future<DateTime?> build() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final ms = prefs.getInt(kV3ActivitySeenKey);
      return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
    } catch (_) {
      return null;
    }
  }

  /// Activity was opened: everything up to now is seen.
  Future<void> markOpened() async {
    final now = clock.now();
    state = AsyncData(now);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(kV3ActivitySeenKey, now.millisecondsSinceEpoch);
    } catch (_) {}
  }
}

final v3ActivitySeenProvider =
    AsyncNotifierProvider<V3ActivitySeenNotifier, DateTime?>(
      V3ActivitySeenNotifier.new,
    );

/// The newest thing the partner did that Activity shows (the last 90 days),
/// or `null`. Your own rows never count.
final v3LatestPartnerActivityProvider = StreamProvider.autoDispose<DateTime?>((
  ref,
) {
  if (!ref.watch(activeHomeHasPartnerProvider)) return Stream.value(null);
  final homeId = ref.watch(activeHomeIdProvider);
  final userId = ref.watch(authProvider).value?.id;
  if (homeId == null || userId == null) return Stream.value(null);
  final db = ref.watch(appDatabaseProvider);
  return db
      .watchActivityEvents(homeId, currentUserId: userId, limit: 500)
      .map((rows) {
        final from = clock.now().subtract(kV3ActivityKeeps);
        for (final row in rows) {
          if (row.createdAt.isBefore(from)) return null;
          if (!ActivityFormatter.isLocalActorId(row.actorId, userId)) {
            return row.createdAt;
          }
        }
        return null;
      });
});

/// The bell's dot: the partner did something since Activity was last opened
/// on this phone (never opened: any partner activity). No partner, no dot.
final v3ActivityHasNewProvider = Provider<bool>((ref) {
  final seen = ref.watch(v3ActivitySeenProvider);
  if (!seen.hasValue) return false;
  final latest = ref.watch(v3LatestPartnerActivityProvider).value;
  if (latest == null) return false;
  final at = seen.value;
  return at == null || latest.isAfter(at);
});
