# Cove `v3-alpha.4` (`3.0.0-alpha.4+6`) Rollout Note for Saba

*Release:* `3.0.0-alpha.4+6` (display `Cove v3-alpha.4 (6)`)  
*Database schema:* **v17** (additive migration from v16 adding `20` nullable columns on `local_subscriptions` + `local_commitment_payments`, back-filling `kind`, `loan_type`, `due_day`, `first_emi_month`, and `inferred` loan payment rows while leaving every v2 column and every savings/SIP row untouched)  
*APK path:* `build/app/outputs/flutter-apk/app-release.apk`

---

## 1. Before Installing: Tap "Back Up Now" on Both Phones

Installing `3.0.0-alpha.4+6` upgrades local SQLite from **schema v16 → v17** (or **v15 → v17** if jumping from an older test build). Encrypted `.covebackup` snapshots created on `v15` or `v16` restore cleanly onto `v17`, whereas a `v17` backup cannot be restored onto an older `v16` binary (`BackupFormatException` refuses newer schemas before touching SQLite, keys, or preferences). Take a fresh pre-upgrade snapshot on **both** phones first:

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
   - Bills, subscriptions, loans, and per-month payment records sync end-to-end encrypted (`subscription_*` + `commitment_payment_*`) over the existing blind Supabase relay (`events` table). Four optional partial-index migrations (`supabase/migrations/20261126000000_v3_budget_month_events.sql`, `20261127000000_v3_income_events.sql`, `20261128000000_v3_reports_and_allocations_events.sql`, and `20261128120000_v3_commitments_events.sql`) are checked into git for reference and **have NOT been applied** to live Supabase (`event_type` is un-constrained `TEXT`, so the relay works today without applying them).
   - If one phone upgrades to `v3-alpha.4` (`v17`) before the other (`v16`), the two phones exchange `subscription_*` events without crashing or losing any bill or EMI: `v16` ignores `commitment_payment_*` events and extra v17 JSON keys cleanly, `v17` preserves all v17 columns when applying a `v16` update, and first-launch catch-up (`reconcileUnprojectedV17CommitmentEvents`) replays any skipped `v17` events as soon as the second phone upgrades.

---

## 3. Confirm "Try the new Cove" Is On

If **Try the new Cove** was already on in `v3-alpha.3`, it stays **on** across `adb install -r`. On a fresh install:

1. Open **More** in `V3Nav` (or **Profile** in v2).
2. Scroll to the bottom — just above `Cove 3.0.0-alpha.4`.
3. Toggle **Try the new Cove** **on**.

---

## 4. What to Try Together in `v3-alpha.4`

1. **Check that each old bill and loan got the right kind**:
   - Open **Money** → tap **`BILLS LEFT`** to open **Bills**, and switch across **`All`**, **`Monthly bills`**, and **`Subscriptions`**. Check that recurring household bills landed in `Monthly bills`, streaming/apps/gym services landed in `Subscriptions`, and SIPs / mutual funds are **not** shown here (they stay tucked away for Phase 6). If any bill or subscription landed in the wrong bucket, tap it to open its edit sheet and flip the top **`Monthly bill / Subscription`** switch.
   - Open **Money** → tap **`LOAN-FREE IN`** to open **Loans** → tap **`All loans >`**. Check the stacked **`MERCHANT EMIS` / `CARD EMIS` / `BANK LOANS`** bars and inspect each loan's subtitle (`<Lender> · <Type>`). If an NBFC or card EMI inferred the wrong `TYPE` (`Bank loan`, `Card EMI`, or `Merchant EMI`), tap the loan → tap **`Edit`** in the top-right → pick the right `TYPE` chip and tap **`Save changes`**.
2. **Add a bill and a loan**:
   - On **Bills**, tap **`+`** in the top-right, add a monthly bill or yearly subscription (`Repeats` → `Every year` shows the monthly set-aside line), save (`3.2s` `Undo` toast), and confirm it syncs to the other phone.
   - On **Loans**, tap **`+`** in the top-right, add a loan (`Bank loan`, `Card EMI`, or `Merchant EMI`; pick `Tenure` and `EMIs already paid` to see the live `LAST EMI` / `LEFT TO PAY` card and `LOANS, SHARE OF YOUR PAY` bar), save, and see the **`JUST ADDED`** badge on **Loans** / **All loans**.
