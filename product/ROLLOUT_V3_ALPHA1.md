# Cove `v3-alpha.1` (`3.0.0-alpha.1+3`) Rollout Note for Saba

*Release:* `3.0.0-alpha.1+3` (display `Cove v3-alpha.1 (3)`)  
*Database schema:* **v13** (additive migration from v12 adding `local_home_layouts`)  
*APK path:* `build/app/outputs/flutter-apk/app-release.apk`

---

## 1. Before Installing: Take "Back Up Now" on Both Phones

Installing `3.0.0-alpha.1+3` upgrades local SQLite from **schema v12 → v13**. Always capture a fresh encrypted Google Drive snapshot on **both** phones (Saba's Fold and Ancy's Pixel 6) before running `adb install`:

1. Open Cove on **Saba's phone** → go to **Profile** → scroll to **Backup & restore**.
2. Confirm **Google Drive** says `Connected` and **Recovery Passphrase** says `Set · needed to restore on a new phone`.
3. Tap **Back Up Now** and wait for `Backing Up…` to finish so **Last Backup** shows today's time and size.
4. Repeat steps 1–3 on **Ancy's phone**.

---

## 2. Install in Place with `adb install -r` (NEVER Uninstall)

> [!CAUTION]
> **Never run `adb uninstall com.app.cove` or uninstall Cove from Android Settings.** Uninstalling deletes the local SQLite database, the Android Keystore E2EE household symmetric key (`HomeKeyStore`), local preferences, and device-local Home photos. Always upgrade in place with `adb install -r`.

1. Verify connected phones:
   ```bash
   adb devices -l
   ```
2. Install in place on each phone (`-r` replaces the APK while keeping all app data and keys intact):
   ```bash
   # Saba's phone (e.g. wireless ADB or USB serial from `adb devices`)
   adb -s <saba_device_id> install -r build/app/outputs/flutter-apk/app-release.apk

   # Ancy's phone
   adb -s <ancy_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
   ```

---

## 3. Turn On "Try the new Cove"

In release builds, `v3Shell` (`cove_v3_shell`) defaults to **off** so Cove opens into your familiar v2 experience right after upgrading:

1. Open **Profile** (tap your avatar on Today, or the Profile destination).
2. Scroll to the very bottom of **Profile** — directly below **Account** (`Sign out, leave or delete`) and just above `Cove 3.0.0-alpha.1`.
3. Tap **Try the new Cove** (or flip its switch on).
4. **Note**: This setting is **per device** (stored locally in `SharedPreferences`), so turning it on on Saba's phone will not change Ancy's phone until she turns it on too.

---

## 4. What Is New in `v3-alpha.1` vs. What Still Looks v2

### What is new (Phase 0 Foundation + Phase 1 Shell & Home)
- **Light-only look & v3 design tokens**: Warm `#e8e8e8` canvas, white `paper` and soft `mist` `100%`-squircle cards, `Urbanist` prose, and custom `SpaceMonoCove` tabular numbers + `₹` (`K`/`L` compact amounts on widgets). Turning on **Try the new Cove** forces **Light mode** across the whole app.
- **Floating `V3Nav` bar + detached burnt `+` button**: Four places (`Home`, `Money`, `Time`, `More`) with the sliding black active pill + white label, plus tapping active `Home` to scroll back to the top.
- **New `Home` screen (live from your real records)**:
  - **Header**: Overlapping B&W avatar stack, live uppercase household names, and top-right **Settings** gear.
  - **Headline through the day**: Priority engine (`One EMI/payment slipped by` → `Welcome home` on Day one → `Payday! A fresh month.` on the 1st → `<Month> ran over budget.` → Morning `Free together from <time>` / Afternoon spend pace / Evening `Free at <time>` / Night habits left or `All done for today`).
  - **Missed-payment card**: Pinned above the grid whenever an active commitment's due date has passed (`Mark it paid` with `3.2s` Undo toast, or `Remind me tonight` scheduling one calm local notification at **9 PM / `21:00`** today with toast `"Cove reminds you at 9 PM"`).
  - **Seven live Home widgets**:
    1. **Spent** (`half`): Tick-bar share of your monthly budget, `"of ₹..."` budget pill, compact spent figure (turns `burnt` only when over budget).
    2. **Bills** (`half`): Next unpaid commitment with inline tap-to-mark-paid check + Undo, plus `All paid!`, `Nothing due`, and empty states.
    3. **Next plan** (`wide`): Next calendar event or scheduled routine today with `V3TimeStrip` pin (or `"Nothing planned yet."`).
    4. **Habit** (`half`, tall): Per-person habit selector (`"Show the streak for"` sheet), day countdown ring (`< 3h` urgent arc), tap-flame check-in with Undo, real streak count, and `M–S` week dots.
    5. **To-do** (`wide`): Open count, first two open items with inline completion checkboxes + Undo, and `"Add to the list"`.
    6. **Loan-free** (`half`, `burnt`): Real final EMI month (`"Aug ’29"`), remaining vs. total EMI amounts, and `V3Candles` staircase (hidden automatically when the home has 0 active EMIs).
    7. **Photo** (`half`): Couple photo picked from your gallery (`"Add a photo of you two"`). **Device-local for now** — stored only on the phone where you pick it, not synced to your partner and not in Drive backups yet.
  - **Edit Home & Add a widget (`Schema v13`)**: Tap `"Edit Home"` at the bottom of Home to drag-and-drop reorder (or tap a card for `Move earlier / Move later / Remove`), tap `"−"` to take a widget off Home (with Undo), or tap `"Add a widget"` to preview and add removed widgets. Your layout is **yours alone** (never synced to your partner's phone) and **is** saved inside encrypted Google Drive backups.
  - **Hidden until later phases**: `Big days`, `Goal`, `Savings`, and `Money left` widgets stay hidden until their data/screens land in later phases; Month-end report and Payday `"Give it a job"` cards arrive in Phase 3.

### What still looks v2 (shown in Light mode inside the v3 shell until its phase)
- **Money** tab → existing v2 **Expenses** screen (rebuilt in Phases 2–3).
- **Time** tab → existing v2 **Calendar** screen (rebuilt in Phase 6).
- **More** tab & Home's top-right **Settings** gear → existing v2 **Profile** screen (rebuilt in Phase 7).
- **Burnt `+` button** & `"Add to the list"` → existing v2 one-question-at-a-time **Add** flow (rebuilt in Phase 2).
- **Tapping any Home widget** (`Spent`, `Bills`, `Next plan`, `Habit`, `To-do`, `Loan-free`), push notifications, and Android home-screen widgets → opens the existing v2 screen or detail sheet in Light mode.

---

## 5. How to Turn It Off

You can switch back to v2 at any second with zero data loss:

1. In the bottom `V3Nav` bar, tap **More** (the fourth `⊞` icon) — or tap the **Settings** gear at the top-right of **Home**.
2. Scroll to the bottom of **Profile** and toggle **Try the new Cove** **off**.
3. Cove immediately restores the v2 floating bar, Today screen, and your previous v2 theme (`Dark` / `Light` / `System`). Your v3 Home layout (`LocalHomeLayouts`) and device-local photo stay saved on disk for whenever you turn **Try the new Cove** back on.
