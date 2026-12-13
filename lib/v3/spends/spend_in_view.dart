import 'package:flutter/material.dart';

import '../../core/utils/cove_currency_formatter.dart';
import '../../sync/db/app_database.dart';
import '../commitments/view_share.dart' show V3ViewShare;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../view/v3_view.dart';
import '../view/v3_view_scope.dart';
import 'spend_maths.dart' show isSpendPaidByViewer;

// The spends in view (`V3.21b`): whose spends a Spends row lists and what
// amount it shows, under the Who spent pick (which starts from the view
// pill). The Who spent cards and the page's totals keep meaning who paid;
// only rows and sheets read this.

/// `true` for a spend saved for both of you (a split strictly between 0 and
/// 1; `0` is one person's, a negative split is "Just me").
bool isBothSpend(LocalExpense e) => e.splitRatio > 0.0 && e.splitRatio < 1.0;

/// Whose spends show, and how much of each, for one Who spent pick.
@immutable
class V3SpendsPickLens {
  /// `null` shows everyone in full (Together, or no pick).
  final bool? forViewer;
  final String? currentUserId;
  final String? viewerName;

  /// The picked person's view, for the odd-paisa rule of a half.
  final V3ViewScope? personScope;

  const V3SpendsPickLens({
    this.forViewer,
    this.currentUserId,
    this.viewerName,
    this.personScope,
  });

  static const V3SpendsPickLens everyone = V3SpendsPickLens();

  bool get isPicked => forViewer != null;

  /// What the pick shows of [e]: a person's own spend in full, the person's
  /// part of a Both spend, nothing of the other person's own spend.
  V3ViewShare share(LocalExpense e) {
    final mine = forViewer;
    if (mine == null) return V3ViewShare(shows: true, amount: e.amount);
    final paidByPicked = isSpendPaidByViewer(
          e,
          currentUserId: currentUserId,
          viewerName: viewerName,
        ) ==
        mine;
    if (!isBothSpend(e)) {
      return paidByPicked
          ? V3ViewShare(shows: true, amount: e.amount)
          : V3ViewShare.hidden;
    }
    final paise = (e.amount * 100).round();
    if ((e.splitRatio - 0.5).abs() > 1e-9) {
      // A spend with its own split: the split is the payer's part.
      final payer = (paise * e.splitRatio).round();
      final part = paidByPicked ? payer : paise - payer;
      return V3ViewShare(shows: true, amount: part / 100, isPart: true);
    }
    final scope =
        personScope ?? V3ViewScope(view: mine ? V3View.viewer : V3View.partner);
    return V3ViewShare(shows: true, amount: scope.half(e.amount), isPart: true);
  }

  bool shows(LocalExpense e) => share(e).shows;

  double amountOf(LocalExpense e) => share(e).amount;
}

/// What a row says for its amount: "₹1,000", or "₹500, your half of ₹1,000"
/// for the picked person's part of a Both spend ([whose] is "your" or
/// "Ancy's").
String spendAmountSpeech(
  LocalExpense e,
  V3ViewShare share, {
  required String whose,
}) {
  final full = '₹${formatCoveAmount(e.amount)}';
  if (!share.isPart) return full;
  final word = (e.splitRatio - 0.5).abs() > 1e-9 ? 'share' : 'half';
  return '₹${formatCoveAmount(share.amount)}, $whose $word of $full';
}

/// A row's trailing amount: the amount in [style], and for a part of a Both
/// spend the full amount small and struck out beside it (under it from 150%
/// text).
// NO-FRAME: half-and-struck amount (PROPOSED 2, V3.21b).
class V3SpendRowAmount extends StatelessWidget {
  static const ValueKey<String> struckKey =
      ValueKey<String>('v3_spend_row_amount_struck');

  final LocalExpense expense;
  final V3ViewShare? share;
  final TextStyle style;
  final Color color;

  const V3SpendRowAmount({
    super.key,
    required this.expense,
    required this.style,
    this.share,
    this.color = V3Colors.ink,
  });

  @override
  Widget build(BuildContext context) {
    final s = share;
    final main = CoveAmount(
      amount: s?.amount ?? expense.amount,
      compact: false,
      style: style,
      color: color,
    );
    if (s == null || !s.isPart) return main;
    final struck = CoveAmount(
      key: struckKey,
      amount: expense.amount,
      compact: false,
      style: V3Text.monoSmall.copyWith(
        fontWeight: FontWeight.w400,
        decoration: TextDecoration.lineThrough,
        decorationColor: V3Colors.graphite,
      ),
      color: V3Colors.graphite,
    );
    final stacked = MediaQuery.textScalerOf(context).scale(1.0) >= 1.5;
    if (stacked) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [main, struck],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [struck, const SizedBox(width: V3Space.xs), main],
    );
  }
}
