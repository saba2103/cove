import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/cove_currency_formatter.dart';
import '../../features/app_shell.dart';
import '../../features/notifications/notification_copy.dart'
    show kCommitmentAdvanceReminderHour;
import '../../sync/providers/active_home_provider.dart';
import '../accounts/account_label_format.dart';
import '../accounts/account_providers.dart';
import '../add/v3_add.dart';
import '../charts/v3_tick_bar.dart';
import '../commitments/commitment_backfill.dart'
    show parseCommitmentDateKey, parseCommitmentMonthKey;
import '../home/home_headline.dart';
import '../home/v3_home_data.dart' show v3HomeHeaderProvider;
import '../loans/loan_page_helpers.dart' show formatNextEmiCountdown;
import '../shell/v3_shell.dart';
import '../spends/spend_maths.dart' show fullSpendMonthName;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'saving_celebrations.dart';
import 'saving_data.dart';
import 'saving_maths.dart';
import 'saving_models.dart';
import 'saving_providers.dart';
import 'saving_sheet_helpers.dart';
import 'v3_saving_detail_sheet.dart';
import 'v3_saving_detail_widgets.dart';
import 'v3_saving_pickers.dart' show showV3SavingToast;
import 'v3_did_you_put_it_in_sheet.dart';
import 'v3_saving_celebration_page.dart';
import 'v3_saving_sheets.dart';
import 'v3_savings_page_sections.dart';

/// Green line under a reached goal (`486:24808`).
String formatGoalReachedLine(String goalName) => isV3GiftGoalName(goalName)
    ? 'You did it. The gift is ready.'
    : 'You did it.';

/// Title of the reached card (`486:24812`).
String formatGoalReachedCardTitle(String goalName) =>
    isV3GiftGoalName(goalName) ? 'Bought the gift?' : 'Used the money?';

/// "Every month" meta line ("On the 25th, by you" / "On the 25th, auto").
String formatGoalEveryMonthLine(ResolvedSavingSip sip) =>
    'On the ${formatSavingDayOrdinal(sip.dueDay)}, '
    '${sip.isAutoDebit ? 'auto' : 'by you'}';

/// "Remind me" detail value ("On the day, 9 AM").
String formatGoalRemindMeValue(int? daysBefore) {
  final label = formatSavingRemindMeLabel(daysBefore);
  if (daysBefore == null) return label;
  final h = kCommitmentAdvanceReminderHour % 24;
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$label, $h12 ${h < 12 ? 'AM' : 'PM'}';
}

