# Cove 3.1.0-alpha.10 (`3.1.0-alpha.10+24`) rollout note for Saba

*Release:* `3.1.0-alpha.10+24`. About reads `Cove v3.1-alpha.10 (24) · Designed for Two`, Profile `v3.1-alpha.10`.
*Database:* schema stays **v23**. No migration: nothing runs on the first start.
*Supabase:* **nothing new** in this release: no SQL file and no function change.
*Branch:* `feature/v3-1`. alpha.10 is Phase 19 (Documents, Accounts & cards, Mood, To-do, empty states; V3.19a to V3.19j) on top of `bc36ebc4` (release: v3.1-alpha.9), plus its own release commit.
*APK:* `build/app/outputs/flutter-apk/app-release.apk`
*Do the steps in this order.* Steps marked **CANNOT BE UNDONE** have no way back once done.

---

## A. Supabase: nothing new, but Phase 18's steps may still be yours

alpha.10 adds no migration and no function. **If you have not yet done Phase 18's steps, do them first** (`product/ROLLOUT_V3_1_ALPHA9.md`, section A):
1. Run `supabase/migrations/20261210000000_v3_file_sync.sql` in the SQL editor (the private `cove-files` bucket and its rules).
2. Redeploy `notify-partner` (`supabase functions download notify-partner --project-ref <your-project-ref>` as the backup, then `supabase functions deploy notify-partner --project-ref <your-project-ref>`).

Without them, shared papers' files and shared Mood photos and voice notes stay on the phone with "Couldn't send. Try again", and file events may cause visible pushes.

## B. Back up, then install in place on both phones. Never uninstall.

1. On each phone, open Cove, then More › your photo › Profile and settings › **Backup and restore**. Check that Google Drive is connected, tap **Back up now**, and wait until Last backup shows today.

> [!CAUTION]
> Never run `adb uninstall com.app.cove` and never uninstall Cove from Settings. An uninstall wipes the database, the key, paper files, Mood photos and voice notes.

2. **Ancy's phone needs at least 1 GB free outside Cove** (Settings › Storage).
3. Install:

```bash
adb devices -l
adb -s <saba_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
adb -s <ancy_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
```

Then open More › About on each phone. The label goes from `Cove v3.1-alpha.9 (23)` to **`Cove v3.1-alpha.10 (24)`**.

## C. What to try

