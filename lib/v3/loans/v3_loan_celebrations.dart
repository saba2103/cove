import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../features/app_shell.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../../features/profile/preferences_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../add/v3_add.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_due_maths.dart';
import '../commitments/commitment_providers.dart';
import '../commitments/loans_maths.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../home/v3_home_payday_reminder.dart';
import '../money/money_providers.dart';
import '../savings/saving_sheet_helpers.dart'
    show V3AddSavingDraft, V3SavingTab;
import '../savings/v3_saving_sheets.dart' show openAddSaving;
import '../shell/v3_shell.dart';
import '../spends/spend_providers.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_celebration_queue.dart';
import '../widgets/v3_widgets.dart';

// =============================================================================
// 1. FIFO ONCE-ONLY LOAN CELEBRATION PRESENTER (`V3.4j` items 4, 5 & 6)
// =============================================================================

/// Queues and presents [V3LoanClosedCelebrationPage] (`486:21137`) and
/// [V3LoanFreeCelebrationPage] (`486:23646`) strictly one at a time and at most
/// once per closed loan / loan-free milestone (`V3.4j` items 4 & 5,
/// `04-states-and-reminders.md:19-30`):
///
/// - When **zero** running loans remain (`remainingRunningLoans.isEmpty`),
///   presents [V3LoanFreeCelebrationPage] once.
/// - Otherwise (`remainingRunningLoans.isNotEmpty`), presents
///   [V3LoanClosedCelebrationPage] once for the closed loan (when closing
///   several loans together, shows **one** page for the loan with the biggest
///   freed monthly EMI and marks the whole batch seen).
abstract final class V3LoanCelebrationPresenter {
  /// `true` while any whole-page celebration is on screen or waiting.
  static bool get isPresenting => V3CelebrationQueue.isPresenting;

  static void resetTestState() => V3CelebrationQueue.resetTestState();

  /// Enqueues [task] onto the shared celebration FIFO queue
  /// ([V3CelebrationQueue]) so two celebrations never overlap on screen
  /// (`04-states-and-reminders.md` & `V3.4k` item 1).
  static Future<T> enqueue<T>(Future<T> Function() task) =>
      V3CelebrationQueue.enqueue<T>(task);

