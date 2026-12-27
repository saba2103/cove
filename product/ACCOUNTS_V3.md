# Cove v3 Accounts & Cards Architecture (`Schema v18`)

This document records the additive Drift schema v18 data model, four-digit privacy rule, pure paise-safe reading & matching rules, write/sync contracts, cross-version `v17 <-> v18` compatibility, and `.covebackup` behaviour introduced in Phase 5 (`V3.5a`).

---

## 1. Additive Drift Schema v18 (`app_database.dart`)

Phase 5 bumps `AppDatabase.currentSchemaVersion` from `17` to `18` (`29` tables total, snapshot in [`drift_schemas/drift_schema_v18.json`](../drift_schemas/drift_schema_v18.json)):

1. **`LocalAccounts` (`local_accounts`)**:
   - `id` (`TEXT PRIMARY KEY`)
   - `home_id` (`TEXT NOT NULL`, indexed via `idx_local_accounts_home`)
   - `kind` (`TEXT NOT NULL` — `'bank' | 'card'`)
   - `nickname` (`TEXT NOT NULL`)
   - `last4` (`TEXT NOT NULL CHECK (last4 GLOB '[0-9][0-9][0-9][0-9]')` — strictly four ASCII digits `0000..9999`)
   - `owner_user_id` (`TEXT NOT NULL`)
   - `statement_day` (`INTEGER NULL` — cards: `1..31`, or `0` for `"Last day"`)
   - `due_day` (`INTEGER NULL` — cards, optional: `1..31`, or `0` for `"Last day"`)
   - `top_up_day` (`INTEGER NOT NULL DEFAULT 28` — banks: `1..31`, default `28`)
   - `created_at` (`INTEGER NOT NULL`), `created_by` (`TEXT NOT NULL`), `updated_at` (`INTEGER NOT NULL`), `closed_at` (`INTEGER NULL` — set by `"Stop tracking"`)
