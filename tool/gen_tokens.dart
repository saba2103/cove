// Reads design/tokens.json -> lib/core/theme/cove_tokens.dart
// and design/tokens.v3.json -> lib/v3/theme/v3_tokens.dart.
// Run from the repo root:  dart run tool/gen_tokens.dart
// The generated files are committed. After running, `git diff` must be empty.
import 'dart:convert';
import 'dart:io';

String hex(String v) {
  var h = v.replaceFirst('#', '');
  if (h.length == 8) {
    h = h.substring(6) + h.substring(0, 6); // RRGGBBAA -> AARRGGBB
  } else if (h.length == 6) {
    h = 'FF$h';
  }
  return 'Color(0x${h.toUpperCase()})';
}

String mode(Map t, String m) {
  final v = t[r'$value'];
  return hex(v is Map ? (v[m] ?? v['dark']) as String : v as String);
}

void main() {
  final j = jsonDecode(File('design/tokens.json').readAsStringSync()) as Map<String, dynamic>;
  final colorGroups = <String, List<String>>{};
  for (final g in ['surface', 'text', 'line', 'accent', 'status', 'money', 'paper', 'slip', 'category']) {
    colorGroups[g] = (j[g] as Map).keys.cast<String>().toList();
  }

  final b = StringBuffer();
  b.writeln('// GENERATED FILE — do not edit by hand.');
  b.writeln('// Source: design/tokens.json   Regenerate: dart run tool/gen_tokens.dart');
  b.writeln("\nimport 'package:flutter/material.dart';\n");

  // mode-independent scales
  void scale(String cls, String grp) {
    b.writeln('/// Mode-independent. Authored at device scale in design/tokens.json.');
    b.writeln('abstract final class $cls {');
    (j[grp] as Map).forEach((k, v) {
      final raw = v[r'$value'];
      final n = raw is String ? double.parse(raw.replaceAll(RegExp(r'[^0-9.]'), '')) : (raw as num).toDouble();
      final d = v[r'$description'];
      if (d != null) b.writeln('  /// $d');
      b.writeln('  static const double $k = $n;');
    });
    b.writeln('}\n');
  }
  scale('CoveSpace', 'space');
  scale('CoveSize', 'size');
  scale('CoveRadius', 'radius');

  // typography (colourless — the colour is applied at the use site)
  b.writeln('/// Text styles without colour. Pair with a CoveTokens colour at the use site.');
  b.writeln('abstract final class CoveType {');
  (j['type'] as Map).forEach((k, v) {
    if (v[r'$type'] != 'typography') return;
    final s = v[r'$value'] as Map;
    final fam = s['family'] == 'display' ? j['type']['familyDisplay'][r'$value'] : j['type']['familyUi'][r'$value'];
    final d = v[r'$description'];
    if (d != null) b.writeln('  /// $d');
    b.write('  static const TextStyle $k = TextStyle(');
    b.write("fontFamily: '$fam', fontSize: ${(s['size'] as num).toDouble()}, ");
    b.write('fontWeight: FontWeight.w${s['weight']}, ');
    b.write('height: ${(s['lineHeight'] as num) / (s['size'] as num)}, ');
    b.write('letterSpacing: ${((s['letterSpacing'] as num) * (s['size'] as num)).toStringAsFixed(3)}');
    b.writeln(');');
  });
  b.writeln('}\n');

  b.writeln('abstract final class CoveMotion {');
  b.writeln('  static const Duration quick = Duration(milliseconds: ${j['motion']['quick'][r'$value']});');
  b.writeln('  static const Duration sheet = Duration(milliseconds: ${j['motion']['sheet'][r'$value']});');
  b.writeln('  static const Curve easing = Cubic(${(j['motion']['easing'][r'$value'] as List).join(', ')});');
  b.writeln('  /// Collapse every duration to zero when the OS asks for reduced motion.');
  b.writeln('  static Duration q(BuildContext c) => MediaQuery.disableAnimationsOf(c) ? Duration.zero : quick;');
  b.writeln('  static Duration s(BuildContext c) => MediaQuery.disableAnimationsOf(c) ? Duration.zero : sheet;');
  b.writeln('}\n');

  // the colour extension
  final fields = <String>[];
  colorGroups.forEach((g, keys) {
    for (final k in keys) {
      fields.add('$g${k[0].toUpperCase()}${k.substring(1)}');
    }
  });
  b.writeln('@immutable');
  b.writeln('class CoveTokens extends ThemeExtension<CoveTokens> {');
  for (final f in fields) {
    b.writeln('  final Color $f;');
  }
  b.writeln('  final Gradient personA;');
  b.writeln('  final Gradient personB;');
  b.writeln('  /// person.both is UNFILLED — use this as a ring, never as a fill.');
  b.writeln('  final Gradient personBothRing;');
  b.writeln('  final Color personALabel;');
  b.writeln('  final Color personBLabel;');
  b.writeln('  final Color personBothLabel;');
  b.writeln('  final List<BoxShadow> elevationPaper;');
  b.writeln('  final List<BoxShadow> elevationBar;\n');
  b.writeln('  const CoveTokens({');
  for (final f in fields) {
    b.writeln('    required this.$f,');
  }
  for (final f in ['personA','personB','personBothRing','personALabel','personBLabel','personBothLabel','elevationPaper','elevationBar']) {
    b.writeln('    required this.$f,');
  }
  b.writeln('  });\n');

  for (final m in ['dark', 'light']) {
    b.writeln('  static const $m = CoveTokens(');
    colorGroups.forEach((g, keys) {
      for (final k in keys) {
        b.writeln('    $g${k[0].toUpperCase()}${k.substring(1)}: ${mode(j[g][k] as Map, m)},');
      }
    });
    for (final p in ['a', 'b']) {
      final gr = j['person'][p][r'$value'] as Map;
      b.writeln('    person${p.toUpperCase()}: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,');
      b.writeln('      colors: [${hex(gr['from'])}, ${hex(gr['to'])}]),');
    }
    final bo = j['person']['both'][r'$value'] as Map;
    b.writeln('    personBothRing: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,');
    b.writeln('      colors: [${hex(bo['from'])}, ${hex(bo['to'])}]),');
    b.writeln('    personALabel: ${mode(j['person']['aLabel'] as Map, m)},');
    b.writeln('    personBLabel: ${mode(j['person']['bLabel'] as Map, m)},');
    b.writeln('    personBothLabel: ${mode(j['person']['bothLabel'] as Map, m)},');
    for (final e in ['paper', 'bar']) {
      final list = (j['elevation'][e][r'$value'] as List)
          .map((s) => 'BoxShadow(offset: Offset(0, ${(s['y'] as num).toDouble()}), blurRadius: ${(s['blur'] as num).toDouble()}, color: ${hex(s['color'])})')
          .join(', ');
      b.writeln('    elevation${e[0].toUpperCase()}${e.substring(1)}: [$list],');
    }
    b.writeln('  );\n');
  }

  b.writeln('  @override');
  b.writeln('  CoveTokens copyWith() => this;');
  b.writeln('  @override');
  b.writeln('  CoveTokens lerp(ThemeExtension<CoveTokens>? other, double t) => t < .5 ? this : (other as CoveTokens? ?? this);');
  b.writeln('}\n');
  b.writeln('extension CoveTokensX on BuildContext {');
  b.writeln('  CoveTokens get cv => Theme.of(this).extension<CoveTokens>()!;');
  b.writeln('}');

  Directory('lib/core/theme').createSync(recursive: true);
  File('lib/core/theme/cove_tokens.dart').writeAsStringSync(b.toString());
  stdout.writeln('wrote lib/core/theme/cove_tokens.dart (${fields.length} colours x 2 modes)');

  _generateV3Tokens();
}

