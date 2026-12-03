import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../features/auth/auth_controller.dart';
import '../../sync/providers/active_home_provider.dart';
import '../add/v3_inline_mono_text.dart';
import '../charts/v3_chart_motion.dart';
import '../home/home_headline.dart' show homeClockNowProvider;
import '../home/v3_home_data.dart';
import '../money/money_providers.dart' show v3SavingsGoalsProvider;
import '../money/money_sources.dart' show MoneyGoalSummary;
import '../savings/saving_providers.dart'
    show v3ActiveSavingGoalReadModelsProvider;
import '../savings/saving_quick_put_in.dart';
import '../savings/saving_sheet_helpers.dart'
    show V3SavingTab, formatSavingSavedToastMessage;
import '../spends/budget_months.dart';
import '../spends/spend_maths.dart';
import '../spends/spend_providers.dart';
import '../spends/v3_budget_held_celebration_page.dart';
import '../spends/v3_budget_setup_sheet.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'report_data.dart';
import 'report_maths.dart';
import 'report_providers.dart';

/// Returns `true` when the topmost route on [context]'s [Navigator] is a modal
/// [PopupRoute] (dialog, bottom sheet, menu, or `showGeneralDialog`).
bool _hasTopPopupRoute(BuildContext context) {
  final nav = Navigator.maybeOf(context);
  if (nav == null) return false;
  Route<dynamic>? topRoute;
  nav.popUntil((route) {
    topRoute = route;
    return true;
  });
  return topRoute is PopupRoute<dynamic>;
}

const double _kLargeTextStackThreshold = 1.35;
const double _kThreeColumnMinWidth = 260.0;
const double _kTwoCardMinWidth = 260.0;

/// Coordinates one-time automatic presentation of [V3MonthReportSheet] on or
/// after the 1st of the month (`V3.3g` item 1 & `V3.3f` item 3):
///
/// - Opens **once per person** (`userId`) for the completed month returned by
///   [v3ReportToOpenOnceProvider].
/// - **Never** opens on top of an open modal sheet or the `+` Add flow
///   ([V3Sheet.hasOpenModalSheet] or non-current route).
/// - **Never** opens at the same moment as [V3BudgetHeldCelebrationPage]: when
///   the ended month held its budget, the celebration page opens first and the
///   report opens once the celebration is dismissed.
/// - Dismissing the sheet without tapping `"Mark as seen"` records `"Later"`
///   per `(homeId, userId)` via [v3ReportDismissedLaterMonthsProvider],
///   suppressing auto-reopen for that person while keeping `LocalMoneyDateMarks`
///   unseen and keeping the report card/link available.
abstract final class V3MonthReportAutoOpenGate {
  static bool _isPresenting = false;

  static bool get isPresenting => _isPresenting;

  /// Clears static gate state between isolated widget tests.
  static void resetTestState() {
    _isPresenting = false;
  }

  /// Evaluates and presents the pending monthly report after the current frame
  /// when all safety guards pass.
  static void maybePresentPostFrame({
    required BuildContext context,
    required WidgetRef ref,
  }) {
    if (_isPresenting) return;
    if (V3BudgetHeldCelebrationGate.isPresenting) return;
    if (V3Sheet.hasOpenModalSheet || _hasTopPopupRoute(context)) return;
    if (ref.read(v3PendingBudgetHeldCelebrationProvider) != null) return;
    final pendingMonth = ref.read(v3ReportToOpenOnceProvider);
    if (pendingMonth == null) return;

    _isPresenting = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        if (!context.mounted) return;
        await ref
            .read(v3BudgetHeldSeenMonthsProvider.notifier)
            .ensureHydrated();
        await ref
            .read(v3ReportDismissedLaterMonthsProvider.notifier)
            .ensureHydrated();
        if (!context.mounted) return;

        // Re-check every guard after async SharedPreferences hydration.
        if (V3BudgetHeldCelebrationGate.isPresenting) return;
        if (V3Sheet.hasOpenModalSheet || _hasTopPopupRoute(context)) return;
        if (ref.read(v3PendingBudgetHeldCelebrationProvider) != null) return;

        final targetMonth = ref.read(v3ReportToOpenOnceProvider);
        if (targetMonth == null) return;

        await V3MonthReportSheet.show(
          context: context,
          month: targetMonth,
          recordDismissAsLater: true,
        );
      } finally {
        _isPresenting = false;
      }
    });
  }
}

