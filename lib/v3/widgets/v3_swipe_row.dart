import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;

import '../../core/shape/cove_shape.dart';
import '../theme/v3_tokens.dart';
import 'v3_icons.dart';

/// A category row that swipes left for Edit and Delete (V3.14g, changes 34
/// and 47; Figma `692:13314` "Swipe row · Eating out (open)", prototype
/// `wave7.js` `swRow` and the swipe IIFE, `style.css` `.swr-*`).
///
/// - The drag **narrows** the row by up to [actionsWidth] (the prototype's
///   `marginRight`), so the content stays put, the trailing amount moves in
///   and the meta wraps: the name never leaves the screen.
/// - Two 40 white circles with a soft shadow sit on the grey, 12 apart,
///   centred on the row: a pencil (ink) and a bin (burnt), icon only, read
///   as `Edit <name>` and `Delete <name>`.
/// - Past half it stays open; a tap anywhere else closes it (a tap on the
///   open row itself only closes it); one row is open at a time.
/// - The hairline under the row stays full width.
/// - Reduce Motion snaps; a screen reader gets the same two as custom
///   actions on the row.
class V3SwipeRow extends StatefulWidget {
  /// How far the row narrows when open (prototype `W`).
  static const double actionsWidth = 104.0;

  /// A drag may pull a little past open before it springs back.
  static const double _overdrag = V3Space.lg;

  static ValueKey<String> frontKey(String name) =>
      ValueKey<String>('v3_swipe_row_front_${name.toLowerCase()}');
  static ValueKey<String> editKey(String name) =>
      ValueKey<String>('v3_swipe_row_edit_${name.toLowerCase()}');
  static ValueKey<String> deleteKey(String name) =>
      ValueKey<String>('v3_swipe_row_delete_${name.toLowerCase()}');

  /// The one open row, shared by every [V3SwipeRow].
  static final ValueNotifier<Object?> _open = ValueNotifier<Object?>(null);
  static ValueListenable<Object?> get openRow => _open;

  /// Closes whichever row is open (a page that leaves, a test).
  static void closeAll() => _open.value = null;

  /// The thing's name, for the labels.
  final String name;

  /// Builds the row; it puts [actions] (Edit and Delete for a screen
  /// reader) on its own semantics node.
  final Widget Function(
    BuildContext context,
    Map<CustomSemanticsAction, VoidCallback> actions,
  )
  builder;
  final VoidCallback onEdit;

  /// `null` drops the bin (the last category cannot go).
  final VoidCallback? onDelete;
  final bool showSeparator;

  const V3SwipeRow({
    super.key,
    required this.name,
    required this.builder,
    required this.onEdit,
    this.onDelete,
    this.showSeparator = true,
  });

  @override
  State<V3SwipeRow> createState() => V3SwipeRowState();
}

