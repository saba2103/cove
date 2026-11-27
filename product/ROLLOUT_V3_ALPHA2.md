# Cove `v3-alpha.2` (`3.0.0-alpha.2+4`) Rollout Note for Saba

*Release:* `3.0.0-alpha.2+4` (display `Cove v3-alpha.2 (4)`)  
*Database schema:* **v14** (additive migration from v13 adding `local_budget_months` for per-month and per-category budgets)  
*APK path:* `build/app/outputs/flutter-apk/app-release.apk`

---

## 1. Before Installing: Take "Back Up Now" on Both Phones

Installing `3.0.0-alpha.2+4` upgrades local SQLite from **schema v13 → v14** (`local_budget_months`). Encrypted `.covebackup` snapshots written on schema v14 cannot be restored onto an older v13 binary, so capture a fresh backup on **both** phones (Saba's Fold and Ancy's Pixel 6) before upgrading:

1. Open Cove on **Saba's phone** → go to **Profile** (or **More** in the v3 shell) → scroll to **Backup & restore**.
2. Confirm **Google Drive** says `Connected` and **Recovery Passphrase** says `Set · needed to restore on a new phone`.
3. Tap **Back Up Now** and wait for `Backing Up…` to finish so **Last Backup** shows today's timestamp and size.
4. Repeat steps 1–3 on **Ancy's phone**.

---

## 2. Install in Place with `adb install -r` (NEVER Uninstall)

> [!CAUTION]
> **Never run `adb uninstall com.app.cove` or uninstall Cove from Android Settings.** Uninstalling wipes the local SQLite database, the Android Keystore E2EE household symmetric key (`HomeKeyStore`), `SharedPreferences` (including your `Try the new Cove` toggle), and device-local Home photos. Always upgrade in place with `adb install -r`.

1. Verify connected phones:
   ```bash
   adb devices -l
   ```
2. Install in place on each phone (`-r` replaces the APK while keeping all local data, E2EE keys, and preferences intact):
   ```bash
   # Saba's phone
   adb -s <saba_device_id> install -r build/app/outputs/flutter-apk/app-release.apk

   # Ancy's phone
   adb -s <ancy_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
   ```
3. **Relay & staggered-upgrade safety**:
   - Budget sync uses encrypted outbox events (`budget_month_updated`, `budget_month_deleted`) over the existing blind Supabase relay. An optional index migration (`supabase/migrations/20261126000000_v3_budget_month_events.sql`) is checked into git for reference and does **not** need to be applied before installing.
   - If one phone upgrades to `v3-alpha.2` before the other, `v3-alpha.1` safely ignores unknown `budget_month_*` events; as soon as the second phone upgrades to `v3-alpha.2`, `reconcileUnprojectedBudgetMonthEvents` replays any already-received budget events into `local_budget_months`.

---

## 3. Turn On "Try the new Cove"

In release builds, `v3Shell` (`cove_v3_shell`) defaults to **off** on first install (and stays **on** if you already turned it on in `v3-alpha.1`):

1. Open **Profile** (or **More** in `V3Nav`).
2. Scroll to the bottom — just above `Cove 3.0.0-alpha.2`.
3. Toggle **Try the new Cove** **on** (per-device setting).

---

## 4. What to Try in `v3-alpha.2` (Phase 2: Add a Spend, Spends & Budgets)

- **The new `+` picker & Add a spend**:
  - Tap the burnt **`+`** button to open **What are you adding?** (`Spend`, `Saving`, `Plan`, `To-do`) plus **Add again** (up to 3 deduplicated recent day-to-day spends from your own history; tap one to enter a fresh amount with `"Last time ₹..."`).
  - Tap **Spend** → **Step 1 (`How much?`)**: `SpaceMonoCove` Indian-grouped live readout, paise up to 2 decimals, horizontal category chips (the 8 canonical v3 categories first, followed by any existing v2/custom categories ordered by spend count), and the single live budget note (category over-budget, month over-budget, or `"That’s N days of budget. Worth it? Then go ahead."`).
  - Tap **Next** → **Step 2 (`Whose and how`)**: `Both` / `You` / `Ancy` avatar chips with live split copy, `UPI` / `Card` / `Cash` / `Bank transfer`, **When** (`Today`, `Yesterday`, 7-day strip, `"Pick a date"` past calendar, and `1..12` / `00..59` / `AM–PM` wheels), **Note** (with up to 4 `RECENT` category chips), `"Discard this?"` when closing with unsaved input, and `"Added already?"` same-day duplicate protection.
