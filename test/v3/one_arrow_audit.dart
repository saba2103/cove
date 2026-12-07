// V3.13c guard: one back arrow, beside the title, never on its own row.
import 'package:cove/v3/savings/v3_saving_detail_widgets.dart'
    show V3SavingBackButton;
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Expects exactly one back arrow on screen, drawn by [V3PageHeader] beside
/// its title: the title starts 46 in from the arrow's left edge, its top line
/// is within 2 of the arrow's 40 button top, and both share one row.
void expectOneArrowBesideTitle(WidgetTester tester, {String? title}) {
  final backs = find.byType(V3BackButton);
  expect(backs, findsOneWidget, reason: 'exactly one back arrow');
  expect(find.byType(V3SavingBackButton), findsNothing,
      reason: 'no older back button drawn as well');
  final header = find.ancestor(of: backs, matching: find.byType(V3PageHeader));
  expect(header, findsOneWidget, reason: 'the arrow is in the title row');

  final icon = find.descendant(of: backs, matching: find.byType(V3Icon));
  final iconWidget = tester.widget<V3Icon>(icon);
  expect(iconWidget.icon, V3IconKey.chevronLeft);
  expect(iconWidget.size, V3Size.fabIcon);
  expect(iconWidget.color, V3Colors.ink);
  // The 40 button the 24 chevron is centred in.
  final c = tester.getCenter(icon);
  final button = Rect.fromCenter(
      center: c, width: V3Size.iconPlate, height: V3Size.iconPlate);

  final hit = tester.getSize(backs);
  expect(hit.width, greaterThanOrEqualTo(44));
  expect(hit.height, greaterThanOrEqualTo(44));

  final titleFinder = find.descendant(
    of: header,
    matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.header == true),
  );
  expect(titleFinder, findsOneWidget);
  final titleText =
      find.descendant(of: titleFinder.first, matching: find.byType(Text)).first;
  if (title != null) {
    expect(tester.widget<Text>(titleText).data, title);
  }
  final t = tester.getRect(titleText);
  expect(t.left - button.left, closeTo(V3PageHeader.titleInset, 1),
      reason: 'title 46 in from the arrow');
  expect((t.top - button.top).abs(), lessThanOrEqualTo(2.01),
      reason: 'title top line within 2 of the arrow');
  expect(c.dy, inInclusiveRange(t.top, t.bottom),
      reason: 'the arrow is not on a row of its own');
}

/// The back button is the first thing a screen reader reaches on the page,
/// and the title (a header) comes straight after it.
void expectBackFirstInHeader(WidgetTester tester, String title) {
  var root = tester.getSemantics(find.byType(V3PageHeader).first);
  while (root.parent != null) {
    root = root.parent!;
  }
  final nodes = <SemanticsNode>[];
  void walk(SemanticsNode n) {
    if (n.label.isNotEmpty) nodes.add(n);
    for (final c in n.debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder)) {
      walk(c);
    }
  }

  walk(root);
  final labels = [for (final n in nodes) n.label];
  final back = labels.indexOf('Back');
  final head = nodes.indexWhere((n) =>
      n.label == title && n.getSemanticsData().flagsCollection.isHeader);
  expect(back, 0, reason: 'Back first in $labels');
  expect(head, back + 1, reason: 'the title straight after Back in $labels');
}
