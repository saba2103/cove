# Cove v3 Commitments Architecture (`Schema v17`)

This document records the data model, migration back-fill rules, pure reading rules, unified v2/v3 write path, end-to-end encrypted sync compatibility, and `.covebackup` snapshot contracts introduced in Phase 4 (`V3.4a`).

---

## 1. Additive Drift Schema v17 (`app_database.dart`)

Phase 4 extends [`LocalSubscriptions`](../lib/sync/db/app_database.dart) in place with **20 nullable columns** rather than moving bills, subscriptions, or loans into separate parent tables, so v2 screens (`SubscriptionsScreen`, `EmiTrackerScreen`, `CommitmentDetailSheet`) and v3 screens read and write the exact same SQLite source of truth:

| Column | Type | Allowed values / meaning |
|---|---|---|
| `kind` | `TEXT NULL` | `'bill' \| 'subscription' \| 'loan'` (`NULL` on savings / SIP rows, which stay untouched until Phase 6) |
| `loan_type` | `TEXT NULL` | `'bank' \| 'card_emi' \| 'merchant_emi'` (only when `kind == 'loan'`) |
| `lender` | `TEXT NULL` | Bank, card issuer, or merchant/BNPL app (`HDFC Bank`, `Amex card`, `Pepperfry`, …) |
| `due_day` | `INTEGER NULL` | `1..31` (`31` / `lastDay: true` clamps to `28`/`29` in Feb and `30` in 30-day months) |
| `marked_how` | `TEXT NULL` | `'auto' \| 'manual'` (`card_emi` loans force `'manual'` since they ride on the card bill rather than bank auto-debit) |
| `who_pays` | `TEXT NULL` | `'you' \| 'ancy' \| 'both'` |
| `split_json` | `TEXT NULL` | Optional JSON `{"you":<num>,"ancy":<num>}` when `who_pays == 'both'` is unequal (e.g. `"Both, ₹750 each"` or custom split) |
| `remind_days_before` | `INTEGER NULL` | `0..7` |
| `first_emi_month` | `TEXT NULL` | Canonical `'YYYY-MM'` month of installment `#1` |
| `loan_amount` | `REAL NULL` | Principal borrowed (bank loans) |
| `interest_rate` | `REAL NULL` | Annual % interest rate |
| `interest_kind` | `TEXT NULL` | `'rate' \| 'no_cost'` |
| `bought_for` | `REAL NULL` | Purchase price on card / merchant EMIs |
| `loan_account_last4` | `TEXT NULL` | At most **4 digits** (`sanitizeLoanAccountLast4` rejects > 4 digits so full card/account numbers are never stored) |
| `order_number` | `TEXT NULL` | Optional merchant order reference |
| `last_checked_at` | `INTEGER NULL` | UTC timestamp for the `"Still using?"` check on subscriptions |
| `last_amount` | `REAL NULL` | Previous subscription amount populated automatically whenever a subscription's price changes |
| `account_ref` | `TEXT NULL` | Reserved `NULL` until Phase 5 Accounts & Cards |
| `closed_at` | `INTEGER NULL` | UTC timestamp when closed |
| `closed_how` | `TEXT NULL` | `'paid_off' \| 'early'` |

### `LocalCommitmentPayments` Table (`27th` Drift table)
Stores per-cycle payment state without mutating the scheduled bill/EMI amount on `LocalSubscriptions`:
- `id` (`TEXT PRIMARY KEY`), `subscription_id` (`TEXT`), `due_on` (`'YYYY-MM-DD'`), `state` (`'paid' | 'missed' | 'skipped'`), `paid_on` (`'YYYY-MM-DD' NULL`), `amount` (`REAL NULL` — actual amount paid, which may differ on variable utility bills), `source` (`'exact' | 'inferred' | 'auto'`), `marked_by` (`TEXT NULL`), `marked_at` (`DateTime`).
- `UNIQUE(subscription_id, due_on)` + `idx_local_commitment_payments_sub`.

---

## 2. Non-Destructive Back-Fill (`commitment_backfill.dart`)

On `onUpgrade` (`from < 17 && to >= 17`), `_backfillCommitmentsV17()` inspects existing `local_subscriptions` rows **without modifying `next_billing_date`, `paid_installments`, `amount`, or any column v2 reads**:
1. **Savings commitments** (`isSavingsCommitment` — `SIP`, `Mutual_Funds`, `Savings`, `Investment`, `Gold_SIP`) are left completely untouched (`kind == NULL`, `0` payment rows).
2. **Loans vs Bills vs Subscriptions**:
   - Rows with `total_installments > 0` or `end_date != NULL` get `kind = 'loan'`.
   - Non-loan rows matching subscription categories (`Streaming`, `Music`, `Cloud`, `Apps`, `Fitness`, `News`, `Entertainment`, `Gaming`, `Software`) or known subscription services get `kind = 'subscription'`; canonical bill categories (`Rent`, `Home`, `Internet`, `Phone`, `Car`, `Insurance`, `Utilities`, `Housing`) and remaining recurring household bills get `kind = 'bill'` (recording a `guessReason` in `auditLegacyCommitmentBackfill` whenever a category like `Pets` falls outside the six canonical bill categories).
3. **Loan type (`bank | card_emi | merchant_emi`)**:
   - Lender containing `'card'` or card product names (`Regalia`, `Millennia`, `Infinia`) -> `'card_emi'`.
   - Merchant / BNPL lenders (`Pepperfry`, `Bajaj Finserv`, `Amazon Pay Later`, `Paytm`, `Flipkart`, `ZestMoney`, `Simpl`, `LazyPay`, `NoCost`) -> `'merchant_emi'`.
   - Banks & NBFCs (`HDFC`, `SBI`, `ICICI`, `Cred`, `Moneyview`, `Bajaj Finance`, `Hero FinCorp`) -> `'bank'` (with missing/ambiguous lenders defaulting to `'bank'` and flagged as guessed in `auditLegacyCommitmentBackfill`).
