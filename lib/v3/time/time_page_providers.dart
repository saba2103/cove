import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth_controller.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/db/local_state_store_impl.dart';
import '../../sync/local_state_store.dart';
import '../../sync/pending_delete_service.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../more/profile/birthday.dart' show partnerBirthdayProvider;
import '../home/home_headline.dart'
    show homeClockNowProvider, homeTimeZoneOffsetProvider;
import 'time_data.dart';
import 'time_occurrences.dart';
import 'time_page_data.dart';
import '../view/partner_words.dart';

// Providers and the one write of the Time front page (`V3.7c`).

Stream<List<T>> _watchHome<T>(
  Ref ref,
  Stream<List<T>> Function(AppDatabase db, String homeId) watch,
) {
  final homeId = ref.watch(activeHomeIdProvider);
  if (homeId == null || homeId.isEmpty) return Stream.value(<T>[]);
  return watch(ref.watch(appDatabaseProvider), homeId);
}

final v3TimeRoutinesProvider = StreamProvider<List<LocalRoutine>>(
  (ref) => _watchHome(ref, (db, h) => db.watchRoutines(h)),
);

/// Routine jobs, without one whose Delete is waiting on its Undo (V3.14f).
final v3TimeRoutineEventsProvider = StreamProvider<List<LocalRoutineEvent>>(
  (ref) => watchWithoutPendingDeletes<LocalRoutineEvent>(
    ref: ref,
    kind: PendingDeleteKind.routineEvent,
    source: _watchHome(ref, (db, h) => db.watchAllRoutineEvents(h)),
    idOf: (e) => e.id,
  ),
);

final v3TimeRoutineTicksProvider = StreamProvider<List<LocalRoutineTick>>(
  (ref) => _watchHome(
    ref,
    (db, h) => (db.select(
      db.localRoutineTicks,
    )..where((t) => t.homeId.equals(h))).watch(),
  ),
);

final v3TimeRoutineSkipsProvider = StreamProvider<List<LocalRoutineSkip>>(
  (ref) => _watchHome(
    ref,
    (db, h) => (db.select(
      db.localRoutineSkips,
    )..where((t) => t.homeId.equals(h))).watch(),
  ),
);

final v3TimeOwnerOverridesProvider =
    StreamProvider<List<LocalRoutineOwnerOverride>>(
      (ref) => _watchHome(
        ref,
        (db, h) => (db.select(
          db.localRoutineOwnerOverrides,
        )..where((t) => t.homeId.equals(h))).watch(),
      ),
    );

final v3TimeRestDaysProvider = StreamProvider<List<LocalHabitRestDay>>(
  (ref) => _watchHome(
    ref,
    (db, h) => (db.select(
      db.localHabitRestDays,
    )..where((t) => t.homeId.equals(h))).watch(),
  ),
);

/// Every row the page reads, loading until all have arrived, an error if any
/// stream fails. Tests override this with a fixture.
final v3TimeSourcesProvider = Provider<AsyncValue<V3TimeSources>>((ref) {
  final parts = <AsyncValue<List<Object?>>>[
    ref.watch(activeHomeCalendarEventsProvider),
    ref.watch(v3TimeRoutinesProvider),
    ref.watch(v3TimeRoutineEventsProvider),
    ref.watch(v3TimeRoutineTicksProvider),
    ref.watch(v3TimeRoutineSkipsProvider),
    ref.watch(v3TimeOwnerOverridesProvider),
    ref.watch(activeHomeHabitsProvider),
    ref.watch(activeHomeAllHabitCheckinsProvider),
    ref.watch(v3TimeRestDaysProvider),
  ];
  // With a partner, plans that cannot be read do not stop the page: the
  // Calendar says "Couldn't load <partner>'s plans" over what was last read
  // (`V3.17i`, see [v3PartnerPlansFailedProvider]).
  final plansFailed =
      parts[0].hasError && ref.watch(activeHomeHasPartnerProvider);
  for (var i = 0; i < parts.length; i++) {
    final p = parts[i];
    if (i == 0 && plansFailed) continue;
    if (p.hasError) return AsyncValue.error(p.error!, p.stackTrace!);
  }
  if (!plansFailed && !parts[0].hasValue) return const AsyncValue.loading();
  if (parts.skip(1).any((p) => !p.hasValue)) return const AsyncValue.loading();
  List<T> v<T>(int i) => (parts[i].value ?? const <Object?>[]).cast<T>();
  final birthday = ref.watch(v3PartnerBirthdayPlanProvider);
  return AsyncValue.data(
    V3TimeSources(
      plans: [...v<LocalCalendarEvent>(0), ?birthday],
      routines: v<LocalRoutine>(1),
      routineEvents: v<LocalRoutineEvent>(2),
      ticks: v<LocalRoutineTick>(3),
      skips: v<LocalRoutineSkip>(4),
      ownerOverrides: v<LocalRoutineOwnerOverride>(5),
      habits: v<LocalHabit>(6),
      checkins: v<LocalHabitCheckin>(7),
      restDays: v<LocalHabitRestDay>(8),
    ),
  );
});

