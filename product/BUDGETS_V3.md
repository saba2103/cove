# Cove v3 Per-Month & Per-Category Budgets (`LocalBudgetMonths`, Schema v14)

*Status:* Implemented in `V3.2a` (Phase 2, shipping in `3.0.0-alpha.2`)  
*Code:* [`lib/sync/db/app_database.dart`](../lib/sync/db/app_database.dart), [`lib/v3/spends/budget_months.dart`](../lib/v3/spends/budget_months.dart), [`lib/sync/db/local_state_store_impl.dart`](../lib/sync/db/local_state_store_impl.dart), [`lib/sync/sync_engine_impl.dart`](../lib/sync/sync_engine_impl.dart)

---

## 1. Schema (`schemaVersion = 14`, Additive)

Table `LocalBudgetMonths` (`local_budget_months`) stores household spend budgets per calendar month (`'YYYY-MM'`) and per category:

| Column | SQLite Type | Notes |
|---|---|---|
| `home_id` | `TEXT NOT NULL` | Scoped to `LocalHomes.id` |
| `month` | `TEXT NOT NULL` | Canonical `'YYYY-MM'` (`PRIMARY KEY (home_id, month)`) |
| `total` | `REAL NULL` | Overall monthly spend budget (`NULL` when unset or cleared) |
| `category_json` | `TEXT NOT NULL DEFAULT '{}'` | Canonical sorted JSON map `{ "<categoryId>": <positiveAmount> }` |
| `updated_at` | `INTEGER NOT NULL` | UTC timestamp (whole-second Unix epoch) for LWW conflict resolution |
| `updated_by` | `TEXT NOT NULL` | User ID of the member who last wrote this month's budget |

---

## 2. Pure Reading Rule (`resolveBudgetForMonth`)

Implemented as a single pure function in [`lib/v3/spends/budget_months.dart`](../lib/v3/spends/budget_months.dart):

1. **Exact month (`BudgetMonthSource.exactMonth`)**: If a row exists in `LocalBudgetMonths` for month `M`, return its `total` and `categories`.
2. **Carry-forward (`BudgetMonthSource.carriedForward`)**: Otherwise, if one or more rows exist strictly before `M` (`row.month < M`), return the latest prior row's `total` and `categories` (an explicit cleared row with `total: null, categoryJson: '{}'` stops earlier months from carrying forward).
3. **Legacy fallback (`BudgetMonthSource.legacyHomeFallback`)**: Otherwise, fall back to positive `LocalHomes.monthlyBudget` as `total` with empty `categories` (`{}`).
4. **No budget (`BudgetMonthSource.none`)**: Otherwise, `total: null` and `categories: {}`.

Rows with `row.month > M` are never consulted when resolving `M`, so **past months never change when a later month is edited**.

---

## 3. Writing & v2 / Widget Compatibility

- Setting a budget for month `M` (`BudgetMonthsController.setMonthBudget`) writes **only** row `M` in `LocalBudgetMonths`.
- `LocalHomes.monthlyBudget` and `MonthlyBudgetNotifier` (`monthlyBudgetProvider` + `cove_monthly_budget_<homeId>` secure-storage fallback) remain intact for v2 screens (`v3ShellProvider == false`), Home widgets, and Android home-screen widgets.
- Whenever `v3ShellProvider` is **on** and a write changes the resolved total of the **current** month, the same transaction also updates `LocalHomes.monthlyBudget` (and `postCommit` updates `MonthlyBudgetNotifier.updateFromRemote`) so v2 readers and widgets stay in sync.

---

## 4. Sync, Relay & Mixed-Build Behaviour

