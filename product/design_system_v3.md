# Cove v3 Design System ("Ancy's Cove")

*Design source:* Figma file `mElI3UntWaY9jLoFjymoA8`, page **"Ancy's Cove"** (`437:33077`).
*Token source of truth:* [`design/tokens.v3.json`](../design/tokens.v3.json) → generated [`lib/v3/theme/v3_tokens.dart`](../lib/v3/theme/v3_tokens.dart) via [`tool/gen_tokens.dart`](../tool/gen_tokens.dart).

---

## 1. Architecture & Non-Negotiable Rules

1. **Light Only**: Cove v3 has no dark mode. Every v3 token in `design/tokens.v3.json` holds a single light value and compiles to `abstract final` `const` classes (`V3Colors`, `V3Radius`, `V3Space`, `V3Size`, `V3Shadow`, `V3Motion`).
2. **Zero Literals in `lib/v3/**`**: Enforced from day one by [`tool/style_gate.dart`](../tool/style_gate.dart). No raw `Color(0x...)`, `fontSize:`, or `BorderRadius.circular(...)` is allowed anywhere under `lib/v3/**` (except the generated `lib/v3/theme/v3_tokens.dart`), and `lib/v3/**` paths are forbidden in `tool/style_allowlist.txt`. All rounded corners use `CoveShape` (`100%` squircle smoothing).
3. **Typography Families**: `Urbanist` (`400`/`500`/`600`/`700`) for UI prose and labels; `SpaceMonoCove` (`400`/`500`/`600`/`700`, Saba's custom OFL family with native `₹` across all weights) for every figure and mono caps label.
4. **Raw Figma Values Preserved**: Where a raw Figma colour misses its WCAG 2.2 AA floor, the raw token is kept untouched in `design/tokens.v3.json` for decorative use only, and a nearest hue-preserving passing token is added alongside it and enforced by [`tool/check_contrast.py`](../tool/check_contrast.py).

---

## 2. WCAG 2.2 AA Contrast Substitution Table (for Figma Sync)

Surfaces checked in [`tool/check_contrast.py`](../tool/check_contrast.py):
- **`bg`**: `#e8e8e8` (page canvas — darkest surface, so anything clearing on `bg` also clears with higher contrast on `mist` and `paper`)
- **`mist`**: `#f4f4f2` (soft card / wash surface)
- **`paper`**: `#ffffff` (white card and floating nav surface)

Floors:
- **Small / normal text (`WCAG 1.4.3`)**: `>= 4.5:1`
- **Large text (`WCAG 1.4.3`, `24dp+` regular or `18.66dp+` bold, e.g. `26dp` SemiBold headline line 2)**: `>= 3.0:1`
- **Meaningful non-text marks & interactive boundaries (`WCAG 1.4.11`)**: `>= 3.0:1`

| Raw Token & Figma Value | Intended Role | Failing Pair(s) & Ratio | Passing Token Used | Substitute Value & Ratios (`bg` / `mist` / `paper`) |
|---|---|---|---|---|
| `color.ghost` (`#bebebb`) | Home headline line 2 (`26dp` SemiBold, needs `>= 3.0:1`); decorative faint ticks stay `V3Colors.ghost` | `on bg`: **`1.52:1`**<br>`on mist`: **`1.69:1`**<br>`on paper`: **`1.86:1`** | `V3Colors.ghostLarge` (`color.ghostLarge`) | **`#767672`** (`3.72:1` / `4.14:1` / `4.56:1`) |
| `color.mid` (`#9a9a96`) | Small muted grey copy (needs `>= 4.5:1`); raw `V3Colors.mid` kept for decoration only | `on bg`: **`2.30:1`**<br>`on mist`: **`2.56:1`**<br>`on paper`: **`2.82:1`** | `V3Colors.midText` (`color.midText`) | **`#686865`** (`4.56:1` / `5.08:1` / `5.59:1`) |
| `color.mid` (`#9a9a96`) / `color.line` (`#d0d0cd`) | Meaningful non-text outlines & control borders (checkboxes, empty week dots, outlined buttons — needs `>= 3.0:1`); decorative rules stay `V3Colors.line` | `mid`: **`2.30:1`** / **`2.56:1`** / **`2.82:1`**<br>`line`: **`1.26:1`** / **`1.40:1`** / **`1.55:1`** | `V3Colors.midMark` (`color.midMark`) | **`#848480`** (`3.06:1` / `3.41:1` / `3.75:1`) |
| `status.goodText` (`#3f7a2a`) | Small positive copy directly on `bg` (needs `>= 4.5:1`; raw `#3f7a2a` already passes on `mist` `4.73:1` and `paper` `5.21:1`) | `on bg`: **`4.25:1`** | `V3Colors.goodTextOnBg` (`status.goodTextOnBg`) | **`#3c7428`** (`4.61:1` / `5.12:1` / `5.64:1`) |
| `money.billsFill` (`#6c8f96`) | Meaningful bills mark on `bg` (needs `>= 3.0:1`; raw `#6c8f96` already passes on `mist` `3.17:1` and `paper` `3.50:1`) | `on bg`: **`2.85:1`** | `V3Colors.billsFillMark` (`money.billsFillMark`) | **`#678a90`** (`3.05:1` / `3.40:1` / `3.74:1`) |
| `category.groceries` (`#a98822`) | Groceries chart bar / dot mark on `bg` (needs `>= 3.0:1`; raw `#a98822` passes on `mist` `3.06:1` and `paper` `3.37:1`) | `on bg`: **`2.75:1`** | `V3Colors.categoryGroceriesMark` (`category.groceriesMark`) | **`#a08020`** (`3.06:1` / `3.40:1` / `3.75:1`) |
| `category.health` (`#1db4b3`) | Health chart bar / dot mark (needs `>= 3.0:1`) | `on bg`: **`2.08:1`**<br>`on mist`: **`2.32:1`**<br>`on paper`: **`2.55:1`** | `V3Colors.categoryHealthMark` (`category.healthMark`) | **`#189292`** (`3.08:1` / `3.43:1` / `3.77:1`) |
| `category.eatingOut` (`#cf7786`) | Eating Out chart bar / dot mark on `bg` and `mist` (needs `>= 3.0:1`; raw `#cf7786` passes on `paper` `3.16:1`) | `on bg`: **`2.58:1`**<br>`on mist`: **`2.87:1`** | `V3Colors.categoryEatingOutMark` (`category.eatingOutMark`) | **`#c96576`** (`3.06:1` / `3.40:1` / `3.75:1`) |
| `category.fuel` (`#318dc5`) | Fuel chart bar / dot mark on `bg` (needs `>= 3.0:1`; raw `#318dc5` passes on `mist` `3.32:1` and `paper` `3.65:1`) | `on bg`: **`2.98:1`** | `V3Colors.categoryFuelMark` (`category.fuelMark`) | **`#308bc3`** (`3.06:1` / `3.40:1` / `3.75:1`) |
| `category.pets` (`#a1b866`) | Pets chart bar / dot mark (needs `>= 3.0:1`) | `on bg`: **`1.79:1`**<br>`on mist`: **`1.99:1`**<br>`on paper`: **`2.20:1`** | `V3Colors.categoryPetsMark` (`category.petsMark`) | **`#778c41`** (`3.05:1` / `3.40:1` / `3.74:1`) |
| `savings.ramp4`–`ramp9` (`#6fa84f` → `#cbddb2`) | Sequential tint fills on the Savings worth-now growth bars (`V3GrowthBars`), always accompanied by explicit figures and semantics | `ramp4`: **`2.32:1`** → `ramp9`: **`1.18:1`** on `bg` (`ramp3` `#56933a` at `3.04:1` is at the luminance ceiling `L <= 0.233` for `3:1` on `#e8e8e8`) | `V3Colors.savingsRamp3` (`savings.ramp3`, or `ramp1`–`ramp3` for standalone marks) | **`#56933a`** (`3.04:1` / `3.39:1` / `3.73:1`); `ramp4`–`ramp9` kept as decorative sequential fills (stroke with `savingsRamp3` if a bar outline must stand alone) |

### Raw Tokens Passing Without Substitution

- **Normal text (`>= 4.5:1` on `bg` / `mist` / `paper`)**:
  - `color.ink` (`#111111`): `15.41:1` / `17.15:1` / `18.88:1`
  - `color.graphite` (`#5f5f5f`): `5.21:1` / `5.80:1` / `6.39:1`
  - `color.burnt` (`#b3430f`): `4.60:1` / `5.12:1` / `5.64:1`
  - `money.billsText` (`#396d77`): `4.72:1` / `5.26:1` / `5.79:1`
  - `color.paper` (`#ffffff`) on `color.ink` (`#111111`): `18.88:1`
  - `color.paper` (`#ffffff`) on `color.burnt` (`#b3430f`): `5.64:1`
- **Meaningful non-text marks (`>= 3.0:1` on `bg` / `mist` / `paper`)**:
  - `status.good` (`#56933a`): `3.04:1` / `3.39:1` / `3.73:1`
  - `category.travel` (`#165695`): `6.12:1` / `6.81:1` / `7.50:1`
  - `category.home` (`#7160ae`): `4.30:1` / `4.78:1` / `5.27:1`
  - `category.gifts` (`#7b3a6a`): `6.45:1` / `7.18:1` / `7.91:1`
  - `savings.ramp1` (`#2f5e1e`): `6.25:1` / `6.96:1` / `7.66:1`
  - `savings.ramp2` (`#3f7a2a`): `4.25:1` / `4.73:1` / `5.21:1`
  - `savings.ramp3` (`#56933a`): `3.04:1` / `3.39:1` / `3.73:1`

---

## 3. Typography (`V3Text` in `lib/v3/theme/v3_type.dart`)

Snapped to the handoff scale (`docs/cove-v2-handoff/02-design/tokens.json` `"type"`):
- **Words (`Urbanist`, `fontFamilyFallback: ['SpaceMonoCove']`)**: `13 / 15 / 17`, display `22 / 26 / 32 / 42`, nothing under `12` (`caps` `12` SemiBold/Bold, `+7%` to `+8%` tracking).
- **Numbers & Mono Caps (`SpaceMonoCove`, `FontFeature.tabularFigures()`)**: explicit weights across `400` / `500` / `600` / `700`; hero (`42`) and big (`44`) mono numbers keep their own sizes.

| `V3Text` Style | Family | Weight | Figma Size | Final Token Size | Tracking | Notes |
|---|---|---|---|---|---|---|
| `pageTitle` | `Urbanist` | `700` (Bold) | `32` | **`32`** | `-0.48dp` (`-1.5%`) | Unchanged (display step) |
| `sheetTitle` | `Urbanist` | `700` (Bold) | `28` | **`26`** | `-0.39dp` (`-1.5%`) | Snapped `28 → 26` (display step; `486:11904` sheet title) |
| `headline` | `Urbanist` | `600` (SemiBold) | `26` | **`26`** | `0` | Unchanged (display step, height `1.18`) |
| `planTitle` | `Urbanist` | `700` (Bold) | `20` | **`22`** | `-0.22dp` (`-1%`) | Snapped `20 → 22` (display step) |
| `rowTitle` | `Urbanist` | `600` (SemiBold) | `17` | **`17`** | `0` | Unchanged (word step `17/20`) |
| `cardTitle` | `Urbanist` | `600` (SemiBold) | `16` | **`17`** | `0` | Snapped `16 → 17` (word step; also `700` in `V3Section`) |
| `pill` | `Urbanist` | `600` (SemiBold) | `15` | **`15`** | `0` | Unchanged (word step `15/18`) |
| `secondary` | `Urbanist` | `500` (Medium) | `14` | **`15`** | `0` | Snapped `14 → 15` (word step; row `Meta` `486:7985`, toast copy `486:16379`) |
| `small` | `Urbanist` | `500` (Medium) | `12` | **`13`** | `0` | Snapped `12 → 13` (handoff `small` word step) |
| `widgetCaps` | `Urbanist` | `700` (Bold) | `11` | **`12`** | `+0.96dp` (`+8%`) | Snapped `11 → 12` (`12dp` floor, uppercase) |
| `tinyCaps` | `Urbanist` | `600` (SemiBold) | `10` (`700`) | **`12`** (`600`) | `+0.84dp` (`+7%`) | Snapped `10 → 12` (`12dp` floor, handoff `capsLabel`) |
| `monoBig` | `SpaceMonoCove` | `500` (Medium) | `44` | **`44`** | `-1.76dp` (`-4%`) | Unchanged (big mono readout keeps its size) |
| `monoHero` | `SpaceMonoCove` | `500` (Medium) | `42` | **`42`** | `-2.52dp` (`-6%`) | Unchanged (hero figure keeps its size) |
| `monoWidget` | `SpaceMonoCove` | `400` (Regular) | `34` | **`32`** | `-1.60dp` (`-5%`) | Snapped `34 → 32` (display step) |
| `monoCard` | `SpaceMonoCove` | `400` (Regular) | `26` | **`26`** | `-1.30dp` (`-5%`) | Unchanged (display step) |
| `monoAmount` | `SpaceMonoCove` | `400` (Regular) | `17` | **`17`** | `-0.34dp` (`-2%`) | Unchanged (word step `17/20`; `Row` trailing `₹0` `486:7986`, spend rows `486:13524`) |
| `monoRow` | `SpaceMonoCove` | `600` (SemiBold) | `15` | **`15`** | `-0.30dp` (`-2%`) | Spends category amounts (`15dp` SemiBold `486:8473`) |
| `monoSmall` | `SpaceMonoCove` | `500` (Medium) | `12–14` | **`13`** | `-0.26dp` (`-2%`) | Snapped `12–14 → 13` (Budget/Left captions, compact pills, bar labels; `400` in `V3Section` readout) |
| `monoCaps` | `SpaceMonoCove` | `700` (Bold) | `10.5` | **`12`** | `+0.84dp` (`+7%`) | Snapped `10.5 → 12` (`12dp` floor, bold mono caps) |

---

## 4. Amounts (`formatCoveAmount` & `CoveAmount`)

- **Full (hero) mode (`compact: false`, default)**: `en-IN` grouping (`₹38,420`, `₹5,50,000`, `₹1,00,00,000`), `.00` omitted for whole numbers.
- **Short (compact) mode (`compact: true`)**:
  - `< ₹1,000`: whole number rounded half-up (`₹0`, `₹842`, `₹999`; `999.5 → ₹1K`).
  - `₹1,000` to `₹99,999`: `K` with 1 decimal, trailing `.0` dropped (`₹1K`, `₹19K`, `₹38.4K`; `99,950..99,999 → ₹1L`).
  - `₹1,00,000` to `₹9,99,999`: `L` with up to 2 decimals, trailing zeros dropped (`₹1L`, `₹1.46L`, `₹5.1L`; `9,99,500..9,99,999 → ₹10L`).
  - `>= ₹10,00,000`: `L` with 1 decimal, trailing `.0` dropped (`₹10L`, `₹23.3L`, `₹100L`).
- **Negatives**: true minus `U+2212` (`−`) before the currency symbol (`−₹2.3K`), colour applied by caller.
- **`CoveAmount` (`lib/v3/widgets/cove_amount.dart`)**: renders `₹` at `50%` of digit `fontSize` when `fontSize >= 40dp` and `100%` below `40dp`, always in `SpaceMonoCove` with tabular figures, scaling with `MediaQuery.textScalerOf(context)`.
- **Percent shares (`largestRemainderShares`)**: Hamilton largest-remainder whole-number shares summing to `100`.

---

## 5. Core Surfaces & Interactive Primitives (`lib/v3/widgets/`)

All v3 surfaces use `CoveShape` (`100%` squircle smoothing) for rounded corners, respect system text scaling, and enforce `>= 48×48dp` (`V3Size.minTapTarget`) hit targets with `Semantics` roles and tap actions:

- **`V3Scaffold` (`v3_scaffold.dart`)**: `V3Colors.bg` (`#E8E8E8`) canvas, `20dp` (`V3Space.pageMargin`) side margins, safe-area-aware header slot starting `64dp` (`V3Space.headerTop`) from the top (`max(64, topInset + 16)`), bottom nav scroll clearance (`V3Space.navClearance + bottomInset`), and `CoveMaxWidth` (`420dp`) centring on viewports `>= 600dp`.
- **`V3PageHeader` (`v3_page_header.dart`)**: `V3Text.pageTitle` (`Semantics(header: true)`) on the left with optional `V3HeaderMonthPill` (`38dp`, `r19`, `14dp` chevron; `486:13472`), `V3AvatarStack`, or `V3HeaderIconButton` (`+` = `36×36dp` white circle + `14×14dp` `2dp` burnt `#B3430F` cross inside a `48×48dp` target per `486:8139`; `settings` = `22dp` `graphite` icon per `486:11470`) on the right.
- **`V3WidgetCard` (`v3_widget_card.dart`)**: `14dp` (`V3Radius.card`) squircle card with variants `paper` (`#FFFFFF`), `mist` (`#F4F4F2`), `burnt` (`#B3430F`, white text), and `goodTint` (`#EEF4EA`, `16.87:1` ink / `4.66:1` `goodText`), plus optional Material ripple and `Semantics(button: true)`.
- **`V3Sheet` & `V3SheetBackdrop` (`v3_sheet.dart`)**: bottom sheet with `24dp` (`V3Radius.sheet`) squircle top corners, `10dp + 4dp + 14dp = 28dp` visual grabber zone (`36×4dp` `V3Colors.midMark` bar with overlaid `104×48dp` accessible handle; `486:11901`, `486:14076`), `26dp` Bold `V3Text.sheetTitle`, optional `topBar` (`<` + centred title), `34dp` (`V3Space.sheetBottom`) bottom inset, `42%` ink scrim (`V3Colors.scrim`), downward drag-to-dismiss, `340ms` (`V3Motion.sheet`) curve, and keyboard-aware `MediaQuery.viewInsetsOf(context).bottom` lift.
- **`V3Section` (`v3_section.dart`)**: `1dp` `V3Colors.ink` top rule, `44dp` (`V3Size.sectionHeight`) height below the rule, sentence-case Bold `17dp` `ink` title on the left + optional `13dp` Regular `SpaceMonoCove` `graphite` readout on the right (`486:7987`, `486:11922`; optional `uppercase: true` mode).
- **`V3Button` (`v3_button.dart`) & `V3Chip` (`v3_chip.dart`)**: squircle pills via `CoveShape`. `V3Button` supports `primary` (`54dp` `r27` `V3Colors.burnt` fill + white `17dp` SemiBold text; `486:14126`), `secondary` (`54dp` `r27` borderless white `V3Colors.paper` fill on `bg` per `486:14146`, or `outlined: true` `1dp` `midMark` border on white cards per `486:11712`), and `quiet` (`13dp` SemiBold `midText` + optional `14dp` arrow per `486:8135`), plus `compact` (`48dp` `r24`) and `small` (`36dp` `r18` inside `48dp` target) sizes and `0.35` disabled opacity. `V3Chip` (`36dp` `r18` `px-14` inside a `48×48dp` hit target; `486:14108`) defaults to `choice` (selected = white `paper` + `1.5dp` `ink` border + `15dp` SemiBold `ink`; unselected = transparent + `1dp` `midMark` border + `15dp` Medium `graphite`), with `hasLeadingAvatar: true` (`r16`, `pl-4` for `24dp` avatars; `486:14089`) and `V3Chip.solid` (selected = `ink` fill + white text; unselected = `mist` fill; `486:13504`).
- **`V3Row` (`v3_row.dart`)**: `64dp` (`V3Size.rowHeight`) standard two-line height (`56dp` `V3Size.rowMinHeight` single-line; `486:7981`), `V3Text.rowTitle`, optional `15dp` Medium `V3Text.secondary` sub-line, trailing widget (`V3Text.monoAmount` `17dp` Regular for row amounts), configurable `showTopSeparator` / `showSeparator` (`1dp` `V3Colors.line`), adaptive `CoveReflowRow` stacking when text is scaled, and optional `40×40dp` (`V3Size.iconPlate`) white squircle icon plate (`12dp` `V3Radius.iconPlate`).
- **`V3AvatarStack` (`v3_avatar_stack.dart`)**: 1 or 2 overlapping circular avatars across `20dp` (`s20`), `24dp` (`s24`), default **`28dp` (`s28`)**, and `32dp` (`s32`), with configurable overlap (`6dp` default, `2dp` separator ring) and a default luminance grayscale `ColorFilter` matching Figma's black-and-white portraits (`486:7976`). Profile photos already exist in the data layer on **`UserProfileState.avatarUrl`** (`lib/features/profile/user_profile_controller.dart`) and **`PartnerProfileState.avatarUrl`** (`lib/features/profile/partner_profile_controller.dart`); `V3AvatarPerson` resolves photos from both profile states and falls back cleanly to uppercase initials (`V3Colors.ink` / `V3Colors.graphite`) when unset or offline.
- **`V3Toast` & `V3ToastHost` (`v3_toast.dart`)**: `42dp` (`V3Size.toastHeight`) visual height, `22dp` (`V3Radius.toast`) `V3Colors.ink` squircle pill (`18dp` horizontal padding, `100dp` from bottom = `16dp` above the `64dp` nav bar; `486:16377`) with white `15dp` Medium `V3Text.secondary` copy and `15dp` Bold `#F2B68F` (`V3Colors.toastUndo`, `10.75:1` on `ink`) `Undo` button (`>= 48×48dp` via `3dp` vertical overhang), reusing `CoveToastEntry` and WCAG 2.2.1 focus-pause + `20s` accessible-navigation extension (`3.2s` default).

---

## 6. Pure Charts Kit (`lib/v3/charts/`)

All nine v3 chart primitives take 100% of their figures and labels as constructor parameters (zero repository/provider access, zero invented data), expose spoken `Semantics` labels stating the figures in words, use `smoothCornerPath` / `CoveShape` for rounded geometry, and animate fills over `V3Motion.chart` (`220ms`, `V3Motion.easing`) via `V3ChartTween` while snapping immediately with zero animation when `MediaQuery.disableAnimationsOf(context)` is `true` (Reduce Motion):

| Widget | File | Key Parameters | Figma Source Nodes | Accessibility & Deliberate Substitutions |
|---|---|---|---|---|
| `V3TickBar` | `v3_tick_bar.dart` | `count`, `filledShare`, `color`, `unfilledColor`, `height`, `gap` (`4dp`), `expand`, `trackColor` | `486:11051` (`Widget/Spent`), `486:16930` (`Loan`), `486:24198` (`Goal`) | Speaks `%` filled and `k of count ticks`; compresses pitch automatically on narrow `320dp` viewports so `71+` hairlines never overflow. |
| `V3SplitBars` | `v3_split_bars.dart` | `items` (`label`, `amount`, `barColor`, `amountColor`, `labelColor`), `total`, `compactAmounts` | `486:12096` (`Money` `486:12083`), `486:10496` | Speaks every slice's formatted `K`/`L` figure and `largestRemainderShares` `%`; uses `goodTextOnBg`, `midMark`, and `billsFillMark` for WCAG 2.2 AA contrast on `bg`. |
| `V3ArcGauge` | `v3_arc_gauge.dart` | `progress`, `nextShare`, `leftLabel`, `leftValue`, `rightLabel`, `rightValue`, `center` | `486:11155` (`Widget/Goals` inside `486:11462` & `486:10496`) | Shallow circular chord (`s = 54/321 * W`) with `5dp` `good` fill and `2dp` `line` track; uses `graphite` (`5.80:1` on `mist`) for endpoint captions instead of raw `mid`. |
| `V3TimeStrip` | `v3_time_strip.dart` | `pinHour`, `startHour` (`18`), `endHour` (`23`), `ticksPerHour` (`6`) | `486:11061` / `486:11480` (`Widget/Next plan`) | Edge-clamps the `24dp` `ink` squircle bubble (`r7`) while keeping the pointer tip aligned over the `2.5dp` `burnt` pin; speaks event time and window bounds. |
| `V3DayRing` | `v3_day_ring.dart` | `remainingShare`, `isDone`, `isUrgent`, `doneTone` (`burnt`/`good`), `onTap` | `486:11283` (`To do` `486:11284`, `Running out` `486:11332`, `Done` `486:11381`) | `>= 85×85dp` (`>= 48dp` floor) circular button when interactive; speaks done / remaining `%` / urgent warning. |
| `V3WeekDots` | `v3_week_dots.dart` | `states` (`ticked`, `today`, `empty`), `dayLabels`, `dotSize` (`16dp`) | `486:11302` / `486:11395` (`Widget/Habits`) | Empty day circles use `V3Colors.midMark` (`#848480`, `3.75:1` on `paper`) instead of raw `ghost` (`1.86:1`) to satisfy WCAG 1.4.11; speaks ticked count, today, and per-day state. |
| `V3Candles` | `v3_candles.dart` | `counts`, `paidCount`, `solidCount`, `color` / `.onBurnt`, `showCurrentDot` | `486:11123` / `486:11130` (`Widget/Loan-free`) | Faint paid (`0.30`), solid to-go (`1.0` + `6.3dp` top dot), and soft far-future (`0.62`) squircle bars; speaks total, paid, and remaining periods. |
| `V3FreeStrip` | `v3_free_strip.dart` | `slots` (`quiet`, `plan`, `routine`, `freeTogether`), `nowIndex`, `showAxisLabels`, `showLegend` | `486:26276` → `486:26294` (`Time`), `486:26489` (`Calendar · Day`) | Encodes slot types redundantly by height (`14 / 20 / 27 / 30 / 34dp`) and colour (`ghost / graphite / good / ink / burnt`); axis uses `midText` (`4.56:1` on `bg`). |
| `V3GrowthBars` | `v3_growth_bars.dart` | `pastPutIn`, `pastWorth`, `futureWorth`, `maxBars` (`17`), `projectionSuffix`, `startLabel`, `endLabel` | `486:10801` (`486:10496`), `486:23715` (`Savings · Portfolio`) | Solid `5dp` `V3Colors.good` (`3.73:1` on `paper`) growth bars + dotted projection + `Today` squircle pill; speaks put-in, today worth, and projected worth in short `K`/`L` form. |

---

## 7. Icons & Floating Shell Navigation (`lib/v3/widgets/v3_icons.dart` & `lib/v3/shell/`)

- **`V3Icons` & `V3IconKey` (`lib/v3/widgets/v3_icons.dart`)**: typed registry for all 43 cleaned SVGs in `assets/v3/icons/` rendered via `flutter_svg` without mutating SVG root `viewBox` attributes. Requires either a non-empty `semanticLabel` or `excludeFromSemantics: true`. Passing `color` applies a `BlendMode.srcIn` `ColorFilter` (recolouring single-hue two-tone icons like `home.svg`/`money.svg` and recolouring `plus.svg` from `#111111` to white on the burnt Add circle), while omitting `color` preserves baked design colours (`#56933A` on `free.svg`, `#B3430F` on `flag.svg`, `#5F5F5F` on `chevron-up`/`rest`/`refresh`, `#111111` elsewhere).
- **`V3Nav` & `V3NavBackScope` (`lib/v3/shell/v3_nav.dart`, Figma `486:7996`)**:
  - **White pill bar (`Bar` `486:7998`)**: `64dp` (`V3Size.navBarHeight`), concentric stadium `r32` (`V3Radius.navBar`), `6dp` (`V3Space.navPadding`) inner moat, `V3Shadow.bar`, holding `Home` (`home.svg`), `Money` (`money.svg`), `Time` (`clock.svg`), and `More` (`more.svg`).
  - **Active black pill (`Indicator` `486:7999`)**: `52dp` (`V3Size.navIndicatorHeight`), concentric `r26` (`V3Radius.navIndicator`), `V3Colors.ink` fill, `22dp` white icon + `15dp` SemiBold white label (`V3Text.pill`, `16dp` left / `18dp` right optical padding). Inactive places show `22dp` `ink` icons only. On compact `< 360dp` cover screens (`320dp`) or large text scales where the label would squeeze inactive places under `48dp`, collapses to a `52×52dp` black circle so all four places keep `>= 48×64dp` hit targets.
  - **Detached Add circle (`Add` `486:8013`)**: separate `64×64dp` (`V3Size.addButton`) `V3Colors.burnt` circle `12dp` (`V3Space.gridGap`) to the right with `V3Shadow.addButton` and `24dp` (`V3Size.fabIcon`) white `plus.svg`, `Semantics(button: true, label: 'Add')`.
  - **Motion & Clearance**: `200ms` (`V3Motion.navIndicator`, `V3Motion.easing`) glide between places (`Duration.zero` under Reduce Motion); `20dp` (`V3Space.pageMargin`) side and safe-area-aware bottom margins paired with `V3Scaffold.bottomClearanceFor` (`104dp + bottomInset`) so scrolled items never hide behind the bar; `V3NavBackScope` preserves Cove's shell Android back rules (`pop` pushed route → non-Home returns to `Home` → `2s` double-press exit on `Home`).
