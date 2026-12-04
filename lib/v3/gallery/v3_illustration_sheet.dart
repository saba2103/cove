import 'package:flutter/material.dart';

import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';

/// Debug gallery: every v3 illustration at its native size (M 140, L 200),
/// labelled with its name, like the Figma sheet 486:36277.
class V3IllustrationSheet extends StatelessWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_gallery_illustration_sheet');

  const V3IllustrationSheet({super.key});

  @override
  Widget build(BuildContext context) {
    return V3WidgetCard(
      key: sheetKey,
      child: Wrap(
        spacing: V3Space.gridGap,
        runSpacing: V3Space.md,
        children: [
          for (final name in V3Art.medium)
            _Labelled(name: name, size: V3Size.illustrationMedium),
          for (final name in V3Art.large)
            _Labelled(name: name, size: V3Size.illustrationLarge),
        ],
      ),
    );
  }
}

class _Labelled extends StatelessWidget {
  final String name;
  final double size;

  const _Labelled({required this.name, required this.size});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          V3Illustration(name, size: size),
          const SizedBox(height: V3Space.xs),
          Text(
            '$name · ${size.round()}',
            style: V3Text.small.copyWith(color: V3Colors.graphite),
          ),
        ],
      ),
    );
  }
}
