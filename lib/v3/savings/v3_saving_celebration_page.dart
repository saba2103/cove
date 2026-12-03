import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../features/app_shell.dart';
import '../add/v3_add.dart';
import '../home/home_headline.dart';
import '../shell/v3_shell.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_celebration_queue.dart';
import '../widgets/v3_widgets.dart';
import 'saving_celebrations.dart';
import 'saving_data.dart';
import 'v3_saving_detail_widgets.dart';
import 'v3_saving_pickers.dart' show showV3SavingToast;
import 'v3_savings_page_sections.dart' show V3SavingDashedOutlinePainter;

/// Route name of the goal page (`V3.6e`), so "Mark it used" can return to
/// Savings past it.
const String kV3GoalRouteName = '/v3/savings/goal';

// =============================================================================
// Presenter: shown once, from the page it belongs to, one at a time
// =============================================================================

/// Presents the goal-reached and fund-full pages (`V3.6h`) through the shared
/// celebration queue, the frame V3.4j and V3.4k use. A write that crosses the
/// line notes the goal ([recordSavingGoalCrossing]); the page that opened the
/// sheet presents it when the sheet has closed ([presentPending]). Nothing presents at app
/// start: only a write notes a goal.
abstract final class V3SavingCelebrations {
  static const String routeName = '/v3/savings/celebration';

  /// Presents every noted goal from [context]'s page, one at a time.
  static void presentPending(
    BuildContext context, {
    V3ToastHostState? toastHost,
  }) {
    for (final goalId in V3SavingCrossings.take()) {
      if (!context.mounted) return;
      unawaited(present(context, goalId: goalId, toastHost: toastHost));
    }
  }

  /// Pushes the celebration for [goalId]. Resolves to `true` when a page was
  /// shown (after it closes), `false` when the goal is no longer reached.
  static Future<bool> present(
    BuildContext context, {
    required String goalId,
    V3ToastHostState? toastHost,
  }) {
    final nav = Navigator.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final host = toastHost ?? V3ToastHost.maybeOf(context);
    return V3CelebrationQueue.enqueue<bool>(() async {
      V3SavingCelebrationData? data;
      // The write's stream can land a beat after the sheet closes.
      for (var i = 0; i < 5 && data == null; i++) {
        data = container.read(v3SavingCelebrationForGoalProvider(goalId));
        if (data == null) {
          await Future<void>.delayed(const Duration(milliseconds: 60));
        }
      }
      if (data == null || !nav.mounted) return false;
      final page = V3SavingCelebrationPage(
        goalId: goalId,
        initialData: data,
        toastHost: host,
      );
      const settings = RouteSettings(name: routeName);
      await nav.push<void>(
        reduceMotion
            ? PageRouteBuilder<void>(
                settings: settings,
                transitionDuration: Duration.zero,
                reverseTransitionDuration: Duration.zero,
                pageBuilder: (_, _, _) => page,
              )
            : CupertinoPageRoute<void>(
                settings: settings,
                builder: (_) => page,
              ),
      );
      return true;
    });
  }
}

// =============================================================================
// Actions, shared by the page and the top cards
// =============================================================================

/// "Mark it used" (`V3.6h` item 2): writes the negative entry, usedOn and
/// closedAt through V3.6a, returns to Savings, then "Used. Goal closed · Undo".
Future<void> markSavingGoalUsed({
  required WidgetRef ref,
  required BuildContext context,
  required V3SavingCelebrationData data,
  V3ToastHostState? toastHost,
}) async {
  final nav = Navigator.maybeOf(context);
  final result = await ref
      .read(savingsRepositoryProvider)
      .markGoalUsed(
        id: data.goalId,
        amount: data.usedAmount,
        nowOverride: ref.read(homeClockNowProvider),
      );
  if (nav != null && nav.mounted) {
    nav.popUntil(
      (r) =>
          r.settings.name != V3SavingCelebrations.routeName &&
          r.settings.name != kV3GoalRouteName,
    );
  }
  showV3SavingToast(
    context: null,
    toastHost: toastHost,
    message: 'Used. Goal closed',
    onUndo: () => unawaited(result.undo()),
  );
}

