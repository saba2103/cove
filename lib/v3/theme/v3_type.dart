import 'package:flutter/widgets.dart';

import 'v3_tokens.dart';

export '../widgets/cove_amount.dart' show CoveAmount;

/// Colourless text styles for Cove v3 ("Ancy's Cove").
///
/// Every value comes from `design/tokens.v3.json` via [V3TypeTokens]:
/// - Words use [uiFamily] (`Urbanist`) with [monoFamily] (`SpaceMonoCove`) in
///   `fontFamilyFallback` so any stray `₹` (`U+20B9`) resolves to the bundled
///   mono font instead of falling back to a system font.
/// - Numbers and mono caps use [monoFamily] (`SpaceMonoCove`) across all four
///   weights (`400`, `500`, `600`, `700`) with tabular figure features enabled.
/// - Colour is never baked in; apply a [V3Colors] token at the call site.
abstract final class V3Text {
  /// UI prose and heading family (`Urbanist`).
  static const String uiFamily = V3TypeTokens.familyUi;

  /// Numeric and mono-caps family (`SpaceMonoCove`, native `₹` in 400–700).
  static const String monoFamily = V3TypeTokens.familyMono;

  /// Page header title — Urbanist Bold `32`, tracking `-0.48`.
  static const TextStyle pageTitle = V3TypeTokens.pageTitle;

  /// Home two-line headline — Urbanist SemiBold `26`, line height `1.18`.
  static const TextStyle headline = V3TypeTokens.headline;

  /// Primary row title — Urbanist SemiBold `17/20`.
  static const TextStyle rowTitle = V3TypeTokens.rowTitle;

  /// Card and section title — Urbanist SemiBold `17` (snapped from Figma `16`).
  static const TextStyle cardTitle = V3TypeTokens.cardTitle;

  /// Plan and display card title — Urbanist Bold `22` (snapped from Figma `20`).
  static const TextStyle planTitle = V3TypeTokens.planTitle;

  /// Pill, chip, and active nav label — Urbanist SemiBold `15`.
  static const TextStyle pill = V3TypeTokens.pill;

  /// Secondary / meta small copy — Urbanist Medium `13` (snapped from Figma `12`).
  static const TextStyle small = V3TypeTokens.small;

  /// Widget header uppercase label — Urbanist Bold `12` (snapped from `11`), `+8%` tracking.
  static const TextStyle widgetCaps = V3TypeTokens.widgetCaps;

  /// Quiet uppercase label — Urbanist SemiBold `12` (snapped from `10`), `+7%` tracking.
  static const TextStyle tinyCaps = V3TypeTokens.tinyCaps;

  /// Hero figure — SpaceMonoCove Medium `42`, tracking `-2.52` (`₹` at 50% via `CoveAmount`).
  static const TextStyle monoHero = V3TypeTokens.monoHero;

  /// Home widget figure — SpaceMonoCove Regular `32` (snapped from `34`), `-5%` tracking.
  static const TextStyle monoWidget = V3TypeTokens.monoWidget;

  /// Card figure — SpaceMonoCove Regular `26`, tracking `-1.30`.
  static const TextStyle monoCard = V3TypeTokens.monoCard;

  /// Big mono readout — SpaceMonoCove Medium `44`, tracking `-1.76` (`₹` at 50% via `CoveAmount`).
  static const TextStyle monoBig = V3TypeTokens.monoBig;

  /// Spends category and row amounts — SpaceMonoCove SemiBold `15`, `-2%` tracking.
  static const TextStyle monoRow = V3TypeTokens.monoRow;

  /// Bold mono uppercase caption — SpaceMonoCove Bold `12` (snapped from `10.5`), `+7%` tracking.
  static const TextStyle monoCaps = V3TypeTokens.monoCaps;

  /// Budget/Left captions, compact pills, and bar labels — SpaceMonoCove Medium `13`.
  static const TextStyle monoSmall = V3TypeTokens.monoSmall;

  /// Ordered map of every [V3Text] style for verification tests and the v3 gallery.
  static const Map<String, TextStyle> allStyles = <String, TextStyle>{
    'pageTitle': pageTitle,
    'headline': headline,
    'rowTitle': rowTitle,
    'cardTitle': cardTitle,
    'planTitle': planTitle,
    'pill': pill,
    'small': small,
    'widgetCaps': widgetCaps,
    'tinyCaps': tinyCaps,
    'monoHero': monoHero,
    'monoWidget': monoWidget,
    'monoCard': monoCard,
    'monoBig': monoBig,
    'monoRow': monoRow,
    'monoCaps': monoCaps,
    'monoSmall': monoSmall,
  };
}
