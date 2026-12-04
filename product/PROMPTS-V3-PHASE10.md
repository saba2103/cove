# Cove v3 — Phase 10 (Review fixes after beta 1): prompts for Antigravity

*5 Dec 2026.* Design source: Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove" (`437:33077`), final. Findings list: `claude/cove-v3-review-findings.md` (in the Cove project), from Saba testing `3.0.0-beta.1+11` on both phones on 4 Dec 2026. Phases 0 to 9 are done; Phase 9 is `3.0.0-beta.1+11`, schema v21.

**Read first, every prompt.** Rules 1 to 11, "Reference values read from Figma", the decisions list and the "Version" section at the top of `product/PROMPTS-V3-PHASE0-1.md` apply to every prompt here, unchanged. That includes LOOK FIRST (rule 9), COMPARE AFTER (rule 10) and the report file with its four header lines (rule 11). The Phase 2 to 9 decisions still stand (light only, "home" never "The Nest", the banned words "overdue", "kept" (except the exact allowed string), "fixed costs", "went out", "came in", hidden-until-its-phase, never apply anything to live Supabase).

**Screens with no design (Saba's standing request, 3 Dec 2026).** Any screen, sheet, state, confirmation, empty state, toast or wording that you build without a Figma frame must be flagged for his review, every time. Put a `// NO-FRAME: <what it is>` comment on the entry widget, end that prompt's report with a section "Built without a design" (name, where it opens, built from, what to check, wording Ancy confirms), and the release prompt collects them into `build/reports/V3.10_unframed.md`.

**This phase has no new design.** It fixes and finishes what Saba found while using beta 1. Where a prompt changes a rule Saba has not seen in a frame, it says **PROPOSED**: build it as written, flag it, and make it easy to remove. Do not touch the artwork (Saba redraws it later) and do not build "Who pays it" on bills: both come with his next handoff.

## What Phase 10 builds (Saba's 16 findings)
1. One bottom bar at all times, and the status bar area in the screen's own colour (findings 1, 3).
2. Back button, missing arrows and the Left to pay tap on the Money pages (2, 5, 7).
3. Salary timing: "paid for the same month / the month after" (4). Schema v22.
4. The Home photo shared between both phones (8).
5. Edit and Delete for SIPs and investments (9).
6. Photo previews: Mood photo full screen, paper preview on its page (10, 13).
7. Categories: remove and rename, and the tap counter toast for the way back to v2 (11, 12, 14).
8. An invite link next to the code (15).
9. Strip the metadata from the 23 illustration files (16), hardening and the release `3.0.0-beta.2`.

## What exists today (read before you plan)
- Version `3.0.0-beta.1+11`, schema v21 (`currentSchemaVersion` in `lib/sync/db/app_database.dart`, snapshots in `drift_schemas/`). Unapplied Supabase migrations: budget-month, income, reports, commitments, accounts, savings, time, more (all only create one index and set a column comment); the relay works without them. `public.home_events.event_type` is plain text, so an older phone ignores event types it does not know.
- The shell is `lib/v3/shell/v3_shell.dart`: it draws one `V3Nav` over the active page. **30 files build their own `V3Nav(`** inside pushed pages (loans, savings, accounts, spends, bills, income, mood, to-do, documents and more). Profile is pushed with `CupertinoPageRoute` (`V3ProfilePage.push`), Habits with `V3HabitsPage.push`. While such a route slides, the shell's bar underneath and the page's own bar are both visible: that is the double bar Saba sees.
- Status bar: `lib/core/theme/cove_theme.dart` (`overlayStyleFor`), `lib/core/widgets/cove_page_header.dart` and an `AnnotatedRegion` in `lib/main.dart:280` set the icon colours; nothing gives the area behind the bar a background, so scrolled content shows through it.
- `V3BillsPage` (`lib/v3/bills/v3_bills_page.dart`) has the back button (`_V3BillsBackButton`, a 44 by 44 target with `V3IconKey.chevronLeft`, `onBack: Navigator.maybePop`, header row left, Add at right). Bills, Loans and Savings are pushed from `lib/features/app_shell.dart:490-508` and from `lib/v3/home/v3_home_actions.dart`. Spends and Income live inside Money in the shell. `grep onBack` finds no back handler in the Spends, Loans, Savings or Income page headers.
- Income: `LocalIncomes` (`lib/sync/db/app_database.dart:654`) has `kind` (`monthly` | `one_time`), `dayOfMonth` (1 to 31, 31 means the last day), `startsOn`, `stoppedOn`, `receivedOn`, `markedHow`, `accountRef`, `goalRef`. Payday maths is in `lib/v3/income/income_data.dart`. Money's income and left, the pay allocations, the payday reminder (`lib/v3/home/v3_home_payday_reminder.dart`), reports and Fill the gaps all read it.
- Home photo: `lib/v3/home/v3_home_photo_controller.dart`, `photo_widget.dart`, `lib/core/storage/app_file_stores.dart`, `lib/features/profile/delete_data_dialog.dart`. Today it stays on the phone that set it.
- Savings edit sheets exist (`lib/v3/savings/v3_saving_sheets.dart`: Edit SIP, Edit saving, Delete; `v3_saving_pickers.dart`: Stop this SIP) but Saba cannot reach them for the SIPs and investments he added from Savings.
- Mood: `lib/v3/more/mood/v3_mood_page.dart` (`photoKey`, `photoAttachmentKey`). Photos are encrypted on the phone since V3.9e. Papers: `lib/v3/documents/v3_paper_page.dart`, `paper_media.dart`, `paper_file_store.dart`, `paper_crypto.dart`.
- Categories: `lib/v3/more/profile/v3_categories_page.dart` (one list: add, hide, reorder; the eight v3 first). Spends and bills store a category as text (`TextColumn category`); check each table. The way back to v2: `lib/v3/more/profile/v3_old_cove_switch.dart`, `tapsNeeded = 7`.
- Joining: `lib/v3/joining/` (`v3_invite_screen.dart`, `v3_join_screen.dart`, `v3_joined_screen.dart`). Codes last 10 minutes; there is no join link.
- `assets/v3/illustrations/*.svg` each carries a content-credential metadata block (about 7.7 KB; 53 KB in the APK).

## Decisions for this phase
Decided by Saba on 4 and 5 Dec 2026:
- **Back button** is at the top left, as on Bills.
- **Salary wording** "paid for the same month / the month after" is fine. Existing salaries keep today's behaviour.
- **Home photo** syncs between the two phones (encrypted, about 1,000 px, last change wins).
- **Categories:** remove and rename for every category except the eight v3 ones, which stay hide-only for now.
- **Paper preview:** PDFs get a card; a first-page preview only if a renderer is already in the app.
- **Invite link:** build it, and keep the code and QR as they are (the code helps when signing in on a laptop or another device).
- **SVG metadata:** strip it; nothing visible changes.
- **Not in this phase:** "Who pays it" on bills, redrawn artwork, Mood sharing.
- **Version:** Phase 10 ends as `3.0.0-beta.2+12` (display `v3-beta.2`), schema v22. Never apply migrations to live Supabase; the v3 flag gates everything; with it off, v2 is untouched.

---

## V3.10a — One bottom bar, and the status bar area

````
Do prompt V3.10a from product/PROMPTS-V3-PHASE10.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): the Profile and settings frames and the Habits frames in docs/figma-v3/ (the bar at the bottom of each), and the bottom bar of Home, Money, Time and More next to your screenshots. Read: lib/v3/shell/v3_shell.dart, lib/v3/shell/v3_nav.dart, every file that builds `V3Nav(` (grep), the push helpers (`V3ProfilePage.push`, `V3HabitsPage.push`, `V3BillsPage.push` and the other `push` and `PageRouteBuilder` routes), lib/core/theme/cove_theme.dart, lib/core/widgets/cove_page_header.dart and lib/main.dart around line 280.