/// "Raise it to ₹8.92L" (`V3.6h` item 3): changes the fund's amount and
/// nothing else, so its finish month moves with the same SIP.
Future<void> raiseSavingFund({
  required WidgetRef ref,
  required BuildContext context,
  required V3SavingCelebrationData data,
  V3ToastHostState? toastHost,
  bool closePage = false,
}) async {
  final to = data.raiseTo;
  if (to == null) return;
  final nav = Navigator.maybeOf(context);
  final result = await ref
      .read(savingsRepositoryProvider)
      .raiseEmergencyFundGoal(
        goalId: data.goalId,
        newTargetAmount: to,
        nowOverride: ref.read(homeClockNowProvider),
      );
  if (closePage && nav != null && nav.mounted && nav.canPop()) nav.pop();
  showV3SavingToast(
    context: null,
    toastHost: toastHost,
    message:
        'Emergency fund goal is ₹${formatCoveAmount(to, compact: true)} now',
    onUndo: () => unawaited(result.undo()),
  );
}

/// "Not yet", "Keep it saved" and "Keep ₹3L": nothing is written; the card
/// goes and does not come back for this reaching of the goal.
void answerSavingCelebrationLater({
  required WidgetRef ref,
  required BuildContext context,
  required V3SavingCelebrationData data,
  bool closePage = false,
}) {
  unawaited(
    ref
        .read(v3SavingCelebrationActedProvider.notifier)
        .markActed(data.actedKey),
  );
  final nav = Navigator.maybeOf(context);
  if (closePage && nav != null && nav.canPop()) nav.pop();
}

// =============================================================================
// The card on top of Savings and the goal page (`V3.6h` item 5)
// =============================================================================

class V3SavingCelebrationCard extends ConsumerWidget {
  static const ValueKey<String> primaryKey = ValueKey<String>(
    'v3_saving_celebration_card_primary',
  );
  static const ValueKey<String> secondaryKey = ValueKey<String>(
    'v3_saving_celebration_card_secondary',
  );

  final V3SavingCelebrationData data;
  final V3ToastHostState? Function() toastHost;

  /// Overrides the goal page's reached-card wording (`486:24808`).
  final String? titleOverride;
  final String? secondaryLabelOverride;

  const V3SavingCelebrationCard({
    super.key,
    required this.data,
    required this.toastHost,
    this.titleOverride,
    this.secondaryLabelOverride,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return V3SavingActionCard(
      title: titleOverride ?? data.cardTitle!,
      line: data.cardBody!,
      primaryLabel: data.primaryLabel!,
      secondaryLabel: secondaryLabelOverride ?? data.secondaryLabel!,
      primaryKey: primaryKey,
      secondaryKey: secondaryKey,
      monoFigures: data.isFundFull,
      onPrimary: () => unawaited(
        data.isFundFull
            ? raiseSavingFund(
                ref: ref,
                context: context,
                data: data,
                toastHost: toastHost(),
              )
            : markSavingGoalUsed(
                ref: ref,
                context: context,
                data: data,
                toastHost: toastHost(),
              ),
      ),
      onSecondary: () =>
          answerSavingCelebrationLater(ref: ref, context: context, data: data),
    );
  }
}

// =============================================================================
// The page (`486:26221` goal reached, `486:26244` fund full)
// =============================================================================

/// The silent whole-page celebration: no sound, no confetti, no haptic beyond
/// a normal tap, and no motion at all with reduce motion on. The fund-full
/// illustration is the savings line icon (Phase 9 draws illustrations).
class V3SavingCelebrationPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>(
    'v3_saving_celebration_page',
  );
  static const ValueKey<String> backKey = ValueKey<String>(
    'v3_saving_celebration_back',
  );
  static const ValueKey<String> photoSlotKey = ValueKey<String>(
    'v3_saving_celebration_photo',
  );
  static const ValueKey<String> iconKey = ValueKey<String>(
    'v3_saving_celebration_icon',
  );
  static const ValueKey<String> eyebrowKey = ValueKey<String>(
    'v3_saving_celebration_eyebrow',
  );
  static const ValueKey<String> titleKey = ValueKey<String>(
    'v3_saving_celebration_title',
  );
  static const ValueKey<String> proofKey = ValueKey<String>(
    'v3_saving_celebration_proof',
  );
  static const ValueKey<String> cardKey = ValueKey<String>(
    'v3_saving_celebration_card',
  );
  static const ValueKey<String> primaryKey = ValueKey<String>(
    'v3_saving_celebration_primary',
  );
  static const ValueKey<String> secondaryKey = ValueKey<String>(
    'v3_saving_celebration_secondary',
  );
  static const ValueKey<String> footerKey = ValueKey<String>(
    'v3_saving_celebration_footer',
  );

