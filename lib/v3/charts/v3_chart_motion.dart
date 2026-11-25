import 'package:flutter/widgets.dart';

import '../theme/v3_tokens.dart';

/// Animates a scalar [target] over [V3Motion.chart] (`220ms`, within the
/// `150–250ms` window) using [V3Motion.easing], and snaps immediately with
/// zero animation whenever `MediaQuery.disableAnimationsOf(context)` is `true`
/// (Reduce Motion).
class V3ChartTween extends StatefulWidget {
  final double target;
  final Duration duration;
  final Curve curve;
  final bool animateOnMount;
  final Widget Function(BuildContext context, double value) builder;

  const V3ChartTween({
    super.key,
    required this.target,
    required this.builder,
    this.duration = V3Motion.chart,
    this.curve = V3Motion.easing,
    this.animateOnMount = true,
  });

  @override
  State<V3ChartTween> createState() => _V3ChartTweenState();
}

class _V3ChartTweenState extends State<V3ChartTween>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  double _begin = 0.0;
  double _end = 0.0;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _end = widget.target;
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (!_initialized) {
      _initialized = true;
      if (reduceMotion || !widget.animateOnMount) {
        _begin = widget.target;
        _end = widget.target;
        _controller.value = 1.0;
      } else {
        _begin = 0.0;
        _end = widget.target;
        _controller.forward(from: 0.0);
      }
      return;
    }

    if (reduceMotion && _controller.isAnimating) {
      _controller.stop();
      _begin = _end;
      _controller.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant V3ChartTween oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
    }
    if (oldWidget.target != widget.target) {
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      if (reduceMotion) {
        _controller.stop();
        _begin = widget.target;
        _end = widget.target;
        _controller.value = 1.0;
      } else {
        _begin = _currentValue;
        _end = widget.target;
        _controller.forward(from: 0.0);
      }
    }
  }

  double get _currentValue {
    final t = widget.curve.transform(_controller.value.clamp(0.0, 1.0));
    return _begin + (_end - _begin) * t;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      return widget.builder(context, widget.target);
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => widget.builder(context, _currentValue),
    );
  }
}
