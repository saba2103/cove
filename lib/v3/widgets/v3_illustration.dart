import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/shape/cove_shape.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';

/// Slot widget for Cove v3 illustrations (`assets/v3/illustrations/<name>.{svg,webp,png}`).
///
/// - When the named artwork exists in the asset bundle, renders it cleanly at
///   [width] × [height] (defaulting to `size × size`, [V3Size.illustrationMedium]).
/// - When the artwork has not shipped yet, renders a squircle dashed placeholder
///   box labelled with [name] in debug/profile builds so screens can ship before
///   final art lands.
/// - **Release guard**: in release builds (`kReleaseMode`, or when
///   [isReleaseBuildOverride] is `true` in tests), a name with no file in the
///   asset manifest throws a [FlutterError] so a placeholder can never reach
///   production users. It fires for nothing else: while the manifest loads, or
///   if it cannot be read, the slot stays an empty box of the right size.
/// - SVGs are parsed once per name and kept in `svg.cache`; the state holds one
///   loader per resolved path, so rebuilds never re-read or re-parse the file.
///
/// Use the names in `V3Art` (`v3_illustration_names.dart`).
class V3Illustration extends StatefulWidget {
  static const List<String> supportedExtensions = <String>[
    'svg',
    'webp',
    'png',
  ];

  static final Expando<Set<String>> _manifestCache = Expando<Set<String>>();

  /// Test hook: when set, every [V3Illustration] without its own
  /// [isReleaseBuildOverride] behaves as in that build mode, so a test can
  /// walk whole screens as a release build would (V3.9i).
  @visibleForTesting
  static bool? debugReleaseBuildOverride;

  /// Artwork name, one of the `V3Art` constants (e.g. `V3Art.welcome`).
  final String name;

  /// Square fallback dimension (`140dp` [V3Size.illustrationMedium] by default;
  /// see also [V3Size.illustrationSmall] `64dp` and [V3Size.illustrationLarge] `200dp`).
  final double size;

  /// Optional explicit width overriding [size].
  final double? width;

  /// Optional explicit height overriding [size].
  final double? height;

  /// Optional screen-reader description when the illustration conveys meaning.
  final String? semanticLabel;

  /// Defaults to `true` (decorative artwork alongside visible headings/copy).
  final bool excludeFromSemantics;

  /// Optional bundle override for unit tests.
  final AssetBundle? bundle;

  /// Optional synchronous set of available asset paths for deterministic tests.
  final Set<String>? knownAssetsOverride;

  /// Optional override of [kReleaseMode] so tests can verify the release failure
  /// contract inside the standard `flutter test` VM.
  final bool? isReleaseBuildOverride;

  const V3Illustration(
    this.name, {
    super.key,
    this.size = V3Size.illustrationMedium,
    this.width,
    this.height,
    this.semanticLabel,
    this.excludeFromSemantics = true,
    this.bundle,
    this.knownAssetsOverride,
    this.isReleaseBuildOverride,
  }) : assert(name != '', 'V3Illustration name must not be empty.');

  /// Candidate asset paths checked in priority order for [illustrationName].
  static List<String> candidatePathsFor(String illustrationName) {
    final trimmed = illustrationName.trim();
    return <String>[
      for (final ext in supportedExtensions)
        'assets/v3/illustrations/$trimmed.$ext',
    ];
  }

  /// Resolves the first matching path in [availableAssets], or `null` if missing.
  static String? resolveAssetPath(
    String illustrationName,
    Set<String> availableAssets,
  ) {
    for (final candidate in candidatePathsFor(illustrationName)) {
      if (availableAssets.contains(candidate)) {
        return candidate;
      }
    }
    return null;
  }

  /// Reads the asset manifest and parses every SVG in [names] once, so a
  /// later [V3Illustration] paints on its first frame (goldens, warm start).
  static Future<void> precache(
    Iterable<String> names, {
    AssetBundle? bundle,
  }) async {
    final activeBundle = bundle ?? rootBundle;
    final manifest = await AssetManifest.loadFromAssetBundle(activeBundle);
    final assets = manifest.listAssets().toSet();
    _manifestCache[activeBundle] = assets;
    for (final name in names) {
      final path = resolveAssetPath(name, assets);
      if (path == null || !path.endsWith('.svg')) continue;
      await vg.loadPicture(SvgAssetLoader(path, assetBundle: bundle), null);
    }
  }

  @override
  State<V3Illustration> createState() => _V3IllustrationState();
}

class _V3IllustrationState extends State<V3Illustration> {
  Set<String>? _loadedAssets;
  bool _loading = false;
  bool _manifestFailed = false;
  SvgAssetLoader? _svgLoader;

  SvgAssetLoader _loaderFor(String path) {
    final current = _svgLoader;
    if (current != null &&
        current.assetName == path &&
        current.assetBundle == widget.bundle) {
      return current;
    }
    return _svgLoader = SvgAssetLoader(path, assetBundle: widget.bundle);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveManifest();
  }