/// Cove v3 goal page (`V3.6e`; Figma `486:24469` on track, `486:24632`
/// missed a month, `486:24808` reached). Also the goal with no SIP and no date,
/// the emergency fund goal and the read-only closed goal.
class V3GoalPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_goal_page');
  static const ValueKey<String> backKey = ValueKey<String>('v3_goal_back');
  static const ValueKey<String> editKey = ValueKey<String>('v3_goal_edit');
  static const ValueKey<String> titleKey = ValueKey<String>('v3_goal_title');
  static const ValueKey<String> subLineKey = ValueKey<String>('v3_goal_sub');
  static const ValueKey<String> missedCardKey =
      ValueKey<String>('v3_goal_missed_card');
  static const ValueKey<String> reachedCardKey =
      ValueKey<String>('v3_goal_reached_card');
  static const ValueKey<String> markUsedKey =
      ValueKey<String>('v3_goal_mark_used');
  static const ValueKey<String> keepSavedKey =
      ValueKey<String>('v3_goal_keep_saved');
  static const ValueKey<String> heroKey = ValueKey<String>('v3_goal_hero');
  static const ValueKey<String> amountLineKey =
      ValueKey<String>('v3_goal_amount_line');
  static const ValueKey<String> barKey = ValueKey<String>('v3_goal_bar');
  static const ValueKey<String> barStartKey =
      ValueKey<String>('v3_goal_bar_start');
  static const ValueKey<String> barEndKey = ValueKey<String>('v3_goal_bar_end');
  static const ValueKey<String> sizedForYouKey =
      ValueKey<String>('v3_goal_sized_for_you');
  static const ValueKey<String> addSavingKey =
      ValueKey<String>('v3_goal_add_saving');
  static const ValueKey<String> nextKey = ValueKey<String>('v3_goal_next');
  static const ValueKey<String> tickLinkKey =
      ValueKey<String>('v3_goal_tick_link');
  static const ValueKey<String> monthByMonthKey =
      ValueKey<String>('v3_goal_month_by_month');
  static const ValueKey<String> stripFooterKey =
      ValueKey<String>('v3_goal_strip_footer');
  static const ValueKey<String> allHistoryKey =
      ValueKey<String>('v3_goal_all_history');
  static const ValueKey<String> detailsKey = ValueKey<String>('v3_goal_details');
  static const ValueKey<String> closeLinkKey =
      ValueKey<String>('v3_goal_close_link');
  static const ValueKey<String> stubSheetKey =
      ValueKey<String>('v3_goal_stub_sheet');

  static ValueKey<String> detailRowKey(String label) =>
      ValueKey<String>('v3_goal_detail_$label');
  static ValueKey<String> entryRowKey(String entryId) =>
      ValueKey<String>('v3_goal_entry_$entryId');

  /// One-time entries shown on the page; the rest sit behind "All history".
  static const int entriesOnPage = 3;

  final String goalId;
  final ScrollController? scrollController;
  final bool hasBottomNav;
  final bool? isDebugBuildOverride;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  /// Savings' toast host, passed when Savings opens the page.
  final V3ToastHostState? returnToastHost;

  /// Test hooks. When `null`, Did you put it in and Skip use the V3.6f sheet
  /// and writes, Mark it used and Keep it saved the V3.6h writes; All history
  /// opens a debug-only stub sheet.
  final ValueChanged<V3ComingUpSipItem>? onOpenDidYouPutItIn;
  final ValueChanged<V3ComingUpSipItem>? onSkipThisMonth;
  final ValueChanged<V3GoalMaths>? onMarkUsed;
  final ValueChanged<V3GoalMaths>? onKeepSaved;
  final VoidCallback? onOpenAllHistory;

  const V3GoalPage({
    super.key,
    required this.goalId,
    this.scrollController,
    this.hasBottomNav = true,
    this.isDebugBuildOverride,
    this.onSelectNavPlace,
    this.returnToastHost,
    this.onOpenDidYouPutItIn,
    this.onSkipThisMonth,
    this.onMarkUsed,
    this.onKeepSaved,
    this.onOpenAllHistory,
  });

  static const String routeName = kV3GoalRouteName;

  static Future<void> push(
    BuildContext context, {
    required String goalId,
    bool hasBottomNav = true,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
    V3ToastHostState? returnToastHost,
  }) {
    return Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        settings: const RouteSettings(name: routeName),
        builder: (_) => V3GoalPage(
          goalId: goalId,
          hasBottomNav: hasBottomNav,
          onSelectNavPlace: onSelectNavPlace,
          returnToastHost: returnToastHost,
        ),
      ),
    );
  }

  @override
  ConsumerState<V3GoalPage> createState() => _V3GoalPageState();
}

class _V3GoalPageState extends ConsumerState<V3GoalPage> {
  final GlobalKey<V3ToastHostState> _localToastHostKey =
      GlobalKey<V3ToastHostState>();
  final ScrollController _fallbackController = ScrollController();
  bool _busy = false;

  ScrollController get _controller =>
      widget.scrollController ?? _fallbackController;
  bool get _isDebugBuild => widget.isDebugBuildOverride ?? kDebugMode;

  @override
  void dispose() {
    _fallbackController.dispose();
    super.dispose();
  }

  V3ToastHostState? _toastHost(BuildContext context) =>
      V3ToastHost.maybeOf(context) ?? _localToastHostKey.currentState;

  Future<void> _openStub(BuildContext context, String title) async {
    if (!_isDebugBuild) return;
    await V3Sheet.show<void>(
      context: context,
      builder: (_) => Padding(
        key: V3GoalPage.stubSheetKey,
        padding: const EdgeInsets.fromLTRB(
          V3Space.pageMargin,
          V3Space.lg,
          V3Space.pageMargin,
          V3Space.sheetBottom,
        ),
        child: Text(title, style: V3Text.sheetTitle.copyWith(color: V3Colors.ink)),
      ),
    );
  }

  void _didYouPutItIn(BuildContext context, V3ComingUpSipItem item) {
    if (widget.onOpenDidYouPutItIn != null) {
      widget.onOpenDidYouPutItIn!(item);
      return;
    }
    unawaited(
      openDidYouPutItInSheet(context, item: item, toastHost: _toastHost(context)),
    );
  }

  void _skip(BuildContext context, V3ComingUpSipItem item) {
    if (widget.onSkipThisMonth != null) {
      widget.onSkipThisMonth!(item);
      return;
    }
    unawaited(
      skipSavingInstalment(
        ref: ref,
        context: context,
        item: item,
        toastHost: _toastHost(context),
      ),
    );
  }

