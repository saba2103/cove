import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/utils/cove_currency_formatter.dart';

import '../../../features/calendar/calendar_controller.dart';
import '../../commitments/commitment_providers.dart';
import '../../home/home_headline.dart'
    show homeClockNowProvider, homeTimeZoneOffsetProvider;
import '../../spends/spend_maths.dart'
    show isDayToDaySpend, isSpendPaidByViewer;
import '../../spends/spend_providers.dart' show v3AllDayToDaySpendsProvider;
import '../../../sync/db/app_database.dart'
    show LocalList, LocalListItem, LocalSubscription;
import '../../../sync/providers/cove_sync_providers.dart'
    show activeHomeAllListItemsProvider;
import '../../more/todo_providers.dart' show v3TodoListsProvider;
import '../fill_the_gaps.dart' show GapTodo;
import '../time_occurrences.dart';
import '../time_page_providers.dart';
import '../../view/v3_view.dart';
import '../../view/v3_view_scope.dart'
    show V3ViewScope, v3PersonViewScopesProvider;
import 'calendar_day_data.dart';
import 'calendar_range_data.dart';

// Providers of the Calendar Day page (`V3.7d`).

/// The zone and the instant "now", as the Time page reads them.
({DateTime instant, CoveTimeZone zone}) calendarNow(Ref ref) {
  final wall = ref.watch(homeClockNowProvider);
  final offset = ref.watch(homeTimeZoneOffsetProvider);
  return (
    instant: offset == null ? wall : wall.subtract(offset),
    zone: offset == null ? CoveTimeZone.device : CoveTimeZone.fixed(offset),
  );
}

/// A value kept on this phone, per person (never synced).
abstract class _PhoneChoice<T> extends Notifier<T> {
  String get prefix;
  T get fallback;
  T decode(String? raw);
  String encode(T value);

  String _key() => '$prefix${ref.read(v3TimePeopleProvider).viewerId}';

  @override
  T build() {
    ref.watch(v3TimePeopleProvider.select((p) => p.viewerId));
    _hydrate();
    return fallback;
  }

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key());
      if (raw != null) state = decode(raw);
    } catch (_) {}
  }

  Future<void> set(T value) async {
    state = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key(), encode(value));
    } catch (_) {}
  }
}

/// The phone key the calendar used to save its Both / You / Ancy choice
/// under. `V3.15b` (Phase 15 PROPOSED 3): the value is left on disk and no
/// longer read; every tab opens on Together.
const String kV3CalendarWhoLegacyPrefsPrefix = 'v3_calendar_who_';

/// Who the calendar shows: the Time tab's view ([v3ViewProvider]). Day,
/// Week and Month read it.
final v3CalendarWhoProvider = Provider<V3CalendarWho>(
  (ref) => ref.watch(v3ViewProvider),
);

/// The Schedule chips, kept on this phone.
class V3CalendarShowNotifier extends _PhoneChoice<V3CalendarShow> {
  static const String prefsPrefix = 'v3_calendar_show_';
  @override
  String get prefix => prefsPrefix;
  @override
  V3CalendarShow get fallback => V3CalendarShow.all;
  @override
  V3CalendarShow decode(String? raw) => V3CalendarShow.decode(raw);
  @override
  String encode(V3CalendarShow value) => value.encode();
}

final v3CalendarShowProvider =
    NotifierProvider<V3CalendarShowNotifier, V3CalendarShow>(
      V3CalendarShowNotifier.new,
    );

/// Day-to-day spends by civil day and who paid.
final v3CalendarSpendsProvider = Provider<List<V3CalendarSpend>>((ref) {
  final spends = ref.watch(v3AllDayToDaySpendsProvider);
  final viewer = ref.watch(v3TimePeopleProvider).viewerId;
  final zone = calendarNow(ref).zone;
  return [
    for (final e in spends)
      if (isDayToDaySpend(e))
        V3CalendarSpend(
          day: civilDate(zone.toWall(e.expenseDate)),
          amount: e.amount,
          byViewer: isSpendPaidByViewer(e, currentUserId: viewer),
        ),
  ];
});

/// Unpaid bills, subscriptions and EMIs and the day each falls due.
final v3CalendarBillsProvider = Provider<List<V3CalendarBill>>((ref) {
  final due = ref.watch(v3CommitmentsDueProvider);
  final items = [
    ...due.missedItems,
    ...due.dueTodayItems,
    ...due.dueTomorrowItems,
    ...due.dueUpcomingItems,
  ];
  // Each person's part, by the share rule (`V3.15j`).
  final scopes = ref.watch(v3PersonViewScopesProvider);
  final seen = <String>{};
  double? part(V3ViewScope? scope, LocalSubscription sub, double amount) {
    if (scope == null) return null;
    final share = scope.commitment(sub, amount);
    return share.shows ? share.amount : 0;
  }

  return [
    for (final i in items)
      if (seen.add('${i.subscription.id}|${i.dueOn}'))
        V3CalendarBill(
          id: i.subscription.id,
          name: i.subscription.name,
          dueDay: civilDate(i.dueDate),
          amount: i.amount,
          viewerAmount: part(scopes?.viewer, i.subscription, i.amount),
          partnerAmount: part(scopes?.partner, i.subscription, i.amount),
        ),
  ];
});

