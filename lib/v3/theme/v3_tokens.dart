// GENERATED FILE — do not edit by hand.
// Source: design/tokens.v3.json   Regenerate: dart run tool/gen_tokens.dart

import 'package:flutter/widgets.dart';

/// Light-only colour tokens for Cove v3 ("Ancy's Cove").
/// Raw Figma values that miss WCAG 2.2 AA are preserved for decoration
/// alongside nearest hue-preserving passing substitutes.
abstract final class V3Colors {
  /// Page canvas background.
  static const Color bg = Color(0xFFE8E8E8);
  /// Primary text, active pill fill, section header rules, and primary icons (15.41:1 on bg).
  static const Color ink = Color(0xFF111111);
  /// Secondary text and quiet icons (5.21:1 on bg).
  static const Color graphite = Color(0xFF5F5F5F);
  /// Raw Figma mid grey (2.30:1 on bg). Decorative only — use midText for small text and midMark for meaningful marks.
  static const Color mid = Color(0xFF9A9A96);
  /// WCAG 4.5:1 substitute for color.mid on bg (4.56:1), mist (5.08:1), and paper (5.59:1) for small grey text.
  static const Color midText = Color(0xFF686865);
  /// WCAG 3.0:1 substitute for color.mid / color.ghost / color.line on bg (3.06:1), mist (3.41:1), and paper (3.75:1) for interactive borders and non-text marks.
  static const Color midMark = Color(0xFF848480);
  /// Raw Figma ghost grey (1.52:1 on bg). Decorative tracks and faint ticks only — use ghostLarge for 26dp headline line 2.
  static const Color ghost = Color(0xFFBEBEBB);
  /// WCAG 3.0:1 large-text substitute for color.ghost on bg (3.72:1), mist (4.14:1), and paper (4.56:1) for 24dp+ regular or 18.66dp+ bold text.
  static const Color ghostLarge = Color(0xFF767672);
  /// Decorative hairline rules and row separators (1.26:1 on bg). Use midMark for interactive control boundaries.
  static const Color line = Color(0xFFD0D0CD);
  /// Soft warm off-white surface and mist card variant.
  static const Color mist = Color(0xFFF4F4F2);
  /// White card, floating bar surface, secondary button fill, and white text on ink (18.88:1) or burnt (5.64:1).
  static const Color paper = Color(0xFFFFFFFF);
  /// Primary action fill, over-budget / missed-payment accent, and burnt card surface (4.60:1 on bg; white text 5.64:1).
  static const Color burnt = Color(0xFFB3430F);
  /// Soft celebration green wash for good-tint widget cards (e.g. Bills all paid).
  static const Color goodTint = Color(0xFFEEF4EA);
  /// Calendar plan card for both of you (prototype --event; 486:26685). Ink text 13.0:1.
  static const Color planTint = Color(0xFFE3D4C5);
  /// Calendar plan card for one person (prototype --past; 486:27468). Ink 12.4:1, graphite 4.7:1.
  static const Color planSolo = Color(0xFFDBDBDB);
  /// Quiet red wash behind a down growth chip (Bring in 486:25949). Figma's #e1d4ce gives burnt text 3.89:1, so this is the nearest passing substitute (4.65:1).
  static const Color burntTint = Color(0xFFF3E7E1);
  /// File viewer ground (change 55, prototype .dv-view): the dark page a paper's pages sit on. Paper text on it 14.35:1, ghost 7.70:1.
  static const Color viewerGround = Color(0xFF2A2A2A);
  /// Card face for the home creator's cards (change 65, prototype Accounts card face). Paper text 18.1:1, ghost 9.71:1.
  static const Color cardFaceYours = Color(0xFF161616);
  /// Card face for the partner's cards (change 65). Paper text 8.88:1, ghost 4.77:1.
  static const Color cardFaceTheirs = Color(0xFF4A4A48);
  /// Card chip gradient start (change 65, wave10.js CARD_CHIP). Decoration only, never text.
  static const Color chipGoldLight = Color(0xFFE6D3A3);
  /// Card chip gradient end (change 65). Decoration only, never text.
  static const Color chipGoldDark = Color(0xFFB8995C);
  /// Card chip contacts and centre plate lines (change 65). Decoration only, never text.
  static const Color chipPlate = Color(0xFF8A7344);
  /// 42% ink dim backdrop behind bottom sheets and modal overlays.
  static const Color scrim = Color(0x6B111111);
  /// Light warm orange for Undo label on dark ink toast pills (10.75:1 on ink).
  static const Color toastUndo = Color(0xFFF2B68F);
  /// spend/over-text (CSS --over-t): text in an error state, e.g. the Spent widget over budget (change 01). 6.64:1 on paper, 6.03:1 on mist, 5.42:1 on bg. Use this, never status.spendOver, for small error text.
  static const Color overText = Color(0xFFA8322F);
  /// Welcome wheel (change 02): the 0.6dp edge drawn inside the tile in focus. Decoration only, never text.
  static const Color welcomeEdge = Color(0xFFC9561F);
  /// Welcome wheel (change 02): the warm glow behind the tile in focus, drawn at 22% with blur sigma 20. Decoration only, never text.
  static const Color welcomeGlow = Color(0xFFFF6924);
  /// Positive state mark, ticked dots, Daily spend under-budget outline, and free icon (3.04:1 on bg, 3.39:1 on mist, 3.73:1 on paper).
  static const Color good = Color(0xFF56933A);
  /// Raw Figma good-text (4.73:1 on mist, 5.21:1 on paper; 4.25:1 on bg — use goodTextOnBg for small text on bg).
  static const Color goodText = Color(0xFF3F7A2A);
  /// WCAG 4.5:1 substitute for status.goodText when small text sits directly on bg (4.61:1 on bg, 5.12:1 on mist, 5.64:1 on paper).
  static const Color goodTextOnBg = Color(0xFF3C7428);
  /// Daily spend calendar over-budget cell and legend outline (486:13684, 486:13752), and the Spent widget's over-budget outline and lines (change 01). 3.44:1 on bg, 3.83:1 on mist, 4.25:1 on paper: outlines and lines only, never text (use color.overText).
  static const Color spendOver = Color(0xFFD44C4C);
  /// Raw Figma bills teal fill (3.17:1 on mist, 3.50:1 on paper; 2.85:1 on bg — use billsFillMark for meaningful marks on bg).
  static const Color billsFill = Color(0xFF6C8F96);
  /// WCAG 3.0:1 substitute for money.billsFill on bg (3.05:1), mist (3.40:1), and paper (3.74:1).
  static const Color billsFillMark = Color(0xFF678A90);
  /// Bills teal text (4.72:1 on bg, 5.26:1 on mist, 5.79:1 on paper).
  static const Color billsText = Color(0xFF396D77);
  /// Travel category (6.12:1 on bg).
  static const Color categoryTravel = Color(0xFF165695);
  /// Raw Figma groceries gold (3.06:1 on mist, 3.37:1 on paper; 2.75:1 on bg — use groceriesMark on bg).
  static const Color categoryGroceries = Color(0xFFA98822);
  /// WCAG 3.0:1 substitute for category.groceries on bg (3.06:1), mist (3.40:1), and paper (3.75:1).
  static const Color categoryGroceriesMark = Color(0xFFA08020);
  /// Raw Figma health teal (2.08:1 on bg, 2.32:1 on mist, 2.55:1 on paper). Decorative only — use healthMark for meaningful marks.
  static const Color categoryHealth = Color(0xFF1DB4B3);
  /// WCAG 3.0:1 substitute for category.health on bg (3.08:1), mist (3.43:1), and paper (3.77:1).
  static const Color categoryHealthMark = Color(0xFF189292);
  /// Raw Figma eatingOut rose (3.16:1 on paper; 2.58:1 on bg, 2.87:1 on mist — use eatingOutMark on bg/mist).
  static const Color categoryEatingOut = Color(0xFFCF7786);
  /// WCAG 3.0:1 substitute for category.eatingOut on bg (3.06:1), mist (3.40:1), and paper (3.75:1).
  static const Color categoryEatingOutMark = Color(0xFFC96576);
  /// Home category mark (4.30:1 on bg, 4.78:1 on mist, 5.27:1 on paper).
  static const Color categoryHome = Color(0xFF7160AE);
  /// Raw Figma fuel blue (3.32:1 on mist, 3.65:1 on paper; 2.98:1 on bg — use fuelMark on bg).
  static const Color categoryFuel = Color(0xFF318DC5);
  /// WCAG 3.0:1 substitute for category.fuel on bg (3.06:1), mist (3.40:1), and paper (3.75:1).
  static const Color categoryFuelMark = Color(0xFF308BC3);
  /// Gifts category (6.45:1 on bg).
  static const Color categoryGifts = Color(0xFF7B3A6A);
  /// Raw Figma pets olive (1.79:1 on bg, 1.99:1 on mist, 2.20:1 on paper). Decorative only — use petsMark for meaningful marks.
  static const Color categoryPets = Color(0xFFA1B866);
  /// WCAG 3.0:1 substitute for category.pets on bg (3.05:1), mist (3.40:1), and paper (3.74:1).
  static const Color categoryPetsMark = Color(0xFF778C41);
  /// Ninth Edit category colour (change 34, prototype CAT_PAL; 3.9:1 on bg).
  static const Color categoryBrown = Color(0xFF8A6E4B);
  /// Tenth Edit category colour (change 34, prototype CAT_PAL; 3.9:1 on bg).
  static const Color categorySlate = Color(0xFF4F7A6B);
  /// Savings ramp step 1 — deepest green (6.25:1 on bg).
  static const Color savingsRamp1 = Color(0xFF2F5E1E);
  /// Savings ramp step 2 (4.25:1 on bg, 4.73:1 on mist, 5.21:1 on paper).
  static const Color savingsRamp2 = Color(0xFF3F7A2A);
  /// Savings ramp step 3 — lightest green clearing 3.0:1 across all surfaces (3.04:1 on bg).
  static const Color savingsRamp3 = Color(0xFF56933A);
  /// Savings ramp step 4 (2.32:1 on bg). Sequential tint fill — pair with text or ramp3 stroke if standalone.
  static const Color savingsRamp4 = Color(0xFF6FA84F);
  /// Savings ramp step 5 (1.89:1 on bg). Sequential tint fill.
  static const Color savingsRamp5 = Color(0xFF8EB759);
  /// Savings ramp step 6 (1.55:1 on bg). Sequential tint fill.
  static const Color savingsRamp6 = Color(0xFFA6C77A);
  /// Savings ramp step 7 (1.38:1 on bg). Sequential tint fill.
  static const Color savingsRamp7 = Color(0xFFB6D093);
  /// Savings ramp step 8 (1.32:1 on bg). Sequential tint fill and good-tint wash.
  static const Color savingsRamp8 = Color(0xFFBCD39C);
  /// Savings ramp step 9 — palest green wash (1.18:1 on bg).
  static const Color savingsRamp9 = Color(0xFFCBDDB2);
  /// Ordered 9-step sequential green ramp from deepest to palest.
  static const List<Color> savingsRamp = [
    savingsRamp1,
    savingsRamp2,
    savingsRamp3,
    savingsRamp4,
    savingsRamp5,
    savingsRamp6,
    savingsRamp7,
    savingsRamp8,
    savingsRamp9,
  ];
  /// Mood level 1, Low (handoff mood.low). Mood marks only, never text; every mood mark also carries its level word.
  static const Color moodLow = Color(0xFFC75A55);
  /// Mood level 2, Meh (handoff mood.meh). Mood marks only, never text.
  static const Color moodMeh = Color(0xFFC9846A);
  /// Mood level 3, Okay (handoff mood.okay, 1.6:1 on bg). Decorative fill only; the mark carries the word Okay.
  static const Color moodOkay = Color(0xFFC2AE84);
  /// Mood level 4, Good (handoff mood.good, same as status.good, 3.04:1 on bg).
  static const Color moodGood = Color(0xFF56933A);
  /// Mood level 5, Great (handoff mood.great).
  static const Color moodGreat = Color(0xFF647F22);
  /// Mood levels 1 to 5 (Low, Meh, Okay, Good, Great), in order.
  static const List<Color> moodLevels = [
    moodLow,
    moodMeh,
    moodOkay,
    moodGood,
    moodGreat,
  ];
}

