import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/shape/cove_shape.dart';
import '../../theme/v3_tokens.dart';
import '../../widgets/v3_photo_loading.dart';
import '../home_photo_focus.dart';
import '../v3_home_photo_controller.dart';

/// Greyscale, as Home draws every photo (`486:11273`).
const ColorFilter kV3HomePhotoGrayscale = ColorFilter.matrix(<double>[
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0, 0, 0, 1, 0,
]);

/// One Home photo, greyscale, cover-fitted. Until the picture has decoded
/// it shows the calm loader ([V3PhotoReveal], `V3.11f`), never a half-drawn
/// photo; one that will not open shows [failedChild] (the still mark by
/// default).
///
/// Every crop of a Home photo is this widget (`V3.11i`): the cut follows
/// [focus] through [homePhotoAlignment]. No focus, or the centre, draws
/// exactly as before.
class V3HomePhotoImage extends StatelessWidget {
  final ImageProvider image;
  final Widget? failedChild;
  final HomePhotoFocus? focus;
  const V3HomePhotoImage({super.key, required this.image, this.failedChild, this.focus});

  @override
  Widget build(BuildContext context) {
    final f = focus;
    Widget reveal(Alignment a) => V3PhotoReveal(
      image: image,
      alignment: a,
      failedChild: failedChild ?? const V3HomePhotoPlaceholder(),
    );
    return ColorFiltered(
      colorFilter: kV3HomePhotoGrayscale,
      child: f == null || f.isCentre
          ? reveal(Alignment.center)
          : _FocusedPhoto(image: image, focus: f, builder: reveal),
    );
  }
}

/// Reads the picture's size (from the shared image cache) and the box, then
/// draws [builder] with the alignment that puts [focus] in view.
class _FocusedPhoto extends StatefulWidget {
  final ImageProvider image;
  final HomePhotoFocus focus;
  final Widget Function(Alignment) builder;
  const _FocusedPhoto({required this.image, required this.focus, required this.builder});

  @override
  State<_FocusedPhoto> createState() => _FocusedPhotoState();
}

class _FocusedPhotoState extends State<_FocusedPhoto> {
  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener(_onImage, onError: (_, _) {});
  Size? _size;

  void _onImage(ImageInfo info, bool _) {
    final s = Size(info.image.width.toDouble(), info.image.height.toDouble());
    info.dispose();
    if (mounted && s != _size) setState(() => _size = s);
  }

  void _resolve() {
    final next = widget.image.resolve(createLocalImageConfiguration(context));
    if (next.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = next..addListener(_listener);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(_FocusedPhoto old) {
    super.didUpdateWidget(old);
    if (old.image != widget.image) _resolve();
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final image = _size;
      final a = image == null || !box.hasBoundedWidth || !box.hasBoundedHeight
          ? Alignment.center
          : homePhotoAlignment(image, box.biggest, widget.focus);
      return widget.builder(a);
    },
  );
}

/// The still picture mark on mist: a photo that will not open, or one
/// still arriving.
class V3HomePhotoPlaceholder extends StatelessWidget {
  final String? label;
  const V3HomePhotoPlaceholder({super.key, this.label});

  @override
  Widget build(BuildContext context) => const V3PhotoFailed();
}

/// Home's photos as a carousel (`V3.11e`, Saba's finding 21): two or more
/// photos slide one to the next on their own and by swipe, in the photo
/// tile's own box.
///
/// - A slide every [interval], [slide] long (PROPOSED).
/// - Paused while a finger is on it, and for [afterSwipe] after a swipe.
/// - Stopped while Home is not the page on top, while the app is in the
///   background, with Reduce Motion on, and while a screen reader runs (so
///   it never moves the reader's place). Then it is swipe only.
/// - A screen reader hears "Photo 2 of 5" and can move with the adjust and
///   scroll actions.
// NO-FRAME: the page dots over the photo (built from the paper preview's dots).
class V3HomePhotoCarousel extends StatefulWidget {
  static const ValueKey<String> carouselKey = ValueKey<String>('v3_home_photo_carousel');
  static const ValueKey<String> dotsKey = ValueKey<String>('v3_home_photo_dots');
  static ValueKey<String> slideKey(int i) => ValueKey<String>('v3_home_photo_slide_$i');

  /// PROPOSED (`V3.11e`): time on each photo.
  static const Duration interval = Duration(seconds: 5);

  /// PROPOSED (`V3.11e`): one calm slide.
  static const Duration slide = Duration(milliseconds: 400);

  /// Quiet time after a swipe by hand.
  static const Duration afterSwipe = Duration(seconds: 8);

  /// The screen reader's words for photo [i] of [n].
  static String label(int i, int n) => 'Photo ${i + 1} of $n';

  final V3HomePhotoState state;
  final double height;
  final VoidCallback onOpen;

  const V3HomePhotoCarousel({
    super.key,
    required this.state,
    required this.height,
    required this.onOpen,
  });

  @override
  State<V3HomePhotoCarousel> createState() => _V3HomePhotoCarouselState();
}

class _V3HomePhotoCarouselState extends State<V3HomePhotoCarousel> {
  /// Laps before and after, so the last photo slides on to the first.
  static const int _laps = 1000;

  late int _n = widget.state.photos.length;
  late final PageController _pages = PageController(initialPage: _n * _laps);
  late final AppLifecycleListener _lifecycle;
  int _index = 0;
  Timer? _timer;
  bool _touching = false;
  bool _swiped = false;
  bool _away = _isAway(WidgetsBinding.instance.lifecycleState);
  bool _allowed = false;

