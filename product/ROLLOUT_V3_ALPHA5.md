# Cove `v3-alpha.5` (`3.0.0-alpha.5+7`) Rollout Note for Saba

*Release:* `3.0.0-alpha.5+7` (display `Cove v3-alpha.5 (7)`)  
*Database schema:* **v18** (additive migration from v17 adding `local_accounts`, `local_statement_checks`, and nullable `local_expenses.account_ref`, with **zero auto-backfill** so no existing spend, bill, loan, or income gains an account on its own, and a SQLite `CHECK` enforcing strict 4-digit `last4` only)  
*APK path:* `build/app/outputs/flutter-apk/app-release.apk`

---

## 1. Before Installing: Tap "Back Up Now" on Both Phones

Installing `3.0.0-alpha.5+7` upgrades local SQLite from **schema v17 → v18** (or **v15 / v16 → v18** if jumping from an earlier alpha). Encrypted `.covebackup` snapshots created on `v15`, `v16`, or `v17` restore cleanly onto `v18`, whereas a `v18` backup is cleanly refused on an older `v17` build (`BackupFormatException` aborts before touching SQLite, keys, or preferences). Take a fresh pre-upgrade snapshot on **both** phones first:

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
   - Accounts, statement checks, and `account_ref` links sync end-to-end encrypted (`account_upsert`, `account_delete`, `statement_check_upsert`, `statement_check_delete`, plus `account_ref` / `account_ref_cleared` on spend, commitment, and income payloads) over the existing blind Supabase relay (`events` table). Five optional partial-index migrations (`supabase/migrations/20261126000000_v3_budget_month_events.sql`, `20261127000000_v3_income_events.sql`, `20261128000000_v3_reports_and_allocations_events.sql`, `20261128120000_v3_commitments_events.sql`, and `20261202000000_v3_accounts_events.sql`) are checked into git for reference and **have NOT been applied** to live Supabase (`event_type` is un-constrained `TEXT`, so the relay works today without applying them).
   - If one phone upgrades to `v3-alpha.5` (`v18`) before the other (`v17`), both phones keep exchanging spends, bills, loans, and income without crashing or losing rows: `v17` safely ignores `account_*` / `statement_check_*` events and extra `account_ref` keys, `v18` preserves existing `accountRef` links when a `v17` phone edits a shared item, and first-launch catch-up (`reconcileUnprojectedV18AccountEvents`) replays any skipped `v18` account events as soon as the second phone upgrades.

---

## 3. Confirm "Try the new Cove" Is On

If **Try the new Cove** was already on in `v3-alpha.4`, it stays **on** across `adb install -r`. On a fresh install:

1. Open **More** in `V3Nav` (or **Profile** in v2).
2. Scroll to the bottom — just above `Cove 3.0.0-alpha.5`.
3. Toggle **Try the new Cove** **on**.

---

## 4. What to Try Together in `v3-alpha.5`

1. **Add a bank account and a credit card**:
   - Open **More** → tap **Accounts and cards** (starts on the Day-one screen until you add your first account or card).
   - Tap **Add a bank account** (or `+` in the top-right → **Bank account**): enter a nickname (e.g. `Bank` or `HDFC Salary`), enter **4 digits** (`LAST 4 DIGITS` — try typing 5+ digits to confirm Cove blocks anything longer than 4 digits and explains why), pick **Whose** (`You` or `Ancy`), check **Top up reminder on** (`28th of every month` by default), and tap **Save account**.
   - Tap `+` → **Card**: enter a nickname (e.g. `HDFC Regalia` or `Amex`), 4 digits, **Whose**, **Statement day** (`1st`–`31st` or `Last day`), and optional **Payment due day** (leave optional blank to see the `+20 days` inferred pay-by date, or set an explicit day), then tap **Save account**.
