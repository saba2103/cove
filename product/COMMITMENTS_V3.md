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
