import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../sync/db/app_database.dart';
import '../../../sync/providers/active_home_provider.dart';
import '../../home/home_headline.dart' show HomeNowWidgetRef;
import '../../income/v3_income_pickers.dart';
import '../../time/habits/habits_data.dart' show formatDayMonth;
import 'mood_data.dart';
import 'mood_providers.dart';

/// PROPOSED (V3.21e): the day control's spoken label and the picker's
/// title, from the prototype's "Pick a day" (`time.js`).
const String kMoodPickDayLabel = 'Pick a day';

/// PROPOSED (V3.21e): what a day with your mood adds to its spoken label,
/// after "Saved" on the Mood page.
const String kMoodPickDaySavedLabel = ', saved';

/// The add sheet's title: "How was today?" for today (692:43455), "How was
/// Sat 12 Dec?" for a past day (PROPOSED, V3.21e).
String moodAddTitle(DateTime day, DateTime today) =>
    moodDay(day) == moodDay(today)
    ? 'How was today?'
    : 'How was ${formatDayMonth(day)}?';

/// A day from `yyyy-MM-dd`.
DateTime? moodDayFromKey(String key) {
  final parts = key.split('-');
  if (parts.length != 3) return null;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null || m == null || d == null) return null;
  return DateTime(y, m, d);
}

/// The first day a mood can be added for (V3.21e): the earlier of your first
/// entry and the day this home was made; today when there is neither.
DateTime moodEarliestDay({
  required Iterable<LocalMoodEntry> entries,
  required String viewerId,
  required DateTime? homeCreatedAt,
  required DateTime today,
}) {
  var earliest = moodDay(today);
  if (homeCreatedAt != null) {
    final made = moodDay(homeCreatedAt.toLocal());
    if (made.isBefore(earliest)) earliest = made;
  }
  for (final e in entries) {
    if (e.memberId != viewerId) continue;
    final d = moodDayFromKey(e.date);
    if (d != null && d.isBefore(earliest)) earliest = d;
  }
  return earliest;
}

/// The days that already carry your mood.
Set<DateTime> moodDaysWithMine(
  Iterable<LocalMoodEntry> entries,
  String viewerId,
) => {
  for (final e in entries)
    if (e.memberId == viewerId && moodHasLevel(e.level))
      ?moodDayFromKey(e.date),
};

/// Opens the shared day picker (PROPOSED 6, NO-FRAME) on [initial]: today and
/// past days only (future days are drawn disabled), your mood days marked,
/// the year in the header only outside this year. Null when closed.
Future<DateTime?> pickMoodDay(
  BuildContext context,
  WidgetRef ref, {
  required DateTime initial,
}) async {
  final today = moodDay(ref.homeNow());
  final viewerId = ref.read(v3MoodPeopleProvider).viewerId;
  final entries = ref.read(v3MoodEntriesProvider).value ?? const [];
  final home = await _home(ref);
  if (!context.mounted) return null;
  final picked = await V3IncomeDatePickerSheet.show(
    context: context,
    title: kMoodPickDayLabel,
    initialDate: initial,
    today: today,
    earliestAllowedDate: moodEarliestDay(
      entries: entries,
      viewerId: viewerId,
      homeCreatedAt: home?.createdAt,
      today: today,
    ),
    latestAllowedDate: today,
    markedDays: moodDaysWithMine(entries, viewerId),
    markedLabel: kMoodPickDaySavedLabel,
    yearOnlyOutsideToday: true,
  );
  if (picked == null) return null;
  final day = DateTime(picked.year, picked.month, picked.day);
  // Belt and braces: a future day is never handed back.
  return day.isAfter(today) ? null : day;
}

/// This home, for the day it was made; null when it cannot be read.
Future<LocalHome?> _home(WidgetRef ref) async {
  final now = ref.read(activeHomeProvider);
  if (now.hasValue) return now.value;
  // Listened while read: an unlistened provider is paused.
  final sub = ref.listenManual(activeHomeProvider, (_, _) {});
  try {
    return await ref
        .read(activeHomeProvider.future)
        .timeout(const Duration(seconds: 2));
  } catch (_) {
    return null;
  } finally {
    sub.close();
  }
}

/// Whether you have a mood on [day].
bool moodHasMine(WidgetRef ref, DateTime day) {
  final viewerId = ref.read(v3MoodPeopleProvider).viewerId;
  final key = moodDateKey(day);
  final entries = ref.read(v3MoodEntriesProvider).value ?? const [];
  return entries.any(
    (e) => e.memberId == viewerId && e.date == key && moodHasLevel(e.level),
  );
}
