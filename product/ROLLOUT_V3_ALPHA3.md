# Cove `v3-alpha.3` (`3.0.0-alpha.3+5`) Rollout Note for Saba

*Release:* `3.0.0-alpha.3+5` (display `Cove v3-alpha.3 (5)`)  
*Database schema:* **v16** (additive migrations from v14 adding **v15** `local_incomes`, `local_income_amounts`, `local_income_receipts` and **v16** `local_money_date_marks`, `local_pay_allocations`)  
*APK path:* `build/app/outputs/flutter-apk/app-release.apk`

---

## 1. Before Installing: Tap "Back Up Now" on Both Phones

Installing `3.0.0-alpha.3+5` upgrades local SQLite from **schema v14 → v16**. Encrypted `.covebackup` snapshots created on v13 or v14 restore cleanly onto v16, whereas a v16 backup cannot be restored onto an older v14/v15 binary (`BackupFormatException` rejects newer schemas safely before touching SQLite). Take a fresh pre-upgrade snapshot on **both** phones first:

1. Open Cove on **Saba's phone** → tap **More** in `V3Nav` (or **Profile** in v2) → scroll to **Backup & restore**.
2. Confirm **Google Drive** says `Connected` and **Recovery Passphrase** says `Set · needed to restore on a new phone`.
3. Tap **Back Up Now** and wait for `Backing Up…` to finish so **Last Backup** shows today's timestamp and size.
4. Repeat steps 1–3 on **Ancy's phone**.

---

## 2. Install in Place with `adb install -r` (NEVER Uninstall)

> [!CAUTION]
> **Never run `adb uninstall com.app.cove` or uninstall Cove from Android Settings (and never run `flutter drive` without `--keep-app-running` against a live phone).** Uninstalling wipes the local SQLite database, the Android Keystore E2EE household symmetric key (`HomeKeyStore`), `SharedPreferences` (including your `Try the new Cove` toggle), and device-local Home photos. Always upgrade in place with `adb install -r`.

1. Check connected phones:
   ```bash
   adb devices -l
   ```
2. Install in place on each phone (`-r` replaces the APK while preserving all SQLite rows, E2EE keys, and preferences):
   ```bash
   # Saba's phone
   adb -s <saba_device_id> install -r build/app/outputs/flutter-apk/app-release.apk

   # Ancy's phone
   adb -s <ancy_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
   ```
3. **Relay & staggered-upgrade safety**:
   - Income, Money date, and Pay-allocation sync use encrypted outbox events (`income_*`, `money_date_mark_*`, `pay_allocation_*`) over the existing blind Supabase relay (`events` table). Two optional partial-index migrations (`supabase/migrations/20261127000000_v3_income_events.sql` and `supabase/migrations/20261128000000_v3_reports_and_allocations_events.sql`) are checked into git for reference and do **not** need to be applied before installing.
   - If one phone upgrades to `v3-alpha.3` before the other, the `v3-alpha.2` phone safely ignores unknown `income_*`, `money_date_mark_*`, and `pay_allocation_*` events; as soon as the second phone upgrades to `v3-alpha.3`, first-launch catch-up replays any already-received Phase 3 events into SQLite automatically.

---

## 3. Confirm "Try the new Cove" Is On

If **Try the new Cove** was already on in `v3-alpha.2`, it stays **on** across `adb install -r`. On a fresh install:

1. Open **Profile** (or **More** in `V3Nav`).
2. Scroll to the bottom — just above `Cove 3.0.0-alpha.3`.
3. Toggle **Try the new Cove** **on**.

---

## 4. What to Try Together in `v3-alpha.3`

1. **Add a salary for each of you**:
   - Tap **Money** in `V3Nav` → tap **`INCOME >`** (or **`Add your income`** if Day one is showing) → tap **`+`** in the top-right of **Income** (`Every month`).
   - Add Saba's monthly salary (`Salary`, employer in `FROM`, monthly amount, payday day in `Comes in on`, `Whose: You`, and check `Ancy sees: The amount` vs `Only the total`), then save (`3.2s` `Undo` toast).
   - Add Ancy's salary from Ancy's phone (or with `Whose: Ancy`) and watch both phones update over encrypted sync.
