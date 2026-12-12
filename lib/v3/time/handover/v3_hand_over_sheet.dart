import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../sync/db/app_database.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../asks/ask_writer.dart';
import '../sheets/time_sheet_data.dart' show routineFrequencyLabel;
import '../sheets/time_sheet_widgets.dart' show V3TimeSheetMeta;
import '../sheets/v3_plan_sheet.dart'
    show showTimeSheetToast, timeSheetNow, timeSheetPeople;
import '../time_format.dart';
import '../time_occurrences.dart';
import '../time_page_data.dart';
import '../time_page_providers.dart';

/// How long a hand-over is for.
enum HandOverScope {
  /// "Just tonight": the routine is the partner's for one date, then returns.
  tonight('tonight', 'Just tonight'),

  /// "From now on": the owner changes once the partner says yes.
  fromNowOn('fromNowOn', 'From now on');

  final String wire;
  final String label;
  const HandOverScope(this.wire, this.label);
}

/// The line under the choices.
String handOverLine(HandOverScope scope, String partner) => switch (scope) {
  HandOverScope.tonight => 'It comes back to you tomorrow.',
  HandOverScope.fromNowOn => 'It becomes $partner’s if $partner says yes.',
};

/// `Every day · 9:00 PM`.
String handOverWhenLine(RoutineInput r) =>
    '${routineFrequencyLabel(r)} · ${formatClockFull(r.startMinute)}';

/// Tonight's start and end of [e] on civil [day], as instants.
(DateTime, DateTime) handOverTonight(
  LocalRoutineEvent e,
  DateTime day,
  CoveTimeZone zone,
) {
  DateTime at(int minutes) => zone.toInstant(
    DateTime.utc(day.year, day.month, day.day).add(Duration(minutes: minutes)),
  );
  final len = e.endMinutes > e.startMinutes
      ? e.endMinutes - e.startMinutes
      : e.endMinutes + 1440 - e.startMinutes;
  return (at(e.startMinutes), at(e.startMinutes + len));
}

/// Hand it over (`V3.7j`, Figma 486:31602): "Can you take this?", the routine
/// with its owner, "Just tonight" or "From now on", and "Ask Ancy". It sends
/// a hand-over ask (V3.7h). Until the partner answers, the routine stays
/// yours and keeps reminding you.
class V3HandOverSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey = ValueKey<String>(
    'v3_hand_over_sheet',
  );
  static const ValueKey<String> lineKey = ValueKey<String>('v3_hand_over_line');
  static const ValueKey<String> askKey = ValueKey<String>('v3_hand_over_ask');
  static ValueKey<String> scopeKey(HandOverScope s) =>
      ValueKey<String>('v3_hand_over_${s.wire}');

  final String routineEventId;

  /// The civil day "Just tonight" means; today when null.
  final DateTime? day;
  final V3ToastHostState? pageToastHost;
  final HandOverScope initialScope;

  const V3HandOverSheet({
    super.key,
    required this.routineEventId,
    this.day,
    this.pageToastHost,
    this.initialScope = HandOverScope.tonight,
  });

  static Future<void> show(
    BuildContext context, {
    required String routineEventId,
    DateTime? day,
    V3ToastHostState? toastHost,
  }) {
    final host = toastHost ?? V3ToastHost.maybeOf(context);
    return V3Sheet.show<void>(
      context: context,
      barrierLabel: 'Close hand it over',
      builder: (_) => V3HandOverSheet(
        routineEventId: routineEventId,
        day: day,
        pageToastHost: host,
      ),
    );
  }

  @override
  ConsumerState<V3HandOverSheet> createState() => _V3HandOverSheetState();
}

class _V3HandOverSheetState extends ConsumerState<V3HandOverSheet> {
  late HandOverScope _scope = widget.initialScope;
  bool _busy = false;