/// Tall monthly report bottom sheet (`V3.3g`; Figma `486:14738` October went
/// over & `486:15058` September held; `spends.js:369-404` & `wave1.js:443-468`).
///
/// Sections rendered in strict visual and screen-reader order from
/// [v3ReportForMonthProvider]:
/// 1. Top bar (`48dp` isometric report icon + right date stamp) & `<Month> report`
///    title (`32dp` Bold).
/// 2. Hero (`SPENT IN <MONTH>`, `BUDGET ₹...`, hero `CoveAmount`, burnt/green
///    over/under line, previous-month comparison line, 2-part `10dp` bar).
/// 3. `"What moved"` (`LOANS LEFT`, `SAVED`, `SPENT` three-column strip).
/// 4. `"Income and expenses"` (`Income`, `Expenses`, `Saved` rows + 3-part bar
///    + `Expenses X%`, `Saved Y%`, `Left ₹... · Z%`).
/// 5. `"Who spent"` (`V3.2f` two white `V3WidgetCard`s with avatar, share `%`,
///    amount, and spend count).
/// 6. `"Where it went"` (`MOST WENT TO` biggest category block + `THEN`
///    amount-sorted coloured bars using Reference category mark colours and
///    `V3Colors.midMark` for unmapped categories).
/// 7. `"Biggest spends"` (`01`, `02`, `03` numbered rows — no chips, no
///    `"Worth it?"`, no `"Next month's budget idea uses your answers."`).
/// 8. `"Over budget"` or `"Budgets"` (`All N held`) per-category 2-part bars.
/// 9. `"FOR <NEXT MONTH>"` suggestion card (`"Set <Month> budget"` opening
///    prefilled [V3BudgetSetupSheet], `"Keep it as is"` dismissing the card for
///    the month).
/// 9b. The left-over `"Put it in"` card (`486:15359`, `V3.6i` item 3) on a
///    past month held under budget, only when savings goals exist: goal chips
///    when there are several (emergency fund first), `"Put it in"` writes a
///    one-time saving dated today with Undo, `"Not now"` closes it; either
///    way it shows once per report. While the suggestion card is up it waits,
///    so the report keeps one burnt button.
/// 10. `"Money date"` (`"Ten minutes, both of you"`, `You` & partner avatars
///     with `"Not yet"` or green tick `"Seen"`, and white `"Mark as seen"`
///     button writing `LocalMoneyDateMarks` + `3.2s` toast + `Undo`).
class V3MonthReportSheet extends ConsumerStatefulWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_month_report_sheet');
  static const ValueKey<String> titleKey =
      ValueKey<String>('v3_month_report_title');
  static const ValueKey<String> stampKey =
      ValueKey<String>('v3_month_report_stamp');
  static const ValueKey<String> heroAmountKey =
      ValueKey<String>('v3_month_report_hero_amount');
  static const ValueKey<String> budgetStatusKey =
      ValueKey<String>('v3_month_report_budget_status');
  static const ValueKey<String> comparisonLineKey =
      ValueKey<String>('v3_month_report_comparison_line');
  static const ValueKey<String> headerBarKey =
      ValueKey<String>('v3_month_report_header_bar');
  static const ValueKey<String> whatMovedSectionKey =
      ValueKey<String>('v3_month_report_what_moved');
  static const ValueKey<String> incomeExpensesSectionKey =
      ValueKey<String>('v3_month_report_income_expenses');
  static const ValueKey<String> incomeExpensesBarKey =
      ValueKey<String>('v3_month_report_income_expenses_bar');
  static const ValueKey<String> whoSpentSectionKey =
      ValueKey<String>('v3_month_report_who_spent');
  static const ValueKey<String> whoSpentYouCardKey =
      ValueKey<String>('v3_month_report_who_you_card');
  static const ValueKey<String> whoSpentPartnerCardKey =
      ValueKey<String>('v3_month_report_who_partner_card');
  static const ValueKey<String> whereItWentSectionKey =
      ValueKey<String>('v3_month_report_where_it_went');
  static const ValueKey<String> biggestSpendsSectionKey =
      ValueKey<String>('v3_month_report_biggest_spends');
  static const ValueKey<String> categoryBudgetsSectionKey =
      ValueKey<String>('v3_month_report_category_budgets');
  static const ValueKey<String> suggestionCardKey =
      ValueKey<String>('v3_month_report_suggestion_card');
  static const ValueKey<String> suggestionSetBudgetButtonKey =
      ValueKey<String>('v3_month_report_set_budget_button');
  static const ValueKey<String> suggestionKeepAsIsButtonKey =
      ValueKey<String>('v3_month_report_keep_as_is_button');
  static const ValueKey<String> leftOverCardKey =
      ValueKey<String>('v3_month_report_left_over_card');
  static const ValueKey<String> leftOverBodyKey =
      ValueKey<String>('v3_month_report_left_over_body');
  static const ValueKey<String> leftOverPutInButtonKey =
      ValueKey<String>('v3_month_report_left_over_put_in_button');
  static const ValueKey<String> leftOverNotNowButtonKey =
      ValueKey<String>('v3_month_report_left_over_not_now_button');
  static ValueKey<String> leftOverGoalChipKey(String goalId) =>
      ValueKey<String>('v3_month_report_left_over_goal_$goalId');
  static const ValueKey<String> moneyDateSectionKey =
      ValueKey<String>('v3_month_report_money_date');
  static const ValueKey<String> markAsSeenButtonKey =
      ValueKey<String>('v3_month_report_mark_as_seen_button');
  static const ValueKey<String> moneyDateFootnoteKey =
      ValueKey<String>('v3_month_report_money_date_footnote');

  static ValueKey<String> categoryBarKey(String label) =>
      ValueKey<String>('v3_month_report_cat_bar_$label');

  /// Canonical `'YYYY-MM'` month to display (`'2026-10'`, `'2026-09'`, ...).
  final String month;

  /// Optional explicit [MonthReport] override (for isolated unit/golden pumps,
  /// e.g. testing a first month with no previous month).
  final MonthReport? reportOverride;

  /// Optional [ScrollController] forwarded to [V3Sheet] for scroll-piece goldens
  /// and programmatic scrolling.
  final ScrollController? scrollController;

  /// Invoked when the user taps the sheet grabber or drags down to dismiss.
  final VoidCallback? onDismiss;

  /// Optional host context above the modal dialog route.
  final BuildContext? hostContext;

  /// When `true` (used during animated [V3MonthReportSheet.show] slide-in),
  /// stages below-the-fold sections across the first 4 animation frames (`0..48ms`
  /// of the `240ms` sheet transition) so Frame 0 stays well under `16ms`.
  final bool progressiveMount;

  const V3MonthReportSheet({
    super.key,
    required this.month,
    this.reportOverride,
    this.scrollController,
    this.onDismiss,
    this.hostContext,
    this.progressiveMount = false,
  });

  /// Presents [V3MonthReportSheet] inside [V3Sheet.show] over [V3Colors.scrim].
  ///
  /// When [recordDismissAsLater] is `true` (default), closing the sheet while
  /// the current viewer still has not marked [month] as seen records `"Later"`
  /// in [v3ReportDismissedLaterMonthsProvider] so the report does not auto-open
  /// again for this person (`V3.3f` item 3 & `V3.3g` items 1 & 6).
  static Future<void> show({
    required BuildContext context,
    required String month,
    MonthReport? reportOverride,
    ScrollController? scrollController,
    bool recordDismissAsLater = true,
  }) async {
    assert(isValidBudgetMonthKey(month), 'Expected YYYY-MM month key: $month');
    final container = ProviderScope.containerOf(context, listen: false);
    final animateOpen = !MediaQuery.disableAnimationsOf(context);

    try {
      await V3Sheet.show<void>(
        context: context,
        barrierLabel: 'Close report',
        builder: (dialogContext) => V3ToastHost(
          aboveNavBar: false,
          child: V3MonthReportSheet(
            month: month,
            reportOverride: reportOverride,
            scrollController: scrollController,
            hostContext: context,
            progressiveMount: animateOpen,
            onDismiss: () => Navigator.of(dialogContext).pop(),
          ),
        ),
      );
    } finally {
      if (recordDismissAsLater) {
        final userId = container.read(authProvider).value?.id ??
            container.read(v3HomeHeaderProvider).currentUserId ??
            'local_user';
        final marks = container.read(v3EffectiveMoneyDateMarksProvider);
        final viewerHasSeen = marks.any(
          (m) => m.month == month && m.userId == userId,
        );
        if (!viewerHasSeen) {
          await container
              .read(v3ReportDismissedLaterMonthsProvider.notifier)
              .dismissLater(month);
        }
      }
    }
  }

  @override
  ConsumerState<V3MonthReportSheet> createState() => _V3MonthReportSheetState();
}

class _V3MonthReportSheetState extends ConsumerState<V3MonthReportSheet> {
  static const int _kFullMountStage = 4;

  bool _markingSeen = false;
  bool _puttingLeftOverIn = false;
  String? _leftOverGoalId;
  late int _mountStage;

  @override
  void initState() {
    super.initState();
    _mountStage = widget.progressiveMount ? 1 : _kFullMountStage;
    if (_mountStage < _kFullMountStage) {
      _scheduleNextMountStage();
    }
  }