2. **Add a raise**:
   - On **Income**, tap an existing salary row to open **Edit salary**.
   - Enter a higher amount and pick **`New amount from`** (defaults to the next payday). Notice the helper line confirming the current month and all past months keep their original salary amount, then tap **Save changes**.
3. **Add a one-time income**:
   - Tap **`+`** on **Income** → switch the top-right pill to **`One-time`**.
   - Add a freelance payment, bonus, or gift (`Came in on` today or a future expected date so you can also see **`ON THE WAY`** on the Income page) and save.
4. **Open `Money` (`V3Nav` → `Money`)**:
   - Check the **`INCOME >`** hero, count line (`2 salaries · 1 freelance job`), **`PAYDAY IN`**, and the **`V3SplitBars`** staircase (`Left`, `Others`, `Loans`, `Bills`).
   - Check **`EXPENSES`** (`Bills / Loans / Other` cumulative share bars — tap to push `Spends`) and the status cards (**`Left to spend`**, **`Bills left`**, **`Loan-free in`**) matching Home's exact numbers.
   - Switch months from the top **Month pill** and verify every block updates together; tap **Money** in `V3Nav` to snap back to the current month.
5. **Open the `Income` page**:
   - Tap **`INCOME >`** from **Money** to inspect **`THIS MONTH`**, **`WHERE IT CAME FROM`**, **`ON THE WAY`** (if any upcoming income exists), and **`WHERE THE PAY GOES`** (`Change budget` opens Budget setup with the new **`FROM YOUR PAY`** summary card).
   - Also tap the burnt **`+`** button → **Spend** and type an amount on the keypad to see the live **`Money left`** (`₹before → ₹after`) line under the category chips.
6. **Open last month's report from the month picker & mark it seen on both phones**:
   - On **Money** (or **Spends**), tap the top **Month pill** (`PICK A MONTH`) → tap **`Report`** beside last month.
   - Scroll through the monthly report (`SPENT IN <MONTH>`, `What moved`, `Income and expenses`, `Who spent`, `Where it went`, `Biggest spends`, `Over budget` / `Budgets · All N held`, `FOR <NEXT MONTH>` budget suggestion, and **`Money date`** at the bottom).
   - Tap **`Mark as seen`** on Saba's phone (`You` switches to green **`Seen`** with a `3.2s` `Undo` toast while Ancy shows `Not yet`), then open the same report on Ancy's phone and tap **`Mark as seen`** — both phones will show **`Seen`** for both of you.

---

## 5. What Still Looks v2 & What Waits on Later Phases

- **Still using v2 screens in Light mode inside the v3 shell**:
  - **Bills** (`Bills left` on Money, `All bills →` on Spends, and Home's `Bills` widget → v2 `SubscriptionsScreen`, Phase 4).
  - **Loans** (`Loan-free in` on Money and Home's `Loan-free` widget → v2 `EmiTrackerScreen`, Phase 4).
  - **Savings** (`Saving` on the `+` picker → v2 `AddFlow`, Phase 6).
  - **Time** tab (`V3Nav` → v2 `CalendarScreen`, Phase 8).
  - **More** tab & **Profile** (`V3Nav` / Home gear → v2 `ProfileScreen`, Phase 9).
- **Waiting on later phases**:
  - **Phase 5 (`Accounts & Cards`)**: `"Goes into"` / `"+ Add account"` on income sheets, and card last-four digits on spend payment chips.
  - **Phase 6 (`Savings & Goals`)**: `Saved` bar & `Saved so far` card on Money/Income, `"Put some aside?"` on Add income, `"Give it a job"` sheet & Home payday card (already built and automatically revealed once at least one savings goal exists), the report's left-over `"Put it in"` card, and the SIP offer card when saving a salary raise.
  - **Phase 9 (`Polish & Illustrations`)**: Empty-state, celebration, and Day-one illustration slots remain cleanly omitted (no placeholder boxes).

---

## 6. How to Turn Back to v2 Anytime

1. Tap **More** in `V3Nav` → scroll to the bottom of **Profile** → toggle **Try the new Cove** **off**.
2. Cove immediately restores the v2 navigation bar, Today, v2 Expenses, and your previous theme (`Dark` / `Light` / `System`) with zero data loss.