  final String goalId;
  final V3SavingCelebrationData initialData;
  final V3ToastHostState? toastHost;
  final bool hasBottomNav;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3SavingCelebrationPage({
    super.key,
    required this.goalId,
    required this.initialData,
    this.toastHost,
    this.hasBottomNav = true,
    this.onSelectNavPlace,
  });

  @override
  ConsumerState<V3SavingCelebrationPage> createState() =>
      _V3SavingCelebrationPageState();
}

class _V3SavingCelebrationPageState
    extends ConsumerState<V3SavingCelebrationPage> {
  static const double _photoRadius = 28.0;

  late V3SavingCelebrationData _data = widget.initialData;
  bool _busy = false;

  V3ToastHostState? get _host =>
      widget.toastHost ?? V3ToastHost.maybeOf(context);

  Future<void> _primary() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (_data.isFundFull) {
        await raiseSavingFund(
          ref: ref,
          context: context,
          data: _data,
          toastHost: _host,
          closePage: true,
        );
      } else {
        await markSavingGoalUsed(
          ref: ref,
          context: context,
          data: _data,
          toastHost: _host,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _secondary() => answerSavingCelebrationLater(
    ref: ref,
    context: context,
    data: _data,
    closePage: true,
  );

  void _back() => Navigator.of(context).maybePop();

  void _handleNavSelect(BuildContext context, V3NavPlace place) {
    final nav = Navigator.of(context);
    if (nav.canPop()) nav.popUntil((r) => r.isFirst);
    if (widget.onSelectNavPlace != null) {
      widget.onSelectNavPlace!(place);
      return;
    }
    switch (place) {
      case V3NavPlace.home:
        AppShell.maybeNavigateTo(context, 'home');
      case V3NavPlace.money:
        AppShell.maybeNavigateTo(context, 'money');
      case V3NavPlace.time:
        AppShell.maybeNavigateTo(context, 'day');
      case V3NavPlace.more:
        AppShell.maybeNavigateTo(context, 'more');
    }
  }

  Widget _sorted(double order, Widget child) => Semantics(
    sortKey: OrdinalSortKey(order),
    container: true,
    explicitChildNodes: true,
    child: child,
  );

  Widget _photoSlot() {
    final path = _data.localPhotoPath;
    final shape = CoveShape.border(_photoRadius, smoothing: V3Radius.smoothing);
    final Widget inner;
    if (path != null && path.isNotEmpty) {
      inner = DecoratedBox(
        decoration: ShapeDecoration(
          shape: shape,
          color: V3Colors.mist,
          image: DecorationImage(
            image: FileImage(File(path)),
            fit: BoxFit.cover,
          ),
        ),
      );
    } else {
      inner = CustomPaint(
        // Decoration only: the frame's ghost grey (`486:26226`).
        painter: const V3SavingDashedOutlinePainter(
          radius: _photoRadius,
          color: V3Colors.ghost,
        ),
        child: Padding(
          padding: const EdgeInsets.all(V3Space.md),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              V3Icons.of(
                V3IconKey.camera,
                size: V3Size.fabIcon,
                color: V3Colors.midText,
                excludeFromSemantics: true,
              ),
              const SizedBox(height: V3Space.sm),
              Text(
                'YOUR PHOTO',
                style: V3Text.widgetCaps.copyWith(color: V3Colors.midText),
              ),
              const SizedBox(height: V3Space.xs),
              Text(
                _data.goalName,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: V3Text.secondary.copyWith(
                  color: V3Colors.graphite,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Center(
      child: Semantics(
        label: 'Your photo, ${_data.goalName}',
        excludeSemantics: true,
        child: SizedBox.square(
          key: V3SavingCelebrationPage.photoSlotKey,
          dimension: V3Size.illustrationLarge,
          child: inner,
        ),
      ),
    );
  }

  Widget _fundIcon() => SizedBox(
    height: V3Size.illustrationLarge,
    child: Center(
      child: V3Icons.of(
        V3IconKey.savings,
        key: V3SavingCelebrationPage.iconKey,
        size: V3Size.illustrationSmall,
        color: V3Colors.ink,
        excludeFromSemantics: true,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final live = ref.watch(v3SavingCelebrationForGoalProvider(widget.goalId));
    if (live != null) _data = live;
    final data = _data;

    final insideShell =
        context.findAncestorWidgetOfExactType<V3Shell>() != null;
    final showNav = widget.hasBottomNav && !insideShell;

    final card = data.hasCard
        ? V3SavingActionCard(
            key: V3SavingCelebrationPage.cardKey,
            title: data.cardTitle!,
            line: data.cardBody!,
            primaryLabel: data.primaryLabel!,
            secondaryLabel: data.secondaryLabel!,
            primaryKey: V3SavingCelebrationPage.primaryKey,
            secondaryKey: V3SavingCelebrationPage.secondaryKey,
            monoFigures: data.isFundFull,
            onPrimary: () => unawaited(_primary()),
            onSecondary: _secondary,
          )
        : null;

    return V3Scaffold(
      key: V3SavingCelebrationPage.pageKey,
      hasBottomNav: widget.hasBottomNav,
      // Same header offset as the loan celebrations (`486:26222` back at 56).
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
            key: V3SavingCelebrationPage.backKey,
            onTap: _back,
          ),
        ),
      ),
      bottomBar: showNav
          ? _sorted(
              20,
              Builder(
                builder: (navContext) => V3Nav(
                  selected: V3NavPlace.money,
                  onSelect: (p) => _handleNavSelect(navContext, p),
                  onAdd: () => V3AddFlow.show(
                    navContext,
                    anchor: ref.read(homeClockNowProvider),
                  ),
                ),
              ),
            )
          : null,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sorted(2, data.isFundFull ? _fundIcon() : _photoSlot()),
          const SizedBox(height: V3Space.lg),
          _sorted(
            3,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                V3InlineMonoText(
                  key: V3SavingCelebrationPage.eyebrowKey,
                  text: data.eyebrow,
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
                    // The frame breaks the fund title as "Your emergency /
                    // fund is full" (`486:26254`).
                    data.isFundFull
                        ? data.title.replaceFirst(' fund is', '\nfund is')
                        : data.title,
                    semanticsLabel: data.title,
                    key: V3SavingCelebrationPage.titleKey,
                    textAlign: TextAlign.center,
                    // The 32 display title is already large; past 1.5x one
                    // word ("emergency") no longer fits a 320 phone and
                    // breaks mid-word (V3.6j).
                    textScaler: MediaQuery.textScalerOf(context)
                        .clamp(maxScaleFactor: 1.5),
                    style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
                  ),
                ),
                const SizedBox(height: V3Space.sm),
                V3InlineMonoText(
                  key: V3SavingCelebrationPage.proofKey,
                  text: data.proofLine,
                  textAlign: TextAlign.center,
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
          if (card != null) ...[
            const SizedBox(height: V3Space.pickerSectionTop),
            _sorted(4, card),
          ],
          if (data.footer != null) ...[
            const SizedBox(height: V3Space.pickerGap),
            _sorted(
              5,
              Text(
                data.footer!,
                key: V3SavingCelebrationPage.footerKey,
                textAlign: TextAlign.center,
                style: V3Text.small.copyWith(color: V3Colors.graphite),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
