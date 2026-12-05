import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Optional timezone offset override for deterministic multi-timezone tests.
final homeTimeZoneOffsetProvider = Provider<Duration?>((ref) => null);

/// The real wall-clock moment, in the offset's zone when one is set.
DateTime homeWallNow(Duration? offset) {
  final raw = clock.now();
  return offset != null ? raw.toUtc().add(offset) : raw.toLocal();
}

DateTime _dateOf(DateTime t) => DateTime(t.year, t.month, t.day);

/// The calendar date the app treats as today.
///
/// It changes only when the date really changes: a timer fires just after
/// the next midnight (no polling), and [refresh] re-checks when the app
/// returns from the background or an edit is about to be stamped. When the
/// date is unchanged nothing is notified, so nothing rebuilds.
class HomeTodayNotifier extends Notifier<DateTime> {
  Timer? _midnight;

  @override
  DateTime build() {
    ref.onDispose(() => _midnight?.cancel());
    final today = _dateOf(homeWallNow(ref.watch(homeTimeZoneOffsetProvider)));
    _scheduleMidnight();
    return today;
  }

  /// Re-reads the clock; updates (and notifies) only if the date moved.
  void refresh() {
    final today = _dateOf(homeWallNow(ref.read(homeTimeZoneOffsetProvider)));
    if (today != state) state = today;
    _scheduleMidnight();
  }

  void _scheduleMidnight() {
    _midnight?.cancel();
    final now = homeWallNow(ref.read(homeTimeZoneOffsetProvider));
    final next = DateTime(now.year, now.month, now.day + 1);
    // Wall-clock difference; one second past midnight so the date has moved.
    final wait = DateTime.utc(next.year, next.month, next.day)
        .difference(
          DateTime.utc(
            now.year,
            now.month,
            now.day,
            now.hour,
            now.minute,
            now.second,
            now.millisecond,
          ),
        );
    _midnight = Timer(wait + const Duration(seconds: 1), refresh);
  }
}

final homeTodayProvider =
    NotifierProvider<HomeTodayNotifier, DateTime>(HomeTodayNotifier.new);
