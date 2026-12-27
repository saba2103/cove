// V3.21w (findings 11 and 19): the digits in a mono-digit section label take
// the label's own weight, and the Bills widget's tick strokes as wide as its
// ring.
import 'package:cove/v3/commitments/v3_commitments.dart';
import 'package:cove/v3/home/v3_home_data.dart';
import 'package:cove/v3/home/widgets/bills_widget.dart';
import 'package:cove/v3/more/profile/v3_activity_page.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/theme/v3_type.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
import 'package:cove/v3/widgets/v3_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _car = V3CommitmentFixtures.today().subscriptions.firstWhere(
  (s) => s.name == 'Car insurance',
);

V3BillsWidgetData _bills(V3BillsState state) => V3BillsWidgetData(
  state: state,
  leftAmount: 3600,
  totalMonthAmount: 146000,
  monthName: 'October',
  nextCommitment: _car,
  dueDate: DateTime(2026, 10, 22),
);

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: 171, child: child),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

/// Each run of text under [V3Section] with the style it is drawn in.
List<(String, TextStyle)> _runs(WidgetTester tester) {
  final rich = tester.widget<RichText>(
    find.descendant(
      of: find.byType(V3Section),
      matching: find.byType(RichText),
    ),
  );
  final out = <(String, TextStyle)>[];
  void walk(InlineSpan span, TextStyle inherited) {
    if (span is! TextSpan) return;
    final style = inherited.merge(span.style);
    if (span.text != null) out.add((span.text!, style));
    for (final c in span.children ?? const <InlineSpan>[]) {
      walk(c, style);
    }
  }

  walk(rich.text, const TextStyle());
  return out;
}

TextStyle _styleOf(List<(String, TextStyle)> runs, String text) =>
    runs.firstWhere((r) => r.$1 == text).$2;

void main() {
  group('V3.21w: a section label\'s digits weigh what its letters weigh', () {
    final now = DateTime(2026, 12, 28, 10);

    testWidgets('"Sat, 28 Dec": the mono digits take the label\'s w700', (
      tester,
    ) async {
      final label = v3ActivityDay(DateTime(2026, 12, 26), now);
      expect(label, 'Sat, 26 Dec');
      await _pump(tester, V3Section(label: label, monoDigits: true));
      final runs = _runs(tester);
      expect(runs.map((r) => r.$1).join(), 'Sat, 26 Dec');
      final digits = _styleOf(runs, '26');
      final sat = _styleOf(runs, 'Sat, ');
      final dec = _styleOf(runs, ' Dec');
      expect(sat.fontWeight, FontWeight.w700);
      expect(dec.fontWeight, sat.fontWeight);
      expect(digits.fontFamily, 'SpaceMonoCove');
      expect(digits.fontWeight, sat.fontWeight);
      expect(digits.fontSize, V3Text.monoAmount.fontSize);
      expect(digits.color, sat.color);
    });

    testWidgets('an uppercase label\'s digits follow its weight too', (
      tester,
    ) async {
      await _pump(
        tester,
        const V3Section(label: 'You · 2', monoDigits: true, uppercase: true),
      );
      final runs = _runs(tester);
      expect(
        _styleOf(runs, '2').fontWeight,
        _styleOf(runs, 'YOU · ').fontWeight,
      );
    });

    testWidgets('"Today", "Yesterday" and plain labels do not change', (
      tester,
    ) async {
      for (final label in [
        v3ActivityDay(now, now),
        v3ActivityDay(now.subtract(const Duration(days: 1)), now),
      ]) {
        await _pump(tester, V3Section(label: label, monoDigits: true));
        final runs = _runs(tester);
        expect(runs.length, 1, reason: label);
        expect(runs.single.$1, label);
        expect(runs.single.$2.fontFamily, V3Text.cardTitle.fontFamily);
        expect(runs.single.$2.fontWeight, FontWeight.w700);
      }
      await _pump(tester, const V3Section(label: 'Sat, 28 Dec'));
      final text = tester.widget<Text>(
        find.descendant(
          of: find.byType(V3Section),
          matching: find.byType(Text),
        ),
      );
      expect(text.data, 'Sat, 28 Dec');
      expect(text.style!.fontFamily, V3Text.cardTitle.fontFamily);
      expect(text.style!.fontWeight, FontWeight.w700);
    });

    testWidgets('semantics: still one header reading the whole label', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        const V3Section(label: 'Sat, 28 Dec', monoDigits: true),
      );
      expect(
        tester.getSemantics(find.text('Sat, 28 Dec', findRichText: true)),
        matchesSemantics(label: 'Sat, 28 Dec', isHeader: true),
      );
      handle.dispose();
    });
  });

  group('V3.21w: the Bills tick strokes as wide as its ring', () {
    Finder tickPaint(Finder within) => find.descendant(
      of: within,
      matching: find.descendant(
        of: find.byType(V3Icon),
        matching: find.byType(CustomPaint),
      ),
    );

    testWidgets('To pay: ring and tick are both V3Size.iconStroke', (
      tester,
    ) async {
      await _pump(
        tester,
        V3BillsWidget(
          data: _bills(V3BillsState.toPay),
          onTap: () {},
          onMarkPaid: () {},
        ),
      );
      final button = find.byKey(V3BillsWidget.markPaidButtonKey);
      final ring = tester.widget<Container>(
        find.descendant(
          of: button,
          matching: find.byWidgetPredicate(
            (w) => w is Container && w.decoration is ShapeDecoration,
          ),
        ),
      );
      final border =
          (ring.decoration! as ShapeDecoration).shape as CircleBorder;
      expect(border.side.width, V3Size.iconStroke);
      expect(border.side.color, V3BillsWidget.onBurntRing);

      final icon = tester.widget<V3Icon>(
        find.descendant(of: button, matching: find.byType(V3Icon)),
      );
      expect(icon.icon, V3IconKey.tick);
      expect(icon.size, V3Size.linkArrow);
      expect(icon.color, V3BillsWidget.onBurntCheck);
      expect(
        tickPaint(button),
        paints..path(
          strokeWidth: border.side.width,
          color: V3BillsWidget.onBurntCheck,
        ),
      );
    });

    testWidgets('Paid: the green circle\'s tick is the same stroke', (
      tester,
    ) async {
      await _pump(
        tester,
        V3BillsWidget(data: _bills(V3BillsState.paid), onTap: () {}),
      );
      final card = find.byKey(V3BillsWidget.cardKey);
      expect(
        tickPaint(card),
        paints..path(strokeWidth: V3Size.iconStroke, color: V3Colors.paper),
      );
    });

    testWidgets('every other tick keeps its scaled stroke', (tester) async {
      for (final size in const [V3Size.linkArrow, 24.0]) {
        await _pump(
          tester,
          V3Icons.of(V3IconKey.tick, size: size, excludeFromSemantics: true),
        );
        expect(
          find.byType(CustomPaint).last,
          paints..path(strokeWidth: V3Size.iconStroke * size / 24.0),
        );
      }
    });
  });
}
