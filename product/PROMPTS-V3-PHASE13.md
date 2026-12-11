# Cove v3 — Phase 13 (3.1, shared basics): prompts for Claude Code

*7 Dec 2026.* Second phase of Cove 3.1, after Home (Phase 12). Design source: Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove 5 Dec" (`688:11175`). Change log with the specs: `docs/cove-v2-handoff/06-changes-after-handoff/cove-v2-changes-after-handoff.md` (entries 12, 14, 26, 28, 40, 45, 46, 70, 72, 78 are this phase). Plan and decisions: `claude/cove-v3-next-update-plan.md` (in the Cove project).

**Read first, every prompt.** Rules 1 to 11, "Reference values read from Figma", the decisions list and the "Version" section at the top of `product/PROMPTS-V3-PHASE0-1.md` apply to every prompt here, unchanged, with the version scheme of "Version labels" in `product/PROMPTS-V3-PHASE12.md` (alpha until launch). That includes: light only, "home" and never "The Nest", the banned words (overdue, kept except the exact allowed string "Every habit kept.", fixed costs, went out, came in), Space Mono Cove for numbers, the short-form amount rules, the five states per page, toasts with Undo, the privacy rules, and never applying a migration to the live Supabase project. Never push, merge, tag, force-push, deploy or install anything. Never run flutter run, flutter drive or any install against Saba's phone.

**Never invent copy.** Every word on screen comes from a frame or from the change log. Where a state has no frame and no words, build it with the nearest words the app already uses, mark it `PROPOSED`, and flag it in the report.

