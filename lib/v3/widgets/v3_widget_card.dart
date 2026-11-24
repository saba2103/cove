import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../theme/v3_tokens.dart';

/// Surface variants for [V3WidgetCard].
enum V3CardVariant {
  /// White floating card (`V3Colors.paper`, ink text).
  paper,

  /// Soft warm wash card (`V3Colors.mist`, ink text).
  mist,

  /// Burnt orange emphasis card (`V3Colors.burnt`, white text).
  burnt,

  /// Soft green celebration card (`V3Colors.goodTint`, ink text).
  goodTint,
}

/// Core v3 widget and module card (`14dp` squircle radius via [CoveShape]).
///
/// When [onTap] is provided, renders a squircle-clipped Material ripple,
/// enforces a `48×48dp` minimum tap target, and exposes `Semantics(button: true)`.
class V3WidgetCard extends StatelessWidget {
  final V3CardVariant variant;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final String? semanticLabel;

  const V3WidgetCard({
    super.key,
    this.variant = V3CardVariant.paper,
    required this.child,
    this.padding = const EdgeInsets.all(V3Space.cardPadding),
    this.onTap,
    this.semanticLabel,
  });

  Color get backgroundColor => switch (variant) {
        V3CardVariant.paper => V3Colors.paper,
        V3CardVariant.mist => V3Colors.mist,
        V3CardVariant.burnt => V3Colors.burnt,
        V3CardVariant.goodTint => V3Colors.goodTint,
      };

  Color get foregroundColor => switch (variant) {
        V3CardVariant.burnt => V3Colors.paper,
        V3CardVariant.paper ||
        V3CardVariant.mist ||
        V3CardVariant.goodTint =>
          V3Colors.ink,
      };

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.card,
      smoothing: V3Radius.smoothing,
    );

    final innerContent = DefaultTextStyle.merge(
      style: TextStyle(color: foregroundColor),
      child: IconTheme.merge(
        data: IconThemeData(color: foregroundColor),
        child: Padding(
          padding: padding,
          child: child,
        ),
      ),
    );

    if (onTap == null) {
      final card = Container(
        decoration: CoveShape.decoration(
          V3Radius.card,
          color: backgroundColor,
          smoothing: V3Radius.smoothing,
        ),
        child: innerContent,
      );
      if (semanticLabel == null) return card;
      return Semantics(
        container: true,
        label: semanticLabel,
        child: card,
      );
    }

    return Semantics(
      container: true,
      button: true,
      label: semanticLabel,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: V3Size.minTapTarget,
          minHeight: V3Size.minTapTarget,
        ),
        child: Material(
          color: backgroundColor,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            customBorder: shape,
            onTap: onTap,
            child: innerContent,
          ),
        ),
      ),
    );
  }
}
