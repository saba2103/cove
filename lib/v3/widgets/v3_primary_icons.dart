import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/v3_tokens.dart';

/// Isometric two-tone primary icons exported from Figma `Primary` (`486:8641`)
/// for the v3 `+` picker tiles, shared Add sheet header (`486:11898`), and
/// Spends Day-one checklist (`486:15382`).
enum V3PrimaryIconKey {
  spend('spend.png', 'Spend'),
  savings('savings.png', 'Saving'),
  plan('plan.png', 'Plan'),
  todo('todo.png', 'To-do'),
  income('income.png', 'Income'),
  budget('budget.png', 'Budget'),
  report('report.png', 'Report'),
  bill('bill.png', 'Bill'),
  subscription('subscription.png', 'Subscription'),
  loan('loan.png', 'Loan'),

  /// `icon1/mood` (change 40): a smiling face with a grey side, burnt
  /// cheeks and three burnt sparks. Vector, from `icon1-mood.svg` (V3.19d).
  mood('mood.svg', 'Mood'),

  /// `icon1/document` (change 65): two papers in the To-do clipboard's
  /// plane, the front one with a folded corner, three grey lines and a burnt
  /// seal with a white keyhole. Vector, from `icon1-document.svg` (V3.19d).
  document('document.svg', 'Documents');

  final String fileName;
  final String defaultLabel;

  const V3PrimaryIconKey(this.fileName, this.defaultLabel);

  String get assetPath => 'assets/v3/icons_primary/$fileName';

  /// Drawn from an SVG (crisp at any size), not a 96 px PNG.
  bool get isSvg => fileName.endsWith('.svg');
}

/// Registry and synchronous image cache for [V3PrimaryIconKey] PNG assets.
///
/// Calling [precacheAll] decodes the bundled `96×96` PNGs into `ui.Image`
/// instances so [V3PrimaryIcon] paints synchronously on frame 1 inside widget
/// and golden tests without waiting on `ImageStream` microtasks.
abstract final class V3PrimaryIcons {
  static final Map<V3PrimaryIconKey, ui.Image> _decodedCache =
      <V3PrimaryIconKey, ui.Image>{};

  /// Decoded image for [key] if [precacheAll] has completed.
  static ui.Image? cachedImage(V3PrimaryIconKey key) => _decodedCache[key];

  /// Decodes all (or [subset]) primary icon PNGs from [bundle] (`rootBundle` by default).
  static Future<void> precacheAll({
    Iterable<V3PrimaryIconKey>? subset,
    AssetBundle? bundle,
  }) async {
    final effectiveBundle = bundle ?? rootBundle;
    final targets = subset ?? V3PrimaryIconKey.values;
    for (final key in targets) {
      if (key.isSvg) {
        await vg.loadPicture(SvgAssetLoader(key.assetPath, assetBundle: bundle), null);
        continue;
      }
      if (_decodedCache.containsKey(key)) continue;
      final data = await effectiveBundle.load(key.assetPath);
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final frame = await codec.getNextFrame();
      _decodedCache[key] = frame.image;
    }
  }
}

/// Renders an isometric two-tone [V3PrimaryIconKey] at [size] × [size].
class V3PrimaryIcon extends StatefulWidget {
  final V3PrimaryIconKey icon;
  final double size;
  final String? semanticLabel;
  final bool excludeFromSemantics;

  const V3PrimaryIcon({
    super.key,
    required this.icon,
    this.size = V3Size.primaryIcon,
    this.semanticLabel,
    this.excludeFromSemantics = false,
  });

  @override
  State<V3PrimaryIcon> createState() => _V3PrimaryIconState();
}

class _V3PrimaryIconState extends State<V3PrimaryIcon> {
  @override
  void initState() {
    super.initState();
    _ensureDecoded();
  }

  @override
  void didUpdateWidget(covariant V3PrimaryIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.icon != widget.icon) {
      _ensureDecoded();
    }
  }

  void _ensureDecoded() {
    if (widget.icon.isSvg || V3PrimaryIcons.cachedImage(widget.icon) != null) return;
    unawaited(
      V3PrimaryIcons.precacheAll(subset: <V3PrimaryIconKey>[widget.icon]).then(
        (_) {
          if (mounted) setState(() {});
        },
        onError: (_) {},
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cached = V3PrimaryIcons.cachedImage(widget.icon);
    final Widget visual = widget.icon.isSvg
        ? SvgPicture.asset(
            widget.icon.assetPath,
            width: widget.size,
            height: widget.size,
            fit: BoxFit.contain,
            excludeFromSemantics: true,
          )
        : cached != null
        ? RawImage(
            image: cached,
            width: widget.size,
            height: widget.size,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
          )
        : Image.asset(
            widget.icon.assetPath,
            width: widget.size,
            height: widget.size,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
            excludeFromSemantics: true,
          );

    if (widget.excludeFromSemantics) {
      return ExcludeSemantics(child: visual);
    }

    return Semantics(
      image: true,
      label: widget.semanticLabel ?? widget.icon.defaultLabel,
      child: ExcludeSemantics(child: visual),
    );
  }
}
