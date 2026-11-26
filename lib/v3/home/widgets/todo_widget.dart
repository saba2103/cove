import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shape/cove_shape.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../v3_home_actions.dart';
import '../v3_home_data.dart';

/// Full-width Home `To-do` widget (`486:11172`, `486:11523`).
///
/// - Header row (`TO-DO` + `"N OPEN"` / `"ALL DONE"` + chevron) opens [ListsScreen]
///   and exposes the widget's single-sentence spoken summary with figures.
/// - Shows up to the first two open items (`486:11180`, `486:11185`), each with
///   a `22×22dp` squircle checkbox (`48×48dp` hit target) and assignee
///   [V3AvatarStack]; tapping a checkbox completes the item via
///   [completeV3TodoItemWithUndo] with the `3.2s` Undo toast.
/// - Bottom `"Add to the list"` inline row (`486:11190`) opens [AddFlow] directly
///   on the list-item step.
class V3TodoWidget extends ConsumerWidget {
  static const ValueKey<String> cardKey = ValueKey<String>('v3_todo_widget');
  static const ValueKey<String> headerButtonKey =
      ValueKey<String>('v3_todo_header_button');
  static const ValueKey<String> addRowKey =
      ValueKey<String>('v3_todo_add_row');

  static ValueKey<String> checkboxKey(String id) =>
      ValueKey<String>('v3_todo_checkbox_$id');

  final V3TodoWidgetData data;
  final VoidCallback? onOpenLists;
  final ValueChanged<V3TodoItemEntry>? onCompleteItem;
  final VoidCallback? onAddTap;

  const V3TodoWidget({
    super.key,
    required this.data,
    this.onOpenLists,
    this.onCompleteItem,
    this.onAddTap,
  });

  String _composeSemanticSummary() {
    if (data.openCount <= 0 || data.items.isEmpty) {
      return 'To-do: 0 open, all done.';
    }
    final titles = data.items.map((e) => e.title).join(' and ');
    return 'To-do: ${data.openCount} open, $titles.';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final handleOpenLists = onOpenLists ?? () => openV3Lists(context);
    final handleAdd = onAddTap ??
        () => openV3AddListItem(
              context,
              listId: data.primaryListId,
              anchor: data.anchorDate,
            );
    final shownItems = data.items.take(2).toList(growable: false);
    final boldText = MediaQuery.boldTextOf(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    void handleComplete(V3TodoItemEntry item) {
      if (onCompleteItem != null) {
        onCompleteItem!(item);
        return;
      }
      completeV3TodoItemWithUndo(
        context,
        ref,
        itemId: item.id,
        itemTitle: item.title,
        listName: item.listName,
      );
    }

    final customActions = <CustomSemanticsAction, VoidCallback>{
      for (final item in shownItems)
        CustomSemanticsAction(label: 'Complete ${item.title}'):
            () => handleComplete(item),
      const CustomSemanticsAction(label: 'Add to the list'): handleAdd,
    };

    final openBadge = data.openCount > 0
        ? Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '${data.openCount}',
                  style: V3Text.monoCaps
                      .copyWith(color: V3Colors.graphite)
                      .withBoldText(boldText),
                ),
                TextSpan(
                  text: ' OPEN',
                  style: V3Text.widgetCaps
                      .copyWith(color: V3Colors.graphite)
                      .withBoldText(boldText),
                ),
              ],
            ),
          )
        : Text(
            'ALL DONE',
            style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
          );

    final headerVisual = textScale >= 1.5
        ? Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: V3Space.sm,
            runSpacing: V3Space.xxs,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  V3Icons.of(
                    V3IconKey.tasks,
                    size: V3Size.linkArrow,
                    color: V3Colors.ink,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(width: V3Space.navPadding),
                  Text(
                    'TO-DO',
                    style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  openBadge,
                  const SizedBox(width: V3Space.xs),
                  V3Icons.of(
                    V3IconKey.chevronRight,
                    size: V3Size.linkArrow,
                    color: V3Colors.ink,
                    excludeFromSemantics: true,
                  ),
                ],
              ),
            ],
          )
        : Row(
            children: [
              V3Icons.of(
                V3IconKey.tasks,
                size: V3Size.linkArrow,
                color: V3Colors.ink,
                excludeFromSemantics: true,
              ),
              const SizedBox(width: V3Space.navPadding),
              Text(
                'TO-DO',
                style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
              ),
              const SizedBox(width: V3Space.sm),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: openBadge,
                ),
              ),
              const SizedBox(width: V3Space.xs),
              V3Icons.of(
                V3IconKey.chevronRight,
                size: V3Size.linkArrow,
                color: V3Colors.ink,
                excludeFromSemantics: true,
              ),
            ],
          );

    return Semantics(
      container: true,
      button: true,
      focusable: true,
      enabled: true,
      onTap: handleOpenLists,
      customSemanticsActions: customActions,
      label: _composeSemanticSummary(),
      excludeSemantics: true,
      child: V3WidgetCard(
        key: cardKey,
        variant: V3CardVariant.paper,
        padding: const EdgeInsets.fromLTRB(
          V3Space.cardPadding,
          V3Space.cardPadding,
          V3Space.cardPadding,
          V3Space.navPadding,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: V3Space.sm),
                  child: headerVisual,
                ),
                Positioned(
                  top: -V3Space.cardPadding,
                  left: -V3Space.cardPadding,
                  right: -V3Space.cardPadding,
                  child: GestureDetector(
                    key: headerButtonKey,
                    behavior: HitTestBehavior.opaque,
                    onTap: handleOpenLists,
                    child: const SizedBox(
                      height: V3Size.minTapTarget,
                    ),
                  ),
                ),
              ],
            ),
            for (final item in shownItems)
              _TodoItemRow(
                item: item,
                onOpenLists: handleOpenLists,
                onComplete: () => handleComplete(item),
              ),
            _AddTodoInlineRow(
              key: addRowKey,
              onTap: handleAdd,
            ),
          ],
        ),
      ),
    );
  }
}

