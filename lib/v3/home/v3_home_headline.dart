import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'home_headline.dart';

/// Renders a two-line [HomeHeadline] (`486:11536`, `486:11472`) using
/// [V3Text.headline] (`Urbanist` `26dp` SemiBold, `1.18` line height):
/// - Line 1 in [V3Colors.ink] (`#111111`).
/// - Line 2 in [V3Colors.ghostLarge] (`#767672`, `3.72:1 >= 3.0:1` WCAG AA
///   large-text substitute for Figma's failing `mid`/`ghost` on `bg`).
/// - Inline times and digits (`7:30`, `14`) rendered in [V3Text.monoFamily]
///   (`SpaceMonoCove` tabular figures) while surrounding words and trailing
///   punctuation (`.` / `,` / `?`) stay in `Urbanist` (Rule 4).
class V3HomeHeadline extends StatelessWidget {
  static final RegExp _kInlineNumberOrTimePattern = RegExp(
    r'₹?\d+(?::\d+)?',
  );

  final HomeHeadline headline;
  final Color line1Color;
  final Color line2Color;
  final OrdinalSortKey? semanticsSortKey;

  const V3HomeHeadline({
    super.key,
    required this.headline,
    this.line1Color = V3Colors.ink,
    this.line2Color = V3Colors.ghostLarge,
    this.semanticsSortKey,
  });

  /// Splits [text] into `Urbanist` word spans and `SpaceMonoCove` inline
  /// number/time spans (`7:30`), keeping trailing punctuation in `Urbanist`.
  static List<TextSpan> buildLineSpans(String text, TextStyle baseStyle) {
    final monoStyle = baseStyle.copyWith(
      fontFamily: V3Text.monoFamily,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
      letterSpacing: V3Text.monoCard.letterSpacing,
    );

    final spans = <TextSpan>[];
    var cursor = 0;
    for (final match in _kInlineNumberOrTimePattern.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(
          TextSpan(
            text: text.substring(cursor, match.start),
            style: baseStyle,
          ),
        );
      }
      spans.add(
        TextSpan(
          text: match.group(0),
          style: monoStyle,
        ),
      );
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(
        TextSpan(
          text: text.substring(cursor),
          style: baseStyle,
        ),
      );
    }
    if (spans.isEmpty) {
      spans.add(TextSpan(text: text, style: baseStyle));
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final style1 = V3Text.headline
        .copyWith(color: line1Color)
        .resolveBold(context);
    final style2 = V3Text.headline
        .copyWith(color: line2Color)
        .resolveBold(context);

    return Semantics(
      sortKey: semanticsSortKey,
      header: true,
      label: '${headline.line1} ${headline.line2}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text.rich(
            TextSpan(children: buildLineSpans(headline.line1, style1)),
          ),
          Text.rich(
            TextSpan(children: buildLineSpans(headline.line2, style2)),
          ),
        ],
      ),
    );
  }
}
