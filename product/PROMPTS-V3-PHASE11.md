# Cove v3 — Phase 11 (Review fixes after beta 2): prompts for Antigravity

*5 Dec 2026.* Design source: Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove" (`437:33077`), final. Findings list: `claude/cove-v3-review-findings.md` (in the Cove project), Pass 4, items 17 to 22, from Saba testing `3.0.0-beta.2+12` on his phone.

**Read first, every prompt.** Rules 1 to 11, "Reference values read from Figma", the decisions list and the "Version" section at the top of `product/PROMPTS-V3-PHASE0-1.md` apply to every prompt here, unchanged. That includes: light only, "home" and never "The Nest", the banned words (overdue, kept except the exact allowed string "Every habit kept.", fixed costs, went out, came in), and never applying a migration to the live Supabase project.

**Screens with no design (Saba's standing request, 3 Dec 2026).** Any screen, sheet, state, confirmation, empty state, toast or wording that you build without a Figma frame must be flagged for his review, every time. Put a `// NO-FRAME: <name>` comment at the widget, add a "Built without a design" section to the prompt's report (name, where it opens, what it was built from, what to check), and the release prompt collects them into `build/reports/V3.11_unframed.md` and copies them into `review/unframed-screens/phase11/`. A NO-FRAME screen missing from a report is a bug.

**This phase has no new design.** It fixes and finishes what Saba found in beta 2. Where a prompt sets a rule or a word Saba has not seen in a frame, it says **PROPOSED**: build it as written, flag it, make it easy to change.

**Nothing else changes.** Do not touch the invite link itself (only V3.11j, the closing round, adds the one rule that Delete everything cancels an open link), "Who pays it" on bills, the redrawn artwork, Mood sharing, or the salary "paid for" rule. They are decided and wait for later.

## What Phase 11 builds (Saba's findings 17 to 22)
1. Two lines under the menu text in the bottom bar while a page slides (17).
2. A monthly income that disappeared from one phone after an edit, and a repair for it (19).
3. Edit the start date of a monthly salary, and a real delete for a monthly income (18, 20).
4. Several Home photos: a carousel on Home, and a gallery page to add, remove and reorder (21).
5. Papers become screenshot-proof (FLAG_SECURE), and an animated loader while a photo thumbnail decrypts (22).
6. The Home page's idea of "today" never refreshes on a phone left open across days (found by V3.11b), fixed at the start of the hardening prompt.
7. Hardening and the release `3.0.0-beta.3`.
8. Closing round after Saba's beta 3 review (6 Dec): choose what shows in a Home photo's crop (finding 23), "Delete everything" cancels an open invite link, the chart order (finding 24), and the release `3.0.0`.

## What exists today (read before you plan)
- Version `3.0.0-beta.2+12`, schema v22 (`currentSchemaVersion` in `lib/sync/db/app_database.dart`, snapshots in `drift_schemas/`). Last commit of Phase 10 is `5c89b52`.
- Bottom bar: `lib/v3/shell/v3_nav.dart` draws the pill, the active indicator (`V3Nav.indicatorKey`) and the places. The in-route bar sits inside `Material` (line ~531). `lib/v3/shell/v3_nav_host.dart` (`V3NavHost`, `V3NavHostController`) draws one still bar above the Navigator while a bar page slides over another. **The host's bar is built with no `Material` and no `DefaultTextStyle` above it.** Flutter draws its warning style (a double underline, yellow in debug) under every `Text` that has no such ancestor. The two lines Saba sees under the labels are most likely that. Confirm before you fix; do not assume.
- Income: `LocalIncomes` (`lib/sync/db/app_database.dart:654`: `kind`, `dayOfMonth`, `startsOn`, `stoppedOn`, `paidFor`, `paidForFrom`, `goalRef`, `accountRef`) and `LocalIncomeAmounts` (dated rows; a month uses the row with the latest `effectiveFrom` on or before that month's payday). `lib/v3/income/income_data.dart`: `editMonthlyIncome` (~1532; writes a new amount row dated `newAmountFrom`; `startsOn` is passed through unchanged unless given), `_deleteIncomeInternal` (~2260, used by one-time incomes; tombstone plus an Undo), the active-in-month rule (~487 to 520: a payday strictly before `startsOn` is inactive; on or after `stoppedOn` is inactive) and the amount resolver (~567 to 640). `lib/v3/income/v3_income_sheets.dart`: the monthly edit sheet (has "Stop this salary", ~1939, and a "new amount from" date, ~1489 to 1546; no start date row), the one-time edit sheet (has "Delete this income", ~2338; `_handleDeleteIncome` ~2154).
- Home photo (V3.10d): `lib/v3/home/v3_home_photo_controller.dart` (`V3HomePhotoNotifier`, `prefKeyPrefix` `v3_home_photo_path_`, folder `v3_home_photos`, `pickAndSavePhoto`, `savePhotoBytes`, `removePhoto` → `RemovedV3HomePhoto`, `restoreRemovedPhoto`, `_send` for `home_photo_set` parts and `home_photo_removed`), `home_photo_store.dart`, `home_photo_image.dart`, `lib/v3/home/widgets/photo_widget.dart`. One photo, encrypted, about 1,000 px, metadata stripped, sent as chunked parts, last change wins, Delete everything wipes it.
- Papers and photos: `lib/v3/documents/v3_paper_page.dart`, `paper_media.dart`, `paper_file_store.dart`; Mood photo in `lib/v3/more/mood/v3_mood_page.dart` (viewer from V3.10f). Thumbnails decrypt before they draw; until then only a static image icon shows.
- Android: `android/app/src/main/kotlin/.../MainActivity.kt`. Nothing sets `FLAG_SECURE` today.

## Decisions for this phase
Decided by Saba on 5 Dec 2026:
- **Bottom bar:** exactly one indicator, under the selected place only, on every frame of the slide.
- **Salary start date:** editable after adding. No month lost or counted twice. Syncs. Undo.
- **Income that vanished on one phone:** find the cause first, fix it so an edit can never hide an income, repair his phone, delete nothing to fix it. Saba is leaving the income on Ancy's phone alone until this ships.
- **Delete a monthly income completely:** yes, with a confirmation, next to "Stop this salary" (which stays and keeps past records).
- **Home photos:** many photos, a carousel on Home (auto and swipe), a gallery page to add, remove and reorder, for both of you.
- **Papers:** screenshots and the app-switcher preview are blocked on paper pages and the paper viewer (accepted). An animated loader shows while any photo thumbnail decrypts.
- **Not in this phase:** trying the invite link with a spare phone, "Who pays it" on bills, redrawn artwork, Mood sharing. (Delete everything cancelling an open link is in the closing round, V3.11j.)
- **Closing round, decided 6 Dec after Saba checked beta 3:** everything in beta 3 works; the "Where the income went" chart orders its bars by value, biggest first (finding 24, V3.11k); he accepted the proposed choices as built (12 photos, carousel timings, "Cancel" on the delete confirm, wording, no screenshot note); new finding 23 (move a Home photo inside its crop); then 3.0.0 is released as `3.0.0+14`, display `v3`.
- **Version:** Phase 11 ends as `3.0.0-beta.3+13` (display `v3-beta.3`). Schema stays v22 unless a prompt proves it needs v23, and then it says so. Never apply migrations to live Supabase; the v3 flag gates everything; with it off, v2 is untouched.

---

## V3.11a — Two lines under the menu text in the bottom bar

````
Do prompt V3.11a from product/PROMPTS-V3-PHASE11.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): the bottom bar in the Home, Money, Time and More frames in docs/figma-v3/. Read: lib/v3/shell/v3_nav.dart, lib/v3/shell/v3_nav_host.dart, test/v3/v3_one_bar_test.dart.

Problem (Saba, finding 17): the one-bar fix works. During a page slide, while the bar is drawn by the host, two lines show under the menu text (the place labels). Cause to confirm: V3NavHost draws `_V3NavBody` above the Navigator with no Material or DefaultTextStyle ancestor, so every Text in it gets Flutter's fallback style (a double underline). The in-route bar has a Material and does not show it.
1. Reproduce it first in a widget test: pump the host bar mid-transition and assert that no Text in the host's bar has a TextDecoration other than none, and that the DefaultTextStyle at the labels is the one the in-route bar uses. The test must fail before the fix.
2. Fix it once: the host's bar gets the same Material (transparency, no elevation) and text style as the in-route bar, by sharing one wrapper if you can. Do not add per-label decorations.
3. While you are there, check the other half of the finding: exactly one indicator pill is drawn, under the selected label only, on every frame of the slide (find V3Nav.indicatorKey and count it in the host bar and in the page bar at three points of the transition), and the host bar and the page bar draw the indicator at the same place so nothing jumps at the hand-over. If you find a second thing that draws a line, name it in the report.
4. Reduce Motion, the Cupertino swipe-back and the 42-page guard keep passing (test/v3/v3_one_bar_test.dart, kBarPages). Add the decoration check to that guard so it runs for every bar page.
5. Goldens: the host bar mid-transition at 393 and 320 wide, and in compact icon-only mode.
Compare after (rule 10): the bar against its frame. Saba could not give a screenshot, so state exactly what you saw before the fix and after it.
tool/check.sh exit 0. Commit: fix(v3): no stray lines under the bottom bar while a page slides.
````

## V3.11b — An income vanishes after an edit (data bug, and a repair)

````
Do prompt V3.11b from product/PROMPTS-V3-PHASE11.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): the Income page and the monthly edit sheet frames. Read first: lib/v3/income/income_data.dart (editMonthlyIncome, the active-in-month rule, the amount resolver, the Income page's list queries and filters), lib/v3/income/v3_income_sheets.dart (what the monthly edit sheet sends), lib/sync/db/app_database.dart (LocalIncomes, LocalIncomeAmounts), the sync code that sends and applies income events (event types, last-writer stamps, tombstones, how a received income replaces a local one), and the income tests. Say in 10 to 15 lines what you found and your plan before writing code.

Problem (Saba, finding 19): he added a monthly salary with a "Starts from" date. Later he edited it (the amount, and possibly the day, "paid for" or the start). After the edit it disappeared from his Income page. It is still on Ancy's phone. Data bug. Nothing was deleted on purpose.
1. Reproduce first, in tests, on a real-looking income: a monthly salary added with a Starts from date (in the past, this month and in the future); then edit each field alone and in pairs (amount with and without "new amount from", day of month, "paid for" same month and next month, the start date), then read the Income page's list, Money, Reports and Home for that month and the months around it. Find the edit that hides it. Hypotheses to test, none assumed: the new amount row is dated after the first payday so no row is "on or before" the payday and the income reads as having no amount; the day of month moves the first payday before `startsOn` so every month is inactive; `paidForFrom` pushes it out of the month being read; `stoppedOn` or `startsOn` is written by the edit; the edit writes a row or event the list filter treats as removed; the received event on the other phone is rejected or applied differently (a last-writer stamp, a tombstone, a missing field) so the two phones disagree.
2. Say plainly why Saba's phone hides it and Ancy's does not (which phone made the edit, what event went out, what each phone did with it). If the answer is "the event was never sent" or "it was rejected on receive", say which and fix that path too.
3. Fix the cause so that an edit never hides an income: no combination of fields in the edit may leave an income with no amount for its months or with every month inactive. If the user picks a combination that would, the sheet says so in plain words before Save and does not save it (PROPOSED wording; flag it). Keep the amount rule, the "never rewrite an older row" rule and the existing history intact.
4. A repair, because Saba's phone already has the hidden income. On the first start of beta 3, find every monthly income that exists on this phone (not deleted, no tombstone) but is hidden by the cause you found, and make it visible again with the amount and dates the other phone has if they are available, or the last good values if not. The repair is idempotent, deletes nothing, writes only what it must, syncs like any edit (so the two phones agree afterwards), and writes one quiet line to the local log with counts only (no amounts, no names). Tell Saba in the report exactly what the repair will do on his phone, in plain words, and what he should see. Run it in a test on a copy of the broken state you reproduced, and on a clean database (it does nothing).
5. If the other phone could be the one that is wrong (the income there is a stale copy), the repair must not push a stale copy over a newer edit: the later stamp wins. Test both directions.
6. Tests: each reproduced case before and after; the repair; two phones converging after an edit and after the repair; a v22 phone and a beta-3 phone exchanging the edit.
Compare after (rule 10): the Income page and the monthly edit sheet against their frames. Flag any new warning line (NO-FRAME).
tool/check.sh exit 0. Commit: fix(v3): an edited income never disappears, and a repair for the ones that did.
````

## V3.11c — Edit the start date, and delete a monthly income completely

````
Do prompt V3.11c from product/PROMPTS-V3-PHASE11.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): the monthly Income edit sheet, the one-time edit sheet (which already has "Delete this income"), the Stop this salary sheet and the delete confirmation frames in docs/figma-v3/. Read first: the V3.11b report (it fixes the same code; do not undo it), lib/v3/income/income_data.dart (editMonthlyIncome, _deleteIncomeInternal, the Undo paths), lib/v3/income/v3_income_sheets.dart (the monthly sheet around "Stop this salary", the one-time sheet's delete and _handleDeleteIncome), how income events and tombstones sync (`income_amount:<id>:<effectiveFrom>` tombstones), how a received delete is applied, and where monthly "received" records are kept. Say in 8 to 12 lines what you found and your plan before writing code.

Part 1 — edit the start date (Saba, finding 18). He chose "Starts from" when he added the salary and now cannot change it.
1. The monthly edit sheet gets a "Starts from" row with the same picker as the Add sheet, showing the current date. Changing it is a normal edit: Save, a toast, Undo, it syncs.
2. Behaviour, no month lost and none counted twice: after the change, every month from the new start date on counts exactly once, with the right amount, and no month before it counts. Moving the start earlier extends the first amount row back (or writes the row it needs) so the new early months use the amount that was in effect first; moving it later drops the earlier months from Income, Money and Reports. Never rewrite a later dated amount row. The first payday rule (a payday strictly before `startsOn` is inactive) and the "paid for" rule keep working.
3. Before Save, the sheet says in one line which months change ("May and June will no longer count" / "April will start to count at 85,000"), computed, not generic (PROPOSED wording; flag it for Ancy). If the change would remove months that already have a received or marked record, ask the rule-6 confirm first and say so.
4. Tests: earlier, later, same month, a start after a "new amount from" row, a start in the future, a salary with several raises, with `next_month` "paid for"; the months list before and after for each; Undo restores every row exactly; two phones converge; a beta-2 phone receiving the edit shows the same months.

Part 2 — delete a monthly income completely (Saba, finding 20). Today a monthly income only has "Stop this salary", which keeps the past records. He wants one that keeps nothing.
5. The monthly edit sheet gets "Delete this salary" (use "income" if the kind is not a salary, matching what the one-time sheet does), below "Stop this salary", styled like the one-time sheet's delete. "Stop this salary" stays as it is.
6. A rule-6 confirm sheet before it happens: it says the income and all its past records go from Money, reports and both phones, that the months it counted in will change, and that Undo is available right after (PROPOSED wording; flag it for Ancy). Buttons: Delete (destructive) and Cancel.
7. Behaviour: the income row, every amount row, its received or marked records and its savings link are removed on this phone and tombstoned so the other phone removes them too; Income, Money, Reports and Home recompute (past-month totals drop the amount; the confirm said so); a goal or account it fed is not deleted and its balance history is not rewritten (say what you chose and why). Undo restores every row and sends the restore so the other phone gets it back. A late stale edit from the other phone does not bring a deleted income back (the tombstone wins), and a restore after Undo wins over the tombstone it replaced.
8. Tests: delete then Undo; delete syncs and the other phone loses it and its totals; a stale edit after a delete is ignored; a delete on both phones at once; totals in the months it counted in before and after; a salary with raises and a `next_month` rule; a goal link; v22 phone receiving the delete.
Compare after (rule 10): the monthly sheet against the one-time sheet and its frame; report any difference.
tool/check.sh exit 0. Commit: feat(v3): edit a salary's start date, and delete a monthly income completely.
````

## V3.11d — Many Home photos: data and sync

````
Do prompt V3.11d from product/PROMPTS-V3-PHASE11.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): the Home frames with the photo widget ("the two of you") and the Privacy and Delete everything frames. Read first: lib/v3/home/v3_home_photo_controller.dart, home_photo_store.dart, home_photo_image.dart, lib/v3/home/widgets/photo_widget.dart, lib/v3/home/v3_home_data.dart, the V3.10d report and tests (the event shapes, the chunking, the stale-event rule), lib/core/storage/app_file_stores.dart, lib/features/profile/delete_data_dialog.dart, and backup and restore of the photo. Say in 8 to 12 lines what you found, whether this needs a schema bump (prefer none), the relay's row limit and your plan before writing code.

