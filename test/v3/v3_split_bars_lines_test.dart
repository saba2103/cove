import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cove/v3/charts/v3_split_bars.dart';
import 'package:cove/v3/money/money_maths.dart';
import 'package:cove/v3/more/profile/v3_categories_page.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

// V3.13a (change 12): the stepped graph's lines are 2 px wide with a 3 px
// gap (5 px start to start), the rule stays 1 px, the last block's lines stop
// 2 px inside its rule's end, and no block runs into the next. Labels and
// captions are blank here so the probe sees only lines and rules.

const _colors = <Color>[
  Color(0xFFFF0000),
  Color(0xFF00FF00),
  Color(0xFF0000FF),
  Color(0xFFFF00FF),
  Color(0xFF00FFFF),
];

final _boundary = GlobalKey();

class _Probe {
  final ByteData bytes;
  final int width;
  final int height;
  final double dpr;
  const _Probe(this.bytes, this.width, this.height, this.dpr);

  int alpha(int x, int y) => bytes.getUint8((y * width + x) * 4 + 3);
  int colorIndex(int x, int y) {
    final i = (y * width + x) * 4;
    if (bytes.getUint8(i + 3) < 250) return -1;
    final rgb = [bytes.getUint8(i), bytes.getUint8(i + 1), bytes.getUint8(i + 2)];
    for (var c = 0; c < _colors.length; c++) {
      final col = _colors[c];
      final want = [
        (col.r * 255).round(),
        (col.g * 255).round(),
        (col.b * 255).round(),
      ];
      if (rgb[0] == want[0] && rgb[1] == want[1] && rgb[2] == want[2]) {
        return c;
      }
    }
    return -2; // antialiased or blended: never expected
  }

  /// Opaque runs along physical row [y]: (start, length, colour).
  List<(int, int, int)> runs(int y) {
    final out = <(int, int, int)>[];
    var x = 0;
    while (x < width) {
      if (alpha(x, y) == 0) {
        x++;
        continue;
      }
      final c = colorIndex(x, y);
      final start = x;
      while (x < width && alpha(x, y) != 0 && colorIndex(x, y) == c) {
        x++;
      }
      out.add((start, x - start, c));
    }
    return out;
  }
}