2. **`LocalStatementChecks` (`local_statement_checks`)**:
   - `id` (`TEXT PRIMARY KEY`)
   - `account_id` (`TEXT NOT NULL`, indexed via `idx_local_statement_checks_account`)
   - `statement_on` (`TEXT NOT NULL` — `'YYYY-MM-DD'` closing date)
   - `cycle_from` (`TEXT NOT NULL` — `'YYYY-MM-DD'`), `cycle_to` (`TEXT NOT NULL` — `'YYYY-MM-DD'`)
   - `cove_total` (`REAL NOT NULL` — snapshot of Cove's cycle total shown at check time)
   - `spend_count` (`INTEGER NOT NULL`), `emi_count` (`INTEGER NOT NULL`)
   - `result` (`TEXT NOT NULL` — `'matches' | 'off'`)
   - `checked_at` (`INTEGER NOT NULL`), `checked_by` (`TEXT NOT NULL`)
   - `UNIQUE(account_id, statement_on)`
3. **Account References on Household Records (Zero Back-Fill)**:
   - Added nullable `account_ref` (`TEXT NULL`) to `LocalExpenses` while keeping `LocalExpenses.paymentMethod` untouched.
   - Activated the reserved nullable `account_ref` columns already present on `LocalSubscriptions` (v17 — bills, subscriptions, bank/merchant loans, card EMIs) and `LocalIncomes` (v15 — monthly & one-time income).
   - **Zero back-fill**: upgrading from `v16` or `v17` to `v18` leaves `account_ref == NULL` on every existing spend, commitment, and income row.

### Four-Digit Privacy Rule (`Rule 7`)
Cove never accepts, stores, or syncs full card numbers, full bank account numbers, IFSC codes, CVVs, or bank logins. `last4` is enforced as strictly four ASCII digits (`^\d{4}$`) at four layers:
1. Pure validators (`isValidAccountLast4` / `validateAccountLast4` in [`account_maths.dart`](../lib/v3/accounts/account_maths.dart))
2. Write controller (`AccountsController.addAccount` / `editAccount` in [`account_data.dart`](../lib/v3/accounts/account_data.dart))
3. Inbound sync projection (`LocalStateStoreImpl` drops malformed `account_added` / `account_updated` / `account_stopped` events without mutating valid rows)
4. SQLite table constraint (`CHECK (last4 GLOB '[0-9][0-9][0-9][0-9]')`)

---

## 2. Pure Reading & Matching Rules (`account_maths.dart`)

All rupee arithmetic runs in integer paise (`moneyAmountInPaise` / `paiseToRupees`):

- **Card Cycle Window (`computeCardCycleForDate`)**:
  - `statementDay` in `1..31` clamps `29..31` to `daysInMonth` in shorter months (`31 -> 28` in Feb non-leap, `29` in Feb leap, `30` in 30-day months); `statementDay == 0` (`kCardStatementLastDay`) resolves to the last day of every month.
  - On any calendar `date <= statementDate(year, month)`, the cycle runs inclusively from `prevMonthStatementDate + 1 day` through `thisMonthStatementDate` (e.g. `statementDay: 12` on `12 Oct` -> `13 Sep` to `12 Oct`; `statementDay: 31` or `0` in Feb 2026 -> `1 Feb` to `28 Feb`).
  - On `date > statementDate(year, month)`, the cycle runs from `thisMonthStatementDate + 1 day` through `nextMonthStatementDate` (`21 Oct` -> `13 Oct` to `12 Nov`). Every calendar day belongs to strictly one cycle with zero gaps or overlaps.
- **Next Statement & Pay-By Date (`computeCardNextStatement`, `computeCardPayByDate`)**:
  - Computes `nextStatementDate`, `daysUntil`, and countdown copy (`"In 22 days."`, `"In 1 day."`, `"Today."`).
  - **Explicit `dueDay`**: when `dueDay` (`1..31` or `0`) resolves after `statementDate.day` in the same month (e.g. `stmt 8 Nov, due 26 -> 26 Nov`), returns that date; otherwise resolves in `statementDate`'s next month (`stmt 12 Nov, due 2 -> 2 Dec`).
  - **Inferred `dueDay == null` fallback (`Phase 5 Decision 2`, flagged for Saba)**: defaults to `statementDate + 20 calendar days` (`kInferredCardDueOffsetDays = 20`, matching frame `486:34073` where `12 Nov` pairs with `Pay by 2 Dec`) and sets `isDueDayInferred = true`.
- **Statement `"In"` (`evaluateCardStatementIn`)**:
  - `isIn == true` on active (`closedAt == null`) cards whose most recent statement closing date has strictly passed (`statementOn < today`), falls on or after the card's creation date (or already has linked activity in that cycle), and has no settled check for `(card.id, statementOn)`.
  - When an `'off'` check was recorded and a newer linked spend is later logged inside that cycle (`spend.createdAt > check.checkedAt`), `isIn` re-opens with `reopenedAfterOffFix = true` so the user can re-confirm the fixed total (`V3.5f`).
- **Card Cycle Total & Counts (`computeCardCycleSummary`)**:
  - Sums non-transfer linked spends (`LocalExpenses.accountRef == card.id`) inside `[cycleFrom .. cycleTo]` plus active non-skipped linked card EMIs (`LocalSubscriptions.accountRef == card.id`, `kind == 'loan'`, `loanType == 'card_emi'`) whose due date falls in `[cycleFrom .. cycleTo]`.
  - Produces `countsLabel` (`"11 spends and 2 EMIs."`, `"Nothing yet."`) and `isNothingYet`.
- **Bank `"Keep in here"`, Dark Days & `"Covered"` (`computeBankAutoDebitsForMonth`)**:
  - Sums active, non-skipped `'auto'` bills, `'auto'` subscriptions, and `'auto'` bank/merchant EMIs linked to `account.id` falling due in `month`.
  - **Savings / SIP Exclusion (`Phase 5 Decision 5`)**: commitments with `resolveEffectiveCommitmentKind == null` (savings / SIP rows) are strictly excluded even if `accountRef` points to the bank.
    - *Frame note*: Figma frames `486:33983` and `486:34200` depict `Bank ··7781` with `19` auto-debits = `₹1,14,459` (including `2` Phase 6 SIPs `₹15,000 + ₹10,000 = ₹25,000` on the `25th`). Under Phase 5's SIP-exclusion rule, the same `19` linked rows resolve to **`17` non-SIP auto-debits = `₹89,459`** across `14` dark days (`[1, 2, 3, 4, 7, 9, 10, 11, 13, 14, 16, 19, 20, 22]`, excluding day `25`) until Phase 6 savings lands.
  - Orders auto-debits by `dueOn` ascending (same-day ties broken by `amountPaise` descending, then name/id), builds Monday-first `BankCalendarMonthData`, and sets `isCovered = true` when at least one active non-skipped income with `income.accountRef == account.id` lands on or before `firstAutoDebitDateKey`.
- **Inferred `"Link N EMIs to <card>?"` Rule (`findMatchingCardEmisForOffer`, `Phase 5 Decision 3`, flagged for Saba)**:
  - Normalises `card.nickname` and unlinked active `card_emi` `lender` / `financedThrough` strings into lowercase alphanumeric brand tokens stripping generic words (`card`, `cards`, `credit`, `bank`, `emi`, `emis`) and 4-digit suffixes, matching when `lenderTokens ⊆ cardTokens` or `cardTokens ⊆ lenderTokens` (e.g. `'Amex card'` -> `'Amex'`; `'HDFC card'` -> `'HDFC Regalia'`; `'ICICI card'` -> `'Amazon Pay ICICI'`).
  - Filters non-shared (`whoPays != 'both'`) EMIs by household owner so adding your `HDFC Regalia` offers only your `2` `HDFC card` EMIs (`e8`, `e11`) and never Ancy's `HDFC card` EMI (`e19`).
  - Purely advisory: `addAccount` returns `emiLinkOffer` without mutating any EMI; `acceptEmiLinkOffer` links them only on explicit confirmation.

---

## 3. Writing, Stop Tracking vs Delete, Sync & Backup (`account_data.dart`)

- **Stop Tracking vs Delete (`V3.5a` item 3)**:
  - `stopTrackingAccount` sets `closedAt` and emits `account_stopped`. Linked spends, bills, loans, and incomes keep their `accountRef`; `buildAccountChipsForPlace` hides stopped accounts on new unlinked records while surfacing a stopped account chip (`isStopped: true`) when editing an existing record linked to it.
  - `deleteAccount` checks `getAccountLinkCounts(id)` across expenses, subscriptions (including private & savings rows), and incomes: if `totalCount > 0`, it writes **zero** SQLite/outbox changes and returns `AccountDeleteOutcome.offeredStopTracking` (with `.stopTrackingInstead()`). Only when `totalCount == 0` does it delete the account (and any statement checks), record `account:<id>` in `LocalDeletedTombstones`, and emit `account_deleted` (with `.undo()` restoring both account and checks).
- **End-to-End Encrypted Sync & `v17 <-> v18` Compatibility**:
  - Outbox event types: `account_added`, `account_updated`, `account_stopped`, `account_deleted`, `statement_checked`, and `statement_check_deleted` (all marked silent in `LocalStateStoreImpl`, `AppDatabase.getFirstRunCounts`, and `supabase/functions/notify-partner/index.ts`; unapplied relay index migration in [`supabase/migrations/20261202000000_v3_accounts_events.sql`](../supabase/migrations/20261202000000_v3_accounts_events.sql)).
  - **v17 phone receiving v18 events**: `v17` ignores `account_*` and `statement_check*` events via `default: break;` without crashing and continues showing and marking its spends, bills, and loans.
  - **Preserving `accountRef` across v17 partner edits**: `v17` clients emit `'account_ref': null` on `subscription_updated` / `income_updated` because accounts did not exist yet in Phase 4. `v18` emits `'account_ref_cleared': true` on explicit unlinks; when an incoming update has `account_ref == null` without `'account_ref_cleared': true`, `LocalStateStoreImpl` preserves the existing `accountRef` so a `v17` partner marking a bill or EMI paid never wipes a `v18` account link.
  - **Upgrade catch-up**: [`SyncEngineImpl.reconcileUnprojectedV18AccountEvents`](../lib/sync/sync_engine_impl.dart) replays missed `v18AccountEventTypes` once a `v17` phone upgrades to `v18`, projecting `local_accounts`, `local_statement_checks`, and `local_expenses.account_ref`.
- **`.covebackup` Snapshot Behaviour (`v18` on `v17`)**:
  - [`BackupSnapshotService`](../lib/features/backup/backup_snapshot_service.dart) exports all `29` Drift tables generically (`schemaVersion: 18`), including `local_accounts`, `local_statement_checks`, and `account_ref` on `local_expenses`, `local_subscriptions`, and `local_incomes`.
  - Older `v11..v17` `.covebackup` files restore cleanly onto `v18` (`account_ref` defaults to `NULL`, `local_accounts` and `local_statement_checks` start empty).
  - **What a `v18` backup does on a `v17` build**: `BackupSnapshotService.restore()` checks `if (payloadSchema > db.schemaVersion)` (`18 > 17`) at the very top of `restore()` — before opening any SQLite transaction or touching `HomeKeyStore` — and throws `BackupFormatException('This backup was made by a newer version of Cove. Update the app to restore it.')`, leaving the `v17` build's existing local database and keys completely untouched.

---

## 4. Account Chips, Add / Edit Sheet & EMI Link Offer (`V3.5b`)

- **`V3AccountChips` ([`v3_account_chips.dart`](../lib/v3/accounts/v3_account_chips.dart))**:
  - Reusable `36dp` pill row (`48×48dp` accessible target, `200%` text-scale reflow) pairing an uppercase `V3Text.widgetCaps` label (`PAID WITH`, `PAID FROM`, `GOES INTO`, `CARD`) with eligible accounts/cards for each `AccountChipPlace` and a trailing dashed `"+ Add account"` chip (`V3AddAccountChip`) that invokes `openAddAccount` and selects the newly added account when eligible.
  - **Chip Order Arbitration (`Figma 486:16384` vs `03-prototype/src/money.js:565`)**: Figma `486:16384` (`New monthly bill`, `"I pay it"`) renders `UPI`, `Card ··4521`, `Bank ··7781`, `+ Add account` (cards before banks), whereas prototype `money.js:565` listed `['Bank ••7781', 'Card ••4521', 'UPI']`. Per the v3 layout precedence rule (*Figma wins for layout*) and `V3.5d` item 1 (*"for an I-pay-it bill it shows cards and banks"*), `buildAccountChipsForPlace` orders `activeCards` before `activeBanks` for both `AccountChipPlace.spend` and `AccountChipPlace.manualBill`.
- **Unframed Sheets Built from `V3.2c` / `V3.4d` / `V3.4h` Pattern ([`v3_account_sheets.dart`](../lib/v3/accounts/v3_account_sheets.dart), [`v3_account_pickers.dart`](../lib/v3/accounts/v3_account_pickers.dart))**:
  - Figma has no frame for `Add account`, `Edit account`, `Edit card`, `Stop tracking`, `Delete`, or `Link N EMIs to <Card>?`. They use `V3Sheet` (`24dp` top squircle, `36×4dp` grabber, `"Discard this?"` guard), `40×40dp` white `r12` `icon2/bank` & `icon2/card` plates (zero Phase 9 illustrations), `V3AccountKindSwitch` (`"Bank account / Card"`), `V3AccountLast4Field` (no truncation formatter so `> 4` digits are rejected inline with `"Last 4 digits only. Cove never stores full card or account numbers."`), `V3AccountDayPickerSheet` (`1..31` + `"Last day"`), `V3CannotDeleteAccountSheet` (offering `"Stop tracking"` when `linkCounts.hasLinks`), and `V3EmiLinkOfferSheet` (`"Link N EMIs to <Card>?"` -> `"Link them"` / `"Not now"`).
  - Entry points `openAddAccount(context, {kind})` and `openEditAccount(context, id)` are exposed from `lib/v3/accounts/v3_accounts.dart`; nothing is added to the `+` picker (`Spend / Saving / Plan / To-do`).

---

## 5. Account Chips in Add a Spend and Spends (`V3.5c`)

- **Add a Spend Step 2 & Edit Spend (`PAID WITH`)**:
  - `UPI`, `Cash`, and `Bank transfer` remain unchanged. When active tracked cards exist, plain `"Card"` is replaced in-place by one chip per tracked card (`"<Nickname> ··<last4>"`, e.g. `"HDFC Regalia ··4521"`), followed by `Cash`, `Bank transfer`, and trailing dashed `"+ Add account"` (`openAddAccount(kind: AccountKind.card)`). When zero cards exist (including bank-only homes), plain `"Card"` stays (`paymentMethod: 'card'`, `accountRef: null`).
  - **Last-Used Card Rule**: `resolveLastUsedCardIdForSpend` + `v3PreselectedSpendCardIdProvider` preselect a card on the next spend **strictly** when the user's most recent spend used an active tracked card (`paymentMethod == 'card'` and `accountRef` matches an active `closedAt == null` card). If the last spend used `UPI`, `Cash`, `Bank transfer`, plain unlinked `Card`, or a card that has since been stopped, `UPI` stays selected (`accountRef: null`) and nothing else is guessed.
  - **Old & Stopped Spends**: Spends are never moved to a card automatically. Opening `V3EditSpendSheet` on an old spend with `paymentMethod == 'card'` and `accountRef == null` keeps the plain `"Card"` chip selected unless the user chooses another chip. A spend linked to a stopped card (`closedAt != null`) continues displaying that card's `"<Nickname> ··<last4>"` across Spend up close, Spends `All`, Category detail, Search, Edit spend, and Filter.
  - **Same Spend Twice & Add Again**: Both `V3SameSpendSheet` (`"Add it again"` from Step 2) and `V3AddAgainSpendSheet` copy `accountRef` onto the repeated spend.
- **Label Arbitration (`"HDFC Regalia"` vs `"HDFC Regalia ··4521"`)**:
  - Figma `486:14023` (`Spend up close`), `486:14073` (`Edit spend`), and `486:14221` (`Filter spends`) render `"HDFC Regalia"` without `··last4`, whereas `486:15535` (`Add a spend · 2`) renders `··4521` and Prompt `V3.5c` items 1–4 explicitly specify `"<Nickname> ··<last4>"` (`formatAccountDisplayLabel`) across chips, `"Groceries · You · Bank ··7781"` detail lines, `"Paid with"`, and filter chips so two cards at the same bank never collide.
- **Search & Filter (`V3SpendFilter.accountId`)**:
  - `buildV3FilterPaymentOptions` lists `UPI`, `Cash`, tracked cards and bank accounts (plus plain `Card` when no cards exist), and `Bank transfer`. Selecting a card or bank account sets `V3SpendFilter.accountId` (updating Search's `"Any account"` dropdown and the `All` tab removable chip to `"<Nickname> ··<last4>"`) and filters strictly by `expense.accountRef == accountId`, ensuring exact parity with `V3.5g` card cycle totals.

---

## 6. Account Chips in Bills, Loans, Close Early & Income (`V3.5d`)

- **Bills & Subscriptions (`PAID WITH`, [`v3_bill_sheets.dart`](../lib/v3/bills/v3_bill_sheets.dart))**:
  - Uses `V3AccountChips` wired to `LocalSubscriptions.accountRef` (`clearAccountRef: true` when deselecting a chip on edit).
  - For an `Autopay` commitment (`AccountChipPlace.autoBill`), the row means `"Pays from"` and shows **banks only** + `"+ Add account"` (`AccountKind.bank`); switching from `"I pay it"` (with a card selected) to `"Autopay"` clears the incompatible card selection.
  - For an `"I pay it"` commitment (`AccountChipPlace.manualBill`), the row shows **cards + banks** + `"+ Add account"` (`AccountKind.card` default, switchable to `Bank account` inside `V3AccountSheet`).
  - **Method-Chip Arbitration (`Figma 486:16384`, `486:16481`, `486:23450`, `486:12412` vs Schema `v18`)**: Static frames show `UPI` on bills/loans, `Card ··4521` on a bank loan, and `Cash` on one-time income, whereas neither `LocalSubscriptions` nor `LocalIncomes` has a `paymentMethod` column (`accountRef` is the sole column). Per `V3.5d` items 1, 2, and 5, only real tracked accounts/cards matching each `AccountChipPlace` are rendered, and leaving all chips unselected (`accountRef == null`) represents an unlinked commitment or income.
- **Loans Sheet & Loan Detail Pages ([`v3_loan_sheet.dart`](../lib/v3/loans/v3_loan_sheet.dart), [`loan_page_helpers.dart`](../lib/v3/loans/loan_page_helpers.dart), [`v3_loan_page.dart`](../lib/v3/loans/v3_loan_page.dart), [`v3_loan_detail_sheets.dart`](../lib/v3/loans/v3_loan_detail_sheets.dart))**:
  - **Add / Edit Sheet**: Bank and Merchant loans show `"PAID FROM"` (`AccountChipPlace.bankLoan`, banks only — optional for both `Auto-debit` and `I pay it`), while `Card EMI` shows `"CARD"` (`AccountChipPlace.cardEmi`, cards only) and updates its inline schedule line to the selected card's `statementDay`. Switching `loanType` clears any incompatible `accountRef`. The live `"LAST EMI / LEFT TO PAY"` card and `"LOANS, SHARE OF YOUR PAY"` bar do not change.
  - **Loan Page — Three Styles**:
    1. *Auto-debit (`486:19272`)*: `"Keep it in Bank ··7781 by then."` appears in `Next EMI` when `accountRef` resolves to a bank account and stays omitted when `accountRef == null`. `Details -> Pays from` shows `"Bank ··7781, auto-debit"` when linked and `"Auto-debit"` when unlinked.
    2. *Paid by you (`486:18995`)*: Never renders `"Keep it in..."`. `Details -> Pays from` shows `"Bank ··7781, by you"` when an optional bank account is linked and `"By you"` when unlinked.
    3. *Card EMI (`486:19145`)*: Header subtitle uses the card brand/nickname (`"Amex card · Card EMI"` / `"HDFC Regalia · Card EMI"`), hero subline names the linked card's real `statementDay` (`"On your Amex bill, every 18th. You pay it, then tick it."`, or `"every last day"` when `statementDay == 0`), `Next EMI` uses the card's nickname (`"Pay your Amex bill by then."`), and `Details -> Card` shows `"<Nickname> ··<last4>"` when linked and lender text when unlinked.
  - **Inline Detail Editors**: Tapping `Card` on a Card EMI page opens `V3LoanTextFieldSheet.showCardPicker` (`CARD` chips + fallback `LENDER` text + `Clear`), and tapping `Pays from` on a bank/merchant loan page opens `V3LoanHowPaidSheet.showWithAccount` (`Auto-debit / I pay it` + `PAID FROM` bank chips), persisting `accountRef` / `clearAccountRef` with `Undo`.
- **Mark N as Closed (`486:19665`, [`v3_mark_loans_closed_sheet.dart`](../lib/v3/loans/v3_mark_loans_closed_sheet.dart))**:
  - **Per-Loan `"Paid from"` Arbitration**: Static frame `486:19665` renders a single bottom `Paid from | Bank ··7781 >` picker row, whereas `closeLoansEarly` records no lump-sum closure account and `accountRef` lives per loan on `LocalSubscriptions`. Per `V3.5d` item 4, [`V3MarkLoansClosedSheet`](../lib/v3/loans/v3_mark_loans_closed_sheet.dart) renders `"Paid from · <Nickname> ··<last4>"` beneath each picked loan that has a linked account and omits it for unlinked loans, leaving the sheet controls and closing logic unchanged.
- **Income Sheets (`GOES INTO`, [`v3_income_sheets.dart`](../lib/v3/income/v3_income_sheets.dart))**:
  - `V3AddIncomeSheet` (`Every month` `486:12310` and `One-time` `486:12412`), `V3EditSalarySheet` (`Edit salary` / raise `486:12515`), and `V3EditOneTimeIncomeSheet` render `V3AccountChips(place: AccountChipPlace.income)` (`"GOES INTO"`, banks only + `"+ Add account"`), persisting `accountRef` and `clearAccountRef` with `Undo` while keeping Phase 6 goal chips (`"Put some aside? Optional"`) and the SIP raise offer (`"Your pay goes up..."`) omitted.
- **Backwards Compatibility & Stopped Accounts**:
  - Existing bills, subscriptions, loans, and incomes with `accountRef == null` continue working without migration and show no account text. Items already linked to a stopped account (`closedAt != null`) still display that account's label on loan pages, `Mark as closed`, and edit sheets.

---

## 7. Accounts and Cards Pages, Stopped State & Entry Points (`V3.5e`)

- **Pages Built ([`v3_accounts_and_cards_page.dart`](../lib/v3/accounts/v3_accounts_and_cards_page.dart), [`v3_card_page.dart`](../lib/v3/accounts/v3_card_page.dart), [`v3_bank_account_page.dart`](../lib/v3/accounts/v3_bank_account_page.dart), [`account_page_helpers.dart`](../lib/v3/accounts/account_page_helpers.dart))**:
  1. **`Accounts and cards` (`486:33983`)**: `<` back + round `+` ([`openAddAccount`](../lib/v3/accounts/v3_account_sheets.dart)), `"Accounts and cards"`, `"Only what Cove needs. Never your bank login."`, optional `"KEEP IN <BANK>"` / `"FOR <MONTH>"` hero block for the active bank with the most auto-debits (`> 0`), `"Accounts"` with count and `SliverList.builder` rows (`V3IconKey.bank`, `"Bank ··7781"`, `"Yours · 17 auto-debits"`, `"Bank ··2290"`, `"Ancy’s · 1 auto-debit · ₹16,511"`), `"Cards"` with count, `SliverList.builder` rows (owner `V3AvatarStack`, nickname, `"Statement 12 Nov"`, mono cycle total or `"Nothing yet"`), and both footnotes (`"Amounts so far this cycle, from the spends and EMIs in Cove."` and `"Nickname and last 4 only. Cove never connects to your bank."`).
  2. **`Card` page (`486:34073`)**: `<` back + white `"Edit"` pill ([`openEditAccount`](../lib/v3/accounts/v3_account_sheets.dart)), card name, `"Your card · statement on the 12th"` (or `"Ancy’s card · statement on the <N>th"` / `"last day"`), `"NEXT STATEMENT"` and `"PAY BY 2 DEC"`, big mono date (`"12 Nov"`), `"In 22 days."`, hidden Statement Check slot (`V3CardPage.statementCheckSlotKey`, `SizedBox.shrink` in `V3.5e` with `statementCheckSlotBuilder` hook for `V3.5f`), `"On it so far"` with cycle total and `SliverList.builder` over card EMIs (`"Fridge EMI"`, `"EMI · 6 left"` -> [`V3LoanPage`](../lib/v3/loans/v3_loan_page.dart)) and spends newest-first (`"Toit"`, `"Eating out · 20 Oct · You"` -> [`V3SpendDetailPage`](../lib/v3/spends/v3_spend_detail_page.dart)), and `"Card EMIs are paid with the card bill. Pay the bill, then tick it."`.
  3. **`Bank account` page (`486:34200`)**: `<` back + white `"Edit"` pill, `"Bank ··7781"`, `"Yours · salary lands here on the 1st"` (shown **only** when an active income goes into the account), `"KEEP IN HERE"` and `"BY 1 NOV"`, hero amount, `"for 17 auto-debits in November"`, Monday-first `M T W T F S S` day-dot calendar (`26dp` black filled circle with white date for dark days, `6dp` grey dot otherwise) + `"Dark days: money leaves this account."`, `"Auto-debits"` with total and `SliverList.builder` rows (`day` + uppercase `MON`, name, `"Bill"` / `"Subscription"` / lender, mono amount -> loan page or bill sheet), and `"Cove can’t see the balance. It reminds you to top up on the 28th."` using the account's own `topUpDay`.
  4. **`Day one` (`486:36226`)**: `"Accounts and cards"`, `"Know what goes out"`, `"Add the cards with a statement and the account your auto-debits come from."`, `"START HERE"`, step `01` (`V3IconKey.card`, `"Add a card"`, `"Cove checks each statement with you."`) and step `02` (`V3IconKey.bank`, `"Add a bank account"`, `"So EMIs and bills find money waiting."`), and `"Nickname and last 4 only. Cove never connects to your bank."`, with illustrations omitted until Phase 9.
- **SIP-Exclusion Number Differences vs Frames `486:33983` & `486:34200` (`Phase 5 Decision 5`)**:
  - Static frames `486:33983` and `486:34200` include two Phase 6 auto-SIPs on the `25th` (`sav_1` `Emergency fund` `₹15,000` + `sav_2` `Goa trip` `₹10,000` = `₹25,000`). Leaving SIPs out until Phase 6 produces these exact `7` differences in the `today` fixture:
    1. `Accounts and cards` hero amount (`486:33996`): `₹89,459` instead of `₹1,14,459` (`−₹25,000`).
    2. `Accounts and cards` hero subline (`486:33997`): `"17 auto-debits. Your salary lands on 1 Nov, so you’re covered."` instead of `"19 auto-debits..."`.
    3. `Accounts and cards` `Bank ··7781` row subtitle (`486:34008`): `"Yours · 17 auto-debits"` instead of `"Yours · 19 auto-debits"`.
    4. `Bank ··7781` `"KEEP IN HERE"` hero amount (`486:34212`): `₹89,459` instead of `₹1,14,459`.
    5. `Bank ··7781` `"KEEP IN HERE"` subline (`486:34213`): `"for 17 auto-debits in November"` instead of `"for 19 auto-debits in November"`.
    6. `Bank ··7781` November day-dot calendar (`486:34222`): `14` dark days (`[1, 2, 3, 4, 7, 9, 10, 11, 13, 14, 16, 19, 20, 22]`), with `25 Nov` rendered as a small grey dot instead of a black circle (`15` dark days in the frame).
    7. `Bank ··7781` `"Auto-debits"` header & list (`486:34272`..`486:34404`): `₹89,459` across `17` rows ending at `22 Nov Car insurance ₹3,600` (omitting `25 Nov Emergency fund SIP ₹15,000` and `25 Nov Goa trip SIP ₹10,000`).
- **Figma vs Prototype & Unframed Copy Arbitrations (Flagged for Saba / Ancy)**:
  - *List layout (`486:33983` vs `wave2.js:436–451`)*: `wave2.js` experimented with ruled passbooks and horizontal dark card tiles, whereas Figma `486:33983` and `V3.5e` item 1 specify `V3Section` + row lists (`V3IconKey.bank` on bank rows; `28dp` owner `V3AvatarStack` on card rows). Followed Figma + prompt.
  - *Bank calendar dots (`486:34200` vs `wave2.js:495`)*: `wave2.js` reused `billsCal` (`paid: true` green dots), whereas Figma `486:34200` and `V3.5e` item 3 specify `26dp` solid `V3Colors.ink` black circles with white date numbers for dark days and `6dp` `V3Colors.ghost` dots otherwise. Followed Figma + prompt.
  - *Neutral uncovered-bank hero subline (`V3.5e` item 1, unframed)*: When the top auto-debit bank has no covering income (`!summary.isCovered`), [`V3AccountPageHelpers.formatAccountsHeroSubline`](../lib/v3/accounts/account_page_helpers.dart) renders `"<N> auto-debits. First one on <day> <Mon>."` (e.g. `"17 auto-debits. First one on 1 Nov."`), flagged for Saba/Ancy wording confirmation.
  - *Day-one `<` back button (`486:36226` vs `wave4.js:31`)*: Standalone frame `486:36226` omits `<` back, whereas `Accounts and cards` is pushed from `More` (`wave4.js:31` `back: true`). `V3AccountsAndCardsPage` renders `<` back when `ModalRoute.of(context)?.canPop == true` so users pushed from `More` always have an explicit back button (Rule 6), and omits it when mounted at root (`canPop == false`, matching `486:36226`).
- **Stopped State & Entry Points (`V3.5e` items 5 & 6)**:
  - Stopped accounts (`closedAt != null`) appear below active sections under `"Stopped"`, greyed in `V3Colors.midText` (`4.56:1` WCAG AA on `bg`), with `"Stopped"` and no totals; their detail page hides `"Edit"`, omits totals, disables row taps, and offers `"Start tracking again"` (`resumeTrackingAccount` + `3.2 s` Undo toast).
  - Entry points: top `"Accounts and cards"` row on [`ProfileScreen`](../lib/features/profile/profile_screen.dart) (`More`) when `v3ShellProvider` is `true`; standalone `"+ Add account"` chip on [`V3AccountChips`](../lib/v3/accounts/v3_account_chips.dart) after saving (plus tappable toast message inside form sheets); linked account rows in `Bills` (`V3BillSheet` Edit), `Loans` (`V3LoanHowPaidSheet`, `V3LoanTextFieldSheet`, closed-loan `V3LoanPage`), and `Income` (`V3EditSalarySheet`, `V3EditOneTimeIncomeSheet`); `AppShell` `'accounts'` destination; and [`NotificationDetailDispatcher`](../lib/features/notifications/notification_detail_dispatcher.dart) (`openAccountsFromNotification`), keeping floating [`V3Nav`](../lib/v3/shell/v3_nav.dart) (`More`) visible throughout.

---

## 8. Statement Check & Account Reminders (`V3.5f`)

- **Statement Check Card & Sheet ([`v3_statement_check_sheet.dart`](../lib/v3/accounts/v3_statement_check_sheet.dart), [`v3_card_page.dart`](../lib/v3/accounts/v3_card_page.dart), [`account_page_helpers.dart`](../lib/v3/accounts/account_page_helpers.dart))**:
  - **Visibility**: `V3CardPage` shows at most one `V3StatementCheckCard` (`"STATEMENT CHECK"`, `"The 12 Oct statement is in."`, `"Cove has ₹26,872 for it. Does it match?"`, burnt `"Check it"`) when an active card's last statement closing date has strictly passed (`today > statementOn`) and no settled `'matches'` check exists (or an `'off'` check was re-opened by a newly added spend in that cycle). Hidden on/before the statement date, on newly created cards before their first statement closes, and on stopped cards (`closedAt != null`).
  - **`"It matches"` vs `"Something’s off"`**:
    - `"It matches"` records `result: 'matches'` through `AccountsController.recordStatementCheck`, cancels any pending statement-in reminder for `(accountId, statementOn)`, shows `"Saved. Checked · Undo"` (`3.2 s`), and replaces the card with `V3StatementCheckedLine` (`"12 Oct statement checked · matched"` in `V3Colors.goodTextOnBg`, `4.61:1` on `bg`).
    - `"Something’s off"` records `result: 'off'`, closes the sheet, and opens `V3AddFlow.show` (`Add a spend`) with `initialSpendStep2Draft` preselecting that card and setting `When` to `cycle.cycleTo` (the last day of the statement cycle). Saving the missing spend re-opens `evaluateCardStatementIn` (`isIn == true`, `reopenedAfterOffFix == true`) so the card page's Statement check card returns with the updated total and `"Check it"` again.
    - **Replacement & Sync Preservation (No Schema Bump)**: Re-checking `"It matches"` updates the existing `(accountId, statementOn)` row in-place in `LocalStatementChecks` (never duplicating rows or tripping `UNIQUE(account_id, statement_on)` vs `PRIMARY KEY(id)`), tags the replacement ID with `off_` (`'was_off_fixed': true` in `statement_checked` sync payloads, `'restore_exact_id': true` on Undo) so `"12 Oct statement checked · something was off, fixed"` survives SQLite restarts, `.covebackup` restores, and two-device sync without altering schema `v18`. No spend is ever edited or deleted automatically.
- **Calm Account & Card Reminders ([`notification_copy.dart`](../lib/features/notifications/notification_copy.dart), [`account_reminders.dart`](../lib/v3/accounts/account_reminders.dart), [`notification_service.dart`](../lib/features/notifications/notification_service.dart), [`reminders_screen.dart`](../lib/features/reminders/reminders_screen.dart))**:
  1. **Card statement in** (`statementDate + 1 day` at `09:00` local, strictly to `card.ownerUserId`): `"<Card>'s statement is in. Does Cove's ₹26,872 match?"` — omitted when cycle total is `₹0` or already `'matches'`-checked.
  2. **Card bill due** (`payByDate - 1 day` at `09:00` local, strictly to `card.ownerUserId`): `"<Card>'s bill is due tomorrow · ₹26,872"` — **fires for both explicit `dueDay` and inferred `+20`-day pay-by dates** (`allowInferredDueDay: true` by default, matching `V3AccountSheet`'s `"Defaults to 20 days after statement"` and `V3CardPage`'s `"PAY BY"` label; `AccountReminderPlan.isDueDayInferred` records which applied). Omitted when cycle total is `₹0`.
  3. **Bank top-up** (`topUpDay` at `09:00` local, strictly to `account.ownerUserId`): `"Top up Bank ··7781 for November's 17 auto-debits · ₹89,459"` — computed from `V3.5a`'s `computeBankAutoDebitsForMonth` (Phase 6 SIPs excluded, hence `17 auto-debits · ₹89,459` vs the prompt's pre-SIP-exclusion example `19 auto-debits · ₹1,14,459`). Omitted when `autoDebitCount == 0` or `keepInHere == ₹0`.
  - **Routing & Settings Gating**: All three use calm non-red `CoveTokens.light.accentFill` (zero `"overdue"`), route on tap through `AppShell` `'more'` -> `NotificationDetailDispatcher` -> `openAccountsFromNotification` (`V3CardPage` or `V3BankAccountPage`), and are turned off by Notification mute (`muteSubscriptions`), Check-in Reminders all-off, or individual toggles (`Card statements`, `Card bills due`, `Bank top-ups`) in `RemindersScreen` (`ACCOUNTS AND CARDS` section when `v3ShellProvider` is `true`).
  - **Wording Flagged `"Ancy confirms wording"`**:
    - `"<Card>'s statement is in. Does Cove's ₹<amount> match?"` (`composeCardStatementInReminder`)
    - `"<Card>'s bill is due tomorrow · ₹<amount>"` (`composeCardBillDueReminder`)
    - `"Top up <Account> for <Month>'s <N> auto-debit(s) · ₹<amount>"` (`composeBankTopUpReminder`)
    - `RemindersScreen` section/row labels: `"ACCOUNTS AND CARDS"`, `"Card statements"` (`"Day after a card's statement closes"`), `"Card bills due"` (`"Day before a card's pay-by date"`), `"Bank top-ups"` (`"On each bank account's top-up day"`).

## 9. Accounts and cards screens and Stop tracking (`V3.16g`, entry 53)
- **The + asks first.** Accounts' + (and a chip row's `+ Add account` where both a card and an account fit) asks "A card / An account" (`pickAddAccountKind`); the sheet is then **Add a card** or **Add an account**, with "New card" / "New account" at the top right in place of the old Bank account / Card switch. An account's first field is BANK; LAST 4; WHOSE after the schedule rows; **Add card** / **Add account**.
- **Kept without a frame:** a card's schedule line and an account's Top up reminder on row (the top-up reminders need the day).
- **Type, Note and Joint owner** were not built here (no column at v22); V3.21q added the columns at schema v25 (section 11) and V3.21r the screens.
- **No field takes more than four digits of a number.** LAST 4 refuses anything but four digits (never cuts it), and a nickname with five or more digits in a row (spaces or dashes allowed between) is refused with the same line.
- **Link EMIs to this card?** "Link EMIs to <card>?", the line "EMIs that ride on a card bill show on its statement check. Pick the ones on ··3390.", a tick row per matched EMI ("₹4,165 a month · 8 left", all ticked), **Link N EMIs** (off with none ticked) and **Not now**. Only the ticked EMIs get the card.
- **Stop tracking is for accounts only.** The Edit account form has the link "Stop tracking this account"; Edit card has none (cards stopped before stay under Stopped).
- **A stopped account is read only** (692:32876): no pencil; "Stopped tracking on 5 Dec 2026", STOPPED · READ ONLY, "What left it, till then" (each auto-debit still pointing at it, dated on its last due day on or before the stop), the line, and **Track it again**. With nothing linked the list is left out (NO-FRAME). Its row under Stopped reads "Stopped 5 Dec · read only".
- **No data is lost.** Stopping sets `closedAt` only; bills, loans, SIPs, incomes and spends keep their `accountRef` and show the account by name. Pickers for new items skip stopped accounts and keep one an old item already uses. Two copy paths skipped the pickers and now drop a stopped account: Add again (spend) and the saving repeat from the Add picker (`trackedAccountRefOrNull`).

