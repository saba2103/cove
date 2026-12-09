# Cove 3.1.0-alpha.7 (`3.1.0-alpha.7+21`) rollout note for Saba

*Release:* `3.1.0-alpha.7+21`. About reads `Cove v3.1-alpha.7 (21) · Designed for Two`, Profile `v3.1-alpha.7`.
*Database:* schema **v22**, unchanged. alpha.7 adds no migration, so nothing runs on install.
*Branch:* `feature/v3-1`, the same branch as alpha.1 to alpha.6. alpha.7 is Phase 16 (V3.16a to V3.16j) on top of `219079e9` (release: v3.1-alpha.6), plus its own release commit.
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

Then open More › About on each phone. The label goes from `Cove v3.1-alpha.6 (20)` to **`Cove v3.1-alpha.7 (21)`**.

## 3. What to try

1. **Skip a bill, then undo.** Bills › a bill still to pay › **Skip this month**. The toast says "Skipped for <Month>" with Undo. The bill leaves Left and the missed stack, and **Skipped in <Month>** appears at the foot of Bills. Tap Undo there: everything is back.
2. **Skip a loan EMI, then undo.** Loans › a loan › **Skip this month**. The balance and paid count stay; the loan-free date moves out a month; the sheet says the last EMI moves out a month. **Skipped in <Month>** appears at the foot of Loans. Undo it.
3. **Loans › Get loan-free sooner.** One date and "N months sooner". Tap No extra, +₹2K, +₹5K, +₹10K: the line under the chips says the new date (or that it does not move), and the which-loan line names the loan the extra goes into.
4. **New spend.** Tap + › Spend and type **"milk"**, then **"petrol"**, then **"Toit"**: Cove picks a category for each and says why. Tap another square to change it. Tap **More ›** for every category.
5. **Income.** Income › **Unplanned**; add an **expected income**; **Money on the way**. Then make a plan bigger than the pay and see what it says.
6. **Savings › Bring in.** "Where you stand", then Edit SIP, New saving kind and All history.
7. **More › Accounts.** Stop tracking an account: it moves to **Stopped**. Track it again.
8. **Close early with three loans.** Loans › Close early, pick three loans: the interest you skip shows.

## 4. What still looks the old way

- Time (calendar, routines, habits), file sync, documents, joining and sign-up are still the earlier versions.

## 5. For your review

- Screens built without a design: `review/unframed-screens/phase16/phase16-list.md` (also `build/reports/V3.16_unframed.md`).
- Wording for Ancy to confirm: `build/reports/V3.16j_wording.md`.

## 6. Migrations and functions

None. No Drift migration (schema stays v22), no Supabase migration and no change to `notify-partner`. Nothing to deploy. A skipped month is an ordinary payment row and syncs like one.

## 7. The Git part

Checked with git on 9 Dec: **alpha.1 to alpha.4 are merged and tagged; alpha.5 and alpha.6 are neither.** `main` and `origin/main` are at `810705e7` (release: v3.1-alpha.4). Tags `v3.1.0-alpha.1` to `v3.1.0-alpha.4` exist locally and on origin. There is no `v3.1.0-alpha.5` or `v3.1.0-alpha.6` tag, and `526a3721` (alpha.5) and `219079e9` (alpha.6) are not on `main`. **The alpha.6 Git step was not done** (the Phase 15 review was skipped), so step A below does it first.

`test/v3/failures/` images are often modified in the working tree, so the merge moves `main` without switching branches. It is a fast-forward: `main` is an ancestor of `feature/v3-1`.

### A. The alpha.6 step (not done before): tag alpha.5 and alpha.6

```bash
cd ~/Documents/Personal/Antigravity/Cove
git log --oneline --grep "release: v3.1-alpha"     # seven release commits, alpha.7 on top
A5=$(git log --format=%h -1 --grep "release: v3.1-alpha.5" feature/v3-1)   # 526a3721
A6=$(git log --format=%h -1 --grep "release: v3.1-alpha.6" feature/v3-1)   # 219079e9
git tag -a v3.1.0-alpha.5 -m "Cove 3.1.0-alpha.5" $A5
git tag -a v3.1.0-alpha.6 -m "Cove 3.1.0-alpha.6" $A6
```

### B. alpha.7: move main and tag the release commit

```bash
git merge-base --is-ancestor main feature/v3-1 && echo fast-forward   # must print fast-forward
A7=$(git log --format=%h -1 --grep "release: v3.1-alpha.7" feature/v3-1)
git branch -f main feature/v3-1
git log --oneline -1 main                          # release: v3.1-alpha.7
git tag -a v3.1.0-alpha.7 -m "Cove 3.1.0-alpha.7" $A7
git tag --points-at main                           # v3.1.0-alpha.7
```

Everything so far is local and can still be undone:

```bash
git branch -f main 810705e7
git tag -d v3.1.0-alpha.5 v3.1.0-alpha.6 v3.1.0-alpha.7
```

### C. Push. CANNOT BE UNDONE.

The push of `main` and the push of the tags cannot be undone. Once on GitHub, others (and Vercel, if you deploy) can see them. A pushed tag can be deleted, but anyone who fetched it keeps it.

```bash
git push origin main
git push origin v3.1.0-alpha.5 v3.1.0-alpha.6 v3.1.0-alpha.7
git push origin feature/v3-1        # optional: keeps the branch on GitHub
```

Check afterwards: `git rev-parse main origin/main` prints the same hash twice, and `git ls-remote --tags origin 'v3.1.0-alpha.*'` shows all seven tags.
