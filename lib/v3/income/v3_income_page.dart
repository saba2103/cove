import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../core/widgets/cove_reflow_row.dart';
import '../../features/app_shell.dart';
import '../../features/profile/partner_profile_controller.dart';
import '../add/v3_add.dart';
import '../charts/v3_split_bars.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../money/money_maths.dart';
import '../money/money_providers.dart';
import '../shell/v3_nav.dart';
import '../spends/spend_providers.dart';
import '../spends/v3_budget_setup_sheet.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_day_one.dart' show V3DayOnePicture;
import '../widgets/v3_widgets.dart';
import 'income_data.dart';
import 'v3_give_it_a_job_sheet.dart';
import 'v3_income_sheets.dart';

/// Debug-only route guard for opening [V3IncomePage] before `V3.3e` (`Money`
/// overview) lands (`V3.3d`: *"Until V3.3e exists, reach it from a debug-only
/// entry and from the Money tab only when V3.3e is not built yet"*).
///
/// No-op returning `false` whenever [isDebugOverride] (`kDebugMode` by default)
/// is `false`.
abstract final class V3DebugIncome {
  static const String routeName = '/debug/v3-income';

  static bool pushIfDebug(
    BuildContext context, {
    bool isDebugOverride = kDebugMode,
    bool hasBottomNav = true,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) {
    if (!isDebugOverride) return false;
    V3IncomePage.push(
      context,
      routeName: routeName,
      hasBottomNav: hasBottomNav,
      onSelectNavPlace: onSelectNavPlace,
    );
    return true;
  }
}

/// Cove v3 Income page and Day-one Income view (`V3.3d`; Figma `486:12890`
/// `Cove · Income`, `486:35726` `Cove · Income · Day one (Mon 1 Jun)`, and
/// `docs/cove-v2-handoff/03-prototype/src/{wave1.js,wave4.js}`):
///
/// - **Header (`486:12891`)**: `"Income"` (`V3Text.pageTitle`) with the `40×40dp`
///   round white `+` button on the right (`48×48dp` target, opens
///   `openAddIncome(kind: IncomeKind.monthly)`). Omitted on Day one (`486:35726`).
/// - **`"THIS MONTH"` block (`486:12897`)**: full Indian-grouped hero amount
///   ([CoveAmount]), count line (`"2 salaries · 1 freelance job"`), and
///   `"PAYDAY IN"` + `"11 days"` on the right, powered by `V3.3b`. When viewing
///   a completed past month (e.g. `Month end` viewing October), the eyebrow
///   reads that month's name (`"OCTOBER"`).
/// - **`"WHERE IT CAME FROM"` (`486:12905`)**: one row per landed income in the
///   month (`"Salary · You"`, `"1 Oct · Studio Nine · Every month"`, mono
///   amount on the right; one-time income `"21 Oct · Freelance · One-time"`).
///   Tapping opens [openEditIncome]. When the other person's `visibility == 'total'`,
///   their amount displays `shareOnlyLabel` (`'35%'`) and tap-to-edit is disabled
///   so the withheld rupee figure cannot be inspected via the edit sheet.
/// - **`"WHERE THE PAY GOES"` (`486:12926`)**: `"₹5.1L salaries a month"` and
///   [V3SplitBars] (`No job yet`, `Savings`, `Spend budget`, `Loans`, `Bills`),
///   omitting `Savings` when the home has no savings records so the staircase
///   closes up. `"Give it a job"` (burnt, opening [V3GiveItAJobSheet]) appears
///   only when [v3HasSavingsGoalsProvider] is `true` and pay is unplanned, with
///   `"Change budget"` as the other choice (`V3.6i`); with no goals
///   `"Change budget"` is the sole action and uses the primary `burnt` pill
///   (opening [V3BudgetSetupSheet] from `V3.2k`).
/// - **Day one (`486:35726`)**: `"Your pay plans the month"`, `"A fixed salary
///   or money that varies. Cove plans around both."`, `"START HERE"`, and the
///   three white `r14` cards using v3 line icons (`V3Icons`) under the `140dp`
///   income illustration (`486:35738`).
class V3IncomePage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey = ValueKey<String>('v3_income_page');
  static const ValueKey<String> backButtonKey =
      ValueKey<String>('v3_income_back_button');
  static const ValueKey<String> headerAddButtonKey =
      ValueKey<String>('v3_income_header_add_button');
  static const ValueKey<String> thisMonthHeroKey =
      ValueKey<String>('v3_income_this_month_hero');
  static const ValueKey<String> paydayBlockKey =
      ValueKey<String>('v3_income_payday_block');
  static const ValueKey<String> whereItCameFromKey =
      ValueKey<String>('v3_income_where_it_came_from');
  static const ValueKey<String> onTheWayKey =
      ValueKey<String>('v3_income_on_the_way');
  static const ValueKey<String> wherePayGoesKey =
      ValueKey<String>('v3_income_where_pay_goes');
  static const ValueKey<String> giveItAJobButtonKey =
      ValueKey<String>('v3_income_give_it_a_job_button');
  static const ValueKey<String> changeBudgetButtonKey =
      ValueKey<String>('v3_income_change_budget_button');
  static const ValueKey<String> addExpectedMoneyButtonKey =
      ValueKey<String>('v3_income_add_expected_money_button');
  static const ValueKey<String> giveItAJobStubSheetKey =
      ValueKey<String>('v3_income_give_it_a_job_stub_sheet');