## 10. Passbooks and card faces (`V3.19e`, entries 09, 65, 79)
- **An account is a passbook page, a card is its face.** Details only, never transactions, so any number of accounts stacks the same way. Card faces use the home creator's colour (`cardFaceYours`) or the partner's (`cardFaceTheirs`) on both phones.
- **The type is stored when set, else derived (PROPOSED).** Since V3.21q the passbook shows the account's stored Type; with none, "Salary account" when a running salary goes into the account, "Savings account" otherwise, the same rule as Pays from (`salaryAccountIds`). A joint account would show in all three views.
- **The chip is painted** (`V3CardChipPainter`), so it is crisp at any density.
- **Product name** "Accounts & cards"; the page title is "Accounts" because the longer name does not fit beside the switch and +.

## 11. Type, Note and Joint owner: the data (`V3.21q`, schema v25)
- **What the frames ask** (Add an account / Edit account, prototype `wave9.js` `SHEETS.addAcct`, `wave6.js` `SHEETS.editFields`): BANK (the nickname), LAST 4, TYPE chips **Savings / Salary / Current**, NOTE (free text, e.g. "For the home", "Salary lands here"), and WHOSE **You / <partner> / Joint**. Cards have no Type, Note or Joint (Whose is You / <partner>).
- **Joint owner is a yes or no, not a person.** "Joint" means both people of the home ("Joint, both of you"; both photos; it shows in all three views). Stored as `is_joint` (bool, null = not joint); `owner_user_id` stays the one who holds it for reminders.
- **Columns** (all nullable, null on every older account): `account_type` (`'savings' | 'salary' | 'current'`), `account_note` (trimmed; empty is null), `is_joint`. Local only; the server sees only the encrypted payload.
- **Sync rule:** a payload without a key keeps what the row has (an alpha.12 phone never wipes a field); a key sent as null clears it; a type this build does not know keeps the stored one; unknown keys are ignored.
- **Passbook:** the stored Type, else the worked-out one (salary goes in, else savings). Pays from still reads the worked-out kind (V3.21r decides).
- **Privacy:** the Note and Joint owner are shared with the partner like the rest of the account and never appear in a log, analytics event, notification or crash report (`test/v3/v3_log_privacy_test.dart`, `test/v3/v3_21q_account_fields_test.dart`).

