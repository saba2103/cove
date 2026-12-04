// V3.9a: the illustration bundle. Every file in assets/v3/illustrations/
// parses and renders at 140 and 200, the widget keeps its contract (release
// guard, semantics, sizing) and never re-parses an SVG on rebuild.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cove/v3/widgets/v3_illustration.dart';
import 'package:cove/v3/widgets/v3_illustration_names.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_graphics_compiler/vector_graphics_compiler.dart' as vgc;

const String _dir = 'assets/v3/illustrations';

/// The C2PA content credential each file carries; flutter_svg ignores it.
final RegExp _metadata = RegExp(r'<metadata>.*?</metadata>', dotAll: true);

class _CountingBundle extends CachingAssetBundle {
  final Map<String, int> loads = <String, int>{};

  @override
  Future<ByteData> load(String key) {
    loads[key] = (loads[key] ?? 0) + 1;
    return rootBundle.load(key);
  }
}

Future<void> _settleArt(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }
}

Widget _host(Widget child) => MaterialApp(
      home: Scaffold(
        backgroundColor: Colors.white,
        body: Center(child: RepaintBoundary(child: child)),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('V3Art names and the files in $_dir match one to one', () {
    final files = Directory(_dir)
        .listSync()
        .whereType<File>()
        .map((f) => f.uri.pathSegments.last)
        .where((n) => !n.startsWith('.'))
        .toSet();
    expect(files, hasLength(23));
    expect(files, <String>{for (final n in V3Art.all) '$n.svg'});
    expect(V3Art.all.toSet(), hasLength(V3Art.all.length));
  });

  group('every SVG parses with no unsupported element', () {
    for (final name in V3Art.all) {
      test(name, () {
        final xml = File('$_dir/$name.svg').readAsStringSync();
        final parsed = vgc.parseWithoutOptimizers(
          xml.replaceAll(_metadata, ''),
          key: name,
          warningsAsErrors: true,
        );
        final native = V3Art.large.contains(name) ? 200.0 : 140.0;
        expect(parsed.width, native);
        expect(parsed.height, native);
        expect(parsed.paths, isNotEmpty);
        // Every url(#id) fill points at a gradient the file defines.
        for (final ref in RegExp(r'url\(#([^)]+)\)').allMatches(xml)) {
          expect(xml, contains('id="${ref.group(1)}"'), reason: '$name: ${ref.group(0)}');
        }
      });
    }
  });

  group('every illustration renders at 140 and 200 in a release build', () {
    for (final name in V3Art.all) {
      for (final size in <double>[140, 200]) {
        testWidgets('$name at ${size.round()}', (tester) async {
          await tester.pumpWidget(
            _host(V3Illustration(name, size: size, isReleaseBuildOverride: true)),
          );
          await _settleArt(tester);

          expect(tester.takeException(), isNull);
          expect(find.byType(V3IllustrationPlaceholder), findsNothing);
          expect(find.byType(SvgPicture), findsOneWidget);
          expect(tester.getSize(find.byType(V3Illustration)), Size(size, size));

          final image = (await tester.runAsync(
            () => captureImage(find.byType(RepaintBoundary).last.evaluate().single),
          ))!;
          final data = (await tester.runAsync(
            () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
          ))!;
          final px = data.buffer.asUint8List();
          var inked = 0;
          var burnt = 0;
          for (var i = 0; i < px.length; i += 4) {
            final r = px[i], g = px[i + 1], b = px[i + 2], a = px[i + 3];
            if (a > 0 && (r < 200 || g < 200 || b < 200)) inked++;
            if (r > 150 && g < 110 && b < 60) burnt++;
          }
          final total = px.length / 4;
          expect(inked / total, greaterThan(0.03), reason: '$name looks blank');
          expect(burnt, greaterThan(0), reason: '$name lost its burnt accent');
          image.dispose();
        });
      }
    }
  });

  group('V3Illustration contract', () {
    testWidgets('release guard fires only for a name with no file', (tester) async {
      await tester.pumpWidget(
        _host(const V3Illustration(V3Art.savings, isReleaseBuildOverride: true)),
      );
      await _settleArt(tester);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        _host(const V3Illustration('day-one-money', isReleaseBuildOverride: true)),
      );
      await _settleArt(tester);
      expect(tester.takeException(), isA<FlutterError>());
    });

    testWidgets('decorative by default; a label makes it an image', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_host(const V3Illustration(V3Art.home)));
      await _settleArt(tester);
      expect(find.bySemanticsLabel(RegExp('.')), findsNothing);
      expect(find.text('home'), findsNothing);

      await tester.pumpWidget(_host(const V3Illustration(
        V3Art.home,
        excludeFromSemantics: false,
        semanticLabel: 'Home',
      )));
      await _settleArt(tester);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Home')),
        matchesSemantics(isImage: true, label: 'Home'),
      );
      handle.dispose();
    });

    testWidgets('size, width and height set the box', (tester) async {
      await tester.pumpWidget(_host(const V3Illustration(V3Art.money)));
      await _settleArt(tester);
      expect(tester.getSize(find.byType(V3Illustration)), const Size(140, 140));

      await tester.pumpWidget(_host(const V3Illustration(V3Art.welcome, size: 200)));
      await _settleArt(tester);
      expect(tester.getSize(find.byType(V3Illustration)), const Size(200, 200));

      await tester.pumpWidget(
        _host(const V3Illustration(V3Art.welcome, width: 120, height: 90)),
      );
      await _settleArt(tester);
      expect(tester.getSize(find.byType(V3Illustration)), const Size(120, 90));
    });

    testWidgets('rebuilds and a second copy never re-read or re-parse the SVG', (tester) async {
      svg.cache.clear();
      final bundle = _CountingBundle();
      late StateSetter rebuild;
      var copies = 1;
      await tester.pumpWidget(_host(StatefulBuilder(builder: (context, setState) {
        rebuild = setState;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < copies; i++)
              V3Illustration(
                V3Art.savings,
                size: 64,
                bundle: bundle,
                knownAssetsOverride: const <String>{'$_dir/savings.svg'},
              ),
          ],
        );
      })));
      await _settleArt(tester);
      expect(bundle.loads['$_dir/savings.svg'], 1);

      for (var i = 0; i < 5; i++) {
        rebuild(() {});
        await _settleArt(tester);
      }
      rebuild(() => copies = 2);
      await _settleArt(tester);

      expect(find.byType(SvgPicture), findsNWidgets(2));
      expect(bundle.loads['$_dir/savings.svg'], 1);
    });
  });
}
