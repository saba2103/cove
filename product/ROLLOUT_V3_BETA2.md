# Cove `v3-beta.2` (`3.0.0-beta.2+12`) rollout note for Saba

*Release:* `3.0.0-beta.2+12` (About shows `Cove v3-beta.2 (12)`)
*Database:* schema **v22** (was v21). One additive migration: `local_incomes` gains `paid_for` and `paid_for_from`. Every existing salary reads "The same month", so every number stays as it was.
*Checked:* V3.10j opened a copy of a lived-in v21 phone with v22 and used every Phase 10 change on it (`test/v3/v3_beta2_release_data_test.dart`): no row lost, only the intended rows changed.
*APK:* `build/app/outputs/flutter-apk/app-release.apk`

---

## 1. Back up now, on both phones

1. Open Cove, then More › your photo › Profile and settings › **Backup and restore**.
2. Check that Google Drive is connected and the recovery passphrase is set.
3. Tap **Back up now** and wait until Last backup shows today.
4. Do the same on Ancy's phone.

A backup made on beta.2 (v22) cannot be restored on beta.1. Beta.1 refuses it with "This backup was made by a newer version of Cove." and changes nothing.

## 2. Install in place. Never uninstall.

> [!CAUTION]
> Never run `adb uninstall com.app.cove`, never uninstall Cove from Settings, and never run `flutter drive` against a phone without `--keep-app-running`. An uninstall wipes the database, the encryption key, paper files, Mood photos and voice notes, and Home and goal photos.

```bash
adb devices -l
adb -s <saba_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
adb -s <ancy_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
```

Update both phones the same day. A beta.1 phone keeps working with a beta.2 phone, but it ignores the Home photo and the "Paid for" choice.

## 3. What to try

1. **One bottom bar.** Open Profile, Habits, Loans and Savings, go back, and swipe back. Watch the bar: there is only ever one, and it does not jump.
2. **The status bar area.** Scroll a long page (Spends, Money, Profile). Nothing shows under the clock and icons.
3. **Back on the Money pages.** Spends, Loans, Savings and Income each have Back at the top left. From Money it returns to Money; from a Home widget it returns to Home.
4. **The arrows.** Savings › All history; a goal's "Put it in already? Tick it" and "Used the money? Close the goal"; a kind's All history. Each ends in the arrow icon.
5. **Left to pay.** On Loans, tap anywhere on the Left to pay card: All loans opens.
6. **Salary paid for the month after.** Income › your salary › Edit › Paid for › **The month after**, Save. Then read:
   - Income: "Paid for the month after" under the salary, and this month's income;
   - Money: the month's income and Left;
   - the report for the month.
   The salary that landed late last month now counts for this month. The pay day and the bank page do not move. Past months stay as they were.
7. **The shared Home photo.** Change the Home photo on one phone. The other phone shows it once it syncs. Remove it on the other: it goes on both. No notification. A photo set before beta.2 stays on its phone until one of you changes it.
8. **Edit and delete a SIP and an investment.** Savings › tap a SIP: the detail opens. Edit an amount and check Savings and Money. Then Delete a SIP (what it put in stays in Savings) and Undo. Do the same with a one-time saving.
9. **The previews.** More › Mood › tap an entry's photo: it opens full screen (pinch, double tap, swipe down to close). Documents › a paper with photos: the pictures show on its page; tap one. A paper with a PDF shows its first page.
10. **Categories.** Profile and settings › Categories › the pencil on a category you added:
    - Rename it: spends, bills and budgets follow the new name, on both phones.
    - Remove one with no spends: it goes at once, with Undo.
    - Remove one with spends: "Where should these go?" › pick one › Move and remove. Undo puts everything back.