Problem (Saba, finding 21): the Home photo is one picture. He wants several, shown as a carousel on Home, and a page to manage them. This prompt is the data and sync half. V3.11e draws the screens.
1. Model: a list of Home photos for the home. Each has an id, an order, an updatedAt and a file in the same encrypted store as today. The photo you have today becomes the first one on upgrade, with nothing lost and no re-download. A limit: 12 photos (PROPOSED; say what the sync size and storage mean at 12; flag it). Adding past the limit says so in plain words and does nothing else.
2. Everything V3.10d decided carries over per photo: shrink to about 1,000 px, strip metadata, encrypt before the relay, chunked parts if needed, no new server piece, no photo or file name in any log, analytics or crash report. Events: `home_photo_set` now carries the photo id, its order and updatedAt; `home_photo_removed` carries the photo id; a new `home_photo_order` event carries the whole ordered id list with updatedAt. Last change wins per photo and for the order. A removed photo stays removed (a late set for it with an older updatedAt is ignored). A partly received photo is never shown. Two phones adding at once: both photos appear on both, ordered by updatedAt, and a later reorder wins.
3. Older phones: a beta-2 phone receives the new events. Test what it does (it must not crash; it may show only one photo) and say so in the report. A v21 phone ignores the types.
4. Delete everything wipes every Home photo on this phone and does not ask the other phone to delete theirs (as today). Backup and restore include all of them. Update the Privacy page, the About text and the Delete everything sheet where they say "the Home photo" in the singular (find every line by grep; list before and after; flag the new wording for Ancy).
5. Controller API for V3.11e, with Undo for removal: `photos` (ordered), `addPhotos(picks)`, `remove(id)` returning something `restore` can put back, `reorder(ids)`, a stream or provider the carousel and gallery watch. Keep the existing single-photo callers working until V3.11e replaces them.
6. Tests: upgrade keeps today's photo as the first; add three; remove one and Undo; reorder; each syncs and converges on the other phone; stale set and stale order ignored; both phones add at once; removed stays removed; limit; metadata stripped; encrypted on the wire; chunked path; a beta-2 phone and a v21 phone; Delete everything; backup and restore.
Compare after (rule 10): Home with one photo against its frame: nothing visible changes yet.
tool/check.sh exit 0. Commit: feat(v3): the home can have several photos, shared between both phones.
````

