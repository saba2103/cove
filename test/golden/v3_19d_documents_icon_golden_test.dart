// V3.19d (change 65, entry 40): icon1/document and icon1/mood drawn from
// their exported SVGs, at 24, 40 and 64, next to the To-do clipboard whose
// plane the papers lie in; and where the Documents icon shows.
import 'dart:io';

import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

Future<void> _pump(WidgetTester tester, Widget child) async {
  await loadV3GoldenAssets(tester);
  tester.view
    ..physicalSize = const Size(393 * 2, 200 * 2)
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.runAsync(V3PrimaryIcons.precacheAll);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildV3GoldenTheme(),
      home: Scaffold(backgroundColor: V3Colors.paper, body: Center(child: child)),
    ),
  );
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle();
  }
}

void main() {
  const sizes = [24.0, 40.0, 64.0];

  for (final size in sizes) {
    testWidgets('icon1/document draws at $size', (tester) async {
      await _pump(tester, V3PrimaryIcon(icon: V3PrimaryIconKey.document, size: size));
      expect(tester.getSize(find.byType(SvgPicture)), Size(size, size));
      expect(find.bySemanticsLabel('Documents'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('icon1/document beside the To-do clipboard and Mood (golden)', (tester) async {
    await _pump(
      tester,
      Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          const V3PrimaryIcon(icon: V3PrimaryIconKey.todo, size: 64),
          const SizedBox(width: 16),
          const V3PrimaryIcon(icon: V3PrimaryIconKey.mood, size: 64),
          const SizedBox(width: 16),
          for (final s in sizes.reversed) ...[
            V3PrimaryIcon(icon: V3PrimaryIconKey.document, size: s),
            const SizedBox(width: 16),
          ],
        ],
      ),
    );
    await expectLater(find.byType(Scaffold), matchesGoldenFile('goldens/v3_19d_documents_icon.png'));
  });

  test('where the Documents icon shows (V3.19d report)', () {
    String src(String f) => File(f).readAsStringSync();
    // Add a document and its Pages step: the header's paper is icon1/document.
    expect(src('lib/v3/documents/v3_add_paper_sheet.dart'), contains('V3PrimaryIconKey.document'));
    // Documents day one: the illustration is the same drawing at 140.
    expect(src('lib/v3/documents/v3_documents_page.dart'), contains('V3Art.documents'));
    final art = src('assets/v3/illustrations/documents.svg');
    final icon = src('assets/v3/icons_primary/document.svg');
    final body = RegExp(r'<g transform="translate\(-2\.9 -2\.4\) scale\(1\.12\)">[\s\S]*?</g>\n</g>');
    expect(body.firstMatch(art)!.group(0), body.firstMatch(icon)!.group(0));
    // More keeps its line icon on a mist plate, as Figma More 692:42772
    // shows (the prototype draws icon1 there; flagged for Saba).
    expect(src('lib/v3/more/v3_more_page.dart'), contains('V3MoreDoor.documents => V3IconKey.folder'));
    // The Home widget's header keeps the line doc icon; it has no art.
    expect(src('lib/v3/home/widgets/documents_widget.dart'), isNot(contains('V3PrimaryIcon')));
  });
}