  /// Savings' toast host, so "Used. Goal closed · Undo" shows after the
  /// goal page has gone.
  V3ToastHostState? _returnHost(BuildContext context) =>
      widget.returnToastHost ?? _toastHost(context);

  void _markUsed(
    BuildContext context,
    V3GoalMaths goal,
    V3SavingCelebrationData data,
  ) {
    if (widget.onMarkUsed != null) {
      widget.onMarkUsed!(goal);
      return;
    }
    unawaited(
      markSavingGoalUsed(
        ref: ref,
        context: context,
        data: data,
        toastHost: _returnHost(context),
      ),
    );
  }

  void _keepSaved(
    BuildContext context,
    V3GoalMaths goal,
    V3SavingCelebrationData data,
  ) {
    if (widget.onKeepSaved != null) {
      widget.onKeepSaved!(goal);
      return;
    }
    answerSavingCelebrationLater(ref: ref, context: context, data: data);
  }

  void _allHistory(BuildContext context) {
    if (widget.onOpenAllHistory != null) {
      widget.onOpenAllHistory!();
      return;
    }
    unawaited(_openStub(context, 'History'));
  }

  Future<void> _editGoal(BuildContext context) =>
      openEditGoal(context, widget.goalId, toastHost: _toastHost(context));

  Future<void> _editSip(BuildContext context, ResolvedSavingSip sip) =>
      openEditSaving(context, sip.subscriptionId, toastHost: _toastHost(context));

  Future<void> _addSaving(BuildContext context) => openAddSaving(
        context,
        tab: V3SavingTab.oneTime,
        goalId: widget.goalId,
        toastHost: _toastHost(context),
      );

