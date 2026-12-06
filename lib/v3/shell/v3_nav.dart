import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/widgets/cove_max_width.dart';
import '../brand/cove_logo.dart';
import '../launch/v3_launch_handoff.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_icons.dart';

part 'v3_nav_host.dart';

/// Fixed destinations in [V3Nav] (`486:7996` inside `Components` `486:7974`).
enum V3NavPlace {
  home('Home', V3IconKey.home),
  money('Money', V3IconKey.money),
  time('Time', V3IconKey.clock),
  more('More', V3IconKey.more);

  final String label;
  final V3IconKey icon;

  const V3NavPlace(this.label, this.icon);
}

/// Floating bottom navigation bar + detached burnt Add button for Cove v3
/// (Figma `486:7996`: `Active=Home` `486:7997`, `Active=Money` `486:8016`,
/// `Active=Time` `486:8035`, `Active=More` `486:8054`).
///
/// - **White pill bar**: `64dp` ([V3Size.navBarHeight]), radius `32dp`
///   ([V3Radius.navBar]), `6dp` ([V3Space.navPadding]) inner padding, and
///   [V3Shadow.bar]. Contains `Home`, `Money`, `Time`, `More`.
/// - **Active indicator**: `52dp` ([V3Size.navIndicatorHeight]) black
///   ([V3Colors.ink]) pill (`r26` [V3Radius.navIndicator]) showing the `22dp`
///   white icon + `15dp` SemiBold white label ([V3Text.pill]); inactive places
///   show `22dp` ([V3Size.navIcon]) ink icons only. On ultra-narrow cover
///   screens (`< 360dp`, e.g. `320dp`) or large text scales where showing the
///   label would compress inactive targets below `48dp`, collapses cleanly to
///   a `52×52dp` black circle so all four places maintain `>= 48×48dp` targets.
/// - **Detached Add circle**: separate `64dp` ([V3Size.addButton]) burnt
///   ([V3Colors.burnt]) circle to the right (`12dp` [V3Space.gridGap] gap) with
///   [V3Shadow.addButton] and `plus.svg` (`24dp` [V3Size.fabIcon]) recoloured
///   to [V3Colors.paper].
/// - **Motion**: `200ms` ([V3Motion.navIndicator], [V3Motion.easing]) glide
///   between places; snaps immediately with zero animation under Reduce Motion.
class V3Nav extends StatefulWidget {
  static const ValueKey<String> barKey = ValueKey<String>('v3_nav_bar');
  static const ValueKey<String> indicatorKey =
      ValueKey<String>('v3_nav_indicator');
  static const ValueKey<String> addKey = ValueKey<String>('v3_nav_add');
  static const ValueKey<String> homeLoopKey =
      ValueKey<String>('v3_nav_home_loop');

  /// The Home place draws the loop (07), not [V3IconKey.home].
  static const double homeLoopWidth = 21;
  static const double homeLoopOutline = 0.22;

  static ValueKey<String> placeKey(V3NavPlace place) =>
      ValueKey<String>('v3_nav_place_${place.name}');

  static ValueKey<String> labelKey(V3NavPlace place) =>
      ValueKey<String>('v3_nav_label_${place.name}');

  final V3NavPlace selected;
  final ValueChanged<V3NavPlace> onSelect;
  final VoidCallback onAdd;

  /// Whether to apply the standard `20dp` ([V3Space.pageMargin]) horizontal and
  /// safe-area-aware bottom margin plus [CoveMaxWidth] centring.
  final bool includeMargins;

  const V3Nav({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.onAdd,
    this.includeMargins = true,
  });

  @override
  State<V3Nav> createState() => _V3NavState();
}

/// One bar on screen (V3.10a). Under a [V3NavHost] every [V3Nav] is a claim
/// for its route: at rest only the top claim draws; while one bar page slides
/// over another the host draws the bar above the Navigator instead, so it
/// never slides, doubles or flashes. Without a host it draws as before.
class _V3NavState extends State<V3Nav> implements V3NavClaim {
  V3NavHostController? _host;
  ModalRoute<Object?>? _route;

