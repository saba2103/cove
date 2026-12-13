import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../../features/app_shell.dart' show AppShell;
import '../add/v3_add_picker_sheet.dart' show V3AddFlow;
import '../add/v3_inline_mono_text.dart';
import '../shell/v3_nav.dart';
import '../shell/v3_shell.dart' show V3Shell;
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_back_button.dart';
import '../widgets/v3_icons.dart';
import '../widgets/v3_photo_viewer.dart';
import '../widgets/v3_pinned_header.dart';
import '../widgets/v3_scaffold.dart';
import '../widgets/v3_toast.dart';
import 'home_headline.dart' show HomeNowWidgetRef;
import 'home_photo_focus.dart';
import 'home_photo_store.dart';
import 'v3_home_photo_adjust_page.dart';
import 'v3_home_photo_controller.dart';
import 'widgets/photo_carousel.dart';

/// The words of the gallery (`V3.11e`). PROPOSED, NO-FRAME: Ancy confirms
/// wording in `V3.11g`.
abstract final class V3HomePhotosCopy {
  static const String title = 'Photos of the two of you';
  static String count(int n) => '$n of ${HomePhotoStore.maxPhotos} photos';
  static const String add = 'Add photos';
  static const String arriving = 'On its way';
  static const String arrivingLabel = 'A photo on its way from the other phone';
  static const String moveEarlier = 'Move earlier';
  static const String moveLater = 'Move later';
  static const String adjust = 'Adjust position';
  static const String remove = 'Remove photo';
  static const String removed = 'Photo taken off Home';
  static const String moved = 'Photo moved';
  static String added(int n) => n == 1 ? 'Photo added to Home' : '$n photos added to Home';
}

/// The Home photos gallery (`V3.11e`, Saba's finding 21): every photo of
/// the home, for both of you to add, remove and reorder. Opens from the
/// photo tile on Home. Changes from the other phone show as they arrive.
// NO-FRAME: the whole page (built from Bills' header, the Home photo tile and
// the paper viewer). Its bar is Home's, with Home selected.
class V3HomePhotosPage extends ConsumerStatefulWidget {
  static const String routeName = '/v3/home/photos';
  static const ValueKey<String> pageKey = ValueKey<String>('v3_home_photos_page');
  static const ValueKey<String> backKey = ValueKey<String>('v3_home_photos_back');
  static const ValueKey<String> addKey = ValueKey<String>('v3_home_photos_add');
  static const ValueKey<String> countKey = ValueKey<String>('v3_home_photos_count');
  static const ValueKey<String> limitKey = ValueKey<String>('v3_home_photos_limit');
  static const ValueKey<String> emptyKey = ValueKey<String>('v3_home_photos_empty');
  static const ValueKey<String> gridKey = ValueKey<String>('v3_home_photos_grid');
  static ValueKey<String> tileKey(String id) => ValueKey<String>('v3_home_photos_tile_$id');
  static ValueKey<String> removeKey(String id) => ValueKey<String>('v3_home_photos_remove_$id');
  static ValueKey<String> damagedKey(String id) => ValueKey<String>('v3_home_photos_damaged_$id');
  static ValueKey<String> arrivingKey(int i) => ValueKey<String>('v3_home_photos_arriving_$i');

  final bool hasBottomNav;
  final ValueChanged<V3NavPlace>? onSelectNavPlace;

  const V3HomePhotosPage({super.key, this.hasBottomNav = true, this.onSelectNavPlace});

  static Future<void> push(
    BuildContext context, {
    bool hasBottomNav = true,
    ValueChanged<V3NavPlace>? onSelectNavPlace,
  }) =>
      Navigator.of(context).push<void>(
        CupertinoPageRoute<void>(
          settings: const RouteSettings(name: routeName),
          builder: (_) => V3HomePhotosPage(hasBottomNav: hasBottomNav, onSelectNavPlace: onSelectNavPlace),
        ),
      );

  @override
  ConsumerState<V3HomePhotosPage> createState() => _V3HomePhotosPageState();
}

class _V3HomePhotosPageState extends ConsumerState<V3HomePhotosPage> {
  final GlobalKey<V3ToastHostState> _localToastHost = GlobalKey();
  final ScrollController _scroll = ScrollController();
  bool _busy = false;

