import 'package:flutter/material.dart';

import '../add/v3_inline_mono_text.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'v3_icons.dart';
import 'v3_popup.dart';

/// A pick, wrapped so a picked `null` ("No reminder", "No date") differs from
/// closing the picker.
class V3Picked<T> {
  final T value;
  const V3Picked(this.value);
}

/// The one picker anatomy (changes 61 and 63; Figma "Pickers (from the
/// developer)" `692:45435`, prototype `wave10.js` `P3`): a pop-up with
///
/// 1. a caps label, what you are picking;
/// 2. one hero, the pick, big ([V3PickerHero]);
/// 3. one line saying what happens (Medium 15 graphite);
/// 4. the chooser, under a 1px ink rule when [rule] is set.
///
/// A row or chip tap picks and closes (no Done); Time adds its own Done.
class V3Picker extends StatelessWidget {
  static const ValueKey<String> labelKey = ValueKey<String>('v3_picker_label');
  static const ValueKey<String> lineKey = ValueKey<String>('v3_picker_line');
  static const ValueKey<String> ruleKey = ValueKey<String>('v3_picker_rule');
  static const ValueKey<String> footKey = ValueKey<String>('v3_picker_foot');

  final String label;
  final Widget? hero;
  final String? line;

  /// A line in another colour (the Time picker's burnt clash line).
  final Widget? lineWidget;
  final bool rule;
  final Widget chooser;

  /// A quiet line under the chooser (prototype `c.foot`): "Ancy will see
  /// this change".
  final String? foot;

  const V3Picker({
    super.key,
    required this.label,
    this.hero,
    this.line,
    this.lineWidget,
    this.rule = true,
    required this.chooser,
    this.foot,
  });

  /// Shows [builder]'s picker as a pop-up; a tap on the dim or back closes it
  /// with `null`.
  static Future<V3Picked<T>?> show<T>(
    BuildContext context, {
    required WidgetBuilder builder,
  }) => V3Popup.show<V3Picked<T>>(
    context: context,
    barrierLabel: 'Close',
    builder: builder,
  );

  /// The line style: Medium 15 graphite, digits mono.
  static TextStyle get lineProse =>
      V3Text.secondary.copyWith(color: V3Colors.graphite);
  static TextStyle get lineMono => V3Text.secondary.copyWith(
    color: V3Colors.graphite,
    fontFamily: V3Text.monoFamily,
    fontWeight: FontWeight.w400,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  @override
  Widget build(BuildContext context) {
    final hasLine = lineWidget != null || line != null;
    return V3Popup(
      semanticLabel: label,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              label.toUpperCase(),
              key: labelKey,
              style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
            ),
          ),
          if (hero != null) ...[const SizedBox(height: V3Space.sm), hero!],
          if (hasLine) ...[
            const SizedBox(height: V3Space.xs),
            KeyedSubtree(
              key: lineKey,
              child:
                  lineWidget ??
                  V3InlineMonoText(
                    text: line!,
                    proseStyle: lineProse,
                    monoStyle: lineMono,
                  ),
            ),
          ],
          if (rule) ...[
            const SizedBox(height: V3Space.pageMargin),
            const SizedBox(
              key: ruleKey,
              height: V3Size.hairline,
              child: ColoredBox(color: V3Colors.ink),
            ),
          ] else if (hero != null || hasLine)
            const SizedBox(height: V3Space.pageMargin),
          chooser,
          if (foot != null) ...[
            const SizedBox(height: V3Space.gridGap),
            Text(foot!, key: footKey, style: lineProse),
          ],
        ],
      ),
    );
  }
}

/// The hero of a picker: words in Bold 26 (digits mono), or an amount or
/// minutes in mono 42 with the unit in SemiBold 17.
class V3PickerHero extends StatelessWidget {
  static const ValueKey<String> heroKey = ValueKey<String>('v3_picker_hero');

  final String text;
  final String? unit;
  final bool big;

  /// "Every week", "10 min before", "The 12th, every month".
  const V3PickerHero.word(this.text, {super.key}) : unit = null, big = false;

  /// "15" + "min", "₹15,000" + "a month".
  const V3PickerHero.amount(this.text, {this.unit, super.key}) : big = true;

