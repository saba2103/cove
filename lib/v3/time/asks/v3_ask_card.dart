import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shape/cove_shape.dart';
import '../../../sync/db/app_database.dart';
import '../../add/v3_inline_mono_text.dart';
import '../../home/v3_home_data.dart' show v3HomeHeaderProvider;
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../sheets/v3_plan_sheet.dart' show showTimeSheetToast;
import '../time_page_providers.dart';
import 'ask_data.dart';
import 'ask_providers.dart';
import 'ask_writer.dart';

/// The "ANCY ASKED YOU" card (486:30203): who asked, the plan, when and
/// whether you are free, then "I'm in" and "Not this time".
class V3AskCard extends StatelessWidget {
  static const ValueKey<String> cardKey = ValueKey<String>('v3_ask_card');
  static const ValueKey<String> yesKey = ValueKey<String>('v3_ask_yes');
  static const ValueKey<String> noKey = ValueKey<String>('v3_ask_no');
  static const ValueKey<String> freeKey = ValueKey<String>('v3_ask_free');
  static const ValueKey<String> busyKey = ValueKey<String>('v3_ask_busy');

  final V3AskCardData data;
  final V3AvatarPerson? asker;
  final VoidCallback? onYes;
  final VoidCallback? onNo;

  const V3AskCard({
    super.key = cardKey,
    required this.data,
    this.asker,
    this.onYes,
    this.onNo,
  });

