# Cove 3.1.0-alpha.2 (`3.1.0-alpha.2+16`) rollout note for Saba

*Release:* `3.1.0-alpha.2+16`. About reads `Cove v3.1-alpha.2 (16) · Designed for Two`, Profile `v3.1-alpha.2`.
*Database:* schema **v22**, unchanged. alpha.2 adds no migration, so nothing runs on install.
*Branch:* `feature/v3-1`, the same branch as alpha.1. alpha.2 is four commits on top of `e1b99cef` (release: v3.1-alpha.1) plus its own release commit.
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

If the install fails with `INSTALL_FAILED_UPDATE_INCOMPATIBLE`, stop. Do not uninstall.

The label changes from **`v3.1-alpha.1`** (About `Cove v3.1-alpha.1 (15)`) to **`v3.1-alpha.2`** (About `Cove v3.1-alpha.2 (16)`). Check this on both phones after the install.

## 3. What to try

The new Cove must be on (Profile and settings › Try the new Cove).

1. **Cold open.** Swipe Cove away from Recents and open it. The system start screen is plain burnt, and the launch starts on the same burnt with no jump or flash (no centred white loop, no grey screen in Dark theme). Watch the v and e slide out of the o at about 0.7 s: they should glide without a stutter. Then the loop flies into the header on time.
2. **Swipe the missed stack.** Leave two or more payments missed. On Home:
   - swipe the stack up for the next card, down for the previous one; it loops both ways;
   - flick it quickly: it changes even on a short flick;
   - drag it a little and let go: it springs back;
   - scroll Home with your finger on the stack (it changes the card, Home stays) and off it (Home scrolls, the card stays).
   One light tick when the card changes, none on a spring back.
3. **Money left.** Edit Home › Add a widget lists **Money left** last (once this month's income has landed). Add it. Its figure equals the one the Add keypad shows for this month.
4. **Avatars.** The Saba and Ancy photos top left on Home, and everywhere two photos sit together (Next plan, To-do, Routines, the calendar, Whose chips, Mood, sheets): the light ring sits outside the second photo, and both photos are the same size.

## 4. What still looks the old way

alpha.2 changed the launch draw, the missed stack, one widget and the avatar ring. Everything else is as in alpha.1, and these still wait for the rest of 3.1:
- The + in the bar is not yet the one orange + (Phase 13), and the other nav places keep their icons.
- Widget titles are not yet caps labels with icons (change 70, Phase 13).
- Back arrows, the view switch, sheets and pickers, who pays, Money, Time, file sync, Documents and joining look as in 3.0.
- Still v2: About Cove (the changelog page) and What's fresh; Currency, Our home, Activity, the Roadmap and How Cove keeps this private; the QR view inside Pair a new phone and the scan-or-type join page.

## 5. Migrations and functions

**Expected: none, and there are none.** No database migration (schema stays v22), no Supabase migration, and no change to `supabase/functions/notify-partner`. A Home layout saved before keeps its widgets; only a Money left that 3.0.0 saved but never showed is dropped on read.

## 6. Built without a design, and decisions

- **`build/reports/V3.12r_unframed.md`:** three items from V3.12o, each with a 393-wide screenshot. The same list and pictures are in `review/unframed-screens/phase12/` (`phase12r-list.md`, files `01_missed_stack_*` to `03_missed_stack_*`).
- Decisions for you:
  - Up = next, down = previous on the stack (PROPOSED), and the screen-reader words "Show previous missed payment" (PROPOSED).
  - The Android 12+ start screen is plain burnt with no white loop (V3.12n). Keep it, or restore the loop and accept the jump.
  - Money left shows its figure in full (₹2,07,363, as in Figma and the keypad) rather than short like the other widgets; "1 day to payday" (PROPOSED).
  - Still open from alpha.1: the header loop colour, change 70, the partner-name log line.

## 7. Git: for you to run

Run these only after you have checked the build on both phones. The branch is **`feature/v3-1`**, the same one alpha.1 was built on.

**If you have not merged alpha.1 yet** (today `main` and `origin/main` are at `1df0810d`, release: v3.0.0, and no `v3.1.0-alpha.1` tag exists), merge once at this commit and tag both releases. `v3.1.0-alpha.1` stays on `e1b99cef`; `v3.1.0-alpha.2` goes on the release commit.

```bash
cd ~/Documents/Personal/Antigravity/Cove
git switch main
git merge --ff-only feature/v3-1
git log --oneline -1 main                       # release: v3.1-alpha.2
git tag -a v3.1.0-alpha.1 e1b99cef -m "Cove 3.1.0-alpha.1"   # skip if it already exists
git tag -a v3.1.0-alpha.2 -m "Cove 3.1.0-alpha.2"
git tag --points-at main                        # v3.1.0-alpha.2
git tag --points-at e1b99cef                    # v3.1.0-alpha.1
```

**If you already merged alpha.1**, the same `git merge --ff-only feature/v3-1` brings `main` up to alpha.2; then tag only `v3.1.0-alpha.2`.

The merge and the tags are local and can still be undone (`git switch main && git reset --hard 1df0810d && git tag -d v3.1.0-alpha.1 v3.1.0-alpha.2`; if alpha.1 was already merged, reset to `e1b99cef` and delete only `v3.1.0-alpha.2`).

Then push. **CANNOT BE UNDONE:** once `main` and the tags are on GitHub, others (and Vercel, if you deploy) can see them. A pushed tag can be deleted, but anyone who fetched it keeps it.

```bash
git push origin main
git push origin v3.1.0-alpha.1 v3.1.0-alpha.2
git push origin feature/v3-1        # optional: keeps the branch on GitHub
```

Check afterwards: `git rev-parse main origin/main` prints the same hash twice, and `git ls-remote --tags origin 'v3.1.0-alpha.*'` shows both tags.
