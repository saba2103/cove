import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../sync/db/app_database.dart';
import '../../../sync/providers/active_home_provider.dart';
import '../../../sync/providers/cove_sync_providers.dart';
import '../sheets/time_sheet_writer.dart' show planPayload, routinePayload;
import '../time_data.dart';
import '../time_occurrences.dart'
    show kOwnerBoth, isoDate, civilDate, CoveTimeZone;
import '../time_page_providers.dart' show V3TimeEmitFn;
import 'ask_data.dart';

/// Payload key carrying the plan's or routine's name, so the notification can
/// say it without a lookup. Older builds ignore it.
const String kAskSubjectTitleKey = 'subject_title';

/// The writes of asking (`V3.7h`): create, answer and close, through the
/// outbox. Nothing here touches the other person's plan until they say yes:
/// the only write to a plan or routine is in [accept], which runs on the
/// phone of the person asked.
class V3AskWriter {
  final V3TimeEmitFn emit;
  final String Function() homeId;
  final DateTime Function() now;

  V3AskWriter({
    required this.emit,
    required this.homeId,
    DateTime Function()? now,
  }) : now = now ?? (() => clock.now());

  /// Distinct, ordered timestamps so a create and an answer in the same
  /// second still sort.
  int _seq = 0;
  String _id() =>
      'ask-${now().microsecondsSinceEpoch.toRadixString(36)}-${(_seq++).toRadixString(36)}';

  Future<String> _create({
    required String kind,
    required String subjectId,
    required String subjectTitle,
    required String fromMember,
    required String toMember,
    String? scope,
    DateTime? start,
    DateTime? end,
  }) async {
    final id = _id();
    await emit(
      eventType: TimeEventTypes.askCreated,
      payload: {
        ...TimePayloadCodec.encodeAsk(
          LocalTimeAsk(
            id: id,
            homeId: homeId(),
            kind: kind,
            subjectId: subjectId,
            fromMember: fromMember,
            toMember: toMember,
            scope: scope,
            proposedStart: start,
            proposedEnd: end,
            status: kAskWaiting,
            createdAt: now().toUtc(),
          ),
        ),
        kAskSubjectTitleKey: subjectTitle,
      },
      targetHomeId: homeId(),
    );
    return id;
  }

  /// Asks [toMember] to join [plan], a plan already saved as the asker's own
  /// (Add plan's "Ask Ancy"). It is not on their calendar until they say yes.
  Future<String> askToJoin({
    required LocalCalendarEvent plan,
    required String toMember,
  }) => _create(
    kind: 'plan',
    subjectId: plan.id,
    subjectTitle: plan.title,
    fromMember: plan.owner ?? '',
    toMember: toMember,
    start: plan.startTime,
    end: plan.endTime,
  );

  /// Asks [toMember] to move their own plan [planId] to `[start, end)` (the
  /// clash card's and the clash step's "Ask Ancy").
  Future<String> askToMove({
    required String planId,
    required String title,
    required String fromMember,
    required String toMember,
    required DateTime start,
    required DateTime end,
  }) => _create(
    kind: 'plan',
    subjectId: planId,
    subjectTitle: title,
    fromMember: fromMember,
    toMember: toMember,
    start: start,
    end: end,
  );

  /// Asks [toMember] to take a routine, "Just tonight" (`tonight`, with the
  /// night's time) or "From now on" (`fromNowOn`). V3.7j's sheet calls this.
  Future<String> askHandover({
    required LocalRoutineEvent routine,
    required String fromMember,
    required String toMember,
    required String scope,
    DateTime? start,
    DateTime? end,
  }) => _create(
    kind: 'handover',
    subjectId: routine.id,
    subjectTitle: routine.title,
    fromMember: fromMember,
    toMember: toMember,
    scope: scope,
    start: start,
    end: end,
  );