3. **Mark one paid and undo**:
   - Tap an unpaid bill on **Bills** (or tap **`Paid already? Mark it paid`** on a loan page, or tap the tick on Home's **Bills** widget) to open **`Did you pay ₹… ?`** (also try **`Paid a different amount`** on a variable bill like electricity).
   - Tap **`Yes, I paid it`**, watch the **`Saved. … · Undo`** toast appear and the numbers update across **Bills / Loans / Money / Home**, then tap **`Undo`** and confirm everything steps right back (and if it was the last bill of the month, notice the silent **`Every bill is paid`** celebration).
4. **Miss one on purpose**:
   - Add (or edit) a manual (`I pay it`) bill or loan with a **`Due on`** day earlier this month so its cycle is past due and unmarked.
   - Check the pinned **`Missed ₹… for <Name>`** card on **Home**, **Loans** (or **Bills**), and the loan's own page, tap **`Not yet`** inside **`Did you pay it`** (or **`Remind me tonight`**) to schedule tonight's `9:00 PM` reminder, then mark it paid to clear the card everywhere.
5. **Close one early and undo**:
   - Open **Loans** → **`All loans >`** → tap **`Close early`** on the `"Want more in hand each month?"` card (or tap **`Close it early`** at the bottom of any loan page).
   - Tick one or more loans to watch **`more in hand every month`**, **`OVER THE NEXT YEAR`**, and **`TO CLOSE THEM NOW`** update live → tap **`Mark N as closed`** → confirm **`Mark closed`**.
   - Dismiss the silent **`Loan closed`** celebration, inspect the **`N loans closed`** banner on **All loans** (and the updated monthly total across **All loans / Loans / Money / Home**), then tap **`Undo`** on the toast or on the banner (or **`Reopen`** at the foot of the closed loan's page the same day) to restore it cleanly.
6. **Open `Loans` and `All loans`**:
   - On **Loans**, inspect the **`LEFT TO PAY`** curve (`Today` marker + `Loan-free · <Mon ’YY>`), **`Share of your pay`** (`40%` calm mark), **`LOAN-FREE IN`**, **`Your plan`** (`Smallest first`; add interest rates or `No-cost` to unlock `Costliest first`), and tap **`No extra / +₹2K / +₹5K / +₹10K`** under **`ROLL EACH CLOSED EMI INTO THE NEXT LOAN`** to see how many months sooner you finish.
   - Tap **`All loans >`**, switch between **`By who`**, **`Ends first`**, and **`Biggest`**, and fold/unfold **`You`** and **`Ancy`**.

---

## 5. What Still Looks v2 & What Waits on Later Phases

- **Still using v2 screens in Light mode inside the v3 shell**:
  - **Savings** (`Saving` on the `+` picker → v2 `AddFlow`, Phase 6; existing SIPs/savings commitments remain untouched in SQLite).
  - **Time** tab (`V3Nav` → v2 `CalendarScreen`, Phase 8).
  - **More** tab & **Profile** (`V3Nav` / Home gear → v2 `ProfileScreen`, Phase 9).
  - **`Plan`** and **`To-do`** tiles on the `+` picker (v2 `AddFlow` until Phases 7–8).
- **Waiting on later phases**:
  - **Phase 5 (`Accounts & Cards`)**: `"Paid with"` / `"Paid from"` / `"Pays from"` account and card last-four chips, `"+ Add account"`, and `"Keep it in Bank ··7781 by then"` on bills, loans, and Close early (`accountRef` is stored as `NULL` for now).
  - **Phase 6 (`Savings & Goals`)**: `"Give it a job"` card on the `Loan-free` celebration page (automatically revealed once at least one savings goal exists), `Saved` bar & `Saved so far` card on Money/Income, and the `Savings` Home widget / page.
  - **Phase 9 (`Polish & Illustrations`)**: Bespoke isometric illustrations on Day-one pages and celebrations (`Every bill is paid`, `Loan closed`, `Loan-free`) remain omitted with zero placeholder boxes.

---

## 6. How to Turn Back to v2 Anytime

1. Tap **More** in `V3Nav` → scroll to the bottom of **Profile** → toggle **Try the new Cove** **off**.
2. Cove immediately restores the v2 navigation bar, Today, v2 Expenses, v2 Subscriptions, v2 EMI Tracker, and your previous theme (`Dark` / `Light` / `System`) over the exact same SQLite database with zero data loss.