  static ValueKey<String> incomeRowKey(String id) =>
      ValueKey<String>('v3_income_row_$id');

  static ValueKey<String> dayOneStepKey(int stepNumber) =>
      ValueKey<String>('v3_income_day_one_step_$stepNumber');

  final ScrollController? scrollController;
  final String? monthOverride;
  final bool hasBottomNav;
  final VoidCallback? onOpenGiveItAJob;
  final VoidCallback? onOpenBudgetSetup;
  final ValueChanged<IncomeKind>? onOpenAddIncome;
  final ValueChanged<String>? onOpenEditIncome;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;
  final bool progressiveMount;

  const V3IncomePage({
    super.key,
    this.scrollController,
    this.monthOverride,
    this.hasBottomNav = true,
    this.onOpenGiveItAJob,
    this.onOpenBudgetSetup,
    this.onOpenAddIncome,
    this.onOpenEditIncome,
    this.onSelectNavPlace,
    this.progressiveMount = false,
  });

  /// Pushes [V3IncomePage] via [CupertinoPageRoute] so Android/system Back,
  /// horizontal edge swipe-back, and [V3Nav] tab transitions all work cleanly.
  static Future<void> push(
    BuildContext context, {
    String? monthOverride,
    String? routeName,
    bool hasBottomNav = true,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) {
    final animatePush = !MediaQuery.disableAnimationsOf(context);
    return Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        settings: routeName == null ? null : RouteSettings(name: routeName),
        builder: (_) => V3IncomePage(
          monthOverride: monthOverride,
          hasBottomNav: hasBottomNav,
          onSelectNavPlace: onSelectNavPlace,
          progressiveMount: animatePush,
        ),
      ),
    );
  }

  @override
  ConsumerState<V3IncomePage> createState() => _V3IncomePageState();
}

class _V3IncomePageState extends ConsumerState<V3IncomePage> {
  final ScrollController _fallbackScrollController = ScrollController();
  late bool _showPayGoesSection;

  ScrollController get _effectiveScrollController =>
      widget.scrollController ?? _fallbackScrollController;