Problem 1 (Saba, finding 1): the bottom bar shows twice while Profile slides in and out, and again on Habits. Cause to confirm: a pushed page draws its own V3Nav while the shell's bar is still visible under the route.
1. Reproduce it in a widget test first: push each kind of page over the shell, pump to the middle of the transition, and count the bars that are visible. List every pushed page and route type in the report (the 30 files), and say which ones show two bars today.
2. Fix it app-wide with one approach, not 30 patches: exactly one bar is visible on every frame of every push, pop and swipe-back, for every pushed page, celebration and sheet route; the bar does not slide, flash or jump; its selected place is right on every page (a page opened from Home, Money, Time or More keeps that place selected, as today); tapping a place from a pushed page still pops to that place; the hasBottomNav false pages (opened from Home with no bar) are unchanged. Keep the accessibility order (the bar is last in reading order, announced once). Pick the approach that touches the fewest pages and say why (for example the shell owns the bar and pushed routes are told not to draw their own, or the bar sits above the Navigator); do not add a second bar-hiding flag per page.
3. A guard test so it cannot come back: every route pushed from lib/v3 is covered by a test that never sees two bars at once (a list of the pushed pages that the test must keep in step with grep; fail with the page name).
4. Reduce Motion and the Cupertino swipe-back still work. Check the Profile, Habits, Loans, Savings, Accounts and the celebration pages by name.