  @override
  Widget build(BuildContext context) {
    final meta = V3Text.secondary.copyWith(color: V3Colors.graphite);
    final mono = V3Text.monoRow.copyWith(
      fontWeight: FontWeight.w400,
      color: V3Colors.graphite,
    );
    final when = data.when;
    final free = data.freeWords == V3AskFreeWords.bothFree;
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
        padding: const EdgeInsets.symmetric(
          horizontal: V3Space.pageMargin,
          vertical: V3Space.pickerGap,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              label: data.semantics,
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      if (asker != null) ...[
                        V3AvatarStack(people: [asker!], size: V3AvatarSize.s20),
                        const SizedBox(width: V3Space.sm),
                      ],
                      Expanded(
                        child: Text(
                          data.label,
                          style: V3Text.widgetCaps.copyWith(
                            color: V3Colors.graphite,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: V3Space.gridGap),
                  Text(
                    data.title,
                    style: V3Text.planTitle.copyWith(color: V3Colors.ink),
                  ),
                  const SizedBox(height: V3Space.xs),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (when != null)
                        V3InlineMonoText(
                          text: free ? '$when · ' : when,
                          proseStyle: meta,
                          monoStyle: mono,
                        ),
                      if (free)
                        Text(
                          data.freeLine!,
                          key: V3AskCard.freeKey,
                          style: meta.copyWith(color: V3Colors.goodText),
                        ),
                    ],
                  ),
                  // NO-FRAME: the busy line ("You have Gym then.") under the
                  // time; the frame shows only the free case.
                  if (data.freeWords == V3AskFreeWords.busy) ...[
                    const SizedBox(height: V3Space.xs),
                    Text(
                      data.freeLine!,
                      key: V3AskCard.busyKey,
                      style: meta.copyWith(color: V3Colors.burnt),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: V3Space.md),
            LayoutBuilder(
              builder: (context, c) {
                final yes = V3Button.primary(
                  key: V3AskCard.yesKey,
                  label: 'I’m in',
                  size: V3ButtonSize.small,
                  expand: true,
                  onPressed: onYes,
                );
                final no = V3Button.secondary(
                  key: V3AskCard.noKey,
                  label: 'Not this time',
                  size: V3ButtonSize.small,
                  outlined: true,
                  expand: true,
                  onPressed: onNo,
                );
                // Side by side (486:30212) while both labels fit on one
                // line; stacked on narrow phones and large text.
                final label = TextPainter(
                  text: TextSpan(text: 'Not this time', style: V3Text.pill),
                  textDirection: TextDirection.ltr,
                  textScaler: MediaQuery.textScalerOf(context),
                  maxLines: 1,
                )..layout();
                final half = (c.maxWidth - V3Space.sheetTopPadding) / 2;
                if (label.width + V3Space.md * 2 + V3Size.hairline * 2 > half) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      yes,
                      const SizedBox(height: V3Space.sm),
                      no,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: yes),
                    const SizedBox(width: V3Space.sheetTopPadding),
                    Expanded(child: no),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

// NO-FRAME: the card for a move ask and a hand-over ask reuses 486:30203;
// the toasts after answering come from the prototype (`ask|yes`, `ask|no`).
/// Shows the one waiting ask on top of the Day page and the Time page, and
/// closes asks whose time has passed. Shows nothing when none is waiting.
class V3AskSlot extends ConsumerStatefulWidget {
  final EdgeInsets padding;
  final V3ToastHostState? Function(BuildContext context)? toastHost;

  const V3AskSlot({super.key, this.padding = EdgeInsets.zero, this.toastHost});

  @override
  ConsumerState<V3AskSlot> createState() => _V3AskSlotState();
}

class _V3AskSlotState extends ConsumerState<V3AskSlot> {
  /// Answered on this phone and not yet back from the store.
  final Set<String> _answered = <String>{};

  /// Stale asks already sent to close.
  final Set<String> _closing = <String>{};

  void _sweep(List<LocalTimeAsk> asks) {
    final now = ref.read(v3AskClockProvider).instant;
    final stale = staleAsks(
      asks,
      now,
    ).where((a) => !_closing.contains(a.id)).toList();
    if (stale.isEmpty) return;
    _closing.addAll(stale.map((a) => a.id));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(
        ref.read(v3AskWriterProvider).closeStale(stale).catchError((_) {}),
      );
    });
  }

  V3ToastHostState? _host(BuildContext context) =>
      widget.toastHost?.call(context) ?? V3ToastHost.maybeOf(context);

  Future<void> _answer(V3AskCardData data, {required bool yes}) async {
    final ask = data.ask;
    final host = _host(context);
    final people = ref.read(v3TimePeopleProvider);
    final partner = people.partnerName ?? 'Your partner';
    final sources = ref.read(v3TimeSourcesProvider).value;
    LocalCalendarEvent? plan;
    LocalRoutineEvent? routine;
    for (final p in sources?.plans ?? const <LocalCalendarEvent>[]) {
      if (p.id == ask.subjectId) plan = p;
    }
    for (final r in sources?.routineEvents ?? const <LocalRoutineEvent>[]) {
      if (r.id == ask.subjectId) routine = r;
    }
    setState(() => _answered.add(ask.id));
    final writer = ref.read(v3AskWriterProvider);
    try {
      if (yes) {
        await writer.accept(
          ask,
          plan: plan,
          routine: routine,
          zone: ref.read(v3AskClockProvider).zone,
        );
        showTimeSheetToast(host, '${data.title} is on. $partner knows');
      } else {
        await writer.decline(ask, title: data.title);
        showTimeSheetToast(host, 'Cove let $partner know, kindly');
      }
    } catch (_) {
      if (mounted) setState(() => _answered.remove(ask.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    _sweep(ref.watch(v3AsksNowProvider));
    V3AskCardData? data;
    for (final c in ref.watch(v3AskCardsProvider)) {
      if (!_answered.contains(c.ask.id)) {
        data = c;
        break;
      }
    }
    if (data == null) return const SizedBox.shrink();
    final card = data;
    final header = ref.watch(v3HomeHeaderProvider);
    final people = ref.watch(v3TimePeopleProvider);
    return Padding(
      padding: widget.padding,
      child: V3AskCard(
        data: card,
        asker: card.ask.fromMember == people.partnerId ? header.partner : null,
        onYes: () => unawaited(_answer(card, yes: true)),
        onNo: () => unawaited(_answer(card, yes: false)),
      ),
    );
  }
}