2. **Check the EMI link offer (`"Link N EMIs to <Card>?"`)**:
   - When you save a card whose nickname matches existing unlinked Card EMIs (for example `Amex` matching `"Amex card"` EMIs, or `HDFC Regalia` matching `"HDFC card"` EMIs belonging to that owner), Cove opens **`Link N EMIs to <Card>?`** listing the matching EMIs with **`Link them`** and **`Not now`**. Nothing is ever linked unless you tap **`Link them`**.
3. **Pick a card or bank account on a spend, a bill, a loan, and an income**:
   - **Spend**: Tap the burnt `+` button → **Spend** → enter an amount & category → on Step `2/2`, pick your card chip under **`PAID WITH`** (or tap **`+ Add account`** right in the strip) and save. Add a second spend right after to see Cove remember the card you just used (and open **Spends → Search / Filter** to filter by that card).
   - **Bill / Subscription**: Open **Money → Bills** → tap an existing bill/subscription (or `+` to add one) → pick a bank under **`PAID WITH`** for `Autopay` or a card/bank for `I pay it`, and save.
   - **Loan**: Open **Money → Loans** → open an auto-debit bank loan, a manual (`I pay it`) loan, and a `Card EMI` → link an account/card via **`Edit`** or **`Details → Pays from / Card`** (`"Keep it in Bank ··7781 by then."` appears on linked auto-debit loans, and Card EMIs show `"On your <Card> bill, every <N>th..."`). Also open **All loans → Close early**, tick loans, and check per-loan **`Paid from · <Account>`** on the `Mark as closed` sheet.
   - **Income**: Open **Money → Income** → edit your salary and link your salary bank account under **`GOES INTO`** (`"Your salary lands on 1 Nov, so you're covered."` then lights up on **Accounts and cards** and **Bank ··7781**).
4. **Open both pages (`Bank` and `Card`)**:
   - On **Accounts and cards**, inspect the top **`KEEP IN <BANK>`** hero block, **Accounts**, and **Cards** cycle totals, then tap into your **Bank account** page (`KEEP IN HERE`, Monday-first dark-day calendar `"Dark days: money leaves this account."`, date-ordered **Auto-debits**, and top-up reminder footer) and your **Card** page (`NEXT STATEMENT`, `PAY BY`, **`On it so far`** EMIs + spends, and **`Edit`** → `Stop tracking` / `Start tracking again` with `Undo`).
5. **Run a statement check both ways (`"It matches"` and `"Something's off"`)**:
   - Open a card whose most recent statement day has already passed this month to see the **`STATEMENT CHECK`** card (`"The <D Mon> statement is in. Cove has ₹… for it. Does it match?"`) → tap **`Check it`**.
   - **Way 1 (`It matches`)**: Tap **`It matches`** → see `"Saved. Checked · Undo"` and the green **`"<D Mon> statement checked · matched"`** line (tap **`Undo`** on the toast to bring the check card back).
   - **Way 2 (`Something's off`)**: Tap **`Check it`** → tap **`Something's off`** → Cove opens **Add a spend** preselected to that card with **When** set to the last day of that statement cycle. Save the missing spend, watch the **`STATEMENT CHECK`** card return with the updated Cove total, tap **`Check it`** → **`It matches`**, and see **`"<D Mon> statement checked · something was off, fixed"`**.