1. **Outbox, Applied-Events & Tombstones**:
   - Writes travel through `coveEmitActionProvider` → `SyncEngineImpl.dispatchLocalEvent` (client-side libsodium SecretBox AEAD encryption + single atomic SQLite transaction with `LocalOutboxEvents`), `LocalAppliedEvents`, and timestamped `LocalDeletedTombstones` (`budget_month:<homeId>:<month>`).
   - Event types: `budget_month_updated` and `budget_month_deleted` (both marked silent in `LocalStateStoreImpl`, `composeNotification`, and [`supabase/functions/notify-partner/index.ts`](../supabase/functions/notify-partner/index.ts)).
   - **Two-device merge (Last-Write-Wins)**: Concurrent edits to `(home_id, month)` compare `updated_at` at SQLite whole-second resolution (with deterministic `updated_by` tie-breaking when two authors edit within the same second), converging to the exact same row regardless of network arrival order.
2. **Relay Migration**:
   - `public.home_events.event_type` is already unconstrained `TEXT` and `encrypted_payload` is opaque ciphertext, so mixed `v13` and `v14` builds sync without crashing even before any server migration runs.
   - [`supabase/migrations/20261126000000_v3_budget_month_events.sql`](../supabase/migrations/20261126000000_v3_budget_month_events.sql) adds a covering composite index `idx_home_events_home_type_created` and documents the new event types (not applied automatically; applied by Saba).
3. **Cross-Build Safety (`v14 <-> v13`)**:
   - A `v13` build receiving `budget_month_updated` or `budget_month_deleted` hits `default: break;` without crashing.
   - When that `v13` phone later upgrades to `v14`, `SyncEngineImpl.reconcileUnprojectedBudgetMonthEvents` runs once per home on startup (`cove_v14_budget_events_reconciled_<homeId>`) to replay any `budget_month_*` events whose IDs were recorded in `local_applied_events` while on `v13`.

---

## 5. Backup & Restore (`v14` vs `v13`)

- [`BackupSnapshotService`](../lib/features/backup/backup_snapshot_service.dart) exports and restores every table in `db.allTables`, so `local_budget_months` is automatically sealed inside `.covebackup` archives (`schemaVersion: 14`) and restored atomically alongside `markTablesUpdated` stream wakeups.
- Restoring a `v13` (or `v12` / `v11`) backup onto a `v14` build succeeds cleanly with an empty `local_budget_months` table (falling back to `LocalHomes.monthlyBudget`).
- When a **`v14` backup meets a `v13` build**, `BackupCrypto.open` decrypts the envelope, and `BackupSnapshotService.restore` checks `payloadSchema > db.schemaVersion` (`14 > 13`) **before** starting a SQLite transaction, throwing `BackupFormatException('This backup was made by a newer version of Cove. Update the app to restore it.')` and leaving the `v13` database completely untouched.

## Categories: one list (`V3.9g`, 4 Dec 2026, PROPOSED l01)
- **One source.** `v3CategoriesProvider` is the only category list. Every picker (Add chips, Edit spend, Filter spends, Budget setup) and the Categories page read it; `test/v3/v3_category_list_test.dart` scans `lib/v3` and fails if a screen builds its own.
- **Order.** The eight v3 categories in the Add a spend frame's order (`486:15469`: Groceries, Home, Eating out, Pets, Health, Fuel, Travel, Gifts), everywhere. The Filter frame (`486:14221`) and the Budget setup frame (`486:14304`) show another order for the eight; one list means one order, so those two now follow Add (Saba confirms). Then every other category that exists in the data (spends, budgets, v2 custom, Saba's custom), in Saba's order, the rest by spend count. v2 defaults with no spend are left out.
- **Hidden.** Left out of pickers and chips; still counted in totals, the stacked bar, the Categories tab and old spends. A spend being edited, or a category holding a budget amount, keeps its hidden category visible in that sheet.
- **Custom.** A name and one colour from the palette (the eight category colours or the `mid` grey). Nothing is renamed, merged or deleted; old spends keep their category.
- **On this phone only.** There is no relay record type for categories, so custom, hidden and order live in SharedPreferences per home and do not reach the partner's phone. No migration was added. A spend in a custom category still syncs with its category name; the partner's phone shows it in the neutral grey.