## V3.11e — The Home carousel and the gallery page

````
Do prompt V3.11e from product/PROMPTS-V3-PHASE11.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): the Home frames with the photo widget (the carousel lives where the photo is, at the same size, radius and shadow), the empty state, and the Mood photo viewer you built in V3.10f (reuse it for the full-screen view). Read first: the V3.11d report, lib/v3/home/widgets/photo_widget.dart, V3HomePhotoNotifier, lib/v3/more/mood/ viewer, the shared Reduce Motion helper, and the 42-page one-bar guard (test/v3/v3_one_bar_test.dart, kBarPages). Say in 6 to 10 lines your plan before writing code.

Problem (Saba, finding 21, UI half). Photos play as a carousel on Home, automatically and by swiping. Tapping opens a page with all the photos, like a gallery, where both of you can add, remove, reorder and so on.
1. The carousel on Home: same widget, same size. One photo: shown as today, no dots, no movement. Two or more: a slide every 5 seconds with a calm 400 ms slide (PROPOSED; flag it), swipe left and right to move by hand, and small page dots under or over the photo in the style the app already uses for page dots (NO-FRAME; flag it). Auto-advance pauses while a finger is on it and for 8 seconds after a swipe, stops when Home is not the visible page or the app is in the background, and never runs with Reduce Motion on (then it is swipe only, with the dots). A photo that has not finished decrypting is never shown half; use the loader from V3.11f when it exists, and the static placeholder until then. Screen reader: "Photo 2 of 5", swipe actions work, and the auto-advance does not make a screen reader lose its place.
2. Tap opens the gallery page. With no photo yet, tap opens the picker as it does today.
3. The gallery page (NO-FRAME, build it in the app's own style: the header with the back button at the top left as on Bills, the title "Photos of the two of you" (PROPOSED), a grid of thumbnails, an Add button, no bottom bar frame exists so follow the one-bar guard and add the page to kBarPages with the bar it should have, flag the choice). It lets both of you: add (the system picker, several at once, up to the limit), remove (a rule-6 confirm is not needed; a toast with Undo is, since Undo is cheap), and reorder (long-press and drag, plus "Move earlier" and "Move later" actions for screen reader and keyboard users). Tapping a photo opens it full screen with the same viewer as the Mood photo (swipe between them). Both phones' changes show up live here as they arrive (a new photo appears; a removed one goes).
4. The state of a photo still arriving from the other phone, a photo that failed to decrypt, and the limit being reached each have a plain, calm state (NO-FRAME; flag them).
5. Words in the voice of the app ("home", never "The Nest"); no banned words; list every new string flagged "Ancy confirms wording" for V3.11g.
6. Tests: carousel with 1, 2 and 5 photos; auto-advance timing with a fake clock; pause on touch and after a swipe; no auto-advance with Reduce Motion, in the background and when Home is covered; manual swipe; tap opens the gallery and the empty state opens the picker; the gallery add, remove with Undo and reorder (drag and the two actions); a change arriving from the other phone shows without a reload; the viewer; screen reader names; text at 200 percent and 320 by 568; one bar only. Goldens: Home with 1 and 3 photos at 393 and 320 wide; the gallery empty, with 6 photos, at the limit, with a photo arriving.
Compare after (rule 10): Home against its frames.
tool/check.sh exit 0. Commit: feat(v3): a carousel of Home photos and a gallery page for both of you.
````

## V3.11f — Papers screenshot-proof, and a loader for photo thumbnails

````
Do prompt V3.11f from product/PROMPTS-V3-PHASE11.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): the Papers page, the paper page and the Mood photo frames in docs/figma-v3/, and the Home photo widget. Read first: android/app/src/main/kotlin/.../MainActivity.kt, how the app talks to the platform today (any existing MethodChannel), lib/v3/documents/v3_paper_page.dart, paper_media.dart, the paper viewer, lib/v3/more/mood/v3_mood_page.dart (photo thumbnail and viewer), lib/v3/home/home_photo_image.dart and photo_widget.dart, and the Reduce Motion helper. Say in 8 to 10 lines your plan before writing code.

