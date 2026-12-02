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
