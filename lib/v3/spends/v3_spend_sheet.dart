import 'dart:math' as math;

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/cove_currency_formatter.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/expenses/expense_controller.dart';
import '../../sync/db/app_database.dart';
import '../../sync/pending_delete_service.dart';
import '../../sync/providers/active_home_provider.dart';
import '../../sync/providers/cove_sync_providers.dart';
import '../add/v3_add.dart';
import '../home/home_headline.dart';
import '../home/v3_home_data.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'budget_months.dart';
import 'spend_maths.dart';
import 'spend_providers.dart';
import 'v3_delete_spend_sheet.dart';
import 'v3_edit_spend_sheet.dart';
import '../view/partner_words.dart';

/// A spend as an item sheet (V3.14c; Figma `692:16547` "Cove · Spends ·
/// Spend · Toit · sheet", prototype `wave8.js` `IV.spend`). Replaces the old
/// Spend page (`V3SpendDetailPage`); its keys keep their names and values.
///
/// - **View** (short): the title, SPENT and the full amount, the category's
///   over-budget line, then Details read only: no chevrons, no "Edit
///   anytime", an empty field reads "Not added". No Delete (change 34).
/// - **Pencil:** the same sheet becomes the Edit spend form ([V3EditSpendSheet]
///   embedded) under Cancel · Edit spend · Save, with Delete this spend at its
///   end (V3.14a's confirm, Undo in the toast).
abstract final class V3SpendSheet {
  /// The view's body (was the page).
  static const ValueKey<String> pageKey =
      ValueKey<String>('v3_spend_detail_page');

  /// The pencil (was the Edit pill).
  static const ValueKey<String> editButtonKey =
      ValueKey<String>('v3_spend_detail_edit');
  static const ValueKey<String> heroAmountKey =
      ValueKey<String>('v3_spend_detail_amount');
  static const ValueKey<String> categoryOverBudgetKey =
      ValueKey<String>('v3_spend_detail_category_over_budget');
  static const ValueKey<String> detailsSectionKey =
      ValueKey<String>('v3_spend_detail_details_section');

  /// Delete this spend, now at the end of the Edit form.
  static const ValueKey<String> deleteButtonKey =
      V3EditSpendSheet.deleteButtonKey;

  static ValueKey<String> detailRowKey(String id) =>
      ValueKey<String>('v3_spend_detail_row_$id');

  static const String editTitle = 'Edit spend';

  /// The spend as a sheet page; [expense] gives its name until the live row
  /// loads.
  static V3ItemPage page(LocalExpense expense) => pageById(
        expense.id,
        fallbackExpense: expense,
        name: expense.title,
      );

  /// The spend by id ([name] labels the sheet; "Spend" when unknown).
  static V3ItemPage pageById(
    String expenseId, {
    LocalExpense? fallbackExpense,
    String? name,
  }) =>
      V3ItemPage(
        id: 'spend:$expenseId',
        name: (name ?? '').trim().isEmpty ? 'Spend' : name!.trim(),
        editTitle: editTitle,
        editKey: editButtonKey,
        view: (_) => V3SpendView(
          expenseId: expenseId,
          fallbackExpense: fallbackExpense,
        ),
        edit: (_, form) => _V3SpendEditForm(
          expenseId: expenseId,
          fallbackExpense: fallbackExpense,
          form: form,
        ),
      );

  /// Opens the spend over the page [context] is on, or in place when
  /// [context] is inside an item sheet (a spend inside a category or a day).
  static Future<void> show(BuildContext context, LocalExpense expense) =>
      V3ItemSheet.open(context, page(expense));
}

/// Resolves a spend by id (the optimistic edit included), falling back to
/// [fallback] before the list loads.
LocalExpense? _resolveSpend(
  WidgetRef ref,
  String expenseId,
  LocalExpense? fallback,
) {
  final allSpends = ref.watch(v3AllDayToDaySpendsProvider);
  final pendingIds = ref.watch(
    pendingDeleteIdsProvider(PendingDeleteKind.expense),
  );
  for (final exp in allSpends) {
    if (exp.id == expenseId) return exp;
  }
  if (allSpends.isEmpty && !pendingIds.contains(expenseId)) return fallback;
  return null;
}

/// The read-only Spend view (692:16547).
class V3SpendView extends ConsumerWidget {
  final String expenseId;
  final LocalExpense? fallbackExpense;

