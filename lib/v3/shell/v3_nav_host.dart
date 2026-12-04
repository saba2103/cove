part of 'v3_nav.dart';

/// A [V3Nav] that asks to be drawn for its route.
abstract interface class V3NavClaim {
  ModalRoute<Object?>? get route;
  V3NavPlace get selected;
}

/// Knows the app's routes (as a [NavigatorObserver]) and every [V3Nav] on
/// them, and decides where the one bar is drawn (V3.10a, finding 1):
/// - at rest, by the top route that has a bar, inside that route, so sheets
///   and dialogs still cover it and it stays last in reading order;
/// - while a bar route slides over (or off) another bar route, by
///   [V3NavHost] above the Navigator, so the bar neither moves nor doubles.
/// Pages without a bar (`hasBottomNav: false`) are not claims and keep
/// today's look.
class V3NavHostController extends NavigatorObserver with ChangeNotifier {
  final List<Route<Object?>> _routes = <Route<Object?>>[];
  final Map<V3NavClaim, bool> _claims = <V3NavClaim, bool>{};
  final Set<ModalRoute<Object?>> _listened = <ModalRoute<Object?>>{};
  bool _notifyQueued = false;
  bool _disposed = false;

  // --- Navigator events -----------------------------------------------------

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _routes.add(route);
    _changed();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute == null) return;
    final at = oldRoute == null ? -1 : _routes.indexOf(oldRoute);
    _routes.remove(newRoute);
    if (at < 0) {
      _routes.add(newRoute);
    } else {
      _routes.insert(at + 1, newRoute);
    }
    _changed();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _changed();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _changed();

  @override
  void didStartUserGesture(
    Route<dynamic> route,
    Route<dynamic>? previousRoute,
  ) => _changed();

  @override
  void didStopUserGesture() => _changed();

  // --- Claims ---------------------------------------------------------------

  void addClaim(V3NavClaim claim) {
    // A new claim counts from the next frame, so every bar built in this
    // frame decides from the same picture (no frame with zero bars).
    _claims[claim] = false;
    final route = claim.route;
    if (route != null && _listened.add(route)) {
      route.animation?.addStatusListener(_onStatus);
    }
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (_claims.containsKey(claim)) {
        _claims[claim] = true;
        _changed();
      }
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  void removeClaim(V3NavClaim claim) {
    if (_claims.remove(claim) == null) return;
    final route = claim.route;
    if (route != null && !_claims.keys.any((c) => c.route == route)) {
      _listened.remove(route);
      route.animation?.removeStatusListener(_onStatus);
    }
    _changed();
  }

  void claimChanged() => _changed();

  void _onStatus(AnimationStatus _) => _changed();

  void _changed() {
    if (_disposed) return;
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks) {
      if (_notifyQueued) return;
      _notifyQueued = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _notifyQueued = false;
        if (!_disposed) notifyListeners();
      });
      SchedulerBinding.instance.ensureVisualUpdate();
      return;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final route in _listened) {
      route.animation?.removeStatusListener(_onStatus);
    }
    super.dispose();
  }

  // --- The decision ---------------------------------------------------------

  static bool _moving(Route<Object?> route) {
    final status = route is ModalRoute<Object?> ? route.animation?.status : null;
    return status == AnimationStatus.forward ||
        status == AnimationStatus.reverse;
  }

  /// Routes still on screen, bottom first (popped routes stay while they
  /// slide out).
  List<Route<Object?>> _live() {
    _routes.removeWhere((r) => !r.isActive && !_moving(r));
    return _routes;
  }

  _V3NavPlan _plan({V3NavClaim? pending}) {
    final live = _live();
    bool hasClaim(Route<Object?> r) => _claims.entries.any(
          (e) => (e.value || identical(e.key, pending)) && e.key.route == r,
        ) ||
        (pending != null && pending.route == r);
    V3NavPlace selectedOn(Route<Object?> r) {
      V3NavPlace? place;
      for (final e in _claims.entries) {
        if ((e.value || identical(e.key, pending)) && e.key.route == r) {
          place = e.key.selected;
        }
      }
      return place ?? pending!.selected;
    }

    for (var i = live.length - 1; i >= 0; i--) {
      final top = live[i];
      if (!hasClaim(top)) continue;
      Route<Object?>? below;
      for (var j = i - 1; j >= 0; j--) {
        if (live[j].isActive) {
          below = live[j];
          break;
        }
      }
      final sliding = _moving(top) && below != null && hasClaim(below);
      final status = (top as ModalRoute<Object?>).animation?.status;
      final place = sliding && status == AnimationStatus.reverse
          ? selectedOn(below)
          : selectedOn(top);
      return _V3NavPlan(top: top, hostDraws: sliding, selected: place);
    }
    return const _V3NavPlan(top: null, hostDraws: false, selected: null);
  }

  /// Whether [claim] draws its bar inside its own route on this frame.
  bool drawsInRoute(V3NavClaim claim) {
    final route = claim.route;
    // Not on a route this observer saw (tests, or no observer): as before.
    if (route == null || !_routes.contains(route)) return true;
    final pending = _claims[claim] == true ? null : claim;
    final plan = _plan(pending: pending);
    return !plan.hostDraws && identical(plan.top, route);
  }

  _V3NavPlan get _current => _plan();

  /// For tests: whether the host draws the bar right now.
  @visibleForTesting
  bool get hostDrawsForTest => _current.hostDraws;
}

class _V3NavPlan {
  final Route<Object?>? top;
  final bool hostDraws;
  final V3NavPlace? selected;

  const _V3NavPlan({
    required this.top,
    required this.hostDraws,
    required this.selected,
  });
}

/// Sits above the app's Navigator (`MaterialApp.builder`) with its
/// [controller] in `navigatorObservers`. Draws the bar only while one bar
/// page slides over another; never takes taps and is not read out (the page's
/// own bar is the one people use and hear).
class V3NavHost extends StatelessWidget {
  final V3NavHostController controller;
  final Widget child;

  const V3NavHost({super.key, required this.controller, required this.child});

  static V3NavHostController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_V3NavHostScope>()
      ?.notifier;

  @override
  Widget build(BuildContext context) {
    return _V3NavHostScope(
      notifier: controller,
      child: Stack(
        fit: StackFit.expand,
        children: [
          child,
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              final plan = controller._current;
              final place = plan.selected;
              if (place == null) return const SizedBox.shrink();
              return Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: ExcludeSemantics(
                  child: IgnorePointer(
                    child: Visibility(
                      visible: plan.hostDraws,
                      maintainState: true,
                      maintainAnimation: true,
                      child: _V3NavBody(
                        key: V3NavHost.barKey,
                        selected: place,
                        onSelect: (_) {},
                        onAdd: () {},
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  static const ValueKey<String> barKey = ValueKey<String>('v3_nav_host_bar');
}

class _V3NavHostScope extends InheritedNotifier<V3NavHostController> {
  const _V3NavHostScope({required super.notifier, required super.child});
}
