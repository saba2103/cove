import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../add/v3_inline_mono_text.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../time/time_format.dart';
import '../widgets/v3_widgets.dart';
import 'picker_maths.dart';

/// Shows the Time picker (changes 57 and 59; Figma `692:45436`, sheet
/// `692:45439`; prototype `TP_*`): the time big with AM | PM beside it, the
/// OFTEN chips, the ruler to slide, the line under it, and Done. Resolves to
/// the picked minutes from midnight, or null when closed.
Future<int?> showV3TimePicker(
  BuildContext context, {
  required int minutes,
  List<V3BusyBand> busy = const [],
  List<int> often = kPickerOftenFallback,
  String label = 'Pick a time',
  String? foot,
}) async {
  final r = await V3Picker.show<int>(
    context,
    builder: (_) => V3TimePicker(
      minutes: minutes,
      busy: busy,
      often: often,
      label: label,
      foot: foot,
    ),
  );
  return r?.value;
}

/// The Time picker's body; see [showV3TimePicker].
class V3TimePicker extends StatefulWidget {
  static const ValueKey<String> timeKey = ValueKey<String>(
    'v3_time_picker_time',
  );
  static const ValueKey<String> amKey = ValueKey<String>('v3_time_picker_am');
  static const ValueKey<String> pmKey = ValueKey<String>('v3_time_picker_pm');
  static const ValueKey<String> rulerKey = ValueKey<String>(
    'v3_time_picker_ruler',
  );
  static const ValueKey<String> noteKey = ValueKey<String>(
    'v3_time_picker_note',
  );
  static const ValueKey<String> doneKey = ValueKey<String>(
    'v3_time_picker_done',
  );
  static ValueKey<String> oftenKey(int m) =>
      ValueKey<String>('v3_time_picker_often_$m');

  /// The line under the ruler with no clash (change 57).
  static const String greyLine = 'Grey is something already on that day.';

  final int minutes;
  final List<V3BusyBand> busy;
  final List<int> often;
  final String label;
  final String? foot;

  const V3TimePicker({
    super.key,
    required this.minutes,
    this.busy = const [],
    this.often = kPickerOftenFallback,
    this.label = 'Pick a time',
    this.foot,
  });

  @override
  State<V3TimePicker> createState() => _V3TimePickerState();
}