  static bool _isAway(AppLifecycleState? s) => s != null && s != AppLifecycleState.resumed;

  bool get _canRun => mounted && _n > 1 && _allowed && !_away && !_touching;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onStateChange: (s) {
        final away = _isAway(s);
        if (away == _away) return;
        _away = away;
        _schedule();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final allowed = !MediaQuery.disableAnimationsOf(context) &&
        !MediaQuery.accessibleNavigationOf(context) &&
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    if (allowed == _allowed && (_timer != null || !allowed)) return;
    _allowed = allowed;
    _schedule();
  }

  @override
  void didUpdateWidget(V3HomePhotoCarousel old) {
    super.didUpdateWidget(old);
    final n = widget.state.photos.length;
    if (n == _n) return;
    // Keep the same photo in view when one arrives or goes.
    final id = _index < old.state.photos.length ? old.state.photos[_index].id : null;
    final keep = widget.state.photos.indexWhere((p) => p.id == id);
    _n = n;
    _index = keep < 0 ? _index.clamp(0, n - 1) : keep;
    if (_pages.hasClients) _pages.jumpToPage(n * _laps + _index);
    _schedule();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    _pages.dispose();
    super.dispose();
  }

  void _schedule([Duration wait = V3HomePhotoCarousel.interval]) {
    _timer?.cancel();
    _timer = _canRun ? Timer(wait, _advance) : null;
  }

  void _advance() {
    _timer = null;
    if (!_canRun || !_pages.hasClients) return;
    unawaited(_pages.nextPage(duration: V3HomePhotoCarousel.slide, curve: V3Motion.easing));
    _schedule();
  }

  /// A move by hand (swipe or screen reader): then quiet for a while.
  void _step(int by) {
    if (!_pages.hasClients) return;
    final page = (_pages.page ?? _pages.initialPage.toDouble()).round() + by;
    final d = V3Motion.resolve(context, V3Motion.chart);
    if (d == Duration.zero) {
      _pages.jumpToPage(page);
    } else {
      unawaited(_pages.animateToPage(page, duration: d, curve: V3Motion.easing));
    }
    _schedule(V3HomePhotoCarousel.afterSwipe);
  }

  bool _onScroll(ScrollNotification n) {
    if (n is ScrollStartNotification && n.dragDetails != null) _swiped = true;
    if (n is ScrollEndNotification && _swiped) {
      _swiped = false;
      _schedule(V3HomePhotoCarousel.afterSwipe);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final n = _n;
    final i = _index.clamp(0, n - 1);
    return Semantics(
      key: V3HomePhotoCarousel.carouselKey,
      container: true,
      button: true,
      image: true,
      label: V3HomePhotoCarousel.label(i, n),
      onTap: widget.onOpen,
      onIncrease: () => _step(1),
      onDecrease: () => _step(-1),
      onScrollLeft: () => _step(1),
      onScrollRight: () => _step(-1),
      excludeSemantics: true,
      child: Listener(
        onPointerDown: (_) {
          _touching = true;
          _schedule();
        },
        onPointerUp: (_) => _release(),
        onPointerCancel: (_) => _release(),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onOpen,
          child: SizedBox(
            height: widget.height,
            child: CoveShape.clip(
              V3Radius.card,
              Stack(
                fit: StackFit.expand,
                children: [
                  NotificationListener<ScrollNotification>(
                    onNotification: _onScroll,
                    child: PageView.builder(
                      controller: _pages,
                      onPageChanged: (p) => setState(() => _index = p % _n),
                      itemBuilder: (context, p) {
                        final k = p % _n;
                        return V3HomePhotoImage(
                          key: V3HomePhotoCarousel.slideKey(k),
                          image: widget.state.imageFor(k),
                          focus: widget.state.focusFor(k),
                        );
                      },
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: V3Space.sm,
                    child: Center(
                      child: FittedBox(fit: BoxFit.scaleDown, child: _Dots(count: n, index: i)),
                    ),
                  ),
                ],
              ),
              smoothing: V3Radius.smoothing,
            ),
          ),
        ),
      ),
    );
  }

  void _release() {
    _touching = false;
    // A swipe sets its own quiet time when it settles.
    if (!_swiped) _schedule();
  }
}

/// Small dots, as on a paper's preview, on a soft ink pill so they read
/// over any photo.
class _Dots extends StatelessWidget {
  final int count;
  final int index;
  const _Dots({required this.count, required this.index});

  @override
  Widget build(BuildContext context) {
    // Up to 12 dots fit the half tile at 320 wide.
    final dot = count > 6 ? V3Space.navPadding : V3Space.sm;
    return ExcludeSemantics(
    child: DecoratedBox(
      decoration: CoveShape.decoration(
        V3Radius.pill,
        color: V3Colors.ink.withValues(alpha: 0.32),
        smoothing: V3Radius.smoothing,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: V3Space.xs, vertical: V3Space.xs),
        child: Row(
          key: V3HomePhotoCarousel.dotsKey,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < count; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: V3Space.xxs),
                child: AnimatedContainer(
                  duration: V3Motion.resolve(context, V3Motion.quick),
                  width: dot,
                  height: dot,
                  decoration: CoveShape.decoration(
                    V3Radius.pill,
                    color: i == index ? V3Colors.paper : V3Colors.paper.withValues(alpha: 0.45),
                    smoothing: V3Radius.smoothing,
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
  }
}
