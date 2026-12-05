// V3.10a: counts the bottom bars a person can see on one frame.
//
// A bar counts when it is on stage (not in an offstage route or a hidden
// Visibility), painted (no opacity of 0 above it), on screen, and not fully
// under an opaque page route drawn above its own route.
import 'package:clock/clock.dart';
import 'package:cove/v3/shell/v3_shell.dart';
import 'package:cove/v3/theme/v3_tokens.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../golden/golden_harness.dart' show buildV3GoldenTheme;

/// Keeps every route in push order, including ones sliding out.
class RouteRecorder extends NavigatorObserver {
  final List<Route<Object?>> routes = <Route<Object?>>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      routes.add(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute == null) return;
    final at = oldRoute == null ? -1 : routes.indexOf(oldRoute);
    if (at < 0) {
      routes.add(newRoute);
    } else {
      routes.insert(at + 1, newRoute);
    }
  }
}

/// The shell's bar, as `V3Shell` lays it out, over a scrolled page.
class StandInShell extends StatelessWidget {
  static const Key key0 = ValueKey<String>('stand_in_shell');
  final V3NavPlace selected;
  const StandInShell({super.key, this.selected = V3NavPlace.more});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: key0,
      backgroundColor: V3Colors.bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          ListView(children: const [SizedBox(height: 2000)]),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: V3Nav(selected: selected, onSelect: (_) {}, onAdd: () {}),
          ),
        ],
      ),
    );
  }
}

/// Wraps the whole app so a test can read its pixels.
const Key kAppBoundaryKey = ValueKey<String>('one_bar_app_boundary');

class OneBarApp {
  final RouteRecorder recorder = RouteRecorder();
  final V3NavHostController host = V3NavHostController();
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  NavigatorState get navigator => navigatorKey.currentState!;
}

/// Pumps the stand-in shell under a [V3NavHost] (or without one when
/// [withHost] is false: the app before V3.10a).
Future<OneBarApp> pumpOneBarApp(
  WidgetTester tester, {
  List<Override> overrides = const [],
  bool withHost = true,
  bool reduceMotion = false,
  Size size = const Size(393, 852),
  TextScaler textScaler = TextScaler.noScaling,
  EdgeInsets insets = const EdgeInsets.only(top: 24, bottom: 16),
  Widget home = const StandInShell(),
}) async {
  final app = OneBarApp();
  addTearDown(app.host.dispose);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepaintBoundary(
      key: kAppBoundaryKey,
      child: ProviderScope(
        key: UniqueKey(),
        overrides: overrides,
        child: MediaQuery(
          data: MediaQueryData(
            size: size,
            padding: insets,
            viewPadding: insets,
            disableAnimations: reduceMotion,
            textScaler: textScaler,
          ),
          child: MaterialApp(
            navigatorKey: app.navigatorKey,
            debugShowCheckedModeBanner: false,
            theme: buildV3GoldenTheme(),
            navigatorObservers: [app.recorder, if (withHost) app.host],
            builder: (context, child) {
              final inner = MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  size: size,
                  padding: insets,
                  viewPadding: insets,
                  disableAnimations: reduceMotion,
                  textScaler: textScaler,
                ),
                child: child!,
              );
              return withHost
                  ? V3NavHost(controller: app.host, child: inner)
                  : inner;
            },
            home: home,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return app;
}

bool _painted(RenderObject box) {
  RenderObject? node = box;
  while (node != null) {
    if (node is RenderOpacity && node.opacity == 0) return false;
    if (node is RenderAnimatedOpacity && node.opacity.value == 0) return false;
    node = node.parent;
  }
  return true;
}

double _opacityAbove(RenderObject box) {
  var o = 1.0;
  RenderObject? node = box;
  while (node != null) {
    if (node is RenderOpacity) o *= node.opacity;
    if (node is RenderAnimatedOpacity) o *= node.opacity.value;
    node = node.parent;
  }
  return o;
}

Rect _globalRect(RenderBox box) =>
    MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);

bool _isUnder(Element el, BuildContext? ancestor) {
  if (ancestor == null) return false;
  var found = false;
  el.visitAncestorElements((a) {
    if (identical(a, ancestor)) {
      found = true;
      return false;
    }
    return true;
  });
  return found;
}

/// Whether [route]'s page was drawn on the last frame (the finder skips
/// offstage overlay entries; `route.offstage` is already reset by then).
bool _onStage(ModalRoute<Object?> route) {
  final ctx = route.subtreeContext;
  if (ctx == null) return false;
  return find
      .byElementPredicate((e) => identical(e, ctx))
      .evaluate()
      .isNotEmpty;
}

/// The bars a person sees right now.
int visibleBars(WidgetTester tester, OneBarApp app) {
  final view = tester.view;
  final screen = Offset.zero & (view.physicalSize / view.devicePixelRatio);
  final routes = app.recorder.routes
      .whereType<ModalRoute<Object?>>()
      .where((r) => r.isActive || (r.animation?.isAnimating ?? false))
      .toList();
  var count = 0;
  for (final el in find.byKey(V3Nav.barKey).evaluate()) {
    final box = el.renderObject;
    if (box is! RenderBox || !box.attached || !box.hasSize) continue;
    if (!_painted(box)) continue;
    final rect = _globalRect(box);
    final onScreen = rect.intersect(screen);
    if (onScreen.width <= 0.5 || onScreen.height <= 0.5) continue;
    final own = routes.indexWhere((r) => _isUnder(el, r.subtreeContext));
    var covered = false;
    if (own >= 0) {
      for (final above in routes.skip(own + 1)) {
        // A route built offstage (a push's first frame, for heroes) is not
        // painted, so it covers nothing.
        if (above is! PageRoute<Object?> || !above.opaque || !_onStage(above)) {
          continue;
        }
        final page = above.subtreeContext?.findRenderObject();
        if (page is! RenderBox || !page.attached || !page.hasSize) continue;
        if (_opacityAbove(page) < 1.0) continue;
        if (_globalRect(page).inflate(0.5).contains(onScreen.topLeft) &&
            _globalRect(page).inflate(0.5).contains(onScreen.bottomRight)) {
          covered = true;
          break;
        }
      }
    }
    if (!covered) count++;
  }
  return count;
}

/// V3.11a: every label in every bar (page bars and the host's) painted with a
/// text decoration, as `label: decoration (style)`, plus how many labels were
/// looked at. A bar with no Material above it gets Flutter's underlined
/// fallback style.
(Set<String>, int) decoratedBarText() {
  final stray = <String>{};
  var seen = 0;
  final texts = find.descendant(
    of: find.byKey(V3Nav.barKey, skipOffstage: false),
    matching: find.byType(Text, skipOffstage: false),
  );
  for (final e in texts.evaluate()) {
    final text = e.widget as Text;
    final style = DefaultTextStyle.of(e).style.merge(text.style);
    seen++;
    final d = style.decoration ?? TextDecoration.none;
    if (d != TextDecoration.none) {
      stray.add('${text.data}: $d (${style.debugLabel})');
    }
  }
  return (stray, seen);
}

/// Pumps frame by frame (16 ms) until nothing moves, returning the bar count
/// of every frame. [onFrame] runs after each frame.
Future<List<int>> pumpFrames(
  WidgetTester tester,
  OneBarApp app, {
  int maxFrames = 90,
  VoidCallback? onFrame,
}) async {
  final counts = <int>[];
  for (var i = 0; i < maxFrames; i++) {
    await tester.pump(const Duration(milliseconds: 16));
    counts.add(visibleBars(tester, app));
    onFrame?.call();
    if (!tester.binding.hasScheduledFrame) break;
  }
  return counts;
}

/// The route the app uses for a pushed v3 page.
Route<void> v3PageRoute(Widget page, {required bool reduceMotion}) =>
    reduceMotion
    ? PageRouteBuilder<void>(
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, _, _) => page,
      )
    : CupertinoPageRoute<void>(builder: (_) => page);

