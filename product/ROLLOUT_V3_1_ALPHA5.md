# Cove 3.1.0-alpha.5 (`3.1.0-alpha.5+19`) rollout note for Saba

*Release:* `3.1.0-alpha.5+19`. About reads `Cove v3.1-alpha.5 (19) · Designed for Two`, Profile `v3.1-alpha.5`.
*Database:* schema **v22**, unchanged. alpha.5 adds no migration, so nothing runs on install.
*Branch:* `feature/v3-1`, the same branch as alpha.1 to alpha.4. alpha.5 is Phase 14 (V3.14a to V3.14j) on top of `810705e7` (release: v3.1-alpha.4), plus its own release commit.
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

Then open More › About on each phone. The label goes from `Cove v3.1-alpha.4 (18)` to **`Cove v3.1-alpha.5 (19)`**.

## 3. What to try

1. **Items open as sheets.** Tap a spend, a bill, a loan, a goal, a card, a habit and a paper. Each opens as a sheet over its page (the page stays behind it), read only.
2. **The pencil.** Tap the pencil at the top right: the same sheet turns into the form. Save lands back on the view; Cancel too (it asks "Discard this?" only if you typed something).
3. **Delete at the end of Edit.** Scroll to the end of an Edit form: Delete is the last thing, in burnt. It asks once in a pop-up, and the toast has Undo. Try Undo.
4. **Categories swipe.** On Spends › Categories (or Profile › Categories), swipe a category left: two round icons, Edit and Delete.
5. **Delete a category that has spends.** The pop-up asks where its spends go. Pick one, then Undo: every spend goes back.
6. **The Time picker.** Edit a plan or a routine and tap its time. Slide the ruler; the grey bands are what is already on that day. Flip AM | PM.
7. **Pays from.** In a SIP (Savings › a saving › pencil), tap Pays from: the accounts drop down under the row.
8. **Stop and Close links.** Edit a bill: "Stop this bill" above Delete. Edit a goal: "Close this goal". Each asks in a pop-up.
9. **Sign out and Leave this Cove** (Profile): both are centred pop-ups now. Tap Stay; do not sign out or leave.

## 4. What still looks the old way

- No view switch or "Together / Saba / Ancy" menu yet (Phase 15).
- Who pays is still its old bottom sheet, and Skip this month is not built.
- Money and time updates, file sync, documents, joining and sign-up are still the 3.0 versions.
- Joining keeps the two-word check (decision n03; rebuilt in Phase 20).
- A holding and a mood day have no Delete in their Edit (listed for your decision in V3.14j).

## 5. For your review

- Screens built without a design: `review/unframed-screens/phase14/phase14-list.md` (also `build/reports/V3.14_unframed.md`).
- Wording for Ancy to confirm: `build/reports/V3.14j_wording.md`.

## 6. Migrations and functions

None. No Drift migration (schema stays v22), no Supabase migration and no change to `notify-partner`. Nothing to deploy.

## 7. The Git part

Checked with git on 8 Dec: **alpha.1 to alpha.4 are already merged and tagged.** `main` and `origin/main` are at `810705e7` (release: v3.1-alpha.4). Tags `v3.1.0-alpha.1` (`e1b99cef`), `v3.1.0-alpha.2` (`475edc77`), `v3.1.0-alpha.3` (`98d58160`) and `v3.1.0-alpha.4` (`810705e7`) exist locally and on origin. Only alpha.5 is left.

`test/v3/failures/` images are often modified in the working tree, so the merge below moves `main` without switching branches. It is a fast-forward: `main` is an ancestor of `feature/v3-1`.

```bash
cd ~/Documents/Personal/Antigravity/Cove
git merge-base --is-ancestor main feature/v3-1 && echo fast-forward   # must print fast-forward
git log --oneline --grep "release: v3.1-alpha"     # five release commits, alpha.5 on top
git branch -f main feature/v3-1
git log --oneline -1 main                          # release: v3.1-alpha.5
git tag -a v3.1.0-alpha.5 -m "Cove 3.1.0-alpha.5" main
git tag --points-at main                           # v3.1.0-alpha.5
```

The branch move and the tag are local and can still be undone:

```bash
git branch -f main 810705e7
git tag -d v3.1.0-alpha.5
```

Then push. **CANNOT BE UNDONE:** the push of `main` and the push of the tag. Once on GitHub, others (and Vercel, if you deploy) can see them. A pushed tag can be deleted, but anyone who fetched it keeps it.

```bash
git push origin main
git push origin v3.1.0-alpha.5
git push origin feature/v3-1        # optional: keeps the branch on GitHub
```

Check afterwards: `git rev-parse main origin/main` prints the same hash twice, and `git ls-remote --tags origin 'v3.1.0-alpha.*'` shows all five tags.
