import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import '../add/v3_inline_mono_text.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'v3_back_button.dart';
import 'v3_button.dart';
import 'v3_photo_loading.dart';

/// Reads one photo's bytes into memory (decrypting it); null when it cannot.
typedef V3PhotoLoader = Future<Uint8List?> Function();

/// The pixel box a picture is decoded into: [logical] at the screen's
/// density, times [zoom] for room to pinch in. A picture smaller than this
/// is never scaled up (`ResizeImage.allowUpscaling` is false), so a 12 MP
/// photo is decoded at the box, never at its full size (`V3.10f` item 3).
({int width, int height}) v3PhotoDecodeBox(Size logical, double devicePixelRatio, {double zoom = 1}) => (
  width: math.max(1, (logical.width * devicePixelRatio * zoom).round()),
  height: math.max(1, (logical.height * devicePixelRatio * zoom).round()),
);

/// [bytes] decoded no larger than [box], keeping the aspect ratio.
ImageProvider v3PhotoProvider(Uint8List bytes, ({int width, int height}) box) => ResizeImage(
  MemoryImage(bytes),
  width: box.width,
  height: box.height,
  policy: ResizeImagePolicy.fit,
  allowUpscaling: false,
);

/// "Can't open this file" (`V3.10f`, the prompt's words).
const String kV3PhotoCannotOpen = "Can't open this file";

/// Hides [child] while the app is not in front (the app switcher, another
/// app over it), so a decrypted picture does not sit in the switcher's
/// thumbnail. Best effort: it covers what Flutter draws before the system
/// takes its snapshot (`V3.10f` item 2).
class V3HiddenWhenAway extends StatefulWidget {
  final Widget child;
  final Color color;
  const V3HiddenWhenAway({super.key, required this.child, this.color = V3Colors.mist});

  @override
  State<V3HiddenWhenAway> createState() => _V3HiddenWhenAwayState();
}

class _V3HiddenWhenAwayState extends State<V3HiddenWhenAway> {
  late final AppLifecycleListener _listener;
  late bool _away = _isAway(WidgetsBinding.instance.lifecycleState);

  static bool _isAway(AppLifecycleState? s) => s != null && s != AppLifecycleState.resumed;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(
      onStateChange: (s) {
        if (mounted && _isAway(s) != _away) setState(() => _away = _isAway(s));
      },
    );
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: _away ? widget.color : Colors.transparent,
    // Kept alive (no second decrypt on return), but not painted.
    child: Offstage(offstage: _away, child: widget.child),
  );
}

/// A photo full screen (`V3.10f` items 1 and 2): Mood's photo and a photo
/// paper's pages. Fitted to the screen on ink; pinch to zoom and pan,
/// double tap to zoom; Close at the top left, swipe down or system back to
/// close. The bytes stay in memory only; there is no share button.
// NO-FRAME: the full-screen photo has no frame (built from the back pattern
// on an ink ground; "Page 1 of 3" from the paper viewer).
class V3PhotoViewerPage extends StatefulWidget {
  static const ValueKey<String> pageKey = ValueKey('v3_photo_viewer');
  static const ValueKey<String> closeKey = ValueKey('v3_photo_viewer_close');
  static const ValueKey<String> titleKey = ValueKey('v3_photo_viewer_title');
  static const ValueKey<String> counterKey = ValueKey('v3_photo_viewer_counter');
  static const ValueKey<String> errorKey = ValueKey('v3_photo_viewer_error');
  static const ValueKey<String> adjustKey = ValueKey('v3_photo_viewer_adjust');

  /// The Adjust button's word (`V3.11i`, the prompt's word).
  static const String adjustLabel = 'Adjust';
  static ValueKey<String> photoKey(int i) => ValueKey('v3_photo_viewer_photo_$i');

  /// The screen reader's words for the picture ("Photo, full screen. Close.").
  static const String photoLabel = 'Photo, full screen';

  final List<V3PhotoLoader> pages;
  final int initialPage;

  /// The paper's name; none for Mood.
  final String? title;

  /// The counter's word: "Page 1 of 3" for a paper, "Photo 1 of 3" for the
  /// Home photos (`V3.11e`).
  final String counterNoun;

  /// Adjust for the photo on screen (`V3.11i`, Home photos only); no button
  /// when null.
  final ValueChanged<int>? onAdjust;

  const V3PhotoViewerPage({
    super.key,
    required this.pages,
    this.initialPage = 0,
    this.title,
    this.counterNoun = 'Page',
    this.onAdjust,
  });