/// Light-only device-scale tokens from design/tokens.v3.json (radius).
abstract final class V3Radius {
  /// Top corner radius of 5dp future projection bars in V3GrowthBars (486:10809).
  static const double growthBar = 1.0;
  /// A passbook's first page on Accounts (change 09, prototype .pb).
  static const double passbook = 6.0;
  /// A card face on Accounts (change 65, prototype card face).
  static const double cardFace = 16.0;
  /// The chip on a card face (change 65, CARD_CHIP rx 4.5).
  static const double cardChip = 4.5;
  /// A paper's page in the file viewer (change 55, 692:46437, prototype .dv-page).
  static const double paperPage = 6.0;
  /// A page's thumbnail in Add a paper > Pages (change 55, 692:46463, prototype .dv-thumb).
  static const double pageThumb = 4.0;
  /// A day square in the Pause a habit picker's two-week strip (change 61, 692:45967).
  static const double pauseDay = 5.0;
  /// 12dp category swatch and 10dp legend square corner radius (486:13749, 486:13843).
  static const double swatch = 3.0;
  /// Half-width stadium radius of 7dp V3Candles bars (486:11130).
  static const double candle = 3.5;
  /// Corner radius of the dark ink time bubble in V3TimeStrip (486:11085).
  static const double timeBubble = 7.0;
  /// Calendar Day plan, routine and habit cards (prototype .evt; 486:26685).
  static const double event = 10.0;
  /// Daily spend calendar day cell corner radius (486:13666).
  static const double calendarCell = 9.0;
  /// Stadium radius of the 22dp dark ink Today pill in V3GrowthBars (486:10847).
  static const double todayPill = 11.0;
  /// Leading 40dp/36dp rounded-square icon plate (486:11963, 486:8109).
  static const double iconPlate = 12.0;
  /// Widget card corner radius (486:11478).
  static const double card = 14.0;
  /// Menu item highlight plate and avatar-chip corner radius (486:8108, 486:14089).
  static const double menuItem = 16.0;
  /// Drop-down menu card under a header pill: the month menu (change 45, prototype .mo-menu / .vw-menu; 692:18379).
  static const double dropdown = 20.0;
  /// 36dp chip and small button corner radius (486:14108, 486:8139).
  static const double chip = 18.0;
  /// New spend category tile corner radius, 38dp tile (change 20, 692:18531).
  static const double categoryTile = 19.0;
  /// 38dp header month pill corner radius (486:13472).
  static const double monthPill = 19.0;
  /// Toast / undo bar squircle pill radius (486:16377).
  static const double toast = 22.0;
  /// Top corners of v3 bottom sheets, compact 48dp buttons, and floating menus (486:11901, 486:14144, 486:8105).
  static const double sheet = 24.0;
  /// Active nav pill indicator radius (52dp height / 2, 486:7999).
  static const double navIndicator = 26.0;
  /// 54dp primary/secondary button pill radius (486:14126, handoff radius.button 27).
  static const double button = 27.0;
  /// Floating nav bar pill radius (64dp height / 2, 486:7998).
  static const double navBar = 32.0;
  /// Full stadium pill radius.
  static const double pill = 999.0;
  /// Figma corner smoothing (100% squircle via CoveShape).
  static const double smoothing = 1.0;
}