class _V3TimePickerState extends State<V3TimePicker>
    with SingleTickerProviderStateMixin {
  /// The ruler's scroll, in pixels from 12 AM.
  late double _offset = _px(widget.minutes.clamp(0, kPickerTimeLast));

  /// A time off the 15-minute steps (an OFTEN chip like 6:35 PM, or the
  /// time the thing already had); cleared by a slide.
  late int? _exact = snapPickerTime(widget.minutes) == widget.minutes
      ? null
      : widget.minutes.clamp(0, 24 * 60 - 1);
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );
  Animation<double>? _tween;

  static double _px(int minutes) =>
      minutes / kPickerTimeStep * kPickerTimeStepPx;
  static double get _maxPx => _px(kPickerTimeLast);

  int get _minutes =>
      _exact ?? snapPickerTime(_offset / kPickerTimeStepPx * kPickerTimeStep);

  @override
  void initState() {
    super.initState();
    _anim.addListener(() {
      final t = _tween;
      if (t != null) setState(() => _offset = t.value);
    });
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _jump(int minutes, {bool exact = false}) {
    final keep = exact && snapPickerTime(minutes) != minutes;
    _exact = keep ? minutes : null;
    final to = _px(keep ? minutes : snapPickerTime(minutes));
    if (MediaQuery.disableAnimationsOf(context)) {
      _anim.stop();
      setState(() => _offset = to);
      return;
    }
    _tween = Tween<double>(
      begin: _offset,
      end: to,
    ).animate(CurvedAnimation(parent: _anim, curve: V3Motion.easing));
    _anim.forward(from: 0);
  }

  void _drag(DragUpdateDetails d) {
    _anim.stop();
    _exact = null;
    setState(() => _offset = (_offset - d.delta.dx).clamp(0, _maxPx));
  }

  void _dragEnd(DragEndDetails _) => _jump(_minutes);

  @override
  Widget build(BuildContext context) {
    final m = _minutes;
    final clash = pickerClashAt(m, widget.busy);
    final boldText = MediaQuery.boldTextOf(context);
    final use24 = MediaQuery.alwaysUse24HourFormatOf(context);
    final big = V3Text.monoBig.copyWith(color: V3Colors.ink);
    final time = formatClockFull(m, withPeriod: false);
    final half = m >= 720 ? 'PM' : 'AM';
    final noteStyle = V3Picker.lineProse.copyWith(
      color: clash == null ? V3Colors.graphite : V3Colors.burnt,
    );
    final value = clash == null
        ? formatClockFull(m)
        : '${formatClockFull(m)}. ${pickerClashLine(clash)}';

    return V3Picker(
      label: widget.label,
      foot: widget.foot,
      rule: false,
      hero: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: V3Space.sm,
        children: [
          Semantics(
            liveRegion: true,
            label: formatClockFull(m),
            excludeSemantics: true,
            child: Text.rich(
              key: V3TimePicker.timeKey,
              TextSpan(
                children: [
                  TextSpan(text: time, style: big),
                  TextSpan(
                    text: ' $half',
                    style: big.copyWith(
                      fontSize: big.fontSize! * V3Size.rupeeHeroScale,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
          ),
          _AmPm(
            pm: m >= 720,
            onPick: (pm) => _jump(pickerTimeHalf(m, pm: pm)),
          ),
        ],
      ),
      chooser: LayoutBuilder(
        builder: (context, box) {
          final names = layoutV3RulerNames(
            busy: widget.busy,
            offset: _offset,
            width: box.maxWidth,
            boldText: boldText,
          );
          final under = pickerBandsAt(m, widget.busy);
          final namesLine =
              under.isNotEmpty &&
              names.any(
                (n) => under.contains(n.band) && n.fit != V3RulerNameFit.whole,
              );
          return _chooser(
            m,
            value,
            names,
            namesLine ? pickerBusyLine(under, use24Hour: use24) : null,
            clash,
            noteStyle,
            boldText,
          );
        },
      ),
    );
  }

  Widget _chooser(
    int m,
    String value,
    List<V3RulerName> names,
    String? namesLine,
    V3BusyBand? clash,
    TextStyle noteStyle,
    bool boldText,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      _caps('Often'),
      const SizedBox(height: V3Space.sm),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final t in widget.often.take(5))
              Padding(
                padding: const EdgeInsets.only(right: V3Space.sm),
                child: V3Chip(
                  key: V3TimePicker.oftenKey(t),
                  label: formatClock(t),
                  monoFigures: true,
                  variant: V3ChipVariant.filter,
                  selected: t == m,
                  onSelected: (_) => _jump(t, exact: true),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: V3Space.gridGap),
      _caps('Or slide'),
      const SizedBox(height: V3Space.sm),
      Semantics(
        slider: true,
        label: 'Time',
        value: value,
        increasedValue: formatClockFull(snapPickerTime(m + kPickerTimeStep)),
        decreasedValue: formatClockFull(snapPickerTime(m - kPickerTimeStep)),
        onIncrease: () => _jump(m + kPickerTimeStep),
        onDecrease: () => _jump(m - kPickerTimeStep),
        child: GestureDetector(
          key: V3TimePicker.rulerKey,
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          supportedDevices: PointerDeviceKind.values.toSet(),
          onHorizontalDragUpdate: _drag,
          onHorizontalDragEnd: _dragEnd,
          child: SizedBox(
            height: _RulerPainter.height,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (r) => const LinearGradient(
                colors: [
                  Colors.transparent,
                  Colors.black,
                  Colors.black,
                  Colors.transparent,
                ],
                stops: [0, 0.14, 0.86, 1],
              ).createShader(r),
              child: CustomPaint(
                size: Size.infinite,
                painter: _RulerPainter(
                  offset: _offset,
                  busy: widget.busy,
                  names: names,
                  boldText: boldText,
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: V3Space.sm),
      Semantics(
        liveRegion: true,
        child: namesLine == null
            ? V3InlineMonoText(
                key: V3TimePicker.noteKey,
                text: clash == null
                    ? V3TimePicker.greyLine
                    : pickerClashLine(clash),
                proseStyle: noteStyle,
                monoStyle: V3Picker.lineMono.copyWith(color: noteStyle.color),
              )
            // NO-FRAME: the line naming the bands under the marker
            // (V3.21x, PROPOSED 2). One line, clipped; the grey line
            // under it keeps its height so the sheet does not move.
            : Stack(
                children: [
                  ExcludeSemantics(
                    child: Visibility(
                      visible: false,
                      maintainSize: true,
                      maintainAnimation: true,
                      maintainState: true,
                      child: Text(
                        V3TimePicker.greyLine,
                        style: V3Picker.lineProse,
                      ),
                    ),
                  ),
                  V3InlineMonoText(
                    key: V3TimePicker.noteKey,
                    text: namesLine,
                    proseStyle: noteStyle,
                    monoStyle: V3Picker.lineMono.copyWith(
                      color: noteStyle.color,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
      ),
      const SizedBox(height: V3Space.pageMargin),
      V3Button.primary(
        key: V3TimePicker.doneKey,
        label: 'Done',
        expand: true,
        onPressed: () => Navigator.of(context).pop(V3Picked<int>(m)),
      ),
    ],
  );

  Widget _caps(String t) => Semantics(
    header: true,
    child: Text(
      t.toUpperCase(),
      style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
    ),
  );
}

/// AM | PM beside the big time (change 59): a paper pill, the half in ink.
class _AmPm extends StatelessWidget {
  final bool pm;
  final ValueChanged<bool> onPick;
  const _AmPm({required this.pm, required this.onPick});

  @override
  Widget build(BuildContext context) {
    Widget half(String t, bool on, bool isPm, Key key) => Semantics(
      button: true,
      selected: on,
      inMutuallyExclusiveGroup: true,
      label: t,
      excludeSemantics: true,
      onTap: () => onPick(isPm),
      // The half is 32 tall in a 40 pill; its tap area is 48 tall.
      child: GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: () => onPick(isPm),
        child: SizedBox(
          height: V3Size.minTapTarget,
          child: Center(
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: on ? V3Colors.ink : V3Colors.paper,
                shape: const StadiumBorder(),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: V3Size.buttonSmallHeight - V3Space.xs,
                  minWidth: V3Size.minTapTarget,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: V3Space.cardPadding,
                  ),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Text(
                      t,
                      style: V3Text.pill.copyWith(
                        color: on ? V3Colors.paper : V3Colors.ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    // The paper pill is 40 tall (the half plus 4 round it), centred.
    const pillInset = V3Space.xs;
    return Stack(
      children: [
        const Positioned.fill(
          top: pillInset,
          bottom: pillInset,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: V3Colors.paper,
              shape: StadiumBorder(),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: V3Space.xs),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              half('AM', !pm, false, V3TimePicker.amKey),
              const SizedBox(width: V3Space.xs),
              half('PM', pm, true, V3TimePicker.pmKey),
            ],
          ),
        ),
      ],
    );
  }
}

/// A busy band's name as laid out on the ruler (V3.21x): how it fits and
/// the rectangle it paints in (empty when hidden).
class V3RulerName {
  final V3BusyBand band;
  final V3RulerNameFit fit;
  final Rect rect;
  const V3RulerName(this.band, this.fit, this.rect);
}

TextStyle _nameStyle(bool boldText) => V3Text.tinyCaps
    .copyWith(color: V3Colors.graphite, letterSpacing: 0)
    .withBoldText(boldText);

TextPainter _namePainter(String name, bool boldText, [double? maxWidth]) =>
    TextPainter(
      text: TextSpan(text: name, style: _nameStyle(boldText)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth ?? double.infinity);

/// Lays out the names of the bands on screen for a ruler [width] wide
/// scrolled to [offset] (PROPOSED 2): whole when there is room before the
/// next band, clipped with "…" from 32 px, hidden under that.
List<V3RulerName> layoutV3RulerNames({
  required List<V3BusyBand> busy,
  required double offset,
  required double width,
  required bool boldText,
}) {
  final cx = width / 2;
  double x(int m) => cx + m / kPickerTimeStep * kPickerTimeStepPx - offset;
  final rooms = pickerNameRooms(busy, x, width);
  final top =
      _RulerPainter.height -
      _RulerPainter._bandBottom -
      _RulerPainter._bandHeight;
  final out = <V3RulerName>[];
  for (var i = 0; i < busy.length; i++) {
    final b = busy[i];
    final l = x(b.start);
    if (x(b.end) < 0 || l > width) continue;
    final whole = _namePainter(b.name, boldText);
    final fit = pickerNameFit(whole.width, rooms[i]);
    whole.dispose();
    if (fit == V3RulerNameFit.hidden) {
      out.add(V3RulerName(b, fit, Rect.zero));
      continue;
    }
    final tp = _namePainter(
      b.name,
      boldText,
      fit == V3RulerNameFit.whole ? null : rooms[i] - kPickerNameSpare,
    );
    out.add(
      V3RulerName(
        b,
        fit,
        Rect.fromLTWH(l, top - tp.height - 2, tp.width, tp.height),
      ),
    );
    tp.dispose();
  }
  return out;
}

/// The ruler (prototype `tpRuler`, `.tp-*`): a tick every 15 min, 16 px
/// apart, hours tall and ink, half hours mid, quarters ghost; hour labels in
/// mono 12, 12 AM and 12 PM in ink; busy bands behind their ticks with the
/// name above; the fixed burnt marker in the middle.
class _RulerPainter extends CustomPainter {
  static const double height = 72;
  static const double _tickBottom = 22;
  static const double _hourTick = 22;
  static const double _halfTick = 14;
  static const double _quarterTick = 9;
  static const double _tickWidth = 1.2;
  static const double _bandBottom = 20;
  static const double _bandHeight = 30;
  static const double _markHeight = 40;

  final double offset;
  final List<V3BusyBand> busy;
  final List<V3RulerName> names;
  final bool boldText;

  _RulerPainter({
    required this.offset,
    required this.busy,
    required this.names,
    required this.boldText,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    double x(int m) => cx + m / kPickerTimeStep * kPickerTimeStepPx - offset;
    final base = size.height - _tickBottom;

    // Bands and names stop at the ruler's own edges (V3.21x).
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    final band = Paint()..color = V3Colors.line;
    final bandTop = size.height - _bandBottom - _bandHeight;
    final bandBase = size.height - _bandBottom;
    for (final b in busy) {
      final l = x(b.start);
      final r = x(b.end);
      if (r < 0 || l > size.width) continue;
      canvas.drawRect(Rect.fromLTRB(l, bandTop, r, bandBase), band);
    }
    // Two bands that touch read as two: a 1 px paper gap between them.
    final gap = Paint()..color = V3Colors.paper;
    for (final b in busy) {
      if (!busy.any((o) => o.end == b.start)) continue;
      final px = x(b.start);
      canvas.drawRect(
        Rect.fromLTRB(px - 0.5, bandTop, px + 0.5, bandBase),
        gap,
      );
    }
    for (final n in names) {
      if (n.fit == V3RulerNameFit.hidden) continue;
      final tp = _namePainter(n.band.name, boldText, n.rect.width + 0.01);
      tp.paint(canvas, n.rect.topLeft);
      tp.dispose();
    }
    canvas.restore();

    final first = math.max(0, ((offset - cx) / kPickerTimeStepPx).floor());
    final last = math.min(
      kPickerTimeLast ~/ kPickerTimeStep,
      ((offset + cx) / kPickerTimeStepPx).ceil(),
    );
    for (var i = first; i <= last; i++) {
      final m = i * kPickerTimeStep;
      final hour = m % 60 == 0;
      final halfHour = m % 30 == 0;
      final h = hour
          ? _hourTick
          : halfHour
          ? _halfTick
          : _quarterTick;
      final c = hour
          ? V3Colors.ink
          : halfHour
          ? V3Colors.mid
          : V3Colors.ghost;
      final px = x(m);
      canvas.drawRect(
        Rect.fromLTWH(px - _tickWidth / 2, base - h, _tickWidth, h),
        Paint()..color = c,
      );
      if (hour) {
        final hr = m ~/ 60;
        final noonOrMidnight = hr % 12 == 0;
        final text = noonOrMidnight
            ? (hr == 0 ? '12 AM' : '12 PM')
            : '${hr % 12}';
        final style = V3Text.monoCaps
            .copyWith(
              color: noonOrMidnight ? V3Colors.ink : V3Colors.graphite,
              fontWeight: noonOrMidnight ? FontWeight.w600 : FontWeight.w400,
              letterSpacing: 0,
            )
            .withBoldText(boldText);
        final tp = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(px - tp.width / 2, base + 4));
      }
    }

    final mark = Paint()..color = V3Colors.burnt;
    canvas.drawRect(
      Rect.fromLTWH(
        cx - V3Size.timePinStroke / 2,
        size.height - _bandBottom - _markHeight,
        V3Size.timePinStroke,
        _markHeight,
      ),
      mark,
    );
  }

  @override
  bool shouldRepaint(_RulerPainter old) =>
      old.offset != offset || old.busy != busy || old.boldText != boldText;
}
