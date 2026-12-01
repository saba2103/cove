import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../features/app_shell.dart';
import '../add/v3_add.dart';
import '../home/home_headline.dart';
import '../reports/v3_month_report_sheet.dart';
import '../shell/v3_nav.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_celebration_queue.dart';
import '../widgets/v3_widgets.dart';
import 'spend_maths.dart';
import 'spend_providers.dart';

/// Coordinates one-time presentation of [V3BudgetHeldCelebrationPage] at the
/// first open after a completed month stayed within budget (`V3.2k` item 4).
abstract final class V3BudgetHeldCelebrationGate {
  static bool _isPresenting = false;

  /// `true` from the moment the page is scheduled until it is dismissed
  /// (including while it waits behind another celebration).
  static bool get isPresenting => _isPresenting;

  static void resetTestState() {
    _isPresenting = false;
  }

  /// Presents [V3BudgetHeldCelebrationPage] once when
  /// [v3PendingBudgetHeldCelebrationProvider] returns an unseen budget-held
  /// month within the month-end window. It goes through the shared
  /// [V3CelebrationQueue], so it never shows at the same time as another
  /// celebration (`V3.4k` item 1).
  static void maybePresentPostFrame({
    required BuildContext context,
    required WidgetRef ref,
    bool hasBottomNav = true,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
    VoidCallback? onClosed,
  }) {
    final pending = ref.read(v3PendingBudgetHeldCelebrationProvider);
    if (pending == null || _isPresenting) return;
    _isPresenting = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) {
        _isPresenting = false;
        return;
      }
      unawaited(
        V3CelebrationQueue.enqueue<void>(() async {
          if (!context.mounted) {
            return;
          }
          await ref
              .read(v3BudgetHeldSeenMonthsProvider.notifier)
              .ensureHydrated();
          if (!context.mounted) {
            return;
          }
          final currentPending =
              ref.read(v3PendingBudgetHeldCelebrationProvider);
          if (currentPending == null) {
            onClosed?.call();
            return;
          }
          await V3BudgetHeldCelebrationPage.push(
            context,
            data: currentPending,
            hasBottomNav: hasBottomNav,
            onSelectNavPlace: onSelectNavPlace,
          );
          if (context.mounted) {
            onClosed?.call();
          }
        }).whenComplete(() {
          _isPresenting = false;
        }),
      );
    });
  }
}

/// `"Budget held"` celebration page (`V3.2k` item 4; Figma `486:15440`
/// `Cove · Spends · Celebration · Budget held` and `03-prototype/src/wave3.js`
/// `CELE.budget`):
///
/// - Shown **once**, at the first open after a month ends where total spends
///   stayed within budget (`spent <= budget`). Never triggered mid-month or
///   when the month went over budget.
/// - Silent: no sound, no extra haptics beyond standard button tap (`Decision #3`).
/// - Dismissing (via `<` back chevron, `"Not now"`, `"Put it in"`, `"Read
///   Month’s report"`, system Back, swipe-back, or nav tab) marks the month
///   seen locally per `(homeId, month)` via [v3BudgetHeldSeenMonthsProvider].
/// - **Illustration slot (`486:15445`, `200×200dp` above `"BUDGET HELD"`)
///   is intentionally omitted** until artwork arrives (`V3.2k` item 4 &
///   `PROMPTS-V3-PHASE2.md` Decision #3: never ship placeholder rectangles in
///   release builds).
class V3BudgetHeldCelebrationPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey =
      ValueKey<String>('v3_budget_held_celebration_page');
  static const ValueKey<String> backButtonKey =
      ValueKey<String>('v3_budget_held_back_button');
  static const ValueKey<String> eyebrowKey =
      ValueKey<String>('v3_budget_held_eyebrow');
  static const ValueKey<String> titleKey =
      ValueKey<String>('v3_budget_held_title');
  static const ValueKey<String> proofLineKey =
      ValueKey<String>('v3_budget_held_proof_line');
  static const ValueKey<String> keepCardKey =
      ValueKey<String>('v3_budget_held_keep_card');
  static const ValueKey<String> cardBodyKey =
      ValueKey<String>('v3_budget_held_card_body');
  static const ValueKey<String> putItInButtonKey =
      ValueKey<String>('v3_budget_held_put_it_in');
  static const ValueKey<String> notNowButtonKey =
      ValueKey<String>('v3_budget_held_not_now');
  static const ValueKey<String> readReportButtonKey =
      ValueKey<String>('v3_budget_held_read_report');
  static const ValueKey<String> partnerFootnoteKey =
      ValueKey<String>('v3_budget_held_partner_footnote');

  final BudgetHeldCelebrationData data;
  final bool hasBottomNav;
  final VoidCallback? onPutItIn;
  final VoidCallback? onReadReport;
  final VoidCallback? onDismissed;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3BudgetHeldCelebrationPage({
    super.key,
    required this.data,
    this.hasBottomNav = true,
    this.onPutItIn,
    this.onReadReport,
    this.onDismissed,
    this.onSelectNavPlace,
  });

  /// Pushes [V3BudgetHeldCelebrationPage] (honouring Reduce Motion with a
  /// zero-duration route when animations are disabled).
  static Future<void> push(
    BuildContext context, {
    required BudgetHeldCelebrationData data,
    bool hasBottomNav = true,
    VoidCallback? onPutItIn,
    VoidCallback? onReadReport,
    VoidCallback? onDismissed,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      return Navigator.of(context).push<void>(
        PageRouteBuilder<void>(
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (_, _, _) => V3BudgetHeldCelebrationPage(
            data: data,
            hasBottomNav: hasBottomNav,
            onPutItIn: onPutItIn,
            onReadReport: onReadReport,
            onDismissed: onDismissed,
            onSelectNavPlace: onSelectNavPlace,
          ),
        ),
      );
    }
    return Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        builder: (_) => V3BudgetHeldCelebrationPage(
          data: data,
          hasBottomNav: hasBottomNav,
          onPutItIn: onPutItIn,
          onReadReport: onReadReport,
          onDismissed: onDismissed,
          onSelectNavPlace: onSelectNavPlace,
        ),
      ),
    );
  }

  @override
  ConsumerState<V3BudgetHeldCelebrationPage> createState() =>
      _V3BudgetHeldCelebrationPageState();
}