Problem 2 (finding 3): page content shows behind the phone's status bar when a page is scrolled. Give the area behind the status bar the screen's own background colour.
5. One shared mechanism (a widget or a wrapper in the v3 scaffold that fills the status bar inset with the page's background and sits above the scrolling content), not a colour per page. It follows each screen's own background (the grey canvas on most pages, the celebration and Joining screens' own colours), so find every v3 page and sheet background and say which colour each uses. Icon colours stay dark on light, as today. Content must scroll under it without showing, and the page header must not move.
6. Check: every top-level page and every pushed page, the full-screen sheets, Joining, the celebrations, Day one pages, and with a display cutout (a 24, 40 and 0 dp top inset). Widget tests with a scrolled list under a top inset of 40 dp: the strip at the top is the background colour. Goldens for Home, Money, Spends, Loans and Profile scrolled at 393 wide.
Compare after (rule 10): each of those pages against its frame's top edge; list differences.
tool/check.sh exit 0. Commit: fix(v3): one bottom bar and status bar background.
````

## V3.10b — Money pages: back button, arrows, Left to pay

````
Do prompt V3.10b from product/PROMPTS-V3-PHASE10.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): the Bills frames (the back button in the header), then the frames for Spends, Income, Loans and Savings in docs/figma-v3/ and the Loans overview frame with the Left to pay widget. Read: lib/v3/bills/v3_bills_page.dart (`_V3BillsBackButton`), lib/v3/spends/v3_spends_page.dart, lib/v3/income/v3_income_page.dart, lib/v3/loans/v3_loans_page.dart, lib/v3/savings/v3_savings_page.dart, lib/v3/money/v3_money_page.dart, how each is opened (lib/features/app_shell.dart around line 490, lib/v3/home/v3_home_actions.dart).

1. Back button (finding 2). Bills has a back button at the top left. Spends, Loans and Savings sit in the same place in the hierarchy (inside Money) and have none. First say how each of Spends, Income, Loans, Savings, Accounts and cards, and any other page one level under Money, is opened (pushed route or inside the shell) and whether it has a back control. Then give every one of them the same back button as Bills: one shared widget (move `_V3BillsBackButton` into a shared file and use it in all), same position, 44 by 44 target, label "Back", the same chevron. It returns to where the user came from: to Money when opened from Money, to Home when opened from a Home widget, as a pushed route does today. For a page that lives inside the shell (Spends, Income), find out what "back" means there (the Money overview) and make the button do that, without breaking the bottom bar or the Spends tabs. Do not add a button on a page that has none in its frame and is not under Money. List every page changed.
2. Missing arrows (finding 5). Saba sees buttons and rows whose label should have an arrow at the right (the frame's "→" or chevron) and does not. Audit the whole v3 app against the frames in docs/figma-v3/: for every button, link and row in a frame that has an arrow or chevron at the right, check the built widget has it, with the same icon, size, colour and gap. Do it page by page and write the audit as a table in build/reports/V3.10b_arrows.md (page, element, frame, had arrow, fixed). Fix every one that is missing, using the shared icon (V3IconKey), not a text arrow character. Check the arrow does not change the tap target or push the label off at 200 percent text and 320 wide. Do not add an arrow where the frame has none.
3. Left to pay (finding 7). On the Loans overview the Left to pay widget has a small "All loans" link. Make the whole widget open All loans: the whole card is the tap target with a pressed state like the other tappable cards, one focus stop for the screen reader ("Left to pay, <amount>. Opens all loans."), and the small link stays visible as the cue but is no longer a separate target. Nothing else on the widget changes. Check the same pattern elsewhere in the app: any other widget with a small link that the frame shows as a whole card; list each, fix the ones in Loans, Bills, Savings and Money, and list the rest.
Tests: the back button on each page (pops, label, size), the arrow audit as a test that checks the keys listed in the table, the widget tap and its semantics, 200 percent text and 320 wide for each changed header. Goldens for the headers of Spends, Loans and Savings at 393 wide.
Compare after (rule 10): every changed page against its frame.
tool/check.sh exit 0. Commit: fix(v3): back button, arrows and Left to pay tap.
````

## V3.10c — Salary timing: paid for the same month or the month after

````
Do prompt V3.10c from product/PROMPTS-V3-PHASE10.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): the Income frames (Income page, the Add and Edit income sheet, Give it a job) in docs/figma-v3/ and the Money overview. Read first: lib/v3/income/income_data.dart, lib/v3/income/ (all), lib/v3/money/money_maths.dart and money_providers.dart, lib/v3/home/v3_home_payday_reminder.dart, lib/v3/reports/ (the monthly report and next-month suggestion), lib/v3/budgets or wherever month budget totals are computed, the Fill the gaps source, the pay allocation code (`Give it a job`, schema v16), how V3.3a and V3.5a added a column, its outbox events, backup and restore and migration tests. Say in 8 to 12 lines what you found and which places read "income for a month", before writing code.

Problem (Saba, finding 4): salary for a month usually arrives in the last week of the month before. With a pay day of 28 (or 30), the 28 Nov credit is December's salary, yet on 5 Dec Cove shows December income as 0 because it waits for 28 Dec. The pay day stays the day the money arrives; what changes is which month's budget it belongs to.
1. Data: a new field on a monthly income, `paidFor`, with two values: `same_month` (default; the money counts for the month it arrives in, exactly as today) and `next_month` (the money that arrives on the pay day of month M counts for month M+1). Schema v22: add the column with default `same_month`, the migration, the Drift snapshot, backup and restore (older backups restore with the default), the outbox event field and the applied-events path so it syncs; a v21 phone receiving the field must not crash and keeps its old behaviour (test it, as in the earlier schema prompts). Existing salaries keep today's behaviour on every phone. One-time incomes always count for the month they arrive in (no option).
2. The option in the UI: on the Add and Edit income sheet for a monthly income, beside the pay day, a row "Paid for" with two choices: "The same month" and "The month after" (Saba's wording "paid for the same month / the month after" is fine). A short helper line under it, for example "Pay day 28 Nov, paid for December." that updates as the pay day and choice change. There is no frame for this row: build it from the sheet pattern, flag it, and flag the wording for Ancy. The Income page shows the setting where it shows the pay day (a small line, for example "Paid for the month after"). Stopping, resuming and the last-day rule (31) still work.
3. One function decides "which month does this income count for" and every place calls it: Income page and its month figures, Money's income and left, the Home headline and widgets that read income, "Give it a job" (the allocation for month M uses the salary that counts for M, even though it arrived in M-1; the reminder still fires on the credit date), the payday reminder (still on the day the money arrives; its wording says which month it is for when `next_month`), the monthly report and the next-month suggestion, Fill the gaps, budget month totals, savings "Saved from pay", loan and bill "covered by income" lines, Export. Search for every reader of income by month and list them in the report (file, what changed). The credit date and receivedOn are unchanged, so the account and bank pages still show the money on the day it arrived.
4. Edge cases to decide and test: a salary that starts or stops mid-way (startsOn and stoppedOn compare on the credit date; the month it counts for follows the rule); changing the option later (past months do not change: say how, for example by an effective-from date like the existing salary changes, and say what you chose); the year boundary (a December credit counts for January); a month with no credit yet shows what is due ("due 28 Nov" style wording only if the frames already have such a line, otherwise nothing new); a salary marked received early or late; the 31 (last day) rule.
5. Tests with real dates: pay day 28, `next_month`: on 5 Dec the December income is the 28 Nov salary; on 28 Dec it is still that salary (the 28 Dec credit counts for January); January shows the 28 Dec salary; with `same_month` nothing changes from today (run the existing income tests unchanged); the two-phone sync round trip including a v21 receiver; backup and restore; allocations and reminders; the monthly report for a month that counts a previous-month credit; a golden of the sheet with the new row at 320, 393 and 840 wide; 200 percent text; screen reader reads the row as one control.
6. Safety: a copy of a realistic v21 database upgrades with every income `same_month` and every number on Income, Money, reports and Home identical before and after (write that as a test). Write nothing to the live Supabase project; list any migration file and say it is not applied.
Compare after (rule 10): the Income sheet and Income page against their frames; list differences and the new row as unframed.
tool/check.sh exit 0. Commit: feat(v3): salary paid for this month or next.
````

## V3.10d — The Home photo belongs to the home

````
Do prompt V3.10d from product/PROMPTS-V3-PHASE10.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): the Home frames with the photo widget ("the two of you") and the Profile and Privacy frames. Read first: lib/v3/home/v3_home_photo_controller.dart, lib/v3/home/widgets/photo_widget.dart, lib/v3/home/v3_home_data.dart, lib/core/storage/app_file_stores.dart, lib/features/profile/delete_data_dialog.dart, how goal photos and paper files are stored and encrypted, how the outbox sends events and the relay's size limits (supabase/ and the sync code), how a home-wide setting travels today. Say in 8 to 12 lines what you found, the size of an event the relay can take, and your plan, before writing code.

Problem (Saba, finding 8): the photo of the two of you on Home is for the home. Whoever changes it, the other phone shows it too. Today it stays on the phone that set it.
1. Behaviour (decided by Saba): when either of you sets or changes the Home photo, the other phone shows the same photo. The last change wins. Removing the photo removes it on both phones. Until the other phone has it, that phone shows what it shows today (its own photo or the empty state); never a broken image.
2. What leaves the phone: shrink the picture first (longest side about 1,000 px, JPEG, quality chosen so the file is as small as is still sharp on a 393 wide phone at 3x; report the byte size you get on three test photos), strip all metadata (location, camera, time) before it is sent, encrypt it the way other private content is encrypted before it reaches the relay (the relay stays zero-knowledge and must see no plain picture), and send it as a new event type `home_photo_set` (and `home_photo_removed`) with the photo's id and updatedAt. If one event cannot carry it within the relay's row limit, split it into numbered chunk events that are reassembled by photo id, and say so. Do not add a Supabase Storage bucket or any other new server piece. A v21 phone ignores the new types (test it).
3. The receiving phone: decrypts, stores it in its own app file store (encrypted at rest like other photos), shows it on Home and wherever the Home photo shows, and replaces the old file. A partly received photo is never shown. A stale event (older than what the phone has) is ignored. Two phones changing it at the same time: the later updatedAt wins on both.
4. Privacy: update the Privacy page, the About text and the Delete everything sheet so none of them says the Home photo stays on the phone (find every such line by grep; list them with before and after, flag the new wording for Ancy). Delete everything wipes the photo on this phone and does not ask the other phone to delete theirs (say so on the sheet if the sheet already explains what happens to the other phone). Backup and restore include it as before. No picture or file name reaches a log, analytics event or crash report (extend the grep test).
5. The notification: none. (A Home photo change does not notify.)
6. Tests: set on A shows on B; change; remove; last change wins; stale ignored; a v21 receiver ignores the types; chunked path if used; metadata stripped (a photo with EXIF location comes out with none); encrypted on the wire (the stored event body contains no JPEG header); Delete everything wipes it; backup and restore. Goldens of Home with a shared photo at 393 and 320 wide.
Compare after (rule 10): Home against its frames with and without a photo.
tool/check.sh exit 0. Commit: feat(v3): the home photo is shared between both phones.
````

## V3.10e — Edit and delete SIPs and investments

````
Do prompt V3.10e from product/PROMPTS-V3-PHASE10.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): the Savings frames (the Savings page, the kind pages, the SIP and one-time rows, the bank account page's auto-debits) in docs/figma-v3/ and build/reports/V3.6c.md. Read: lib/v3/savings/v3_saving_sheets.dart (Edit SIP, Edit saving, Delete), v3_saving_pickers.dart (Stop this SIP), v3_savings_page.dart, v3_savings_page_sections.dart, v3_saving_kind_page.dart, v3_saving_detail_widgets.dart, v3_update_values_sheet.dart, the Phase 6 reports.

Problem (Saba, finding 9): SIPs and investments he added from Savings can be added but not edited or deleted. V3.6c built an Edit SIP, Edit saving and Delete flow, so first find out exactly why Saba cannot reach it on the phone.
1. On the beta 1 build's code, list every place a SIP, a one-time saving and an investment (portfolio holding, fund or any kind the Savings page lists) shows as a row or card: the Savings page sections, each kind page, Goal pages, the bank page, Home, History. For each, say what a tap does today and whether Edit and Delete are reachable. Reproduce the missing path in a widget test (add a SIP and a one-time investment through the Add flow, then try to reach Edit and Delete from every place that lists them).
2. Fix it so that every row that shows a SIP or an investment opens the same detail: a tap opens its sheet (name, amount, day, kind, who puts in, account, ends, reminder, worth now where it has one) with Edit and Delete, like the bill and loan sheets. Edit opens the existing Edit SIP or Edit saving sheet (every field of the Add sheet is editable: amount, day, kind, account, ends); Save changes updates it everywhere (totals on Savings, Money's Saved so far, the bank page's auto-debits, Home, reminders, goals it feeds) and syncs like other saving edits. Delete uses the rule 6 confirm and an Undo toast; "Stop this SIP" stays for a SIP that should end but keep its history. Deleting a SIP does not delete what it has already put in: say what happens to its past put-ins and to a goal it feeds (the money stays in Savings, as the Close this goal sheet says) and test it.
3. Anything built from a pattern here (a missing detail sheet, a missing confirm wording) is flagged unframed, with the wording for Ancy.
4. Tests: edit each field and see every total and the bank page update; delete and Undo; delete a SIP that feeds a goal; delete one with put-ins; the two-phone sync round trip for edit and delete; a v21 receiver; 200 percent text; screen reader order. Goldens of the detail at 320, 393 and 840 wide.
Compare after (rule 10): the Savings pages against their frames.
tool/check.sh exit 0. Commit: fix(v3): edit and delete SIPs and investments.
````

## V3.10f — Photo previews: Mood and papers

````
Do prompt V3.10f from product/PROMPTS-V3-PHASE10.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): the Mood frames (the entry with a photo, Mood insights) and the Documents frames (a paper's page, Add a paper) in docs/figma-v3/. Read: lib/v3/more/mood/v3_mood_page.dart and mood_data.dart (the photo attachment), lib/v3/documents/v3_paper_page.dart, paper_media.dart, paper_file_store.dart, paper_crypto.dart, documents_copy.dart, and pubspec.yaml (which PDF and image packages exist).

1. Mood photo full screen (finding 10). Tapping the uploaded photo on a Mood entry opens it full screen: black or the page's dark scrim, the picture fitted to the screen, pinch to zoom and pan, double tap to zoom, a close button at the top left (the shared back pattern) and swipe down to close, the system back works. The photo is decrypted in memory only (it stays encrypted on disk); nothing is written to a temporary file; the screen is not shareable by default (no share button). It also opens from Ancy's shared view where a shared entry has a photo, if the photo is on that phone (it never leaves the phone it was added on, so on the other phone there is no photo and nothing to open: keep today's behaviour there). Reduce Motion, screen reader ("Photo, full screen. Close."), 200 percent text. There is no frame for this screen: build it, flag it.
2. Paper preview inline (finding 13). On a paper's page the file area today shows an empty dashed box with "tap to open"; a tap loads the image full screen. Show the preview on the page itself. A photo paper: decrypt in memory and show the image in the file area, fitted, rounded like other cards, tap for the full-screen viewer (the same viewer as item 1, with the paper's name as its title); several pages: a swipe strip with a page count and dots; a loading state while it decrypts and an error state ("Can't open this file" with the existing retry) for a failed decrypt. A PDF: a card with the file name, number of pages and size, and a first-page preview only if a PDF renderer is already in the app (check pubspec; do not add a package without saying so in the report and in NOTES); with no renderer, the card alone, and a tap opens it as it does today. On Ancy's phone a paper whose file is on Saba's phone keeps the line "The file is on Saba's phone." and no box. A paper with no file keeps the empty state. The lock gate (screen lock) still protects every file view: the preview appears only after the gate, and not in the app switcher thumbnail (keep whatever protection papers have today; say what it is).
3. Memory and speed: decode at the size needed (not the full 12 MP picture); release it when leaving the page; a paper with 10 pages scrolls smoothly. Report a before and after of the decoded size.
4. Privacy: no file name, picture or text reaches a log, analytics event or crash report (extend the grep tests).
Tests: tap opens the viewer on both; zoom and close; a multi-page strip; the PDF card with and without a renderer (inject a fake); the other-phone line; the lock gate; the failed-decrypt state; screen reader and 200 percent. Goldens of the paper page with a photo, a PDF card and the other-phone state at 393 and 320 wide.
Compare after (rule 10): the paper page against its frame.
tool/check.sh exit 0. Commit: feat(v3): photo previews for Mood and papers.
````

## V3.10g — Categories: remove and rename, and the tap counter

````
Do prompt V3.10g from product/PROMPTS-V3-PHASE10.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): the Profile and settings frames and build/reports/V3.9g.md with its screenshots (the Categories page, the New category sheet). Read: lib/v3/more/profile/v3_categories_page.dart and its data source (the one list every picker reads), every table with a `category` column (`grep -n "category" lib/sync/db/app_database.dart`: spends, bills, income, budgets and any other), how a custom category and a hidden one are stored, what syncs and what stays on this phone, lib/v3/more/profile/v3_old_cove_switch.dart.

