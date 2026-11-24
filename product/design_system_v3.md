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