/// The id of the partner's birthday on this phone (V3.21i). Not a row:
/// nothing writes it, it is never sent.
const String kPartnerBirthdayPlanId = 'partner_birthday';

/// The partner's birthday (V3.21i) as a big day, all day, every year: the
/// Calendar's gift row and Home's Big days read it like a typed birthday.
/// Null with no partner, no name, or no birthday shared.
final v3PartnerBirthdayPlanProvider = Provider<LocalCalendarEvent?>((ref) {
  final day = ref.watch(partnerBirthdayProvider);
  final people = ref.watch(v3TimePeopleProvider);
  final name = people.partnerName;
  if (day == null || name == null) return null;
  return partnerBirthdayPlan(
    homeId: ref.watch(activeHomeIdProvider) ?? '',
    partnerId: people.partnerId ?? '',
    name: name,
    birthday: day,
  );
});

/// "Ancy's birthday" on [birthday]'s day and month, from the leap year so
/// 29 Feb stays (28 Feb in other years, as any yearly big day).
LocalCalendarEvent partnerBirthdayPlan({
  required String homeId,
  required String partnerId,
  required String name,
  required DateTime birthday,
}) {
  final start = DateTime(2000, birthday.month, birthday.day);
  return LocalCalendarEvent(
    id: kPartnerBirthdayPlanId,
    homeId: homeId,
    title: "$name's birthday",
    startTime: start,
    endTime: DateTime(2000, birthday.month, birthday.day, 23, 59),
    isAllDay: true,
    createdAt: start,
    createdBy: partnerId,
    recurrence: 'yearly',
    owner: 'both',
    isBigDay: true,
  );
}

/// The partner's plans could not be read (`V3.17i`, 692:42748): the
/// calendar's plans failed to load with a partner in the home.
final v3PartnerPlansFailedProvider = Provider<bool>(
  (ref) =>
      ref.watch(activeHomeHasPartnerProvider) &&
      ref.watch(activeHomeCalendarEventsProvider).hasError,
);

/// Pull down to try again: re-reads the plans; done when the read answers.
final v3PartnerPlansRetryProvider = Provider<Future<void> Function()>(
  (ref) => () async {
    try {
      await ref
          .refresh(activeHomeCalendarEventsProvider.future)
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // Still failing: the line stays.
    }
  },
);

/// You and your partner, for the owner words and the tick.
final v3TimePeopleProvider = Provider<V3TimePeople>((ref) {
  final me = ref.watch(authProvider).value?.id ?? 'local_user';
  final hasPartner = ref.watch(activeHomeHasPartnerProvider);
  final partner = ref.watch(partnerProfileProvider);
  final name = partnerNameOf(partner.displayName);
  return V3TimePeople(
    viewerId: me,
    partnerId: hasPartner ? partner.userId : null,
    partnerName: hasPartner && name.isNotEmpty ? name : null,
  );
});

/// A couple with no plans, routines or habits yet: the Time tab's day one
/// (`V3.17a`).
final v3TimeIsDayOneProvider = Provider<bool>(
  (ref) => ref.watch(v3TimePageDataProvider).value?.isDayOne ?? false,
);

