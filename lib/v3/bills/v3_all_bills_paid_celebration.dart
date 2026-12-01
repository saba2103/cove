import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../features/app_shell.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/notifications/notification_controller.dart';
import '../../features/profile/preferences_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../add/v3_add.dart';
import '../commitments/bills_celebration_maths.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_due_maths.dart';
import '../commitments/commitment_providers.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../shell/v3_shell.dart';
import '../spends/spend_providers.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_celebration_queue.dart';
import '../widgets/v3_widgets.dart';
import 'v3_bills_page.dart';

// =============================================================================
// 1. ONCE-ONLY, QUEUED PRESENTER (`V3.4k` item 1)
// =============================================================================

/// Presents [V3AllBillsPaidCelebrationPage] (`486:16830`) when the month's last
/// bill has just been marked paid.
///
/// - **Once only**: the month is stored in [v3SeenAllBillsPaidMonthsProvider]
///   the moment the page is shown, so marking another bill later, undoing and
///   marking again, or reopening the app never shows it twice for that month.
/// - **One at a time**: it goes through the shared [V3CelebrationQueue]
///   (Budget held, Loan closed, Loan-free), so it waits for any celebration
///   already on screen.
/// - **Silent**: no sound and no haptic beyond a normal tap.
abstract final class V3BillsCelebrationPresenter {
  /// `true` while any whole-page celebration is on screen or waiting.
  static bool get isPresenting => V3CelebrationQueue.isPresenting;

  /// Reads the household's fresh records after [marks] were written and pushes
  /// the page once when it applies.
  ///
  /// Resolves to `true` when the page was shown (and awaits its dismissal), or
  /// `false` when it was already seen, is not the month's last bill, or the
  /// marks were loan EMIs.
  static Future<bool> presentAfterBillsPaid({
    required BuildContext context,
    required ProviderContainer container,
    required List<BillPaidMark> marks,
    bool hasBottomNav = true,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) {
    if (marks.isEmpty) return Future<bool>.value(false);

    return V3CelebrationQueue.enqueue<bool>(() async {
      if (!context.mounted) return false;

      final seen = await container
          .read(v3SeenAllBillsPaidMonthsProvider.notifier)
          .ensureHydrated();
      if (!context.mounted) return false;

      final now = container.read(homeClockNowProvider);
      final tzOffset = container.read(homeTimeZoneOffsetProvider);
      final month = formatCommitmentMonthKey(
        resolveCommitmentToday(now, timeZoneOffset: tzOffset),
      );
      if (seen.contains(month)) return false;

      final homeId = container.read(activeHomeIdProvider);
      final homeCreatorId = container.read(v3SafeActiveHomeCreatorIdProvider);
      final viewerRole = container.read(v3ViewerCommitmentRoleProvider);
      final header = container.read(v3HomeHeaderProvider);
      final hasPartner =
          container.read(activeHomeHasPartnerProvider) || header.partner != null;
      final currencySymbol = container.read(currencyPreferenceProvider).symbol;

      // Read fresh rows straight from SQLite so stream lag never shows stale
      // "left to pay" figures; fall back to the provider snapshots when no
      // database is available (isolated tests).
      List<LocalSubscription> subs;
      List<LocalCommitmentPayment> payments;
      try {
        final db = container.read(appDatabaseProvider);
        final resolvedHomeId = homeId ?? 'default';
        final userId = container.read(authProvider).value?.id;
        subs = await db.getSubscriptions(resolvedHomeId, currentUserId: userId);
        payments = await db.getCommitmentPaymentsForHome(
          resolvedHomeId,
          currentUserId: userId,
        );
      } catch (_) {
        subs = container.read(v3FilteredSubscriptionsProvider);
        payments = container.read(v3FilteredCommitmentPaymentsProvider);
      }
      if (!context.mounted) return false;

      var remindersActive = true;
      try {
        remindersActive = await container
            .read(notificationServiceProvider)
            .commitmentRemindersActive(homeId: homeId);
      } catch (_) {}

      final data = computeAllBillsPaidCelebrationData(
        subscriptions: subs,
        payments: payments,
        marks: marks,
        now: now,
        timeZoneOffset: tzOffset,
        homeCreatorId: homeCreatorId,
        viewerRole: viewerRole,
        remindersActive: remindersActive,
        hasPartner: hasPartner,
        currencySymbol: currencySymbol,
      );
      if (data == null || !context.mounted) return false;

      await container
          .read(v3SeenAllBillsPaidMonthsProvider.notifier)
          .markSeen(data.milestoneKey);
      if (!context.mounted) return false;

      await V3AllBillsPaidCelebrationPage.push(
        context,
        data: data,
        hasBottomNav: hasBottomNav,
        onSelectNavPlace: onSelectNavPlace,
      );
      return true;
    });
  }
}

// =============================================================================
// 2. `"ALL BILLS PAID"` WHOLE-PAGE CELEBRATION (`V3.4k` item 1, Figma `486:16830`)
// =============================================================================

/// `"Every bill is paid"` silent whole-page celebration (`V3.4k` item 1; Figma
/// `486:16830` `Cove · Bills · All bills paid` & `wave3.js:25-28`):
///
/// - `"ALL PAID · OCTOBER"` ([V3Colors.goodTextOnBg], caps)
/// - `"Every bill is paid"` ([V3Text.pageTitle])
/// - `"22 bills, ₹1,45,907. Nothing more to pay till Mon 2 Nov."`
/// - White card `"Next up"` with `"Rent, ₹85,000, on Mon 2 Nov. Cove reminds you
///   on the 31st."` and a burnt `"See November’s bills"` button that leads to
///   the Bills page.
/// - `"Either of you can see it’s done."` when the home has a partner.
/// - Money is the selected place in the nav.
/// - **Illustration slot (`486:16835`, `200×200dp` receipt-and-tick artwork)
///   is intentionally omitted** (Phase 4 rule: no illustration artwork).
/// - Silent: no sound, no extra haptics beyond a normal tap, and a zero-duration
///   route transition when Reduce Motion is on.
class V3AllBillsPaidCelebrationPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey =
      ValueKey<String>('v3_all_bills_paid_page');
  static const ValueKey<String> backButtonKey =
      ValueKey<String>('v3_all_bills_paid_back_button');
  static const ValueKey<String> eyebrowKey =
      ValueKey<String>('v3_all_bills_paid_eyebrow');
  static const ValueKey<String> titleKey =
      ValueKey<String>('v3_all_bills_paid_title');
  static const ValueKey<String> proofLineKey =
      ValueKey<String>('v3_all_bills_paid_proof_line');
  static const ValueKey<String> nextUpCardKey =
      ValueKey<String>('v3_all_bills_paid_next_up_card');
  static const ValueKey<String> cardBodyKey =
      ValueKey<String>('v3_all_bills_paid_card_body');
  static const ValueKey<String> seeBillsButtonKey =
      ValueKey<String>('v3_all_bills_paid_see_bills_button');
  static const ValueKey<String> partnerFootnoteKey =
      ValueKey<String>('v3_all_bills_paid_partner_footnote');

