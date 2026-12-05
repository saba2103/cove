# Cove `v3-beta.3` (`3.0.0-beta.3+13`) rollout note for Saba

*Release:* `3.0.0-beta.3+13` (About shows `Cove v3-beta.3 (13)`)
*Database:* schema **v22**, unchanged from beta.2. No migration runs on install. Several Home photos live in files, not in the database (V3.11d).
*Checked:* V3.11h took a copy of a lived-in v22 phone with a salary hidden by a beta-2 edit and a beta-2 Home photo. On that copy it ran the repair, a start-date edit, a delete with Undo, several Home photos, a secure paper page and the loader (`test/v3/v3_beta3_release_data_test.dart`). Every row that was there is still there.
*APK:* `build/app/outputs/flutter-apk/app-release.apk`

---

## 1. Back up now, on both phones

1. Open Cove, then More › your photo › Profile and settings › **Backup and restore**.
2. Check that Google Drive is connected and the recovery passphrase is set.
3. Tap **Back up now** and wait until Last backup shows today.
4. Do the same on Ancy's phone.

## 2. Install in place. Never uninstall.

> [!CAUTION]
> Never run `adb uninstall com.app.cove`, never uninstall Cove from Settings, and never run `flutter drive` against a phone without `--keep-app-running`. An uninstall wipes the database, the encryption key, paper files, Mood photos and voice notes, and Home and goal photos.

**Ancy's phone needs at least 1 GB free outside Cove** (Settings › Storage) before the install. An install that runs out of space can fail halfway.

**Saba's phone first.** Install there, open Cove once with a connection, and check that the hidden income is back (step 1 in section 3). Only then install on Ancy's phone.

```bash
adb devices -l
adb -s <saba_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
# check the hidden income is back on Saba's phone, then:
adb -s <ancy_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
```

Install on both phones the same day, **before either of you adds a second Home photo**. A beta.2 phone shows only one photo. When it removes its photo, a beta.3 phone keeps showing it (V3.11g).

## 3. What to try

1. **The hidden income is back (Saba's phone, before Ancy's).** Open Cove once with a connection, then Money › Income. The salary that vanished after its edit shows again for its first month and after. Its "Comes in on" is back to the day it had before the edit. If the new day was the right one, change Starts first (item 4), then the day.
   - If your edit was "Paid for: the month after" in its first month, nothing is repaired: by the V3.10c rule it counts for the next month.
2. **The bottom bar while a page slides.** Open Spends, Loans, Savings, Profile and Habits, then go back and swipe back slowly. No lines show under the menu words while the page slides.
3. **Edit, then delete a monthly salary, and Undo.** Income › a salary › Edit salary. Change something and Save. Then open it again › **Delete this salary** › Delete. It goes from Income, Money and the report. Tap **Undo** on the toast: everything comes back, raises and marks included. Check Ancy's phone too.
4. **Change a salary's start date.** Edit salary › **Starts** › pick a later date. The line under it names the months that will stop counting. Save, then read:
   - Income;
   - Money (the month's income and Left);
   - the report for those months.
   Then try an earlier date: the line names the month that starts to count.
5. **Several Home photos.**
   - Tap the Home photo › the gallery "Photos of the two of you" › + › pick several at once.
   - Back on Home, swipe the photo left and right. Leave it alone: it moves every 5 seconds and pauses for 8 seconds after a swipe.
   - In the gallery, long-press and drag to reorder, and remove one (toast with Undo).
   - Look at the other phone: the same photos in the same order, and the removed one gone.
6. **Open a paper and try a screenshot.** Documents › a paper. Take a screenshot (power + volume down) and open the app switcher. Both should come out blank. Do the same in its full-screen viewer. Leave the paper: screenshots work again.
7. **Open a photo and watch the loader.** Open a paper with photos, a Mood photo, or the Home gallery. A soft band sweeps over the thumbnail while it opens, then the picture fades in. A fast photo shows no loader at all.

## 4. Still looks v2

Unchanged from beta.2:
- About Cove (the changelog page) and What's fresh. The tap counter and the hidden switch show over it.
- Currency (sheet), Our home, Activity, the Roadmap, and How Cove keeps this private. They open from Profile and settings.
- The QR view inside Pair a new phone, and the scan-or-type join page (v2 words, title case).

## 5. Migrations and functions

Expected: none. Actual:
- **Migrations:** none in Phase 11. The nine from beta.2 are still not applied (see `ROLLOUT_V3_BETA2.md` section 6).
- **Functions:** one change, not applied. V3.11d added `home_photo_order` to the silent list in `supabase/functions/notify-partner/index.ts`.
  - Until notify-partner is redeployed, the live relay may send a push for each reorder. The phone drops it by type, so nothing shows.
  - The same redeploy covers the beta.2 kinds still waiting (`home_photo_set`, `home_photo_removed` and the earlier ones).

Nothing was written to the live project.

## 6. Built without a design, and wording

- **`build/reports/V3.11_unframed.md`:** every Phase 11 screen, state and line with no frame, each with a 393-wide screenshot where there is one and what to check. The same list and pictures are in `review/unframed-screens/phase11/phase11-list.md`.
- **`build/reports/V3.11g_wording.md`:** every Phase 11 string for Ancy to confirm.

## 7. Decisions waiting for you

- **Your income edit:** a "Comes in on" day earlier than Starts is repaired; "Paid for: the month after" in the start month is not (V3.11b).
- **Edit salary:** the row says "Starts" (the Add sheet's word), not "Starts from". The delete confirm says "Cancel"; frame 486:14128 says "Keep it" (V3.11c).
- **New sync rule:** a deleted income always beats a later edit (V3.11c).
- **Home photos:** the 12-photo limit and its message, the 5 s / 400 ms / 8 s timings, the gallery's Home bar, and the dots over the photo (V3.11d, V3.11e).
- **Beta-2 photo removal:** not honoured by a beta-3 phone. Install on both before using photos, or ask for a fix (V3.11g).
- **Loader:** its look and the rest after six sweeps (about 8 s) (V3.11f).
- **Papers:** no note on the paper page about screenshots (it needed a new design element) (V3.11f).
- **A Home photo that fails to open:** Home says only "Photo 2 of 5". The gallery says it in words (V3.11g).
- **Redeploy notify-partner** now or at the end of v3.
- The wording and unframed lists in section 6.

## 8. What still waits

- **The invite link follow-ups:** try it with a spare phone, and "Delete everything cancels an open invite link".
- **Your next handoff:** Who pays it on bills, and redrawn artwork.
- **Mood sharing.**
- **The end of v3:**
  - force-push the rewritten history;
  - the Vercel web build check;
  - restrict the Firebase keys;
  - apply the migrations and redeploy notify-partner;
  - then `3.0.0`.