  /// Close without using it (`V3.6e` item 7): confirm, then close; the money
  /// stays in Savings. Toast with Undo (Rule 6).
  Future<void> _closeGoal(BuildContext context) async {
    if (_busy) return;
    final host = _toastHost(context);
    final ok = await V3CloseGoalConfirmSheet.show(context);
    if (!ok || !context.mounted) return;
    setState(() => _busy = true);
    try {
      final result = await ref.read(savingsRepositoryProvider).closeGoal(
            id: widget.goalId,
            nowOverride: ref.read(homeClockNowProvider),
          );
      if (!context.mounted) return;
      showV3SavingToast(
        context: context,
        toastHost: host,
        message: 'Goal closed',
        onUndo: () => unawaited(result.undo()),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _handleNavSelect(BuildContext context, V3NavPlace place) {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).popUntil((r) => r.isFirst);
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

  Widget? _bottomBar(BuildContext hostContext) {
    final insideShell =
        hostContext.findAncestorWidgetOfExactType<V3Shell>() != null;
    if (!widget.hasBottomNav || insideShell) return null;
    return RepaintBoundary(
      child: Builder(
        builder: (navContext) => V3Nav(
          selected: V3NavPlace.money,
          onSelect: (p) => _handleNavSelect(navContext, p),
          onAdd: () => V3AddFlow.show(
            navContext,
            anchor: ref.read(homeClockNowProvider),
          ),
        ),
      ),
    );
  }

  Widget _sorted(double order, Widget child) => Semantics(
        sortKey: OrdinalSortKey(order),
        container: true,
        explicitChildNodes: true,
        child: RepaintBoundary(child: child),
      );

  Widget _buildPage(BuildContext hostContext) {
    final goal = ref.watch(v3GoalMathsByIdProvider(widget.goalId));
    final topPad = V3Scaffold.topPaddingFor(hostContext);
    final back = V3SavingBackButton(
      key: V3GoalPage.backKey,
      onTap: () => Navigator.of(hostContext).maybePop(),
    );
    if (goal == null) {
      return V3Scaffold(
        key: V3GoalPage.pageKey,
        controller: _controller,
        hasBottomNav: widget.hasBottomNav,
        topPadding: topPad,
        bottomBar: _bottomBar(hostContext),
        header: Align(alignment: Alignment.centerLeft, child: back),
        body: const SizedBox.shrink(),
      );
    }

    final now = ref.watch(homeClockNowProvider);
    final todayKey = formatSavingDateKey(DateTime(now.year, now.month, now.day));
    final comingUp = ref.watch(v3ComingUpSummaryProvider);
    final hasPartner = ref.watch(activeHomeHasPartnerProvider);
    final partnerRaw = ref.watch(v3HomeHeaderProvider).partner?.name.trim();
    final partnerName =
        (partnerRaw != null && partnerRaw.isNotEmpty) ? partnerRaw : 'Ancy';

    final isClosed = goal.isClosed;
    final sip = goal.linkedSips.where((s) => s.isActive).firstOrNull ??
        goal.linkedSips.firstOrNull;
    final activeSip = goal.hasActiveSip ? sip : null;

    V3ComingUpSipItem? missed;
    V3ComingUpSipItem? next;
    if (!isClosed && !goal.isReached) {
      missed = ref
          .watch(v3MissedSavingItemsProvider)
          .where((i) => i.goalId == goal.id)
          .firstOrNull;
      final open = [...comingUp.thisMonthItems, ...comingUp.nextMonthItems]
          .where((i) =>
              i.goalId == goal.id &&
              !i.isPutIn &&
              !i.isSkipped &&
              !i.isMissed &&
              i.dueOn.compareTo(todayKey) >= 0)
          .toList()
        ..sort((a, b) => a.dueOn.compareTo(b.dueOn));
      next = open.firstOrNull;
    }

    final celebration = isClosed
        ? null
        : ref.watch(v3SavingCelebrationCardForGoalProvider(goal.id));

    final body = <Widget>[];
    void add(double order, Widget w, {double gapBefore = 0}) {
      if (gapBefore > 0) body.add(SizedBox(height: gapBefore));
      body.add(_sorted(order, w));
    }

    // Top card: missed month, or the reached card (`486:24632`, `486:24808`).
    if (missed != null) {
      final parsed = parseCommitmentMonthKey(missed.monthKey);
      add(
        2,
        V3MissedSavingCard(
          key: V3GoalPage.missedCardKey,
          item: missed,
          targetOverride: fullSpendMonthName(parsed.month),
          onPutItIn: () => _didYouPutItIn(hostContext, missed!),
          onSkip: () => _skip(hostContext, missed!),
        ),
      );
    } else if (celebration != null) {
      add(
        2,
        celebration.isFundFull
            ? V3SavingCelebrationCard(
                key: V3GoalPage.reachedCardKey,
                data: celebration,
                toastHost: () => _returnHost(hostContext),
              )
            : V3SavingActionCard(
                key: V3GoalPage.reachedCardKey,
                title: formatGoalReachedCardTitle(goal.name),
                line: celebration.cardBody!,
                primaryLabel: 'Mark it used',
                secondaryLabel: 'Keep it saved',
                primaryKey: V3GoalPage.markUsedKey,
                secondaryKey: V3GoalPage.keepSavedKey,
                onPrimary: () => _markUsed(hostContext, goal, celebration),
                onSecondary: () => _keepSaved(hostContext, goal, celebration),
              ),
      );
    }

    add(
      3,
      _GoalHero(
        goal: goal,
        sip: activeSip,
        partnerName: partnerName,
        hasPartner: hasPartner,
        sizedForYou: goal.isEmergencyFund
            ? ref.watch(v3EmergencyFundSummaryProvider)
            : null,
      ),
      gapBefore: body.isEmpty ? 0 : V3Space.pickerSectionTop,
    );

    if (!isClosed && !goal.isReached && !goal.hasActiveSip) {
      add(
        3.5,
        Align(
          alignment: Alignment.centerLeft,
          child: V3Button.primary(
            key: V3GoalPage.addSavingKey,
            label: 'Add a saving',
            size: V3ButtonSize.small,
            onPressed: () => _addSaving(hostContext),
          ),
        ),
        gapBefore: V3Space.lg,
      );
    }

    if (next != null) {
      final item = next;
      add(
        4,
        _GoalNext(
          item: item,
          now: now,
          onTick: (missed == null && !item.isAuto)
              ? () => _didYouPutItIn(hostContext, item)
              : null,
        ),
        gapBefore: V3Space.xl,
      );
    }

    final strip = goal.monthStrip;
    if (strip != null && strip.circles.isNotEmpty) {
      add(
        5,
        _GoalMonthByMonth(strip: strip, reached: goal.isReached),
        gapBefore: V3Space.xl,
      );
    }

    final oneTime = goal.entries
        .where((e) =>
            savingAmountInPaise(e.amount) > 0 &&
            (e.source == SavingEntrySource.oneTime.wireValue ||
                e.source == SavingEntrySource.bringIn.wireValue))
        .toList()
      ..sort((a, b) => b.onDate.compareTo(a.onDate));
    if (oneTime.isNotEmpty) {
      final shown = oneTime.take(V3GoalPage.entriesOnPage).toList();
      add(
        6,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < shown.length; i++)
              V3SavingListRow(
                key: V3GoalPage.entryRowKey(shown[i].id),
                title: formatSavingDayShortMonth(shown[i].onDate),
                subtitle: '${formatSavingEntrySourceLabel(shown[i].source)} · '
                    '${formatSavingWhoShortLabel(SavingPutInBy.fromWire(shown[i].putInBy), partnerName: partnerName)}',
                amount: shown[i].amount,
                status: 'Put in',
                showSeparator: i < shown.length - 1,
                onTap: () => unawaited(
                  openSavingDetail(
                    hostContext,
                    shown[i].id,
                    toastHost: _toastHost(hostContext),
                  ),
                ),
              ),
            V3SavingArrowLink(
              linkKey: V3GoalPage.allHistoryKey,
              label: 'All history',
              onTap: () => _allHistory(hostContext),
            ),
          ],
        ),
        gapBefore: V3Space.md,
      );
    }

    add(
      7,
      _GoalDetails(
        goal: goal,
        sip: sip,
        readOnly: isClosed,
        partnerName: partnerName,
        hasPartner: hasPartner,
        onEditGoal: () => _editGoal(hostContext),
        onEditSip: sip == null ? null : () => _editSip(hostContext, sip),
      ),
      gapBefore: V3Space.xl,
    );
    if (!isClosed && !goal.isReached) {
      add(
        8,
        V3SavingArrowLink(
          linkKey: V3GoalPage.closeLinkKey,
          label: 'Used the money? Close the goal',
          onTap: () => _closeGoal(hostContext),
        ),
      );
    }

    final subLine = sip?.name.trim();
    return V3Scaffold(
      key: V3GoalPage.pageKey,
      controller: _controller,
      hasBottomNav: widget.hasBottomNav,
      topPadding: topPad,
      headerGap: V3Space.lg,
      bottomBar: _bottomBar(hostContext),
      header: _sorted(
        1,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                back,
                if (!isClosed)
                  V3Button.secondary(
                    key: V3GoalPage.editKey,
                    label: 'Edit',
                    size: V3ButtonSize.small,
                    semanticLabel: 'Edit ${goal.name}',
                    onPressed: () => _editGoal(hostContext),
                  ),
              ],
            ),
            const SizedBox(height: V3Space.gridGap),
            Semantics(
              header: true,
              child: Text(
                goal.name,
                key: V3GoalPage.titleKey,
                style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
              ),
            ),
            if (subLine != null && subLine.isNotEmpty) ...[
              const SizedBox(height: V3Space.xs),
              Text(
                subLine,
                key: V3GoalPage.subLineKey,
                style: V3Text.cardTitle.copyWith(
                  fontWeight: FontWeight.w500,
                  color: V3Colors.graphite,
                ),
              ),
            ],
          ],
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: body,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final child = Builder(builder: _buildPage);
    if (V3ToastHost.maybeOf(context) != null) return child;
    return V3ToastHost(
      key: _localToastHostKey,
      aboveNavBar: widget.hasBottomNav,
      child: child,
    );
  }
}

