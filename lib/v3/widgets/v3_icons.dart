import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/v3_tokens.dart';

/// Builder for code-drawn v3 icons (`up`, `down`, `tick`). [strokeWidth], when
/// given, is the stroke in logical pixels; otherwise the stroke scales with the
/// icon from [V3Size.iconStroke] on a 24 grid.
typedef V3IconPainterBuilder =
    CustomPainter Function(Color color, {double? strokeWidth});

/// Metadata entry in [V3Icons.entries] describing either a bundled SVG file in
/// `assets/v3/icons/` or a code-drawn [CustomPainter].
@immutable
class V3IconSpec {
  /// File name inside `assets/v3/icons/` when SVG-backed; `null` when code-drawn.
  final String? fileName;

  /// Code-drawn painter factory when [fileName] is `null`.
  final V3IconPainterBuilder? painterBuilder;

  /// Whether ambient [V3IconTheme] recolouring is skipped (`true` for `free`
  /// `#56933A`, `flag` `#B3430F`, and green code-drawn arrows `up` / `down`,
  /// which keep their baked/semantic colours unless `color` is passed explicitly).
  final bool preservesBakedColor;

  /// Sensible fallback colour when neither an explicit `color` nor an ambient
  /// [V3IconTheme] overrides the icon (`V3Colors.ink` for standard monochrome
  /// icons, `V3Colors.graphite` for `chevron-up`, `rest`, and `refresh` as drawn
  /// in Figma `486:8639`, `V3Colors.good` for `up`/`down`, and `null` for
  /// baked-colour SVGs `free` and `flag`).
  final Color? defaultColor;

  const V3IconSpec.svg(
    String this.fileName, {
    this.preservesBakedColor = false,
    this.defaultColor = V3Colors.ink,
  }) : painterBuilder = null;

  const V3IconSpec.painted(
    V3IconPainterBuilder this.painterBuilder, {
    required Color this.defaultColor,
    this.preservesBakedColor = false,
  }) : fileName = null;

  bool get isSvg => fileName != null;

  bool get isCodeDrawn => painterBuilder != null;

  String? get assetPath => fileName == null ? null : 'assets/v3/icons/$fileName';
}

/// Every icon in Cove v3 ("Ancy's Cove"): all 49 cleaned SVGs in
/// `assets/v3/icons/` plus the 3 code-drawn glyphs (`up`, `down`, `tick`).
enum V3IconKey {
  alert,

  /// Welcome's next arrow (`icon2/arrow`, 14 grid, 1.17 stroke; V3.12a).
  arrow,
  arrowRight,
  backspace,
  bank,
  bell,
  calendar,
  camera,
  card,
  check,
  chevronDown,
  chevronLeft,
  chevronRight,
  chevronUp,
  clock,
  close,

  /// Copy the link on Invite your partner (`icon2/copy` 933:10166, 24 grid,
  /// 1.5 stroke; change 11, V3.20b).
  copy,
  doc,
  download,
  edit,
  flag,
  flame,
  folder,
  free,
  gift,
  handover,
  home,
  image,
  lock,
  mic,
  money,
  more,
  note,
  plus,
  refresh,
  repeat,
  rest,
  savings,
  search,
  settings,
  shield,
  smile,
  steps,
  tag,
  tasks,

  /// The bin on every "Delete this …" link (`icon2/trash` 692:11969, 24 grid,
  /// 1.5 stroke; change 46, V3.13f).
  trash,

  /// Bills (`icon2/receipt` 692:11219, a receipt with a torn foot; V3.13f).
  receipt,

  /// Back up now (`icon2/upload`, 24 grid, 1.5 stroke; change 58, V3.20f).
  upload,

  /// Restore (`icon2/restore`, 24 grid, 1.5 stroke; change 58, V3.20f).
  restore,
  user,
  wallet,

  /// Error-state mark (`icon2/warning`, 24-grid circle with "!", 1.5 stroke;
  /// change 01, V3.12a).
  warning,

  /// Green upward arrow (`#56933A`, `1.5` stroke, round caps) drawn in code.
  up,

  /// Green downward arrow (`#56933A`, `1.5` stroke, round caps) drawn in code.
  down,

  /// Centred checkmark (`1.5` stroke, round caps) drawn in code.
  tick;

  V3IconSpec get spec => V3Icons.entries[this]!;

  String? get fileName => spec.fileName;

  String? get assetPath => spec.assetPath;