  @override
  Widget build(BuildContext context) {
    if (!big) {
      final prose = V3Text.sheetTitle.copyWith(color: V3Colors.ink);
      return V3InlineMonoText(
        key: heroKey,
        text: text,
        proseStyle: prose,
        monoStyle: prose.copyWith(
          fontFamily: V3Text.monoFamily,
          fontWeight: FontWeight.w400,
          letterSpacing: V3Text.monoCard.letterSpacing,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
    }
    final number = V3Text.monoHero.copyWith(color: V3Colors.ink);
    final rupee = text.startsWith('₹');
    return Semantics(
      key: heroKey,
      label: unit == null ? text : '$text $unit',
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(
          children: [
            if (rupee)
              TextSpan(
                text: '₹',
                style: number.copyWith(
                  fontSize: number.fontSize! * V3Size.rupeeHeroScale,
                  letterSpacing: 0,
                ),
              ),
            TextSpan(text: rupee ? text.substring(1) : text, style: number),
            if (unit != null)
              TextSpan(
                text: ' $unit',
                style: V3Text.rowTitle.copyWith(
                  color: V3Colors.ink,
                  letterSpacing: 0,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One option of [V3PickerRows]: what it is and what it means.
class V3PickerOption<T> {
  final T value;
  final String name;
  final String? detail;
  const V3PickerOption(this.value, this.name, [this.detail]);
}

/// The rows chooser (change 63): rows at least 52 high with a hairline
/// between; the name Medium 17 (Bold when picked), the value Medium 13
/// graphite (ink when picked, only the digits mono), a check on the picked
/// row and an 18 gap on the others so the values line up. A tap pops the
/// picker with the value.
class V3PickerRows<T> extends StatelessWidget {
  static ValueKey<String> rowKey(String name) =>
      ValueKey<String>('v3_picker_row_$name');

  final List<V3PickerOption<T>> options;
  final bool Function(T value) isPicked;
  final ValueChanged<T>? onPick;

  const V3PickerRows({
    super.key,
    required this.options,
    required this.isPicked,
    this.onPick,
  });

  /// The row height floor (change 63).
  static const double minRowHeight = 52;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < options.length; i++)
        _row(context, options[i], first: i == 0),
    ],
  );

  Widget _row(BuildContext context, V3PickerOption<T> o, {required bool first}) {
    final on = isPicked(o.value);
    final name = V3Text.rowTitle.copyWith(
      color: V3Colors.ink,
      fontWeight: on ? FontWeight.w700 : FontWeight.w500,
    );
    final nameMono = name.copyWith(
      fontFamily: V3Text.monoFamily,
      fontWeight: on ? FontWeight.w700 : FontWeight.w400,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final value = V3Text.small.copyWith(
      color: on ? V3Colors.ink : V3Colors.graphite,
    );
    final valueMono = V3Text.monoSmall.copyWith(
      color: on ? V3Colors.ink : V3Colors.graphite,
      fontWeight: on ? FontWeight.w700 : FontWeight.w400,
    );
    void pick() => onPick != null
        ? onPick!(o.value)
        : Navigator.of(context).pop(V3Picked<T>(o.value));
    return Semantics(
      button: true,
      selected: on,
      inMutuallyExclusiveGroup: true,
      label: o.detail == null ? o.name : '${o.name}, ${o.detail}',
      excludeSemantics: true,
      onTap: pick,
      child: InkWell(
        key: rowKey(o.name),
        onTap: pick,
        child: Container(
          constraints: const BoxConstraints(minHeight: minRowHeight),
          padding: const EdgeInsets.symmetric(vertical: V3Space.gridGap),
          decoration: first
              ? null
              : const BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: V3Colors.line,
                      width: V3Size.hairline,
                    ),
                  ),
                ),
          child: Row(
            children: [
              Expanded(
                child: V3InlineMonoText(
                  text: o.name,
                  proseStyle: name,
                  monoStyle: nameMono,
                ),
              ),
              if (o.detail != null) ...[
                const SizedBox(width: V3Space.gridGap),
                // The value keeps to its own width, at most a third of the
                // screen, so the names keep the rest.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width / 3,
                  ),
                  child: V3InlineMonoText(
                    text: o.detail!,
                    textAlign: TextAlign.right,
                    proseStyle: value,
                    monoStyle: valueMono,
                  ),
                ),
              ],
              const SizedBox(width: V3Space.gridGap),
              SizedBox(
                width: V3Space.pickerGap,
                child: on
                    ? const V3Icon(
                        icon: V3IconKey.check,
                        size: V3Space.pickerGap,
                        color: V3Colors.ink,
                        excludeFromSemantics: true,
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The chips chooser of How long (change 63): four to a row, 48 high, white,
/// the pick in ink, mono digits. A tap pops the picker with the value.
class V3PickerChipGrid<T> extends StatelessWidget {
  static ValueKey<String> chipKey(String label) =>
      ValueKey<String>('v3_picker_chip_$label');

  /// Chip height (change 63).
  static const double chipHeight = 48;

  final List<V3PickerOption<T>> options;
  final bool Function(T value) isPicked;
  final ValueChanged<T>? onPick;
  final int perRow;

  const V3PickerChipGrid({
    super.key,
    required this.options,
    required this.isPicked,
    this.onPick,
    this.perRow = 4,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(1);
      final cols = scale > 1.35 ? 2 : perRow;
      final w = (box.maxWidth - V3Space.sm * (cols - 1)) / cols;
      return Wrap(
        spacing: V3Space.sm,
        runSpacing: V3Space.sm,
        children: [
          for (final o in options) SizedBox(width: w, child: _chip(context, o)),
        ],
      );
    },
  );

  Widget _chip(BuildContext context, V3PickerOption<T> o) {
    final on = isPicked(o.value);
    final fg = on ? V3Colors.paper : V3Colors.ink;
    final prose = V3Text.pill.copyWith(color: fg);
    void pick() => onPick != null
        ? onPick!(o.value)
        : Navigator.of(context).pop(V3Picked<T>(o.value));
    return Semantics(
      button: true,
      selected: on,
      inMutuallyExclusiveGroup: true,
      label: o.name,
      excludeSemantics: true,
      onTap: pick,
      child: Material(
        color: on ? V3Colors.ink : V3Colors.paper,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: chipKey(o.name),
          onTap: pick,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: chipHeight),
            child: Center(
              child: V3InlineMonoText(
                text: o.name,
                textAlign: TextAlign.center,
                proseStyle: prose,
                monoStyle: prose.copyWith(
                  fontFamily: V3Text.monoFamily,
                  fontWeight: FontWeight.w400,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
