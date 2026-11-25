import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/v3_tokens.dart';

/// Every cleaned SVG icon in `assets/v3/icons/` for Cove v3 ("Ancy's Cove").
enum V3IconKey {
  alert('alert.svg'),
  arrowRight('arrow-right.svg'),
  backspace('backspace.svg'),
  bank('bank.svg'),
  bell('bell.svg'),
  calendar('calendar.svg'),
  camera('camera.svg'),
  card('card.svg'),
  check('check.svg'),
  chevronDown('chevron-down.svg'),
  chevronLeft('chevron-left.svg'),
  chevronRight('chevron-right.svg'),
  chevronUp('chevron-up.svg'),
  clock('clock.svg'),
  close('close.svg'),
  doc('doc.svg'),
  download('download.svg'),
  edit('edit.svg'),
  flag('flag.svg', preservesBakedColor: true),
  flame('flame.svg'),
  folder('folder.svg'),
  free('free.svg', preservesBakedColor: true),
  gift('gift.svg'),
  handover('handover.svg'),
  home('home.svg'),
  lock('lock.svg'),
  money('money.svg'),
  more('more.svg'),
  note('note.svg'),
  plus('plus.svg'),
  refresh('refresh.svg'),
  repeat('repeat.svg'),
  rest('rest.svg'),
  savings('savings.svg'),
  search('search.svg'),
  settings('settings.svg'),
  shield('shield.svg'),
  smile('smile.svg'),
  steps('steps.svg'),
  tag('tag.svg'),
  tasks('tasks.svg'),
  user('user.svg'),
  wallet('wallet.svg');

  final String fileName;

  /// `free` (`#56933A`) and `flag` (`#B3430F`) preserve their baked brand
  /// colours unless an explicit override colour is passed.
  final bool preservesBakedColor;

  const V3IconKey(
    this.fileName, {
    this.preservesBakedColor = false,
  });

  String get assetPath => 'assets/v3/icons/$fileName';
}

/// Typed loader and renderer for `assets/v3/icons/*.svg` via `flutter_svg`.
///
/// - Every icon requires either a non-empty [semanticLabel] or
///   `excludeFromSemantics: true` (when inside a labelled button/row).
/// - Passing [color] applies a single `BlendMode.srcIn` [ColorFilter] (two-tone
///   icons like `home` and `money` are two-tone by stroke + filled shape in a
///   single colour, so `srcIn` recolours both cleanly, and `plus.svg` recolours
///   from `#111111` to white on the burnt Add circle).
/// - When [color] is omitted, baked design colours are preserved (`#56933A` on
///   `free`, `#B3430F` on `flag`, `#5F5F5F` on `chevron-up`/`rest`/`refresh`,
///   and `#111111` on all other icons).
abstract final class V3Icons {
  /// Complete typed map from [V3IconKey] to bundled asset path.
  static final Map<V3IconKey, String> assets = Map<V3IconKey, String>.unmodifiable({
    for (final key in V3IconKey.values) key: key.assetPath,
  });

  /// Renders [icon] at `size × size` without overriding the SVG's root viewBox.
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

  /// Pre-warms `flutter_svg`'s picture cache for deterministic golden renders.
  static Future<void> precacheAll([Iterable<V3IconKey>? subset]) async {
    final targets = subset ?? V3IconKey.values;
    for (final icon in targets) {
      final loader = SvgAssetLoader(icon.assetPath);
      await vg.loadPicture(loader, null);
    }
  }
}

/// Stateless widget rendering a single [V3IconKey] SVG asset.
class V3Icon extends StatelessWidget {
  final V3IconKey icon;
  final double size;
  final Color? color;
  final String? semanticLabel;
  final bool excludeFromSemantics;

  const V3Icon({
    super.key,
    required this.icon,
    this.size = V3Size.navIcon,
    this.color,
    this.semanticLabel,
    this.excludeFromSemantics = false,
  }) : assert(
         excludeFromSemantics || semanticLabel != null,
         'Provide semanticLabel or set excludeFromSemantics: true.',
       );

  @override
  Widget build(BuildContext context) {
    assert(
      excludeFromSemantics || (semanticLabel != null && semanticLabel!.isNotEmpty),
      'semanticLabel must be non-empty unless excludeFromSemantics is true.',
    );

    final filter = color != null
        ? ColorFilter.mode(color!, BlendMode.srcIn)
        : null;

    return SvgPicture.asset(
      icon.assetPath,
      width: size,
      height: size,
      fit: BoxFit.contain,
      colorFilter: filter,
      semanticsLabel: excludeFromSemantics ? null : semanticLabel,
      excludeFromSemantics: excludeFromSemantics,
    );
  }
}
