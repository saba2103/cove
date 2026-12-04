import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Quiet hours (`V3.8i`, Reminders row of `486:11950`): while quiet, a push
/// about the partner's activity is not shown on this phone. It stays in
/// Activity. Reminders the person set for a time of their own still ring.
@immutable
class QuietHours {
  static const String _kOn = 'cove_quiet_hours_on_v1';
  static const String _kStart = 'cove_quiet_hours_start_v1';
  static const String _kEnd = 'cove_quiet_hours_end_v1';

  /// 10 PM, the frame's start.
  static const int defaultStartMinutes = 22 * 60;

  /// 7 AM, the frame's end.
  static const int defaultEndMinutes = 7 * 60;

  final bool on;

  /// Minutes after midnight.
  final int startMinutes;
  final int endMinutes;

  const QuietHours({
    this.on = false,
    this.startMinutes = defaultStartMinutes,
    this.endMinutes = defaultEndMinutes,
  });

  QuietHours copyWith({bool? on, int? startMinutes, int? endMinutes}) =>
      QuietHours(
        on: on ?? this.on,
        startMinutes: startMinutes ?? this.startMinutes,
        endMinutes: endMinutes ?? this.endMinutes,
      );

  /// `true` when [at] falls inside the window (it may cross midnight).
  bool isQuietAt(DateTime at) {
    if (!on || startMinutes == endMinutes) return false;
    final m = at.hour * 60 + at.minute;
    if (startMinutes < endMinutes) return m >= startMinutes && m < endMinutes;
    return m >= startMinutes || m < endMinutes;
  }

  static Future<QuietHours> load([SharedPreferences? prefs]) async {
    try {
      final p = prefs ?? await SharedPreferences.getInstance();
      return QuietHours(
        on: p.getBool(_kOn) ?? false,
        startMinutes: p.getInt(_kStart) ?? defaultStartMinutes,
        endMinutes: p.getInt(_kEnd) ?? defaultEndMinutes,
      );
    } catch (_) {
      return const QuietHours();
    }
  }

  Future<void> save([SharedPreferences? prefs]) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    await p.setBool(_kOn, on);
    await p.setInt(_kStart, startMinutes);
    await p.setInt(_kEnd, endMinutes);
  }

  @override
  bool operator ==(Object other) =>
      other is QuietHours &&
      other.on == on &&
      other.startMinutes == startMinutes &&
      other.endMinutes == endMinutes;

  @override
  int get hashCode => Object.hash(on, startMinutes, endMinutes);
}

/// "10 PM", "7 AM", "7:30 AM".
String quietHoursTimeLabel(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  final hour12 = h % 12 == 0 ? 12 : h % 12;
  final suffix = h < 12 ? 'AM' : 'PM';
  return m == 0
      ? '$hour12 $suffix'
      : '$hour12:${m.toString().padLeft(2, '0')} $suffix';
}

/// The Reminders row's line: "Quiet from 10 PM to 7 AM" (frame), or
/// "Quiet hours off" (NO-FRAME) when they are off.
String quietHoursLine(QuietHours q) => q.on
    ? 'Quiet from ${quietHoursTimeLabel(q.startMinutes)} to '
          '${quietHoursTimeLabel(q.endMinutes)}'
    : 'Quiet hours off';

class QuietHoursNotifier extends Notifier<QuietHours> {
  @override
  QuietHours build() {
    Future<void>.microtask(() async {
      final loaded = await QuietHours.load();
      if (loaded != state) state = loaded;
    });
    return const QuietHours();
  }

  Future<void> set(QuietHours next) async {
    state = next;
    await next.save();
  }
}

final quietHoursProvider = NotifierProvider<QuietHoursNotifier, QuietHours>(
  QuietHoursNotifier.new,
);
