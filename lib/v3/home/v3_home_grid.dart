import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/shape/cove_shape.dart';
import '../launch/v3_launch_handoff.dart';
import '../theme/v3_tokens.dart';
import 'home_widget_registry.dart';
import 'v3_home_data.dart';
import 'v3_home_edit_sheets.dart';
import 'v3_home_money_left_data.dart';
import 'v3_home_more_widgets_data.dart';
import 'v3_home_time_widgets_data.dart';
import 'v3_home_photo_controller.dart';
import 'v3_home_savings_data.dart';
import 'widgets/big_days_widget.dart';
import 'widgets/bills_widget.dart';
import 'widgets/documents_widget.dart';
import 'widgets/free_together_widget.dart';
import 'widgets/goal_widget.dart';
import 'widgets/habit_widget.dart';
import 'widgets/loan_free_widget.dart';
import 'widgets/money_left_widget.dart';
import 'widgets/mood_widget.dart';
import 'widgets/next_plan_widget.dart';
import 'widgets/photo_widget.dart';
import 'widgets/routines_widget.dart';
import 'widgets/savings_widget.dart';
import 'widgets/spent_widget.dart';
import 'widgets/todo_widget.dart';

/// Visual block emitted by [V3HomeGrid]'s dense 2-column bin-packer.
sealed class _PackedGridBlock {
  const _PackedGridBlock();
}

final class _WideBlock extends _PackedGridBlock {
  final HomeWidgetKind kind;
  const _WideBlock(this.kind);
}

final class _SingleHalfBlock extends _PackedGridBlock {
  final HomeWidgetKind kind;
  final int column;
  const _SingleHalfBlock(this.kind, {required this.column});
}

final class _PairHalfBlock extends _PackedGridBlock {
  final HomeWidgetKind left;
  final HomeWidgetKind right;
  const _PairHalfBlock({required this.left, required this.right});
}

final class _TallSpanBlock extends _PackedGridBlock {
  final HomeWidgetKind tallKind;
  final int tallColumn; // 0 = left, 1 = right
  final List<HomeWidgetKind> companionHalfs; // 0, 1, or 2 half widgets

  const _TallSpanBlock({
    required this.tallKind,
    required this.tallColumn,
    required this.companionHalfs,
  });
}

/// Callback invoked when dragging or moving a visible widget from [fromIndex]
/// to [toIndex].
typedef V3HomeReorderCallback = void Function(int fromIndex, int toIndex);

/// Callback invoked when tapping a widget body in Edit mode (`WCAG 2.5.7`).
typedef V3HomeEditSlotTapCallback = void Function(
  HomeWidgetKind kind,
  int visibleIndex,
  int visibleCount,
);

/// Packs available [HomeWidgetKind] cards into a two-column Home grid (`486:11475`,
/// Edit Home `486:11595`, and Add a widget preview `486:11634`):
/// - At `393dp` viewport (`353dp` content width), two `half` columns sit `12dp`
///   ([V3Space.gridGap]) apart (`170.5dp` each), `wide` widgets span all
///   `353dp`, and `isTall` widgets (`Habit`) span two rows (`340dp`) alongside
///   up to two stacked `half` cards in the opposite column (`486:11481`).
/// - Under large accessibility text scales (`>= 1.5x`, e.g. `2.0x` WCAG 1.4.4),
///   all cards stack cleanly into single-column rows so enlarged figures never
///   clip or overflow.
/// - In Edit mode ([isEditing] == `true`), each widget renders a top-left `"−"`
///   remove badge (`26×26dp` ink circle backed by a `48×48dp` target), supports
///   long-press drag-to-reorder with a dashed burnt squircle drop indicator,
///   opens the non-drag move/remove sheet on body tap (`WCAG 2.5.7`), and
///   exposes `"Move earlier"`, `"Move later"`, and `"Remove"` as
///   [CustomSemanticsAction]s.
class V3HomeGrid extends ConsumerStatefulWidget {
  static const CustomSemanticsAction moveEarlierSemanticsAction =
      CustomSemanticsAction(label: 'Move earlier');
  static const CustomSemanticsAction moveLaterSemanticsAction =
      CustomSemanticsAction(label: 'Move later');
  static const CustomSemanticsAction removeSemanticsAction =
      CustomSemanticsAction(label: 'Remove');