  /// Evaluates the household's freshly updated loan records after closing
  /// [closedLoanIds] (either via marking a loan's last EMI paid or via
  /// `"Mark N as closed"`) and pushes the appropriate celebration page once.
  ///
  /// Resolves to `true` when a celebration page was presented (and awaits its
  /// dismissal), or `false` when already seen / not eligible.
  static Future<bool> presentAfterLoanClose({
    required BuildContext context,
    required ProviderContainer container,
    required List<String> closedLoanIds,
    DateTime? closedOnOverride,
    bool hasBottomNav = true,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
    V3ToastHostState? toastHost,
  }) {
    if (closedLoanIds.isEmpty) return Future<bool>.value(false);

    return enqueue<bool>(() async {
      if (!context.mounted) return false;

      final seenClosed = await container
          .read(v3SeenLoanClosedIdsProvider.notifier)
          .ensureHydrated();
      final seenFree = await container
          .read(v3SeenLoanFreeKeysProvider.notifier)
          .ensureHydrated();
      if (!context.mounted) return false;

      final now = container.read(homeClockNowProvider);
      final tzOffset = container.read(homeTimeZoneOffsetProvider);
      final homeId = container.read(activeHomeIdProvider);
      final homeCreatorId = container.read(v3SafeActiveHomeCreatorIdProvider);
      final planStrategy = container.read(v3SelectedLoanPlanStrategyProvider);
      final header = container.read(v3HomeHeaderProvider);
      final hasPartner =
          container.read(activeHomeHasPartnerProvider) || header.partner != null;
      final partnerProfile = container.read(partnerProfileProvider);
      final headerPartner = header.partner?.name.trim() ?? '';
      final profilePartner = partnerProfile.displayName.trim();
      final partnerName = headerPartner.isNotEmpty
          ? headerPartner
          : (profilePartner.isNotEmpty ? profilePartner : 'Ancy');
      final currencySymbol = container.read(currencyPreferenceProvider).symbol;
      final hasGoals = container.read(v3HasSavingsGoalsProvider);

      // Read fresh rows directly from SQLite when available so stream lag never
      // causes stale pre-close counts; fall back to provider snapshots in Fake-DB tests.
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

      final allLoanItems = <LoanSummaryItem>[];
      for (final s in subs) {
        final item = computeLoanSummaryItem(
          subscription: s,
          payments: payments,
          now: now,
          timeZoneOffset: tzOffset,
          homeCreatorId: homeCreatorId,
        );
        if (item != null) {
          allLoanItems.add(item);
        }
      }

      final runningLoans =
          allLoanItems.where((l) => l.isRunning).toList(growable: false);
      final closedSet = closedLoanIds.toSet();
      final batchClosedLoans = allLoanItems
          .where((l) => closedSet.contains(l.subscription.id))
          .toList(growable: false);

      final effectiveDate = closedOnOverride ??
          resolveCommitmentToday(now, timeZoneOffset: tzOffset);
      final closedMonthKey = formatCommitmentMonthKey(effectiveDate);

      // Case 1: Last running loan(s) closed -> Loan-free (`486:23646`)!
      if (runningLoans.isEmpty && allLoanItems.isNotEmpty) {
        final freeData = computeLoanFreeCelebrationData(
          allHouseholdLoans: allLoanItems,
          closedMonth: closedMonthKey,
          hasGoals: hasGoals,
          hasPartner: hasPartner,
          partnerName: partnerName,
          currencySymbol: currencySymbol,
        );
        if (freeData == null || seenFree.contains(freeData.milestoneKey)) {
          return false;
        }
        await container
            .read(v3SeenLoanFreeKeysProvider.notifier)
            .markSeen(freeData.milestoneKey);
        await container
            .read(v3SeenLoanClosedIdsProvider.notifier)
            .markAllSeen(closedLoanIds);
        await container
            .read(v3LoanPlanRolledClosedEmiProvider.notifier)
            .setRolledEmi(0.0);
        if (!context.mounted) return false;

        await V3LoanFreeCelebrationPage.push(
          context,
          data: freeData,
          hasBottomNav: hasBottomNav,
          onSelectNavPlace: onSelectNavPlace,
        );
        return true;
      }

      // Case 2: At least one running loan remains -> Loan closed (`486:21137`)!
      final unseenBatch = batchClosedLoans
          .where((l) => !seenClosed.contains(l.subscription.id))
          .toList(growable: false);
      if (unseenBatch.isEmpty || runningLoans.isEmpty) {
        return false;
      }

      final closedData = computeLoanClosedCelebrationData(
        closedLoans: unseenBatch,
        remainingRunningLoans: runningLoans,
        closedMonth: closedMonthKey,
        planStrategy: planStrategy,
        currencySymbol: currencySymbol,
      );
      if (closedData == null) return false;

      // Mark every loan in this close action seen so closing 3 together shows
      // strictly ONE celebration page (`V3.4j` item 4).
      await container
          .read(v3SeenLoanClosedIdsProvider.notifier)
          .markAllSeen(closedData.allBatchClosedIds);
      if (!context.mounted) return false;

      await V3LoanClosedCelebrationPage.push(
        context,
        data: closedData,
        hasBottomNav: hasBottomNav,
        toastHost: toastHost,
        onSelectNavPlace: onSelectNavPlace,
      );
      return true;
    });
  }
}

// =============================================================================
// 2. `"LOAN CLOSED"` WHOLE-PAGE CELEBRATION (`V3.4j` item 4, Figma `486:21137`)
// =============================================================================

