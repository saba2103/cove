import 'package:flutter/material.dart';

import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../v3_home_actions.dart' show openV3Calendar;
import '../v3_home_time_widgets_data.dart';
import 'home_small_widget.dart';

/// Half-width Home `Free together` widget (change 18, Figma 692:12913,
/// `V3.12j`): "Today · 3 short gaps", the current or next window ("1 to 5
/// PM", V3.21o) and "23H THIS WEEK". A tap opens Time.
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
    final use24 = MediaQuery.alwaysUse24HourFormatOf(context);
    final big = d.big(use24Hour: use24);
    final bigDigits = V3Text.monoBig
        .copyWith(color: V3Colors.ink)
        .withBoldText(boldText);
    final bigWords = V3Text.small
        .copyWith(fontWeight: FontWeight.w600, color: V3Colors.ink)
        .withBoldText(boldText);
    return V3HomeSmallWidget(
      key: cardKey,
      title: 'Free together',
      icon: V3IconKey.clock,
      semanticLabel: d.semanticLabel(use24Hour: use24),
      onTap: open,
      line: V3HomeSmallWidget.monoDigits(d.line, words, digits),
      // NO-FRAME (V3.21o, PROPOSED 1): the window as a range, "1 to 5 PM".
      // Times in Space Mono Cove 44 like the Routines widget's "6:35"; the
      // words ("to", "PM", "min") as its "PM". It scales down, then wraps
      // between words, never clipped.
      big: big == null
          ? null
          : V3MonoFloorBox(
              child: Text.rich(
                _rangeSpan(big, words: bigWords, digits: bigDigits),
              ),
            ),
      label: d.label,
    );
  }

  /// [text] with each clock time (`1`, `5:30`, `13:00`) in [digits] and the
  /// rest in [words].
  static TextSpan _rangeSpan(
    String text, {
    required TextStyle words,
    required TextStyle digits,
  }) {
    final spans = <TextSpan>[];
    text.splitMapJoin(
      RegExp(r'\d+(?::\d+)?'),
      onMatch: (m) {
        spans.add(TextSpan(text: m[0], style: digits));
        return '';
      },
      onNonMatch: (s) {
        if (s.isNotEmpty) spans.add(TextSpan(text: s, style: words));
        return '';
      },
    );
    return TextSpan(children: spans);
  }
}
