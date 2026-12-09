# Cove 3.1.0-alpha.8 (`3.1.0-alpha.8+22`) rollout note for Saba

*Release:* `3.1.0-alpha.8+22`. About reads `Cove v3.1-alpha.8 (22) · Designed for Two`, Profile `v3.1-alpha.8`.
*Database:* schema **v22**, unchanged. alpha.8 adds no migration, so nothing runs on install.
*Branch:* `feature/v3-1`, the same branch as alpha.1 to alpha.7. alpha.8 is Phase 17 (V3.17a to V3.17j) on top of `bcc42f68` (release: v3.1-alpha.7), plus its own release commit.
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

Then open More › About on each phone. The label goes from `Cove v3.1-alpha.7 (21)` to **`Cove v3.1-alpha.8 (22)`**.

## 3. What to try

1. **Open Time.** It is the Day view, on today: Day / Week / Month, the week strip and the schedule. The old Time page is gone. At the foot: **Habits today** (Tracker → opens Habits), then **Routines**.
2. **Swipe the Routines line.** One hairline, one dot per routine today (done, next, later). Tap a dot to open the routine; All routines opens the Routines page.
3. **Step the Week.** Week, then ‹ and › on the label row: this week, **the week ahead** (free evenings together) and **the week gone** (how the week went). Go across the month and the year end.
4. **Open a later and a past day.** Tap a day ahead in the strip: FREE TOGETHER (FREE in your own view). Tap a day gone: HOW IT WENT and grey plans.
5. **Habits.** The month at the top (each day's share in green, rest days marked) and the rows by time of day. Open One miss is fine.
6. **Stop a habit, then Start again.** Open a habit › Stop. It moves to **Stopped** at the foot of Habits. Tap **Start again**: day 1 is today, with the old settings; the toast has Undo.
7. **Add a plan with Ask Ancy first.** + › Plan, for both of you, with **Ask Ancy first** on: the button reads Ask Ancy and the plan shows **Waiting for Ancy**. On Ancy's phone, answer it from the Day view or Home. Try Remind Ancy and Cancel the ask too.
8. **Make two plans at the same time.** Add a plan at the same time as one of yours: the clash asks Keep both or Move one.

## 4. What still looks the old way

- File sync, Documents, joining and sign-up are still the earlier versions.

## 5. For your review

- Screens built without a design: `review/unframed-screens/phase17/phase17-list.md` (also `build/reports/V3.17_unframed.md`), 40 items.
- Wording for Ancy to confirm: `build/reports/V3.17j_wording.md`.

## 6. Migrations and functions

None. No Drift migration (schema stays v22), no Supabase migration and no change to `notify-partner`. Nothing to deploy. Asks, rest days and stopped habits use tables v22 already has, and sync like any other row.

## 7. The Git part

Checked with git on 10 Dec: **alpha.1 to alpha.4 are merged and tagged; alpha.5, alpha.6 and alpha.7 are neither.** `main` and `origin/main` are at `810705e7` (release: v3.1-alpha.4). Tags `v3.1.0-alpha.1` to `v3.1.0-alpha.4` exist locally and on origin. There is no `v3.1.0-alpha.5`, `-alpha.6` or `-alpha.7` tag, and `526a3721` (alpha.5), `219079e9` (alpha.6) and `bcc42f68` (alpha.7) are not on `main`. `origin/feature/v3-1` is at `98d58160` (alpha.3).

**Not done before:** the alpha.6 and alpha.7 Git steps (the Phase 14 to 16 reviews were skipped or parked), so alpha.5, alpha.6 and alpha.7 were never tagged and `main` was never moved past alpha.4. Step A below does those first, in order.

`test/v3/failures/` images are often modified in the working tree, so the merge moves `main` without switching branches. It is a fast-forward: `main` is an ancestor of `feature/v3-1`.

### A. Not done before: tag alpha.5, alpha.6 and alpha.7, each on its own release commit

```bash
cd ~/Documents/Personal/Antigravity/Cove
git log --oneline --grep "release: v3.1-alpha" feature/v3-1   # eight release commits, alpha.8 on top
A5=$(git log --format=%h -1 --grep "release: v3.1-alpha.5" feature/v3-1)   # 526a3721
A6=$(git log --format=%h -1 --grep "release: v3.1-alpha.6" feature/v3-1)   # 219079e9
A7=$(git log --format=%h -1 --grep "release: v3.1-alpha.7" feature/v3-1)   # bcc42f68
git tag -a v3.1.0-alpha.5 -m "Cove 3.1.0-alpha.5" $A5
git tag -a v3.1.0-alpha.6 -m "Cove 3.1.0-alpha.6" $A6
git tag -a v3.1.0-alpha.7 -m "Cove 3.1.0-alpha.7" $A7
```

### B. alpha.8: move main and tag the release commit

```bash
git merge-base --is-ancestor main feature/v3-1 && echo fast-forward   # must print fast-forward
A8=$(git log --format=%h -1 --grep "release: v3.1-alpha.8" feature/v3-1)
git branch -f main feature/v3-1
git log --oneline -1 main                          # release: v3.1-alpha.8
git tag -a v3.1.0-alpha.8 -m "Cove 3.1.0-alpha.8" $A8
git tag --points-at main                           # v3.1.0-alpha.8
```

Everything so far is local and can still be undone:

```bash
git branch -f main 810705e7
git tag -d v3.1.0-alpha.5 v3.1.0-alpha.6 v3.1.0-alpha.7 v3.1.0-alpha.8
```

### C. Push. CANNOT BE UNDONE.

The push of `main` and the push of the tags cannot be undone. Once on GitHub, others (and Vercel, if you deploy) can see them. A pushed tag can be deleted, but anyone who fetched it keeps it.

```bash
git push origin main
git push origin v3.1.0-alpha.5 v3.1.0-alpha.6 v3.1.0-alpha.7 v3.1.0-alpha.8
git push origin feature/v3-1        # optional: keeps the branch on GitHub (it is at alpha.3 there)
```

Check afterwards: `git rev-parse main origin/main` prints the same hash twice, and `git ls-remote --tags origin 'v3.1.0-alpha.*'` shows all eight tags.
