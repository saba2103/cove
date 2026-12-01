import 'dart:async';
import 'dart:math' as math;

import 'package:drift/drift.dart' show Value;
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../../features/app_shell.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/expenses/expense_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/pending_delete_service.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../add/v3_add.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../shell/v3_nav.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'budget_months.dart';
import 'spend_maths.dart';
import 'spend_providers.dart';
import 'v3_delete_spend_sheet.dart';
import 'v3_edit_spend_sheet.dart';

/// Spend detail page (`V3.2i` items 1–4; Figma `486:14023` `Cove · Spends ·
/// Spend · Toit` and `03-prototype/src/spends.js` `SCREENS.spend`):
///
/// - Pushed via [CupertinoPageRoute] ([V3SpendDetailPage.push]) so `<` back,
///   Android/system Back, and horizontal left-edge swipe-back all work.
/// - Top bar (`486:14024`): `<` back button (`48×48dp` target) and white `Edit`
///   pill ([V3Button.secondary] `size: small`, `36dp` visual inside `48dp` target).
/// - Title (`486:14030`): `32dp` Bold spend title (`"Toit"`).
/// - Hero `"SPENT"` block (`486:14032`): `"SPENT"` (`12dp` Bold caps `graphite`),
///   `64dp` Regular `SpaceMonoCove` full amount (`50%` `₹` via [CoveAmount]), and
///   optional `burnt` category over-budget line (`"Eating out is ₹350 over its
///   October budget."`, `486:14038` & `spends.js:181`).
/// - `"Details"` section (`486:14039`): [V3Section] (`1dp` `ink` rule +
///   `"Details"` / `"Edit anytime"`) followed by seven [V3Row] detail rows
///   (`Category`, `Paid with`, `Who paid`, `For`, `When`, `Note`, `Bill photo`),
///   each opening [V3EditSpendSheet] (`Category` opens the inline Amount &
///   Category view directly).
/// - Right-aligned `burnt` `"Delete this spend →"` (`486:14069`), opening
///   [V3DeleteSpendSheet] (`486:14128`), scheduling deferred deletion via
///   [PendingDeleteService] (`3.2s` [V3Motion.toast] Undo window -> tombstone +
///   `expense_deleted` outbox event), popping back to the caller page, and
///   showing `"Deleted <title>"` with `Undo` restoring the exact same `id` and
///   `expenseDate`.
class V3SpendDetailPage extends ConsumerStatefulWidget {
  static const ValueKey<String> pageKey =
      ValueKey<String>('v3_spend_detail_page');
  static const ValueKey<String> backButtonKey =
      ValueKey<String>('v3_spend_detail_back');
  static const ValueKey<String> editButtonKey =
      ValueKey<String>('v3_spend_detail_edit');
  static const ValueKey<String> heroAmountKey =
      ValueKey<String>('v3_spend_detail_amount');
  static const ValueKey<String> categoryOverBudgetKey =
      ValueKey<String>('v3_spend_detail_category_over_budget');
  static const ValueKey<String> detailsSectionKey =
      ValueKey<String>('v3_spend_detail_details_section');
  static const ValueKey<String> deleteButtonKey =
      ValueKey<String>('v3_spend_detail_delete');

  static ValueKey<String> detailRowKey(String id) =>
      ValueKey<String>('v3_spend_detail_row_$id');

  final String expenseId;
  final LocalExpense? fallbackExpense;
  final bool hasBottomNav;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;
  final V3ToastHostState? parentToastHost;

  const V3SpendDetailPage({
    super.key,
    required this.expenseId,
    this.fallbackExpense,
    this.hasBottomNav = true,
    this.onSelectNavPlace,
    this.parentToastHost,
  });

  /// Pushes [V3SpendDetailPage] with [CupertinoPageRoute] so left-edge swipe-back,
  /// system Back, and `<` back all work, capturing the caller's [V3ToastHostState]
  /// so post-delete `Undo` toasts appear cleanly on the underlying page.
  static Future<void> push(
    BuildContext context, {
    required String expenseId,
    LocalExpense? fallbackExpense,
    bool hasBottomNav = true,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) {
    final callerToastHost = V3ToastHost.maybeOf(context);
    return Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        builder: (_) => V3SpendDetailPage(
          expenseId: expenseId,
          fallbackExpense: fallbackExpense,
          hasBottomNav: hasBottomNav,
          onSelectNavPlace: onSelectNavPlace,
          parentToastHost: callerToastHost,
        ),
      ),
    );
  }

  @override
  ConsumerState<V3SpendDetailPage> createState() => _V3SpendDetailPageState();
}