/// Light-only device-scale tokens from design/tokens.v3.json (space).
abstract final class V3Space {
  static const double xxs = 2.0;
  /// Tight gap, avatar-chip left inset, and tick-bar hairline spacing.
  static const double xs = 4.0;
  /// Grid gap and cell left inset in the Daily spend month calendar (486:13666, spends.js:102).
  static const double calendarGap = 5.0;
  /// Inner padding of the 64dp floating nav bar and stacked avatar overlap.
  static const double navPadding = 6.0;
  /// Space above and below the picked day in the calendar week strip (change 75, prototype .wn padding 7).
  static const double weekStripInset = 7.0;
  static const double sm = 8.0;
  /// Top padding above the 36x4dp sheet grabber (486:11901, 486:14076).
  static const double sheetTopPadding = 10.0;
  /// Home two-column widget gap, row vertical padding, and nav-to-add-button gap.
  static const double gridGap = 12.0;
  /// Invite your partner (change 11, 60; 692:47890): the 1dp ink rule of each way sits 14 above its content.
  static const double inviteRule = 14.0;
  /// Invite your partner (change 11; 692:47890): the first way's rule sits 36 below the line.
  static const double inviteWays = 36.0;
  /// Invite your partner (change 60; 692:47890): the title under YOUR PARTNER, and the link row's padding above the link.
  static const double inviteSmallGap = 6.0;
  /// Invite your partner (change 60; 692:47890): the QR sits 20 under the way's line.
  static const double inviteQrTop = 20.0;
  /// Type the code (692:47939, prototype .jc-boxes>i): the extra gap between the 3 + 3 boxes.
  static const double codeGroupGap = 10.0;
  /// Type the code (692:47939, prototype .jc-boxes): the boxes sit 28 under the line.
  static const double codeBoxesTop = 28.0;
  /// Inner padding of Home widget cards, chip horizontal padding (486:14108), and sheet grabber bottom gap (486:14077).
  static const double cardPadding = 14.0;
  static const double md = 16.0;
  /// Vertical gap below What are you adding? in the + picker (486:11904).
  static const double pickerGap = 18.0;
  /// Horizontal padding inside the 42dp toast pill (486:16377).
  static const double toastHorizontal = 18.0;
  /// Horizontal page margin (353dp content at 393dp frame width) and floating nav bottom margin.
  static const double pageMargin = 20.0;
  static const double lg = 24.0;
  /// Top spacing above Add again in the + picker (486:11922).
  static const double pickerSectionTop = 28.0;
  static const double xl = 32.0;
  /// Bottom padding inside v3 sheets (486:11901, 486:14076).
  static const double sheetBottom = 34.0;
  /// Page header top offset in the 393dp design frame.
  static const double headerTop = 64.0;
  /// Toast offset from viewport bottom (16dp above the 64dp nav bar at 20dp margin; 486:16377).
  static const double toastBottom = 100.0;
  /// Bottom scroll clearance above the 64dp floating nav bar + 20dp margin.
  static const double navClearance = 104.0;
}