6. **See and configure the three new calm reminders**:
   - Open **More → Reminders** (under Check-in Reminders) to see the three individual toggles (**`Card statements`**, **`Card bills due`**, and **`Bank top-ups`**, all on by default):
     1. *Day after statement day (`9:00 AM`)*: `"<Card>'s statement is in. Does Cove's ₹… match?"` (to the card's owner; skipped at `₹0`).
     2. *Day before pay-by date (`9:00 AM`)*: `"<Card>'s bill is due tomorrow · ₹…"` (to the card's owner, for both explicit and inferred `+20d` due dates; skipped at `₹0`).
     3. *Bank top-up day (`9:00 AM` on `topUpDay`, default `28th`)*: `"Top up <Bank> for <Month>'s N auto-debits · ₹…"` (to the bank account's owner; skipped at `₹0`).
   - *Note for Ancy:* Exact wording of these three reminders is flagged in `product/ACCOUNTS_V3.md` so you can tweak phrasing anytime.

---

## 5. Screens & Sheets Built Without Dedicated Figma Frames

The Phase 5 Figma file had frames for the populated overview (`486:33983`), Card page (`486:34073`), Statement check sheet (`486:34128`), Bank page (`486:34200`), and Day one (`486:36226`), while the **Add and Edit account sheets** (and their companion confirmation/offer modals) did not have standalone Figma frames and were built from the `V3.2c` / `V3.4d` / `V3.4h` v3 sheet pattern (`icon2/bank` & `icon2/card` `40×40dp` `r12` plates, `24dp` squircle top, `Discard this?` guard):

1. **Add account / Add card sheet (`V3AccountSheet`)**: Top **`Bank account / Card`** segmented switch, `NICKNAME`, `LAST 4 DIGITS` (`··` prefix, strict 4-digit validation), `WHOSE` (`You` / `Ancy`), `Statement day` + optional `Payment due day` (Card) or `Top up reminder on` (Bank), live preview helper line, and `Save account`.
2. **Edit account / Edit card sheet (`V3AccountSheet`)**: Top `BANK ACCOUNT` / `CARD` caps label, editable fields, `Save changes`, secondary `Stop tracking` button, and quiet `Delete account` / `Delete card` action.
3. **Day picker sheet (`V3AccountDayPickerSheet`)**: `1st`–`31st` grid + `Last day` (and `Clear optional due day` when editing a card's optional due day).
4. **Stop tracking & Delete confirmation sheets (`V3StopAccountConfirmSheet`, `V3DeleteAccountConfirmSheet`, `V3CannotDeleteAccountSheet`)**: Confirms stopping tracking, confirms deleting an unlinked account, or offers **`Stop tracking instead?`** listing the exact count of linked spends/bills/loans/incomes when you tap delete on a linked account.
5. **EMI link offer sheet (`V3EmiLinkOfferSheet`)**: Post-save **`"Link N EMIs to <Card>?"`** card list with **`Link them`** and **`Not now`**.

---

## 6. What Still Looks v2 & What Waits on Later Phases

- **Still using v2 screens in Light mode inside the v3 shell**:
  - **Savings** (`Saving` on the `+` picker → v2 `AddFlow`, Phase 6; existing SIPs/savings commitments remain untouched in SQLite).
  - **Time** tab (`V3Nav` → v2 `CalendarScreen`, Phase 8).
  - **More** tab & **Profile** (`V3Nav` / Home gear → v2 `ProfileScreen`, with the **Accounts and cards** tile wired in; full v3 `More` tab arrives in Phase 8 / Profile in Phase 9).
  - **`Plan`** and **`To-do`** tiles on the `+` picker (v2 `AddFlow` until Phases 7–8).
- **Waiting on later phases**:
  - **Phase 6 (`Savings & Goals`)**: SIP auto-debit rows (`Emergency fund`, `Goa trip`) on **Bank** pages and **Accounts and cards** `"Keep in here"` totals, `"PUT SOME ASIDE?"` goal chips on **One-time income**, `"Put half into a SIP"` raise card on **Edit salary**, and `"Give it a job"` on the `Loan-free` celebration.
  - **Phase 8 (`Time & More`)**: Native v3 **More** tab (`V3MorePage`) replacing v2 `ProfileScreen`.
  - **Phase 9 (`Polish & Illustrations`)**: Bespoke isometric illustrations on Day-one pages (`Accounts and cards · Day one`, `Bills · Day one`, `Spends · Day one`) and celebrations remain omitted with zero placeholder boxes.

---

## 7. How to Turn Back to v2 Anytime

1. Tap **More** in `V3Nav` → scroll to the bottom of **Profile** → toggle **Try the new Cove** **off**.
2. Cove immediately restores the v2 navigation bar, Today, v2 Expenses, v2 Subscriptions, v2 EMI Tracker, and your previous theme (`Dark` / `Light` / `System`) over the exact same SQLite database with zero data loss.
