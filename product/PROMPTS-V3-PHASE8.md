# Cove v3 — Phase 8 (More): prompts for Antigravity

*4 Dec 2026.* Design source: Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove" (`437:33077`), final. Plan: `claude/cove-v3-poa.md` (in the Cove project). Phases 0 to 7 are done; Phase 7 is `3.0.0-alpha.7+9`, schema v20.

**Read first, every prompt.** Rules 1 to 11, "Reference values read from Figma", the decisions list and the "Version" section at the top of `product/PROMPTS-V3-PHASE0-1.md` apply to every prompt here, unchanged. That includes LOOK FIRST (rule 9), COMPARE AFTER (rule 10) and the report file with its four header lines (rule 11). The Phase 2 to 7 decisions (categories, hidden-until-its-phase, never apply anything to live Supabase, nickname and last four only, silent celebrations, the standing "Screens with no design" rule below) still hold. The Phase 8 frame list is at the bottom of this file. If the Figma MCP does not answer, use the PNGs in `docs/figma-v3/` and say so in the report. The queue runner sends you one prompt at a time. This phase runs with no review pauses; Saba reviews it once, after the release prompt.

**Screens with no design (Saba's standing request, 3 Dec 2026).** Any screen, sheet, state, confirmation, empty state or wording that you build without a Figma frame must be flagged for his review, every time, not only where a prompt names it. Do three things: (1) put a `// NO-FRAME: <what it is>` comment on the entry widget in code; (2) end that prompt's report (`build/reports/<id>.md`) with a section "Built without a design" listing each one: its name, where it opens from, what existing pattern it was built from, and what to check; (3) if a prompt did not name it but you had to invent it, still list it. Build such screens from the V3.2c sheet pattern and rule 6, plain and undecorated, with no invented content. V3.8m collects every entry into `build/reports/V3.8_unframed.md`, one row per screen with its screenshot, and the tracker's review list uses that file.

**This phase handles the two most private things in Cove: how a person felt, and their papers.** Both are sensitive personal data (India's DPDP Act). The rules in "Decisions for this phase" are strict on purpose. When a rule and a convenience disagree, the rule wins and you say so in the report.

## What Phase 8 builds
The More tab and everything behind it: the More front page, To-do lists and Add a to-do, Mood and Mood insights, Documents (folders, a folder, a paper, Add a paper), Profile and settings, and Export. Accounts and cards (built in Phase 5) is wired into More. It replaces the v2 Profile screen that the More tab shows today, and it switches on the three things earlier phases hid: the Time page's "End of day" row (opens Mood), the to-do estimates in "Fill the gaps", and the Add picker's To-do route. It ends with a catch-up for the Day one pages that were not built in earlier phases and the four Joining frames, because the Figma page gained them.

## What exists today (read before you plan)
- Schema is v20. `LocalLists` (name, `isArchived`, createdAt, createdBy) and `LocalListItems` (title, notes, `dueDate`, `isCompleted`, completedAt/By, `owner`) already exist and sync. There is no estimate field, no list order and no list colour.
- v2 screens: `lib/features/lists/` (`lists_screen.dart`, `list_item_detail_sheet.dart`, `create_list_dialog.dart`, `list_controller.dart`) and `lib/features/profile/profile_screen.dart` (1,298 lines: Settings, Accounts and cards, Preferences with Currency and Monthly budget, Notifications toggles for Lists, Expenses, Commitments, Habits and Calendar, Household with Switch Home and Pair a new phone, About Cove with Roadmap and privacy, Backup and restore, Account with Sign out, Leave and Delete, Try the new Cove). `lib/v3/shell/v3_shell.dart` shows `ProfileScreen` for the More tab ("v2 in light mode until Phase 8").
- There is no Mood and no Documents anywhere in the app. `lib/features/backup/` holds the encrypted backup (`backup_crypto.dart`, Argon2id plus an envelope), `flutter_secure_storage` holds keys, and `image_picker` is a dependency. These are NOT dependencies yet: a PDF/file picker, the phone's lock (`local_auth`), a voice recorder, a share or save-file sheet. Add the fewest packages you need, well-maintained ones (flutter.dev or widely used), list each with its reason and licence in the report, and add the Android permissions that go with them (camera, microphone, biometric) with the plain explanation text.
- `lib/v3/accounts/` (Phase 5) has the Accounts and cards page, the card page, the bank page and the statement check; the Statement check nudge at the top of More comes from there (`v3_statement_check_sheet.dart`).
- Home already has a To-do widget (wide). The Add picker's `To-do` tile opens the legacy v2 add flow. "Fill the gaps" has a to-do source that is empty (V3.7). The Time page hides its "End of day" row.
- `V3Illustration` throws in release builds when artwork is missing, so Phase 8 screens must NOT use `V3Illustration` until Phase 9 ships the art. Use the v3 line icons (`lib/v3/widgets/v3_icons.dart`, `v3_primary_icons.dart`) in the illustration places and list each place in the report.

## Decisions for this phase (proposed by Claude, 4 Dec 2026; Saba confirms or changes any of them)
- **Mood is private by default and shared one entry at a time** (decision 4). The "Saved · shared with Ancy" line in the frame shows the shared state. By default a new entry reads "Saved · only you". Tapping that line switches the entry between only you and shared with Ancy, with Undo. One entry is one unit: the face, the feelings, the line and the three good things are shared together or not at all. A photo or voice note attached to the line never leaves the phone, shared or not. Ancy's row in "This week" and in "Day by day" shows an empty ring and "Not shared" for any day she did not share. Nothing about Mood goes into logs, analytics events, crash reports or notification text. The check-in reminder says only "How was today?".
- **Papers: the file never leaves the phone that added it** (decision 5, no server sync). A paper marked "Just you" is stored encrypted on the phone and in the backup, and nothing about it syncs. A paper marked "Both of you" syncs its details only (name, folder, dates, who sees it, reminder), so Ancy's phone lists it and reminds her; the file itself stays on the phone that added it, and on Ancy's phone the paper page says "The file is on Saba's phone." There is no frame for that line; build it and flag it.
- **Files are encrypted at rest** with a key from the existing home key store (AES-GCM), one file per paper (a paper may have several pages), stored in the app's private folder and added to the backup snapshot. A photo is shrunk to 2,000 px on its long side as JPEG; a file may be up to 10 MB; say so plainly when something is refused. Nothing is written to the phone's gallery or downloads.
- **"Locked with your phone's lock."** Opening Documents (and a paper) asks for the phone's biometric or PIN through `local_auth`, and asks again after the app has been away for 2 minutes. If the phone has no screen lock, Documents does not open and says "Set a screen lock on this phone to keep papers safe." Documents is not offered on the web build (say "Available in the Cove Android app", as Drive backup does). Flag both lines.
- **Expiry dates become reminders:** 30 days and 7 days before, to both of you for a shared paper and to the owner only for a private one, through the existing reminder pipeline. New notification types are listed for the notify-partner redeploy; do not deploy. The reminder text carries the paper's name only for papers shared with both; a private paper's reminder says "A paper runs out in 30 days." Flag the wording.
- **Renewing keeps history.** "Add the new policy" adds the new file and dates as the current version and moves the old one to the paper's History (the frame says "The old one stays in History"). There is no frame for History; build a plain list of earlier versions and flag it.
- **To-dos.** An estimate ("5 min") is optional, set in the item's detail sheet (there is no frame for it: chips 5, 15, 30, 45, 60 minutes plus "Other", flagged). Only open to-dos with an estimate feed "Fill the gaps". The assignee avatar is the existing `owner`: a to-do with no owner shows no avatar. A list's progress bar and its "2 of 4 packed" line: the frame says "packed" only because the list is Goa packing. Build "N of M done" for every list that has a done item, and flag the wording.
- **One check-in per person per day**, editable until midnight, read-only after. "Saves as you go": every change writes at once and the "Saved" tick shows; there is no Save button.
- **"Stands out" on Mood insights** is derived, never invented: the best day of the seven (both Great, or highest level), and extra facts ("every habit kept", "lunch cooked at home together") only when the records say so (habits and plans). If only the mood fact is true, say only that. Flag the wording.
- **Profile and settings.** The frame has Your profile, Reminders, Home (frame says "The Nest"), Privacy, Categories, Month, Export and Delete everything. The word is "Home", never "The Nest" (decision 8), including "At home with Ancy since Jun 2026" where the frame says "In The Nest with Ancy since Jun 2026" (flag the new wording). Every v2 setting stays reachable: Backup and restore, Notifications per area, Currency, Monthly budget (the Month row opens it), Switch home, Pair a new phone, About with the changelog, Roadmap, How Cove keeps this private, Sign out, Leave home. The frame has no rows for these; put them in the existing sections or in a new "More settings" section, built from the same row pattern, and flag each. v3 is light-only: do not carry over the Light, Dark, System choice.
- **Export** is one .zip of plain CSV files: spends, bills and EMIs, income, savings, to-dos, plans. The papers part is a CSV list (name, folder, dates, who sees it) with no files. A second switch, "Include the paper files", needs the phone's lock, says the zip is then not encrypted, and puts the decrypted files in it. Mood is never in an export. Saba should confirm this before Phase 8 is reviewed.
- **Day one and Joining.** The Figma page now has Day one pages for every tab (Home, Money, Income, Bills, Loans, Savings, Time, Routines, Habits, To-do lists, Mood, Documents, Accounts and cards; Spends was built earlier), four Joining frames, and an illustration sheet. Bills, Loans, Time, Routines and Habits were not built in Phases 4 and 7 because the frames did not exist then. V3.8k builds them, using line icons (see above), and restyles the Joining flow. The illustration artwork is exported in Phase 9.
- **Paper files are backed up one by one (Saba, 4 Dec 2026).** Not inside the one envelope; see V3.8g item 6.
- **Version:** Phase 8 ends as `3.0.0-alpha.8+10` (display `v3-alpha.8`), schema v21. Never apply migrations to live Supabase; the v3 flag gates everything; with it off, v2 is untouched.

---

## V3.8a — More data: schema v21

````
Do prompt V3.8a from product/PROMPTS-V3-PHASE8.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

No Figma for this prompt. Read first: lib/sync/db/app_database.dart (LocalLists, LocalListItems, LocalCheckinReminders, LocalNotificationPreferences), the V3.7a report (build/reports/V3.7a.md) for the migration, snapshot, outbox, applied-events and backup pattern, lib/features/backup/ (what the snapshot covers and how big it can get), and the "What exists today" and "Decisions" sections of this file.

Add schema v21, additive only (nothing dropped, renamed or rewritten):
1. To-dos: on LocalListItems add estimateMinutes (nullable int) and sortOrder (int, default 0; backfill by createdAt); on LocalLists add sortOrder (int, default 0; backfill by createdAt). Existing rows keep their values.
2. LocalMoodEntries (id, homeId, memberId, date (text yyyy-mm-dd), level (1 to 5), fine (0 to 100, the slider), feelingsJson, line (nullable text), isShared (bool, default false), createdAt, updatedAt) with one row per person per date, and LocalGoodThings (id, entryId, position 1 to 3, text). A photo or voice note is a local file path in LocalMoodAttachments (entryId, kind photo|voice, localPath); it is never synced and never in an outbox event.
3. LocalDocFolders (id, homeId, name, sortOrder, isDefault) with the eight default folders from the frame (IDs, Insurance, Education, Medical, Work, Home, Vehicle, Warranties), created once and idempotently per home. LocalPapers (id, homeId, folderId, name, ownerMemberId, visibility: both | justOwner, endsOn (nullable date), kind: ends | renews, remindDaysJson, detailsJson (insurer, policy number last four, what it covers, anything the person adds), createdAt, updatedAt, deletedAt). LocalPaperVersions (id, paperId, isCurrent, addedAt, endsOn) and LocalPaperFiles (id, versionId, position, localPath, bytes, mime): paths of encrypted files in the app's private folder.
4. Sync rules, exactly as the Decisions say: mood entries with isShared true sync (level, fine, feelings, line, good things; never attachments); mood entries with isShared false never produce an outbox event, never a tombstone and never an applied event. Papers with visibility both sync details only (never LocalPaperFiles); papers with justOwner never sync. Switching a mood entry or a paper from shared to private writes a tombstone so the other phone drops it. To-do and list changes sync like today.
5. The backup snapshot includes every new table, and the encrypted paper and attachment files, in the same encrypted envelope. Restore recreates them. Measure and report the backup size growth with 50 papers of 3 MB each; if it will not fit the current envelope or upload limits, stop and say so in the report with the figures.
6. The Supabase migration file for the new event kinds (supabase/migrations/20261205000000_v3_more_events.sql). Write it; do not apply it. Update the unapplied-migrations list: budget-month, income, reports, commitments, accounts, savings, time and this one.
7. The drift schema snapshot drift_schemas/drift_schema_v21.json and a migration test from every earlier snapshot (v12 onward) up to v21 that keeps every existing row, runs the backfills and the default folders, and is idempotent when run twice.
8. A fixture for the rest of the phase, lib/v3/more/more_fixtures.dart: lists with items (some estimated, some assigned, some done), a week of mood entries for two people (some shared, some not), eight folders with papers of each visibility and kind, expired and soon-expiring papers. Built from the frames' shapes with the placeholder figures labelled as placeholders.
9. Do not build UI or maths here.
Tests: migration from each snapshot, the backfills, the default folders twice, outbox and applied-event round trips for each syncing kind, proof that a private mood entry and a private paper produce no outbox row and no log line, backup and restore of the new tables and files, a v20 database with real v2 lists and items upgrading without losing a row.
tool/check.sh exit 0. Commit: feat(v3): schema v21, mood, papers, to-do estimates.
````

## V3.8b — The More front page and wiring

````
Do prompt V3.8b from product/PROMPTS-V3-PHASE8.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): frame 486:32987 (docs/figma-v3/486-32987-more.png). Read: lib/v3/shell/v3_shell.dart, lib/v3/accounts/v3_statement_check_sheet.dart, lib/v3/accounts/account_providers.dart.

Build the More page and put it in the shell in place of the v2 ProfileScreen:
1. The page: title "More" and the photo in the corner (opens Profile and settings); the Statement check card at the top (only when a statement is waiting; "Check it" opens the Phase 5 sheet, "Later" hides it for that statement); a 2 by 2 grid of cards: To-do lists ("2 open"), Mood ("How was today?", or "Checked in" once today's entry exists), Documents ("19 papers · 3 due", or "Locked" copy as the Decisions say), Accounts and cards ("6 cards · 2 accounts"); and the "Profile and settings" row ("Home, privacy, reminders"). All counts are real, from the records, never the frame's.
2. Each card opens its page (the pages arrive in V3.8c to V3.8j; until then a card opens a plain placeholder that says it is coming, only in debug builds, and the card is hidden in release builds until its prompt ships it). Accounts and cards opens the Phase 5 page now.
3. Deep links and the Android widget links that open Lists, Habits, Calendar or Commitments through v2OverrideChild keep working; Lists is moved to the new page in V3.8c.
4. Back from any More page returns to More; from More, back returns to Home (V3.1 behaviour).
5. Five states (rule 5): the cards with nothing yet, with data, with a statement waiting, with the phone offline, and loading.
Do not touch the Profile screen's content here (V3.8i does).
Tests: card counts from fixtures, the statement nudge appearing and hiding, navigation and back behaviour, golden at 393 and 320 wide, text at 200 percent.
tool/check.sh exit 0. Commit: feat(v3): More front page.
````

## V3.8c — To-do lists

````
Do prompt V3.8c from product/PROMPTS-V3-PHASE8.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): frames 486:33064 (General), 486:33108 (Goa packing), 486:36075 (day one). Read: lib/features/lists/ (all four files), lib/v3/home/widgets (the To-do widget), the V3.7 sheet pattern (V3.2c).

Build the To-do lists page and retire the v2 Lists screen behind the v3 flag:
1. The page: "To-do", the count line ("2 open · added by both of you", real), the round + in the corner that adds a to-do to the selected list, list chips with their open counts and a dashed "+ New list" chip, the list's heading, its rows, an inline "Add to <list>" row (type and press enter, then it adds and stays ready for the next one), and the Done fold with its count. A to-do has a round-cornered tick box, its title, an optional estimate line ("5 min") and the owner's avatar.
2. Ticking moves it to Done with a soft slide and records who and when; unticking moves it back. Both with Undo. Done items fold under "Done" and keep their strikethrough.
3. A list with a done item shows the progress bar of segments and "N of M done" (flag the wording against the frame's "2 of 4 packed").
4. New list: a name sheet (V3.2c pattern). Rename, archive and delete a list live in a list menu; delete follows rule 6 and tells what happens to its items.
5. The item detail sheet (restyled from lib/features/lists/list_item_detail_sheet.dart): title, notes, due date, who (You, Ancy, nobody), "Takes" chips 5, 15, 30, 45, 60 and Other, move to another list, delete (rule 6). Flag every part the frame does not show.
6. Order: lists and items keep sortOrder; long-press and drag to reorder lists and items. Reduce motion is respected.
7. Day one (frame 486:36075): "Nothing to do. Nice." with the two start rows, using a line icon where the frame has the illustration (list the place for Phase 9).
8. Deep links and widgets that open a list keep working.
9. Five states, text at 200 percent, 320 wide, screen reader order (tick box, title, estimate, owner), 44 by 44 targets, and 300 items scroll smoothly.
Tests: add, tick and untick with Undo, reorder, the per-list counts, estimates saved and shown, owner shown only when set, the progress line, a v2 database with real lists and items shown unchanged, a golden for each frame at 393 and 320 wide.
tool/check.sh exit 0. Commit: feat(v3): to-do lists.
````

## V3.8d — Add a to-do, the Add picker and the three switches

````
Do prompt V3.8d from product/PROMPTS-V3-PHASE8.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): frames 486:33171 and 486:33197 (docs/figma-v3/). Read: lib/v3/add/v3_add_picker_sheet.dart, lib/v3/add/v3_add_sheet_frame.dart, lib/v3/time/fill_the_gaps.dart, the Time page's hidden "End of day" row, the Home To-do widget.

1. The Add a to-do sheet: a tick box and the field with the caret, list chips (General, the lists, and a dashed "+ New list" that asks for a name in place), and the "Add" button. It opens from the Add picker's To-do tile, from the + on the To-do page (with that list selected) and from the Home To-do widget. The list chosen last is remembered per phone. "Add" adds and closes; the field never loses what was typed if the sheet is dismissed by mistake (rule 6).
2. Replace the legacy v2 add flow behind the To-do tile with this sheet.
3. Switch on "Fill the gaps" to-dos: an open to-do with an estimate is offered in the free time that fits it, and the + makes it a plan for the person who tapped, with Undo. Ticking the to-do later marks it done; the plan stays. Update the V3.7 tests that said this source is empty.
4. The Home To-do widget reads the same lists and shows the real open count and first items; check it still matches its frame and fix drift.
5. Do not switch on "End of day" yet (V3.8e).
Tests: the three entry points, the remembered list, a dismissed sheet keeping its text, the new list made in place, Fill the gaps offering and not offering (no estimate, done, too long), goldens for both frames.
tool/check.sh exit 0. Commit: feat(v3): add a to-do, to-do in fill the gaps.
````

## V3.8e — Mood: the check-in

````
Do prompt V3.8e from product/PROMPTS-V3-PHASE8.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): frame 486:33228 (docs/figma-v3/486-33228-more-mood.png), and 486:36124 (day one). Read: the "Mood" decisions above, lib/features/reminders/, lib/v3/time/ (the hidden "End of day" row), V3.2c sheet pattern.