/// Light-only device-scale tokens from design/tokens.v3.json (size).
abstract final class V3Size {
  /// Below this screen width the Calendar who pill shows only its avatars, so the weekday title stays on one line.
  static const double whoPillLabelMinWidth = 360.0;
  /// Card face width on Accounts (change 65).
  static const double cardFaceWidth = 272.0;
  /// Card face height on Accounts (change 65).
  static const double cardFaceHeight = 170.0;
  /// Card chip width (change 65).
  static const double cardChipWidth = 32.0;
  /// Card chip height (change 65).
  static const double cardChipHeight = 24.0;
  /// A passbook's stitched binding, from the left edge (change 09, .pb::before left 13).
  static const double passbookBinding = 13.0;
  /// A passbook's content start, from the left edge (change 09, .pb padding-left 28).
  static const double passbookInset = 28.0;
  /// Month drop-down menu width under the month pill (change 45, 692:18379).
  static const double monthMenuWidth = 272.0;
  /// Month drop-down menu row minimum height (change 45, 692:18382).
  static const double monthMenuRowHeight = 56.0;
  /// Rows the month drop-down shows before its list scrolls (V3.13d PROPOSED 1).
  static const double monthMenuMaxRows = 6.0;
  /// The view switch pill: photo(s) and an arrow (change 16, 692:13562; prototype .vw-pill).
  static const double viewPillHeight = 40.0;
  /// A row of the view switch menu (change 25, 692:13784; prototype .vw-row).
  static const double viewMenuRowHeight = 48.0;
  /// The check on the picked row of the view switch menu (change 25; prototype i2('check', 18)).
  static const double viewMenuCheck = 18.0;
  /// The down arrow on the view switch pill (change 16; prototype i2('down', 14)).
  static const double viewPillArrow = 14.0;
  /// A person's photo on a Habits Together row (change 36, 692:41137; prototype .hb-chk).
  static const double avatarHabitCheck = 22.0;
  /// The two-part strip under Who pays, Both (change 15, 692:19633; prototype .wp-bar).
  static const double whoPaysStrip = 6.0;
  /// The green check on a Habits Together photo (change 36; prototype .hb-chk i).
  static const double habitCheckBadge = 14.0;
  /// Calendar Who menu card width (486:28780).
  static const double whoMenuWidth = 220.0;
  /// Leading swatch in the Calendar Schedule chips (486:26559).
  static const double chipSwatchWidth = 14.0;
  /// Fill the gaps row height (486:26905).
  static const double gapRowHeight = 57.0;
  /// Fill the gaps duration column (486:26906).
  static const double gapDurationWidth = 48.0;
  /// Invite your partner (change 60; 692:47890): the mid line under the link, like a field.
  static const double inviteLinkRule = 0.6;
  /// 1dp hairline rules and vertical tick-bar strokes.
  static const double hairline = 1.0;
  /// Code-drawn icon stroke width and selected chip border (486:14110).
  static const double iconStroke = 1.5;
  /// Overlap ring separating stacked avatars (486:11467).
  static const double avatarRing = 2.0;
  /// Width of the burnt vertical caret next to typed hero amounts (486:15485, 486:15872).
  static const double caretWidth = 2.0;
  /// Track stroke width of V3ArcGauge (486:11155).
  static const double arcTrackStroke = 2.0;
  /// Burnt event pin stroke width in V3TimeStrip (486:11084).
  static const double timePinStroke = 2.5;
  /// Countdown ring stroke width of V3DayRing (486:11294).
  static const double ringStroke = 3.0;
  /// Bottom sheet grabber bar height (486:11903).
  static const double sheetGrabberHeight = 4.0;
  /// Vertical line width in V3SplitBars (change 12, stepBars()).
  static const double splitBarsLine = 2.0;
  /// Gap between V3SplitBars lines, 5dp start to start (change 12).
  static const double splitBarsLineGap = 3.0;
  /// Filled arc stroke width of V3ArcGauge (486:11155).
  static const double arcFillStroke = 5.0;
  /// Projection bar width in V3GrowthBars (486:10809).
  static const double growthBarWidth = 5.0;
  /// Candle bar width in V3Candles (486:11130).
  static const double candleWidth = 7.0;
  /// Legend outline square size beneath the Daily spend calendar (486:13749).
  static const double legendDot = 10.0;
  /// CTA link arrow, month-pill chevron, and small-add cross size (486:8137, 486:13474, 486:8140).
  static const double linkArrow = 14.0;
  /// Row and menu trailing chevron size (486:8120, 486:11969).
  static const double chevron = 16.0;
  /// Edit category colour circle (change 34, 692:13363; prototype .ec-col).
  static const double categorySwatch = 44.0;
  /// Bin before every Delete this … link (change 46, 692:20196).
  static const double deleteLinkIcon = 18.0;
  /// Gap between the bin and the words of a Delete link (change 46, 692:20196).
  static const double deleteLinkGap = 6.0;
  /// Back chevron and repeat-row glyph size in v3 Add sheets (486:11926, 486:15472, 486:15862).
  static const double addHeaderChevron = 18.0;
  /// Default circle diameter in V3WeekDots (486:11302).
  static const double weekDot = 16.0;
  /// Inline widget/who-paid avatar diameter (486:11065, 486:8452).
  static const double avatarTiny = 20.0;
  /// Pencil and close glyphs in the item sheet's 40dp round top-row buttons (change 44, 692:16706).
  static const double itemSheetIcon = 20.0;
  /// Nav destination and page-header settings/search glyph size (486:8001, 486:11470).
  static const double navIcon = 22.0;
  /// Height of the dark ink Today pill in V3GrowthBars (486:10847).
  static const double todayPillHeight = 22.0;
  /// Chip avatar diameter (486:14091).
  static const double avatarSmall = 24.0;
  /// Plus glyph size inside the 64dp burnt Add circle (486:8014).
  static const double fabIcon = 24.0;
  /// Primary Avatar component, Row avatar, and Home header avatar diameter (486:7976, 486:7982, 486:11466).
  static const double avatar = 28.0;
  /// 32dp avatar stack diameter.
  static const double avatarMedium = 32.0;
  /// Face tiles of the Who and Who puts in pickers (change 61, 692:45833).
  static const double avatarPicker = 44.0;
  /// Goal picker progress strip height (change 61, 67; 692:45934).
  static const double pickerStrip = 3.0;
  /// Pays from menu under its row (change 67, 692:46103).
  static const double paysFromMenuWidth = 280.0;
  /// Repeats day circle in the plan and routine sheets (486:28737).
  static const double dayCircle = 26.0;
  /// Height of the Show on calendar switch (486:28763).
  static const double switchHeight = 26.0;
  /// Height of the 6 AM to 11 PM tick strip in V3FreeStrip (486:26294).
  static const double freeStripHeight = 34.0;
  /// Visual height of v3 chips (486:14108).
  static const double chipHeight = 36.0;
  /// Menu item 36dp rounded-square icon plate and small 36dp header + circle (486:8109, 486:8139).
  static const double menuIconPlate = 36.0;
  /// Inline card action button visual height (486:11710).
  static const double buttonSmallHeight = 36.0;
  /// Bottom sheet grabber bar width (486:11903).
  static const double sheetGrabberWidth = 36.0;
  /// Visual height of the header month pill and Edit Home pill (486:13472, 486:11529).
  static const double monthPillHeight = 38.0;
  /// Height of the Loan-free V3Candles staircase (486:11130).
  static const double candleChartHeight = 39.0;
  /// Leading 40dp rounded-square door-row icon plate and header icon button (486:11963, 486:13476).
  static const double iconPlate = 40.0;
  /// Digit font-size floor at which CoveAmount renders U+20B9 at 50% of the digit size.
  static const double rupeeSplitThreshold = 40.0;
  /// Relative U+20B9 scale when digit font-size >= rupeeSplitThreshold.
  static const double rupeeHeroScale = 0.5;
  /// Visual height of the dark ink toast pill (486:16377).
  static const double toastHeight = 42.0;
  /// Vertical step per tier in V3SplitBars (486:12096).
  static const double splitBarsStep = 42.0;
  /// Width of the Show on calendar switch (486:28763).
  static const double switchWidth = 44.0;
  /// Height of the Section header component below its 1dp ink rule (486:7987).
  static const double sectionHeight = 44.0;
  /// Height of the burnt vertical caret next to typed hero amounts (486:15485, 486:15872).
  static const double caretHeight = 44.0;
  /// Centred flame glyph size inside V3DayRing (486:11295).
  static const double flameGlyph = 46.0;
  /// Minimum accessible interactive target height/width (>= 44dp handoff floor).
  static const double minTapTarget = 48.0;
  /// A page's thumbnail in Add a paper > Pages, 36 by 46 (change 55, 692:46463, prototype .dv-thumb).
  static const double pageThumbWidth = 36.0;
  /// A page's thumbnail in Add a paper > Pages, 36 by 46 (change 55, 692:46463, prototype .dv-thumb).
  static const double pageThumbHeight = 46.0;
  /// Primary isometric icon standard size (486:8641, 486:25577).
  static const double primaryIcon = 48.0;
  /// Side-by-side sheet action button height (486:14144, 486:14146).
  static const double buttonCompactHeight = 48.0;
  /// New spend category grid tile height (change 20, 692:18531).
  static const double categoryTileHeight = 38.0;
  /// More: every category tile height (change 20, 692:19155).
  static const double categoryAllTileHeight = 48.0;
  /// Narrowest New spend category grid that keeps three squares across; narrower drops to two so no name is cut (change 20).
  static const double categoryGridThreeAcross = 330.0;
  /// Visual height of a V3Keypad key row (>= 44dp target floor; 486:15502, 486:15876).
  static const double keypadKeyHeight = 50.0;
  /// Active black pill height inside the floating nav bar (486:7999).
  static const double navIndicatorHeight = 52.0;
  /// Primary and secondary full-width CTA button height (486:14126, handoff size.button 54).
  static const double buttonHeight = 54.0;
  /// Primary isometric icon size inside + picker type tiles (486:11907).
  static const double pickerTileIcon = 54.0;
  /// Add sheet header illustration box; the 140 viewBox art draws about 43 inside it, as the 48 isometric icon does in 486:25715 and 486:25831.
  static const double addHeaderArt = 54.0;
  /// Minimum top page reveal above full-height sheets (486:16387).
  static const double sheetTopClearance = 54.0;
  /// Minimum height of a single-line v3 list row.
  static const double rowMinHeight = 56.0;
  /// Minimum visual height of a day cell in the Daily spend month calendar (486:13666).
  static const double calendarCellHeight = 57.0;
  /// Total height of V3TimeStrip with bubble, ticks, and hour labels (486:11068).
  static const double timeStripHeight = 62.0;
  /// Standard two-line Row component height (486:7981).
  static const double rowHeight = 64.0;
  /// Floating white nav bar height (486:7998).
  static const double navBarHeight = 64.0;
  /// Detached burnt Add circle diameter (486:8013).
  static const double addButton = 64.0;
  /// Shallow circular chord arc height in V3ArcGauge (486:11155).
  static const double arcGaugeHeight = 68.0;
  /// Inner circular tap area of V3DayRing (486:11295).
  static const double flameTapTarget = 70.0;
  /// More profile hero avatar size (486:11955).
  static const double avatarHero = 72.0;
  /// Mist tick-bar container height in Widget/Spent (486:11052).
  static const double spentTrackHeight = 77.0;
  /// Outer diameter of V3DayRing (486:11294).
  static const double dayRing = 85.0;
  /// About you photo circle (692:47831).
  static const double aboutYouPhoto = 88.0;
  /// Invite your partner (change 11; 692:47890): column 1 of the 4-column grid, where 01 and 02 hang.
  static const double inviteNumberColumn = 79.0;
  /// Invite your partner (change 13; 692:47890): the standard square-module QR, ink, no logo.
  static const double inviteQr = 168.0;
  /// Invite your partner (change 60; 692:47890): icon2/copy on the link row.
  static const double inviteCopyIcon = 18.0;
  /// Invite your partner (change 42; 692:47890, prototype .inv-cd): the burnt ring that empties over the 10 seconds of a code.
  static const double codeRing = 22.0;
  /// The code ring's track and arc (prototype stroke-width 2).
  static const double codeRingStroke = 2.0;
  /// Type the code (692:47953, prototype .jc-box): one digit box.
  static const double codeBoxWidth = 44.0;
  /// Type the code (692:47953): one digit box.
  static const double codeBoxHeight = 56.0;
  /// Height of the four white + picker type tiles (486:11906).
  static const double pickerTileHeight = 120.0;
  /// Small illustration slot size (handoff components.md S 64).
  static const double illustrationSmall = 64.0;
  /// Medium day-one illustration slot size (handoff components.md M 140).
  static const double illustrationMedium = 140.0;
  /// Canvas height of V3LoansPayoffCurve on the Left to pay card (486:10681).
  static const double loansCurveHeight = 150.0;
  /// Canvas height of V3GrowthBars on the Worth now card (486:10807).
  static const double growthChartHeight = 170.0;
  /// Large welcome/celebration illustration slot size (handoff components.md L 200).
  static const double illustrationLarge = 200.0;
  /// Reference content width at 393dp viewport (393 - 2 * 20).
  static const double contentDesignWidth = 353.0;
  /// Figma reference frame width.
  static const double frameDesignWidth = 393.0;
  /// Wide-screen content cap via CoveMaxWidth.
  static const double maxContent = 420.0;
}