  V3HomePhotoNotifier get _photos => ref.read(v3HomePhotoProvider.notifier);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _toast(String message, {VoidCallback? onUndo}) {
    final host = V3ToastHost.maybeOf(context) ?? _localToastHost.currentState;
    host?.show(CoveToastEntry(message: message, onUndo: onUndo));
  }

  Future<void> _add() async {
    if (_busy) return;
    _busy = true;
    try {
      final result = await _photos.pickAndAddPhotos();
      if (!mounted || result == null) return;
      if (result.overLimit) {
        _toast(kV3HomePhotoLimitMessage);
      } else if (result.added > 0) {
        _toast(V3HomePhotosCopy.added(result.added));
      }
    } finally {
      _busy = false;
    }
  }

  Future<void> _remove(String id) async {
    final removed = await _photos.remove(id);
    if (!mounted) return;
    _toast(
      V3HomePhotosCopy.removed,
      onUndo: removed == null ? null : () => unawaited(_photos.restore(removed)),
    );
  }

  Future<void> _move(List<String> ids, String id, int to) async {
    final from = ids.indexOf(id);
    if (from < 0 || to < 0 || to >= ids.length || to == from) return;
    final next = [...ids]..removeAt(from);
    next.insert(to, id);
    await _photos.reorder(next);
    if (!mounted) return;
    _toast(V3HomePhotosCopy.moved);
  }

  void _open(V3HomePhotoState state, int i) {
    final ids = [for (final p in state.photos) p.id];
    unawaited(V3PhotoViewerPage.push(
      context,
      pages: [for (final p in state.photos) () async => p.bytes],
      initialPage: i,
      counterNoun: 'Photo',
      // The viewer closes, so Save comes back to the gallery and its toast.
      onAdjust: (page) {
        Navigator.of(context).pop();
        unawaited(_adjust(ids[page]));
      },
    ));
  }

  /// Opens the adjust screen for photo [id] (`V3.11i`); a save shows a
  /// toast with Undo.
  Future<void> _adjust(String id) async {
    final before = _focusOf(id);
    final saved = await V3HomePhotoAdjustPage.push(
      context,
      photoId: id,
      hasBottomNav: widget.hasBottomNav,
      onSelectNavPlace: widget.onSelectNavPlace,
    );
    if (!mounted || saved != true) return;
    _toast(
      V3HomePhotoAdjustCopy.saved,
      onUndo: () => unawaited(_photos.setFocus(id, before)),
    );
  }

  HomePhotoFocus _focusOf(String id) {
    for (final p in ref.read(v3HomePhotoProvider).photos) {
      if (p.id == id) return p.focus ?? HomePhotoFocus.centre;
    }
    return HomePhotoFocus.centre;
  }

