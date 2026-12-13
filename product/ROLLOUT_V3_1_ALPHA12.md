# Cove 3.1.0-alpha.12 (`3.1.0-alpha.12+26`) rollout note for Saba

*Release:* `3.1.0-alpha.12+26`. More › About Cove reads **`Version v3.1-alpha.12 (26)`**, and the old About reads `Cove v3.1-alpha.12 (26) · Designed for Two`.
*Database:* schema **v24**, unchanged. Phase 21 added no column or table. Nothing to upgrade on the phones (tested on a copy of the realistic v24 phone).
*Supabase:* **nothing by hand.** Phase 21 wrote no SQL and changed no function (see A).
*Branch:* `feature/v3-1`. alpha.12 is Phase 21 (V3.21a to V3.21k) on top of `289bd87a` (release: v3.1-alpha.11), plus its own release commit.
*APK:* `build/app/outputs/flutter-apk/app-release.apk`
*Do the steps in this order.* Steps marked **CANNOT BE UNDONE** have no way back once done.

---

## A. Supabase by hand

**None.** V3.21i and V3.21j wrote no server file:
- the birthday travels inside the sealed `member_profile_updated` event the profile already uses, so the relay and `notify-partner` see nothing new;
- the QR link form needs no server; App Links need a web address and a file on the web host (F.2), not Supabase.

If you ever redeploy `notify-partner` for another reason, `supabase functions download notify-partner` overwrites the local `supabase/functions/notify-partner/index.ts`: back it up first.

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

Then open More › About Cove on each phone. The label goes from **`v3.1-alpha.11 (25)`** to **`v3.1-alpha.12 (26)`**.

## C. What to try on two phones

1. **The Spends pick and the pill.** On Money, set the view pill to "only mine", then open Spends: it starts on your Who spent card. "Only theirs" starts on Ancy's, Together on neither. Tap a card on Spends: only Spends changes, the pill stays.
2. **A shared spend at half.** Add a spend for Both. In your pick the row shows the half, with the full amount small and struck out. Check the All tab by date and by amount, and search.
3. **The two sheets.** With your pick on, tap a day on Daily and a category on Categories. Your spends are normal; Ancy's are dimmed under "Ancy's" and do nothing when tapped.
4. **The pinned row.** Scroll Money, Bills, Mood, Profile and a settings page: the back arrow, the title and the page's own controls stay at the top. Home scrolls as before.
5. **A past mood.** On Mood, tap the calendar button, pick a day last week, add a mood. Future days cannot be picked. Ancy's phone gets no notification for it.
6. **Home's stack swipe.** With two or more missed bills or loans, swipe the stack up and down slowly: it moves card by card. Home still scrolls from outside the stack.
7. **A PDF export.** Profile › Export, pick PDF, This month, then share it to Files and open it.
8. **A birthday.** On your phone, Edit profile › Birthday (day and month, no year). On Ancy's phone, open the Calendar on that day: "Saba's birthday" is the gift row, and it can be Home's next big day. Her phone reminds her seven days before at 9:00. Clear it on your phone and the row goes on hers.
9. **The QR from a phone camera:** only if a web address was set for the build (F.2). **This APK was built with no web address, so the QR holds the six digits, exactly as alpha.11**, and a phone camera does nothing with it.

## D. What cannot be tried without a spare phone

**Delete everything with a partner.** Never try it on your or Ancy's real Cove. The tests cover it end to end over two simulated phones (`v3_phase21_delete_e2e_test.dart`, 18 tests): ask, yes, no ("Ancy said no. Nothing was deleted."), cancel, expiry after 7 days, Delete only on this phone, either phone offline, and an open invite link.

Known edge (V3.21k, not fixed): an ask queued while the asking phone is offline, and only sent after its 7 days, reaches the partner as a fresh ask. Your call whether a later prompt fixes it.

## E. For your review

- Screens and words built without a design: `review/unframed-screens/phase21/phase21-list.md` (also `build/reports/V3.21_unframed.md`).
- Wording for Ancy to confirm: **`build/reports/V3.21k_wording.md`** (every new Phase 21 string, with the twelve PROPOSED choices at the top).
- The PROPOSED choices 1 to 12 at the top of `product/PROMPTS-V3-PHASE21.md`.

## F. Still yours

1. **Terms and Privacy policy text**, after the landing page. The rows keep what they show today.
2. **The web address and `assetlinks.json` for App Links**: see `product/APP_LINKS_SETUP.md` (the file to host at `/.well-known/assetlinks.json`, the signing fingerprints, the `COVE_WEB_ORIGIN` build flag, and the `adb` checks). Until then the QR is the six digits.
3. **Cleanup of what the server keeps after Delete everything** (the home, both member rows, events, deliveries, push tokens, the avatar), before `1.0.0-beta.1`.
4. The Phase 15 to 21 reviews and Ancy's wording lists (`V3.15j` to `V3.21k`).

## G. The Git part

Checked with git on 14 Dec 2026: alpha.1 to alpha.11 are tagged; `main`, `origin/main` and `origin/feature/v3-1` are at `289bd87a` (alpha.11). `main` is an ancestor of `feature/v3-1`, so moving it is a fast-forward. `git branch -f` moves `main` without switching branches.

### 1. Tag alpha.12 on the release commit and move main

```bash
cd ~/Documents/Personal/Antigravity/Cove
git merge-base --is-ancestor main feature/v3-1 && echo fast-forward   # must print fast-forward
A12=$(git log --format=%h -1 --grep "release: v3.1-alpha.12$" feature/v3-1)
git log --oneline -1 $A12                          # release: v3.1-alpha.12
git tag -a v3.1.0-alpha.12 -m "Cove 3.1.0-alpha.12" $A12
git branch -f main feature/v3-1
git log --oneline -1 main                          # release: v3.1-alpha.12
git tag --points-at main                           # v3.1.0-alpha.12
```

Still local, and can be undone:

```bash
git branch -f main 289bd87a
git tag -d v3.1.0-alpha.12
```

### 2. Push. CANNOT BE UNDONE.

Once on GitHub, others (and Vercel, if you deploy) can see them. A pushed tag can be deleted, but anyone who fetched it keeps it. You do these; Claude did none.

```bash
git push origin main
git push origin v3.1.0-alpha.12
git push origin feature/v3-1        # optional: keeps the branch on GitHub (it is at alpha.11 there)
```

Check afterwards:
- `git rev-parse main origin/main` prints the same hash twice.
- `git ls-remote --tags origin 'v3.1.0-alpha.*'` shows all twelve tags.
