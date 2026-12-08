import 'package:flutter/material.dart';

import '../../../core/shape/cove_shape.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../v3_home_data.dart';

/// `"Show the streak for"` bottom sheet (`V3Sheet`, Figma `486:11868`).
///
/// Lists the user's real non-archived habits with their live streaks and
/// cadence; the chosen habit displays a `mist` highlight and trailing check.
class V3HabitStreakSheet extends StatelessWidget {
  static const ValueKey<String> sheetKey =
      ValueKey<String>('v3_habit_streak_sheet');

  static ValueKey<String> optionKey(String habitId) =>
      ValueKey<String>('v3_habit_streak_option_$habitId');

  final List<V3HabitOptionItem> habits;
  final String? selectedHabitId;
  final ValueChanged<String> onSelectHabit;

  const V3HabitStreakSheet({
    super.key,
    required this.habits,
    required this.selectedHabitId,
    required this.onSelectHabit,
  });

  /// Opens the `"Show the streak for"` modal [V3Sheet] and returns the selected
  /// habit ID (or `null` if dismissed without changing).
  static Future<String?> show(
    BuildContext context, {
    required List<V3HabitOptionItem> habits,
    required String? selectedHabitId,
    required ValueChanged<String> onSelectHabit,
  }) {
    // V3.14j (change 59): a small choice is a pop-up, not a sheet.
    return V3Popup.show<String>(
      context: context,
      builder: (sheetContext) => V3Popup(
        capsLabel: 'SHOW THE STREAK FOR',
        child: V3HabitStreakSheet(
          key: sheetKey,
          habits: habits,
          selectedHabitId: selectedHabitId,
          onSelectHabit: (habitId) {
            onSelectHabit(habitId);
            Navigator.of(sheetContext).pop(habitId);
          },
        ),
      ),
    );
  }

  static List<TextSpan> _buildSubtitleSpans(
    V3HabitOptionItem item, {
    required bool boldText,
  }) {
    final wordStyle = V3Text.secondary
        .copyWith(color: V3Colors.graphite)
        .withBoldText(boldText);
    final numStyle = V3Text.monoRow
        .copyWith(
          fontWeight: FontWeight.w400,
          color: V3Colors.graphite,
        )
        .withBoldText(boldText);

    final unitWord = item.isWeekly
        ? (item.streak == 1 ? ' week · ' : ' weeks · ')
        : (item.streak == 1 ? ' day · ' : ' days · ');

    final spans = <TextSpan>[
      TextSpan(text: '${item.streak}', style: numStyle),
      TextSpan(text: unitWord, style: wordStyle),
    ];

    if (item.targetPerWeek != null && item.targetPerWeek! < 7) {
      spans.add(TextSpan(text: '${item.targetPerWeek}', style: numStyle));
      spans.add(TextSpan(text: ' a week', style: wordStyle));
    } else {
      spans.add(TextSpan(text: item.frequencyLabel, style: wordStyle));
    }

    if (item.isDoneToday) {
      spans.add(TextSpan(text: ' · done today', style: wordStyle));
    }

    return spans;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < habits.length; i++) ...[
          if (i > 0) const SizedBox(height: V3Space.xs),
          _HabitOptionRow(
            key: optionKey(habits[i].id),
            item: habits[i],
            isSelected: habits[i].id == selectedHabitId,
            onTap: () => onSelectHabit(habits[i].id),
          ),
        ],
      ],
    );
  }
}

class _HabitOptionRow extends StatelessWidget {
  final V3HabitOptionItem item;
  final bool isSelected;
  final VoidCallback onTap;

  const _HabitOptionRow({
    super.key,
    required this.item,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final shape = CoveShape.border(
      V3Radius.menuItem,
      smoothing: V3Radius.smoothing,
    );

    final unitLabel = item.isWeekly
        ? (item.streak == 1 ? 'week' : 'weeks')
        : (item.streak == 1 ? 'day' : 'days');
    final semanticSummary =
        '${item.name}, ${item.streak} $unitLabel, ${item.frequencyLabel}'
        '${item.isDoneToday ? ', done today' : ''}';

    return Semantics(
      container: true,
      button: true,
      selected: isSelected,
      enabled: true,
      onTap: onTap,
      label: semanticSummary,
      excludeSemantics: true,
      child: Material(
        color: isSelected ? V3Colors.mist : Colors.transparent,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: V3Size.rowMinHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: V3Space.cardPadding,
                vertical: V3Space.sheetTopPadding,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          item.name,
                          style: V3Text.rowTitle.copyWith(color: V3Colors.ink),
                        ),
                        const SizedBox(height: V3Space.xxs),
                        Text.rich(
                          TextSpan(
                            children: V3HabitStreakSheet._buildSubtitleSpans(
                              item,
                              boldText: MediaQuery.boldTextOf(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isSelected) ...[
                    const SizedBox(width: V3Space.gridGap),
                    V3Icons.of(
                      V3IconKey.check,
                      size: V3Size.avatarTiny,
                      color: V3Colors.ink,
                      excludeFromSemantics: true,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
