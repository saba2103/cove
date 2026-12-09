# Cove v3 Income, Money Maths & Monthly Reports Architecture (`Schema v15–v16` + `lib/v3/money/` + `lib/v3/reports/`)

*Status:* Implemented in `V3.3a`–`V3.3g` (Phase 3, shipping in `3.0.0-alpha.3`)  
*Code:* [`lib/sync/db/app_database.dart`](../lib/sync/db/app_database.dart), [`lib/v3/income/`](../lib/v3/income/), [`lib/v3/money/`](../lib/v3/money/), [`lib/v3/reports/`](../lib/v3/reports/), [`lib/sync/db/local_state_store_impl.dart`](../lib/sync/db/local_state_store_impl.dart), [`lib/sync/sync_engine_impl.dart`](../lib/sync/sync_engine_impl.dart)

---

## 1. Schema (`schemaVersion = 15`, Additive)

Three tables power household monthly salaries and one-time incomes:

1. **`LocalIncomes` (`local_incomes`, PK `id`, index `idx_local_incomes_home` on `home_id`)**:
   - `id`, `home_id`, `name`, `kind` (`'monthly' | 'one_time'`), `category` (6 canonical in frame order: `Salary`, `Freelance`, `Rent received`, `Bonus`, `Interest`, `Gift`, plus custom categories from one source `buildIncomeCategoryList` / `v3IncomeCategoriesProvider`), `source` (`"From"` text), `who_user_id`, `day_of_month` (`1..31` for monthly; `29..31` clamp to month end in shorter months), `marked_how` (`'auto' | 'manual'`), `starts_on` (`'YYYY-MM-DD'`), `stopped_on` (nullable `'YYYY-MM-DD'`), `received_on` (`'YYYY-MM-DD'`, `one_time` only), `visibility` (`'amount' | 'total'`), `note` (nullable), `account_ref` (nullable, reserved for Phase 5), `goal_ref` (nullable, reserved for Phase 6), `created_at`, `created_by`, `updated_at`, `updated_by`.
2. **`LocalIncomeAmounts` (`local_income_amounts`, PK `(income_id, effective_from)`)**:
   - `income_id`, `effective_from` (`'YYYY-MM-DD'`), `amount` (`REAL`), plus nullable `updated_at` / `updated_by` for out-of-order LWW sync convergence.
3. **`LocalIncomeReceipts` (`local_income_receipts`, PK `(income_id, month)`)**:
   - `income_id`, `month` (`'YYYY-MM'`), `state` (`'expected' | 'landed' | 'skipped'`), `landed_on` (nullable `'YYYY-MM-DD'`), `amount` (nullable `REAL`, what actually landed when it differs), `marked_by`, plus nullable `updated_at`.

---

## 2. Pure Reading Rules (`lib/v3/income/income_data.dart`)

- **Effective payday (`resolveMonthlyPaydayDateKey`)**: For `(year, month)` and `dayOfMonth` in `1..31`, clamps `dayOfMonth` to `min(dayOfMonth, daysInMonth)` so `31` lands on `28 Feb` (or `29 Feb` in a leap year) and `30 Apr`.
- **Active window (`isMonthlyIncomeActiveInMonth`)**: Evaluated against `payday(M)` over the half-open interval `[startsOn, stoppedOn)`. Stopping a salary sets `stoppedOn` and keeps all earlier paydays, amounts, and receipts intact.
- **Amount for a month (`resolveIncomeAmountForMonth`)**:
  - *Monthly*: picks the `LocalIncomeAmounts` row with the latest `effectiveFrom <= payday(M)`. Raises dated in the future never alter past months.
  - *One-time*: returns its single `LocalIncomeAmounts` row in the month of `receivedOn`.
- **Landed vs expected (`resolveIncomeStatusForMonth`)**:
  - Explicit `LocalIncomeReceipts` row for `(incomeId, month)` wins (`landed`, `expected`, or `skipped`).
  - Otherwise: monthly `'auto'` is `landed` when `today >= payday(M)` and `expected` before `payday(M)`; monthly `'manual'` stays `expected` until ticked; one-time income with `receivedOn > today` is `expected` and `landed` on/after `receivedOn`.

---

## 3. Writing, Sync & Mixed-Build Behaviour

- **Writes & Undo (`IncomeController`)**: Supports `addMonthlyIncome`, `addOneTimeIncome`, `editMonthlyIncome` (writes a new `LocalIncomeAmounts` row dated from `newAmountFrom` and never edits older rows), `editOneTimeIncome` (maintains strictly one `LocalIncomeAmounts` row), `stopIncome`, `deleteOneTimeIncome` (with `LocalDeletedTombstones` + `PendingDeleteKind.income` deferred Undo), and `markIncomeLanded` / `markIncomeExpected` / `markIncomeSkipped`, each returning a one-call `.undo()`.
- **Sync & Relay**: Events `income_created`, `income_updated`, `income_deleted`, `income_amount_deleted`, `income_receipt_updated`, and `income_receipt_deleted` sync end-to-end encrypted via `LocalOutboxEvents`, `LocalAppliedEvents`, and `LocalDeletedTombstones` with whole-second LWW + deterministic author tie-breaking. `SyncEngineImpl.reconcileUnprojectedIncomeEvents` replays any `income_*` events skipped while a phone was on `v14`. Unapplied relay migration: [`supabase/migrations/20261127000000_v3_income_events.sql`](../supabase/migrations/20261127000000_v3_income_events.sql).

---

## 4. Backup Boundary (`v15` vs `v14`)

- `BackupSnapshotService` exports and restores all 24 Drift tables (`schemaVersion: 15`) plus `cove_custom_income_categories_v1` in `FlutterSecureStorage` and wakes reactive streams.
- When a **`v15` backup meets a `v14` build**, `BackupSnapshotService.restore` rejects `payloadSchema > db.schemaVersion` (`15 > 14`) before opening a SQLite transaction with `BackupFormatException('This backup was made by a newer version of Cove. Update the app to restore it.')`, leaving the `v14` database untouched.

---

## 5. Privacy Note (`visibility: 'amount' | 'total'`)

