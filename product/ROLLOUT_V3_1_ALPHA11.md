# Cove 3.1.0-alpha.11 (`3.1.0-alpha.11+25`) rollout note for Saba

*Release:* `3.1.0-alpha.11+25`. More › About Cove reads **`Version v3.1-alpha.11 (25)`**, and the old About reads `Cove v3.1-alpha.11 (25) · Designed for Two`.
*Database:* schema **v24**. V3.20g added one local-only table, `local_unshared_entries`. On the first start each phone upgrades from v23 and keeps every row and file (tested on a copy of the realistic v23 phone).
*Supabase:* there is no new SQL in Phase 20. **`notify-partner` changed and must be redeployed by hand** (A.2).
*Branch:* `feature/v3-1`. alpha.11 is Phase 20 (V3.20a to V3.20j) on top of `662af4fd` (release: v3.1-alpha.10), plus its own release commit.
*APK:* `build/app/outputs/flutter-apk/app-release.apk`
*Do the steps in this order.* Steps marked **CANNOT BE UNDONE** have no way back once done.

---

## A. Supabase by hand, before installing

1. **Phase 18's SQL, if not yet done.** Read `supabase/migrations/20261210000000_v3_file_sync.sql`, then run it yourself in the SQL editor. It creates the private `cove-files` bucket and its rules, and changes no rows. Without it, shared papers' files and Mood photos and voice notes stay on the phone with "Couldn't send. Try again".
2. **Redeploy `notify-partner`.** It now knows the file events, `share_setting_changed` (silent) and the delete-everything events: `home_delete_asked` sends "Saba asked to delete everything.", while `home_delete_answered` and `home_delete_cancelled` are silent.
   ```bash
   supabase functions download notify-partner --project-ref <your-project-ref>   # backup of what runs now
   supabase functions deploy notify-partner --project-ref <your-project-ref>
   ```
   Without the redeploy, a switch change or a delete answer may show as a visible push, and the delete ask may come with no notification.

Not changed, but yours to decide (from V3.20c): `lookup_pairing_code` refuses after 5 failed lookups per user per **hour**. The typing page waits only a minute.

## B. Back up, then install in place on both phones. Never uninstall.

1. On each phone, open Cove, then More › Profile and settings › More settings › **Backup and restore**. Check that Google Drive is connected, tap **Back up now**, and wait until it says backed up today.

> [!CAUTION]
> Never run `adb uninstall com.app.cove` and never uninstall Cove from Settings. An uninstall wipes the database, the key, paper files, Mood photos and voice notes.

2. **Ancy's phone needs at least 1 GB free outside Cove** (Settings › Storage).
3. Install:

```bash
adb devices -l
adb -s <saba_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
adb -s <ancy_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
```

Then open More › About Cove on each phone. The label goes from **`v3.1-alpha.10 (24)`** to **`v3.1-alpha.11 (25)`**.

## C. What to try on two phones