/// To-dos in the shown lists, for Fill the gaps (`V3.8d`). The maths keeps
/// only open ones with an estimate.
final v3CalendarGapTodosProvider = Provider<List<GapTodo>>((ref) {
  final lists = ref.watch(v3TodoListsProvider).value ?? const <LocalList>[];
  final items =
      ref.watch(activeHomeAllListItemsProvider).value ??
      const <LocalListItem>[];
  final shown = {for (final l in lists) l.id};
  return [
    for (final i in items)
      if (shown.contains(i.listId))
        GapTodo(
          id: i.id,
          title: i.title,
          estimateMinutes: i.estimateMinutes,
          isDone: i.isCompleted,
        ),
  ];
});

/// Everything the Day, Week and Month pages read.
final v3CalendarInputsProvider = Provider<AsyncValue<V3CalendarInputs>>((ref) {
  final sources = ref.watch(v3TimeSourcesProvider);
  final people = ref.watch(v3TimePeopleProvider);
  final bills = ref.watch(v3CalendarBillsProvider);
  final spends = ref.watch(v3CalendarSpendsProvider);
  final todos = ref.watch(v3CalendarGapTodosProvider);
  return sources.whenData(
    (s) => V3CalendarInputs(
      sources: s,
      people: people,
      bills: bills,
      spends: spends,
      todos: todos,
    ),
  );
});

/// Today as a civil date.
final v3CalendarTodayProvider = Provider<DateTime>((ref) {
  final n = calendarNow(ref);
  return civilDate(n.zone.toWall(n.instant));
});

/// The Day page for one civil day.
final v3CalendarDayDataProvider =
    Provider.family<AsyncValue<V3CalendarDayData>, DateTime>((ref, day) {
      final inputs = ref.watch(v3CalendarInputsProvider);
      final who = ref.watch(v3CalendarWhoProvider);
      final show = ref.watch(v3CalendarShowProvider);
      final n = calendarNow(ref);
      return inputs.whenData(
        (i) => computeCalendarDay(
          inputs: i,
          day: day,
          now: n.instant,
          who: who,
          show: show,
          zone: n.zone,
        ),
      );
    });

/// The week strip from a Monday.
final v3CalendarWeekProvider = Provider.family<List<V3WeekStripDay>?, DateTime>(
  (ref, monday) {
    final inputs = ref.watch(v3CalendarInputsProvider).value;
    if (inputs == null) return null;
    final who = ref.watch(v3CalendarWhoProvider);
    final n = calendarNow(ref);
    return computeWeekStrip(
      inputs: inputs,
      monday: monday,
      today: ref.watch(v3CalendarTodayProvider),
      who: who,
      zone: n.zone,
    );
  },
);

/// Rupees as the calendar rows write them (`₹8,874`).
String calendarAmount(double amount) => formatCoveAmount(amount, symbol: '₹');

/// The Week page for the week holding [day] (`V3.7e`). Computed once per
/// change of inputs, who or now; never while drawing.
final v3CalendarWeekDataProvider =
    Provider.family<AsyncValue<V3CalendarWeekData>, DateTime>((ref, day) {
      final inputs = ref.watch(v3CalendarInputsProvider);
      final who = ref.watch(v3CalendarWhoProvider);
      final n = calendarNow(ref);
      return inputs.whenData(
        (i) => computeCalendarWeek(
          inputs: i,
          day: weekStartOf(civilDate(day)),
          now: n.instant,
          who: who,
          amount: calendarAmount,
          zone: n.zone,
        ),
      );
    });

/// The Month grid for the month holding [day] (`V3.7e`).
final v3CalendarMonthDataProvider =
    Provider.family<AsyncValue<V3CalendarMonthData>, DateTime>((ref, day) {
      final inputs = ref.watch(v3CalendarInputsProvider);
      final who = ref.watch(v3CalendarWhoProvider);
      final today = ref.watch(v3CalendarTodayProvider);
      final n = calendarNow(ref);
      return inputs.whenData(
        (i) => computeCalendarMonth(
          inputs: i,
          year: day.year,
          month: day.month,
          today: today,
          who: who,
          zone: n.zone,
        ),
      );
    });

/// One day as a row (the selected day under the month grid).
final v3CalendarAgendaDayProvider =
    Provider.family<AsyncValue<V3AgendaDay>, DateTime>((ref, day) {
      final inputs = ref.watch(v3CalendarInputsProvider);
      final who = ref.watch(v3CalendarWhoProvider);
      final n = calendarNow(ref);
      return inputs.whenData(
        (i) => computeAgendaDays(
          inputs: i,
          from: civilDate(day),
          days: 1,
          now: n.instant,
          who: who,
          amount: calendarAmount,
          zone: n.zone,
        ).single,
      );
    });

/// Puts a Fill the gaps job into a free window as a plan, and takes it back.
abstract class V3GapPlanWriter {
  Future<String> add({
    required String title,
    required DateTime start,
    required DateTime end,
    required String owner,
  });

  Future<void> remove(String id);
}

class _CalendarGapPlanWriter implements V3GapPlanWriter {
  final CalendarController controller;
  _CalendarGapPlanWriter(this.controller);

  @override
  Future<String> add({
    required String title,
    required DateTime start,
    required DateTime end,
    required String owner,
  }) => controller.createEvent(
    title: title,
    startTime: start,
    endTime: end,
    owner: owner,
  );

  @override
  Future<void> remove(String id) => controller.deleteEvent(id);
}

final v3GapPlanWriterProvider = Provider<V3GapPlanWriter>(
  (ref) => _CalendarGapPlanWriter(ref.watch(calendarControllerProvider)),
);
