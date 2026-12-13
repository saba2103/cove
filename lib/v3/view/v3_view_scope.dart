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
import 'partner_words.dart';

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
    this.partnerName = kYourPartner,
  });

  static const V3ViewScope together = V3ViewScope(view: V3View.together);

  /// The home creator's own view (household words), for working out the home
  /// creator's part of something.
  static const V3ViewScope homeCreator = V3ViewScope(view: V3View.viewer);

  bool get isTogether => view == V3View.together;

  /// `true` for the phone owner's own view.
  bool get isViewer => view == V3View.viewer;

  /// The view in household terms: [V3View.viewer] is the home creator.
  V3View get _household {
    if (isTogether || viewerIsHomeCreator) return view;
    return view == V3View.viewer ? V3View.partner : V3View.viewer;
  }

  /// `true` for the home creator's own view (whoever holds the phone).
  bool get isHomeCreatorView => !isTogether && _household == V3View.viewer;

  /// The other person's view on this phone (Together stays Together).
  V3ViewScope get otherPerson => isTogether
      ? this
      : V3ViewScope(
          view: isViewer ? V3View.partner : V3View.viewer,
          viewerIsHomeCreator: viewerIsHomeCreator,
          homeCreatorId: homeCreatorId,
          viewerName: viewerName,
          partnerName: partnerName,
        );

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

  /// What this view counts of a saving (a goal, a SIP or a put-in) owned by
  /// [householdWho] in the household's words (`you` is the home creator), as
  /// Savings stores it (`V3.15e`). [realSplit] (household words, `youAmount`
  /// is the home creator's) is the known split of a joint one (`V3.15h`).
  V3ViewShare saving(
    CommitmentWhoPays householdWho,
    double amount, {
    CommitmentCustomSplit? realSplit,
  }) {
    if (isTogether) return V3ViewShare(shows: true, amount: amount);
    return viewShare(
      V3ShareItem(who: householdWho, amount: amount, realSplit: realSplit),
      _household,
      viewerIsHomeCreator: true,
    );
  }

  /// This view's part of [amount] when the home creator's part is
  /// [creatorFraction] of it: the home creator's part is rounded to the
  /// paisa and the other person's is the rest, so the two add up (`V3.15e`,
  /// a holding's worth).
  double partOf(double amount, {required double creatorFraction}) {
    if (isTogether) return amount;
    final total = (amount * 100).round();
    final creator = (total * creatorFraction.clamp(0.0, 1.0)).round();
    final mine = _household == V3View.viewer ? creator : total - creator;
    return mine / 100;
  }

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
    partnerName: header.partner?.name ?? kYourPartner,
  );
});

/// The phone owner's view and the partner's view, for the Together-only Who
/// cards (`V3.15g`); null without a partner.
final v3PersonViewScopesProvider =
    Provider<({V3ViewScope viewer, V3ViewScope partner})?>((ref) {
  if (!ref.watch(activeHomeHasPartnerProvider)) return null;
  final header = ref.watch(v3HomeHeaderProvider);
  final viewer = V3ViewScope(
    view: V3View.viewer,
    viewerIsHomeCreator:
        ref.watch(v3ViewerCommitmentRoleProvider) == CommitmentWhoPays.you,
    homeCreatorId: ref.watch(v3SafeActiveHomeCreatorIdProvider),
    viewerName: header.viewer.name,
    partnerName: header.partner?.name ?? kYourPartner,
  );
  return (viewer: viewer, partner: viewer.otherPerson);
});