## 12. Type, Note and Joint owner: the screens (`V3.21r`)
- **Where they are asked.** Add an account: TYPE chips under LAST 4 (Savings picked to start), WHOSE You / <partner> / **Joint** (both photos). Edit account: TYPE chips, NOTE (hint "For the home", optional, 40 characters), the same WHOSE. Cards: none. With no partner, Whose is You only (no Joint), as before. Edit's TYPE is chips, not the frame's text field: the Type is one of three (deliberate difference).
- **Where they show.** The passbook: the stored Type, "Joint …" before it for a joint account, both photos, "<you> and <partner>" under NAME. The account's page line: "Joint, both of you" in place of the owner; the stored Type when no income lands there; the Note at the end. The card page and the list's card faces never show them.
- **What a joint account counts for whom.** It shows in all three views. In a person's view its keep-for-auto-debits counts half; Together counts it whole and its "Yours · <partner>'s" line splits it half each (an odd paisa to the viewer). The account's own page counts the whole account. Accounts without a Joint owner count as before.
- **Pays from** still reads the worked-out kind (salary goes in, else savings); not changed here.

## 13. The Note wraps (`V3.21y`, Saba 28 Dec)
- Edit account's NOTE starts on one line and grows as the text needs (`V3IncomeUnderlineTextField(multiline: true)`); the limit stays `kAccountNoteMax` (40). A 40-character Note takes two lines at 393 and 320; at 200% text it takes as many as it needs (more than two; 4 at 320) and nothing is clipped. Save stays in the sheet's scroll body. Add account has no Note (the frames draw it only in Edit). The account page's line already wraps, so a long Note shows in full there.