Build the Mood page (the check-in) exactly as the frame, with data from V3.8a:
1. Header: back, "Mood", today's date, the two photos. "HOW WAS TODAY?" with the five faces (Low, Meh, Okay, Good, Great), the chosen one filled green; under them the slider ruler: dragging it sets `fine` and the face follows; tapping a face sets the level. The ruler and the faces are one control with one screen-reader value ("Good, 70 out of 100").
2. Feelings chips (Calm, Grateful, Motivated, Tired and the rest that scroll; a person can pick several). Use the handoff's list (docs/cove-v2-handoff/01-spec/) and flag any the frame does not show.
3. "Ancy felt calm and grateful today." only when she shared today's entry; otherwise nothing.
4. "TODAY IN A LINE" field with the photo and voice-note icons. Photo: image_picker, shrunk, kept in the app's private folder. Voice note: record, play, delete; up to 60 seconds. Both stay on this phone. Microphone and camera permissions are asked only when the icon is tapped, with the plain reason.
5. "THREE GOOD THINGS": three numbered lines, each optional.
6. "Saved" with the tick: every change saves at once. The line next to it reads "only you" or "shared with Ancy" and toggles as the Decisions say, with Undo. A new entry starts private.
7. "This week": You and Ancy rows of seven dots (the day letters, today in orange), "Mostly good" (derived, real), her dots empty with "Not shared" where she did not share. "Mood insights →" opens V3.8f's page (placeholder until then). "Only you two see this." stays at the foot: change it to "Only you see this." while today's entry is private, and flag both lines.
8. The check-in reminder: the day-one row "Set a reminder, 9:30 PM works for most" sets a daily local reminder (use the existing reminder pipeline), text "How was today?". Reminders never carry mood content.
9. Switch on the Time page's "End of day" row: it opens this page. Update the V3.7 tests that hid it.
10. Privacy checks: a test that no mood text, level, feeling or good thing reaches a log, an analytics event, a crash report or a notification; a test that a private entry is in no outbox row.
11. Five states (nothing yet, today saved, shared, Ancy shared, offline); a past day opens read-only; 200 percent text; 320 wide; reduce motion; every face has a name (no colour-only meaning: the dots carry the level word for screen readers).
Tests: save as you go, face and slider agree, toggling sharing and Undo, week dots from fixtures, the empty week, goldens at 393 and 320 wide.
tool/check.sh exit 0. Commit: feat(v3): mood check-in, end of day on.
````