  @override
  void initState() {
    super.initState();
    _showPayGoesSection = !widget.progressiveMount;
    if (!_showPayGoesSection) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _showPayGoesSection) return;
        setState(() {
          _showPayGoesSection = true;
        });
      });
    }
  }

  @override
  void dispose() {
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
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).maybePop();
      } else {
        _scrollToTop(context);
      }
      return;
    }
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).maybePop();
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
    final now = ref.read(homeClockNowProvider);
    await V3AddFlow.show(
      context,
      anchor: now,
    );
  }

  Future<void> _handleAddIncome(
    BuildContext context, {
    required IncomeKind kind,
  }) async {
    if (widget.onOpenAddIncome != null) {
      widget.onOpenAddIncome!(kind);
      return;
    }
    final toastHost = V3ToastHost.maybeOf(context);
    await openAddIncome(
      context,
      kind: kind,
      toastHost: toastHost,
    );
  }

  Future<void> _handleEditIncome(BuildContext context, String id) async {
    if (widget.onOpenEditIncome != null) {
      widget.onOpenEditIncome!(id);
      return;
    }
    final toastHost = V3ToastHost.maybeOf(context);
    await openEditIncome(
      context,
      id,
      toastHost: toastHost,
    );
  }

  Future<void> _handleChangeBudget(
    BuildContext context,
    String viewedMonth,
  ) async {
    if (widget.onOpenBudgetSetup != null) {
      widget.onOpenBudgetSetup!();
      return;
    }
    await V3BudgetSetupSheet.show(
      context: context,
      monthOverride: viewedMonth,
    );
  }

  Future<void> _handleGiveItAJob(
    BuildContext context,
    String viewedMonth,
  ) async {
    if (widget.onOpenGiveItAJob != null) {
      widget.onOpenGiveItAJob!();
      return;
    }
    await V3GiveItAJobSheet.show(
      context: context,
      monthOverride: viewedMonth,
      toastHost: V3ToastHost.maybeOf(context),
    );
  }

  String _resolvePartnerDisplayName() {
    final header = ref.watch(v3HomeHeaderProvider);
    final partnerProfile = ref.watch(partnerProfileProvider);
    final fromHeader = header.partner?.name.trim() ?? '';
    if (fromHeader.isNotEmpty) return fromHeader;
    final fromProfile = partnerProfile.displayName.trim();
    if (fromProfile.isNotEmpty) return fromProfile;
    return 'Partner';
  }

  @override
  Widget build(BuildContext context) {
    final allIncomes = ref.watch(v3FilteredIncomesProvider);
    final isDayOne = allIncomes.isEmpty;

    final now = ref.watch(homeClockNowProvider);
    final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
    final zonedNow = (tzOffset != null && now.isUtc) ? now.add(tzOffset) : now;
    final currentMonthKey = formatIncomeMonthKey(zonedNow);
    final String activeSpendMonth = ref.watch(v3EffectiveSpendMonthProvider);
    final String viewedMonth = widget.monthOverride ?? activeSpendMonth;

    final topInset = MediaQuery.paddingOf(context).top;
    final topPad = math.max(V3Space.headerTop, topInset + V3Space.md);

    final Widget bottomNav = widget.hasBottomNav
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
        : const SizedBox.shrink();

    final Widget scaffold;
    if (isDayOne) {
      final partnerName = _resolvePartnerDisplayName();
      scaffold = V3Scaffold(
        key: V3IncomePage.pageKey,
        controller: _effectiveScrollController,
        hasBottomNav: widget.hasBottomNav,
        topPadding: topPad,
        headerGap: V3Space.xl,
        bottomBar: widget.hasBottomNav ? bottomNav : null,
        header: Semantics(
          sortKey: const OrdinalSortKey(1.0),
          container: true,
          explicitChildNodes: true,
          child: V3PageHeader(
            title: 'Income',
            onBack: () => Navigator.of(context).maybePop(),
            backButtonKey: V3IncomePage.backButtonKey,
          ),
        ),
        body: Semantics(
          sortKey: const OrdinalSortKey(2.0),
          container: true,
          explicitChildNodes: true,
          child: Builder(
            builder: (bodyContext) => _V3IncomeDayOneBody(
              partnerName: partnerName,
              onTapAddMonthly: () => _handleAddIncome(
                bodyContext,
                kind: IncomeKind.monthly,
              ),
              onTapAddOneTime: () => _handleAddIncome(
                bodyContext,
                kind: IncomeKind.oneTime,
              ),
            ),
          ),
        ),
      );
    } else {
      final figures = ref.watch(v3IncomeFiguresForMonthProvider(viewedMonth));
      final payday = ref.watch(v3PaydayProvider);
      final payPlan = ref.watch(v3PayPlanForMonthProvider(viewedMonth));
      final hasGoals = ref.watch(v3HasSavingsGoalsProvider);
      final isCurrentMonth = viewedMonth == currentMonthKey;

      scaffold = V3Scaffold(
        key: V3IncomePage.pageKey,
        controller: _effectiveScrollController,
        hasBottomNav: widget.hasBottomNav,
        topPadding: topPad,
        headerGap: V3Space.md,
        bottomBar: widget.hasBottomNav ? bottomNav : null,
        header: Semantics(
          sortKey: const OrdinalSortKey(1.0),
          container: true,
          explicitChildNodes: true,
          child: Builder(
            builder: (headerContext) => V3PageHeader(
              title: 'Income',
              onBack: () => Navigator.of(headerContext).maybePop(),
              backButtonKey: V3IncomePage.backButtonKey,
              trailing: _V3IncomeHeaderAddButton(
                key: V3IncomePage.headerAddButtonKey,
                onTap: () => _handleAddIncome(
                  headerContext,
                  kind: IncomeKind.monthly,
                ),
              ),
            ),
          ),
        ),
        body: Builder(
          builder: (bodyContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RepaintBoundary(
                child: Semantics(
                  sortKey: const OrdinalSortKey(2.0),
                  container: true,
                  explicitChildNodes: true,
                  child: _V3IncomeThisMonthHero(
                    key: V3IncomePage.thisMonthHeroKey,
                    figures: figures,
                    payday: payday,
                    isCurrentMonth: isCurrentMonth,
                    onTapAddExpectedDate: payday.kind == PaydayStatusKind.noDate
                        ? () => _handleAddIncome(
                              bodyContext,
                              kind: IncomeKind.oneTime,
                            )
                        : null,
                  ),
                ),
              ),
              const SizedBox(height: V3Space.xl),
              RepaintBoundary(
                child: Semantics(
                  sortKey: const OrdinalSortKey(3.0),
                  container: true,
                  explicitChildNodes: true,
                  child: _V3WhereItCameFromSection(
                    key: V3IncomePage.whereItCameFromKey,
                    items: figures.landedItems,
                    onTapItem: (id) => _handleEditIncome(bodyContext, id),
                  ),
                ),
              ),
              if (figures.expectedItems.isNotEmpty) ...[
                const SizedBox(height: V3Space.xl),
                RepaintBoundary(
                  child: Semantics(
                    sortKey: const OrdinalSortKey(4.0),
                    container: true,
                    explicitChildNodes: true,
                    child: _V3OnTheWaySection(
                      key: V3IncomePage.onTheWayKey,
                      expectedTotal: figures.expectedThisMonth,
                      hasWithheldExpected:
                          figures.expectedItems.any((e) => e.isAmountWithheld),
                      items: figures.expectedItems,
                      onTapItem: (id) => _handleEditIncome(bodyContext, id),
                    ),
                  ),
                ),
              ],
              if (_showPayGoesSection) ...[
                const SizedBox(height: V3Space.xl + V3Space.sm),
                RepaintBoundary(
                  child: Semantics(
                    sortKey: const OrdinalSortKey(5.0),
                    container: true,
                    explicitChildNodes: true,
                    child: _V3WhereThePayGoesSection(
                      key: V3IncomePage.wherePayGoesKey,
                      payPlan: payPlan,
                      hasGoals: hasGoals,
                      onTapGiveItAJob: () =>
                          _handleGiveItAJob(bodyContext, viewedMonth),
                      onTapChangeBudget: () =>
                          _handleChangeBudget(bodyContext, viewedMonth),
                      onTapAddExpectedMoney: () => _handleAddIncome(
                        bodyContext,
                        kind: IncomeKind.oneTime,
                      ),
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
      aboveNavBar: widget.hasBottomNav,
      child: isolatedScaffold,
    );
  }
}

/// Round `40×40dp` white `+` button (`Figma 486:12893` `iconbtn`) right-aligned
/// inside a `48×48dp` ([V3Size.minTapTarget]) accessible hit area.
class _V3IncomeHeaderAddButton extends StatelessWidget {
  final VoidCallback onTap;

  const _V3IncomeHeaderAddButton({
    super.key,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hitShape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );
    return Semantics(
      button: true,
      enabled: true,
      onTap: onTap,
      label: 'Add income',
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
                            color: V3Colors.burnt,
                            smoothing: V3Radius.smoothing,
                          ),
                        ),
                        Container(
                          width: V3Size.avatarRing,
                          height: V3Size.linkArrow,
                          decoration: CoveShape.decoration(
                            V3Size.hairline,
                            color: V3Colors.burnt,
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

/// `"THIS MONTH"` hero block (`Figma 486:12897`):
/// - Two `1dp` [V3Colors.ghost] rules (`213 : 120` split with `20dp` gap).
/// - Left: `"THIS MONTH"` (or `"<MONTH>"` when viewing a completed past month),
///   hero figure in full Indian grouping, and count line.
/// - Right: `"PAYDAY IN"` + `"11 days"` (`"Your pay in"`, `"<Name>’s pay in"`,
///   `"Expected in"`, or `"Next money"` + `"Add a date"`).
class _V3IncomeThisMonthHero extends StatelessWidget {
  final MonthIncomeFigures figures;
  final PaydaySummary payday;
  final bool isCurrentMonth;
  final VoidCallback? onTapAddExpectedDate;

  const _V3IncomeThisMonthHero({
    super.key,
    required this.figures,
    required this.payday,
    required this.isCurrentMonth,
    this.onTapAddExpectedDate,
  });

  String _eyebrowLabel() =>
      isCurrentMonth ? 'THIS MONTH' : figures.monthName.toUpperCase();

  String _semanticSummary() {
    final eyebrow = isCurrentMonth ? 'This month' : figures.monthName;
    final heroStr =
        formatCoveCurrency(figures.incomeThisMonth, '₹', compact: false);
    if (onTapAddExpectedDate != null) {
      return '$eyebrow: $heroStr, ${figures.countLine}.';
    }
    return '$eyebrow: $heroStr, ${figures.countLine}. ${payday.fullLabel}.';
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final stackColumns = textScale > 1.25;

    const ghostRule = ColoredBox(
      color: V3Colors.ghost,
      child: SizedBox(height: V3Size.hairline, width: double.infinity),
    );

    final eyebrowText = Text(
      _eyebrowLabel(),
      style: V3Text.monoCaps.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
    );

    final heroFigure = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: V3MonoFloorBox.figureOnly(
        child: CoveAmount(
          amount: figures.incomeThisMonth,
          compact: false,
          style: V3Text.monoHero.copyWith(fontWeight: FontWeight.w400),
          color: V3Colors.ink,
        ),
      ),
    );

    final countLineText = V3InlineMonoText(
      text: figures.countLine,
      proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
      monoStyle: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        color: V3Colors.graphite,
      ),
    );

    Widget paydayColumn({required CrossAxisAlignment alignment}) {
      final textAlign = alignment == CrossAxisAlignment.end
          ? TextAlign.right
          : TextAlign.left;
      final content = Column(
        key: V3IncomePage.paydayBlockKey,
        crossAxisAlignment: alignment,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            payday.label.toUpperCase(),
            textAlign: textAlign,
            style: V3Text.monoCaps.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
          const SizedBox(height: V3Space.xxs),
          V3InlineMonoText(
            text: payday.valueLabel,
            textAlign: textAlign,
            proseStyle: V3Text.small.copyWith(
              color: payday.hasDate ? V3Colors.ink : V3Colors.graphite,
            ),
            monoStyle: V3Text.monoRow.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.ink,
            ),
          ),
        ],
      );

      if (onTapAddExpectedDate == null) {
        return ExcludeSemantics(child: content);
      }

      return Semantics(
        button: true,
        enabled: true,
        onTap: onTapAddExpectedDate,
        label: payday.fullLabel,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTapAddExpectedDate,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: V3Size.minTapTarget,
              minHeight: V3Size.minTapTarget,
            ),
            child: Align(
              alignment: alignment == CrossAxisAlignment.end
                  ? Alignment.topRight
                  : Alignment.centerLeft,
              child: content,
            ),
          ),
        ),
      );
    }

    if (stackColumns) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            container: true,
            label: _semanticSummary(),
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ghostRule,
                const SizedBox(height: V3Space.gridGap),
                eyebrowText,
                const SizedBox(height: V3Space.sm),
                heroFigure,
                const SizedBox(height: V3Space.sm),
                countLineText,
              ],
            ),
          ),
          const SizedBox(height: V3Space.md),
          ghostRule,
          const SizedBox(height: V3Space.sheetTopPadding),
          paydayColumn(alignment: CrossAxisAlignment.start),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Row(
          children: [
            Expanded(flex: 213, child: ghostRule),
            SizedBox(width: V3Space.pageMargin),
            Expanded(flex: 120, child: ghostRule),
          ],
        ),
        Stack(
          children: [
            Semantics(
              container: true,
              label: _semanticSummary(),
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: V3Space.gridGap),
                  eyebrowText,
                  const SizedBox(height: V3Space.sm),
                  heroFigure,
                  const SizedBox(height: V3Space.sm),
                  countLineText,
                ],
              ),
            ),
            Positioned(
              top: V3Space.sheetTopPadding,
              right: 0,
              child: paydayColumn(alignment: CrossAxisAlignment.end),
            ),
          ],
        ),
      ],
    );
  }
}