  /// Viewport width below which half-width Home widgets collapse to a single
  /// column (`320dp` stays two columns; `< 300dp` goes to one column).
  static const double singleColumnViewportBreakpoint = 300.0;

  /// Content width corresponding to [singleColumnViewportBreakpoint] after
  /// horizontal `20dp` page margins (`260dp`).
  static const double singleColumnContentBreakpoint =
      singleColumnViewportBreakpoint - V3Space.pageMargin * 2;

  /// Optional snapshot override (used by [V3AddWidgetSheet] previews and
  /// standalone widget tests). When `null` (live [V3Home]), [V3HomeGrid]
  /// watches only widget order and availability while each slot subscribes to
  /// its own per-widget provider so changing one widget's data never rebuilds
  /// the whole grid.
  final V3HomeData? data;
  final List<HomeWidgetKind>? order;
  final bool isEditing;
  final VoidCallback? onLongPressEnterEdit;
  final V3HomeReorderCallback? onReorderVisible;
  final ValueChanged<HomeWidgetKind>? onRemoveWidget;
  final ValueChanged<HomeWidgetKind>? onMoveEarlier;
  final ValueChanged<HomeWidgetKind>? onMoveLater;
  final V3HomeEditSlotTapCallback? onTapEditSlot;
  final ValueChanged<HomeWidgetKind>? onTapPreview;

  const V3HomeGrid({
    super.key,
    this.data,
    this.order,
    this.isEditing = false,
    this.onLongPressEnterEdit,
    this.onReorderVisible,
    this.onRemoveWidget,
    this.onMoveEarlier,
    this.onMoveLater,
    this.onTapEditSlot,
    this.onTapPreview,
    this.columnGap = V3Space.gridGap,
  });

  /// Gap between the two half columns: `12` on Home, `11` in Add a widget
  /// (692:12858: 171 + 11 + 171 = 353, `V3.12i`). Rows stay `12` apart.
  final double columnGap;

  static ValueKey<String> slotKey(HomeWidgetKind kind) =>
      ValueKey<String>('v3_home_slot_${kind.name}');

  static ValueKey<String> removeBadgeKey(HomeWidgetKind kind) =>
      ValueKey<String>('v3_home_remove_${kind.name}');

  static ValueKey<String> dropIndicatorKey(HomeWidgetKind kind) =>
      ValueKey<String>('v3_home_drop_indicator_${kind.name}');

  /// Computes half-column card width for a given [contentWidth] (`(w - 12) / 2`).
  static double halfColumnWidthFor(
    double contentWidth, {
    double gap = V3Space.gridGap,
  }) =>
      math.max(0.0, (contentWidth - gap) / 2.0);

