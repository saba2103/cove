import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/shape/cove_shape.dart';
import '../../core/utils/cove_currency_formatter.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';
import 'v3_icons.dart';

/// Maximum rupee amount accepted by v3 keypad flows (`₹1,00,00,000` = ₹1 crore,
/// `PROMPTS-V3-PHASE2.md` § V3.2d item 1).
const double kV3KeypadMaxAmount = 10000000.0;

/// Result of applying a single keypad press to a raw amount string.
@immutable
class V3KeypadInputResult {
  /// Updated raw amount string (e.g. `''`, `'842'`, `'842.'`, `'842.50'`).
  final String raw;

  /// True when the key press was rejected because it would exceed [maxAmount].
  final bool exceededMax;

  const V3KeypadInputResult({
    required this.raw,
    this.exceededMax = false,
  });
}

/// Pure keypad input reducer shared by Add again (`V3.2c`), Add spend (`V3.2d`),
/// Edit spend (`V3.2f`), and Budget sheets (`V3.2g`):
/// - Leading `'0'` on an empty buffer is ignored.
/// - A second `'.'` is ignored; pressing `'.'` on an empty buffer yields `'0.'`
///   when [allowDecimal] is `true`.
/// - At most 2 fractional (paise) digits are accepted.
/// - Any digit that pushes the numeric value strictly above [maxAmount] is
///   refused with `exceededMax: true`.
V3KeypadInputResult applyV3KeypadDigit(
  String current,
  int digit, {
  double maxAmount = kV3KeypadMaxAmount,
}) {
  assert(digit >= 0 && digit <= 9);
  if (current.isEmpty && digit == 0) {
    return V3KeypadInputResult(raw: current);
  }

  if (current == '0') {
    if (digit == 0) return V3KeypadInputResult(raw: current);
    return V3KeypadInputResult(raw: '$digit');
  }

  final dotIndex = current.indexOf('.');
  if (dotIndex >= 0) {
    final fractionalLength = current.length - dotIndex - 1;
    if (fractionalLength >= 2) {
      return V3KeypadInputResult(raw: current);
    }
  }

  final candidate = '$current$digit';
  final parsed = double.tryParse(candidate);
  if (parsed == null || !parsed.isFinite) {
    return V3KeypadInputResult(raw: current);
  }
  if (parsed > maxAmount) {
    return V3KeypadInputResult(raw: current, exceededMax: true);
  }
  return V3KeypadInputResult(raw: candidate);
}

/// Applies a decimal point press to [current].
String applyV3KeypadDecimalPoint(String current, {bool allowDecimal = true}) {
  if (!allowDecimal || current.contains('.')) return current;
  if (current.isEmpty) return '0.';
  return '$current.';
}

/// Applies a backspace press to [current].
String applyV3KeypadBackspace(String current) {
  if (current.isEmpty) return '';
  final shortened = current.substring(0, current.length - 1);
  if (shortened == '0') return '';
  return shortened;
}

/// Parses a raw keypad buffer (`''`, `'842'`, `'842.'`, `'842.50'`) into a
/// non-negative rupee amount (`0.0` when empty).
double parseV3KeypadAmount(String raw) {
  if (raw.isEmpty) return 0.0;
  final normalized = raw.endsWith('.') ? raw.substring(0, raw.length - 1) : raw;
  if (normalized.isEmpty) return 0.0;
  final value = double.tryParse(normalized);
  if (value == null || !value.isFinite || value <= 0.0) return 0.0;
  return value;
}

/// Formats a live keypad buffer with Indian grouping on the integer part while
/// preserving an in-progress decimal point or trailing paise zero (`'842.'`,
/// `'842.5'`, `'842.50'`). Returns `'0'` when [raw] is empty.
String formatV3KeypadBuffer(String raw) {
  if (raw.isEmpty) return '0';
  final parts = raw.split('.');
  final intPartStr = parts.first;
  final intVal = intPartStr.isEmpty ? 0 : (int.tryParse(intPartStr) ?? 0);
  final formattedInt = formatCoveAmount(intVal);
  if (parts.length == 1) {
    return formattedInt;
  }
  return '$formattedInt.${parts[1]}';
}

/// Left-aligned hero amount readout with `50%` baseline `₹`, `SpaceMonoCove`
/// `64dp` digits ([V3Text.monoAmountInput]), and the `2×44dp` burnt caret
/// (`486:15482`, `486:15873`).
class V3KeypadAmountReadout extends StatelessWidget {
  final String rawAmount;
  final String currencySymbol;
  final bool showCaret;

  const V3KeypadAmountReadout({
    super.key,
    required this.rawAmount,
    this.currencySymbol = '₹',
    this.showCaret = true,
  });