/// `"WHERE IT CAME FROM"` landed-incomes section (`Figma 486:12905`).
class _V3WhereItCameFromSection extends StatelessWidget {
  final List<IncomeMonthItem> items;
  final ValueChanged<String> onTapItem;

  const _V3WhereItCameFromSection({
    super.key,
    required this.items,
    required this.onTapItem,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ColoredBox(
          color: V3Colors.ghost,
          child: SizedBox(height: V3Size.hairline, width: double.infinity),
        ),
        const SizedBox(height: V3Space.gridGap),
        Semantics(
          header: true,
          child: Text(
            'WHERE IT CAME FROM',
            style: V3Text.monoCaps.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.graphite,
            ),
          ),
        ),
        const SizedBox(height: V3Space.sm),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: V3Space.sm),
            child: Text(
              'Nothing in yet',
              style: V3Text.secondary.copyWith(color: V3Colors.graphite),
            ),
          )
        else
          for (var i = 0; i < items.length; i++)
            _V3IncomeMonthRow(
              key: V3IncomePage.incomeRowKey(items[i].income.id),
              item: items[i],
              showSeparator: i < items.length - 1,
              amountColor: V3Colors.ink,
              onTap: items[i].isAmountWithheld
                  ? null
                  : () => onTapItem(items[i].income.id),
            ),
      ],
    );
  }
}

