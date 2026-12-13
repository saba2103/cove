import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The on/off switches on Notifications (Routines, Documents) and Reminders
/// (Bills, Plans) that have no column in the notification preferences table
/// (`V3.20f`, Figma `692:47252`, `692:47195`). Kept on this phone only.
/// [allows] is read once, where every local reminder is scheduled.
@immutable
class ReminderSwitches {
  static const String routinesKey = 'cove_v3_notif_routines';
  static const String documentsKey = 'cove_v3_notif_documents';
  static const String billsKey = 'cove_v3_reminder_bills';
  static const String plansKey = 'cove_v3_reminder_plans';

  /// The local reminder each switch holds back.
  static const String routineEvent = 'routine_reminder';
  static const String paperEvent = 'paper_reminder';
  static const String billAdvanceEvent = 'commitment_advance_reminder';
  static const String planEvent = 'plan_reminder';

  /// The partner's birthday a week before (V3.21i): the Plans switch.
  static const String birthdayEvent = 'birthday_reminder';

  /// The one reminder quiet hours let through: a bill due that day.
  static const String billDueTodayEvent = 'commitment_due_today_reminder';

  final bool routines;
  final bool documents;
  final bool bills;
  final bool plans;

  const ReminderSwitches({
    this.routines = true,
    this.documents = true,
    this.bills = true,
    this.plans = true,
  });

  /// False when a switch that is off holds back [eventType].
  bool allows(String eventType) => switch (eventType) {
    routineEvent => routines,
    paperEvent => documents,
    billAdvanceEvent => bills,
    planEvent => plans,
    birthdayEvent => plans,
    _ => true,
  };

  ReminderSwitches copyWith({
    bool? routines,
    bool? documents,
    bool? bills,
    bool? plans,
  }) => ReminderSwitches(
    routines: routines ?? this.routines,
    documents: documents ?? this.documents,
    bills: bills ?? this.bills,
    plans: plans ?? this.plans,
  );

  static Future<ReminderSwitches> load([SharedPreferences? prefs]) async {
    try {
      final p = prefs ?? await SharedPreferences.getInstance();
      return ReminderSwitches(
        routines: p.getBool(routinesKey) ?? true,
        documents: p.getBool(documentsKey) ?? true,
        bills: p.getBool(billsKey) ?? true,
        plans: p.getBool(plansKey) ?? true,
      );
    } catch (_) {
      return const ReminderSwitches();
    }
  }

  Future<void> save([SharedPreferences? prefs]) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    await p.setBool(routinesKey, routines);
    await p.setBool(documentsKey, documents);
    await p.setBool(billsKey, bills);
    await p.setBool(plansKey, plans);
  }

  @override
  bool operator ==(Object other) =>
      other is ReminderSwitches &&
      other.routines == routines &&
      other.documents == documents &&
      other.bills == bills &&
      other.plans == plans;

  @override
  int get hashCode => Object.hash(routines, documents, bills, plans);
}

/// An ask from the partner, or the answer to one (`time_ask_*`): it comes
/// through whatever the area switches and quiet hours say (Figma `692:47252`,
/// "Asks from Ancy always come through.").
bool isAlwaysThroughEventType(String eventType) =>
    eventType.startsWith('time_ask_') ||
    // V3.20i: an ask to delete everything is never held back.
    eventType == 'home_delete_asked';

class ReminderSwitchesNotifier extends Notifier<ReminderSwitches> {
  @override
  ReminderSwitches build() {
    Future<void>.microtask(() async {
      final loaded = await ReminderSwitches.load();
      if (loaded != state) state = loaded;
    });
    return const ReminderSwitches();
  }

  Future<void> set(ReminderSwitches next) async {
    state = next;
    await next.save();
  }
}

final reminderSwitchesProvider =
    NotifierProvider<ReminderSwitchesNotifier, ReminderSwitches>(
      ReminderSwitchesNotifier.new,
    );
