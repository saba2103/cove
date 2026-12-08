import 'package:flutter/foundation.dart' show immutable;

import '../../sync/db/app_database.dart' show LocalSubscription;
import '../view/v3_view.dart';
import 'commitment_backfill.dart' show CommitmentWhoPays;
import 'commitment_data.dart' show CommitmentCustomSplit;

// The share rule (`V3.15b`, change log 16 and 24), in one place: for a view
// and an item, whether it shows and how much of it counts.
//
// - Together: everything, in full.
// - A person's view: their own items in full, plus their half of a joint one
//   (a Both bill is half its amount; a joint saving counts half).
// - Where the real split of a joint item is known (a holding's Who put it in,
//   change 24; `V3.15h`), [V3ShareItem.realSplit] is used instead of half.
// - A bill or loan saved with a legacy custom split keeps its saved amounts
//   until it is edited (Phase 15 PROPOSED 1).
//
// Saba's share + Ancy's share = Together for every total: the extra paisa of
// an odd half goes to the home creator, so both phones count the same.

/// What one view counts of [amount] on a bill, subscription, loan or SIP
/// (`V3ViewScope.commitment`); the maths take it so a page can read its view.
typedef V3CommitmentShare = V3ViewShare Function(
  LocalSubscription sub,
  double amount,
);

/// One item as the share rule reads it.
@immutable
class V3ShareItem {
  /// Who owns or pays it, as the viewer's phone reads it (V3.15a's
  /// `resolveWhoPaysForViewer`): `you` is the viewer, `ancy` the partner.
  final CommitmentWhoPays who;

  /// The full amount, in rupees.
  final double amount;

  /// A legacy custom split, viewer-relative (`youAmount` is the viewer's;
  /// `customSplitForViewerRole` turns a stored one round).
  final CommitmentCustomSplit? legacySplit;

  /// The real split of a joint item when it is known (`V3.15h` fills it):
  /// `youAmount` is the viewer's part. Wins over [legacySplit] and half.
  final CommitmentCustomSplit? realSplit;

  const V3ShareItem({
    required this.who,
    required this.amount,
    this.legacySplit,
    this.realSplit,
  });
}

/// What a view counts of one item.
@immutable
class V3ViewShare {
  final bool shows;
  final double amount;

  /// A joint item in a person's view (the row says "Half of ₹9,000").
  final bool isPart;

  const V3ViewShare({
    required this.shows,
    required this.amount,
    this.isPart = false,
  });

  static const V3ViewShare hidden = V3ViewShare(shows: false, amount: 0);
}

/// How much of [item] counts in [view]. [viewerIsHomeCreator] decides who
/// gets the extra paisa of an odd half (the home creator always does).
V3ViewShare viewShare(
  V3ShareItem item,
  V3View view, {
  required bool viewerIsHomeCreator,
}) {
  if (view == V3View.together) {
    return V3ViewShare(shows: true, amount: item.amount);
  }
  final forViewer = view == V3View.viewer;
  switch (item.who) {
    case CommitmentWhoPays.you:
      return forViewer
          ? V3ViewShare(shows: true, amount: item.amount)
          : V3ViewShare.hidden;
    case CommitmentWhoPays.ancy:
      return forViewer
          ? V3ViewShare.hidden
          : V3ViewShare(shows: true, amount: item.amount);
    case CommitmentWhoPays.both:
      final split = item.realSplit ?? item.legacySplit;
      if (split != null) {
        return V3ViewShare(
          shows: true,
          amount: forViewer ? split.youAmount : split.ancyAmount,
          isPart: true,
        );
      }
      final paise = (item.amount * 100).round();
      final small = paise ~/ 2;
      final big = paise - small;
      // The home creator takes the bigger half.
      final viewerPaise = viewerIsHomeCreator ? big : small;
      final mine = forViewer ? viewerPaise : paise - viewerPaise;
      return V3ViewShare(shows: true, amount: mine / 100, isPart: true);
  }
}

/// The total [view] counts over [items], in rupees, added in paise so the two
/// people's totals add up to Together's exactly.
double viewTotal(
  Iterable<V3ShareItem> items,
  V3View view, {
  required bool viewerIsHomeCreator,
}) {
  var paise = 0;
  for (final i in items) {
    final s = viewShare(i, view, viewerIsHomeCreator: viewerIsHomeCreator);
    if (s.shows) paise += (s.amount * 100).round();
  }
  return paise / 100;
}
