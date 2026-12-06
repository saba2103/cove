# Cove 3.1.0-alpha.1 (`3.1.0-alpha.1+15`) rollout note for Saba

*Release:* `3.1.0-alpha.1+15`. About reads `Cove v3.1-alpha.1 (15) · Designed for Two`, Profile `v3.1-alpha.1`.
*Database:* schema **v22**, unchanged. Phase 12 adds no migration, so nothing runs on install.
*Branch:* `feature/v3-1` (Phase 12, from `main` at `1df0810d`).
*APK:* `build/app/outputs/flutter-apk/app-release.apk`
*Do the steps in this order.* Steps marked **CANNOT BE UNDONE** have no way back once done.

---

## 1. Back up now, on both phones

1. Open Cove, then More › your photo › Profile and settings › **Backup and restore**.
2. Check that Google Drive is connected and the recovery passphrase is set.
3. Tap **Back up now** and wait until Last backup shows today.
4. Do the same on Ancy's phone.

## 2. Install in place on both phones. Never uninstall.

> [!CAUTION]
> Never run `adb uninstall com.app.cove`, never uninstall Cove from Settings, and never run `flutter drive` against a phone without `--keep-app-running`. An uninstall wipes the database, the encryption key, paper files, Mood photos and voice notes, and Home photos.

**Ancy's phone needs at least 1 GB free outside Cove** (Settings › Storage) before the install.

```bash
adb devices -l
adb -s <saba_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
adb -s <ancy_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
```

The label changes from `v3` (About `Cove v3-alpha.9 (14)`) to **`v3.1-alpha.1`** (About `Cove v3.1-alpha.1 (15)`). Check this on both phones after the install.

## 3. What to try

The new Cove must be on (Profile and settings › Try the new Cove).

1. **Cold open.** Swipe Cove away from recents and open it. The screen is burnt, the loop draws itself, then it flies into the header between SABA and ANCY while Home rises in, the bar last.
2. **From the background.** Press Home, wait, and open Cove again. Nothing replays; Home is simply there.
3. **The Welcome wheel.** On a fresh install or a spare profile, swipe the wheel through money, loans and time. Start and I have an invite work as before.
4. **Four new widgets.** Edit Home › Add a widget: add Mood, Documents, Routines and Free together. Each shows your own records.
5. **Over budget.** Add a test spend that takes the month over budget. The Spent widget gets a red outline, a warning sign and "₹… over". Then undo it by deleting the test spend (open it › Delete, and let the toast's Undo run out). The widget goes back to normal.
6. **Missed payments.** Leave two or three payments missed (a bill, an EMI, a saving). Home shows a stack and "N payments slipped by. Sort them today." Tap each card: a bill opens Bills, scrolled to it and marked for a moment; an EMI opens its loan; a saving opens its goal. Back returns to the stack as it was. Tap the peeking edge to bring the next card up.
7. **Day one.** On a fresh profile, open day one on any tab. There is one burnt step; the rest wait under THEN. Tap the burnt step.
8. **The app icon.** The white loop on burnt, on the launcher and in notifications.

## 4. What still looks the old way

Phase 12 changed Home, the launch, Welcome and day one only. These wait for the rest of 3.1:
- The + in the bar is not yet the one orange + (Phase 13), and the other nav places keep their icons.
- Widget titles are not yet caps labels with icons (change 70, Phase 13).
- Back arrows, the view switch, sheets and pickers, who pays, Money, Time, file sync, Documents and joining look as in 3.0.
- Still v2: About Cove (the changelog page) and What's fresh; Currency, Our home, Activity, the Roadmap and How Cove keeps this private; the QR view inside Pair a new phone and the scan-or-type join page.

## 5. Migrations and functions

**Expected: none, and there are none.** Phase 12 adds no database migration (schema stays v22), no Supabase migration, and no change to `supabase/functions/notify-partner`. The Supabase steps from `ROLLOUT_V3_0_0.md` section 3 are unchanged: apply whatever you had not applied then.

## 6. Built without a design, and wording

- **`build/reports/V3.12_unframed.md`:** every Phase 12 screen and state with no frame, each with a 393-wide screenshot and what to check. The same list and pictures are in `review/unframed-screens/phase12/` (`phase12-list.md`).
- **`build/reports/V3.12l_wording.md`:** every new Phase 12 string, with the 16 PROPOSED ones for Ancy to confirm.

## 7. Decisions still open

- The header loop: ink (built) or burnt (Figma, change 13, the prototype).
- Change 70 (caps widget titles with icons): Phase 13?
- `partner_profile_controller.dart:157` logs the partner's name when it purges a bad cache (v2 code, before Phase 12). Remove the name?
- The PROPOSED words and the NO-FRAME states in section 6, and the V3.12k stack decisions (one missed saving per SIP; EMIs, then savings, then bills; "Still to go" kept over "Due").

## 8. Git: for you to run

Run these only after you have checked the build on both phones. The branch is **`feature/v3-1`**. `main` and `origin/main` are both at `1df0810d` (release: v3.0.0), where `feature/v3-1` started, so the merge is a fast-forward.

```bash
cd ~/Documents/Personal/Antigravity/Cove
git switch main
git merge --ff-only feature/v3-1
git log --oneline -1 main           # release: v3.1-alpha.1
git tag -a v3.1.0-alpha.1 -m "Cove 3.1.0-alpha.1"
git tag --points-at main            # v3.1.0-alpha.1
```

The merge and the tag are local and can still be undone (`git switch main && git reset --hard 1df0810d && git tag -d v3.1.0-alpha.1`).

Then push. **CANNOT BE UNDONE:** once `main` and the tag are on GitHub, others (and Vercel, if you deploy) can see them. A pushed tag can be deleted, but anyone who fetched it keeps it.

```bash
git push origin main
git push origin v3.1.0-alpha.1
git push origin feature/v3-1        # optional: keeps the branch on GitHub
```

Check afterwards: `git rev-parse main origin/main` prints the same hash twice, and `git ls-remote --tags origin v3.1.0-alpha.1` shows the tag.