1. **Documents.** Open it: the folders sit as a filing stack. Open every folder; each opens in place and closes in one move.
2. **Edit folders.** Rename one, and delete one that has papers: it asks where the papers go.
3. **Locked.** Lock the phone, unlock it, and open Documents: it asks for the phone's own lock first.
4. **A paper with several pages.** Open it and swipe through the pages in the viewer.
5. **Accounts & cards** in each view: Together, Saba and Ancy. Cards show a chip; no long number anywhere.
6. **Mood.** It opens on insights. Tap **Add today's mood** once with Just me off: check that the day shows on Ancy's phone. Then on another day with **Just me** on: check that it does not.
7. **Not enough yet.** On a fresh account (spare install), Mood says how many more check-ins it needs.
8. **To-do lists.** Create a list, rename it, archive it, then bring it back from Archived lists.
9. **Empty pages.** On a spare install (never on your or Ancy's phone), look at each empty page: To-do, Mood, Documents, Archived lists, Accounts, Routines, Habits, and More's day one.

## D. What it means

- **Mood is shared with Ancy by default, from now on.** Days already saved keep their setting: a private day stays private, a shared one stays shared (PROPOSED 1). A Just me day never leaves the phone.
- Ancy's phone shows no "Kept private" marker for your Just me days (PROPOSED 2).

## E. What still looks the old way

- Joining and sign-up.
- Profile and settings.
- The privacy switches.
- Delete everything's confirmation from the other phone.

All four are Phase 20.

## F. For your review

- Screens and words built without a design: `review/unframed-screens/phase19/phase19-list.md` (also `build/reports/V3.19_unframed.md`), 40 items.
- Wording for Ancy to confirm: `build/reports/V3.19j_wording.md` (96 rows, 30 PROPOSED).
- The PROPOSED choices 1 to 7 at the top of `product/PROMPTS-V3-PHASE19.md`.

## G. The Git part

Checked with git on 11 Dec.
- **alpha.1 to alpha.4 are merged and tagged; alpha.5 to alpha.9 are neither.**
- `main` and `origin/main` are at `810705e7` (release: v3.1-alpha.4).
- Tags `v3.1.0-alpha.1` to `v3.1.0-alpha.4` exist locally and on origin. There is no tag for alpha.5 to alpha.9.
- `526a3721` (alpha.5), `219079e9` (alpha.6), `bcc42f68` (alpha.7), `f5473cd8` (alpha.8) and `bc36ebc4` (alpha.9) are not on `main`.
- `origin/feature/v3-1` is at `98d58160` (alpha.3).

**Not done before:** the Git steps of the alpha.6 to alpha.9 notes (the Phase 14 to 18 reviews were skipped). Step 1 below does them first, in order.

`main` is an ancestor of `feature/v3-1`, so the move is a fast-forward. It moves `main` without switching branches.

### 1. Not done before: tag alpha.5 to alpha.9, each on its own release commit

```bash
cd ~/Documents/Personal/Antigravity/Cove
git log --oneline --grep "release: v3.1-alpha" feature/v3-1   # ten release commits, alpha.10 on top
A5=$(git log --format=%h -1 --grep "release: v3.1-alpha.5$" feature/v3-1)   # 526a3721
A6=$(git log --format=%h -1 --grep "release: v3.1-alpha.6$" feature/v3-1)   # 219079e9
A7=$(git log --format=%h -1 --grep "release: v3.1-alpha.7$" feature/v3-1)   # bcc42f68
A8=$(git log --format=%h -1 --grep "release: v3.1-alpha.8$" feature/v3-1)   # f5473cd8
A9=$(git log --format=%h -1 --grep "release: v3.1-alpha.9$" feature/v3-1)   # bc36ebc4
git tag -a v3.1.0-alpha.5 -m "Cove 3.1.0-alpha.5" $A5
git tag -a v3.1.0-alpha.6 -m "Cove 3.1.0-alpha.6" $A6
git tag -a v3.1.0-alpha.7 -m "Cove 3.1.0-alpha.7" $A7
git tag -a v3.1.0-alpha.8 -m "Cove 3.1.0-alpha.8" $A8
git tag -a v3.1.0-alpha.9 -m "Cove 3.1.0-alpha.9" $A9
```

Check each hash against the comment before tagging. (The `$` stops `alpha.1` from also matching `alpha.10`.)

### 2. alpha.10: move main and tag the release commit

```bash
git merge-base --is-ancestor main feature/v3-1 && echo fast-forward   # must print fast-forward
A10=$(git log --format=%h -1 --grep "release: v3.1-alpha.10$" feature/v3-1)
git branch -f main feature/v3-1
git log --oneline -1 main                          # release: v3.1-alpha.10
git tag -a v3.1.0-alpha.10 -m "Cove 3.1.0-alpha.10" $A10
git tag --points-at main                           # v3.1.0-alpha.10
```

Everything so far is local and can still be undone:

```bash
git branch -f main 810705e7
git tag -d v3.1.0-alpha.5 v3.1.0-alpha.6 v3.1.0-alpha.7 v3.1.0-alpha.8 v3.1.0-alpha.9 v3.1.0-alpha.10
```

### 3. Push. CANNOT BE UNDONE.

The push of `main` and the push of the tags cannot be undone. Once they are on GitHub, others (and Vercel, if you deploy) can see them. A pushed tag can be deleted, but anyone who fetched it keeps it.

```bash
git push origin main
git push origin v3.1.0-alpha.5 v3.1.0-alpha.6 v3.1.0-alpha.7 v3.1.0-alpha.8 v3.1.0-alpha.9 v3.1.0-alpha.10
git push origin feature/v3-1        # optional: keeps the branch on GitHub (it is at alpha.3 there)
```

Check afterwards:
- `git rev-parse main origin/main` prints the same hash twice.
- `git ls-remote --tags origin 'v3.1.0-alpha.*'` shows all ten tags.