**Screens with no design (Saba's standing request, 3 Dec 2026).** Any screen, sheet, state, confirmation, empty state, toast or wording that you build without a Figma frame must be flagged for his review, every time: a `// NO-FRAME: <name>` comment at the widget, a "Built without a design" section in the prompt's report (name, where it opens, what it was built from, what to check), and the release prompt collects them into `build/reports/V3.13_unframed.md` and copies them into `review/unframed-screens/phase13/`. A NO-FRAME screen missing from a report is a bug.

**Where the frames and the prototype are.** Frame ids in the change log (for example `1117:13558`, `1118:13642`) are from Ancy's own file and do not exist in Saba's. **Match by frame name** through the Figma MCP (file `mElI3UntWaY9jLoFjymoA8`), and write the ids you found into the prompt's report so the next prompt does not search again. Exported images for each change are in `docs/cove-v2-handoff/06-changes-after-handoff/<NN-name>/` (the folders named in each prompt; use them when the MCP is not connected). The prototype is `docs/cove-v2-handoff/03-prototype/index.html`; its source has the exact numbers: `src/wave1.js` (graphs), `src/core.js` (`titleRow`), `src/wave6.js` (`whenPick`), `src/wave7.js` and `src/wave10.js` (`oneArrow`), `src/wave8.js` (month menu), `src/icons.js`, `src/style.css`. **Step 0 of every prompt:** if `docs/cove-v2-handoff/06-changes-after-handoff/` is missing, stop and say "the 5 Dec handoff pack is not in docs/cove-v2-handoff". Do not build from memory.

**Open the frames and the prototype directly (added 7 Dec).** The ids below are from Saba's file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove 5 Dec" (`688:11175`), found on 7 Dec 2026 and listed in the "Frame map" at the bottom of this doc. Every prompt starts with a "Frames" line: read each node with the Figma MCP (`get_design_context` or `get_screenshot` on the id, file key above) before you plan. If an id does not answer, match by frame name; ids found by name go into the prompt's report. A frame marked **not in the file** exists only in the exported images and the change log: build from those. The prototype is `docs/cove-v2-handoff/03-prototype/index.html` (open it in a browser). Scenarios open from the address: `index.html#today` (Wed 21 Oct, the default), `#dayone`, `#missed` (Mon 26 Oct), `#over` (Fri 30 Oct, over budget), `#monthend` (Sun 1 Nov, the report). Inside a scenario, tap through the side panel's **Try** list or the app itself; the code for each screen is in the `src/` file each prompt names. Take the prototype's numbers from its code, not from a screenshot.

## Version
Phase 12 ends at `3.1.0-alpha.3+17` (display `v3.1-alpha.3`). Phase 13 ends as `3.1.0-alpha.4+18` (display `v3.1-alpha.4`). Schema stays v22 (no prompt here adds a migration; if one turns out to need it, stop and say so).

## Decisions for this phase
Decided by Saba on 5 to 7 Dec 2026:
- Phase 13 is the small shared basics, before the larger sheet and pager work in Phase 14: one back arrow beside the title on every page you reach from a tab (14, 72, 45), the month list dropping down from the pill (45), the round **+ on a page is ink on white** and the nav's + is the one burnt add (70), widget titles in caps with an icon (70), "Others" is now "Spends" (26), spends ask for the day only (28), thicker lines in the income graph (12), new Mood and Documents icons and a bin on every Delete link (40, 46), and the tidy items (78).
- Carried from Phase 12 (decided 7 Dec): the loop between Saba and Ancy is burnt (built in V3.12s); change 70's caps widget titles with icons are in this phase; the partner's name is removed from the log line in `lib/features/profile/partner_profile_controller.dart` (around line 157); the Big days label wraps in full at larger text (`lib/v3/home/widgets/big_days_widget.dart`, around line 118).
- Not in this phase: bottom sheets for child pages, the view switch menu and "Together / Saba / Ancy" (Phases 14 and 15), who pays, Skip this month, file sync, sign-up. The Home missed stack and the Phase 12 widgets are not touched except for their titles.

**PROPOSED by Claude, built as written and flagged; Saba confirms or changes:**
1. The month menu lists the months that have spends or a budget, newest first, and scrolls past six rows. The frame shows three rows.
2. Accounts and cards keeps its current view pill until the view switch is rebuilt in Phase 15 (change 72 asks for the photo-only pill; that belongs with the view switch).
3. A spend dated more than seven days ago keeps its own date when you edit it; the "Which day?" picker offers the last seven days plus that date.
4. The Habits and Goal widgets have no caps label in Figma (the prototype has one on every widget); they get the nearest words and an icon and are flagged NO-FRAME.

## What Phase 13 builds
1. The income graph lines, and "Spends" for "Others" (V3.13a).
2. Spends ask for the day only (V3.13b).
3. One back arrow beside the title, everywhere (V3.13c).
4. The month list drops down from the pill (V3.13d).
5. One orange + per screen, and caps widget titles with icons (V3.13e).
6. New Mood and Documents icons, a bin on every Delete link, the burnt Bills widget (V3.13f).
7. Tidy and the carried small fixes (V3.13g).
8. Hardening and the release `3.1.0-alpha.4` (V3.13h, V3.13i).

## What exists today (read before you plan)
- Page header: `lib/v3/widgets/v3_page_header.dart` (`V3PageHeader`: with `onBack` it draws the back button on its own row above the title; `V3HeaderMonthPill`), `v3_back_button.dart`. Pages that call it: Money, Spends, Income, Loans, All loans, Savings, Time and the calendar pages, Routines, More. Pages that draw their own back button: Bills (`v3_bills_page.dart`), Accounts and cards, the Home photos page.
- Charts: `lib/v3/charts/v3_split_bars.dart` (the stepped income graph), `lib/v3/money/money_maths.dart` (the split's `others('Others')`), `lib/v3/money/v3_money_page.dart`, `lib/v3/income/v3_income_page.dart`.
- Spend: `lib/v3/add/v3_spend_when_picker_sheet.dart`, `v3_add.dart`, `lib/v3/spends/v3_spend_detail_page.dart`.
- Nav and its + : `lib/v3/shell/v3_nav.dart` (a detached 64 dp burnt Add circle, key `v3_nav_add`).
- Delete links: `label: 'Delete this ...'` in the loan, saving, income, to-do, paper and spend sheets and pages.
- Icons: `assets/v3/icons/` (secondary SVGs), `assets/v3/icons_primary/` (primary PNGs), `lib/v3/widgets/v3_icons.dart`, `v3_primary_icons.dart`, `v3_illustration_names.dart`.
- Home widgets: `lib/v3/home/widgets/`, `home_widget_registry.dart`, `lib/v3/widgets/v3_widget_card.dart`.

---

## V3.13a — The income graph lines, and Spends for Others

````
Do prompt V3.13a from product/PROMPTS-V3-PHASE13.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): Money 692:13559 with "Where the income went" 692:13578 (second copy 692:13803, "Expenses · the month so far" 692:13686); Income 692:14603 with "Where the pay goes" 692:14648 and "Section/Where your pay goes" 692:14372; the month reports' "sec · Income and expenses" 692:17583 (October report 692:17405). Prototype (docs/cove-v2-handoff/03-prototype/index.html, open it with the hash): `#today` → Money tab; Income opens from Money; code in wave1.js (`stepBars()`, `incomeSplit()`). Exported: 12-graph-lines/, 26-others-is-spends/.

Step 0 (see "Where the frames and the prototype are"). Look first (rule 9): Figma "Cove · Money › Where the income went" and "Cove · Income › Where the pay goes" (the only two places the stepped graph is used), and the Money Expenses split with its graph label; docs/cove-v2-handoff/06-changes-after-handoff/12-graph-lines/ (figma-where-the-income-went.png, prototype-money-income.png) and 26-others-is-spends/prototype-expenses.png; the prototype's wave1.js `stepBars()` and `incomeSplit()`. Read first: entries 12 and 26 of the change log, lib/v3/charts/v3_split_bars.dart, lib/v3/money/money_maths.dart (around line 1049, the `others('Others')` entry), lib/v3/money/v3_money_page.dart, lib/v3/income/v3_income_page.dart, lib/v3/gallery/v3_gallery_screen.dart, and every place the split's labels reach a screen reader. Say in 8 to 12 lines your plan before writing code.

Why (Ancy, 29 Nov and 4 Dec): "can you increase the thickness of the lines in this bar?" and "in expenses what does Others mean? Can we say spends?" Others is the day-to-day spends you add in Spends; Expenses = Bills + Loans + Spends.

1. Thicker lines (12). In the stepped graph each block's vertical lines are **2 px wide** (were 1) with a **3 px gap**, so they are still 5 px apart start to start. Every block keeps its width and the steps stay lined up; no block runs into the next (Ancy caught an overlap when the gap was 4). The single Saved line is 2 px too. The rule on top of each block stays 1 px. Colours unchanged (Left burnt, Saved green, Spends ink, Loans mid, Bills blue). A block's lines stop 2 px inside its rule's end, so a 2 px line never pokes past the edge. Read the exact numbers from the prototype's `stepBars()` and the frame, not from this text.
2. "Others" becomes "Spends" (26) everywhere the Money and Income graphs and the Expenses split show it: the graph label, the split label, the legend if any, the semantics label. Do not rename stored data, enum names that are persisted, analytics keys or exports; change the display string and, if the enum's `label` is also used for sorting or storage, add a separate display label. The to-do and spend **category** called "Others" (`V3CategoriesPage.others`, a category the user can pick) is a different thing: do not change it, and say that you checked.
3. Tests: the line width and gap at 1x and 3x (pixel probe: two 2 px lines, a 3 px gap, 5 px pitch), no overlap between neighbouring blocks across 10 sample splits (including a very small block and a block of one line), the Saved single line, the rule still 1 px, the lines stop 2 px inside the rule; the label reads "Spends" on Money (graph and Expenses split) and Income, in the semantics too; the category "Others" is unchanged; grep test that no screen string says "Others" for the split. Goldens: Money's graph and Expenses split, Income's Where the pay goes, at 393 and 320 wide.
Compare after (rule 10): both graphs and the Expenses split against their frames.
tool/check.sh exit 0. Commit: feat(v3): thicker income graph lines, and Spends for Others.
````

## V3.13b — Spends ask for the day only

````
Do prompt V3.13b from product/PROMPTS-V3-PHASE13.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · Add · Spend · 2a When picker" 692:18643; "Cove · Spends · Spend · Toit · sheet" 692:16547; "Cove · Spends · Edit spend (Toit)" 692:16751; "Cove · Spends · Day sheet · Wed 21 Oct" 692:15374; the new-spend flow's "Same spend · 3 Not added" 692:19395. Prototype (docs/cove-v2-handoff/03-prototype/index.html, open it with the hash): `#today` → Spends → +; code in wave6.js (`whenPick`, `addSpend2`, `spend`). Exported: 28-spends-by-day/.

Step 0. Look first (rule 9): Figma "2a When picker" (title "Which day?", no time wheel) and the "When" values in "2 Whose and how", the Spend page and Edit spend; docs/cove-v2-handoff/06-changes-after-handoff/28-spends-by-day/ (figma-which-day.png, prototype-which-day.png); the prototype's wave6.js `whenPick`, `addSpend2`, `spend`. Read first: entry 28 of the change log, lib/v3/add/v3_spend_when_picker_sheet.dart, lib/v3/add/v3_add.dart and the add-spend sheets, lib/v3/spends/v3_spend_detail_page.dart, the Edit spend sheet, "Add again", the spend model (how the time of day is stored, who reads it: the day's list order, duplicate detection, the activity and notification text), and every place a spend's time is shown (grep for the time format used with spends). Say in 10 to 14 lines your plan, and which screens show a spend's time today, before writing code.