  bool get preservesBakedColor => spec.preservesBakedColor;

  bool get isCodeDrawn => spec.isCodeDrawn;
}

/// Ambient icon-colour scope for v3 surfaces.
///
/// Recolours every monochrome icon via `BlendMode.srcIn` **except** `free` and
/// `flag` (plus semantic green `up`/`down`), which keep their baked design
/// colours unless `color` is passed directly to [V3Icon] / [V3Icons.of].
/// When no [V3IconTheme] ancestor is mounted, [of] returns [fallback]
/// (`V3Colors.ink` by default, or `V3Colors.graphite` for `chevron-up`, `rest`,
/// and `refresh` via [V3IconSpec.defaultColor]).
class V3IconTheme extends InheritedWidget {
  final Color color;

  const V3IconTheme({
    super.key,
    required this.color,
    required super.child,
  });

  static Color? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<V3IconTheme>()?.color;
  }

  static Color of(BuildContext context, {Color fallback = V3Colors.ink}) {
    return maybeOf(context) ?? fallback;
  }

  @override
  bool updateShouldNotify(covariant V3IconTheme oldWidget) =>
      oldWidget.color != color;
}

/// Typed registry and renderer for all 49 SVG files in `assets/v3/icons/` plus
/// code-drawn `up`, `down` (green arrows), and `tick` (`486:8639`).
abstract final class V3Icons {
  /// Complete typed map from every [V3IconKey] to its SVG file or code painter.
  static final Map<V3IconKey, V3IconSpec> entries =
      Map<V3IconKey, V3IconSpec>.unmodifiable(<V3IconKey, V3IconSpec>{
        V3IconKey.alert: const V3IconSpec.svg('alert.svg'),
        V3IconKey.arrow: const V3IconSpec.svg('arrow.svg'),
        V3IconKey.arrowRight: const V3IconSpec.svg('arrow-right.svg'),
        V3IconKey.backspace: const V3IconSpec.svg('backspace.svg'),
        V3IconKey.bank: const V3IconSpec.svg('bank.svg'),
        V3IconKey.bell: const V3IconSpec.svg('bell.svg'),
        V3IconKey.calendar: const V3IconSpec.svg('calendar.svg'),
        V3IconKey.camera: const V3IconSpec.svg('camera.svg'),
        V3IconKey.image: const V3IconSpec.svg('image.svg'),
        V3IconKey.mic: const V3IconSpec.svg('mic.svg'),
        V3IconKey.card: const V3IconSpec.svg('card.svg'),
        V3IconKey.check: const V3IconSpec.svg('check.svg'),
        V3IconKey.chevronDown: const V3IconSpec.svg('chevron-down.svg'),
        V3IconKey.chevronLeft: const V3IconSpec.svg('chevron-left.svg'),
        V3IconKey.chevronRight: const V3IconSpec.svg('chevron-right.svg'),
        V3IconKey.chevronUp: const V3IconSpec.svg(
          'chevron-up.svg',
          defaultColor: V3Colors.graphite,
        ),
        V3IconKey.clock: const V3IconSpec.svg('clock.svg'),
        V3IconKey.close: const V3IconSpec.svg('close.svg'),
        V3IconKey.doc: const V3IconSpec.svg('doc.svg'),
        V3IconKey.download: const V3IconSpec.svg('download.svg'),
        V3IconKey.edit: const V3IconSpec.svg('edit.svg'),
        V3IconKey.flag: const V3IconSpec.svg(
          'flag.svg',
          preservesBakedColor: true,
          defaultColor: null,
        ),
        V3IconKey.flame: const V3IconSpec.svg('flame.svg'),
        V3IconKey.folder: const V3IconSpec.svg('folder.svg'),
        V3IconKey.copy: const V3IconSpec.svg('copy.svg'),
        V3IconKey.free: const V3IconSpec.svg(
          'free.svg',
          preservesBakedColor: true,
          defaultColor: null,
        ),
        V3IconKey.gift: const V3IconSpec.svg('gift.svg'),
        V3IconKey.handover: const V3IconSpec.svg('handover.svg'),
        V3IconKey.home: const V3IconSpec.svg('home.svg'),
        V3IconKey.lock: const V3IconSpec.svg('lock.svg'),
        V3IconKey.money: const V3IconSpec.svg('money.svg'),
        V3IconKey.more: const V3IconSpec.svg('more.svg'),
        V3IconKey.note: const V3IconSpec.svg('note.svg'),
        V3IconKey.plus: const V3IconSpec.svg('plus.svg'),
        V3IconKey.refresh: const V3IconSpec.svg(
          'refresh.svg',
          defaultColor: V3Colors.graphite,
        ),
        V3IconKey.repeat: const V3IconSpec.svg('repeat.svg'),
        V3IconKey.rest: const V3IconSpec.svg(
          'rest.svg',
          defaultColor: V3Colors.graphite,
        ),
        V3IconKey.savings: const V3IconSpec.svg('savings.svg'),
        V3IconKey.search: const V3IconSpec.svg('search.svg'),
        V3IconKey.settings: const V3IconSpec.svg('settings.svg'),
        V3IconKey.shield: const V3IconSpec.svg('shield.svg'),
        V3IconKey.smile: const V3IconSpec.svg('smile.svg'),
        V3IconKey.steps: const V3IconSpec.svg('steps.svg'),
        V3IconKey.tag: const V3IconSpec.svg('tag.svg'),
        V3IconKey.tasks: const V3IconSpec.svg('tasks.svg'),
        V3IconKey.trash: const V3IconSpec.svg('trash.svg'),
        V3IconKey.receipt: const V3IconSpec.svg('receipt.svg'),
        V3IconKey.upload: const V3IconSpec.svg('upload.svg'),
        V3IconKey.restore: const V3IconSpec.svg('restore.svg'),
        V3IconKey.user: const V3IconSpec.svg('user.svg'),
        V3IconKey.wallet: const V3IconSpec.svg('wallet.svg'),
        V3IconKey.warning: const V3IconSpec.svg('warning.svg'),
        V3IconKey.up: V3IconSpec.painted(
          (color, {strokeWidth}) => _V3CodeIconPainter(
            kind: _V3CodeIconKind.up,
            color: color,
            strokeWidth: strokeWidth,
          ),
          defaultColor: V3Colors.good,
          preservesBakedColor: true,
        ),
        V3IconKey.down: V3IconSpec.painted(
          (color, {strokeWidth}) => _V3CodeIconPainter(
            kind: _V3CodeIconKind.down,
            color: color,
            strokeWidth: strokeWidth,
          ),
          defaultColor: V3Colors.good,
          preservesBakedColor: true,
        ),
        V3IconKey.tick: V3IconSpec.painted(
          (color, {strokeWidth}) => _V3CodeIconPainter(
            kind: _V3CodeIconKind.tick,
            color: color,
            strokeWidth: strokeWidth,
          ),
          defaultColor: V3Colors.ink,
        ),
      });

