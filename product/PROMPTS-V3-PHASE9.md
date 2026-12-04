# Cove v3 — Phase 9 (Carry-overs and hardening): prompts for Antigravity

*4 Dec 2026.* Design source: Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove" (`437:33077`), final. Plan: `claude/cove-v3-poa.md` (in the Cove project). Phases 0 to 8 are done; Phase 8 is `3.0.0-alpha.8+10`, schema v21.

**Read first, every prompt.** Rules 1 to 11, "Reference values read from Figma", the decisions list and the "Version" section at the top of `product/PROMPTS-V3-PHASE0-1.md` apply to every prompt here, unchanged. That includes LOOK FIRST (rule 9), COMPARE AFTER (rule 10) and the report file with its four header lines (rule 11). The Phase 2 to 8 decisions still stand (light only, "home" never "The Nest", the banned words, hidden-until-its-phase, never apply anything to live Supabase).

**Screens with no design (Saba's standing request, 3 Dec 2026).** Any screen, sheet, state, confirmation, empty state or wording that you build without a Figma frame must be flagged for his review, every time. Put a `// NO-FRAME: <what it is>` comment on the entry widget, end that prompt's report with a section "Built without a design" (name, where it opens, built from, what to check, wording Ancy confirms), and the release prompt collects them into `build/reports/V3.9_unframed.md`.

**This phase has no design of its own.** It finishes what Phases 2 to 8 left behind: the artwork, the privacy gaps and the decisions Saba has not yet made. Where a prompt builds something Saba has not confirmed, it says **PROPOSED**: build it as written, flag it, and make it easy to remove.

## What Phase 9 builds
1. **The illustrations.** Phases 2 to 8 used v3 line icons wherever a frame has an illustration, because `V3Illustration` throws in release builds when its artwork is missing. The artwork is now in `assets/v3/illustrations/` (23 SVGs, exported from the Figma sheet `486:36277`, committed with this file). Every stand-in is replaced.
2. **Two privacy gaps** found in Phase 8 (Mood photos and voice notes unencrypted on the phone; Delete everything not wiping goal and Home photos).
3. **Carry-overs:** a way back to v2, archived to-do lists, two frame mismatches, and the category list as one source.
4. **Hardening** of everything this phase touched, and the release `3.0.0-beta.1`.

## What exists today (read before you plan)
- `assets/v3/illustrations/` holds `home, money, income, spends, bills, loans, savings, time, routines, habits, todo, mood, documents, accounts` (140 by 140 viewBox) and `welcome, join, joined, loan-free, loan-closed, fund-full, budget-held, bills-paid, habit-sticks` (200 by 200). They are clean vector groups (no page background), fixed colours: cream and grey fills, black outlines, burnt orange accents. Light only, so they are not themed.
- `pubspec.yaml` lists `assets/v3/icons/` and `assets/v3/icons_primary/` but not `assets/v3/illustrations/`. Until it does, `V3Illustration` finds nothing.
- `lib/v3/widgets/v3_illustration.dart`: `V3Illustration(name, size:, width:, height:)`, looks up `assets/v3/illustrations/<name>.{svg,webp,png}`, dashed placeholder in debug and profile when missing, **throws in release**. The gallery (`lib/v3/gallery/v3_gallery_screen.dart` around line 1068) uses the name `day-one-money`, which does not exist: change it to a real name.
- Every stand-in is marked `PHASE 9` or `Phase 9` in code. Find them all with `grep -rn -i "phase 9" lib`: `lib/v3/widgets/v3_day_one.dart` (35, 115, 130), `home/widgets/home_day_one_body.dart` (25), `loans/v3_loans_page.dart` (1943, 1956), `loans/v3_loan_celebrations.dart`, `savings/v3_saving_celebration_page.dart` (243), `savings/v3_saving_pickers.dart` (90), `income/v3_income_page.dart` (1122), `more/v3_todo_page.dart` (1098, 1111), `more/mood/v3_mood_page.dart` (1128, 1178), `documents/v3_documents_page.dart` (330, 360), `documents/v3_add_paper_sheet.dart` (236), `time/habits/v3_habit_sticks_page.dart` (27, 179), `time/habits/v3_habits_page.dart` (1044), `time/routines/v3_routines_page.dart` (491), `time/v3_time_page.dart` (916), `bills/v3_bills_page.dart` (496), `joining/*` (v3_join_layout 20, v3_join_screen 352, v3_joined_screen 32, v3_welcome_screen 39), `accounts/v3_account_pickers.dart` (50). The earlier reports (V3.6c, V3.6d, V3.6h, V3.6j, V3.7i, V3.7l, V3.8c, V3.8e, V3.8k) list the places too.
- Schema is v21. Unapplied Supabase migrations: budget-month, income, reports, commitments, accounts, savings, time, more. Phase 9 adds no migration unless a prompt says so.
- The v3 flag gates everything; with it off, v2 is untouched. `Try the new Cove` was removed from Profile in V3.8i.

## Art notes (read, then flag in the V3.9j report; do not redraw anything)
The Figma sheet reuses one drawing for several names, so some screens will show the same picture as another: `welcome` and `fund-full` are the same piggy bank; `loan-free` and `loan-closed` are the same bank; `join` is the same calendar as `time`; `joined` is the same target as `home`; `budget-held` repeats `money`; `bills-paid` repeats `bills`; `habit-sticks` repeats `habits`; `mood` is a document with bars, not a face. Use the files as they are. List these in the report as "Artwork Saba may want redrawn". There is no artwork for "Runs out soon" (Spends); leave that slot out as in Phase 2.

## Decisions for this phase (proposed by Claude, 4 Dec 2026; Saba confirms or changes any of them)
- **Which picture goes where** is the table in V3.9b to V3.9d. Where a frame shows a small isometric icon that is not on the sheet (the step-row icons), keep the existing line icon on its mist plate and list it.
- **Privacy gaps (d30): both are fixed.** Mood photos and voice notes are encrypted on the phone like paper files; Delete everything wipes every file the app has written, including goal photos and Home photos.
- **Way back to v2 (d25), PROPOSED:** a hidden switch (tap the version row in About seven times) "Use the old Cove on this phone", with a plain confirm. v2 opens the same v21 database, because the schema is additive and the same code runs with the flag off. The v2 Profile already has "Try the new Cove" to go forward again.
- **Archived to-do lists (d26), PROPOSED:** an "Archived" row at the foot of the list menu opens a plain list with Restore.
- **Invite link (d27): not built.** Cove has no join link; codes last 10 minutes. Make sure no screen claims a link or a 7-day one-use rule. Nothing else.
- **"Every habit kept." (d28):** unchanged until Saba decides.
- **Category list (l01), PROPOSED:** one source for every place a category list appears; the eight v3 first, then the others by spend count; Saba can add a custom category, hide one he does not use, and reorder. Nothing is renamed, merged or deleted.
- **Version:** Phase 9 ends as `3.0.0-beta.1+11` (display `v3-beta.1`), schema v21. Never apply migrations to live Supabase; the v3 flag gates everything.

---

## V3.9a — The illustration bundle

````
Do prompt V3.9a from product/PROMPTS-V3-PHASE9.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): the illustration sheet, frame 486:36277 (docs/figma-v3/486-36277-illustration-slots.png), next to the 23 files in assets/v3/illustrations/. Read: lib/v3/widgets/v3_illustration.dart and its tests, lib/v3/gallery/v3_gallery_screen.dart, pubspec.yaml, tool/check.sh.