Why (Ancy, 4 Dec): "is time really required for spend?" No: the day drives the daily budget, the calendar and the month; nothing changes with the hour.

1. The When row on Add a spend and Edit spend reads "Today", or "Mon 19 Oct" for another day. The picker is titled **Which day?**: the last seven days, then Done. The time wheel and its label are gone; the sheet is shorter (follow the frame's height).
2. Cove still keeps the time a spend was added, quietly, to order a day's list and to spot the same spend twice, but never asks for it. A spend added for an earlier day takes the time it was entered (or 12:00, whichever the code does today for backdated spends; say which and keep ordering stable). No schema change.
3. The Spend page, the spend rows, the activity feed, the notification text and the Today list show the date only, never a time, for spends. Bills, plans, routines, reminders and anything else that has a real time keep it: list every place you changed and every place you left.
4. PROPOSED 3: a spend dated more than seven days ago keeps its own date when edited; the picker then offers the last seven days plus that date. Flag it.
5. Existing spends are untouched. Editing an old spend's date still works. Month, day and budget totals do not change for the same data (prove it with a test over a month of fixture spends before and after).
6. Reduce Motion and the sheet's other behaviour stay as today. Screen reader: "When, Today" and the picker's rows are readable ("Monday 19 October"); text at 200 percent on 320 x 568.
7. Tests: the picker shows seven days and no time wheel; Today and a past day on the When row; saving keeps the day and the quiet time; the detail page, rows and activity show no time for a spend; the same-spend duplicate check still works; the order within a day is stable; an old spend's edit (PROPOSED 3); a bill and a plan still show their times; budget and calendar totals identical before and after. Goldens: the picker and the When row, the Spend page, at 393 and 320.
Compare after (rule 10): the picker against "2a When picker" and the Spend page against its frame.
tool/check.sh exit 0. Commit: feat(v3): spends ask for the day only.
````

## V3.13c — One back arrow beside the title, everywhere

````
Do prompt V3.13c from product/PROMPTS-V3-PHASE13.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): Bills 692:19967 (Ancy's reference for the arrow); Spends v2 692:15601 (Daily tab 692:15754, Spends tab 692:15938, Ancy's card 692:16118); Loans "10 Loans (all 19)" 692:20558; Savings Goals tab 692:28297 and Portfolio tab 692:27854; Routines 692:38905; Habits 692:39797 (Ancy 692:40878, Together 692:41137); To-do 692:42849 (Goa packing 692:42905); Mood 692:43034; Documents 692:44177 (Locked 692:46619, No screen lock 692:46691, Edit folders 692:46528); Accounts and cards 692:44630 (with Stopped 692:32843); Categories 692:13295; Close early 692:23488; Notifications 692:47252; spend Category sheet 692:16264; day-one pages from a tab: Income 692:48135, Bills 692:48182, Loans 692:48240, Savings 692:48298, Time 692:48356, Routines 692:48410, Habits 692:48464, To-do 692:48518, Mood 692:48572, Documents 692:48626, Accounts and cards 692:48680, Spends 692:18413, Money 692:48081. Prototype (docs/cove-v2-handoff/03-prototype/index.html, open it with the hash): `#today`, then More, Time and Money tabs; `#dayone` for the day-one pages; code in core.js (`titleRow`, `back`) and wave10.js (`oneArrow`). Exported: 14-back-arrows/, 72-one-arrow/, 45-one-arrow-month-dropdown/.