  /// Map of all SVG-backed [V3IconKey] entries to their bundled asset paths.
  static final Map<V3IconKey, String> assets =
      Map<V3IconKey, String>.unmodifiable(<V3IconKey, String>{
        for (final e in entries.entries)
          if (e.value.assetPath != null) e.key: e.value.assetPath!,
      });

  /// Renders [icon] (either SVG or code-drawn) at `size × size`.
  static Widget of(
    V3IconKey icon, {
    Key? key,
    double size = V3Size.navIcon,
    Color? color,
    String? semanticLabel,
    bool excludeFromSemantics = false,
    double? strokeWidth,
  }) {
    return V3Icon(
      key: key,
      icon: icon,
      size: size,
      color: color,
      semanticLabel: semanticLabel,
      excludeFromSemantics: excludeFromSemantics,
      strokeWidth: strokeWidth,
    );
  }

  /// Alias for [of] used by [V3Nav] and surface widgets.
  static Widget svg(
    V3IconKey icon, {
    Key? key,
    double size = V3Size.navIcon,
    Color? color,
    String? semanticLabel,
    bool excludeFromSemantics = false,
  }) {
    return V3Icon(
      key: key,
      icon: icon,
      size: size,
      color: color,
      semanticLabel: semanticLabel,
      excludeFromSemantics: excludeFromSemantics,
    );
  }

  /// Pre-warms `flutter_svg`'s picture cache for all SVG-backed entries.
  static Future<void> precacheAll([Iterable<V3IconKey>? subset]) async {
    final targets = subset ?? V3IconKey.values;
    for (final icon in targets) {
      final path = icon.assetPath;
      if (path == null) continue;
      final loader = SvgAssetLoader(path);
      await vg.loadPicture(loader, null);
    }
  }
}

