# Cove v3 — Phase 19 (3.1, Documents, Accounts, Mood, To-do, empty states): prompts for Claude Code

*10 Dec 2026.* Eighth phase of Cove 3.1, after Home (12), the shared basics (13), sheets, pop-ups and pickers (14), who pays and the view switch (15), Money (16), Time (17) and File sync (18). Design source: Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove 5 Dec" (`688:11175`). Change log with the specs: `docs/cove-v2-handoff/06-changes-after-handoff/cove-v2-changes-after-handoff.md` (entries 03, 08, 09, 33, 48, 55, 65, 68, 75 (folders only), 76 (folder tabs only) and 79 are this phase). Plan and decisions: `claude/cove-v3-next-update-plan.md` (in the Cove project).

**Read first, every prompt.** Rules 1 to 11, "Reference values read from Figma", the decisions list and the "Version" section at the top of `product/PROMPTS-V3-PHASE0-1.md` apply to every prompt here, unchanged, with the version scheme of "Version labels" in `product/PROMPTS-V3-PHASE12.md` (alpha until launch). That includes: light only, "home" and never "The Nest", the banned words (overdue, kept except the exact allowed string "Every habit kept.", fixed costs, went out, came in), Space Mono Cove for numbers, the five states per page, toasts with Undo, the privacy rules, and never applying a migration to the live Supabase project. Never push, merge, tag, force-push, deploy or install anything. Never switch branches (stay on `feature/v3-1`). Never run flutter run, flutter drive or any install against Saba's phone.

**Never invent copy.** Every word on screen comes from a frame or from the change log. Where a state has no frame and no words, build it with the nearest words the app already uses, mark it `PROPOSED`, and flag it in the report.

