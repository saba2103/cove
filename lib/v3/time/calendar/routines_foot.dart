import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;

import '../../add/v3_inline_mono_text.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_avatar_stack.dart';
import '../../widgets/v3_icons.dart';
import '../../widgets/v3_scaffold.dart';
import '../../widgets/v3_section.dart';
import '../time_format.dart';
import '../time_page_data.dart';
import 'calendar_day_data.dart';
import '../../view/partner_words.dart';

/// Routines at the foot of today's Day view (`V3.17e`; entries 71 and 76,
/// Figma 692:33794 / 692:33798 / 692:33799; prototype `wave10.js`
/// `timeRoutinesDoor`, `style.css` `.rtl-*`). A header with All routines →,
/// "4 left today · 11 jobs at home", then one hairline of ticks with a stop
/// for each of today's routines, swiping sideways, + New routine last.
class V3RoutinesFoot extends StatelessWidget {
  static const ValueKey<String> allRoutinesKey = ValueKey<String>(
    'v3_routines_foot_all',
  );
  static const ValueKey<String> lineKey = ValueKey<String>(
    'v3_routines_foot_line',
  );
  static const ValueKey<String> addKey = ValueKey<String>(
    'v3_routines_foot_add',
  );
  static const ValueKey<String> emptyKey = ValueKey<String>(
    'v3_routines_foot_empty',
  );
  static ValueKey<String> stopKey(String id) =>
      ValueKey<String>('v3_routines_foot_stop_$id');

  /// Each stop's width (prototype `RT_STEP`).
  static const double step = 128;

  final List<V3RoutineStop> stops;
  final int nowMinute;
  final int jobsAtHome;
  final V3AvatarPerson viewer;
  final V3AvatarPerson? partner;
  final String? partnerName;
  final VoidCallback onAllRoutines;
  final ValueChanged<String> onStop;
  final VoidCallback onAdd;

  const V3RoutinesFoot({
    super.key,
    required this.stops,
    required this.nowMinute,
    required this.jobsAtHome,
    required this.viewer,
    this.partner,
    this.partnerName,
    required this.onAllRoutines,
    required this.onStop,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final left = stops.where((s) => !s.done).length;
    final metaStyle = V3Text.calEvent.copyWith(
      fontWeight: FontWeight.w500,
      color: V3Colors.graphite,
    );
    final all = Semantics(
      button: true,
      label: 'All routines',
      excludeSemantics: true,
      onTap: onAllRoutines,
      child: GestureDetector(
        key: allRoutinesKey,
        behavior: HitTestBehavior.opaque,
        onTap: onAllRoutines,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: Text('All routines', style: metaStyle)),
              const SizedBox(width: V3Space.xs),
              V3Icons.of(
                V3IconKey.arrowRight,
                size: V3Size.linkArrow,
                color: V3Colors.graphite,
                excludeFromSemantics: true,
              ),
            ],
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: V3Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          V3Section(label: 'Routines', trailing: all),
          if (jobsAtHome == 0)
            // Frame 692:42698 (Routines, empty; words from V3.17i).
            Semantics(
              key: emptyKey,
              container: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // NO-FRAME: no routines in the foot (692:42698's words).
                  Text(
                    'No routines yet',
                    style: V3Text.cardTitle.copyWith(
                      fontWeight: FontWeight.w700,
                      color: V3Colors.ink,
                    ),
                  ),
                  const SizedBox(height: V3Space.xs),
                  Text(
                    "Add the jobs that come round, like the recycling or the dogs' dinner. Pick who owns each.",
                    style: metaStyle,
                  ),
                ],
              ),
            )
          else
            // NO-FRAME (PROPOSED): "All handled today" when every one is done.
            V3InlineMonoText(
              text:
                  '${left == 0 ? 'All handled today' : '$left left today'} · $jobsAtHome jobs at home',
              proseStyle: metaStyle,
            ),
          const SizedBox(height: V3Space.md),
          _Line(
            key: lineKey,
            stops: stops,
            nowMinute: nowMinute,
            viewer: viewer,
            partner: partner,
            partnerName: partnerName,
            onStop: onStop,
            onAdd: onAdd,
          ),
        ],
      ),
    );
  }
}

class _Line extends StatefulWidget {
  final List<V3RoutineStop> stops;
  final int nowMinute;
  final V3AvatarPerson viewer;
  final V3AvatarPerson? partner;
  final String? partnerName;
  final ValueChanged<String> onStop;
  final VoidCallback onAdd;

  const _Line({
    super.key,
    required this.stops,
    required this.nowMinute,
    required this.viewer,
    required this.partner,
    required this.partnerName,
    required this.onStop,
    required this.onAdd,
  });