Future<_Probe> _render(
  WidgetTester tester,
  List<num> amounts, {
  double width = 353,
  double dpr = 1,
}) async {
  tester.view
    ..physicalSize = Size(width, 400) * dpr
    ..devicePixelRatio = dpr;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(
        size: Size(width, 400),
        devicePixelRatio: dpr,
        disableAnimations: true,
      ),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: RepaintBoundary(
              key: _boundary,
              child: V3SplitBars(
                items: [
                  for (var i = 0; i < amounts.length; i++)
                    V3SplitBarItem(
                      label: '',
                      captionOverride: '',
                      amount: amounts[i],
                      barColor: _colors[i],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final ro =
      _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = (await tester.runAsync(() => ro.toImage(pixelRatio: dpr)))!;
  final bytes = (await tester.runAsync<ByteData?>(
    () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
  ))!;
  final probe = _Probe(bytes, image.width, image.height, dpr);
  image.dispose();
  return probe;
}

/// The bottom row, where every full-height line ends.
int _baseline(_Probe p) => p.height - 1;

void _expectCleanRow(_Probe p, String why) {
  final d = p.dpr.round();
  final runs = p.runs(_baseline(p));
  for (final r in runs) {
    expect(r.$3, greaterThanOrEqualTo(0), reason: '$why: blended pixel at ${r.$1}');
    expect(r.$2, 2 * d, reason: '$why: line at ${r.$1} is ${r.$2} px wide');
  }
  for (var k = 1; k < runs.length; k++) {
    final gap = runs[k].$1 - (runs[k - 1].$1 + runs[k - 1].$2);
    expect(gap, greaterThanOrEqualTo(3 * d),
        reason: '$why: lines at ${runs[k - 1].$1} and ${runs[k].$1} are $gap px apart');
    if (runs[k].$3 == runs[k - 1].$3) {
      expect(runs[k].$1 - runs[k - 1].$1, 5 * d,
          reason: '$why: pitch inside one block');
    }
  }
  // The last block's lines stop 2 px inside the rule's end.
  if (runs.isNotEmpty) {
    final end = runs.last.$1 + runs.last.$2;
    expect(end, lessThanOrEqualTo(p.width - 2 * d), reason: '$why: poke past edge');
  }
}

void main() {
  test('tokens: 2 px lines with a 3 px gap, 5 px start to start', () {
    expect(V3Size.splitBarsLine, 2.0);
    expect(V3Size.splitBarsLineGap, 3.0);
    expect(V3Size.splitBarsLine + V3Size.splitBarsLineGap, 5.0);
    expect(V3Size.hairline, 1.0);
  });

  for (final dpr in const [1.0, 3.0]) {
    testWidgets('pixel probe at ${dpr.toInt()}x: two 2 px lines, a 3 px gap, 5 px pitch',
        (tester) async {
      final p = await _render(tester, const [1, 1], width: 200, dpr: dpr);
      final d = dpr.round();
      final runs = p.runs(_baseline(p));
      expect(runs[0], (0, 2 * d, 0));
      expect(runs[1], (5 * d, 2 * d, 0));
      expect(runs[1].$1 - (runs[0].$1 + runs[0].$2), 3 * d);
      _expectCleanRow(p, '${dpr}x');
      // First block: lines stop 8 px before the second block at x = 100.
      final first = runs.where((r) => r.$3 == 0).last;
      expect(first.$1 + first.$2, lessThanOrEqualTo((100 - 8) * d));
      expect(runs.where((r) => r.$3 == 1).first.$1, 100 * d);
    });

    testWidgets('the rule stays 1 px at ${dpr.toInt()}x', (tester) async {
      final p = await _render(tester, const [1, 1], width: 200, dpr: dpr);
      final d = dpr.round();
      // The right edge column carries only rules (lines stop 2 px inside).
      final x = p.width - 1;
      final rows = <int>[];
      for (var y = 0; y < p.height; y++) {
        if (p.alpha(x, y) != 0) rows.add(y);
      }
      // Two rules, each d physical rows tall (1 logical px).
      final groups = <List<int>>[];
      for (final y in rows) {
        if (groups.isEmpty || groups.last.last != y - 1) {
          groups.add([y]);
        } else {
          groups.last.add(y);
        }
      }
      expect(groups.length, 2);
      for (final g in groups) {
        expect(g.length, d);
      }
      // No line pixel in the last two logical columns at the baseline.
      for (var c = p.width - 2 * d; c < p.width; c++) {
        expect(p.alpha(c, _baseline(p)), 0);
      }
    });
  }

  testWidgets('no overlap between neighbouring blocks across 10 sample splits',
      (tester) async {
    const samples = <List<num>>[
      [207363, 19000, 38420, 139310, 145907], // Figma 692:13578
      [1, 1, 1, 1, 1],
      [1000, 1, 1000, 1000, 1000], // a very small block
      [100, 10, 100, 100], // a block of one line
      [500, 10, 500], // a sliver under one line wide
      [1, 999],
      [999, 1],
      [33, 33, 34],
      [12, 7, 61, 9, 11],
      [250000, 20000, 0, 50000, 30000], // an empty block
    ];
    for (final width in const [353.0, 288.0]) {
      for (final s in samples) {
        final p = await _render(tester, s, width: width);
        _expectCleanRow(p, '$s at $width');
      }
    }
  });

  testWidgets('the single Saved line is 2 px', (tester) async {
    // Figma 692:13610: Saved is 12 wide, one 2 px line at its start.
    final p = await _render(
      tester,
      const [207363, 19000, 38420, 139310, 145907],
    );
    final saved = p.runs(_baseline(p)).where((r) => r.$3 == 1).toList();
    expect(saved.length, 1);
    expect(saved.single.$2, 2);
  });

  testWidgets('a block of one line keeps exactly one line', (tester) async {
    final p = await _render(tester, const [100, 10, 100], width: 210);
    final one = p.runs(_baseline(p)).where((r) => r.$3 == 1).toList();
    expect(one.length, 1);
    expect(one.single.$2, 2);
  });

  test('Spends is the display label; the enum name and order are unchanged', () {
    expect(MoneyOverviewSliceKind.others.label, 'Spends');
    expect(MoneyOverviewSliceKind.others.name, 'others');
    expect(
      MoneyOverviewSliceKind.values.map((k) => k.label).toList(),
      ['Left', 'Saved', 'Spends', 'Loans', 'Bills'],
    );
    expect(
      const MoneyOverviewSlice(kind: MoneyOverviewSliceKind.others, amount: 38420)
          .toSplitBarItem()
          .label,
      'Spends',
    );
  });

  test('the category "Others" a user can pick is unchanged', () {
    expect(V3CategoriesCopy.others, 'Others');
  });

  test('grep: no screen string says "Others" or "Other" for the split', () {
    final files = <String>[
      'lib/v3/charts/v3_split_bars.dart',
      'lib/v3/money/money_maths.dart',
      'lib/v3/money/v3_money_page.dart',
      'lib/v3/income/v3_income_page.dart',
      'lib/v3/gallery/v3_gallery_screen.dart',
    ];
    final banned = RegExp(r"""['"](Others?|OTHERS?)(\b[^'"]*)?['"]|'Other \$""");
    for (final f in files) {
      final lines = File(f).readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i].trimLeft();
        if (line.startsWith('//')) continue;
        expect(banned.hasMatch(line), isFalse, reason: '$f:${i + 1}: $line');
      }
    }
  });
}
