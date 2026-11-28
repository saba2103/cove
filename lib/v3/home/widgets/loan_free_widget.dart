import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/cove_currency_formatter.dart';
import '../../charts/v3_candles.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../v3_home_actions.dart';
import '../v3_home_data.dart';

/// Half-width burnt Home `Loan-free` widget (`486:11123`, `486:11525`).
///
/// - Displays the household's real last-instalment month (`"Aug ’29"` per
///   Home frame `486:11525`) from active EMI subscriptions
///   (`totalInstallments` and `paidInstallments`), [V3Candles.onBurnt] for
///   instalments left, and `"₹X left of ₹Y"` from remaining and total
///   instalment amounts.
/// - Hidden via `HomeWidgetRegistry.isAvailable` when the home has no EMIs.
/// - Tapping opens [V3LoansPage] when [v3ShellProvider] is on, or legacy
///   [EmiTrackerScreen] when off.
class V3LoanFreeWidget extends StatelessWidget {
  static const ValueKey<String> cardKey =
      ValueKey<String>('v3_loan_free_widget');

  static const double _kInnerMinHeight =
      V3Size.spentTrackHeight + V3Size.illustrationSmall - V3Space.navPadding;

  final V3LoanFreeWidgetData data;
  final VoidCallback? onTap;

  const V3LoanFreeWidget({
    super.key,
    required this.data,
    this.onTap,
  });

  String _composeSemanticSummary() {
    final fullMonthYear = DateFormat('MMMM y').format(data.lastInstalmentMonth);
    final leftStr =
        '₹${formatCoveAmount(data.remainingAmount, compact: true)}';
    final totalStr = '₹${formatCoveAmount(data.totalAmount, compact: true)}';
    return 'Loan-free in $fullMonthYear, $leftStr left of $totalStr.';
  }

  @override
  Widget build(BuildContext context) {
    final leftStr =
        '₹${formatCoveAmount(data.remainingAmount, compact: true)}';
    final totalStr = '₹${formatCoveAmount(data.totalAmount, compact: true)}';
    final monthShort = DateFormat('MMM').format(data.lastInstalmentMonth);
    final twoDigitYear =
        (data.lastInstalmentMonth.year % 100).toString().padLeft(2, '0');
    final softPaper = V3Colors.paper.withValues(alpha: 0.86);
    final boldText = MediaQuery.boldTextOf(context);

    return V3WidgetCard(
      key: cardKey,
      variant: V3CardVariant.burnt,
      semanticLabel: _composeSemanticSummary(),
      onTap: onTap ?? () => openV3Loans(context),
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: _kInnerMinHeight),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  V3Icons.of(
                    V3IconKey.steps,
                    size: V3Size.linkArrow,
                    color: V3Colors.paper,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(width: V3Space.navPadding),
                  Flexible(
                    child: Text(
                      'LOAN-FREE IN',
                      style: V3Text.widgetCaps.copyWith(
                        color: V3Colors.paper,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: V3Space.sm),
              V3Candles.onBurnt(
                counts: data.candleCounts,
                paidCount: data.paidCandleCount,
              ),
              const SizedBox(height: V3Space.navPadding),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: V3Space.xs,
                runSpacing: V3Space.xxs,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: leftStr,
                          style: V3Text.monoSmall
                              .copyWith(color: V3Colors.paper)
                              .withBoldText(boldText),
                        ),
                        TextSpan(
                          text: ' left',
                          style: V3Text.small
                              .copyWith(
                                fontWeight: FontWeight.w600,
                                color: V3Colors.paper,
                              )
                              .withBoldText(boldText),
                        ),
                      ],
                    ),
                  ),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: 'of ',
                          style: V3Text.small
                              .copyWith(
                                fontWeight: FontWeight.w600,
                                color: softPaper,
                              )
                              .withBoldText(boldText),
                        ),
                        TextSpan(
                          text: totalStr,
                          style: V3Text.monoSmall
                              .copyWith(color: softPaper)
                              .withBoldText(boldText),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: V3Space.xs),
              V3MonoFloorBox(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$monthShort ',
                        style: V3Text.sheetTitle
                            .copyWith(
                              fontWeight: FontWeight.w500,
                              color: V3Colors.paper,
                            )
                            .withBoldText(boldText),
                      ),
                      TextSpan(
                        text: '’',
                        style: V3Text.sheetTitle
                            .copyWith(
                              fontWeight: FontWeight.w700,
                              color: V3Colors.paper,
                            )
                            .withBoldText(boldText),
                      ),
                      TextSpan(
                        text: twoDigitYear,
                        style: V3Text.monoCard
                            .copyWith(color: V3Colors.paper)
                            .withBoldText(boldText),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
