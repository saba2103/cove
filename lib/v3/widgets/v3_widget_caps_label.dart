import 'package:flutter/material.dart';

import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'v3_icons.dart';

/// A Home widget's title (change 70, "Widget titles in Figma"): a 14 icon,
/// 6 gap, then the title in caps ([V3Text.widgetCaps], graphite), the label
/// Money left, Spent, Bills and To-do already use.
///
/// The words wrap under large text rather than cover the icon or the value.
/// It draws only; the widget's own semantic label names it ("Next plan").
class V3WidgetCapsLabel extends StatelessWidget {
  final String title;

  /// Drawn before the title; null for the small widgets whose icon sits top
  /// right (Mood, Documents, Free together: 692:12910, 692:12911, 692:12913).
  final V3IconKey? icon;

  const V3WidgetCapsLabel({super.key, required this.title, this.icon});

  @override
  Widget build(BuildContext context) {
    final text = Text(
      title.toUpperCase(),
      style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
    );
    if (icon == null) return text;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        V3Icons.of(
          icon!,
          size: V3Size.linkArrow,
          color: V3Colors.ink,
          excludeFromSemantics: true,
        ),
        const SizedBox(width: V3Space.navPadding),
        Flexible(child: text),
      ],
    );
  }
}