  const V3SpendView({
    super.key,
    required this.expenseId,
    this.fallbackExpense,
  });

  Widget _row(
    BuildContext context, {
    required String id,
    required String label,
    required String? value,
    required bool mono,
    bool last = false,
  }) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final hasValue = value != null && value.trim().isNotEmpty;
    final shown = hasValue ? value.trim() : 'Not added';
    final align = textScale > 1.0 ? TextAlign.left : TextAlign.right;
    final prose = V3Text.cardTitle.copyWith(
      fontWeight: FontWeight.w500,
      color: hasValue ? V3Colors.graphite : V3Colors.midText,
    );
    final Widget valueWidget = hasValue && mono
        ? V3InlineMonoText(
            text: shown,
            proseStyle: prose,
            monoStyle: V3Text.monoAmount.copyWith(color: V3Colors.graphite),
            textAlign: align,
          )
        : Text(shown, textAlign: align, style: prose);
    return LayoutBuilder(
      builder: (context, constraints) => V3Row(
        key: V3SpendSheet.detailRowKey(id),
        title: label,
        titleWidget: Text(
          label,
          style: V3Text.cardTitle.copyWith(
            fontWeight: FontWeight.w500,
            color: V3Colors.ink,
          ),
        ),
        trailing: textScale <= 1.0 && constraints.maxWidth.isFinite
            ? ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: math.max(0.0, constraints.maxWidth * 0.65),
                ),
                child: valueWidget,
              )
            : valueWidget,
        showSeparator: !last,
        semanticLabel: '$label, $shown',
        excludeSemanticsWhenLabeled: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final exp = _resolveSpend(ref, expenseId, fallbackExpense);
    if (exp == null) {
      return Column(
        key: V3SpendSheet.pageKey,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Deleted',
              style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
            ),
          ),
          const SizedBox(height: V3Space.sm),
          Text(
            'This spend is gone.',
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
        ],
      );
    }

    final now = ref.watch(homeClockNowProvider);
    final tzOffset = ref.watch(homeTimeZoneOffsetProvider);
    final header = ref.watch(v3HomeHeaderProvider);
    final hasPartner =
        ref.watch(activeHomeHasPartnerProvider) || header.partner != null;
    final partnerLabel = header.partner?.name.trim().isNotEmpty == true
        ? header.partner!.name.trim()
        : kYourPartner;
    final zonedDate = tzOffset != null
        ? exp.expenseDate.toUtc().add(tzOffset)
        : (now.isUtc ? exp.expenseDate.toUtc() : exp.expenseDate.toLocal());
    final monthKey = formatBudgetMonthKey(zonedDate);
    final detail = computeSpendDetailViewData(
      expense: exp,
      monthSpends: ref.watch(v3MonthSpendsProvider(monthKey)),
      monthBudget: ref.watch(v3BudgetForMonthProvider(monthKey)),
      now: now,
      currentUserId: header.currentUserId,
      viewerLabel: 'You',
      partnerLabel: partnerLabel,
      viewerProfileName: header.viewer.name,
      hasPartner: hasPartner,
      timeZoneOffset: tzOffset,
      accountsById: ref.watch(v3AccountsByIdMapProvider),
    );
    final spentSemantic = detail.categoryOverBudgetLine == null
        ? 'Spent ₹${formatCoveAmount(detail.amount)} on ${detail.title}.'
        : 'Spent ₹${formatCoveAmount(detail.amount)} on ${detail.title}. ${detail.categoryOverBudgetLine}';

    return Column(
      key: V3SpendSheet.pageKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: V3InlineMonoText(
            text: detail.title,
            proseStyle: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
            monoStyle: V3Text.monoCard.copyWith(
              fontWeight: FontWeight.w700,
              color: V3Colors.ink,
            ),
          ),
        ),
        const SizedBox(height: V3Space.xl),
        Semantics(
          container: true,
          label: spentSemantic,
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'SPENT',
                style: V3Text.tinyCaps.copyWith(color: V3Colors.graphite),
              ),
              const SizedBox(height: V3Space.sheetTopPadding),
              V3MonoFloorBox.figureOnly(
                child: CoveAmount(
                  key: V3SpendSheet.heroAmountKey,
                  amount: detail.amount,
                  compact: false,
                  style: V3Text.monoAmountInput,
                  color: V3Colors.ink,
                ),
              ),
              if (detail.categoryOverBudgetLine != null) ...[
                const SizedBox(height: V3Space.navPadding),
                V3InlineMonoText(
                  key: V3SpendSheet.categoryOverBudgetKey,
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
        const V3Section(
          key: V3SpendSheet.detailsSectionKey,
          label: 'Details',
        ),
        _row(
          context,
          id: 'category',
          label: 'Category',
          value: detail.categoryLabel,
          mono: false,
        ),
        _row(
          context,
          id: 'paid_with',
          label: 'Paid with',
          value: detail.paidWithLabel,
          mono: true,
        ),
        _row(
          context,
          id: 'who_paid',
          label: 'Who paid',
          value: detail.whoPaidLabel,
          mono: false,
        ),
        _row(
          context,
          id: 'for',
          label: 'For',
          value: detail.forLabel,
          mono: false,
        ),
        _row(
          context,
          id: 'when',
          label: 'When',
          value: detail.whenLabel,
          mono: true,
        ),
        _row(
          context,
          id: 'note',
          label: 'Note',
          value: detail.noteLabel,
          mono: true,
        ),
        _row(
          context,
          id: 'bill_photo',
          label: 'Bill photo',
          value: null,
          mono: false,
          last: true,
        ),
      ],
    );
  }
}