/// Box shadows authored in design/tokens.v3.json.
abstract final class V3Shadow {
  /// The swiped category row's round pencil and bin (change 47): 0 1 2 rgba(17, 17, 17, 0.06).
  static const List<BoxShadow> roundButton = [
    BoxShadow(offset: Offset(0.0, 1.0), blurRadius: 2.0, spreadRadius: 0.0, color: Color(0x0F111111)),
  ];
  /// Floating nav bar shadow: 0 6 18 rgba(0, 0, 0, 0.06).
  static const List<BoxShadow> bar = [
    BoxShadow(offset: Offset(0.0, 6.0), blurRadius: 18.0, spreadRadius: 0.0, color: Color(0x0F000000)),
  ];
  /// Detached Add button shadow: 0 6 18 rgba(0, 0, 0, 0.08).
  static const List<BoxShadow> addButton = [
    BoxShadow(offset: Offset(0.0, 6.0), blurRadius: 18.0, spreadRadius: 0.0, color: Color(0x14000000)),
  ];
  /// Bottom sheet upward shadow: 0 -10 30 rgba(0, 0, 0, 0.12).
  static const List<BoxShadow> sheet = [
    BoxShadow(offset: Offset(0.0, -10.0), blurRadius: 30.0, spreadRadius: 0.0, color: Color(0x1F000000)),
  ];
  /// Floating menu card drop shadow: 0 10 15 rgba(0, 0, 0, 0.12) (486:8105).
  static const List<BoxShadow> menu = [
    BoxShadow(offset: Offset(0.0, 10.0), blurRadius: 15.0, spreadRadius: 0.0, color: Color(0x1F000000)),
  ];
  /// Drop-down menu under a header pill, two soft shadows (change 45, prototype .mo-menu / .vw-menu): 0 2 6 rgba(17, 17, 17, 0.06), 0 12 32 rgba(17, 17, 17, 0.12).
  static const List<BoxShadow> dropdown = [
    BoxShadow(offset: Offset(0.0, 2.0), blurRadius: 6.0, spreadRadius: 0.0, color: Color(0x0F111111)),
    BoxShadow(offset: Offset(0.0, 12.0), blurRadius: 32.0, spreadRadius: 0.0, color: Color(0x1F111111)),
  ];
  /// Welcome wheel tile shadow (change 02, prototype .wel-tile): 0 10 30 rgba(17, 17, 17, 0.06).
  static const List<BoxShadow> welcomeTile = [
    BoxShadow(offset: Offset(0.0, 10.0), blurRadius: 30.0, spreadRadius: 0.0, color: Color(0x0F111111)),
  ];
  /// Centred pop-up card, two soft shadows (change 59, prototype .sw-wrap.pop .sheet): 0 2 6 rgba(17, 17, 17, 0.06), 0 20 48 rgba(17, 17, 17, 0.18).
  static const List<BoxShadow> popup = [
    BoxShadow(offset: Offset(0.0, 2.0), blurRadius: 6.0, spreadRadius: 0.0, color: Color(0x0F111111)),
    BoxShadow(offset: Offset(0.0, 20.0), blurRadius: 48.0, spreadRadius: 0.0, color: Color(0x2E111111)),
  ];
}