- `visibility == 'total'` (`"Ancy sees: Only the total"`) is a **UI display preference**, **not a security boundary**. Every income record and amount syncs in full to the partner's encrypted local SQLite database so offline household totals (`Income this month`, `Money left`, `No job yet`, and Monthly reports) work on both phones.
- **Cost of a stronger design (not built)**:
  1. *Local-only rows + synced monthly summary bucket*: Requires the earner's phone to come online every month to publish payday/raise totals (breaking offline accuracy on the partner's phone if the earner's phone is offline on the 1st), prevents full household recovery from the partner's backup, and *still* reveals a single hidden salary arithmetically via `householdTotal - partnerOwnIncome`.
  2. *Homomorphic / server-computed sums*: Breaks offline-first operation and/or the zero-knowledge blind relay, while still leaking `total - partnerPay` in any two-person household unless household totals themselves are also hidden.

---

## 6. Pluggable Sources, Money Split, Pay-Plan & Keypad Maths (`V3.3b`, `lib/v3/money/`)

- **Source interfaces (`money_sources.dart`)**:
  - `MoneyBillsSource` (`billsForMonth` -> `total`, `left`, `nextBill`, `billCount`, `nextUpcomingDueDate`) and `MoneyLoansSource` (`loansForMonth` -> `emisPerMonth`, `emisLeft`, `loanFreeDate`, `activeLoanCount`, `remainingBalance`, `totalBalance`) wrap `computeV3BillsWidgetData` and `computeV3ActiveLoansSummary` from [`lib/v3/home/v3_home_data.dart`](../lib/v3/home/v3_home_data.dart) so Home and Money share one source of truth until Phase 4 swaps in dedicated Bills and Loans tables.
  - `MoneySavingsSource` defaults to `ZeroMoneySavingsSource` (`savedThisMonth: 0`, `savedSoFar: 0`, `hasData: false`) until Phase 6 replaces `v3MoneySavingsSourceProvider` with real SIPs, goals, and holdings.
- **Monthly income & visibility view model (`computeMonthIncomeFigures`)**:
  - `incomeThisMonth` sums **landed** incomes only; `regularPay` sums active non-skipped monthly salaries; `countLine` produces `"2 salaries · 1 freelance job"`, `"1 on the way"`, `"Nothing in yet"`, etc.
  - When `!isViewer && visibility == 'total'`, `WhoEarnsWhat` withholds the other person's rupee amounts and share (`partner.visibleLandedAmount == null`, `partner.visibleRegularPay == null`, `partner.visibleLandedSharePercent == null`, `partner.visibleRegularPaySharePercent == null`) while **never** hiding `totalLanded` or `totalRegularPay`. On per-row `IncomeMonthItem`, `visibleAmount` is `null` and `shareOnlyLabel` (`'35%'`) is exposed for `V3.3d`'s `"WHERE IT CAME FROM"` list.
- **Payday (`computePayday`)**:
  - Both on the same soonest salary date -> `"Payday in"`; one person sooner -> `"Your pay in"` or `"<Name>’s pay in"`; no active salary -> `"Expected in"` the next expected one-time money, else `"Next money · Add a date"`. Clamps `29..31` to real month ends (`28`/`29` Feb, `30` Apr).
- **Money overview split (`computeMoneyOverviewSplit`)**:
  - Left-to-right slices `[Left, Saved, Others, Loans, Bills]` (`Saved` omitted from `visibleSlices` while `!hasSavedData`). `Left = incomeLanded − saved − others − loans − bills` (negative allowed, formatted with `U+2212` `−` via `V3.0b`). `Expenses = others + loans + bills` (savings excluded), with `largestRemainderShares` summing to `100%`.
- **Pay plan (`computePayPlan`) & Add keypad (`computeMoneyLeft`, `computePendingMoneyLeftPair`)**:
  - Allocates `regularPay` across `Bills`, `Loans`, current-month `Spend budget` (`V3.2a`), `Savings`, and `No job yet = max(0, regularPay − plannedTotal)`, exposing positive `overshoot` separately when `plannedTotal > regularPay` and computing `"30% of pay"` via `largestRemainderShares`.
  - `v3KeypadMoneyLeftProvider` and `v3KeypadMoneyLeftPairProvider` compute `incomeLanded − bills − emis − savings − spendsSoFar` and `"₹2,07,363 → ₹2,06,521"`, remaining unwired from `lib/v3/add/` until `V3.3h` switches them on.
- **Fixtures (`money_fixtures.dart`)**: `V3MoneyFixtures` ships all five canonical states (`today`, `dayOne`, `missedPayment`, `overBudget`, `monthEnd`) plus five edge cases (`noIncomeAtAll`, `oneSalaryOnly`, `raiseFromDate`, `oneTimeIncomeOnly`, `incomeBelowBills`).

---

## 7. Add & Edit Income Sheets (`V3.3c`, `lib/v3/income/`)

- **Entry points (`v3_income_sheets.dart`)**:
  - `openAddIncome(BuildContext context, {String kind = IncomeKind.monthly, DateTime? initialDate, String? initialCategory})` opens `V3AddIncomeSheet`.
  - `openEditIncome(BuildContext context, String id, {DateTime? now})` resolves the stored `IncomeRecord` by `id` from `v3IncomeRecordsProvider` (falling back to SQLite `watchIncomesByHome` when cold) and dispatches to `V3EditSalarySheet` (`kind == 'monthly'`) or `V3EditOneTimeIncomeSheet` (`kind == 'one_time'`).
  - The `+` picker (`V3AddPickerSheet`) intentionally remains fixed at `Spend / Saving / Plan / To-do`; `V3.3d` (Income page) and `V3.3e` (Money overview / Day one) invoke `openAddIncome` and `openEditIncome`.
