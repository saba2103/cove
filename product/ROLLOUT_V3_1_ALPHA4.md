# Cove 3.1.0-alpha.4 (`3.1.0-alpha.4+18`) rollout note for Saba

*Release:* `3.1.0-alpha.4+18`. About reads `Cove v3.1-alpha.4 (18) · Designed for Two`, Profile `v3.1-alpha.4`.
*Database:* schema **v22**, unchanged. alpha.4 adds no migration, so nothing runs on install.
*Branch:* `feature/v3-1`, the same branch as alpha.1 to alpha.3. alpha.4 is Phase 13 (V3.13a to V3.13h) on top of `98d58160` (release: v3.1-alpha.3), plus its own release commit.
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

Then open More › About on each phone. The label goes from `Cove v3.1-alpha.3 (17)` to **`Cove v3.1-alpha.4 (18)`**.

## 3. What to try

1. **One arrow beside each title.** Open Spends, Bills, Loans, Savings, Routines, Habits, To-do, Mood, Documents and Accounts and cards. Each has one back arrow on the title's row, never on a row of its own. Accounts and cards wraps onto two lines with the arrow beside the first.
2. **The month pill.** On Spends and on Money, tap the month pill. A small menu drops down under it: each month with its state ("₹3,820 under budget" in green, "over budget" in burnt) and its total, newest first. Pick a past month: its report opens. Tap outside or Back to close.
3. **A spend for another day.** Add a spend, tap the When row, and pick a day in "Which day?" (the last seven days; no time). The spend shows that day and never a time.
4. **The + buttons.** On Bills, Loans, Savings, Income, Documents, Habits, Routines and To-do, the round + is an ink plus on white. The burnt + in the bottom bar is the only orange one.
5. **Home widget titles.** Each widget's title is in small caps with an icon (NEXT PLAN, SAVINGS, BIG DAYS, ROUTINES, BILLS, HABITS, GOALS…). The Bills widget is burnt.
6. **Delete links.** Open any Edit form (a loan, a saving, a spend, a card). The Delete link at the bottom has a bin beside its words.
7. **Mood and Documents** have new icons.
8. **The graphs.** On Money, "Where the income went" has thicker lines, and the Expenses split says SPENDS (no more Others). On Income, "Where the pay goes" has the same thicker lines.

## 4. What still looks the old way

- Child pages still open as full pages, not bottom sheets, and edit forms open directly, not "view then Edit" (Phase 14).
- No view switch or "Together / Saba / Ancy" menu yet; Accounts and cards keeps its header as it is (Phases 14 and 15).
- Who pays, Skip this month, money and time updates, file sync, documents, joining and sign-up are still the 3.0 versions.
- Money's cards use line icons where Figma has illustrated ones.

## 5. For your review

- Screens built without a design: `review/unframed-screens/phase13/phase13-list.md` (also `build/reports/V3.13_unframed.md`). Five items, including the month menu at 200 percent text, where month names break mid-word.
- Wording for Ancy to confirm: `build/reports/V3.13h_wording.md` (four PROPOSED rows).

## 6. Migrations and functions

None. No Drift migration (schema stays v22), no Supabase migration and no change to `notify-partner`. Nothing to deploy.

## 7. The Git part

Checked with git on 7 Dec: **alpha.1, alpha.2 and alpha.3 are already merged and tagged.** `main` and `origin/main` are at `98d58160` (release: v3.1-alpha.3). Tags `v3.1.0-alpha.1` (`e1b99cef`), `v3.1.0-alpha.2` (`475edc77`) and `v3.1.0-alpha.3` (`98d58160`) exist locally and on origin. Each release commit (`git log --grep "release: v3.1-alpha"`) has its own tag, so only alpha.4 is left.

```bash
cd ~/Documents/Personal/Antigravity/Cove
git log --oneline --grep "release: v3.1-alpha"  # four release commits, alpha.4 on top
git switch main
git merge --ff-only feature/v3-1
git log --oneline -1 main                       # release: v3.1-alpha.4
git tag -a v3.1.0-alpha.4 -m "Cove 3.1.0-alpha.4"
git tag --points-at main                        # v3.1.0-alpha.4
```

The merge and the tag are local and can still be undone:

```bash
git switch main && git reset --hard 98d58160
git tag -d v3.1.0-alpha.4
```

Then push. **CANNOT BE UNDONE:** the push of `main` and the push of the tag. Once on GitHub, others (and Vercel, if you deploy) can see them. A pushed tag can be deleted, but anyone who fetched it keeps it.

```bash
git push origin main
git push origin v3.1.0-alpha.4
git push origin feature/v3-1        # optional: keeps the branch on GitHub
```

Check afterwards: `git rev-parse main origin/main` prints the same hash twice, and `git ls-remote --tags origin 'v3.1.0-alpha.*'` shows all four tags.
