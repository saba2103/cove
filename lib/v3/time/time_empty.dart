import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import '../view/v3_view.dart' show V3View;
import '../view/partner_words.dart';

// Empty and error lines on Time (`V3.17i`, change log 54, frames 692:42650
// to 692:42748, prototype `wave9.js` `devEmpty`).

/// "A free day for both of you." in Together; the one-person views say
/// "for you" / "for Ancy".
// NO-FRAME (PROPOSED): the two one-person variants.
String emptyDayLine(V3View who, String partnerName) {
  final whom = switch (who) {
    V3View.together => 'both of you',
    V3View.viewer => 'you',
    V3View.partner => partnerMidSentence(partnerName),
  };
  return 'A free day for $whom. Add a plan to keep it that way, or not.';
}

/// "No plans yet for either of you." in Together.
// NO-FRAME (PROPOSED): the two one-person variants.
String emptyWeekLine(V3View who, String partnerName) {
  final whom = switch (who) {
    V3View.together => 'either of you',
    V3View.viewer => 'you',
    V3View.partner => partnerMidSentence(partnerName),
  };
  return 'No plans yet for $whom. Routines and habits still show on each day.';
}

/// `No plans in December yet`.
String emptyMonthTitle(String month) => 'No plans in $month yet';

const String kEmptyMonthLine =
    "Birthdays and bills show up here on their own once they're in.";

/// The Day / Week / Month sub-line in the partner's view (692:41837,
/// 692:41916, 692:41989): `Ancy's day`.
String partnerViewSub(String partnerName, String unit) =>
    "$partnerName's $unit";

/// An empty state: the title, the line, and one white action.
class V3TimeEmpty extends StatelessWidget {
  final String title;
  final String line;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Key? actionKey;

  const V3TimeEmpty({
    super.key,
    required this.title,
    required this.line,
    this.actionLabel,
    this.onAction,
    this.actionKey,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      // One block for a screen reader: the title, then the line.
      MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(
                title,
                style: V3Text.cardTitle.copyWith(
                  fontWeight: FontWeight.w700,
                  color: V3Colors.ink,
                ),
              ),
            ),
            const SizedBox(height: V3Space.xs),
            Text(
              line,
              style: V3Text.secondary.copyWith(color: V3Colors.graphite),
            ),
          ],
        ),
      ),
      if (actionLabel != null && onAction != null) ...[
        const SizedBox(height: V3Space.md),
        V3Button.secondary(
          key: actionKey,
          label: actionLabel!,
          size: V3ButtonSize.small,
          onPressed: onAction,
        ),
      ],
    ],
  );
}

// NO-FRAME: drawn on Day only; also under the tabs on Week and Month, and
// its warning mark is graphite (the prototype's is burnt).
/// Couldn't load the partner's plans (692:42748): a quiet white card, never
/// red. Pull down to try again; a screen reader gets "Try again" on it.
class V3PartnerPlansErrorCard extends StatelessWidget {
  static const ValueKey<String> cardKey = ValueKey<String>(
    'v3_time_partner_plans_error',
  );

  final String partnerName;
  final VoidCallback onRetry;

  const V3PartnerPlansErrorCard({
    super.key = cardKey,
    required this.partnerName,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final title = "Couldn't load ${partnerMidSentence(partnerName)}'s plans";
    const line = 'Yours are here. Pull down to try again.';
    return Padding(
      padding: const EdgeInsets.only(top: V3Space.md),
      child: Semantics(
        container: true,
        label: '$title. $line',
        onTap: onRetry,
        onTapHint: 'Try again',
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.all(V3Space.cardPadding),
          decoration: CoveShape.decoration(
            V3Radius.card,
            color: V3Colors.paper,
            smoothing: V3Radius.smoothing,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: V3Space.xxs),
                child: V3Icons.of(
                  V3IconKey.warning,
                  size: V3Size.chevron,
                  // The prototype draws it burnt; the prompt keeps the card
                  // quiet, so it is graphite.
                  color: V3Colors.graphite,
                  excludeFromSemantics: true,
                ),
              ),
              const SizedBox(width: V3Space.md - V3Space.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: V3Text.secondary.copyWith(
                        fontWeight: FontWeight.w600,
                        color: V3Colors.ink,
                      ),
                    ),
                    Text(
                      line,
                      style: V3Text.secondary.copyWith(
                        color: V3Colors.graphite,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