  void _handleNavSelect(BuildContext context, V3NavPlace place) {
    final nav = Navigator.of(context);
    if (place == V3NavPlace.home) {
      if (_scroll.hasClients && _scroll.offset > 0) {
        _scroll.jumpTo(0);
        return;
      }
      if (nav.canPop()) {
        unawaited(nav.maybePop());
      } else {
        widget.onSelectNavPlace?.call(place);
      }
      return;
    }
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

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(v3HomePhotoProvider);
    final held = state.heldCount;
    final full = held >= HomePhotoStore.maxPhotos;
    final graphite = V3Text.secondary.copyWith(color: V3Colors.graphite);

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            V3BackButton(key: V3HomePhotosPage.backKey, onTap: () => Navigator.of(context).maybePop()),
            V3Pinned(child: _AddButton(onTap: full ? null : _add)),
          ],
        ),
        const SizedBox(height: V3Space.gridGap),
        Semantics(
          header: true,
          child: Text(V3HomePhotosCopy.title, style: V3Text.pageTitle.copyWith(color: V3Colors.ink)),
        ),
        if (held > 0) ...[
          const SizedBox(height: V3Space.xs),
          V3InlineMonoText(
            key: V3HomePhotosPage.countKey,
            text: V3HomePhotosCopy.count(held),
            proseStyle: graphite,
            monoStyle: V3Text.monoRow.copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite),
          ),
        ],
        // NO-FRAME: the limit reached, a plain line under the count.
        if (full) ...[
          const SizedBox(height: V3Space.xs),
          V3InlineMonoText(
            key: V3HomePhotosPage.limitKey,
            text: kV3HomePhotoLimitMessage,
            proseStyle: graphite,
            monoStyle: V3Text.monoRow.copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite),
          ),
        ],
      ],
    );

    final empty = held == 0 && state.arriving == 0;
    final page = V3Scaffold(
      key: V3HomePhotosPage.pageKey,
      controller: _scroll,
      hasBottomNav: widget.hasBottomNav,
      topPadding: V3Scaffold.backHeaderTopPaddingFor(context),
      headerGap: V3Space.lg,
      bottomBar: _bottomBar(context),
      header: header,
      body: empty ? _EmptyCard(onTap: _add) : _grid(state),
    );
    if (V3ToastHost.maybeOf(context) != null) return page;
    return V3ToastHost(key: _localToastHost, aboveNavBar: widget.hasBottomNav, child: page);
  }

  Widget _grid(V3HomePhotoState state) {
    final photos = state.photos;
    final ids = [for (final p in photos) p.id, ...state.damagedIds];
    final n = photos.length;
    return LayoutBuilder(
      builder: (context, c) {
        const cols = 3;
        const gap = V3Space.sm;
        final side = ((c.maxWidth - gap * (cols - 1)) / cols).floorToDouble();
        Widget sized(Widget child) => SizedBox(width: side, height: side, child: child);
        return Wrap(
          key: V3HomePhotosPage.gridKey,
          spacing: gap,
          runSpacing: gap,
          children: [
            for (var i = 0; i < n; i++)
              sized(_PhotoTile(
                key: V3HomePhotosPage.tileKey(photos[i].id),
                id: photos[i].id,
                image: state.imageFor(i),
                focus: state.focusFor(i),
                label: V3HomePhotoCarousel.label(i, n),
                side: side,
                onOpen: () => _open(state, i),
                onRemove: () => _remove(photos[i].id),
                onMoveEarlier: i > 0 ? () => _move(ids, photos[i].id, i - 1) : null,
                onMoveLater: i < n - 1 ? () => _move(ids, photos[i].id, i + 1) : null,
                onAdjust: () => _adjust(photos[i].id),
                onDropped: (dragged) => _move(ids, dragged, i),
              )),
            for (final id in state.damagedIds)
              sized(_DamagedTile(key: V3HomePhotosPage.damagedKey(id), id: id, onRemove: () => _remove(id))),
            for (var i = 0; i < state.arriving; i++) sized(_ArrivingTile(key: V3HomePhotosPage.arrivingKey(i))),
          ],
        );
      },
    );
  }
}