1. Add assets/v3/illustrations/ to pubspec.yaml. Confirm all 23 SVGs render with flutter_svg at 140 and 200 (no missing gradients, filters or clip paths; if one renders wrongly, fix the SVG file, not the widget, and say what you changed). Do not redraw anything.
2. V3Illustration: keep the release guard, but the guard now only fires for a name with no file. Check semantics (decorative by default), that size and width/height still work, and that the widget does not re-parse the SVG on every rebuild (cache the picture; report the time to first paint of the largest file, savings.svg at about 18 KB, in profile mode or on desktop labelled as such).
3. The gallery: replace `day-one-money` with real names and show all 23 on one page, labelled, at their native sizes.
4. Guard against the original problem forever: a test that finds every string literal passed to V3Illustration in lib/ (and every name in any const list or map that feeds it) and asserts a file exists for it; and a test that every file in assets/v3/illustrations/ is used somewhere or listed in an allow-list with a reason (so an unused file is a visible decision). Add both to tool/check.sh if it runs a test subset.
5. Add the illustration names as constants in one place (lib/v3/widgets/v3_illustration_names.dart) so later prompts use `V3Art.home` and not a string.
6. Report the APK size change from the artwork.
Tests: all 23 render, the two guard tests, a golden of the gallery page at 393 wide.
tool/check.sh exit 0. Commit: feat(v3): illustration bundle.
````

