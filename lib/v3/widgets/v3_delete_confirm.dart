import 'package:flutter/material.dart';

import 'v3_popup.dart';
import 'v3_toast.dart';

/// The things a Delete confirm with no frame asks about (Phase 14 PROPOSED 2).
enum V3DeleteKind {
  loan('loan', 'Loans'),
  goal('goal', 'Savings'),
  saving('saving', 'Savings'),
  income('income', 'Income'),
  bill('bill', 'Bills'),
  subscription('subscription', 'Bills'),
  habit('habit', 'Habits'),
  card('card', 'Cove'),
  account('account', 'Cove'),
  routine('routine', 'Routines'),

  /// V3.14j: a to-do (its Delete had no confirm).
  todo('to-do', 'To-do');

  /// The noun in "Delete this loan?".
  final String noun;

  /// Where it goes from, in today's words ("Removes Car loan from Loans.").
  final String place;

  const V3DeleteKind(this.noun, this.place);

  /// "Delete this loan?" (shown in caps by [V3ConfirmPopup]).
  String get question => 'Delete this $noun?';

  ValueKey<String> get popupKey => ValueKey<String>('v3_delete_${name}_popup');
  ValueKey<String> get yesKey => ValueKey<String>('v3_delete_${name}_confirm');
  ValueKey<String> get noKey => ValueKey<String>('v3_delete_${name}_keep');

  /// The one line, from what the app already says when a loan or an account
  /// goes ("Removes X from Loans.", "Removes X from Cove.").
  String lineFor(String name) {
    final clean = name.trim();
    return 'Removes ${clean.isEmpty ? 'this $noun' : clean} from $place.';
  }
}

/// The Delete confirm for a loan, goal, saving, income, bill, subscription,
/// habit, card, account or routine: the confirm shape of change 49 (caps
/// question, the thing's name, one line, a burnt **Delete** and a white
/// **Keep it**).
// NO-FRAME: Delete this … (loan, goal, saving, income, bill, subscription,
// habit, card, account, routine, to-do), PROPOSED 2 of Phase 14. Line from today's
// "Removes X from Y." wording.
class V3DeleteConfirm extends StatelessWidget {
  final V3DeleteKind kind;
  final String name;

  /// Overrides the default line (a SIP's put-ins, a loan's paid EMIs).
  final String? line;
  final Widget? titleWidget;
  final VoidCallback? onYes;
  final VoidCallback? onNo;
  final Key? yesKey;
  final Key? noKey;

  const V3DeleteConfirm({
    super.key,
    required this.kind,
    required this.name,
    this.line,
    this.titleWidget,
    this.onYes,
    this.onNo,
    this.yesKey,
    this.noKey,
  });

  /// Asks once; `true` on Delete. [undoToast] shows after Delete when the
  /// thing can come back. [yesKey] / [noKey] / [popupKey] keep a form's older
  /// keys where tests already use them.
  static Future<bool> ask(
    BuildContext context, {
    required V3DeleteKind kind,
    required String name,
    String? line,
    Widget? titleWidget,
    Key? popupKey,
    Key? yesKey,
    Key? noKey,
    CoveToastEntry? undoToast,
  }) async {
    final toasts = V3ToastHost.maybeOf(context);
    final res = await V3Popup.show<bool>(
      context: context,
      barrierLabel: 'Keep it',
      builder: (c) => V3DeleteConfirm(
        key: popupKey ?? kind.popupKey,
        kind: kind,
        name: name,
        line: line,
        titleWidget: titleWidget,
        yesKey: yesKey,
        noKey: noKey,
        onYes: () => Navigator.of(c).pop(true),
        onNo: () => Navigator.of(c).pop(false),
      ),
    );
    final yes = res == true;
    if (yes && undoToast != null) toasts?.show(undoToast);
    return yes;
  }

  @override
  Widget build(BuildContext context) {
    final clean = name.trim();
    return V3ConfirmPopup(
      question: kind.question,
      title: titleWidget == null && clean.isNotEmpty ? clean : null,
      titleWidget: titleWidget,
      line: line ?? kind.lineFor(clean),
      yesLabel: 'Delete',
      noLabel: 'Keep it',
      yesKey: yesKey ?? kind.yesKey,
      noKey: noKey ?? kind.noKey,
      onYes: onYes,
      onNo: onNo,
    );
  }
}
