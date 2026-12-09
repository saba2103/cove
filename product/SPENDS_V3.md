# Cove v3 Spend Maths, Hints, Fixtures, Add Flow & Spends Page (`V3.2b` – `V3.2i`)

*Status:* Implemented through `V3.2i` (Phase 2, shipping in `3.0.0-alpha.2`)  
*Code:* [`lib/v3/spends/`](../lib/v3/spends/), [`lib/v3/add/`](../lib/v3/add/), [`lib/v3/charts/v3_arc_gauge.dart`](../lib/v3/charts/v3_arc_gauge.dart), [`lib/v3/widgets/v3_keypad.dart`](../lib/v3/widgets/v3_keypad.dart)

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

---

## 9. Spends Page Header, Budget Arc Card, Who Spent, Tabs & Day One (`V3.2f`)

*Code:* [`lib/v3/spends/v3_spends_page.dart`](../lib/v3/spends/v3_spends_page.dart), [`lib/v3/charts/v3_arc_gauge.dart`](../lib/v3/charts/v3_arc_gauge.dart), [`lib/v3/shell/v3_shell.dart`](../lib/v3/shell/v3_shell.dart)

1. **`Money` Tab Routing & Scroll-to-Top**:
   - When `v3ShellProvider` is `true`, `V3Shell` renders `V3SpendsPage` for `V3NavPlace.money` (Money overview sits above Spends in Phase 3); when `v3ShellProvider` is `false`, v2 `ExpensesScreen` remains untouched.
   - Re-tapping `V3NavPlace.money` while already on `V3SpendsPage` scrolls smoothly to `0.0` (`jumpTo` under Reduce Motion) and calls `v3SelectedSpendMonthProvider.notifier.resetToCurrentMonth()`.
2. **Header, Month Pill & Search (`486:13469`, `486:15382`)**:
   - `V3PageHeader` displays `"Spends"` (`32dp` `Urbanist` Bold), `V3HeaderMonthPill` (`"<Month> ⌄"`, opening an empty `V3SpendsEmptyStubSheet` with zero copy in `kDebugMode` only until `V3.2j` wires the real month picker), and `V3HeaderIconButton` (`"Search spends"`, hidden on Day one matching `486:15382`).