## V3.9b — Day one pages and Joining get their pictures

````
Do prompt V3.9b from product/PROMPTS-V3-PHASE9.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): all fourteen Day one frames and the four Joining frames in docs/figma-v3/: Home 486:35617, Money 486:35677, Income 486:35726, Bills 486:35777, Loans 486:35826, Savings 486:35875, Time 486:35924, Routines 486:35973, Habits 486:36024, To-do lists 486:36075, Mood 486:36124, Documents 486:36175, Accounts and cards 486:36226, Spends 486:15382; Joining 486:35319, 486:35379, 486:35448, 486:35512. Read: lib/v3/widgets/v3_day_one.dart (V3DayOneBody and its `picture` parameter), lib/v3/home/widgets/home_day_one_body.dart, lib/v3/joining/ (all), and every Day one body the grep for "phase 9" finds.

1. V3DayOneBody takes an illustration name in place of the line icon (`picture`), drawn at 140 in the picture place the frame shows. Replace every Day one's line icon: Home `home`, Money `money`, Income `income`, Spends `spends`, Bills `bills`, Loans `loans`, Savings `savings`, Time `time`, Routines `routines`, Habits `habits`, To-do `todo`, Mood `mood`, Documents `documents`, Accounts `accounts`. Compare each with its frame for position, size and the gap to the headline. Savings, Spends, Money, Income and Accounts left the picture out earlier: put it back, and remove the "left out" notes from the code.
2. Home day one: restore the line the frame has ("Welcome home, Saba." with the member's real first name; check the exact words and wording against the frame), which V3.3h omitted until the art shipped.
3. Joining: Welcome (486:35319) `welcome`, On Ancy's phone (486:35448) `join`, Ancy is in (486:35512) `joined`, each at 200 in the frame's place; the invite page (486:35379) has no picture.
4. The step rows: the frames show small isometric icons on the numbered rows. They are not on the artwork sheet. Keep the line icons on their mist plates and list every row for Saba in the report ("Artwork still missing").
5. Delete the now-unused stand-in parameters and every "PHASE 9" comment for these places; do not leave dead code.
6. Five states and text at 200 percent, 320 wide: the picture must not push the headline off a short screen (at 320 by 568 the picture scales down or the page scrolls; say which), and screen reader order is title, headline, line, START HERE, rows (the picture is decorative).
Tests: each Day one shows its named illustration and no line icon in the picture place, the Home line shows the real name, goldens for the fourteen Day one pages and four Joining frames at 393 and 320 wide, a grep test that none of these files still says "phase 9".
tool/check.sh exit 0. Commit: feat(v3): day one and joining illustrations.
````

## V3.9c — The celebrations and Habit sticks

````
Do prompt V3.9c from product/PROMPTS-V3-PHASE9.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): Budget held 486:15440, All bills paid 486:16830, Loan-free celebration 486:23646, Loan closed page 486:21137, Mark 3 closed sheet 486:19665, Goal reached 486:26221, Fund full 486:26244, Habit sticks 486:32958 (docs/figma-v3/), and the alarm clock at 486:32963. Read: lib/v3/loans/v3_loan_celebrations.dart, lib/v3/loans/v3_loans_page.dart (around 1943), lib/v3/savings/v3_saving_celebration_page.dart (around 243), the Bills all-paid celebration (lib/v3/bills/v3_all_bills_paid_celebration.dart), the Spends budget-held celebration, lib/v3/time/habits/v3_habit_sticks_page.dart (27, 179), lib/v3/home/widgets/loan_free_widget.dart.