class _V3SpendDetailPageState extends ConsumerState<V3SpendDetailPage> {
  final GlobalKey<V3ToastHostState> _localToastHostKey =
      GlobalKey<V3ToastHostState>();
  late String _activeExpenseId;

  @override
  void initState() {
    super.initState();
    _activeExpenseId = widget.expenseId;
  }

  @override
  void didUpdateWidget(covariant V3SpendDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expenseId != widget.expenseId) {
      _activeExpenseId = widget.expenseId;
    }
  }

  V3ToastHostState? _resolveLocalToastHost(BuildContext context) =>
      _localToastHostKey.currentState ?? V3ToastHost.maybeOf(context);

  void _handleNavSelect(BuildContext context, V3NavPlace place) {
    if (place == V3NavPlace.money) {
      ref.read(v3SelectedSpendMonthProvider.notifier).resetToCurrentMonth();
      Navigator.of(context).maybePop();
      return;
    }
    Navigator.of(context).maybePop();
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

  Future<void> _openEditSheet(
    BuildContext context,
    LocalExpense expense, {
    V3EditSpendView initialView = V3EditSpendView.details,
  }) async {
    final updatedId = await V3EditSpendSheet.show(
      context: context,
      expense: expense,
      initialView: initialView,
      toastHost: _resolveLocalToastHost(context),
    );
    if (mounted && updatedId != null && updatedId != _activeExpenseId) {
      setState(() => _activeExpenseId = updatedId);
    }
  }

  Future<void> _restoreExactDeletedExpense({
    required ProviderContainer container,
    required LocalExpense snapshot,
  }) async {
    final wasPending = container
        .read(pendingDeleteIdsProvider(PendingDeleteKind.expense))
        .contains(snapshot.id);
    final pendingDelete = container.read(pendingDeleteServiceProvider);
    await pendingDelete.undoDelete(
      kind: PendingDeleteKind.expense,
      id: snapshot.id,
    );
    if (wasPending) return;

    // Defensive recovery if the tombstone & delete already committed (e.g. if
    // keyboard focus held the Undo toast open past the 3.2s timer): clear the
    // tombstone and restore the exact same ID and expenseDate.
    final db = container.read(appDatabaseProvider);
    final existing = await (db.select(db.localExpenses)
          ..where((t) => t.id.equals(snapshot.id)))
        .getSingleOrNull();
    if (existing != null) return;

    final wasTombstoned = await db.isTombstoned(snapshot.id);
    if (!wasTombstoned) return;

    await db.clearTombstone(snapshot.id);
    final visibility =
        ExpenseVisibilityExtension.fromSplitRatio(snapshot.splitRatio);
    if (visibility == ExpenseVisibility.privateToMe) {
      await db.into(db.localExpenses).insertOnConflictUpdate(
            LocalExpensesCompanion.insert(
              id: snapshot.id,
              homeId: snapshot.homeId,
              title: snapshot.title,
              amount: snapshot.amount,
              currency: Value(snapshot.currency),
              paidBy: snapshot.paidBy,
              splitRatio: Value(snapshot.splitRatio),
              expenseDate: snapshot.expenseDate,
              category: Value(snapshot.category),
              paymentMethod: Value(snapshot.paymentMethod),
              accountRef: Value(snapshot.accountRef),
              isTransfer: Value(snapshot.isTransfer),
              createdAt: snapshot.createdAt,
            ),
          );
      return;
    }

    final cleanCat = cleanExpenseCategoryName(snapshot.category);
    final notes = extractExpenseNotes(snapshot.category);
    final userId = container.read(authProvider).value?.id ?? snapshot.paidBy;
    final emit = container.read(coveEmitActionProvider);
    await emit(
      eventType: 'expense_logged',
      targetHomeId: snapshot.homeId,
      payload: <String, dynamic>{
        'id': snapshot.id,
        'home_id': snapshot.homeId,
        'title': snapshot.title,
        'amount': snapshot.amount,
        'currency': snapshot.currency,
        'paid_by': snapshot.paidBy,
        'split_ratio': snapshot.splitRatio,
        'expense_date': snapshot.expenseDate.toIso8601String(),
        'category': cleanCat,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
        if (snapshot.paymentMethod != null &&
            snapshot.paymentMethod!.trim().isNotEmpty)
          'payment_method': snapshot.paymentMethod!.trim(),
        if (snapshot.accountRef != null &&
            snapshot.accountRef!.trim().isNotEmpty)
          'account_ref': snapshot.accountRef!.trim(),
        'is_transfer': snapshot.isTransfer,
        'visibility': visibility.wireName,
        'created_by': userId,
      },
    );
  }

  Future<void> _handleDeletePressed(
    BuildContext context,
    LocalExpense expense,
  ) async {
    final confirmed = await V3DeleteSpendSheet.show(
      context: context,
      expense: expense,
    );
    if (!confirmed || !context.mounted) return;

    final container = ProviderScope.containerOf(context, listen: false);
    final accessible = MediaQuery.accessibleNavigationOf(context);
    final toastDuration = V3Toast.effectiveDurationFor(
          hasUndo: true,
          accessibleNavigation: accessible,
          hasFocus: false,
        ) ??
        V3Motion.toast;

    final visibility =
        ExpenseVisibilityExtension.fromSplitRatio(expense.splitRatio);
    container.read(v3OptimisticEditedExpensesProvider.notifier).remove(
          expense.id,
        );

    final pendingDelete = container.read(pendingDeleteServiceProvider);
    await pendingDelete.scheduleDelete(
      kind: PendingDeleteKind.expense,
      id: expense.id,
      duration: toastDuration,
      expenseVisibility: visibility,
    );

    if (!context.mounted) return;

    final canPopRoute = Navigator.of(context).canPop();
    final targetToastHost = (canPopRoute &&
            widget.parentToastHost != null &&
            widget.parentToastHost!.mounted)
        ? widget.parentToastHost
        : _resolveLocalToastHost(context);

    if (canPopRoute) {
      Navigator.of(context).pop();
    }

    final snapshot = expense;
    showV3AddFlowToast(
      context: context,
      toastHost: targetToastHost,
      message: 'Deleted ${snapshot.title}',
      onUndo: () => _restoreExactDeletedExpense(
        container: container,
        snapshot: snapshot,
      ),
    );
  }

  Widget _buildDetailRow({
    required BuildContext context,
    required Key rowKey,
    required String label,
    required String? value,
    required bool useInlineMono,
    required bool showSeparator,
    required VoidCallback onTap,
  }) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final hasValue = value != null && value.trim().isNotEmpty;
    final displayValue = hasValue ? value.trim() : 'Add';

    final Widget valueWidget;
    if (hasValue && useInlineMono) {
      valueWidget = V3InlineMonoText(
        text: displayValue,
        proseStyle: V3Text.cardTitle.copyWith(
          fontWeight: FontWeight.w500,
          color: V3Colors.graphite,
        ),
        monoStyle: V3Text.monoAmount.copyWith(color: V3Colors.graphite),
        textAlign: textScale > 1.0 ? TextAlign.left : TextAlign.right,
      );
    } else {
      valueWidget = Text(
        displayValue,
        textAlign: textScale > 1.0 ? TextAlign.left : TextAlign.right,
        style: V3Text.cardTitle.copyWith(
          fontWeight: FontWeight.w500,
          color: hasValue ? V3Colors.graphite : V3Colors.midText,
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final trailingRow = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: valueWidget),
            const SizedBox(width: V3Space.sheetTopPadding),
            const V3Icon(
              icon: V3IconKey.chevronRight,
              size: V3Size.addHeaderChevron,
              color: V3Colors.midMark,
              excludeFromSemantics: true,
            ),
          ],
        );

        final trailing = textScale <= 1.0 && constraints.maxWidth.isFinite
            ? ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: math.max(0.0, constraints.maxWidth * 0.65),
                ),
                child: trailingRow,
              )
            : trailingRow;

        return V3Row(
          key: rowKey,
          title: label,
          titleWidget: Text(
            label,
            style: V3Text.cardTitle.copyWith(
              fontWeight: FontWeight.w500,
              color: V3Colors.ink,
            ),
          ),
          trailing: trailing,
          showSeparator: showSeparator,
          semanticLabel: '$label, $displayValue',
          excludeSemanticsWhenLabeled: true,
          onTap: onTap,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
    final pendingIds = ref.watch(
      pendingDeleteIdsProvider(PendingDeleteKind.expense),
    );
    LocalExpense? resolved;
    for (final exp in allSpends) {
      if (exp.id == _activeExpenseId) {
        resolved = exp;
        break;
      }
    }
    if (resolved == null &&
        allSpends.isEmpty &&
        _activeExpenseId == widget.expenseId &&
        !pendingIds.contains(_activeExpenseId)) {
      resolved = widget.fallbackExpense;
    }

    final Widget scaffold;
    if (resolved == null) {
      scaffold = V3Scaffold(
        key: V3SpendDetailPage.pageKey,
        hasBottomNav: widget.hasBottomNav,
        headerGap: V3Space.xs,
        bottomBar: widget.hasBottomNav
            ? Builder(
                builder: (navContext) => V3Nav(
                  selected: V3NavPlace.money,
                  onSelect: (place) => _handleNavSelect(navContext, place),
                  onAdd: () => _handleNavAdd(navContext),
                ),
              )
            : null,
        header: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _V3SpendDetailBackButton(
              onTap: () => Navigator.of(context).maybePop(),
            ),
            const SizedBox(height: V3Space.gridGap),
            Semantics(
              header: true,
              child: Text(
                'Deleted',
                style: V3Text.pageTitle.copyWith(color: V3Colors.ink),
              ),
            ),
          ],
        ),
        body: Text(
          'This spend is gone.',
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
      );
    } else {
      final exp = resolved;
      final now = ref.watch(homeClockNowProvider);
      final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
      final header = ref.watch(v3HomeHeaderProvider);
      final hasPartner =
          ref.watch(activeHomeHasPartnerProvider) || header.partner != null;
      final partnerLabel = header.partner?.name.trim().isNotEmpty == true
          ? header.partner!.name.trim()
          : 'Partner';

      final zonedDate = tzOffset != null
          ? exp.expenseDate.toUtc().add(tzOffset)
          : (now.isUtc ? exp.expenseDate.toUtc() : exp.expenseDate.toLocal());
      final monthKey = formatBudgetMonthKey(zonedDate);
      final monthSpends = ref.watch(v3MonthSpendsProvider(monthKey));
      final monthBudget = ref.watch(v3BudgetForMonthProvider(monthKey));
      final accountsById = ref.watch(v3AccountsByIdMapProvider);

      final detail = computeSpendDetailViewData(
        expense: exp,
        monthSpends: monthSpends,
        monthBudget: monthBudget,
        now: now,
        currentUserId: header.currentUserId,
        viewerLabel: 'You',
        partnerLabel: partnerLabel,
        viewerProfileName: header.viewer.name,
        hasPartner: hasPartner,
        timeZoneOffset: tzOffset,
        accountsById: accountsById,
      );

      final spentSemantic = detail.categoryOverBudgetLine == null
          ? 'Spent ₹${formatCoveAmount(detail.amount)} on ${detail.title}.'
          : 'Spent ₹${formatCoveAmount(detail.amount)} on ${detail.title}. ${detail.categoryOverBudgetLine}';

      scaffold = V3Scaffold(
        key: V3SpendDetailPage.pageKey,
        hasBottomNav: widget.hasBottomNav,
        headerGap: V3Space.pickerSectionTop,
        bottomBar: widget.hasBottomNav
            ? Builder(
                builder: (navContext) => V3Nav(
                  selected: V3NavPlace.money,
                  onSelect: (place) => _handleNavSelect(navContext, place),
                  onAdd: () => _handleNavAdd(navContext),
                ),
              )
            : null,
        header: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _V3SpendDetailBackButton(
                  onTap: () => Navigator.of(context).maybePop(),
                ),
                V3Button.secondary(
                  key: V3SpendDetailPage.editButtonKey,
                  label: 'Edit',
                  size: V3ButtonSize.small,
                  onPressed: () => _openEditSheet(context, exp),
                ),
              ],
            ),
            const SizedBox(height: V3Space.cardPadding),
            Semantics(
              header: true,
              child: V3InlineMonoText(
                text: detail.title,
                proseStyle: V3Text.pageTitle.copyWith(color: V3Colors.ink),
                monoStyle: V3Text.monoWidget.copyWith(
                  fontWeight: FontWeight.w700,
                  color: V3Colors.ink,
                ),
              ),
            ),
          ],
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              container: true,
              label: spentSemantic,
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'SPENT',
                    style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
                  ),
                  const SizedBox(height: V3Space.sheetTopPadding),
                  V3MonoFloorBox.figureOnly(
                    child: CoveAmount(
                      key: V3SpendDetailPage.heroAmountKey,
                      amount: detail.amount,
                      compact: false,
                      style: V3Text.monoAmountInput,
                      color: V3Colors.ink,
                    ),
                  ),
                  if (detail.categoryOverBudgetLine != null) ...[
                    const SizedBox(height: V3Space.navPadding),
                    V3InlineMonoText(
                      key: V3SpendDetailPage.categoryOverBudgetKey,
                      text: detail.categoryOverBudgetLine!,
                      proseStyle: V3Text.cardTitle.copyWith(
                        fontWeight: FontWeight.w500,
                        color: V3Colors.burnt,
                      ),
                      monoStyle: V3Text.monoAmount.copyWith(
                        color: V3Colors.burnt,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: V3Space.xl),
            V3Section(
              key: V3SpendDetailPage.detailsSectionKey,
              label: 'Details',
              trailing: Text(
                'Edit anytime',
                style: V3Text.small.copyWith(color: V3Colors.graphite),
              ),
            ),
            _buildDetailRow(
              context: context,
              rowKey: V3SpendDetailPage.detailRowKey('category'),
              label: 'Category',
              value: detail.categoryLabel,
              useInlineMono: false,
              showSeparator: true,
              onTap: () => _openEditSheet(
                context,
                exp,
                initialView: V3EditSpendView.amountAndCategory,
              ),
            ),
            _buildDetailRow(
              context: context,
              rowKey: V3SpendDetailPage.detailRowKey('paid_with'),
              label: 'Paid with',
              value: detail.paidWithLabel,
              useInlineMono: true,
              showSeparator: true,
              onTap: () => _openEditSheet(context, exp),
            ),
            _buildDetailRow(
              context: context,
              rowKey: V3SpendDetailPage.detailRowKey('who_paid'),
              label: 'Who paid',
              value: detail.whoPaidLabel,
              useInlineMono: false,
              showSeparator: true,
              onTap: () => _openEditSheet(context, exp),
            ),
            _buildDetailRow(
              context: context,
              rowKey: V3SpendDetailPage.detailRowKey('for'),
              label: 'For',
              value: detail.forLabel,
              useInlineMono: false,
              showSeparator: true,
              onTap: () => _openEditSheet(context, exp),
            ),
            _buildDetailRow(
              context: context,
              rowKey: V3SpendDetailPage.detailRowKey('when'),
              label: 'When',
              value: detail.whenLabel,
              useInlineMono: true,
              showSeparator: true,
              onTap: () => _openEditSheet(context, exp),
            ),
            _buildDetailRow(
              context: context,
              rowKey: V3SpendDetailPage.detailRowKey('note'),
              label: 'Note',
              value: detail.noteLabel,
              useInlineMono: true,
              showSeparator: true,
              onTap: () => _openEditSheet(context, exp),
            ),
            _buildDetailRow(
              context: context,
              rowKey: V3SpendDetailPage.detailRowKey('bill_photo'),
              label: 'Bill photo',
              value: null,
              useInlineMono: false,
              showSeparator: false,
              onTap: () => _openEditSheet(context, exp),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Transform.translate(
                offset: const Offset(V3Space.sm, 0),
                child: V3Button.quiet(
                  key: V3SpendDetailPage.deleteButtonKey,
                  label: 'Delete this spend',
                  foregroundColor: V3Colors.burnt,
                  trailing: V3Icons.of(
                    V3IconKey.arrowRight,
                    size: V3Size.linkArrow,
                    color: V3Colors.burnt,
                    excludeFromSemantics: true,
                  ),
                  onPressed: () => _handleDeletePressed(context, exp),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (V3ToastHost.maybeOf(context) != null) {
      return scaffold;
    }
    return V3ToastHost(
      key: _localToastHostKey,
      aboveNavBar: widget.hasBottomNav,
      child: scaffold,
    );
  }
}

class _V3SpendDetailBackButton extends StatelessWidget {
  final VoidCallback onTap;

  const _V3SpendDetailBackButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );

    return Align(
      alignment: Alignment.centerLeft,
      child: Transform.translate(
        offset: const Offset(-V3Space.sm, 0),
        child: Semantics(
          button: true,
          enabled: true,
          onTap: onTap,
          label: 'Back',
          excludeSemantics: true,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: V3SpendDetailPage.backButtonKey,
              customBorder: shape,
              onTap: onTap,
              child: SizedBox(
                width: V3Size.minTapTarget,
                height: V3Size.minTapTarget,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: V3Space.sm),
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
    );
  }
}
