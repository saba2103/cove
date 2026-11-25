import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/shape/cove_shape.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import '../widgets/v3_widgets.dart';
import 'home_widget_registry.dart';
import 'v3_home_data.dart';
import 'v3_home_grid.dart';

/// Non-drag widget reorder/remove sheet (`WCAG 2.5.7`, `V3.1e` Step 3).
///
/// Opened when tapping a widget body in Edit Home mode, offering single-tap
/// `"Move earlier"`, `"Move later"`, and `"Remove"` actions with selection-tick
/// haptics (`HapticFeedback.selectionClick()`).
class V3EditWidgetActionsSheet extends StatelessWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_home_widget_actions_sheet');
  static const ValueKey<String> moveEarlierKey =
      ValueKey<String>('v3_home_action_move_earlier');
  static const ValueKey<String> moveLaterKey =
      ValueKey<String>('v3_home_action_move_later');
  static const ValueKey<String> removeKey =
      ValueKey<String>('v3_home_action_remove');

  final String widgetTitle;
  final bool canMoveEarlier;
  final bool canMoveLater;
  final VoidCallback onMoveEarlier;
  final VoidCallback onMoveLater;
  final VoidCallback onRemove;

  const V3EditWidgetActionsSheet({
    super.key,
    required this.widgetTitle,
    required this.canMoveEarlier,
    required this.canMoveLater,
    required this.onMoveEarlier,
    required this.onMoveLater,
    required this.onRemove,
  });

  static Future<void> show(
    BuildContext context, {
    required String widgetTitle,
    required bool canMoveEarlier,
    required bool canMoveLater,
    required VoidCallback onMoveEarlier,
    required VoidCallback onMoveLater,
    required VoidCallback onRemove,
  }) {
    return V3Sheet.show<void>(
      context: context,
      builder: (sheetContext) => V3Sheet(
        capsLabel: 'EDIT HOME',
        title: widgetTitle,
        onDismiss: () => Navigator.of(sheetContext).pop(),
        child: V3EditWidgetActionsSheet(
          key: sheetKey,
          widgetTitle: widgetTitle,
          canMoveEarlier: canMoveEarlier,
          canMoveLater: canMoveLater,
          onMoveEarlier: () {
            HapticFeedback.selectionClick();
            Navigator.of(sheetContext).pop();
            onMoveEarlier();
          },
          onMoveLater: () {
            HapticFeedback.selectionClick();
            Navigator.of(sheetContext).pop();
            onMoveLater();
          },
          onRemove: () {
            HapticFeedback.selectionClick();
            Navigator.of(sheetContext).pop();
            onRemove();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _EditActionRow(
          key: moveEarlierKey,
          label: 'Move earlier',
          icon: V3IconKey.chevronUp,
          enabled: canMoveEarlier,
          foregroundColor: V3Colors.ink,
          onTap: onMoveEarlier,
        ),
        const SizedBox(height: V3Space.xs),
        _EditActionRow(
          key: moveLaterKey,
          label: 'Move later',
          icon: V3IconKey.chevronDown,
          enabled: canMoveLater,
          foregroundColor: V3Colors.ink,
          onTap: onMoveLater,
        ),
        const SizedBox(height: V3Space.xs),
        _EditActionRow(
          key: removeKey,
          label: 'Remove',
          icon: V3IconKey.close,
          enabled: true,
          foregroundColor: V3Colors.burnt,
          onTap: onRemove,
        ),
      ],
    );
  }
}

class _EditActionRow extends StatelessWidget {
  final String label;
  final V3IconKey icon;
  final bool enabled;
  final Color foregroundColor;
  final VoidCallback onTap;

  const _EditActionRow({
    super.key,
    required this.label,
    required this.icon,
    required this.enabled,
    required this.foregroundColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.menuItem,
      smoothing: V3Radius.smoothing,
    );

    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      onTap: enabled ? onTap : null,
      label: label,
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.35,
        child: Material(
          color: V3Colors.paper,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            customBorder: shape,
            onTap: enabled ? onTap : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: V3Size.rowMinHeight),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: V3Space.cardPadding,
                  vertical: V3Space.gridGap,
                ),
                child: Row(
                  children: [
                    V3Icons.of(
                      icon,
                      size: V3Size.avatarTiny,
                      color: foregroundColor,
                      excludeFromSemantics: true,
                    ),
                    const SizedBox(width: V3Space.gridGap),
                    Expanded(
                      child: Text(
                        label,
                        style: V3Text.rowTitle.copyWith(color: foregroundColor),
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

/// `"Add a widget"` bottom sheet (`486:11634` `Cove · Home · Add a widget`,
/// `V3.1e` Step 4).
///
/// - Header: `"YOUR HOME"` caps, `"Add a widget"`, and gender-neutral partner
///   copy `"Tap one to add it. <Name>’s Home stays as it is."` (or
///   `"Tap one to add it."` when solo).
/// - Body: live two-column preview of every available widget not currently on
///   the person's Home (`"Every widget is on your Home."` when none remain).
/// - Foot line: `"More come with Routines, Mood and Documents."`
class V3AddWidgetSheet extends StatelessWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_add_widget_sheet');
  static const ValueKey<String> subtitleKey =
      ValueKey<String>('v3_add_widget_subtitle');
  static const ValueKey<String> footLineKey =
      ValueKey<String>('v3_add_widget_foot_line');

  static ValueKey<String> previewKey(HomeWidgetKind kind) =>
      ValueKey<String>('v3_add_widget_preview_${kind.name}');

  final V3HomeData data;
  final List<HomeWidgetKind> addableKinds;
  final ValueChanged<HomeWidgetKind> onAddWidget;

  const V3AddWidgetSheet({
    super.key,
    required this.data,
    required this.addableKinds,
    required this.onAddWidget,
  });

  /// Gender-neutral subtitle copy (`V3.1e` Step 4):
  /// - With partner: `"Tap one to add it. <Name>’s Home stays as it is."`
  /// - Solo: `"Tap one to add it."`
  static String subtitleForPartner(String? partnerName) {
    final trimmed = partnerName?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      return 'Tap one to add it. $trimmed’s Home stays as it is.';
    }
    return 'Tap one to add it.';
  }

  static Future<HomeWidgetKind?> show(
    BuildContext context, {
    required V3HomeData data,
    required List<HomeWidgetKind> addableKinds,
    required ValueChanged<HomeWidgetKind> onAddWidget,
  }) {
    return V3Sheet.show<HomeWidgetKind>(
      context: context,
      builder: (sheetContext) => V3Sheet(
        onDismiss: () => Navigator.of(sheetContext).pop(),
        child: V3AddWidgetSheet(
          key: sheetKey,
          data: data,
          addableKinds: addableKinds,
          onAddWidget: (kind) {
            HapticFeedback.selectionClick();
            Navigator.of(sheetContext).pop(kind);
            onAddWidget(kind);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final previewData = data.copyWith(isEditing: false);
    final subtitle = subtitleForPartner(data.partner?.name);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'YOUR HOME',
          style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.navPadding),
        Semantics(
          header: true,
          child: Text(
            'Add a widget',
            style: V3Text.sheetTitle.copyWith(color: V3Colors.ink),
          ),
        ),
        const SizedBox(height: V3Space.navPadding),
        Text(
          subtitle,
          key: subtitleKey,
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
        const SizedBox(height: V3Space.md),
        if (addableKinds.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: V3Space.sm),
            child: Text(
              'Every widget is on your Home.',
              style: V3Text.secondary.copyWith(color: V3Colors.graphite),
            ),
          )
        else
          V3HomeGrid(
            data: previewData,
            order: addableKinds,
            onTapPreview: onAddWidget,
          ),
        const SizedBox(height: V3Space.cardPadding),
        Text(
          'More come with Routines, Mood and Documents.',
          key: footLineKey,
          style: V3Text.secondary.copyWith(color: V3Colors.graphite),
        ),
      ],
    );
  }
}