  @override
  State<_Line> createState() => _LineState();
}

class _LineState extends State<_Line> {
  ScrollController? _controller;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  List<V3AvatarPerson> _people(V3TimeOwner o) => switch (o) {
    V3TimeOwner.both => [widget.viewer, ?widget.partner],
    V3TimeOwner.partner => [?widget.partner],
    _ => [widget.viewer],
  };

  String _owner(V3TimeOwner o) => switch (o) {
    V3TimeOwner.both => 'Together',
    V3TimeOwner.partner => "${widget.partnerName ?? kYourPartner}'s",
    _ => 'Yours',
  };

  @override
  Widget build(BuildContext context) {
    final bleed = V3Scaffold.horizontalMarginFor(context);
    final scaler = MediaQuery.textScalerOf(context);
    final step = scaler.scale(V3RoutinesFoot.step);
    final states = routineStopStates(widget.stops, widget.nowMinute);
    final split = routineTickSplit(widget.stops);
    final n = widget.stops.length;
    return LayoutBuilder(
      builder: (context, c) {
        final viewport = c.maxWidth + bleed * 2;
        final content = (n + 1) * step + bleed * 2;
        _controller ??= ScrollController(
          initialScrollOffset: routineLineOpeningOffset(
            stops: widget.stops,
            nowMinute: widget.nowMinute,
            step: step,
            contentWidth: content,
            viewportWidth: viewport,
          ),
        );
        return OverflowBox(
          fit: OverflowBoxFit.deferToChild,
          minWidth: viewport,
          maxWidth: viewport,
          // NO-FRAME: the screen-reader words of the line and each stop.
          child: Semantics(
            label: "Today's routines",
            container: true,
            explicitChildNodes: true,
            child: ShaderMask(
              // The right edge fades (prototype `.rtl` mask at 88%).
              shaderCallback: (r) => const LinearGradient(
                colors: [V3Colors.ink, V3Colors.ink, Colors.transparent],
                stops: [0, 0.88, 1],
              ).createShader(r),
              blendMode: BlendMode.dstIn,
              child: SingleChildScrollView(
                controller: _controller,
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: bleed),
                child: CustomPaint(
                  painter: _TicksPainter(
                    count: n,
                    split: split,
                    step: step,
                    top: scaler.scale(_kTimeHeight) + _kDotGap,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < n; i++)
                        _Stop(
                          key: V3RoutinesFoot.stopKey(
                            widget.stops[i].routineEventId,
                          ),
                          stop: widget.stops[i],
                          state: states[i],
                          width: step,
                          people: _people(widget.stops[i].owner),
                          ownerWords: _owner(widget.stops[i].owner),
                          onTap: () =>
                              widget.onStop(widget.stops[i].routineEventId),
                        ),
                      _AddStop(
                        key: V3RoutinesFoot.addKey,
                        width: step,
                        onTap: widget.onAdd,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Prototype `.rtl-t` height 16, `.rtl-dot` margin-top 5, 12 across.
const double _kTimeHeight = 16;
const double _kDotGap = 5;
const double _kDot = 12;
const double _kTickHeight = 11;
const double _kTickEvery = 6;
const double _kAddDot = 22;

/// The hairline field: 1px ticks, 11 high, every 6px, from each stop's dot
/// to the next one; `good` before [split], `ghost` from it on (entry 76).
class _TicksPainter extends CustomPainter {
  final int count;
  final int split;
  final double step;

  /// The dot's top: the ticks share it (prototype `top:21px`).
  final double top;

  const _TicksPainter({
    required this.count,
    required this.split,
    required this.step,
    required this.top,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final good = Paint()
      ..color = V3Colors.good
      ..strokeWidth = 1;
    final ghost = Paint()
      ..color = V3Colors.ghost
      ..strokeWidth = 1;
    final y0 = top - (_kTickHeight - _kDot) / 2;
    for (var i = 0; i < count; i++) {
      final from = i * step + _kDot / 2;
      final to = (i + 1) * step + _kDot / 2;
      final paint = i < split ? good : ghost;
      for (var x = from; x < to; x += _kTickEvery) {
        final px = x.floorToDouble() + 0.5;
        canvas.drawLine(Offset(px, y0), Offset(px, y0 + _kTickHeight), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_TicksPainter old) =>
      old.count != count ||
      old.split != split ||
      old.step != step ||
      old.top != top;
}

class _Stop extends StatelessWidget {
  final V3RoutineStop stop;
  final V3RoutineStopState state;
  final double width;
  final List<V3AvatarPerson> people;
  final String ownerWords;
  final VoidCallback onTap;

  const _Stop({
    super.key,
    required this.stop,
    required this.state,
    required this.width,
    required this.people,
    required this.ownerWords,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final time = formatClock(stop.startMinute);
    final next = state == V3RoutineStopState.next;
    final done = state == V3RoutineStopState.done;
    final words = switch (state) {
      V3RoutineStopState.done => 'done',
      V3RoutineStopState.next => 'next',
      V3RoutineStopState.later => 'later',
    };
    final nameStyle = V3Text.calEvent.copyWith(
      color: done ? V3Colors.graphite : V3Colors.ink,
    );
    return Semantics(
      button: true,
      label: '$time, ${stop.title}, $ownerWords, $words',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: width,
          child: Padding(
            padding: const EdgeInsets.only(right: V3Space.cardPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: scaler.scale(_kTimeHeight),
                  child: Text(
                    time,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                    style: V3Text.monoSmall.copyWith(
                      fontWeight: FontWeight.w400,
                      color: next ? V3Colors.burnt : V3Colors.graphite,
                    ),
                  ),
                ),
                const SizedBox(height: _kDotGap),
                _Dot(state: state),
                const SizedBox(height: V3Space.navPadding + V3Space.xs),
                SizedBox(
                  height: scaler.scale(
                    nameStyle.fontSize! * 2 * nameStyle.height!,
                  ),
                  child: Text(
                    stop.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: nameStyle,
                  ),
                ),
                const SizedBox(height: V3Space.sm),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (people.isNotEmpty)
                      V3AvatarStack(people: people, size: V3AvatarSize.s18),
                    if (next) ...[
                      const SizedBox(width: V3Space.navPadding),
                      Text(
                        'Next',
                        style: V3Text.small.copyWith(
                          fontWeight: FontWeight.w600,
                          color: V3Colors.burnt,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  final V3RoutineStopState state;

  const _Dot({required this.state});

  @override
  Widget build(BuildContext context) => Container(
    width: _kDot,
    height: _kDot,
    alignment: Alignment.center,
    decoration: switch (state) {
      V3RoutineStopState.done => const BoxDecoration(
        color: V3Colors.good,
        shape: BoxShape.circle,
      ),
      V3RoutineStopState.next => BoxDecoration(
        color: V3Colors.paper,
        shape: BoxShape.circle,
        border: Border.all(color: V3Colors.burnt, width: 3),
      ),
      V3RoutineStopState.later => BoxDecoration(
        color: V3Colors.paper,
        shape: BoxShape.circle,
        border: Border.all(color: V3Colors.mid, width: 1.5),
      ),
    },
    child: state == V3RoutineStopState.done
        ? V3Icons.of(
            V3IconKey.check,
            size: _kDot - V3Space.xs,
            color: V3Colors.paper,
            excludeFromSemantics: true,
          )
        : null,
  );
}

/// + New routine: a dashed circle on the line with the words under it.
class _AddStop extends StatelessWidget {
  final double width;
  final VoidCallback onTap;

  const _AddStop({super.key, required this.width, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    // The 22 circle centres on the line, like the 12 dots.
    final top = scaler.scale(_kTimeHeight) + _kDotGap - (_kAddDot - _kDot) / 2;
    return Semantics(
      button: true,
      label: 'New routine',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: width,
          child: Padding(
            padding: EdgeInsets.only(top: top),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Transform.translate(
                  offset: const Offset(-(_kAddDot - _kDot) / 2, 0),
                  child: CustomPaint(
                    size: const Size.square(_kAddDot),
                    painter: const _DashedCircle(),
                    child: SizedBox.square(
                      dimension: _kAddDot,
                      child: Center(
                        child: V3Icons.of(
                          V3IconKey.plus,
                          size: _kDot,
                          color: V3Colors.ink,
                          excludeFromSemantics: true,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: V3Space.xs + 1),
                Text(
                  'New routine',
                  style: V3Text.calEvent.copyWith(
                    fontWeight: FontWeight.w500,
                    color: V3Colors.graphite,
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

/// The 1px dashed `mid` circle on a `bg` fill (it hides the ticks under it).
class _DashedCircle extends CustomPainter {
  const _DashedCircle();

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 0.5;
    canvas.drawCircle(c, r, Paint()..color = V3Colors.bg);
    final dash = Paint()
      ..color = V3Colors.mid
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    const segments = 16;
    const sweep = 2 * 3.141592653589793 / segments;
    for (var i = 0; i < segments; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        i * sweep,
        sweep * 0.55,
        false,
        dash,
      );
    }
  }

  @override
  bool shouldRepaint(_DashedCircle old) => false;
}
