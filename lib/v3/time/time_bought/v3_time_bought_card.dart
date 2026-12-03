import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/shape/cove_shape.dart';
import '../../add/v3_inline_mono_text.dart';
import '../../theme/v3_tokens.dart';
import '../../theme/v3_type.dart';
import '../../widgets/v3_widgets.dart';
import '../sheets/time_sheet_widgets.dart' show V3TimeDetailRow, V3TimeSwitch;
import 'time_bought_words.dart';

/// The TIME BOUGHT card on a bill that buys time (`V3.7j`, Figma 486:32143):
/// "About 22 hours a month, back to you both." and, with other bills that buy
/// time, "With the house help, ₹16,500 buys you 40 hours."
class V3TimeBoughtCard extends StatelessWidget {
  static const ValueKey<String> cardKey = ValueKey<String>(
    'v3_time_bought_card',
  );

  final TimeBoughtCardWords words;

  /// Opens Routines (`V3.7m`); null draws the card without a tap.
  final VoidCallback? onTap;

  const V3TimeBoughtCard({
    super.key = cardKey,
    required this.words,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final head = V3Text.planTitle.copyWith(
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
      color: V3Colors.ink,
    );
    final sub = V3Text.secondary.copyWith(color: V3Colors.graphite);
    TextStyle mono(TextStyle s) => s.copyWith(
      fontFamily: V3Text.monoFamily,
      fontWeight: FontWeight.w400,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Semantics(
      container: true,
      button: onTap != null,
      label: ['Time bought', words.headline, ?words.withOthers].join('. '),
      onTapHint: onTap == null ? null : 'Open routines',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(V3Space.cardPadding),
          decoration: CoveShape.decoration(
            V3Radius.card,
            color: V3Colors.paper,
            smoothing: V3Radius.smoothing,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'TIME BOUGHT',
                style: V3Text.widgetCaps.copyWith(color: V3Colors.graphite),
              ),
              const SizedBox(height: V3Space.xs),
              V3InlineMonoText(
                text: words.headline,
                proseStyle: head,
                monoStyle: mono(head),
              ),
              if (words.withOthers != null) ...[
                const SizedBox(height: V3Space.xs),
                V3InlineMonoText(
                  text: words.withOthers!,
                  proseStyle: sub,
                  monoStyle: mono(sub),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// "Buys time" and, when on, "About how many hours a month?" with a number
/// field and the hint chip the bill's name earns (`V3.7j` item 4).
// NO-FRAME: the bill form's "Buys time" row and hours field (built from the
// V3.4d bill form rows and the V3.7f switch row).
class V3BuysTimeField extends StatelessWidget {
  static const ValueKey<String> switchKey = ValueKey<String>(
    'v3_bill_buys_time',
  );
  static const ValueKey<String> hoursKey = ValueKey<String>(
    'v3_bill_buys_time_hours',
  );
  static ValueKey<String> hintKey(int hours) =>
      ValueKey<String>('v3_bill_buys_time_hint_$hours');

  final bool on;
  final ValueChanged<bool> onToggle;
  final TextEditingController hours;
  final FocusNode focusNode;
  final String billName;
  final VoidCallback onChanged;

  const V3BuysTimeField({
    super.key,
    required this.on,
    required this.onToggle,
    required this.hours,
    required this.focusNode,
    required this.billName,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final hint = timeBoughtHintHours(billName);
    final field = V3Text.planTitle.copyWith(
      fontFamily: V3Text.monoFamily,
      fontWeight: FontWeight.w400,
      letterSpacing: 0,
      color: V3Colors.ink,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          toggled: on,
          child: V3TimeDetailRow(
            key: switchKey,
            label: 'Buys time',
            value: on ? 'On' : 'Off',
            trailing: V3TimeSwitch(on: on),
            showChevron: false,
            lastRule: !on,
            onTap: () => onToggle(!on),
          ),
        ),
        if (on) ...[
          const SizedBox(height: V3Space.md),
          Text(
            'About how many hours a month?',
            style: V3Text.secondary.copyWith(color: V3Colors.graphite),
          ),
          TextField(
            key: hoursKey,
            controller: hours,
            focusNode: focusNode,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(3),
            ],
            style: field,
            cursorColor: V3Colors.ink,
            onChanged: (_) => onChanged(),
            decoration: InputDecoration(
              isDense: true,
              hintText: '0',
              hintStyle: field.copyWith(color: V3Colors.midText),
              contentPadding: const EdgeInsets.symmetric(vertical: V3Space.sm),
              enabledBorder: const UnderlineInputBorder(
                borderSide: BorderSide(color: V3Colors.line),
              ),
              focusedBorder: const UnderlineInputBorder(
                borderSide: BorderSide(color: V3Colors.ink),
              ),
            ),
          ),
          if (hint != null && hours.text.trim() != '$hint') ...[
            const SizedBox(height: V3Space.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: V3Chip(
                key: hintKey(hint),
                label: timeBoughtHintLabel(hint),
                monoFigures: true,
                onSelected: (_) {
                  hours.text = '$hint';
                  onChanged();
                },
              ),
            ),
          ],
        ],
      ],
    );
  }
}

/// Typed hours to minutes a month, or null when empty or zero.
int? buysTimeMinutes({required bool on, required String typed}) {
  if (!on) return null;
  final h = int.tryParse(typed.trim());
  return (h == null || h <= 0) ? null : h * 60;
}