Part 1: remove and rename a category (Saba, findings 12 and 14). Today the Categories page can add, hide and reorder; it cannot remove or rename. The eight v3 categories stay as they are (hide only: no remove, no rename). Every other category (the ones Saba added, and ones that came from old data such as Entertainment, Shopping and General if they are still listed) can be removed and renamed.
1. First report, in the NOTES and at the top of the report file: how each table stores a category (the name as text, or an id), and whether categories sync between the phones today. Everything below depends on this; say what you chose and why.
2. Remove (PROPOSED, accepted by Saba). A category with no spends, bills or other records: removed at once, with an Undo toast; its budget rows go with it. A category that has records: first a sheet "Where should these go?" listing how many records use it (spends, bills, and so on) and a list of the other categories to move them to (never the one being removed), a primary button "Move and remove" and "Cancel"; on confirm all records move to the chosen category, the category and its budget rows are removed, one Undo toast puts everything back (the category, its budget rows and each moved record's old category). Moving a spend's category does not change its date, amount or who paid. The budget rows of the removed category go (say what happens to a budget amount: it is not added to the destination's budget unless there is a frame or rule saying so; leave the destination as it is and list this as a choice for Saba).
3. Rename (PROPOSED, accepted by Saba). A row action "Rename" opens a small sheet with the name field. All spends, bills, budgets, filters and Export follow the new name. A name that matches another category, ignoring case and spaces, is refused with a plain line ("That category already exists", as the New category sheet says). An empty name is refused. Undo restores the old name everywhere. If records store the name as text: rewrite them carefully in one transaction, with a test that no spend, bill or budget loses its category, and that the other phone ends up with the same name for the same records. If they store an id: only the display name changes.
4. Two phones: if categories and category text on records sync today, a remove, a move and a rename must reach the other phone and leave both phones identical (a two-phone test with the full flow); a v21 phone must not crash or lose a record when it receives them (test). If categories stay on this phone today, say so on the page ("These choices stay on this phone." is already there) and make sure a rename or a move on this phone does not leave the other phone showing records under a category that no longer exists: if records do sync with their category text, that case needs the sync above, so build it and say so.
5. Where it shows: every place a category list appears (Add a spend, Edit spend, Filter, Budget setup, Bills, Income if it uses them) updates at once; the Categories page rows get a clear way to rename and remove (a row menu or swipe, follow the existing row pattern; the screen reader gets named actions "Rename <name>", "Remove <name>"). The eight v3 rows show no such actions. A hidden category can also be renamed or removed.
6. Wording, toasts and the Where should these go sheet have no frame: build from the rule 6 sheet pattern, flag everything and the wording for Ancy. Banned words stay banned.

Part 2: the tap counter (finding 11). Tapping the version tag on About seven times asks "Use the old Cove on this phone" but gives no feedback. Add a counter toast like Android's build-number tap: the first taps do nothing visible; from the third tap a small toast says how many taps are left (for example "4 more taps to use the old Cove", counting down, "1 more tap" in the singular); the toast updates in place and does not stack; the count resets after a few seconds without a tap; the seventh tap opens the confirm as today. Screen reader: announce nothing before the confirm (it is a hidden switch), and the toast is not announced. Reduce Motion respected. Flag the wording for Ancy. Nothing else about the switch changes.

Tests: remove with and without records, the Where should these go sheet, Undo (including moved records), rename (clash ignoring case, empty, Undo, records follow), the eight v3 rows have no actions, every picker updates, the two-phone flows and a v21 receiver, the tap counter (counts, in-place update, reset after the pause, opens on 7), 200 percent text, screen reader. Goldens of the Categories page with the row actions, the Where should these go sheet and the Rename sheet at 393 and 320 wide.
Compare after (rule 10): the Categories page against its screenshots from V3.9g.
tool/check.sh exit 0. Commit: feat(v3): remove and rename categories, tap counter.
````

## V3.10h — An invite link next to the code

````
Do prompt V3.10h from product/PROMPTS-V3-PHASE10.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): the Joining frames: the invite screen (486:35379, it shows "Share the link", "Copy link" and a line about how long the link works and that it works once), the screen on Ancy's phone (486:35448), "Ancy is in" (486:35512), and the first-open screen (486:35319) in docs/figma-v3/ next to build/compare screenshots of V3.8k. Read first: lib/v3/joining/ (all), the existing code and QR join flow (how a home is created, how a code is minted, how long it lives, how Ancy's phone redeems it), the pairing and sign-in code outside lib/v3 that it calls, the Supabase functions and tables involved (supabase/), the Android manifest and any deep link or app link setup, the web build (`lib/` web entry and the Vercel deployment), and build/reports/V3.8k.md. Say in 10 to 14 lines how a code works today and how the link will fit, before writing code.

