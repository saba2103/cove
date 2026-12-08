import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sync/db/app_database.dart';
import '../../sync/providers/active_home_provider.dart';
import '../commitments/commitment_backfill.dart' show CommitmentWhoPays;
import '../commitments/commitment_data.dart'
    show CommitmentCustomSplit, resolveEffectiveWhoPays;
import '../commitments/commitment_providers.dart'
    show v3SafeActiveHomeCreatorIdProvider, v3ViewerCommitmentRoleProvider;
import '../commitments/view_share.dart';
import '../home/v3_home_data.dart' show v3HomeHeaderProvider;
import 'v3_view.dart';

// One page's copy of the data for a view (`V3.15d`, change log 16): the share
// rule of `view_share.dart` applied to bills, subscriptions, loans and
// savings, and incomes and spends split by who earned or spent them. Nothing
// is changed in the data; the pages read their totals through this.
//
// Shares are worked out in the household's terms (the home creator is "you"),
// so both phones count the same halves and the odd paisa lands on the same
// person; Saba's share + Ancy's share = Together for every total.

/// Whose copy of Money, Income and Bills is showing.
@immutable
class V3ViewScope {
  /// The view as this phone reads it ([V3View.viewer] is the phone's owner).
  final V3View view;

  /// `true` when the person holding the phone created the home.
  final bool viewerIsHomeCreator;
  final String? homeCreatorId;
  final String viewerName;
  final String partnerName;

  const V3ViewScope({
    required this.view,
    this.viewerIsHomeCreator = true,
    this.homeCreatorId,
    this.viewerName = 'You',
    this.partnerName = 'Partner',
  });

  static const V3ViewScope together = V3ViewScope(view: V3View.together);

  bool get isTogether => view == V3View.together;

  /// `true` for the phone owner's own view.
  bool get isViewer => view == V3View.viewer;

  /// The view in household terms: [V3View.viewer] is the home creator.
  V3View get _household {
    if (isTogether || viewerIsHomeCreator) return view;
    return view == V3View.viewer ? V3View.partner : V3View.viewer;
  }

  /// "Saba's share", "Saba's share · [rest]", or null in Together.
  String? sub([String? rest]) => viewSub(
        view,
        viewerName: viewerName,
        partnerName: partnerName,
        rest: rest,
      );

  /// What this view counts of [amount] on [sub] (a bill, subscription, loan
  /// or SIP). A legacy custom split is scaled to [amount], so the two shares
  /// always add up to it.
  V3ViewShare commitment(LocalSubscription sub, double amount) {
    if (isTogether) return V3ViewShare(shows: true, amount: amount);
    final who = resolveEffectiveWhoPays(sub, homeCreatorId: homeCreatorId);
    final legacy = who == CommitmentWhoPays.both
        ? _scaledSplit(CommitmentCustomSplit.tryDecode(sub.splitJson), amount)
        : null;
    return viewShare(
      V3ShareItem(who: who, amount: amount, legacySplit: legacy),
      _household,
      viewerIsHomeCreator: true,
    );
  }

  /// This view's half of a joint [amount] (joint savings).
  double half(double amount) => isTogether
      ? amount
      : viewShare(
          V3ShareItem(who: CommitmentWhoPays.both, amount: amount),
          _household,
          viewerIsHomeCreator: true,
        ).amount;

  /// Whether an income or a spend of the phone owner ([byViewer]) or of the
  /// partner shows in this view.
  bool showsPerson({required bool byViewer}) =>
      isTogether || (byViewer == isViewer);
}

/// [split] scaled so its two parts add up to [amount] exactly (in paise).
CommitmentCustomSplit? _scaledSplit(
  CommitmentCustomSplit? split,
  double amount,
) {
  if (split == null) return null;
  final you = (split.youAmount * 100).round();
  final ancy = (split.ancyAmount * 100).round();
  final total = (amount * 100).round();
  if (you + ancy <= 0) return null;
  if (you + ancy == total) return split;
  final youPart = (total * you / (you + ancy)).round();
  return CommitmentCustomSplit(
    youAmount: youPart / 100,
    ancyAmount: (total - youPart) / 100,
  );
}

/// The tab's view as Money, Income and Bills read it. Without a partner it is
/// always Together.
final v3ViewScopeProvider = Provider<V3ViewScope>((ref) {
  final hasPartner = ref.watch(activeHomeHasPartnerProvider);
  final view = ref.watch(v3ViewProvider);
  if (!hasPartner || view == V3View.together) return V3ViewScope.together;
  final header = ref.watch(v3HomeHeaderProvider);
  return V3ViewScope(
    view: view,
    viewerIsHomeCreator:
        ref.watch(v3ViewerCommitmentRoleProvider) == CommitmentWhoPays.you,
    homeCreatorId: ref.watch(v3SafeActiveHomeCreatorIdProvider),
    viewerName: header.viewer.name,
    partnerName: header.partner?.name ?? 'Partner',
  );
});