1. Put the art in each celebration at 200 where the frame has it: Budget held `budget-held`, All bills paid `bills-paid`, Loan-free `loan-free`, Loan closed `loan-closed`, Fund full `fund-full`, Habit sticks `habit-sticks` (the alarm clock, replacing the clock line icon). Goal reached (486:26221): check the frame; if it shows art that is not on the sheet, keep the current picture and list it.
2. The Home Loan-free widget and any celebration card that shows a small bank or piggy keeps its line icon unless the frame shows the illustration; compare and say which.
3. Celebrations stay silent: no sound, no haptic beyond a normal tap (Phase 0 decision). Reduce motion is respected; if the artwork has an entrance, keep it to a fade.
4. Remove the stand-in code and the "Phase 9" comments for these places.
5. 200 percent text and 320 wide: the art scales so the heading and both buttons stay on screen without scrolling at 393 by 852, and scroll cleanly at 320 by 568.
Tests: each celebration shows its illustration, silent (no haptic call), goldens for the eight frames at 393 and 320 wide.
tool/check.sh exit 0. Commit: feat(v3): celebration illustrations.
````

## V3.9d — Every other picture place

````
Do prompt V3.9d from product/PROMPTS-V3-PHASE9.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): the frames for each place below, in docs/figma-v3/. Read: the output of `grep -rn -i "phase 9" lib` (it should now list only the places in this prompt), the V3.6c, V3.7i, V3.8c, V3.8e, V3.8g and V3.8h reports for what each stand-in was.

1. Work through every remaining "phase 9" place: the Add sheet headers (savings and SIP header plates in lib/v3/savings/v3_saving_pickers.dart, the New routine header, the income header in lib/v3/income/v3_income_page.dart, the account and card pickers in lib/v3/accounts/v3_account_pickers.dart), the Loans page (1943, 1956), the To-do page (1098, 1111), Mood (1128, 1178), Documents (330, 360) and the Add a paper sheet (236), Habits (1044), Routines (491), Time (916), Bills (496). For each: open its frame; if the frame shows an illustration that is on the sheet, use it at the size the frame shows; if the frame shows an illustration that is not on the sheet (the small isometric icons on Add sheets and step rows), keep the line icon and list the place in the report under "Artwork still missing" with the frame id.
2. When the frame's header on an Add sheet has the isometric icon plus a right-hand mono label and the build used the shared header (V3.7i), restore the frame's header only if the artwork exists; otherwise leave it and say so.
3. When this prompt is done, `grep -rn -i "phase 9" lib` must return nothing except the lines you deliberately keep for artwork that does not exist, and each of those says `ARTWORK MISSING:` with the frame id. Add that grep as a test.
4. Delete dead stand-in code. Do not change any behaviour, copy or layout the frames do not show.
Tests: the grep test, each place shows what the report says it shows, goldens for every frame whose picture changed at 393 and 320 wide.
tool/check.sh exit 0. Commit: feat(v3): remaining illustration places.
````

## V3.9e — Privacy: Mood files encrypted on the phone, Delete everything wipes everything

````
Do prompt V3.9e from product/PROMPTS-V3-PHASE9.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

No Figma for this prompt. Read: lib/v3/more/mood/ (the attachment code: photo capture, voice recorder, thumbnails, playback), LocalMoodAttachments in lib/sync/db/app_database.dart, the paper file store from V3.8g (lib/v3/documents/, the AES-GCM file encryption and the key handling), the Delete everything code from V3.8j, lib/features/backup/ (what the snapshot does with Mood attachments), and the V3.8l_privacy report (build/reports/V3.8l_privacy.md).