**Screens with no design (Saba's standing request, 3 Dec 2026).** Any screen, sheet, pop-up, state, confirmation, empty state, toast or wording that you build without a Figma frame must be flagged for his review, every time: a `// NO-FRAME: <name>` comment at the widget, a "Built without a design" section in the prompt's report (name, where it opens, what it was built from, what to check), and the release prompt collects them into `build/reports/V3.19_unframed.md` and copies them into `review/unframed-screens/phase19/`. A NO-FRAME screen missing from a report is a bug.

**Open the frames and the prototype directly.** Every prompt starts with a "Frames" line: read each node with the Figma MCP (file key above) before you plan; if the MCP does not answer, use the exported images and say so in the report. Take the prototype's numbers from its code (`docs/cove-v2-handoff/03-prototype/`), not from a screenshot.

**Audit before you build.** Documents, Accounts, Mood and To-do were built in Phases 5 to 11 and 14 from earlier frames and already have much of what the 5 Dec frames show, often with different words. Every prompt begins with Step 0 and an audit: for each item, open the frame, open the screen in the app (golden or widget test), and write one line, **has it / differs / missing**. Build only what differs or is missing. Do not rebuild a screen that already matches; do not delete a screen or test unless the prompt says so. Where a frame and the app use different words for the same thing, the frame wins.

**This phase runs straight on from Phase 18.** Saba skipped the Phase 15 to 18 reviews; the runner does not pause between V3.18k and V3.19a. Start from the Phase 18 release commit (`release: v3.1-alpha.9`). Phase 18 added the file transfer lines ("Sending", "On its way", "Couldn't send. Try again", "Stays on this phone") and new Mood privacy words: where a frame in this phase has words of its own for the same state, **the frame's words win** and the Phase 18 words stay only where no frame speaks.

## Version
Phase 18 ended at `3.1.0-alpha.9+23`. Phase 19 ends as `3.1.0-alpha.10+24` (display `v3.1-alpha.10`). Schema stays v23 (no prompt here adds a migration; if one turns out to need it, stop and say so). No Supabase change in this phase.

## Decisions for this phase
Decided by Saba and Ancy on 27 Nov to 5 Dec 2026:
- **Documents is a filing stack** (entry 03): folders overlap, a folder opens in place and closes in one move (08, 75), tabs are 32 high and folders 70 apart (76). The due date shows once: on the tab when closed, on the paper when open.
- **Mood opens on insights** with one burnt button, "Add today's mood" (33); **Mood is shared with Ancy by default, with a "Just me" switch** (48, which settles the old private-by-default note in the Phase 8 prompts). The switch is per day.
- **Accounts and cards are passbooks** with a Together / Saba / Ancy switch (09); the page title is "Accounts" and the product name is "Accounts & cards" where it fits (79); cards carry a real chip (65).
- **Empty pages look like day one** (68), and each More card says what to add first (55).
- To-do lists get New list, Rename, a list menu, Archived lists and a details sheet with pickers (55).
- Not in this phase: joining, pairing, sign-up, Profile and settings, privacy switches, "Delete everything" with the other phone's confirmation (Phase 20).

**PROPOSED by Claude, built as written and flagged; Saba confirms or changes (tracker p19a):**
1. **Mood sharing by default changes new entries only.** Entries already saved keep the setting they have (a private entry stays private, a shared one stays shared). The Phase 18 file sync follows each entry's setting, so nothing already private starts to upload.
2. **"Kept private" on Ancy's phone (entry 48, "spec only") is NOT built.** A day marked "Just me" never leaves the phone (no event is written), so Ancy's phone does not know the day exists; showing "Kept private" would need a new event that tells her a private day was made, which gives away more than "Just me" promises. Ancy's Today row and the Home widget keep the dashed ring she has now. Saba and Ancy decide whether she wants the marker; if yes it becomes a small prompt.
3. **The threshold for "Not enough yet" is fewer than 3 check-ins** counted from both people's shared days and your own (the frame says "under 3"). PROPOSED rule for whose check-ins count.
4. **Archive on a to-do list keeps the open to-dos** ("Done with it? It moves to Archived."); Delete says how many open to-dos go (frame words). Archived lists list their done count and the archive date.
5. **Edit folders on a folder with papers** asks where the papers go before deleting (a picker of the other folders; the last remaining folder cannot be deleted), as the frame's line says.
6. **Documents "Locked"** uses the phone's own lock as today (`paper_lock.dart`); the "No screen lock" page's **Open settings** opens the system security settings where the platform allows it, otherwise the general settings.
7. **Account "Stopped"** keeps the Phase 14 and 16 behaviour; this phase only restyles it as a passbook page.

## What Phase 19 builds
1. The Documents stack, closed (V3.19a).
2. A folder that opens and closes in place (V3.19b).
3. Documents states: locked, no screen lock, edit folders, edit paper, ran out, file on the other phone, earlier versions (V3.19c).
4. The file viewer, several pages and the new Documents icon (V3.19d).
5. Accounts & cards: passbooks, the switch, header, chips (V3.19e).
6. Mood opens on insights; Add today's mood, voice note, photo, not enough yet (V3.19f).
7. Mood shared by default with Just me (V3.19g).
8. To-do lists: New, Rename, menu, Archived, details (V3.19h).
9. Empty states and More's day one (V3.19i).
10. Hardening and the release `3.1.0-alpha.10` (V3.19j, V3.19k).

## What exists today (read before you plan; checked 10 Dec, before the audit)
Most of this was built in Phases 8 to 11 and 14 with the words and shapes of the first frames; the 5 Dec frames changed many of them. **Audit first, build only what differs or is missing.**
- **Documents** (`lib/v3/documents/`): `v3_documents_page.dart` (447 lines, the stack; has "Add a folder"), `v3_folder_page.dart` (230, the folder as its own page today), `v3_paper_view.dart` (820, file viewer and "The file is on …" copy), `v3_add_paper_sheet.dart` (806), `v3_paper_item_sheet.dart`, `documents_copy.dart` (has "RAN OUT"), `paper_lock.dart`, `papers_repository.dart`, `paper_file_store.dart`. Not found by grep: "Your papers are locked", "Set a screen lock first", "Earlier versions", taller tabs (no tab-height constant), the stack's 70 spacing.
- **Mood** (`lib/v3/more/mood/`): `v3_mood_page.dart` (has "Add today", "Check in tonight"), `v3_mood_sheets.dart`, `v3_mood_day_sheet.dart`, `v3_mood_insights_page.dart`, `mood_providers.dart` (shared check-ins only cross; "a Just me day never crosses" at line 125), `mood_data.dart` (`isShared`). Not found: "Two more check-ins", "One photo a day", "Kept private".
- **To-do** (`lib/v3/more/`): `v3_todo_page.dart`, `v3_todo_sheets.dart` (has Rename list, Archive list, Delete list), `v3_todo_archived_page.dart` (a NO-FRAME page from V3.9f; uses "Restore"; the frame says "Bring back"), `v3_add_todo_sheet.dart`.
- **Accounts** (`lib/v3/accounts/`): `v3_accounts_and_cards_page.dart`, `v3_bank_account_view.dart`, `v3_card_view.dart`, `v3_account_sheets.dart`. Not found: "PASSBOOK", "Accounts & cards".
- **Empty states:** "No routines yet" and "No habits yet" exist (Time, Phase 17); "Nothing archived yet", "Nothing on the list yet", "Add your first paper", "Add a card or an account" do not.
- **Home widgets** for Mood and Documents exist (Phase 12) and read these pages' data; do not change what they read except where a prompt says.
- **Phase 18 left file states** on paper files and Mood attachments (`PaperFileStatus` plus the sending, coming and couldn't send lines).

---

## V3.19a — The Documents stack, closed

````
Do prompt V3.19a from product/PROMPTS-V3-PHASE19.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · More · Documents" 692:44177, "sec · Folders" 692:44459, "Cove · Documents · Day one (Mon 1 Jun)" 692:48626 (day one is V3.19i; use it here only for the page it hands over to), "Cove · Documents · Edit folders" 692:46528 (V3.19c builds it; look at it here for the header). Prototype: `docs/cove-v2-handoff/03-prototype/`, `src/wave5.js` (`DK`, `docStack`), More › Documents. Exported: `03-documents/`, `76-week-arrows-ticks-tabs/`.

Step 0. Look first (rule 9): the frames and the prototype. Read entries 03 and 76 (folder tabs) of the change log; `lib/v3/documents/v3_documents_page.dart`, `v3_documents_common.dart`, `documents_providers.dart`. For each item below write one line: **has it / differs / missing**, with the number you measured in the app. Say in 12 to 16 lines your plan, before writing code.

Why (Ancy, entries 03 and 76): "feel like a real filing drawer"; "the padding above is too close to the folder line?"

1. **Header:** back, **Documents** (32 Bold), "19 papers · 3 due" (14 Medium graphite, digits mono), the burnt + that adds a paper. The count and due figures are real.
2. **The stack:** one folder per name the couple made (the eight defaults and any added), each a white folder with a 1 px `line` edge, overlapping, **70 between folder tops**; the **tab is 32 high** (name 6 above and below), slanted right edge, width fits the name; folder bottoms radius 12; the last folder shows a 72 body (or the frame's own number: take it from the frame and the prototype `DK`).
3. **Inside a folder strip:** name 15 SemiBold ink (16 from the left); the count on the right, 13 Medium graphite, digits mono, 16 from the right and **44** from the folder top (centred in the strip); a 13 px lock when any paper in it is "Just you" or "Just <name>".
4. **Due tab:** when a paper in the folder runs out soon, a black tab on the right, **32 high**, shows the date ("22 Nov", mono 12 white); the earliest date wins. The date shows nowhere else on this page ("Coming up" is not built).
5. **Under the stack:** "Locked with your phone's lock. You pick who sees each paper." (14 Medium graphite), 24 below the stack. The words are the frame's; read them from the frame.
6. Follows the existing paper visibility rules (a "Just you" paper is not counted for the other phone, as today).
7. Accessibility, 200 percent on 320 x 568: each folder is one button, "Insurance, 3 papers, next due 22 Nov"; the stack scrolls and nothing in a strip touches another; the tab text wraps or ellipsizes, never clips.
8. Tests: spacing and heights read from the render (70, 32, 44); a folder with a due paper, with none, with a private paper (lock), with 0 papers; 8 and 12 folders; goldens at 393 and 320 and at 200 percent for the stack with and without due tabs.
Compare after (rule 10): against 692:44177.
tool/check.sh exit 0. Commit: feat(v3): the Documents stack as the frame shows it.
````

## V3.19b — A folder opens and closes in place

````
Do prompt V3.19b from product/PROMPTS-V3-PHASE19.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · More · Documents · Insurance open" 692:44242, "Cove · More · Documents · Car insurance · sheet" 692:44282, "Cove · More · Documents" 692:44177. Prototype: `wave5.js` `dkAnimate`, `dkGlide`, `dkClip`, `dkCountRect`, `ACT.dkOpen`, `ACT.dkClose`, `wave10.js` `oneArrow`. Exported: `03-documents/`, `75-week-dates-folder-motion/` (frames of the open and close).

Step 0. Look first (rule 9): the frames and the exported motion frames. Read entries 03, 08, 75 and 76 (folder part) of the change log; `lib/v3/documents/v3_documents_page.dart`, `v3_folder_page.dart` (the folder as its own page today), `v3_paper_view.dart` (how a paper opens and where back lands). Write what exists, what differs and what is missing in 14 to 18 lines, then your plan.

Why (Ancy, entries 08 and 75): "when opening the folder the animation is not proper, make it seamless"; "make the animation smooth, it's some glitch".

1. **Opening in place.** Tapping a folder's strip opens it on the same page, with no push. In one move: the folder lifts to the top of the stack; the other folders fade out (0.14 s) before the body grows over them; the folder's body grows down into a sheet, revealed from the top as a clip, not a fade (about 0.48 s, starting 0.16 s in); the paper count glides from the tab to the header ("3 papers", left, under the name); the due tab fades out; the papers fade in (0.28 s from 0.2 s) as the body grows. Easing: the Documents curves from entry 03. Take the exact numbers from the prototype's `DK`, `dkAnimate` and the exported frames and write them as named constants.
2. **No jumps.** The header does not move: the open state uses the same title row (the arrow now closes the folder). A closed folder is cut where the next tab starts (70), the last one at its whole body; the open starts from that exact cut so nothing pops. Record the open and the close frame by frame in a test (a widget test that pumps fixed steps and asserts positions, not a golden of every frame) and say the numbers in the report.
3. **Open folder:** one row per paper, 68 high, a 1 px `line` above: name 16 SemiBold ink; under it "Both of you · Renews 22 Nov 2026" (13 Medium graphite, digits mono; words as `documents_copy.dart` has them for each paper kind); at the right a black date pill (mono 12 white, radius 7) for a paper due soon, else a mid-grey chevron. Papers' first row sits 76 from the folder top. The last row is the burnt **+ Add a paper** (15 SemiBold burnt, 56 high), which opens Add a paper with this folder picked.
4. **Closing** (the arrow, or a tap on the open folder's tab) runs the same move in reverse in two beats: the papers fade (0.15 s) then the sheet shrinks (0.32 s), the count glides back, the folder slides home and its due tab fades in.
5. **Back stack:** a paper opened from an open folder returns to that open folder; a paper saved from this page lands in its folder, opened in place; a paper saved from anywhere else (Home's Documents widget, a notification, the Add picker) opens the same open folder, and its arrow goes back to where you came from (not to the stack). `V3FolderPage` as a pushed page is retired where nothing else needs it; keep a route for deep links that opens the Documents page with the folder already open.
6. **Reduce motion:** with the system's "remove animations" setting, the folder opens and closes with no movement (a short cross-fade).
7. **One animation controller** drives the move; no per-paper animation, no frame-by-frame rebuild of the whole page (measure it on the V3.1g-fix benchmark: 12 folders, 40 papers; report frame times, labelled desktop).
8. Accessibility, 200 percent on 320 x 568: opening moves focus to the folder's name; the arrow is labelled "Close <folder>"; papers read as one sentence ("Car insurance, both of you, renews 22 Nov 2026, due soon"); no motion is the only way to know a folder is open.
9. Tests: open, close, open another after closing, back from a paper, back from the open folder, a deep link that opens a folder, rapid double tap, an empty folder (shows "Add a paper" only); goldens of the open folder at 393 and 320 and at 200 percent; the closed stack is unchanged from V3.19a.
Compare after (rule 10): the open folder against 692:44242.
tool/check.sh exit 0. Commit: feat(v3): Documents folders open and close in place.
````

## V3.19c — Documents states: locked, no lock, edit folders, edit paper, ran out, other phone, earlier versions

````
Do prompt V3.19c from product/PROMPTS-V3-PHASE19.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · Documents · Locked (unlock gate)" 692:46619, "Cove · Documents · No screen lock" 692:46691, "Cove · Documents · Edit folders" 692:46528, "Cove · Documents · Edit paper (Car insurance)" 692:46366, "Cove · Confirm · Delete this paper (Edit paper › Delete this paper (no Undo)) · pop-up" 692:44595, "Cove · Documents · Car insurance ran out, file on Ancy's phone (sheet)" 692:46763, "Cove · Documents · Car insurance, earlier versions (sheet)" 692:46904, "Cove · More · Documents · Car insurance · sheet" 692:44282, "Cove · More · Documents · Add a paper" 692:44423. Prototype: `wave9.js` batch 5 (`BK` renderer, `dv_*` screens: Try › Dev). Exported: `55-todo-mood-documents/`.

Step 0. Look first (rule 9): the frames. Read entry 55 (the Documents part) of the change log; `lib/v3/documents/paper_lock.dart`, `v3_documents_page.dart`, `v3_paper_view.dart`, `v3_paper_item_sheet.dart`, `v3_add_paper_sheet.dart`, `documents_copy.dart`, `papers_repository.dart`, `paper_file_store.dart` (`PaperFileStatus`), and the Phase 18 file lines. For each state below write **has it / differs / missing** with the file and the words found, then your plan in 14 to 18 lines.

Why (Ancy and the developer, entry 55): the developer's list of Documents screens that had no design.

1. **Locked:** a lock, "Your papers are locked", **Unlock** (the phone's own lock). Shown before the stack opens when the phone has a lock and the session is not unlocked; leaving Documents and coming back re-locks as `paper_lock.dart` does today (do not change the timing).
2. **No screen lock:** "Set a screen lock first…" with its second line from the frame ("Set one in your phone's settings, then come back."), **Open settings** (PROPOSED 6). Take every word from the frame.
3. **Edit folders:** rename in place, drag the ⋮⋮ handle to reorder, the bin to delete, **+ Add a folder**, **Done**; "A folder with papers asks where they go before it's deleted." (PROPOSED 5: the picker lists the other folders; the last folder cannot be deleted; deleting an empty folder asks nothing but still has Undo or the app's confirm pattern: use what Phase 14 chose for categories.) Reorder and rename sync as they do today.
4. **Edit paper:** the Add form with the Cancel · Edit paper · Save bar and the bin **Delete** link, and the pop-up from 692:44595 ("no Undo"). It is the Phase 14 paper sheet, so audit it against the frame and change only what differs.
5. **Ran out:** a card with a burnt edge, **RAN OUT ON 22 NOV**, "This policy has ended.", **Add the new policy** (renews: see item 7).
6. **File on the other phone:** "The file is on Ancy's phone. It shows here once Ancy's phone is online." (the frame's words; with file sync from Phase 18 the file usually arrives by itself, so this line shows only while it has not come; the Phase 18 "Coming" and "Couldn't send. Try again" lines still show for transfers that are in progress or failed; where both could apply, the frame's line wins for a paper whose file is on the other phone and not yet here, and "Couldn't send. Try again" wins for your own file that failed to upload). Say which cases you found and how you ordered them.
7. **History and renew:** **Earlier versions** (for example "2025 policy", "2024 policy"), each a row that opens that version's file, and **Add the new policy**: "The new one goes on top. This one moves to Earlier versions." The data is `LocalPaperVersions` (only the current version and earlier ones; a version's file opens like any file). Adding the new policy makes the new version current and moves the old one down (as `addNewVersion` does).
8. **The paper's own sheet** (692:44282): audit and change what differs only.
9. Accessibility at 200 percent on 320 x 568; every state's primary action is reachable by one tap; the lock states are read as one sentence; nothing here puts a file name, a policy number or a photo in a log, a notification or an analytics event.
10. Tests: each state; Locked then Unlock; no lock then back with a lock set; edit folders (rename, reorder, delete empty, delete with papers moves them, last folder refuses); edit paper save and delete; ran out and add new policy; a paper whose file is on the other phone in each file state; earlier versions with 0, 1 and 3 versions. Goldens: each state at 393 and 320.
Compare after (rule 10): each against its frame; list every NO-FRAME screen and word.
tool/check.sh exit 0. Commit: feat(v3): Documents states (locked, edit folders, ran out, earlier versions).
````

## V3.19d — The file viewer, several pages, and the Documents icon

````
Do prompt V3.19d from product/PROMPTS-V3-PHASE19.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · Documents · File viewer (page 1 of 3)" 692:46437, "Cove · Documents · Add a paper, several pages" 692:46463, "Cove · More" 692:42772 (the Documents card 692:42808), "Cove · More · Day one (cards before anything is added)" 692:46500. The icon component `icon1/document` (582:4538 in Ancy's file; find it by name in Saba's file, along with `icon1/mood`). Prototype: `wave9.js` batch 5; `wave10.js` `ICON_DOCS2`. Exported: `55-todo-mood-documents/`, `65-docs-icon-card-chip/` (with `icon1-document.svg`).

Step 0. Look first (rule 9): the frames and the SVG. Read entries 55 (file viewer, several pages), 65 (the icon half) and 40 of the change log; `lib/v3/documents/v3_paper_view.dart`, `v3_add_paper_sheet.dart`, `paper_media.dart`, `lib/v3/widgets/v3_photo_viewer.dart`, `lib/v3/widgets/v3_primary_icons.dart` (and where the Documents and Mood icons live). Write has it / differs / missing for each item, then your plan.

Why (Ancy, entry 65): on the More tile, "looks bad".

1. **File viewer:** dark; the page in the middle; ‹ and the paper's name and a share button on top; "Page 1 of 3" under it; swipe between pages; pinch to zoom; a PDF's pages render as pages. Sharing goes through the system share sheet with the decrypted file as a temporary copy that is deleted when the sheet closes (as today if it exists; check, do not weaken).
2. **Several pages:** Add a paper › **Pages**: a row per page with a thumbnail, drag ⋮⋮ to reorder, × to remove, **+ Add a page**, **Next**. A paper's pages are its files in order (`LocalPaperFiles.position`); reordering or removing a page of a saved paper is a new version only if the paper is edited as a new policy; reordering in the Add flow changes nothing until it is saved. With Phase 18's file sync, each new page is a new file id.
3. **The Documents icon:** two papers lying in the To-do clipboard's own plane (same tilt, same grey thickness under the front sheet), the front sheet with a folded corner and three grey lines, a small burnt seal with a white keyhole saying "locked"; ink outline, white faces, grey sides, one burnt accent. Build it from the exported SVG (`icon1-document.svg`) as `V3Icons`'s primary icon (replace the isometric folder); check it where it shows: the More tile, Day one, the Home widget's empty state, the Add picker if it uses it. List each place in the report. Mood's icon (entry 40) is audited the same way against `icon1/mood`.
4. Accessibility: viewer controls are labelled; the page count is announced; at 200 percent the top bar wraps its name without hiding the share button.
5. Tests: viewer with 1, 3 and 12 pages; share; zoom; Add a paper with several pages, reorder and remove; the icon renders at 24, 40 and 64 and in the places listed; goldens: viewer at 393 and 320, Add a paper with pages, More with the new icon.
Compare after (rule 10): each against its frame; compare the icon against the SVG.
tool/check.sh exit 0. Commit: feat(v3): the file viewer, several pages and the Documents icon.
````

## V3.19e — Accounts & cards: passbooks, the switch, the header, the chip

````
Do prompt V3.19e from product/PROMPTS-V3-PHASE19.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · More · Accounts and cards" 692:44630 (`sec · Accounts` 692:44651, 692:44829, 692:45103), "Cove · More · Card · HDFC Regalia · sheet" 692:44807, "Cove · More · Bank ••7781 · sheet" 692:45081, "Cove · More · Accounts and cards, with Stopped at the foot" 692:32843, "Cove · More · Stopped account (read only)" 692:32876, "Cove · More · Statement check" 692:45009, "Cove · Accounts and cards · Day one (Mon 1 Jun)" 692:48680 (day one is V3.19i), "Cove · More" 692:42772 (card 692:42817). Prototype: `wave2.js` (`ACCTS`, `SCREENS.accounts`, `SHEETS.acctWho`, `SCREENS.bank`), `wave10.js` `CARD_CHIP`; `style.css` `.pb*`. Exported: `09-accounts/`, `65-docs-icon-card-chip/`.

Step 0. Look first (rule 9): the frames. Read entries 09, 65 (card chip half) and 79 of the change log; `lib/v3/accounts/v3_accounts_and_cards_page.dart`, `v3_bank_account_view.dart`, `v3_card_view.dart`, `v3_account_chips.dart`, `account_data.dart`, `v3_statement_check_sheet.dart`, and how Phase 15 wired the view switch (`resolveWhoPaysForViewer`, the pill). Write has it / differs / missing for each item with measured numbers, then your plan in 14 to 18 lines.

Why (Ancy, entries 09, 65, 79): "this should look like a passbook"; "what is this? add the chip detail"; "Too cluttered."

1. **Header:** the title is "Accounts" on one line beside the view switch and the +; **no sub-line** under it ("Only what Cove needs. Never your bank login." is gone: the page foot already says "Nickname and last 4 only. Cove never connects to your bank.").
2. **The note under the hero is one line**, by view: Together "Yours ₹1,14,459 · Ancy's ₹16,511"; Saba "From HDFC ••7781. Salary lands on 1 Nov."; Ancy "From ICICI ••2290." The figures are the real ones; the sentence shapes are the frame's. The hero's label row says "For <Month>".
3. **Passbooks:** each account is the first page of a passbook, details only, no transactions: `paper` fill, a 1 px `line` outline, radius 6, a stitched binding down the left (a dashed `mid` line, 13 in, 10 from the top and bottom), content 28 in, about 128 high and 10 apart. Top row: the account type and "PASSBOOK", caps 10 graphite ("SAVINGS ACCOUNT", "SALARY ACCOUNT", "JOINT SAVINGS ACCOUNT"); the bank (Urbanist SemiBold 18) with the holder's photo on the right (both photos for a joint account); under a hairline, two columns: NAME (Saba / Ancy / Saba and Ancy) and A/C NO. (`•••• 7781`, mono 14). Tap opens the account page.
4. **The view switch** (Together, Saba, Ancy) filters accounts and cards and the hero; a joint account shows in all three. It shares its setting with the rest of Phase 15's switch.
5. **Cards** swipe sideways as faces, 272 x 170: Saba's `#161616`, Ancy's `#4A4A48`; name, photo, "•••• •••• 4821", This cycle, "Statement · Pay by" on one line; **the chip** is 32 x 24, radius 4.5, soft gold (`#E6D3A3` to `#B8995C`) with six contacts round a centre plate `#8A7344`. Draw it as a custom painter, not an image.
6. **The account page** carries the type and the note ("Salary lands here", "For the home") and lists what leaves the account; an account with no auto-debits says: "Nothing leaves this account on its own. Pick it when you add a bill, an EMI or a SIP, and it shows up here." (the frame's exact words).
7. **Name:** "Accounts & cards" is used on the More card, the Day one card and page, and anywhere the product name appears; the More card says "6 cards · 4 accounts" with the real counts (it must count accounts correctly: the frame's old "2 accounts" was a bug). The page title stays "Accounts". Change only strings that are wrong; list each.
8. **Stopped** accounts and the Statement check keep working and take the passbook look where they show an account.
9. Accessibility, 200 percent on 320 x 568: each passbook is one button ("Savings account, HDFC Bank, ending 7781, Saba"), no number is colour-only, the cards' labels do not clip, the switch menu is reachable.
10. Tests and goldens: three views with 4 accounts and 6 cards; a joint account in each view; an account with no auto-debits; a single account; 0 accounts (V3.19i builds the day-one page; check that this page hands over to it); the chip painter at 1x and 3x; goldens at 393 and 320 and at 200 percent.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): Accounts & cards as passbooks, with the chip.
````

## V3.19f — Mood opens on insights; Add today's mood; voice note; photo; not enough yet

````
Do prompt V3.19f from product/PROMPTS-V3-PHASE19.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · More · Mood" 692:43034, "Cove · More · Mood · saved" 692:43242, "Cove · More · Mood · Add today" 692:43455, "Cove · More · Mood · Recording a voice note" 692:43555, "Cove · More · Mood · Voice note saved" 692:43684, "Cove · More · Mood · Today (view, Edit on top) · sheet" 692:43826, "Cove · Mood · Add a photo (choice) · pop-up" 692:46306, "Cove · Mood · Today in a line, with a photo" 692:46319, "Cove · Mood · Not enough yet (under 3 check-ins)" 692:46342, "Cove · Mood · Day one (Mon 1 Jun)" 692:48572 (V3.19i). Prototype: `wave7.js` §1 (`mdHome`, `SCREENS.moodEntry`, `SHEETS.addMood`, `SHEETS.delMood`), `wave9.js` batch 5. Exported: `33-mood-insights-first/`, `55-todo-mood-documents/`.

Step 0. Look first (rule 9): the frames. Read entries 33 and 55 (Mood part) of the change log; `lib/v3/more/mood/v3_mood_page.dart`, `v3_mood_sheets.dart`, `v3_mood_day_sheet.dart`, `v3_mood_insights_page.dart`, `mood_files.dart`, `mood_insights.dart`, `mood_providers.dart`. Write has it / differs / missing for each item, then your plan in 14 to 18 lines. Mood's sharing default is V3.19g: do not change who sees what in this prompt.

Why (Ancy, entry 33): "why does mood not have a save button? no edit button? When we open mood it should show insight, with a main button that says add mood today."

1. **The Mood page** opens on insights: a white Today card on top ("How was today?", one line, Ancy's check-in, the burnt **Add today's mood** button); under it the week: This week, mostly; Day by day (tap a day to open it); Felt most; Stands out; Three good things. The separate insights page is the Mood page.
2. **Add today's mood (sheet):** faces, slider, How it felt, Today in a line with a photo button and a mic, Three good things, **Save mood**. **Nothing saves until Save mood is tapped.**
3. **Voice note:** tap the mic and a recording bar replaces it: a burnt dot, a live wave, a mono timer and a stop button, up to **60 seconds** (the frame text of entry 33 said 2 minutes: the limit stays 60, which Phase 8 and the file sync use; say so in the report). Stop saves it as a player: play, the wave (played part in ink), the length, × to delete and record again. The recording permission and its plain explanation exist today; keep them.
4. **After saving**, the Today card becomes a Today section ("Saved" with the sharing words of V3.19g), one row each for you and Ancy.
5. **A day, view only:** the face and word, the slider, the feelings, the line, the voice note, the good things. Yours has **Edit** on top, and Edit ends with **Delete today's mood**. Ancy's days are read only.
6. **Add a photo (pop-up 692:46306):** "Take a photo / Choose from your phone", and the frame's line ("One photo a day. Only you two see it." in the frame: use the words of the frame for a shared day, and the words of V3.18i for a "Just me" day, since the photo's sharing follows the day). Once added, a 40 thumbnail, "Photo added" and × sit on the line. One photo a day.
7. **Not enough yet (692:46342):** under 3 check-ins (PROPOSED 3: your own check-ins plus the shared days of Ancy count) the Mood page opens on "Two more check-ins and Cove shows how your week feels." (the number follows: 1 more, 2 more), a 1 of 3 dots row, and **Add today's mood**. At 3 or more it opens on the insights.
8. **Numbers agree:** counts on the week cards equal the number of check-ins; picking a feeling updates "Felt most" right after saving; no figure is invented for fewer than 3 days.
9. Accessibility, 200 percent on 320 x 568: faces are labelled with their word; the slider has a value announcement; the recording bar announces start and stop; the thumbnail and × are separate 44 targets; no meaning is colour only.
10. Tests: the page with 0, 1, 2 and 3 check-ins; Save mood is the only thing that writes; record, stop, play, delete; a photo added and removed; edit and delete today; Ancy's day read only; numbers before and after. Goldens: each frame at 393 and 320, the sheet at 200 percent.
Compare after (rule 10): each against its frame; list every NO-FRAME state.
tool/check.sh exit 0. Commit: feat(v3): Mood opens on insights; add today, voice note, photo, not enough yet.
````

## V3.19g — Mood is shared by default, with a Just me switch

````
Do prompt V3.19g from product/PROMPTS-V3-PHASE19.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · More · Mood · Add today" 692:43455 (the `Just me · off (shared by default)` row above Save mood), "Cove · More · Mood · Recording a voice note" 692:43555, "Cove · More · Mood · Voice note saved" 692:43684, "Cove · More · Mood · saved" 692:43242, "Cove · More · Mood · Today (view, Edit on top) · sheet" 692:43826. Prototype: `wave8.js` (`MDD.priv`, `ACT.mdPriv`), `style.css` `.md-priv`. Exported: `48-mood-just-me/`.

Step 0. Look first (rule 9): the frames. Read entry 48 of the change log; `lib/v3/more/mood/` (how sharing is chosen today, `mood_data.dart` `isShared`, `mood_providers.dart` line 125), `lib/v3/more/more_writer.dart` and `more_projection.dart` (events only while shared), `lib/v3/home/v3_home_more_widgets_data.dart` (the Mood widget's partner face), and the Phase 18 file sync for Mood attachments and the words in V3.18i. Say in 12 to 16 lines how sharing works today (find where the choice is made and its default) and your plan.

Why (Ancy chose, entry 48): "shared by default". The developer's notes said private by default; this settles it.

1. **A new entry is shared unless "Just me" is on.** Above **Save mood**: **Just me** (SemiBold 15) with a line under it and a switch on the right, **off by default**. Off: "Off, so Ancy sees it once you save." On: "Only you see this day." and the line under the sheet's title says the same. Use the partner's name where the frame says "Ancy".
2. **After saving a private day:** the Today section says "Saved · just you"; the day view says "Wed 21 Oct · just you" and "Only you see this day."; the toast says "Saved. Only you see it". A shared day says what the frame says for shared.
3. **Edit keeps the day's setting;** the switch is in Edit, and turning it on later withdraws the day from the other phone (the existing `mood_entry_withdrawn` and, from Phase 18, the stored files); turning it off shares it (the entry event, then the files).
4. **Existing entries are not touched** (PROPOSED 1): an entry saved before this update keeps its setting; nothing already private becomes shared and nothing is uploaded that was not already going to be. Prove it with a test on a copied v23 database.
5. **"Kept private" on Ancy's phone is not built** (PROPOSED 2; entry 48 says "spec only"): a private day produces no event, so her phone cannot know it exists. Do not add an event for it. Write this in the report as a decision for Saba and Ancy.
6. **The Phase 18 words follow the switch:** the photo and voice note lines in the sheet say the shared words with the switch off and "It stays on this phone." with it on, live, as V3.18i built.
7. **Home's Mood widget and the Today row** follow the setting as before (a shared partner day shows her face; a private or missing one shows the dashed ring). No setting is read from anywhere new.
8. Accessibility: the switch is one control with its line as its description, announced as "Just me, off. Off, so Ancy sees it once you save."; at 200 percent the row wraps without moving the switch.
9. Tests (two viewer ids): new entry default shared and the other phone receives it; Just me on writes no event and nothing uploads; shared then Just me withdraws; Just me then shared shares; an old private and an old shared entry unchanged after the update; the words in each state; a day with a photo and a voice note in each case (with the fake file storage from Phase 18). Goldens: Add today with the row off and on, at 393 and 320.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): Mood is shared by default, with a Just me switch.
````

## V3.19h — To-do lists: New, Rename, menu, Archived, details

````
Do prompt V3.19h from product/PROMPTS-V3-PHASE19.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · To-do · New list · pop-up" 692:46154, "Cove · To-do · Rename list · pop-up" 692:46171, "Cove · To-do · List menu · pop-up" 692:46186, "Cove · To-do · Archived lists" 692:46215, "Cove · To-do · Archived lists, empty" 692:46241, "Cove · To-do · A to-do's details" 692:46267, "Cove · More · To-do · General" 692:42849, "Cove · More · To-do · Goa packing" 692:42905, "Cove · List · Add to-do · General" 692:42980, "Cove · List · Add to-do · A list" 692:43006, "Cove · To-do lists · Day one (Mon 1 Jun)" 692:48518 (V3.19i). Prototype: `wave9.js` batch 5; `wave10.js` `emptyPage`, `SCREENS.dv_archived0`. Exported: `55-todo-mood-documents/`, `68-empty-states/`.

Step 0. Look first (rule 9): the frames. Read entries 55 (To-do part) and 68 (Archived lists) of the change log; `lib/v3/more/v3_todo_page.dart`, `v3_todo_sheets.dart`, `v3_todo_archived_page.dart` (a NO-FRAME page from Phase 9 that says "Restore"), `v3_add_todo_sheet.dart`, `todo_data.dart`, `todo_providers.dart`, and the shared pickers from Phase 14. Write has it / differs / missing for each item with the words found, then your plan in 12 to 16 lines.

Why (the developer, entry 55): the To-do's New list, Rename, menu and Archived screens had no design.

1. **New list / Rename list** (pop-ups): one field ("Groceries, Diwali, Goa trip"), the line "Both of you see it and can add to it.", then **Add list** / **Save**. **+ New list** on To-do opens it. Names are 1 to 40 characters, no duplicates (the nearest message the app already uses, flagged if none).
2. **List menu** (pop-up): **Rename list**, **Archive list** ("Done with it? It moves to Archived." with the sub-line the frame has), **Delete list** in burnt. **Delete asks first:** "Its 2 open to-dos go too, for both of you." with the real count (zero open: the nearest frame wording, flagged). Archive keeps the to-dos (PROPOSED 4).
3. **Archived lists:** one row per list: name, "12 done · archived 15 Nov 2025", and **Bring back** (the frame's word; replace "Restore"). Bringing back returns the list to the lists with a toast and Undo. The page's sub-title and count line follow the frame.
4. **Archived lists, empty** (entry 68): the day-one build: the To-do illustration (140), **Nothing archived yet** (Bold 26), "Done with a list? Archive it from its menu. It waits here with everything on it, and comes back any time." (Medium 16 graphite), **HOW IT SHOWS** with the ghost row (dashed hairlines above and below at 55 percent): "Diwali 2025 · 12 done · archived 15 Nov 2025 · Bring back", and the white action **See your lists**. Use the shared day-one parts (`lib/v3/widgets/v3_day_one.dart` and the illustration widget; if the To-do illustration art is missing, use the line icon and say so). The sub under the title reads "None yet".
5. **A to-do's details:** Notes, Due, Who, Takes, List (the Phase 14 pickers), **Save changes**, and the bin **Delete**; view first with Edit on top where Phase 14 made every item that way.
6. Every change is an event the other phone applies as other to-do changes are; archive and bring back sync; a deleted list's to-dos go with it on both phones (tombstones as today).
7. Accessibility, 200 percent on 320 x 568: the list menu items are 48 high, destructive item last, announced "Delete list, destructive"; names wrap.
8. Tests: create, rename (duplicate and empty names refused), archive, bring back, delete with 0 and 3 open to-dos, two viewers; archived empty and with rows; the details sheet's pickers; goldens: each pop-up, Archived lists with rows and empty, at 393 and 320.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): To-do lists (new, rename, menu, archived, details).
````

## V3.19i — Empty states and More's day one

````
Do prompt V3.19i from product/PROMPTS-V3-PHASE19.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · More · Day one (cards before anything is added)" 692:46500, and the Day one pages: "Cove · Home · Day one (Mon 1 Jun)" 692:48018, "Cove · Routines · Day one" 692:48410, "Cove · Habits · Day one" 692:48464, "Cove · To-do lists · Day one" 692:48518, "Cove · Mood · Day one" 692:48572, "Cove · Documents · Day one" 692:48626, "Cove · Accounts and cards · Day one" 692:48680. Prototype: `wave10.js` `emptyPage`, `ghostRow`, `devEmpty`; `style.css` `.dv-empty2`, `.dv-ghost`, `.dv-grow`. Exported: `68-empty-states/`, the day-one folders of the change log.

Step 0. Look first (rule 9): the frames. Read entries 55 (More, day one), 68 and 06 of the change log; `lib/v3/widgets/v3_day_one.dart`, `lib/v3/more/v3_more_page.dart`, each page's day-one code (Documents, Mood, To-do, Accounts, Routines, Habits, Home), the illustration widget and what art exists (V3Illustration must not throw in release: use the line icon where art is missing and list each place). Write has it / differs / missing for each of the seven pages and the More cards, with the words found and a plan in 12 to 16 lines. Time's empty day, week, month, Routines and Habits lines were built in V3.17i: check them, do not rebuild them.

Why (Ancy, entries 55 and 68): "make this look better. looks bad"; More's cards should say what to add first.

1. **The build for every empty page is the same,** from the day-one pages: the area's illustration (140), a headline (Bold 26), one line (Medium 16 graphite), **HOW IT SHOWS** with a ghost of the row that will appear (dashed hairlines above and below at 55 percent), and the one action.
2. **The words** come from each frame. Where entry 68's table gives them, use them exactly: Routines "No routines yet" / "The jobs that come round, like the recycling or the dogs' dinner. One owner each, so nothing falls through." / ghost "Lyla and Cabo's dinner · Every day · 6:35 PM · Ancy's" / **Add a routine** (burnt); Habits "No habits yet" / "Start with one small thing you want to do every day. Cove counts the streak." / ghost "Morning walk · Every day · 23-day streak" / **Add a habit** (burnt). The sub under each title reads "None yet". Archived lists is V3.19h.
3. **More, day one:** each card says what to add first: "Nothing on the list yet", "Add your first paper", "Check in tonight", "Add a card or an account" (the frame's words and order), and a card with data shows its real count line (including V3.19e's "6 cards · 4 accounts" rule).
4. **The page appears only when there is nothing:** one item makes it vanish; deleting the last brings it back; "Archived" and a stopped account count as something.
5. **Ghost rows** use made-up demo names that are clearly an example (they are the frame's words) and are never tappable.
6. **Illustrations:** if the artwork for an area exists, use it; otherwise the line icon at the same size, one note per place in the report. Do not add new artwork.
7. Accessibility, 200 percent on 320 x 568: the page scrolls, the action stays reachable, the ghost row is hidden from screen readers (it is decoration) and the headline and line are read in order.
8. Tests: each of the seven pages empty and with one item; the More cards empty, partly filled and full; goldens at 393 and 320 for each empty page (Home's day one only audited).
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): empty states that look like day one, and More's day one.
````

## V3.19j — Phase 19 hardening

````
Do prompt V3.19j from product/PROMPTS-V3-PHASE19.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames: none.

No Figma for this prompt. Do not push, merge, tag, force-push, deploy or install anything. Do not switch branches. Do not apply any migration to the live Supabase project. Never call the live Supabase project from any test.

1. **End to end:** Documents (closed stack, open and close each folder, a paper from an open folder, Add a paper into a folder, edit folders with papers, locked and no-lock states, ran out and Add the new policy, earlier versions, the viewer with several pages); Accounts & cards in all three views; Mood (0, 1, 2, 3 check-ins, Add today shared and Just me, a photo, a voice note, edit and delete); To-do (new, rename, archive, bring back, delete with open items); every empty page and More's day one; on two phones (two viewer ids) with the Phase 18 fake storage: a shared paper's file arrives and opens; a shared Mood day's photo and voice note arrive; a Just me day sends nothing.
2. **The privacy matrix in a test:** for each of (paper both / just you, Mood shared / just me, account joint / own) check what each viewer sees and what reaches the relay and the file store; nothing private is in an event, a log, an analytics event, a notification or a crash report.
3. **Where each frame was matched:** `build/reports/V3.19j_frames.md`: every frame in the Frame map below → built in which prompt, a screenshot at 393 in `build/compare/V3.19j/`, and any difference left.
4. **Tone and words:** grep tests that no new string contains "overdue", "kept" (except the exact allowed string), "fixed costs", "went out", "came in" or "The Nest"; every new string comes from a frame, the change log, or is flagged PROPOSED and listed in `build/reports/V3.19j_wording.md` ("Ancy confirms wording").
5. **Data safety:** a copy of a realistic v23 database upgrades with nothing lost (no migration in this phase: prove it with the schema version); Home's Documents and Mood widgets show the same figures before and after for the same data, except where the change log says otherwise (list each).
6. **Performance:** Documents with 12 folders and 40 papers (open and close), Mood with a year of check-ins, To-do with 30 lists, Accounts with 12 accounts and 12 cards, on the V3.1g-fix benchmark; report frame times (desktop, labelled as such, unless a device is safely available; never run flutter drive against Saba's phone).
7. Run the whole test suite and fix what is red. Run the v2 tests: with the v3 flag off, v2 is untouched.
tool/check.sh exit 0. Commit: test(v3): phase 19 hardening.
````

## V3.19k — Phase 19 release: 3.1.0-alpha.10

````
Do prompt V3.19k from product/PROMPTS-V3-PHASE19.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames: none.

No Figma for this prompt. Do not push, merge, tag, force-push, deploy or install anything. Do not switch branches. Do not apply any migration to the live Supabase project.

1. Run the whole test suite and tool/check.sh. Fix what is red. Run the v2 tests with the v3 flag off.
2. A real-data check on a copy of a v23 database with real v2 and v3 data: nothing lost; open Documents (open and close every folder), a paper with several files, Accounts & cards in each view, Mood (an old private day, an old shared day, a new day), To-do with an archived list, and each empty page on a fresh database.
3. Release: version `3.1.0-alpha.10+24` in pubspec, `kCoveCurrentAppVersion` set to `3.1.0-alpha.10` and the About display (`v3.1-alpha.10 (24)`) together; tool/check_version.dart must pass (say what the About row reads). Re-record only the golden tests that print the version. Schema stays v23 (no migration; say so). Changelog entry "Cove 3.1.0-alpha.10" (Outcome and Under the Hood): Documents is a filing stack whose folders open and close in place, with locked, edit folders, ran out and earlier-versions states and a new icon; Accounts & cards are passbooks with a real chip; Mood opens on insights, is shared with your partner by default with a Just me switch, and says when there is not enough yet; To-do lists can be created, renamed, archived and brought back; empty pages look like day one.
4. A new product/ROLLOUT_V3_1_ALPHA10.md for Saba: Back up now on both phones; `adb install -r` (never uninstall; Ancy's phone needs at least 1 GB free outside Cove); the label goes from v3.1-alpha.9 (23) to v3.1-alpha.10 (24); what to try (open Documents and every folder; edit folders; lock the phone and open Documents; a paper with several pages; Accounts & cards in each view; Add today's mood with and without Just me and check Ancy's phone; the not-enough-yet page on a fresh account; create, archive and bring back a to-do list; look at each empty page on a spare install); what still looks the old way (joining and sign-up, Profile and settings, privacy switches, Delete everything's confirmation from the other phone). Any migration or function (expected: none new; remind him that Phase 18's SQL and `notify-partner` redeploy are still his to do if he has not). **The Git part:** check with git which of alpha.1 to alpha.9 are merged and tagged (alpha.5 to alpha.9 may all be missing: the Phase 14 to 18 reviews were skipped), say which Git steps were not done and give them first, in order, each tag on its own release commit from `git log --grep "release: v3.1-alpha"` (never guessed); then `git branch -f main feature/v3-1`, tag alpha.10, and push main and the tags (pushing and tagging are irreversible: say so; Saba does them, you never do).
5. Collect every "Built without a design" section from the Phase 19 reports and every NO-FRAME comment added in Phase 19 into build/reports/V3.19_unframed.md (name, where it opens, built from, screenshot at 393 wide in build/compare/V3.19k/unframed/, what to check). A NO-FRAME screen missing from a report is a bug: add it. Copy the screenshots and the list into review/unframed-screens/phase19/ with a phase19-list.md (the folder is local to Saba's Mac and is not committed; create it if it does not exist and do not touch its other files). List build/reports/V3.19j_wording.md in the rollout.
6. Build the release APK and print the install commands; do not install.
7. Report the numbers: files added, tests added, goldens added, check.sh result, frame times, APK size change, and the PROPOSED choices Saba must confirm (1 to 7 at the top of this file).
tool/check.sh exit 0. Commit: release: v3.1-alpha.10.
````

## What comes next
Phase 20: joining and pairing, sign-up (number, code, about you), a name-free invite, Profile and settings and More settings, the privacy switches (decision 8), "Delete everything" with the other phone's confirmation (it calls `FileSyncService.deleteAllStoredForHome` from Phase 18), the invite step leaving Home's day one, and the release of 3.1 (as `3.1.0-alpha.11`, the first public build being `1.0.0-beta.1`). The Phase 15 to 19 reviews happen together once alpha.10 is on the phones.

## Findings map
| Change | Where it is built |
|---|---|
| 03 Documents filing stack, folders open in place | V3.19a, V3.19b |
| 08 Folders open and close in one move | V3.19b |
| 09 Accounts and cards: passbooks, switch | V3.19e |
| 33 Mood opens on insights, one button | V3.19f |
| 48 Mood shared by default, Just me | V3.19g ("Kept private" not built: decision) |
| 55 To-do: New list, Rename, menu, Archived, details | V3.19h |
| 55 Mood: photo, not enough yet | V3.19f |
| 55 Documents: locked, no lock, edit folders, edit paper, ran out, other phone, history | V3.19c |
| 55 Documents: file viewer, several pages | V3.19d |
| 55 More, day one | V3.19i |
| 65 Documents icon, card chip | V3.19d, V3.19e |
| 68 Empty states like day one | V3.19h (Archived lists), V3.19i |
| 75 Folder motion (week strip dates were Phase 17) | V3.19b |
| 76 Taller folder tabs (week arrows and routines line were Phase 17) | V3.19a, V3.19b |
| 79 Accounts header, "Accounts & cards" | V3.19e |

## Frame map (Saba's file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove 5 Dec" `688:11175`)
Ids found on 10 Dec 2026. Match by name if an id has moved.
- **More:** Cove · More 692:42772 (cards: To-do lists 692:42786, Mood 692:42796, Documents 692:42808, Accounts and cards 692:42817), Day one (cards before anything is added) 692:46500.
- **To-do:** General 692:42849, Goa packing 692:42905, Add to-do · General 692:42980, Add to-do · A list 692:43006, New list 692:46154, Rename list 692:46171, List menu 692:46186, Archived lists 692:46215, Archived lists, empty 692:46241, A to-do's details 692:46267, To-do lists · Day one 692:48518.
- **Mood:** Mood 692:43034, saved 692:43242, Add today 692:43455, Recording a voice note 692:43555, Voice note saved 692:43684, Today (view, Edit on top) 692:43826, Add a photo (choice) 692:46306, Today in a line with a photo 692:46319, Not enough yet 692:46342, Mood · Day one 692:48572.
- **Documents:** Documents 692:44177, Insurance open 692:44242, Car insurance sheet 692:44282, Add a paper 692:44423, Folders section 692:44459, Delete this paper pop-up 692:44595, Edit paper 692:46366, File viewer 692:46437, Add a paper, several pages 692:46463, Edit folders 692:46528, Locked 692:46619, No screen lock 692:46691, Car insurance ran out, file on Ancy's phone 692:46763, earlier versions 692:46904, Documents · Day one 692:48626.
- **Accounts and cards:** Accounts and cards 692:44630, Card · HDFC Regalia · sheet 692:44807, Statement check 692:45009, Bank ••7781 · sheet 692:45081, Add a card 692:32584, Add an account 692:32663, Edit card 692:32715, Edit account 692:32767, with Stopped at the foot 692:32843, Stopped account 692:32876, Accounts and cards · Day one 692:48680.
- **Day one pages:** Home 692:48018, Routines 692:48410, Habits 692:48464.
