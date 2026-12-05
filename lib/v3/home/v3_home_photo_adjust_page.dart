import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../features/app_shell.dart' show AppShell;
import '../add/v3_add_picker_sheet.dart' show V3AddFlow;
import '../shell/v3_nav.dart';
import '../shell/v3_shell.dart' show V3Shell;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_back_button.dart';
import '../widgets/v3_button.dart';
import '../widgets/v3_icons.dart';
import '../widgets/v3_scaffold.dart';
import 'home_headline.dart' show HomeNowWidgetRef;
import 'home_photo_focus.dart';
import 'v3_home_photo_controller.dart';
import 'widgets/photo_carousel.dart';
import 'widgets/photo_widget.dart';

/// The words of the adjust screen (`V3.11i`). "Adjust position", Move up,
/// down, left and right, Reset, Cancel and Save are the prompt's; the rest
/// is PROPOSED, NO-FRAME.
abstract final class V3HomePhotoAdjustCopy {
  static const String title = 'Adjust position';
  static const String hint = 'Drag the photo to choose what shows on Home.';
  static const String fits = 'This photo fits the frame exactly, so it cannot move.';
  static const String up = 'Move up';
  static const String down = 'Move down';
  static const String left = 'Move left';
  static const String right = 'Move right';
  static const String reset = 'Reset';
  static const String cancel = 'Cancel';
  static const String save = 'Save';
  static const String saved = 'Photo position saved';
  static const String frameLabel = 'Photo as Home shows it';

  /// What a screen reader hears after a move.
  static String position(HomePhotoFocus f) =>
      'Position: ${(f.x * 100).round()} percent across, ${(f.y * 100).round()} percent down';
}

/// Move a Home photo inside its crop (`V3.11i`, Saba's finding 23). The
/// photo sits under a frame with the Home tile's exact shape; drag it, or
/// use the four Move buttons, along the side that has spare room. It never
/// shows an empty edge. Save keeps the focus point on both phones; the
/// stored picture never changes. Pops with `true` when saved.
// NO-FRAME: the whole screen (built from the gallery's header, the Home
// photo tile and the sheet buttons). Its bar is Home's, with Home selected,
// as on the gallery it opens from.
class V3HomePhotoAdjustPage extends ConsumerStatefulWidget {
  static const String routeName = '/v3/home/photos/adjust';
  static const ValueKey<String> pageKey = ValueKey<String>('v3_home_photo_adjust');
  static const ValueKey<String> frameKey = ValueKey<String>('v3_home_photo_adjust_frame');
  static const ValueKey<String> hintKey = ValueKey<String>('v3_home_photo_adjust_hint');
  static const ValueKey<String> upKey = ValueKey<String>('v3_home_photo_adjust_up');
  static const ValueKey<String> downKey = ValueKey<String>('v3_home_photo_adjust_down');
  static const ValueKey<String> leftKey = ValueKey<String>('v3_home_photo_adjust_left');
  static const ValueKey<String> rightKey = ValueKey<String>('v3_home_photo_adjust_right');
  static const ValueKey<String> resetKey = ValueKey<String>('v3_home_photo_adjust_reset');
  static const ValueKey<String> cancelKey = ValueKey<String>('v3_home_photo_adjust_cancel');
  static const ValueKey<String> saveKey = ValueKey<String>('v3_home_photo_adjust_save');

  final String photoId;
  final bool hasBottomNav;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  /// The tile's shape; Home's last drawn size, or [V3PhotoWidget.tileSizeFor].
  final Size? tileSize;

  const V3HomePhotoAdjustPage({
    super.key,
    required this.photoId,
    this.hasBottomNav = true,
    this.onSelectNavPlace,
    this.tileSize,
  });

  static Future<bool?> push(
    BuildContext context, {
    required String photoId,
    bool hasBottomNav = true,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) => Navigator.of(context).push<bool>(
    CupertinoPageRoute<bool>(
      settings: const RouteSettings(name: routeName),
      builder: (_) =>
          V3HomePhotoAdjustPage(photoId: photoId, hasBottomNav: hasBottomNav, onSelectNavPlace: onSelectNavPlace),
    ),
  );

  @override
  ConsumerState<V3HomePhotoAdjustPage> createState() => _V3HomePhotoAdjustPageState();
}

class _V3HomePhotoAdjustPageState extends ConsumerState<V3HomePhotoAdjustPage> {
  HomePhotoFocus? _focus;
  ImageProvider? _image;
  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener(_onImage, onError: (_, _) {});
  Size? _imageSize;
  Size _frame = Size.zero;
  bool _saving = false;

