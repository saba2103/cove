import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/v3_tokens.dart';
import 'v3_icons.dart';

/// How long a photo may take before the loader shows (`V3.11f` item 5), so
/// a fast load never flashes it.
const Duration kV3PhotoLoaderDelay = Duration(milliseconds: 120);

/// One sweep of the loader's soft light, left to right.
const Duration kV3PhotoLoaderSweep = Duration(milliseconds: 1400);

/// Sweeps before the loader comes to rest (about 8 s), so nothing animates
/// for ever while a photo is stuck.
const int kV3PhotoLoaderSweeps = 6;

/// The calm loader where a photo decrypts (`V3.11f` item 5, Saba's finding
/// 22): the photo's own box in mist with a soft band of light sweeping
/// across it. No spinner, no bounce; still with Reduce Motion. It fills the
/// box it is given; the caller clips it to the photo's shape. Nothing shows
/// for the first [kV3PhotoLoaderDelay].
// NO-FRAME: the loader has no frame (built from mist and paper tokens).
class V3PhotoLoading extends StatefulWidget {
  static const ValueKey<String> sweepKey = ValueKey('v3_photo_loading_sweep');

  /// On ink (the full-screen viewer): a faint band on the dark ground.
  final bool onDark;
  const V3PhotoLoading({super.key, this.onDark = false});

  @override
  State<V3PhotoLoading> createState() => _V3PhotoLoadingState();
}

class _V3PhotoLoadingState extends State<V3PhotoLoading> with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(vsync: this, duration: kV3PhotoLoaderSweep);
  Timer? _delay;
  bool _shown = false;
  int _sweeps = 0;

  @override
  void initState() {
    super.initState();
    _sweep.addStatusListener((s) {
      if (s != AnimationStatus.completed || !mounted) return;
      _sweeps++;
      if (_sweeps < kV3PhotoLoaderSweeps) {
        unawaited(_sweep.forward(from: 0));
      } else {
        _sweep.value = 0;
      }
    });
    _delay = Timer(kV3PhotoLoaderDelay, () {
      if (!mounted) return;
      setState(() => _shown = true);
      if (!MediaQuery.disableAnimationsOf(context)) unawaited(_sweep.forward(from: 0));
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) && _sweep.isAnimating) {
      _sweep.stop();
      _sweep.value = 0;
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_shown) return const SizedBox.expand();
    final ground = widget.onDark ? Colors.transparent : V3Colors.mist;
    final light = widget.onDark ? V3Colors.paper.withValues(alpha: 0.08) : V3Colors.paper.withValues(alpha: 0.7);
    return ExcludeSemantics(
      child: SizedBox.expand(
        key: V3PhotoLoading.sweepKey,
        child: ColoredBox(
          color: ground,
          child: AnimatedBuilder(
            animation: _sweep,
            builder: (context, _) => _sweep.value == 0
                ? const SizedBox.expand()
                : CustomPaint(painter: _SweepPainter(_sweep.value, light)),
          ),
        ),
      ),
    );
  }
}

/// A soft band, a third of the box wide, crossing from left to right.
class _SweepPainter extends CustomPainter {
  final double t;
  final Color light;
  const _SweepPainter(this.t, this.light);

  @override
  void paint(Canvas canvas, Size size) {
    final band = size.width / 3;
    final x = -band + (size.width + band) * Curves.easeInOut.transform(t);
    final rect = Rect.fromLTWH(x, 0, band, size.height);
    final paint = Paint()
      ..shader = LinearGradient(colors: [light.withValues(alpha: 0), light, light.withValues(alpha: 0)]).createShader(rect);
    canvas.drawRect(rect, paint);
  }

  @override
  bool shouldRepaint(_SweepPainter old) => old.t != t || old.light != light;
}