## V3.8f — Mood insights

````
Do prompt V3.8f from product/PROMPTS-V3-PHASE8.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): frame 486:33348 (docs/figma-v3/486-33348-more-mood-insights.png). Read: V3.8e's report and the Mood decisions above.

Build Mood insights, last 7 days with Ancy:
1. "MOSTLY Good" with the face, "14 CHECK-INS" (real), "Good or Great on 10 of them" (real). "Mostly" is the level that occurs most; on a tie, the better one is not chosen silently: show the two with "and". Say "Not enough yet" under 3 check-ins.
2. "Day by day": two rows of seven coloured dots with the legend (Low, Meh, Okay, Good, Great). The legend names the colours, so meaning is never colour-only. Her row shows only what she shared.
3. "Felt most": the four most picked feelings with the tick bars and "N times".
4. "STANDS OUT": the derived card from the Decisions. Never invent; show nothing when there is nothing true to say.
5. "Three good things, From your week": the latest of each person's shared (and your own) good things with name and day.
6. A range choice is not in the frame; keep it to the last 7 days. Flag that.
7. Mood day one is part of V3.8e; check it here with real data on the next day.
Tests: each rule from fixtures including a tie, fewer than 3 check-ins, nothing shared by Ancy, and a week with no good things; goldens at 393 and 320 wide.
tool/check.sh exit 0. Commit: feat(v3): mood insights.
````