Part 1 — block screenshots on papers (accepted by Saba).
1. While a paper page or the paper viewer is open, the window is marked secure (Android FLAG_SECURE), so screenshots, screen recording and the app-switcher thumbnail show a blank screen. When the page closes (pop, route replaced, app backgrounded and returned) the flag is cleared so every other screen can still be captured. One small service owns it (a counter, so two secure pages never clear each other), reached through a MethodChannel; with no platform (tests, web, desktop) it does nothing and never throws. If the app has an iOS target, say what the same would take and do not build it.
2. Which pages: the Papers list shows only names and small cards, so decide with the data (if a card shows a preview of a paper, it is secure too; if it shows only a name and an icon, it is not) and say what you chose. The paper page and the viewer are secure. Mood photos and Home photos are not part of this prompt.
3. A one-line note on the paper page that screenshots are off here (NO-FRAME; PROPOSED wording; flag it), only if it fits without a new design element; otherwise no note and say so. Update the Privacy page line about papers if it says anything that is no longer true.
4. Tests: the flag is set on enter and cleared on leave, with two secure pages stacked, and when a route is replaced; the service is silent without a platform; a guard that every route that shows a paper (list from grep) goes through it. Say what you could and could not check on a device.

Part 2 — an animated loader where a photo thumbnail decrypts (Saba, finding 22). Today only a static image icon shows until the picture is ready.
5. One shared widget, `V3PhotoLoader` (or the app's naming), in the design system's tokens (colours, radius): a calm shimmer or soft progress sweep over the thumbnail's own shape and size, no spinner, no bounce. It is static (the same shape, no motion) when Reduce Motion is on. It shows only if decrypting takes longer than about 120 ms, so fast loads do not flash, and the picture fades in over it (150 ms; instant with Reduce Motion). A photo that fails to decrypt shows a quiet failed state, not a loader forever (NO-FRAME; flag it).
6. Use it everywhere a thumbnail decrypts: the paper page strip and the paper cards, the Mood photo (thumbnail and viewer) and the Home photo and the gallery thumbnails from V3.11e. Find every such place by grep (Image.memory, FutureBuilder or provider over decrypted bytes, the static image icon placeholders) and list them with what you did. Do not change any screen's layout.
7. Tests: the loader shows after the delay and not before; fades to the image; static with Reduce Motion; failed state; every place in your list uses it. Goldens of the loader at the thumbnail sizes in use, at 393 and 320 wide.
Compare after (rule 10): each of those screens against its frame with the picture loaded: nothing may differ.
tool/check.sh exit 0. Commit: feat(v3): papers are screenshot-proof, and photo thumbnails load with a calm animation.
````

## V3.11g — Home's idea of today, then Phase 11 hardening

````
Do prompt V3.11g from product/PROMPTS-V3-PHASE11.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): every screen changed in this phase next to its frame (the bottom bar mid-slide, the Income page and both Income edit sheets with the new rows, Home with 1 and several photos, the gallery page, the paper page, the loader states).

