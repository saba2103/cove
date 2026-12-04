# Cove `v3-beta.1` (`3.0.0-beta.1+11`) rollout note for Saba

*Release:* `3.0.0-beta.1+11` (About shows `Cove v3-beta.1 (11)`)
*Database:* schema **v21**, unchanged from alpha.8. No migration runs on the database.
*On first start:* Mood photos and voice notes saved before this build are encrypted once, in place. A file that cannot be checked stays as it was and is tried again on the next start. V3.9j checked this on a lived-in v21 copy (`test/v3/v3_beta1_release_data_test.dart`): every row kept, every photo and voice note opens.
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

```bash
adb devices -l
adb -s <saba_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
adb -s <ancy_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
```

alpha.8 and beta.1 share schema v21, so either phone can update first.

## 3. What to try

1. **Every Day one tab on a fresh home.** Use a test home (or a test phone) with no records. Open Home, Money, Income, Spends, Bills, Loans, Savings, Time, Routines, Habits, To-do, Mood, Documents and Accounts and cards. Each shows its picture above the headline. Day one never shows over your records.
2. **Each celebration.** Budget held (a month inside the budget), All bills paid, Loan-free and Loan closed (close the last loan), Fund full (fill the emergency fund), Habit sticks. Each shows its picture, with no sound and no buzz. Goal reached keeps its photo place.
3. **A Mood photo and voice note.** More › Mood: add a photo and record a voice note, close Mood, open it again: the photo shows and the note plays. Entries from before this build should open too.
4. **Delete everything, on a test home only.** Add a Mood photo, a paper, a goal photo and a Home photo, then Profile and settings › Delete everything. Check that no photo remains anywhere in Cove and that the phone's Files app shows nothing of Cove's. Never on your real home: there is no undo.
5. **The hidden way back to v2 (PROPOSED).** Profile and settings › About Cove › tap the version tag seven times › "Use the old Cove". The v2 screens come back with every record. Then the old Profile's **Try the new Cove** brings v3 back. Nothing is deleted either way.
6. **Archive and restore a to-do list (PROPOSED).** To-do › "•••" by a list › Archive (Undo shows). Then "•••" › Archived › Restore. The list comes back with its to-dos. An app restart no longer deletes archived lists.
7. **A custom category (PROPOSED).** Profile and settings › Categories › Add a category: a name and a colour. It shows in Add a spend, Edit spend, Filter and Budget setup. Hide one you do not use: it leaves the pickers but stays in totals. These choices stay on this phone (they do not sync to Ancy).

## 4. Still looks v2

- About Cove (the changelog page) and What's fresh. The hidden switch opens over it.
- Currency (sheet), Our home, Activity, the Roadmap, and How Cove keeps this private. They open from Profile and settings.
- The QR view inside Pair a new phone, and the scan-or-type join page (v2 words, title case).

## 5. Built without a design, and the art

- **`build/reports/V3.9_unframed.md`:** the 9 Phase 9 screens and changes with no frame, each with a 393-wide screenshot where there is a screen and what to check. Words for Ancy to confirm: `build/reports/V3.9i_wording.md`.
- **`build/reports/V3.9_art_notes.md`:** every picture place with its name, the places that still use a line icon and why, and the artwork you may want redrawn.

**Artwork still missing:**
- The small isometric icons on the numbered Day one step rows (every Day one page except Spends; nodes listed in `build/reports/V3.9b.md`). They show line icons on mist plates.
- The Add SIP header (486:25574), Add a paper header (486:33795) and New routine header (486:31760).
- Spends "Runs out soon" (no slot).

**Artwork you may want redrawn:** `welcome` and `fund-full` are the same piggy bank; `loan-free` and `loan-closed` the same bank; `join` repeats `time`; `joined` repeats `home`; `budget-held` repeats `money`; `bills-paid` repeats `bills`; `habit-sticks` repeats `habits`; `mood` is a document with bars, not a face; `bills` and `bills-paid` draw "$", not ₹.

## 6. Supabase: nothing applied, one redeploy needed

Nothing was written to the live project. Phase 9 adds no migration. These eight files are in git and are **not applied**:

1. `supabase/migrations/20261126000000_v3_budget_month_events.sql` (budget-month)
2. `supabase/migrations/20261127000000_v3_income_events.sql` (income)
3. `supabase/migrations/20261128000000_v3_reports_and_allocations_events.sql` (reports)
4. `supabase/migrations/20261128120000_v3_commitments_events.sql` (commitments)
5. `supabase/migrations/20261202000000_v3_accounts_events.sql` (accounts)
6. `supabase/migrations/20261203000000_v3_savings_events.sql` (savings)
7. `supabase/migrations/20261204000000_v3_time_events.sql` (time)
8. `supabase/migrations/20261205000000_v3_more_events.sql` (more)

The relay works without them, because `event_type` is plain text.

**notify-partner needs a redeploy** (`supabase/functions/notify-partner/index.ts`, as in git). It holds every v3 type from Phases 2 to 8; Phase 9 adds none (archive and restore use `list_updated`, already silent). Until the redeploy:
- the live relay still pushes `mood_entry_saved`, `mood_entry_withdrawn`, `paper_saved` and `paper_withdrawn` (Phase 8). The phone drops them by type, so nothing shows, but a push is still sent;
- the Phase 6 and 7 changes still wait: `time_ask_created`, `time_ask_answered` and `saving_goal_reached`;
- any other v3 type added to the file since the last deploy behaves as the deployed copy decides.

## 7. Decisions waiting for you

- The PROPOSED items: the hidden way back (seven taps on the version tag), archived lists, the Categories page and its choices staying on this phone.
- Fund full's piggy size (frame about 105, build 200); celebrations at 200% text scroll to their buttons (accept, or clamp the text).
- "Every habit kept." (d28) stays until you decide.
- Delete everything also empties the support folder (plugin files such as Firebase's install id). A Mood photo added with no home key is dropped without a message.
- The step-row icons: keep line icons, or use the isometric icons already in `assets/v3/icons_primary/`.
- The wording lists: `build/reports/V3.9i_wording.md`.

## 8. What comes after beta.1

The end of v3: force-push the rewritten history, the Vercel web build check, restrict the Firebase keys, apply the eight migrations, redeploy notify-partner, then `3.0.0`.
