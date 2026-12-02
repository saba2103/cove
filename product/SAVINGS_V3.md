# Cove v3 Savings Architecture (`Schema v19`)

This document records the additive Drift schema v19 data model, privacy invariants (four-digit folios, device-local goal photos, strictly local private commitments), pure paise-safe reading rules, repository write contracts, mixed-version `v18 <-> v19` sync behaviour, and `.covebackup` snapshot guarantees introduced in Phase 6 (`V3.6a`).

---

## 1. Additive Drift Schema v19 (`app_database.dart`)

Phase 6 bumps `AppDatabase.currentSchemaVersion` from `18` to `19` (`34` tables total, snapshot in [`drift_schemas/drift_schema_v19.json`](../drift_schemas/drift_schema_v19.json)) with **zero back-fill** on upgrade from `v18` or `v17`:

1. **`LocalSavingKinds` (`local_saving_kinds`)**:
   - `id` (`TEXT PRIMARY KEY`), `home_id` (`TEXT NOT NULL`, indexed via `idx_local_saving_kinds_home`)
   - `key` (`TEXT NOT NULL` — fixed keys for the nine built-ins `'mutual_funds'`, `'indian_stocks'`, `'international_stocks'`, `'gold'`, `'silver'`, `'crypto'`, `'fixed_deposit'`, `'ppf'`, `'nps'`; custom kinds added via `"+ New"` get their own UUID `id` and `key`)
   - `name` (`TEXT NOT NULL`), `rate_pct` (`REAL NULL` — annual interest rate percentage used by `'ppf'`, `'fixed_deposit'`, or rate-based custom kinds)
   - `created_at` (`INTEGER NOT NULL`), `created_by` (`TEXT NOT NULL`), `archived_at` (`INTEGER NULL`)
   - `UNIQUE(home_id, key)`
2. **`LocalSavingGoals` (`local_saving_goals`)**:
   - `id` (`TEXT PRIMARY KEY`), `home_id` (`TEXT NOT NULL`, indexed via `idx_local_saving_goals_home`)
   - `name` (`TEXT NOT NULL`), `target_amount` (`REAL NOT NULL`), `target_month` (`TEXT NULL` — `'YYYY-MM'`)
   - `put_in_by` (`TEXT NOT NULL DEFAULT 'both'` — `'both' | 'you' | 'ancy'`), `is_emergency_fund` (`INTEGER NOT NULL DEFAULT 0`)
   - `started_on` (`TEXT NOT NULL` — `'YYYY-MM-DD'`), `note` (`TEXT NULL`)
   - `reached_on` (`TEXT NULL`), `used_on` (`TEXT NULL`), `closed_at` (`INTEGER NULL`)
   - `created_at` (`INTEGER NOT NULL`), `created_by` (`TEXT NOT NULL`), `updated_at` (`INTEGER NOT NULL`)
   - **Device-local goal photo**: Goal cover photos are stored exclusively on-device in [`SavingGoalPhotoStore`](../lib/v3/savings/saving_data.dart) (`SharedPreferences` path map keyed by `(homeId, goalId)`) and never occupy a synced SQLite column or outbox payload.
3. **`LocalSavingPlans` (`local_saving_plans`)**:
   - `subscription_id` (`TEXT PRIMARY KEY` — 1:1 companion row keyed to the `LocalSubscriptions` row where `isSavingsCommitment == true`)
   - `kind_key` (`TEXT NOT NULL`), `held_with` (`TEXT NOT NULL DEFAULT ''`), `goal_ref` (`TEXT NULL`, indexed via `idx_local_saving_plans_goal`)
   - `how_it_goes_in` (`TEXT NOT NULL DEFAULT 'auto'` — `'auto' | 'by_you'`), `starts_on` (`TEXT NOT NULL` — `'YYYY-MM-DD'`)
   - `fund_name` (`TEXT NOT NULL DEFAULT ''`), `folio` (`TEXT NULL CHECK (folio IS NULL OR folio GLOB '[0-9][0-9][0-9][0-9]')`)
   - `who_puts_in` (`TEXT NOT NULL DEFAULT 'both'` — `'both' | 'you' | 'ancy'`)
