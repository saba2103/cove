# Cove 3.1.0-alpha.6 (`3.1.0-alpha.6+20`) rollout note for Saba

*Release:* `3.1.0-alpha.6+20`. About reads `Cove v3.1-alpha.6 (20) · Designed for Two`, Profile `v3.1-alpha.6`.
*Database:* schema **v22**, unchanged. alpha.6 adds no migration, so nothing runs on install.
*Branch:* `feature/v3-1`, the same branch as alpha.1 to alpha.5. alpha.6 is Phase 15 (V3.15a to V3.15j) on top of `526a3721` (release: v3.1-alpha.5), plus its own release commit.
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

Then open More › About on each phone. The label goes from `Cove v3.1-alpha.5 (19)` to **`Cove v3.1-alpha.6 (20)`**.

## 3. What to try

1. **The pill.** Open Money, Bills, Loans, Savings, Time, Routines, Habits, To-do and Mood. Each opens on **Together**. Tap the photo pill: a small menu drops under it with Together, Saba and Ancy. Pick Saba, then Ancy; the totals change to that person's part (a joint bill counts half).
2. **The pick holds inside a tab.** Pick Ancy on Money, open Bills: still Ancy. Switch to the Time tab: back to Together.
3. **Habits opens on yours.** Open Habits: it shows your own view. Go back: the view you had before is still there.
4. **Who pays tiles.** Add a bill. Who pays shows three photo tiles: You, Ancy, Both. Pick each one in turn before saving the last: Both says half each. On the Bills and Loans rows, the payer's photo shows (two photos for Both).
5. **Mine and hers on both phones.** See "The mine / hers check" below.
6. **Who pays the EMIs** (Loans, in Together) and **Who put it in** (Savings, in Together): each person's card. Together they add up to the figure above them.
7. **Who put in what.** Savings › Mutual funds: each holding says who put in what. Bring in asks who put it in (You, Ancy, Both; Both can be half each or set amounts).
8. **Spends.** Tap Ancy's card under Who spent: it gets an outline, and Categories, Daily, All and Biggest spends show only her spends. Tap it again for both.

### The mine / hers check (needs both phones)

On **Ancy's phone**, add three bills (any small amount, due any day):

| Bill | Ancy picks under Who pays | On Ancy's phone it reads | On your phone it reads |
|---|---|---|---|
| Test 1 | **You** | You | **Ancy** |
| Test 2 | **Saba** | Saba | **You** |
| Test 3 | **Both** | Both | **Both** |

Wait for the sync, then open each on your phone (Bills › the bill): the Who pays row must read as in the last column, and in your Saba view only Test 2 and Test 3 show (Test 3 at half). Then do the same with a loan (add one with **You** on Ancy's phone: it must read Ancy on yours, and sit under Ancy on Loans). Delete the test bills and the loan afterwards (pencil › Delete).

## 4. What still looks the old way

- Skip this month on a bill or loan is not built (Phase 16).
- Money and time updates, file sync, documents, joining and sign-up are still the earlier versions.
- The which-loan line under Pay a bit more (Phase 16).

## 5. For your review

- Screens built without a design: `review/unframed-screens/phase15/phase15-list.md` (also `build/reports/V3.15_unframed.md`).
- Wording for Ancy to confirm: `build/reports/V3.15j_wording.md`.

## 6. Migrations and functions

None. No Drift migration (schema stays v22), no Supabase migration and no change to `notify-partner`. Nothing to deploy. The view is kept in memory only, never on the phone or in the sync.

## 7. The Git part

Checked with git on 9 Dec: **alpha.1 to alpha.4 are merged and tagged; alpha.5 is neither.** `main` and `origin/main` are at `810705e7` (release: v3.1-alpha.4). Tags `v3.1.0-alpha.1` (`e1b99cef`), `v3.1.0-alpha.2` (`475edc77`), `v3.1.0-alpha.3` (`98d58160`) and `v3.1.0-alpha.4` (`810705e7`) exist locally and on origin. There is no `v3.1.0-alpha.5` tag, and `526a3721` (release: v3.1-alpha.5) is not on `main`. The steps below move `main` past both releases and tag both.

`test/v3/failures/` images are often modified in the working tree, so the merge moves `main` without switching branches. It is a fast-forward: `main` is an ancestor of `feature/v3-1`.

```bash
cd ~/Documents/Personal/Antigravity/Cove
git merge-base --is-ancestor main feature/v3-1 && echo fast-forward   # must print fast-forward
git log --oneline --grep "release: v3.1-alpha"     # six release commits, alpha.6 on top
A5=$(git log --format=%h -1 --grep "release: v3.1-alpha.5")   # 526a3721
A6=$(git log --format=%h -1 --grep "release: v3.1-alpha.6")
git branch -f main feature/v3-1
git log --oneline -1 main                          # release: v3.1-alpha.6
git tag -a v3.1.0-alpha.5 -m "Cove 3.1.0-alpha.5" $A5
git tag -a v3.1.0-alpha.6 -m "Cove 3.1.0-alpha.6" $A6
git tag --points-at main                           # v3.1.0-alpha.6
```

The branch move and the tags are local and can still be undone:

```bash
git branch -f main 810705e7
git tag -d v3.1.0-alpha.5 v3.1.0-alpha.6
```

Then push. **CANNOT BE UNDONE:** the push of `main` and the push of the tags. Once on GitHub, others (and Vercel, if you deploy) can see them. A pushed tag can be deleted, but anyone who fetched it keeps it.

```bash
git push origin main
git push origin v3.1.0-alpha.5 v3.1.0-alpha.6
git push origin feature/v3-1        # optional: keeps the branch on GitHub
```

Check afterwards: `git rev-parse main origin/main` prints the same hash twice, and `git ls-remote --tags origin 'v3.1.0-alpha.*'` shows all six tags.
