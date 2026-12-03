import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../time/calendar/v3_calendar_month_page.dart';
import '../../widgets/v3_widgets.dart';
import '../v3_home_time.dart';

/// Half-width Home `Big days` widget (Figma 486:11485, `V3.7m`), built like
/// Bills: "Big days" with the gift icon, "Sun · in 18 days", the burnt day
/// with its month, and the name in caps. Shown only while a big day is ahead.
/// A tap opens the calendar's Month view (prototype `ACT.bigDays`).
class V3BigDaysWidget extends StatelessWidget {
  static const ValueKey<String> cardKey = ValueKey<String>(
    'v3_big_days_widget',
  );

  static const double _kInnerMinHeight =
      V3Size.spentTrackHeight + V3Size.illustrationSmall - V3Space.navPadding;

  final V3BigDaysWidgetData data;
  final VoidCallback? onTap;

  const V3BigDaysWidget({super.key, required this.data, this.onTap});

  /// Pushes the Month view on the big day's month.
  static Future<void> openMonth(BuildContext context, DateTime day) =>
      Navigator.of(context).push<void>(
        CupertinoPageRoute<void>(
          settings: const RouteSettings(name: '/v3/time/calendar/month'),
          builder: (_) => V3CalendarMonthPage(initialDay: day),
        ),
      );

  String get _semanticLabel =>
      'Big days: ${data.title}, ${DateFormat('EEE d MMM').format(data.day)}, '
      '${data.countLabel}.';

  @override
  Widget build(BuildContext context) {
    final boldText = MediaQuery.boldTextOf(context);
    final words = V3Text.small
        .copyWith(color: V3Colors.graphite)
        .withBoldText(boldText);
    final digits = V3Text.monoSmall
        .copyWith(color: V3Colors.graphite)
        .withBoldText(boldText);
    final weekday = DateFormat('EEE').format(data.day);
    final count = data.daysAway > 1
        ? <TextSpan>[
            TextSpan(text: '$weekday · in ', style: words),
            TextSpan(text: '${data.daysAway}', style: digits),
            TextSpan(text: ' days', style: words),
          ]
        : <TextSpan>[
            TextSpan(text: '$weekday · ${data.countLabel}', style: words),
          ];

    return V3WidgetCard(
      key: cardKey,
      semanticLabel: _semanticLabel,
      onTap: onTap ?? () => openMonth(context, data.day),
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: _kInnerMinHeight),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      'Big days',
                      style: V3Text.cardTitle.copyWith(color: V3Colors.ink),
                    ),
                  ),
                  V3Icons.of(
                    V3IconKey.gift,
                    size: V3Size.chevron,
                    color: V3Colors.burnt,
                    excludeFromSemantics: true,
                  ),
                ],
              ),
              const SizedBox(height: V3Space.xs),
              Text.rich(TextSpan(children: count)),
              const SizedBox(height: V3Space.sm),
              V3MonoFloorBox(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${data.day.day}',
                        style: V3Text.monoBig
                            .copyWith(color: V3Colors.burnt)
                            .withBoldText(boldText),
                      ),
                      TextSpan(
                        text: ' ${DateFormat('MMM').format(data.day)}',
                        style: V3Text.small
                            .copyWith(
                              fontWeight: FontWeight.w600,
                              color: V3Colors.burnt,
                            )
                            .withBoldText(boldText),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: V3Space.sm),
              Text(
                data.title.toUpperCase(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: V3Text.tinyCaps.copyWith(color: V3Colors.midText),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