4. **`LocalSavingEntries` (`local_saving_entries`)**:
   - `id` (`TEXT PRIMARY KEY`), `home_id` (`TEXT NOT NULL`, indexed via `idx_local_saving_entries_home`)
   - `kind_key` (`TEXT NOT NULL`), `held_with` (`TEXT NOT NULL DEFAULT ''`)
   - `amount` (`REAL NOT NULL` — positive for put-in, negative for goal-used withdrawal), `on_date` (`TEXT NOT NULL` — `'YYYY-MM-DD'`)
   - `source` (`TEXT NOT NULL` — `'sip' | 'one_time' | 'bring_in' | 'used'`)
   - `subscription_ref` (`TEXT NULL`), `due_on` (`TEXT NULL` — `'YYYY-MM-DD'`), `UNIQUE(subscription_ref, due_on)` (at most one SIP instalment entry per due date, while SQLite permits multiple `(NULL, NULL)` one-time/bring-in/used rows)
   - `account_ref` (`TEXT NULL`), `goal_ref` (`TEXT NULL`, indexed via `idx_local_saving_entries_goal`)
   - `put_in_by` (`TEXT NOT NULL DEFAULT 'both'` — `'you' | 'ancy' | 'both'`), `matures_on` (`TEXT NULL`), `note` (`TEXT NULL`)
   - `created_at` (`INTEGER NOT NULL`), `created_by` (`TEXT NOT NULL`)
5. **`LocalSavingValues` (`local_saving_values`)**:
   - `id` (`TEXT PRIMARY KEY`), `home_id` (`TEXT NOT NULL`, indexed via `idx_local_saving_values_home_kind`)
   - `kind_key` (`TEXT NOT NULL`), `worth` (`REAL NOT NULL`), `as_on` (`TEXT NOT NULL` — `'YYYY-MM-DD'`)
   - `created_at` (`INTEGER NOT NULL`), `created_by` (`TEXT NOT NULL`)
   - Rate-based kinds (`'ppf'`, `'fixed_deposit'`) compound automatically from `ratePct` and never require a `LocalSavingValues` row.
6. **Existing Goal Links Reused**:
   - `LocalIncomes.goalRef` (v15) and `LocalPayAllocations.goalRef` (v16) are reused directly without schema duplication.

---

## 2. Privacy & Legacy Reading Rules (`saving_models.dart`)

- **Four-Digit Folio Rule (`Rule 7`)**:
  - Cove never stores or syncs full folio numbers, demat IDs, or PANs. `folio` accepts only `null` or strictly four ASCII digits (`^\d{4}$`), enforced at four layers: `sanitizeSavingFolioLast4` validator, `SavingsRepository.addSip` / `editSip`, `LocalStateStoreImpl` inbound sync projection (which strips malformed remote folios to `null`), and SQLite `CHECK (folio IS NULL OR folio GLOB '[0-9][0-9][0-9][0-9]')`.
