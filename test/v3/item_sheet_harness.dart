import 'package:cove/sync/db/app_database.dart';
import 'package:cove/v3/bills/v3_bill_item_sheet.dart';
import 'package:cove/v3/income/v3_income_item_sheet.dart';
import 'package:cove/v3/loans/v3_loan_view.dart';
import 'package:cove/v3/spends/v3_spend_sheet.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/time/habits/v3_habit_view.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';

/// The page drawn behind an item sheet opened by [ItemSheetHost].
const ValueKey<String> itemSheetHostPageKey =
    ValueKey<String>('item_sheet_host_page');

/// Opens [page] as a real item sheet (a dialog route) over a plain page once
/// the first frame is drawn, the way a list row opens it.
class ItemSheetHost extends StatefulWidget {
  final V3ItemPage page;
  final Widget? background;

  const ItemSheetHost({super.key, required this.page, this.background});

  @override
  State<ItemSheetHost> createState() => _ItemSheetHostState();
}

class _ItemSheetHostState extends State<ItemSheetHost> {
  final GlobalKey _inner = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _inner.currentContext;
      if (c != null) V3ItemSheet.show(c, widget.page);
    });
  }

  @override
  Widget build(BuildContext context) => V3ToastHost(
        child: Scaffold(
          key: itemSheetHostPageKey,
          backgroundColor: V3Colors.bg,
          body: KeyedSubtree(
            key: _inner,
            child: widget.background ?? const SizedBox.expand(),
          ),
        ),
      );
}

/// A spend opened as a sheet over a plain page.
Widget spendSheetHost(String expenseId, {LocalExpense? fallback}) =>
    ItemSheetHost(
      page: V3SpendSheet.pageById(
        expenseId,
        fallbackExpense: fallback,
        name: fallback?.title,
      ),
    );

/// A spend's sheet drawn inline (no route) over the dim, for render checks.
Widget spendSheetPreview(String expenseId, {LocalExpense? fallback}) =>
    V3ItemSheetPreview(
      background: const ColoredBox(color: V3Colors.bg),
      page: V3SpendSheet.pageById(
        expenseId,
        fallbackExpense: fallback,
        name: fallback?.title,
      ),
    );

/// V3.14d: a loan (was `V3LoanPage`) opened as its tall sheet over a plain
/// page.
Widget loanSheetHost(String subscriptionId, {Widget? background}) =>
    ItemSheetHost(
      page: V3LoanItem.pageById(subscriptionId),
      background: background,
    );

/// A loan's sheet drawn inline (no route) over the dim (goldens).
Widget loanSheetPreview(String subscriptionId) => V3ToastHost(
      child: V3ItemSheetPreview(
        background: const ColoredBox(color: V3Colors.bg),
        page: V3LoanItem.pageById(subscriptionId),
      ),
    );

/// A bill or subscription opened as its sheet over a plain page.
Widget billSheetHost(LocalSubscription subscription) =>
    ItemSheetHost(page: V3BillItem.page(subscription));

/// An income opened as its sheet over a plain page.
Widget incomeSheetHost(LocalIncome income) =>
    ItemSheetHost(page: V3IncomeItem.page(income));

/// V3.14f: a habit (was `V3HabitPage`) opened as its tall sheet over a plain
/// page; [member] shows another person's habit (read only).
Widget habitSheetHost(String habitId, {String? member, String? name}) =>
    ItemSheetHost(
      page: V3HabitItem.page(habitId, member: member, name: name),
    );

/// A habit's sheet drawn inline (no route) over the dim (goldens).
Widget habitSheetPreview(String habitId, {String? member, String? name}) =>
    V3ItemSheetPreview(
      background: const ColoredBox(color: V3Colors.bg),
      page: V3HabitItem.page(habitId, member: member, name: name),
    );