/// Motion durations and easing curves authored in design/tokens.v3.json.
abstract final class V3Motion {
  /// Short eased fill and micro-interaction duration (150ms).
  static const Duration quick = Duration(milliseconds: 150);
  /// Active black pill indicator glide between V3Nav places (200ms ease).
  static const Duration navIndicator = Duration(milliseconds: 200);
  /// The view switch menu drops in (change 25, prototype vwIn .18s).
  static const Duration menu = Duration(milliseconds: 180);
  /// Chart and progress bar eased fill duration (150-250ms window).
  static const Duration chart = Duration(milliseconds: 220);
  /// Pop-up scale-in from 96% and fade-in duration (260ms, change 59, prototype .sw-wrap.pop).
  static const Duration popup = Duration(milliseconds: 260);
  /// Bottom sheet entrance and exit duration (340ms, handoff motion.sheet).
  static const Duration sheet = Duration(milliseconds: 340);
  /// Floating nav active pill indicator glide duration (450ms, handoff motion.tabPill).
  static const Duration nav = Duration(milliseconds: 450);
  /// Default auto-dismiss duration for v3 toasts (3.2s).
  static const Duration toast = Duration(milliseconds: 3200);
  /// Sheet and surface deceleration curve (cubic-bezier(.2, .8, .2, 1)).
  static const Curve easing = Cubic(0.2, 0.8, 0.2, 1.0);
  /// Nav pill glide and tab slide curve (cubic-bezier(.22, 1, .36, 1)).
  static const Curve flowOut = Cubic(0.22, 1.0, 0.36, 1.0);
  /// Collapses [duration] to [Duration.zero] when Reduce Motion is enabled.
  static Duration resolve(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}

/// Colourless typography tokens generated from design/tokens.v3.json.
/// Re-exposed via V3Text in lib/v3/theme/v3_type.dart; callers supply colour.
abstract final class V3TypeTokens {
  static const String familyUi = 'Urbanist';
  static const String familyMono = 'SpaceMonoCove';
  /// Page header title (Urbanist Bold 32, tracking -0.48dp; 486:13471).
  static const TextStyle pageTitle = TextStyle(
    fontFamily: 'Urbanist',
    fontFamilyFallback: ['SpaceMonoCove'],
    fontSize: 32.0,
    fontWeight: FontWeight.w700,
    height: 1.125,
    letterSpacing: -0.48,
  );
  /// Sheet heading (snapped from Figma 28 Bold in 486:11904/486:14084 to handoff sheetTitle 26 Bold).
  static const TextStyle sheetTitle = TextStyle(
    fontFamily: 'Urbanist',
    fontFamilyFallback: ['SpaceMonoCove'],
    fontSize: 26.0,
    fontWeight: FontWeight.w700,
    height: 1.230769,
    letterSpacing: -0.26,
  );
  /// Home two-line headline (Urbanist SemiBold 26, height 1.18; 486:11473).
  static const TextStyle headline = TextStyle(
    fontFamily: 'Urbanist',
    fontFamilyFallback: ['SpaceMonoCove'],
    fontSize: 26.0,
    fontWeight: FontWeight.w600,
    height: 1.18,
    letterSpacing: 0.0,
  );
  /// Primary row and button title (Urbanist SemiBold 17/20; 486:7984, 486:14127).
  static const TextStyle rowTitle = TextStyle(
    fontFamily: 'Urbanist',
    fontFamilyFallback: ['SpaceMonoCove'],
    fontSize: 17.0,
    fontWeight: FontWeight.w600,
    height: 1.176471,
    letterSpacing: 0.0,
  );
  /// Card / section title (snapped from Figma 16 to handoff word step 17, Urbanist SemiBold).
  static const TextStyle cardTitle = TextStyle(
    fontFamily: 'Urbanist',
    fontFamilyFallback: ['SpaceMonoCove'],
    fontSize: 17.0,
    fontWeight: FontWeight.w600,
    height: 1.294118,
    letterSpacing: 0.0,
  );
  /// Plan / display card title (snapped from Figma 20 to handoff display step 22, Urbanist Bold, -1% tracking; 486:11067).
  static const TextStyle planTitle = TextStyle(
    fontFamily: 'Urbanist',
    fontFamilyFallback: ['SpaceMonoCove'],
    fontSize: 22.0,
    fontWeight: FontWeight.w700,
    height: 1.272727,
    letterSpacing: -0.22,
  );
  /// Pill, selected chip, and active nav label (Urbanist SemiBold 15/18; 486:8003, 486:11531).
  static const TextStyle pill = TextStyle(
    fontFamily: 'Urbanist',
    fontFamilyFallback: ['SpaceMonoCove'],
    fontSize: 15.0,
    fontWeight: FontWeight.w600,
    height: 1.2,
    letterSpacing: 0.0,
  );
  /// Row meta sub-line, unselected chip, and toast message (snapped from Figma 14-15 Medium to handoff secondary 15 Medium; 486:7985, 486:16378).
  static const TextStyle secondary = TextStyle(
    fontFamily: 'Urbanist',
    fontFamilyFallback: ['SpaceMonoCove'],
    fontSize: 15.0,
    fontWeight: FontWeight.w500,
    height: 1.333333,
    letterSpacing: 0.0,
  );
  /// Compact meta and menu sub-line (snapped from Figma 12-13 Medium to handoff word step 13; 486:8119, 486:11929).
  static const TextStyle small = TextStyle(
    fontFamily: 'Urbanist',
    fontFamilyFallback: ['SpaceMonoCove'],
    fontSize: 13.0,
    fontWeight: FontWeight.w500,
    height: 1.230769,
    letterSpacing: 0.0,
  );
  /// Widget and sheet field uppercase label (snapped from Figma 11-12 Bold to 12, +8% tracking; 486:8107, 486:14086).
  static const TextStyle widgetCaps = TextStyle(
    fontFamily: 'Urbanist',
    fontFamilyFallback: ['SpaceMonoCove'],
    fontSize: 12.0,
    fontWeight: FontWeight.w700,
    height: 1.333333,
    letterSpacing: 0.96,
  );
  /// Quiet uppercase label (snapped from Figma 10 Bold to handoff capsLabel 12 SemiBold, +7% tracking; 486:13484).
  static const TextStyle tinyCaps = TextStyle(
    fontFamily: 'Urbanist',
    fontFamilyFallback: ['SpaceMonoCove'],
    fontSize: 12.0,
    fontWeight: FontWeight.w600,
    height: 1.333333,
    letterSpacing: 0.84,
  );
  /// Hero figure (SpaceMonoCove Medium 42, tracking -2.52dp; U+20B9 rendered at 50%; 486:10582).
  static const TextStyle monoHero = TextStyle(
    fontFamily: 'SpaceMonoCove',
    fontSize: 42.0,
    fontWeight: FontWeight.w500,
    height: 1.190476,
    letterSpacing: -2.52,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  /// Home widget figure (snapped from Figma 34 to handoff display step 32, SpaceMonoCove Regular, -5% tracking; 486:11060).
  static const TextStyle monoWidget = TextStyle(
    fontFamily: 'SpaceMonoCove',
    fontSize: 32.0,
    fontWeight: FontWeight.w400,
    height: 1.3125,
    letterSpacing: -1.6,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  /// Card and sheet figure (SpaceMonoCove Regular 26, tracking -1.30dp; 486:14084).
  static const TextStyle monoCard = TextStyle(
    fontFamily: 'SpaceMonoCove',
    fontSize: 26.0,
    fontWeight: FontWeight.w400,
    height: 1.230769,
    letterSpacing: -1.3,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  /// Bring in Where you stand Now hero (change 23, prototype .piv-h: SpaceMonoCove 40/40, -5% tracking; U+20B9 rendered at 50%; 692:32263).
  static const TextStyle monoStand = TextStyle(
    fontFamily: 'SpaceMonoCove',
    fontSize: 40.0,
    fontWeight: FontWeight.w400,
    height: 1.0,
    letterSpacing: -2.0,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  /// Bring in Where you stand You put in figure (change 23, prototype .piv-n: SpaceMonoCove 20, -3% tracking; 692:32263).
  static const TextStyle monoPutIn = TextStyle(
    fontFamily: 'SpaceMonoCove',
    fontSize: 20.0,
    fontWeight: FontWeight.w400,
    height: 1.2,
    letterSpacing: -0.6,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  /// Big mono readout (SpaceMonoCove Medium 44, tracking -1.76dp; U+20B9 rendered at 50%; 486:11301).
  static const TextStyle monoBig = TextStyle(
    fontFamily: 'SpaceMonoCove',
    fontSize: 44.0,
    fontWeight: FontWeight.w500,
    height: 1.181818,
    letterSpacing: -1.76,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  /// Add-sheet hero keypad amount figure (SpaceMonoCove Regular 64, tracking -3.20dp; U+20B9 rendered at 50%; 486:15482, 486:15873).
  static const TextStyle monoAmountInput = TextStyle(
    fontFamily: 'SpaceMonoCove',
    fontSize: 64.0,
    fontWeight: FontWeight.w400,
    height: 1.1875,
    letterSpacing: -3.2,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  /// Time page next-up clock (SpaceMonoCove Regular 60/60, tracking -6%; 486:26286, prototype .w2-clock).
  static const TextStyle monoClock = TextStyle(
    fontFamily: 'SpaceMonoCove',
    fontSize: 60.0,
    fontWeight: FontWeight.w400,
    height: 1.0,
    letterSpacing: -3.6,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  /// Calendar Day free-together figure (SpaceMonoCove Regular 72, tracking -6%; 486:26485, prototype 72px).
  static const TextStyle monoFree = TextStyle(
    fontFamily: 'SpaceMonoCove',
    fontSize: 72.0,
    fontWeight: FontWeight.w400,
    height: 0.944444,
    letterSpacing: -4.32,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  /// Habits streak figure (SpaceMonoCove Medium 85/88, tracking -7%; 486:32157, 486:32418, 486:32590, prototype 85px).
  static const TextStyle monoStreak = TextStyle(
    fontFamily: 'SpaceMonoCove',
    fontSize: 85.0,
    fontWeight: FontWeight.w500,
    height: 1.035294,
    letterSpacing: -5.95,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  /// Calendar week strip date (SpaceMonoCove Regular 22/24; 486:26417, prototype .wn).
  static const TextStyle monoDate = TextStyle(
    fontFamily: 'SpaceMonoCove',
    fontSize: 22.0,
    fontWeight: FontWeight.w400,
    height: 1.090909,
    letterSpacing: -0.44,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  /// Standard Row trailing amount (SpaceMonoCove Regular 17/20, -2% tracking; 486:7986, 486:13524, handoff rowAmount).
  static const TextStyle monoAmount = TextStyle(
    fontFamily: 'SpaceMonoCove',
    fontSize: 17.0,
    fontWeight: FontWeight.w400,
    height: 1.176471,
    letterSpacing: -0.34,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  /// Compact Spends ranked/stat amounts (SpaceMonoCove SemiBold 15/20, -2% tracking; 486:8511).
  static const TextStyle monoRow = TextStyle(
    fontFamily: 'SpaceMonoCove',
    fontSize: 15.0,
    fontWeight: FontWeight.w600,
    height: 1.333333,
    letterSpacing: -0.3,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  /// Bold mono uppercase caption (snapped from Figma 10.5 to 12 floor, SpaceMonoCove Bold, +7% tracking).
  static const TextStyle monoCaps = TextStyle(
    fontFamily: 'SpaceMonoCove',
    fontSize: 12.0,
    fontWeight: FontWeight.w700,
    height: 1.333333,
    letterSpacing: 0.84,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  /// Calendar plan and birthday titles (change 31, prototype .evt 14: Urbanist SemiBold 14; off the handoff steps by the frame).
  static const TextStyle calEvent = TextStyle(
    fontFamily: 'Urbanist',
    fontFamilyFallback: ['SpaceMonoCove'],
    fontSize: 14.0,
    fontWeight: FontWeight.w600,
    height: 1.285714,
    letterSpacing: 0.0,
  );
  /// Calendar habit titles (change 31: Urbanist Medium 14; off the handoff steps by the frame).
  static const TextStyle calHabit = TextStyle(
    fontFamily: 'Urbanist',
    fontFamilyFallback: ['SpaceMonoCove'],
    fontSize: 14.0,
    fontWeight: FontWeight.w500,
    height: 1.285714,
    letterSpacing: 0.0,
  );
  /// Calendar month dates (change 38, prototype .cal-n: SpaceMonoCove Regular 16).
  static const TextStyle monoMonthDate = TextStyle(
    fontFamily: 'SpaceMonoCove',
    fontSize: 16.0,
    fontWeight: FontWeight.w400,
    height: 1.25,
    letterSpacing: -0.32,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  /// Calendar week strip dates (change 75, prototype .wn: SpaceMonoCove Regular 17/22).
  static const TextStyle monoWeekDate = TextStyle(
    fontFamily: 'SpaceMonoCove',
    fontSize: 17.0,
    fontWeight: FontWeight.w400,
    height: 1.294118,
    letterSpacing: -0.34,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  /// Day of the month picker dates (change 59, prototype .pk-cd: SpaceMonoCove 16, no boxes; off the handoff steps by the frame).
  static const TextStyle monoDay = TextStyle(
    fontFamily: 'SpaceMonoCove',
    fontSize: 16.0,
    fontWeight: FontWeight.w400,
    height: 1.25,
    letterSpacing: 0.0,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  /// Section readout, share %, and compact pills (snapped from Figma 12-13 to 13, SpaceMonoCove Medium; 486:7989, 486:13489).
  static const TextStyle monoSmall = TextStyle(
    fontFamily: 'SpaceMonoCove',
    fontSize: 13.0,
    fontWeight: FontWeight.w500,
    height: 1.230769,
    letterSpacing: -0.26,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  /// Welcome "Welcome to" (change 02 and V3.12g: Urbanist SemiBold 20; off the handoff steps by the prompt's words).
  static const TextStyle welcomeHello = TextStyle(
    fontFamily: 'Urbanist',
    fontFamilyFallback: ['SpaceMonoCove'],
    fontSize: 20.0,
    fontWeight: FontWeight.w600,
    height: 1.3,
    letterSpacing: 0.0,
  );
  /// Welcome wheel feature title (change 02, prototype .wel-bt: Urbanist Bold 24/30, -1% tracking; off the handoff steps by the prompt's words).
  static const TextStyle welcomeFeature = TextStyle(
    fontFamily: 'Urbanist',
    fontFamilyFallback: ['SpaceMonoCove'],
    fontSize: 24.0,
    fontWeight: FontWeight.w700,
    height: 1.25,
    letterSpacing: -0.24,
  );
  /// Welcome promise and feature line (change 02, prototype .wel-tag and .wel-bl: Urbanist Medium 17/24).
  static const TextStyle welcomeLine = TextStyle(
    fontFamily: 'Urbanist',
    fontFamilyFallback: ['SpaceMonoCove'],
    fontSize: 17.0,
    fontWeight: FontWeight.w500,
    height: 1.411765,
    letterSpacing: 0.0,
  );
  /// Invite your partner title (change 60, 692:47890: Bold 34/41; off the type steps as in the prototype's .inv).
  static const TextStyle inviteTitle = TextStyle(
    fontFamily: 'Urbanist',
    fontFamilyFallback: ['SpaceMonoCove'],
    fontSize: 34.0,
    fontWeight: FontWeight.w700,
    height: 1.205882,
    letterSpacing: -0.51,
  );
  /// Invite your partner line under the title (change 60: Medium 16/19, one line; off the type steps).
  static const TextStyle inviteLine = TextStyle(
    fontFamily: 'Urbanist',
    fontFamilyFallback: ['SpaceMonoCove'],
    fontSize: 16.0,
    fontWeight: FontWeight.w500,
    height: 1.1875,
    letterSpacing: -0.24,
  );
  /// Invite your partner way title (change 60: SemiBold 20 on a 24 line; off the type steps).
  static const TextStyle inviteWayTitle = TextStyle(
    fontFamily: 'Urbanist',
    fontFamilyFallback: ['SpaceMonoCove'],
    fontSize: 20.0,
    fontWeight: FontWeight.w600,
    height: 1.2,
    letterSpacing: 0.0,
  );
  /// Invite your partner line under each way (change 11, 60: Medium 14/19; off the type steps).
  static const TextStyle inviteWayLine = TextStyle(
    fontFamily: 'Urbanist',
    fontFamilyFallback: ['SpaceMonoCove'],
    fontSize: 14.0,
    fontWeight: FontWeight.w500,
    height: 1.357143,
    letterSpacing: 0.0,
  );
  /// A number inside an Invite way line (rule 4: digits in Space Mono Cove at the line's size).
  static const TextStyle inviteWayLineMono = TextStyle(
    fontFamily: 'SpaceMonoCove',
    fontSize: 14.0,
    fontWeight: FontWeight.w400,
    height: 1.357143,
    letterSpacing: -0.28,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  /// Invite your partner 01 and 02 (change 11: Space Mono 15, ink).
  static const TextStyle inviteWayNumber = TextStyle(
    fontFamily: 'SpaceMonoCove',
    fontSize: 15.0,
    fontWeight: FontWeight.w400,
    height: 1.333333,
    letterSpacing: -0.3,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  /// Invite your partner six-digit code (prototype .inv-digits: mono 30/36, +6% tracking).
  static const TextStyle inviteCode = TextStyle(
    fontFamily: 'SpaceMonoCove',
    fontSize: 30.0,
    fontWeight: FontWeight.w400,
    height: 1.2,
    letterSpacing: 1.8,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  /// The seconds beside the code ring (prototype .inv-s: mono 13, graphite), and New code in 7 with Reduce Motion.
  static const TextStyle codeCountdown = TextStyle(
    fontFamily: 'SpaceMonoCove',
    fontSize: 13.0,
    fontWeight: FontWeight.w400,
    height: 1.230769,
    letterSpacing: 0.0,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  /// Invite your partner link (change 60: mono 16).
  static const TextStyle inviteLink = TextStyle(
    fontFamily: 'SpaceMonoCove',
    fontSize: 16.0,
    fontWeight: FontWeight.w400,
    height: 1.25,
    letterSpacing: -0.32,
    fontFeatures: [FontFeature.tabularFigures()],
  );
}