0. First, one fix found by V3.11b (see "Found also" in build/reports/V3.11b.md). `homeClockNowProvider` (lib/v3/home/home_headline.dart, about line 618) reads `clock.now()` once and is never refreshed, so a phone left open across days keeps an old "today". It drives the month Home and Money open on, landed against expected, the default "new amount from", `paid_for_from` and the time stamp on edits, and it may be why the two phones sometimes show different months. Say in 5 to 8 lines what depends on it and your plan, then fix it so "today" is right whenever the app is in use: it refreshes when the date changes while the app is open (a timer to the next local midnight, not a poll) and when the app returns from the background, and never rebuilds the whole tree for it (only what reads the date). Edits and sync stamps use the real time at the moment of the edit, not a stale value. Tests with a fake clock: open across midnight; return from the background the next day; across a month end and a year end; a salary edit made after midnight is stamped with the new day; two phones one day apart agree after both refresh; nothing rebuilds when the date has not changed. The V3.10c "paid for" rule and every figure stay as they are. Commit this on its own first: fix(v3): home's idea of today refreshes. Then do the rest of this prompt.

1. Compare every changed screen with its frame (rule 10). Fix every difference that is not a decision; list the rest in build/reports/V3.11g_compare.md.
2. Accessibility: screen reader names and order on every new row, sheet and screen (Starts from, Delete this salary and its confirm, the carousel and its dots, the gallery, Move earlier and Move later, the loader and failed state); text at 200 percent and 320 by 568 on every changed screen; tap targets 44 by 44; Reduce Motion; no colour-only meaning. Add the new screens to the contrast and text-scale tests.
3. Tone and privacy: grep tests that no new string contains "overdue", "kept" (except the exact allowed string), "fixed costs", "went out", "came in" or "The Nest"; that no photo, paper, file name, salary figure or income name reaches a log, analytics event or crash report (including the income repair's log line and the photo events); that the Privacy page, About text and Delete everything sheet match what is now true about several Home photos and papers. List every new string flagged "Ancy confirms wording" in build/reports/V3.11g_wording.md.
4. Data safety: a copy of a realistic v22 database (hundreds of spends, bills, loans, several monthly incomes with raises and Starts from dates, one that is hidden the way V3.11b found, SIPs, papers, Mood entries with photos, a Home photo) upgrades with nothing lost; after the repair every figure on Income, Money, Reports and Home is right and the hidden income is back; a start-date change and a complete delete each leave every other figure identical; a beta-2 phone and a beta-3 phone exchanging events (income edit, start date, delete, Home photo set, remove and order) do not crash and do not lose a spend, bill, loan, income or saving. Write nothing to the live Supabase project; list any new migration or function (there should be none) and say it is not applied.
5. Performance: Home with 12 photos and the carousel running, the gallery with 12 thumbnails and a drag, the paper page with the secure flag, the Income page with a long history, on the V3.1g-fix benchmark; report frame times. If no device is safely available, say so plainly, run the desktop figure labelled as such, and never run flutter drive against Saba's phone without --keep-app-running (an uninstall would wipe his data). Check that the carousel's timer and the loader's animation are stopped when Home or the page is not visible (no work in the background).
6. Run the whole test suite and fix what is red. Run the v2 tests: with the v3 flag off, v2 is untouched.
tool/check.sh exit 0. Commit: test(v3): phase 11 hardening. (Two commits in this prompt: the clock fix first, then hardening.)
````

## V3.11h — Phase 11 release: beta 3

````
Do prompt V3.11h from product/PROMPTS-V3-PHASE11.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

No Figma for this prompt.

1. Run the whole test suite and tool/check.sh. Fix what is red.
2. A real-data check: open a copy of a v22 database with real v2 and v3 data and confirm nothing is lost; a monthly salary's start date can be edited, a monthly income can be deleted and Undone, a hidden income is repaired, several Home photos work, a paper page is secure and a thumbnail shows the loader.
3. Release: version 3.0.0-beta.3+13 in pubspec, kCoveCurrentAppVersion and the About display (`v3-beta.3`) together (tool/check_version.dart must pass). Schema stays v22 unless V3.11d proved it needs a bump (then say so, with the snapshot). Changelog entry (Outcome and Under the Hood): no stray lines under the bottom bar, an edited income never disappears and the ones that did come back, edit a salary's start date, delete a monthly income completely, several Home photos with a carousel and a gallery, papers blocked from screenshots, a calm loader on photo thumbnails; what still waits (the invite link follow-ups, Who pays it on bills, redrawn artwork, Mood sharing, the end of v3).
4. A new product/ROLLOUT_V3_BETA3.md for Saba: Back up now on both phones, adb install -r (never uninstall; Ancy's phone needs at least 1 GB free outside Cove), install on Saba's phone first and check the hidden income is back before installing on Ancy's, what to try (watch the bottom bar while a page slides; edit and then delete a monthly salary and Undo; change a salary's start date and read Income, Money and the report; add several Home photos, swipe, let it play, open the gallery, reorder and remove from one phone and look at the other; open a paper and try a screenshot; open a photo and watch the loader), what still looks v2, any migration or function (expected: none), and the files build/reports/V3.11_unframed.md and build/reports/V3.11g_wording.md.
5. Collect every "Built without a design" section from the Phase 11 reports and every NO-FRAME comment added in Phase 11 into build/reports/V3.11_unframed.md (one row per screen: name, where it opens, built from, screenshot at 393 wide in build/compare/V3.11h/unframed/, what to check). A NO-FRAME screen missing from a report is a bug: add it. Also copy the screenshots and the list into review/unframed-screens/phase11/ with a phase11-list.md (the folder is local to Saba's Mac and is not committed; do not commit it; create it if it does not exist and do not touch its other files).
6. Build the release APK and print the install commands; do not install.
7. Report the numbers: files added, tests added, goldens added, check.sh result, frame times, APK size change.
tool/check.sh exit 0. Commit: release: v3-beta.3.
````

## V3.11i — Move a Home photo inside its crop

````
Do prompt V3.11i from product/PROMPTS-V3-PHASE11.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): the Home frames with the photo widget, and the gallery and viewer you built in V3.11e (build/compare/V3.11e and build/reports/V3.11e.md). Read first: lib/v3/home/widgets/photo_widget.dart, lib/v3/home/home_photo_image.dart, lib/v3/home/v3_home_photos_page.dart, lib/v3/home/v3_home_photo_controller.dart, home_photo_store.dart, the V3.11d report (event shapes, stale rules, backup), supabase/functions/notify-partner/index.ts (how silent event types are listed), and every place a Home photo is drawn cropped (grep BoxFit.cover and the photo widgets). Say in 8 to 12 lines what you found and your plan before writing code.

Problem (Saba, finding 23, from using beta 3): on Home the photo is cropped to the centre, so a head can be cut off. He wants to move the photo inside the crop to choose what shows.
1. Behaviour: each Home photo has a focus point (x and y, each 0 to 1; 0.5 and 0.5 is the centre and is today's look). It is non-destructive: the stored file never changes. The Home carousel (and the single photo), the gallery thumbnails and every other place that crops a Home photo show the crop around that point, with one shared helper so they cannot disagree. A photo with no focus point looks exactly as it does today (goldens must not change).
2. The adjust screen (NO-FRAME; flag it): "Adjust" in the gallery's full-screen viewer, and "Adjust position" next to Move earlier and Move later on the gallery tile. It opens a screen that shows the photo under a fixed frame with exactly the shape the Home photo has (read the real aspect ratio from the Home widget at 393 and 320 wide; say how you did it). Drag to move the photo; it only moves along the side that has spare room and never shows an empty edge; a photo that fits exactly cannot move and says so in a plain line. Buttons: Reset (back to the centre), Cancel and Save. Position only; no zoom in this prompt (say in the report whether adding zoom later would change the stored shape). Saving shows a toast with Undo.
3. Accessibility: Move up, down, left and right buttons that nudge by 5 percent and say the new position; reduce motion respected; text at 200 percent and 320 by 568 with the Save button reachable; tap targets 44 by 44; the one-bar guard (add the page to kBarPages with the bar it should have, flag the choice).
4. Data and sync: store the focus point with the photo's other details and send it so the other phone shows the same crop. Last change wins per photo, a stale one is ignored, a removed photo ignores it, a photo set again keeps its focus point, removing and Undo restores it, Delete everything wipes it, backup and restore include it. Prefer to carry it inside an existing event type (for example next to the order, with its own updatedAt so an old order never overwrites a newer focus point, or in the photo's set event) so notify-partner needs no redeploy; if you must add an event type, say so plainly at the top of the report and list the exact change in notify-partner, because Saba will have to redeploy it. A beta-3 phone that does not know the field must ignore it and keep the centre (test it). No photo, file name or position reaches a log, analytics event or crash report.
5. Tests: the crop maths (centre, corners, tall, wide, square and tiny photos; the result never leaves the photo); the default is pixel-identical to today; drag and the four buttons; Reset; Save and Undo; it survives a restart; it syncs and converges on the other phone; stale and removed; the photo set again; backup and restore; Delete everything; a phone without the field. Goldens: Home with a moved photo at 393 and 320 wide, the adjust screen with a tall photo and a wide photo, the gallery with moved thumbnails.
Compare after (rule 10): Home against its frames with the photo at the centre; nothing may differ.
tool/check.sh exit 0. Commit: feat(v3): move a Home photo inside its crop.
````

## V3.11j — Delete everything cancels an open invite link

````
Do prompt V3.11j from product/PROMPTS-V3-PHASE11.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): the Delete everything frames and the invite link frames and states in docs/figma-v3/. Read first: product/INVITE_LINK_V3.md, build/reports/V3.10h.md, lib/features/profile/delete_data_dialog.dart, lib/v3/joining/ (the invite screen and the service that creates, cancels, looks up and redeems a link), the cancel function in supabase/ (not applied to anything; read only), and how Delete everything is ordered today. Say in 6 to 8 lines your plan before writing code.