Step 0. Look first (rule 9): Figma, by name: "Cove · Bills" (Ancy's reference), the Spends, Loans and Savings headers, "Cove · Routines", "Cove · Habits" (all three views), "Cove · To-do", "Cove · Mood", "Cove · Documents" (the stack, an open folder, Locked, No screen lock, Edit folders), "Cove · Accounts and cards", "Cove · Categories", "Cove · All loans", "Cove · Close early", and the day-one pages opened from a tab; the exported images docs/cove-v2-handoff/06-changes-after-handoff/14-back-arrows/, 72-one-arrow/ (figma-routines.png, figma-habits-together.png, figma-todo.png, figma-accounts.png, figma-categories.png, prototype-headers.png, prototype-routines.png) and 45-one-arrow-month-dropdown/; the prototype's core.js `titleRow(title, sub)` and `back()`, wave10.js `oneArrow()`, style.css `.ttl`, `.ttl-t`, `.ttl-sub`, `.hdr-b`. Read first: entries 14, 45 (the "One back arrow" part) and 72 of the change log, lib/v3/widgets/v3_page_header.dart and v3_back_button.dart, every page that builds `V3PageHeader`, `V3BackButton` or its own back row (grep: Bills, Accounts and cards, Home photos, the Habits and To-do pages, Documents, Mood, Notifications, Celebrations). Say in 12 to 16 lines your plan, and list every page and which header it has today, before writing code.

Why (Ancy, 4 and 5 Dec): the back arrow was only on Bills; then "why 2 arrows?"; then on Routines "arrow and then routine needs to be added right? match it with others". Today `V3PageHeader(onBack)` puts the arrow on its own row above the title.

1. One shared header, used by every page you reach from a tab. One row: the back button (40 x 40, chevron-left 24 in ink, no fill; its tap area is at least 44 x 44), a gap of 6, then the title (Urbanist Bold 32), top-aligned with the arrow (the prototype pads the title 2 px so it centres on the 40 button). The page's own controls sit on the right of the same row: the view switch, then the + (ink on white, see V3.13e), or the month pill and search on Spends. The sub-line sits under the title, lined up with it (46 in from the page margin, which is 40 + 6); Bills' sub-line ("₹1,45,907 a month") stays at the page margin where Ancy placed it. A sub-line longer than about 26 characters runs under the whole row, still 46 in, so it does not squeeze the controls. A long title wraps onto two balanced lines ("Accounts and cards"). A text action ("Mark all read") moves onto the sub-line's row, on the right. Extend `V3PageHeader` (or replace it with one component) so no page draws a back bar of its own; remove the separate back-bar rows on Bills, Accounts and cards, and any page that drew two arrows (Spends and Income opened from Money). Keep the page keys tests use (`backButtonKey` and each page's `backKey`) and say what you renamed.
2. Pages that change: Routines, Habits (all three views), To-do, Mood, Documents (the stack, an open folder, Locked, No screen lock, Edit folders), Accounts and cards, Categories, All loans, Close early, Notifications, a spend category's page, and the day-one pages opened from a tab. Habits and To-do had no back arrow in Figma; they get one, because they always open from a tab (Time › Tracker, More). Documents Locked and No screen lock show the arrow and hide only the +. Money's four pages (Spends, Bills, Loans, Savings, day one included) and Income already target this shape: bring them to the exact same component.
3. Not changed: sign-up and joining steps, Invite your partner, Profile (the photo header), the celebration pages, and the add and edit forms and sheets (they have their own bars). Text buttons that also go back ("Keep it free", "Not now") are actions, not arrows, and stay. The tab pages themselves (Home, Money, Time, More) have no arrow.
4. Where back goes (14): opened from Money (or Home, a widget, a notification): back returns there. Opened straight from the Money tab with nothing under it: back goes to Money, sliding in from the left. Keep the Cupertino swipe-back, Reduce Motion, the one-bar guard and each pushed page's selected nav place. Android's own back does the same as the arrow.
5. PROPOSED 2: Accounts and cards keeps its current view pill until the view switch is rebuilt in Phase 15; only its arrow and title row change here. Flag it.
6. Accessibility: the arrow is a button "Back" (or the page's existing label), first in reading order, the title is the page header; text at 200 percent on 320 x 568 (the controls drop under the title row as `V3PageHeader` does today, the arrow stays beside the title); nothing overlaps.
7. Tests: a guard test over every page in the list that exactly one back arrow exists (none drawn twice, none on its own row), beside the title, with the title top line within 2 px of the arrow's; the layout with a short and a long sub-line, a two-line title, a text action, the view switch and + on the right; back from a page opened from Money, from a widget, and straight from the tab; the swipe-back; semantics order; 200 percent on 320 x 568. Goldens: Routines, Habits, To-do, Mood, Documents (stack and Locked), Accounts and cards, Categories, All loans, Spends, Bills, Loans and Savings at 393 wide, plus Spends at 320.
Compare after (rule 10): every page above against its frame; list the differences.
tool/check.sh exit 0. Commit: feat(v3): one back arrow beside the title on every page.
````

## V3.13d — The month list drops down from the pill

````
Do prompt V3.13d from product/PROMPTS-V3-PHASE13.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · Spends · Month dropdown (from the October pill)" 692:18226; Money 692:13559; Spends v2 692:15601; "October report (opens once)" 692:17405; "September report (from past months)" 692:17816. Prototype (docs/cove-v2-handoff/03-prototype/index.html, open it with the hash): `#today` → Spends or Money → tap the October pill; `#monthend` for the report; code in wave8.js (`monthPill`, `moRows`, `ACT.moToggle`, `ACT.moPick`). Exported: 45-one-arrow-month-dropdown/.

Step 0. Look first (rule 9): Figma "Cove · Spends · Month dropdown (from the October pill)" (the menu is a child of it) and "Cove · Money" with the month pill; docs/cove-v2-handoff/06-changes-after-handoff/45-one-arrow-month-dropdown/ (figma-spends-month-dropdown.png, prototype-spends-month-menu.png, prototype-money-month-menu.png); the prototype's wave8.js (`monthPill`, `moRows`, `ACT.moToggle`, `ACT.moPick`, the outside-tap close) and style.css `.mo-*`. Read first: entry 45 of the change log ("Month picker" part), `V3HeaderMonthPill` in lib/v3/widgets/v3_page_header.dart, how Spends and Money open the month list today (a sheet; grep for the month sheet, the past-months report and the "runs out" budget line), the month data (spends per month, the month budget, what "Now" and "over/under budget" mean today), the Spend and Money pages, and the shadow tokens. Say in 12 to 16 lines your plan before writing code.

Why (Ancy, 5 Dec): "it should be a drop down from the October, right?" The month pill opens a small menu right under it, like the view switch, not a sheet.

1. The menu (Spends and Money; the Income page's pill if it has one, say what you found): no sheet, no dim; the page stays in view. 272 wide, its right edge on the pill's right edge, 8 below the pill. `paper`, radius 20, padding 6, two soft shadows (the frame's; if the view menu's tokens exist use them, otherwise match the frame and say which tokens you used).
2. Content: a caps label **Pick a month** (Bold 11, graphite), then one row per month, 56 high, radius 14. Each row: the month name (SemiBold 15, ink) and under it its state (Medium 13): **Now · runs out 27 Oct** in burnt, **₹1,200 over budget** in burnt, **₹3,820 under budget** in `status/good-text` (digits in Space Mono Cove); the month's total on the right (mono 15). The month you are in sits on `mist`. Footer under a hairline: **Past months open their report.** Read each state from the data the sheet used, do not invent a new rule; where the frame shows "runs out 27 Oct" use the app's existing budget-runway date; if a month has no budget, show only the total (PROPOSED, flag it).
3. PROPOSED 1: the list is the months that have spends or a budget, newest first; past six rows it scrolls inside the menu. Flag it.
4. Behaviour: the pill's chevron turns up while the menu is open. Tap a past month: the menu closes and that month's report opens (the page the sheet opened). Tap the month you are in, or anywhere else, or press Back: it closes and nothing else happens. Only one menu is open at a time (the view switch menu arrives in Phase 15; build the "one at a time" through one small controller so that Phase can plug in). The menu never covers the pill. It follows the pill when the page scrolls, or closes when the page scrolls (say which, and why).
5. Remove the old month sheet from Spends and Money (the frame archived it); delete its code, strings and tests, or leave a clear reason if another page still uses it (grep).
6. Reduce Motion: the menu appears with a short fade, no slide. Screen reader: the pill is a button "Month, October, menu"; the menu is a list, each row reads "October, Now, runs out 27 October, ₹…"; focus moves into the menu and returns to the pill; Back closes. Text at 200 percent on 320 x 568: rows grow, nothing clipped, the menu stays inside the screen.
7. Tests: open and close by the pill, by an outside tap, by the current month, by Back; a past month opens its report; the geometry (272 wide, right edges aligned, 8 below); the three state lines and colours; the current row on `mist`; the footer; the chevron turns; scroll at more than six months; one menu at a time; the old sheet is gone; reduce motion; semantics; 200 percent on 320 x 568. Goldens: Spends and Money with the menu open, at 393 and 320.
Compare after (rule 10): the open menu against the frame.
tool/check.sh exit 0. Commit: feat(v3): the month list drops down from the pill.
````

## V3.13e — One orange +, and caps widget titles with icons

````
Do prompt V3.13e from product/PROMPTS-V3-PHASE13.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): Home 692:12683, Edit 692:12819, Add a widget 692:12858; widgets Spent 692:12702, Bills 692:12703, Next plan 692:12704, Habits 692:12706, Photos 692:12708, Big days 692:12709, Goals 692:12710, Money left 692:12914, To-do (wide) 692:12747, Savings 692:12750, Loan-free 692:12749, Mood 692:12910, Documents 692:12911, Routines 692:12912, Free together 692:12913; page + buttons: "Button/plus" on To-do 692:42864 and 692:42920, the Edit Home "Plus" 692:12852. **Not in the file:** the board cards "One orange + per screen" and "Widget titles in Figma"; use the exported images and entry 70. Prototype (docs/cove-v2-handoff/03-prototype/index.html, open it with the hash): `#today` → Home, and the + on Bills, Loans, Savings, Income, Documents, Categories; style.css `.iconbtn.burnt`. Exported: 70-built-pages-1/.

Step 0. Look first (rule 9): Figma, by name, the page + buttons on Bills, Loans, Savings, Income, Documents, Categories, Spends and Habits; the board cards "One orange + per screen" and "Widget titles in Figma"; the Home widgets "Widget/Next plan", "Widget/Savings", "Widget/Big days", "Widget/Mood", "Widget/Documents", "Widget/Routines", "Widget/Free together" and the ones that already carry the caps label ("Widget/Money left", "Widget/Spent", "Widget/Bills", "Widget/To-do"); docs/cove-v2-handoff/06-changes-after-handoff/70-built-pages-1/ (figma-home-widget-labels.png, figma-loans-ink-plus.png); the prototype's style.css (`.iconbtn.burnt` draws in ink; the widget label styles). Read first: entry 70 of the change log (parts "One orange + per screen" and "Widget titles in Figma"; leave "Week lists" to V3.13g), entry 72 ("the + is ink on white, 70"), lib/v3/shell/v3_nav.dart (the Add circle), every round add button (grep: the header `+` on Bills, Loans, Savings, Income, Documents, Categories, Habits, Home photos `V3HomePhotosPage` add, any `V3RoundButton`-like widget), lib/v3/widgets/v3_widget_card.dart and each widget under lib/v3/home/widgets/. Say in 12 to 16 lines your plan, and list every round + and every widget title with its current look, before writing code.

Why (Ancy, 5 Dec): one burnt add per screen, so the eye knows where to add. The round + in the bottom bar is that one. A page's own + becomes an ink + on the white circle.

1. One orange +. Every page-level round add button (Bills, Loans, Savings, Income, Documents, Categories, Habits, Spends if it has one, the Home photos page's add and its ghost state when Home is full) draws the plus in **ink on the white circle** (the same size and shadow as today, only the plus colour changes). The nav's detached Add circle stays burnt and is the only burnt + on any screen. Not changed: primary action buttons (Save, Add it, Mark as paid, the day-one first step), which are buttons with words, not a +. If any screen has two burnt round + buttons, or a burnt + with the nav showing, list it and fix it; where a sheet or a pushed page hides the nav (check `hasBottomNav false` pages), say what its + looks like (ink as well, unless it is the only add on that screen and the nav is gone: PROPOSED, flag it).
2. Widget titles. Every Home widget's title is the caps label used by Money left, Spent, Bills and To-do: Urbanist Bold 11, +8 percent tracking, graphite, with a 14 icon before it. Next plan, Savings, Big days, Mood, Documents, Routines and Free together use it now (Next plan: calendar icon; Savings: savings; Big days: gift; Routines: repeat; Mood, Documents and Free together already have theirs: check them). Big days' second gift at the top right is hidden (read the frame). The icons come from the icon set (`V3IconKey`); if one is missing, say so and use the nearest existing one, flagged. The words are the widgets' existing titles in capitals ("NEXT PLAN", "BIG DAYS", ...); use the frame's words where a frame shows a different one.
3. PROPOSED 4: the Habits and Goal widgets have no caps label in Figma (the prototype has one on every widget). Give them the same label style with their existing titles and a 14 icon, mark `// NO-FRAME: Habits widget label` and `// NO-FRAME: Goal widget label`, and add them to the report's "Built without a design" section with screenshots.
4. Edit Home and Add a widget show the same widgets with the same titles (they draw the same implementation); the names in the Add a widget list stay as they are (they are not caps). The screen reader reads the title as a word, not letters ("Next plan"), as the widgets do today.
5. Text at 200 percent: a caps title wraps or shortens without covering the icon or the value; at 171 wide nothing clips (check "FREE TOGETHER" and "NEXT PLAN").
6. Tests: every page-level + has an ink plus and the nav's is burnt (a pixel probe), and no screen in the list has two burnt + buttons (a guard test over the pages); the primary buttons are unchanged; each widget's title style (size, weight, tracking, colour) and icon; Big days' second gift is hidden; Habits and Goal labels; the screen reader names; 171 wide and 200 percent text. Goldens: Home with every widget added, Edit Home, Add a widget, and Bills, Loans, Savings, Income, Documents and Categories headers, at 393 wide; the widgets at 171 wide.
Compare after (rule 10): the widgets against their frames and the page headers against theirs.
tool/check.sh exit 0. Commit: feat(v3): one orange + per screen, and caps widget titles with icons.
````

## V3.13f — New Mood and Documents icons, a bin on every Delete link, the burnt Bills widget

````
Do prompt V3.13f from product/PROMPTS-V3-PHASE13.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): Illustration/mood 692:48772 and Illustration/documents 692:48775; More 692:42772; Edit bill 692:20082; the Delete links ("textlink · Delete this …" and "Link · Delete this …"): category 692:13405, income 692:14328, spend 692:16804, bill 692:20196, loan 692:23481, goal 692:30486, saving 692:31273 and 692:33041, card 692:32764, account 692:32826, habit 692:42457, to-do 692:46303, paper 692:46434; the bin is the instance `icon2/trash` (for example 692:13280); Home Bills widget 692:12703 (more states in Month end 692:12976 and Payday 692:13048). **Not in the file:** `icon1/mood`, `icon1/document`, `icon2/receipt` and the burnt "Widget/Bills State=To pay"; use the SVGs and images in 40-mood-documents-icons/ and 46-bin-icon-bills-widget/ and entries 40 and 46. Prototype (docs/cove-v2-handoff/03-prototype/index.html, open it with the hash): `#today` → More (icons), an Edit form (Delete link), Home (Bills widget); code in icons.js (`I2.trash`), wave7.js section 8 (`I1P`, `ILLO`).

Step 0. Look first (rule 9): Figma "icon1/mood", "icon1/document", "icon2/trash", "icon2/receipt", "Illustration/mood", "Illustration/documents", the Delete links in the Edit bill, spend, loan, goal, saving, income, paper, habit, card, account, routine, category and today's-mood forms, and "Widget/Bills" State=To pay; docs/cove-v2-handoff/06-changes-after-handoff/40-mood-documents-icons/ (icon1-mood.svg, icon1-document.svg, figma-illustrations.png, prototype-more.png) and 46-bin-icon-bills-widget/ (figma-bills-widget-burnt.png, figma-edit-bill-delete.png, prototype-bills-widget.png, prototype-delete-this-bill.png); the prototype's icons.js `I2.trash`, wave7.js section 8 (`I1P`, `ILLO`) and the `del-link` rule, style.css `.del-link`. Read first: entries 40 and 46 of the change log, lib/v3/widgets/v3_icons.dart, v3_primary_icons.dart, v3_illustration.dart and v3_illustration_names.dart, assets/v3/icons_primary/, assets/v3/icons/, how the current Mood (a report chart) and Documents icons are used (More page, day-one illustrations, anywhere else: grep), every `label: 'Delete this` link, and the Home Bills widget (lib/v3/home/widgets/ and v3_home_data.dart: its To pay state and its other states). Say in 12 to 16 lines your plan, and list every place a Mood or Documents icon and every Delete link appears, before writing code.

Why (Ancy, 5 Dec): "can we have a better icon for documents, moods?"; "add icon for deleted"; and "is this updated in Figma? Always make sure both prototype and Figma are the same."

1. Mood and Documents icons (40). Mood: a smiling face with a grey side, burnt cheeks and three burnt sparks, replacing the report chart. Documents: an open folder with papers and a burnt lock badge (the redrawn icon1/document). Both use the primary set's language: ink outline, white faces, grey sides, one burnt accent. Bring them in from the pack's SVGs in the form the primary icon folder uses (PNG at the folder's sizes if it is PNG; if it takes SVG, say so), register them, and replace every use of the old two, including the day-one illustrations that use them (Illustration/mood, Illustration/documents) and the More page rows. If the SVG in the pack differs from the Figma component, build from Figma and say what differed. Remove the old assets if nothing else uses them.
2. Two secondary icons: **trash** (24 grid, 1.5 stroke, round caps, a lid, a handle and a tapered bin with two lines, the same family as copy and close) and **receipt**. Add them to `assets/v3/icons/` in the folder's naming, to `V3IconKey` and `V3Icons`, with the same default colour rules as their neighbours. Draw from the Figma components; the SVG for trash is in the pack's 46-bin-icon-bills-widget/ folder if present.
3. Delete links. Every "Delete this …" link has a bin before the words: bill, spend, loan, goal, saving (and SIP), income, paper, habit, card, account, routine, category, today's mood, and also the to-do and the list if they have such a link. The bin is 18, in burnt, 6 from the words, and the link stays centred as a group. One shared widget for the link, not 15 copies (find or add it and move every link to it); the confirm dialogs' own Delete buttons are not links and are not changed. Keep keys and labels (the screen reader reads "Delete this bill", not "bin").
4. The Bills widget in the To pay state (46): a `burnt` card with a white **BILLS** caps label and the receipt icon; "₹3.6K left" in white and "of ₹1.46L" at 72 percent; the date "22" in white and "Oct" at 72 percent; the paper's name (CAR INSURANCE) at 72 percent; the tick is a white ring (85 percent) with a 50 percent check. Read the exact numbers from "Widget/Bills State=To pay" and the prototype. The other Bills states (all paid, "Upcoming bills" at the month end, day one) keep their look. Check the contrast of white text on burnt (5.64:1) and the 72 percent text (say the ratio; if it fails 4.5:1 at its size, say so and show the nearest passing value, do not change it silently). The caps label comes from V3.13e; if it is not yet there, build on it.
5. Tests: both new primary icons draw at their sizes and are used where the old were (no use of the old asset remains: grep test); trash and receipt draw at 16, 20 and 24 and take colour; every Delete link goes through the shared widget (a guard test lists them) with an 18 burnt bin 6 from the text, centred; the screen reader label is unchanged; the Bills widget in each state (To pay is burnt; the others are unchanged), its contrast, the tick, 200 percent text at 171 wide. Goldens: More (Mood and Documents rows), the Mood and Documents day-one pages, an Edit bill and an Edit loan form with the link, the Bills widget in To pay and in the other states, at 393 (the widget at 171).
Compare after (rule 10): the icons against their components, the Delete link against 'Edit bill', the widget against State=To pay.
tool/check.sh exit 0. Commit: feat(v3): Mood and Documents icons, a bin on every Delete link, the burnt Bills widget.
````

## V3.13g — Tidy, and the carried small fixes

````
Do prompt V3.13g from product/PROMPTS-V3-PHASE13.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): Home Habits widget 692:12706 (the DAY tile); "Cove · Time · Week · last week" 692:41749 and "next week" 692:41660; "Cove · Habits · One miss is fine (rest days)" 692:42460; Big days widget 692:12709; "Cove · Time · Day · Ancy asks to move a plan" 692:42218 and "Plan · waiting for Ancy" 692:42161 (look here for the banner "Asked Ancy to take it"; search the text if it is not there). Prototype (docs/cove-v2-handoff/03-prototype/index.html, open it with the hash): `#today` → Time → Week; Home. Exported: 78-tidy-and-review/, 70-built-pages-1/figma-last-week-fixed.png.

Step 0. Look first (rule 9): Figma "Cove · Home" (the Habits widget), "Cove · Time · Week · last week", "Cove · Time · Week · next week", "One miss is fine", the banner "Asked Ancy to take it", and the older screens named in the change log; docs/cove-v2-handoff/06-changes-after-handoff/78-tidy-and-review/ and 70-built-pages-1/figma-last-week-fixed.png. Read first: entries 70 (the "Week lists no longer overlap" part), 78 and 73 of the change log; lib/v3/home/widgets/habit_widget.dart (the tile with DAY and the number), lib/v3/home/widgets/big_days_widget.dart (around line 118), lib/features/profile/partner_profile_controller.dart (around line 157), the "Asked Ancy to take it" banner (grep), lib/v3/time/calendar/ (the week page and its day rows), the "One miss is fine" page (lib/v3/time/habits/v3_habit_sheets.dart). Say in 8 to 12 lines your plan before writing code.

Why: Ancy's overnight check of spacing, icons and buttons (78), the week-list overlap (70), and the four carry-overs Saba decided on 7 Dec.

1. Habits widget tile: "DAY" sat on top of the number 17; put 4 between them (the prototype's fix) and check it at 171 wide and 200 percent text.
2. The banner "Asked Ancy to take it" (and any other mist banner left): a white card like the other banners (older screens pass: chips are 36 high and round, Edit has the pencil, banners are white). Check every banner and chip in the app against that rule and list what you found and what you changed.
3. Week lists: each day's letter and date no longer sit in a 10-high column that spills over the hairlines; the date columns hug their text and each row centres them. Check Week (this, last, next week) and "One miss is fine" at 393 and 320 and at 200 percent text: nothing overlaps a hairline or the nav; rows may grow, the page scrolls. Fix what overlaps.
4. Carried from Phase 12 (decided 7 Dec): (a) remove the partner's name from the log line in `partner_profile_controller.dart` (around line 157): log that the partner profile updated, with no name, no photo and no other personal data; grep the controller and its siblings for any other log line that carries a name, an amount, a mood or a paper and fix those too; add a test that fails if a log line in lib/ contains the partner's or user's name field (a simple guard over the fixtures, or a grep test with an allow list). (b) The Big days label wraps in full at larger text instead of being cut or shortened (`big_days_widget.dart`, around line 118); the tile grows in height if needed (check the Home grid copes and nothing overlaps) at 100, 130 and 200 percent text at 171 wide, and say what the maximum number of lines is.
5. A smoke sweep (PROPOSED; flag it): on the tab pages and the main pages that exist (Home, Money, Spends, Bills, Loans, Savings, Income, Time, Routines, Habits, To-do, Mood, More, Documents, Accounts and cards, Profile, Categories, All loans), a widget test that taps every visible button-like element with fixture data and checks nothing throws and the app does not end on an error screen. Keep it in a separate test file, skip elements that open the system (share, camera, file pickers), run it in under 3 minutes, and report what it found. Do not fix what it finds outside this phase's pages; list it in the report.
6. Tests for each item above; goldens: the Habits widget, Week last week and next week, One miss is fine, a banner, Big days at 200 percent, at 393 (the widgets at 171) and Week at 320.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: fix(v3): tidy spacing, week lists, no name in the log, Big days wrap.
````

## V3.13h — Phase 13 hardening

````
Do prompt V3.13h from product/PROMPTS-V3-PHASE13.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames: every id listed in V3.13a to V3.13g, plus the Frame map at the bottom of this doc.

Look first (rule 9): every screen changed in this phase next to its frame: the income graph and the Expenses split, Add a spend and the Which day? picker, every header with the new back arrow, the month menu, the round + on every page, the Home widgets with caps titles, the Mood and Documents icons, a Delete link, the burnt Bills widget, Habits widget, Week lists, Big days.

1. Compare every changed screen with its frame (rule 10). Fix every difference that is not a decision; list the rest in build/reports/V3.13h_compare.md.
2. Accessibility: screen reader names and order on every new or changed element (the back arrow beside the title on every page, the month menu, the picker, the + buttons, the widget titles, the Delete links with their bin, the Bills widget); text at 200 percent and 320 by 568 on every changed screen; tap targets 44 by 44; Reduce Motion on the month menu; no colour-only meaning. Add the new screens to the contrast and text-scale tests; the 72 percent white on burnt pair is in the contrast test with its ratio.
3. Tone and privacy: grep tests that no new string contains "overdue", "kept" (except the exact allowed string), "fixed costs", "went out", "came in" or "The Nest"; that every new string is from a frame, the change log, or flagged PROPOSED (list them in build/reports/V3.13h_wording.md, "Ancy confirms wording"); that no name, amount, mood, paper, routine or photo reaches a log, analytics event or crash report from anything new (and the partner-name log line of V3.13g stays fixed).
4. Data safety: a copy of a realistic v22 database upgrades with nothing lost (this phase adds no migration; say so and prove it with the schema version); every figure on Home, Money, Spends, Bills, Loans and Savings is identical before and after for the same data (spends keep their quiet times; the month totals do not move); old spends open and edit.
5. Performance: Home with every widget and the carousel, Spends with the month menu opening and closing, the Add a spend picker, a page push with the new header, on the V3.1g-fix benchmark; report frame times (desktop, labelled as such, unless a device is safely available; never run flutter drive against Saba's phone without --keep-app-running). The month menu must not rebuild its page on open.
6. Run the whole test suite and fix what is red. Run the v2 tests: with the v3 flag off, v2 is untouched.
tool/check.sh exit 0. Commit: test(v3): phase 13 hardening.
````

## V3.13i — Phase 13 release: 3.1.0-alpha.4

````
Do prompt V3.13i from product/PROMPTS-V3-PHASE13.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames: none.

No Figma for this prompt. Do not push, merge, tag, force-push, deploy or install anything.

1. Run the whole test suite and tool/check.sh. Fix what is red. Run the v2 tests with the v3 flag off.
2. A real-data check: open a copy of a v22 database with real v2 and v3 data and confirm nothing is lost; the new headers draw on every page you reach from a tab; the month menu lists real months with their real states; a spend added for another day keeps its day; the income graph and Expenses split draw with real numbers and say Spends.
3. Release: version `3.1.0-alpha.4+18` in pubspec, `kCoveCurrentAppVersion` set to `3.1.0-alpha.4` and the About display (`v3.1-alpha.4 (18)`) together; tool/check_version.dart must pass (say what the About row reads). Re-record only the golden tests that print the version, as in V3.12r. Schema stays v22 (no migration; say so). Changelog entry "Cove 3.1.0-alpha.4" (Outcome and Under the Hood): one back arrow beside the title, the month list drops down from the pill, one orange + per screen, caps widget titles with icons, Spends for Others, thicker income lines, spends ask for the day only, new Mood and Documents icons, a bin on every Delete link, the burnt Bills widget, tidy; what still waits for the rest of 3.1 (sheets and pickers, who pays, money, time, file sync, documents, joining and the release).
4. A new product/ROLLOUT_V3_1_ALPHA4.md for Saba: Back up now on both phones; adb install -r (never uninstall; Ancy's phone needs at least 1 GB free outside Cove); the label goes from v3.1-alpha.3 (17) to v3.1-alpha.4 (18); what to try (open Spends, Bills, Loans, Savings, Routines, Habits, To-do, Mood, Documents, Accounts and cards and look for one arrow beside each title; tap the month pill on Spends and Money and pick a past month; add a spend and pick a day; look at the + on a page against the one in the bar; look at the Home widgets' titles; open an Edit form and look at the Delete link; the Money and Income graphs); what still looks the old way; any migration or function (expected: none). The Git part: check with git which of alpha.1, alpha.2 and alpha.3 are merged and tagged; merge `feature/v3-1` at this commit (fast-forward only), push, and tag each alpha on its own release commit (`git log --grep "release: v3.1-alpha"`); say which steps cannot be undone (the push and the tags). Use the branch name the runner worked on.
5. Collect every "Built without a design" section from the Phase 13 reports and every NO-FRAME comment added in Phase 13 into build/reports/V3.13_unframed.md (name, where it opens, built from, screenshot at 393 wide in build/compare/V3.13i/unframed/, what to check). A NO-FRAME screen missing from a report is a bug: add it. Also copy the screenshots and the list into review/unframed-screens/phase13/ with a phase13-list.md (the folder is local to Saba's Mac and is not committed; create it if it does not exist and do not touch its other files). List build/reports/V3.13h_wording.md in the rollout.
6. Build the release APK and print the install commands; do not install.
7. Report the numbers: files added, tests added, goldens added, check.sh result, frame times, APK size change.
tool/check.sh exit 0. Commit: release: v3.1-alpha.4.
````

## What comes next
Phase 14 (child pages as bottom sheets, view then Edit, Edit and Delete everywhere, pop-ups and pickers). Then who pays, money, time, file sync, documents and the rest, and joining with the release of 3.1.

## Findings map
| Change | What | Prompt |
|---|---|---|
| 12 | thicker lines in the income graph | V3.13a |
| 26 | Others is Spends | V3.13a |
| 28 | spends ask for the day only | V3.13b |
| 14, 72, 45 | one back arrow beside the title | V3.13c |
| 45 | month list drops down from the pill | V3.13d |
| 70 | one orange +, caps widget titles | V3.13e |
| 40, 46 | Mood and Documents icons, bin on Delete links, burnt Bills widget | V3.13f |
| 70 (week lists), 78, 7 Dec carry-overs | tidy, week lists, no name in the log, Big days wrap | V3.13g |
| version | 3.1.0-alpha.4 | V3.13i |

## Frame map (Saba's file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove 5 Dec" `688:11175`)
Ids found on 7 Dec 2026. Match by name if an id has moved. Frames not listed are not in the file.
| Frame | Node id |
|---|---|
| Cove · Money (Where the income went 692:13578) | 692:13559 |
| Cove · Money · View switch (Phase 15) | 692:13784 |
| Cove · Income (Where the pay goes 692:14648) | 692:14603 |
| Cove · Spends · v2 / Daily tab / Spends tab / Ancy's card | 692:15601, 692:15754, 692:15938, 692:16118 |
| Cove · Spends · Month dropdown (from the October pill) | 692:18226 |
| Cove · Spends · October report, September report | 692:17405, 692:17816 |
| Cove · Spends · Spend · Toit (sheet), Edit spend, Day sheet | 692:16547, 692:16751, 692:15374 |
| Cove · Add · Spend · 2a When picker | 692:18643 |
| Cove · Spends · Category · Eating out (sheet) | 692:16264 |
| Cove · Spends · Bills, Bill · Edit (Cook) | 692:19967, 692:20082 |
| Cove · Loans · 10 Loans (all 19), 11 Close early | 692:20558, 692:23488 |
| Cove · Savings · 1 Goals tab, 2 Portfolio tab | 692:28297, 692:27854 |
| Cove · Time · Routines | 692:38905 |
| Cove · Time · Habits, Ancy (read only), Together | 692:39797, 692:40878, 692:41137 |
| Cove · Time · Week · next week, last week | 692:41660, 692:41749 |
| Cove · Habits · One miss is fine (rest days) | 692:42460 |
| Cove · More, To-do · General, Mood | 692:42772, 692:42849, 692:43034 |
| Cove · More · Documents, Locked, No screen lock, Edit folders | 692:44177, 692:46619, 692:46691, 692:46528 |
| Cove · More · Accounts and cards (with Stopped) | 692:44630 (692:32843) |
| Cove · More · Categories (a row swiped open) | 692:13295 |
| Cove · Profile · Notifications | 692:47252 |
| Cove · Home, Edit, Add a widget | 692:12683, 692:12819, 692:12858 |
| Widget/Spent, Bills, Next plan, Habits | 692:12702, 692:12703, 692:12704, 692:12706 |
| Widget/Photos, Big days, Goals, To-do (wide) | 692:12708, 692:12709, 692:12710, 692:12747 |
| Widget/Savings, Loan-free | 692:12750, 692:12749 |
| Widget/Mood, Documents, Routines, Free together, Money left | 692:12910, 692:12911, 692:12912, 692:12913, 692:12914 |
| Illustration/mood, Illustration/documents | 692:48772, 692:48775 |
| Delete links (category, income, spend, bill, loan, goal, saving, card, account, habit, to-do, paper) | 692:13405, 692:14328, 692:16804, 692:20196, 692:23481, 692:30486, 692:31273, 692:32764, 692:32826, 692:42457, 692:46303, 692:46434 |
| icon2/trash (an instance of it) | 692:13280 |
| Day one: Home, Money, Income, Bills, Loans, Savings | 692:48018, 692:48081, 692:48135, 692:48182, 692:48240, 692:48298 |
| Day one: Time, Routines, Habits, To-do, Mood, Documents, Accounts and cards | 692:48356, 692:48410, 692:48464, 692:48518, 692:48572, 692:48626, 692:48680 |
| Cove · Spends · Day one | 692:18413 |
| **Not in the file** | icon1/mood, icon1/document, icon2/receipt, Widget/Bills State=To pay (burnt), the board cards "One orange + per screen" and "Widget titles in Figma", the banner named "Asked Ancy to take it": build from the exported images in `docs/cove-v2-handoff/06-changes-after-handoff/` and the change log |
