# Cove v3 Income Data Architecture (`LocalIncomes`, Schema v15)

*Status:* Implemented in `V3.3a` (Phase 3, shipping in `3.0.0-alpha.3`)  
*Code:* [`lib/sync/db/app_database.dart`](../lib/sync/db/app_database.dart), [`lib/v3/income/income_data.dart`](../lib/v3/income/income_data.dart), [`lib/sync/db/local_state_store_impl.dart`](../lib/sync/db/local_state_store_impl.dart), [`lib/sync/sync_engine_impl.dart`](../lib/sync/sync_engine_impl.dart)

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