/// A photo that will not open (`V3.11f` item 5): the photo's box in mist
/// with the still picture mark. Quiet, never a loader for ever.
// NO-FRAME: the failed state has no frame (the old still placeholder).
class V3PhotoFailed extends StatelessWidget {
  static const ValueKey<String> failedKey = ValueKey('v3_photo_failed');
  final double iconSize;
  final Color color;
  const V3PhotoFailed({super.key, this.iconSize = V3Size.navIcon, this.color = V3Colors.mid});

  @override
  Widget build(BuildContext context) => ColoredBox(
    key: failedKey,
    color: V3Colors.mist,
    child: Center(child: V3Icons.of(V3IconKey.image, size: iconSize, color: color, excludeFromSemantics: true)),
  );
}

/// A photo that is still decrypting or decoding, then the picture
/// (`V3.11f` item 5).
///
/// - [image] is null while the bytes decrypt; [failed] when they will not.
/// - Under [kV3PhotoLoaderDelay] nothing shows; after it, [V3PhotoLoading].
/// - The picture fades in over the loader ([V3Motion.quick]; at once with
///   Reduce Motion, or when it is already decoded).
/// - A picture that will not decrypt or decode shows [failedChild]
///   ([V3PhotoFailed] by default).
///
/// Fills the box it is given. Give it the same [key] (a [GlobalKey]) while
/// the bytes decrypt and after, so the delay counts from the start.
class V3PhotoReveal extends StatefulWidget {
  final ImageProvider? image;
  final bool failed;
  final Widget? failedChild;
  final BoxFit fit;
  final AlignmentGeometry alignment;
  final String? semanticLabel;
  final bool excludeFromSemantics;
  final bool onDark;

  /// Put on the loader while it is up (a page's own "loading" key).
  final Key? loadingKey;

  const V3PhotoReveal({
    super.key,
    required this.image,
    this.failed = false,
    this.failedChild,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.semanticLabel,
    this.excludeFromSemantics = true,
    this.onDark = false,
    this.loadingKey,
  });

  @override
  State<V3PhotoReveal> createState() => _V3PhotoRevealState();
}

class _V3PhotoRevealState extends State<V3PhotoReveal> {
  /// The picture is fully over the loader (or never needed it).
  bool _covered = false;

  @override
  void didUpdateWidget(V3PhotoReveal old) {
    super.didUpdateWidget(old);
    if (old.image != widget.image || old.failed != widget.failed) {
      _covered = false;
    }
  }

  void _cover() {
    // Never during a build (a zero-length fade ends at once).
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _cover());
      return;
    }
    if (mounted && !_covered) setState(() => _covered = true);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.failed) return widget.failedChild ?? const V3PhotoFailed();
    final image = widget.image;
    final fade = V3Motion.resolve(context, V3Motion.quick);
    return Stack(
      fit: StackFit.expand,
      children: [
        if (!_covered)
          KeyedSubtree(
            key: widget.loadingKey ?? const ValueKey('v3_photo_reveal_loading'),
            child: V3PhotoLoading(onDark: widget.onDark),
          ),
        if (image != null)
          Image(
            key: const ValueKey('v3_photo_reveal_image'),
            image: image,
            fit: widget.fit,
            alignment: widget.alignment,
            gaplessPlayback: true,
            semanticLabel: widget.semanticLabel,
            excludeFromSemantics: widget.excludeFromSemantics,
            frameBuilder: (context, child, frame, sync) {
              if (sync) {
                if (!_covered) _cover();
                return child;
              }
              final ready = frame != null;
              if (ready && fade == Duration.zero && !_covered) _cover();
              return AnimatedOpacity(
                opacity: ready ? 1 : 0,
                duration: fade,
                curve: V3Motion.easing,
                onEnd: ready ? _cover : null,
                child: child,
              );
            },
            // Will not decode: the quiet failed state in the same place.
            errorBuilder: (_, _, _) {
              if (!_covered) _cover();
              return widget.failedChild ?? const V3PhotoFailed();
            },
          ),
      ],
    );
  }
}
