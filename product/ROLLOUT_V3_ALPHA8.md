# Cove `v3-alpha.8` (`3.0.0-alpha.8+10`) rollout note for Saba

*Release:* `3.0.0-alpha.8+10` (About shows `Cove v3-alpha.8 (10)`)
*Database:* schema **v21**. The migration only adds things:
- an estimate and an order on to-dos, and an order on lists;
- seven new tables: mood entries, good things, mood attachments, folders, papers, paper versions and paper files;
- the eight default folders for each home.

Nothing is dropped or rewritten. Every list, to-do, habit, check-in, plan, routine and spend stays, with every value it had. V3.8m checked this on a copy of a lived-in v20 database (`test/v3/v3_phase8_release_data_test.dart`).
*APK:* `build/app/outputs/flutter-apk/app-release.apk`

---

## 1. Back up now, on both phones

1. Open Cove, then More (or Profile), then **Backup & restore**.
2. Check that Google Drive is connected and the recovery passphrase is set.
3. Tap **Back up now** and wait until Last backup shows today.
4. Do the same on Ancy's phone.

A v20 backup restores on v21 (tested); older ones go through the same migrations. A v21 backup on an older build is refused before anything is touched.

## 2. Install in place. Never uninstall.

> [!CAUTION]
> Never run `adb uninstall com.app.cove`, never uninstall Cove from Settings, and never run `flutter drive` against a phone without `--keep-app-running`. An uninstall wipes the database, the encryption key, your Home photos and, from this build on, **your paper files and mood photos and voice notes**.

```bash
adb devices -l
adb -s <saba_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
adb -s <ancy_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
```

If one phone updates before the other, the older phone carries on. It ignores mood and paper events and keeps every list and to-do. When it updates, it catches up once.

**There is no way back to v2 in this build.** V3.8i removed "Try the new Cove" with the old Profile screen, and a v21 database cannot be opened by alpha.7. See section 8.

## 3. What to try together

1. **Open More.** You see the Statement check (when a statement is waiting), the four cards (To-do lists, Mood, Documents, Accounts and cards) and your Profile row.
2. **Add a to-do with an estimate.** Tap + and then To-do (or + on the To-do page). Type it, pick a list and Add. Then open it, choose 15 min under TAKES, and Save. Open Time and then the Day page: it shows in **Fill the gaps** when there is a free gap that fits.
3. **Tick and undo.** Tick it on the To-do page. "Done" shows with Undo. Untick it from Done ("Unticked …").
4. **Check in on Mood.** More → Mood: pick a face, slide, pick feelings, write the line, add three good things. It saves as you go ("✓ Saved · only you"). From Time → Habits → **End of day** opens the same page.
5. **Share one entry and not another.** Tap "Saved · only you" to share today's entry with Ancy, with Undo. Leave another day private. On Ancy's phone, the shared day shows. The private one shows an empty ring and "Not shared".
6. **Open Mood insights.** Under Mood, open Insights: Mostly, Day by day, Felt most, Stands out. It needs 3 check-ins; with fewer it says "Not enough yet".
7. **Add a paper with a photo and one with a PDF.** More → Documents. It asks for the phone's lock first. Then use Add a paper: Take a photo for one, Choose a file (PDF) for the other.
8. **Mark one Just you and one Both.** "Just you" is the default. Set the other to "Both of you".
9. **See it on Ancy's phone.** Ancy's Documents lists the shared paper only. Its page says "The file is on Saba's phone." The private one does not appear at all.
10. **Set an expiry.** On a paper, set "Renews on" or "Ends on" within 90 days. It shows in Coming up. Reminders come 30 and 7 days before, at 9 AM.
11. **Renew a paper.** On the paper, use "Add the new policy" with a new file and date. The old one moves to History.
12. **Export.** Profile and settings → Your data → Export. Pick This month, This year or Everything, then Make the file and Save the file. Mood is never in it. "Include the paper files" asks for the lock, and warns that the zip is then not encrypted.
13. **Open Profile and find Backup and restore.** Your photo on More opens Profile and settings. Backup and restore is under Your data.
14. **See a Day one page.** A tab with nothing in it shows its Day one page, for example Routines or Habits on a fresh phone, or To-do with no lists. To see one on a phone that has data, look at the goldens `test/golden/goldens/v3k_*_day_one.393dp.light.png` and `v3_todo_day_one`, `v3_mood_day_one`, `v3_documents_day_one`. Day one never shows over your records.