  @override
  void didUpdateWidget(covariant V3Illustration oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bundle != widget.bundle ||
        oldWidget.knownAssetsOverride != widget.knownAssetsOverride) {
      _resolveManifest();
    }
  }

  void _resolveManifest() {
    _manifestFailed = false;
    if (widget.knownAssetsOverride != null) {
      _loadedAssets = widget.knownAssetsOverride;
      _loading = false;
      return;
    }

    final activeBundle = widget.bundle ?? DefaultAssetBundle.of(context);
    final cached = V3Illustration._manifestCache[activeBundle];
    if (cached != null) {
      _loadedAssets = cached;
      _loading = false;
      return;
    }

    _loading = true;
    AssetManifest.loadFromAssetBundle(activeBundle).then((manifest) {
      final set = manifest.listAssets().toSet();
      V3Illustration._manifestCache[activeBundle] = set;
      if (mounted) {
        setState(() {
          _loadedAssets = set;
          _loading = false;
        });
      }
    }).catchError((Object _) {
      if (mounted) {
        setState(() {
          _loadedAssets = null;
          _manifestFailed = true;
          _loading = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final effectiveWidth = widget.width ?? widget.size;
    final effectiveHeight = widget.height ?? widget.size;
    final isRelease = widget.isReleaseBuildOverride ??
        V3Illustration.debugReleaseBuildOverride ??
        kReleaseMode;

    if ((_loading || _manifestFailed) && _loadedAssets == null) {
      return SizedBox(width: effectiveWidth, height: effectiveHeight);
    }

    final resolvedPath = V3Illustration.resolveAssetPath(
      widget.name,
      _loadedAssets ?? const <String>{},
    );

    if (resolvedPath != null) {
      final Widget art = resolvedPath.endsWith('.svg')
          ? SvgPicture(
              _loaderFor(resolvedPath),
              width: effectiveWidth,
              height: effectiveHeight,
              fit: BoxFit.contain,
              semanticsLabel:
                  widget.excludeFromSemantics ? null : widget.semanticLabel,
              excludeFromSemantics: widget.excludeFromSemantics,
            )
          : Image.asset(
              resolvedPath,
              bundle: widget.bundle,
              width: effectiveWidth,
              height: effectiveHeight,
              fit: BoxFit.contain,
              semanticLabel:
                  widget.excludeFromSemantics ? null : widget.semanticLabel,
              excludeFromSemantics: widget.excludeFromSemantics,
            );
      return SizedBox(
        width: effectiveWidth,
        height: effectiveHeight,
        child: art,
      );
    }

    if (isRelease) {
      throw FlutterError(
        'V3Illustration("${widget.name}") resolved to a placeholder in a release build. '
        'Add one of ${V3Illustration.candidatePathsFor(widget.name).join(", ")} '
        'before building for release.',
      );
    }

    return V3IllustrationPlaceholder(
      name: widget.name,
      width: effectiveWidth,
      height: effectiveHeight,
      semanticLabel: widget.semanticLabel,
      excludeFromSemantics: widget.excludeFromSemantics,
    );
  }
}

/// Dashed squircle placeholder box shown in non-release builds when a
/// [V3Illustration] asset has not been added yet.
class V3IllustrationPlaceholder extends StatelessWidget {
  final String name;
  final double width;
  final double height;
  final String? semanticLabel;
  final bool excludeFromSemantics;

  const V3IllustrationPlaceholder({
    super.key,
    required this.name,
    required this.width,
    required this.height,
    this.semanticLabel,
    this.excludeFromSemantics = true,
  });

  @override
  Widget build(BuildContext context) {
    final box = SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: const _V3DashedSquirclePainter(
          fillColor: V3Colors.mist,
          strokeColor: V3Colors.midMark,
          radius: V3Radius.card,
        ),
        child: Padding(
          padding: const EdgeInsets.all(V3Space.xs),
          child: Center(
            child: Text(
              name,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: V3Text.monoSmall.copyWith(color: V3Colors.graphite),
            ),
          ),
        ),
      ),
    );

    if (excludeFromSemantics) {
      return ExcludeSemantics(child: box);
    }
    return Semantics(
      image: true,
      label: semanticLabel ?? 'Illustration placeholder: $name',
      excludeSemantics: true,
      child: box,
    );
  }
}

class _V3DashedSquirclePainter extends CustomPainter {
  final Color fillColor;
  final Color strokeColor;
  final double radius;

  const _V3DashedSquirclePainter({
    required this.fillColor,
    required this.strokeColor,
    required this.radius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    const strokeW = V3Size.iconStroke;
    final rect = Offset.zero & size;
    final outerPath = smoothCornerPath(
      rect,
      radius: radius,
      smoothing: V3Radius.smoothing,
    );
    canvas.drawPath(
      outerPath,
      Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill,
    );

    final insetRect = rect.deflate(strokeW / 2.0);
    if (insetRect.isEmpty) return;

    final borderPath = smoothCornerPath(
      insetRect,
      radius: math.max(0.0, radius - strokeW / 2.0),
      smoothing: V3Radius.smoothing,
    );
    final dashPaint = Paint()
      ..color = strokeColor
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    const dashLen = 6.0;
    const gapLen = 5.0;
    for (final metric in borderPath.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        final end = math.min(d + dashLen, metric.length);
        canvas.drawPath(metric.extractPath(d, end), dashPaint);
        d += dashLen + gapLen;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _V3DashedSquirclePainter oldDelegate) {
    return oldDelegate.fillColor != fillColor ||
        oldDelegate.strokeColor != strokeColor ||
        oldDelegate.radius != radius;
  }
}