**Fresh sign-up and joining (spare installs or a spare Google account only, never your and Ancy's real Cove):**
1. **Fresh sign-up.** Google sign-in, the Welcome wheel, then **About you** (name and photo only), then **Invite your partner**. No partner name or home name should appear anywhere.
2. **Join by QR.** On the other spare phone, scan the QR. It shows **"Join <name> on Cove"**, then About you, then Home.
3. **Join by link.** Share the link and open it on the other phone.
4. **Join by typed code.** Watch the code change every 10 seconds. Type one just before it changes: it should still join.
5. **The two words.** Both phones show the same two words. Try **Not them** once (nobody joins), then **Let them in**.

**On your real phones:**
6. **Profile from the photo.** Tap your photo or name, change the name, save. Check the Cove group (You and Ancy, Privacy, Reminders) and the Your data group (Export, Sign out, Leave this Cove, Delete everything). Open each one and back out; do not confirm Sign out, Leave or Delete.
7. **Every More settings page.** Open Notifications, Currency, Pair a device, Activity, Backup and restore and About Cove. Pair a device is the same page as Invite your partner.
8. **Privacy switches.** Turn **Your spends** off, add a spend, and look at Together on both phones. Ancy's phone says "Saba isn't sharing spends. Together leaves them out." and does not show the spend. Turn it back on: the spend made while it was off stays yours only (PROPOSED 5). Do the same for savings, mood and habits if you like.

**Delete everything (spare installs only, never your or Ancy's real phone):**
9. **Yes:** on two paired spare phones, ask on one and say **Delete everything** on the other. Both wipe.
10. **No:** ask again and say **Keep it all**. Nothing is deleted.
11. **Delete only on this phone:** ask, then use the quiet link on the waiting page. Only that phone wipes, and the other keeps its Cove.

After a wipe, the server still keeps both member rows, the encrypted events and the profile photo (V3.20i, unchanged). Signing back in finds the home with no key.

## D. What is not here

- Large screens (tablets and foldables) come in **3.2**.
- The public launch is **`1.0.0-beta.1`**, not this build.
- No phone-number sign-up: sign-in stays Google.

## E. For your review

- Screens and words built without a design: `review/unframed-screens/phase20/phase20-list.md` (also `build/reports/V3.20_unframed.md`).
- Wording for Ancy to confirm: **`build/reports/V3.20j_wording.md`** (105 rows, 34 PROPOSED, with the nine PROPOSED items).
- The PROPOSED choices 1 to 9 at the top of `product/PROMPTS-V3-PHASE20.md` (tracker p20a).

## F. Still yours before a public beta

1. **Reviews:** Phase 15, 16, 17, 18, 19 and 20 (all skipped so far).
2. **Ancy's wording lists:** `build/reports/V3.15j_wording.md`, `V3.16j_wording.md`, `V3.17j_wording.md`, `V3.18j_wording.md`, `V3.19j_wording.md`, `V3.20j_wording.md`.
3. **Decision lists:**
   - tracker p18a (`product/FILE_SYNC.md`);
   - tracker p19a (PROPOSED 1 to 7 in `PROMPTS-V3-PHASE19.md`);
   - tracker p20a (PROPOSED 1 to 9 in `PROMPTS-V3-PHASE20.md`);
   - the deviations in the Phase 18 reports (`build/reports/V3.18d.md` and `V3.18i.md`, "Deviations").
4. **Supabase steps:**
   - A.1 and A.2 above;
   - the `lookup_pairing_code` limit;
   - what stays on the server after Delete everything.

## G. The Git part

Checked with git on 13 Dec 2026:
- **alpha.1 to alpha.4 are merged and tagged.** Tags `v3.1.0-alpha.1` to `v3.1.0-alpha.4` exist locally and on origin.
- **alpha.5 to alpha.10 are neither merged nor tagged.** The commits are `526a3721` (alpha.5), `219079e9` (alpha.6), `bcc42f68` (alpha.7), `f5473cd8` (alpha.8), `bc36ebc4` (alpha.9) and `662af4fd` (alpha.10). None is on `main`, and none has a tag, locally or on origin.
- `main` and `origin/main` are at `810705e7` (release: v3.1-alpha.4). `origin/feature/v3-1` is at `98d58160` (alpha.3).

**Not done before:** the Git steps of the alpha.6 to alpha.10 notes. Step 1 below does them first, in order.

`main` is an ancestor of `feature/v3-1`, so the move is a fast-forward. `git branch -f` moves `main` without switching branches.

### 1. Not done before: tag alpha.5 to alpha.10, each on its own release commit

```bash
cd ~/Documents/Personal/Antigravity/Cove
git log --oneline --grep "release: v3.1-alpha" feature/v3-1   # eleven release commits, alpha.11 on top
A5=$(git log --format=%h -1 --grep "release: v3.1-alpha.5$" feature/v3-1)    # 526a3721
A6=$(git log --format=%h -1 --grep "release: v3.1-alpha.6$" feature/v3-1)    # 219079e9
A7=$(git log --format=%h -1 --grep "release: v3.1-alpha.7$" feature/v3-1)    # bcc42f68
A8=$(git log --format=%h -1 --grep "release: v3.1-alpha.8$" feature/v3-1)    # f5473cd8
A9=$(git log --format=%h -1 --grep "release: v3.1-alpha.9$" feature/v3-1)    # bc36ebc4
A10=$(git log --format=%h -1 --grep "release: v3.1-alpha.10$" feature/v3-1)  # 662af4fd
git tag -a v3.1.0-alpha.5  -m "Cove 3.1.0-alpha.5"  $A5
git tag -a v3.1.0-alpha.6  -m "Cove 3.1.0-alpha.6"  $A6
git tag -a v3.1.0-alpha.7  -m "Cove 3.1.0-alpha.7"  $A7
git tag -a v3.1.0-alpha.8  -m "Cove 3.1.0-alpha.8"  $A8
git tag -a v3.1.0-alpha.9  -m "Cove 3.1.0-alpha.9"  $A9
git tag -a v3.1.0-alpha.10 -m "Cove 3.1.0-alpha.10" $A10
```

Before you tag, check each hash against the comment. The `$` stops `alpha.1` from also matching `alpha.10` and `alpha.11`.

### 2. alpha.11: move main and tag the release commit

```bash
git merge-base --is-ancestor main feature/v3-1 && echo fast-forward   # must print fast-forward
A11=$(git log --format=%h -1 --grep "release: v3.1-alpha.11$" feature/v3-1)
git branch -f main feature/v3-1
git log --oneline -1 main                          # release: v3.1-alpha.11
git tag -a v3.1.0-alpha.11 -m "Cove 3.1.0-alpha.11" $A11
git tag --points-at main                           # v3.1.0-alpha.11
```

Everything so far is local and can still be undone:

```bash
git branch -f main 810705e7
git tag -d v3.1.0-alpha.5 v3.1.0-alpha.6 v3.1.0-alpha.7 v3.1.0-alpha.8 v3.1.0-alpha.9 v3.1.0-alpha.10 v3.1.0-alpha.11
```

### 3. Push. CANNOT BE UNDONE.

Pushing `main` and pushing the tags cannot be undone. Once they are on GitHub, others (and Vercel, if you deploy) can see them. A pushed tag can be deleted, but anyone who fetched it keeps it. You do these steps; Claude did none of them.

```bash
git push origin main
git push origin v3.1.0-alpha.5 v3.1.0-alpha.6 v3.1.0-alpha.7 v3.1.0-alpha.8 v3.1.0-alpha.9 v3.1.0-alpha.10 v3.1.0-alpha.11
git push origin feature/v3-1        # optional: keeps the branch on GitHub (it is at alpha.3 there)
```

Check afterwards:
- `git rev-parse main origin/main` prints the same hash twice.
- `git ls-remote --tags origin 'v3.1.0-alpha.*'` shows all eleven tags.
