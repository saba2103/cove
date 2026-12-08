import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../add/v3_inline_mono_text.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'v3_avatar_stack.dart';

// Who pays the EMIs (Loans) and Who put it in (Savings), Together only
// (`V3.15g`, change log 22 and 29; Figma 692:20507, 692:28678; prototype
// `wpiCards()` / `whoPaysLoans()`, `.wpi-n`).

/// One person's card: photo (28), name, the share on the right (mono 13,
/// graphite), the amount (mono 22) and an optional short "₹19.5L left" line.
class V3WhoCard extends StatelessWidget {
  final V3AvatarPerson person;

  /// The name on the card ("You" for the phone owner); the photo's initial
  /// comes from [person].
  final String name;
  final double amount;
  final int pct;

  /// What is left on this person's part, shown as "₹19.5L left" when set.
  final double? left;

  const V3WhoCard({
    super.key,
    required this.person,
    required this.name,
    required this.amount,
    required this.pct,
    this.left,
  });

  String get semanticLabel => [
        name,
        '₹${formatCoveAmount(amount, compact: false)}',
        '$pct percent',
        if (left != null) _leftLine(left!),
      ].join(', ');

  static String _leftLine(double left) =>
      '₹${formatCoveAmount(left, compact: true)} left';

  @override
  Widget build(BuildContext context) {
    final graphiteMono = V3Text.monoSmall.copyWith(
      fontWeight: FontWeight.w400,
      color: V3Colors.graphite,
    );
    return Semantics(
      label: semanticLabel,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: CoveShape.decoration(
          V3Radius.card,
          color: V3Colors.paper,
          smoothing: V3Radius.smoothing,
        ),
        child: Padding(
          padding: const EdgeInsets.all(V3Space.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  V3AvatarStack(
                    people: [person],
                    size: V3AvatarSize.s28,
                    ringColor: V3Colors.paper,
                  ),
                  const SizedBox(width: V3Space.sm),
                  Expanded(
                    child: Text(
                      name,
                      style: V3Text.secondary.copyWith(
                        fontWeight: FontWeight.w600,
                        color: V3Colors.ink,
                      ),
                    ),
                  ),
                  Text('$pct%', style: graphiteMono),
                ],
              ),
              const SizedBox(height: V3Space.gridGap),
              // One line: a full amount scales down on a narrow card (320).
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: CoveAmount(
                  amount: amount,
                  maxLines: 1,
                  style: V3Text.monoDate.copyWith(
                    color: V3Colors.ink,
                    letterSpacing: V3Text.monoDate.fontSize! * -0.03,
                  ),
                ),
              ),
              if (left != null) ...[
                const SizedBox(height: V3Space.sm),
                V3InlineMonoText(
                  text: _leftLine(left!),
                  proseStyle: V3Text.small.copyWith(color: V3Colors.graphite),
                  monoStyle: graphiteMono,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One side of a [V3WhoCardsSection].
@immutable
class V3WhoCardSide {
  final V3AvatarPerson person;
  final String name;
  final double amount;
  final double? left;

  const V3WhoCardSide({
    required this.person,
    required this.name,
    required this.amount,
    this.left,
  });
}

/// The caps label and the two cards side by side (stacked at large text),
/// shares rounded so they add up to 100 (Rule 3).
class V3WhoCardsSection extends StatelessWidget {
  static const ValueKey<String> youCardKey = ValueKey<String>('v3_who_card_you');
  static const ValueKey<String> partnerCardKey =
      ValueKey<String>('v3_who_card_partner');

  final String label;
  final V3WhoCardSide you;
  final V3WhoCardSide partner;

  const V3WhoCardsSection({
    super.key,
    required this.label,
    required this.you,
    required this.partner,
  });

  @override
  Widget build(BuildContext context) {
    final shares = largestRemainderShares(<num>[
      (you.amount * 100).round(),
      (partner.amount * 100).round(),
    ]);
    final a = V3WhoCard(
      key: youCardKey,
      person: you.person,
      name: you.name,
      amount: you.amount,
      pct: shares[0],
      left: you.left,
    );
    final b = V3WhoCard(
      key: partnerCardKey,
      person: partner.person,
      name: partner.name,
      amount: partner.amount,
      pct: shares[1],
      left: partner.left,
    );
    final stack = MediaQuery.textScalerOf(context).scale(1.0) > 1.35;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            label.toUpperCase(),
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          ),
        ),
        const SizedBox(height: V3Space.sm),
        if (stack) ...[
          a,
          const SizedBox(height: V3Space.sheetTopPadding),
          b,
        ] else
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: a),
                const SizedBox(width: V3Space.sheetTopPadding),
                Expanded(child: b),
              ],
            ),
          ),
      ],
    );
  }
}
