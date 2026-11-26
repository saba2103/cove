import 'package:flutter/widgets.dart';

import '../../core/utils/cove_currency_formatter.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';

/// Renders a currency amount in `SpaceMonoCove` using full Indian grouping by
/// default or v3 short `K` / `L` notation when [compact] is `true`.
///
/// When the digit size of [style] is `40dp` or larger ([V3Size.rupeeSplitThreshold]),
/// the currency [symbol] (`₹` by default) is drawn at `50%` ([V3Size.rupeeHeroScale])
/// of the digit size on the same baseline; below `40dp` it matches the digit
/// size. Both spans always use [V3Text.monoFamily] with tabular figures and
/// honour the ambient [MediaQueryData.textScaler].
class CoveAmount extends StatelessWidget {
  final num amount;
  final TextStyle style;
  final Color? color;
  final bool compact;
  final String symbol;
  final TextAlign? textAlign;
  final int? maxLines;

  const CoveAmount({
    super.key,
    required this.amount,
    required this.style,
    this.color,
    this.compact = false,
    this.symbol = '₹',
    this.textAlign,
    this.maxLines,
  });

  @override
  Widget build(BuildContext context) {
    final baseStyle = style
        .copyWith(
          fontFamily: V3Text.monoFamily,
          fontFeatures: const [FontFeature.tabularFigures()],
          color: color ?? style.color,
        )
        .resolveBold(context);
    final digitSize = baseStyle.fontSize ?? V3Text.monoCard.fontSize!;
    final isLargeHero = digitSize >= V3Size.rupeeSplitThreshold;
    final symbolSize =
        isLargeHero ? digitSize * V3Size.rupeeHeroScale : digitSize;

    final formatted = formatCoveAmount(amount, compact: compact);
    final isNegative = formatted.startsWith(kCoveTrueMinus);
    final digits =
        isNegative ? formatted.substring(kCoveTrueMinus.length) : formatted;

    return Text.rich(
      TextSpan(
        children: [
          if (isNegative) const TextSpan(text: kCoveTrueMinus),
          if (symbol.isNotEmpty)
            isLargeHero
                ? TextSpan(
                    text: symbol,
                    style: baseStyle.copyWith(
                      fontSize: symbolSize,
                      letterSpacing: 0,
                    ),
                  )
                : TextSpan(text: symbol),
          TextSpan(text: digits),
        ],
      ),
      style: baseStyle,
      textAlign: textAlign,
      maxLines: maxLines,
    );
  }
}
