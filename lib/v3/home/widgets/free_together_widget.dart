import 'package:flutter/material.dart';

import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../v3_home_actions.dart' show openV3Calendar;
import '../v3_home_time_widgets_data.dart';
import 'home_small_widget.dart';

/// Half-width Home `Free together` widget (change 18, Figma 692:12913,
/// `V3.12j`): "Today · 3 short gaps", the next window ("1h" in Space Mono
/// Cove 44) and "23H THIS WEEK". A tap opens Time.
///
/// What the three numbers count is PROPOSED (see
/// [V3FreeTogetherWidgetData]). [data] null is the loading state (NO-FRAME).
class V3FreeTogetherWidget extends StatelessWidget {
  static const ValueKey<String> cardKey =
      ValueKey<String>('v3_free_together_widget');

  final V3FreeTogetherWidgetData? data;
  final VoidCallback? onTap;

  const V3FreeTogetherWidget({super.key, required this.data, this.onTap});

  @override
  Widget build(BuildContext context) {
    final d = data;
    final open = onTap ?? () => openV3Calendar(context);
    if (d == null) {
      // NO-FRAME: Free together widget loading (title and icon only).
      return V3HomeSmallWidget(
        key: cardKey,
        title: 'Free together',
        icon: V3IconKey.clock,
        semanticLabel: 'Free together',
        onTap: open,
      );
    }
    final boldText = MediaQuery.boldTextOf(context);
    final words = V3Text.small
        .copyWith(color: V3Colors.graphite)
        .withBoldText(boldText);
    final digits = V3Text.monoSmall
        .copyWith(color: V3Colors.graphite)
        .withBoldText(boldText);
    final main = d.bigMain;
    return V3HomeSmallWidget(
      key: cardKey,
      title: 'Free together',
      icon: V3IconKey.clock,
      semanticLabel: d.semanticLabel,
      onTap: open,
      line: V3HomeSmallWidget.monoDigits(d.line, words, digits),
      // Figma sets "1h" whole in Space Mono Cove; under an hour the unit is
      // a word ("45 min").
      big: main == null
          ? null
          : V3MonoFloorBox(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: main,
                      style: V3Text.monoBig
                          .copyWith(color: V3Colors.ink)
                          .withBoldText(boldText),
                    ),
                    if (d.bigSuffix != null)
                      TextSpan(
                        text: d.bigSuffix,
                        style: V3Text.small
                            .copyWith(
                              fontWeight: FontWeight.w600,
                              color: V3Colors.ink,
                            )
                            .withBoldText(boldText),
                      ),
                  ],
                ),
              ),
            ),
      label: d.label,
    );
  }
}