/// Today's time at a glance, from the sources (Home's Time widgets read it).
final v3TimePageDataProvider = Provider<AsyncValue<V3TimePageData>>((ref) {
  final sources = ref.watch(v3TimeSourcesProvider);
  final people = ref.watch(v3TimePeopleProvider);
  final wall = ref.watch(homeClockNowProvider);
  final offset = ref.watch(homeTimeZoneOffsetProvider);
  final instant = offset == null ? wall : wall.subtract(offset);
  final zone = offset == null
      ? CoveTimeZone.device
      : CoveTimeZone.fixed(offset);
  return sources.whenData(
    (s) =>
        computeTimePage(sources: s, people: people, now: instant, zone: zone),
  );
});

typedef V3TimeEmitFn =
    Future<void> Function({
      required String eventType,
      required Map<String, dynamic> payload,
      String? targetHomeId,
    });

/// Writes "Done for today" on a routine (`LocalRoutineTicks`).
///
/// The tick is always attributed to the person who tapped: ticking Ancy's or
/// an unowned job records that you did it.
class V3RoutineTickWriter {
  final AppDatabase db;
  final LocalStateStore localStateStore;
  final String? Function() resolveHomeId;
  final V3TimeEmitFn? emit;

  /// Last time written per tick key, so a tick, its Undo and a tick again in
  /// the same second still land in order (the projection compares seconds).
  final Map<String, DateTime> _last = <String, DateTime>{};

  V3RoutineTickWriter({
    required this.db,
    LocalStateStore? localStateStore,
    required this.resolveHomeId,
    this.emit,
  }) : localStateStore = localStateStore ?? LocalStateStoreImpl(db);

  String _home() {
    final h = resolveHomeId()?.trim();
    if (h == null || h.isEmpty) {
      throw StateError('No active home selected for a routine tick.');
    }
    return h;
  }

  Future<void> _send(
    String homeId,
    String eventType,
    Map<String, dynamic> payload,
    DateTime at,
    String actorId,
  ) async {
    if (emit != null) {
      await emit!(eventType: eventType, payload: payload, targetHomeId: homeId);
    }
    // Apply locally too; applying a tick twice is harmless.
    await localStateStore.applyEvent(
      homeId: homeId,
      eventType: eventType,
      payload: payload,
      timestamp: at,
      authorId: actorId,
    );
  }

  DateTime _after(String key, DateTime? at) {
    var when = (at ?? clock.now()).toUtc();
    final last = _last[key];
    if (last != null && !when.isAfter(last.add(const Duration(seconds: 1)))) {
      when = last.add(const Duration(seconds: 1));
    }
    _last[key] = when;
    return when;
  }

  /// Ticks [routineEventId] done on [date] (`yyyy-MM-dd`) by [memberId].
  Future<void> tick({
    required String routineEventId,
    required String date,
    required String memberId,
    DateTime? at,
  }) {
    final homeId = _home();
    final when = _after('$routineEventId|$date|$memberId', at);
    return _send(
      homeId,
      TimeEventTypes.routineTickSet,
      TimePayloadCodec.encodeTick(
        LocalRoutineTick(
          homeId: homeId,
          routineEventId: routineEventId,
          date: date,
          memberId: memberId,
          doneAt: when,
        ),
      ),
      when,
      memberId,
    );
  }

  /// Clears the tick (Undo).
  Future<void> untick({
    required String routineEventId,
    required String date,
    required String memberId,
    DateTime? at,
  }) {
    final homeId = _home();
    final when = _after('$routineEventId|$date|$memberId', at);
    return _send(
      homeId,
      TimeEventTypes.routineTickCleared,
      <String, dynamic>{
        'routine_event_id': routineEventId,
        'date': date,
        'member_id': memberId,
      },
      when,
      memberId,
    );
  }
}

final v3RoutineTickWriterProvider = Provider<V3RoutineTickWriter>((ref) {
  return V3RoutineTickWriter(
    db: ref.watch(appDatabaseProvider),
    localStateStore: ref.watch(localStateStoreProvider),
    resolveHomeId: () => ref.read(activeHomeIdProvider),
    emit:
        ({
          required String eventType,
          required Map<String, dynamic> payload,
          String? targetHomeId,
        }) => ref.read(coveEmitActionProvider)(
          eventType: eventType,
          payload: payload,
          targetHomeId: targetHomeId,
        ),
  );
});
