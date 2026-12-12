import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shape/cove_shape.dart';
import '../../add/v3_inline_mono_text.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../calendar/calendar_day_data.dart' show CalendarParsed;
import '../sheets/v3_plan_sheet.dart' show showTimeSheetToast;
import '../time_page_providers.dart';
import 'ask_data.dart';
import 'ask_providers.dart';
import 'ask_writer.dart';

/// The clash card on the Day page (486:31062): "CLASH AT 8 PM", what clashes,
/// then "Ask Ancy" and "Keep both". With two of your own plans it says "You
/// have two plans at 8 PM." with "Move one" and "Keep both".
class V3ClashCard extends StatelessWidget {
  static const ValueKey<String> cardKey = ValueKey<String>('v3_clash_card');
  static const ValueKey<String> askKey = ValueKey<String>('v3_clash_ask');
  static const ValueKey<String> moveKey = ValueKey<String>('v3_clash_move');
  static const ValueKey<String> keepKey = ValueKey<String>('v3_clash_keep');

  final V3ClashCardData data;
  final String partnerName;
  final VoidCallback? onAsk;
  final VoidCallback? onMoveOne;
  final VoidCallback? onKeepBoth;

  const V3ClashCard({
    super.key = cardKey,
    required this.data,
    required this.partnerName,
    this.onAsk,
    this.onMoveOne,
    this.onKeepBoth,
  });

  @override
  Widget build(BuildContext context) {
    final body = data.body(partnerName);
    final own = data.kind == V3ClashKind.own;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Container(
        width: double.infinity,
        decoration: CoveShape.decoration(
          V3Radius.card,
          color: V3Colors.paper,
          smoothing: V3Radius.smoothing,
        ),
        padding: const EdgeInsets.all(V3Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              label: [
                'Clash at ${data.label.substring('CLASH AT '.length)}',
                data.title(partnerName),
                ?body,
              ].join(', '),
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  V3InlineMonoText(
                    text: data.label,
                    proseStyle: V3Text.widgetCaps.copyWith(
                      color: V3Colors.burnt,
                    ),
                    monoStyle: V3Text.monoCaps.copyWith(
                      fontWeight: FontWeight.w400,
                      color: V3Colors.burnt,
                    ),
                  ),
                  const SizedBox(height: V3Space.navPadding),
                  V3InlineMonoText(
                    text: data.title(partnerName),
                    proseStyle: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                  ),
                  if (body != null) ...[
                    const SizedBox(height: V3Space.navPadding),
                    Text(
                      body,
                      style: V3Text.secondary.copyWith(
                        color: V3Colors.graphite,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: V3Space.navPadding + V3Space.sm),
            Wrap(
              spacing: V3Space.sm,
              runSpacing: V3Space.sm,
              children: [
                // NO-FRAME: your own clash ("You have two plans at 8 PM.",
                // Move one); built from the clash card (486:31062).
                if (own)
                  V3Button.ink(
                    key: V3ClashCard.moveKey,
                    label: 'Move one',
                    onPressed: onMoveOne,
                  )
                else if (data.asked == null)
                  V3Button.ink(
                    key: V3ClashCard.askKey,
                    label: 'Ask $partnerName',
                    onPressed: onAsk,
                  ),
                V3Button.secondary(
                  key: V3ClashCard.keepKey,
                  label: 'Keep both',
                  size: V3ButtonSize.small,
                  outlined: true,
                  onPressed: onKeepBoth,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The clash card of [day] with its actions, or nothing.
class V3ClashSlot extends ConsumerWidget {
  final DateTime day;
  final EdgeInsets padding;

  /// "Move one": opens the later plan's sheet.
  final ValueChanged<String>? onMoveOne;
  final V3ToastHostState? Function(BuildContext context)? toastHost;

  const V3ClashSlot({
    super.key,
    required this.day,
    this.padding = EdgeInsets.zero,
    this.onMoveOne,
    this.toastHost,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(v3ClashCardProvider(day));
    if (data == null) return const SizedBox.shrink();
    final people = ref.watch(v3TimePeopleProvider);
    final partner = people.partnerName ?? 'Your partner';
    V3ToastHostState? host() =>
        toastHost?.call(context) ?? V3ToastHost.maybeOf(context);

    VoidCallback? onAsk;
    final theirs = data.theirs;
    final sources = ref.watch(v3TimeSourcesProvider).value;
    if (data.kind == V3ClashKind.partner &&
        theirs != null &&
        sources != null &&
        people.partnerId != null) {
      final clock = ref.watch(v3AskClockProvider);
      final move = nearestMoveFor(
        plan: theirs,
        owner: people.partnerId!,
        parsed: CalendarParsed(sources),
        people: people,
        now: clock.instant,
        zone: clock.zone,
      );
      if (move != null) {
        onAsk = () {
          final h = host();
          unawaited(
            ref
                .read(v3AskWriterProvider)
                .askToMove(
                  planId: theirs.sourceId,
                  title: theirs.title,
                  fromMember: people.viewerId,
                  toMember: people.partnerId!,
                  start: move.start,
                  end: move.end,
                )
                .then(
                  (_) => showTimeSheetToast(
                    h,
                    'Asked $partner to move ${theirs.title}',
                  ),
                )
                .catchError((_) {}),
          );
        };
      }
    }

    return Padding(
      padding: padding,
      child: V3ClashCard(
        data: data,
        partnerName: partner,
        onAsk: onAsk,
        onMoveOne: onMoveOne == null
            ? null
            : () => onMoveOne!(data.second.sourceId),
        onKeepBoth: () {
          unawaited(ref.read(v3KeepBothProvider.notifier).keep(data.keepKey));
          showTimeSheetToast(host(), 'Both stay. Cove won’t flag this again');
        },
      ),
    );
  }
}
