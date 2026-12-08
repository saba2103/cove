import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../commitments/v3_who_pays_tiles.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../features/app_shell.dart';
import '../../features/subscriptions/subscription_controller.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/db/app_database.dart';
import '../add/v3_add.dart';
import '../commitments/bills_maths.dart';
import '../commitments/commitment_backfill.dart';
import '../commitments/commitment_data.dart';
import '../commitments/commitment_due_maths.dart';
import '../commitments/commitment_providers.dart';
import '../commitments/v3_did_you_pay_sheet.dart';
import '../home/home_headline.dart';
import '../home/v3_home_actions.dart';
import '../home/v3_home_data.dart';
import '../home/widgets/missed_payment_card.dart';
import '../shell/v3_shell.dart';
import '../spends/spend_maths.dart';
import '../spends/spend_providers.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_day_one.dart';
import '../view/v3_view_pill.dart';
import '../view/v3_view_scope.dart';
import '../widgets/v3_widgets.dart';
import 'v3_bill_item_sheet.dart';
import 'v3_bill_sheets.dart';

/// Cove v3 Bills page (`V3.4c`; Figma `486:16726` `Cove · Spends · Bills`,
/// `486:16830` `All bills paid` celebration link target, `486:35677` Money
/// Day-one onboarding pattern, and `docs/cove-v2-handoff/03-prototype/src/{wave1.js,wave4.js,charts.js}`):
///
/// - **Header (`486:16727`)**: `<` back button, `"Bills"` ([V3Text.pageTitle]),
///   `"₹1,45,907 a month"`, round `40×40dp` white `+` button (`48×48dp` target;
///   opens add-bill sheet from `V3.4d`, with a `kDebugMode`-only stub until
///   `V3.4d` lands), and `36dp` solid filter chips `"All 22"`,
///   `"Monthly bills 17"`, `"Subscriptions 5"` with counts in `SpaceMonoCove`.
///   No month pill appears on this page (`V3.4c` item 5).
/// - **`"LEFT IN <MONTH>"` + Day-dot Calendar (`486:16746` .. `486:16751`)**:
///   `"1 OF 22 TO GO"`, full Indian-grouped hero amount in [V3Colors.burnt] when
///   something is left (and [V3Colors.ink] when `₹0`), dynamic subline
///   (`"Car insurance tomorrow, then October is done."`), `M T W T F S S`
///   day-dot grid (black filled dot with white date for paid bill days, small
///   grey dot for days with no bill, burnt outline for today, white-filled
///   burnt-outlined circle with burnt date for unpaid due days), `"21 of 22 paid"`,
///   and `"Car insurance, tomorrow"` (`"tomorrow"` / `"today"` in burnt, or
///   `"All paid"` in green).
/// - **One Nudge at a Time (`486:16752`, `V3.4c` item 3 & `04-states-and-reminders.md`)**:
///   - When a by-you bill is missed, shows [V3MissedPaymentCard] on top and
///     suppresses `"Still using?"`.
///   - When any household payment is missed (including a missed loan EMI on
///     Home/Loans), `"Still using?"` is suppressed so two nudges never appear
///     together.
///   - Otherwise, when `V3.4b` surfaces a due subscription check, renders the
///     white `"Still using <Name>?"` card (`"Keep it"` burnt writing
///     `lastCheckedAt` with Undo, `"Cancel it"` invoking the existing
///     [SubscriptionController.cancelSubscription] flow with Undo).
/// - **`"Still to go"` (`486:16759`)**: dated groups (`"22 OCT · TOMORROW"`,
///   burnt for today and tomorrow), rows with title, category (`" · by you"`
///   when manual and the other person is not the sole payer, plus inline burnt
///   price-change tag when present), and full mono amount. Tapping opens the
///   bill's detail sheet (`V3.4d`).
/// - **`"Paid in <Month>"` (`486:16767`)**: month paid total on the right,
///   reverse-chronological date groups (`"20 OCT · PAID"` with `"PAID"` in
///   [V3Colors.goodTextOnBg] and day sum when `> 1` bill shares a day), showing
///   up to `3` date groups initially with the full-width white `"All N paid"`
///   button expanding the rest.
/// - **`"Yearly, set aside monthly"` (`486:16794`)**: `"₹4,250 a month"`,
///   `"Cove puts a little aside each month, so the big ones are ready."`, and
///   one row per annual commitment with yearly amount, monthly share,
///   `"Ready by <Mon>"` (green when on track `>= 70%`, graphite while filling),
///   and `6dp` progress bar (green fill on grey track).
/// - **Day one (`wave4.js:13` & `486:35677`)**: `<` back + `"Bills"`,
///   `"Every bill, never late"`, `"Add them once. Cove reminds you before each one."`,
///   `"START HERE"` (`01` `"Add a monthly bill"`, `02` `"Add a subscription"`),
///   and `"Bills stay out of your spends budget."`, with zero illustration or
///   isometric artwork (`Phase 4` rule).
class V3BillsPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_bills_page');
  static const ValueKey<String> backButtonKey =
      ValueKey<String>('v3_bills_back_button');
  static const ValueKey<String> headerAddButtonKey =
      ValueKey<String>('v3_bills_header_add_button');
  /// A joint row's "Half of ₹9,000" sub-line in a person's view (`V3.15d`).
  static ValueKey<String> rowPartKey(String id) =>
      ValueKey<String>('v3_bills_row_part_$id');

  static const ValueKey<String> monthlyTotalLabelKey =
      ValueKey<String>('v3_bills_monthly_total_label');
  static const ValueKey<String> filterChipsRowKey =
      ValueKey<String>('v3_bills_filter_chips');
  static const ValueKey<String> heroSectionKey =
      ValueKey<String>('v3_bills_hero_section');
  static const ValueKey<String> heroAmountKey =
      ValueKey<String>('v3_bills_hero_amount');
  static const ValueKey<String> calendarKey =
      ValueKey<String>('v3_bills_day_dot_calendar');
  static const ValueKey<String> missedBillSlotKey =
      ValueKey<String>('v3_bills_missed_payment_slot');
  static const ValueKey<String> stillUsingCardKey =
      ValueKey<String>('v3_bills_still_using_card');
  static const ValueKey<String> stillUsingKeepButtonKey =
      ValueKey<String>('v3_bills_still_using_keep_button');
  static const ValueKey<String> stillUsingCancelButtonKey =
      ValueKey<String>('v3_bills_still_using_cancel_button');
  static const ValueKey<String> stillToGoSectionKey =
      ValueKey<String>('v3_bills_still_to_go_section');
  static const ValueKey<String> paidSectionKey =
      ValueKey<String>('v3_bills_paid_section');
  static const ValueKey<String> expandAllPaidButtonKey =
      ValueKey<String>('v3_bills_expand_all_paid_button');
  static const ValueKey<String> yearlySectionKey =
      ValueKey<String>('v3_bills_yearly_section');

  /// `Skipped in <Month>` (`V3.16a`, change 21).
  static const ValueKey<String> skippedSectionKey =
      ValueKey<String>('v3_bills_skipped_section');
  static ValueKey<String> skippedUndoKey(String subscriptionId) =>
      ValueKey<String>('v3_bills_skipped_undo_$subscriptionId');
  static const ValueKey<String> dayOneBodyKey =
      ValueKey<String>('v3_bills_day_one_body');
  static const ValueKey<String> addBillDebugStubSheetKey =
      ValueKey<String>('v3_bills_add_stub_sheet');
  static const ValueKey<String> billDetailDebugStubSheetKey =
      ValueKey<String>('v3_bills_detail_stub_sheet');

  static ValueKey<String> tabChipKey(BillsTabFilter tab) =>
      ValueKey<String>('v3_bills_tab_${tab.name}');

  static ValueKey<String> stillToGoDayHeaderKey(int day) =>
      ValueKey<String>('v3_bills_still_to_go_day_$day');

  static ValueKey<String> paidDayHeaderKey(int day) =>
      ValueKey<String>('v3_bills_paid_day_$day');

  static ValueKey<String> billRowKey(String subscriptionId) =>
      ValueKey<String>('v3_bills_row_$subscriptionId');

  static ValueKey<String> yearlyRowKey(String subscriptionId) =>
      ValueKey<String>('v3_bills_yearly_row_$subscriptionId');

  static ValueKey<String> yearlyProgressBarKey(String subscriptionId) =>
      ValueKey<String>('v3_bills_yearly_bar_$subscriptionId');

  static ValueKey<String> dayOneStepKey(int stepNumber) =>
      ValueKey<String>('v3_bills_day_one_step_$stepNumber');

  static ValueKey<String> calendarCellKey(int day) =>
      ValueKey<String>('v3_bills_cal_day_$day');

  final ScrollController? scrollController;
  final String? monthOverride;
  final bool hasBottomNav;
  final bool? isDebugBuildOverride;
  final ValueChanged<CommitmentKind>? onOpenAddBill;
  final ValueChanged<LocalSubscription>? onOpenBillDetail;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  /// Opened from Home's missed stack (`V3.12k`): scroll to this bill and mark
  /// it for [focusGlowDuration] with a `paper` glow that fades.
  final String? focusSubscriptionId;

  const V3BillsPage({
    super.key,
    this.scrollController,
    this.monthOverride,
    this.hasBottomNav = true,
    this.isDebugBuildOverride,
    this.onOpenAddBill,
    this.onOpenBillDetail,
    this.onSelectNavPlace,
    this.focusSubscriptionId,
  });

  static const ValueKey<String> focusGlowKey =
      ValueKey<String>('v3_bills_focus_glow');

  /// How long the opened bill stays marked (prototype `.row.flash`, 2.4 s).
  static const Duration focusGlowDuration = Duration(milliseconds: 2400);

  /// Wait for the push to settle before scrolling (prototype: 380 ms).
  static const Duration focusDelay = Duration(milliseconds: 380);

  /// Default route name of a pushed [V3BillsPage], so the "All bills paid"
  /// celebration can tell when the Bills page is already open underneath it.
  static const String routeName = '/v3/bills';

  /// Pushes [V3BillsPage] via [CupertinoPageRoute] so `<` back, Android/system
  /// Back, horizontal edge swipe-back, and [V3Nav] tab transitions all work.
  static Future<void> push(
    BuildContext context, {
    String? monthOverride,
    String? routeName,
    bool hasBottomNav = true,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
    String? focusSubscriptionId,
  }) {
    return Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        settings: RouteSettings(name: routeName ?? V3BillsPage.routeName),
        builder: (_) => V3BillsPage(
          monthOverride: monthOverride,
          hasBottomNav: hasBottomNav,
          onSelectNavPlace: onSelectNavPlace,
          focusSubscriptionId: focusSubscriptionId,
        ),
      ),
    );
  }

  @override
  ConsumerState<V3BillsPage> createState() => _V3BillsPageState();
}