class _V3BudgetHeldCelebrationPageState
    extends ConsumerState<V3BudgetHeldCelebrationPage> {
  bool _markedSeen = false;

  void _markSeenOnce() {
    if (_markedSeen) return;
    _markedSeen = true;
    ref
        .read(v3BudgetHeldSeenMonthsProvider.notifier)
        .markSeen(widget.data.month);
    widget.onDismissed?.call();
  }

  void _dismissPage() {
    _markSeenOnce();
    final nav = Navigator.maybeOf(context);
    if (nav != null && nav.canPop()) {
      nav.pop();
    }
  }

  Future<void> _handlePutItIn() async {
    _markSeenOnce();
    if (widget.onPutItIn != null) {
      widget.onPutItIn!();
      return;
    }
    final nav = Navigator.maybeOf(context);
    final rootCtx = nav?.context ?? context;
    final now = ref.read(homeClockNowProvider);
    if (nav != null && nav.canPop()) {
      nav.pop();
    }
    if (rootCtx.mounted) {
      await V3AddFlow.show(
        rootCtx,
        initialType: V3AddType.saving,
        anchor: now,
      );
    }
  }

  void _handleReadReport() {
    _markSeenOnce();
    if (widget.onReadReport != null) {
      widget.onReadReport!();
      return;
    }
    final nav = Navigator.maybeOf(context);
    final rootCtx = nav?.context ?? context;
    if (nav != null && nav.canPop()) {
      nav.pop();
    }
    if (rootCtx.mounted) {
      unawaited(
        V3MonthReportSheet.show(
          context: rootCtx,
          month: widget.data.month,
          recordDismissAsLater: true,
        ),
      );
    }
  }

  void _handleNavSelect(BuildContext context, V3NavPlace place) {
    _markSeenOnce();
    final nav = Navigator.maybeOf(context);
    if (nav != null && nav.canPop()) {
      nav.pop();
    }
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

  Future<void> _handleNavAdd(BuildContext context) async {
    _markSeenOnce();
    final now = ref.read(homeClockNowProvider);
    await V3AddFlow.show(context, anchor: now);
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final topInset = MediaQuery.paddingOf(context).top;
    final headerTopPad = math.max(
      V3Size.sheetTopClearance,
      topInset + V3Space.md,
    );

    final backShape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );

    final scaffold = V3Scaffold(
      key: V3BudgetHeldCelebrationPage.pageKey,
      hasBottomNav: widget.hasBottomNav,
      topPadding: headerTopPad,
      headerGap: V3Space.xl,
      bottomBar: widget.hasBottomNav
          ? Builder(
              builder: (navCtx) => V3Nav(
                selected: V3NavPlace.money,
                onSelect: (place) => _handleNavSelect(navCtx, place),
                onAdd: () => _handleNavAdd(navCtx),
              ),
            )
          : null,
      header: Align(
        alignment: Alignment.centerLeft,
        child: Semantics(
          container: true,
          button: true,
          label: 'Back',
          onTap: _dismissPage,
          excludeSemantics: true,
          child: Material(
            color: Colors.transparent,
            shape: backShape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: V3BudgetHeldCelebrationPage.backButtonKey,
              customBorder: backShape,
              onTap: _dismissPage,
              child: SizedBox(
                width: V3Size.minTapTarget,
                height: V3Size.minTapTarget,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: V3Icons.of(
                    V3IconKey.chevronLeft,
                    size: V3Size.fabIcon,
                    color: V3Colors.ink,
                    excludeFromSemantics: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: V3Space.lg),
          // Note: the 200x200dp illustration slot (`486:15445`) above the
          // eyebrow is intentionally omitted until artwork arrives (`V3.2k` #4).
          Text(
            data.eyebrow,
            key: V3BudgetHeldCelebrationPage.eyebrowKey,
            textAlign: TextAlign.center,
            style: V3Text.tinyCaps.copyWith(color: V3Colors.goodTextOnBg),
          ),
          const SizedBox(height: V3Space.sm),
          Semantics(
            header: true,
            child: Text(
              data.title,
              key: V3BudgetHeldCelebrationPage.titleKey,
              textAlign: TextAlign.center,
              style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          const SizedBox(height: V3Space.sm),
          V3InlineMonoText(
            key: V3BudgetHeldCelebrationPage.proofLineKey,
            text: data.proofLine,
            textAlign: TextAlign.center,
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoRow.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
          const SizedBox(height: V3Space.pickerSectionTop),
          DecoratedBox(
            key: V3BudgetHeldCelebrationPage.keepCardKey,
            decoration: CoveShape.decoration(
              V3Radius.card,
              color: V3Colors.paper,
              smoothing: V3Radius.smoothing,
            ),
            child: Padding(
              padding: const EdgeInsets.all(V3Space.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    data.cardTitle,
                    style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                  ),
                  const SizedBox(height: V3Space.navPadding),
                  V3InlineMonoText(
                    key: V3BudgetHeldCelebrationPage.cardBodyKey,
                    text: data.cardBody,
                    proseStyle:
                        V3Text.secondary.copyWith(color: V3Colors.graphite),
                    monoStyle: V3Text.monoRow.copyWith(
                      fontWeight: FontWeight.w400,
                      color: V3Colors.graphite,
                    ),
                  ),
                  const SizedBox(height: V3Space.cardPadding),
                  Wrap(
                    spacing: V3Space.sm,
                    runSpacing: V3Space.sm,
                    children: [
                      V3Button.primary(
                        key: V3BudgetHeldCelebrationPage.putItInButtonKey,
                        label: 'Put it in',
                        size: V3ButtonSize.small,
                        onPressed: _handlePutItIn,
                      ),
                      V3Button.secondary(
                        key: V3BudgetHeldCelebrationPage.notNowButtonKey,
                        label: 'Not now',
                        size: V3ButtonSize.small,
                        outlined: true,
                        onPressed: _dismissPage,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: V3Space.xs),
          Align(
            alignment: Alignment.centerRight,
            child: V3Button.quiet(
              key: V3BudgetHeldCelebrationPage.readReportButtonKey,
              label: data.reportLinkLabel,
              foregroundColor: V3Colors.graphite,
              trailing: V3Icons.of(
                V3IconKey.arrowRight,
                size: V3Size.linkArrow,
                color: V3Colors.graphite,
                excludeFromSemantics: true,
              ),
              onPressed: _handleReadReport,
            ),
          ),
          if (data.partnerFootnote != null) ...[
            const SizedBox(height: V3Space.sm),
            Text(
              data.partnerFootnote!,
              key: V3BudgetHeldCelebrationPage.partnerFootnoteKey,
              textAlign: TextAlign.center,
              style: V3Text.small.copyWith(color: V3Colors.graphite),
            ),
          ],
        ],
      ),
    );

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _markSeenOnce();
        }
      },
      child: scaffold,
    );
  }
}