  static Future<void> push(
    BuildContext context, {
    required List<V3PhotoLoader> pages,
    int initialPage = 0,
    String? title,
    String counterNoun = 'Page',
    ValueChanged<int>? onAdjust,
  }) {
    final d = V3Motion.resolve(context, V3Motion.quick);
    return Navigator.of(context).push<void>(
      PageRouteBuilder<void>(
        transitionDuration: d,
        reverseTransitionDuration: d,
        pageBuilder: (_, _, _) => V3PhotoViewerPage(
          pages: pages,
          initialPage: initialPage,
          title: title,
          counterNoun: counterNoun,
          onAdjust: onAdjust,
        ),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      ),
    );
  }

  @override
  State<V3PhotoViewerPage> createState() => _V3PhotoViewerPageState();
}

class _V3PhotoViewerPageState extends State<V3PhotoViewerPage> {
  late final PageController _pages = PageController(initialPage: widget.initialPage);
  late int _index = widget.initialPage;
  bool _zoomed = false;
  double _drag = 0;
  bool _dragging = false;

  /// Past this far down (or a fling), a swipe closes the viewer.
  static const double _closeAfter = V3Size.illustrationSmall;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _close() => unawaited(Navigator.of(context).maybePop());

  void _dragEnd(DragEndDetails d) {
    if (_drag > _closeAfter || (d.primaryVelocity ?? 0) > V3Size.illustrationLarge * 4) {
      _close();
      return;
    }
    setState(() {
      _dragging = false;
      _drag = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.pages.length;
    final fade = 1 - (_drag / (V3Size.illustrationLarge * 2)).clamp(0.0, 0.6);
    final photos = PageView.builder(
      controller: _pages,
      physics: _zoomed || n < 2 ? const NeverScrollableScrollPhysics() : null,
      itemCount: n,
      onPageChanged: (i) => setState(() => _index = i),
      itemBuilder: (context, i) => _ZoomablePhoto(
        key: V3PhotoViewerPage.photoKey(i),
        load: widget.pages[i],
        onZoomed: (z) {
          if (z != _zoomed) setState(() => _zoomed = z);
        },
      ),
    );
    final title = widget.title;
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.4;
    final Widget? titleText = title == null
        ? null
        : Semantics(
            header: true,
            child: Text(
              title,
              key: V3PhotoViewerPage.titleKey,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: V3Text.pill.copyWith(color: V3Colors.paper),
            ),
          );
    final Widget? counter = n > 1
        ? V3InlineMonoText(
            key: V3PhotoViewerPage.counterKey,
            text: '${widget.counterNoun} ${_index + 1} of $n',
            proseStyle: V3Text.secondary.copyWith(color: V3Colors.paper),
            monoStyle: V3Text.monoRow.copyWith(fontWeight: FontWeight.w400, color: V3Colors.paper),
          )
        : null;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        key: V3PhotoViewerPage.pageKey,
        backgroundColor: Colors.transparent,
        body: ColoredBox(
          color: V3Colors.ink.withValues(alpha: fade),
          child: V3HiddenWhenAway(
            color: V3Colors.ink,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    // Swipe down to close, only while the photo is not zoomed
                    // (a zoomed photo pans instead).
                    onVerticalDragStart: _zoomed ? null : (_) => setState(() => _dragging = true),
                    onVerticalDragUpdate: _zoomed
                        ? null
                        : (d) => setState(() => _drag = math.max(0, _drag + d.delta.dy)),
                    onVerticalDragEnd: _zoomed ? null : _dragEnd,
                    child: AnimatedContainer(
                      duration: _dragging ? Duration.zero : V3Motion.resolve(context, V3Motion.quick),
                      curve: V3Motion.easing,
                      transform: Matrix4.translationValues(0, _drag, 0),
                      child: photos,
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: V3Space.pageMargin, vertical: V3Space.sm),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Transform.translate(
                            offset: const Offset(-V3Space.sm, 0),
                            child: V3BackButton(
                              key: V3PhotoViewerPage.closeKey,
                              label: 'Close',
                              color: V3Colors.paper,
                              onTap: _close,
                            ),
                          ),
                          const SizedBox(width: V3Space.xs),
                          Expanded(
                            // Large text (V3.10i): the counter drops under the
                            // title so the title keeps the width.
                            child: largeText
                                ? Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [?titleText, ?counter],
                                  )
                                : (titleText ?? const SizedBox.shrink()),
                          ),
                          if (!largeText && counter != null) ...[
                            const SizedBox(width: V3Space.sm),
                            counter,
                          ],
                          if (widget.onAdjust != null) ...[
                            const SizedBox(width: V3Space.xs),
                            V3Button.quiet(
                              key: V3PhotoViewerPage.adjustKey,
                              label: V3PhotoViewerPage.adjustLabel,
                              foregroundColor: V3Colors.paper,
                              onPressed: () => widget.onAdjust!(_index),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One photo: decrypted once, decoded at the screen's size (twice over, for
/// zoom), released when it leaves.
class _ZoomablePhoto extends StatefulWidget {
  final V3PhotoLoader load;
  final ValueChanged<bool> onZoomed;
  const _ZoomablePhoto({super.key, required this.load, required this.onZoomed});

  @override
  State<_ZoomablePhoto> createState() => _ZoomablePhotoState();
}

class _ZoomablePhotoState extends State<_ZoomablePhoto> with SingleTickerProviderStateMixin {
  static const double _maxScale = 4;
  static const double _doubleTapScale = 2.5;

  final TransformationController _transform = TransformationController();
  late final AnimationController _anim;
  Matrix4Tween? _tween;
  late final Future<Uint8List?> _bytes = widget.load();
  ImageProvider? _image;
  Offset? _tapAt;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(vsync: this, duration: V3Motion.chart)
      ..addListener(() => _transform.value = _tween?.evaluate(_anim) ?? _transform.value);
    _transform.addListener(_report);
  }

  bool _zoomed = false;

  void _report() {
    final z = _transform.value.getMaxScaleOnAxis() > 1.01;
    if (z == _zoomed) return;
    setState(() => _zoomed = z);
    widget.onZoomed(z);
  }

  @override
  void dispose() {
    _transform.removeListener(_report);
    _transform.dispose();
    _anim.dispose();
    unawaited(_image?.evict());
    super.dispose();
  }

  void _toggleZoom() {
    final zoomed = _transform.value.getMaxScaleOnAxis() > 1.01;
    final at = _tapAt ?? Offset.zero;
    final target = zoomed
        ? Matrix4.identity()
        : (Matrix4.identity()
            ..translateByDouble(-at.dx * (_doubleTapScale - 1), -at.dy * (_doubleTapScale - 1), 0, 1)
            ..scaleByDouble(_doubleTapScale, _doubleTapScale, 1, 1));
    if (MediaQuery.disableAnimationsOf(context)) {
      _transform.value = target;
      return;
    }
    _tween = Matrix4Tween(begin: _transform.value, end: target);
    unawaited(_anim.forward(from: 0));
  }

  /// The same loader while the bytes decrypt and while they decode (`V3.11f`).
  final GlobalKey _reveal = GlobalKey();

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
    future: _bytes,
    builder: (context, snap) {
      if (snap.connectionState != ConnectionState.done) {
        // Still decrypting: the calm loader on ink (V3.11f), still with Reduce Motion.
        return V3PhotoReveal(key: _reveal, image: null, onDark: true);
      }
      final bytes = snap.data;
      if (bytes == null) return const _CannotOpen();
      final size = MediaQuery.sizeOf(context);
      _image ??= v3PhotoProvider(bytes, v3PhotoDecodeBox(size, MediaQuery.devicePixelRatioOf(context), zoom: 2));
      return Semantics(
        image: true,
        label: V3PhotoViewerPage.photoLabel,
        child: GestureDetector(
          onDoubleTapDown: (d) => _tapAt = d.localPosition,
          onDoubleTap: _toggleZoom,
          child: InteractiveViewer(
            transformationController: _transform,
            maxScale: _maxScale,
            // Not zoomed: one finger swipes pages or closes; pinch still zooms.
            panEnabled: _zoomed,
            child: SizedBox.expand(
              child: V3PhotoReveal(
                key: _reveal,
                image: _image,
                fit: BoxFit.contain,
                onDark: true,
                failedChild: const _CannotOpen(),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _CannotOpen extends StatelessWidget {
  const _CannotOpen();

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(V3Space.pageMargin),
      child: Text(
        kV3PhotoCannotOpen,
        key: V3PhotoViewerPage.errorKey,
        textAlign: TextAlign.center,
        style: V3Text.secondary.copyWith(color: V3Colors.paper),
      ),
    ),
  );
}