  void _onImage(ImageInfo info, bool _) {
    final s = Size(info.image.width.toDouble(), info.image.height.toDouble());
    info.dispose();
    if (mounted && s != _imageSize) setState(() => _imageSize = s);
  }

  void _watch(ImageProvider image) {
    if (image == _image) return;
    _image = image;
    _stream?.removeListener(_listener);
    _stream = image.resolve(createLocalImageConfiguration(context))..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  ({double minX, double maxX, double minY, double maxY})? get _range {
    final i = _imageSize;
    if (i == null || _frame.isEmpty) return null;
    return homePhotoFocusRange(i, _frame);
  }

  bool get _canMoveX {
    final r = _range;
    return r != null && r.maxX - r.minX > 1e-6;
  }

  bool get _canMoveY {
    final r = _range;
    return r != null && r.maxY - r.minY > 1e-6;
  }

  HomePhotoFocus _clamped(HomePhotoFocus f) {
    final i = _imageSize;
    return i == null || _frame.isEmpty ? f : clampHomePhotoFocus(f, i, _frame);
  }

  HomePhotoFocus get _shown => _clamped(_focus ?? HomePhotoFocus.centre);

  void _drag(DragUpdateDetails d) {
    final i = _imageSize;
    if (i == null || _frame.isEmpty) return;
    // The photo follows the finger, so the focus moves the other way.
    final scale = _frame.width / i.width > _frame.height / i.height ? _frame.width / i.width : _frame.height / i.height;
    final f = _shown;
    setState(
      () => _focus = _clamped(
        HomePhotoFocus(f.x - d.delta.dx / (i.width * scale), f.y - d.delta.dy / (i.height * scale)),
      ),
    );
  }

  void _nudge(double dx, double dy) {
    final f = _shown;
    final next = _clamped(HomePhotoFocus(f.x + dx, f.y + dy));
    setState(() => _focus = next);
    _announce(V3HomePhotoAdjustCopy.position(next));
  }

  void _reset() {
    setState(() => _focus = HomePhotoFocus.centre);
    _announce(V3HomePhotoAdjustCopy.position(HomePhotoFocus.centre));
  }

  void _announce(String message) {
    try {
      unawaited(SemanticsService.sendAnnouncement(View.of(context), message, Directionality.of(context)));
    } catch (_) {}
  }

  Future<void> _save() async {
    if (_saving) return;
    _saving = true;
    final saved = await ref.read(v3HomePhotoProvider.notifier).setFocus(widget.photoId, _shown);
    if (!mounted) return;
    Navigator.of(context).pop(saved != null);
  }

  void _handleNavSelect(BuildContext context, V3NavPlace place) {
    final nav = Navigator.of(context);
    if (nav.canPop()) nav.popUntil((r) => r.isFirst);
    if (widget.onSelectNavPlace != null) return widget.onSelectNavPlace!(place);
    AppShell.maybeNavigateTo(context, switch (place) {
      V3NavPlace.home => 'home',
      V3NavPlace.money => 'money',
      V3NavPlace.time => 'day',
      V3NavPlace.more => 'more',
    });
  }

  Widget? _bottomBar(BuildContext context) {
    final insideShell = context.findAncestorWidgetOfExactType<V3Shell>() != null;
    if (!widget.hasBottomNav || insideShell) return null;
    return Builder(
      builder: (navContext) => V3Nav(
        selected: V3NavPlace.home,
        onSelect: (p) => _handleNavSelect(navContext, p),
        onAdd: () => V3AddFlow.show(navContext, anchor: ref.homeNow()),
      ),
    );
  }

  Size _tileShape(BuildContext context) =>
      widget.tileSize ??
      V3PhotoWidget.lastTileSize ??
      V3PhotoWidget.tileSizeFor(MediaQuery.sizeOf(context).width, textScale: MediaQuery.textScalerOf(context).scale(1));

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(v3HomePhotoProvider);
    final i = state.photos.indexWhere((p) => p.id == widget.photoId);
    if (i >= 0) {
      _watch(state.imageFor(i));
      _focus ??= state.photos[i].focus ?? HomePhotoFocus.centre;
    }
    final graphite = V3Text.secondary.copyWith(color: V3Colors.graphite);
    void cancel() => unawaited(Navigator.of(context).maybePop(false));

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        V3BackButton(label: V3HomePhotoAdjustCopy.cancel, onTap: cancel),
        const SizedBox(height: V3Space.gridGap),
        Semantics(
          header: true,
          child: Text(V3HomePhotoAdjustCopy.title, style: V3Text.pageTitle.copyWith(color: V3Colors.ink)),
        ),
      ],
    );

