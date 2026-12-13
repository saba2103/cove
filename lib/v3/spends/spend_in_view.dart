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

// ---------------------------------------------------------------------------
// V3.21c: the other person's spends in the Day and Category sheets.
// ---------------------------------------------------------------------------

/// The line over the other person's spends in a sheet (PROPOSED 3): "Ancy's"
/// in your pick ("Your partner's" before the name is known), "Yours" in the
/// partner's pick. Never a pronoun for the partner.
String spendsOthersLine({required bool forViewer, String? partnerName}) {
  if (!forViewer) return 'Yours';
  final name = partnerName?.trim() ?? '';
  return name.isEmpty ? "Your partner's" : "$name's";
}

/// The Day sheet's line when the picked person spent nothing that day but
/// the other person did (PROPOSED 3): "Nothing from you this day."
String spendsNothingFromLine({required bool forViewer, String? partnerName}) {
  final name = partnerName?.trim() ?? '';
  final who = forViewer ? 'you' : (name.isEmpty ? 'your partner' : name);
  return 'Nothing from $who this day.';
}

/// The other person's spends in a Day or Category sheet under the pick:
/// a hairline, the [line] ("Ancy's"), then [rows] dimmed. The rows carry no
/// tap, edit or delete; a screen reader hears each as disabled.
// NO-FRAME: disabled spends in the Day and Category sheets (PROPOSED 3, V3.21c).
class V3SpendsOthersSection extends StatelessWidget {
  static const ValueKey<String> lineKey =
      ValueKey<String>('v3_spends_others_line');

  /// How far the other person's rows are dimmed.
  static const double dimOpacity = 0.4;

  final String line;
  final List<Widget> rows;

  const V3SpendsOthersSection({
    super.key,
    required this.line,
    required this.rows,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: V3Space.md),
        Semantics(
          header: true,
          child: Text(
            line,
            key: lineKey,
            style: V3Text.secondary.copyWith(
              fontWeight: FontWeight.w600,
              color: V3Colors.graphite,
            ),
          ),
        ),
        const SizedBox(height: V3Space.xs),
        for (final row in rows)
          IgnorePointer(child: Opacity(opacity: dimOpacity, child: row)),
      ],
    );
  }
}
