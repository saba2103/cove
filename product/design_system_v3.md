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
| `headline` | `Urbanist` | `600` (SemiBold) | `26` | **`26`** | `0` | Unchanged (display step, height `1.18`) |
| `planTitle` | `Urbanist` | `700` (Bold) | `20` | **`22`** | `-0.22dp` (`-1%`) | Snapped `20 → 22` (display step) |
| `rowTitle` | `Urbanist` | `600` (SemiBold) | `17` | **`17`** | `0` | Unchanged (word step `17/20`) |
| `cardTitle` | `Urbanist` | `600` (SemiBold) | `16` | **`17`** | `0` | Snapped `16 → 17` (word step) |
| `pill` | `Urbanist` | `600` (SemiBold) | `15` | **`15`** | `0` | Unchanged (word step) |
| `small` | `Urbanist` | `500` (Medium) | `12` | **`13`** | `0` | Snapped `12 → 13` (handoff `small` word step) |
| `widgetCaps` | `Urbanist` | `700` (Bold) | `11` | **`12`** | `+0.96dp` (`+8%`) | Snapped `11 → 12` (`12dp` floor, uppercase) |
| `tinyCaps` | `Urbanist` | `600` (SemiBold) | `10` (`700`) | **`12`** (`600`) | `+0.84dp` (`+7%`) | Snapped `10 → 12` (`12dp` floor, handoff `capsLabel`) |
| `monoBig` | `SpaceMonoCove` | `500` (Medium) | `44` | **`44`** | `-1.76dp` (`-4%`) | Unchanged (big mono readout keeps its size) |
| `monoHero` | `SpaceMonoCove` | `500` (Medium) | `42` | **`42`** | `-2.52dp` (`-6%`) | Unchanged (hero figure keeps its size) |
| `monoWidget` | `SpaceMonoCove` | `400` (Regular) | `34` | **`32`** | `-1.60dp` (`-5%`) | Snapped `34 → 32` (display step) |
| `monoCard` | `SpaceMonoCove` | `400` (Regular) | `26` | **`26`** | `-1.30dp` (`-5%`) | Unchanged (display step) |
| `monoRow` | `SpaceMonoCove` | `600` (SemiBold) | `15` | **`15`** | `-0.30dp` (`-2%`) | Spends category / row amounts (`15dp` SemiBold) |
| `monoSmall` | `SpaceMonoCove` | `500` (Medium) | `12–14` | **`13`** | `-0.26dp` (`-2%`) | Snapped `12–14 → 13` (Budget/Left captions, compact pills, bar labels) |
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
