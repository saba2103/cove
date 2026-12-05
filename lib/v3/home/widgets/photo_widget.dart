import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shape/cove_shape.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../v3_home_actions.dart';
import '../v3_home_grid.dart' show V3HomeGrid;
import '../v3_home_photo_controller.dart';
import 'photo_carousel.dart';


/// Half-width Home `Photo` widget (`486:11273`, `486:11275`, `486:11484`).
///
/// - **Empty state (`486:11275`)**: solid white `paper` `r14` squircle card
///   with a `40×40dp` `mist` icon circle at top-left, `"Add a photo of you two"`,
///   and `"Pin a favourite to Home."`, opening `image_picker`. The chosen
///   photo is shared with the other phone (`V3.10d`, `home_photo_store.dart`).
/// - **Filled state**: full-bleed black-and-white `r14` squircle photo.
///   Two or more photos play as [V3HomePhotoCarousel] in the same box
///   (`V3.11e`). A tap opens the gallery ([openV3HomePhotos]).
/// - **Edit mode ([isEditing] == `true`)**: exposes accessible `48×48dp`
///   `Replace` and `Remove` controls.
class V3PhotoWidget extends ConsumerWidget {
  static const ValueKey<String> cardKey = ValueKey<String>('v3_photo_widget');
  static const ValueKey<String> emptyTileKey =
      ValueKey<String>('v3_photo_empty_tile');
  static const ValueKey<String> replaceButtonKey =
      ValueKey<String>('v3_photo_replace_button');
  static const ValueKey<String> removeButtonKey =
      ValueKey<String>('v3_photo_remove_button');

  static const double _kMinCardHeight =
      V3Size.spentTrackHeight + V3Size.illustrationSmall + V3Space.lg - V3Space.xxs;

  /// The size Home last drew the photo at (`V3.11i`), so the adjust screen's
  /// frame has exactly the tile's shape, even when a taller neighbour
  /// stretches it. Null until Home has drawn a photo.
  static Size? lastTileSize;

  /// The tile's size before Home has drawn it: half the content width (the
  /// whole width when Home stacks its cards), [_kMinCardHeight] tall.
  static Size tileSizeFor(double viewportWidth, {double textScale = 1}) {
    final content = viewportWidth - V3Space.pageMargin * 2;
    final stacked = textScale >= 1.5 || viewportWidth < V3HomeGrid.singleColumnViewportBreakpoint;
    return Size(stacked ? content : V3HomeGrid.halfColumnWidthFor(content), _kMinCardHeight);
  }

  final V3HomePhotoState state;
  final bool isEditing;
  final VoidCallback? onPickPhoto;
  final VoidCallback? onReplacePhoto;
  final VoidCallback? onRemovePhoto;

  /// Tap on a photo; opens the gallery by default (`V3.11e`).
  final VoidCallback? onOpenGallery;

  const V3PhotoWidget({
    super.key,
    required this.state,
    this.isEditing = false,
    this.onPickPhoto,
    this.onReplacePhoto,
    this.onRemovePhoto,
    this.onOpenGallery,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resolvedImage = state.resolveImageProvider();
    if (resolvedImage == null) {
      return _EmptyPhotoCard(
        key: cardKey,
        onTap: onPickPhoto ?? () => pickV3HomePhoto(context, ref),
      );
    }

    // V3.11f: the calm loader until the picture has decoded.
    final photoImage = V3HomePhotoImage(
      key: ValueKey<Object>((resolvedImage, state.revision)),
      image: resolvedImage,
      focus: state.focusFor(0),
      failedChild: _EmptyPhotoCard(
        onTap: onPickPhoto ?? () => pickV3HomePhoto(context, ref),
      ),
    );

    if (!isEditing) {
      final handleTapPhoto = onOpenGallery ?? () => openV3HomePhotos(context);
      if (state.photos.length > 1) {
        return KeyedSubtree(
          key: cardKey,
          child: _ReportTileSize(
            child: V3HomePhotoCarousel(
              state: state,
              height: _kMinCardHeight,
              onOpen: handleTapPhoto,
            ),
          ),
        );
      }
      return _ReportTileSize(child: Semantics(
        key: cardKey,
        container: true,
        button: true,
        image: true,
        focusable: true,
        enabled: true,
        onTap: handleTapPhoto,
        label: 'Photo of the two of you on Home.',
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: handleTapPhoto,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: _kMinCardHeight),
            child: CoveShape.clip(
              V3Radius.card,
              Stack(
                fit: StackFit.passthrough,
                children: [
                  SizedBox(
                    height: _kMinCardHeight,
                    child: photoImage,
                  ),
                ],
              ),
              smoothing: V3Radius.smoothing,
            ),
          ),
        ),
      ));
    }

    final handleReplace =
        onReplacePhoto ?? () => replaceV3HomePhoto(context, ref);
    final handleRemove =
        onRemovePhoto ?? () => removeV3HomePhotoWithUndo(context, ref);

    return ConstrainedBox(
      key: cardKey,
      constraints: const BoxConstraints(minHeight: _kMinCardHeight),
      child: CoveShape.clip(
        V3Radius.card,
        Stack(
          alignment: Alignment.bottomCenter,
          children: [
            SizedBox(
              width: double.infinity,
              height: _kMinCardHeight,
              child: Semantics(
                image: true,
                label: 'Photo of the two of you on Home.',
                child: photoImage,
              ),
            ),
            Positioned(
              left: V3Space.xs,
              right: V3Space.xs,
              bottom: V3Space.xs,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: V3Space.xs,
                runSpacing: V3Space.xxs,
                children: [
                  _EditPhotoOverlayAction(
                    key: replaceButtonKey,
                    semanticLabel: 'Replace photo',
                    icon: V3IconKey.camera,
                    label: 'Replace',
                    onTap: handleReplace,
                  ),
                  _EditPhotoOverlayAction(
                    key: removeButtonKey,
                    semanticLabel: 'Remove photo',
                    icon: V3IconKey.close,
                    onTap: handleRemove,
                  ),
                ],
              ),
            ),
          ],
        ),
        smoothing: V3Radius.smoothing,
      ),
    );
  }
}