4. **Schedule & Inferred Loan History**:
   - `due_day = nextBillingDate.toLocal().day`, `marked_how = 'manual'` (v2 had no autopay column), `who_pays` mapped from `paid_by` vs `local_homes.created_by`.
   - For loans, `first_emi_month` is back-computed from `nextBillingDate` minus `paidInstallments * cycleMonths`, and `paidInstallments` rows are inserted (`INSERT OR IGNORE`) into `local_commitment_payments` with `state = 'paid'`, `source = 'inferred'`, `amount = sub.amount`, and `paid_on = due_on`.

---

## 3. Pure Reading Rules & Unified v2 / v3 Writers (`commitment_data.dart`)

- **Pure Reading Rules**:
  - `resolveCommitmentDueDay` / `resolveSubscriptionDueDateForMonth`: clamps `29..31` and `"last day"` (`lastDay: true`) to `DateUtils.getDaysInMonth(year, month)` (`28` Feb non-leap, `29` Feb leap, `30` Apr/Jun/Sep/Nov), scopes yearly bills to their renewal month, and scopes loans to `[firstEmiMonth .. endMonth]`.
  - `resolveCommitmentPaymentForMonth`: returns `paid | due | missed | auto | skipped | inactive` (`missed` only when `today > dueOn`, `markedHow == 'manual'`, and no `'paid'`/`'skipped'` row exists; `auto` when `today >= dueOn` on `'auto'` commitments).
  - `computeLoanEmiSchedule` / `resolveSubscriptionLoanSchedule`: derives `paidInstallments`, `leftInstallments`, `endMonth`, and `loanFreeMonth` from `firstEmiMonth` and `totalInstallments`.
  - `resolveYearlyBillMonth` / `resolveYearlyBillReadyByShortMonth`: returns `1..12` and `'Jan'..'Dec'` ready-by month on annual bills.
- **Unified Mark Paid & Undo**:
  - Both v3 (`CommitmentsController.markCommitmentPaid`) and v2 ([`SubscriptionController.renewOrPaySubscription`](../lib/features/subscriptions/subscription_controller.dart)) execute the same function: upserting the `LocalCommitmentPayments` row, advancing `nextBillingDate`, and incrementing `paidInstallments` (completing with `isActive = false` and `closedHow = 'paid_off'` at `totalInstallments`), while `SubscriptionController` keeps its optional `logExpense` mirror expense intact.
  - `undoMarkCommitmentPaid` / `SubscriptionController.undoLastRenewOrPay` reverses all three (`LocalCommitmentPayments`, `nextBillingDate`, and `paidInstallments` / `isActive` / `closedHow`).
  - Editing a `'subscription'` whose `amount` changes writes the previous `amount` to `lastAmount` first.
  - Closing a loan `'early'` sets `isActive = false` and `closedHow = 'early'` without writing payment records for remaining skipped months.

---

## 4. Sync, Privacy & `.covebackup` Compatibility

- **Blind-Relay Sync**:
  - `subscription_added` and `subscription_updated` carry both legacy v2 keys and the 20 nullable v17 keys (plus optional `upserted_payments` on `subscription_added` / delete-undo so creating a loan with past paid EMIs emits a single atomic outbox event).
  - Per-month payment marks and undos emit `commitment_payment_updated` and `commitment_payment_deleted` (marked silent in `LocalStateStoreImpl.silentActivityEvents` and `supabase/functions/notify-partner/index.ts`, with unapplied index migration [`supabase/migrations/20261128120000_v3_commitments_events.sql`](../supabase/migrations/20261128120000_v3_commitments_events.sql)).
  - **Mixed `v16` / `v17` builds**: a `v16` build ignores the extra keys on `subscription_*` and ignores `commitment_payment_*` via `default: break;` without crashing, while continuing to display and mark its bills and EMIs; a `v17` build preserves existing v17 columns when applying a `v16` `subscription_updated` event; and [`SyncEngineImpl.reconcileUnprojectedV17CommitmentEvents`](../lib/sync/sync_engine_impl.dart) replays missed v17 commitment events once the `v16` phone upgrades.
- **Private Path (`isPrivate == true`)**:
  - Private commitments and their `LocalCommitmentPayments` rows write strictly to local SQLite and never touch `LocalOutboxEvents` or the Supabase relay (`0` bytes leave the device).
- **Backup & Restore (`.covebackup`)**:
  - [`BackupSnapshotService`](../lib/features/backup/backup_snapshot_service.dart) exports all `27` Drift tables generically (`schemaVersion: 17`), including all 20 new columns on `local_subscriptions` and every row of `local_commitment_payments`.
  - Older `v11..v16` `.covebackup` files restore cleanly onto `v17`.
  - Attempting to restore a `v17` `.covebackup` on a `v16` build fails fast at the top of `BackupSnapshotService.restore()` (`payloadSchema > db.schemaVersion`) with `BackupFormatException('This backup was made by a newer version of Cove. Update the app to restore it.')` **before** opening any SQLite transaction or touching `v16`'s existing local tables or `HomeKeyStore`.

---

## 5. Bills & Loans Pure Maths, Pluggable Sources & Auto-Marking (`V3.4b`)

Phase 4 (`V3.4b`) adds pure integer-paise calculation engines and Riverpod providers in [`lib/v3/commitments/`](../lib/v3/commitments/) with zero UI coupling:

1. **Pluggable v17 Money Sources & Cross-Screen Agreement ([`commitment_sources.dart`](../lib/v3/commitments/commitment_sources.dart))**:
   - `V3CommitmentsBillsSource` and `V3CommitmentsLoansSource` implement `MoneyBillsSource` and `MoneyLoansSource` without altering [`lib/v3/money/money_sources.dart`](../lib/v3/money/money_sources.dart), swapped in by `v3MoneyBillsSourceProvider` / `v3MoneyLoansSourceProvider` whenever `v3ShellProvider` is enabled (`LocalSubscriptions*Source` remains active when the v3 flag is off).
   - `computeV3HomeBillsFromV17`, `computeV3HomeLoanFreeFromV17`, and `computeV3MissedPaymentCardData` feed Home's `Bills`, `Loan-free`, and `Missed payment` surfaces from the exact same v17 maths so Home, Money, Bills, and Loans always report identical rupee figures, counts, next due dates, and loan-free months.
   - Savings commitments (`isSavingsCommitment`) resolve `kind == null` and are excluded from every bill, subscription, loan, due, missed, and auto-mark calculation.