/// `"Loan closed"` silent whole-page celebration (`V3.4j` item 4; Figma
/// `486:21137` `Cove · Loans · Loan closed (a whole page)` & `wave1.js:77-96`):
///
/// - `"LOAN CLOSED · DEC ’26"` (`[V3Colors.goodTextOnBg]`)
/// - `"<Name> is done"` (`[V3Text.pageTitle]`)
/// - `"12 of 12 EMIs paid. ₹3,974 a month is free now."`
/// - White card `"Put it on the next loan?"` with
///   `"Merchant loan closes 3 months sooner. Same money, one loan fewer."`,
///   burnt `"Put it on Merchant loan"`, and outlined `"Keep it free"`.
/// - `"18 loans left"` below the card.
/// - **Illustration slot (`486:21142`, `200×200dp` isometric bank art) is
///   intentionally omitted** (`V3.4j` item 6 & Phase 4 rule).
/// - Silent: no sound, no extra haptics beyond standard button tap, and
///   zero-duration route transition when Reduce Motion is enabled.
/// - `"Put it on <NextLoan>"` updates [v3LoanPlanRolledClosedEmiProvider]
///   (plan setting only — zero SQLite or sync outbox record changes!).
class V3LoanClosedCelebrationPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey =
      ValueKey<String>('v3_loan_closed_celebration_page');
  static const ValueKey<String> backButtonKey =
      ValueKey<String>('v3_loan_closed_back_button');
  static const ValueKey<String> eyebrowKey =
      ValueKey<String>('v3_loan_closed_eyebrow');
  static const ValueKey<String> titleKey =
      ValueKey<String>('v3_loan_closed_title');
  static const ValueKey<String> proofLineKey =
      ValueKey<String>('v3_loan_closed_proof_line');
  static const ValueKey<String> nextLoanCardKey =
      ValueKey<String>('v3_loan_closed_next_loan_card');
  static const ValueKey<String> cardBodyKey =
      ValueKey<String>('v3_loan_closed_card_body');
  static const ValueKey<String> putItOnButtonKey =
      ValueKey<String>('v3_loan_closed_put_it_on_button');
  static const ValueKey<String> keepItFreeButtonKey =
      ValueKey<String>('v3_loan_closed_keep_it_free_button');
  static const ValueKey<String> remainingLoansKey =
      ValueKey<String>('v3_loan_closed_remaining_loans');

  final LoanClosedCelebrationData data;
  final bool hasBottomNav;
  final V3ToastHostState? toastHost;
  final VoidCallback? onPutItOnNextLoan;
  final VoidCallback? onKeepItFree;
  final VoidCallback? onDismissed;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3LoanClosedCelebrationPage({
    super.key,
    required this.data,
    this.hasBottomNav = true,
    this.toastHost,
    this.onPutItOnNextLoan,
    this.onKeepItFree,
    this.onDismissed,
    this.onSelectNavPlace,
  });

  static Future<bool> push(
    BuildContext context, {
    required LoanClosedCelebrationData data,
    bool hasBottomNav = true,
    V3ToastHostState? toastHost,
    VoidCallback? onPutItOnNextLoan,
    VoidCallback? onKeepItFree,
    VoidCallback? onDismissed,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) async {
    final resolvedHost = toastHost ?? V3ToastHost.maybeOf(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    bool? didRoll;
    if (reduceMotion) {
      didRoll = await Navigator.of(context).push<bool>(
        PageRouteBuilder<bool>(
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (_, _, _) => V3LoanClosedCelebrationPage(
            data: data,
            hasBottomNav: hasBottomNav,
            toastHost: resolvedHost,
            onPutItOnNextLoan: onPutItOnNextLoan,
            onKeepItFree: onKeepItFree,
            onDismissed: onDismissed,
            onSelectNavPlace: onSelectNavPlace,
          ),
        ),
      );
    } else {
      didRoll = await Navigator.of(context).push<bool>(
        CupertinoPageRoute<bool>(
          builder: (_) => V3LoanClosedCelebrationPage(
            data: data,
            hasBottomNav: hasBottomNav,
            toastHost: resolvedHost,
            onPutItOnNextLoan: onPutItOnNextLoan,
            onKeepItFree: onKeepItFree,
            onDismissed: onDismissed,
            onSelectNavPlace: onSelectNavPlace,
          ),
        ),
      );
    }
    return didRoll ?? false;
  }

  @override
  ConsumerState<V3LoanClosedCelebrationPage> createState() =>
      _V3LoanClosedCelebrationPageState();
}

class _V3LoanClosedCelebrationPageState
    extends ConsumerState<V3LoanClosedCelebrationPage> {
  bool _markedSeen = false;

  void _markSeenOnce() {
    if (_markedSeen) return;
    _markedSeen = true;
    unawaited(
      ref
          .read(v3SeenLoanClosedIdsProvider.notifier)
          .markAllSeen(widget.data.allBatchClosedIds),
    );
    widget.onDismissed?.call();
  }

  void _dismissKeepFree() {
    _markSeenOnce();
    widget.onKeepItFree?.call();
    final nav = Navigator.maybeOf(context);
    if (nav != null && nav.canPop()) {
      nav.pop(false);
    }
  }

  Future<void> _handlePutItOnNextLoan() async {
    _markSeenOnce();
    final delta = widget.data.batchFreedMonthlyEmi;
    final rolledNotifier = ref.read(v3LoanPlanRolledClosedEmiProvider.notifier);
    await rolledNotifier.addRolledEmi(delta);
    if (!mounted) return;
    widget.onPutItOnNextLoan?.call();

    final host = widget.toastHost ?? V3ToastHost.maybeOf(context);
    final nav = Navigator.maybeOf(context);
    if (nav != null && nav.canPop()) {
      nav.pop(true);
    }
    host?.show(
      CoveToastEntry(
        message: 'Rolled over. One loan fewer, sooner',
        undoLabel: 'Undo',
        onUndo: () {
          unawaited(rolledNotifier.subtractRolledEmi(delta));
        },
      ),
    );
  }

  void _handleNavSelect(BuildContext context, V3NavPlace place) {
    _markSeenOnce();
    if (place == V3NavPlace.money) {
      ref.read(v3SelectedSpendMonthProvider.notifier).resetToCurrentMonth();
    }
    final nav = Navigator.maybeOf(context);
    if (nav != null && nav.canPop()) {
      nav.pop(false);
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

    final scaffold = V3Scaffold(
      key: V3LoanClosedCelebrationPage.pageKey,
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
            onTap: _dismissKeepFree,
            excludeSemantics: true,
            child: Material(
              color: Colors.transparent,
              shape: backShape,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: V3LoanClosedCelebrationPage.backButtonKey,
                customBorder: backShape,
                onTap: _dismissKeepFree,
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
          // Note: the 200×200dp isometric bank illustration slot (`486:21142`)
          // above `"LOAN CLOSED"` is intentionally omitted (`V3.4j` item 6).
          Semantics(
            sortKey: const OrdinalSortKey(2.0),
            container: true,
            explicitChildNodes: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                V3InlineMonoText(
                  key: V3LoanClosedCelebrationPage.eyebrowKey,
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
                  child: V3InlineMonoText(
                    key: V3LoanClosedCelebrationPage.titleKey,
                    text: data.title,
                    textAlign: TextAlign.center,
                    proseStyle: V3Text.pageTitle.copyWith(color: V3Colors.ink),
                    monoStyle: V3Text.monoWidget.copyWith(
                      fontWeight: FontWeight.w700,
                      color: V3Colors.ink,
                    ),
                  ),
                ),
                const SizedBox(height: V3Space.sm),
                V3InlineMonoText(
                  key: V3LoanClosedCelebrationPage.proofLineKey,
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
          const SizedBox(height: V3Space.pickerSectionTop),
          Semantics(
            sortKey: const OrdinalSortKey(3.0),
            container: true,
            explicitChildNodes: true,
            child: DecoratedBox(
              key: V3LoanClosedCelebrationPage.nextLoanCardKey,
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
                      key: V3LoanClosedCelebrationPage.cardBodyKey,
                      text: data.cardBody,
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
                          key: V3LoanClosedCelebrationPage.putItOnButtonKey,
                          label: data.putItOnButtonLabel,
                          monoFigures: true,
                          size: V3ButtonSize.small,
                          onPressed: _handlePutItOnNextLoan,
                        ),
                        V3Button.secondary(
                          key: V3LoanClosedCelebrationPage.keepItFreeButtonKey,
                          label: data.keepItFreeButtonLabel,
                          size: V3ButtonSize.small,
                          outlined: true,
                          onPressed: _dismissKeepFree,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: V3Space.pickerGap),
          Semantics(
            sortKey: const OrdinalSortKey(4.0),
            container: true,
            child: V3InlineMonoText(
              key: V3LoanClosedCelebrationPage.remainingLoansKey,
              text: data.remainingLoansLabel,
              textAlign: TextAlign.center,
              proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
              monoStyle: V3Text.monoSmall.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.graphite,
              ),
            ),
          ),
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

// =============================================================================
// 3. `"LOAN-FREE"` WHOLE-PAGE CELEBRATION (`V3.4j` item 5, Figma `486:23646`)
// =============================================================================

/// `"Loan-free"` silent whole-page celebration (`V3.4j` item 5; Figma
/// `486:23646` `Cove · Loans · Celebration · Loan-free` & `wave3.js:6-11`):
///
/// - `"LOAN-FREE · AUG 2029"` (`[V3Colors.goodTextOnBg]`)
/// - `"You’re loan-free"` (`[V3Text.pageTitle]`)
/// - `"All 19 loans paid off. ₹1,39,310 a month is yours again."`
/// - When savings goals exist ([v3HasSavingsGoalsProvider], `V3.6i` item 5),
///   renders the white `"Give it a job"` card (`"Put half, ₹69,655, into
///   savings. In five years that’s about ₹51.2L."`, burnt `"Save half"`
///   opening the SIP sheet prefilled with half the freed EMI (nothing is saved
///   until the person saves it), and outlined `"Decide on payday"` setting the
///   payday `"Give it a job"` reminder). When no
///   goals exist yet (`hasGoals == false`), the `"Give it a job"` action card is
///   left out cleanly (`V3.4j` item 5).
/// - `"Ancy sees this too."` when `hasPartner` is `true`.
/// - **Illustration slot (`486:23651`, `200×200dp` isometric bank art) is
///   intentionally omitted** (`V3.4j` item 6 & Phase 4 rule).
class V3LoanFreeCelebrationPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey =
      ValueKey<String>('v3_loan_free_celebration_page');
  static const ValueKey<String> backButtonKey =
      ValueKey<String>('v3_loan_free_back_button');
  static const ValueKey<String> eyebrowKey =
      ValueKey<String>('v3_loan_free_eyebrow');
  static const ValueKey<String> titleKey =
      ValueKey<String>('v3_loan_free_title');
  static const ValueKey<String> proofLineKey =
      ValueKey<String>('v3_loan_free_proof_line');
  static const ValueKey<String> giveItAJobCardKey =
      ValueKey<String>('v3_loan_free_give_it_a_job_card');
  static const ValueKey<String> cardBodyKey =
      ValueKey<String>('v3_loan_free_card_body');
  static const ValueKey<String> saveHalfButtonKey =
      ValueKey<String>('v3_loan_free_save_half_button');
  static const ValueKey<String> decideOnPaydayButtonKey =
      ValueKey<String>('v3_loan_free_decide_on_payday_button');
  static const ValueKey<String> partnerFootnoteKey =
      ValueKey<String>('v3_loan_free_partner_footnote');

  final LoanFreeCelebrationData data;
  final bool hasBottomNav;
  final VoidCallback? onSaveHalf;
  final VoidCallback? onDecideOnPayday;
  final VoidCallback? onDismissed;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3LoanFreeCelebrationPage({
    super.key,
    required this.data,
    this.hasBottomNav = true,
    this.onSaveHalf,
    this.onDecideOnPayday,
    this.onDismissed,
    this.onSelectNavPlace,
  });

  static Future<void> push(
    BuildContext context, {
    required LoanFreeCelebrationData data,
    bool hasBottomNav = true,
    VoidCallback? onSaveHalf,
    VoidCallback? onDecideOnPayday,
    VoidCallback? onDismissed,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      return Navigator.of(context).push<void>(
        PageRouteBuilder<void>(
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (_, _, _) => V3LoanFreeCelebrationPage(
            data: data,
            hasBottomNav: hasBottomNav,
            onSaveHalf: onSaveHalf,
            onDecideOnPayday: onDecideOnPayday,
            onDismissed: onDismissed,
            onSelectNavPlace: onSelectNavPlace,
          ),
        ),
      );
    }
    return Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        builder: (_) => V3LoanFreeCelebrationPage(
          data: data,
          hasBottomNav: hasBottomNav,
          onSaveHalf: onSaveHalf,
          onDecideOnPayday: onDecideOnPayday,
          onDismissed: onDismissed,
          onSelectNavPlace: onSelectNavPlace,
        ),
      ),
    );
  }

  @override
  ConsumerState<V3LoanFreeCelebrationPage> createState() =>
      _V3LoanFreeCelebrationPageState();
}

class _V3LoanFreeCelebrationPageState
    extends ConsumerState<V3LoanFreeCelebrationPage> {
  bool _markedSeen = false;

  void _markSeenOnce() {
    if (_markedSeen) return;
    _markedSeen = true;
    unawaited(
      ref
          .read(v3SeenLoanFreeKeysProvider.notifier)
          .markSeen(widget.data.milestoneKey),
    );
    widget.onDismissed?.call();
  }

  void _dismissPage({bool isDecideOnPayday = false}) {
    _markSeenOnce();
    if (isDecideOnPayday) {
      if (widget.onDecideOnPayday != null) {
        widget.onDecideOnPayday!.call();
      } else {
        unawaited(syncPaydayGiveItAJobReminder(ref));
      }
    }
    final nav = Navigator.maybeOf(context);
    if (nav != null && nav.canPop()) {
      nav.pop();
    }
  }

  Future<void> _handleSaveHalf() async {
    _markSeenOnce();
    if (widget.onSaveHalf != null) {
      widget.onSaveHalf!();
      return;
    }
    final nav = Navigator.maybeOf(context);
    final rootCtx = nav?.context ?? context;
    if (nav != null && nav.canPop()) {
      nav.pop();
    }
    if (rootCtx.mounted) {
      await openAddSaving(
        rootCtx,
        tab: V3SavingTab.sip,
        initialDraft: V3AddSavingDraft(
          rawAmount: widget.data.halfMonthlyAmount.round().toString(),
        ),
      );
    }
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

    final scaffold = V3Scaffold(
      key: V3LoanFreeCelebrationPage.pageKey,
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
                key: V3LoanFreeCelebrationPage.backButtonKey,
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
          // Note: the 200×200dp isometric bank illustration slot (`486:23651`)
          // above `"LOAN-FREE"` is intentionally omitted (`V3.4j` item 6).
          Semantics(
            sortKey: const OrdinalSortKey(2.0),
            container: true,
            explicitChildNodes: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                V3InlineMonoText(
                  key: V3LoanFreeCelebrationPage.eyebrowKey,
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
                    key: V3LoanFreeCelebrationPage.titleKey,
                    textAlign: TextAlign.center,
                    style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
                  ),
                ),
                const SizedBox(height: V3Space.sm),
                V3InlineMonoText(
                  key: V3LoanFreeCelebrationPage.proofLineKey,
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
          if (data.hasGoals) ...[
            const SizedBox(height: V3Space.pickerSectionTop),
            Semantics(
              sortKey: const OrdinalSortKey(3.0),
              container: true,
              explicitChildNodes: true,
              child: DecoratedBox(
                key: V3LoanFreeCelebrationPage.giveItAJobCardKey,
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
                        key: V3LoanFreeCelebrationPage.cardBodyKey,
                        text: data.cardBody,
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
                            key: V3LoanFreeCelebrationPage.saveHalfButtonKey,
                            label: data.saveHalfButtonLabel,
                            size: V3ButtonSize.small,
                            onPressed: _handleSaveHalf,
                          ),
                          V3Button.secondary(
                            key: V3LoanFreeCelebrationPage
                                .decideOnPaydayButtonKey,
                            label: data.decideOnPaydayButtonLabel,
                            size: V3ButtonSize.small,
                            outlined: true,
                            onPressed: () =>
                                _dismissPage(isDecideOnPayday: true),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          if (data.partnerFootnote != null) ...[
            const SizedBox(height: V3Space.pickerGap),
            Semantics(
              sortKey: const OrdinalSortKey(4.0),
              container: true,
              child: Text(
                data.partnerFootnote!,
                key: V3LoanFreeCelebrationPage.partnerFootnoteKey,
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
