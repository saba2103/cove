# Cove v3 Spend Maths, Hints, Fixtures & Add Flow (`V3.2b` – `V3.2d`)

*Status:* Implemented through `V3.2d` (Phase 2, shipping in `3.0.0-alpha.2`)  
*Code:* [`lib/v3/spends/`](../lib/v3/spends/), [`lib/v3/add/`](../lib/v3/add/), [`lib/v3/widgets/v3_keypad.dart`](../lib/v3/widgets/v3_keypad.dart)

---

## 1. Scope & Exclusions

- **Day-to-day spends only**: `isDayToDaySpend` includes positive finite rows in `LocalExpenses` while excluding:
  - partner transfers (`isTransfer == true`),
  - pending-deleted / tombstoned expenses (`deletedIds` & `pendingDeleteIdsProvider(PendingDeleteKind.expense)`),
  - bills and EMIs (`LocalSubscriptions`, plus any legacy v2 commitment-renewal / EMI-foreclosure mirror entries in `LocalExpenses`), and
  - spends dated outside the target `'YYYY-MM'` month.
- **Formatting**: All rupee figures format exclusively through `formatCoveAmount()` / `CoveAmount` (`V3.0b`) and sibling shares through `largestRemainderShares()`. `"Money left"` is deferred to Phase 3 (`Income`).

---

## 2. Monthly Totals & First-Days Rules (`computeMonthSpendTotals`)

| Metric | Formula | Notes |
|---|---|---|
| `spent` | `Σ amount` (paise-exact) | Day-to-day spends in `(year, month)` |
| `budget` | `MonthBudget.effectiveTotal` (`V3.2a`) | `null` when unset or `<= 0` |
| `dailyBudget` | `roundHalfUp(budget / daysInMonth)` | `₹50,000 / 31 = ₹1,613` |
| `daysElapsed` | `now.day` (`1..daysInMonth`) in active month; `daysInMonth` in past months | Day `1` divides by `1` (never `0`) |
| `daysRemaining` | `max(0, daysInMonth - daysElapsed)` | `30` on `1 Oct`, `10` on `21 Oct`, `0` on `31 Oct` |
| `left` | `budget - spent` | Negative when over budget (`−₹2.3K`) |
| `overBy` | `isOverBudget ? spent - budget : 0` | Plain positive figure (`₹2,340 over budget`) |
| `pace` | `roundHalfUp(spent / daysElapsed)` | `₹1,830/day` (`₹1.8K`) on `21 Oct` |
| `keepTo` | `floor(left / daysRemaining)` when `left > 0 && daysRemaining > 0`, else `0` | `₹1,158/day` (`₹1.2K`) on `21 Oct` |
| `runsOutDate` | `DateTime(y, m, floor(budget / pace))` when `spent < budget && daysElapsed < daysInMonth && pace * daysInMonth > budget` | `27 Oct` in `486:13469`; `null` when on track or completed |
| `ranOutDate` | First calendar day `d` where running cumulative spend `>= budget` | `27 Oct` in `486:14549`; `null` when `spent < budget` |
| `isBudgetHeld` | `isCompletedMonth && hasBudget && spent <= budget` | Triggers `486:15440` (`September: ₹46,180 of ₹50,000`) |

---

## 3. Categories, Shares, Lists & Daily Series

1. **Unified Category Source (`v3SpendCategoriesProvider`, Post-`V3.2b` Decision)**:
   - Nothing is deleted, renamed, merged, or remapped; existing spends keep their stored category string.
   - Everywhere a category list appears (`V3AddSpendStep1Sheet` chips, Categories tab, stacked bar, filters, budget setup), [`v3SpendCategoriesProvider`](../lib/v3/spends/spend_providers.dart) returns:
     1. The eight canonical v3 categories first in frame order (`V3SpendCategory.chipOrder`: `Groceries`, `Home`, `Eating out`, `Pets`, `Health`, `Fuel`, `Travel`, `Gifts`), mapped to `V3Colors.category*` and WCAG `>= 3.0:1` `V3Colors.category*Mark` tokens.
     2. All remaining categories from [`v3UnmappedSpendCategoriesProvider`](../lib/v3/spends/spend_providers.dart) (predefined v2 categories in `kLegacyV2PredefinedSpendCategories`, user-saved `customCategoriesProvider`, and any custom labels on stored day-to-day spends) sorted by spend count descending, using their existing v2 colour (`CoveTokens.light.category*`) where defined and neutral `V3Colors.mid` (`V3Colors.midMark` for standalone marks) when none exists — never an invented hue.