/// Bills' round white `+` with a burnt plus; ghost when Home is full.
class _AddButton extends StatelessWidget {
  final VoidCallback? onTap;
  const _AddButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final hitShape = CoveShape.border(V3Radius.pill, smoothing: V3Radius.smoothing);
    final mark = onTap == null ? V3Colors.ghost : V3Colors.ink;
    Widget bar(double w, double h) => Container(
      width: w,
      height: h,
      decoration: CoveShape.decoration(V3Size.hairline, color: mark, smoothing: V3Radius.smoothing),
    );
    return Semantics(
      key: V3HomePhotosPage.addKey,
      button: true,
      enabled: onTap != null,
      onTap: onTap,
      label: V3HomePhotosCopy.add,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: hitShape,
          onTap: onTap,
          child: SizedBox(
            width: V3Size.minTapTarget,
            height: V3Size.minTapTarget,
            child: Align(
              alignment: Alignment.centerRight,
              child: Container(
                width: V3Size.iconPlate,
                height: V3Size.iconPlate,
                decoration: CoveShape.decoration(V3Radius.pill, color: V3Colors.paper, smoothing: V3Radius.smoothing),
                child: Center(
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      bar(V3Size.linkArrow, V3Size.avatarRing),
                      bar(V3Size.avatarRing, V3Size.linkArrow),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// No photo yet: Home's empty photo card, full width.
class _EmptyCard extends StatelessWidget {
  final VoidCallback onTap;
  const _EmptyCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(V3Radius.card, smoothing: V3Radius.smoothing);
    return Semantics(
      key: V3HomePhotosPage.emptyKey,
      container: true,
      button: true,
      onTap: onTap,
      label: 'Add a photo of you two. Pin a favourite to Home.',
      excludeSemantics: true,
      child: Material(
        color: V3Colors.paper,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(V3Space.cardPadding),
            child: Row(
              children: [
                Container(
                  width: V3Size.iconPlate,
                  height: V3Size.iconPlate,
                  decoration: const ShapeDecoration(color: V3Colors.mist, shape: CircleBorder()),
                  alignment: Alignment.center,
                  child: V3Icons.of(V3IconKey.camera, color: V3Colors.graphite, excludeFromSemantics: true),
                ),
                const SizedBox(width: V3Space.gridGap),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Add a photo of you two', style: V3Text.pill.copyWith(color: V3Colors.ink)),
                      const SizedBox(height: V3Space.xxs),
                      Text('Pin a favourite to Home.', style: V3Text.small.copyWith(color: V3Colors.graphite)),
                    ],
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

/// One photo: tap to see it full screen, long-press and drag onto another
/// to move it, the corner button to remove it. A screen reader and a
/// keyboard get Move earlier and Move later (Alt + arrows), and Delete; a
/// screen reader also gets Adjust position (`V3.11i`).
class _PhotoTile extends StatefulWidget {
  final String id;
  final ImageProvider image;
  final HomePhotoFocus? focus;
  final String label;
  final double side;
  final VoidCallback onOpen;
  final VoidCallback onRemove;
  final VoidCallback? onMoveEarlier;
  final VoidCallback? onMoveLater;
  final VoidCallback onAdjust;
  final ValueChanged<String> onDropped;

  const _PhotoTile({
    super.key,
    required this.id,
    required this.image,
    this.focus,
    required this.onAdjust,
    required this.label,
    required this.side,
    required this.onOpen,
    required this.onRemove,
    required this.onMoveEarlier,
    required this.onMoveLater,
    required this.onDropped,
  });

  @override
  State<_PhotoTile> createState() => _PhotoTileState();
}

class _PhotoTileState extends State<_PhotoTile> {
  bool _over = false;

  Widget _picture() => SizedBox(
    width: widget.side,
    height: widget.side,
    child: CoveShape.clip(
      V3Radius.card,
      V3HomePhotoImage(image: widget.image, focus: widget.focus),
      smoothing: V3Radius.smoothing,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final shape = CoveShape.border(V3Radius.card, smoothing: V3Radius.smoothing);
    final tile = CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        if (w.onMoveEarlier != null) const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): w.onMoveEarlier!,
        if (w.onMoveEarlier != null) const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): w.onMoveEarlier!,
        if (w.onMoveLater != null) const SingleActivator(LogicalKeyboardKey.arrowRight, alt: true): w.onMoveLater!,
        if (w.onMoveLater != null) const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): w.onMoveLater!,
        const SingleActivator(LogicalKeyboardKey.delete): w.onRemove,
        const SingleActivator(LogicalKeyboardKey.backspace): w.onRemove,
      },
      child: Semantics(
        container: true,
        button: true,
        image: true,
        label: w.label,
        onTap: w.onOpen,
        customSemanticsActions: <CustomSemanticsAction, VoidCallback>{
          if (w.onMoveEarlier != null) const CustomSemanticsAction(label: V3HomePhotosCopy.moveEarlier): w.onMoveEarlier!,
          if (w.onMoveLater != null) const CustomSemanticsAction(label: V3HomePhotosCopy.moveLater): w.onMoveLater!,
          const CustomSemanticsAction(label: V3HomePhotosCopy.adjust): w.onAdjust,
          const CustomSemanticsAction(label: V3HomePhotosCopy.remove): w.onRemove,
        },
        excludeSemantics: true,
        child: Material(
          color: Colors.transparent,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            customBorder: shape,
            onTap: w.onOpen,
            child: _picture(),
          ),
        ),
      ),
    );

    final draggable = LongPressDraggable<String>(
      data: w.id,
      feedback: Opacity(opacity: 0.85, child: _picture()),
      childWhenDragging: Opacity(opacity: 0.3, child: _picture()),
      child: tile,
    );

    return DragTarget<String>(
      onWillAcceptWithDetails: (d) {
        final ok = d.data != w.id;
        if (ok != _over) setState(() => _over = ok);
        return ok;
      },
      onLeave: (_) => setState(() => _over = false),
      onAcceptWithDetails: (d) {
        setState(() => _over = false);
        w.onDropped(d.data);
      },
      builder: (context, _, _) => Stack(
        fit: StackFit.expand,
        children: [
          draggable,
          if (_over)
            IgnorePointer(
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  shape: CoveShape.border(
                    V3Radius.card,
                    smoothing: V3Radius.smoothing,
                    side: const BorderSide(color: V3Colors.ink, width: V3Size.avatarRing),
                  ),
                ),
              ),
            ),
          Positioned(
            top: 0,
            right: 0,
            child: _RemoveButton(key: V3HomePhotosPage.removeKey(w.id), onTap: w.onRemove, label: '${V3HomePhotosCopy.remove}, ${w.label}'),
          ),
        ],
      ),
    );
  }
}

/// A small white round × in the tile's corner, in a 48 dp target.
class _RemoveButton extends StatelessWidget {
  final VoidCallback onTap;
  final String label;
  const _RemoveButton({super.key, required this.onTap, required this.label});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    onTap: onTap,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: V3Size.minTapTarget,
        height: V3Size.minTapTarget,
        child: Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: const EdgeInsets.all(V3Space.xs),
            child: Container(
              width: V3Size.navIcon + V3Space.sm,
              height: V3Size.navIcon + V3Space.sm,
              decoration: CoveShape.decoration(V3Radius.pill, color: V3Colors.paper, smoothing: V3Radius.smoothing),
              alignment: Alignment.center,
              child: V3Icons.of(V3IconKey.close, size: V3Size.linkArrow, color: V3Colors.ink, excludeFromSemantics: true),
            ),
          ),
        ),
      ),
    ),
  );
}