  void _scheduleNextMountStage() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _mountStage >= _kFullMountStage) return;
      setState(() {
        _mountStage += 1;
      });
      if (_mountStage < _kFullMountStage) {
        _scheduleNextMountStage();
      }
    });
  }

  Future<void> _handleOpenSuggestedBudget(
    BuildContext context,
    ReportNextMonthSuggestion suggestion,
  ) async {
    final saved = await V3BudgetSetupSheet.show(
      context: context,
      monthOverride: suggestion.targetMonth,
      initialFocusCategoryLabel: suggestion.categoryLabel,
      initialTotalOverride: suggestion.suggestedTotalBudget,
      initialCategoriesOverride: suggestion.suggestedCategories,
    );
    if (saved && mounted) {
      await _handleKeepBudgetAsIs(widget.month);
    }
  }

  Future<void> _handleKeepBudgetAsIs(String reportMonth) async {
    await ref
        .read(v3DismissedReportSuggestionMonthsProvider.notifier)
        .dismiss(reportMonth);
  }

  V3ToastHostState? _toastHostFor(BuildContext context) =>
      V3ToastHost.maybeOf(context) ??
      (widget.hostContext != null && widget.hostContext!.mounted
          ? V3ToastHost.maybeOf(widget.hostContext!)
          : null);

  Future<void> _handlePutLeftOverIn(
    BuildContext context, {
    required String reportMonth,
    required double amount,
    required MoneyGoalSummary goal,
  }) async {
    if (_puttingLeftOverIn) return;
    setState(() => _puttingLeftOverIn = true);
    try {
      final handled = ref.read(v3ReportLeftOverHandledMonthsProvider.notifier);
      final toastHost = _toastHostFor(context);
      final result = await putOneTimeSavingIntoGoal(
        ref: ref,
        goalId: goal.id,
        amount: amount,
      );
      if (result == null) return;
      await handled.handle(reportMonth);
      toastHost?.show(
        CoveToastEntry(
          message: formatSavingSavedToastMessage(
            tab: V3SavingTab.oneTime,
            isEdit: false,
          ),
          undoLabel: 'Undo',
          onUndo: () {
            unawaited(() async {
              await result.undo();
              await handled.restore(reportMonth);
            }());
          },
        ),
      );
    } finally {
      if (mounted) setState(() => _puttingLeftOverIn = false);
    }
  }

  Future<void> _handleMarkAsSeen(
    BuildContext context,
    MonthReport report,
  ) async {
    if (_markingSeen) return;
    setState(() => _markingSeen = true);
    try {
      final partner = report.moneyDate.partner;
      final partnerUnseen = partner != null && !partner.hasSeen;
      final writeResult = await ref
          .read(moneyDateControllerProvider)
          .markSeen(month: report.month);

      if (!context.mounted) return;
      final toastMessage = partnerUnseen
          ? 'Seen. ${partner.label} gets a nudge tonight'
          : 'Marked as seen';

      final toastHost = _toastHostFor(context);
      toastHost?.show(
        CoveToastEntry(
          message: toastMessage,
          undoLabel: 'Undo',
          onUndo: () {
            unawaited(writeResult.undo());
          },
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _markingSeen = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final MonthReport report = widget.reportOverride ??
        ref.watch(v3ReportForMonthProvider(widget.month));
    final headerData = ref.watch(v3HomeHeaderProvider);
    final hasPartner = ref.watch(activeHomeHasPartnerProvider);
    final dismissedSuggestions =
        ref.watch(v3DismissedReportSuggestionMonthsProvider);

    final showSuggestionCard = report.nextMonthSuggestion != null &&
        !dismissedSuggestions.contains(report.month);

    // Left-over "Put it in" card (`V3.6i` item 3).
    final goals = ref.watch(v3SavingsGoalsProvider);
    final handledLeftOver = ref.watch(v3ReportLeftOverHandledMonthsProvider);
    final currentMonth = formatBudgetMonthKey(ref.watch(homeClockNowProvider));
    final leftOver = report.leftOverCard;
    final showLeftOverCard = leftOver != null &&
        leftOver.isVisible &&
        goals.isNotEmpty &&
        report.month.compareTo(currentMonth) < 0 &&
        !handledLeftOver.contains(report.month) &&
        !showSuggestionCard;
    MoneyGoalSummary? leftOverGoal;
    if (showLeftOverCard) {
      final emergencyIds = <String>{
        for (final g in ref.watch(v3ActiveSavingGoalReadModelsProvider))
          if (g.isEmergencyFund) g.id,
      };
      leftOverGoal = goals.firstWhere(
        (g) => g.id == _leftOverGoalId,
        orElse: () => goals.firstWhere(
          (g) => emergencyIds.contains(g.id),
          orElse: () => goals.first,
        ),
      );
    }

    return V3Sheet(
      key: V3MonthReportSheet.sheetKey,
      scrollController: widget.scrollController,
      onDismiss: widget.onDismiss,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Top bar + "<Month> report" title (`OrdinalSortKey(1.0)`).
          RepaintBoundary(
            child: Semantics(
              sortKey: const OrdinalSortKey(1.0),
              container: true,
              header: true,
              label: '${report.header.title}, ${report.header.stampLabel}',
              excludeSemantics: true,
              child: _ReportTitleHeader(header: report.header),
            ),
          ),
          const SizedBox(height: V3Space.lg),

          // 2. Hero spent, over/under line, comparison line, and 2-part bar (`OrdinalSortKey(2.0)`).
          RepaintBoundary(
            child: Semantics(
              sortKey: const OrdinalSortKey(2.0),
              container: true,
              label: _composeHeroSemanticLabel(report.header),
              excludeSemantics: true,
              child: _ReportHeroBlock(header: report.header),
            ),
          ),

          // 3. "What moved" (`OrdinalSortKey(3.0)`).
          RepaintBoundary(
            child: Semantics(
              sortKey: const OrdinalSortKey(3.0),
              container: true,
              explicitChildNodes: true,
              child: _ReportWhatMovedSection(whatMoved: report.whatMoved),
            ),
          ),

          if (_mountStage >= 2) ...[
            // 4. "Income and expenses" (`OrdinalSortKey(4.0)`).
            RepaintBoundary(
              child: Semantics(
                sortKey: const OrdinalSortKey(4.0),
                container: true,
                explicitChildNodes: true,
                child: _ReportIncomeAndExpensesSection(
                  data: report.incomeAndExpenses,
                ),
              ),
            ),

            // 5. "Who spent" — V3.2f two white cards (`OrdinalSortKey(5.0)`).
            RepaintBoundary(
              child: Semantics(
                sortKey: const OrdinalSortKey(5.0),
                container: true,
                explicitChildNodes: true,
                child: _ReportWhoSpentSection(
                  whoSpent: report.whoSpent,
                  hasPartner: hasPartner,
                  viewerAvatar: headerData.viewer,
                  partnerAvatar: headerData.partner ??
                      V3AvatarPerson(name: report.whoSpent.partner.label),
                ),
              ),
            ),
          ],

          if (_mountStage >= 3) ...[
            // 6. "Where it went" (`OrdinalSortKey(6.0)`).
            RepaintBoundary(
              child: Semantics(
                sortKey: const OrdinalSortKey(6.0),
                container: true,
                explicitChildNodes: true,
                child: _ReportWhereItWentSection(
                  whereItWent: report.whereItWent,
                ),
              ),
            ),

            // 7. "Biggest spends" — numbered, no chips, no "Worth it?" (`OrdinalSortKey(7.0)`).
            if (!report.biggestSpends.isEmpty)
              RepaintBoundary(
                child: Semantics(
                  sortKey: const OrdinalSortKey(7.0),
                  container: true,
                  explicitChildNodes: true,
                  child: _ReportBiggestSpendsSection(
                    biggestSpends: report.biggestSpends,
                  ),
                ),
              ),
          ],

          if (_mountStage >= 4) ...[
            // 8. "Over budget" or "Budgets" held list (`OrdinalSortKey(8.0)`).
            if (report.categoryBudgets.hasSection)
              RepaintBoundary(
                child: Semantics(
                  sortKey: const OrdinalSortKey(8.0),
                  container: true,
                  explicitChildNodes: true,
                  child: _ReportCategoryBudgetsSection(
                    section: report.categoryBudgets,
                  ),
                ),
              ),

            // 9. "FOR <NEXT MONTH>" suggestion card (`OrdinalSortKey(9.0)`).
            if (showSuggestionCard) ...[
              const SizedBox(height: V3Space.lg),
              RepaintBoundary(
                child: Semantics(
                  sortKey: const OrdinalSortKey(9.0),
                  container: true,
                  explicitChildNodes: true,
                  child: Builder(
                    builder: (cardCtx) => _ReportSuggestionCard(
                      suggestion: report.nextMonthSuggestion!,
                      onSetBudget: () => _handleOpenSuggestedBudget(
                        cardCtx,
                        report.nextMonthSuggestion!,
                      ),
                      onKeepAsIs: () => _handleKeepBudgetAsIs(report.month),
                    ),
                  ),
                ),
              ),
            ],

            // 9b. Left-over "Put it in" card (`OrdinalSortKey(9.5)`).
            if (showLeftOverCard && leftOverGoal != null) ...[
              const SizedBox(height: V3Space.lg),
              RepaintBoundary(
                child: Semantics(
                  sortKey: const OrdinalSortKey(9.5),
                  container: true,
                  explicitChildNodes: true,
                  child: Builder(
                    builder: (cardCtx) => _ReportLeftOverCard(
                      card: leftOver,
                      goals: goals,
                      selectedGoal: leftOverGoal!,
                      busy: _puttingLeftOverIn,
                      onSelectGoal: (id) =>
                          setState(() => _leftOverGoalId = id),
                      onPutIn: () => _handlePutLeftOverIn(
                        cardCtx,
                        reportMonth: report.month,
                        amount: leftOver.amount,
                        goal: leftOverGoal!,
                      ),
                      onNotNow: () => ref
                          .read(v3ReportLeftOverHandledMonthsProvider.notifier)
                          .handle(report.month),
                    ),
                  ),
                ),
              ),
            ],

            // 10. "Money date" (`OrdinalSortKey(10.0)`).
            RepaintBoundary(
              child: Semantics(
                sortKey: const OrdinalSortKey(10.0),
                container: true,
                explicitChildNodes: true,
                child: Builder(
                  builder: (mdCtx) => _ReportMoneyDateSection(
                    moneyDate: report.moneyDate,
                    viewerAvatar: headerData.viewer,
                    partnerAvatar: report.moneyDate.partner != null
                        ? (headerData.partner ??
                            V3AvatarPerson(
                              name: report.moneyDate.partner!.label,
                            ))
                        : null,
                    busy: _markingSeen,
                    onMarkAsSeen: () => _handleMarkAsSeen(mdCtx, report),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _composeHeroSemanticLabel(ReportHeader header) {
    final parts = <String>[
      'Spent in ${header.monthName}: ₹${formatCoveAmount(header.spent)}',
      if (header.hasBudget) 'of ₹${formatCoveAmount(header.budget!)} budget',
    ];
    final firstSentence = '${parts.join(' ')}.';
    final extra = <String>[
      firstSentence,
      if (header.budgetStatusLine != null) '${header.budgetStatusLine}.',
      if (header.previousMonthComparisonLine != null)
        '${header.previousMonthComparisonLine}.',
    ];
    return extra.join(' ');
  }
}

// =============================================================================
// 1 & 2. TITLE & HERO
// =============================================================================

class _ReportTitleHeader extends StatelessWidget {
  final ReportHeader header;

  const _ReportTitleHeader({required this.header});

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final stampWidget = Text(
      header.stampLabel,
      key: V3MonthReportSheet.stampKey,
      style: V3Text.monoCaps.copyWith(color: V3Colors.graphite),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (textScale > _kLargeTextStackThreshold)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: V3Space.gridGap,
            runSpacing: V3Space.xs,
            children: [
              const V3PrimaryIcon(
                icon: V3PrimaryIconKey.report,
                size: V3Size.primaryIcon,
                excludeFromSemantics: true,
              ),
              stampWidget,
            ],
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const V3PrimaryIcon(
                icon: V3PrimaryIconKey.report,
                size: V3Size.primaryIcon,
                excludeFromSemantics: true,
              ),
              const Spacer(),
              stampWidget,
            ],
          ),
        const SizedBox(height: V3Space.md),
        Text(
          header.title,
          key: V3MonthReportSheet.titleKey,
          style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
        ),
      ],
    );
  }
}

class _ReportHeroBlock extends StatelessWidget {
  final ReportHeader header;

  const _ReportHeroBlock({required this.header});

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    final spentEyebrow = Text(
      header.spentEyebrow,
      style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
    );

    final Widget? budgetLabel = header.budgetLabel != null
        ? V3InlineMonoText(
            text: header.budgetLabel!,
            proseStyle: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoCaps.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          )
        : null;

    final statusColor =
        header.isOverBudget ? V3Colors.burnt : V3Colors.goodTextOnBg;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (budgetLabel == null)
          spentEyebrow
        else if (textScale > _kLargeTextStackThreshold)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: V3Space.gridGap,
            runSpacing: V3Space.xxs,
            children: [spentEyebrow, budgetLabel],
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: spentEyebrow),
              budgetLabel,
            ],
          ),
        const SizedBox(height: V3Space.sm),
        Align(
          alignment: Alignment.centerLeft,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: V3MonoFloorBox.figureOnly(
              child: CoveAmount(
                key: V3MonthReportSheet.heroAmountKey,
                amount: header.spent,
                compact: false,
                style: V3Text.monoAmountInput,
                color: V3Colors.ink,
              ),
            ),
          ),
        ),
        if (header.budgetStatusLine != null) ...[
          const SizedBox(height: V3Space.xs),
          V3InlineMonoText(
            key: V3MonthReportSheet.budgetStatusKey,
            text: header.budgetStatusLine!,
            proseStyle: V3Text.rowTitle.copyWith(color: statusColor),
            monoStyle: V3Text.monoAmount.copyWith(
              fontWeight: FontWeight.w400,
              color: statusColor,
            ),
          ),
        ],
        if (header.previousMonthComparisonLine != null) ...[
          const SizedBox(height: V3Space.xxs),
          V3InlineMonoText(
            key: V3MonthReportSheet.comparisonLineKey,
            text: header.previousMonthComparisonLine!,
            proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoSmall.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
        ],
        if (header.budgetBar != null) ...[
          const SizedBox(height: V3Space.md),
          _TwoSegmentBar(
            key: V3MonthReportSheet.headerBarKey,
            height: V3Space.sheetTopPadding,
            baseFraction: header.budgetBar!.baseFraction,
            tailFraction: header.budgetBar!.tailFraction,
            baseColor: V3Colors.midMark,
            tailColor: header.budgetBar!.isOverBudget
                ? V3Colors.burnt
                : V3Colors.good,
          ),
        ],
      ],
    );
  }
}

