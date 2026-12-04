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
  - `markGoalUsed` validates the positive withdrawal magnitude and writes negative `'used'` entries while closing the goal (`reachedOn`, `usedOn`, `closedAt`), with single-step `undo()` that removes every one. **V3.6j:** when the goal's money sits in more than one kind, the amount is split across those kinds in proportion to what the goal put in each (largest remainder, in paise), one entry per kind with that kind's held-with. One entry against the largest kind alone overdrew it, and per-kind clamping left the rest counted in Savings (a ₹50,000 goal held as ₹45,000 gold and ₹5,000 funds left ₹5,000 behind). An explicit `kindKey` still writes a single entry.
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

---

## 5. Savings, Goal & Custom-Kind Sheets (`v3_saving_sheets.dart`, `V3.6c`)

1. **`V3SavingSheet` (`Add · SIP`, `Add · One-time`, `Edit SIP`, `Edit saving`)**:
   - Single sheet with a top-right `"SIP / One-time"` segmented switch in Add mode (replaced by `'SIP'`, `'SIP · STOPPED'`, or `'ONE-TIME'` caps in Edit mode).
   - `"Already investing? Bring it all in →"` (`486:25593`) is gated by `v3BringInFlowLauncherProvider` (default `null`, hidden until `V3.6g` wires the 3-step Bring-in flow).
   - `AccountChipPlace.saving` orders active bank accounts before cards (`Bank ··7781`, `Card ··4521`, `+ Add account`, matching `486:25574` & `486:25715`), with a leading `UPI` chip on `One-time` (`accountRef = null` when paid via UPI).
   - `Folio number` (`V3SavingFolioSheet` + `evaluateSavingFolioField`) accepts only blank or strictly 4 ASCII digits (`0000`..`9999`), rejecting longer or non-numeric strings immediately without truncating and redacting invalid folio strings in `sanitizeSavingFolioLast4`'s `ArgumentError`.
   - `"Stop this SIP"` confirms via `V3StopSipConfirmSheet`, stops the commitment while preserving historical `LocalSavingEntries` & `LocalCommitmentPayments`, and shows a `3.2 s` Undo toast. `"Delete"` is surfaced exclusively when nothing depends on the SIP (`zero` entries and `zero` paid commitment payments), standalone one-time saving (goal not closed/used), or goal (`zero` entries, SIP plans, incomes, or pay allocations).
2. **`V3GoalSheet` (`Add · New goal` `486:25831` & `Edit goal`) & `V3NewSavingKindSheet` (`+ New`)**:
   - Live `"PUT IN EVERY MONTH"` & `"EACH"` card powered by `computeNewGoalHelper` (updating as `HOW MUCH`, `By when`, `Who puts in`, or `Already saved for it` changes).
   - `"Already saved for it"` writes a `'bring_in'` entry against the new goal via `SavingsRepository.addGoal`.
   - `"Save and set up a SIP for it →"` saves the goal, shows the `3.2 s` Undo toast, and immediately opens `openAddSaving(context, tab: V3SavingTab.sip, goalId: createdId)`.
   - `V3NewSavingKindSheet` adds a plain or rate-based (`"Grows at a rate a year"`) `LocalSavingKinds` row, selects it immediately as a chip on `CATEGORY`, and surfaces it in `Portfolio` (`v3HoldingsByKindProvider`) once funded.
3. **Line Icons Instead of Phase 9 Illustrations (`V3.6c` item 6)**:
   - `Add / Edit SIP` (`486:25574` envelope): `V3IconKey.repeat` (`assets/v3/icons/repeat.svg`) inside a `40×40dp` `r12` `V3Colors.paper` icon plate.
   - `Add / Edit One-time` (`486:25715` piggy bank): `V3IconKey.savings` (`assets/v3/icons/savings.svg`) inside a `40×40dp` `r12` `V3Colors.paper` icon plate.
   - `New / Edit goal` (`486:25831` target): `V3IconKey.flag` (`assets/v3/icons/flag.svg`, `color: V3Colors.ink`) inside a `40×40dp` `r12` `V3Colors.paper` icon plate.
   - `+ New` kind sheet: `V3IconKey.tag` (`assets/v3/icons/tag.svg`, `color: V3Colors.ink`) inside a `40×40dp` `r12` `V3Colors.paper` icon plate.