11. **The tap counter.** Profile and settings › About Cove › tap the version tag. From the third tap a quiet toast counts down ("4 more taps to use the old Cove"). Stop, wait 3 seconds, and it starts again.
12. **The invite link.** First apply the invite link migration (section 6); without it, making a link fails. Then Profile › Home › Bring Ancy in › Share the link (or Copy link). Open it on Ancy's phone: "Saba invited you". Open it a second time: "This link was already used". Then make a new 6-digit code and use it as before.
    - Without a web domain set (`COVE_WEB_ORIGIN`), the link is `cove://join#…`. Some messengers do not make that tappable; paste it into the phone's browser address bar or a note if so.
    - Ancy's phone is already in your home, so opening a link there shows "This phone is already in a home" with nothing changed. To see the join, use a test phone or a test account.

## 4. Still looks v2

- About Cove (the changelog page) and What's fresh. The tap counter and the hidden switch show over it.
- Currency (sheet), Our home, Activity, the Roadmap, and How Cove keeps this private. They open from Profile and settings.
- The QR view inside Pair a new phone, and the scan-or-type join page (v2 words, title case).

## 5. Built without a design, and wording

- **`build/reports/V3.10_unframed.md`:** the 24 Phase 10 screens and changes with no frame, each with a 393-wide screenshot where there is one and what to check. The same list and pictures are in `review/unframed-screens/phase10-list.md` and `review/unframed-screens/phase10/`.
- **`build/reports/V3.10i_wording.md`:** every Phase 10 string for Ancy to confirm.

## 6. Supabase: nothing applied, one redeploy needed

Nothing was written to the live project. These nine files are in git and are **not applied**:

1. `supabase/migrations/20261126000000_v3_budget_month_events.sql` (budget-month)
2. `supabase/migrations/20261127000000_v3_income_events.sql` (income)
3. `supabase/migrations/20261128000000_v3_reports_and_allocations_events.sql` (reports)
4. `supabase/migrations/20261128120000_v3_commitments_events.sql` (commitments)
5. `supabase/migrations/20261202000000_v3_accounts_events.sql` (accounts)
6. `supabase/migrations/20261203000000_v3_savings_events.sql` (savings)
7. `supabase/migrations/20261204000000_v3_time_events.sql` (time)
8. `supabase/migrations/20261205000000_v3_more_events.sql` (more)
9. **New in Phase 10:** `supabase/migrations/20261206000000_v3_invite_links.sql`: the `invite_links` table and `create_invite_link`, `cancel_invite_link`, `lookup_invite_link`, `redeem_invite_link`. **The invite link needs this one.** The 6-digit code and the QR do not.

The first eight are not needed for the relay to work, because `event_type` is plain text.

**notify-partner needs a redeploy** (`supabase/functions/notify-partner/index.ts`, as in git). Phase 10 adds no new function (V3.10h has none) and two new event types, both silent:
- `home_photo_set` and `home_photo_removed` (V3.10d). Until the redeploy, the live relay may push a notification for every Home photo change (the phone drops it by type, so nothing shows, but a push is sent).
- Still waiting from earlier phases: `mood_entry_saved`, `mood_entry_withdrawn`, `paper_saved`, `paper_withdrawn`, `time_ask_created`, `time_ask_answered`, `saving_goal_reached`.
- Invite links never pass through this function.

## 7. Decisions waiting for you

- Apply the invite link migration now (to try the link in beta.2) or at the end of v3.
- Set `COVE_WEB_ORIGIN` and a domain so links are `https://…/join#…`.
- Delete everything does not cancel an open invite link (it stays valid for 7 days, but nobody can join through it).
- Paid for: the switch month counts the same credit twice (V3.10c); Export stays one row per credit date.
- Categories: a removed category's budget is not added to the destination; bills follow only when the name is not a bill chip.
- Papers have no `FLAG_SECURE`; previews hide while the app is away, but Android may still catch them in the app switcher (adding it also blocks screenshots).
- The V3.10b items: Paid from row on Mark loans closed, New loan Who pays chips vs row, the extra chevron on a weekly routine's Repeats.
- The wording and unframed lists in section 5.

## 8. What comes after beta.2

Your next handoff (Who pays it on bills, redrawn artwork), Mood sharing, and the end of v3: force-push the rewritten history, the Vercel web build check, restrict the Firebase keys, apply the nine migrations, redeploy notify-partner, then `3.0.0`.