## V3.8g — Documents: the safe, files and reminders

````
Do prompt V3.8g from product/PROMPTS-V3-PHASE8.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

No Figma for this prompt. Read first: the Documents decisions above, lib/features/backup/backup_crypto.dart, the home key store, lib/features/notifications/ (how a reminder type is added), V3.8a's report.

Build the data and security layer for papers, with no screens:
1. A paper file store: add a photo or file (size and type checked as the Decisions say), encrypt with AES-GCM using a key from the home key store, write to the app's private folder, read back decrypted into memory only (never a temp file in a shared folder), delete the bytes when a paper or version is deleted, and wipe on "Delete everything".
2. The phone's lock gate through local_auth: a provider that says locked or unlocked, unlocks with the biometric or PIN, relocks 2 minutes after the app leaves the foreground, and reports "no screen lock on this phone". The gate is not offered on the web build.
3. Repositories: folders (rename, reorder), papers (add, edit, move, delete, change who sees it), versions ("Add the new policy" makes the new version current), "Coming up" (papers whose date is within 90 days or past, soonest first), counts per folder ("4 papers · 1 private" counts private papers for their owner only; Ancy's phone never counts yours).
4. Sync of details for shared papers, tombstone on switching to private, nothing for private papers, nothing for files (V3.8a).
5. Reminders: 30 and 7 days before a paper's date, rescheduled when a date changes or a paper is deleted, to the right people, with the wording from the Decisions. List the new notification types for the notify-partner redeploy; do not deploy.
6. Backup and restore round trip with files, including a restore onto a phone that has no key yet (follow what the existing backup does for keys, and report any gap plainly).
   DECIDED BY SABA ON 4 DEC 2026 (V3.8a measured that 50 papers of 3 MB make a 201 MB envelope, about 1.2 GB of memory and a single upload Drive cannot take): each encrypted paper file is backed up as its own Drive file next to the envelope, and the envelope only lists them. Build it like this. (a) Take the paper and mood-attachment files out of the envelope payload (V3.8a put them in `files`); the envelope keeps a list: relative path, size, SHA-256 of the ciphertext, and the name of its Drive file. Keep reading old v21 envelopes that carry `files` inline, so the V3.8a tests and any backup made in between still restore. (b) Upload each file once, with a Drive resumable upload, only when it is new or changed; never re-upload an unchanged file; delete its Drive copy when the paper or version is deleted and the next backup runs. The files are already encrypted with the home key, which the envelope holds, so nothing is stored in clear. (c) The nightly WorkManager run uploads files in small batches and stops cleanly before Android's time limit, finishing on the next run; Back up now shows a plain progress line ("Backing up papers, 12 of 40") and can be left. (d) Drive keeps the last 10 envelopes but the files are kept once, so storage grows with the papers, not with the number of backups; say that in the report with the figures. (e) Restore downloads the files after the envelope, shows progress, can be resumed, and checks each SHA-256; a missing or damaged file is listed on the paper ("The file did not come back") instead of failing the restore. (f) Measure again with 50 papers of 3 MB and report the envelope size, peak memory and upload count; the envelope must stay under 1 MB and peak memory must not grow with the papers. Add the tests: first backup, a second backup that uploads nothing, one paper deleted, a restore with one damaged file, and a restore of an old inline v21 envelope.
7. Privacy: no paper name, number or file content in a log, an analytics event or a crash report; the policy number is stored as the last four only (the frame shows "Ends in 4417") and the field refuses more.
Tests: encrypt and decrypt round trip, a tampered file refused, size and type limits, the gate's states, coming-up ordering, counts per person, reminders scheduled and cancelled, restore with files, and a grep test that no paper field reaches a logger.
tool/check.sh exit 0. Commit: feat(v3): documents store, lock, reminders.
````

## V3.8h — Documents: the pages

````
Do prompt V3.8h from product/PROMPTS-V3-PHASE8.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): frames 486:33563 (Documents), 486:33676 (Insurance folder), 486:33719 (Car insurance paper), 486:33795 (Add a paper), 486:36175 (day one). Read: V3.8g's report, V3.2c sheet pattern.