class _TodoItemRow extends StatelessWidget {
  final V3TodoItemEntry item;
  final VoidCallback onComplete;
  final VoidCallback onOpenLists;

  const _TodoItemRow({
    required this.item,
    required this.onComplete,
    required this.onOpenLists,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(
            color: V3Colors.line,
            width: V3Size.hairline,
          ),
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.centerLeft,
          children: [
            Row(
              children: [
                IgnorePointer(
                  child: Container(
                    width: V3Size.navIcon,
                    height: V3Size.navIcon,
                    decoration: CoveShape.decoration(
                      V3Space.navPadding,
                      color: V3Colors.paper,
                      side: const BorderSide(
                        color: V3Colors.ink,
                        width: V3Size.iconStroke,
                      ),
                      smoothing: V3Radius.smoothing,
                    ),
                  ),
                ),
                const SizedBox(width: V3Space.gridGap),
                Expanded(
                  child: ExcludeSemantics(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onOpenLists,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: V3Space.gridGap,
                        ),
                        child: Text(
                          item.title,
                          style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                        ),
                      ),
                    ),
                  ),
                ),
                if (item.people.isNotEmpty) ...[
                  const SizedBox(width: V3Space.gridGap),
                  ExcludeSemantics(
                    child: V3AvatarStack(
                      size: V3AvatarSize.s20,
                      ringColor: V3Colors.paper,
                      people: item.people,
                    ),
                  ),
                ],
              ],
            ),
            Positioned(
              left: -V3Space.cardPadding,
              top: 0,
              bottom: 0,
              child: Semantics(
                container: true,
                button: true,
                checked: false,
                enabled: true,
                onTap: onComplete,
                label: 'Complete ${item.title}',
                excludeSemantics: true,
                child: GestureDetector(
                  key: V3TodoWidget.checkboxKey(item.id),
                  behavior: HitTestBehavior.opaque,
                  onTap: onComplete,
                  child: const SizedBox(
                    width: V3Size.minTapTarget,
                    height: V3Size.minTapTarget,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddTodoInlineRow extends StatelessWidget {
  final VoidCallback onTap;

  const _AddTodoInlineRow({
    super.key,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(
            color: V3Colors.line,
            width: V3Size.hairline,
          ),
        ),
      ),
      child: Semantics(
        container: true,
        button: true,
        enabled: true,
        onTap: onTap,
        label: 'Add to the list',
        excludeSemantics: true,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            customBorder: CoveShape.border(
              V3Radius.timeBubble,
              smoothing: V3Radius.smoothing,
            ),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: V3Size.minTapTarget),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: V3Space.sm),
                child: Row(
                  children: [
                    SizedBox(
                      width: V3Size.navIcon,
                      height: V3Size.navIcon,
                      child: CustomPaint(
                        painter: const _DashedSquircleBoxPainter(
                          color: V3Colors.midMark,
                          radius: V3Space.navPadding,
                        ),
                        child: Center(
                          child: V3Icons.of(
                            V3IconKey.plus,
                            size: V3Size.linkArrow,
                            color: V3Colors.graphite,
                            excludeFromSemantics: true,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: V3Space.gridGap),
                    Expanded(
                      child: Text(
                        'Add to the list',
                        style: V3Text.secondary.copyWith(
                          color: V3Colors.graphite,
                        ),
                      ),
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

class _DashedSquircleBoxPainter extends CustomPainter {
  final Color color;
  final double radius;

  const _DashedSquircleBoxPainter({
    required this.color,
    required this.radius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final inset = V3Size.hairline / 2.0;
    final rect = Rect.fromLTWH(
      inset,
      inset,
      math.max(0.0, size.width - V3Size.hairline),
      math.max(0.0, size.height - V3Size.hairline),
    );
    final outline = smoothCornerPath(
      rect,
      radius: radius,
      smoothing: V3Radius.smoothing,
    );

    final paint = Paint()
      ..color = color
      ..strokeWidth = V3Size.hairline
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const dashLength = V3Space.xs - V3Size.hairline;
    const gapLength = V3Space.xxs + V3Size.hairline / 2.0;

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
  bool shouldRepaint(covariant _DashedSquircleBoxPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
