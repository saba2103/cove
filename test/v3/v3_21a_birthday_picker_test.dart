// V3.21a: the shared date picker's day-and-month mode (the birthday). No year
// in any text or spoken label, the month wraps, the twelve months open from
// the month name (PROPOSED 5, NO-FRAME), 29 Feb. Other callers keep the year.
import 'package:cove/v3/income/v3_income_pickers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show DebugSemanticsDumpOrder, SemanticsNode;
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart';

final _year = RegExp(r'\d{4}');

Future<List<DateTime?>> _pump(
  WidgetTester tester, {
  required DateTime initial,
  bool dayAndMonth = true,
  Size size = const Size(393, 852),
  double textScale = 1.0,
}) async {
  final done = <DateTime?>[];
  await loadV3GoldenAssets(tester);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(
        size: size,
        textScaler: TextScaler.linear(textScale),
        disableAnimations: true,
      ),
      child: MaterialApp(
        theme: buildV3GoldenTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: V3IncomeDatePickerSheet(
              title: 'Birthday',
              initialDate: initial,
              today: DateTime(2026, 12, 13),
              dayAndMonth: dayAndMonth,
              onDone: done.add,
              onCancel: () {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return done;
}

List<String> _allText(WidgetTester tester) => [
      for (final w in tester.widgetList<RichText>(find.byType(RichText)))
        w.text.toPlainText(),
    ];

List<String> _allLabels(WidgetTester tester) {
  final out = <String>[];
  void visit(SemanticsNode n) {
    out
      ..add(n.label)
      ..add(n.hint)
      ..add(n.value);
    for (final c in n.debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder)) {
      visit(c);
    }
  }

  visit(tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!);
  return out;
}

void _expectNoYear(WidgetTester tester) {
  expect(_allText(tester).where(_year.hasMatch), isEmpty);
  expect(_allLabels(tester).where(_year.hasMatch), isEmpty);
}

String _header(WidgetTester tester) => _allText(tester).firstWhere(
      (t) => const [
        'January', 'February', 'March', 'April', 'May', 'June', 'July',
        'August', 'September', 'October', 'November', 'December',
      ].any(t.startsWith),
    );

/// A widget test with the screen reader's tree on throughout.
void _test(String name, Future<void> Function(WidgetTester) body) {
  testWidgets(name, (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      await body(tester);
    } finally {
      semantics.dispose();
    }
  });
}

void main() {
  _test('no four-digit year in any text or spoken label, also in '
      'the twelve months', (tester) async {
    await _pump(tester, initial: DateTime(2000, 3, 14));
    expect(_header(tester), 'March');
    _expectNoYear(tester);
    // No weekdays either: the year is not the person's.
    expect(find.text('M'), findsNothing);
    await tester.tap(find.byKey(V3IncomeDatePickerSheet.monthHeaderKey));
    await tester.pumpAndSettle();
    _expectNoYear(tester);
  });

  _test('the month wraps December to January and back', (tester) async {
    await _pump(tester, initial: DateTime(2000, 12, 25));
    expect(_header(tester), 'December');
    await tester.tap(find.byKey(V3IncomeDatePickerSheet.nextMonthKey));
    await tester.pumpAndSettle();
    expect(_header(tester), 'January');
    await tester.tap(find.byKey(V3IncomeDatePickerSheet.prevMonthKey));
    await tester.pumpAndSettle();
    expect(_header(tester), 'December');
    await tester.tap(find.byKey(V3IncomeDatePickerSheet.nextMonthKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(V3IncomeDatePickerSheet.prevMonthKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(V3IncomeDatePickerSheet.prevMonthKey));
    await tester.pumpAndSettle();
    expect(_header(tester), 'November');
    _expectNoYear(tester);
  });

  _test('29 February is there and picked in the fixed leap year',
      (tester) async {
    final done = await _pump(tester, initial: DateTime(2026, 2, 10));
    final feb29 = DateTime(V3IncomeDatePickerSheet.dayAndMonthYear, 2, 29);
    await tester.tap(find.byKey(V3IncomeDatePickerSheet.dayCellKey(feb29)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(V3IncomeDatePickerSheet.doneButtonKey));
    expect(done, [DateTime.utc(2000, 2, 29)]);
  });

  _test('the month name opens the twelve months; one picks it',
      (tester) async {
    final done = await _pump(tester, initial: DateTime(2000, 3, 14));
    await tester.tap(find.byKey(V3IncomeDatePickerSheet.monthHeaderKey));
    await tester.pumpAndSettle();
    expect(find.byKey(V3IncomeDatePickerSheet.monthChoiceKey(1)), findsOneWidget);
    expect(find.byKey(V3IncomeDatePickerSheet.monthChoiceKey(12)), findsOneWidget);
    expect(find.byKey(V3IncomeDatePickerSheet.prevMonthKey), findsNothing);
    await tester.tap(find.byKey(V3IncomeDatePickerSheet.monthChoiceKey(6)));
    await tester.pumpAndSettle();
    expect(_header(tester), 'June');
    await tester.tap(
      find.byKey(V3IncomeDatePickerSheet.dayCellKey(DateTime(2000, 6, 30))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(V3IncomeDatePickerSheet.doneButtonKey));
    expect(done, [DateTime.utc(2000, 6, 30)]);
  });

  _test('screen reader: days, the month name and the months',
      (tester) async {
    await _pump(tester, initial: DateTime(2000, 3, 14));
    final day = find.byKey(
      V3IncomeDatePickerSheet.dayCellKey(DateTime(2000, 3, 14)),
    );
    expect(
      tester.getSemantics(day),
      isSemantics(label: '14 March', isButton: true, isSelected: true),
    );
    final header = find.byKey(V3IncomeDatePickerSheet.monthHeaderKey);
    expect(
      tester.getSemantics(header),
      isSemantics(label: 'March', hint: 'Choose a month', isButton: true),
    );
    await tester.tap(header);
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(
        find.byKey(V3IncomeDatePickerSheet.monthChoiceKey(3)),
      ),
      isSemantics(label: 'March', isButton: true, isSelected: true),
    );
  });

  for (final size in const [Size(393, 852), Size(320, 568)]) {
    _test('200% text at ${size.width.toInt()} wide: days and months fit',
        (tester) async {
      await _pump(
        tester,
        initial: DateTime(2000, 9, 30),
        size: size,
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(V3IncomeDatePickerSheet.monthHeaderKey));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      _expectNoYear(tester);
    });
  }

  _test('every other caller keeps its year and weekdays', (tester) async {
    await _pump(tester, initial: DateTime(2026, 3, 14), dayAndMonth: false);
    expect(_header(tester), 'March 2026');
    // The walkers see what the no-year checks rely on.
    expect(_allText(tester).where(_year.hasMatch), isNotEmpty);
    expect(_allLabels(tester), contains('Sat 14 Mar'));
    expect(find.byKey(V3IncomeDatePickerSheet.monthHeaderKey), findsNothing);
    expect(
      tester.getSemantics(
        find.byKey(V3IncomeDatePickerSheet.dayCellKey(DateTime(2026, 3, 14))),
      ),
      isSemantics(label: 'Sat 14 Mar', isSelected: true),
    );
    await tester.tap(find.byKey(V3IncomeDatePickerSheet.nextMonthKey));
    await tester.pumpAndSettle();
    expect(_header(tester), 'April 2026');
    for (var i = 0; i < 9; i++) {
      await tester.tap(find.byKey(V3IncomeDatePickerSheet.nextMonthKey));
      await tester.pumpAndSettle();
    }
    expect(_header(tester), 'January 2027');
  });
}