Problem (Saba, finding 15 and decision d27): the Invite frame promises a share link that works 7 days and once; Cove has only a code that lasts 10 minutes (V3.8k built the code and left out the lines about a link). Saba wants the link as well as the code, and wants the code kept as it is: the code is what helps when signing in on a laptop or another device. Build the link. Do not remove or change the code, the QR, their expiry or any existing error state.
1. The link: a one-time join link, valid for 7 days, created from the invite screen next to the code and QR ("Share the link", "Copy link", the frame's own lines; build the text the frame shows, and make it true). It joins like the code does: whoever opens it, on the phone that has Cove installed, lands on the join screen with the invite recognised and finishes joining exactly as with a code (two-word check or whatever the code flow asks for; keep every security step the code flow has, including any check Saba does on his phone). Once used it is spent: a second open says it was already used. After 7 days it is expired. Saba can cancel an unused link (and creating a new one ends the old one, say which you chose). The link carries only an unguessable token, nothing about the home or the people; the server learns no more than it learns from a code today (the relay stays zero-knowledge: say exactly what the link's token lets the server see).
2. How the link opens the app. Choose the smallest thing that works and say why: an Android app link or a custom scheme registered in the manifest, a landing page on the web build for phones without Cove (with a plain "Get Cove" line, no store link unless one already exists in the repo) and for a laptop. Say what happens when the link is opened on a laptop or a phone without Cove, and what the code is for in that case (typing the code into the web or desktop sign-in). Do not add a new server piece beyond what the code flow already uses without saying so; if the redeem step needs a new table or function, write the migration file and the function, do not apply or deploy them, and list them for Saba.
3. Every state has a screen: link valid, used, expired, cancelled, no connection, opened on a phone that already belongs to a home (does not overwrite it; says so plainly), opened while signed out. Restyle each in the Joining pattern; the ones without a frame are flagged unframed, with the wording for Ancy.
4. Update the invite screen's lines so they are true: the code lasts 10 minutes; the link works 7 days and once. Make sure no other screen, the Privacy page or the About text claims otherwise (grep).
5. Tests: create and open a link end to end on two in-memory homes; used twice; expired (fake the clock); cancelled; a new link ends the old one (if chosen); the token is unguessable and not stored in plain on the server side if the code flow hashes codes; the code flow unchanged (run the V3.8k tests unchanged); every error state; no token or link reaches a log, analytics event or crash report (extend the grep test); 200 percent text; screen reader. Goldens of the invite screen with the link, and the link states, at 393 and 320 wide.
Compare after (rule 10): the invite screen and the three Joining frames against your screenshots.
tool/check.sh exit 0. Commit: feat(v3): invite link next to the code.
````