  Future<void> _answer(LocalTimeAsk ask, String status, String title) => emit(
    eventType: TimeEventTypes.askAnswered,
    payload: {
      ...TimePayloadCodec.encodeAsk(
        ask.copyWith(status: status, answeredAt: Value(now().toUtc())),
      ),
      kAskSubjectTitleKey: title,
    },
    targetHomeId: homeId(),
  );

  /// "I'm in": does what was asked, then closes the ask as accepted.
  ///
  /// - join: the plan becomes a plan for both.
  /// - move: the plan moves to the proposed time.
  /// - handover tonight: the routine is [Ask.toMember]'s for that date.
  /// - handover from now on: the routine's owner changes.
  Future<void> accept(
    LocalTimeAsk ask, {
    LocalCalendarEvent? plan,
    LocalRoutineEvent? routine,
    CoveTimeZone zone = CoveTimeZone.device,
  }) async {
    if (ask.status != kAskWaiting) return;
    final home = homeId();
    var title = plan?.title ?? routine?.title ?? '';
    if (ask.kind == 'handover') {
      final r = routine;
      if (r == null) return;
      if (ask.scope == 'fromNowOn') {
        await emit(
          eventType: 'routine_event_updated',
          payload: routinePayload(r.copyWith(owner: Value(ask.toMember))),
          targetHomeId: home,
        );
      } else {
        final at = ask.proposedStart ?? now();
        await emit(
          eventType: TimeEventTypes.routineOwnerOverrideSet,
          payload: TimePayloadCodec.encodeOwnerOverride(
            LocalRoutineOwnerOverride(
              homeId: home,
              routineEventId: r.id,
              date: isoDate(civilDate(zone.toWall(at))),
              memberId: ask.toMember,
              setAt: now().toUtc(),
            ),
          ),
          targetHomeId: home,
        );
      }
    } else {
      final p = plan;
      if (p == null) return;
      title = p.title;
      final LocalCalendarEvent next;
      if (p.owner == ask.toMember &&
          ask.proposedStart != null &&
          ask.proposedEnd != null) {
        next = p.copyWith(
          startTime: ask.proposedStart,
          endTime: ask.proposedEnd,
        );
      } else {
        next = p.copyWith(owner: const Value(kOwnerBoth));
      }
      await emit(
        eventType: 'calendar_event_updated',
        payload: planPayload(next),
        targetHomeId: home,
      );
    }
    await _answer(ask, kAskAccepted, title);
  }

  /// "Not this time": closes the ask and tells the asker, with no reason.
  Future<void> decline(LocalTimeAsk ask, {required String title}) async {
    if (ask.status != kAskWaiting) return;
    await _answer(ask, kAskDeclined, title);
  }

  // NO-FRAME: Remind Ancy's notification repeats the ask's own words.
  /// Remind Ancy (PROPOSED 5): sends the waiting [ask] again, unchanged, so
  /// the person asked gets the ask's own notification once more ("Saba asked
  /// you: …"). The row is the same; an answered ask never reopens.
  Future<void> remind(LocalTimeAsk ask, {required String title}) async {
    if (ask.status != kAskWaiting) return;
    await emit(
      eventType: TimeEventTypes.askCreated,
      payload: {
        ...TimePayloadCodec.encodeAsk(ask),
        kAskSubjectTitleKey: title,
      },
      targetHomeId: homeId(),
    );
  }

  /// Closes waiting asks whose time has passed. No notification.
  Future<void> closeStale(List<LocalTimeAsk> asks) async {
    final at = now();
    for (final a in staleAsks(asks, at)) {
      await emit(
        eventType: TimeEventTypes.askClosed,
        payload: TimePayloadCodec.encodeAsk(
          a.copyWith(status: kAskClosed, answeredAt: Value(at.toUtc())),
        ),
        targetHomeId: homeId(),
      );
    }
  }
}

final v3AskWriterProvider = Provider<V3AskWriter>((ref) {
  return V3AskWriter(
    homeId: () {
      final h = ref.read(activeHomeIdProvider)?.trim();
      if (h == null || h.isEmpty) throw StateError('No active home selected.');
      return h;
    },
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
