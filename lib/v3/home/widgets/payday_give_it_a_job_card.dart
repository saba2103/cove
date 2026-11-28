import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shape/cove_shape.dart';
import '../../../core/utils/cove_currency_formatter.dart';
import '../../income/v3_give_it_a_job_sheet.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../v3_home_actions.dart';
import '../v3_home_data.dart';

/// Pinned Home state card on payday when unplanned monthly pay remains and
/// household savings goals exist (`V3.3h` Part 2b; Figma `486:11826` inside
/// `486:11813` `Home · Payday, after the report`, `05-copy.md:40`,
/// `03-prototype/src/home.js:60`).
///
/// - White `paper` `r14` squircle card pinned above `V3HomeGrid` behind
///   `missedPayment` and `monthReportReady`.
/// - Title: `"₹1,55,783 has no plan yet"` (`SpaceMonoCove` figure + `Urbanist`
///   SemiBold prose).
/// - Subtitle: `"Give it a job before it blends into the month. Savings first?"`
/// - Actions: burnt `"Give it a job"` (opens [V3GiveItAJobSheet]) and outlined
///   `"Later"` (dismisses the card for this month with a `3.2 s` Undo toast).
class V3PaydayGiveItAJobCard extends ConsumerWidget {
  static const ValueKey<String> cardKey =
      ValueKey<String>('v3_payday_give_it_a_job_card');
  static const ValueKey<String> giveItAJobButtonKey =
      ValueKey<String>('v3_payday_give_it_a_job_button');
  static const ValueKey<String> laterButtonKey =
      ValueKey<String>('v3_payday_later_button');

  static const double _kSmallButtonOverhang =
      (V3Size.minTapTarget - V3Size.buttonSmallHeight) / 2;

  final V3PaydayGiveItAJobCardData data;
  final VoidCallback? onGiveItAJob;
  final VoidCallback? onLater;

  const V3PaydayGiveItAJobCard({
    super.key,
    required this.data,
    this.onGiveItAJob,
    this.onLater,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final amountStr = formatCoveCurrency(
      data.unplannedAmount,
      '₹',
      compact: false,
    );
    const subtitleText =
        'Give it a job before it blends into the month. Savings first?';
    final boldText = MediaQuery.boldTextOf(context);

    void handleGiveItAJob() {
      if (onGiveItAJob != null) {
        onGiveItAJob!();
        return;
      }
      unawaited(
        V3GiveItAJobSheet.show(
          context: context,
          monthOverride: data.month,
          toastHost: V3ToastHost.maybeOf(context),
        ),
      );
    }

    void handleLater() {
      if (onLater != null) {
        onLater!();
        return;
      }
      unawaited(
        dismissV3HomePaydayCardWithUndo(
          context,
          ref,
          month: data.month,
        ),
      );
    }

    return Semantics(
      key: cardKey,
      container: true,
      explicitChildNodes: true,
      child: DecoratedBox(
        decoration: CoveShape.decoration(
          V3Radius.card,
          color: V3Colors.paper,
          smoothing: V3Radius.smoothing,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            V3Space.md,
            V3Space.md,
            V3Space.md,
            V3Space.md - _kSmallButtonOverhang,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                container: true,
                label: '$amountStr has no plan yet. $subtitleText',
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: amountStr,
                            style: V3Text.monoAmount
                                .copyWith(
                                  fontWeight: FontWeight.w400,
                                  color: V3Colors.ink,
                                )
                                .withBoldText(boldText),
                          ),
                          TextSpan(
                            text: ' has no plan yet',
                            style: V3Text.rowTitle
                                .copyWith(color: V3Colors.ink)
                                .withBoldText(boldText),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: V3Space.xs),
                    Text(
                      subtitleText,
                      style: V3Text.secondary.copyWith(
                        color: V3Colors.graphite,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(
                height: V3Space.cardPadding - _kSmallButtonOverhang,
              ),
              Wrap(
                spacing: V3Space.sm,
                runSpacing: V3Space.xxs,
                children: [
                  V3Button.primary(
                    key: giveItAJobButtonKey,
                    label: 'Give it a job',
                    size: V3ButtonSize.small,
                    onPressed: handleGiveItAJob,
                  ),
                  V3Button.secondary(
                    key: laterButtonKey,
                    label: 'Later',
                    size: V3ButtonSize.small,
                    outlined: true,
                    semanticLabel: 'Dismiss payday plan card for later',
                    onPressed: handleLater,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