// =============================================================================
// Hero: caps, big amount, the amount line, the tick bar and the two stats
// =============================================================================

class _GoalHero extends StatelessWidget {
  final V3GoalMaths goal;
  final ResolvedSavingSip? sip;
  final String partnerName;
  final bool hasPartner;
  final V3EmergencyFundSummary? sizedForYou;

  const _GoalHero({
    required this.goal,
    required this.sip,
    required this.partnerName,
    required this.hasPartner,
    required this.sizedForYou,
  });

  String _monthCaps(String monthKey) =>
      formatSavingMonthFullYear(monthKey).toUpperCase();

  @override
  Widget build(BuildContext context) {
    final caps = V3Text.widgetCaps.copyWith(color: V3Colors.graphite);
    final monoCaps = V3Text.monoCaps.copyWith(
      fontWeight: FontWeight.w400,
      color: V3Colors.graphite,
    );
    final reached = goal.isReached;
    final closed = goal.isClosed;
    final leftCaps = (reached || closed) ? 'PUT IN' : 'PUT IN SO FAR';

    final Widget rightCaps = reached
        ? Text(
            'GOAL REACHED',
            style: caps.copyWith(color: V3Colors.goodTextOnBg),
          )
        : goal.targetPaise > 0
            ? Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '${goal.percentThere}%', style: monoCaps),
                    TextSpan(text: ' THERE', style: caps),
                  ],
                ),
              )
            : const SizedBox.shrink();

    // The line under the amount.
    final prose = V3Text.secondary.copyWith(color: V3Colors.graphite);
    final mono = prose.copyWith(
      fontFamily: V3Text.monoFamily,
      fontWeight: FontWeight.w400,
    );
    final List<InlineSpan> lineSpans;
    if (closed && goal.goal.usedOn != null) {
      lineSpans = V3InlineMonoText.buildSpans(
        input: 'Used on ${formatSavingDayMonthFullYear(goal.goal.usedOn!)}.',
        prose: prose,
        mono: mono,
      );
    } else if (reached) {
      final good = prose.copyWith(color: V3Colors.goodTextOnBg);
      lineSpans = [
        TextSpan(text: formatGoalReachedLine(goal.name), style: good),
      ];
    } else {
      final ofText = 'Of ${formatSavingFullAmount(goal.targetAmount)}.';
      final extra = goal.isBehind && goal.doneByLabel != null
          ? ' ${goal.behindLabel} · ${goal.doneByLabel}.'
          : (goal.putInPaise == 0 && goal.unstartedFirstSipDateKey != null
              ? ' First one on ${formatSavingDayShortMonth(goal.unstartedFirstSipDateKey!)}.'
              : '');
      final burnt = goal.isBehind;
      lineSpans = [
        TextSpan(
          style: prose,
          children: V3InlineMonoText.buildSpans(
            input: ofText,
            prose: prose,
            mono: mono,
          ),
        ),
        if (extra.isNotEmpty)
          TextSpan(
            style: burnt ? prose.copyWith(color: V3Colors.burnt) : prose,
            children: V3InlineMonoText.buildSpans(
              input: extra,
              prose: burnt ? prose.copyWith(color: V3Colors.burnt) : prose,
              mono: burnt ? mono.copyWith(color: V3Colors.burnt) : mono,
            ),
          ),
      ];
    }

    final startMonth = goal.goal.startedOn.length >= 7
        ? goal.goal.startedOn.substring(0, 7)
        : null;
    final endMonth = goal.doneByMonthKey ?? goal.goal.targetMonth;
    final share = goal.targetPaise > 0
        ? (goal.putInPaise / goal.targetPaise).clamp(0.0, 1.0)
        : 0.0;
    final startLabel = startMonth != null && isValidSavingMonthKey(startMonth)
        ? _monthCaps(startMonth)
        : '';
    final endLabel = endMonth != null && isValidSavingMonthKey(endMonth)
        ? _monthCaps(endMonth)
        : '';

    final Widget stats;
    if (reached || closed) {
      final w = goal.whoPutIn;
      stats = V3SavingStatPair(
        left: V3SavingStatTile(
          label: 'YOU PUT IN',
          amount: w.youAmount,
          meta: '${w.youSharePct}%',
          metaIsMono: true,
        ),
        right: hasPartner
            ? V3SavingStatTile(
                label: '${partnerName.toUpperCase()} PUT IN',
                amount: w.ancyAmount,
                meta: '${w.ancySharePct}%',
                metaIsMono: true,
              )
            : null,
      );
    } else {
      stats = V3SavingStatPair(
        left: V3SavingStatTile(
          label: 'LEFT TO PUT IN',
          amount: goal.leftToPutIn,
          meta: goal.monthsLeftLabel,
        ),
        right: sip != null
            ? V3SavingStatTile(
                label: 'EVERY MONTH',
                amount: goal.everyMonth,
                meta: formatGoalEveryMonthLine(sip!),
              )
            : null,
      );
    }

    final ef = sizedForYou;
    final showSized = ef != null && ef.goal.id == goal.id && !closed;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(leftCaps, style: caps)),
            rightCaps,
          ],
        ),
        const SizedBox(height: V3Space.sm),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: CoveAmount(
            key: V3GoalPage.heroKey,
            amount: goal.putIn,
            compact: false,
            style: V3Text.monoAmountInput,
            color: V3Colors.ink,
          ),
        ),
        const SizedBox(height: V3Space.xs),
        Text.rich(
          TextSpan(style: prose, children: lineSpans),
          key: V3GoalPage.amountLineKey,
        ),
        const SizedBox(height: V3Space.lg),
        V3TickBar(
          key: V3GoalPage.barKey,
          count: 40,
          filledShare: share,
          color: V3Colors.good,
          height: V3Size.avatar,
          strokeWidth: V3Size.iconStroke,
          expand: true,
          semanticLabel: '${goal.percentThere}% of the goal put in',
        ),
        const SizedBox(height: V3Space.sm),
        Row(
          children: [
            Expanded(
              child: Text(
                startLabel,
                key: V3GoalPage.barStartKey,
                style: V3Text.monoSmall.copyWith(
                  fontWeight: FontWeight.w400,
                  color: V3Colors.graphite,
                ),
              ),
            ),
            Text(
              endLabel,
              key: V3GoalPage.barEndKey,
              style: V3Text.monoSmall.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.ink,
              ),
            ),
          ],
        ),
        const SizedBox(height: V3Space.lg),
        stats,
        if (showSized && ef.explanationLine != null) ...[
          const SizedBox(height: V3Space.lg),
          Column(
            key: V3GoalPage.sizedForYouKey,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text('SIZED FOR YOU', style: caps)),
                  Text(
                    '₹${formatCoveAmount(ef.sizedForYou, compact: true)}',
                    style: V3Text.monoSmall.copyWith(
                      fontWeight: FontWeight.w400,
                      color: V3Colors.ink,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: V3Space.xs),
              V3SavingMetaLine(ef.explanationLine!, style: V3Text.secondary),
            ],
          ),
        ],
      ],
    );
  }
}