2. **Bills, Yearly Set-Aside & Subscription Checks ([`bills_maths.dart`](../lib/v3/commitments/bills_maths.dart))**:
   - `computeBillsOverview`: computes `billsPerMonth` (monthly bills + subscriptions + yearly bills as `amount / 12`), `leftThisMonth`, `paidSoFarThisMonth`, `toGoLabel` (`"1 of 22 to go"`), `paidLabel` (`"21 of 22 paid"`), `nextBillLabel` (`"Car insurance, tomorrow"`), dated `Still to go` / `Paid in <Month>` groups, and `BillsTabCounts` (`All`, `Monthly bills`, `Subscriptions`).
   - `computeBillsCalendarData`: Monday-first (`M T W T F S S`) day-dot grid across `28 / 29 / 30 / 31`-day months (`paid`, `nextDue`, `upcomingDue`, `missedDue`, `todayEmpty`, `empty`).
   - `computeYearlyBillsSetAside`: per-bill `amount / 12` monthly set-aside, `"Ready by <Mon>"` renewal month, elapsed months capped by creation date, and `[0.0 .. 1.0]` progress.
   - `computeStillUsingSubscriptionNudge` & `computeSubscriptionPriceChange`: surfaces at most **one** `"Still using <Name>?"` card at a time when `>= 3` calendar months have elapsed since `lastCheckedAt` (highest monthly amount first, suppressed whenever a missed-payment card is active), paired with `CommitmentsController.keepSubscriptionChecked` + `Undo`; detects `amount != lastAmount` (`"up ₹150 from ₹499"`).
3. **Loans, Payoff Plan (`loanPlan`) & Close Early ([`loans_maths.dart`](../lib/v3/commitments/loans_maths.dart))**:
   - `computeLoansOverview`: computes `paid` & `left` EMIs, `endMonth`, `loanFreeMonth` (`endMonth + 1`, `"Aug ’29"`), `leftToPay` (`Σ emi × left`, principal-free EMI sum with no interest), `paidBackPercent`, `computeLoanShareOfPay` (`activeEmis / regularPay` from `V3.3b`; `< 40%` calm bands and `LoanShareBand.unknown` with zero division-by-zero when `regularPay <= 0`), monthly `payoffCurve` points from earliest `firstEmiMonth` through `loanFreeMonth` (`isToday` marked on current month, `0.0` at `loanFreeMonth`), `By who / Ends first / Biggest` sorting/grouping, and `Merchant EMIs / Card EMIs / Bank loans` stacked-bar totals.
   - `computeLoanPlan` / `computeLoanPlanComparison`: pure deterministic port of `wave1.js` `loanPlan()` simulating month-by-month EMI rollover (`Smallest first`, plus `Costliest first` enabled only when every running loan has an `interestRate` or `interestKind == 'no_cost'`) across `No extra / +₹2K / +₹5K / +₹10K` chips (`34` months `"Aug ’29"` -> `17` months `"Mar ’28"`, `"17 months sooner"`).
   - `computeCloseEarlySummary`: for any picked set of running loans, computes `freedMonthly` (`"₹12,000 more in hand every month."`), `overNextYear` (`12 × freedMonthly`, per `V3.4b` item 6), `toCloseNow` (`Σ leftToPay`), and `newShareOfPay`.
4. **Shared Due / Missed Evaluator & Open Auto-Marking ([`commitment_due_maths.dart`](../lib/v3/commitments/commitment_due_maths.dart))**:
   - `evaluateCommitmentsDueAndMissed`: single function classifying every active non-savings commitment into `missed` (`'manual'` + `dueOn < today` + unmarked, ordered oldest first), `dueToday`, `dueTomorrow`, `dueUpcoming`, and `autoDue` (`whatAutoWillMarkToday`).
   - `markDueAutoPayments(now)` & `V3AutoPaymentOpenGate`: runs idempotently on `V3Shell` open and foreground resume (`AppLifecycleState.resumed`), writing backdated (`paidOn = dueOn`, `source = 'auto'`) `LocalCommitmentPayments` rows in chronological order across single-day or multi-month offline gaps, advancing `nextBillingDate` and `paidInstallments` (closing loans `'paid_off'` on their final EMI), and presenting a `3.2 s` `"Marked N as paid · Undo"` toast at most once per calendar day.

---

## 6. Bills Page UI & Navigation Hand-Off (`V3.4c`)

- **Entry Points (`v3ShellProvider == true`)**:
  - Money overview's `"BILLS LEFT"` card ([`V3MoneyPage`](../lib/v3/money/v3_money_page.dart)), Spends' `"All bills"` link ([`V3SpendsPage`](../lib/v3/spends/v3_spends_page.dart)), Home's `V3BillsWidget` ([`openV3Bills`](../lib/v3/home/v3_home_actions.dart)), and v3 commitment deep-links ([`app_shell.dart`](../lib/features/app_shell.dart)) push [`V3BillsPage`](../lib/v3/bills/v3_bills_page.dart) over `V3NavPlace.money`. When `v3ShellProvider` is `false`, legacy `SubscriptionsScreen` remains active.