  /// Dense 2-column `(row, col)` placement matching `home.js` lines 111–114.
  static List<_PackedGridBlock> _packBlocks(
    List<HomeWidgetKind> kinds, {
    required bool stackHalfCards,
  }) {
    if (stackHalfCards) {
      return kinds.map(_WideBlock.new).toList(growable: false);
    }

    final grid = <List<HomeWidgetKind?>>[];
    final placements = <HomeWidgetKind, ({int r, int c, int w, int h})>{};

    bool isFree(int r, int c) {
      if (r >= grid.length) return true;
      return grid[r][c] == null;
    }

    void occupy(int r, int c, HomeWidgetKind kind) {
      while (grid.length <= r) {
        grid.add(<HomeWidgetKind?>[null, null]);
      }
      grid[r][c] = kind;
    }

    for (final kind in kinds) {
      final spec = HomeWidgetRegistry.specFor(kind);
      final w = spec.size == HomeWidgetSize.wide ? 2 : 1;
      final h = spec.isTall ? 2 : 1;

      for (var r = 0; ; r++) {
        var placed = false;
        for (var c = 0; c + w <= 2; c++) {
          var fits = true;
          for (var dy = 0; dy < h; dy++) {
            for (var dx = 0; dx < w; dx++) {
              if (!isFree(r + dy, c + dx)) {
                fits = false;
                break;
              }
            }
            if (!fits) break;
          }
          if (fits && h == 2 && r > 0) {
            final otherCol = 1 - c;
            final aboveOther = grid.length > r ? grid[r][otherCol] : null;
            if (aboveOther != null) {
              final p = placements[aboveOther]!;
              if (p.h == 2 && p.r != r) {
                fits = false;
              }
            }
          }
          if (fits) {
            for (var dy = 0; dy < h; dy++) {
              for (var dx = 0; dx < w; dx++) {
                occupy(r + dy, c + dx, kind);
              }
            }
            placements[kind] = (r: r, c: c, w: w, h: h);
            placed = true;
            break;
          }
        }
        if (placed) break;
      }
    }

    final blocks = <_PackedGridBlock>[];
    var r = 0;
    while (r < grid.length) {
      final left = grid[r][0];
      final right = grid[r][1];

      if (left == null && right == null) {
        r++;
        continue;
      }

      if (left != null && left == right) {
        blocks.add(_WideBlock(left));
        r++;
        continue;
      }

      final leftP = left != null ? placements[left] : null;
      final rightP = right != null ? placements[right] : null;

      if (leftP != null && leftP.h == 2 && leftP.r == r) {
        final companions = <HomeWidgetKind>[];
        if (right != null) companions.add(right);
        if (r + 1 < grid.length) {
          final lowerRight = grid[r + 1][1];
          if (lowerRight != null && lowerRight != right) {
            companions.add(lowerRight);
          }
        }
        blocks.add(
          _TallSpanBlock(
            tallKind: left!,
            tallColumn: 0,
            companionHalfs: companions,
          ),
        );
        r += 2;
        continue;
      }

      if (rightP != null && rightP.h == 2 && rightP.r == r) {
        final companions = <HomeWidgetKind>[];
        if (left != null) companions.add(left);
        if (r + 1 < grid.length) {
          final lowerLeft = grid[r + 1][0];
          if (lowerLeft != null && lowerLeft != left) {
            companions.add(lowerLeft);
          }
        }
        blocks.add(
          _TallSpanBlock(
            tallKind: right!,
            tallColumn: 1,
            companionHalfs: companions,
          ),
        );
        r += 2;
        continue;
      }

      if (left != null && right != null) {
        blocks.add(_PairHalfBlock(left: left, right: right));
      } else if (left != null) {
        blocks.add(_SingleHalfBlock(left, column: 0));
      } else if (right != null) {
        blocks.add(_SingleHalfBlock(right, column: 1));
      }
      r++;
    }

    return blocks;
  }

  @override
  ConsumerState<V3HomeGrid> createState() => _V3HomeGridState();
}

class _LiveHomeWidgetSlot extends ConsumerWidget {
  final HomeWidgetKind kind;
  final bool isEditing;

  const _LiveHomeWidgetSlot({
    required this.kind,
    required this.isEditing,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    switch (kind) {
      case HomeWidgetKind.spent:
        return V3SpentWidget(data: ref.watch(v3SpentWidgetDataProvider));
      case HomeWidgetKind.bills:
        return V3BillsWidget(data: ref.watch(v3BillsWidgetDataProvider));
      case HomeWidgetKind.nextPlan:
        return V3NextPlanWidget(data: ref.watch(v3NextPlanWidgetDataProvider));
      case HomeWidgetKind.habit:
        return V3HabitWidget(data: ref.watch(v3HabitWidgetDataProvider));
      case HomeWidgetKind.todo:
        return V3TodoWidget(data: ref.watch(v3TodoWidgetDataProvider));
      case HomeWidgetKind.loanFree:
        final loanFree = ref.watch(v3LoanFreeWidgetDataProvider);
        if (loanFree == null) return const SizedBox.shrink();
        return V3LoanFreeWidget(data: loanFree);
      case HomeWidgetKind.photo:
        return V3PhotoWidget(
          state: ref.watch(v3HomePhotoProvider),
          isEditing: isEditing,
        );
      case HomeWidgetKind.goal:
        final goals = ref.watch(v3GoalWidgetDataProvider);
        if (goals == null) return const SizedBox.shrink();
        return V3GoalWidget(data: goals);
      case HomeWidgetKind.savings:
        final savings = ref.watch(v3SavingsWidgetDataProvider);
        if (savings == null) return const SizedBox.shrink();
        return V3SavingsWidget(data: savings);
      case HomeWidgetKind.bigDays:
        final bigDays = ref.watch(v3BigDaysWidgetDataProvider);
        if (bigDays == null) return const SizedBox.shrink();
        return V3BigDaysWidget(data: bigDays);
      case HomeWidgetKind.mood:
        return V3MoodWidget(data: ref.watch(v3MoodWidgetDataProvider));
      case HomeWidgetKind.documents:
        return V3DocumentsWidget(data: ref.watch(v3DocumentsWidgetDataProvider));
      case HomeWidgetKind.routines:
        return V3RoutinesWidget(data: ref.watch(v3RoutinesWidgetDataProvider));
      case HomeWidgetKind.freeTogether:
        return V3FreeTogetherWidget(
          data: ref.watch(v3FreeTogetherWidgetDataProvider),
        );
      case HomeWidgetKind.moneyLeft:
        return V3MoneyLeftWidget(
          data: ref.watch(v3MoneyLeftWidgetDataProvider),
        );
    }
  }
}

class _V3HomeGridState extends ConsumerState<V3HomeGrid> {
  HomeWidgetKind? _draggingKind;
  HomeWidgetKind? _hoverTargetKind;