Saba's two privacy gaps (4 Dec 2026), both to be fixed:
1. Mood photos and voice notes are stored unencrypted in the app's private folder. Encrypt them at rest with the same key and file format as paper files. Playback and thumbnails decrypt in memory or to a short-lived cache file that is removed when the page closes and at app start; nothing decrypted is left on disk, and nothing is written to the gallery or downloads. A migration encrypts every existing attachment once, idempotently, with a check that each file decrypts before the plain one is removed; a failure leaves the plain file in place and is retried later (never lose a photo). The backup keeps encrypting them before upload and restore recreates them encrypted.
2. Delete everything must remove every file the app has written. List every directory and file store the app writes to (documents, support, cache, temp, external, goal photos, Home photos, Mood attachments, paper files, exports, share temp files, recorder temp files) in the report, and make Delete everything wipe all of them. Add a test that fails if a new directory is written to and not covered (enumerate with a fixture that writes one file to each store, runs Delete everything, and asserts the app's directories are empty).
3. Sharing: a Mood entry shared with Ancy never carries an attachment (unchanged); prove it with a test that inspects the outbox payload.
Tests: encrypt and decrypt round trip, a corrupt file, the migration run twice, a photo and a voice note after migration playing back, backup and restore, the wipe test above, goal photos and Home photos gone after Delete everything.
tool/check.sh exit 0. Commit: fix(v3): encrypt mood files, wipe all photos.
````

## V3.9f — Carry-overs: the way back, archived lists, two frame mismatches

````
Do prompt V3.9f from product/PROMPTS-V3-PHASE9.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): the To-do frames 486:33064 and 486:33108, the Profile frame 486:11950, the Invite frame 486:35379 (docs/figma-v3/). Read: lib/v3/more/v3_todo_page.dart and the list menu, lib/v3/more/ (About and settings, the version row), lib/features/profile/profile_screen.dart (the v2 "Try the new Cove" switch and the v3 flag code), lib/v3/joining/v3_invite_screen.dart.

1. **Way back to v2 (PROPOSED, d25).** In Profile and settings, About: tapping the version row seven times shows "Use the old Cove on this phone" with a plain confirm (what changes: the old screens come back; nothing is deleted; you can switch again from the old Profile). It turns the v3 flag off. Prove with a test that a v21 database written by v3 opens in v2 with every list, spend, bill, habit and paper intact, and that switching forward again is lossless. The switch is hidden (no row, no hint). NO-FRAME: flag it.
2. **Archived to-do lists (PROPOSED, d26).** An "Archived" row at the foot of the list menu opens a plain list of archived lists with the item counts and "Restore" (toast with Undo). Archiving still shows its Undo toast. NO-FRAME: flag it.
3. **Invite link (d27): do not build a link.** Check the invite page and every Joining state: no line may mention a share link, "7 days" or "one use". If any does, remove it. Report what the frame says that Cove does not do.
4. **Two frame mismatches from Phase 8 (d29):** the Goa packing progress bar width and the 70 against 64 row height on the To-do page. Compare with 486:33108 and 486:33064 at 393 wide and make them match the frames, with a golden each. Every other d29 item is a decision and is left as built.
5. Leave "Every habit kept." (d28) exactly as it is.
Tests: the switch (seven taps, confirm, flag off, flag on again), data intact both ways, archive and restore with Undo, no invite page string mentions a link, the two goldens.
tool/check.sh exit 0. Commit: feat(v3): way back to v2, archived lists, fixes.
````

## V3.9g — The category list as one source

````
Do prompt V3.9g from product/PROMPTS-V3-PHASE9.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): the Profile frame 486:11950 (the Categories row), the Spends categories frames 486:13978 and the Add a spend frame (docs/figma-v3/). Read: the Phase 2 decisions about categories in product/PROMPTS-V3-PHASE2.md ("Categories (Saba, 26 Nov, after V3.2b)"), `v3UnmappedSpendCategoriesProvider`, what V3.8i built behind the Categories row, every place that lists categories (Add chips, the Categories tab, the stacked bar, filters, budget setup, Export, Home spent widget).

1. Audit and report every place a category list is built and whether it uses one source.
2. Make it one provider (`v3CategoriesProvider`): the eight v3 categories first in the frame's order, then every other category that exists in the data by spend count; a hidden category is left out of pickers and chips but still counts in totals, the stacked bar and old spends; colours as in the Phase 2 rule (the v2 colour, else the neutral `mid` token, never an invented hue).
3. PROPOSED: the Categories page behind the Profile row lets Saba add a custom category (name, one colour from the existing palette), hide or show a category (a category with spends can be hidden, not deleted), and reorder the ones after the eight. Nothing is renamed, merged or deleted, and old spends keep their category. Both phones see the same list (it syncs like other records if a record type for it exists; if one does not, keep it on this phone, say so, and do not add a migration). NO-FRAME: flag the page and every string.
4. Five states, 200 percent text, 320 wide, 44 by 44 targets.
Tests: one source (a test that fails if a screen builds its own list), order, hidden categories in totals but not in pickers, a custom category through Add, the bar and Export, the v2 database with unmapped categories unchanged.
tool/check.sh exit 0. Commit: feat(v3): one category list.
````