- **Design Arbitrations (`486:16726` vs Prototype `wave1.js` / `charts.js`)**:
  - **No Month Pill**: `486:16726` has no month picker pill in the header (`<` back, `"Bills"`, `"₹… a month"`, white `40×40dp` `+` circle); none is added.
  - **Day-Dot Calendar (`486:16751`)**: Uses `26dp` `V3Colors.ink` black circles with white numbers for paid bill days, `6dp` `V3Colors.ghost` grey dots for empty days, a `V3Colors.burnt` outline ring on today (`10dp` ring when empty, outer halo when paid), and `26dp` `V3Colors.burnt` outlined circles (`2.5dp`, dashed when missed) with burnt numbers for unpaid due days, paired with `"21 of 22 paid"` and `"Car insurance, tomorrow"` (`"tomorrow"` in `V3Colors.burnt`).
  - **Single-Nudge Rule (`04-states-and-reminders.md`)**: Shows `V3MissedPaymentCard` when a viewer-payable bill slipped, or `"Still using <Name>?"` (`"Keep it"` writing `lastCheckedAt` + `Undo`, `"Cancel it"` invoking `SubscriptionController.cancelSubscription` + `Undo`), never both together and never when any household missed-payment card is active.
  - **Section Copy & Yearly Progress**: Uses Figma `486:16759` `"Still to go"` (rather than `wave1.js`'s `"Due"`), collapses `"Paid in <Month>"` to 3 date groups behind `"All N paid"`, colours `"Yearly, set aside monthly"` progress bars `V3Colors.good` green (`V3Colors.goodTextOnBg` `"Ready by <Mon>"`) when `isNearlyReady` (`>= 70%`) and `V3Colors.midMark` grey (`V3Colors.graphite` label) while still filling, and renders Day-one onboarding (`wave4.js:13` + `486:35677`) with `V3Icons` line icons and zero illustration artwork.
  - **Add & Edit Sheets (`V3.4d`)**: Tapping `+`, a bill row, or a Day-one step card invokes `onOpenAddBill` / `onOpenBillDetail` when supplied, or opens [`openAddBill`](../lib/v3/bills/v3_bill_sheets.dart) / [`openEditBill`](../lib/v3/bills/v3_bill_sheets.dart) (`V3BillSheet`).

---

## 7. Add & Edit Bills and Subscriptions (`V3.4d`)

- **Surfaces (`lib/v3/bills/`)**:
  - [`V3BillSheet`](../lib/v3/bills/v3_bill_sheets.dart) (wrapped in `V3BillSheetShell` over `V3Sheet` + `V3DiscardConfirmSheet`) serves **New monthly bill** (`486:16384`), **New subscription** (`486:16481` monthly & `486:16630` yearly), and **Edit monthly bill / Edit subscription**.
  - Companion sub-sheets in [`v3_bill_pickers.dart`](../lib/v3/bills/v3_bill_pickers.dart): [`V3HowOftenSheet`](../lib/v3/bills/v3_bill_pickers.dart) (`486:16577`: `Every month`, `Every 3 months`, `Every 6 months`, `Every year` + `WHICH MONTH` `Jan..Dec` + live `"Every year on <d> <Mon>. Put aside ₹<round(amount/12)> a month and it’s ready."`), [`V3BillDueOnPickerSheet`](../lib/v3/bills/v3_bill_pickers.dart) (`486:21617`: `1..31` + `"Last day"`), [`V3BillWhoPaysSheet`](../lib/v3/bills/v3_bill_pickers.dart) (`You` / `<Partner>` / `Both` with `"Split evenly"` or auto-balancing `"Custom split"` stored in `splitJson`), [`V3BillRemindMeSheet`](../lib/v3/bills/v3_bill_pickers.dart) (`0..7` days before), and [`V3StopBillConfirmSheet`](../lib/v3/bills/v3_bill_pickers.dart) (Rule 6 confirmation).
- **Design Arbitrations & Phase Boundaries**:
  - **Segmented switch (`486:16384` & `486:16481` vs `486:16630`)**: Uses `"Monthly bill"` / `"Subscription"` consistently across both Add tabs (`486:16630` abbreviated `"Bill"`).
  - **Placeholder category (`486:16384`)**: `"Lyla & Cabo"` in `486:16384` is not seeded; `kCanonicalBillCategories` (`Rent`, `Home`, `Internet`, `Phone`, `Car`, `Insurance`) and `kCanonicalSubscriptionCategories` (`Streaming`, `Music`, `Cloud`, `Software`, `Shopping`, `Fitness`) pair with inline `+ New` custom categories.
  - **Chip order (`Figma` vs `money.js:564`) & Picker `"Done"` button (`486:16577` & `486:21617` vs `components.md`)**: `HOW IT’S PAID` renders `Autopay` then `I pay it` (matching all three Figma frames), and picker `"Done"` buttons use `V3Button.primary` (`burnt`, matching `486:16577` & `486:21617`).
  - **Phase 5 Omission**: `"PAID WITH"` (`UPI`, `Card ••4521`, `Bank ••7781`) and `"+ Add account"` are intentionally omitted until Phase 5 (`accountRef` stays `null`).
  - **Price Change, Mark Paid & Entry Points**: Editing a subscription's amount writes `lastAmount` (`V3.4a`), surfacing `"up ₹X from ₹Y"` on `V3BillsPage` and `"Up ₹X from ₹Y"` (`wave1.js:199,205`) on `V3BillSheet`. `"Mark it paid"` writes through `CommitmentsController.markCommitmentPaid` with toast `"Saved. ₹X left this month · Undo"`. Wired via `openAddBill({kind})` and `openEditBill(id)` in `V3BillsPage`, `V3MoneyPage`'s Day-one `"Add your bills"`, and Home's `V3BillsWidget` when `V3BillsState.empty` (`+` picker stays at 4 items).

---

## 8. Loans Overview & Left-to-Pay Curve (`V3.4e`)

- **Entry Points (`v3ShellProvider == true`)**:
  - Money overview's `"LOAN-FREE IN"` card ([`V3MoneyPage`](../lib/v3/money/v3_money_page.dart)), Home's [`V3LoanFreeWidget`](../lib/v3/home/widgets/loan_free_widget.dart) ([`openV3Loans`](../lib/v3/home/v3_home_actions.dart)), and v3 `'loans'` deep-links ([`app_shell.dart`](../lib/features/app_shell.dart)) push [`V3LoansPage`](../lib/v3/loans/v3_loans_page.dart) over `V3NavPlace.money`. When `v3ShellProvider` is `false`, legacy `EmiTrackerScreen` remains active.
- **Pure Left-to-Pay Curve ([`v3_loans_payoff_curve.dart`](../lib/v3/charts/v3_loans_payoff_curve.dart))**:
  - Built from `Chart v3/Loans left` (`486:10675` in Charts & widgets kit `486:10496` — single symbol, no sub-variants): `1dp` `V3Colors.line` baseline, `2.2dp` solid `V3Colors.ink` past segment up to `todayIndex`, `2.0dp` dotted `V3Colors.graphite` future segment to `loanFreeMonth`, `1dp` vertical `ink` hairline, `ink` `"Today"` bubble (`22dp` tall), `ink` dot with `2dp` `paper` ring at today, `good` green dot with `2dp` `paper` ring at zero, and `startLabel` (`"Apr ’26"`, using the 6-month lookback window of `charts.js:29` `loanSeries(emis, back = 6)`) + `"Loan-free · Aug ’29"` (`V3Colors.goodText`) under the baseline.
- **Design Arbitrations & State Rules (`486:16857`, `486:21381`, `486:35826` vs Handoff)**:
  - **`LOAN-FREE IN` readout (`486:16938` vs `486:21478` / `wave1.js:46`)**: Primary frame `486:16857` uses `"Aug ’29"`, whereas `486:21381` and `wave1.js:46` show `"Aug 2029"`; `V3LoansPage` uses `"Aug ’29"` (`loanFreeShortLabel`, matching `486:16857` and `"Mar ’28"`).
  - **`Share of your pay` bands (`486:16870` & `wave1.js:45`)**: Renders `"Under 40% is calm. You’re well under it."` (`<= 30%`, `ink`), `"Under 40% is calm. You’re close to it."` (`31..40%`, `ink`), `"Past 40%, lenders get careful. Worth slowing down."` (`> 40%`, `burnt` bar), and `"Unknown"` (`0%` fill, no status line) when `regularPay <= 0`.
  - **Plan Controls (`486:16881`)**: `"Smallest first"` vs `"Costliest first"` (disabled with `"Least interest. Add each loan’s rate to see it."` until every running loan has a rate, persisted locally via `v3SelectedLoanPlanStrategyProvider`), plus live recomputing `No extra / +₹2K / +₹5K / +₹10K` chips that write nothing to SQLite or the sync outbox.
  - **Missed-EMI Nudge (`486:21387`) & Day One (`486:35826`)**: Shows at most one missed-EMI card on top for viewer-payable `'manual'` loans (`"Mark it paid"` calling `CommitmentsController.markCommitmentPaid` + `Undo` until `V3.4i`, `"Remind me tonight"` scheduling `21:00` via `remindV3MissedPaymentTonight`). Day one renders `"See the day you’re loan-free"`, `01` `"Add a bank loan"`, `02` `"Add a card EMI"`, and `"No account numbers. Ever."` with `V3Icons` line icons and zero illustration artwork.

---

## 9. All Loans Page, Sort Modes & Per-Session Group Folding (`V3.4f`)

- **Entry Point & Reachability**:
  - Reached from `"All loans >"` on [`V3LoansPage`](../lib/v3/loans/v3_loans_page.dart)'s `"LEFT TO PAY"` card via [`V3AllLoansPage.push`](../lib/v3/loans/v3_all_loans_page.dart) (`CupertinoPageRoute`), keeping the floating `Money` [`V3Nav`](../lib/v3/shell/v3_nav.dart) bar visible.
  - When a household has zero running loans (`noLoans` / `dayOne`), `V3LoansPage` renders its Day-one view without `"All loans >"`, so `V3AllLoansPage` is unreachable with none (`V3AllLoansPage` still safely renders `V3LoansDayOneBody` if mounted standalone in tests).
- **Hero, Stacked Bars & Close Early (`486:16944`)**:
  - Header `<` back + `"All loans"`, `"EVERY MONTH"` + `"<N> RUNNING"`, full Indian-grouped monthly hero `CoveAmount` (`V3Text.monoAmountInput`), prose summary `"27% of your pay. Free of them all in Aug 2029. ₹23.3L left to pay."` (omitting `"% of your pay. "` when `regularPay <= 0`), and `V3SplitBars` (`MERCHANT EMIS · 4` `₹11.5K`, `CARD EMIS · 8` `₹29.7K`, `BANK LOANS · 7` `₹98.1K`), followed by the white `"Want more in hand each month?"` card with its `burnt` `"Close early"` pill (`V3.4j`).
- **Sorting, Per-Session Folding & Sliver Virtualisation (`486:16944`, `486:18610` & `money.js:184–197`)**:
  - Sort choice (`By who`, `Ends first`, `Biggest`) is stored per active home in `SharedPreferences` via `v3SelectedLoanSortProvider`.
  - **Design arbitration (`486:17080` & `486:18746` vs `money.js:187`)**: Figma frames `486:16944` and `486:18610` omit avatars in the collapsible section header (`"You · 16"` / `"₹1,14,100 a month"` + `chevron-up`/`chevron-down`), whereas `money.js:187` included a `22px` avatar; per the Figma-wins-layout rule, `V3AllLoansPage` renders the text-only section header matching `486:16944` and `486:18610`.
  - Per-person fold state (`v3FoldedLoanGroupsProvider`) lives strictly in session memory (surviving forward/back navigation within the session while never writing to `SharedPreferences`).
  - Rows render inside lazy `SliverList` delegates on `V3Scaffold.slivers` (`71`-tick `1.5dp` `V3TickBar`, `good` green paid, `ghost` remaining), scrolling `40` running loans well under `16ms/frame`.

---

## 10. Individual Loan Page, Three Payment Styles, Missed State & Inline Details (`V3.4g`)

- **Entry Points & Reachability**:
  - Reached by tapping any loan row in [`V3LoansPage`](../lib/v3/loans/v3_loans_page.dart)'s `"Coming up"` section or [`V3AllLoansPage`](../lib/v3/loans/v3_all_loans_page.dart) via [`V3LoanPage.push`](../lib/v3/loans/v3_loan_page.dart) (`CupertinoPageRoute`), keeping the floating `Money` [`V3Nav`](../lib/v3/shell/v3_nav.dart) bar visible.
- **One Layout, Three Payment Styles (`486:19272`, `486:18995`, `486:19145`)**:
  - **Header & Hero**: `<` back + white `"Edit"` pill (opening the edit loan sheet from `V3.4h`, debug stub until it lands), loan name, `"<Lender> · <Kind>"` (`"SBI · Car"`, `"Cred · Wedding"`, `"Amex card · Card EMI"`), `"EVERY MONTH"` with `"<paid> OF <total> PAID"`, full Indian-grouped hero `CoveAmount`, style subline (`"On the 10th. Cove marks it paid that day."` for auto-debit; `"On the 25th. You pay it, then tick it."` for paid by you; `"On your Amex bill, every 18th. You pay it, then tick it."` for card EMI), `28dp`-tall `1.5dp` [`V3LoanEmiTickBar`](../lib/v3/loans/v3_loan_page.dart) (`good` green paid, `burnt` missed, `ghost` left) with `"AUG 2025"` and `"JUL 2030"` end caps, `"LEFT TO PAY"` (`emi × left`), and `"Paid so far"` (`emi × paid`).
  - **Next EMI**: countdown (`"In 20 days"`, `"Tomorrow"`, `"Today"`), date (`"Tue 10 Nov"`), `"Reminder on Sun 8 Nov"`, `"Pay your <Card> bill by then."` on card EMIs (while omitting `"Keep it in Bank ··7781 by then."` until Phase 5 accounts), and quiet `"Paid already? Mark it paid"` (marking paid via `CommitmentsController.markCommitmentPaid` + `Undo` until `V3.4i`'s `"Did you pay it?"` sheet lands).
  - **Paid & Full History**: `"Paid"` / `"Newest first"` showing up to 3 rows (`"10 Oct"` + green `"Paid"` or burnt `"Missed"`), plus `"All <N> EMIs"` pushing [`V3LoanAllEmisPage`](../lib/v3/loans/v3_loan_detail_sheets.dart) (`V3Scaffold.slivers` virtualised list disambiguating past years as `"10 Aug 2025"`).
  - **Details (`Edit anytime`)**:
    - Bank / merchant loans: `Lender`, `Pays from` (`"Auto-debit"` / `"By you"` — no Phase 5 account numbers), `Who pays`, `Remind me`, `Loan account` (`••8842`, strictly `<= 4` digits per Rule 7), `Loan amount`, `Interest rate` (`"Add"` when empty), and `"Close it early"` pre-picking this loan in `v3CloseEarlyPickedIdsProvider` (`V3.4j`).
    - Card EMI: `Card` (`"Amex card"` — no `··4521` until Phase 5), `Pays from` (`"Card bill, by you"`), `Who pays`, `Remind me`, `Bought for`, `Interest` (`"No-cost"` or `"<rate>% a year"`), `Order number`, and `"Close it early"`.
- **Missed State (`486:21219`), Last EMI, Closed Loans & No First EMI**:
  - **Missed state**: top white card with `24dp` dashed `burnt` circle (`"Missed ₹25,201 for October"`, `"Due Sun 25 Oct. Pay it today, then mark it paid."`, `burnt` `"Mark it paid"` + `Undo`, and outlined `"Remind me tonight"` scheduling `21:00`), `burnt` tick in `V3LoanEmiTickBar`, and `"25 Oct"` / `"Missed"` in `burnt` at the top of `"Paid"`.
  - **Closed loans** (`closedHow == 'paid_off'` or `'early'`): green `"Closed · paid off"` / `"Closed · closed early"`, read-only (`Edit` pill, `Next EMI`, `Edit anytime`, empty `Add` rows, row chevrons/taps, and `Close it early` hidden).
  - **Design arbitrations**: Figma `486:19272` (`486:19376`) includes `"Paid already? Mark it paid ->"` on auto-debit loans (adopted over `money.js:225`); `money.js:226` & Prompt items 3/5 keep `"Paid"` / `"Newest first"` on the missed state instead of Figma `486:21325`'s duplicate `"Loans"` / `"14 of 48 paid"` header (Rule 1: say each fact once); Figma's `28dp` one-tick-per-EMI bar with burnt missed tick (`486:21250`) wins over `money.js:221`'s fixed `71 × 14px` bar.

---

## 11. Add & Edit Loans (`V3.4h`)

- **Surfaces (`lib/v3/loans/`)**:
  - [`V3LoanSheet`](../lib/v3/loans/v3_loan_sheet.dart) (wrapped in `V3LoanSheetShell` over `V3Sheet` + `V3DiscardConfirmSheet` with `V3PrimaryIconKey.loan`) merges `486:23450` (top) and `486:21484` (schedule + optional block) in this exact order:
    1. `NAME` -> 2. `EVERY MONTH` -> 3. `TYPE` (`Bank loan`, `Card EMI`, `Merchant EMI`) -> 4. `LENDER` -> 5. `Due on` (`V3LoanDueOnPickerSheet`, `486:21617`) -> 6. `HOW IT’S PAID` (`Auto-debit` / `I pay it`, locked to `I pay it` on `Card EMI` with `"On your <Card> bill, every <N>th. You pay it, then tick it."`) -> 7. `WHO PAYS` (`You` / `<Partner>` / `Both`) -> 8. `Remind me` (`0..7` days) -> 9. `TENURE` (`12, 24, 36, 48, 60 months`, `Other` `1..360`) -> 10. `EMIS ALREADY PAID` (`0, 3, 6, 12, 15`, `Other` `0..tenure`) -> 11. `First EMI` (`V3LoanFirstEmiPickerSheet`) -> 12. Live `"LAST EMI"` / `"LEFT TO PAY"` white card + `"Loan-free in <New>, not <Old>."` shift line -> 13. `"LOANS, SHARE OF YOUR PAY"` (`"<before>% → <after>%"`, hidden when `regularPay <= 0`) -> 14. `OPTIONAL` (`Loan amount`, `Interest rate` / `No-cost`, `Loan account` `<= 4` digits on bank/merchant; `Bought for`, `Interest rate` / `No-cost`, `Order number` on Card EMIs) -> 15. `"Save loan"` (or `"Save changes"`, `"Close it early"`, `"Delete this loan"` on Edit).
- **Precedence, Phase Boundaries & Sync Reconciliation**:
  - **`First EMI` vs `EMIs already paid`**: Whichever field the user edited most recently (`V3LoanScheduleAuthority`) wins and live-derives the companion field (`firstEmiMonth = nextUnpaidMonth - paidCount` vs `computeLoanEmiSchedule(...).paidInstallments`).
  - **Phase 5 Omissions**: `"PAID FROM"` chips, `"+ Add account"`, and `"Keep ₹18,465 in Bank ··7781 by the 10th"` are omitted (`accountRef` stays `null`).
  - **Atomic Schedule Edit & Delete Guard**: `CommitmentsController.editCommitment(..., reconcileInferredPayments: true)` reconciles `'inferred'` `LocalCommitmentPayments` rows (`deleted_payment_due_ons` + `upserted_payments`) inside a single `subscription_updated` event (with full `Undo`), while preserving any `'exact'` or `'auto'` rows and keeping `isPrivate == true` strictly local. Deleting a loan with paid history (`> 0` paid) asks `"Delete this loan?"` (`V3DeleteLoanConfirmSheet`) first; `openAddLoan()` sets `v3JustAddedLoanIdProvider` (`"JUST ADDED"`, `486:21703`) and shows `"<Name> added to Loans · Undo"` (`money.js:314`).

---

## 12. Pay It Yourself, Missed Payments & Calm Reminders (`V3.4i`)

- **`"Did you pay ₹X?"` Sheet ([`v3_did_you_pay_sheet.dart`](../lib/v3/commitments/v3_did_you_pay_sheet.dart), Figma `486:21167`, `money.js:232–240`)**:
  - Header `"Did you pay ₹25,201?"` (`V3Text.sheetTitle` + `V3Text.monoCard` for the scheduled amount), subtitle `"<Name> · was due Sun 25 Oct"` (missed) or `"<Name> · due <EEE d MMM>"` (upcoming/today), and — on loans (`kind == CommitmentKind.loan`) — `"LAST 6 EMIS"`, six `32×32dp` month slots (`good` green filled circles + white ticks for paid prior months, `1.5dp` dashed `burnt` circle + `burnt` 3-letter caps label for the target EMI month), and `"14 of 48 paid. This one makes it 15."` in `V3Colors.goodTextOnBg` (`4.61:1` on `bg`). Bills/subscriptions omit the loan-only 6-EMI strip with zero invented copy.
  - Primary `burnt` `"Yes, I paid it"` writes the payment row via `CommitmentsController.markCommitmentPaid`, cancels pending cycle reminders, advances `nextBillingDate` / `paidInstallments`, and displays `"Saved. ... · Undo"` (`"Saved. ₹X left this month"` when household income has landed or for bills, `"Saved. 15 of 48 paid"` for loans without household income).
  - Secondary white `"Not yet"` (`"Not yet keeps it on top and reminds you tonight."`) keeps the missed card pinned and schedules tonight's reminder strictly once per `(homeId, subscriptionId, calendarDay)` at `kMissedPaymentTonightReminderHour` (`21` = `9:00 PM`, per `V3.1h`).
  - Quiet `"Paid a different amount"` link (`48×48dp` target) expands `WHAT YOU PAID`; confirming writes the custom paid amount to `LocalCommitmentPayments.amount` while leaving `LocalSubscriptions.amount` and the loan's schedule (`totalInstallments`, `firstEmiMonth`, `dueDay`) untouched, and prompts `"Discard this?"` if dismissed dirty.
- **Unified Mark-Paid & Missed Handling Everywhere**:
  - Wired `openDidYouPaySheet` across Home's [`V3MissedPaymentCard`](../lib/v3/home/widgets/missed_payment_card.dart) (switching [`markV3CommitmentPaidWithUndo`](../lib/v3/home/v3_home_actions.dart) from v2 `SubscriptionController.renewOrPaySubscription` to `CommitmentsController.markCommitmentPaid` + `Undo`), [`V3LoansPage`](../lib/v3/loans/v3_loans_page.dart), [`V3LoanPage`](../lib/v3/loans/v3_loan_page.dart) (missed card, `"Paid already? Mark it paid"`, and `"Missed"` history rows), and [`V3BillsPage`](../lib/v3/bills/v3_bills_page.dart).
  - `HomeSignals.fromRecords` and `v3HomeMissedPaymentProvider` share `evaluateCommitmentsDueAndMissed` scoped to viewer-payable `'manual'` items so `'auto'` commitments, savings commitments, and partner-only items never show as missed on cards or Home's headline.
  - `V3AutoPaymentOpenGate` marks due `'auto'` items backdated to `dueOn` on open with one `"Marked N as paid · Undo"` toast the first time per day, recording undone cycle keys in `v3UndoneAutoPaymentKeysProvider` so tapping `Undo` does not re-auto-mark them on rebuild.
- **Calm Commitment Reminders ([`notification_copy.dart`](../lib/features/notifications/notification_copy.dart) & [`commitment_reminders.dart`](../lib/v3/commitments/commitment_reminders.dart), `04-states-and-reminders.md`)**:
  - Advance reminder (`dueDate - remindDaysBefore` at `09:00` local; `0` = none, `1` = `"<Name> is due tomorrow · ₹3,600"`, `2..7` = `"<Name> is due in <N> days · ₹3,600"`) and due-day `19:00` (`7:00 PM`) reminder when still unmarked (`"Did you pay the rent?"` / `"Did you pay <Name>?"` carrying `Mark it paid` and `Remind me tonight` actions), using `CoveTokens.light.accentFill` (calm, no `"overdue"`, no red).
  - Scoped per payer (`you` gets `you` + `both`; `ancy` gets `ancy` + `both`; never `'auto'`), and turned off by both Notification module mute (`muteSubscriptions`) and Check-in Reminders settings (`LocalCheckinReminders`).

---

## 13. All Bills Paid, Home and Money Wiring (`V3.4k`)

- **"Every bill is paid" (Figma `486:16830`, `wave3.js:25-28`)**: a silent whole page, shown once per home and month. It fires only when a mark of a bill or subscription (never a loan EMI) due **this** month leaves nothing to pay in the month (`computeAllBillsPaidCelebrationData`). A late bill from last month does not count. The seen month is stored on the device (`v3SeenAllBillsPaidMonthsProvider`), so Undo and tick again, or reopening the app, never shows it twice. Words come from the frame and prototype. `"Cove reminds you on the 31st."` appears only when the next bill is by-you, manual, has an advance reminder, and reminders are on (not muted, not all turned off). The partner line shows only with a partner. No illustration artwork. `"See November’s bills"` leads to the Bills page (not stacked if it is already open underneath).
- **One celebration at a time**: `V3CelebrationQueue` is the single queue for Budget held, Loan closed, Loan-free and All bills paid. Each presenter enqueues a task that decides when its turn comes whether it still has something to show.
- **No v2 reads on Home or Money**: bills and loans always come from `computeBillsOverview` and `computeLoansOverview` (V3.4b) over the v17 records and payments. There is no flag branch. The v2 Subscriptions and EMI tracker screens are reachable only from the v2 shell. A test scans `lib/v3` for any import of the v2 subscription screens and sheets.
- **Home Bills widget variants**: to pay, all paid, upcoming (the last four days of a month with everything paid: next month's total, first due date and bill, as in `charts.js:528` and Figma `486:11243`), none (no bills, `"Add your bills"`), and paid (the tap moment, drawn from direct data only: ticking opens the Did you pay sheet, so the moment never arises from the records).


## Skip this month on a bill (V3.16a, 9 Dec 2026; change 21; tracker p16a)

- **What a skip is.** A `'skipped'` row in `LocalCommitmentPayments` for that due date, and `nextBillingDate` moves on one cycle (`skipCommitmentMonth`). Skipped is neither paid nor missed. It is left out of Left, the paid and to-go counts, the calendar, the missed stack and reminders (`isSkipped` everywhere). That month's scheduled reminders are cancelled when the skip is made.
- **Which month.** The bill sheet skips the oldest missed month, else the month due next: the same pick as Mark as paid (`resolveBillActionDueOn`). The missed stack skips the card's own due date.
- **Undo.** The toast's Undo is the mutation's own undo (it restores the row and the next date exactly). The "Skipped in <Month>" list has its own Undo (`undoSkipCommitmentMonth`). It puts the next date back when that is still one cycle after the skipped date. If a later month was marked since, the month is written `missed`, because removing the row alone would make the legacy rule ("before nextBillingDate = paid") read it as paid.
- **The list.** At the foot of Bills, after Paid and before Yearly, for the month shown, the selected chip and the view (a person's view lists their part, "Half of ₹9,000"). Hidden when empty.
- **PROPOSED, Saba to confirm:** the per-row Undo and its toast "<Bill> is back in <Month>" (no frame; the prototype has Undo only in the skip toast).
- Loans follow in V3.16b.

## Skip this month on a loan (V3.16b, 9 Dec 2026; PROPOSED, tracker p16a)

- **The rule.** A skipped EMI is a `'skipped'` row, the same as a bill's. It is not paid (the paid count, the balance and Left to pay stay) and not missed. It is out of this month's Coming up, the missed card and the missed count.
- **The schedule.** A skipped month is not an installment: the schedule walk steps over it. The last EMI and the loan-free month move out one cycle per skip (`LoanEmiScheduleSummary.skippedMonths`, `loanInstallmentMonthAt`). A month past the old end is a real due month when skips moved the end there. So skipping the last EMI makes it due again next month.
- **Which month.** The sheet acts on this month's EMI while it is due and no missed card shows. The missed cards act on the missed due date. An auto-debit EMI that the app has already marked shows no Skip.
- **Same as bills:** the toast, the Undo, "Skipped in <Month>" (at the foot of Loans) and its per-row Undo.
- **The plan reads skips (V3.16c):** `computeLoanPlan` pays no EMI in a loan's skipped month, so Get loan-free sooner moves out with it.

## Get loan-free sooner (V3.16c, 9 Dec 2026; changes 17 and 66)

- **One block, one order.** "Your plan" and its Smallest first / Costliest first cards are gone. The plan always pays least left first (the providers pin `LoanPlanStrategy.smallestFirst`). `canUseCostliestFirstPlan` and the Costliest first maths stay; the loan-closed celebration still reads a saved strategy pick, which nothing can set now.
- **The headline** is the no-extra roll date and "N months sooner" than paying each loan alone. A chip does not change it. The live date goes in the line under the chips ("+₹2K a month: loan-free Jan ’28, 2 more months sooner."), as in the prototype, so the date is said once. When the extra does not move the date: "+₹5K a month: the last EMI still lands in Mar ’28."
- **Which loan:** the running loan with least left. Its months before and after are its close months in the rolled plan without and with the extra (`LoanPlanExtraTarget`).
- **One loan** (nothing rolls): "Pay a little more each month and it ends sooner." in place of the date (the prototype's words, NO-FRAME), and no which-loan line. **No running loans in the view:** the block is not shown.

## Close early: interest you skip (V3.16i, 9 Dec 2026; change 77)

- **Where the rate lives.** `LocalSubscriptions.interestRate`, percent a year, nullable. `interestKind == 'no_cost'` reads as 0. `LoanSummaryItem.effectiveInterestRate` is null when no rate was added.
- **Payoff now** (`loanPayoffNow`): `P = A × (1 − (1 + i)^−n) / i`, with `A` the instalment, `n` the instalments left and `i = rate / 100 × cycleMonths / 12`, rounded to the rupee and never above `A × n`. **Interest you skip** is `A × n − P`, summed over the picked loans. To close them now is `Σ P`.
- **No rate, never a guess.** A loan with no rate pays what's left and adds ₹0; the line says so ("1 of these has no rate added: Cove counts no interest there.", PROPOSED, NO-FRAME). A no-cost or 0% loan is named as a no-cost EMI.
- **Over the next year** is each picked EMI × `min(12, months left)`.
- **The loan-free date is said once** on Loans (change 69 §2): in Loan-free in, not at the end of the Left to pay line.
