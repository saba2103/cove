import 'package:flutter/widgets.dart';

import '../calendar/v3_calendar_day_page.dart';
import '../time_occurrences.dart';

/// Ask notifications (`V3.7h`): "Ancy asked you: …", "Ancy said yes to …",
/// "Ancy can't this time". A tap opens the Day page on the ask's day, where
/// the waiting card shows on top.
bool isTimeAskEventType(String? eventType) =>
    eventType != null && eventType.startsWith('time_ask_');

/// The civil day an ask notification opens: the proposed start in the home's
/// zone, else null (today).
DateTime? timeAskNotificationDay(
  Map<String, dynamic>? payload,
  CoveTimeZone zone,
) {
  final raw = payload?['proposed_start'];
  final start = raw is String ? DateTime.tryParse(raw) : null;
  return start == null ? null : civilDate(zone.toWall(start));
}

/// Opens the Day page on [day].
Future<void> openTimeAskNotification(BuildContext context, DateTime? day) =>
    V3CalendarDayPage.push(context, day: day);