String _cap(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

void _generateV3Tokens() {
  final j = jsonDecode(File('design/tokens.v3.json').readAsStringSync())
      as Map<String, dynamic>;

  final b = StringBuffer();
  b.writeln('// GENERATED FILE — do not edit by hand.');
  b.writeln(
      '// Source: design/tokens.v3.json   Regenerate: dart run tool/gen_tokens.dart');
  b.writeln("\nimport 'package:flutter/widgets.dart';\n");

  b.writeln('/// Light-only colour tokens for Cove v3 ("Ancy\'s Cove").');
  b.writeln('/// Raw Figma values that miss WCAG 2.2 AA are preserved for decoration');
  b.writeln('/// alongside nearest hue-preserving passing substitutes.');
  b.writeln('abstract final class V3Colors {');
  var colorCount = 0;

  void emitColorGroup(String grp, {String prefix = ''}) {
    (j[grp] as Map).forEach((k, v) {
      final key = k as String;
      final map = v as Map;
      final name = prefix.isEmpty ? key : '$prefix${_cap(key)}';
      final d = map[r'$description'];
      if (d != null) b.writeln('  /// $d');
      b.writeln('  static const Color $name = ${hex(map[r'$value'] as String)};');
      colorCount++;
    });
  }

  emitColorGroup('color');
  emitColorGroup('status');
  emitColorGroup('money');
  emitColorGroup('category', prefix: 'category');
  emitColorGroup('savings', prefix: 'savings');

  final rampKeys = (j['savings'] as Map)
      .keys
      .cast<String>()
      .map((k) => 'savings${_cap(k)}')
      .toList();
  b.writeln(
      '  /// Ordered 9-step sequential green ramp from deepest to palest.');
  b.writeln('  static const List<Color> savingsRamp = [');
  for (final rk in rampKeys) {
    b.writeln('    $rk,');
  }
  b.writeln('  ];');
  emitColorGroup('mood', prefix: 'mood');
  b.writeln(
      '  /// Mood levels 1 to 5 (Low, Meh, Okay, Good, Great), in order.');
  b.writeln('  static const List<Color> moodLevels = [');
  for (final mk in (j['mood'] as Map).keys.cast<String>()) {
    b.writeln('    mood${_cap(mk)},');
  }
  b.writeln('  ];');
  b.writeln('}\n');

  void v3Scale(String cls, String grp) {
    b.writeln('/// Light-only device-scale tokens from design/tokens.v3.json ($grp).');
    b.writeln('abstract final class $cls {');
    (j[grp] as Map).forEach((k, v) {
      final map = v as Map;
      final raw = map[r'$value'];
      final n = raw is String
          ? double.parse(raw.replaceAll(RegExp(r'[^0-9.]'), ''))
          : (raw as num).toDouble();
      final d = map[r'$description'];
      if (d != null) b.writeln('  /// $d');
      b.writeln('  static const double $k = $n;');
    });
    b.writeln('}\n');
  }

  v3Scale('V3Radius', 'radius');
  v3Scale('V3Space', 'space');
  v3Scale('V3Size', 'size');

  b.writeln('/// Box shadows authored in design/tokens.v3.json.');
  b.writeln('abstract final class V3Shadow {');
  (j['shadow'] as Map).forEach((k, v) {
    final map = v as Map;
    final d = map[r'$description'];
    if (d != null) b.writeln('  /// $d');
    b.writeln('  static const List<BoxShadow> $k = [');
    for (final rawShadow in (map[r'$value'] as List)) {
      final s = rawShadow as Map;
      final x = ((s['x'] ?? 0) as num).toDouble();
      final y = ((s['y'] ?? 0) as num).toDouble();
      final blur = ((s['blur'] ?? 0) as num).toDouble();
      final spread = ((s['spread'] ?? 0) as num).toDouble();
      final color = hex(s['color'] as String);
      b.writeln(
          '    BoxShadow(offset: Offset($x, $y), blurRadius: $blur, spreadRadius: $spread, color: $color),');
    }
    b.writeln('  ];');
  });
  b.writeln('}\n');

  b.writeln('/// Motion durations and easing curves authored in design/tokens.v3.json.');
  b.writeln('abstract final class V3Motion {');
  (j['motion'] as Map).forEach((k, v) {
    final map = v as Map;
    final type = map[r'$type'] as String;
    final d = map[r'$description'];
    if (d != null) b.writeln('  /// $d');
    if (type == 'duration') {
      b.writeln(
          '  static const Duration $k = Duration(milliseconds: ${map[r'$value']});');
    } else if (type == 'cubicBezier') {
      final pts = (map[r'$value'] as List)
          .map((x) => (x as num).toDouble())
          .join(', ');
      b.writeln('  static const Curve $k = Cubic($pts);');
    }
  });
  b.writeln(
      '  /// Collapses [duration] to [Duration.zero] when Reduce Motion is enabled.');
  b.writeln(
      '  static Duration resolve(BuildContext context, Duration duration) =>');
  b.writeln(
      '      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;');
  b.writeln('}\n');

  if (j.containsKey('type')) {
    final typeMap = j['type'] as Map;
    final uiFam = typeMap['familyUi'][r'$value'] as String;
    final monoFam = typeMap['familyMono'][r'$value'] as String;
    b.writeln(
        '/// Colourless typography tokens generated from design/tokens.v3.json.');
    b.writeln(
        '/// Re-exposed via V3Text in lib/v3/theme/v3_type.dart; callers supply colour.');
    b.writeln('abstract final class V3TypeTokens {');
    b.writeln("  static const String familyUi = '$uiFam';");
    b.writeln("  static const String familyMono = '$monoFam';");
    typeMap.forEach((k, v) {
      final map = v as Map;
      if (map[r'$type'] != 'typography') return;
      final s = map[r'$value'] as Map;
      final isMono = s['family'] == 'mono';
      final fam = isMono ? monoFam : uiFam;
      final size = (s['size'] as num).toDouble();
      final weight = s['weight'] as int;
      final lineHeight = (s['lineHeight'] as num).toDouble();
      final height = double.parse((lineHeight / size).toStringAsFixed(6));
      final tracking = double.parse(
          (((s['letterSpacing'] as num) * size)).toStringAsFixed(3));
      final d = map[r'$description'];
      if (d != null) b.writeln('  /// $d');
      b.writeln('  static const TextStyle $k = TextStyle(');
      b.writeln("    fontFamily: '$fam',");
      if (!isMono) {
        b.writeln("    fontFamilyFallback: ['$monoFam'],");
      }
      b.writeln('    fontSize: $size,');
      b.writeln('    fontWeight: FontWeight.w$weight,');
      b.writeln('    height: $height,');
      b.writeln('    letterSpacing: $tracking,');
      if (isMono) {
        b.writeln('    fontFeatures: [FontFeature.tabularFigures()],');
      }
      b.writeln('  );');
    });
    b.writeln('}');
  }

  Directory('lib/v3/theme').createSync(recursive: true);
  File('lib/v3/theme/v3_tokens.dart').writeAsStringSync(b.toString());
  stdout.writeln(
      'wrote lib/v3/theme/v3_tokens.dart ($colorCount colours, light-only)');
}