- **The new `Spends` page (`Money` tab in `V3Nav`)**:
  - **Budget arc card**: Day-to-day spends only (bills, EMIs, and partner transfers stay out), `V3ArcGauge` month pace (`Lasts till`, `Runs out`, or `Ran out` + `Over by` + `Hold big spends`), synchronized with Home's `Spent` widget and headline.
  - **Who spent**: Side-by-side `You` and `Ancy` cards with largest-remainder `%` shares summing to `100%`.
  - **Categories / Daily / All tabs**:
    - **Categories**: Animated stacked category bar, per-category spend counts and budget left/over lines, **Biggest spends** (`01 / 02 / 03` + `"See all →"`), **Bills** foot summary (`"All bills →"`), and tapping any category to open **Category detail** (small budget bar, vs-last-month card, collapsible per-person groups).
    - **Daily**: Monday–Sunday month calendar (`Under` green / `Over` coral / `Today` ink border) → tap any past or current day to open the **Day sheet** (day total vs. daily budget, spends list, and day-anchored `"Add a spend"`).
    - **All**: Lazy newest-first day-grouped list (smooth at 400+ spends) with removable filter chips when filtered.
  - **Spend detail, Edit & Delete**: Tap any spend row to open **Spend detail** → tap **Edit** (or any detail row) to edit amount, category, whose, paid-with, when, or name/note on a single sheet (`"<Partner> will see this change"`), or tap **Delete this spend →** (`3.2s` `Undo` toast restoring the exact same spend ID and timestamp).
  - **Search, Filter & Month picker**:
    - Top-right **magnifying glass** opens local debounced **Search** across title, note, category, and amount (with `"Earlier"` past-month matches) + **Filter sheet** (`WHO`, `CATEGORY`, `PAID WITH`, `MONTH`).
    - Top **Month pill** (`October ⌄`) switches between historical months while keeping each past month's own budget intact; tapping **Money** in `V3Nav` returns to the current month.
  - **Per-month & per-category Budget setup + `"Budget held"` celebration**:
    - Tap **Edit budget** (or `"Set a monthly budget"` on Day one) to set a monthly total and optional per-category budgets (`Repeats · Every month`, `Warn me at 70% / 80% / 90%`, `Last month’s budget` shortcut when applicable, and `0` / empty = no budget). Changing this month's budget carries forward to future months without rewriting past months, and syncs encrypted to your partner's phone.
    - At the first open after a completed month stayed within budget (`spent <= budget`), Cove shows the silent one-time **Budget held** celebration (`"Put it in"` / `"Not now"` / `"Read <Month>’s report →"`).

---

## 5. What Is Deferred or Still Looks v2

- **No illustration artwork yet**: Empty-state and celebration illustration slots (`Day one` on Spends, `Budget held`) are cleanly omitted so release builds never show placeholder boxes.
- **Waiting for Phase 3 (`Income & Money Overview`)**:
  - `"Money left"` under the Add keypad and `"From your pay"` inside Budget setup are intentionally omitted until Income lands in Phase 3.
  - Tapping **Money** in `V3Nav` opens **Spends** directly until Phase 3 places the Money overview above it.
  - Tapping `"Put it in"` on **Budget held** or `"01 Add your income"` on Day one closes/shows a quiet stub until Phase 3/4 Savings & Income land.
- **Waiting for Phase 5 (`Accounts & Cards`)**: The payment chip reads plain **`Card`** (no `··4521` card last-four digits yet).
- **Still using v2 screens in Light mode inside the v3 shell**:
  - **`Saving`**, **`Plan`**, and **`To-do`** tiles on the `+` picker open the existing v2 `AddFlow` steps (`commitment`, `event`, `task`) wrapped inside the v3 sheet frame.
  - **`All bills →`** at the foot of Spends and Home's **Bills** / **Loan-free** widgets open the existing v2 **Commitments / Subscriptions** screens (Phase 4).
  - **`Time`** tab → existing v2 **Calendar** screen (Phase 6).
  - **`More`** tab & Home's **Settings** gear → existing v2 **Profile** screen (Phase 7).
  - **Home `Photo` widget** remains device-local (not synced over the relay and not in Drive backups yet).

---

## 6. How to Turn Back to v2 Anytime

1. Tap **More** in `V3Nav` → scroll to the bottom of **Profile** → toggle **Try the new Cove** **off**.
2. Cove immediately restores the v2 floating bar, Today, v2 Expenses, and your previous theme (`Dark` / `Light` / `System`) with zero data loss; current-month budget totals set in v3 are mirrored onto `LocalHomes.monthlyBudget` so v2 Expenses stays in sync.