// =============================================================================
// Next (`486:24496`)
// =============================================================================

class _GoalNext extends StatelessWidget {
  final V3ComingUpSipItem item;
  final DateTime now;
  final VoidCallback? onTick;

  const _GoalNext({required this.item, required this.now, this.onTick});

  @override
  Widget build(BuildContext context) {
    final today = DateTime(now.year, now.month, now.day);
    final due = parseCommitmentDateKey(item.dueOn);
    final days = DateTime.utc(due.year, due.month, due.day)
        .difference(DateTime.utc(today.year, today.month, today.day))
        .inDays;
    final remind = item.sip.subscription.remindDaysBefore;
    String? reminder;
    if (item.isAuto) {
      reminder = 'Cove marks it saved';
    } else if (remind == 0) {
      reminder = 'Reminder that morning';
    } else if (remind != null && remind > 0) {
      final r = DateTime(due.year, due.month, due.day - remind);
      reminder = 'Reminder on ${formatSavingWeekdayDayMonth(formatSavingDateKey(r))}';
    }
    return Column(
      key: V3GoalPage.nextKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        V3Section(
          label: 'Next',
          trailing: V3SectionMeta(formatNextEmiCountdown(days)),
        ),
        Semantics(
          container: true,
          label: [item.formattedDate, ?reminder].join('. '),
          excludeSemantics: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: V3Space.cardPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                V3InlineMonoText(
                  text: item.formattedDate,
                  proseStyle: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                  monoStyle: V3Text.monoAmount.copyWith(color: V3Colors.ink),
                ),
                if (reminder != null) ...[
                  const SizedBox(height: V3Space.xxs),
                  V3SavingMetaLine(reminder, style: V3Text.secondary),
                ],
              ],
            ),
          ),
        ),
        if (onTick != null)
          V3SavingArrowLink(
            linkKey: V3GoalPage.tickLinkKey,
            label: 'Put it in already? Tick it',
            onTap: onTick!,
          ),
      ],
    );
  }
}