    final tile = _tileShape(context);
    final body = i < 0
        ? const SizedBox.shrink()
        : LayoutBuilder(
            builder: (context, c) {
              final w = c.maxWidth;
              _frame = Size(w, w * tile.height / tile.width);
              final f = _shown;
              final movable = _range == null || _canMoveX || _canMoveY;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    movable ? V3HomePhotoAdjustCopy.hint : V3HomePhotoAdjustCopy.fits,
                    key: V3HomePhotoAdjustPage.hintKey,
                    style: graphite,
                  ),
                  const SizedBox(height: V3Space.gridGap),
                  Semantics(
                    image: true,
                    label: V3HomePhotoAdjustCopy.frameLabel,
                    value: V3HomePhotoAdjustCopy.position(f),
                    excludeSemantics: true,
                    child: GestureDetector(
                      key: V3HomePhotoAdjustPage.frameKey,
                      behavior: HitTestBehavior.opaque,
                      onPanUpdate: _drag,
                      child: SizedBox.fromSize(
                        size: _frame,
                        child: CoveShape.clip(
                          V3Radius.card,
                          V3HomePhotoImage(image: state.imageFor(i), focus: f),
                          smoothing: V3Radius.smoothing,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: V3Space.gridGap),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: V3Space.sm,
                    runSpacing: V3Space.xs,
                    children: [
                      _MoveButton(
                        key: V3HomePhotoAdjustPage.leftKey,
                        label: V3HomePhotoAdjustCopy.left,
                        icon: V3IconKey.chevronLeft,
                        onTap: _canMoveX && f.x > _range!.minX + 1e-6 ? () => _nudge(-HomePhotoFocus.step, 0) : null,
                      ),
                      _MoveButton(
                        key: V3HomePhotoAdjustPage.upKey,
                        label: V3HomePhotoAdjustCopy.up,
                        icon: V3IconKey.chevronUp,
                        onTap: _canMoveY && f.y > _range!.minY + 1e-6 ? () => _nudge(0, -HomePhotoFocus.step) : null,
                      ),
                      _MoveButton(
                        key: V3HomePhotoAdjustPage.downKey,
                        label: V3HomePhotoAdjustCopy.down,
                        icon: V3IconKey.chevronDown,
                        onTap: _canMoveY && f.y < _range!.maxY - 1e-6 ? () => _nudge(0, HomePhotoFocus.step) : null,
                      ),
                      _MoveButton(
                        key: V3HomePhotoAdjustPage.rightKey,
                        label: V3HomePhotoAdjustCopy.right,
                        icon: V3IconKey.chevronRight,
                        onTap: _canMoveX && f.x < _range!.maxX - 1e-6 ? () => _nudge(HomePhotoFocus.step, 0) : null,
                      ),
                      V3Button.quiet(
                        key: V3HomePhotoAdjustPage.resetKey,
                        label: V3HomePhotoAdjustCopy.reset,
                        onPressed: f.isCentre ? null : _reset,
                      ),
                    ],
                  ),
                  const SizedBox(height: V3Space.lg),
                  V3Button.primary(
                    key: V3HomePhotoAdjustPage.saveKey,
                    label: V3HomePhotoAdjustCopy.save,
                    expand: true,
                    onPressed: _save,
                  ),
                  const SizedBox(height: V3Space.sm),
                  V3Button.secondary(
                    key: V3HomePhotoAdjustPage.cancelKey,
                    label: V3HomePhotoAdjustCopy.cancel,
                    expand: true,
                    onPressed: cancel,
                  ),
                ],
              );
            },
          );

    return V3Scaffold(
      key: V3HomePhotoAdjustPage.pageKey,
      hasBottomNav: widget.hasBottomNav,
      topPadding: V3Scaffold.backHeaderTopPaddingFor(context),
      headerGap: V3Space.lg,
      bottomBar: _bottomBar(context),
      header: header,
      body: body,
    );
  }
}

/// A round white button with a chevron, in a 48 dp target; ghost when the
/// photo cannot go further that way.
class _MoveButton extends StatelessWidget {
  final String label;
  final V3IconKey icon;
  final VoidCallback? onTap;
  const _MoveButton({super.key, required this.label, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(V3Radius.pill, smoothing: V3Radius.smoothing);
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: V3Colors.paper,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: SizedBox(
            width: V3Size.minTapTarget,
            height: V3Size.minTapTarget,
            child: Center(
              child: V3Icons.of(
                icon,
                size: V3Size.navIcon,
                color: onTap == null ? V3Colors.ghost : V3Colors.ink,
                excludeFromSemantics: true,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
