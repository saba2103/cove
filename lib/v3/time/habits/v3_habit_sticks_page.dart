import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shape/cove_shape.dart';
import '../../add/v3_inline_mono_text.dart';
import '../../savings/v3_saving_detail_widgets.dart'
    show V3SavingActionCard, V3SavingBackButton;
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_celebration_queue.dart';
import '../../widgets/v3_widgets.dart';
import '../calendar/calendar_header.dart' show calendarBottomNav;
import '../sheets/v3_plan_sheet.dart' show timeSheetNow;
import '../time_occurrences.dart';
import '../time_page_providers.dart';
import 'habit_form_data.dart' show nextMonday;
import 'habit_sticks.dart';
import 'v3_habit_form.dart';

/// "Habit sticks" (`V3.7l` item 4, Figma 486:32958): the day a habit's kept
/// days reach 66. Silent: no sound, no confetti, no haptic beyond a tap. The
/// alarm-clock illustration is the clock line icon until Phase 9 draws it.
/// Opening it marks it seen, so the quiet card on Time and Habits goes.
class V3HabitSticksPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>(
    'v3_habit_sticks_page',
  );
  static const ValueKey<String> backKey = ValueKey<String>(
    'v3_habit_sticks_back',
  );
  static const ValueKey<String> iconKey = ValueKey<String>(
    'v3_habit_sticks_icon',
  );
  static const ValueKey<String> eyebrowKey = ValueKey<String>(
    'v3_habit_sticks_eyebrow',
  );
  static const ValueKey<String> titleKey = ValueKey<String>(
    'v3_habit_sticks_title',
  );
  static const ValueKey<String> lineKey = ValueKey<String>(
    'v3_habit_sticks_line',
  );
  static const ValueKey<String> cardKey = ValueKey<String>(
    'v3_habit_sticks_card',
  );
  static const ValueKey<String> startKey = ValueKey<String>(
    'v3_habit_sticks_start',
  );
  static const ValueKey<String> notNowKey = ValueKey<String>(
    'v3_habit_sticks_not_now',
  );
  static const ValueKey<String> footerKey = ValueKey<String>(
    'v3_habit_sticks_footer',
  );

  final HabitSticksMoment moment;
  final bool hasBottomNav;

  /// Overrides opening Add habit (tests).
  final VoidCallback? onStartHabit;

  const V3HabitSticksPage({
    super.key,
    required this.moment,
    this.hasBottomNav = true,
    this.onStartHabit,
  });

  /// Pushes the page; with Reduce Motion, with no transition.
  static Future<void> push(
    BuildContext context, {
    required HabitSticksMoment moment,
  }) {
    final page = V3HabitSticksPage(moment: moment);
    return Navigator.of(context).push<void>(
      MediaQuery.disableAnimationsOf(context)
          ? PageRouteBuilder<void>(
              transitionDuration: Duration.zero,
              reverseTransitionDuration: Duration.zero,
              pageBuilder: (_, _, _) => page,
            )
          : CupertinoPageRoute<void>(builder: (_) => page),
    );
  }

  /// Opens the page through the shared celebration queue, never at the same
  /// time as another celebration.
  static void present(BuildContext context, HabitSticksMoment moment) {
    unawaited(
      V3CelebrationQueue.enqueue<void>(() async {
        if (!context.mounted) return;
        await push(context, moment: moment);
      }),
    );
  }

  @override
  ConsumerState<V3HabitSticksPage> createState() => _V3HabitSticksPageState();
}