// =============================================================================
// Month by month (`486:24518`)
// =============================================================================

class _GoalMonthByMonth extends StatelessWidget {
  final V3GoalMonthStrip strip;
  final bool reached;
  const _GoalMonthByMonth({required this.strip, required this.reached});

  @override
  Widget build(BuildContext context) {
    final footer = strip.footerLine;
    return Column(
      key: V3GoalPage.monthByMonthKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        V3Section(
          label: 'Month by month',
          trailing: V3SectionMeta(strip.countLabel),
        ),
        const SizedBox(height: V3Space.md),
        V3GoalMonthCircles(circles: strip.circles),
        if (footer != null) ...[
          const SizedBox(height: V3Space.md),
          V3SavingMetaLine(
            footer,
            key: V3GoalPage.stripFooterKey,
            style: V3Text.secondary,
            color: reached ? V3Colors.goodTextOnBg : V3Colors.graphite,
          ),
        ],
      ],
    );
  }
}

// =============================================================================
// Details (`486:24550`)
// =============================================================================

class _GoalDetails extends ConsumerWidget {
  final V3GoalMaths goal;
  final ResolvedSavingSip? sip;
  final bool readOnly;
  final String partnerName;
  final bool hasPartner;
  final VoidCallback onEditGoal;
  final VoidCallback? onEditSip;