/// The Edit spend form inside the spend's sheet.
class _V3SpendEditForm extends ConsumerWidget {
  final String expenseId;
  final LocalExpense? fallbackExpense;
  final V3ItemForm form;

  const _V3SpendEditForm({
    required this.expenseId,
    required this.fallbackExpense,
    required this.form,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final exp = _resolveSpend(ref, expenseId, fallbackExpense);
    if (exp == null) return const SizedBox.shrink();
    return V3EditSpendSheet(
      expense: exp,
      form: form,
      toastHost: form.toastHost,
      onClose: (updatedId) => form.saved(
        replaceWith: updatedId != null && updatedId != exp.id
            ? V3SpendSheet.page(
                LocalExpense(
                  id: updatedId,
                  homeId: exp.homeId,
                  title: exp.title,
                  amount: exp.amount,
                  currency: exp.currency,
                  paidBy: exp.paidBy,
                  splitRatio: exp.splitRatio,
                  expenseDate: exp.expenseDate,
                  category: exp.category,
                  paymentMethod: exp.paymentMethod,
                  accountRef: exp.accountRef,
                  isTransfer: exp.isTransfer,
                  createdAt: exp.createdAt,
                ),
              )
            : null,
      ),
      onDelete: () => deleteSpendWithUndo(
        context,
        expense: exp,
        closeSheet: form.closeSheet,
        toastHost: form.pageToastHost,
      ),
    );
  }
}

/// Delete this spend (`486:14128` / `692:16807`): asks once, schedules the
/// deferred delete for the Undo window, closes the sheet, and shows
/// "Deleted <title>" with Undo restoring the same id and date.
Future<void> deleteSpendWithUndo(
  BuildContext context, {
  required LocalExpense expense,
  required VoidCallback closeSheet,
  V3ToastHostState? toastHost,
}) async {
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
  await container.read(pendingDeleteServiceProvider).scheduleDelete(
        kind: PendingDeleteKind.expense,
        id: expense.id,
        duration: toastDuration,
        expenseVisibility: visibility,
      );
  if (!context.mounted) return;
  final target = toastHost != null && toastHost.mounted
      ? toastHost
      : V3ToastHost.maybeOf(context);
  closeSheet();
  showV3AddFlowToast(
    context: context,
    toastHost: target,
    message: 'Deleted ${expense.title}',
    onUndo: () => _restoreExactDeletedExpense(
      container: container,
      snapshot: expense,
    ),
  );
}

Future<void> _restoreExactDeletedExpense({
  required ProviderContainer container,
  required LocalExpense snapshot,
}) async {
  final wasPending = container
      .read(pendingDeleteIdsProvider(PendingDeleteKind.expense))
      .contains(snapshot.id);
  await container.read(pendingDeleteServiceProvider).undoDelete(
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
  if (!await db.isTombstoned(snapshot.id)) return;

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
      if (snapshot.accountRef != null && snapshot.accountRef!.trim().isNotEmpty)
        'account_ref': snapshot.accountRef!.trim(),
      'is_transfer': snapshot.isTransfer,
      'visibility': visibility.wireName,
      'created_by': userId,
    },
  );
}
