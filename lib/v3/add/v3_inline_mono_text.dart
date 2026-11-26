import 'package:flutter/widgets.dart';

import '../theme/v3_type.dart';

/// Regex matching numbers, currency figures (`₹842`, `−₹2.3K`), percentages,
/// and clock ratios (`4:30`, `1/2`) while leaving trailing prose punctuation
/// (`.` or `,`) outside the match so it stays in `Urbanist` (Rule 4).
final RegExp _kInlineMonoSpanPattern = RegExp(
  r'(?:\u2212)?\u20B9?\d[\d,]*(?:\.\d+)?(?:[KL%])?(?:[/:]\d+)?',
);

/// Renders [text] in [proseStyle] (`Urbanist`) while promoting every inline
/// digit, `₹`, and numeric token to [monoStyle] (`SpaceMonoCove` with tabular
/// figures), leaving surrounding words and trailing punctuation in `Urbanist`.
///
/// Uses `Text.rich` so `flutter_test`'s `find.text(...)` matches the plain
/// sentence directly without needing `findRichText: true`.
class V3InlineMonoText extends StatelessWidget {
  final String text;
  final TextStyle proseStyle;
  final TextStyle? monoStyle;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  const V3InlineMonoText({
    super.key,
    required this.text,
    required this.proseStyle,
    this.monoStyle,
    this.textAlign,
    this.maxLines,
    this.overflow,
  });

  static bool _containsNumericOrRupeeChar(String s) {
    for (var i = 0; i < s.length; i++) {
      final cu = s.codeUnitAt(i);
      if ((cu >= 0x30 && cu <= 0x39) || cu == 0x20B9) {
        return true;
      }
    }
    return false;
  }

  /// Builds inline [InlineSpan] children splitting [input] into [prose] and [mono].
  static List<InlineSpan> buildSpans({
    required String input,
    required TextStyle prose,
    required TextStyle mono,
  }) {
    if (!_containsNumericOrRupeeChar(input)) {
      return <InlineSpan>[TextSpan(text: input)];
    }
    final matches = _kInlineMonoSpanPattern.allMatches(input);
    if (matches.isEmpty) {
      return <InlineSpan>[TextSpan(text: input)];
    }

    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final m in matches) {
      if (m.start > cursor) {
        spans.add(TextSpan(text: input.substring(cursor, m.start)));
      }
      spans.add(
        TextSpan(
          text: input.substring(m.start, m.end),
          style: mono,
        ),
      );
      cursor = m.end;
    }
    if (cursor < input.length) {
      spans.add(TextSpan(text: input.substring(cursor)));
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final resolvedProse = proseStyle.resolveBold(context);
    final resolvedMono = (monoStyle ??
            proseStyle.copyWith(
              fontFamily: V3Text.monoFamily,
              fontFeatures: const [FontFeature.tabularFigures()],
            ))
        .resolveBold(context);

    return Text.rich(
      TextSpan(
        children: buildSpans(
          input: text,
          prose: resolvedProse,
          mono: resolvedMono,
        ),
      ),
      style: resolvedProse,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}