4. **`+` Picker Integration (`486:11897` & `v3_add_picker_sheet.dart`)**:
   - `V3AddFlow` routes the `Saving` tile (`V3AddType.saving`) directly to `V3SavingSheet` (with `<` back-to-picker and `"Discard this?"` protection).
   - When the home has repeatable `'one_time'` saving entries (`v3RepeatableOneTimeSavingsProvider`), `V3AddPickerSheet`'s `"Add again"` section includes a repeatable saving row (`<Goal or Kind>`, `"Savings · both of you · Bank ··7781"`, `"Last ₹5,000"`, matching `486:11897`) that opens `V3SavingSheet` on `One-time` prefilled.

## 6. The Savings Page (`v3_savings_page.dart`, `V3.6d`)

1. **Two layouts, chosen by the top card.** With no missed saving, the page follows `486:24091` / `486:23678`: "Saved from pay", the white "Worth now" card with the growth chart, the Emergency fund block, the Goals / Portfolio tabs, Coming up, History. When a by-you SIP slipped this month, the missed-saving card sits on top and the page follows `486:25090`: "Saved together" (Now / Invested), "Who put it in", the tabs, Coming up, History, "All history". The two sets of frames disagree on the top of the page; Saba decides which is final (see `build/reports/V3.6d.md`).
2. **Goal cards.** Photo slot ("Add a photo", or the device-local photo) in the usual layout; the 40-tick ring with the percent in the missed layout. Both as the frames show them.
3. **Coming up.** Rows (date, goal, kind, "Auto" or a tick circle) while this month has open SIPs; once this month's SIPs are past, next month's SIPs as swipe cards with the month total ("Wed 25 Nov · ₹29,000"), driven by `V3ComingUpSummary.isNextMonthCardMode`.
4. **One card on top.** `resolveV3TopCard` encodes the rule 5 order (missed payment, missed saving, month-end report, payday, statement check). The Savings page feeds it only Savings nudges: missed bills and EMIs show on Home and Loans (`04-states-and-reminders.md`).
5. **Emergency fund buttons.** "Raise the goal to ₹X" writes only on tap, through `SavingsRepository.raiseEmergencyFundGoal`, with Undo. "Keep ₹X" writes nothing and shows the prototype's toast.
6. **Whole rupees on the page.** Rate-based kinds compound to paise; the page rounds worth and growth figures to whole rupees for display. The maths keeps paise.
7. **History on the page** shows the two newest months (as the frames do); "All history" opens the full list (a stub until a later prompt).
8. **Entry points.** `V3SavingsPage.push` / `openV3SavingsPage`, the shell's `savings` destination (`AppShell.maybeNavigateTo(context, 'savings')`), and notification taps with a `saving_*` event type. Money and Home wire their taps in `V3.6i`.
9. **Stubs until later prompts** (debug builds only, showing just the destination's title): goal page and kind page (`V3.6e`), Update values, Did you put it in, Skip this month (`V3.6f`), Bring in what you have (`V3.6g`), All history.

## 7. A Goal and a Kind Up Close (`v3_goal_page.dart`, `v3_saving_kind_page.dart`, `V3.6e`)
- **Goal page states.** On track, missed a month (missed card on top, burnt `"N behind · Done by …"`, bar end and `"Next"` move), reached (reached card, green wording, who put in), no SIP and no date (`"Add a saving"`, no strip, no `"Next"`), emergency fund (`"SIZED FOR YOU"` + V3.6b explanation), closed (read only: no Edit, no cards, no chevrons, no close link). Only one card on top: the missed card wins over the reached card.
- **Gift wording.** `"Bought the gift?"` and `"You did it. The gift is ready."` only when the goal's name contains the word "gift"; every other goal gets `"Used the money?"` and `"You did it."`.
- **Details rows.** No frame for their edits: `Goal` and `Who puts in` open the V3.6c edit goal sheet; `Category`, `Held with`, `Paid from` and `Remind me` open the V3.6c edit SIP sheet for the goal's SIP. `Remind me` shows the day label plus the 9 AM reminder hour (`kCommitmentAdvanceReminderHour`).
- **Close without using it.** `"Used the money? Close the goal →"` asks `"Close this goal?"` / `"The money stays in Savings."`, then calls `SavingsRepository.closeGoal` (no `usedOn`, no negative entry) and shows `"Goal closed"` with Undo. Hidden once a goal is reached (the reached card's `"Mark it used"` takes over, V3.6h). No frame; wording awaits Saba.
- **Next.** Earliest open instalment of the goal's SIPs this month or next. By-you SIPs: `"Reminder that morning"` (0 days before) or `"Reminder on <date>"`; auto-debit: `"Cove marks it saved"` (prototype). The tick link hides while the missed card is on top.
- **Kind page.** The `"Values from"` card shows only when the latest typed value is older than one calendar month (`isSavingTypedValueStale`), never on rate kinds, which show the rate line instead. An empty kind shows only the hero and `"Add a saving"` (opens the sheet with the kind chosen).
- **Performance.** The month strip lays out in one row when every circle fits (circles shrink to 24dp), else it is a lazy horizontal list opening on the `now` month. The kind page shows at most 3 history months and 12 rows; the rest sit behind `"All history →"`.
- **Out of scope.** `"Open it again"` on a closed goal, the All history page, and the Did you put it in / Skip / Mark it used / Keep it saved / Update actions (stubs until V3.6f and V3.6h).


## 8. Did You Put It In, Missed Saving, Update Values & Savings Reminders (`V3.6f`)
- **Did you put it in** (`v3_did_you_put_it_in_sheet.dart`, `486:25433`). Opens from Coming up ticks, the goal page's `"Put it in already? Tick it"`, the SIP reminder and the missed card. `"Yes, I put it in"` writes the instalment as put in by the person who tapped (`savingPutInByForViewer`), with Undo. `"Not yet"` writes nothing and schedules a reminder for 9 AM tomorrow; it shows no toast. `"Skip this month"` writes a skipped record. `"Put in a different amount →"` opens an amount field; Yes then saves that amount. All writes go through the V3.6a repository.
- **Finish months.** For an instalment due today or later, "keep going" keeps the goal's `Done by`, and skipping moves it one month later. For a missed instalment the shown `Done by` already counts the miss, so skipping keeps it and keeping going brings it back one month.
- **Reached.** If a put in takes a goal to its amount, the goal is marked reached (`closeGoal(closeGoalNow: false)`, with `put_in_amount` in the payload). That event tells the partner. Undo removes both writes.
- **Missed card** (`computeMissedSavingItems`). Shows for an active by-you SIP whose due date has passed with no put in, no skip and no tick. It looks back up to 12 months and shows the oldest first, one card at a time. Auto-debit SIPs never produce it, and neither do SIPs linked to a closed goal. It appears on the Savings page and on the goal page (only that goal's SIPs). Home is V3.6i.
- **Update values** (`v3_update_values_sheet.dart`, `486:25491`). One row per kind that has money and is not rate-based. `"was ₹X"` shows only once a row is typed (as in Figma). Blank rows are left alone. Save writes one value snapshot per typed kind, dated today, with Undo. The PPF line shows when any rate kind exists. `"Remind me"` sets the monthly day (31 means the last day).
- **Reminders** (`saving_reminders.dart`). All at 9 AM, through `NotificationPipeline.scheduleLocalReminder`, so the mute and Reminders gates apply.
  - SIP day: `"₹5,000 for Goa today"`, sent only to whoever puts that SIP in.
  - `"Not yet"`: the next day.
  - Auto-debit: only the optional `"1 day before"`.
  - Update values: the 1st, or the chosen day, sent only when typed kinds hold money.
  - Goal reached: by a tick, it goes to the partner through `notify-partner`, and the partner's copy says who. By an auto-debit crossing, it is scheduled locally on both phones.
  - The Reminders screen has three new Savings switches.
  - Phones resync on resume, after each write and when a switch changes; not on a cold launch, same as the account reminders.
  - Tapping a reminder opens the sheet, the goal page or the kind page.
- **Wording to confirm (Ancy).** These lines are new and need Ancy to confirm the wording: `"Did you put in ₹X for <goal>?"` (Not yet), `"₹X for <goal> goes in tomorrow"`, `"<goal> is ready. <who> put in the last of the ₹X."`, the three Reminders rows, and `"Values saved"`.

## 9. Bring in What You Have (`v3_bring_in_sheet.dart`, `saving_bring_in.dart`, `V3.6g`)
- **Three steps, one write.** Step 1 picks kinds (`486:25903`), step 2 runs once per picked kind in chip order (`486:25949`), step 3 shows where you stand (`486:26022`). Nothing is written until `"Done · go to Savings"`. Closing earlier with anything picked or typed asks `"Discard this?"`; `<` and system Back step back inside the flow without asking.
- **What Done writes** (`commitBringIn`): the `+ New` kinds first (`addCustomKind`), then every entry in one `saving_bring_in_recorded` event (`bringInHoldings`), then one SIP per `"Yes, an SIP"` entry through `addSip` (the V3.6c rules: starts on the next due day, `"1 day before"` reminder, Both when there is a partner). One Undo, in the `"Brought in. Cove keeps count from today"` toast, removes all of it in reverse order. If a write fails halfway, the run undoes itself.
- **One value snapshot per kind.** `bringInHoldings` now sums the worth of every entry for a kind (`"Add funds one by one"`) into a single snapshot dated today. Rate kinds (PPF, fixed deposit, a custom kind with a rate) write no snapshot; they compound from today at the typed rate, which also updates the kind's rate.
- **Never duplicates a kind.** Picking a kind that already has money asks `"Add to what's there?"`. Its new snapshot is the kind's worth on that day plus what this run brings in, so what was there is kept, and the new entries sit next to the old ones.
- **Step 3 totals** count only this run, with the same rules as V3.6b (worth today is the typed worth, or the put in for a rate kind). After Done they equal the portfolio's figures for a home that had nothing.
- **Opening Savings.** Done closes every sheet above the page. If the page underneath is not Savings, Savings is pushed and shows the toast itself (the shell's toast host sits under the pushed route).
- **Entry points.** Savings day one card 01, the Portfolio tab's last row `"Bring in what you have"`, and `"Already investing? Bring it all in →"` on the SIP sheet (the V3.6c stub is gone).
- **No illustration.** The briefcase is the v3 `folder` line icon, as on the day one card.
- **Contrast substitution.** The down chip's wash is the new `color.burntTint` `#f3e7e1` (Figma `#e1d4ce` gives burnt text 3.89:1; this gives 4.65:1). The up chip uses `goodTint`.
- **No frame (built from the V3.2c pattern):** `"Add to what's there?"`, the `"Pays from"` sheet (`HOW IT GOES IN` chips plus account chips) and the `"Goal"` sheet (`No goal` plus open goals; no `+ New goal`, because that would write before Done).
- **Wording to confirm (Ancy).** `"Add to what's there?"` body `"<kind> is worth ₹X now. What you bring in is added to it."` with `"Add to it"` / `"Not now"`; the `"RATE"` caps label with `"% a year"`; the step 3 calm lines other than the frame's (`"You keep putting in ₹X a month, and Cove shows the climb from today."` for up or level with SIPs, `"Cove keeps count from today."` with none, `"Markets are down right now. Cove shows the climb from today."` for down with none); the result suffix `"up"`.

## 10. Celebrations: Goal Reached and Fund Full (`saving_celebrations.dart`, `v3_saving_celebration_page.dart`, `V3.6h`)
- **Trigger** (`savingGoalCrossesLine`). A write crosses the line when put in was below the goal's amount before it and is at or above it after. It runs after a SIP instalment (`"Yes, I put it in"`, including `"Put in a different amount"`) and after a one-time saving is added or edited with a goal. Nothing runs at app start or on page open.
- **Shown-on record.** The goal's `reachedOn`, written through `closeGoal(closeGoalNow: false)` and synced (`saving_goal_reached`). A goal with `reachedOn` never crosses again, so two offline phones each raise it once, and a phone that merged the other's record first raises nothing. Raising the amount above what was put in clears `reachedOn` (V3.6a `editGoal`), so the goal can be reached again.
- **Presented from its page.** The write notes the goal (`V3SavingCrossings`); the page that opened the sheet presents it after the sheet closes (`V3SavingCelebrations.presentPending`), through the shared `V3CelebrationQueue`, one at a time. Silent: no sound, confetti or haptic beyond a normal tap. With reduce motion on, the route has no transition.
- **Goal reached** (`486:26221`). Dashed photo slot (`YOUR PHOTO`, the goal name, the device-local photo when set), `GOAL REACHED · <date>`, the title, `"<goal>: ₹X put in over N months."` (first put in to the reached month, both counted), the card, and a footer naming whose goal it is. Gift goals (name contains "gift") use `"The gift is ready"` / `"Bought it?"`; others use `"You did it"` / `"Done with it?"`.
- **Mark it used** writes the negative entry, `usedOn` and `closedAt` (`markGoalUsed`), pops back past the celebration and goal page, and shows `"Used. Goal closed"` with Undo on Savings' toast host.
- **Fund full** (`486:26244`). The `savings` line icon (no illustration), `EMERGENCY FUND · <date>`, `"₹X put away."` plus V3.6b's coverage line, and `"Go for three months?"` only when three months of essentials is above the goal. `"Raise it to"` calls `raiseEmergencyFundGoal` (amount only; the finish month moves with the same SIP) with the V3.6d toast and Undo. Without a SIP the card says only `"Three months is ₹X."`.
- **Acted on.** `"Not yet"`, `"Keep it saved"` and `"Keep ₹3L"` write nothing and are kept on this phone (`v3SavingCelebrationActedProvider`, keyed by goal, amount and reached date), so a raised amount reached again shows again. Mark it used and Raise need no record: they close or un-reach the goal, which syncs.
- **Top card** (rule 5 order: missed payment, missed saving, **goal reached**, month-end report, payday, statement check). Savings shows the first reached, open, un-acted goal's card; the goal page shows its own (`486:24808` wording for goals, the fund card for the emergency fund). While it is on top, the Emergency fund block hides its own Raise/Keep so the page keeps one burnt button.
- **Inferred, for Saba/Ancy:** the non-gift wording `"You did it"` / `"Done with it?"`; the footers `"Your goal. You both see this."` and `"You both see this."` (Both); the Savings top card reuses the celebration's card without naming the goal.

## 11. Savings Switched On Across Money, Income, Home, Reports, Loans and the Bank Page (`V3.6i`)
- **Money:** "Saved", the Savings slice and "Saved so far" read `V3SavingsMoneySource`. "Saved so far" is put in (V3.6b item 9), not worth now; the frame's ₹6.49L is worth now. "Saved so far" opens Savings. With no savings records Money is unchanged.
- **Quick put in** (`saving_quick_put_in.dart`): `putOneTimeSavingIntoGoal` writes a one-time saving dated today, put in by whoever tapped, runs the goal-reached trigger, and Undo reverses both. Its kind is the goal's SIP kind, else the goal's latest entry, else the home's latest entry, else Mutual funds (Saba confirms).
- **Income:** one-time income has "Put some aside? · Optional" goal chips. A goal writes `LocalIncomes.goalRef`, an `ended` pay allocation for the record, and a one-time saving of the full amount, with one Undo. Income writes now keep `goal_ref` on edits. The raise card's "Yes, save half" (on by default, as in 486:13026) opens the SIP sheet with half the raise after Save changes; nothing is written unless that sheet is saved. The Give it a job sheet's Savings row reads "SIPs on the 25th" when every SIP shares a day.
- **Reports:** a past, held month's report shows the "Put it in" left-over card when goals exist. It goes to the emergency fund (else the first goal); several goals show chips. "Put it in" and "Not now" each mark the month handled on this phone (`v3ReportLeftOverHandledMonthsProvider`); Undo brings the card back. When a next-month suggestion card is also due, the left-over card waits, so the report keeps one burnt button.
- **Home:** Savings widget (half) and Goal widget (wide, arc gauge, pages through open goals) are available when there is data. Default order puts Goal before To-do and Savings after Loan-free. "Add a widget" offers Savings but not Goal (486:11634 lists only Savings). The missed-saving card is second in the rule 5 top-card order. The payday card and the payday notification need at least one goal; the notification has its own id.
- **Loans:** the loan-free "Give it a job" card reads `v3HasSavingsGoalsProvider`; "Save half" opens the SIP sheet with half the freed EMI; "Decide on payday" schedules the payday reminder.
- **Bank page:** auto-debit SIPs on the account count in the auto-debit list (goal name, "SIP"), "Keep in here", the day dots, the "By" date, the accounts list and the top-up reminder. SIPs still never count as bills, subscriptions or loans (regression test over Emergency SIP, Nifty 50 Mutual Fund and Gold SIP).

## 12. Edit and Delete From Every Row (`v3_saving_detail_sheet.dart`, `V3.10e`)
- Every row that shows one SIP or one saving opens the same detail sheet (Edit, Delete). Summary rows (a kind on Portfolio, Home widgets, the missed-saving card) keep opening their page or action.
- Deleting a SIP never deletes what it put in. Its `LocalSavingEntries` stay with their kind and goal, so Savings totals, Saved so far and the goal's progress do not drop. The SIP, its plan and its payments go; Undo restores all three. Stop remains for "end it but keep it listed as stopped".
- A put-in whose SIP was deleted stands on its own: it can be edited or deleted like a one-time saving.
- Worth now is typed per kind (Update values), not per SIP, so the detail does not show one. There is no "Ends" field on a SIP; it ends by Stop.

