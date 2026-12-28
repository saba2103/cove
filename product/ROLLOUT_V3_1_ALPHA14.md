# Cove 3.1.0-alpha.14 (`3.1.0-alpha.14+28`) rollout note for Saba

*Release:* `3.1.0-alpha.14+28`. More › About Cove reads **`Version v3.1-alpha.14 (28)`**, and the old About reads `Cove v3.1-alpha.14 (28) · Designed for Two`.
*Database:* schema stays **v25**. Nothing local changes; the new time on a Delete everything ask travels inside the encrypted ask. Tested on a copy of the realistic v25 phone (every row and file kept, the same Home figures and missed stack as alpha.13).
*Supabase:* **one SQL file to run by hand** (C). Nothing was applied by the build. `notify-partner` needs **no** redeploy.
*Branch:* `feature/v3-1`. alpha.14 is Phase 21c (V3.21v to V3.21ac, and the V3.21ae fix) on top of `3c5f4e5c` (release: v3.1-alpha.13), plus its own release commit.
*APK:* `build/app/outputs/flutter-apk/app-release.apk`, **built with the web address** (A).
*Do the steps in this order.* Steps marked **CANNOT BE UNDONE** have no way back once done.

---

## A. The build command

**Use this one** (it is the APK Claude built for this release):

```bash
flutter build apk --release --dart-define=COVE_WEB_ORIGIN=https://covepro.vercel.app
```

The address puts `https://covepro.vercel.app/join#c=<code>` in the invite QR and merges the https App Link filter, as in alpha.13. Without it the QR holds the six digits and the invite link is `cove://join#<token>`.

## B. Back up, then install in place on both phones. Never uninstall.

1. On each phone, open Cove, then More › Profile and settings › More settings › **Backup and restore**. Check that Google Drive is connected, tap **Back up now**, and wait until it says backed up today.

> [!CAUTION]
> Never run `adb uninstall com.app.cove` and never uninstall Cove from Settings. An uninstall wipes the database, the key, document files, Mood photos and voice notes.

2. **Ancy's phone needs at least 1 GB free outside Cove** (Settings › Storage).
3. Install:

```bash
adb devices -l
adb -s <saba_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
adb -s <ancy_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
```

Then open More › About Cove on each phone. The label goes from **`v3.1-alpha.13 (27)`** to **`v3.1-alpha.14 (28)`**.

## C. Supabase by hand, in this order

Until you do this, Delete everything still wipes both phones; the server keeps the home's rows and the done page says "Some encrypted leftovers may remain on Cove's server." Details: `product/DELETE_EVERYTHING_V3.md`, "The server cleanup (V3.21aa)".

