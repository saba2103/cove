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

  /// Sheet heading — Urbanist Bold `26` (snapped from Figma `28` to handoff `sheetTitle`).
  static const TextStyle sheetTitle = V3TypeTokens.sheetTitle;

  /// Home two-line headline — Urbanist SemiBold `26`, line height `1.18`.
  static const TextStyle headline = V3TypeTokens.headline;

  /// Primary row and CTA button title — Urbanist SemiBold `17/20`.
  static const TextStyle rowTitle = V3TypeTokens.rowTitle;

  /// Card and section title — Urbanist SemiBold `17` (snapped from Figma `16`).
  static const TextStyle cardTitle = V3TypeTokens.cardTitle;

  /// Plan and display card title — Urbanist Bold `22` (snapped from Figma `20`).
  static const TextStyle planTitle = V3TypeTokens.planTitle;

  /// Pill, selected chip, and active nav label — Urbanist SemiBold `15/18`.
  static const TextStyle pill = V3TypeTokens.pill;

  /// Row meta sub-line, unselected chip, and toast copy — Urbanist Medium `15` (snapped from `14–15`).
  static const TextStyle secondary = V3TypeTokens.secondary;

  /// Compact secondary / menu sub-line — Urbanist Medium `13` (snapped from Figma `12–13`).
  static const TextStyle small = V3TypeTokens.small;

  /// Widget header and field uppercase label — Urbanist Bold `12` (`+8%` tracking).
  static const TextStyle widgetCaps = V3TypeTokens.widgetCaps;

  /// Quiet uppercase label — Urbanist SemiBold `12` (snapped from `10`, `+7%` tracking).
  static const TextStyle tinyCaps = V3TypeTokens.tinyCaps;

  /// Hero figure — SpaceMonoCove Medium `42`, tracking `-2.52` (`₹` at 50% via `CoveAmount`).
  static const TextStyle monoHero = V3TypeTokens.monoHero;

  /// Home widget figure — SpaceMonoCove Regular `32` (snapped from `34`), `-5%` tracking.
  static const TextStyle monoWidget = V3TypeTokens.monoWidget;

  /// Card and sheet figure — SpaceMonoCove Regular `26`, tracking `-1.30`.
  static const TextStyle monoCard = V3TypeTokens.monoCard;

  /// Where you stand Now hero — SpaceMonoCove Regular `40/40`, `-5%` (`₹` at 50%; change 23).
  static const TextStyle monoStand = V3TypeTokens.monoStand;

  /// Where you stand You put in — SpaceMonoCove Regular `20`, `-3%` (change 23).
  static const TextStyle monoPutIn = V3TypeTokens.monoPutIn;

  /// Big mono readout — SpaceMonoCove Medium `44`, tracking `-1.76` (`₹` at 50% via `CoveAmount`).
  static const TextStyle monoBig = V3TypeTokens.monoBig;

  /// Add-sheet hero keypad amount figure — SpaceMonoCove Regular `64`, tracking `-3.20` (`₹` at 50%).
  static const TextStyle monoAmountInput = V3TypeTokens.monoAmountInput;

  /// Standard Row trailing amount — SpaceMonoCove Regular `17/20`, `-2%` tracking (`486:7986`).
  /// Time page next-up clock — SpaceMonoCove Regular `60`, tracking `-6%`.
  static const TextStyle monoClock = V3TypeTokens.monoClock;

  static const TextStyle monoAmount = V3TypeTokens.monoAmount;

  /// Calendar Day free-together figure — SpaceMonoCove Regular `72`, tracking `-6%`.
  static const TextStyle monoFree = V3TypeTokens.monoFree;

  /// Habits streak figure — SpaceMonoCove Medium `85/88`, tracking `-7%`.
  static const TextStyle monoStreak = V3TypeTokens.monoStreak;

  /// Calendar week strip date — SpaceMonoCove Regular `22/24`.
  static const TextStyle monoDate = V3TypeTokens.monoDate;

  /// Compact Spends ranked/stat amounts — SpaceMonoCove SemiBold `15/20`, `-2%` tracking (`486:8511`).
  static const TextStyle monoRow = V3TypeTokens.monoRow;

  /// Bold mono uppercase caption — SpaceMonoCove Bold `12` (snapped from `10.5`), `+7%` tracking.
  static const TextStyle monoCaps = V3TypeTokens.monoCaps;

  /// Section readout, share %, and compact pills — SpaceMonoCove Medium `13`.
  static const TextStyle monoSmall = V3TypeTokens.monoSmall;

  /// Calendar plan and birthday titles — Urbanist SemiBold `14` (change 31).
  static const TextStyle calEvent = V3TypeTokens.calEvent;

  /// Calendar habit titles — Urbanist Medium `14` (change 31).
  static const TextStyle calHabit = V3TypeTokens.calHabit;

  /// Calendar month dates — SpaceMonoCove Regular `16` (change 38).
  static const TextStyle monoMonthDate = V3TypeTokens.monoMonthDate;

  /// Calendar week strip dates — SpaceMonoCove Regular `17/22` (change 75).
  static const TextStyle monoWeekDate = V3TypeTokens.monoWeekDate;

  /// Day of the month picker dates (mono 16, change 59).
  static const TextStyle monoDay = V3TypeTokens.monoDay;

  /// Welcome "Welcome to": Urbanist SemiBold `20` (change 02).
  static const TextStyle welcomeHello = V3TypeTokens.welcomeHello;

  /// Welcome wheel feature title: Urbanist Bold `24/30` (change 02).
  static const TextStyle welcomeFeature = V3TypeTokens.welcomeFeature;

  /// Welcome promise and feature line: Urbanist Medium `17/24` (change 02).
  static const TextStyle welcomeLine = V3TypeTokens.welcomeLine;

  /// Invite your partner (change 60, 692:47890), off the type steps as in
  /// the prototype's `.inv`: title Bold `34/41`.
  static const TextStyle inviteTitle = V3TypeTokens.inviteTitle;

  /// Invite: the line under the title, Medium `16/19`.
  static const TextStyle inviteLine = V3TypeTokens.inviteLine;

  /// Invite: a way's title, SemiBold `20/24`.
  static const TextStyle inviteWayTitle = V3TypeTokens.inviteWayTitle;

  /// Invite: the line under a way, Medium `14/19`.
  static const TextStyle inviteWayLine = V3TypeTokens.inviteWayLine;

  /// Invite: a digit inside a way line, mono `14/19`.
  static const TextStyle inviteWayLineMono = V3TypeTokens.inviteWayLineMono;

  /// Invite: `01` and `02`, mono `15`.
  static const TextStyle inviteWayNumber = V3TypeTokens.inviteWayNumber;

  /// Invite: the six-digit code, mono `30/36`.
  static const TextStyle inviteCode = V3TypeTokens.inviteCode;
  static const TextStyle codeCountdown = V3TypeTokens.codeCountdown;

  /// Invite: the link, mono `16`.
  static const TextStyle inviteLink = V3TypeTokens.inviteLink;

  /// Ordered map of every [V3Text] style for verification tests and the v3 gallery.
  static const Map<String, TextStyle> allStyles = <String, TextStyle>{
    'pageTitle': pageTitle,
    'sheetTitle': sheetTitle,
    'headline': headline,
    'rowTitle': rowTitle,
    'cardTitle': cardTitle,
    'planTitle': planTitle,
    'pill': pill,
    'secondary': secondary,
    'small': small,
    'widgetCaps': widgetCaps,
    'tinyCaps': tinyCaps,
    'monoHero': monoHero,
    'monoWidget': monoWidget,
    'monoCard': monoCard,
    'monoStand': monoStand,
    'monoPutIn': monoPutIn,
    'monoBig': monoBig,
    'monoAmountInput': monoAmountInput,
    'monoClock': monoClock,
    'monoAmount': monoAmount,
    'monoFree': monoFree,
    'monoStreak': monoStreak,
    'monoDate': monoDate,
    'monoRow': monoRow,
    'monoCaps': monoCaps,
    'monoSmall': monoSmall,
  };
}

/// Accessibility bold-text support (`MediaQuery.boldTextOf(context)`) for
/// `Text.rich` child spans and `CustomPainter` [TextPainter]s where an explicit
/// `fontWeight` would otherwise override `DefaultTextStyle`'s bold merge.
extension V3BoldTextStyle on TextStyle {
  /// Promotes weights lighter than Bold (`700`) to `FontWeight.w700` when
  /// [boldText] is `true`, leaving styles unchanged when `false`.
  TextStyle withBoldText(bool boldText) {
    if (!boldText) return this;
    return copyWith(fontWeight: FontWeight.w700);
  }

  /// Resolves [withBoldText] against `MediaQuery.boldTextOf(context)`.
  TextStyle resolveBold(BuildContext context) =>
      withBoldText(MediaQuery.boldTextOf(context));
}

