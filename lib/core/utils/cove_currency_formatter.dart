import 'dart:math' as math;

import 'package:intl/intl.dart';

/// True mathematical minus sign (`U+2212`, `−`) used for negative amounts in Cove.
const String kCoveTrueMinus = '\u2212';

/// Centralized Indian numbering system formatter (e.g. 1,00,00,000 format).
final NumberFormat _coveDecimalAmountFormat =
    NumberFormat('#,##,##0.00', 'en_IN');
final NumberFormat _coveIntegerAmountFormat =
    NumberFormat('#,##,##0', 'en_IN');

/// Rounds a non-negative [value] half-up (`0.5` rounds up to `1`), compensating
/// for IEEE-754 binary representation of decimal `.5` / `.05` / `.005` boundaries.
int _roundHalfUpNonNegative(double value) {
  return (value + 0.5 + 1e-11).floor();
}

String _prefixSignAndSymbol({
  required String magnitude,
  required bool isNegative,
  String? symbol,
}) {
  final sym = symbol ?? '';
  if (!isNegative || magnitude == '0') {
    return '$sym$magnitude';
  }
  return '$kCoveTrueMinus$sym$magnitude';
}

/// Formats a numeric amount using the `en-IN` (`1,00,00,000`) Indian numbering system.
///
/// - **Full mode (`compact: false`, default)**: shows full `en-IN` grouping;
///   omits `.00` for whole numbers and shows two decimal places when non-zero.
/// - **Compact mode (`compact: true`)**:
///   - Below `1,000`: whole number rounded half-up (`0`, `842`, `999`; `999.5` -> `1K`).
///   - `1,000` to `99,999`: `K` with at most 1 decimal, trailing `.0` dropped
///     (`1K`, `19K`, `38.4K`; `99,950..99,999` promotes to `1L`).
///   - `1,00,000` to `9,99,999`: `L` with at most 2 decimals, trailing zeros
///     dropped (`1L`, `1.46L`, `5.1L`; `9,99,500..9,99,999` promotes to `10L`).
///   - `10,00,000` and above: `L` with at most 1 decimal, trailing `.0` dropped
///     (`10L`, `23.3L`, `100L`).
/// - **Negatives**: uses the true minus `U+2212` (`−`), placed before [symbol]
///   when [symbol] is supplied (`−₹2.3K`), and never emits `−0`.
String formatCoveAmount(
  num amount, {
  bool compact = false,
  String? symbol,
}) {
  final isNeg = amount < 0;
  if (!compact) {
    final absVal = amount.abs().toDouble();
    final roundedCents = _roundHalfUpNonNegative(absVal * 100.0);
    if (roundedCents == 0) {
      return _prefixSignAndSymbol(
        magnitude: '0',
        isNegative: false,
        symbol: symbol,
      );
    }
    final magnitude = roundedCents % 100 == 0
        ? _coveIntegerAmountFormat.format(roundedCents ~/ 100)
        : _coveDecimalAmountFormat.format(roundedCents / 100.0);
    return _prefixSignAndSymbol(
      magnitude: magnitude,
      isNegative: isNeg,
      symbol: symbol,
    );
  }

  final magnitude = _formatCompactMagnitude(amount);
  return _prefixSignAndSymbol(
    magnitude: magnitude,
    isNegative: isNeg && magnitude != '0',
    symbol: symbol,
  );
}

String _formatCompactMagnitude(num amount) {
  if (amount is int) {
    final a = amount.abs();
    if (a == 0) return '0';
    if (a < 1000) return a.toString();
    if (a < 100000) {
      final tenthsK = (a + 50) ~/ 100;
      if (tenthsK >= 1000) return '1L';
      return tenthsK % 10 == 0
          ? '${tenthsK ~/ 10}K'
          : '${tenthsK ~/ 10}.${tenthsK % 10}K';
    }
    if (a < 1000000) {
      final hundredthsL = (a + 500) ~/ 1000;
      if (hundredthsL >= 1000) return '10L';
      return _formatHundredthsL(hundredthsL);
    }
    final tenthsL = (a + 5000) ~/ 10000;
    return _formatTenthsL(tenthsL);
  }

  final a = amount.abs().toDouble();
  if (a < 1000.0) {
    final whole = _roundHalfUpNonNegative(a);
    if (whole == 0) return '0';
    if (whole < 1000) return whole.toString();
    return '1K';
  }
  if (a < 100000.0) {
    final tenthsK = _roundHalfUpNonNegative(a / 100.0);
    if (tenthsK >= 1000) return '1L';
    return tenthsK % 10 == 0
        ? '${tenthsK ~/ 10}K'
        : '${tenthsK ~/ 10}.${tenthsK % 10}K';
  }
  if (a < 1000000.0) {
    final hundredthsL = _roundHalfUpNonNegative(a / 1000.0);
    if (hundredthsL >= 1000) return '10L';
    return _formatHundredthsL(hundredthsL);
  }
  final tenthsL = _roundHalfUpNonNegative(a / 10000.0);
  return _formatTenthsL(tenthsL);
}