- **Legacy Savings Commitments (`"SIP, kind not set"`, `V3.6a` item 1)**:
  - Upgrading to `v19` performs **zero** back-fill. Existing savings commitments (`sav_1`, `sav_2`, `sav_3` on `LocalSubscriptions` where `isSavingsCommitment == true` and `kind == null`) have no `LocalSavingPlans` row until the user opens and saves them (`SavingsRepository.editSip`).
  - Until then, `resolveSavingSip` / `resolveAllSavingSips` return `isKindUnset == true` and `kindDisplayLabel == 'SIP, kind not set'`, while `computeSavedFromPayMonthPaise` (`"Saved from pay"` & Money's `"Saved"`) and `computeUpcomingSipItems` (`"Coming up"`) continue counting them, and `computeBillsOverview` / `computeLoansOverview` continue excluding them.
- **Holdings `"Worth now"` & Rate Compounding (`computeHoldingsByKind`)**:
  1. When a typed `LocalSavingValue` snapshot exists on or before `today`: `worthNow = latestTypedValue.worth + net entries strictly after latestTypedValue.asOn` (so new SIPs or one-time savings added after typing values immediately raise worth without waiting for next month's value update).
  2. Otherwise, when `kind.isRateBased` (`ratePct > 0`, e.g. `'ppf'` at `7.1%` or `'fixed_deposit'` at `7.0%`): `computeRateCompoundedWorthPaise` compounds each entry monthly from `onDate` to `today`. *(Note: on the `21 Oct 2026` household fixture, monthly compounding yields `₹74,693.03` for PPF and `₹58,900.59` for Fixed deposit vs the prototype's hardcoded round `₹75,000` / `₹60,000`.)*
  3. Otherwise falls back to `netPutIn` (`worthFallsBackToPutIn = true`).
- **`Who put it in` (`computeWhoPutInBreakdown`)**:
  - `'you'` credits `youPaise`, `'ancy'` credits `ancyPaise`, and `'both'` splits evenly in paise (`half = p ~/ 2`, odd paisa to `you`), with percentages computed via `largestRemainderShares` so `youSharePct + ancySharePct == 100`.

---

## 3. Repository Writes, Sync, Mixed-Version Safety & Backup (`saving_data.dart`)

- **Paise-Safe Positive Validation**:
  - Every repository write validates amounts in integer paise (`requirePositiveSavingAmount`), rejecting `0`, negative numbers, `< ₹0.005`, `NaN`, and `Infinity`.
  - `markGoalUsed` validates the positive withdrawal magnitude and writes the sole negative entry (`amount: -usedAmount`, `source: 'used'`) while closing the goal (`reachedOn`, `usedOn`, `closedAt`), with single-step `undo()`.
- **Stop vs Delete Guards**:
  - `stopSip` sets `isActive = false` and `closedAt = nowUtc`, keeping `LocalSavingPlans` and all historical `LocalSavingEntries` & `LocalCommitmentPayments` intact.
  - `deleteSip` succeeds only when zero put-in entries or paid commitment payments exist; otherwise it returns `SipDeleteOutcome.hasHistoryOfferStop` with `.stopInstead()`.
  - `deleteGoal` succeeds only when zero entries, SIP plans, incomes (`goalRef`), or pay allocations (`goalRef`) depend on it; otherwise it returns `GoalDeleteOutcome.hasDependentsOfferClose`.
- **Private Commitments Strictly Local**:
  - Whenever `LocalSubscription.isPrivate == true`, `addSip`, `editSip`, `stopSip`, `deleteSip`, and `recordSipInstalmentPutIn` / `Skipped` / `Missed` execute strictly inside a local SQLite transaction with **zero** `LocalOutboxEvents` emitted, and `getSavingPlansForHome` / `getSavingEntries` filter them by `createdBy == currentUserId`.
- **Encrypted Sync & `v18 <-> v19` Compatibility**:
  - Outbox event types: `saving_kind_upserted`, `saving_kind_archived`, `saving_goal_added`, `saving_goal_updated`, `saving_goal_closed`, `saving_goal_deleted`, `saving_goal_reached`, `saving_plan_upserted`, `saving_plan_deleted`, `saving_entry_upserted`, `saving_entry_deleted`, `saving_values_updated`, `saving_value_deleted`, and `saving_bring_in_recorded` (unapplied relay index migration in [`supabase/migrations/20261203000000_v3_savings_events.sql`](../supabase/migrations/20261203000000_v3_savings_events.sql); `saving_goal_reached` added to [`supabase/functions/notify-partner/index.ts`](../supabase/functions/notify-partner/index.ts), requiring a `notify-partner` redeploy when Phase 6 ships).
  - Second-granularity LWW metadata for `LocalSavingKinds`, `LocalSavingPlans`, `LocalSavingEntries`, and `LocalSavingValues` is tracked in `LocalDeletedTombstones` under `saving_lww:<namespace>:<id>` so concurrent offline edits (including two phones ticking the same `(subscriptionRef, dueOn)` SIP instalment) converge deterministically without schema bloat.
  - **What a `v18` build does when receiving `v19` events**: `v18`'s `LocalStateStoreImpl` ignores unknown `saving_*` events cleanly via `default: break;` without crashing, while continuing to project `subscription_*` and `commitment_payment_*` (with `isSavingsCommitment == true` keeping SIPs out of Bills & Loans). Upon upgrading to `v19`, [`SyncEngineImpl.reconcileUnprojectedV19SavingsEvents`](../lib/sync/sync_engine_impl.dart) replays missed `saving_*` events into all five new tables.
- **`.covebackup` Snapshot Behaviour (`v19` on `v18`)**:
  - [`BackupSnapshotService`](../lib/features/backup/backup_snapshot_service.dart) generically exports and restores all `34` Drift tables (`schemaVersion: 19`).
  - Older `v11..v18` `.covebackup` files restore cleanly onto `v19` with empty savings tables.
  - **What a `v19` backup does on a `v18` build**: `BackupSnapshotService.restore()` checks `if (payloadSchema > db.schemaVersion)` (`19 > 18`) at the very start of `restore()` — before opening a SQLite transaction or touching `HomeKeyStore` — and throws `BackupFormatException('This backup was made by a newer version of Cove. Update the app to restore it.')`, leaving the `v18` build's existing SQLite rows and keys untouched.

---

## 4. Pure Savings Maths (`saving_maths.dart`, `V3.6b`)

[`lib/v3/savings/saving_maths.dart`](../lib/v3/savings/saving_maths.dart) implements all pure, paise-safe Phase 6 calculations (with Riverpod providers in [`saving_providers.dart`](../lib/v3/savings/saving_providers.dart)):

1. **Portfolio & Per-Kind Worth (`computePortfolioSummary`, `computeTypedValuePreview`)**:
   - **Put in** = positive entries minus `'used'` withdrawals (`putInPaise`).
   - **Worth now**: latest typed `LocalSavingValue` on or before `today` plus net entries strictly after `asOn`; if no typed value, monthly compounding from each entry's `onDate` (`completedMonths` taking short `28`-day months into account) at `ratePct` (`7.1%` PPF, `7.0%` FD); otherwise falls back to `putInPaise`.
   - Sorted by `worthNowPaise` descending; `"9 kinds · worth now"` counts only kinds with positive net put-in or worth (`netPutInPaise > 0 || worthNowPaise > 0`). Negatives always format with `U+2212` (`−`) via `formatCoveAmount()` and surface `"Down for now. That’s normal for markets."`.
2. **Saved from Pay (`computeSavedFromPay`)**:
   - Monthly SIP instalments over `MonthIncomeFigures.regularPay` (one-time savings and brought-in amounts excluded), `10%` benchmark (`"4% of pay. 10% would be ₹51K a month."` / `"12% of pay. That’s the habit that grows."`), and the `0 / 10 / 20%` bar; returns `"no pay set"` with `bar == null` when `regularPay <= 0`.
3. **Long-Horizon Projection (`projectCompoundWorthPaise`, `computeSavingsProjection`)**:
   - Monthly compounding at `8%` a year (`r = 0.08 / 12`) to the December four years on (`'${now.year + 4}-12'`, `"₹20.3L by Dec ’30"` for `w0 = ₹6,48,500`, `sip = ₹19,000`, `m = 50`), counting only active SIPs whose `startsOn <= today` (`computeStartedMonthlySipPaise`), and returning past monthly points from the earliest entry plus future projected points.
4. **Goals, Month Strip, Catch-Up & New-Goal Helper (`computeGoalMaths`, `computeGoalMonthStrip`, `computeNewGoalHelper`)**:
   - Computes `percentThere`, `leftToPutIn`, `everyMonth`, `monthsLeft`, `doneByLabel` (`"Done by May 2027"`), `byMonthLabel` (`"By May 2027"`), `startsLabel` (`"Starts 25 Nov"`), `"No date"`, `behindCount` (`"1 behind"` on missed/skipped months, offset when caught up), catch-up line (`"Put in ₹8,000 in November to catch up. Done by Jan again."`), `reachedOnDateKey` derived from the entry crossing `targetAmount`, the `Month by month` circle strip (`putIn | missed | now | ahead`, `"5 of 9 in"`, `"Put in ₹5,000 a month and it’s done by Dec."`, `"Every month in. January needed just ₹500."`), and the New-goal live helper (`"Put in every month ₹21,429, each ₹10,715, 14 months, from November. Done by Dec 2027."`).
5. **Emergency Fund (`computeMonthlyEssentials`, `computeEmergencyFundSummary`, `SavingsRepository.raiseEmergencyFundGoal`)**:
   - Monthly essentials = `bills + EMIs + Groceries budget` (or 3-month average of Groceries spends across `[M-3..M-1]` when unbudgeted); `"Sized for you"` = `3 × essentials` (`₹8,91,651` -> `"₹8.92L"`); coverage in weeks under `2` months (`"covers 3 weeks"`) and in months from `2` months up. Pure read never mutates; `"Raise the goal to"` writes exclusively on tap through `SavingsRepository.raiseEmergencyFundGoal` with `Undo`.
6. **Who Put It In, Coming Up, Maturing Savings, History & Money Snapshot**:
   - `computeWhoPutInForGoal` / `computeWhoPutInForSavings` split `'both'` evenly in paise and deduct `'used'` withdrawals proportionally to each member's contributions to that goal so `you + ancy == netPutIn` holds across all of Savings.
   - `computeComingUpSummary` (this month & next, `"Auto"` vs `"tick"`, `"first one"`, and next-month card mode `"Wed 25 Nov · ₹29,000"`), `computeMaturingSavingsInMonth`, `computeSavingHistoryByMonth` (newest month and newest entry first, exact month totals), and `computeMoneyPageSavingsFigures` / `V3SavingsMoneySource` (`"Saved"` = monthly SIP total, `"Where the pay goes"` Savings slice, `"Saved so far"` = cumulative net put-in, and `MoneySavingsSnapshot.noData()` on an empty home).