class _V3HabitSticksPageState extends ConsumerState<V3HabitSticksPage> {
  @override
  void initState() {
    super.initState();
    final member = ref.read(v3TimePeopleProvider).viewerId;
    final key = HabitSticksMoment.seenKey(widget.moment.habitId, member);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(v3HabitSticksSeenProvider.notifier).markSeen(key));
    });
  }

  Widget _sorted(double order, Widget child) => Semantics(
    sortKey: OrdinalSortKey(order),
    container: true,
    explicitChildNodes: true,
    child: child,
  );

  void _close() {
    final nav = Navigator.maybeOf(context);
    if (nav != null && nav.canPop()) nav.pop();
  }

  void _startHabit() {
    if (widget.onStartHabit != null) {
      widget.onStartHabit!();
      return;
    }
    final now = timeSheetNow(ref);
    final monday = nextMonday(civilDate(now.zone.toWall(now.instant)));
    final nav = Navigator.of(context);
    final host = V3ToastHost.maybeOf(context);
    nav.pop();
    unawaited(V3HabitForm.show(nav.context, startOn: monday, toastHost: host));
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.moment;
    final now = timeSheetNow(ref);
    final today = civilDate(now.zone.toWall(now.instant));
    final graphite = V3Text.secondary.copyWith(color: V3Colors.graphite);
    final mono = V3Text.monoRow.copyWith(
      fontWeight: FontWeight.w400,
      color: V3Colors.graphite,
    );
    return V3Scaffold(
      key: V3HabitSticksPage.pageKey,
      hasBottomNav: widget.hasBottomNav,
      topPadding: math.max(
        V3Size.sheetTopClearance,
        MediaQuery.paddingOf(context).top + V3Space.md,
      ),
      headerGap: V3Space.xl,
      header: _sorted(
        1,
        Align(
          alignment: Alignment.centerLeft,
          child: V3SavingBackButton(
            key: V3HabitSticksPage.backKey,
            onTap: _close,
          ),
        ),
      ),
      bottomBar: calendarBottomNav(
        context,
        hasBottomNav: widget.hasBottomNav,
        day: today,
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Phase 9: the alarm-clock illustration (486:32963).
          SizedBox(
            height: V3Size.illustrationLarge,
            child: Center(
              child: V3Icons.of(
                V3IconKey.clock,
                key: V3HabitSticksPage.iconKey,
                size: V3Size.illustrationSmall,
                color: V3Colors.ink,
                excludeFromSemantics: true,
              ),
            ),
          ),
          const SizedBox(height: V3Space.lg),
          _sorted(
            2,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                V3InlineMonoText(
                  key: V3HabitSticksPage.eyebrowKey,
                  text: m.eyebrow,
                  textAlign: TextAlign.center,
                  proseStyle: V3Text.tinyCaps.copyWith(
                    color: V3Colors.goodTextOnBg,
                  ),
                  monoStyle: V3Text.monoCaps.copyWith(
                    fontWeight: FontWeight.w400,
                    color: V3Colors.goodTextOnBg,
                  ),
                ),
                const SizedBox(height: V3Space.sm),
                Semantics(
                  header: true,
                  child: Text(
                    m.title,
                    key: V3HabitSticksPage.titleKey,
                    textAlign: TextAlign.center,
                    style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
                  ),
                ),
                const SizedBox(height: V3Space.sm),
                V3InlineMonoText(
                  key: V3HabitSticksPage.lineKey,
                  text: HabitSticksMoment.line,
                  textAlign: TextAlign.center,
                  proseStyle: graphite,
                  monoStyle: mono,
                ),
              ],
            ),
          ),
          const SizedBox(height: V3Space.pickerSectionTop),
          _sorted(
            3,
            V3SavingActionCard(
              key: V3HabitSticksPage.cardKey,
              title: 'Start the next one on Monday?',
              line:
                  'Mondays make a good fresh start. One small habit at a time.',
              primaryLabel: 'Start a habit',
              secondaryLabel: 'Not now',
              primaryKey: V3HabitSticksPage.startKey,
              secondaryKey: V3HabitSticksPage.notNowKey,
              onPrimary: _startHabit,
              onSecondary: _close,
            ),
          ),
          if (m.footer != null) ...[
            const SizedBox(height: V3Space.pickerGap),
            _sorted(
              4,
              V3InlineMonoText(
                key: V3HabitSticksPage.footerKey,
                text: m.footer!,
                textAlign: TextAlign.center,
                proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
                monoStyle: V3Text.monoSmall.copyWith(
                  fontWeight: FontWeight.w400,
                  color: V3Colors.graphite,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The quiet card on top of Time and Habits while a habit that stuck has not
/// been opened. Empty when there is none.
// NO-FRAME: the "Habit sticks" card on Time and Habits (built from the
// savings reached card, V3.6h).
class V3HabitSticksSlot extends ConsumerWidget {
  static const ValueKey<String> cardKey = ValueKey<String>(
    'v3_habit_sticks_slot',
  );

  final EdgeInsets padding;
  const V3HabitSticksSlot({super.key, this.padding = EdgeInsets.zero});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sources = ref.watch(v3TimeSourcesProvider).value;
    if (sources == null) return const SizedBox.shrink();
    final people = ref.watch(v3TimePeopleProvider);
    final seen = ref.watch(v3HabitSticksSeenProvider);
    final now = timeSheetNow(ref);
    final m = pendingHabitSticks(
      sources: sources,
      people: people,
      member: people.viewerId,
      today: civilDate(now.zone.toWall(now.instant)),
      seen: seen,
    );
    if (m == null) return const SizedBox.shrink();
    final shape = CoveShape.border(
      V3Radius.card,
      smoothing: V3Radius.smoothing,
    );
    return Padding(
      padding: padding,
      child: Semantics(
        button: true,
        label: '${m.title}. ${HabitSticksMoment.line}',
        excludeSemantics: true,
        child: Material(
          color: V3Colors.paper,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: cardKey,
            customBorder: shape,
            onTap: () => unawaited(V3HabitSticksPage.push(context, moment: m)),
            child: Padding(
              padding: const EdgeInsets.all(V3Space.md),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        V3InlineMonoText(
                          text: m.eyebrow,
                          proseStyle: V3Text.tinyCaps.copyWith(
                            color: V3Colors.goodText,
                          ),
                          monoStyle: V3Text.monoCaps.copyWith(
                            fontWeight: FontWeight.w400,
                            color: V3Colors.goodText,
                          ),
                        ),
                        const SizedBox(height: V3Space.xs),
                        Text(
                          m.title,
                          style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                        ),
                        const SizedBox(height: V3Space.xs),
                        V3InlineMonoText(
                          text: HabitSticksMoment.line,
                          proseStyle: V3Text.secondary.copyWith(
                            color: V3Colors.graphite,
                          ),
                          monoStyle: V3Text.monoRow.copyWith(
                            fontWeight: FontWeight.w400,
                            color: V3Colors.graphite,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: V3Space.sm),
                  V3Icons.of(
                    V3IconKey.chevronRight,
                    size: V3Size.addHeaderChevron,
                    color: V3Colors.midMark,
                    excludeFromSemantics: true,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