Problem (decided by Saba on 5 Dec, deferred until now): a phone that taps Delete everything while an invite link it made is still open (not used, not expired) leaves a link that can still be used to join a home that no longer exists on that phone.
1. When Delete everything runs on a phone that has an open link it created, cancel that link first, using the same cancel call the invite screen uses, and only then wipe. If the phone is offline or the cancel fails, do not block the wipe and do not pretend it worked: the wipe goes ahead and the sheet's result says plainly that the link may still work until it expires (PROPOSED wording; flag it; at most a line). A phone with no open link behaves exactly as today.
2. The Delete everything sheet already explains what happens; add a line about the open link only when there is one (NO-FRAME; flag it). Update the Privacy page and About text only if one of them says something that is no longer true.
3. Nothing about the link (token, link text, ids) reaches a log, analytics event or crash report. Do not apply any migration or deploy any function; there should be no server change.
4. Tests: an open link is cancelled before the wipe; a used, expired or already cancelled link is not called again; offline or failing cancel still wipes and says so; no link, no change; the other phone's data is not touched (as today); the order of steps; a grep test for logs.
Compare after (rule 10): the Delete everything sheet against its frame with no link: nothing may differ.
tool/check.sh exit 0. Commit: feat(v3): delete everything cancels an open invite link.
````