- **Add sheet (`V3AddIncomeSheet`, Figma `486:12310` & `486:12412`)**:
  - Built inside `V3Sheet` (`24dp` top squircle, `36×4dp` drag handle) with the top-right `"Every month / One-time"` segmented control (`V3IncomeKindSwitch`).
  - *Every month*: `"New income"` / `"Add it once. Cove does the rest."`, `NAME` (defaults to the selected category when left blank or untouched on category switch), `CATEGORY` chips (`Salary`, `Freelance`, `Rent received`, `Bonus`, `Interest`, `Gift`, plus inline `"+ New"` adding a custom category to `v3CustomIncomeCategoriesProvider`), `FROM`, `EVERY MONTH` Indian-grouped amount (`V3IndianAmountInputFormatter` + `formatCoveAmount`), `"Comes in on"` (`1..31` day-of-month picker `"1st of every month"`), `"HOW IT’S MARKED"` (`Auto, on the day` / `I’ll tick it`), `"Whose"` (`You` / `<Partner>`, default `You`), `"Starts"`, `"<Partner> sees"` (`The amount` / `Only the total`, dynamically substituting the partner's real profile name) + live helper line, `"OPTIONAL"` / `"Note: Add"`, and `"Save income"`.
  - *One-time*: `"One-time income"` / `"Freelance, a bonus, rent: add it any day."`, `NAME`, `CATEGORY`, `FROM`, `AMOUNT`, `"Came in on"` (switching to `"Comes in on"` when a future date `> today` is picked), `"Whose"`, `"OPTIONAL"` / `"Note: Add"`, and `"Save income"`.
- **Edit salary (`V3EditSalarySheet`, Figma `486:12515` & `486:13026`)**:
  - Carries all monthly fields plus `"New amount from"` (defaulting to the next payday formatted as `"Sun 1 Nov · next payday"`) and the real-data helper line `"<Month> stays ₹<compactAmount>. Past months keep their income."` (`formatCoveAmount(previousAmount, compact: true, symbol: '₹')`).
  - Changing the amount writes a new `LocalIncomeAmounts` row dated at `newAmountFrom` via `IncomeController.editMonthlyIncome`, keeping earlier months on their historical pay.
  - `"Stop this salary"` presents `V3StopSalaryConfirmSheet` (`"Stop this salary?"`, `"Past months keep their income. You can undo right after."`, `"Stop salary"` / `"Keep it"`), calls `IncomeController.stopIncome`, and shows a `3.2 s` `V3Toast` with `Undo`.
- **Edit one-time income (`V3EditOneTimeIncomeSheet`, Figma `486:13195`)**:
  - Shows `"<WHO> · <D MON>"` top-right, the income's real `name` as title, real-data subtitle `"<Category> from <source>. Change it, or delete it if it didn’t come in."` (or `"<Category>. Change it, or delete it if it didn’t come in."` when `source` is blank), `AMOUNT`, `"Came in on"`, `"Save changes"`, and `"Delete this income"` (routing through `IncomeController.deleteOneTimeIncome` -> `PendingDeleteService.scheduleDelete` + `LocalDeletedTombstones` on expiry, with a `3.2 s` `V3Toast` `Undo`).
- **Validation & Deferred Sections**:
  - Requires `amount > 0` and monthly `dayOfMonth` strictly in `1..31`; optional `name` falls back to `category`; closing any sheet with unsaved user edits presents `V3DiscardConfirmSheet` (`"Discard this?"`); every save, stop, and delete shows a `3.2 s` `V3Toast` with `Undo`.
  - Explicitly omitted until later phases (and asserted absent in `test/v3/v3_income_sheets_test.dart`): `"Goes into"` and `"+ Add account"` (Phase 5), `"Put some aside? · Optional"` and goal chips (Phase 6), and the raise SIP offer card (`"Your pay goes up ... Put half ... into a SIP"`, Phase 6).

---

## 8. Income Page & Day One (`V3.3d`, `lib/v3/income/v3_income_page.dart`)

- **Navigation & Pre-`V3.3e` Entry Points**:
  - `V3IncomePage.push(context)` pushes `V3IncomePage` via `CupertinoPageRoute` while keeping `V3Nav` (`V3NavPlace.money` active) and the detached `burnt` `+` button (`V3AddFlow.show`) in place.
  - `V3Shell` continues opening `V3SpendsPage` on `V3NavPlace.money` until `V3.3e` ships the Money overview. Until then, `V3IncomePage` is reached from Day-one step `01` (`"Add your income"`) on `V3SpendsPage` and from debug-only `V3DebugIncome.pushIfDebug` entries (`V3SpendsPage.debugIncomeEntryKey` long-press and `V3GalleryScreen.openIncomePageButtonKey`, both hard no-ops when `kDebugMode` / `isDebugOverride` is `false`).
- **Populated Income View (`Figma 486:12890`)**:
  - **Header**: `"Income"` (`32dp` Urbanist Bold) + `40×40dp` white circle `+` button (`48×48dp` target, opens `openAddIncome(kind: IncomeKind.monthly)`).
  - **`"THIS MONTH"` hero (`486:12897`)**: Two `1dp` `V3Colors.ghost` top rules (`213 : 120` split with `20dp` gap), `"THIS MONTH"` (or `"<MONTH>"` uppercase when viewing a completed past month such as `Month end`), `42dp` Regular `SpaceMonoCove` hero via `CoveAmount`, `countLine`, and right-aligned `"PAYDAY IN"` / `"YOUR PAY IN"` / `"<NAME>’S PAY IN"` / `"EXPECTED IN"` / `"NEXT MONEY"` readout from `v3PaydayProvider`.
  - **`"WHERE IT CAME FROM"` (`486:12905`) & `"ON THE WAY"`**: One `V3Row` per landed income (`"<Name> · <Who>"`, `"<d Mon> · <Source> · Every month"` or `"<d Mon> · <Category> · One-time"`, right-aligned mono amount). Tapping opens `openEditIncome(context, id)`. When `!isViewer && visibility == 'total'`, the row displays `shareOnlyLabel` (`'35%'`) in `V3Colors.graphite` `SpaceMonoCove` (`V3Text.monoAmount`), keeps household totals (`THIS MONTH` and `WHERE THE PAY GOES`) intact, and disables tap-to-edit so the withheld rupee figure cannot be inspected through the edit sheet.
  - **`"WHERE THE PAY GOES"` (`486:12926`)**: Shows `"₹5.1L salaries a month"` and `V3SplitBars` from `PayPlan.toIncomePageSplitBarItems()`. While `MoneySavingsSource.hasData` is `false` (until Phase 6), the `Savings` bar row is omitted and the staircase closes up (`4` rows, `166dp` height). When `payPlan.isOverPay` (`overshoot > 0`), `"No job yet"` displays `−₹<overshoot>` (`U+2212` minus) in `V3Colors.burnt` with **no** invented prose line beneath the bars (since neither Figma nor the handoff authors an overshoot sentence here). `"Give it a job"` (`burnt` primary) appears only when `v3HasSavingsGoalsProvider` is `true` and `payPlan.hasUnplannedPay`; until Phase 6 supplies goals, `"Change budget"` (opening `V3BudgetSetupSheet` from `V3.2k`) is the sole button and uses the `burnt` primary pill (switching to white `V3Button.secondary` once `"Give it a job"` is shown).
- **Day-One View (`Figma 486:35726`)**:
  - Shown when `v3FilteredIncomesProvider` is empty: `"Income"` header (no `+` button), `"Your pay plans the month"`, `"A fixed salary or money that varies. Cove plans around both."`, `"START HERE"`, and three white `r14` cards with `48×48dp` `mist` `r12` `V3Icons` line-icon plates: `01` `"Add your income"` (tappable -> `openAddIncome(kind: IncomeKind.monthly)`), `02` `"<Partner> adds hers"` / `"From her phone, once she joins."` (explicitly non-tappable per `V3.3d` item 6), and `03` `"Add one-time money"` (tappable -> `openAddIncome(kind: IncomeKind.oneTime)`). The `140×140dp` `Illustration · income` slot (`486:35738`) and isometric `icon1/income` art (`486:35753`, `486:35767`) are omitted until Phase 9 artwork lands.

---

## 5. Money Overview & Spends Hand-off (`V3.3e`, `lib/v3/money/v3_money_page.dart`)

- **Shell Destination & Spends Hand-off**:
  - When `v3ShellProvider` is `true`, `V3NavPlace.money` in `V3Shell` renders `V3MoneyPage`.
  - `V3SpendsPage` remains a full page inside Money (`V3SpendsPage.push`), opened by tapping `"EXPENSES"`, tapping `"LEFT TO SPEND"`, or deep-linking to `'expenses'` (`openV3Expenses`, `cove://widget/ledger`, `V3AddFlow` `"View"`). Tapping `Money` in `V3Nav` from `V3SpendsPage` or `V3IncomePage` resets `v3SelectedSpendMonthProvider` to the current month and pops back to `V3MoneyPage`.
- **Phase 6 Savings Gating**:
  - While `v3MoneySavingsSourceProvider` returns `MoneySavingsSnapshot.noData()` (`hasData == false`), `V3MoneyPage` omits the `Saved` tier from the Income `V3SplitBars` staircase (closing it up to 4 tiers: `Left`, `Others`, `Loans`, `Bills`) and omits the `"SAVED SO FAR"` card from the `2×2` grid (reflowing cleanly to 3 cards). Once Phase 6 supplies a `MoneySavingsSource` with `hasData == true`, both the `Saved` bar and `"SAVED SO FAR"` card appear automatically without UI changes.
- **Home & Money Provider Sharing**:
  - On the current calendar month, the status cards read `v3SpentWidgetDataProvider`, `v3BillsWidgetDataProvider`, and `v3LoanFreeWidgetDataProvider` directly so every figure on Money overview matches Home by construction.
- **Day-One Progressive Row Hiding & Phase 4 Bridge**:
  - When income, bills, and loans do not all have data yet (and no day-to-day spends exist), `V3MoneyPage` shows the Day-one onboarding (`486:35677`) with zero illustration artwork: `01` `"Add your income"` (`openAddIncome(kind: IncomeKind.monthly)`), `02` `"Add your bills"` (`AddFlow.show(..., kind: AddKind.commitment, presetMonthly: true)`), and `03` `"Add your loans"` (`AddFlow.show(..., kind: AddKind.commitment, presetEmi: true)`). Each row hides immediately as its data appears; when all three have data, `V3MoneyPage` transitions to the normal overview.

---

## 10. Monthly Report Maths, Money Date & Pay Allocations (`V3.3f`, `Schema v16`, `lib/v3/reports/`)

- **Schema v16 (`schemaVersion = 16`, Additive)**:
  1. **`LocalMoneyDateMarks` (`local_money_date_marks`, PK `(home_id, month, user_id)`)**:
     - `home_id`, `month` (`'YYYY-MM'`), `user_id`, `seen_at` (`DateTime`). Each person in the home marks a completed month's report seen independently (`"Money date"`).
  2. **`LocalPayAllocations` (`local_pay_allocations`, PK `id`, index `idx_local_pay_allocations_home` on `home_id`)**:
     - `id`, `home_id`, `month` (`'YYYY-MM'`), `goal_ref` (nullable text until Phase 6 gives goals IDs), `label`, `amount_per_month` (`REAL`), `status` (`'active' | 'ended'`), `created_at`, `created_by`, plus nullable `updated_at` / `updated_by` for whole-second LWW sync.
     - Active allocations (`status == 'active' && allocation.month <= targetMonth`) are summed by `computeExtraAllocatedForMonth` (`v3ExtraAllocatedForMonthProvider`) and fed into `v3PayPlanForMonthProvider` -> `computePayPlan(extraAllocatedPerMonth: ...)`, reducing `No job yet` and adding to `Savings` (`V3.3h` writes rows from `"Give it a job"`).
- **Sync, Relay & Backup (`v16` vs `v15`/`v14`)**:
  - Synced end-to-end encrypted via `money_date_mark_updated`, `money_date_mark_deleted`, `pay_allocation_created`, `pay_allocation_updated`, and `pay_allocation_deleted` (`LocalOutboxEvents`, `LocalAppliedEvents`, `LocalDeletedTombstones`, silent push in `notify-partner` and `composeNotification`, `SyncEngineImpl.reconcileUnprojectedV16ReportEvents` catch-up, and unapplied relay migration [`supabase/migrations/20261128000000_v3_reports_and_allocations_events.sql`](../supabase/migrations/20261128000000_v3_reports_and_allocations_events.sql)).
  - Included automatically in `BackupSnapshotService` (`schemaVersion: 16`, 26 tables). Restoring a `v16` backup onto a `v15` or `v14` build is rejected cleanly before opening a transaction (`BackupFormatException('This backup was made by a newer version of Cove. Update the app to restore it.')`).
- **Pure Report Model (`reportFor(month)`, Never Stored)**:
  - Computed on the fly in [`lib/v3/reports/report_maths.dart`](../lib/v3/reports/report_maths.dart) (`v3ReportForMonthProvider`) from `V3.2b` spend maths, `V3.3b` income/bills/loans/savings sources, and `V3.2a` `resolveBudgetForMonth`:
    - *Header*: `stampLabel` (`'1 NOV 2026'`), `title` (`'October'`), `spent`, `budget`, over/under budget status line, difference against the previous month (`"₹6,160 more than September"`, omitted when no previous month has data), and two-part budget bar split.
    - *What moved*: `Loans left` (down is good), `Saved` (up is good; quiet `₹0` with no delta arrow until Phase 6 supplies data), and `Spent` (compact `CoveAmount` + budget-relative over/under status so the header's month-over-month line is never duplicated, falling back to month-over-month spend change when unbudgeted).
    - *Income and expenses*: `income`, `expenses` (`spends + bills + loans`), `saved`, 3-part largest-remainder bar, and `"Left ₹1,93,443 · 35%"`.
    - *Who spent*: per-person rupee total, largest-remainder `%`, and spend count.
    - *Where it went*: category count, biggest category with share, spend count, and top two repeating merchant/spend titles (`"<A> and <B> most"`, omitted when no title appears `>= 2` times), followed by all remaining categories strictly sorted by amount descending (canonical-8 ordering does not reorder a report).
    - *Biggest spends*: top three spends with share of all spends — **no** `"Worth it?"` chips and **no** `"Next month’s budget idea uses your answers."` line (POA decision 9).
    - *Category budgets*: `"Over budget"` (`"<N> categories"`, ordered by overage descending) when any budgeted category went over, or `"Budgets"` (`"All <N> held"`, top 3 tightest remaining margins) when every budgeted category held.
    - *Next-month suggestion (`"FOR <NEXT MONTH>"`, **inferred**)*: Neither `01-spec/` nor a clean formula in `03-prototype/src/spends.js` (`Math.ceil(sp * 0.76 / 500) * 500` ignores `budget` and suggests lowering budgets for `< 31.6%` overruns) specifies the rule cleanly, so `reportFor` uses the **inferred** rule from `PROMPTS-V3-PHASE3.md`: pick the budgeted category with the highest `spent / budget` ratio strictly `> 1.25` and suggest `roundHalfUp(((budget + spent) / 2) / 500) * 500` (`isRuleInferred: true`).
    - *Left-over card*: returns `leftOverAmount = max(0, budget - spent)` when the month held; `leftOverCard.isVisible` is gated on `hasGoals` (`v3HasSavingsGoalsProvider`, `false` until Phase 6).
    - *Money date*: per-person seen status (`"You"`, `"<Partner>: Not yet"`).
- **Auto-Open Once (`reportToOpenOnce`)**:
  - On or after the 1st of a month, returns the month that just ended (`previousMonthKey(todayMonth)`) if it had household activity and the current person has neither marked it seen in `LocalMoneyDateMarks` nor dismissed it (`"Later"`, `v3ReportDismissedLaterMonthsProvider`). Past reports always remain reachable from the month picker (`reachableReportMonths`).

---

## 11. Monthly Report Sheet & Month-End Entry Points (`V3.3g`, `lib/v3/reports/v3_month_report_sheet.dart`)

- **Tall Report Sheet (`V3MonthReportSheet`, Figma `486:14738` & `486:15058`)**:
  - Built inside `V3Sheet` (`24dp` top squircle, `36×4dp` drag handle) from `v3ReportForMonthProvider(month)`, rendering every section in strict visual and `OrdinalSortKey` screen-reader order:
    1. Top bar (`48dp` isometric `V3PrimaryIconKey.report` + right date stamp) and `<Month> report` title (`32dp` Bold).
    2. Hero (`SPENT IN <MONTH>`, `BUDGET ₹...`, hero `CoveAmount`, burnt `"over budget"` / green `"under budget"` line, previous-month comparison line, 2-part `10dp` bar).
    3. `"What moved"` (`LOANS LEFT`, `SAVED`, `SPENT` three-column strip, stacking cleanly above `1.35x` text scale or `< 260dp`).
    4. `"Income and expenses"` (`Income`, `Expenses`, `Saved` rows + 3-part bar + `Expenses X%`, `Saved Y%`, `Left ₹... · Z%`).
    5. `"Who spent"` (`V3.2f` two white `V3WidgetCard`s with `28dp` avatar, `%` share, rupee figure, and spend count).
    6. `"Where it went"` (`MOST WENT TO` biggest category block + `THEN` amount-sorted coloured bars using Reference category mark colours and neutral `V3Colors.midMark` for unmapped categories).
    7. `"Biggest spends"` (`01`, `02`, `03` numbered rows — **no** `"Worth it?"` chips or prompt line, POA decision 9).
    8. `"Over budget"` or `"Budgets"` (`All N held`) per-category 2-part bars.
    9. `"FOR <NEXT MONTH>"` suggestion card (`"Set <Month> budget"` opening `V3BudgetSetupSheet` prefilled with `suggestedTotalBudget` / `suggestedCategories`, and `"Keep it as is"` persisting dismissal per `(homeId, month)` in `v3DismissedReportSuggestionMonthsProvider`). The left-over `"Put it in"` card (`486:15359`) stays omitted until Phase 6 goals ship.
    10. `"Money date"` (`"Ten minutes, both of you"`, `You` & partner avatars with `"Not yet"` or green tick `"Seen"`, and white `"Mark as seen"` button writing `LocalMoneyDateMarks` via `MoneyDateController.markSeen`, showing a `3.2s` `V3Toast` + `Undo`).
- **Auto-Open Coordination (`V3MonthReportAutoOpenGate`)**:
  - Coordinated in `V3Shell` after `V3BudgetHeldCelebrationGate`: never opens on top of an open modal sheet or the `+` Add flow (`V3Sheet.hasOpenModalSheet` / `_hasTopPopupRoute`), and when a month held its budget, `V3BudgetHeldCelebrationPage` opens first and `V3MonthReportSheet` opens when the celebration is dismissed.
  - Dismissing without tapping `"Mark as seen"` records `"Later"` per `(homeId, userId)` so it never auto-reopens for that person while keeping partner auto-open, the suggestion card, and the Spends report link intact.
- **Month Picker & Spends Month-End Entry Points**:
  - `V3SpendsMonthPickerSheet` (`V3.2j`) adds a `"Report"` trailing action on each completed month (`!isCurrentMonth`) opening `V3MonthReportSheet` without altering row-tap month selection.
  - `V3SpendsPage` (`V3.2f` Month end state) renders the `"<Month> report is ready"` foot link during the month-end window while the viewer has not marked the ended month's report seen, opening `V3MonthReportSheet.show`.

---

## 12. Give It a Job, Home States, Money Left & Notifications (`V3.3h`)

- **Give It a Job Sheet (`V3GiveItAJobSheet`, Figma `486:12632`, `lib/v3/income/v3_give_it_a_job_sheet.dart`)**:
  - Reads `v3PayPlanForMonthProvider(month)` (`V3.3b` + `V3.3f` `LocalPayAllocations`) and `v3SavingsGoalsProvider` (stubbed empty until Phase 6):
    - Header `"PAYDAY · <D MON>"` from the household's real payday in that month, `"Give it a job"`, and `"₹<compact> came in. Savings go first, then the rest."`.
    - Breakdown rows (`01..03` while `v3MoneySavingsSourceProvider` reports `!hasSavingsData`, omitting `Savings` until Phase 6; `01..04` once Phase 6 savings/goals land): `Savings` (`"<N> SIPs · <M> goals"`), `Loans` (`"<N> EMIs"`), `Bills` (`"<N> bills"`), and `Spend budget` (`"₹<compact> a day"` divided by real month length).
    - `"NO JOB YET"` + `"<N>% OF PAY"`, hero `CoveAmount`, green `V3TickBar` (`allocated / noJobYet`), goal chips from `v3SavingsGoalsProvider` (plus `"Leave in buffer"`), `"HOW MUCH, EVERY MONTH"` preset chips (`₹25K`, `₹50K`, `₹1L` filtered to `<= noJobYet`, falling back to `noJobYet` when smaller than `₹25K`), live goal completion projection (`"<Goal> is done in about <N> months."` from `ceil(remaining / monthlyTotal)`), `burnt` `"Give ₹<compact> a job"` writing a `LocalPayAllocations` row via `PayAllocationsController.addAllocation` with a `3.2 s` `V3Toast` + `Undo` (`PendingDeleteKind.payAllocation`), and quiet `"Not now"`.
  - **Phase 6 Gate**: Both entry points (`V3IncomePage`'s `"Give it a job"` button and Home's `V3PaydayGiveItAJobCard`) are gated on `v3HasSavingsGoalsProvider` (`v3SavingsGoalsProvider.isNotEmpty`), which returns `false` until Phase 6 ships goals.
- **Home Completion (`lib/v3/home/`)**:
  - **Single-Card Priority (`v3HomeStateCardProvider`)**: Strict priority `missedPayment` → `monthReportReady` (`V3MonthReportReadyCard`, `486:11757`, `"Open the report"` per Figma `486:11765` & `"Later"`, hidden once marked seen in `LocalMoneyDateMarks` or dismissed) → `paydayGiveItAJob` (`V3PaydayGiveItAJobCard`, `486:11826`, gated on `v3HasSavingsGoalsProvider && noJobYet > 0`, hidden once allocated or dismissed).
  - **Headline (`home_headline.dart`)**: `HomeSignals` incorporates real unseen report availability (`hasUnseenMonthReport`), payday (`isPaydayToday`), `noJobYetAmount`, and Day-one onboarding (`isDayOneOnboarding`), producing `"Payday! A fresh month."` / `"Plan it together today."` on payday and `"Welcome home, <Name>."` / `"Let’s set up money first."` on Day one.
  - **Day-One Home (`V3HomeDayOneBody`, `486:35617`)**: Renders `"Three steps, in any order."`, `"START HERE"`, `"Add your income"` (`openAddIncome`), `"Invite <Partner>"` (`openV3PairingInvite`), `"Add your first plan"` (`V3AddFlow.show(..., initialType: V3AddType.plan)`), and `"You add everything yourself. Cove never reads your bank, SMS or email."` using `V3Icons` line icons in `mist` `r12` plates (omitting illustration slots until Phase 9). Each step card drops independently as its data arrives.
- **Money Left & From Your Pay Switched On**:
  - `V3AddSpendStep1Sheet` (`486:15469`) renders `"Money left"` (`"₹<before> → ₹<after>"` via `v3KeypadMoneyLeftPairProvider`, with negative `after` in `burnt`) whenever `hasIncome` is `true`, and hides it cleanly when the home has no income.
  - `V3BudgetSetupSheet` (`486:14304`) renders `"FROM YOUR PAY"` (`Pay`, `Bills & loans`, `Savings` when `hasSavingsData`, and `Left for spends & buffer` updated live as the budget draft changes) whenever `payPlan.hasRegularPay` is `true`, and hides it when no regular pay exists.
- **Calm Notifications (`lib/features/notifications/`)**:
  - `'month_report_ready'`: `"<Month>'s report is ready. Ten minutes, both of you."` (`NotificationModule.home`, delivered to **both** people on the 1st).
  - `'payday_give_it_a_job'`: `"Payday! Give ₹<compact> a job."` (`NotificationModule.home`, delivered to **both** people on payday **only** when `shouldSendPaydayGiveItAJobNotification(hasGoals: ..., noJobYetAmount: ...)` is `true`). Both schedule through `NotificationPipeline.scheduleLocalReminder` with `CoveTokens.light.accentFill` (calm terracotta, no red).

## 13. Paid for the same month or the month after (`V3.10c`, schema v22)

**Decision (Saba, finding 4).** The pay day is the day the money arrives. A monthly income also says which month's budget it belongs to: `same_month` (default, the behaviour before v22) or `next_month` (the credit on the pay day of month M counts for M+1). One-time incomes always count for the month they arrive in.

**One rule.** `incomeCreditMonthFor(income, month)` maps a budget month to the calendar month whose credit counts for it. `resolveIncomeStatusForMonth` takes a budget month and calls it, so everything built on `computeMonthIncomeFigures` (Income, Money, Home, pay plan, Give it a job, savings, loans, bills, budget setup, reports, the next-month suggestion) follows without its own copy. Anything that shows money on the day it arrived (bank pages, payday countdown, Export) uses `resolveIncomeStatusForCreditMonth`, the unchanged pre-v22 resolver.

**Credit-month facts.** Pay day, `startsOn`, `stoppedOn`, the amount row (`effectiveFrom`) and the receipt row all belong to the credit month. A salary started 15 Nov with pay day 28 and `next_month` first counts for December; one stopped 10 Dec keeps December (28 Nov) and has no January. The 31 rule clamps in the credit month (March counts 28 Feb).

**Changing it later.** `paid_for_from` is the first budget month the stored value applies to; earlier months use the other value. Editing the choice sets it to the current month, so past months never change. Switching same to next in December counts the 28 Nov salary in both November (history, as it was) and December. Switching back within the same month clears it. Only the latest change is remembered: a second change in a later month moves `paid_for_from` and months before the first change then read with the other value (accepted; rare).

**Sync and older phones.** `paid_for` / `paid_for_from` ride on `income_created` / `income_updated`. A payload without them keeps the stored values, so a v21 phone editing a salary does not reset it. A v21 phone ignores both keys and keeps counting the salary in the month it arrives until it updates.

**Words (NO-FRAME, for Ancy).** Row "PAID FOR" with "The same month" / "The month after"; helper "Pay day 28 Dec, paid for January."; Income page line "Paid for the month after"; reminder "Payday! Give ₹1.6L a job for January.".

## 14. An edit never hides an income, and the repair (`V3.11b`, finding 19)

**Cause (reproduced).** On beta 2, moving "Comes in on" to a day before the Starts from day moved the first month's pay day before `startsOn`, and the active rule (a pay day strictly before `startsOn` is inactive) dropped that month. With Starts from in the current month, the salary vanished from this month's Income, Money, Home and the report; with a past start, a month that had counted vanished from history. The amount, "New amount from" and "Paid for" never drop a credit (a "Paid for" change moves a credit to another budget month by the `V3.10c` rule; that is not hiding). The event goes out and is applied the same way on both phones: given the same events, both phones hold identical rows.

**Rule.** `monthsHiddenByMonthlyIncomeEdit(before, after)` compares calendar (credit) months: a month whose credit counted before must still count, and every active month must resolve an amount row. `IncomeController.editMonthlyIncome` throws `IncomeEditHidesMonthsException` and writes nothing; Edit salary shows the line under "Comes in on" and keeps Save off. The amount rule and "never rewrite an older row" are unchanged. Received events are applied as sent (refusing them would make the phones disagree).

**Repair.** `repairHiddenMonthlyIncomes` (`lib/v3/income/income_repair.dart`) runs once per home on the first start of beta 3 (`SyncEngineImpl.repairHiddenIncomesOnce`, after income events are caught up; pref `cove_v3_11b_income_repair_done_<home>`). For each monthly income whose first month does not count, it looks in the income's history (this phone's outbox plus the relay's income events, which is what the other phone received) for the latest earlier version whose first month counted, and sends one `income_updated` that puts back that version's day of month and Starts from. Nothing else changes; nothing is deleted; an amount row is added only if the first month would still have none. It is stamped one second after the hidden version, so it replaces the hidden copy everywhere but any later edit from either phone still wins. With no earlier version it leaves the income alone (it may be a salary set up to start after its pay day). One log line, counts only: `[IncomeRepair] v3.11b checked=N hidden=N repaired=N no_history=N`.

**Words (NO-FRAME, PROPOSED, for Ancy).** "With pay on the 1st, December would no longer count. Pick the 20th or later." and, for any other cause, "December would no longer count, so this can’t be saved."

## 15. Edit the start date, and delete a monthly income completely (`V3.11c`, findings 18 and 20)

**Start date.** Edit salary has a "Starts" row with the Add sheet's "Starts on" picker. A new start is a normal edit (`income_updated` with `starts_on`, a toast, Undo).
- *Earlier:* if no amount row is dated on or before the new start, one row is written at the new start with the amount of the earliest row, so the new early months count at the amount that was in effect first. Later rows are never touched.
- *Later:* the months before the new start stop counting on Income, Money, Home and the report. Amount rows stay as they are (unused). Stored marks (`landed`, `skipped`, `expected`) in the credit months that stop counting are deleted with `income_receipt_deleted`, because a `landed` mark otherwise keeps its month counting. A rule-6 confirm ("Change the start date?") asks first.
- The first payday rule (a payday strictly before `startsOn` is inactive) and "Paid for" are unchanged; the months named are budget months, so a `next_month` salary names the month its credit counts for.
- The `V3.11b` check reads the income as if it had always started on the new date, so a start move is allowed to drop months but a day change still may not hide the new first month.
- A start on or after `stoppedOn` is refused (`IncomeStartAfterStopException`); the sheet says so and keeps Save off.
- Undo restores `startsOn`, tombstones the added start row (`income_amount_deleted`) and re-sends the removed marks.

**Delete completely.** "Delete this salary" ("Delete this income" when the category is not Salary) sits under "Stop this salary", which is unchanged. After a rule-6 confirm, `IncomeController.deleteMonthlyIncome` sends `income_deleted`: the income, every amount row and every mark go from both phones and `income:<id>` is tombstoned. Income, Money, Reports and Home recompute, so past-month totals drop the amount. Undo re-sends `income_created` with every amount row, every mark and the goal and account links.

**What a delete leaves alone (decision).** Goals, saving entries, pay allocations ("Give it a job") and accounts it fed are not deleted or rewritten. They record money that has already moved; deleting the income should not change a goal's balance or its history. An account's page simply stops listing the income's credits, because those are read from the income records.

**The tombstone wins (decision).** For incomes: `income_deleted` always applies, even over a newer edit; `income_updated` and `income_receipt_updated` never bring back a tombstoned income, whatever their stamp; only `income_created` stamped at or after the delete (the Undo restore) clears the tombstone. Before this, a newer edit made on the other phone before the delete arrived brought the income back on the deleting phone without its amount rows, while the other phone kept it, so the two phones disagreed. A beta-2 phone still applies the old rule; mixed builds can only disagree in that same rare race, and agree once both run beta 3.

**Words (NO-FRAME, PROPOSED, for Ancy).** Under "Starts": "May and June will no longer count." / "April will start to count at ₹85K." / "No month changes." / "It stopped on 1 Mar, so it has to start before that." Confirm: "Change the start date?" "September and October have marks that will be removed with the month. You can undo right after." (Change it / Keep it). Delete: "Delete this salary?" "Salary and all its past records go from Money, reports and both phones. The months it counted in will change. You can undo right after." (Delete / Cancel). Toast: "Salary deleted".

## 16. Unplanned first, expected income, Skip this month, plan over the pay (`V3.16f`, entries 53, 69, 77)

**Income leads with Unplanned (692:14620).** Money already shows the month's income, so Income opens on a white top card instead of the THIS MONTH hero: "UNPLANNED · OCTOBER" with Payday in on the right, the unplanned part of the salaries in full and "/₹5,10,000", the line "Of the salaries, this has no plan yet. Plan it before it blends into the month. Savings first.", **Plan it** and **Change budget**. With nothing unplanned it reads "PLANNED · OCTOBER", the pay and "Every rupee of the salaries has a job.", no buttons. With no fixed salary it reads "THIS MONTH", what came in and the count line. The month total moves to Where it came from ("₹5,50,000 this month"; hidden when a partner's amount is withheld). The nudge, the tick line and the buttons under Where the pay goes are gone. Money keeps its Income row and repeats nothing.

**Words (entry 69).** "No job yet" is "Unplanned" everywhere (the staircase, the payday sheet's caps). The payday sheet's title and the buttons on Income and Home's payday card are **Plan it**; Home's line is "Plan it before it blends into the month. Savings first?". The sheet's save button keeps "Give ₹50K a job", the loans-paid-off card keeps "Give it a job" and the payday notification is unchanged (no frame changes them).

**Over the pay (decision, NO-FRAME on Income).** When savings + loans + bills + spend budget > pay, the Income card keeps the Unplanned title, shows the overshoot as a burnt hero with a true minus and the line "Trim a part, or let a SIP skip <Month>. Nothing moves till you pick.", and Plan it opens the plan even with no goals. The plan sheet shows the **Over by** card (692:32570) above Unplanned: a white card with a 1.5 burnt edge, a warning icon and "OVER BY ₹12,000" (words, not colour only), "The plan is ₹12,000 more than the pay." (NO-FRAME word: the frame says "came in", a banned phrase), "Trim a part, or let a SIP skip <Month>. Nothing moves till you pick.", **Skip a SIP** (only when a SIP of that month is still open) and **Trim the budget**.
- Skip a SIP opens a picker of the month's open SIPs ("Skip a SIP", "It skips <Month> only.", NO-FRAME words) and skips the one picked through `skipSavingInstalment`, the same write, reminder cancel, toast and Undo as Skip this month on Savings.
- Trim the budget opens Budget setup with the month's budget less the overshoot filled in; Budget setup saves with its own toast and Undo.

**How do you get paid? (692:15205).** A pop-up: INCOME, "How do you get paid?", "Cove plans the month around it.", **Fixed salary** ("Same amount, same day, every month") and **It varies** ("Freelance, business or gigs"). It opens from Income's +, Income's and Money's day-one first step and Home's day-one Add your income. Fixed salary opens New income (Every month); It varies opens One-time income with Expected picked. "Add expected money" on Income also opens with Expected.

**One-time, expected (692:15084).** STATUS chips **Came in** / **Expected**. Expected shows EXPECTED ON chips inside this month (prototype `expOpts`): In a week, In 2 weeks, Month end, each capped at the month end, later than today and not repeated; on the last day only Today. The line: "It counts once it lands. Till then, Money shows the date." Saving writes the picked date as `received_on`; a later one-time income already resolves as expected, so no schema change.

**Money on the way (692:15224).** ON THE WAY lists expected income with "Expected 28 Oct · Freelance" and the amount in mid, with "₹40,000 not counted yet". It joins the month's income on its date, or when **Got it** is tapped on its view (prototype `oneLanded`): `markIncomeLanded` for today, toast "₹40,000 is in" with Undo. Got it shows for anything on the way this month, a salary marked "I’ll tick it" too.

**Skip this month on a salary (692:15076, PROPOSED as V3.16a's bills).** The salary view shows **Skip this month** beside Close while the month is not skipped. It writes a `skipped` receipt for the month's credit month (`markIncomeSkipped`), toast "Skipped for October" with Undo. A skipped month is not in the pay (`regularPay`), the landed total or the plan; the salary comes back next month. Income lists it under "Skipped in October" with an Undo per row (NO-FRAME); that Undo sends `income_receipt_deleted` (`IncomeController.clearIncomeReceipt`) and toasts "Salary is back in October".

**Under the hood.** `MonthIncomeFigures.skippedItems`; `PayPlanSliceKind.noJobYet` labelled "Unplanned"; `V3HowDoYouGetPaidPopup`, `openHowDoYouGetPaid`, `buildExpectedOnOptions`, `V3AddIncomeSheet.initialExpected`, `openAddIncome(expected:)`; `V3GiveItAJobSheet.show` opens over the pay without goals. Schema stays v22.