## V3.9h — Review fixes and cleanup

````
Do prompt V3.9h from product/PROMPTS-V3-PHASE9.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): any frame a fix names.

1. If product/REVIEW_FIXES_V3.md exists, do every item in it, in order, one commit-sized change each, with a test for each behaviour change, and mark each item done in that file with the commit. Saba writes that file after reviewing Phases 4 to 8; the file is the only source of changes in this prompt. If it does not exist, say so in the report and do step 2 only. Never guess what a review would have said.
2. Cleanup, no behaviour change: remove unused imports, dead parameters and stale comments left by Phase 9 (for example "until Phase 9"), run dart fix for safe fixes, remove the `// Phase 9` and `PHASE 9` wording everywhere it is now untrue, and confirm tool/check.sh has no new warnings. Do not delete any v2 screen or provider: v2 must still run with the flag off.
3. Update product/MORE_V3.md and the changelog notes with what Phase 9 changed.
tool/check.sh exit 0. Commit: chore(v3): review fixes and cleanup.
````

## V3.9i — Phase 9 hardening

````
Do prompt V3.9i from product/PROMPTS-V3-PHASE9.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): every frame that gained a picture in this phase (the fourteen Day one frames, the four Joining frames, the eight celebration frames, the illustration sheet) next to your screenshots.

1. Compare every changed screen with its frame (rule 10). Fix every difference that is not a decision; list the rest in build/reports/V3.9i_compare.md.
2. Accessibility: the pictures are decorative (excluded from semantics) unless a frame needs them read; screen reader order on every changed page; text at 200 percent and 320 by 568 on every Day one, Joining and celebration screen (nothing clipped, the primary button always reachable); reduce motion.
3. The release guard, for real: build a release APK and run an automated walk of every screen that shows an illustration (a widget test with isReleaseBuildOverride true for each name used in lib, plus the test from V3.9a). No screen may throw or show a dashed placeholder in release. If an emulator or device is safely available, open each Day one in the release build; otherwise say so plainly. Never run flutter drive against Saba's phone without --keep-app-running (an uninstall would wipe his data).
4. Performance: the pages with the largest SVGs (Savings day one, Welcome, Fund full) at profile mode on the benchmark from V3.1g-fix; report frame times and the first-paint time. If the SVG parse hurts, pre-cache the pictures a page will show while it opens. If no device is safely available, run the desktop figure labelled as such.
5. Tone and privacy: grep tests that no new string contains "overdue", "kept" (except the exact allowed string), "fixed costs", "went out", "came in" or "The Nest"; that no mood, paper or export content reaches a log, analytics event or crash report; list every new string flagged "Ancy confirms wording" in build/reports/V3.9i_wording.md.
6. Check Delete everything and the way back to v2 on a database with real v2 data copied from a fixture, and that the v3 flag off leaves v2 untouched (run the v2 tests).
7. Run the whole test suite and fix what is red.
tool/check.sh exit 0. Commit: test(v3): phase 9 hardening.
````

## V3.9j — Phase 9 release: beta 1

````
Do prompt V3.9j from product/PROMPTS-V3-PHASE9.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

No Figma for this prompt.