/// `"ON THE WAY"` expected-incomes section (`wave1.js:369`), shown only when
/// un-landed incomes exist in the viewed month.
class _V3OnTheWaySection extends StatelessWidget {
  final double expectedTotal;
  final bool hasWithheldExpected;
  final List<IncomeMonthItem> items;
  final ValueChanged<String> onTapItem;

  const _V3OnTheWaySection({
    super.key,
    required this.expectedTotal,
    required this.hasWithheldExpected,
    required this.items,
    required this.onTapItem,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final rightSummary = hasWithheldExpected
        ? 'not counted yet'
        : '${formatCoveCurrency(expectedTotal, '₹', compact: false)} not counted yet';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ColoredBox(
          color: V3Colors.ghost,
          child: SizedBox(height: V3Size.hairline, width: double.infinity),
        ),
        const SizedBox(height: V3Space.sheetTopPadding),
        CoveReflowRow(
          trailingGap: V3Space.sm,
          stackGap: V3Space.xxs,
          allowStack: textScale > 1.35,
          body: Semantics(
            header: true,
            child: Text(
              'ON THE WAY',
              style: V3Text.monoCaps.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.graphite,
              ),
            ),
          ),
          trailing: V3InlineMonoText(
            text: rightSummary,
            proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoRow.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.ink,
            ),
          ),
        ),
        const SizedBox(height: V3Space.sm),
        for (var i = 0; i < items.length; i++)
          _V3IncomeMonthRow(
            key: V3IncomePage.incomeRowKey(items[i].income.id),
            item: items[i],
            showSeparator: i < items.length - 1,
            amountColor: V3Colors.midText,
            onTap: items[i].isAmountWithheld
                ? null
                : () => onTapItem(items[i].income.id),
          ),
      ],
    );
  }
}

