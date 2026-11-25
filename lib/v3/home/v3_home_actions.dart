import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/cove_undo_toast.dart';
import '../../features/add/add_draft.dart';
import '../../features/add/add_flow.dart';
import '../../features/app_shell.dart';
import '../../features/calendar/calendar_screen.dart';
import '../../features/expenses/expense_controller.dart';
import '../../features/expenses/expenses_screen.dart';
import '../../features/lists/list_controller.dart';
import '../../features/lists/lists_screen.dart';
import '../../features/subscriptions/subscription_controller.dart';
import '../../features/subscriptions/subscriptions_screen.dart';
import '../../sync/db/app_database.dart';
import '../widgets/v3_toast.dart';

/// Shows an undo toast inside the nearest [V3ToastHost] (`3.2s` v3 dark ink
/// pill with warm orange `Undo`), falling back to [CoveUndoToast.show] when the
/// widget is rendered standalone outside [V3ToastHost].
void showV3OrLegacyUndoToast(
  BuildContext context, {
  required String message,
  required FutureOr<void> Function() onUndo,
}) {
  final v3Host = V3ToastHost.maybeOf(context);
  if (v3Host != null) {
    v3Host.show(
      CoveToastEntry(
        message: message,
        undoLabel: 'Undo',
        onUndo: () {
          unawaited(Future<void>.sync(onUndo));
        },
      ),
    );
    return;
  }
  CoveUndoToast.show(
    context,
    message: message,
    actionLabel: 'Undo',
    onUndo: onUndo,
  );
}

/// Navigates to [ExpensesScreen] via [AppShell] when mounted, or pushes it.
void openV3Expenses(BuildContext context) {
  if (AppShell.maybeNavigateTo(context, 'expenses')) return;
  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (_) => const ExpensesScreen()),
  );
}

/// Navigates to [SubscriptionsScreen] via [AppShell] when mounted, or pushes it.
void openV3Bills(BuildContext context) {
  if (AppShell.maybeNavigateTo(context, 'commitments')) return;
  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (_) => const SubscriptionsScreen()),
  );
}

/// Navigates to [CalendarScreen] via [AppShell] when mounted, or pushes it.
void openV3Calendar(BuildContext context) {
  if (AppShell.maybeNavigateTo(context, 'day')) return;
  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (_) => const CalendarScreen()),
  );
}

/// Navigates to [ListsScreen] via [AppShell] when mounted, or pushes it.
void openV3Lists(BuildContext context) {
  if (AppShell.maybeNavigateTo(context, 'todo')) return;
  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (_) => const ListsScreen()),
  );
}

/// Opens the existing [AddFlow] directly on the task/list-item step.
Future<void> openV3AddListItem(
  BuildContext context, {
  String? listId,
  DateTime? anchor,
}) async {
  await AddFlow.show(
    context,
    kind: AddKind.task,
    listId: listId,
    anchor: anchor,
  );
}

/// Marks [subscription] paid using the existing [SubscriptionController.renewOrPaySubscription]
/// flow and registers an Undo callback restoring the prior commitment state.
Future<void> markV3CommitmentPaidWithUndo(
  BuildContext context,
  WidgetRef ref,
  LocalSubscription subscription,
) async {
  final subController = ref.read(subscriptionControllerProvider);
  final expenseController = ref.read(expenseControllerProvider);

  final createdExpenseId = await subController.renewOrPaySubscription(
    subscription.id,
    isPrivate: subscription.isPrivate,
  );

  if (!context.mounted) return;
  showV3OrLegacyUndoToast(
    context,
    message: 'Marked paid',
    onUndo: () async {
      if (createdExpenseId != null) {
        await expenseController.deleteExpense(
          createdExpenseId,
          visibility: subscription.isPrivate
              ? ExpenseVisibility.privateToMe
              : ExpenseVisibility.shared,
        );
      }
      await subController.updateSubscription(
        id: subscription.id,
        name: subscription.name,
        amount: subscription.amount,
        currency: subscription.currency,
        billingCycle: subscription.billingCycle,
        nextBillingDate: subscription.nextBillingDate,
        category: subscription.category,
        isPrivate: subscription.isPrivate,
        endDate: subscription.endDate,
        paidBy: subscription.paidBy,
        financedThrough: subscription.financedThrough,
        totalInstallments: subscription.totalInstallments,
        paidInstallments: subscription.paidInstallments,
      );
    },
  );
}

/// Completes an open list item using the existing [ListController.toggleItem]
/// flow and shows a `3.2s` undo toast (`Ticked off <title>`).
Future<void> completeV3TodoItemWithUndo(
  BuildContext context,
  WidgetRef ref, {
  required String itemId,
  required String itemTitle,
  required String listName,
}) async {
  final listController = ref.read(listControllerProvider);
  await listController.toggleItem(
    itemId: itemId,
    isCompleted: true,
    itemTitle: itemTitle,
    listName: listName,
  );

  if (!context.mounted) return;
  showV3OrLegacyUndoToast(
    context,
    message: 'Ticked off $itemTitle',
    onUndo: () async {
      await listController.toggleItem(
        itemId: itemId,
        isCompleted: false,
        itemTitle: itemTitle,
        listName: listName,
      );
    },
  );
}
