import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../theme/v3_tokens.dart';
import 'v3_illustration.dart';

/// The picture on a celebration page (Budget held 486:15440, All bills paid
/// 486:16830, Loan-free 486:23646, Loan closed 486:21137, Fund full 486:26244,
/// Habit sticks 486:32958): the 200 artwork, centred, decorative.
///
/// Still: no entrance, so nothing to tone down for reduce motion. It takes at
/// most a quarter of the screen height and shrinks with the text scale, so
/// the heading stays on the first screen at 320 by 568 and the card comes up
/// as far as it can with large text; the page scrolls for the rest.
class V3CelebrationArt extends StatelessWidget {
  /// One of the large `V3Art` names.
  final String name;

  const V3CelebrationArt(this.name, {super.key});

  /// The art's side for this screen and text size.
  static double sizeFor(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    final fit = math.min(V3Size.illustrationLarge, height / 4) /
        math.max(1.0, scale);
    return math.max(_minSize, fit);
  }

  static const double _minSize = 64.0;

  @override
  Widget build(BuildContext context) =>
      Center(child: V3Illustration(name, size: sizeFor(context)));
}
