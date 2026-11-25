import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shape/cove_shape.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../v3_home_actions.dart';
import '../v3_home_photo_controller.dart';

const ColorFilter _kPhotoGrayscaleFilter = ColorFilter.matrix(<double>[
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0, 0, 0, 1, 0,
]);

/// Half-width Home `Photo` widget (`486:11273`, `486:11484`).
///
/// - **Empty state**: dashed `r14` squircle tile reading
///   `"Add a photo of the two of you"`, opening `image_picker` and storing the
///   chosen photo locally in the app's documents folder (`v3_home_photos/`).
/// - **Filled state**: full-bleed black-and-white `r14` squircle photo.
/// - **Edit mode ([isEditing] == `true`)**: exposes accessible `48×48dp`
///   `Replace` and `Remove` controls (`V3.1e` Edit Home wires directly to
///   [isEditing]).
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

  final V3HomePhotoState state;
  final bool isEditing;
  final VoidCallback? onPickPhoto;
  final VoidCallback? onReplacePhoto;
  final VoidCallback? onRemovePhoto;

  const V3PhotoWidget({
    super.key,
    required this.state,
    this.isEditing = false,
    this.onPickPhoto,
    this.onReplacePhoto,
    this.onRemovePhoto,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resolvedImage = state.resolveImageProvider();
    if (resolvedImage == null) {
      return _EmptyDashedPhotoTile(
        key: cardKey,
        onTap: onPickPhoto ?? () => pickV3HomePhoto(context, ref),
      );
    }

    final photoImage = ColorFiltered(
      colorFilter: _kPhotoGrayscaleFilter,
      child: Image(
        key: ValueKey<Object>((resolvedImage, state.revision)),
        image: resolvedImage,
        fit: BoxFit.cover,
        alignment: Alignment.center,
        errorBuilder: (context, error, stackTrace) => _EmptyDashedPhotoTile(
          onTap: onPickPhoto ?? () => pickV3HomePhoto(context, ref),
        ),
      ),
    );

    if (!isEditing) {
      return Semantics(
        key: cardKey,
        container: true,
        image: true,
        label: 'Photo of the two of you on Home.',
        excludeSemantics: true,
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
      );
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

class _EmptyDashedPhotoTile extends StatelessWidget {
  final VoidCallback onTap;

  const _EmptyDashedPhotoTile({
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
      label: 'Photo: Add a photo of the two of you.',
      excludeSemantics: true,
      child: ConstrainedBox(
        key: V3PhotoWidget.emptyTileKey,
        constraints: const BoxConstraints(
          minWidth: V3Size.minTapTarget,
          minHeight: V3PhotoWidget._kMinCardHeight,
        ),
        child: CustomPaint(
          foregroundPainter: const _DashedPhotoCardBorderPainter(),
          child: Material(
            color: V3Colors.paper.withValues(alpha: 0.65),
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
                        color: V3Colors.paper,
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
                    const SizedBox(height: V3Space.md),
                    Text(
                      'Add a photo of the two of you',
                      style: V3Text.pill.copyWith(color: V3Colors.ink),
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
                    horizontal: label != null ? V3Space.sheetTopPadding : V3Space.sm,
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

class _DashedPhotoCardBorderPainter extends CustomPainter {
  const _DashedPhotoCardBorderPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    const strokeW = V3Size.iconStroke;
    final inset = strokeW / 2.0;
    final rect = Rect.fromLTWH(
      inset,
      inset,
      math.max(0.0, size.width - strokeW),
      math.max(0.0, size.height - strokeW),
    );
    final outline = smoothCornerPath(
      rect,
      radius: V3Radius.card,
      smoothing: V3Radius.smoothing,
    );

    final paint = Paint()
      ..color = V3Colors.midMark
      ..strokeWidth = strokeW
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const dashLength = V3Space.navPadding;
    const gapLength = V3Space.xs + V3Size.hairline;

    for (final metric in outline.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + dashLength, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashLength + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedPhotoCardBorderPainter oldDelegate) =>
      false;
}
