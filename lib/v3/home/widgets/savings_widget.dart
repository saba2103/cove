import 'package:flutter/material.dart';

import '../../../core/utils/cove_currency_formatter.dart';
import '../../add/v3_inline_mono_text.dart';
import '../../savings/saving_models.dart' show savingAmountInPaise;
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../v3_home_actions.dart';
import '../v3_home_savings_data.dart';

/// Half-width white Home `Savings` widget (`486:11526`, `486:11634`, `V3.6i`
/// item 4): `"Savings"`, `"+₹19K this month"` in green (left out when nothing
/// went in this month), the put-in hero (short form) with the green up arrow,
/// and `"SAVED AND INVESTED"`. Tapping opens the Savings page.
class V3SavingsWidget extends StatelessWidget {
  static const ValueKey<String> cardKey = ValueKey<String>('v3_savings_widget');

  static const double _kInnerMinHeight =
      V3Size.spentTrackHeight + V3Size.illustrationSmall - V3Space.navPadding;

  final V3SavingsWidgetData data;
  final VoidCallback? onTap;

  const V3SavingsWidget({super.key, required this.data, this.onTap});

  bool get _hasMonth => savingAmountInPaise(data.savedThisMonth) > 0;

  String get _monthLine =>
      '+₹${formatCoveAmount(data.savedThisMonth, compact: true)} this month';

  @override
  Widget build(BuildContext context) {
    final total = '₹${formatCoveAmount(data.savedSoFar, compact: true)}';
    final semantic = _hasMonth
        ? 'Savings: $total saved and invested, $_monthLine.'
        : 'Savings: $total saved and invested.';
    return V3WidgetCard(
      key: cardKey,
      semanticLabel: semantic,
      onTap: onTap ?? () => openV3Savings(context),
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: _kInnerMinHeight),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Savings',
                    style: V3Text.cardTitle.copyWith(color: V3Colors.ink),
                  ),
                  if (_hasMonth) ...[
                    const SizedBox(height: V3Space.xs),
                    V3InlineMonoText(
                      text: _monthLine,
                      proseStyle:
                          V3Text.small.copyWith(color: V3Colors.goodText),
                      monoStyle: V3Text.monoSmall.copyWith(
                        fontWeight: FontWeight.w400,
                        color: V3Colors.goodText,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: V3Space.sm),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    V3MonoFloorBox.figureOnly(
                      child: CoveAmount(
                        amount: data.savedSoFar,
                        compact: true,
                        style: V3Text.monoHero,
                        color: V3Colors.ink,
                      ),
                    ),
                    const SizedBox(width: V3Space.sm),
                    V3Icons.of(
                      V3IconKey.up,
                      size: V3Size.addHeaderChevron,
                      color: V3Colors.good,
                      excludeFromSemantics: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: V3Space.sm),
              Text(
                'SAVED AND INVESTED',
                style: V3Text.tinyCaps.copyWith(color: V3Colors.midText),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
