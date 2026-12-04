// V3.10b arrow audit (finding 5): the keys in build/reports/V3.10b_arrows.md
// that were checked, each must draw the frame's right arrow as a V3Icon.
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Expects [target] to draw [icon] at the right of its label, at [size] in
/// [color], and no text arrow ("→", "›", ">") in its label.
void expectTrailingArrow(
  WidgetTester tester,
  Finder target, {
  V3IconKey icon = V3IconKey.arrowRight,
  double size = V3Size.linkArrow,
  Color color = V3Colors.midText,
}) {
  expect(target, findsOneWidget);
  final icons = find.descendant(of: target, matching: find.byType(V3Icon));
  final match = icons.evaluate().map((e) => e.widget as V3Icon).where(
        (w) => w.icon == icon,
      );
  expect(match, hasLength(1), reason: 'no $icon in $target');
  final w = match.single;
  expect(w.size, size);
  expect(w.color, color);
  final iconRect = tester.getRect(find
      .descendant(of: target, matching: find.byWidget(w)));
  for (final t in find
      .descendant(of: target, matching: find.byType(Text))
      .evaluate()
      .map((e) => e.widget as Text)) {
    final data = t.data ?? t.textSpan?.toPlainText() ?? '';
    expect(data, isNot(matches(RegExp(r'[→›>]\s*$'))));
    final textRect = tester.getRect(find.byWidget(t));
    expect(iconRect.left, greaterThanOrEqualTo(textRect.right),
        reason: 'arrow sits right of "$data"');
  }
  // The arrow stays inside the tap target.
  final targetRect = tester.getRect(target);
  expect(targetRect.contains(iconRect.center), isTrue);
  expect(targetRect.height, greaterThanOrEqualTo(44));
}