Build the Documents pages on the V3.8g layer:
1. Documents: "Documents", "19 papers · locked" (real), the + in the corner opens Add a paper, "Coming up" with the count and rows (date in mono, name, one plain line such as "Renews in 32 days. Cove reminds you both."), "Folders" with "Edit" (rename and reorder, the eight defaults plus a way to add one; flag what the frame does not show) and the folder rows, and the foot line "Locked with your phone's lock. You pick who sees each paper." The lock gate runs first and the page shows nothing until it opens; the no-lock and web lines are in the Decisions (flag them).
2. A folder: its name, count, "Rename", the paper rows (title, "Renews 22 Nov 2026 · Both of you", a lock icon for Only you), and the "Add to <folder>" button.
3. A paper: the file card ("Policy PDF · 3 pages", "Tap to open": opens a viewer for pages and PDFs; for a PDF use a renderer you add and list), the date block ("RENEWS 22 Nov", "IN 32 DAYS" in orange when 30 days or fewer), the Details rows (insurer, policy number last four, covers, renews on, remind me, who sees it, folder), each editable in place with the V3.2c pickers, "Add the new policy", and "Delete this paper" (rule 6, says what goes). On Ancy's phone a shared paper shows its details and "The file is on Saba's phone." and no file card.
4. Add a paper sheet: "Take a photo" or "Pick a file", the name (suggested from what was picked and editable), the folder chips, "Runs out on" (a date picker; empty is allowed), "Who sees it" (Both of you or Just you; Just you is the default, as decision 5 says nothing leaves your phone unless you choose), the lock line, and "Save paper". The sheet keeps its entries if dismissed by mistake (rule 6). Several pages can be added to one paper.
5. History: a plain list of earlier versions on the paper page (no frame; flag it).
6. Day one (frame 486:36175) with line icons.
7. Five states, text at 200 percent, 320 wide, screen reader order and names (the date states how many days, not just the colour), 44 by 44 targets, a folder of 100 papers scrolling smoothly.
Tests: the lock gate in front of every page, counts, coming up, add a paper end to end (photo and file), renewing and History, delete removes the bytes, who sees it changes what Ancy's phone lists, goldens for each frame at 393 and 320 wide.
tool/check.sh exit 0. Commit: feat(v3): documents pages.
````