/// NO-FRAME: a photo the other phone is still sending. Calm and still.
class _ArrivingTile extends StatelessWidget {
  const _ArrivingTile({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: V3HomePhotosCopy.arrivingLabel,
    excludeSemantics: true,
    child: _QuietTile(icon: V3IconKey.image, text: V3HomePhotosCopy.arriving),
  );
}

/// NO-FRAME: a photo held here that will not open; it can be removed.
class _DamagedTile extends StatelessWidget {
  final String id;
  final VoidCallback onRemove;
  const _DamagedTile({super.key, required this.id, required this.onRemove});

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Semantics(
        label: kV3PhotoCannotOpen,
        excludeSemantics: true,
        child: const _QuietTile(icon: V3IconKey.alert, text: kV3PhotoCannotOpen),
      ),
      Positioned(
        top: 0,
        right: 0,
        child: _RemoveButton(
          key: V3HomePhotosPage.removeKey(id),
          onTap: onRemove,
          label: '${V3HomePhotosCopy.remove}, $kV3PhotoCannotOpen',
        ),
      ),
    ],
  );
}

class _QuietTile extends StatelessWidget {
  final V3IconKey icon;
  final String text;
  const _QuietTile({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: CoveShape.decoration(V3Radius.card, color: V3Colors.mist, smoothing: V3Radius.smoothing),
    child: Padding(
      padding: const EdgeInsets.all(V3Space.sm),
      // V3.11g: in a small tile with large text the words shrink to fit
      // rather than being cut off (320 wide at 1.3x clipped before).
      child: LayoutBuilder(
        builder: (context, box) => Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: box.maxWidth,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  V3Icons.of(icon, color: V3Colors.mid, excludeFromSemantics: true),
                  const SizedBox(height: V3Space.xs),
                  Text(
                    text,
                    textAlign: TextAlign.center,
                    style: V3Text.small.copyWith(color: V3Colors.graphite),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