/// Keeps the photo tile's laid-out size in [V3PhotoWidget.lastTileSize].
/// Draws nothing of its own.
class _ReportTileSize extends SingleChildRenderObjectWidget {
  const _ReportTileSize({required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderReportTileSize();
}

class _RenderReportTileSize extends RenderProxyBox {
  @override
  void performLayout() {
    super.performLayout();
    if (size.width > 0 && size.height > 0) V3PhotoWidget.lastTileSize = size;
  }
}

class _EmptyPhotoCard extends StatelessWidget {
  final VoidCallback onTap;

  const _EmptyPhotoCard({
    super.key,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.card,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      container: true,
      button: true,
      enabled: true,
      onTap: onTap,
      label: 'Photo: Add a photo of you two. Pin a favourite to Home.',
      excludeSemantics: true,
      child: ConstrainedBox(
        key: V3PhotoWidget.emptyTileKey,
        constraints: const BoxConstraints(
          minWidth: V3Size.minTapTarget,
          minHeight: V3PhotoWidget._kMinCardHeight,
        ),
        child: Material(
          color: V3Colors.paper,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            customBorder: shape,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(V3Space.cardPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: V3Size.iconPlate,
                    height: V3Size.iconPlate,
                    decoration: const ShapeDecoration(
                      color: V3Colors.mist,
                      shape: CircleBorder(),
                    ),
                    alignment: Alignment.center,
                    child: V3Icons.of(
                      V3IconKey.camera,
                      size: V3Size.navIcon,
                      color: V3Colors.graphite,
                      excludeFromSemantics: true,
                    ),
                  ),
                  const SizedBox(height: V3Space.gridGap),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Add a photo of you two',
                        style: V3Text.pill.copyWith(color: V3Colors.ink),
                      ),
                      const SizedBox(height: V3Space.xxs),
                      Text(
                        'Pin a favourite to Home.',
                        style: V3Text.small.copyWith(color: V3Colors.graphite),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EditPhotoOverlayAction extends StatelessWidget {
  final String semanticLabel;
  final V3IconKey icon;
  final String? label;
  final VoidCallback onTap;

  const _EditPhotoOverlayAction({
    super.key,
    required this.semanticLabel,
    required this.icon,
    this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final pillShape = CoveShape.border(
      V3Radius.pill,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      container: true,
      button: true,
      enabled: true,
      onTap: onTap,
      label: semanticLabel,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: V3Size.minTapTarget,
            minHeight: V3Size.minTapTarget,
          ),
          child: Center(
            widthFactor: 1.0,
            heightFactor: 1.0,
            child: Material(
              color: V3Colors.paper,
              shape: pillShape,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                customBorder: pillShape,
                onTap: onTap,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal:
                        label != null ? V3Space.sheetTopPadding : V3Space.sm,
                    vertical: V3Space.navPadding,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      V3Icons.of(
                        icon,
                        size: V3Size.linkArrow,
                        color: V3Colors.ink,
                        excludeFromSemantics: true,
                      ),
                      if (label != null) ...[
                        const SizedBox(width: V3Space.xs),
                        Text(
                          label!,
                          style: V3Text.small.copyWith(
                            fontWeight: FontWeight.w600,
                            color: V3Colors.ink,
                          ),
                        ),
                      ],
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