  Future<void> _ask(
    LocalRoutineEvent e,
    V3TimePeople people,
    DateTime day,
    CoveTimeZone zone,
  ) async {
    final partnerId = people.partnerId;
    if (_busy || partnerId == null) return;
    setState(() => _busy = true);
    final writer = ref.read(v3AskWriterProvider);
    final host = widget.pageToastHost;
    final partner = people.partnerName ?? 'Your partner';
    final scope = _scope;
    final (start, end) = scope == HandOverScope.tonight
        ? handOverTonight(e, day, zone)
        : (null, null);
    Navigator.of(context).pop();
    await writer.askHandover(
      routine: e,
      fromMember: people.viewerId,
      toMember: partnerId,
      scope: scope.wire,
      start: start,
      end: end,
    );
    showTimeSheetToast(
      host,
      scope == HandOverScope.tonight
          ? 'Asked $partner to take it tonight'
          : 'Asked $partner to take it from now on',
    );
  }

  @override
  Widget build(BuildContext context) {
    final sources = ref.watch(v3TimeSourcesProvider).value;
    final people = ref.watch(v3TimePeopleProvider);
    final now = timeSheetNow(ref);
    LocalRoutineEvent? event;
    for (final e in sources?.routineEvents ?? const <LocalRoutineEvent>[]) {
      if (e.id == widget.routineEventId) event = e;
    }
    if (event == null || sources == null) return const SizedBox.shrink();
    final e = event;
    LocalRoutine? parent;
    for (final r in sources.routines) {
      if (r.id == e.routineId) parent = r;
    }
    final r = RoutineInput.fromRows(
      e,
      parent: parent,
      skips: sources.skips,
      overrides: sources.ownerOverrides,
    );
    final today = civilDate(now.zone.toWall(now.instant));
    final day = widget.day == null ? today : civilDate(widget.day!);
    final partner = people.partnerName ?? 'Your partner';
    final owner = timeOwnerOf(e.owner ?? kOwnerBoth, people);
    final when = handOverWhenLine(r);
    final caps = V3Text.widgetCaps.copyWith(color: V3Colors.graphite);

    final routineRow = Container(
      padding: const EdgeInsets.symmetric(vertical: V3Space.md),
      decoration: const BoxDecoration(
        border: Border.symmetric(
          horizontal: BorderSide(color: V3Colors.line, width: V3Size.hairline),
        ),
      ),
      child: Semantics(
        container: true,
        label: '${e.title}, $when',
        excludeSemantics: true,
        child: Row(
          children: [
            V3Icons.of(
              V3IconKey.handover,
              size: V3Size.addHeaderChevron + V3Space.xs,
              color: V3Colors.graphite,
              excludeFromSemantics: true,
            ),
            const SizedBox(width: V3Space.gridGap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    e.title,
                    style: V3Text.cardTitle.copyWith(color: V3Colors.ink),
                  ),
                  V3TimeSheetMeta(when),
                ],
              ),
            ),
            const SizedBox(width: V3Space.gridGap),
            V3AvatarStack(
              people: timeSheetPeople(ref, owner),
              size: V3AvatarSize.s32,
            ),
          ],
        ),
      ),
    );

    return V3Sheet(
      key: V3HandOverSheet.sheetKey,
      onDismiss: () => Navigator.of(context).pop(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('HAND IT OVER', style: caps),
          const SizedBox(height: V3Space.xs),
          Semantics(
            header: true,
            child: Text(
              'Can you take this?',
              style: V3Text.headline.copyWith(
                fontWeight: FontWeight.w700,
                color: V3Colors.ink,
              ),
            ),
          ),
          const SizedBox(height: V3Space.md),
          routineRow,
          const SizedBox(height: V3Space.lg),
          Text('ASK ${partner.toUpperCase()} FOR', style: caps),
          const SizedBox(height: V3Space.sm),
          Wrap(
            spacing: V3Space.sm,
            runSpacing: V3Space.sm,
            children: [
              for (final s in HandOverScope.values)
                V3Chip(
                  key: V3HandOverSheet.scopeKey(s),
                  label: s.label,
                  selected: _scope == s,
                  onSelected: (_) => setState(() => _scope = s),
                ),
            ],
          ),
          const SizedBox(height: V3Space.sm),
          Text(
            handOverLine(_scope, partner),
            key: V3HandOverSheet.lineKey,
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.lg),
          V3Button.primary(
            key: V3HandOverSheet.askKey,
            label: 'Ask $partner',
            expand: true,
            onPressed: _busy
                ? null
                : () => unawaited(_ask(e, people, day, now.zone)),
          ),
        ],
      ),
    );
  }
}
