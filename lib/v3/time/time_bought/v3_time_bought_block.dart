import 'package:flutter/material.dart';

import '../../add/v3_inline_mono_text.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../time_bought.dart';
import 'time_bought_words.dart';

/// The Time bought block at the foot of the Routines page (`V3.7j`, Figma
/// 486:31291): the hours the bills that buy time give back each month, what
/// they cost, then one row per bill. A row opens its bill sheet. Callers leave
/// it out when no bill buys time; it never nudges anyone to buy any.
class V3TimeBoughtBlock extends StatelessWidget {
  static const ValueKey<String> blockKey = ValueKey<String>(
    'v3_time_bought_block',
  );
  static const ValueKey<String> heroKey = ValueKey<String>(
    'v3_time_bought_hero',
  );
  static ValueKey<String> rowKey(String id) =>
      ValueKey<String>('v3_time_bought_row_$id');

  final TimeBought data;
  final ValueChanged<String> onOpenBill;

  const V3TimeBoughtBlock({
    super.key = blockKey,
    required this.data,
    required this.onOpenBill,
  });

  @override
  Widget build(BuildContext context) {
    final sub = V3Text.secondary.copyWith(color: V3Colors.graphite);
    final subMono = sub.copyWith(
      fontFamily: V3Text.monoFamily,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final hero = Semantics(
      key: heroKey,
      container: true,
      label:
          'About ${data.totalHours} hours back every month, '
          '${data.forAmountLine}',
      excludeSemantics: true,
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: V3Space.gridGap,
        runSpacing: V3Space.xs,
        children: [
          Text(
            data.hoursLabel,
            style: V3Text.monoHero.copyWith(color: V3Colors.goodTextOnBg),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'back every month',
                style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
              ),
              V3InlineMonoText(
                text: data.forAmountLine,
                proseStyle: sub,
                monoStyle: subMono,
              ),
            ],
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        V3Section(
          label: 'Time bought',
          trailing: Text(timeBoughtNamesLine(data), style: sub),
        ),
        const SizedBox(height: V3Space.xs),
        hero,
        const SizedBox(height: V3Space.xs),
        for (var i = 0; i < data.bills.length; i++)
          _BillRow(
            key: rowKey(data.bills[i].id),
            bill: data.bills[i],
            showSeparator: i < data.bills.length - 1,
            onTap: () => onOpenBill(data.bills[i].id),
          ),
        const SizedBox(height: V3Space.sm),
        Text(
          'Paying for time is money well spent. It’s yours to rest, or to '
          'spend together.',
          style: sub,
        ),
      ],
    );
  }
}

class _BillRow extends StatelessWidget {
  final TimeBoughtBill bill;
  final bool showSeparator;
  final VoidCallback onTap;

  const _BillRow({
    super.key,
    required this.bill,
    required this.showSeparator,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scaled = MediaQuery.textScalerOf(context).scale(1.0) > 1.35;
    final sub = V3Text.secondary.copyWith(color: V3Colors.graphite);
    final amount = timeBoughtRowAmount(bill);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(bill.name, style: V3Text.rowTitle.copyWith(color: V3Colors.ink)),
        const SizedBox(height: V3Space.xxs),
        V3InlineMonoText(
          text: bill.aboutLine,
          proseStyle: sub,
          monoStyle: sub.copyWith(
            fontFamily: V3Text.monoFamily,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
    final right = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          amount,
          style: V3Text.monoAmount.copyWith(
            fontWeight: FontWeight.w400,
            color: V3Colors.ink,
          ),
        ),
        const SizedBox(width: V3Space.sm),
        V3Icons.of(
          V3IconKey.chevronRight,
          size: V3Size.addHeaderChevron,
          color: V3Colors.midMark,
          excludeFromSemantics: true,
        ),
      ],
    );
    return Semantics(
      button: true,
      label: '${bill.name}, $amount, ${bill.aboutLine}',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: V3Size.rowHeight),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: V3Space.cardPadding,
                ),
                child: scaled
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          words,
                          const SizedBox(height: V3Space.xs),
                          right,
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(child: words),
                          const SizedBox(width: V3Space.gridGap),
                          right,
                        ],
                      ),
              ),
            ),
            if (showSeparator)
              Container(height: V3Size.hairline, color: V3Colors.line),
          ],
        ),
      ),
    );
  }
}
