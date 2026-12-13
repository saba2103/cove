import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../features/notifications/quiet_hours.dart';
import '../../../sync/providers/active_home_provider.dart';

// The birthday (V3.20e store, V3.21i sharing): day and month only. Your own
// is kept on this phone; it travels to the partner inside the encrypted
// `member_profile_updated` payload (key [kBirthdayPayloadKey], "MM-DD" or
// null when cleared), and the partner's copy is kept in secure storage on
// their phone. Never logged.

/// The payload key. Absent (a phone older than V3.21i): nothing changes.
const String kBirthdayPayloadKey = 'birthday';

/// A leap year, so 29 Feb is kept (the picker's fixed year).
const int kBirthdayYear = 2000;

/// "MM-DD", or null.
String? encodeBirthday(DateTime? day) {
  if (day == null) return null;
  final mm = day.month.toString().padLeft(2, '0');
  final dd = day.day.toString().padLeft(2, '0');
  return '$mm-$dd';
}

/// The day from "MM-DD" in [kBirthdayYear], or null when [raw] is not one.
DateTime? decodeBirthday(Object? raw) {
  if (raw is! String) return null;
  final parts = raw.split('-');
  if (parts.length != 2) return null;
  final m = int.tryParse(parts[0]);
  final d = int.tryParse(parts[1]);
  if (m == null || d == null || m < 1 || m > 12 || d < 1) return null;
  final day = DateTime(kBirthdayYear, m, d);
  return day.month == m ? day : null;
}

/// The birthday Edit profile keeps (change 37): day and month, on this
/// phone. Sent to the partner with the profile (V3.21i).
class V3ProfileBirthday {
  const V3ProfileBirthday._();

  static String _key(String userId) => 'cove_user_birthday_$userId';

  static const int year = kBirthdayYear;

  static Future<DateTime?> read(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return decodeBirthday(prefs.getString(_key(userId)));
  }

  static Future<void> write(String userId, DateTime? day) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = encodeBirthday(day);
    if (raw == null) {
      await prefs.remove(_key(userId));
    } else {
      await prefs.setString(_key(userId), raw);
    }
  }

  /// "14 Mar".
  static String label(DateTime day) => DateFormat('d MMM').format(day);
}

/// The secure-storage key of the partner's birthday for [homeId].
String partnerBirthdayKey(String homeId) => 'cove_partner_birthday_$homeId';

/// The partner's birthday on this phone, per home.
class PartnerBirthdayStore {
  final FlutterSecureStorage storage;
  const PartnerBirthdayStore([this.storage = const FlutterSecureStorage()]);

  Future<DateTime?> read(String homeId) async {
    if (homeId.isEmpty) return null;
    try {
      return decodeBirthday(
        await storage.read(key: partnerBirthdayKey(homeId)),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> write(String homeId, DateTime? day) async {
    if (homeId.isEmpty) return;
    final raw = encodeBirthday(day);
    try {
      if (raw == null) {
        await storage.delete(key: partnerBirthdayKey(homeId));
      } else {
        await storage.write(key: partnerBirthdayKey(homeId), value: raw);
      }
    } catch (_) {}
  }
}

final partnerBirthdayStoreProvider = Provider<PartnerBirthdayStore>(
  (ref) => const PartnerBirthdayStore(),
);

/// The active home's partner birthday, or null.
class PartnerBirthdayNotifier extends Notifier<DateTime?> {
  static final Set<PartnerBirthdayNotifier> _active = {};

  /// Every live notifier reads the store again (a payload arrived).
  static void refreshAll() {
    for (final n in _active.toList()) {
      unawaited(n._load());
    }
  }

  @override
  DateTime? build() {
    _active.add(this);
    ref.onDispose(() => _active.remove(this));
    ref.watch(activeHomeIdProvider);
    unawaited(Future<void>.microtask(_load));
    return null;
  }

  Future<void> _load() async {
    final homeId = ref.read(activeHomeIdProvider) ?? '';
    final day = await ref.read(partnerBirthdayStoreProvider).read(homeId);
    if (_active.contains(this) && day != state) state = day;
  }
}

final partnerBirthdayProvider =
    NotifierProvider<PartnerBirthdayNotifier, DateTime?>(
      PartnerBirthdayNotifier.new,
    );

/// Whether this phone has a partner-birthday reminder scheduled, so a phone
/// without one never wakes the notification plugin to cancel nothing.
const String kPartnerBirthdayReminderOnKey =
    'cove_v3_partner_birthday_reminder_on';

Future<bool> partnerBirthdayReminderOn() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(kPartnerBirthdayReminderOnKey) ?? false;
  } catch (_) {
    return false;
  }
}

Future<void> setPartnerBirthdayReminderOn(bool on) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    if (on) {
      await prefs.setBool(kPartnerBirthdayReminderOnKey, true);
    } else {
      await prefs.remove(kPartnerBirthdayReminderOnKey);
    }
  } catch (_) {}
}

/// Seven days before, at 9:00 on this phone (PROPOSED 10).
const int kBirthdayReminderDaysBefore = 7;
const int kBirthdayReminderHour = 9;

/// [birthday]'s day in [year]: 29 Feb is 28 Feb in a year without one, as
/// the Calendar shows a yearly big day.
DateTime birthdayIn(int year, DateTime birthday) {
  final last = DateTime(year, birthday.month + 1, 0).day;
  return DateTime(
    year,
    birthday.month,
    birthday.day > last ? last : birthday.day,
  );
}

/// The next reminder after [now]: seven days before a birthday, at 9:00, or
/// at the end of [quiet] when 9:00 is inside it. A birthday already inside
/// the week (or a reminder time already gone) waits for next year.
({DateTime at, DateTime day})? nextBirthdayReminder({
  required DateTime birthday,
  required DateTime now,
  QuietHours quiet = const QuietHours(),
}) {
  for (var year = now.year; year <= now.year + 2; year++) {
    final day = birthdayIn(year, birthday);
    var at = DateTime(
      day.year,
      day.month,
      day.day - kBirthdayReminderDaysBefore,
      kBirthdayReminderHour,
    );
    if (quiet.isQuietAt(at)) {
      at = DateTime(at.year, at.month, at.day, 0, quiet.endMinutes);
    }
    if (at.isAfter(now)) return (at: at, day: day);
  }
  return null;
}