  final AllBillsPaidCelebrationData data;
  final bool hasBottomNav;

  /// Overrides the default `"See November’s bills"` hand-off (pushing
  /// [V3BillsPage]); used by tests and hosts that route differently.
  final VoidCallback? onSeeBills;
  final VoidCallback? onDismissed;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3AllBillsPaidCelebrationPage({
    super.key,
    required this.data,
    this.hasBottomNav = true,
    this.onSeeBills,
    this.onDismissed,
    this.onSelectNavPlace,
  });

  /// Pushes the page (zero-duration when Reduce Motion is on).
  static Future<void> push(
    BuildContext context, {
    required AllBillsPaidCelebrationData data,
    bool hasBottomNav = true,
    VoidCallback? onSeeBills,
    VoidCallback? onDismissed,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) {
    V3AllBillsPaidCelebrationPage build() => V3AllBillsPaidCelebrationPage(
          data: data,
          hasBottomNav: hasBottomNav,
          onSeeBills: onSeeBills,
          onDismissed: onDismissed,
          onSelectNavPlace: onSelectNavPlace,
        );
    if (MediaQuery.disableAnimationsOf(context)) {
      return Navigator.of(context).push<void>(
        PageRouteBuilder<void>(
          settings: const RouteSettings(name: routeName),
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (_, _, _) => build(),
        ),
      );
    }
    return Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        settings: const RouteSettings(name: routeName),
        builder: (_) => build(),
      ),
    );
  }

  static const String routeName = '/v3/all-bills-paid';

  @override
  ConsumerState<V3AllBillsPaidCelebrationPage> createState() =>
      _V3AllBillsPaidCelebrationPageState();
}