## V3.8i — Profile and settings

````
Do prompt V3.8i from product/PROMPTS-V3-PHASE8.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): frame 486:11950 (docs/figma-v3/486-11950-more-profile-and-settings.png). Read: lib/features/profile/ (all of it), lib/features/backup/drive_backup_section.dart, lib/features/notifications/, the Profile decisions above, product/V3_DECISIONS.md.

Build Profile and settings from the frame, keeping every v2 setting reachable:
1. The head: your photo, your name, "At home with Ancy since Jun 2026" (real date; flag the wording). Sections and rows exactly as the frame: You (Your profile: name, photo, phone; Reminders: quiet hours, "Quiet from 10 PM to 7 AM"), Home (Home: you and Ancy, invite by link or QR; Privacy: what Ancy sees, paper by paper), Money and time (Categories: for spends and bills; Month: starts on the 1st), Your data (Export, Delete everything), and the foot line "You add everything yourself. Cove never reads your bank, SMS or email."
2. "The Nest" becomes "Home" in every label, title and subtitle, here and anywhere left in lib/v3 (grep and fix; list them). Sections stay as the frame names them with that one word changed.
3. Rows the frame does not have, built from the same row pattern and flagged: Backup and restore (the existing Drive backup, passphrase and restore, restyled), Notifications (the per-area toggles), Currency, Switch home, Pair a new phone, About Cove (version, What's fresh, the changelog), Roadmap and wishlist, How Cove keeps this private, Sign out, Leave home. Put them under "Home", "Your data" and a new "More settings" section as fits; keep v2's order of importance. Remove Light, Dark and System (v3 is light only) and the "Try the new Cove" row.
4. Privacy page: what Ancy sees. It lists, in plain words, what is shared (money, plans, routines, habits' streaks, to-dos), what is private by default (mood, and papers marked Just you) and what is never uploaded (paper files, mood photos and voice notes). Each line comes from the Decisions. Flag it, it has no frame.
5. Categories and Month open the existing pages, restyled in V3.2 and V3.3; check they are reachable from here.
6. Pets, Our home and Activity (restyled in V3.0, no frame) stay reachable: find where they open today and keep them; list how.
7. Edit profile, Pairing and Delete data dialogs follow rule 6 and the V3.2c pattern, plainly; list each.
8. Five states, 200 percent text, 320 wide, screen reader order, 44 by 44 targets.
Tests: every v2 setting still reachable (a test that walks the list), "The Nest" nowhere in lib/v3 (grep test), the privacy page from the Decisions, light-only, goldens for the frame at 393 and 320 wide.
tool/check.sh exit 0. Commit: feat(v3): profile and settings.
````

## V3.8j — Export and Delete everything

````
Do prompt V3.8j from product/PROMPTS-V3-PHASE8.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): frame 486:11950 (Export row, Delete everything), then lib/features/profile/delete_data_dialog.dart. There is no frame for the Export page or its confirmation: build them from the V3.2c pattern and flag them.

1. Export: one sheet that says what goes in (spends, bills and EMIs, income, savings, to-dos, plans, and a list of papers), what never does (mood), and a switch "Include the paper files" with its warning and the phone's lock (V3.8g). A date range (this month, this year, everything). "Make the file" builds a .zip of plain CSV files with a README line, in the background with a progress line, and hands it to the system share or save sheet (add the package as the Decisions allow). Amounts are in rupees with no symbol in the CSV; dates are yyyy-mm-dd; every file has a header row. Nothing is written to a shared folder without the person choosing where.
2. Nothing in an export is sent anywhere by Cove. No analytics event carries what was exported.
3. Delete everything: keep the existing delete-data behaviour and its checks (what is deleted on this phone, what is deleted from the home, the partner's phone), restyled, with rule 6 (a plain description of what goes, a typed word or a long press to confirm, no Undo possible so say so). It also wipes paper files and mood attachments (V3.8g).
4. Five states for Export (nothing to export, working, ready, failed, cancelled).
Tests: the CSV for each table from fixtures (headers, rupee values, dates, quoting of commas and quotes), mood never present, paper files present only when the switch is on and unlocked, the zip opens, delete everything leaves no paper file or mood attachment on disk, goldens for the sheet at 393 and 320 wide.
tool/check.sh exit 0. Commit: feat(v3): export, delete everything.
````

## V3.8k — Day one for the tabs that missed it, and Joining

````
Do prompt V3.8k from product/PROMPTS-V3-PHASE8.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): the Day one frames for Bills 486:35777, Loans 486:35826, Time 486:35924, Routines 486:35973 and Habits 486:36024, and the four Joining frames 486:35319 (Open Cove for the first time), 486:35379 (Invite Ancy), 486:35448 (On Ancy's phone), 486:35512 (Ancy is in), all in docs/figma-v3/. Read: lib/v3/home/widgets/home_day_one_body.dart and the Day one pages built in Phases 3 to 6 (the pattern), the existing onboarding, pairing and invite code (lib/features/auth/, lib/features/profile/, search for "invite" and "pair").

1. Day one pages for Bills, Loans, Time, Routines and Habits from their frames, on the same pattern as the ones already built: title, the picture place, a headline, one line, "START HERE" and two numbered rows that open the real add flows. The picture place uses a v3 line icon (V3Illustration throws in release builds when artwork is missing); list each place for Phase 9. Day one shows only while the tab has no records of its own; it never reappears over data.
2. Joining: restyle the first-open screen (frame 486:35319: "Welcome to Cove", "Start our home", "I have an invite"), the invite screen (486:35379), the screen on Ancy's phone (486:35448: "Join Home" where the frame says "Join The Nest"; flag the wording) and "Ancy is in" (486:35512), keeping the existing sign-in, home creation, invite-by-link-or-QR and join behaviour exactly, with every error and expiry state restyled (flag the ones without a frame).
3. The Mood, Documents, To-do and Accounts Day one pages are built in their own prompts; check all thirteen Day one frames are covered and say so in the report.
4. Five states for Joining (waiting for the invite, bad or expired invite, no connection, joined, declined), 200 percent text, 320 wide, screen reader order.
Tests: each Day one appears only on an empty tab and never over data, the add rows open the right flows, the Joining flow end to end on fixtures including an expired invite, "The Nest" nowhere (grep), goldens for the nine frames at 393 and 320 wide.
tool/check.sh exit 0. Commit: feat(v3): day one pages, joining.
````

## V3.8l — Phase 8 hardening: accessibility, responsive, performance, privacy

````
Do prompt V3.8l from product/PROMPTS-V3-PHASE8.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): every Phase 8 frame in docs/figma-v3/ (the list at the bottom of this file) next to your screenshots.

1. Compare every Phase 8 screen with its frame (rule 10): the More page, To-do (both frames), Add a to-do (both), Mood, Mood insights, Documents, Insurance, Car insurance, Add a paper, Profile and settings, and the Day one and Joining frames. Fix every difference that is not a decision; list the rest in build/reports/V3.8l_compare.md.
2. Accessibility like V3.5g: screen reader names and order on every new screen and sheet (the face scale and slider as one control, the week dots read as a sentence, the date states), text at 200 percent, tap targets 44 by 44, reduce motion, no colour-only meaning (mood levels carry their word, expiry carries the days). Add the new screens to the contrast and text-scale tests.
3. Responsive at 320, 411 and 840: no overflow; long names wrap; 300 to-dos, 100 papers and a year of mood entries scroll smoothly.
4. Performance on the profile-mode benchmark from V3.1g-fix: the To-do page with 300 items, the Mood page, Mood insights with a year of data, Documents with 100 papers, the export of a year; report the frame times. If no device is safely available, say so plainly (as in V3.5g), run the desktop figure labelled as such, and never run flutter drive against Saba's phone without --keep-app-running (an uninstall would wipe his data). Fix jank before reporting.
5. Privacy and tone: a grep test that no mood, paper or export content reaches a log, analytics event or crash report; the notification list for the notify-partner redeploy (paper runs out 30 and 7 days, shared and private wording; the mood reminder; any to-do notification that exists) with each wording flagged "Ancy confirms wording"; a grep test that no new user-facing string contains "overdue", "kept", "fixed costs", "went out", "came in" or "The Nest". List every string flagged "Ancy confirms wording" in one place in the report.
6. Check the lock gate cannot be skipped by a deep link, a notification tap, a widget or the share sheet.
7. Two decisions from Saba (4 Dec 2026) on V3.8b: the Mood card on More says "Checked in" once today's check-in is saved (check what V3.8b built and make it so), and tapping "Later" on the Statement check card shows a small Undo toast (rule 6; the card hides for that statement and Undo brings it back). Make both so if V3.8b did not, with a test each, and list the toast wording as flagged.
tool/check.sh exit 0. Commit: test(v3): phase 8 hardening.
````

## V3.8m — Phase 8 release: alpha 8

````
Do prompt V3.8m from product/PROMPTS-V3-PHASE8.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

No Figma for this prompt.

1. Run the whole test suite and tool/check.sh. Fix what is red.
2. A real-data check: open a copy of a v20 database with real v2 lists, items, habits and plans, upgrade it to v21 and confirm nothing is lost.
3. Release: version 3.0.0-alpha.8+10 in pubspec, kCoveCurrentAppVersion and the About display together (tool/check_version.dart must pass). Changelog entry (Outcome and Under the Hood): schema v21, More, To-do lists, Add a to-do, Mood and insights, Documents, Profile and settings, Export, Day one pages, Joining, everything switched on (End of day, to-dos in Fill the gaps, the Add picker's To-do); what waits on later phases (illustrations and the carry-overs: Phase 9).
4. A new product/ROLLOUT_V3_ALPHA8.md for Saba: Back up now on both phones, adb install -r, never uninstall, what to try (open More, add a to-do with an estimate and see it in Fill the gaps, tick and undo, check in on Mood, share one entry and not another, open Mood insights, add a paper with a photo and with a PDF, mark one Just you and one Both, see it on Ancy's phone, set an expiry, renew a paper, export, open Profile and find Backup and restore, see a Day one page), what still looks v2, the eight migrations that are still unapplied (budget-month, income, reports, commitments, accounts, savings, time, more), the notify-partner redeploy with the new types, the file build/reports/V3.8_unframed.md, and the list of frames that did not exist.
5. Collect every "Built without a design" section from the Phase 8 reports and every NO-FRAME comment in lib/ into build/reports/V3.8_unframed.md (one row per screen: name, where it opens, built from, screenshot at 393 wide, what to check). A NO-FRAME screen missing from a report is a bug: add it.
6. Build the release APK and print the install commands; do not install.
7. Report the numbers: files added, tests added, goldens added, check.sh result, frame times, backup size growth.
tool/check.sh exit 0. Commit: release: v3-alpha.8.
````

## What comes next
Phase 9: carry-overs and hardening (about 10 prompts). It exports the illustration artwork from the Figma sheet (home, money, income, spends, bills, loans, savings, time, routines, habits, to-do, mood, documents, accounts, welcome, join, joined and the five celebrations) and replaces every line-icon stand-in, finishes whatever earlier reviews send back, and ends as `3.0.0-beta.1`. It starts after alpha.8 has been lived with.

## Phase 8 frame list (Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove")
Exports are in `docs/figma-v3/` (1x, 393 wide). Link: `https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=` plus the node id with a dash.
| Frame | Node | PNG | What it is |
|---|---|---|---|
| More | 486:32987 | `486-32987-more.png` | Statement check, four cards, Profile row |
| To-do, General | 486:33064 | `486-33064-more-todo-general.png` | List chips, rows, Done |
| To-do, Goa packing | 486:33108 | `486-33108-more-todo-goa-packing.png` | Progress bar, avatars |
| Add to-do, General | 486:33171 | `486-33171-list-add-todo-general.png` | The add sheet |
| Add to-do, A list | 486:33197 | `486-33197-list-add-todo-a-list.png` | The add sheet with Groceries |
| Mood | 486:33228 | `486-33228-more-mood.png` | Faces, feelings, line, three good things, this week |
| Mood insights | 486:33348 | `486-33348-more-mood-insights.png` | Mostly, day by day, felt most, stands out |
| Documents | 486:33563 | `486-33563-more-documents.png` | Coming up, folders |
| Documents, Insurance | 486:33676 | `486-33676-more-documents-insurance.png` | A folder |
| Documents, Car insurance | 486:33719 | `486-33719-more-documents-car-insurance.png` | A paper |
| Documents, Add a paper | 486:33795 | `486-33795-more-documents-add-a-paper.png` | The add sheet |
| Profile and settings | 486:11950 | `486-11950-more-profile-and-settings.png` | Rows, Export, Delete everything |
| Accounts and cards (4 frames) | 486:33983, 486:34073, 486:34128, 486:34200 | `486-33983-more-accounts-and-cards.png` and three more | Built in Phase 5; wired in V3.8b |
| To-do lists, day one | 486:36075 | `486-36075-todo-lists-day-one.png` | Empty page |
| Mood, day one | 486:36124 | `486-36124-mood-day-one.png` | Empty page |
| Documents, day one | 486:36175 | `486-36175-documents-day-one.png` | Empty page |
| Bills, day one | 486:35777 | `486-35777-bills-day-one.png` | Built in V3.8k |
| Loans, day one | 486:35826 | `486-35826-loans-day-one.png` | Built in V3.8k |
| Time, day one | 486:35924 | `486-35924-time-day-one.png` | Built in V3.8k |
| Routines, day one | 486:35973 | `486-35973-routines-day-one.png` | Built in V3.8k |
| Habits, day one | 486:36024 | `486-36024-habits-day-one.png` | Built in V3.8k |
| Join, Open Cove for the first time | 486:35319 | `486-35319-join-open-cove-first-time.png` | Welcome |
| Join, Invite Ancy | 486:35379 | `486-35379-join-invite-ancy.png` | Invite |
| Join, On Ancy's phone | 486:35448 | `486-35448-join-on-ancys-phone.png` | Accept |
| Join, Ancy is in | 486:35512 | `486-35512-join-ancy-is-in.png` | Joined |
| Illustration slots | 486:36277 | `486-36277-illustration-slots.png` | Artwork sheet, for Phase 9 |
