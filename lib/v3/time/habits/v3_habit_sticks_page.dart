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
import 'habits_data.dart' show computeHabitDetail;
import 'v3_habit_form.dart';

/// "Habit sticks" (`V3.7l` item 4, Figma 486:32958): the day a habit's kept
/// days reach 66. Silent: no sound, no confetti, no haptic beyond a tap. The
/// picture is the `habit-sticks` alarm clock (486:32963).
/// Opening it marks it seen, so the quiet card on Time and Habits goes.
class V3HabitSticksPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>(
    'v3_habit_sticks_page',
  );
  static const ValueKey<String> backKey = ValueKey<String>(
    'v3_habit_sticks_back',
  );
  static const ValueKey<String> artKey = ValueKey<String>(
    'v3_habit_sticks_art',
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
          const V3CelebrationArt(
            V3Art.habitSticks,
            key: V3HabitSticksPage.artKey,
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

/// The quiet card on Habits and the Day view (692:42580, 692:42597, change
/// 54): for [kHabitSticksCardDays] days after a habit stuck, IT STUCK, the
/// habit and its streak, and Nice, which puts it away for good for that
/// habit. Empty when there is none.
class V3HabitSticksSlot extends ConsumerWidget {
  static const ValueKey<String> cardKey = ValueKey<String>(
    'v3_habit_sticks_slot',
  );
  static const ValueKey<String> niceKey = ValueKey<String>(
    'v3_habit_sticks_nice',
  );

  /// "IT STUCK".
  static const String label = 'IT STUCK';

  /// "It's part of your day now. Cove stops nudging you about it."
  static const String line =
      'It’s part of your day now. Cove stops nudging you about it.';

  /// "Morning walk, 30 days in a row".
  static String titleFor(String name, int streak) =>
      '$name, $streak ${streak == 1 ? 'day' : 'days'} in a row';

  final EdgeInsets padding;
  const V3HabitSticksSlot({super.key, this.padding = EdgeInsets.zero});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sources = ref.watch(v3TimeSourcesProvider).value;
    if (sources == null) return const SizedBox.shrink();
    final people = ref.watch(v3TimePeopleProvider);
    final seen = ref.watch(v3HabitSticksSeenProvider);
    final now = timeSheetNow(ref);
    final today = civilDate(now.zone.toWall(now.instant));
    final m = pendingHabitSticks(
      sources: sources,
      people: people,
      member: people.viewerId,
      today: today,
      seen: seen,
    );
    if (m == null) return const SizedBox.shrink();
    final streak =
        computeHabitDetail(
          sources: sources,
          people: people,
          habitId: m.habitId,
          member: people.viewerId,
          today: today,
        )?.streak.current ??
        0;
    final title = titleFor(m.name, streak);
    void nice() => unawaited(
      ref
          .read(v3HabitSticksSeenProvider.notifier)
          .markSeen(HabitSticksMoment.seenKey(m.habitId, people.viewerId)),
    );
    final good = V3Text.tinyCaps.copyWith(color: V3Colors.goodText);
    return Padding(
      padding: padding,
      child: Container(
        key: cardKey,
        decoration: CoveShape.decoration(
          V3Radius.card,
          color: V3Colors.paper,
          smoothing: V3Radius.smoothing,
        ),
        padding: const EdgeInsets.fromLTRB(
          V3Space.md,
          V3Space.cardPadding,
          V3Space.md,
          V3Space.xs,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              container: true,
              label: 'It stuck. $title. $line',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      V3Icons.of(
                        V3IconKey.check,
                        size: V3Size.legendDot,
                        color: V3Colors.goodText,
                        excludeFromSemantics: true,
                      ),
                      const SizedBox(width: V3Space.navPadding),
                      Flexible(child: Text(label, style: good)),
                    ],
                  ),
                  const SizedBox(height: V3Space.xs),
                  V3InlineMonoText(
                    text: title,
                    proseStyle: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                    monoStyle: V3Text.monoRow.copyWith(
                      fontWeight: FontWeight.w500,
                      color: V3Colors.ink,
                    ),
                  ),
                  const SizedBox(height: V3Space.xxs),
                  Text(
                    line,
                    style: V3Text.secondary.copyWith(color: V3Colors.graphite),
                  ),
                ],
              ),
            ),
            V3MinTapArea(
              child: Semantics(
                button: true,
                label: 'Nice',
                excludeSemantics: true,
                onTap: nice,
                child: GestureDetector(
                  key: niceKey,
                  behavior: HitTestBehavior.opaque,
                  onTap: nice,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: V3Size.minTapTarget,
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      widthFactor: 1,
                      child: Text(
                        'Nice',
                        style: V3Text.secondary.copyWith(
                          fontWeight: FontWeight.w600,
                          color: V3Colors.ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