1. **Read** `supabase/migrations/20261228000000_v3_delete_home_data.sql` top to bottom. It adds three functions: `delete_home_server_data(home id)` (what the asker's phone calls after the other phone's yes; it removes a home only for a signed-in member of it), `delete_home_server_data_alone(home id)` (V3.21ae, what the alone Delete everything calls: the server locks the home and counts its members; it removes the home only when you are its **only** member, and with two or more it touches nothing and answers `"alone": false`) and `_delete_home_rows(home id)` (only the SQL editor's owner role can run it). It never touches Storage files, sign-in users or push tokens.
2. **Run it:** Supabase dashboard › the Cove project › SQL Editor › New query. Paste the whole file and press Run. It changes no row. From then on, Delete everything on alpha.14 removes the home's rows. To take the functions out again:
   ```sql
   DROP FUNCTION public.delete_home_server_data_alone(text);
   DROP FUNCTION public.delete_home_server_data(text);
   DROP FUNCTION public._delete_home_rows(text);
   ```
3. **Check the three functions exist:**
   ```sql
   SELECT proname FROM pg_proc WHERE proname IN ('delete_home_server_data', 'delete_home_server_data_alone', '_delete_home_rows');
   ```
   It must return **three** rows.
4. **Optional, on a scratch project only (never the live one):** run `supabase/schema.sql`, then every file in `supabase/migrations/` in name order, then `supabase/tests/delete_home_data_test.sql`. A clean run ends with the notice "delete home data: all checks passed" and leaves nothing behind.
5. **List the homes:** open `supabase/sweep_old_homes.sql`, run **Part A** only. It only reads. It shows email addresses, so keep the output in the SQL editor. Note the home in use now (the top row, with today's events) and the homes you know are finished test homes.
6. **Only for homes you know are finished test homes, one id at a time:** uncomment the Part B line, put that home's id in place of `<home id>`, select that line only and run it, then comment it out again. **Never the home in use now.** Each removal **CANNOT BE UNDONE**.
7. Run Part A again: the removed homes are gone and every other home is still there.

If `schema.sql` or `patch_sync_fix.sql` is ever run again, run the migration again too (their `GRANT EXECUTE ON ALL FUNCTIONS` would let signed-in users call `_delete_home_rows`).

**`notify-partner` needs no redeploy.** V3.21z read it: it reads only `event_type`, `home_id` and `actor_id`, and the new ask time is inside the encrypted payload. No file under `supabase/functions/` changed since alpha.13.

## D. What to try on two phones

1. **The missed stack with a short and a tall card.** With a missed bill (short card) and a missed loan EMI or saving (taller card) on Home, swipe the top card up and down slowly, then quickly. The stack's height eases from one card's height to the next while you drag; the widgets below move with your finger and nothing jumps or re-adjusts after you let go.
2. **The Activity day labels.** More › Activity: in "Sat, 28 Dec" the 28 has the same weight as "Sat" and "Dec". "Today" and "Yesterday" are unchanged.
3. **The Bills tick.** Home's Bills widget: the tick inside the mark-paid circle and on the green paid circle is as thick as the circle's line.
4. **The time picker with events next to each other, and overlapping.** Add two plans on one day back to back (3 to 4 PM and 4 to 5 PM) and two that overlap (3 to 4 PM and 3:30 to 4:30 PM). Open a time field for that day and slide under OFTEN: names never overlap; a name is whole, clipped with "…", or hidden. With the marker on a band whose name is cut or hidden, the line under the ruler names the events ("Dentist and Gym, 3 to 4 PM"); elsewhere it says "Grey is something already on that day." A thin gap shows between blocks that touch.
5. **A 40-character Note.** Accounts › an account › Edit › Note: type 40 characters (for example "Rent, school fees and car EMI land here."). It wraps to two lines and nothing is cut.
6. **Free together's headline.** Inside a window you are both free, with nothing missed: in the morning Home says "Free together until 5 PM.", in the evening "Free until 5 PM.", the same end as the widget. Before the next window it is as before. A missed payment's line still wins over it.
7. **Delete everything with a partner on two phones: only if a spare account exists.** Never on your and Ancy's real home. With two spare Google accounts paired on two spare phones (or after a fresh install on spare phones), after C: ask on one, say yes on the other; both wipe and the done page has no leftovers line; Part A of the sweep no longer lists that home. Without a spare account this stays tested by code only, as before (`test/v3/v3_phase21c_delete_e2e_test.dart`, 50 tests).
8. **An ask left for 8 days is not testable by hand.** It is covered by `test/v3/v3_delete_ask_test.dart`, `v3_phase21_delete_e2e_test.dart` and `v3_phase21c_delete_e2e_test.dart`.

## E. For your review

- Screens and words built without a design: `review/unframed-screens/phase21c/phase21c-list.md` (also `build/reports/V3.21c_unframed.md`), 6 items with 15 screenshots.
- Wording for Ancy to confirm: **`build/reports/V3.21ac_wording.md`** (every new Phase 21c string, including the headline and the leftovers line).
- The PROPOSED choices 1 to 5 at the top of `product/PROMPTS-V3-PHASE21C.md`.

## F. Still yours

1. **From the alpha.13 rollout, if not done:** deploy the web build to covepro.vercel.app and add `https://covepro.vercel.app` to Supabase Auth's redirect URLs (`ROLLOUT_V3_1_ALPHA13.md`, D), then the App Links checks (E there).
2. **Terms and Privacy policy text.**
3. **The 3.2 phases** (large screens, phases 22 to 27, `claude/cove-v3-2-poa.md`), which need their own prompts.
4. The alpha.12, alpha.13 and alpha.14 reviews and Ancy's wording lists.

## G. The Git part

Checked with git on 28 Dec 2026: alpha.1 to alpha.13 are tagged; `v3.1.0-alpha.13` and `origin/feature/v3-1` are at `3c5f4e5c`; `main` and `origin/main` are still at `289bd87a` (alpha.11), on purpose. **`main` moves only after your review passes**; nothing below touches it. Claude ran none of these commands.

### 1. Tag alpha.14 on the release commit (local, can be undone)

Two commits carry the subject `release: v3.1-alpha.14`: `a2ac1546` (the first build) and the newer one after the V3.21ae fix. **Tag the newest one whose subject is exactly `release: v3.1-alpha.14`.** `git log` lists newest first and the command below takes the first exact match, so it picks the newest.

```bash
cd ~/Documents/Personal/Antigravity/Cove
A14=$(git log --format='%h%x09%s' feature/v3-1 | awk -F'\t' '$2 == "release: v3.1-alpha.14" { print $1; exit }')
git log --oneline -1 $A14                          # release: v3.1-alpha.14 (not a2ac1546)
git tag -a v3.1.0-alpha.14 -m "Cove 3.1.0-alpha.14" $A14
git tag --points-at $A14                           # v3.1.0-alpha.14
```

Undo: `git tag -d v3.1.0-alpha.14`.

### 2. Push the branch and the tag. CANNOT BE UNDONE.

Once on GitHub, others can see them, and Vercel makes a preview of the branch.

```bash
git push origin feature/v3-1
git push origin v3.1.0-alpha.14
```

Check afterwards:
- `git rev-parse feature/v3-1 origin/feature/v3-1` prints the same hash twice.
- `git ls-remote --tags origin 'v3.1.0-alpha.*'` shows all fourteen tags.

### 3. Later, only after your review passes

```bash
git merge-base --is-ancestor main feature/v3-1 && echo fast-forward   # must print fast-forward
git branch -f main v3.1.0-alpha.14
git push origin main                               # CANNOT BE UNDONE
```