class _V3BillsPageState extends ConsumerState<V3BillsPage>
    with SingleTickerProviderStateMixin {
  static const int _kCollapsedPaidGroupLimit = 3;

  final GlobalKey _focusRowKey = GlobalKey();
  late final AnimationController _focusGlow;
  Timer? _focusTimer;

  @override
  void initState() {
    super.initState();
    _focusGlow = AnimationController(
      vsync: this,
      duration: V3BillsPage.focusGlowDuration,
    );
    if (widget.focusSubscriptionId == null) return;
    if (ref.read(v3SelectedBillsTabProvider) != BillsTabFilter.all) {
      Future<void>.microtask(() {
        if (mounted) {
          ref
              .read(v3SelectedBillsTabProvider.notifier)
              .select(BillsTabFilter.all);
        }
      });
    }
    _focusTimer = Timer(V3BillsPage.focusDelay, _runFocus);
  }

  void _runFocus() {
    if (!mounted) return;
    final rowContext = _focusRowKey.currentContext;
    if (rowContext == null) return;
    final reduce = MediaQuery.disableAnimationsOf(context);
    unawaited(
      Scrollable.ensureVisible(
        rowContext,
        alignment: 0.5,
        duration: reduce ? Duration.zero : V3Motion.sheet,
        curve: V3Motion.easing,
      ),
    );
    unawaited(_focusGlow.forward(from: 0.0));
  }

  final GlobalKey<V3ToastHostState> _localToastHostKey =
      GlobalKey<V3ToastHostState>();
  final ScrollController _fallbackScrollController = ScrollController();
  bool _paidExpanded = false;

  ScrollController get _effectiveScrollController =>
      widget.scrollController ?? _fallbackScrollController;

  @override
  void dispose() {
    _focusTimer?.cancel();
    _focusGlow.dispose();
    _fallbackScrollController.dispose();
    super.dispose();
  }

  void _scrollToTop(BuildContext context) {
    final controller = _effectiveScrollController;
    if (!controller.hasClients || controller.offset <= 0.0) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      controller.jumpTo(0.0);
    } else {
      controller.animateTo(
        0.0,
        duration: V3Motion.quick,
        curve: V3Motion.easing,
      );
    }
  }

  void _handleNavSelect(BuildContext context, V3NavPlace place) {
    if (place == V3NavPlace.money) {
      ref.read(v3SelectedSpendMonthProvider.notifier).resetToCurrentMonth();
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).maybePop();
      } else {
        _scrollToTop(context);
        widget.onSelectNavPlace?.call(place);
      }
      return;
    }
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).popUntil((route) => route.isFirst);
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
    final now = ref.homeNow();
    await V3AddFlow.show(
      context,
      anchor: now,
    );
  }

  Future<void> _handleOpenAddBill(
    BuildContext context, {
    required CommitmentKind kind,
  }) async {
    if (widget.onOpenAddBill != null) {
      widget.onOpenAddBill!(kind);
      return;
    }
    final toastHost =
        V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState;
    await openAddBill(
      context,
      kind: kind,
      toastHost: toastHost,
    );
  }

  Future<void> _handleOpenBillDetail(
    BuildContext context,
    LocalSubscription subscription,
  ) async {
    if (widget.onOpenBillDetail != null) {
      widget.onOpenBillDetail!(subscription);
      return;
    }
    // V3.14d: the bill opens as its item sheet over Bills (view first).
    await V3BillItem.open(context, subscription.id, fallback: subscription);
  }

  Future<void> _handleKeepSubscription(
    BuildContext context,
    SubscriptionStillUsingNudge nudge,
  ) async {
    final now = ref.homeNow();
    final tzOffset = ref.read(homeTimeZoneOffsetProvider);
    final today = resolveCommitmentToday(now, timeZoneOffset: tzOffset);
    final nextCheckDate = computeNextStillUsingCheckDate(today);
    final nextMonthName = fullSpendMonthName(nextCheckDate.month);

    final result = await ref
        .read(commitmentsControllerProvider)
        .keepSubscriptionChecked(
          id: nudge.subscription.id,
          nowOverride: now,
        );

    if (!context.mounted) return;
    _showToast(
      context,
      message: 'Kept. Cove asks again in $nextMonthName',
      onUndo: result.undo,
    );
  }

  Future<void> _handleCancelSubscription(
    BuildContext context,
    SubscriptionStillUsingNudge nudge,
  ) async {
    final sub = nudge.subscription;
    final subController = ref.read(subscriptionControllerProvider);
    await subController.cancelSubscription(
      sub.id,
      isPrivate: sub.isPrivate,
    );

    if (!context.mounted) return;
    _showToast(
      context,
      message: 'Cancel it with ${sub.name}, then Cove stops counting it',
      onUndo: () => subController.reactivateSubscription(
        sub.id,
        isPrivate: sub.isPrivate,
      ),
    );
  }

  Future<void> _handleMarkMissedBillPaid(
    BuildContext context,
    CommitmentEvaluatedItem missedItem, {
    required int additionalCount,
  }) async {
    final toastHost =
        V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState;
    await openDidYouPaySheet(
      context,
      subscription: missedItem.subscription,
      dueOn: missedItem.dueOn,
      additionalMissedCount: additionalCount,
      toastHost: toastHost,
    );
  }

  // NO-FRAME: the Skipped list's Undo and its toast (V3.16a); the frames
  // show Undo only in the skip toast. Words PROPOSED.
  Future<void> _handleUndoSkip(BuildContext context, BillMonthItem item) async {
    final dueOn = item.resolution.dueOn;
    if (dueOn == null) return;
    await ref
        .read(commitmentsControllerProvider)
        .undoSkipCommitmentMonth(
          id: item.subscription.id,
          dueOn: dueOn,
          nowOverride: ref.homeNow(),
        );
    if (!context.mounted) return;
    _showToast(
      context,
      message:
          '${item.subscription.name} is back in ${fullSpendMonthName(item.dueDate.month)}',
    );
  }

  void _showToast(
    BuildContext context, {
    required String message,
    FutureOr<void> Function()? onUndo,
  }) {
    final host =
        V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState;
    if (host != null) {
      host.show(
        CoveToastEntry(
          message: message,
          undoLabel: 'Undo',
          onUndo: onUndo == null
              ? null
              : () {
                  unawaited(Future<void>.sync(onUndo));
                },
        ),
      );
      return;
    }
    showV3OrLegacyUndoToast(
      context,
      message: message,
      onUndo: onUndo,
    );
  }

  BillsOverviewSummary _watchOverview() {
    if (widget.monthOverride == null) {
      return ref.watch(v3CurrentBillsPageOverviewProvider);
    }
    final subscriptions = ref.watch(v3FilteredSubscriptionsProvider);
    final payments = ref.watch(v3FilteredCommitmentPaymentsProvider);
    final now = ref.watch(homeClockNowProvider);
    final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
    final tab = ref.watch(v3SelectedBillsTabProvider);
    final homeCreatorId = ref.watch(v3SafeActiveHomeCreatorIdProvider);
    final hasMissedAny = ref.watch(
      v3CommitmentsDueProvider.select((d) => d.missedCount > 0),
    );
    final scope = ref.watch(v3ViewScopeProvider);
    return computeBillsOverview(
      subscriptions: subscriptions,
      payments: payments,
      month: widget.monthOverride!,
      now: now,
      tab: tab,
      timeZoneOffset: tzOffset,
      hasHigherPriorityNudge: hasMissedAny,
      homeCreatorId: homeCreatorId,
      share: scope.isTogether ? null : scope.commitment,
    );
  }

  @override
  Widget build(BuildContext context) {
    final overview = _watchOverview();
    final scope = ref.watch(v3ViewScopeProvider);
    final hasPartner = ref.watch(activeHomeHasPartnerProvider);
    final selectedTab = ref.watch(v3SelectedBillsTabProvider);
    final viewerRole = ref.watch(v3ViewerCommitmentRoleProvider);
    final partnerRole = viewerRole == CommitmentWhoPays.ancy
        ? CommitmentWhoPays.you
        : CommitmentWhoPays.ancy;

    final viewerDue = ref.watch(v3ViewerCommitmentsDueProvider);
    final missedBillsForTab = viewerDue.missedBills.where((item) {
      return switch (selectedTab) {
        BillsTabFilter.all => true,
        BillsTabFilter.monthlyBills => item.kind == CommitmentKind.bill,
        BillsTabFilter.subscriptions => item.kind == CommitmentKind.subscription,
      };
    }).toList(growable: false);
    final oldestMissedBill = missedBillsForTab.firstOrNull;
    final V3MissedPaymentCardData? missedBillCardData = oldestMissedBill == null
        ? null
        : V3MissedPaymentCardData(
            oldestCommitment: oldestMissedBill.subscription,
            dueDate: oldestMissedBill.dueDate,
            totalCount: missedBillsForTab.length,
          );

    // One nudge at a time (`04-states-and-reminders.md` & `V3.4c` item 3):
    // never show "Still using?" together with a missed-payment card.
    final SubscriptionStillUsingNudge? activeStillUsing =
        missedBillCardData != null ? null : overview.stillUsingNudge;

    final topInset = MediaQuery.paddingOf(context).top;
    final topPad = math.max(
      V3Size.sheetTopClearance,
      topInset + V3Space.md,
    );

    final insideShell = context.findAncestorWidgetOfExactType<V3Shell>() != null;
    final showStandaloneBottomNav = widget.hasBottomNav && !insideShell;
    final Widget? bottomBar = showStandaloneBottomNav
        ? Semantics(
            sortKey: const OrdinalSortKey(20.0),
            container: true,
            explicitChildNodes: true,
            child: RepaintBoundary(
              child: Builder(
                builder: (navContext) => V3Nav(
                  selected: V3NavPlace.money,
                  onSelect: (place) => _handleNavSelect(navContext, place),
                  onAdd: () => _handleNavAdd(navContext),
                ),
              ),
            ),
          )
        : null;

    final isDayOne = !overview.hasAnyBills;

    final Widget scaffold;
    if (isDayOne) {
      scaffold = V3Scaffold(
        key: V3BillsPage.pageKey,
        controller: _effectiveScrollController,
        hasBottomNav: widget.hasBottomNav,
        topPadding: topPad,
        headerGap: V3Space.pickerSectionTop,
        bottomBar: bottomBar,
        header: Semantics(
          sortKey: const OrdinalSortKey(1.0),
          container: true,
          explicitChildNodes: true,
          child: _V3BillsDayOneHeader(
            onBack: () => v3BackOrMoney(context),
          ),
        ),
        body: Semantics(
          sortKey: const OrdinalSortKey(2.0),
          container: true,
          explicitChildNodes: true,
          child: Builder(
            builder: (bodyContext) => V3DayOneBody(
              key: V3BillsPage.dayOneBodyKey,
              picture: V3Art.bills,
              headline: 'Every bill, never late',
              line: 'Add them once. Cove reminds you before each one.',
              note: 'Bills stay out of your spends budget.',
              steps: [
                V3DayOneStep(
                  key: V3BillsPage.dayOneStepKey(1),
                  title: 'Add a monthly bill',
                  subtitle: 'Rent, the cook, house help, Wi-Fi.',
                  onTap: () => _handleOpenAddBill(
                    bodyContext,
                    kind: CommitmentKind.bill,
                  ),
                ),
                V3DayOneStep(
                  key: V3BillsPage.dayOneStepKey(2),
                  title: 'Add a subscription',
                  subtitle: 'Netflix, Spotify, the gym.',
                  onTap: () => _handleOpenAddBill(
                    bodyContext,
                    kind: CommitmentKind.subscription,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } else {
      final addKindForTab = selectedTab == BillsTabFilter.subscriptions
          ? CommitmentKind.subscription
          : CommitmentKind.bill;

      final visiblePaidGroups = _paidExpanded ||
              overview.paidGroups.length <= _kCollapsedPaidGroupLimit
          ? overview.paidGroups
          : overview.paidGroups
              .take(_kCollapsedPaidGroupLimit)
              .toList(growable: false);
      final showExpandAllPaidButton =
          !_paidExpanded && overview.paidGroups.length > _kCollapsedPaidGroupLimit;

      scaffold = V3Scaffold(
        key: V3BillsPage.pageKey,
        controller: _effectiveScrollController,
        hasBottomNav: widget.hasBottomNav,
        topPadding: topPad,
        headerGap: V3Space.cardPadding,
        bottomBar: bottomBar,
        header: Semantics(
          sortKey: const OrdinalSortKey(1.0),
          container: true,
          explicitChildNodes: true,
          child: Builder(
            builder: (headerContext) => _V3BillsHeader(
              monthlyTotalLabel:
                  scope.sub(overview.formatBillsPerMonthLabel()) ??
                      overview.formatBillsPerMonthLabel(),
              showViewPill: hasPartner,
              onBack: () => v3BackOrMoney(headerContext),
              onAdd: () => _handleOpenAddBill(
                headerContext,
                kind: addKindForTab,
              ),
            ),
          ),
        ),
        body: Builder(
          builder: (bodyContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                sortKey: const OrdinalSortKey(2.0),
                container: true,
                explicitChildNodes: true,
                child: _V3BillsFilterChipsRow(
                  key: V3BillsPage.filterChipsRowKey,
                  selectedTab: selectedTab,
                  counts: overview.tabCounts,
                  onSelectTab: (tab) {
                    ref.read(v3SelectedBillsTabProvider.notifier).select(tab);
                  },
                ),
              ),
              if (missedBillCardData != null && oldestMissedBill != null) ...[
                const SizedBox(height: V3Space.pickerGap),
                Semantics(
                  key: V3BillsPage.missedBillSlotKey,
                  sortKey: const OrdinalSortKey(3.0),
                  container: true,
                  explicitChildNodes: true,
                  child: RepaintBoundary(
                    child: V3MissedPaymentCard(
                      data: missedBillCardData,
                      onMarkPaid: () => _handleMarkMissedBillPaid(
                        bodyContext,
                        oldestMissedBill,
                        additionalCount: missedBillCardData.additionalCount,
                      ),
                      onRemindTonight: () => remindV3MissedPaymentTonight(
                        bodyContext,
                        ref,
                        oldestMissedBill.subscription,
                        additionalCount: missedBillCardData.additionalCount,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: V3Space.pageMargin),
              Semantics(
                sortKey: const OrdinalSortKey(4.0),
                container: true,
                explicitChildNodes: true,
                child: RepaintBoundary(
                  child: _V3BillsHeroAndCalendarSection(
                    key: V3BillsPage.heroSectionKey,
                    overview: overview,
                  ),
                ),
              ),
              if (activeStillUsing != null) ...[
                const SizedBox(height: V3Space.pickerGap),
                Semantics(
                  sortKey: const OrdinalSortKey(5.0),
                  container: true,
                  explicitChildNodes: true,
                  child: RepaintBoundary(
                    child: _V3StillUsingSubscriptionCard(
                      key: V3BillsPage.stillUsingCardKey,
                      nudge: activeStillUsing,
                      onKeepIt: () => _handleKeepSubscription(
                        bodyContext,
                        activeStillUsing,
                      ),
                      onCancelIt: () => _handleCancelSubscription(
                        bodyContext,
                        activeStillUsing,
                      ),
                    ),
                  ),
                ),
              ],
              if (overview.stillToGoGroups.isNotEmpty) ...[
                const SizedBox(height: V3Space.lg + V3Space.xxs),
                Semantics(
                  sortKey: const OrdinalSortKey(6.0),
                  container: true,
                  explicitChildNodes: true,
                  child: _V3BillsGroupedListSection(
                    key: V3BillsPage.stillToGoSectionKey,
                    title: 'Still to go',
                    groups: overview.stillToGoGroups,
                    partnerRole: partnerRole,
                    isPaidSection: false,
                    focusSubscriptionId: widget.focusSubscriptionId,
                    focusRowKey: _focusRowKey,
                    focusGlow: _focusGlow,
                    onTapBill: (sub) => _handleOpenBillDetail(bodyContext, sub),
                  ),
                ),
              ],
              const SizedBox(height: V3Space.lg + V3Space.xxs),
              Semantics(
                sortKey: const OrdinalSortKey(7.0),
                container: true,
                explicitChildNodes: true,
                child: _V3BillsGroupedListSection(
                  key: V3BillsPage.paidSectionKey,
                  title: 'Paid in ${overview.monthName}',
                  sectionTotal: overview.paidSoFarThisMonth,
                  groups: visiblePaidGroups,
                  partnerRole: partnerRole,
                  isPaidSection: true,
                  expandButton: showExpandAllPaidButton
                      ? Padding(
                          padding: const EdgeInsets.only(top: V3Space.gridGap),
                          child: V3Button.secondary(
                            key: V3BillsPage.expandAllPaidButtonKey,
                            label: 'All ${overview.paidCount} paid',
                            expand: true,
                            monoFigures: true,
                            onPressed: () {
                              setState(() {
                                _paidExpanded = true;
                              });
                            },
                          ),
                        )
                      : null,
                  onTapBill: (sub) => _handleOpenBillDetail(bodyContext, sub),
                ),
              ),
              if (overview.skippedItems.isNotEmpty) ...[
                const SizedBox(height: V3Space.lg + V3Space.xxs),
                Semantics(
                  sortKey: const OrdinalSortKey(7.5),
                  container: true,
                  explicitChildNodes: true,
                  child: _V3BillsSkippedSection(
                    key: V3BillsPage.skippedSectionKey,
                    monthName: overview.monthName,
                    items: overview.skippedItems,
                    total: overview.skippedTotal,
                    partnerRole: partnerRole,
                    onTapBill: (sub) => _handleOpenBillDetail(bodyContext, sub),
                    onUndo: (item) => _handleUndoSkip(bodyContext, item),
                  ),
                ),
              ],
              if (overview.yearlySetAside.hasItems) ...[
                const SizedBox(height: V3Space.lg + V3Space.xxs),
                Semantics(
                  sortKey: const OrdinalSortKey(8.0),
                  container: true,
                  explicitChildNodes: true,
                  child: RepaintBoundary(
                    child: _V3YearlyBillsSetAsideSection(
                      key: V3BillsPage.yearlySectionKey,
                      summary: overview.yearlySetAside,
                      onTapBill: (sub) =>
                          _handleOpenBillDetail(bodyContext, sub),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final isolatedScaffold = RepaintBoundary(child: scaffold);
    if (V3ToastHost.maybeOf(context) != null) {
      return isolatedScaffold;
    }
    return V3ToastHost(
      key: _localToastHostKey,
      aboveNavBar: widget.hasBottomNav,
      child: isolatedScaffold,
    );
  }
}

// =============================================================================
// 1. HEADER & FILTER CHIPS (`486:16727` .. `486:16745`)
// =============================================================================

class _V3BillsHeader extends StatelessWidget {
  final String monthlyTotalLabel;
  final bool showViewPill;
  final VoidCallback onBack;
  final VoidCallback onAdd;

  const _V3BillsHeader({
    required this.monthlyTotalLabel,
    required this.showViewPill,
    required this.onBack,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    return V3PageHeader(
      title: 'Bills',
      onBack: onBack,
      backButtonKey: V3BillsPage.backButtonKey,
      trailing: showViewPill
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const V3ViewPill(),
                _V3BillsHeaderAddButton(onTap: onAdd),
              ],
            )
          : _V3BillsHeaderAddButton(onTap: onAdd),
      // Bills' sub-line stays at the page margin, where Ancy placed it (14).
      subtitleAtMargin: true,
      subtitleChild: V3InlineMonoText(
        key: V3BillsPage.monthlyTotalLabelKey,
        text: monthlyTotalLabel,
        proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
        monoStyle: V3Text.monoRow.copyWith(
          fontWeight: FontWeight.w400,
          color: V3Colors.graphite,
        ),
      ),
    );
  }
}

class _V3BillsDayOneHeader extends StatelessWidget {
  final VoidCallback onBack;

  const _V3BillsDayOneHeader({required this.onBack});

  @override
  Widget build(BuildContext context) => V3PageHeader(
        title: 'Bills',
        onBack: onBack,
        backButtonKey: V3BillsPage.backButtonKey,
      );
}

/// Round `40×40dp` white `+` button (`Figma 486:16731`) with `14×14dp` burnt
/// plus mark inside a `48×48dp` ([V3Size.minTapTarget]) hit area.
class _V3BillsHeaderAddButton extends StatelessWidget {
  final VoidCallback onTap;

  const _V3BillsHeaderAddButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final hitShape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );
    return Semantics(
      key: V3BillsPage.headerAddButtonKey,
      button: true,
      enabled: true,
      onTap: onTap,
      label: 'Add a bill',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: hitShape,
          onTap: onTap,
          child: SizedBox(
            width: V3Size.minTapTarget,
            height: V3Size.minTapTarget,
            child: Align(
              alignment: Alignment.centerRight,
              child: Container(
                width: V3Size.iconPlate,
                height: V3Size.iconPlate,
                decoration: CoveShape.decoration(
                  V3Radius.pill,
                  color: V3Colors.paper,
                  smoothing: V3Radius.smoothing,
                ),
                child: Center(
                  child: SizedBox(
                    width: V3Size.linkArrow,
                    height: V3Size.linkArrow,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width: V3Size.linkArrow,
                          height: V3Size.avatarRing,
                          decoration: CoveShape.decoration(
                            V3Size.hairline,
                            color: V3Colors.ink,
                            smoothing: V3Radius.smoothing,
                          ),
                        ),
                        Container(
                          width: V3Size.avatarRing,
                          height: V3Size.linkArrow,
                          decoration: CoveShape.decoration(
                            V3Size.hairline,
                            color: V3Colors.ink,
                            smoothing: V3Radius.smoothing,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Filter chips row (`486:16736`: `"All 22"`, `"Monthly bills 17"`, `"Subscriptions 5"`),
/// `36dp` visual height ([V3Size.chipHeight]) inside `48×48dp` ([V3Size.minTapTarget])
/// hit targets, fitting on one row at `393dp` (`1.0x`) and wrapping cleanly at
/// `320dp` or `200%` text scale.
class _V3BillsFilterChipsRow extends StatelessWidget {
  final BillsTabFilter selectedTab;
  final BillsTabCounts counts;
  final ValueChanged<BillsTabFilter> onSelectTab;

  const _V3BillsFilterChipsRow({
    super.key,
    required this.selectedTab,
    required this.counts,
    required this.onSelectTab,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: V3Space.navPadding,
      runSpacing: 0.0,
      children: [
        for (final tab in BillsTabFilter.values)
          _V3BillsCountChip(
            key: V3BillsPage.tabChipKey(tab),
            label: tab.label,
            count: counts.countFor(tab),
            selected: selectedTab == tab,
            onTap: () => onSelectTab(tab),
          ),
      ],
    );
  }
}

class _V3BillsCountChip extends StatelessWidget {
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  const _V3BillsCountChip({
    super.key,
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fillColor = selected ? V3Colors.ink : V3Colors.paper;
    final textColor = selected ? V3Colors.paper : V3Colors.ink;
    final countColor = selected ? V3Colors.paper : V3Colors.ink;

    return Semantics(
      button: true,
      selected: selected,
      enabled: true,
      onTap: onTap,
      label: '$label, $count',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: CoveShape.border(
            V3Radius.chip,
            smoothing: V3Radius.smoothing,
          ),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: V3Size.minTapTarget,
              minHeight: V3Size.minTapTarget,
            ),
            child: Center(
              widthFactor: 1.0,
              heightFactor: 1.0,
              child: DecoratedBox(
                decoration: CoveShape.decoration(
                  V3Radius.chip,
                  color: fillColor,
                  smoothing: V3Radius.smoothing,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: V3Size.chipHeight,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: V3Space.gridGap,
                      vertical: V3Space.xs,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            label,
                            style: V3Text.pill.copyWith(color: textColor),
                          ),
                        ),
                        const SizedBox(width: V3Space.sm),
                        Text(
                          '$count',
                          style: V3Text.monoSmall.copyWith(
                            fontWeight: FontWeight.w700,
                            color: countColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// 2. HERO & DAY-DOT CALENDAR (`486:16746` .. `486:16751`)
// =============================================================================

class _V3BillsHeroAndCalendarSection extends StatelessWidget {
  final BillsOverviewSummary overview;

  const _V3BillsHeroAndCalendarSection({
    super.key,
    required this.overview,
  });

  String _heroSemanticLabel() {
    final amountStr =
        formatCoveCurrency(overview.leftThisMonth, '₹', compact: false);
    return 'Left in ${overview.monthName}: $amountStr, ${overview.toGoLabel}. '
        '${overview.heroSubline}';
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final hasLeft = overview.toGoCount > 0 && overview.leftThisMonth > 0;
    final heroColor = hasLeft ? V3Colors.burnt : V3Colors.ink;

    final leftEyebrow = Text(
      'LEFT IN ${overview.monthName.toUpperCase()}',
      style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
    );

    final rightToGo = V3InlineMonoText(
      text: overview.toGoLabel.toUpperCase(),
      proseStyle: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
      monoStyle: V3Text.monoCaps.copyWith(
        fontWeight: FontWeight.w400,
        letterSpacing: -0.24,
        color: V3Colors.graphite,
      ),
    );

    final eyebrowRow = textScale > 1.35
        ? Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: V3Space.sm,
            runSpacing: V3Space.xxs,
            children: [leftEyebrow, rightToGo],
          )
        : Row(
            children: [
              Expanded(child: leftEyebrow),
              const SizedBox(width: V3Space.sm),
              rightToGo,
            ],
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          label: _heroSemanticLabel(),
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              eyebrowRow,
              const SizedBox(height: V3Space.xs),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: V3MonoFloorBox.figureOnly(
                  child: CoveAmount(
                    key: V3BillsPage.heroAmountKey,
                    amount: overview.leftThisMonth,
                    compact: false,
                    style: V3Text.monoAmountInput,
                    color: heroColor,
                  ),
                ),
              ),
              const SizedBox(height: V3Space.navPadding),
              V3InlineMonoText(
                text: overview.heroSubline,
                proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
                monoStyle: V3Text.monoRow.copyWith(
                  fontWeight: FontWeight.w400,
                  color: V3Colors.graphite,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: V3Space.md),
        _V3BillsDayDotCalendar(
          key: V3BillsPage.calendarKey,
          overview: overview,
        ),
      ],
    );
  }
}

/// Monday-first (`M T W T F S S`) day-dot calendar (`Figma 486:16751` &
/// `V3.4c` item 2):
/// - Black (`[V3Colors.ink]`) filled `26dp` dot with white date for paid bill days.
/// - Small `6dp` grey (`[V3Colors.ghost]`) dot for days with no bill.
/// - Burnt (`[V3Colors.burnt]`) outline ring on today (`10dp` ring when no bill
///   sits on today; outer burnt ring when a paid bill sits on today).
/// - White (`[V3Colors.paper]`) filled `26dp` circle with `2.5dp` burnt outline
///   and burnt date for unpaid due bill days (dashed when missed).
/// - Foot line: `"21 of 22 paid"` left and `"Car insurance, tomorrow"` (`"tomorrow"`
///   / `"today"` / date in burnt, or `"All paid"` in green) right.
class _V3BillsDayDotCalendar extends StatelessWidget {
  static const List<String> _kWeekdayInitials = <String>[
    'M',
    'T',
    'W',
    'T',
    'F',
    'S',
    'S',
  ];

  static const double _kBaseBillDotDiameter =
      V3Size.avatar - V3Size.avatarRing; // 26dp (`486:16751`)
  static const double _kBaseRowHeight = V3Size.freeStripHeight; // 34dp (`486:16751`)

  final BillsOverviewSummary overview;

  const _V3BillsDayDotCalendar({
    super.key,
    required this.overview,
  });

  String _composeSemanticSummary() {
    final cal = overview.calendar;
    final paidDays = cal.paidDayNumbers;
    final paidDaysPart = paidDays.isEmpty
        ? 'No bills paid yet.'
        : 'Paid on ${paidDays.length == 1 ? 'day' : 'days'} ${paidDays.join(', ')}.';
    final todayPart = cal.todayDay != null
        ? ' Today is ${cal.todayDay} ${overview.monthShort}.'
        : '';
    final nextPart = overview.nextBillLabel.isNotEmpty
        ? ' ${overview.nextBill != null ? 'Next bill: ${overview.nextBillLabel}.' : '${overview.nextBillLabel}.'}'
        : '';
    return '${overview.monthName} bills calendar: ${overview.paidLabel}, '
        '${overview.toGoLabel}. $paidDaysPart$todayPart$nextPart';
  }

  Widget _buildRightFootLabel(BuildContext context) {
    final boldText = MediaQuery.boldTextOf(context);
    final next = overview.nextBill;
    if (next != null) {
      final commaIdx = overview.nextBillLabel.lastIndexOf(', ');
      final namePrefix = commaIdx >= 0
          ? overview.nextBillLabel.substring(0, commaIdx + 2)
          : '${next.subscription.name}, ';
      final whenPart = commaIdx >= 0
          ? overview.nextBillLabel.substring(commaIdx + 2)
          : '';
      final baseProse = V3Text.small
          .copyWith(color: V3Colors.graphite)
          .withBoldText(boldText);
      final burntProse = V3Text.small
          .copyWith(
            fontWeight: FontWeight.w600,
            color: V3Colors.burnt,
          )
          .withBoldText(boldText);
      final burntMono = V3Text.monoSmall
          .copyWith(
            fontWeight: FontWeight.w600,
            color: V3Colors.burnt,
          )
          .withBoldText(boldText);

      final rawWhenSpans = V3InlineMonoText.buildSpans(
        input: whenPart,
        prose: burntProse,
        mono: burntMono,
      );
      final styledWhenSpans = <InlineSpan>[
        for (final span in rawWhenSpans)
          if (span is TextSpan && span.style == null)
            TextSpan(text: span.text, style: burntProse)
          else
            span,
      ];

      return Text.rich(
        TextSpan(
          children: [
            TextSpan(text: namePrefix, style: baseProse),
            ...styledWhenSpans,
          ],
        ),
        style: baseProse,
      );
    }

    if (overview.paidCount > 0) {
      return Text(
        'All paid',
        style: V3Text.small.copyWith(
          fontWeight: FontWeight.w600,
          color: V3Colors.goodTextOnBg,
        ),
      );
    }

    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final cal = overview.calendar;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    final paidLeftLabel = V3InlineMonoText(
      text: overview.paidLabel,
      proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
      monoStyle: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
    );
    final nextRightLabel = _buildRightFootLabel(context);

    final footRow = textScale > 1.35
        ? Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: V3Space.sm,
            runSpacing: V3Space.xxs,
            children: [paidLeftLabel, nextRightLabel],
          )
        : Row(
            children: [
              Expanded(child: paidLeftLabel),
              const SizedBox(width: V3Space.sm),
              nextRightLabel,
            ],
          );

    return Semantics(
      container: true,
      label: _composeSemanticSummary(),
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final availWidth = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : V3Size.contentDesignWidth;
          final colWidth = availWidth / 7.0;
          final scaledCircle = math.min(
            math.max(_kBaseBillDotDiameter, colWidth - V3Space.xs),
            _kBaseBillDotDiameter * math.min(textScale, 1.5),
          );
          final rowHeight = math.max(
            _kBaseRowHeight,
            scaledCircle + V3Space.sm,
          );

          final gridRows = <Widget>[];
          for (var r = 0; r < cal.rowCount; r++) {
            final rowCells = <Widget>[];
            for (var c = 0; c < 7; c++) {
              final slotIndex = r * 7 + c;
              final dayNum = slotIndex - cal.leadingEmptySlots + 1;
              if (dayNum < 1 || dayNum > cal.daysInMonth) {
                rowCells.add(
                  Expanded(
                    child: SizedBox(height: rowHeight),
                  ),
                );
              } else {
                final dayData = cal.days[dayNum - 1];
                rowCells.add(
                  Expanded(
                    child: SizedBox(
                      key: V3BillsPage.calendarCellKey(dayNum),
                      height: rowHeight,
                      child: Center(
                        child: _V3BillsCalendarDayDot(
                          day: dayData,
                          circleDiameter: scaledCircle,
                        ),
                      ),
                    ),
                  ),
                );
              }
            }
            gridRows.add(Row(children: rowCells));
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  for (final w in _kWeekdayInitials)
                    Expanded(
                      child: Center(
                        child: Text(
                          w,
                          style: V3Text.widgetCaps.copyWith(
                            color: V3Colors.graphite,
                            letterSpacing: 0.0,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: V3Space.xs),
              ...gridRows,
              const SizedBox(height: V3Space.sm),
              footRow,
            ],
          );
        },
      ),
    );
  }
}

class _V3BillsCalendarDayDot extends StatelessWidget {
  final BillsCalendarDay day;
  final double circleDiameter;

  const _V3BillsCalendarDayDot({
    required this.day,
    required this.circleDiameter,
  });

  @override
  Widget build(BuildContext context) {
    switch (day.state) {
      case BillsCalendarDayState.empty:
        return SizedBox(
          width: V3Space.navPadding,
          height: V3Space.navPadding,
          child: const CustomPaint(
            painter: _SolidDotPainter(color: V3Colors.ghost),
          ),
        );

      case BillsCalendarDayState.todayEmpty:
        return SizedBox(
          width: V3Size.legendDot,
          height: V3Size.legendDot,
          child: const CustomPaint(
            painter: _RingDotPainter(
              strokeColor: V3Colors.burnt,
              strokeWidth: V3Size.iconStroke,
            ),
          ),
        );

      case BillsCalendarDayState.paid:
        return SizedBox(
          width: circleDiameter,
          height: circleDiameter,
          child: CustomPaint(
            painter: _BillDayCirclePainter(
              fillColor: V3Colors.ink,
              outerRingColor: day.isToday ? V3Colors.burnt : null,
            ),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(V3Space.xxs),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${day.day}',
                    style: V3Text.monoCaps.copyWith(
                      fontWeight: FontWeight.w400,
                      letterSpacing: 0.0,
                      height: 1.0,
                      color: V3Colors.paper,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

      case BillsCalendarDayState.nextDue:
      case BillsCalendarDayState.upcomingDue:
      case BillsCalendarDayState.missedDue:
        final isMissed = day.state == BillsCalendarDayState.missedDue;
        return SizedBox(
          width: circleDiameter,
          height: circleDiameter,
          child: CustomPaint(
            painter: _BillDayCirclePainter(
              fillColor: V3Colors.paper,
              strokeColor: V3Colors.burnt,
              strokeWidth: V3Size.timePinStroke,
              dashedStroke: isMissed,
            ),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(V3Space.xs),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${day.day}',
                    style: V3Text.monoCaps.copyWith(
                      fontWeight: FontWeight.w400,
                      letterSpacing: 0.0,
                      height: 1.0,
                      color: V3Colors.burnt,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
    }
  }
}

class _SolidDotPainter extends CustomPainter {
  final Color color;

  const _SolidDotPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final radius = math.min(size.width, size.height) / 2.0;
    if (radius <= 0) return;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawCircle(
      Offset(size.width / 2.0, size.height / 2.0),
      radius,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _SolidDotPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _RingDotPainter extends CustomPainter {
  final Color strokeColor;
  final double strokeWidth;

  const _RingDotPainter({
    required this.strokeColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final shortest = math.min(size.width, size.height);
    final radius = (shortest - strokeWidth) / 2.0;
    if (radius <= 0) return;
    final paint = Paint()
      ..color = strokeColor
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(
      Offset(size.width / 2.0, size.height / 2.0),
      radius,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _RingDotPainter oldDelegate) =>
      oldDelegate.strokeColor != strokeColor ||
      oldDelegate.strokeWidth != strokeWidth;
}

class _BillDayCirclePainter extends CustomPainter {
  final Color fillColor;
  final Color? strokeColor;
  final double strokeWidth;
  final bool dashedStroke;
  final Color? outerRingColor;

  const _BillDayCirclePainter({
    required this.fillColor,
    this.strokeColor,
    this.strokeWidth = 0.0,
    this.dashedStroke = false,
    this.outerRingColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final shortest = math.min(size.width, size.height);
    if (shortest <= 0) return;
    final center = Offset(size.width / 2.0, size.height / 2.0);
    final insetForOuter = outerRingColor != null ? V3Size.avatarRing : 0.0;
    final fillRadius = (shortest / 2.0) - insetForOuter;
    if (fillRadius <= 0) return;

    final fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, fillRadius, fillPaint);

    if (strokeColor != null && strokeWidth > 0) {
      final strokeRadius = fillRadius - strokeWidth / 2.0;
      if (strokeRadius > 0) {
        final strokePaint = Paint()
          ..color = strokeColor!
          ..strokeWidth = strokeWidth
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round;
        if (dashedStroke) {
          const dashCount = 10;
          const stepAngle = (2.0 * math.pi) / dashCount;
          const dashSweep = stepAngle * 0.52;
          final rect = Rect.fromCircle(center: center, radius: strokeRadius);
          for (var i = 0; i < dashCount; i++) {
            canvas.drawArc(
              rect,
              -math.pi / 2.0 + i * stepAngle,
              dashSweep,
              false,
              strokePaint,
            );
          }
        } else {
          canvas.drawCircle(center, strokeRadius, strokePaint);
        }
      }
    }

    if (outerRingColor != null) {
      final ringRadius = (shortest - V3Size.iconStroke) / 2.0;
      if (ringRadius > 0) {
        final ringPaint = Paint()
          ..color = outerRingColor!
          ..strokeWidth = V3Size.iconStroke
          ..style = PaintingStyle.stroke;
        canvas.drawCircle(center, ringRadius, ringPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BillDayCirclePainter oldDelegate) =>
      oldDelegate.fillColor != fillColor ||
      oldDelegate.strokeColor != strokeColor ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.dashedStroke != dashedStroke ||
      oldDelegate.outerRingColor != outerRingColor;
}

// =============================================================================
// 3. "STILL USING <NAME>?" NUDGE CARD (`486:16752`)
// =============================================================================

class _V3StillUsingSubscriptionCard extends StatelessWidget {
  static const double _kSmallButtonOverhang =
      (V3Size.minTapTarget - V3Size.buttonSmallHeight) / 2;

  final SubscriptionStillUsingNudge nudge;
  final VoidCallback onKeepIt;
  final VoidCallback onCancelIt;

  const _V3StillUsingSubscriptionCard({
    super.key,
    required this.nudge,
    required this.onKeepIt,
    required this.onCancelIt,
  });

  @override
  Widget build(BuildContext context) {
    final title = nudge.titleLabel;
    final body = nudge.formatBodyLabel();

    return DecoratedBox(
      decoration: CoveShape.decoration(
        V3Radius.card,
        color: V3Colors.paper,
        smoothing: V3Radius.smoothing,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          V3Space.md,
          V3Space.md,
          V3Space.md,
          V3Space.md - _kSmallButtonOverhang,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              container: true,
              label: '$title $body',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                  ),
                  const SizedBox(height: V3Space.navPadding),
                  V3InlineMonoText(
                    text: body,
                    proseStyle:
                        V3Text.secondary.copyWith(color: V3Colors.graphite),
                    monoStyle: V3Text.monoRow.copyWith(
                      fontWeight: FontWeight.w400,
                      color: V3Colors.graphite,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(
              height: V3Space.cardPadding - _kSmallButtonOverhang,
            ),
            Wrap(
              spacing: V3Space.sm,
              runSpacing: V3Space.xxs,
              children: [
                V3Button.primary(
                  key: V3BillsPage.stillUsingKeepButtonKey,
                  label: 'Keep it',
                  size: V3ButtonSize.small,
                  semanticLabel: 'Keep ${nudge.subscription.name}',
                  onPressed: onKeepIt,
                ),
                V3Button.secondary(
                  key: V3BillsPage.stillUsingCancelButtonKey,
                  label: 'Cancel it',
                  size: V3ButtonSize.small,
                  outlined: true,
                  semanticLabel: 'Cancel ${nudge.subscription.name}',
                  onPressed: onCancelIt,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// 4 & 5. "STILL TO GO" & "PAID IN <MONTH>" SECTIONS (`486:16759`, `486:16767`)
// =============================================================================

class _V3BillsGroupedListSection extends StatelessWidget {
  final String title;
  final double? sectionTotal;
  final List<BillDateGroup> groups;
  final CommitmentWhoPays partnerRole;
  final bool isPaidSection;
  final Widget? expandButton;
  final ValueChanged<LocalSubscription> onTapBill;
  final String? focusSubscriptionId;
  final GlobalKey? focusRowKey;
  final Animation<double>? focusGlow;

  const _V3BillsGroupedListSection({
    super.key,
    required this.title,
    this.sectionTotal,
    required this.groups,
    required this.partnerRole,
    required this.isPaidSection,
    this.expandButton,
    required this.onTapBill,
    this.focusSubscriptionId,
    this.focusRowKey,
    this.focusGlow,
  });

  Widget _row(BillDateGroup group, int iIdx) {
    final item = group.items[iIdx];
    final row = _V3BillListRow(
      key: V3BillsPage.billRowKey(item.subscription.id),
      item: item,
      partnerRole: partnerRole,
      showSeparator: iIdx < group.items.length - 1,
      onTap: () => onTapBill(item.subscription),
    );
    if (focusSubscriptionId == null ||
        item.subscription.id != focusSubscriptionId ||
        focusGlow == null) {
      return row;
    }
    return KeyedSubtree(
      key: focusRowKey,
      child: _V3BillFocusGlow(animation: focusGlow!, child: row),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        V3Section(
          label: title,
          trailing: sectionTotal == null
              ? null
              : CoveAmount(
                  amount: sectionTotal!,
                  compact: false,
                  style: V3Text.monoRow.copyWith(fontWeight: FontWeight.w400),
                  color: V3Colors.graphite,
                ),
        ),
        for (var gIdx = 0; gIdx < groups.length; gIdx++) ...[
          _V3BillDayGroupHeader(
            key: isPaidSection
                ? V3BillsPage.paidDayHeaderKey(groups[gIdx].dayOfMonth)
                : V3BillsPage.stillToGoDayHeaderKey(groups[gIdx].dayOfMonth),
            group: groups[gIdx],
            isFirstGroup: gIdx == 0,
          ),
          for (var iIdx = 0; iIdx < groups[gIdx].items.length; iIdx++)
            _row(groups[gIdx], iIdx),
        ],
        ?expandButton,
      ],
    );
  }
}

/// The bill opened from Home's missed stack: a `paper` glow (8 dp past the
/// row on each side) held for 60% of [V3BillsPage.focusGlowDuration], then faded out
/// (prototype `.row.flash`). Reduce Motion holds it, then drops it.
// NO-FRAME: Bills opened on a missed bill with the glow (692:20199 shows the
// bill sheet instead); built from the prototype's `.row.flash`.
class _V3BillFocusGlow extends StatelessWidget {
  final Animation<double> animation;
  final Widget child;

  const _V3BillFocusGlow({required this.animation, required this.child});

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final v = animation.value;
        if (v <= 0.0 || v >= 1.0) return child!;
        final alpha = reduce || v <= 0.6 ? 1.0 : 1.0 - (v - 0.6) / 0.4;
        // Drawn behind the row and 8 dp past it on each side only, so the
        // day label above stays readable.
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              key: V3BillsPage.focusGlowKey,
              top: 0.0,
              bottom: 0.0,
              left: -V3Space.sm,
              right: -V3Space.sm,
              child: ColoredBox(
                color: V3Colors.paper.withValues(alpha: alpha),
              ),
            ),
            child!,
          ],
        );
      },
    );
  }
}

class _V3BillDayGroupHeader extends StatelessWidget {
  final BillDateGroup group;
  final bool isFirstGroup;

  const _V3BillDayGroupHeader({
    super.key,
    required this.group,
    required this.isFirstGroup,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final boldText = MediaQuery.boldTextOf(context);

    final graphiteCaps = V3Text.tinyCaps
        .copyWith(
          color: V3Colors.graphite,
          letterSpacing: 1.12,
        )
        .withBoldText(boldText);
    final graphiteMonoCaps = V3Text.monoCaps
        .copyWith(
          fontWeight: FontWeight.w600,
          color: V3Colors.graphite,
          letterSpacing: 0.6,
        )
        .withBoldText(boldText);

    final suffix = group.statusCapsSuffix;
    final Color suffixColor = group.isPaidGroup
        ? V3Colors.goodTextOnBg
        : V3Colors.burnt;
    final suffixStyle = graphiteCaps.copyWith(color: suffixColor);

    final leftLabel = Text.rich(
      TextSpan(
        children: [
          ...V3InlineMonoText.buildSpans(
            input: group.dateCapsPrefix,
            prose: graphiteCaps,
            mono: graphiteMonoCaps,
          ),
          if (suffix != null) ...[
            TextSpan(text: ' · ', style: graphiteCaps),
            TextSpan(text: suffix, style: suffixStyle),
          ],
        ],
      ),
      style: graphiteCaps,
    );

    final Widget? rightTotal = group.showDayTotal
        ? CoveAmount(
            amount: group.dayTotal,
            compact: false,
            style: V3Text.monoSmall.copyWith(fontWeight: FontWeight.w400),
            color: V3Colors.graphite,
          )
        : null;

    final dayTotalSpoken = group.showDayTotal
        ? ', total ₹${formatCoveAmount(group.dayTotal)}'
        : '';
    final semanticLabel = '${group.headerLabel}$dayTotalSpoken';

    return Semantics(
      header: true,
      container: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.only(
          top: isFirstGroup ? V3Space.sm : V3Space.md,
          bottom: V3Space.xxs,
        ),
        child: rightTotal == null
            ? leftLabel
            : (textScale > 1.5
                ? Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: V3Space.sm,
                    runSpacing: V3Space.xxs,
                    children: [leftLabel, rightTotal],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: leftLabel),
                      const SizedBox(width: V3Space.sm),
                      rightTotal,
                    ],
                  )),
      ),
    );
  }
}

class _V3BillListRow extends ConsumerWidget {
  final BillMonthItem item;
  final CommitmentWhoPays partnerRole;
  final bool showSeparator;
  final VoidCallback onTap;

  const _V3BillListRow({
    super.key,
    required this.item,
    required this.partnerRole,
    required this.showSeparator,
    required this.onTap,
  });

  bool get _showsByYou =>
      item.markedHow == CommitmentMarkedHow.manual &&
      item.whoPays != partnerRole;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // V3.15c: who pays as photos, in the Together view only.
    final rowWho = watchRowWho(ref, item.whoPays);
    final boldText = MediaQuery.boldTextOf(context);
    final partLabel = item.viewPartLabel;
    final baseSubText = [
      item.categoryLabel,
      if (_showsByYou) 'by you',
      ?partLabel,
    ].join(' · ');
    final priceChange = item.priceChange;
    final priceChangeText = priceChange?.formatInlineLabel();
    final graphiteMono = V3Text.monoRow
        .copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite)
        .withBoldText(boldText);

    final Widget subLineWidget;
    if (priceChangeText == null) {
      subLineWidget = partLabel == null
          ? Text(
              baseSubText,
              style: V3Text.secondary.copyWith(color: V3Colors.graphite),
            )
          : V3InlineMonoText(
              key: V3BillsPage.rowPartKey(item.subscription.id),
              text: baseSubText,
              proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
              monoStyle: graphiteMono,
            );
    } else {
      final graphiteProse = V3Text.secondary
          .copyWith(color: V3Colors.graphite)
          .withBoldText(boldText);
      final burntProse = V3Text.secondary
          .copyWith(color: V3Colors.burnt)
          .withBoldText(boldText);
      final burntMono = V3Text.monoRow
          .copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.burnt,
          )
          .withBoldText(boldText);
      subLineWidget = Text.rich(
        TextSpan(
          children: [
            ...V3InlineMonoText.buildSpans(
              input: '$baseSubText · ',
              prose: graphiteProse,
              mono: graphiteMono,
            ),
            ...V3InlineMonoText.buildSpans(
              input: priceChangeText,
              prose: burntProse,
              mono: burntMono,
            ),
          ],
        ),
        style: graphiteProse,
      );
    }

    final amountStr = '₹${formatCoveAmount(item.amount)}';
    final statusWord = item.isPaid
        ? 'paid'
        : item.isSkipped
        ? 'skipped'
        : 'due ${item.dueDayOfMonth}';
    final priceSpeech = priceChangeText == null ? '' : ', $priceChangeText';
    final whoSpeech = rowWho == null ? '' : ', ${rowWho.spoken}';
    final semanticSummary =
        '${item.subscription.name}, $amountStr, $baseSubText$priceSpeech$whoSpeech, $statusWord.';

    return V3Row(
      title: item.subscription.name,
      subLineWidget: subLineWidget,
      trailing: V3RowWhoAmount(
        who: rowWho,
        photosKey: V3WhoPaysKeys.rowPhotos(item.subscription.id),
        amount: CoveAmount(
          amount: item.amount,
          compact: false,
          style: V3Text.monoAmount,
          color: V3Colors.ink,
        ),
      ),
      showSeparator: showSeparator,
      semanticLabel: semanticSummary,
      excludeSemanticsWhenLabeled: true,
      onTap: onTap,
    );
  }
}

// =============================================================================
// 5b. "SKIPPED IN <MONTH>" (`V3.16a`, change 21; prototype `wave1.js`)
// =============================================================================

/// The months skipped in the month shown: the section total on the right,
/// each bill as its row, and an Undo under each (NO-FRAME: the prototype
/// has Undo only in the toast).
class _V3BillsSkippedSection extends StatelessWidget {
  final String monthName;
  final List<BillMonthItem> items;
  final double total;
  final CommitmentWhoPays partnerRole;
  final ValueChanged<LocalSubscription> onTapBill;
  final ValueChanged<BillMonthItem> onUndo;

  const _V3BillsSkippedSection({
    super.key,
    required this.monthName,
    required this.items,
    required this.total,
    required this.partnerRole,
    required this.onTapBill,
    required this.onUndo,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        V3Section(
          label: 'Skipped in $monthName',
          trailing: CoveAmount(
            amount: total,
            compact: false,
            style: V3Text.monoRow.copyWith(fontWeight: FontWeight.w400),
            color: V3Colors.graphite,
          ),
        ),
        for (var i = 0; i < items.length; i++) ...[
          _V3BillListRow(
            key: V3BillsPage.billRowKey(items[i].subscription.id),
            item: items[i],
            partnerRole: partnerRole,
            showSeparator: false,
            onTap: () => onTapBill(items[i].subscription),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: V3Button.quiet(
              key: V3BillsPage.skippedUndoKey(items[i].subscription.id),
              label: 'Undo',
              size: V3ButtonSize.small,
              semanticLabel:
                  'Undo skip, ${items[i].subscription.name} for $monthName',
              onPressed: () => onUndo(items[i]),
            ),
          ),
          if (i < items.length - 1)
            const ColoredBox(
              color: V3Colors.line,
              child: SizedBox(height: V3Size.hairline),
            ),
        ],
      ],
    );
  }
}

// =============================================================================
// 6. "YEARLY, SET ASIDE MONTHLY" SECTION (`486:16794`)
// =============================================================================

class _V3YearlyBillsSetAsideSection extends StatelessWidget {
  final YearlyBillsSetAsideSummary summary;
  final ValueChanged<LocalSubscription> onTapBill;

  const _V3YearlyBillsSetAsideSection({
    super.key,
    required this.summary,
    required this.onTapBill,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        V3Section(
          label: 'Yearly, set aside monthly',
          trailing: V3InlineMonoText(
            text: summary.formatTotalMonthlyLabel(),
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoRow.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
        ),
        const SizedBox(height: V3Space.xxs),
        Text(
          'Cove puts a little aside each month, so the big ones are ready.',
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.gridGap),
        for (var i = 0; i < summary.items.length; i++) ...[
          if (i > 0) const SizedBox(height: V3Space.sm),
          _V3YearlyBillRow(
            key: V3BillsPage.yearlyRowKey(summary.items[i].subscription.id),
            item: summary.items[i],
            onTap: () => onTapBill(summary.items[i].subscription),
          ),
        ],
      ],
    );
  }
}

class _V3YearlyBillRow extends StatelessWidget {
  final YearlyBillSetAsideItem item;
  final VoidCallback onTap;

  const _V3YearlyBillRow({
    super.key,
    required this.item,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isScaled = MediaQuery.textScalerOf(context).scale(1.0) > 1.3;
    final readyColor =
        item.isNearlyReady ? V3Colors.goodTextOnBg : V3Colors.graphite;
    final barFillColor =
        item.isNearlyReady ? V3Colors.good : V3Colors.midMark;

    final titleWidget = Text(
      item.subscription.name,
      style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
    );
    final yearlyAmountWidget = CoveAmount(
      amount: item.yearlyAmount,
      compact: false,
      style: V3Text.monoAmount,
      color: V3Colors.ink,
    );

    final monthlyShareWidget = V3InlineMonoText(
      text: item.formatMonthlyLabel(),
      proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
      monoStyle: V3Text.monoRow.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
    );
    final readyByWidget = Text(
      item.readyByLabel,
      style: V3Text.secondary.copyWith(color: readyColor),
    );

    final pct = (item.progress * 100).round();
    final yearlyStr = '₹${formatCoveAmount(item.yearlyAmount)}';
    final semanticLabel =
        '${item.subscription.name}, $yearlyStr a year, ${item.formatMonthlyLabel()}, '
        '${item.readyByLabel}, $pct percent set aside.';

    return Semantics(
      container: true,
      button: true,
      enabled: true,
      onTap: onTap,
      label: semanticLabel,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.rowMinHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: V3Space.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                isScaled
                    ? CoveReflowRow(
                        trailingGap: V3Space.gridGap,
                        stackGap: V3Space.xxs,
                        allowStack: true,
                        body: titleWidget,
                        trailing: yearlyAmountWidget,
                      )
                    : Row(
                        children: [
                          Expanded(child: titleWidget),
                          const SizedBox(width: V3Space.gridGap),
                          yearlyAmountWidget,
                        ],
                      ),
                const SizedBox(height: V3Space.xs),
                isScaled
                    ? Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: V3Space.sm,
                        runSpacing: V3Space.xxs,
                        children: [monthlyShareWidget, readyByWidget],
                      )
                    : Row(
                        children: [
                          Expanded(child: monthlyShareWidget),
                          const SizedBox(width: V3Space.sm),
                          readyByWidget,
                        ],
                      ),
                const SizedBox(height: V3Space.sm),
                _V3YearlySetAsideProgressBar(
                  key: V3BillsPage.yearlyProgressBarKey(item.subscription.id),
                  progress: item.progress,
                  fillColor: barFillColor,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _V3YearlySetAsideProgressBar extends StatelessWidget {
  final double progress;
  final Color fillColor;

  const _V3YearlySetAsideProgressBar({
    super.key,
    required this.progress,
    required this.fillColor,
  });

  @override
  Widget build(BuildContext context) {
    final clamped = progress.clamp(0.0, 1.0);
    final duration = V3Motion.resolve(context, V3Motion.chart);

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : V3Size.contentDesignWidth;
        final fillWidth = totalWidth * clamped;

        return SizedBox(
          height: V3Space.navPadding,
          width: double.infinity,
          child: DecoratedBox(
            decoration: CoveShape.decoration(
              V3Radius.swatch,
              color: V3Colors.line,
              smoothing: V3Radius.smoothing,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: AnimatedContainer(
                duration: duration,
                curve: V3Motion.easing,
                width: fillWidth,
                height: V3Space.navPadding,
                decoration: CoveShape.decoration(
                  V3Radius.swatch,
                  color: fillColor,
                  smoothing: V3Radius.smoothing,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