3. **Budget Card & `V3ArcGauge.spend` (`486:10576`, `486:13469`, `486:14549`)**:
   - `V3SpendsBudgetCard` renders `"SPENT IN <MONTH>"`, `"Edit budget"` (`48×48dp` target opening `V3SpendsEmptyStubSheet` until `V3.2k`), full Indian-grouped `CoveAmount` + `"/₹<budget>"`, `"Day-to-day spends. Bills and EMIs not included."`, `V3ArcGauge.spend`, and 3-column stats:
     - **On pace**: solid `ink` arc through month end, `"Lasts till <dim> <Mon>"` (`V3Colors.goodText` `#3F7A2A`, `5.21:1` on `paper`), dashed `midMark` days-left arc, `Left` / `Your pace` / `Keep to`.
     - **Heading over (`486:13469`)**: solid `ink` arc to `runsOutDate` (`burnt` dot + `"Runs out\n<d> <Mon>"` in `burnt`), dashed `burnt` days-left arc (following Figma `486:13469` over prototype `wave1.js`'s `mid`), `Left` / `Your pace` / `Keep to`.
     - **Over budget (`486:14549`)**: solid `ink` arc to `ranOutDate` (`burnt` dot + right-aligned `"Ran out\n<d> <Mon>"` in `burnt`), solid `burnt` overrun arc from `ranOutDate` to `Today`, dashed `midMark` days-left arc, `Over by` in `burnt` / `Your pace` / `Till 1 <NextMon>` (`Hold big spends`).
     - **No budget set**: shows `"SPENT IN <MONTH>"`, `"Edit budget"`, spent figure, and note without `/₹...` or `V3ArcGauge.spend`.
4. **Who Spent & Sub-Tabs (`486:13469`, `486:13618`, `486:13798`)**:
   - `"WHO SPENT"` displays two side-by-side `r14` `paper` cards (`You` and `<Partner>`, keeping two columns down to `300dp` viewport at `1.0x` and stacking above `1.35x` text scale) with `28dp` B&W `V3AvatarStack`, largest-remainder `%`, and Indian-grouped `CoveAmount` (`22dp` display step snapped from Figma `20px`).
   - `1dp` `ink` rule + `36dp` `V3Chip.solid` chips (`Categories`, `Daily`, `All`) + dynamic right readout (`"<n> categories"`, `"Budget ₹<dailyBudget>"`, `"<n> spends"`), switching between `V3SpendsCategoriesTab` (`V3.2g`), `V3SpendsDailyTabStub` (`V3.2h`), and `V3SpendsAllTabStub` (`V3.2h` date-grouped list, or `V3SpendsAmountSortedList` when opened from `"Biggest spends"` `"See all"`).
5. **Day One (`486:15382`) & Omitted Illustration Slot**:
   - Shown when `allDayToDaySpends.isEmpty && !totals.hasBudget`: `"DAY <d>/<dim> · <DOW> <d> <MON>"`, `₹0` (`64dp` `SpaceMonoCove`), `"Nothing spent yet. Three steps and Cove keeps count for both of you."`, `"START HERE"` (`01 Add your income / Cove fits the budget to your pay.`, `02 Set a monthly budget / Cove turns it into a daily amount.`, `03 Add your first spend / How much, who paid. Done.` launching `V3AddFlow` on Spend), and `"You add everything yourself. Cove never reads your bank, SMS or email."` (`V3Colors.midText` `#686865`, `4.56:1` on `bg`).
   - Omitted illustration slot: `Illustration · spends` (`486:15394`, `140×140dp` / `V3Size.illustrationMedium`) sits left-aligned (`x = 20dp`) `30dp` below the `"Spends"` header and `24dp` above `"DAY 1/30 · MON 1 JUN"`; left unmounted until final artwork lands.

---

## 10. Categories Tab, Biggest Spends, Bills Foot Block & Category Detail (`V3.2g`)

*Code:* [`lib/v3/spends/v3_spends_categories_sections.dart`](../lib/v3/spends/v3_spends_categories_sections.dart), [`lib/v3/spends/v3_spend_category_detail_page.dart`](../lib/v3/spends/v3_spend_category_detail_page.dart), [`lib/v3/spends/spend_maths.dart`](../lib/v3/spends/spend_maths.dart), [`lib/v3/spends/spend_providers.dart`](../lib/v3/spends/spend_providers.dart)

1. **Full vs Short Amounts Across Spends (`Rule 3` & `V3.2g` Item 1)**:
   - Every block added in `V3.2g` follows the Figma frames (`486:16228`, `486:14549`, `486:13978`) and renders **full Indian-grouped figures (`compact: false`)**:
     - `Categories` row totals (`₹9,200`) and budget sublines (`₹3,370 left of ₹12,000`, `₹350 over ₹4,000`).
     - `Biggest spends` row totals (`₹9,200`, `₹4,480`, `₹2,860`).
     - `Bills` foot block monthly run-rate (`₹1,45,907 a month`), remaining amount (`₹3,600 to go`), and next bill (`₹3,600`).
     - `Category detail` hero spent (`₹4,350`), `BUDGET` (`₹4,000`), budget caption (`₹350 over budget`), vs-last-month card (`₹1,230 more than September`), person subtotals (`₹1,830`, `₹2,520`), and individual spend rows (`₹620`).
   - Only `V3SpendsBudgetCard`'s 3-column stat strip (`Left ₹11.6K`, `Your pace ₹1.8K a day`, `Keep to ₹1.2K a day`, `Over by ₹2.3K`) uses short `K`/`L` notation (`compact: true`). Short and full forms are never mixed inside one block.
2. **Categories Tab (`V3SpendsCategoriesTab`, `486:16228`, `486:14549`)**:
   - `computeCategorySpendRows` orders active canonical v3 categories first (by `total` descending, matching Figma `486:16228` and `486:14549`), followed by any categories outside the eight ordered by `spendCount` descending (then `total` descending), with `largestRemainderShares` across all active rows so shares always sum to `100%`.
   - `V3CategoryStackedBar` (`10dp` tall, `2dp` gaps, `V3ChartTween` eased fill, `V3Colors.category*Mark` / v2 colour / `V3Colors.midMark` `>= 3.0:1` on `bg`) includes both the eight v3 categories and any unmapped tail categories.
   - When a viewed month has zero spends (e.g. `1 Nov` in `Month end`), `V3SpendsCategoriesTab` renders `"No spends yet this month."` (`spends.js:83`).
3. **Biggest Spends (`V3BiggestSpendsSection`, `486:16332`)**:
   - Shown below the active tab body whenever the viewed month has `>= 3` spends (`spends.js:121`): `01`, `02`, `03` in `SpaceMonoCove`, title, `8×8dp` category dot, `"<Category> · <d> <Mon> · <Who>"`, full amount, `"43% of all spends"`, and `"See all →"`, which sets `v3SpendsAllSortProvider` to `V3SpendsAllSort.amountDesc`, switches to the `All` tab filtered to nothing, and scrolls to the tabs header.
4. **Bills Foot Block (`V3SpendsBillsSection`, `486:16362`, `486:14698`) & Commitments Data Gaps**:
   - `computeSpendsBillsFootData` reads active non-EMI, non-savings `LocalSubscription` records (`monthly + roundHalfUp(annual / 12)`), hiding the entire block (`null`) when zero active bills exist.
   - In the current calendar month, derives `paidCount`, `totalScheduledCount` (`"21 of 22 paid"`), `toGoAmount` (`"₹3,600 to go"` or `"All paid"` in `V3Colors.goodTextOnBg`), and the soonest unpaid bill (`"Car insurance"`, `"Tomorrow · Insurance"` with urgent `Today`/`Tomorrow`/past-due labels in `V3Colors.burnt`), plus `"All bills →"` (`openV3Bills(context)` -> existing v2 `SubscriptionsScreen` until Phase 4).
   - **Documented gaps in existing `LocalSubscriptions` records (nothing invented)**:
     1. *No historical per-month bill payment ledger*: `LocalSubscriptions` stores only a rolling `nextBillingDate` rather than per-month paid timestamps, so when browsing a past/future month (`month != currentMonth`) `hasMonthProgress` is `false` and `nextBill` is `null` (showing only the real monthly run-rate and `"All bills →"` until Phase 4).
     2. *Optional bill kind (`category`)*: `LocalSubscription.category` is nullable; when blank or `null`, `kindLabel` is `null` and the subline renders only the due day (`"Tomorrow"` rather than a placeholder kind).
     3. *No dedicated v3 Bills screen yet*: `"All bills →"` navigates to the existing v2 `SubscriptionsScreen` until Phase 4 (`Bills and loans`).
5. **Category Detail (`V3SpendCategoryDetailPage`, `486:13978` & `spends.js:148-168`)**:
   - Pushed as a full page via `CupertinoPageRoute` so the `<` back button, Android/system Back, and horizontal left-edge swipe-back all pop cleanly to Spends.
   - **Figma vs Prototype Arbitration (`V3CategoryBudgetSmallBar`)**: Figma `486:13978` omitted the horizontal bar between `₹4,350` / `BUDGET ₹4,000` and `"₹350 over budget · 10 days to go"`, whereas prototype `spends.js:162` and Prompt `V3.2g` item 4 explicitly specify *"with its spends, its budget line and its small bar"*. `V3SpendCategoryDetailPage` renders a `6dp` two-segment squircle bar (`V3Colors.midMark` + `V3Colors.burnt` when over budget; `V3Colors.midMark` + `V3Colors.line` when within budget) animated via `V3ChartTween` whenever `detail.hasBudget` is `true`, and hides it alongside `"BUDGET"` when unbudgeted (showing `"Set a budget for <Category> →"` instead).
   - Collapsible per-person spend groups (`You · <n>` and `<Partner> · <n>`) toggle open/closed on tap while keeping `V3Nav(selected: V3NavPlace.money)` anchored at the bottom.

---

## 11. Daily Tab, Lazy All Tab, Day Sheet & Spend Detail Shell (`V3.2h`)

*Code:* [`lib/v3/spends/v3_spends_daily_tab.dart`](../lib/v3/spends/v3_spends_daily_tab.dart), [`lib/v3/spends/v3_spends_all_tab.dart`](../lib/v3/spends/v3_spends_all_tab.dart), [`lib/v3/spends/v3_day_spend_sheet.dart`](../lib/v3/spends/v3_day_spend_sheet.dart), [`lib/v3/spends/v3_spend_detail_page.dart`](../lib/v3/spends/v3_spend_detail_page.dart), [`lib/v3/widgets/v3_scaffold.dart`](../lib/v3/widgets/v3_scaffold.dart), [`lib/v3/widgets/v3_row.dart`](../lib/v3/widgets/v3_row.dart)

1. **Daily Tab (`V3SpendsDailyTab`, Figma `486:13618`, `02-design/components.md:46`, `spends.js:92-104`)**:
   - **Prompt Prose vs Figma/Prototype Arbitration**: Prompt `V3.2h` item 1 parenthetically mentioned *"the daily chart from V3.0d for the month (day bars and the pace line as the frame shows) and the list of days"*, whereas `V3.0d` contains no daily bar chart and Figma `486:13618`, handoff `02-design/components.md:46` (*"Daily calendar — 7-col grid, day + short total (`₹2.3k`), green under daily allowance, red over, ink outline on today"*), and prototype `spends.js:92` (`dailyTab`) all render the Monday–Sunday month calendar grid (`M T W T F S S`). `V3SpendsDailyTab` implements the frame's Monday–Sunday month calendar grid (`5dp` gaps, `9dp` squircle cells, `57dp` minimum height).
   - **Day States & WCAG 2.2 AA Contrast**:
     - **Quiet past day** (`dayTotal == 0`, `!isToday`, `!isFuture`): transparent fill, `1dp` `V3Colors.line` border, day number only (omitting noisy `₹0`), tappable to open `V3DaySpendSheet`.
     - **Active past day**: white `V3Colors.paper` fill, day number + compact `CoveAmount` (`₹820`, `₹9.2K`), and `1dp` border: `V3Colors.good` (`#56933A`, `3.04:1` on `bg`, `3.73:1` on `paper` — WCAG AA substitute for Figma `spend/under` `#8EB759` `1.89:1`) when within daily budget, `V3Colors.spendOver` (`#D44C4C`, `3.44:1` on `bg`, `4.25:1` on `paper`) when over daily budget, or `V3Colors.midMark` when unbudgeted.
     - **Today** (`isToday`): marked with white `V3Colors.paper` fill and `1.5dp` `V3Colors.ink` border (`486:13726`), showing compact `CoveAmount` (`₹5.6K`, or `₹0` in `V3Colors.graphite` when quiet).
     - **Future day** (`isFuture`): transparent fill, `1dp` `V3Colors.line` border, day number only, disabled.
   - **Legend & Accessibility Reflow**: Legend beneath the grid renders `10×10dp` (`r3`) outline squares for `"Under ₹<dailyBudget>"` (`V3Colors.good`) and `"Over"` (`V3Colors.spendOver`) when budgeted, plus `"Tap a day"`. When `constraints.maxWidth / textScale < 220` (e.g. `200%` text scale at `320dp`), the grid reflows into 2 or 3 columns with short weekday prefixes (`"Thu 1"`) so figures never clip.
2. **All Tab (`V3SpendsAllTab` & `V3SpendListRow`, Figma `486:13798`, `spends.js:105-119`)**:
   - **True Lazy Sliver Architecture**: Populated `V3SpendsPage` uses `V3Scaffold.slivers` (`CustomScrollView` preserving `CoveMaxWidth` `420dp` centring and safe-area insets) so `V3SpendsAllTab` and `V3SpendsAmountSortedList` build lazily via `SliverList.builder(addAutomaticKeepAlives: false)` backed by memoized `v3ActiveAllTabEntriesProvider`. Each spend row wraps `V3Row` in a `RepaintBoundary` (`12×12dp` `r3` category dot, title, `"<Category> · <Who> · <How>"`, full Indian-grouped `CoveAmount`), keeping steady-state scroll frame times strictly under `16ms`/frame across `360+` spends.
   - **Omission of Prototype's `"All 39 spends"` Truncation Button**: Figma `486:13929` / `spends.js:110` truncated the DOM prototype at `14` spends behind an `"All 39 spends"` button; because `V3.2h` items 2 & 4 explicitly require rendering **every spend of the month** in a lazy scrolling list (verified with `360` spends), all spends render directly without an artificial `14`-row cutoff.
   - When the viewed month has zero spends (`1 Nov` in `Month end`), `V3SpendsAllTab` renders `"No spends yet."` (`spends.js:118`).
3. **Day Sheet (`V3DaySpendSheet`, Figma `486:13246`, `spends.js:334-345`) & Spend Detail Link (`V3SpendDetailPage`, `486:14023`)**:
   - `V3DaySpendSheet` presents `"<DOW> <d> <MON> · TODAY"` (or `"<DOW> <d> <MON>"`), full `CoveAmount` (`26dp` `SpaceMonoCove` Regular), daily budget comparison (`"₹4,018 over the day’s ₹1,613."` in `V3Colors.burnt` + `" Mostly <shortTopTitle>."` in `V3Colors.graphite`, or `"₹793 under the day’s ₹1,613."` in `V3Colors.goodTextOnBg`), newest-first `"<Title> · <Who>"` spend rows separated by `1dp` `V3Colors.ink` top rules (`"Nothing that day."` when empty), side-by-side `"Add a spend"` (`burnt` primary, passing `date` as `V3AddFlow`'s `anchor` so Step 2's `When` row defaults to that calendar day) and `"Close"` (`paper` secondary), plus `"Tap a spend to see or change it."`.
   - Tapping any spend row on `V3DaySpendSheet`, `V3SpendsAllTab`, `V3SpendsAmountSortedList`, `V3BiggestSpendsSection`, or `V3SpendCategoryDetailPage` pushes `V3SpendDetailPage` (`CupertinoPageRoute` with `<` back, system Back, and edge swipe-back).

---

## 12. Spend Detail, Single-Sheet Edit & Deferred Delete with Undo (`V3.2i`)

*Code:* [`lib/v3/spends/v3_spend_detail_page.dart`](../lib/v3/spends/v3_spend_detail_page.dart), [`lib/v3/spends/v3_edit_spend_sheet.dart`](../lib/v3/spends/v3_edit_spend_sheet.dart), [`lib/v3/spends/v3_delete_spend_sheet.dart`](../lib/v3/spends/v3_delete_spend_sheet.dart), [`lib/v3/spends/spend_maths.dart`](../lib/v3/spends/spend_maths.dart), [`lib/v3/spends/spend_providers.dart`](../lib/v3/spends/spend_providers.dart), [`lib/sync/pending_delete_service.dart`](../lib/sync/pending_delete_service.dart)

1. **Spend Detail (`V3SpendDetailPage`, Figma `486:14023`, `spends.js:172-186`)**:
   - Top bar renders `<` back (`48×48dp` target) and white `Edit` pill (`V3Button.secondary` `small`), followed by the `32dp` Bold spend title, `"SPENT"`, `64dp` Regular `SpaceMonoCove` full `CoveAmount` (`50%` `₹`), and optional `burnt` category over-budget warning (`"<Category> is ₹<over> over its <Month> budget."`).
   - Uses `V3Section(label: 'Details', trailing: 'Edit anytime')` (`1dp` `ink` rule) and seven `V3Row` items (`Category`, `Paid with`, `Who paid`, `For`, `When`, `Note`, `Bill photo`), each opening `V3EditSpendSheet` (`Category` opens the inline `How much?` amount & category view directly), followed by right-aligned `burnt` `"Delete this spend →"`.
   - **Documented Arbitrations**:
     - *`"who added it"` vs `Who paid` + `For`*: `LocalExpenses` has no `createdBy` column (only `paidBy` and `splitRatio`), and neither Figma `486:14023` nor `spends.js:183` (nor `design-decisions-log.md:248, 257`) displays a separate `"Added by"` row. Attribution is represented exactly as in `486:14023` via `Who paid` (`You` / `<Partner>`) and `For` (`Both of you` / `You` / `<Partner>` / `Just you`), plus `"by you"` / `"by <Partner>"` on `V3DeleteSpendSheet`.
     - *`Paid with` & `Bill photo`*: As in `V3.2e`, named cards (`HDFC Regalia` / `··4521`) wait for Phase 5 (`Accounts and cards`), so `'card'` displays `"Card"` (while preserving any legacy custom string). `LocalExpenses` has no receipt-photo column yet, so `Bill photo` displays `"Add"` (`V3Colors.midText`, `4.56:1` on `bg` substituting raw `mid` `2.30:1`) matching `486:14065` and opens `V3EditSpendSheet`.
2. **Single-Sheet Edit (`V3EditSpendSheet`, Figma `486:14073`, `spends.js:245-314`)**:
   - Hosted inside `V3AddSheetFrame` (`headerTitle: 'Edit spend'`, `r24` top squircle, grabber, `<` back, drag-down to dismiss, and `V3DiscardConfirmSheet` `"Discard this?"` whenever `hasChanges == true`).
   - Keeps every editable field on **one** sheet: tapping `"₹<amount> on <Category>"` toggles inline to `V3EditSpendView.amountAndCategory` (`How much?`, `V3KeypadAmountReadout`, live `resolveAddSpendHint(..., editingExpense: expense)` subtracting the spend's original amount so unchanged figures never false-alarm, `v3SpendCategoriesProvider` chips, `V3Keypad`, and `"Done"`), while the resting view edits `WHOSE`, `PAID WITH`, `When` (`V3SpendWhenPickerSheet`), and `Note` (`V3EditSpendNoteSheet` editing both `NAME` / `title` and optional `NOTE` / ` • notes`).
   - Shows `"<Partner> will see this change"` below `"Save changes"` whenever `hasPartner` is `true` and the edit affects the partner (omitted in solo homes and on `privateToMe` spends that remain private).
   - Saves strictly through `ExpenseController.updateExpense` (emitting the exact same single `expense_updated` outbox event, activity log entry, and partner notification as v2; edits never trigger `"Added already?"`) and shows `"Saved changes"` (`3.2s`). If a `privateToMe` spend is promoted to household visibility (minting a new shared ID), `V3SpendDetailPage` updates `_activeExpenseId` in place.
3. **Delete Confirmation, `3.2s` Undo & Zero-Flicker Live Updates (`V3DeleteSpendSheet`, Figma `486:14128`, `spends.js:188-202`)**:
   - `V3DeleteSpendSheet` renders `"DELETE THIS SPEND?"`, `26dp` full `CoveAmount` (`Rule 4`: full-size `₹` below `40dp`), `"<Title> · <Dow d Mon> · by <you|Partner>. It comes off <Month> and <Category>, for both of you."` (omitting `", for both of you"` when solo or `privateToMe`), `"Delete"` (`burnt`) / `"Keep it"` (`paper`), and optional category budget drop footnote (`"<Category> drops to ₹<after>, back under its ₹<budget> budget."` when crossing back `<= budget`, else `"<Category> drops to ₹<after>."`).
   - Confirming `"Delete"` calls `PendingDeleteService.scheduleDelete(kind: PendingDeleteKind.expense, duration: 3.2s)` (hiding the spend immediately with zero `AsyncLoading` flash across Spends, the budget card, and `"Add again"`), pops back to the caller page, and presents `"Deleted <Title>"` with `Undo`. Tapping `Undo` cancels the pending delete and restores the **exact same `id` and `expenseDate`** with zero sync churn; letting `3.2s` expire commits `ExpenseController.deleteExpense` (writing the `'expense'` tombstone and `'expense_deleted'` outbox event identical to v2).
   - `v3OptimisticEditedExpensesProvider` bridges the async SQLite write gap on edits so Spends totals, the budget card, and `"Add again"` update on the exact same frame (`0` `AsyncLoading` flashes), automatically yielding to the live stream row once Drift emits. `watchWithoutPendingDeletes` deduplicates unchanged `(source, pendingIds)` emissions and defers `onResume` catch-up via microtask.

---

## 13. Spends Search, Filter Sheet & Month Picker (`V3.2j`)

*Code:* [`lib/v3/spends/v3_spends_search_page.dart`](../lib/v3/spends/v3_spends_search_page.dart), [`lib/v3/spends/v3_spends_filter_sheet.dart`](../lib/v3/spends/v3_spends_filter_sheet.dart), [`lib/v3/spends/v3_spends_month_picker_sheet.dart`](../lib/v3/spends/v3_spends_month_picker_sheet.dart), [`lib/v3/spends/v3_spends_all_tab.dart`](../lib/v3/spends/v3_spends_all_tab.dart), [`lib/v3/spends/spend_maths.dart`](../lib/v3/spends/spend_maths.dart), [`lib/v3/spends/spend_providers.dart`](../lib/v3/spends/spend_providers.dart)

1. **Local Debounced Search (`V3SpendsSearchPage`, Figma `486:14166`, `spends.js:206-226`)**:
   - Opened from `V3SpendsPage.searchButtonKey` via `CupertinoPageRoute` (`<` back, system Back, and left-edge swipe-back return to Spends; tapping `Money` in `V3Nav` resets `v3SelectedSpendMonthProvider` to the current month and pops).
   - Debounces input locally (`180ms` default, zero network calls) and matches **title**, **note** (` • notes`), **category** (canonical + stored), and **amount** (Indian-grouped `2,491`, plain `2491`, `₹`-prefixed, and paise `145.5` / `145.50`) across all months (`matchesSpendSearchQuery`, `computeSpendSearchResults`).
   - When the active month has matches, renders newest-first day-grouped rows (`1dp` `V3Colors.line` top rules without leading colour squares, matching `486:14166`) plus `"Earlier"` (`“<query>” in past months` + tappable past-month rows scoping `V3SpendFilter` to that month); when the active month has zero matches for a non-empty query, `computeSpendSearchResults` automatically expands across all months so older spends are immediately discoverable without touching filters.
   - **Empty Result Copy Arbitration**: Neither Figma `486:14166` nor page `437:33077` has a separate empty-search illustration frame; `spends.js:220` renders `"0 spends · ₹0"` (reusing `486:14201`'s exact summary template with zero invented copy).
2. **Filter Sheet & Removable `All`-Tab Chips (`V3SpendsFilterSheet`, Figma `486:14221`, `spends.js:228-239`)**:
   - **Prompt Prose vs Figma `486:14221` Arbitration**: Prompt `V3.2j` item 2 parenthetically listed `(category, who, how, date range, amount range as the frame shows)`, whereas Figma `486:14221` and `spends.js:230-238` display four chip groups (`WHO`, `CATEGORY`, `PAID WITH`, `MONTH`) with `"Show <n> spend(s)"` and `"Clear all"`, and zero date-range or amount-range controls. Following Rule 1 (*never invent copy*) and *"as the frame shows"*, `V3SpendsFilterSheet` renders the frame's exact four chip groups (`WHO`, `CATEGORY` in `V3SpendCategory.filterOrder` + any unmapped stored/custom categories by spend count, `PAID WITH` with `"Card"` until Phase 5, and `MONTH` with offered months + `"Any month"`), while `V3SpendFilter` and `filterAndSearchSpends` also support `startDate`/`endDate` and `minAmount`/`maxAmount` (emitting dash-free `"10 Oct to 18 Oct"` and `"₹200 to ₹600"` removable chips).
   - **Entry Point & Budget Card Invariant**: Opened from Search's four dropdown filter chips (`Everyone ⌄`, `All categories ⌄`, `Any account ⌄`, `<Month> ⌄` — where `486:14221` places it). Applying a filter writes `v3SpendsFilterProvider`, rendering removable `<Label> ×` chips + `"Clear all"` at the top of `V3SpendsAllTab` (`v3FilteredAllTabSpendsProvider` / `"0 spends · ₹0"` when empty) while `"See all"` on `"Biggest spends"` resets filters (`clearAll()`). `V3SpendsBudgetCard` (`v3ActiveMonthSpendTotalsProvider`) is never touched by `v3SpendsFilterProvider` and always shows the whole viewed month.
3. **Month Picker & Historical Budgets (`V3SpendsMonthPickerSheet`, Figma `486:14713`, `spends.js:322-332`)**:
   - Opened from `V3SpendsPage.monthPillKey` in both debug and release builds (`computeMonthPickerItems` / `v3MonthPickerItemsProvider`).
   - Offers every month `<= currentMonth` that has spends or a `LocalBudgetMonth` row, always includes `currentMonth` even when empty (`Day one` -> `"Now · day 1"`), and strictly excludes future months (`> currentMonth`).
   - Resolves each month's budget through `V3.2a`'s `resolveBudgetForMonth`, so past months keep the budget they had (`"₹3,820 under budget"` in `V3Colors.goodTextOnBg` `4.61:1` on `bg` substituting raw `good` `#56933A` `3.04:1`; `"₹1,200 over budget"` in `V3Colors.burnt`) even after the current month's budget changes. Figma `486:14713` omits trailing `>` chevrons on month rows (`sheet-09-month-picker.png` had prototype chevrons); Figma wins for layout.
   - Selecting a month keeps `_selectedTab` (`Categories / Daily / All`) unchanged and resets Spends scroll offset to `0.0`. Tapping `Money` in `V3Nav` (from Spends, another tab, or any pushed Spends detail/search sub-route) resets `v3SelectedSpendMonthProvider` to the current month.

---

## 14. Budget Setup Sheet, Over-Budget Home/Spends Sync & `"Budget held"` Celebration (`V3.2k`)

*Code:* [`lib/v3/spends/v3_budget_setup_sheet.dart`](../lib/v3/spends/v3_budget_setup_sheet.dart), [`lib/v3/spends/v3_budget_held_celebration_page.dart`](../lib/v3/spends/v3_budget_held_celebration_page.dart), [`lib/v3/spends/budget_months.dart`](../lib/v3/spends/budget_months.dart), [`lib/v3/spends/spend_maths.dart`](../lib/v3/spends/spend_maths.dart), [`lib/v3/spends/spend_providers.dart`](../lib/v3/spends/spend_providers.dart), [`lib/v3/home/home_headline.dart`](../lib/v3/home/home_headline.dart), [`lib/v3/home/v3_home_data.dart`](../lib/v3/home/v3_home_data.dart)

1. **Budget Setup Sheet (`V3BudgetSetupSheet`, Figma `486:14304`, `spends.js:416-437`)**:
   - **Entry Points & Day-One First-Time Setup**: Opened from `"Edit budget"` on `V3SpendsBudgetCard`, step `02` (`"Set a monthly budget"`) on Day-one Spends (`486:15382`), and `"Edit budget"` / `"Set a budget for <Category>"` on `V3SpendCategoryDetailPage` (which focuses that category's row). When unbudgeted, `MONTHLY BUDGET` starts empty (`"Add"` in `V3Colors.midText` — never suggesting or inventing numbers). When the current draft is empty and a positive prior-month budget exists in `LocalBudgetMonths`, a `"Last month’s budget · ₹<amount>"` shortcut pill (`resolveLastMonthBudgetShortcut`) lets the user adopt last month's total and category map in one tap.
   - **Phase 2 Omissions & Figma Arbitrations**:
     - **`"From your pay"` (`486:14325`)**: Omitted in Phase 2 (`PROMPTS-V3-PHASE2.md` Decision #2: Income arrives in Phase 3; verified absent by widget test).
     - **Single summary card (`486:14361`) vs two prototype cards (`spends.js:421`)**: Figma wins for layout — one white `paper` `r14` card showing `"TO STAY ON BUDGET"` (`₹<dailyAllowance>`) on the left, `"BY CATEGORY"` (`₹<categorySum>`) on the right, and `"A day in <Month>. ₹<gap> is free for anything else."` (`"A day in <Month>. ₹<over> over budget."` in `V3Colors.burnt` when category budgets exceed the monthly total, or `"A day in <Month>."` when unset).
     - **Category rows (`486:14369`..`486:14404`)**: Listed in `486:14304`'s exact canonical order (`V3SpendCategory.filterOrder`: `Groceries, Eating out, Home, Fuel, Pets, Travel, Health, Gifts`) followed by any unmapped stored/custom/budgeted categories ordered by spend count descending (`buildV3BudgetSetupCategoryOptions`). Resting rows display `₹<amount> ›` (`V3Colors.graphite`) or `Add ›` (`V3Colors.midText` `4.56:1` on `bg` + `V3Colors.midMark` `3.06:1` chevron, substituting raw `mid` `#9A9A96` `2.30:1`), switching inline to an Indian-grouped numeric `TextField` on tap.
   - **Save, History, Zero Budget, Undo & Discard**:
     - Saves strictly to the target/current month (`BudgetMonthsController.setMonthBudget`), writing only `M` in `LocalBudgetMonths` so past months remain untouched (`v3EffectiveBudgetMonthsProvider` bridges the async Drift stream gap with zero frame flicker).
     - A monthly total of `0` or empty saves `total: null, categories: {}` (`"no budget"`): `V3SpendsBudgetCard` renders spent only (hiding `/₹`, the arc gauge, and the stats row) and `resolveAddSpendHint` returns `null` so Add live notes stay completely quiet.
     - Displays `"Budget set: ₹<amount> a month"` or `"Budget cleared"` (`3.2s` `V3Toast`) with `Undo` restoring the exact prior row (or deleting the newly created row via `deleteMonthBudget` and restoring `previousLegacyMonthlyBudget`). Closing with unsaved edits prompts `"Discard this?"` (`V3DiscardConfirmSheet`).
2. **Over Budget (`486:14549`) & Home + Spends Agreement**:
   - `v3SpentWidgetDataProvider` reads `v3CurrentMonthSpendTotalsProvider` directly when `monthStartsOnProvider == 1`, and `homeSignalsProvider` / `HomeSignals.fromRecords` resolves `v3CurrentMonthBudgetProvider.effectiveTotal` and sums `isDayToDaySpend` expenses in integer paise (`spendAmountInPaise`). As a result, Home's `V3SpentWidget` (`₹52.3K` in `burnt`, `"of ₹50K"`), Home's `V3HomeHeadline` (`"October ran over budget."` / `"Go slow till payday."`), and `V3SpendsPage` (`₹52,340 /₹50,000`, `Over by ₹2.3K`, `"Ran out 27 Oct"`) never diverge.
   - Negative `MonthSpendTotals.left` formats with true minus `U+2212` (`−₹2.3K`), while phrases that already state the direction (`"Over by"` `₹2.3K`, `"₹2,340 over budget"` in Month picker, `"₹350 over budget · 10 days to go"`, `"14 spends · ₹3,850 over ₹4,000"`) keep plain positive numbers (`Rule 3`) and restrict `V3Colors.burnt` strictly to the frame's warning accents.
3. **`"Budget held"` Celebration (`V3BudgetHeldCelebrationPage`, Figma `486:15440`, `wave3.js:21-24`)**:
   - **Month-End Trigger Only (`computePendingBudgetHeldCelebration`)**: Evaluates only during the start-of-month open window (`zonedNow.day <= 7`) for the immediately preceding completed calendar month (`previousSpendMonthKey`), requiring `totals.isBudgetHeld` (`hasBudget && spent <= budget`) and real household presence in that month. Never triggers mid-month (`21 Oct`, `30 Oct`, `31 Oct`), when the ended month went over budget (`V3SpendFixtures.monthEnd()`), or when no budget was set.
   - **One-Time Device-Local Flag & Silent Behaviour**: `V3BudgetHeldCelebrationGate` awaits `V3BudgetHeldSeenNotifier.ensureHydrated()` (`SharedPreferences` key `v3_budget_held_seen_<homeId>`) before pushing so cold app restarts never race disk hydration. Dismissing via `<` back, `"Not now"`, `"Put it in"` (routes to `V3AddFlow` `Saving`), `"Read <Month>’s report →"` (selects that month on Spends until Phase 3's standalone report sheet), system Back, swipe-back, or `V3Nav` marks `(homeId, month)` seen silently (zero sound, zero extra haptics).
   - **Omitted Illustration Slot**: The `200×200dp` illustration slot (`486:15445`, centred above `"BUDGET HELD · <MONTH>"` in `V3Colors.goodTextOnBg` `4.61:1` on `bg`) is omitted until final artwork lands (`Decision #3`).



## Remove and rename a category (`V3.10g`, PROPOSED, accepted by Saba)

- **Storage.** Every record keeps its category as text: spends in `local_expenses.category` (with an optional ` • note`), bills and subscriptions in `local_subscriptions.category`, budgets as the keys of `local_budget_months.category_json`. Income uses its own kinds (Salary and so on), not this list, so it is not touched. The list itself (custom names, colours, hidden, order) stays on this phone (`V3.9g`).
- **Sync.** A remove, a move and a rename rewrite each record through the event it already has (`expense_updated`, `subscription_updated`, `budget_month_updated`). No new event type and no migration, so a v21 phone applies them as ordinary edits. A private spend or bill is rewritten on this phone only. The other phone's own list is not changed; its records follow.
- **One transaction.** `V3CategoryEditor` (`lib/v3/spends/category_edits.dart`) writes every record and outbox event in one Drift transaction, then updates the lists on this phone. Undo writes the old text back the same way (budget rows stamped a second later, so last-write-wins keeps them).
- **Rules.** The eight are hide-only. A name that matches another category, ignoring case and spaces, or any of the eight, is refused. A category with spends or bills asks "Where should these go?"; its budget amounts are removed and **not** added to the destination's budget (a choice for Saba). Loans never move. A spend category with the same name as a bill chip (Shopping) never moves the bill.
- **Tap counter (finding 11).** From the third tap on the About version tag a quiet toast counts down ("4 more taps to use the old Cove", "1 more tap ..."); it replaces itself in place, is never announced, and the count starts again after 3 s without a tap. `CoveToastEntry.announce: false` drives the quiet toast.

## Spends ask for the day only (`V3.13b`, change 28, 7 Dec 2026)
- **Why.** Ancy, 4 Dec: "is time really required for spend?" The day drives the daily budget, the calendar and the month; nothing changes with the hour.
- **Asking.** The When row on Add a spend and Edit spend reads "Today", or "Mon 19 Oct" ("Mon 19 Oct 2025" in another year; "Yesterday" is gone). The picker is "Which day?" (Figma 692:18643): the last seven days, then Done. No time wheel, no Now and no "Pick a date" calendar, so a new spend can go back seven days at most.
- **The quiet time.** `expenseDate` still holds a time of day, never asked for and never shown. A new spend keeps the moment it was entered. A spend for an earlier day takes the time it was entered (the rule the day sheet already used). An edited spend keeps its own time, and Done on the same day returns the date unchanged. Moved to today, the time is never later than now. `v3SpendDayWithQuietTime` (`lib/v3/add/v3_spend_when_picker_sheet.dart`) does this. A day's list orders by `expenseDate` then `createdAt` and the same-spend check matches by day, so both work as before. No schema change.
- **PROPOSED 3 (flagged for Saba).** A spend dated more than seven days ago keeps its own date when edited. The picker offers that date first (its month in caps where the others show the weekday letter), then the last seven days.
- **Shown.** A spend shows its date only: the Spend page, the When rows, the same-spend card ("Gifts · Ancy"; Figma 692:19369 still shows "4:30 PM", the prompt wins), the old receipt sheet that a spend notification or activity row opens, the activity detail, and the activity feed's age for spend events ("Today", "Yesterday", "Oct 12"). Plans, bills, routines, habits, reminders, Today events and backup times keep their times.

## The Who spent cards pick whose spends show (`V3.15i`, change 43, 9 Dec 2026)
- **Why.** Ancy, 5 Dec: "if Ancy's button is clicked the details below will only be for Ancy, same for Saba."
- **Pick.** Tapping a Who spent card picks that person. The picked card gets a 2 px `ink` outline, the other fades to half, and a line under the cards says "Showing Ancy’s spends below. Tap the card again for both." ("Showing your spends below. …" for your own card). Tap the picked card again for both. Figma 692:16118.
- **What filters.** Categories, Daily, All (count and list, together with any Filter sheet choice) and Biggest spends ("42% of Ancy’s spends"). Category rows drop the budget left, since budgets are shared. The month hero, the Who spent cards themselves and Bills stay for both. The Daily tab keeps the month's daily budget line (the prototype keeps `S.budget`; only `catBudgets` empties).
- **Whose spend.** A spend counts as the person in its `paidBy`, the Who spent cards' own rule (`isSpendPaidByViewer`). Add a spend writes the logger's id for Both, so a Both spend counts as whoever logged it, on both phones (the real-id step of V3.15a's rule).
- **Scope (PROPOSED, no frame says).** The pick is a filter of the Spends page only, not the view switch (Spends has none). It lives on the phone, never syncs, and clears when you leave Spends and when you change month (`v3SpendsWhoPickProvider`, auto-dispose, its build watches the month).

## New spend asks what it was first (`V3.16d`, changes 20 and 69, 9 Dec 2026)
- **Why.** Ancy, 4 Dec: people type what they bought before they know the category. Cove guesses it, and the five most-used categories are one tap away.
- **Step 1 (Figma 692:18504).** How much? (the amount from the 50-high keys), the live note (over budget 692:17093, a category over its budget 692:17156, a big spend 692:18941, all kept from V3.2d), Money left, then **WHAT WAS IT?** (a name field, "Swiggy, dinner"), then **CATEGORY**: the five most used this month in a 3 x 2 grid with **More ›**. Squares are 38 high with radius 19; the picked one is `paper` with a 1.5 `ink` edge. The grid shows two across at 320 wide and one across at large text, so nothing is cut and nothing scrolls sideways. The order follows the frame, entry 20 and the prototype, with the amount first. The prompt said the name comes first; this was flagged for Saba. The name field does not open the keyboard by itself, because the keyboard would cover the keypad.
- **The guess (PROPOSED order, p16a item 4).** Until a square is tapped: (1) the category of the latest spend whose name starts with what was typed (three letters or more); (2) words Cove knows in the name (`kV3SpendCategoryWords`, the prototype's `CAT_WORDS`); (3) otherwise the time of day: 12 to 2:30 PM and 7:30 to 10:30 PM lean to Eating out, other times to the most used. The guessed square is picked and the line under the grid says why ("Picked from “Namdhari’s” last time. Tap to change.", "Picked from the name. Tap to change.", "Picked for this time of day. Tap to change."). A guess outside the five takes the fifth square. Once a square is tapped, Cove stops guessing for that spend. Screen readers hear "Category, Groceries, suggested". Coming back from step 2 keeps the category and the name.
- **More (692:19155).** "CATEGORY / Pick one": every visible category in the app's list order, two to a row (48 high), each with its count this month in mono, then a dashed **+ New** that opens the New category form. A category made there is picked. Picking any category returns to step 1 with it set.
- **Step 2 (692:18587).** The name is the title, with "₹842 · Groceries" under it (with no name, the old "₹842 on Groceries" heading). The Note row shows the note or "Anything to remember". The Note sheet keeps its pop-up form, without the RECENT name chips. On Save the title is the name and the note is saved as the spend's note (`category • note`, the existing storage). With no name, the note or the category is the title, as before.
- **Same spend (change 69, PROPOSED p16a item 5).** The check looks for the same name and amount, by either of you, within six days either side of the spend's day (`kV3SameSpendWindowDays`), on every save, including a past day and Add again. The heading says when: "Ancy added this today", "… yesterday" or "… on Thu 15 Oct". The words of the three Same spend frames are unchanged.