## V3.11k — Order the "Where the income went" bars by value

````
Do prompt V3.11k from product/PROMPTS-V3-PHASE11.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): the Money frame (486:12083) and the chart inside it (486:12096), and the Income page frame with the same chart. Read first: lib/v3/charts/v3_split_bars.dart (V3SplitBars, V3SplitBarItem), lib/v3/money/v3_money_page.dart (~728, where the items are built: Left, Saved, Others, Loans, Bills), lib/v3/income/v3_income_page.dart (~1079: No job yet, Savings, Spend budget, Loans, Bills), lib/v3/loans/v3_all_loans_page.dart (~866, Loans by kind), lib/v3/gallery/v3_gallery_screen.dart (the gallery sample), and the tests and goldens for them. Say in 5 to 8 lines what you found and your plan before writing code.

Problem (Saba, finding 24): the staircase chart always lists its places in a fixed order (Left, Saved, Others, Loans, Bills) while the figures differ, so a smaller bar can sit above a bigger one. He wants the order to follow the figures only, biggest first.
1. Order by value, descending, top to bottom: the largest amount is the first step, the smallest the last. Nothing else decides the order (no fixed place for Left or any other label). Do it once in the shared chart widget, so Money, Income and every other use agree and cannot drift; the callers keep passing their items in any order.
2. Ties: equal amounts keep the old fixed order (Left, Saved, Others, Loans, Bills, and for Income the order it uses today), so the chart never flickers between two equal figures. A zero amount goes last. If an amount can be negative (an overshoot of the pay plan), say what the chart does today with it and keep that, placing it last. Say what you chose.
3. Everything that depends on the order follows it: the cascading offsets, each step's colour and figure, the hairlines, the caption and label, the screen-reader order (read biggest first, same as the eye) and any legend or list next to the chart. The colours stay attached to their place (Saved is the same colour whether it is first or last).
4. The order updates when the figures change (a month change, an edit, a new spend, a change arriving from the other phone) and the cascade moves with the same calm motion the chart has today; nothing new is animated, and with Reduce Motion it just changes.
5. All loans uses the same widget for "Loans by kind". It follows the same rule so the app agrees with itself (flag it: Saba named Money and Income).
6. Tests: items passed in several orders give the same chart; descending with ties, a zero and a negative; the colours stay with their place; a month change reorders; the screen-reader order; the same result on Money, Income and All loans; goldens for Money and Income with figures that put a different place first, at 393 and 320 wide, and the gallery sample. Update the goldens that change on purpose and say which.
Compare after (rule 10): the Money and Income charts against their frames; only the order may differ from a frame, and say where it does.
tool/check.sh exit 0. Commit: feat(v3): the income chart lists its places biggest first.
````