  @override
  Widget build(BuildContext context) {
    final isEmpty = rawAmount.isEmpty;
    final displayDigits = formatV3KeypadBuffer(rawAmount);
    final digitColor = isEmpty ? V3Colors.midText : V3Colors.ink;
    final baseStyle = V3Text.monoAmountInput
        .copyWith(color: digitColor)
        .resolveBold(context);
    final symbolSize =
        (baseStyle.fontSize ?? V3Text.monoAmountInput.fontSize!) *
            V3Size.rupeeHeroScale;

    return Semantics(
      container: true,
      liveRegion: true,
      label: isEmpty
          ? 'Amount empty, $currencySymbol 0'
          : 'Amount $currencySymbol$displayDigits',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: currencySymbol,
                    style: baseStyle.copyWith(
                      fontSize: symbolSize,
                      letterSpacing: 0,
                    ),
                  ),
                  TextSpan(text: displayDigits),
                ],
              ),
              style: baseStyle,
              maxLines: 1,
            ),
            if (showCaret) ...[
              const SizedBox(width: V3Space.xs),
              Container(
                key: const ValueKey('v3_keypad_amount_caret'),
                width: V3Size.caretWidth,
                height: V3Size.caretHeight,
                decoration: CoveShape.decoration(
                  V3Radius.growthBar,
                  color: V3Colors.burnt,
                  smoothing: V3Radius.smoothing,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Shared 3×4 numeric keypad for Cove v3 sheets (`486:15502`, `486:15876`).
///
/// - Keys: digits `1–9`, `.` (hidden when [showDecimalPoint] is `false`), `0`,
///   and `backspace` ([V3IconKey.backspace]).
/// - Typography: [V3Text.monoCard] (`SpaceMonoCove` Regular `26dp`, tabular
///   figures) in [V3Colors.ink].
/// - Targets: every interactive cell is at least [V3Size.keypadKeyHeight]
///   (`50dp` >= `48dp` / `44dp` floor) tall and expands equally across the
///   3-column grid, growing taller automatically when `textScaler > 1.0`.
class V3Keypad extends StatelessWidget {
  static ValueKey<String> digitKey(int digit) =>
      ValueKey<String>('v3_keypad_digit_$digit');
  static const ValueKey<String> decimalKey =
      ValueKey<String>('v3_keypad_decimal');
  static const ValueKey<String> backspaceKey =
      ValueKey<String>('v3_keypad_backspace');

  final ValueChanged<int> onDigit;
  final VoidCallback? onDecimalPoint;
  final VoidCallback onBackspace;
  final VoidCallback? onClearAll;
  final bool showDecimalPoint;

  const V3Keypad({
    super.key,
    required this.onDigit,
    this.onDecimalPoint,
    required this.onBackspace,
    this.onClearAll,
    this.showDecimalPoint = true,
  });

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final scaledFontHeight = textScaler.scale(
      (V3Text.monoCard.fontSize ?? 26.0) * (V3Text.monoCard.height ?? 1.25),
    );
    final keyHeight = math.max(
      V3Size.keypadKeyHeight,
      math.max(V3Size.minTapTarget, scaledFontHeight + V3Space.gridGap),
    );

    Widget buildDigit(int digit) {
      return Expanded(
        child: _V3KeypadCell(
          key: digitKey(digit),
          height: keyHeight,
          semanticLabel: '$digit',
          onTap: () => onDigit(digit),
          child: Text(
            '$digit',
            style: V3Text.monoCard.copyWith(color: V3Colors.ink),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var row = 0; row < 3; row++) ...[
          if (row > 0) const SizedBox(height: V3Space.xs),
          Row(
            children: [
              buildDigit(row * 3 + 1),
              const SizedBox(width: V3Space.xs),
              buildDigit(row * 3 + 2),
              const SizedBox(width: V3Space.xs),
              buildDigit(row * 3 + 3),
            ],
          ),
        ],
        const SizedBox(height: V3Space.xs),
        Row(
          children: [
            Expanded(
              child: showDecimalPoint
                  ? _V3KeypadCell(
                      key: decimalKey,
                      height: keyHeight,
                      semanticLabel: 'Decimal point',
                      onTap: onDecimalPoint,
                      child: Text(
                        '.',
                        style: V3Text.monoCard.copyWith(color: V3Colors.ink),
                      ),
                    )
                  : SizedBox(height: keyHeight),
            ),
            const SizedBox(width: V3Space.xs),
            buildDigit(0),
            const SizedBox(width: V3Space.xs),
            Expanded(
              child: _V3KeypadCell(
                key: backspaceKey,
                height: keyHeight,
                semanticLabel: 'Backspace',
                onTap: onBackspace,
                onLongPress: onClearAll,
                child: const V3Icon(
                  icon: V3IconKey.backspace,
                  size: V3Size.fabIcon,
                  color: V3Colors.ink,
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _V3KeypadCell extends StatelessWidget {
  final double height;
  final String semanticLabel;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget child;

  const _V3KeypadCell({
    super.key,
    required this.height,
    required this.semanticLabel,
    required this.onTap,
    this.onLongPress,
    required this.child,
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
      enabled: onTap != null,
      label: semanticLabel,
      onTap: onTap,
      onLongPress: onLongPress,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: V3Size.minTapTarget,
          minHeight: height,
        ),
        child: Material(
          color: Colors.transparent,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            customBorder: shape,
            highlightColor: V3Colors.paper.withValues(alpha: 0.7),
            splashColor: V3Colors.paper.withValues(alpha: 0.5),
            onTap: onTap,
            onLongPress: onLongPress,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}