  const _GoalDetails({
    required this.goal,
    required this.sip,
    required this.readOnly,
    required this.partnerName,
    required this.hasPartner,
    required this.onEditGoal,
    required this.onEditSip,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = <({String label, String value, bool isAdd, VoidCallback? onTap})>[];
    void row(String label, String value, VoidCallback? onTap, {bool isAdd = false}) {
      rows.add((
        label: label,
        value: value,
        isAdd: isAdd,
        onTap: readOnly ? null : onTap,
      ));
    }

    row('Goal', formatSavingFullAmount(goal.targetAmount), onEditGoal);
    final s = sip;
    if (s != null) {
      row('Category', s.kindDisplayLabel, onEditSip);
      final held = s.heldWith.trim();
      row('Held with', held.isEmpty ? 'Add' : held, onEditSip, isAdd: held.isEmpty);
      final account = s.accountRef == null
          ? null
          : ref.watch(v3RawAccountByIdProvider(s.accountRef!));
      final how = s.isAutoDebit ? 'auto-debit' : 'by you';
      final paidFrom = account != null
          ? '${formatAccountDisplayLabel(nickname: account.nickname, last4: account.last4)}, $how'
          : (s.isAutoDebit ? 'Auto-debit' : 'By you');
      row('Paid from', paidFrom, onEditSip);
    }
    final who = SavingPutInBy.fromWire(goal.goal.putInBy);
    row(
      'Who puts in',
      !hasPartner
          ? 'You'
          : switch (who) {
              SavingPutInBy.both => 'Both of you',
              SavingPutInBy.you => 'You',
              SavingPutInBy.ancy => partnerName,
            },
      onEditGoal,
    );
    if (s != null) {
      row(
        'Remind me',
        formatGoalRemindMeValue(s.subscription.remindDaysBefore),
        onEditSip,
      );
    }

    return Column(
      key: V3GoalPage.detailsKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        V3Section(
          label: 'Details',
          trailing: readOnly ? null : const V3SectionMeta('Edit anytime'),
        ),
        for (var i = 0; i < rows.length; i++)
          V3SavingDetailRow(
            key: V3GoalPage.detailRowKey(rows[i].label),
            label: rows[i].label,
            value: rows[i].value,
            isAdd: rows[i].isAdd,
            showSeparator: i < rows.length - 1,
            onTap: rows[i].onTap,
          ),
      ],
    );
  }
}

// =============================================================================
// Close the goal without using it (`V3.6e` item 7; no frame, flagged)
// =============================================================================

class V3CloseGoalConfirmSheet extends StatelessWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_close_goal_confirm_sheet');
  static const ValueKey<String> confirmKey =
      ValueKey<String>('v3_close_goal_confirm');
  static const ValueKey<String> keepKey =
      ValueKey<String>('v3_close_goal_keep');

  final VoidCallback onConfirm;
  final VoidCallback onKeep;

  const V3CloseGoalConfirmSheet({
    super.key,
    required this.onConfirm,
    required this.onKeep,
  });

  static Future<bool> show(BuildContext context) async {
    final res = await V3Sheet.show<bool>(
      context: context,
      barrierLabel: 'Keep it',
      builder: (c) => V3CloseGoalConfirmSheet(
        onConfirm: () => Navigator.of(c).pop(true),
        onKeep: () => Navigator.of(c).pop(false),
      ),
    );
    return res == true;
  }

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    final confirm = V3Button.primary(
      key: confirmKey,
      label: 'Close the goal',
      size: V3ButtonSize.compact,
      expand: true,
      onPressed: onConfirm,
    );
    final keep = V3Button.secondary(
      key: keepKey,
      label: 'Keep it',
      size: V3ButtonSize.compact,
      expand: true,
      onPressed: onKeep,
    );
    return V3Sheet(
      key: sheetKey,
      title: 'Close this goal?',
      onDismiss: onKeep,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'The money stays in Savings.',
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.lg),
          if (scale > 1.35)
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [confirm, const SizedBox(height: V3Space.gridGap), keep],
            )
          else
            Row(
              children: [
                Expanded(child: confirm),
                const SizedBox(width: V3Space.gridGap),
                Expanded(child: keep),
              ],
            ),
        ],
      ),
    );
  }
}