  @override
  void didUpdateWidget(covariant V3HomeGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.isEditing && oldWidget.isEditing) {
      _draggingKind = null;
      _hoverTargetKind = null;
    }
  }

  Widget _buildPreviewSlot({
    required BuildContext context,
    required HomeWidgetKind kind,
    required Widget builtCard,
  }) {
    final spec = HomeWidgetRegistry.specFor(kind);
    final shape = CoveShape.border(
      V3Radius.card,
      smoothing: V3Radius.smoothing,
    );

    return KeyedSubtree(
      key: V3AddWidgetSheet.previewKey(kind),
      child: Semantics(
        container: true,
        button: true,
        enabled: true,
        label: 'Add ${spec.displayName}',
        onTap: () => widget.onTapPreview?.call(kind),
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.onTapPreview?.call(kind),
          child: Material(
            type: MaterialType.transparency,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: IgnorePointer(
              ignoring: true,
              child: ExcludeSemantics(child: builtCard),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEditSlot({
    required BuildContext context,
    required HomeWidgetKind kind,
    required Widget builtCard,
    required double slotWidth,
    required List<HomeWidgetKind> visibleKinds,
  }) {
    final spec = HomeWidgetRegistry.specFor(kind);
    final visibleIndex = visibleKinds.indexOf(kind);
    final visibleCount = visibleKinds.length;
    final canMoveEarlier = visibleIndex > 0;
    final canMoveLater = visibleIndex >= 0 && visibleIndex < visibleCount - 1;

    final keepPhotoEditButtonsInteractive =
        kind == HomeWidgetKind.photo &&
        (widget.data != null
            ? widget.data!.photo.resolveImageProvider() != null
            : ref.watch(
                v3HomePhotoProvider.select(
                  (p) => p.resolveImageProvider() != null,
                ),
              ));

    final customActions = <CustomSemanticsAction, VoidCallback>{
      if (canMoveEarlier)
        V3HomeGrid.moveEarlierSemanticsAction: () {
          HapticFeedback.selectionClick();
          widget.onMoveEarlier?.call(kind);
        },
      if (canMoveLater)
        V3HomeGrid.moveLaterSemanticsAction: () {
          HapticFeedback.selectionClick();
          widget.onMoveLater?.call(kind);
        },
      V3HomeGrid.removeSemanticsAction: () {
        HapticFeedback.selectionClick();
        widget.onRemoveWidget?.call(kind);
      },
    };

    void handleBodyTap() {
      HapticFeedback.selectionClick();
      widget.onTapEditSlot?.call(kind, visibleIndex, visibleCount);
    }

    final bodyCard = keepPhotoEditButtonsInteractive
        ? builtCard
        : IgnorePointer(
            ignoring: true,
            child: ExcludeSemantics(child: builtCard),
          );

    final isDraggingSelf = _draggingKind == kind;
    final isHoverTarget =
        _hoverTargetKind == kind &&
        _draggingKind != null &&
        _draggingKind != kind;

    final decoratedBody = Semantics(
      container: true,
      button: true,
      enabled: true,
      onTap: handleBodyTap,
      customSemanticsActions: customActions,
      label:
          '${spec.displayName}, position ${visibleIndex + 1} of $visibleCount',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // The Semantics above owns the tap; a second tap here split off an
        // unlabelled node per slot (V3.12l).
        excludeFromSemantics: true,
        onTap: handleBodyTap,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            Opacity(
              opacity: isDraggingSelf ? 0.35 : 1.0,
              child: bodyCard,
            ),
            if (isHoverTarget)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    key: V3HomeGrid.dropIndicatorKey(kind),
                    foregroundPainter: const _DropIndicatorBorderPainter(),
                    child: DecoratedBox(
                      decoration: CoveShape.decoration(
                        V3Radius.card,
                        color: V3Colors.burnt.withValues(alpha: 0.08),
                        smoothing: V3Radius.smoothing,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    final feedbackCard = Material(
      type: MaterialType.transparency,
      child: SizedBox(
        width: slotWidth,
        child: DecoratedBox(
          decoration: CoveShape.decoration(
            V3Radius.card,
            shadows: V3Shadow.menu,
            smoothing: V3Radius.smoothing,
          ),
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: widget.data != null
                  ? spec.builder(context, widget.data!)
                  : _LiveHomeWidgetSlot(kind: kind, isEditing: false),
            ),
          ),
        ),
      ),
    );

    final draggableBody = LongPressDraggable<HomeWidgetKind>(
      data: kind,
      feedback: feedbackCard,
      onDragStarted: () {
        HapticFeedback.selectionClick();
        setState(() {
          _draggingKind = kind;
          _hoverTargetKind = null;
        });
      },
      onDraggableCanceled: (_, _) {
        if (!mounted) return;
        setState(() {
          _draggingKind = null;
          _hoverTargetKind = null;
        });
      },
      onDragEnd: (_) {
        if (!mounted) return;
        setState(() {
          _draggingKind = null;
          _hoverTargetKind = null;
        });
      },
      child: DragTarget<HomeWidgetKind>(
        onWillAcceptWithDetails: (details) {
          final incoming = details.data;
          if (incoming == kind) return false;
          if (_hoverTargetKind != kind) {
            HapticFeedback.selectionClick();
            setState(() => _hoverTargetKind = kind);
          }
          return true;
        },
        onLeave: (_) {
          if (_hoverTargetKind == kind && mounted) {
            setState(() => _hoverTargetKind = null);
          }
        },
        onAcceptWithDetails: (details) {
          final fromIndex = visibleKinds.indexOf(details.data);
          final toIndex = visibleKinds.indexOf(kind);
          HapticFeedback.selectionClick();
          setState(() {
            _draggingKind = null;
            _hoverTargetKind = null;
          });
          if (fromIndex >= 0 && toIndex >= 0 && fromIndex != toIndex) {
            widget.onReorderVisible?.call(fromIndex, toIndex);
          }
        },
        builder: (context, candidateData, rejectedData) => decoratedBody,
      ),
    );

    return KeyedSubtree(
      key: V3HomeGrid.slotKey(kind),
      child: Stack(
        clipBehavior: Clip.none,
        fit: StackFit.passthrough,
        children: [
          draggableBody,
          Positioned(
            left: 0,
            top: 0,
            width: V3Size.minTapTarget,
            height: V3Size.minTapTarget,
            child: _RemoveWidgetBadgeButton(
              key: V3HomeGrid.removeBadgeKey(kind),
              semanticLabel: 'Take ${spec.displayName} off Home',
              onTap: () {
                HapticFeedback.selectionClick();
                widget.onRemoveWidget?.call(kind);
              },
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<HomeWidgetKind> visibleKinds;
    if (widget.data != null) {
      visibleKinds = HomeWidgetRegistry.resolveAvailableKinds(
        widget.data!,
        order: widget.order ?? HomeWidgetRegistry.defaultOrder,
      );
    } else {
      final baseOrder =
          widget.order ?? ref.watch(v3HomeOrderedKindsProvider).kinds;
      visibleKinds = <HomeWidgetKind>[
        for (final kind in baseOrder)
          if (ref.watch(v3HomeWidgetAvailableProvider(kind))) kind,
      ];
    }

    if (visibleKinds.isEmpty) {
      return const SizedBox.shrink();
    }

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final viewportWidth = MediaQuery.sizeOf(context).width;

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : V3Size.contentDesignWidth;
        final stackHalfCards = textScale >= 1.5 ||
            viewportWidth < V3HomeGrid.singleColumnViewportBreakpoint ||
            totalWidth < V3HomeGrid.singleColumnContentBreakpoint;
        final blocks = V3HomeGrid._packBlocks(
          visibleKinds,
          stackHalfCards: stackHalfCards,
        );
        final halfWidth = V3HomeGrid.halfColumnWidthFor(
          totalWidth,
          gap: widget.columnGap,
        );

        Widget buildSlot(HomeWidgetKind kind, {required double slotWidth}) {
          final spec = HomeWidgetRegistry.specFor(kind);
          final card = widget.data != null
              ? spec.builder(context, widget.data!)
              : _LiveHomeWidgetSlot(
                  kind: kind,
                  isEditing: widget.isEditing,
                );
          final visibleIndex = visibleKinds.indexOf(kind);

          if (widget.onTapPreview != null) {
            return RepaintBoundary(
              child: _buildPreviewSlot(
                context: context,
                kind: kind,
                builtCard: card,
              ),
            );
          }

          if (widget.isEditing) {
            return RepaintBoundary(
              child: _buildEditSlot(
                context: context,
                kind: kind,
                builtCard: card,
                slotWidth: slotWidth,
                visibleKinds: visibleKinds,
              ),
            );
          }

          Widget normalSlot = KeyedSubtree(
            key: V3HomeGrid.slotKey(kind),
            child: RepaintBoundary(child: card),
          );
          if (widget.onLongPressEnterEdit != null) {
            normalSlot = GestureDetector(
              excludeFromSemantics: true,
              behavior: HitTestBehavior.translucent,
              onLongPress: () {
                HapticFeedback.selectionClick();
                widget.onLongPressEnterEdit!();
              },
              child: normalSlot,
            );
          }
          // V3.12e: each widget rises in on its own after a cold open.
          return V3LaunchRise(
            child: Semantics(
              sortKey: OrdinalSortKey(3.0 + math.max(0, visibleIndex) * 0.01),
              container: true,
              explicitChildNodes: true,
              child: normalSlot,
            ),
          );
        }

        final rowWidgets = <Widget>[];
        for (var i = 0; i < blocks.length; i++) {
          if (i > 0) {
            rowWidgets.add(const SizedBox(height: V3Space.gridGap));
          }
          final block = blocks[i];
          switch (block) {
            case _WideBlock(:final kind):
              rowWidgets.add(
                SizedBox(
                  width: totalWidth,
                  child: buildSlot(kind, slotWidth: totalWidth),
                ),
              );
            case _SingleHalfBlock(:final kind, :final column):
              rowWidgets.add(
                Align(
                  alignment:
                      column == 0 ? Alignment.topLeft : Alignment.topRight,
                  child: SizedBox(
                    width: halfWidth,
                    child: buildSlot(kind, slotWidth: halfWidth),
                  ),
                ),
              );
            case _PairHalfBlock(:final left, :final right):
              rowWidgets.add(
                _EqualHeightPairRow(
                  halfWidth: halfWidth,
                  gap: widget.columnGap,
                  left: buildSlot(left, slotWidth: halfWidth),
                  right: buildSlot(right, slotWidth: halfWidth),
                ),
              );
            case _TallSpanBlock(
                :final tallKind,
                :final tallColumn,
                :final companionHalfs,
              ):
              rowWidgets.add(
                _TallTwoRowBlock(
                  halfWidth: halfWidth,
                  gap: widget.columnGap,
                  tallInLeftColumn: tallColumn == 0,
                  tallChild: buildSlot(tallKind, slotWidth: halfWidth),
                  companionChildren: companionHalfs
                      .map((k) => buildSlot(k, slotWidth: halfWidth))
                      .toList(growable: false),
                ),
              );
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: rowWidgets,
        );
      },
    );
  }
}

/// Top-left `"−"` remove badge (`486:11608` / `486:11434`):
/// - Visual: `26×26dp` ([V3Radius.navIndicator]) `V3Colors.ink` circle with a
///   `2dp` ([V3Size.avatarRing]) `V3Colors.bg` outline and centred `10×2dp`
///   `V3Colors.paper` minus bar, offset `(-7, -7)` over the card's corner.
/// - Hit target: `48×48dp` ([V3Size.minTapTarget]) anchored inside the card's
///   top-left bounds so Flutter hit testing always reaches it cleanly.
class _RemoveWidgetBadgeButton extends StatelessWidget {
  final String semanticLabel;
  final VoidCallback onTap;

  const _RemoveWidgetBadgeButton({
    super.key,
    required this.semanticLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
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
        child: Align(
          alignment: Alignment.topLeft,
          child: Transform.translate(
            offset: const Offset(-V3Size.candleWidth, -V3Size.candleWidth),
            child: Container(
              width: V3Radius.navIndicator,
              height: V3Radius.navIndicator,
              decoration: const ShapeDecoration(
                color: V3Colors.ink,
                shape: CircleBorder(
                  side: BorderSide(
                    color: V3Colors.bg,
                    width: V3Size.avatarRing,
                  ),
                ),
              ),
              alignment: Alignment.center,
              child: Container(
                width: V3Space.sheetTopPadding,
                height: V3Size.avatarRing,
                decoration: CoveShape.decoration(
                  V3Radius.growthBar,
                  color: V3Colors.paper,
                  smoothing: V3Radius.smoothing,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints a `1.5dp` dashed `V3Colors.burnt` squircle drop-indicator border when
/// dragging another widget over a target slot in Edit Home.
class _DropIndicatorBorderPainter extends CustomPainter {
  const _DropIndicatorBorderPainter();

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
      ..color = V3Colors.burnt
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
  bool shouldRepaint(covariant _DropIndicatorBorderPainter oldDelegate) =>
      false;
}

/// Lays out two half-width children side by side and stretches the shorter card
/// to match the taller card's height without speculative intrinsic passes.
class _EqualHeightPairRow extends MultiChildRenderObjectWidget {
  final double halfWidth;
  final double gap;

  _EqualHeightPairRow({
    required this.halfWidth,
    required this.gap,
    required Widget left,
    required Widget right,
  }) : super(children: <Widget>[left, right]);

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderEqualHeightPairRow(
      halfWidth: halfWidth,
      gap: gap,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderEqualHeightPairRow renderObject,
  ) {
    renderObject
      ..halfWidth = halfWidth
      ..gap = gap;
  }
}

class _PairParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderEqualHeightPairRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _PairParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _PairParentData> {
  _RenderEqualHeightPairRow({
    required double halfWidth,
    required double gap,
  }) {
    _halfWidth = halfWidth;
    _gap = gap;
  }

  late double _halfWidth;
  late double _gap;

  double get halfWidth => _halfWidth;
  set halfWidth(double value) {
    if (_halfWidth == value) return;
    _halfWidth = value;
    markNeedsLayout();
  }

  double get gap => _gap;
  set gap(double value) {
    if (_gap == value) return;
    _gap = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _PairParentData) {
      child.parentData = _PairParentData();
    }
  }

  @override
  void performLayout() {
    final left = firstChild;
    final right = left == null ? null : childAfter(left);
    if (left == null || right == null) {
      size = constraints.smallest;
      return;
    }

    final looseCol = BoxConstraints(
      minWidth: _halfWidth,
      maxWidth: _halfWidth,
    );
    left.layout(looseCol, parentUsesSize: true);
    right.layout(looseCol, parentUsesSize: true);

    final rowHeight = math.max(left.size.height, right.size.height);
    final tightCol = BoxConstraints.tightFor(
      width: _halfWidth,
      height: rowHeight,
    );
    if ((left.size.height - rowHeight).abs() > 0.01) {
      left.layout(tightCol, parentUsesSize: true);
    }
    if ((right.size.height - rowHeight).abs() > 0.01) {
      right.layout(tightCol, parentUsesSize: true);
    }

    (left.parentData! as _PairParentData).offset = Offset.zero;
    (right.parentData! as _PairParentData).offset = Offset(_halfWidth + _gap, 0);

    size = constraints.constrain(Size(_halfWidth * 2 + _gap, rowHeight));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    defaultPaint(context, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return defaultHitTestChildren(result, position: position);
  }
}

/// Lays out a two-row tall half-width child (`Habit`) in one column alongside
/// `0`, `1`, or `2` stacked `half` cards (`gap` apart) in the opposite column.
class _TallTwoRowBlock extends MultiChildRenderObjectWidget {
  final double halfWidth;
  final double gap;
  final bool tallInLeftColumn;

  _TallTwoRowBlock({
    required this.halfWidth,
    required this.gap,
    required this.tallInLeftColumn,
    required Widget tallChild,
    required List<Widget> companionChildren,
  }) : super(children: <Widget>[tallChild, ...companionChildren]);

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderTallTwoRowBlock(
      halfWidth: halfWidth,
      gap: gap,
      tallInLeftColumn: tallInLeftColumn,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderTallTwoRowBlock renderObject,
  ) {
    renderObject
      ..halfWidth = halfWidth
      ..gap = gap
      ..tallInLeftColumn = tallInLeftColumn;
  }
}

class _RenderTallTwoRowBlock extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _PairParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _PairParentData> {
  _RenderTallTwoRowBlock({
    required double halfWidth,
    required double gap,
    required bool tallInLeftColumn,
  }) {
    _halfWidth = halfWidth;
    _gap = gap;
    _tallInLeftColumn = tallInLeftColumn;
  }

  late double _halfWidth;
  late double _gap;
  late bool _tallInLeftColumn;

  double get halfWidth => _halfWidth;
  set halfWidth(double value) {
    if (_halfWidth == value) return;
    _halfWidth = value;
    markNeedsLayout();
  }

  double get gap => _gap;
  set gap(double value) {
    if (_gap == value) return;
    _gap = value;
    markNeedsLayout();
  }

  bool get tallInLeftColumn => _tallInLeftColumn;
  set tallInLeftColumn(bool value) {
    if (_tallInLeftColumn == value) return;
    _tallInLeftColumn = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _PairParentData) {
      child.parentData = _PairParentData();
    }
  }

  @override
  void performLayout() {
    final tall = firstChild;
    if (tall == null) {
      size = constraints.smallest;
      return;
    }

    final looseCol = BoxConstraints(
      minWidth: _halfWidth,
      maxWidth: _halfWidth,
    );
    tall.layout(looseCol, parentUsesSize: true);

    final companions = <RenderBox>[];
    var cursor = childAfter(tall);
    while (cursor != null) {
      cursor.layout(looseCol, parentUsesSize: true);
      companions.add(cursor);
      cursor = childAfter(cursor);
    }

    var companionStackHeight = 0.0;
    for (var i = 0; i < companions.length; i++) {
      if (i > 0) companionStackHeight += _gap;
      companionStackHeight += companions[i].size.height;
    }

    final blockHeight = math.max(tall.size.height, companionStackHeight);
    if ((tall.size.height - blockHeight).abs() > 0.01) {
      tall.layout(
        BoxConstraints.tightFor(width: _halfWidth, height: blockHeight),
        parentUsesSize: true,
      );
    }

    if (companions.length == 2 && companionStackHeight + 0.01 < blockHeight) {
      final secondTargetHeight =
          math.max(0.0, blockHeight - companions[0].size.height - _gap);
      companions[1].layout(
        BoxConstraints.tightFor(width: _halfWidth, height: secondTargetHeight),
        parentUsesSize: true,
      );
    }

    final tallX = _tallInLeftColumn ? 0.0 : _halfWidth + _gap;
    final compX = _tallInLeftColumn ? _halfWidth + _gap : 0.0;

    (tall.parentData! as _PairParentData).offset = Offset(tallX, 0);

    var compY = 0.0;
    for (var i = 0; i < companions.length; i++) {
      (companions[i].parentData! as _PairParentData).offset =
          Offset(compX, compY);
      compY += companions[i].size.height + _gap;
    }

    size = constraints.constrain(Size(_halfWidth * 2 + _gap, blockHeight));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    defaultPaint(context, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return defaultHitTestChildren(result, position: position);
  }
}