/// Stateless widget rendering any [V3IconKey] (SVG or code-drawn painter).
class V3Icon extends StatelessWidget {
  final V3IconKey icon;
  final double size;
  final Color? color;
  final String? semanticLabel;
  final bool excludeFromSemantics;

  /// Stroke of a code-drawn icon in logical pixels; `null` scales it with
  /// [size] (SVG icons ignore it).
  final double? strokeWidth;

  const V3Icon({
    super.key,
    required this.icon,
    this.size = V3Size.navIcon,
    this.color,
    this.semanticLabel,
    this.excludeFromSemantics = false,
    this.strokeWidth,
  }) : assert(
         excludeFromSemantics || semanticLabel != null,
         'Provide semanticLabel or set excludeFromSemantics: true.',
       );

  @override
  Widget build(BuildContext context) {
    assert(
      excludeFromSemantics ||
          (semanticLabel != null && semanticLabel!.isNotEmpty),
      'semanticLabel must be non-empty unless excludeFromSemantics is true.',
    );

    final spec = icon.spec;

    if (spec.isCodeDrawn) {
      final paintColor = color ??
          (spec.preservesBakedColor
              ? (spec.defaultColor ?? V3Colors.good)
              : V3IconTheme.of(
                  context,
                  fallback: spec.defaultColor ?? V3Colors.ink,
                ));
      final painted = SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: spec.painterBuilder!(paintColor, strokeWidth: strokeWidth),
        ),
      );
      if (excludeFromSemantics) {
        return ExcludeSemantics(child: painted);
      }
      return Semantics(
        image: true,
        label: semanticLabel,
        child: painted,
      );
    }

    // Every monochrome SVG resolves a sensible default via V3IconTheme.of
    // (`ink`, or `graphite` for `chevron-up`, `rest`, and `refresh` as drawn in
    // Figma `486:8639`) EXCEPT `free` (#56933A) and `flag` (#B3430F), which
    // preserve their baked colours unless `color` is passed explicitly.
    final Color? filterColor = spec.preservesBakedColor
        ? color
        : (color ??
              V3IconTheme.of(
                context,
                fallback: spec.defaultColor ?? V3Colors.ink,
              ));
    final filter = filterColor != null
        ? ColorFilter.mode(filterColor, BlendMode.srcIn)
        : null;

    return SvgPicture.asset(
      spec.assetPath!,
      width: size,
      height: size,
      fit: BoxFit.contain,
      colorFilter: filter,
      semanticsLabel: excludeFromSemantics ? null : semanticLabel,
      excludeFromSemantics: excludeFromSemantics,
    );
  }
}

enum _V3CodeIconKind { up, down, tick }

class _V3CodeIconPainter extends CustomPainter {
  final _V3CodeIconKind kind;
  final Color color;
  final double? strokeWidth;

  const _V3CodeIconPainter({
    required this.kind,
    required this.color,
    this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final side = math.min(size.width, size.height);
    if (side <= 0) return;

    final scale = side / 24.0;
    final dx = (size.width - side) / 2.0;
    final dy = (size.height - side) / 2.0;

    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth ?? V3Size.iconStroke * scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final path = Path();
    switch (kind) {
      case _V3CodeIconKind.up:
        path
          ..moveTo(dx + 12.0 * scale, dy + 19.0 * scale)
          ..lineTo(dx + 12.0 * scale, dy + 5.0 * scale)
          ..moveTo(dx + 6.5 * scale, dy + 10.5 * scale)
          ..lineTo(dx + 12.0 * scale, dy + 5.0 * scale)
          ..lineTo(dx + 17.5 * scale, dy + 10.5 * scale);
      case _V3CodeIconKind.down:
        path
          ..moveTo(dx + 12.0 * scale, dy + 5.0 * scale)
          ..lineTo(dx + 12.0 * scale, dy + 19.0 * scale)
          ..moveTo(dx + 6.5 * scale, dy + 13.5 * scale)
          ..lineTo(dx + 12.0 * scale, dy + 19.0 * scale)
          ..lineTo(dx + 17.5 * scale, dy + 13.5 * scale);
      case _V3CodeIconKind.tick:
        path
          ..moveTo(dx + 5.5 * scale, dy + 12.5 * scale)
          ..lineTo(dx + 9.5 * scale, dy + 16.5 * scale)
          ..lineTo(dx + 18.5 * scale, dy + 7.5 * scale);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _V3CodeIconPainter oldDelegate) {
    return oldDelegate.kind != kind ||
        oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}