1. Run the whole test suite and tool/check.sh. Fix what is red.
2. A real-data check: open a copy of a v21 database with real v2 lists, spends, bills, habits, plans, papers and Mood entries with photos, run the Mood file migration and confirm nothing is lost and every photo and voice note plays.
3. Release: version 3.0.0-beta.1+11 in pubspec, kCoveCurrentAppVersion and the About display (`v3-beta.1`) together (tool/check_version.dart must pass; extend it if it only knows alpha). Changelog entry (Outcome and Under the Hood): the illustrations everywhere, the two privacy fixes, the way back to v2, archived lists, the category list, anything from product/REVIEW_FIXES_V3.md; what still waits (redrawn art, the step-row icons, Saba's decisions, the end of v3).
4. A new product/ROLLOUT_V3_BETA1.md for Saba: Back up now on both phones, adb install -r, never uninstall, what to try (open every Day one tab on a fresh home, open each celebration, add a Mood photo and play it back, run Delete everything on a test home and check no photo remains, use the hidden way back to v2 and forward again, archive and restore a to-do list, add a custom category), what still looks v2, the eight migrations still unapplied (budget-month, income, reports, commitments, accounts, savings, time, more), the notify-partner redeploy with all the new types, the files build/reports/V3.9_unframed.md and the art notes, and the list of artwork that is still missing.
5. Collect every "Built without a design" section from the Phase 9 reports and every NO-FRAME comment added in Phase 9 into build/reports/V3.9_unframed.md (one row per screen: name, where it opens, built from, screenshot at 393 wide, what to check). A NO-FRAME screen missing from a report is a bug: add it.
6. Write build/reports/V3.9_art_notes.md: every picture place with the name used, the places that still use a line icon and why, and the "Artwork Saba may want redrawn" list from the top of this file.
7. Build the release APK and print the install commands; do not install.
8. Report the numbers: files added, tests added, goldens added, check.sh result, frame times, APK size change.
tool/check.sh exit 0. Commit: release: v3-beta.1.
````

## What comes next
After Saba reviews Phases 4 to 8 and this phase: the end-of-v3 steps (force-push the rewritten history, the Vercel web build check, restrict the Firebase keys), the unapplied Supabase migrations and the notify-partner redeploy, and `3.0.0`.

## Phase 9 frame and artwork list (Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove")
Frames are in `docs/figma-v3/` (1x, 393 wide). Link: `https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=` plus the node id with a dash. Artwork is in `assets/v3/illustrations/<name>.svg`, exported from the symbols `Illustration/<name>` on the sheet `486:36277`.
| Name | Size | Symbol | Goes to |
|---|---|---|---|
| home | 140 | 486:36282 | Home day one |
| money | 140 | 486:36285 | Money day one |
| income | 140 | 486:36288 | Income day one |
| spends | 140 | 486:36291 | Spends day one |
| bills | 140 | 486:36294 | Bills day one |
| loans | 140 | 486:36297 | Loans day one |
| savings | 140 | 486:36300 | Savings day one |
| time | 140 | 486:36303 | Time day one |
| routines | 140 | 486:36306 | Routines day one |
| habits | 140 | 486:36309 | Habits day one |
| todo | 140 | 486:36312 | To-do lists day one |
| mood | 140 | 486:36315 | Mood day one |
| documents | 140 | 486:36318 | Documents day one |
| accounts | 140 | 486:36321 | Accounts and cards day one |
| welcome | 200 | 486:36324 | Joining: Open Cove for the first time (486:35319) |
| join | 200 | 486:36327 | Joining: On Ancy's phone (486:35448) |
| joined | 200 | 486:36330 | Joining: Ancy is in (486:35512) |
| loan-free | 200 | 486:36333 | Loan-free celebration (486:23646) |
| loan-closed | 200 | 486:36336 | Loan closed (486:21137, 486:19665) |
| fund-full | 200 | 486:36339 | Fund full (486:26244) |
| budget-held | 200 | 486:36342 | Budget held (486:15440) |
| bills-paid | 200 | 486:36345 | All bills paid (486:16830) |
| habit-sticks | 200 | 486:36348 | Habit sticks (486:32958, alarm clock 486:32963) |

| Frame | Node | PNG |
|---|---|---|
| Illustration slots | 486:36277 | `486-36277-illustration-slots.png` |
| Day one, 14 frames | see V3.9b | `486-<id>-<tab>-day-one.png` |
| Joining, 4 frames | 486:35319, 486:35379, 486:35448, 486:35512 | `486-<id>-join-*.png` |
| Celebrations | 486:15440, 486:16830, 486:23646, 486:21137, 486:26221, 486:26244, 486:32958 | `486-<id>-*.png` |