2. **Largest-Remainder Shares**:
   - `computeWhoSpent` and `computeCategorySpendRows` both use `largestRemainderShares()` so non-empty side-by-side shares always sum to `100%` (resolving the prototype's naive `Math.round` `99%` sum in `486:13469` and `101%` sum in `486:14549`).
3. **Biggest Spends & Lists**:
   - `computeBiggestSpends` returns `topThree`, `shareLabel` (`"43% of all spends"`), `allByAmount` (`See all`), and `allByDateDesc`, paired with `groupSpendsByDayDesc` (`All` tab) and `computeDailySpendSeries` (`Daily` tab day totals + cumulative line).

---

## 4. Add-Time Hints & Duplicate Detection

- **Big spend (`computeBigSpendHint`, `486:15924`)**: Fires when `amount >= 3 × dailyBudget`, computing `N = roundHalfUp(amount / dailyBudget)` with `"That’s N days of budget. Worth it? Then go ahead."`
- **Crossing budgets (`computeCategoryOverBudgetHint` `486:14477`, `computeMonthOverBudgetHint` `486:14414`, `resolveAddSpendHint`)**: Computes `"This takes <Category> ₹<X> over its ₹<B> budget."` and `"This takes <Month> ₹<X> over budget."` from live month records (category note wins when both apply, per `V3.2d`; quiet when no budget is set).
- **Repeated title (`computeLastTimeHint`, `486:15859`)**: Finds the latest matching day-to-day spend and returns `"Last time ₹<amount>"`.
- **Same spend today (`detectSameSpend`, `486:16202`)**: Matches case-, whitespace-, and apostrophe-insensitively on the same rupee/paise amount logged on `now`'s calendar day (`editingExpenseId` excluded so edits never prompt).

---

## 5. Five Canonical State Fixtures (`V3SpendFixtures`)

[`lib/v3/spends/spend_fixtures.dart`](../lib/v3/spends/spend_fixtures.dart) provides deterministic offline fixtures and `ProviderScope` overrides for all five Rule 5 states: `today` (`Wed 21 Oct`), `dayOne` (`Mon 1 Jun`), `missedPayment` (`Mon 26 Oct`), `overBudget` (`Fri 30 Oct`), and `monthEnd` (`Sun 1 Nov`, with September budget-held and October over-budget history).

---

## 6. The `+` Picker, Shared Add Sheet Frame & `"Add again"` (`V3.2c`)

*Code:* [`lib/v3/add/`](../lib/v3/add/), [`lib/v3/widgets/v3_keypad.dart`](../lib/v3/widgets/v3_keypad.dart), [`lib/v3/widgets/v3_primary_icons.dart`](../lib/v3/widgets/v3_primary_icons.dart)

1. **`v3Shell` Routing**:
   - When `v3ShellProvider` is `true`, tapping the detached burnt `+` button in `AppShell` opens `V3AddFlow.show(...)` inside `V3Shell`'s `V3ToastHost` scope. When `v3ShellProvider` is `false`, `AddFlow.show(...)` (v2) opens unchanged.
2. **Temporary Hosting of `Saving`, `Plan`, and `To-do`**:
   - Only `Spend` is rebuilt in Phase 2 (`V3.2c`–`V3.2e`). Until Savings (Phase 5) and Time/Lists (Phase 6) land, tapping `Saving`, `Plan`, or `To-do` on `V3AddPickerSheet` opens the existing v2 `AddFlow` (`Saving -> AddKind.commitment`, `Plan -> AddKind.event`, `To-do -> AddKind.task`) embedded inside `V3AddSheetFrame` (`embeddedInV3Frame: true`).
3. **Header & `"Discard this?"` Guard**:
   - `V3AddSheetFrame` provides `<` (`48×48dp` back target), optional isometric `V3PrimaryIcon` + `"New spend · 1/2"` / `"New saving"` / `"New plan"` / `"New to-do"` (`typeIcon` omitted on `"Add again"` to match Figma `486:15859`), drag-down to close, and `V3DiscardConfirmSheet` (`"Discard this?"` with `"Discard"` / `"Keep it"` compact pills) whenever unsaved input exists.
4. **`"Add again"` (`486:15859`) & `"Added already?"` (`486:16202`)**:
   - `"Add again"` on the `+` picker reads `v3RepeatableSpendsProvider` (top 3 deduplicated day-to-day spends from `LocalExpenses`; hidden when empty on Day one) with zero extra stored metadata.
   - Tapping a row opens `V3AddAgainSpendSheet` prefilled with `title`, `<Category> · <who> · <how>`, empty starting amount (`₹0` + `burnt` caret), `"Last time ₹<amount>"` (plus live `V3.2b` budget warning notes as digits are typed; `"Money left"` omitted until Phase 3), `V3Keypad`, `"Save spend"` + `3.2s` Undo toast, and `V3SameSpendSheet` duplicate detection.

---

## 7. Add a Spend, Step 1: How Much (`V3.2d`)

*Code:* [`lib/v3/add/v3_add_spend_step1_sheet.dart`](../lib/v3/add/v3_add_spend_step1_sheet.dart), [`lib/v3/widgets/v3_keypad.dart`](../lib/v3/widgets/v3_keypad.dart)

1. **Amount Input, Caret & `₹1 Crore` Quiet Shake (`486:15469`)**:
   - `V3KeypadAmountReadout` renders the live buffer in `SpaceMonoCove` at `64dp` (`V3Text.monoAmountInput`) with full `en-IN` grouping, `50%` (`32dp`) `₹` on the baseline, and a `2×44dp` `burnt` caret blinking at `500ms` (`1s steps(1)`, held solid when Reduce Motion is enabled or inside deterministic golden tests).
   - Leading zeros and duplicate decimal points are ignored; up to `2` paise digits are preserved (`V3SpendStep1Draft`). Any digit that would take the amount strictly above `₹1 crore` (`1,00,00,000`) is refused with a `220ms` damped horizontal shake (`shakeTrigger`, suppressed under Reduce Motion) and zero extra copy.
2. **Category Chips (`v3SpendCategoriesProvider`)**:
   - Full-bleed horizontal scrolling row (`20dp` edge insets, `8dp` chip gaps) of `36dp` `V3Chip` pills (`48×48dp` hit targets), each with its `8×8dp` `r2` squircle colour dot and `1.5dp` `ink` outline on `paper` when selected. Defaults to `'Groceries'` (`spends.js:248`); a selected category and an amount `> 0` are both required to enable `Next`.
3. **Single Live Note & Absence of `"Money left"` (`486:14414`, `486:14477`, `486:15924`)**:
   - Calls `resolveAddSpendHint` from `V3.2b` on every keystroke and category change: renders at most one note — category over-budget (`burnt`, wins when both category and month cross), month over-budget (`burnt`), or big-spend pause (`ink` SemiBold, matching `486:15924` and `wave1.js`), and nothing when no budget is set. `"Money left"` is omitted until Phase 3 (`Income`).
4. **Navigation**:
   - `<` returns to `V3AddPickerSheet`; closing with any typed amount triggers `V3DiscardConfirmSheet` (`"Discard this?"`).
   - Tapping `Next` advances to `V3AddSpendStep2Sheet` (`"New spend · 2/2"`, `V3.2e`), preserving both `V3SpendStep1Draft` and `V3SpendStep2Draft` across `<` back navigation.

---

## 8. Add a Spend, Step 2: Whose, How, When, Note & Save (`V3.2e`)

*Code:* [`lib/v3/add/v3_add_spend_step2_sheet.dart`](../lib/v3/add/v3_add_spend_step2_sheet.dart), [`lib/v3/add/v3_spend_when_picker_sheet.dart`](../lib/v3/add/v3_spend_when_picker_sheet.dart), [`lib/v3/add/v3_spend_note_sheet.dart`](../lib/v3/add/v3_spend_note_sheet.dart)

1. **Heading & `WHOSE` Attribution (`486:15535`, `486:16147`)**:
   - Renders `"₹<amount> on <Category>"` (`26dp` `SpaceMonoCove` figure + `26dp` `Urbanist` Bold category) inside `V3AddSheetFrame` (`"New spend · 2/2"`, no header icon on Step 2).
   - `WHOSE` offers `Both`, `You`, and `<Partner>` (`24dp` B&W `V3AvatarStack` chips driven by real household profiles; solo homes show only `You`), defaulting to `Both` (`You` when solo) with live sub-line `"Split evenly, ₹<half> each."`, `"Counts as yours."`, or `"Counts as <Partner>’s."`.
   - Maps cleanly onto existing `ExpenseController.logExpense` fields with zero schema or relay changes: `Both` -> `(paidBy: viewerId, ExpenseVisibility.shared / splitRatio: 0.5)`, `You` -> `(paidBy: viewerId, ExpenseVisibility.partnerCanSee / splitRatio: 0.0)`, `<Partner>` -> `(paidBy: partnerId, ExpenseVisibility.partnerCanSee / splitRatio: 0.0)`. Fixed `AppDatabase.watchExpenses` / `getExpenses` to include `splitRatio >= 0.0` so partner-attributed `partnerCanSee` records remain visible to both members while `privateToMe` (`-1.0`) stays local.
2. **`PAID WITH` Methods (`486:15569`)**:
   - Chips for the four stored `paymentMethod` values: `UPI` (`'upi'`, default), plain `Card` (`'card'`; card last-four digits wait until Phase 5 `Accounts and cards`), `Cash` (`'cash'`), and `Bank transfer` (`'bank_transfer'`).
3. **`When` Picker (`486:15590`)**:
   - `When` row (`"Today, 6:30 PM"`, `"Yesterday, ..."`, `"Tue 15 Sep, ..."`) opens `V3SpendWhenPickerSheet` (`"When was it?"`): 7-day squircle week strip, `"Pick a date"` inline calendar allowing any past date across months/years while disabling future dates (`> today`) and future months, 3-column time wheel (`1..12`, `00..59`, `AM`/`PM`), `"Now"` reset, and `burnt` `"Done"`.
4. **`Note` Sheet (`486:15713` / `486:15769`)**:
   - `Note` row (`"Add"` in `midText` when empty) opens `V3SpendNoteSheet` (`"Add a note"`, `22dp` `Urbanist` Medium field with `"Where, or what for"` placeholder, `1.5dp` `ink` underline, and up to `4` deduplicated `RECENT` category notes). Stored in `LocalExpenses.title`; empty notes fall back to the category label as `title`, matching v2.
5. **Save, `3.2s` Undo, Same-Spend Guard & `"Add again"` (`486:16147`, `486:16202`, `486:16228`)**:
   - `Save spend` checks `detectSameSpend` (`V3.2b`) when the chosen date is today: if a spend with the same normalized title and amount already exists today, `V3SameSpendSheet` (`"ADDED ALREADY?"`) offers `"Add it again"` (forces save) and `"Don’t add"` (closes without saving, navigates to Spends, and shows `"Not added. The first one stays."`).
   - Confirmed saves call `ExpenseController.logExpense` directly (same single `expense_logged` outbox event, activity entry, and partner notification as v2), surface the spend immediately in `v3RepeatableSpendsProvider` (`"Add again"`), and show a `3.2s` `V3Toast` with `Undo` (`controller.deleteExpense`).