class _V3AllBillsPaidCelebrationPageState
    extends ConsumerState<V3AllBillsPaidCelebrationPage> {
  bool _markedSeen = false;

  void _markSeenOnce() {
    if (_markedSeen) return;
    _markedSeen = true;
    unawaited(
      ref
          .read(v3SeenAllBillsPaidMonthsProvider.notifier)
          .markSeen(widget.data.milestoneKey),
    );
    widget.onDismissed?.call();
  }

  void _dismissPage() {
    _markSeenOnce();
    final nav = Navigator.maybeOf(context);
    if (nav != null && nav.canPop()) {
      nav.pop();
    }
  }

  Future<void> _handleSeeBills() async {
    _markSeenOnce();
    final onSeeBills = widget.onSeeBills;
    if (onSeeBills != null) {
      onSeeBills();
      return;
    }
    final nav = Navigator.maybeOf(context);
    if (nav == null) return;
    final rootContext = nav.context;
    // Leave this page. If the Bills page is already open underneath (the last
    // bill was ticked there) stay on it instead of stacking a second one.
    var billsAlreadyOpen = false;
    nav.popUntil((route) {
      if (route.settings.name == V3BillsPage.routeName) {
        billsAlreadyOpen = true;
        return true;
      }
      return route.isFirst;
    });
    if (billsAlreadyOpen || !rootContext.mounted) return;
    await V3BillsPage.push(
      rootContext,
      hasBottomNav: widget.hasBottomNav,
      onSelectNavPlace: widget.onSelectNavPlace,
    );
  }

  void _handleNavSelect(BuildContext context, V3NavPlace place) {
    _markSeenOnce();
    if (place == V3NavPlace.money) {
      ref.read(v3SelectedSpendMonthProvider.notifier).resetToCurrentMonth();
    }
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
    final insideShell =
        context.findAncestorWidgetOfExactType<V3Shell>() != null;
    final showStandaloneBottomNav = widget.hasBottomNav && !insideShell;

    final backShape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );
    final cardBody = data.cardBody;
    final buttonLabel = data.buttonLabel;
    final footnote = data.partnerFootnote;

    final scaffold = V3Scaffold(
      key: V3AllBillsPaidCelebrationPage.pageKey,
      hasBottomNav: widget.hasBottomNav,
      topPadding: headerTopPad,
      headerGap: V3Space.xl,
      bottomBar: showStandaloneBottomNav
          ? Semantics(
              sortKey: const OrdinalSortKey(20.0),
              container: true,
              explicitChildNodes: true,
              child: Builder(
                builder: (navCtx) => V3Nav(
                  selected: V3NavPlace.money,
                  onSelect: (place) => _handleNavSelect(navCtx, place),
                  onAdd: () => _handleNavAdd(navCtx),
                ),
              ),
            )
          : null,
      header: Semantics(
        sortKey: const OrdinalSortKey(1.0),
        container: true,
        explicitChildNodes: true,
        child: Align(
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
                key: V3AllBillsPaidCelebrationPage.backButtonKey,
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
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: V3Space.lg),
          // Note: the 200×200dp receipt-and-tick illustration slot (`486:16835`)
          // above `"ALL PAID"` is intentionally omitted (Phase 4 rule).
          Semantics(
            sortKey: const OrdinalSortKey(2.0),
            container: true,
            explicitChildNodes: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                V3InlineMonoText(
                  key: V3AllBillsPaidCelebrationPage.eyebrowKey,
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
                    data.title,
                    key: V3AllBillsPaidCelebrationPage.titleKey,
                    textAlign: TextAlign.center,
                    style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
                  ),
                ),
                const SizedBox(height: V3Space.sm),
                V3InlineMonoText(
                  key: V3AllBillsPaidCelebrationPage.proofLineKey,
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
          if (cardBody != null && buttonLabel != null) ...[
            const SizedBox(height: V3Space.pickerSectionTop),
            Semantics(
              sortKey: const OrdinalSortKey(3.0),
              container: true,
              explicitChildNodes: true,
              child: DecoratedBox(
                key: V3AllBillsPaidCelebrationPage.nextUpCardKey,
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
                        key: V3AllBillsPaidCelebrationPage.cardBodyKey,
                        text: cardBody,
                        proseStyle: V3Text.secondary.copyWith(
                          color: V3Colors.graphite,
                        ),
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
                            key: V3AllBillsPaidCelebrationPage
                                .seeBillsButtonKey,
                            label: buttonLabel,
                            size: V3ButtonSize.small,
                            onPressed: _handleSeeBills,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          if (footnote != null) ...[
            const SizedBox(height: V3Space.pickerGap),
            Semantics(
              sortKey: const OrdinalSortKey(4.0),
              container: true,
              child: Text(
                footnote,
                key: V3AllBillsPaidCelebrationPage.partnerFootnoteKey,
                textAlign: TextAlign.center,
                style: V3Text.small.copyWith(color: V3Colors.graphite),
              ),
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
