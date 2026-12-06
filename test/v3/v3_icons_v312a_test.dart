import 'dart:io';

import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:cove/v3/widgets/v3_icons.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

/// V3.12a: warning, check and arrow from the 5 Dec pack.
void main() {
  const pack = 'docs/cove-v2-handoff/02-design/assets/icons-secondary-svg';
  const changeLog = 'docs/cove-v2-handoff/06-changes-after-handoff';

  String path(String svg) =>
      RegExp(r'<path d="([^"]+)"').allMatches(svg).map((m) => m.group(1)).join('|');

  test('the files carry the pack drawings', () {
    final warning = File('assets/v3/icons/warning.svg').readAsStringSync();
    expect(warning, contains('viewBox="0 0 24 24"'));
    expect(warning, contains('<circle cx="12" cy="12" r="8.5"'));
    expect(warning, contains('stroke-width="1.5"'));
    expect(
      path(warning),
      path(File('$changeLog/01-spent-over-budget/warning.svg').readAsStringSync()),
    );
    for (final name in ['check', 'arrow']) {
      expect(
        path(File('assets/v3/icons/$name.svg').readAsStringSync()),
        path(File('$pack/$name.svg').readAsStringSync()),
        reason: '$name.svg matches the pack',
      );
    }
  });

  for (final icon in [V3IconKey.warning, V3IconKey.check, V3IconKey.arrow]) {
    testWidgets('${icon.name} draws at 16, 20 and 24 in the default ink', (tester) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final size in [16.0, 20.0, 24.0])
                V3Icons.of(icon, size: size, excludeFromSemantics: true),
            ],
          ),
        ),
      );
      final svgs = tester.widgetList<SvgPicture>(find.byType(SvgPicture)).toList();
      expect(svgs, hasLength(3));
      final sizes = [16.0, 20.0, 24.0];
      for (var i = 0; i < 3; i++) {
        expect(tester.getSize(find.byWidget(svgs[i])), Size(sizes[i], sizes[i]));
        expect(svgs[i].colorFilter, const ColorFilter.mode(V3Colors.ink, BlendMode.srcIn));
      }
      expect(icon.preservesBakedColor, isFalse);
      expect(icon.spec.defaultColor, V3Colors.ink);
      expect(tester.takeException(), isNull);
    });
  }
}