class _V3IncomeMonthRow extends StatelessWidget {
  final IncomeMonthItem item;
  final bool showSeparator;
  final Color amountColor;
  final VoidCallback? onTap;

  const _V3IncomeMonthRow({
    super.key,
    required this.item,
    required this.showSeparator,
    required this.amountColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final String spokenAmount = item.isAmountWithheld
        ? item.shareOnlyLabel
        : formatCoveCurrency(item.visibleAmount ?? 0.0, '₹', compact: false);

    final Widget trailing = item.isAmountWithheld
        ? Text(
            item.shareOnlyLabel,
            style: V3Text.monoAmount.copyWith(color: V3Colors.graphite),
          )
        : CoveAmount(
            amount: item.visibleAmount ?? 0.0,
            compact: false,
            style: V3Text.monoAmount,
            color: amountColor,
          );

    return V3Row(
      title: item.titleLabel,
      titleWidget: V3InlineMonoText(
        text: item.titleLabel,
        proseStyle: V3Text.rowTitle.copyWith(color: V3Colors.ink),
        monoStyle: V3Text.monoAmount.copyWith(
          fontWeight: FontWeight.w600,
          color: V3Colors.ink,
        ),
      ),
      subLine: item.subtitleLabel,
      subLineWidget: _withPaidForLine(
        V3InlineMonoText(
          text: item.subtitleLabel,
          proseStyle: V3Text.secondary.copyWith(color: V3Colors.graphite),
          monoStyle: V3Text.monoRow.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.graphite,
          ),
        ),
        item.paidForLabel,
      ),
      trailing: trailing,
      showSeparator: showSeparator,
      onTap: onTap,
      semanticLabel: [
        item.titleLabel,
        item.subtitleLabel,
        if (item.paidForLabel != null) item.paidForLabel!,
        spokenAmount,
      ].join(', '),
      excludeSemanticsWhenLabeled: true,
    );
  }
}