// =============================================================================
// 3. WHAT MOVED
// =============================================================================

class _ReportWhatMovedSection extends StatelessWidget {
  final ReportWhatMoved whatMoved;

  const _ReportWhatMovedSection({required this.whatMoved});

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final items = <ReportWhatMovedItem>[
      whatMoved.loansLeft,
      whatMoved.saved,
      whatMoved.spent,
    ];

    return Padding(
      key: V3MonthReportSheet.whatMovedSectionKey,
      padding: const EdgeInsets.only(top: V3Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const V3Section(label: 'What moved'),
          const SizedBox(height: V3Space.xs),
          LayoutBuilder(
            builder: (context, constraints) {
              final stackVertically = textScale > _kLargeTextStackThreshold ||
                  constraints.maxWidth < _kThreeColumnMinWidth;
              if (stackVertically) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < items.length; i++) ...[
                      if (i > 0) const SizedBox(height: V3Space.gridGap),
                      _WhatMovedCell(item: items[i]),
                    ],
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _WhatMovedCell(item: whatMoved.loansLeft)),
                  const SizedBox(width: V3Space.sm),
                  Expanded(child: _WhatMovedCell(item: whatMoved.saved)),
                  const SizedBox(width: V3Space.sm),
                  Expanded(child: _WhatMovedCell(item: whatMoved.spent)),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _WhatMovedCell extends StatelessWidget {
  final ReportWhatMovedItem item;

  const _WhatMovedCell({required this.item});

  String _composeSemanticLabel() {
    if (!item.hasDelta) {
      return '${item.label}: ${item.formattedAmount}.';
    }
    final dirWord = item.arrow == ReportChangeArrow.up ? 'up' : 'down';
    return '${item.label}: ${item.formattedAmount}, $dirWord ${item.deltaLabel}.';
  }

  @override
  Widget build(BuildContext context) {
    final deltaColor =
        item.isGood == true ? V3Colors.goodTextOnBg : V3Colors.burnt;
    final isUp = item.arrow == ReportChangeArrow.up;

    return Semantics(
      container: true,
      label: _composeSemanticLabel(),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            item.label,
            style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: V3MonoFloorBox.figureOnly(
              child: CoveAmount(
                amount: item.amount,
                compact: true,
                style: V3Text.planTitle.copyWith(fontWeight: FontWeight.w400),
                color: V3Colors.ink,
              ),
            ),
          ),
          if (item.hasDelta) ...[
            const SizedBox(height: V3Space.navPadding),
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ExcludeSemantics(
                  child: CustomPaint(
                    size: const Size(V3Space.sm, V3Space.navPadding),
                    painter: _DeltaTrianglePainter(
                      isUp: isUp,
                      color: deltaColor,
                    ),
                  ),
                ),
                const SizedBox(width: V3Space.xxs),
                Flexible(
                  child: V3InlineMonoText(
                    text: item.deltaLabel!,
                    proseStyle: V3Text.small.copyWith(
                      fontWeight: FontWeight.w600,
                      color: deltaColor,
                    ),
                    monoStyle: V3Text.monoCaps.copyWith(
                      fontWeight: FontWeight.w400,
                      color: deltaColor,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _DeltaTrianglePainter extends CustomPainter {
  final bool isUp;
  final Color color;

  const _DeltaTrianglePainter({
    required this.isUp,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final path = Path();
    if (isUp) {
      path
        ..moveTo(size.width / 2, 0)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
    } else {
      path
        ..moveTo(0, 0)
        ..lineTo(size.width, 0)
        ..lineTo(size.width / 2, size.height)
        ..close();
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _DeltaTrianglePainter oldDelegate) =>
      oldDelegate.isUp != isUp || oldDelegate.color != color;
}

// =============================================================================
// 4. INCOME AND EXPENSES
// =============================================================================

class _ReportIncomeAndExpensesSection extends StatelessWidget {
  final ReportIncomeAndExpenses data;

  const _ReportIncomeAndExpensesSection({required this.data});

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final leftColor =
        data.isLeftNegative ? V3Colors.burnt : V3Colors.goodTextOnBg;

    final expensesLegend = V3InlineMonoText(
      text: data.expensesLegendLabel,
      proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
      monoStyle: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
    );
    final savedLegend = V3InlineMonoText(
      text: data.savedLegendLabel,
      proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
      monoStyle: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
    );
    final leftLegend = V3InlineMonoText(
      text: data.leftLegendLabel,
      proseStyle: V3Text.small.copyWith(color: leftColor),
      monoStyle: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        color: leftColor,
      ),
    );

    return Padding(
      key: V3MonthReportSheet.incomeExpensesSectionKey,
      padding: const EdgeInsets.only(top: V3Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const V3Section(label: 'Income and expenses'),
          const SizedBox(height: V3Space.sm),
          _IncomeExpenseLine(
            title: 'Income',
            subtitle: data.incomeSubtitle,
            amount: data.income,
          ),
          const SizedBox(height: V3Space.gridGap),
          _IncomeExpenseLine(
            title: 'Expenses',
            subtitle: data.expensesSubtitle,
            amount: data.expenses,
          ),
          const SizedBox(height: V3Space.gridGap),
          _IncomeExpenseLine(
            title: 'Saved',
            amount: data.saved,
          ),
          const SizedBox(height: V3Space.gridGap),
          _ThreePartIncomeBar(
            key: V3MonthReportSheet.incomeExpensesBarKey,
            expensesPercent: data.expensesPercent,
            savedPercent: data.savedPercent,
            leftPercent: data.leftPercent,
          ),
          const SizedBox(height: V3Space.sm),
          if (textScale > _kLargeTextStackThreshold)
            Wrap(
              spacing: V3Space.gridGap,
              runSpacing: V3Space.xs,
              children: [expensesLegend, savedLegend, leftLegend],
            )
          else
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: V3Space.sm,
              runSpacing: V3Space.xs,
              children: [expensesLegend, savedLegend, leftLegend],
            ),
        ],
      ),
    );
  }
}

class _IncomeExpenseLine extends StatelessWidget {
  final String title;
  final String? subtitle;
  final double amount;

  const _IncomeExpenseLine({
    required this.title,
    this.subtitle,
    required this.amount,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final amtStr = '₹${formatCoveAmount(amount)}';
    final semLabel =
        subtitle != null ? '$title, $subtitle, $amtStr.' : '$title, $amtStr.';

    return Semantics(
      container: true,
      label: semLabel,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          CoveReflowRow(
            trailingGap: V3Space.gridGap,
            stackGap: V3Space.xxs,
            allowStack: textScale > _kLargeTextStackThreshold,
            body: Text(
              title,
              style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
            ),
            trailing: CoveAmount(
              amount: amount,
              compact: false,
              style: V3Text.monoAmount.copyWith(fontWeight: FontWeight.w400),
              color: V3Colors.ink,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: V3Space.xxs),
            V3InlineMonoText(
              text: subtitle!,
              proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
              monoStyle: V3Text.monoSmall.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.graphite,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ThreePartIncomeBar extends StatelessWidget {
  final int expensesPercent;
  final int savedPercent;
  final int leftPercent;

  const _ThreePartIncomeBar({
    super.key,
    required this.expensesPercent,
    required this.savedPercent,
    required this.leftPercent,
  });

  @override
  Widget build(BuildContext context) {
    final segments = <({int weight, Color color})>[
      if (expensesPercent > 0)
        (weight: expensesPercent, color: V3Colors.graphite),
      if (savedPercent > 0) (weight: savedPercent, color: V3Colors.midMark),
      if (leftPercent > 0) (weight: leftPercent, color: V3Colors.good),
    ];

    if (segments.isEmpty) {
      return ExcludeSemantics(
        child: Container(
          height: V3Space.sheetTopPadding,
          decoration: CoveShape.decoration(
            V3Radius.growthBar,
            color: V3Colors.line,
            smoothing: V3Radius.smoothing,
          ),
        ),
      );
    }

    final totalWeight =
        segments.fold<int>(0, (sum, seg) => sum + seg.weight);

    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          width: double.infinity,
          height: V3Space.sheetTopPadding,
          child: V3ChartTween(
            target: 1.0,
            builder: (context, progress) {
              return LayoutBuilder(
                builder: (context, constraints) {
                  final gapCount = segments.length - 1;
                  final totalGaps = gapCount * V3Space.xxs;
                  final usableWidth = (constraints.maxWidth - totalGaps)
                      .clamp(0.0, double.infinity);

                  return Row(
                    children: [
                      for (var i = 0; i < segments.length; i++) ...[
                        if (i > 0) const SizedBox(width: V3Space.xxs),
                        Container(
                          width: usableWidth *
                              (segments[i].weight / totalWeight) *
                              progress,
                          height: V3Space.sheetTopPadding,
                          decoration: CoveShape.decoration(
                            V3Radius.growthBar,
                            color: segments[i].color,
                            smoothing: V3Radius.smoothing,
                          ),
                        ),
                      ],
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// 5. WHO SPENT (V3.2f two white cards style + V3.3f count per person)
// =============================================================================

class _ReportWhoSpentSection extends StatelessWidget {
  final WhoSpentSummary whoSpent;
  final bool hasPartner;
  final V3AvatarPerson viewerAvatar;
  final V3AvatarPerson partnerAvatar;

  const _ReportWhoSpentSection({
    required this.whoSpent,
    required this.hasPartner,
    required this.viewerAvatar,
    required this.partnerAvatar,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    final youCard = _ReportWhoSpentCard(
      key: V3MonthReportSheet.whoSpentYouCardKey,
      share: whoSpent.viewer,
      personAvatar: viewerAvatar,
    );

    if (!hasPartner) {
      return Padding(
        key: V3MonthReportSheet.whoSpentSectionKey,
        padding: const EdgeInsets.only(top: V3Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const V3Section(label: 'Who spent'),
            const SizedBox(height: V3Space.sm),
            youCard,
          ],
        ),
      );
    }

    final partnerCard = _ReportWhoSpentCard(
      key: V3MonthReportSheet.whoSpentPartnerCardKey,
      share: whoSpent.partner,
      personAvatar: partnerAvatar,
    );

    return Padding(
      key: V3MonthReportSheet.whoSpentSectionKey,
      padding: const EdgeInsets.only(top: V3Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const V3Section(label: 'Who spent'),
          const SizedBox(height: V3Space.sm),
          LayoutBuilder(
            builder: (context, constraints) {
              final stackVertically = textScale > _kLargeTextStackThreshold ||
                  constraints.maxWidth < _kTwoCardMinWidth;
              if (stackVertically) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    youCard,
                    const SizedBox(height: V3Space.gridGap),
                    partnerCard,
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: youCard),
                  const SizedBox(width: V3Space.gridGap),
                  Expanded(child: partnerCard),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ReportWhoSpentCard extends StatelessWidget {
  final PersonSpendShare share;
  final V3AvatarPerson personAvatar;

  const _ReportWhoSpentCard({
    super.key,
    required this.share,
    required this.personAvatar,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final amountStr = '₹${formatCoveAmount(share.amount)}';
    final countStr =
        '${share.spendCount} ${share.spendCount == 1 ? 'spend' : 'spends'}';
    final spoken =
        '${share.label}: $amountStr, ${share.sharePercent} percent, $countStr.';

    final avatarAndName = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        V3AvatarStack(
          people: <V3AvatarPerson>[personAvatar],
          size: V3AvatarSize.s28,
        ),
        const SizedBox(width: V3Space.sm),
        Flexible(
          child: Text(
            share.label,
            style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
          ),
        ),
      ],
    );

    final sharePct = Text(
      '${share.sharePercent}%',
      style: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
    );

    return Semantics(
      container: true,
      label: spoken,
      excludeSemantics: true,
      child: V3WidgetCard(
        variant: V3CardVariant.paper,
        padding: const EdgeInsets.all(V3Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (textScale > _kLargeTextStackThreshold)
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: V3Space.sm,
                runSpacing: V3Space.xs,
                children: [avatarAndName, sharePct],
              )
            else
              Row(
                children: [
                  Expanded(child: avatarAndName),
                  const SizedBox(width: V3Space.xs),
                  sharePct,
                ],
              ),
            const SizedBox(height: V3Space.gridGap),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: V3MonoFloorBox.figureOnly(
                child: CoveAmount(
                  amount: share.amount,
                  compact: false,
                  style: V3Text.planTitle.copyWith(fontWeight: FontWeight.w400),
                  color: V3Colors.ink,
                ),
              ),
            ),
            const SizedBox(height: V3Space.xs),
            V3InlineMonoText(
              text: countStr,
              proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
              monoStyle: V3Text.monoSmall.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.graphite,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// 6. WHERE IT WENT
// =============================================================================

class _ReportWhereItWentSection extends StatelessWidget {
  final ReportWhereItWent whereItWent;

  const _ReportWhereItWentSection({required this.whereItWent});

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final trailingCount = V3InlineMonoText(
      text: whereItWent.countLabel,
      proseStyle: V3Text.small.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
      monoStyle: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
    );

    if (!whereItWent.hasSpends) {
      return Padding(
        key: V3MonthReportSheet.whereItWentSectionKey,
        padding: const EdgeInsets.only(top: V3Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            V3Section(label: 'Where it went', trailing: trailingCount),
            const SizedBox(height: V3Space.xs),
            Text(
              'No spends yet this month.',
              style: V3Text.small.copyWith(color: V3Colors.graphite),
            ),
          ],
        ),
      );
    }

    final top = whereItWent.topCategory!;
    final topSem =
        'Most went to ${top.label}: ₹${formatCoveAmount(top.total)}, ${top.subtitle}.';

    return Padding(
      key: V3MonthReportSheet.whereItWentSectionKey,
      padding: const EdgeInsets.only(top: V3Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          V3Section(label: 'Where it went', trailing: trailingCount),
          const SizedBox(height: V3Space.xs),
          Semantics(
            container: true,
            label: topSem,
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'MOST WENT TO',
                  style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
                ),
                const SizedBox(height: V3Space.navPadding),
                CoveReflowRow(
                  trailingGap: V3Space.gridGap,
                  stackGap: V3Space.xs,
                  allowStack: textScale > _kLargeTextStackThreshold,
                  body: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: V3Size.linkArrow,
                        height: V3Size.linkArrow,
                        decoration: CoveShape.decoration(
                          V3Radius.swatch,
                          color: top.markColor,
                          smoothing: V3Radius.smoothing,
                        ),
                      ),
                      const SizedBox(width: V3Space.sheetTopPadding),
                      Flexible(
                        child: Text(
                          top.label,
                          style: V3Text.planTitle.copyWith(color: V3Colors.ink),
                        ),
                      ),
                    ],
                  ),
                  trailing: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: V3MonoFloorBox.figureOnly(
                      child: CoveAmount(
                        amount: top.total,
                        compact: false,
                        style: V3Text.monoHero.copyWith(
                          fontWeight: FontWeight.w400,
                        ),
                        color: V3Colors.ink,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: V3Space.xs),
                V3InlineMonoText(
                  text: top.subtitle,
                  proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
                  monoStyle: V3Text.monoSmall.copyWith(
                    fontWeight: FontWeight.w400,
                    color: V3Colors.graphite,
                  ),
                ),
              ],
            ),
          ),
          if (whereItWent.restCategories.isNotEmpty) ...[
            const SizedBox(height: V3Space.md),
            Text(
              'THEN',
              style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
            ),
            const SizedBox(height: V3Space.xs),
            for (final entry in whereItWent.restCategories)
              _ReportRestCategoryBarRow(entry: entry),
          ],
        ],
      ),
    );
  }
}

class _ReportRestCategoryBarRow extends StatelessWidget {
  final ReportCategoryEntry entry;

  const _ReportRestCategoryBarRow({required this.entry});

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final semLabel =
        '${entry.label}: ₹${formatCoveAmount(entry.total)}, ${entry.sharePercent} percent.';

    return Semantics(
      container: true,
      label: semLabel,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: V3Space.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CoveReflowRow(
              trailingGap: V3Space.gridGap,
              stackGap: V3Space.xxs,
              allowStack: textScale > _kLargeTextStackThreshold,
              body: Text(
                entry.label,
                style: V3Text.secondary.copyWith(
                  fontWeight: FontWeight.w500,
                  color: V3Colors.ink,
                ),
              ),
              trailing: CoveAmount(
                amount: entry.total,
                compact: false,
                style: V3Text.monoRow.copyWith(fontWeight: FontWeight.w400),
                color: V3Colors.ink,
              ),
            ),
            const SizedBox(height: V3Space.navPadding),
            RepaintBoundary(
              child: SizedBox(
                width: double.infinity,
                height: V3Space.navPadding,
                child: V3ChartTween(
                  target: 1.0,
                  builder: (context, progress) {
                    return LayoutBuilder(
                      builder: (context, constraints) {
                        final barW = (constraints.maxWidth *
                                entry.barFractionOfTop *
                                progress)
                            .clamp(0.0, constraints.maxWidth);
                        return Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            key: V3MonthReportSheet.categoryBarKey(entry.label),
                            width: barW,
                            height: V3Space.navPadding,
                            decoration: CoveShape.decoration(
                              V3Radius.growthBar,
                              color: entry.markColor,
                              smoothing: V3Radius.smoothing,
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// 7. BIGGEST SPENDS (numbered, no chips, no "Worth it?" — POA decision 9)
// =============================================================================

class _ReportBiggestSpendsSection extends StatelessWidget {
  final ReportBiggestSpends biggestSpends;

  const _ReportBiggestSpendsSection({required this.biggestSpends});

  @override
  Widget build(BuildContext context) {
    final trailingShare = V3InlineMonoText(
      text: biggestSpends.shareLabel,
      proseStyle: V3Text.small.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
      monoStyle: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
    );

    return Padding(
      key: V3MonthReportSheet.biggestSpendsSectionKey,
      padding: const EdgeInsets.only(top: V3Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          V3Section(label: 'Biggest spends', trailing: trailingShare),
          for (var i = 0; i < biggestSpends.items.length; i++)
            _ReportBiggestSpendRow(
              item: biggestSpends.items[i],
              showBottomHairline: i < biggestSpends.items.length - 1,
            ),
        ],
      ),
    );
  }
}

class _ReportBiggestSpendRow extends StatelessWidget {
  final ReportBiggestSpendItem item;
  final bool showBottomHairline;

  const _ReportBiggestSpendRow({
    required this.item,
    required this.showBottomHairline,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final semLabel =
        '${item.rankLabel}. ${item.title}, ₹${formatCoveAmount(item.amount)}, ${item.subtitle}.';

    final leftColumn = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: V3Space.xxs),
          child: Text(
            item.rankLabel,
            style: V3Text.monoAmount.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
        ),
        const SizedBox(width: V3Space.gridGap),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                item.title,
                style: V3Text.rowTitle.copyWith(
                  fontWeight: FontWeight.w500,
                  color: V3Colors.ink,
                ),
              ),
              const SizedBox(height: V3Space.xs),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: V3Space.sm,
                    height: V3Space.sm,
                    decoration: CoveShape.decoration(
                      V3Radius.swatch,
                      color: item.categoryMarkColor,
                      smoothing: V3Radius.smoothing,
                    ),
                  ),
                  const SizedBox(width: V3Space.navPadding),
                  Expanded(
                    child: V3InlineMonoText(
                      text: item.subtitle,
                      proseStyle:
                          V3Text.small.copyWith(color: V3Colors.graphite),
                      monoStyle: V3Text.monoSmall.copyWith(
                        fontWeight: FontWeight.w400,
                        color: V3Colors.graphite,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          label: semLabel,
          excludeSemantics: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
            child: CoveReflowRow(
              trailingGap: V3Space.gridGap,
              stackGap: V3Space.xs,
              allowStack: textScale > _kLargeTextStackThreshold,
              body: leftColumn,
              trailing: CoveAmount(
                amount: item.amount,
                compact: false,
                style: V3Text.monoAmount.copyWith(fontWeight: FontWeight.w400),
                color: V3Colors.ink,
              ),
            ),
          ),
        ),
        if (showBottomHairline)
          const ColoredBox(
            color: V3Colors.line,
            child: SizedBox(height: V3Size.hairline, width: double.infinity),
          ),
      ],
    );
  }
}

// =============================================================================
// 8. OVER BUDGET / BUDGETS HELD
// =============================================================================

class _ReportCategoryBudgetsSection extends StatelessWidget {
  final ReportCategoryBudgetsSection section;

  const _ReportCategoryBudgetsSection({required this.section});

  @override
  Widget build(BuildContext context) {
    final trailingCount = V3InlineMonoText(
      text: section.countLabel,
      proseStyle: V3Text.small.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
      monoStyle: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
    );

    return Padding(
      key: V3MonthReportSheet.categoryBudgetsSectionKey,
      padding: const EdgeInsets.only(top: V3Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          V3Section(label: section.title, trailing: trailingCount),
          for (final item in section.rows)
            _ReportCategoryBudgetRow(item: item),
        ],
      ),
    );
  }
}

class _ReportCategoryBudgetRow extends StatelessWidget {
  final ReportCategoryBudgetItem item;

  const _ReportCategoryBudgetRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final statusColor =
        item.isOverBudget ? V3Colors.burnt : V3Colors.goodTextOnBg;
    final semLabel =
        '${item.label}: ${item.statusLabel}, ${item.progressLabel}.';

    return Semantics(
      container: true,
      label: semLabel,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CoveReflowRow(
                  trailingGap: V3Space.gridGap,
                  stackGap: V3Space.xxs,
                  allowStack: textScale > _kLargeTextStackThreshold,
                  body: Text(
                    item.label,
                    style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                  ),
                  trailing: V3InlineMonoText(
                    text: item.statusLabel,
                    proseStyle: V3Text.rowTitle.copyWith(
                      fontWeight: FontWeight.w400,
                      color: statusColor,
                    ),
                    monoStyle: V3Text.monoAmount.copyWith(
                      fontWeight: FontWeight.w400,
                      color: statusColor,
                    ),
                  ),
                ),
                const SizedBox(height: V3Space.sm),
                _TwoSegmentBar(
                  height: V3Space.sm,
                  baseFraction: item.baseBarFraction,
                  tailFraction: item.tailBarFraction,
                  baseColor: V3Colors.midMark,
                  tailColor: item.isOverBudget ? V3Colors.burnt : V3Colors.good,
                ),
                const SizedBox(height: V3Space.navPadding),
                V3InlineMonoText(
                  text: item.progressLabel,
                  proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
                  monoStyle: V3Text.monoSmall.copyWith(
                    fontWeight: FontWeight.w400,
                    color: V3Colors.graphite,
                  ),
                ),
              ],
            ),
          ),
          const ColoredBox(
            color: V3Colors.line,
            child: SizedBox(height: V3Size.hairline, width: double.infinity),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// 9. NEXT-MONTH SUGGESTION CARD ("FOR NOVEMBER")
// =============================================================================

class _ReportSuggestionCard extends StatelessWidget {
  final ReportNextMonthSuggestion suggestion;
  final VoidCallback onSetBudget;
  final VoidCallback onKeepAsIs;

  const _ReportSuggestionCard({
    required this.suggestion,
    required this.onSetBudget,
    required this.onKeepAsIs,
  });

  @override
  Widget build(BuildContext context) {
    return V3WidgetCard(
      key: V3MonthReportSheet.suggestionCardKey,
      variant: V3CardVariant.paper,
      padding: const EdgeInsets.all(V3Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            suggestion.eyebrow,
            style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.sm),
          Text(
            suggestion.headline,
            style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
          ),
          const SizedBox(height: V3Space.xs),
          V3InlineMonoText(
            text: suggestion.body,
            proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoSmall.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
          const SizedBox(height: V3Space.gridGap),
          Wrap(
            spacing: V3Space.md,
            runSpacing: V3Space.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              V3Button.primary(
                key: V3MonthReportSheet.suggestionSetBudgetButtonKey,
                label: suggestion.primaryCtaLabel,
                size: V3ButtonSize.small,
                onPressed: onSetBudget,
              ),
              V3Button.quiet(
                key: V3MonthReportSheet.suggestionKeepAsIsButtonKey,
                label: suggestion.secondaryCtaLabel,
                size: V3ButtonSize.small,
                foregroundColor: V3Colors.ink,
                onPressed: onKeepAsIs,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// 9b. LEFT-OVER "PUT IT IN" CARD (`486:15359`, `V3.6i` item 3)
// =============================================================================

class _ReportLeftOverCard extends StatelessWidget {
  final ReportLeftOverCardData card;
  final List<MoneyGoalSummary> goals;
  final MoneyGoalSummary selectedGoal;
  final bool busy;
  final ValueChanged<String> onSelectGoal;
  final VoidCallback onPutIn;
  final VoidCallback onNotNow;

  const _ReportLeftOverCard({
    required this.card,
    required this.goals,
    required this.selectedGoal,
    required this.busy,
    required this.onSelectGoal,
    required this.onPutIn,
    required this.onNotNow,
  });

  @override
  Widget build(BuildContext context) {
    return V3WidgetCard(
      key: V3MonthReportSheet.leftOverCardKey,
      variant: V3CardVariant.paper,
      padding: const EdgeInsets.all(V3Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            card.eyebrow,
            style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.sm),
          V3InlineMonoText(
            text: card.title,
            proseStyle: V3Text.rowTitle.copyWith(color: V3Colors.ink),
            monoStyle: V3Text.monoRow.copyWith(color: V3Colors.ink),
          ),
          const SizedBox(height: V3Space.xs),
          Text(
            ReportLeftOverCardData.bodyForGoal(selectedGoal.name),
            key: V3MonthReportSheet.leftOverBodyKey,
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          if (goals.length > 1) ...[
            const SizedBox(height: V3Space.sm),
            Wrap(
              spacing: V3Space.sm,
              runSpacing: V3Space.sm,
              children: [
                for (final g in goals)
                  V3Chip(
                    key: V3MonthReportSheet.leftOverGoalChipKey(g.id),
                    label: g.name,
                    selected: g.id == selectedGoal.id,
                    onSelected: (_) => onSelectGoal(g.id),
                  ),
              ],
            ),
          ],
          const SizedBox(height: V3Space.gridGap),
          Wrap(
            spacing: V3Space.md,
            runSpacing: V3Space.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              V3Button.primary(
                key: V3MonthReportSheet.leftOverPutInButtonKey,
                label: card.primaryCtaLabel,
                size: V3ButtonSize.small,
                onPressed: busy ? null : onPutIn,
              ),
              V3Button.quiet(
                key: V3MonthReportSheet.leftOverNotNowButtonKey,
                label: card.secondaryCtaLabel,
                size: V3ButtonSize.small,
                foregroundColor: V3Colors.ink,
                onPressed: busy ? null : onNotNow,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// 10. MONEY DATE ("Money date · Ten minutes, both of you")
// =============================================================================

class _ReportMoneyDateSection extends StatelessWidget {
  final ReportMoneyDateStatus moneyDate;
  final V3AvatarPerson viewerAvatar;
  final V3AvatarPerson? partnerAvatar;
  final bool busy;
  final VoidCallback onMarkAsSeen;

  const _ReportMoneyDateSection({
    required this.moneyDate,
    required this.viewerAvatar,
    required this.partnerAvatar,
    required this.busy,
    required this.onMarkAsSeen,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: V3MonthReportSheet.moneyDateSectionKey,
      padding: const EdgeInsets.only(top: V3Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          V3Section(
            label: moneyDate.title,
            trailing: Text(
              moneyDate.subtitle,
              style: V3Text.small.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.graphite,
              ),
            ),
          ),
          const SizedBox(height: V3Space.xs),
          Wrap(
            spacing: V3Space.md,
            runSpacing: V3Space.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _MoneyDatePersonChip(
                person: moneyDate.viewer,
                avatar: viewerAvatar,
              ),
              if (moneyDate.partner != null && partnerAvatar != null)
                _MoneyDatePersonChip(
                  person: moneyDate.partner!,
                  avatar: partnerAvatar!,
                ),
            ],
          ),
          const SizedBox(height: V3Space.cardPadding),
          if (moneyDate.canViewerMarkSeen)
            V3Button.secondary(
              key: V3MonthReportSheet.markAsSeenButtonKey,
              label: moneyDate.ctaLabel,
              expand: true,
              onPressed: busy ? null : onMarkAsSeen,
            )
          else if (moneyDate.afterViewerSeenFootnote != null)
            V3InlineMonoText(
              key: V3MonthReportSheet.moneyDateFootnoteKey,
              text: moneyDate.afterViewerSeenFootnote!,
              proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
              monoStyle: V3Text.monoSmall.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.graphite,
              ),
            ),
        ],
      ),
    );
  }
}

class _MoneyDatePersonChip extends StatelessWidget {
  final ReportMoneyDatePerson person;
  final V3AvatarPerson avatar;

  const _MoneyDatePersonChip({
    required this.person,
    required this.avatar,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: person.summaryLabel,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          V3AvatarStack(
            people: <V3AvatarPerson>[avatar],
            size: V3AvatarSize.s28,
          ),
          const SizedBox(width: V3Space.sm),
          Flexible(
            child: Text(
              person.label,
              style: V3Text.pill.copyWith(color: V3Colors.ink),
            ),
          ),
          if (person.hasSeen) ...[
            const SizedBox(width: V3Space.navPadding),
            V3Icons.of(
              V3IconKey.tick,
              size: V3Size.chevron,
              color: V3Colors.goodTextOnBg,
              excludeFromSemantics: true,
            ),
            const SizedBox(width: V3Space.xxs),
            Text(
              'Seen',
              style: V3Text.pill.copyWith(
                fontWeight: FontWeight.w500,
                color: V3Colors.goodTextOnBg,
              ),
            ),
          ] else if (person.badgeLabel != null) ...[
            const SizedBox(width: V3Space.sm),
            Text(
              person.badgeLabel!,
              style: V3Text.pill.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.graphite,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// =============================================================================
// SHARED TWO-SEGMENT BAR PRIMITIVE
// =============================================================================

class _TwoSegmentBar extends StatelessWidget {
  final double height;
  final double baseFraction;
  final double tailFraction;
  final Color baseColor;
  final Color tailColor;

  const _TwoSegmentBar({
    super.key,
    required this.height,
    required this.baseFraction,
    required this.tailFraction,
    required this.baseColor,
    required this.tailColor,
  });

  @override
  Widget build(BuildContext context) {
    final cleanBase = baseFraction.clamp(0.0, 1.0);
    final cleanTail = tailFraction.clamp(0.0, 1.0);
    final hasBase = cleanBase > 0.001;
    final hasTail = cleanTail > 0.001;

    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          width: double.infinity,
          height: height,
          child: V3ChartTween(
            target: 1.0,
            builder: (context, progress) {
              return LayoutBuilder(
                builder: (context, constraints) {
                  final hasBoth = hasBase && hasTail;
                  final gap = hasBoth ? V3Space.xxs : 0.0;
                  final usable =
                      (constraints.maxWidth - gap).clamp(0.0, double.infinity);
                  final total = (cleanBase + cleanTail) > 0
                      ? (cleanBase + cleanTail)
                      : 1.0;

                  return Row(
                    children: [
                      if (hasBase)
                        Container(
                          width: usable * (cleanBase / total) * progress,
                          height: height,
                          decoration: CoveShape.decoration(
                            V3Radius.growthBar,
                            color: baseColor,
                            smoothing: V3Radius.smoothing,
                          ),
                        ),
                      if (hasBoth) const SizedBox(width: V3Space.xxs),
                      if (hasTail)
                        Container(
                          width: usable * (cleanTail / total) * progress,
                          height: height,
                          decoration: CoveShape.decoration(
                            V3Radius.growthBar,
                            color: tailColor,
                            smoothing: V3Radius.smoothing,
                          ),
                        ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}
