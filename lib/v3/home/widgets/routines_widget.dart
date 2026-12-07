import 'package:flutter/material.dart';

import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../v3_home_actions.dart' show openV3Routines;
import '../v3_home_time_widgets_data.dart';
import 'home_small_widget.dart';

/// Half-width Home `Routines` widget (change 18, Figma 692:12912,
/// `V3.12j`): "4 left today", the next routine's time ("6:35" in Space Mono
/// Cove 44 with "PM"), its name in caps, and the owner's 24 photo top right.
/// A tap opens Routines.
///
/// [data] null is the loading state (NO-FRAME).
class V3RoutinesWidget extends StatelessWidget {
  static const ValueKey<String> cardKey =
      ValueKey<String>('v3_routines_widget');
  static const ValueKey<String> ownerKey =
      ValueKey<String>('v3_routines_widget_owner');
  static const ValueKey<String> doneKey =
      ValueKey<String>('v3_routines_widget_done');

  final V3RoutinesWidgetData? data;
  final VoidCallback? onTap;

  const V3RoutinesWidget({super.key, required this.data, this.onTap});

  @override
  Widget build(BuildContext context) {
    final d = data;
    final open = onTap ?? () => openV3Routines(context);
    if (d == null) {
      // NO-FRAME: Routines widget loading (title and icon only).
      return V3HomeSmallWidget(
        key: cardKey,
        title: 'Routines',
        icon: V3IconKey.repeat,
        iconLeads: true,
        semanticLabel: 'Routines',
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
    final Widget? big;
    if (d.hasNext) {
      big = V3MonoFloorBox(
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: d.timeMain,
                style: V3Text.monoBig
                    .copyWith(color: V3Colors.ink)
                    .withBoldText(boldText),
              ),
              TextSpan(
                text: ' ${d.timePeriod}',
                style: V3Text.small
                    .copyWith(fontWeight: FontWeight.w600, color: V3Colors.ink)
                    .withBoldText(boldText),
              ),
            ],
          ),
        ),
      );
    } else if (!d.hasRoutines) {
      // NO-FRAME: no routine yet, "0" as the big thing (prototype).
      big = Text(
        '0',
        style: V3Text.monoBig
            .copyWith(color: V3Colors.ink)
            .withBoldText(boldText),
      );
    } else if (d.doneToday > 0) {
      // NO-FRAME: all done today, a green check beside the words.
      big = V3Icons.of(
        V3IconKey.check,
        key: doneKey,
        size: V3Size.avatarMedium,
        color: V3Colors.good,
        excludeFromSemantics: true,
      );
    } else {
      big = null;
    }
    return V3HomeSmallWidget(
      key: cardKey,
      title: 'Routines',
      icon: V3IconKey.repeat,
      iconLeads: true,
      trailing: d.ownerPeople.isEmpty
          ? null
          : V3AvatarStack(
              key: ownerKey,
              people: d.ownerPeople,
              size: V3AvatarSize.s24,
              ringColor: V3Colors.paper,
            ),
      semanticLabel: d.semanticLabel,
      onTap: open,
      line: V3HomeSmallWidget.monoDigits(d.line, words, digits),
      big: big,
      label: d.label,
    );
  }
}