/// Adds the small `"Paid for the month after"` line under a salary's pay day
/// line (`V3.10c`). NO-FRAME: Income page "Paid for" line; wording for Ancy.
Widget _withPaidForLine(Widget subLine, String? paidForLabel) {
  if (paidForLabel == null) return subLine;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      subLine,
      Text(
        paidForLabel,
        key: const ValueKey<String>('v3_income_row_paid_for'),
        style: V3Text.small.copyWith(color: V3Colors.graphite),
      ),
    ],
  );
}

/// `"WHERE THE PAY GOES"` pay-plan staircase and gated actions
/// (`Figma 486:12926`, `486:13025`, `486:12922`, `486:12924`, `wave1.js:370-381`).
class _V3WhereThePayGoesSection extends StatelessWidget {
  final PayPlan payPlan;
  final bool hasGoals;
  final VoidCallback onTapGiveItAJob;
  final VoidCallback onTapChangeBudget;
  final VoidCallback onTapAddExpectedMoney;

  const _V3WhereThePayGoesSection({
    super.key,
    required this.payPlan,
    required this.hasGoals,
    required this.onTapGiveItAJob,
    required this.onTapChangeBudget,
    required this.onTapAddExpectedMoney,
  });

  @override
  Widget build(BuildContext context) {
    if (!payPlan.hasRegularPay) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'No fixed salary, so Cove plans from money that has landed. Tell it when the next payment should come.',
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.gridGap),
          V3Button.primary(
            key: V3IncomePage.addExpectedMoneyButtonKey,
            size: V3ButtonSize.small,
            label: 'Add expected money',
            onPressed: onTapAddExpectedMoney,
          ),
        ],
      );
    }

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final salariesReadout =
        '${formatCoveCurrency(payPlan.regularPay, '₹', compact: true)} salaries a month';
    final splitItems = payPlan.toIncomePageSplitBarItems();
    final showGiveItAJobButton = hasGoals && payPlan.hasUnplannedPay;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ColoredBox(
          color: V3Colors.ghost,
          child: SizedBox(height: V3Size.hairline, width: double.infinity),
        ),
        const SizedBox(height: V3Space.sheetTopPadding),
        CoveReflowRow(
          trailingGap: V3Space.sm,
          stackGap: V3Space.xxs,
          allowStack: textScale > 1.35,
          body: Semantics(
            header: true,
            child: Text(
              'WHERE THE PAY GOES',
              style: V3Text.monoCaps.copyWith(
                fontWeight: FontWeight.w400,
                color: V3Colors.graphite,
              ),
            ),
          ),
          trailing: V3InlineMonoText(
            text: salariesReadout,
            proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
            monoStyle: V3Text.monoRow.copyWith(
              fontWeight: FontWeight.w400,
              color: V3Colors.ink,
            ),
          ),
        ),
        const SizedBox(height: V3Space.md),
        V3SplitBars(
          items: splitItems,
          semanticTitle: 'Where the pay goes',
        ),
        const SizedBox(height: V3Space.lg),
        if (payPlan.hasUnplannedPay) ...[
          Text(
            'Give it a job before it blends into the month. Savings first.',
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
          const SizedBox(height: V3Space.gridGap),
        ] else if (!payPlan.isOverPay) ...[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              V3Icons.of(
                V3IconKey.tick,
                size: V3Size.chevron,
                color: V3Colors.good,
                excludeFromSemantics: true,
              ),
              const SizedBox(width: V3Space.xs),
              Flexible(
                child: Text(
                  'Every rupee has a job.',
                  style: V3Text.secondary.copyWith(
                    fontWeight: FontWeight.w600,
                    color: V3Colors.goodTextOnBg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: V3Space.gridGap),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: Wrap(
            spacing: V3Space.sm,
            runSpacing: V3Space.xs,
            children: [
              if (showGiveItAJobButton) ...[
                V3Button.primary(
                  key: V3IncomePage.giveItAJobButtonKey,
                  size: V3ButtonSize.small,
                  label: 'Give it a job',
                  onPressed: onTapGiveItAJob,
                ),
                V3Button.secondary(
                  key: V3IncomePage.changeBudgetButtonKey,
                  size: V3ButtonSize.small,
                  label: 'Change budget',
                  onPressed: onTapChangeBudget,
                ),
              ] else
                V3Button.primary(
                  key: V3IncomePage.changeBudgetButtonKey,
                  size: V3ButtonSize.small,
                  label: 'Change budget',
                  onPressed: onTapChangeBudget,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Day-one empty body for [V3IncomePage] (`Figma 486:35726`): the income
/// illustration (`486:35738`), then the headline. The frame's isometric row
/// icons are not on the artwork sheet; the rows keep v3 line icons on mist
/// plates.
class _V3IncomeDayOneBody extends StatelessWidget {
  final String partnerName;
  final VoidCallback onTapAddMonthly;
  final VoidCallback onTapAddOneTime;

  const _V3IncomeDayOneBody({
    required this.partnerName,
    required this.onTapAddMonthly,
    required this.onTapAddOneTime,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const V3DayOnePicture(V3Art.income),
        Text(
          'Your pay plans the month',
          style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
        ),
        const SizedBox(height: V3Space.navPadding),
        Text(
          'A fixed salary or money that varies. Cove plans around both.',
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.pickerSectionTop),
        Semantics(
          header: true,
          child: Text(
            'START HERE',
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
        ),
        const SizedBox(height: V3Space.gridGap),
        _V3IncomeDayOneStepCard(
          key: V3IncomePage.dayOneStepKey(1),
          icon: V3IconKey.money,
          title: 'Add your income',
          subtitle: 'Fixed salary, or money that varies.',
          stepNumber: '01',
          onTap: onTapAddMonthly,
        ),
        const SizedBox(height: V3Space.sheetTopPadding),
        _V3IncomeDayOneStepCard(
          key: V3IncomePage.dayOneStepKey(2),
          icon: V3IconKey.user,
          title: '$partnerName adds hers',
          subtitle: 'From her phone, once she joins.',
          stepNumber: '02',
          onTap: null,
        ),
        const SizedBox(height: V3Space.sheetTopPadding),
        _V3IncomeDayOneStepCard(
          key: V3IncomePage.dayOneStepKey(3),
          icon: V3IconKey.wallet,
          title: 'Add one-time money',
          subtitle: 'Freelance, a bonus or rent. Any day.',
          stepNumber: '03',
          onTap: onTapAddOneTime,
        ),
      ],
    );
  }
}

class _V3IncomeDayOneStepCard extends StatelessWidget {
  final V3IconKey icon;
  final String title;
  final String subtitle;
  final String stepNumber;
  final VoidCallback? onTap;

  const _V3IncomeDayOneStepCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.stepNumber,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final iconBox = Container(
      width: V3Size.primaryIcon,
      height: V3Size.primaryIcon,
      decoration: CoveShape.decoration(
        V3Radius.iconPlate,
        color: V3Colors.mist,
        smoothing: V3Radius.smoothing,
      ),
      child: Center(
        child: V3Icons.of(
          icon,
          size: V3Size.fabIcon,
          color: V3Colors.ink,
          excludeFromSemantics: true,
        ),
      ),
    );

    final stepBadge = Text(
      stepNumber,
      style: V3Text.monoSmall.copyWith(
        color: V3Colors.midText,
        fontWeight: FontWeight.w400,
      ),
    );

    final textColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: V3Text.cardTitle.copyWith(color: V3Colors.ink),
        ),
        const SizedBox(height: V3Space.xs),
        Text(
          subtitle,
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
      ],
    );

    final innerContent = textScale > 1.65
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  iconBox,
                  stepBadge,
                ],
              ),
              const SizedBox(height: V3Space.sm),
              textColumn,
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              iconBox,
              const SizedBox(width: V3Space.cardPadding),
              Expanded(child: textColumn),
              const SizedBox(width: V3Space.sm),
              stepBadge,
            ],
          );

    final spoken = 'Step $stepNumber: $title. $subtitle';
    if (onTap == null) {
      return Semantics(
        container: true,
        label: spoken,
        excludeSemantics: true,
        child: V3WidgetCard(
          variant: V3CardVariant.paper,
          padding: const EdgeInsets.all(V3Space.md),
          child: innerContent,
        ),
      );
    }

    return V3WidgetCard(
      variant: V3CardVariant.paper,
      padding: const EdgeInsets.all(V3Space.md),
      semanticLabel: spoken,
      onTap: onTap,
      child: ExcludeSemantics(child: innerContent),
    );
  }
}