  @override
  ModalRoute<Object?>? get route => _route;

  @override
  V3NavPlace get selected => widget.selected;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final host = V3NavHost.maybeOf(context);
    final route = ModalRoute.of(context);
    if (!identical(host, _host) || !identical(route, _route)) {
      _host?.removeClaim(this);
      _host = host;
      _route = route;
      if (route != null) host?.addClaim(this);
    }
  }

  @override
  void didUpdateWidget(covariant V3Nav oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) _host?.claimChanged();
  }

  @override
  void dispose() {
    _host?.removeClaim(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bar = _V3NavBody(
      selected: widget.selected,
      onSelect: widget.onSelect,
      onAdd: widget.onAdd,
      includeMargins: widget.includeMargins,
    );
    final host = _host;
    final visible = host == null || host.drawsInRoute(this);
    // Offstage keeps the bar's state, and when shown paints it exactly as
    // before (no extra layer); when hidden it takes no taps and is not read.
    return Offstage(
      offstage: !visible,
      // V3.12e: after a cold open the bar rises in after Home's widgets.
      child: V3LaunchRise.nav(child: bar),
    );
  }
}

/// The bar itself: pill, indicator and Add circle. Both the in-route bar and
/// [V3NavHost]'s bar are built from this, inside the same see-through
/// [Material], so their labels get the same text style wherever the bar is
/// drawn (V3.11a: the host sits above the Navigator, where there is no
/// Material and text takes Flutter's underlined fallback style).
class _V3NavBody extends StatelessWidget {
  final V3NavPlace selected;
  final ValueChanged<V3NavPlace> onSelect;
  final VoidCallback onAdd;
  final bool includeMargins;

  const _V3NavBody({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.onAdd,
    this.includeMargins = true,
  });

  @override
  Widget build(BuildContext context) => Material(
        type: MaterialType.transparency,
        child: _bar(context),
      );

  Widget _bar(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion ? Duration.zero : V3Motion.navIndicator;
    final textScaler = MediaQuery.textScalerOf(context);
    final boldText = MediaQuery.boldTextOf(context);
    final textDirection = Directionality.of(context);

    final row = SizedBox(
      height: V3Size.navBarHeight,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: _V3NavPillBar(
              selected: selected,
              onSelect: onSelect,
              duration: duration,
              textScaler: textScaler,
              boldText: boldText,
              textDirection: textDirection,
            ),
          ),
          const SizedBox(width: V3Space.gridGap),
          _V3AddCircleButton(onAdd: onAdd),
        ],
      ),
    );

    if (!includeMargins) {
      return row;
    }

    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(
        left: V3Space.pageMargin,
        right: V3Space.pageMargin,
        bottom: V3Space.pageMargin + bottomInset,
      ),
      child: Center(
        heightFactor: 1.0,
        child: ConstrainedBox(
          constraints: CoveMaxWidth.constraintsFor(context),
          child: row,
        ),
      ),
    );
  }
}

class _V3NavPillBar extends StatelessWidget {
  final V3NavPlace selected;
  final ValueChanged<V3NavPlace> onSelect;
  final Duration duration;
  final TextScaler textScaler;
  final bool boldText;
  final TextDirection textDirection;

  const _V3NavPillBar({
    required this.selected,
    required this.onSelect,
    required this.duration,
    required this.textScaler,
    required this.boldText,
    required this.textDirection,
  });