## V3.10i — Strip the SVG metadata, and Phase 10 hardening

````
Do prompt V3.10i from product/PROMPTS-V3-PHASE10.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): every screen changed in this phase next to its frame (the Money pages' headers, the Income sheet, Home with a photo, the Savings detail, the paper page, the Categories page and its sheets, the Invite and link states).

1. Strip the content-credential metadata from the 23 files in assets/v3/illustrations/ (finding 16, decided by Saba). Each file carries a block of about 7.7 KB (look for `c2pa`, `jumd` or an embedded metadata element) that the app ignores but logs one line per parse. Remove only that block, nothing else: before and after, render every file at 140 and 200 with flutter_svg and compare pixel for pixel (a test that fails on any difference), report the size of each file before and after and the APK size change, and make sure no log line about it remains. Keep the V3.9a guard tests (every name has a file, every file is used).
2. Compare every changed screen with its frame (rule 10). Fix every difference that is not a decision; list the rest in build/reports/V3.10i_compare.md.
3. Accessibility: screen reader names and order on every new screen, sheet and row (back button, the Left to pay card, the Paid for row, the SIP detail, the photo viewers, the category actions, the invite link states); text at 200 percent and 320 by 568 on every changed screen (nothing clipped, the primary button reachable); tap targets 44 by 44; reduce motion; no colour-only meaning. Add the new screens to the contrast and text-scale tests.
4. Tone and privacy: grep tests that no new string contains "overdue", "kept" (except the exact allowed string), "fixed costs", "went out", "came in" or "The Nest"; that no photo, paper, mood, link, token or salary figure reaches a log, analytics event or crash report; that the Privacy page, About text and Delete everything sheet say what is now true about the Home photo and the invite link; list every new string flagged "Ancy confirms wording" in build/reports/V3.10i_wording.md.
5. Data safety: a copy of a realistic v21 database (hundreds of spends, bills, loans, income, SIPs, papers, Mood entries with photos, custom categories) upgrades to v22 with nothing lost and every figure on Income, Money, Reports and Home identical; v15 to v21 backups restore on v22; a v22 backup on a v21 build says what happens; a v21 phone and a v22 phone exchanging events (salary field, Home photo, category rename and remove, SIP edit and delete, invite link) do not crash and do not lose a spend, bill, loan, income or saving. Write nothing to the live Supabase project; list every new migration file and function and say it is not applied.
6. Performance: Home with the shared photo, the Categories page with 40 categories, the paper page with a 10 page file, Spends and Loans with the back button and status bar cover, scrolling and the page push, on the V3.1g-fix benchmark; report frame times. If no device is safely available, say so plainly, run the desktop figure labelled as such, and never run flutter drive against Saba's phone without --keep-app-running (an uninstall would wipe his data).
7. Run the whole test suite and fix what is red. Run the v2 tests: with the v3 flag off, v2 is untouched.
tool/check.sh exit 0. Commit: test(v3): phase 10 hardening.
````

## V3.10j — Phase 10 release: beta 2

````
Do prompt V3.10j from product/PROMPTS-V3-PHASE10.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

No Figma for this prompt.

1. Run the whole test suite and tool/check.sh. Fix what is red.
2. A real-data check: open a copy of a v21 database with real v2 and v3 data, upgrade it to v22 and confirm nothing is lost; the Home photo, a salary with `next_month`, a renamed and a removed category, an edited SIP and a paper preview all work on the copy.
3. Release: version 3.0.0-beta.2+12 in pubspec, kCoveCurrentAppVersion and the About display (`v3-beta.2`) together (tool/check_version.dart must pass). Changelog entry (Outcome and Under the Hood): one bottom bar and the status bar area, the back button on the Money pages, the missing arrows, Left to pay, salary paid for the same month or the month after, the shared Home photo, edit and delete for SIPs and investments, the Mood and paper previews, remove and rename categories, the tap counter, the invite link next to the code, the leaner illustration files; schema v22; what still waits (Who pays it on bills, redrawn artwork, Mood sharing, the end of v3).
4. A new product/ROLLOUT_V3_BETA2.md for Saba: Back up now on both phones, adb install -r (never uninstall), what to try (watch the bottom bar while opening Profile, Habits, Loans and Savings; scroll a long page under the status bar; the back button on Spends, Loans, Savings and Income; the arrows; tap the Left to pay card; set a salary to "paid for the month after" and read Income, Money and the report; change the Home photo on one phone and look at the other; edit and delete a SIP and an investment; open a Mood photo and a paper's preview; rename and remove a category with and without spends; tap the version tag and read the counter; make an invite link, open it on Ancy's phone, open it twice, and use the code as before), what still looks v2, the migrations still unapplied (the eight from beta 1, plus any new one from this phase), any function to deploy (notify-partner, and any new function from V3.10h) with the new event types, and the files build/reports/V3.10_unframed.md and build/reports/V3.10i_wording.md.
5. Collect every "Built without a design" section from the Phase 10 reports and every NO-FRAME comment added in Phase 10 into build/reports/V3.10_unframed.md (one row per screen: name, where it opens, built from, screenshot at 393 wide in build/compare/V3.10j/unframed/, what to check). A NO-FRAME screen missing from a report is a bug: add it. Also copy the screenshots and the list into review/unframed-screens/phase10/ with a phase10-list.md (the folder is local to Saba's Mac and is not committed; do not commit it; create it if it does not exist and do not touch its other files).
6. Build the release APK and print the install commands; do not install.
7. Report the numbers: files added, tests added, goldens added, check.sh result, frame times, APK size change.
tool/check.sh exit 0. Commit: release: v3-beta.2.
````

## What comes next
After Saba reviews beta 2 (and any findings he sends while using it): his next handoff with the updated screens (Who pays it on bills, redrawn artwork), the unapplied Supabase migrations and the notify-partner redeploy, the end-of-v3 steps (force-push the rewritten history, the Vercel web build check, restrict the Firebase keys), and `3.0.0`.

## Findings map
| # | Finding | Prompt |
|---|---|---|
| 1 | Bottom bar shows twice (Profile, Habits, app-wide) | V3.10a |
| 2 | Back button on Spends, Loans, Savings | V3.10b |
| 3 | Content behind the status bar | V3.10a |
| 4 | Salary paid for the same month or the month after | V3.10c |
| 5 | Missing arrow icons | V3.10b |
| 6 | Who pays it on bills | not now (next handoff) |
| 7 | Left to pay widget opens All loans | V3.10b |
| 8 | Home photo shared between the phones | V3.10d |
| 9 | Edit and delete SIPs and investments | V3.10e |
| 10 | Mood photo full screen | V3.10f |
| 11 | Tap counter toast | V3.10g |
| 12 | Remove a category | V3.10g |
| 13 | Paper preview on its page | V3.10f |
| 14 | Rename a category | V3.10g |
| 15 | Invite link next to the code | V3.10h |
| 16 | Strip the SVG metadata | V3.10i |