String _formatHundredthsL(int hundredthsL) {
  final whole = hundredthsL ~/ 100;
  final rem = hundredthsL % 100;
  if (rem == 0) return '${whole}L';
  if (rem % 10 == 0) return '$whole.${rem ~/ 10}L';
  return '$whole.${rem.toString().padLeft(2, '0')}L';
}

String _formatTenthsL(int tenthsL) {
  final whole = _coveIntegerAmountFormat.format(tenthsL ~/ 10);
  final rem = tenthsL % 10;
  return rem == 0 ? '${whole}L' : '$whole.${rem}L';
}

/// Formats an integer amount string using the 1,00,00,000 Indian comma pattern without decimals.
String formatCoveIntegerAmount(num amount) {
  final isNeg = amount < 0;
  final rounded = _roundHalfUpNonNegative(amount.abs().toDouble());
  if (rounded == 0) return '0';
  final formatted = _coveIntegerAmountFormat.format(rounded);
  return isNeg ? '$kCoveTrueMinus$formatted' : formatted;
}

/// Formats an amount with optional decimals: omits decimals if .00, else up to 2 decimal places.
String formatCoveAmountAuto(num amount) {
  return formatCoveAmount(amount);
}

/// Formats an amount prefixed by [symbol] using the 1,00,00,000 Indian comma
/// pattern (or short `K`/`L` notation when [compact] is `true`), placing true
/// minus `U+2212` (`−`) before [symbol] for negative numbers.
String formatCoveCurrency(
  num amount,
  String symbol, {
  bool? showDecimals,
  bool compact = false,
}) {
  if (compact) {
    return formatCoveAmount(amount, compact: true, symbol: symbol);
  }
  if (showDecimals == false) {
    final rounded = _roundHalfUpNonNegative(amount.abs().toDouble());
    return _prefixSignAndSymbol(
      magnitude: _coveIntegerAmountFormat.format(rounded),
      isNegative: amount < 0 && rounded != 0,
      symbol: symbol,
    );
  }
  return formatCoveAmount(amount, symbol: symbol);
}

/// Computes whole-number percentage shares for [values] using the
/// largest-remainder (Hamilton) method so non-zero totals always sum to `100`.
///
/// Negative entries are clamped to `0`. When [values] is empty or its clamped
/// sum is `0`, returns zeroes of the same length. Ties in fractional remainder
/// are broken deterministically by earlier index.
List<int> largestRemainderShares(List<num> values) {
  if (values.isEmpty) return const <int>[];
  final clamped =
      values.map((v) => math.max(0.0, v.toDouble())).toList(growable: false);
  final total = clamped.fold<double>(0.0, (sum, v) => sum + v);
  if (total <= 0.0) {
    return List<int>.filled(values.length, 0);
  }

  final raw = clamped.map((v) => (v / total) * 100.0).toList(growable: false);
  final floors = raw.map((v) => v.floor()).toList();
  var remainder = 100 - floors.fold<int>(0, (sum, v) => sum + v);

  final indices = List<int>.generate(values.length, (i) => i);
  indices.sort((a, b) {
    final fracA = raw[a] - floors[a];
    final fracB = raw[b] - floors[b];
    final cmp = fracB.compareTo(fracA);
    return cmp != 0 ? cmp : a.compareTo(b);
  });

  for (final idx in indices) {
    if (remainder <= 0) break;
    floors[idx] += 1;
    remainder -= 1;
  }
  return floors;
}