  double _measureActiveLabelWidth(V3NavPlace place) {
    final tp = TextPainter(
      text: TextSpan(
        text: place.label,
        style: V3Text.pill.withBoldText(boldText),
      ),
      textDirection: textDirection,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    return tp.width;
  }

  @override
  Widget build(BuildContext context) {
    // Use smoothing 0.0 on full-stadium r=H/2 pills so the 52dp r26 black pill
    // sits concentrically inside the 64dp r32 white pill with a uniform 6dp moat.
    final barDecoration = CoveShape.decoration(
      V3Radius.navBar,
      color: V3Colors.paper,
      shadows: V3Shadow.bar,
      smoothing: 0.0,
    );
    final indicatorDecoration = CoveShape.decoration(
      V3Radius.navIndicator,
      color: V3Colors.ink,
      smoothing: 0.0,
    );

    return DecoratedBox(
      key: V3Nav.barKey,
      decoration: barDecoration,
      child: SizedBox(
        height: V3Size.navBarHeight,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final barWidth = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : (V3Size.contentDesignWidth -
                    V3Space.gridGap -
                    V3Size.addButton);

            const places = V3NavPlace.values;
            final selectedIndex = places.indexOf(selected);
            const pad = V3Space.navPadding; // 6dp
            const tabGap = V3Space.xxs; // 2dp (Figma 486:7998 gap-[2px])
            final innerW = math.max(0.0, barWidth - pad * 2.0);

            // Figma 486:8000 uses 8dp icon-label gap on Home and 6dp on Money/Time/More,
            // with 16dp left padding and 18dp right padding inside the 52dp pill.
            final iconLabelGap = selected == V3NavPlace.home
                ? V3Space.sm
                : V3Space.navPadding;
            final labelWidth = _measureActiveLabelWidth(selected);
            final desiredActiveVisualW = V3Space.md +
                V3Size.navIcon +
                iconLabelGap +
                labelWidth +
                V3Space.toastHorizontal;

            // Show the active label whenever the remaining bar width keeps
            // every inactive place's hit target >= 48dp (V3Size.minTapTarget).
            const minInactiveVisualForHit =
                V3Size.minTapTarget - tabGap; // 46dp visual + 2dp gap = 48dp hit
            final maxLabelledActiveVisualW =
                innerW - 3.0 * tabGap - 3.0 * minInactiveVisualForHit;
            final showLabel =
                desiredActiveVisualW <= maxLabelledActiveVisualW;

            final hitLefts = List<double>.filled(places.length, 0.0);
            final hitWidths = List<double>.filled(places.length, 0.0);
            final visCenters = List<double>.filled(places.length, 0.0);
            double indicatorLeft;
            double indicatorWidth;

            if (showLabel) {
              final activeVisW = desiredActiveVisualW;
              final inactiveVisW =
                  (innerW - 3.0 * tabGap - activeVisW) / 3.0;
              final visLefts = List<double>.filled(places.length, 0.0);
              final visWidths = List<double>.filled(places.length, 0.0);

              var cursor = pad;
              for (var i = 0; i < places.length; i++) {
                final w = i == selectedIndex ? activeVisW : inactiveVisW;
                visLefts[i] = cursor;
                visWidths[i] = w;
                visCenters[i] = cursor + w / 2.0;
                cursor += w + tabGap;
              }

              indicatorLeft = visLefts[selectedIndex];
              indicatorWidth = visWidths[selectedIndex];

              for (var i = 0; i < places.length; i++) {
                final leftEdge = i == 0
                    ? 0.0
                    : (visLefts[i - 1] + visWidths[i - 1] + visLefts[i]) / 2.0;
                final rightEdge = i == places.length - 1
                    ? barWidth
                    : (visLefts[i] + visWidths[i] + visLefts[i + 1]) / 2.0;
                hitLefts[i] = leftEdge;
                hitWidths[i] = math.max(0.0, rightEdge - leftEdge);
              }
            } else {
              // Compact icon-only mode (e.g. 320dp cover screen or 2.0x text scale):
              // give each inactive place at least 48dp hit width and centre a
              // 52x52dp circular black indicator on the active place.
              final inactiveHitW = math.min(
                barWidth / places.length,
                math.max(
                  V3Size.minTapTarget,
                  (barWidth - V3Size.navIndicatorHeight - pad * 2.0) / 3.0,
                ),
              );
              final activeHitW =
                  math.max(0.0, barWidth - inactiveHitW * 3.0);

              var cursor = 0.0;
              for (var i = 0; i < places.length; i++) {
                final w = i == selectedIndex ? activeHitW : inactiveHitW;
                hitLefts[i] = cursor;
                hitWidths[i] = w;
                cursor += w;
              }

              indicatorWidth = math.min(
                V3Size.navIndicatorHeight,
                math.max(0.0, innerW),
              );
              final activeCenter =
                  hitLefts[selectedIndex] + hitWidths[selectedIndex] / 2.0;
              indicatorLeft = (activeCenter - indicatorWidth / 2.0)
                  .clamp(pad, math.max(pad, barWidth - pad - indicatorWidth))
                  .toDouble();

              for (var i = 0; i < places.length; i++) {
                if (i == selectedIndex) {
                  visCenters[i] = indicatorLeft + indicatorWidth / 2.0;
                } else if (i == 0) {
                  visCenters[i] = hitLefts[i] + hitWidths[i] / 2.0 + pad / 2.0;
                } else if (i == places.length - 1) {
                  visCenters[i] = hitLefts[i] + hitWidths[i] / 2.0 - pad / 2.0;
                } else {
                  visCenters[i] = hitLefts[i] + hitWidths[i] / 2.0;
                }
              }
            }

            return Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                AnimatedPositioned(
                  key: V3Nav.indicatorKey,
                  duration: duration,
                  curve: V3Motion.easing,
                  left: indicatorLeft,
                  top: pad,
                  width: indicatorWidth,
                  height: V3Size.navIndicatorHeight,
                  child: IgnorePointer(
                    child: DecoratedBox(decoration: indicatorDecoration),
                  ),
                ),
                for (var i = 0; i < places.length; i++)
                  AnimatedPositioned(
                    key: ValueKey<String>('v3_nav_slot_${places[i].name}'),
                    duration: duration,
                    curve: V3Motion.easing,
                    left: hitLefts[i],
                    top: 0.0,
                    width: hitWidths[i],
                    height: V3Size.navBarHeight,
                    child: _V3NavPlaceButton(
                      place: places[i],
                      isSelected: i == selectedIndex,
                      showLabel: i == selectedIndex && showLabel,
                      iconLabelGap: iconLabelGap,
                      visualCenterOffset: visCenters[i] -
                          (hitLefts[i] + hitWidths[i] / 2.0) +
                          (i == selectedIndex && showLabel ? -1.0 : 0.0),
                      duration: duration,
                      onTap: () {
                        if (i != selectedIndex) {
                          try {
                            SemanticsService.sendAnnouncement(
                              View.of(context),
                              '${places[i].label}, selected',
                              textDirection,
                            );
                          } catch (_) {}
                        }
                        onSelect(places[i]);
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _V3NavPlaceButton extends StatelessWidget {
  final V3NavPlace place;
  final bool isSelected;
  final bool showLabel;
  final double iconLabelGap;
  final double visualCenterOffset;
  final Duration duration;
  final VoidCallback onTap;

  const _V3NavPlaceButton({
    required this.place,
    required this.isSelected,
    required this.showLabel,
    required this.iconLabelGap,
    required this.visualCenterOffset,
    required this.duration,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final iconColor = isSelected ? V3Colors.paper : V3Colors.ink;

    Widget content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (place == V3NavPlace.home)
          // The loop in place of the house (07): 21 wide, 0.22 outside
          // stroke, centred in the 22 icon box (Figma 692:12759).
          SizedBox.square(
            dimension: V3Size.navIcon,
            child: Center(
              child: CoveLogo.mark(
                key: V3Nav.homeLoopKey,
                width: V3Nav.homeLoopWidth,
                outline: V3Nav.homeLoopOutline,
                color: iconColor,
              ),
            ),
          )
        else
          V3Icons.svg(
            place.icon,
            size: V3Size.navIcon,
            color: iconColor,
            excludeFromSemantics: true,
          ),
        if (showLabel) ...[
          SizedBox(width: iconLabelGap),
          Flexible(
            child: AnimatedOpacity(
              opacity: isSelected ? 1.0 : 0.0,
              duration: duration,
              curve: V3Motion.easing,
              child: Text(
                place.label,
                key: V3Nav.labelKey(place),
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.clip,
                style: V3Text.pill.copyWith(color: V3Colors.paper),
              ),
            ),
          ),
        ],
      ],
    );

    if (visualCenterOffset != 0.0) {
      content = Transform.translate(
        offset: Offset(visualCenterOffset, 0.0),
        child: content,
      );
    }

    return Semantics(
      button: true,
      selected: isSelected,
      enabled: true,
      onTap: onTap,
      label: place.label,
      excludeSemantics: true,
      child: GestureDetector(
        key: V3Nav.placeKey(place),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(child: content),
      ),
    );
  }
}

class _V3AddCircleButton extends StatelessWidget {
  final VoidCallback onAdd;

  const _V3AddCircleButton({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.navBar,
      smoothing: 0.0,
    );

    return Semantics(
      button: true,
      enabled: true,
      onTap: onAdd,
      label: 'Add',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: CoveShape.decoration(
          V3Radius.navBar,
          shadows: V3Shadow.addButton,
          smoothing: 0.0,
        ),
        child: SizedBox(
          key: V3Nav.addKey,
          width: V3Size.addButton,
          height: V3Size.addButton,
          child: Material(
            color: V3Colors.burnt,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: shape,
              onTap: onAdd,
              child: Center(
                child: V3Icons.svg(
                  V3IconKey.plus,
                  size: V3Size.fabIcon,
                  color: V3Colors.paper,
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Preserves Cove's shell Android back contract (`test/back_navigation_test.dart`
/// & `lib/features/app_shell.dart`) for [V3Nav]-hosted shells:
/// 1. Pops any pushed route, sheet, or dialog on the nearest [Navigator] first.
/// 2. From `Money`, `Time`, or `More`, returns to `Home` without exiting.
/// 3. From `Home`, shows `'Press back again to exit'` on the first back press
///    and invokes [SystemNavigator.pop] on a second press within `2` seconds.
class V3NavBackScope extends StatefulWidget {
  static const Duration exitDoublePressWindow = Duration(seconds: 2);
  static const String exitPromptCopy = 'Press back again to exit';

  final V3NavPlace selected;
  final ValueChanged<V3NavPlace> onSelect;
  final Widget child;
  final VoidCallback? onShowExitHint;

  const V3NavBackScope({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.child,
    this.onShowExitHint,
  });

  @override
  State<V3NavBackScope> createState() => _V3NavBackScopeState();
}

class _V3NavBackScopeState extends State<V3NavBackScope> {
  DateTime? _lastBackPressed;

  @override
  void didUpdateWidget(covariant V3NavBackScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) {
      _lastBackPressed = null;
    }
  }

  void _showDefaultExitHint(BuildContext context) {
    if (widget.onShowExitHint != null) {
      widget.onShowExitHint!();
      return;
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          V3NavBackScope.exitPromptCopy,
          textAlign: TextAlign.center,
          style: V3Text.secondary.copyWith(color: V3Colors.paper),
        ),
        duration: V3NavBackScope.exitDoublePressWindow,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.only(
          bottom: V3Space.toastBottom,
          left: V3Space.xl,
          right: V3Space.xl,
        ),
        shape: CoveShape.border(
          V3Radius.toast,
          smoothing: V3Radius.smoothing,
        ),
        backgroundColor: V3Colors.ink,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;

        final nav = Navigator.maybeOf(context);
        if (nav != null && nav.canPop()) {
          nav.pop();
          return;
        }

        if (widget.selected != V3NavPlace.home) {
          _lastBackPressed = null;
          widget.onSelect(V3NavPlace.home);
          return;
        }

        final now = clock.now();
        if (_lastBackPressed == null ||
            now.difference(_lastBackPressed!) >
                V3NavBackScope.exitDoublePressWindow) {
          _lastBackPressed = now;
          _showDefaultExitHint(context);
          return;
        }

        SystemNavigator.pop();
      },
      child: widget.child,
    );
  }
}