/// What one walk saw.
class BarWalk {
  final List<int> push;
  final List<int> pop;
  final List<int> swipe;
  final bool pageHasBar;

  /// Bar labels drawn with a text decoration on any frame (V3.11a).
  final Set<String> decorated;

  /// Bar labels checked for a decoration across all frames.
  final int labelsChecked;

  const BarWalk(
    this.push,
    this.pop,
    this.swipe,
    this.pageHasBar, {
    this.decorated = const {},
    this.labelsChecked = 0,
  });

  int get most => [...push, ...pop, ...swipe].fold(0, (a, b) => a > b ? a : b);
  int get fewest =>
      [...push, ...pop, ...swipe].fold(99, (a, b) => a < b ? a : b);
}

/// Pushes [page] over the stand-in shell, pops it, pushes it again and swipes
/// it back from the left edge, counting the bars on every frame.
Future<BarWalk> walkPage(
  WidgetTester tester,
  OneBarApp app,
  Widget Function() page, {
  Clock? clock,
  bool reduceMotion = false,
  bool swipe = true,
}) async {
  Future<T> run<T>(Future<T> Function() body) =>
      clock == null ? body() : withClock(clock, body);
  return run(() async {
    final decorated = <String>{};
    var labelsChecked = 0;
    void check() {
      final (stray, seen) = decoratedBarText();
      decorated.addAll(stray);
      labelsChecked += seen;
    }

    app.navigator.push(v3PageRoute(page(), reduceMotion: reduceMotion));
    final push = await pumpFrames(tester, app, onFrame: check);
    await tester.pumpAndSettle();
    final top = app.recorder.routes.last as ModalRoute<Object?>;
    final hasBar = find
        .byKey(V3Nav.barKey)
        .evaluate()
        .any((e) => _isUnder(e, top.subtreeContext));
    app.navigator.pop();
    final pop = await pumpFrames(tester, app, onFrame: check);
    await tester.pumpAndSettle();
    var swiped = <int>[];
    if (swipe && !reduceMotion) {
      app.navigator.push(v3PageRoute(page(), reduceMotion: false));
      await tester.pumpAndSettle();
      final h = tester.view.physicalSize.height / tester.view.devicePixelRatio;
      final w = tester.view.physicalSize.width / tester.view.devicePixelRatio;
      final gesture = await tester.startGesture(Offset(4, h / 2));
      for (var x = 0.0; x < w * 0.7; x += 24) {
        await gesture.moveBy(const Offset(24, 0));
        await tester.pump(const Duration(milliseconds: 16));
        swiped.add(visibleBars(tester, app));
        check();
      }
      await gesture.up();
      swiped = [...swiped, ...await pumpFrames(tester, app, onFrame: check)];
      await tester.pumpAndSettle();
      // A swipe that did not take (a page that blocks it) pops here.
      if (app.navigator.canPop()) {
        app.navigator.pop();
        await tester.pumpAndSettle();
      }
    }
    return BarWalk(
      push,
      pop,
      swiped,
      hasBar,
      decorated: decorated,
      labelsChecked: labelsChecked,
    );
  });
}