## V3.11l — Release 3.0.0

````
Do prompt V3.11l from product/PROMPTS-V3-PHASE11.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

No Figma for this prompt. Do not push, merge, tag, force-push, deploy or install anything. Everything in step 4 is written for Saba to run himself.

1. Run the whole test suite and tool/check.sh. Fix what is red. Run the v2 tests: with the v3 flag off, v2 is untouched.
2. A web build check (Saba's closing step, "the Vercel web build check", done here as far as it can be done without deploying): run `flutter build web --release` as vercel.json builds it, and report whether it exits 0, how long it takes and the size of build/web. Search the built files for anything that must never be in a web build (a Supabase service role key, a private key, the encryption key material, any token from the invite link flow) and report what you searched for and found. Say plainly what the web build cannot do or shows differently from the phone (sign-in, files, photos, notifications) so Saba is not surprised. Do not deploy.
3. Release: version 3.0.0+14 in pubspec, `kCoveCurrentAppVersion` set to `3.0.0` and the About display together (the display is `v3`, the same scheme with the beta suffix dropped; tool/check_version.dart must pass; say what the About row reads). Changelog entry "Cove 3.0.0" (Outcome and Under the Hood): the new Cove in one paragraph for people (the new look, Home, Money, Time, More, savings, accounts and cards, papers, mood, the shared Home photos you can reposition, the invite link, privacy and Delete everything) and the technical summary (schema v22, no new migration since beta 1's; the event types added since alpha 1). What still waits: 3.1 and 3.2 are separate updates.
4. A new product/ROLLOUT_V3_0_0.md for Saba, in the order he must do it: Back up now on both phones; adb install -r on both phones (never uninstall; Ancy's phone needs at least 1 GB free outside Cove); any migration or function still to apply or deploy (list each one by file name and say whether it is applied; expected: only the ones he has already done, plus the invite link migration if he has not run it; notify-partner is current unless V3.11i says otherwise); then the end-of-v3 steps as commands to copy, each with what to check afterwards: merge feature/v3 into main and tag v3.0.0; force-push the rewritten history (all branches and tags, including feature/v3; the safety backup 'Claude outputs/backup-pre-rewrite-2026-12-03.git' stays until the check passes; he must not pull from origin before this); check the Vercel web build after the push; restrict the Firebase keys; optionally ask GitHub Support to purge the old commits; delete the backup last. Mark clearly which steps cannot be undone.
5. Append every new "Built without a design" row from V3.11i and V3.11j to build/reports/V3.11_unframed.md and copy their screenshots (393 wide) into review/unframed-screens/phase11/ and its phase11-list.md. Append, do not replace; the folder is local to Saba's Mac and is not committed.
6. Build the release APK and print the install commands; do not install.
7. Report the numbers: files added, tests added, goldens added, check.sh result, web build result and size, APK size change.
tool/check.sh exit 0. Commit: release: v3.0.0.
````

## What comes next
After Saba reviews 3.0.0: trying the invite link with a spare phone, his next handoff with the updated screens (Who pays it on bills, redrawn artwork), the unapplied Supabase migrations, the end-of-v3 steps (force-push the rewritten history, the Vercel web build check, restrict the Firebase keys), and `3.0.0`.

## Findings map
| # | Finding | Prompt |
|---|---|---|
| 17 | Two lines under the menu text in the bar while a page slides | V3.11a |
| 18 | Edit a monthly salary's start date | V3.11c |
| 19 | An edited income disappeared on one phone (data bug) | V3.11b |
| 20 | Delete a monthly income completely | V3.11c |
| 21 | Several Home photos: carousel and gallery | V3.11d, V3.11e |
| 22 | Papers screenshot-proof; animated loader on thumbnails | V3.11f |
| found in V3.11b | Home's idea of "today" never refreshes | V3.11g (first step) |
| 23 | Move a Home photo inside its crop (head cut off) | V3.11i |
| deferred 5 Dec | Delete everything cancels an open invite link | V3.11j |
| 24 | Where the income went: bars ordered by value, biggest first | V3.11k |
| closing | Web build check, version 3.0.0, the end-of-v3 steps for Saba | V3.11l |