class V3SwipeRowState extends State<V3SwipeRow>
    with SingleTickerProviderStateMixin {
  static const double _max = V3SwipeRow.actionsWidth + V3SwipeRow._overdrag;

  late final AnimationController _c = AnimationController(
    vsync: this,
    upperBound: _max,
    duration: V3Motion.chart,
  )..addListener(() => setState(() {}));

  final Object _id = Object();
  bool get isOpen => V3SwipeRow._open.value == _id;

  @override
  void initState() {
    super.initState();
    V3SwipeRow._open.addListener(_onOpenChanged);
  }

  @override
  void dispose() {
    V3SwipeRow._open.removeListener(_onOpenChanged);
    if (isOpen) V3SwipeRow._open.value = null;
    _c.dispose();
    super.dispose();
  }

  void _onOpenChanged() {
    if (!isOpen && _c.value > 0 && !_dragging) _animateTo(0);
  }

  bool _dragging = false;

  void _animateTo(double target) {
    if (!mounted) return;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _c.value = target;
    } else {
      _c.animateTo(target, curve: V3Motion.easing);
    }
  }

  void open() {
    V3SwipeRow._open.value = _id;
    _animateTo(V3SwipeRow.actionsWidth);
  }

  void close() {
    if (isOpen) V3SwipeRow._open.value = null;
    _animateTo(0);
  }

  void _dragStart(DragStartDetails _) {
    _dragging = true;
    _c.stop();
    if (!isOpen) V3SwipeRow._open.value = _id;
  }

  void _dragUpdate(DragUpdateDetails d) {
    _c.value = (_c.value - d.primaryDelta!).clamp(0.0, _max);
  }

  void _dragEnd(DragEndDetails d) {
    _dragging = false;
    final v = d.primaryVelocity ?? 0;
    final stay =
        v < -300 || (v <= 300 && _c.value > V3SwipeRow.actionsWidth / 2);
    stay ? open() : close();
  }

  void _act(VoidCallback f) {
    close();
    f();
  }

  Widget _circle({
    required Key key,
    required V3IconKey icon,
    required Color color,
    required String label,
    required VoidCallback onTap,
    required Alignment align,
  }) {
    final shape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: () => _act(onTap),
      child: SizedBox.square(
        dimension: V3Size.minTapTarget,
        child: Align(
          alignment: align,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: key,
              customBorder: shape,
              onTap: () => _act(onTap),
              child: Container(
                width: V3Size.iconPlate,
                height: V3Size.iconPlate,
                decoration: CoveShape.decoration(
                  V3Size.iconPlate / 2,
                  color: V3Colors.paper,
                  shadows: V3Shadow.roundButton,
                  smoothing: V3Radius.smoothing,
                ),
                alignment: Alignment.center,
                child: V3Icons.of(
                  icon,
                  size: V3Size.deleteLinkIcon,
                  color: color,
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final extent = _c.value;
    final shown = extent > 0;
    final name = widget.name;
    // 104 wide: the pencil's circle 12 to 52, the bin's 64 to 104, each in
    // its own 48 tap area.
    final actions = Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        _circle(
          key: V3SwipeRow.editKey(name),
          icon: V3IconKey.edit,
          color: V3Colors.ink,
          label: 'Edit $name',
          onTap: widget.onEdit,
          align: Alignment.center,
        ),
        if (widget.onDelete != null)
          _circle(
            key: V3SwipeRow.deleteKey(name),
            icon: V3IconKey.trash,
            color: V3Colors.burnt,
            label: 'Delete $name',
            onTap: widget.onDelete!,
            align: Alignment.centerRight,
          )
        else
          const SizedBox(width: V3Size.minTapTarget),
      ],
    );

    final front = GestureDetector(
      key: V3SwipeRow.frontKey(name),
      behavior: HitTestBehavior.translucent,
      // The screen reader uses the row's Edit and Delete actions instead.
      excludeFromSemantics: true,
      onHorizontalDragStart: _dragStart,
      onHorizontalDragUpdate: _dragUpdate,
      onHorizontalDragEnd: _dragEnd,
      onHorizontalDragCancel: () {
        _dragging = false;
        close();
      },
      child: Stack(
        children: [
          widget.builder(context, {
            CustomSemanticsAction(label: 'Edit $name'): widget.onEdit,
            if (widget.onDelete != null)
              CustomSemanticsAction(label: 'Delete $name'): widget.onDelete!,
          }),
          // An open row's own tap only closes it.
          if (shown)
            Positioned.fill(
              child: ExcludeSemantics(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: close,
                ),
              ),
            ),
        ],
      ),
    );

    return TapRegion(
      onTapOutside: (_) {
        if (shown && !_dragging) close();
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              if (shown)
                Positioned(
                  top: 0,
                  bottom: 0,
                  right: 0,
                  width: V3SwipeRow.actionsWidth,
                  child: actions,
                ),
              Padding(
                padding: EdgeInsets.only(right: extent),
                child: front,
              ),
            ],
          ),
          if (widget.showSeparator)
            const ColoredBox(
              color: V3Colors.line,
              child: SizedBox(height: V3Size.hairline, width: double.infinity),
            ),
        ],
      ),
    );
  }
}