## 4. Built without a design (please look at these)

Every screen, sheet, state and wording built without a Figma frame is in **`build/reports/V3.8_unframed.md`**: 76 rows, each with a screenshot at 393 wide where there is a screen, and what to check. The words for Ancy to confirm are in one place in `build/reports/V3.8l_wording.md`.

These frames did not exist:
- The to-do item sheet (with the TAKES estimate chips), the New list / Rename sheet, the list menu, and the delete-list confirmation
- Where archived lists live (there is no place yet)
- "+ New list" typed in place in Add a to-do
- The Mood photo and voice note sheets, the line's attachments, a past day (read-only), and "Saved · only you"
- Mood insights with fewer than 3 check-ins, a tie, and the other "Stands out" wordings
- The Documents lock gate (locked, no screen lock, web)
- Edit folders, rename sheets, the paper's detail pickers, and the delete-paper confirmation
- A paper's History and the file viewer
- "The file is on Saba's phone."
- The renew sheet ("Add the new policy") and the page list in Add a paper
- The pages behind Profile and settings: Privacy ("What Ancy sees"), Reminders (quiet hours), Notifications, Backup and restore, Your profile, Pair a new phone, Sign out, Leave home, Delete everything
- The Export sheet and its states
- Joining: the scan-or-type page, camera unavailable, waiting for the two words, the two-word check on the inviter's phone, and the error and no-connection lines
- The paper reminder and mood reminder notifications

## 5. Still v2, and what comes later

- **Still v2 (light, not restyled):**
  - Currency (sheet), Our home, Activity, What's fresh, the Roadmap, and How Cove keeps this private. They open from Profile and settings.
  - The QR view inside Pair a new phone.
  - The scan-or-type join page, which keeps the v2 words in title case.
- **Later:** Phase 9:
  - Illustrations. Every place that needs one shows a v3 line icon for now: Day one pages, Add a paper and Joining.
  - The carry-overs from earlier reviews.
  - It ends as `3.0.0-beta.1`.

## 6. Supabase: nothing applied, one redeploy needed

Nothing was written to the live project. These eight migration files are in git and are **not applied**:

1. `supabase/migrations/20261126000000_v3_budget_month_events.sql` (budget month)
2. `supabase/migrations/20261127000000_v3_income_events.sql` (income)
3. `supabase/migrations/20261128000000_v3_reports_and_allocations_events.sql` (reports)
4. `supabase/migrations/20261128120000_v3_commitments_events.sql` (commitments)
5. `supabase/migrations/20261202000000_v3_accounts_events.sql` (accounts)
6. `supabase/migrations/20261203000000_v3_savings_events.sql` (savings)
7. `supabase/migrations/20261204000000_v3_time_events.sql` (time)
8. `supabase/migrations/20261205000000_v3_more_events.sql` (more, new)

The relay works without them, because `event_type` is plain text.

**notify-partner needs a redeploy** (`supabase/functions/notify-partner/index.ts`).
- **Phase 8 adds four types to `SILENT_SYNC_EVENTS`:** `mood_entry_saved`, `mood_entry_withdrawn`, `paper_saved` and `paper_withdrawn`. Mood and papers must never push.
  - Until the redeploy, the live relay still pushes them.
  - The phone drops them on the type alone (V3.8l), so nothing shows. A push is still sent, though, and it says that something happened.
- **Still waiting from earlier phases:** `time_ask_created`, `time_ask_answered` (Phase 7) and `saving_goal_reached` (Phase 6).
- **Local only (no relay change):**
  - Paper reminders: "Documents", "<name> runs out in 30 days." for a shared paper, "A paper runs out in 30 days." for a private one.
  - The mood reminder: "End of day", "How was today?".
- Wording for Ancy to confirm: `build/reports/V3.8l_wording.md`.

## 7. New Android permissions

- Camera, for a paper photo and the mood photo. Android asks the first time it is used.
- Microphone, for the mood voice note. Android asks the first time it is used.
- Biometric, for the Documents lock. Android does not ask for this one.

## 8. Back to v2

**Saba to decide:**
- alpha.8 has no switch back to v2. "Try the new Cove" went with the old Profile screen (V3.8i).
- The alpha.7 APK cannot open a v21 database.

If v2 is needed, the choices are:
- (a) a hidden or debug-only switch in a follow-up build;
- (b) restore a pre-alpha.8 backup on a reinstalled alpha.7. This wipes the phone, so it is not recommended.
