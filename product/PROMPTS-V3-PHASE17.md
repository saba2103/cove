# Cove v3 — Phase 17 (3.1, Time): prompts for Claude Code

*9 Dec 2026.* Sixth phase of Cove 3.1, after Home (12), the shared basics (13), sheets, pop-ups and pickers (14), who pays and the view switch (15) and Money (16). Design source: Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove 5 Dec" (`688:11175`). Change log with the specs: `docs/cove-v2-handoff/06-changes-after-handoff/cove-v2-changes-after-handoff.md` (entries 31, 38, 39, 54, 62, 64, 71, 73, 75 (week strip only) and 76 (week arrows and routines line only) are this phase; 74 was built in V3.15b). Plan and decisions: `claude/cove-v3-next-update-plan.md` (in the Cove project).

**Read first, every prompt.** Rules 1 to 11, "Reference values read from Figma", the decisions list and the "Version" section at the top of `product/PROMPTS-V3-PHASE0-1.md` apply to every prompt here, unchanged, with the version scheme of "Version labels" in `product/PROMPTS-V3-PHASE12.md` (alpha until launch). That includes: light only, "home" and never "The Nest", the banned words (overdue, kept except the exact allowed string "Every habit kept.", fixed costs, went out, came in), Space Mono Cove for numbers, the five states per page, toasts with Undo, the privacy rules, and never applying a migration to the live Supabase project. Never push, merge, tag, force-push, deploy or install anything. Never switch branches (stay on `feature/v3-1`). Never run flutter run, flutter drive or any install against Saba's phone.

**Never invent copy.** Every word on screen comes from a frame or from the change log. Where a state has no frame and no words, build it with the nearest words the app already uses, mark it `PROPOSED`, and flag it in the report.

**Screens with no design (Saba's standing request, 3 Dec 2026).** Any screen, sheet, pop-up, state, confirmation, empty state, toast or wording that you build without a Figma frame must be flagged for his review, every time: a `// NO-FRAME: <name>` comment at the widget, a "Built without a design" section in the prompt's report (name, where it opens, what it was built from, what to check), and the release prompt collects them into `build/reports/V3.17_unframed.md` and copies them into `review/unframed-screens/phase17/`. A NO-FRAME screen missing from a report is a bug.

**Where the frames and the prototype are.** Frame ids in the change log (for example `1134:13924`) are from Ancy's own file and do not exist in Saba's. The ids in the "Frame map" at the bottom of this doc are Saba's, found on 9 Dec 2026 by name; match by name if one has moved, and write any new id into the prompt's report. Exported images for each change are in `docs/cove-v2-handoff/06-changes-after-handoff/<NN-name>/` (use them when the Figma MCP is not connected; it often is not). The prototype is `docs/cove-v2-handoff/03-prototype/index.html`; its source has the exact numbers: `src/time.js`, `src/wave7.js`, `wave9.js`, `wave10.js`, `src/style.css`. **Step 0 of every prompt:** if `docs/cove-v2-handoff/06-changes-after-handoff/` is missing, stop and say "the 5 Dec handoff pack is not in docs/cove-v2-handoff". Do not build from memory.

**Open the frames and the prototype directly.** Every prompt starts with a "Frames" line: read each node with the Figma MCP (`get_design_context` or `get_screenshot`, file key above) before you plan. If the MCP does not answer, use the exported images and say so in the report. Take the prototype's numbers from its code, not from a screenshot.

**Audit before you build.** Time was built in Phases 7 to 11 and already has much of what the 5 Dec frames show. Every prompt below begins with Step 0 and an audit: for each item, open the frame, open the screen in the app (golden or widget test), and write one line, **has it / differs / missing**. Build only what differs or is missing. Do not rebuild a screen that already matches; do not delete a working screen to rebuild it.

**This phase runs straight on from Phase 16.** Saba skipped the Phase 15 and Phase 16 reviews; the runner does not pause between V3.16k and V3.17a. Start from the Phase 16 release commit (`release: v3.1-alpha.7`). Every figure on a shared page follows the Phase 15 view switch (Together, Saba, Ancy) and the `resolveWhoPaysForViewer` rule for "You".

## Version
Phase 16 ended at `3.1.0-alpha.7+21`. Phase 17 ends as `3.1.0-alpha.8+22` (display `v3.1-alpha.8`). Schema stays v22 (no prompt here adds a migration; if one turns out to need it, stop and say so).

## Decisions for this phase
Decided by Saba and Ancy on 4 to 8 Dec 2026:
- **Time opens on the calendar's Day view** (entry 39). The old Time page (Next up, the day strip, Routines today, the three doors) is retired. Routines are reached from a section at the foot of the Day view (entries 62, 71); Habits from Home, the Day view and the Routines page as today.
- **Routines at the foot of Time are one hairline with one dot per routine** (entry 71, which replaces the cards of 62 and the two-depth timeline of 64). Do not build 62's cards or 64's drop lines.
- **A past day says how it went, a later day says what is free** (entry 54); the Week header carries no links, only arrows on the label row (entry 76).
- **Type sizes:** events 14, month dates 16, week-strip dates 17, in Space Mono Cove for digits (entries 31, 38, 75).
- Already built, only checked here: the view switch on Time, Calendar, Routines and Habits (V3.15b), Habits opens on your own view (74).
- Not in this phase: file sync, Documents (its folder open-and-close motion in 75 and the taller folder tabs in 76 go to Phase 19), the To-do, Mood and Documents batch (55), joining and sign-up.

**PROPOSED by Claude, built as written and flagged; Saba confirms or changes (tracker p17a):**
1. **"Habits today" with "Tracker →"** at the top of the Day view's foot, above Routines (the prototype shows it, Figma's Day view 692:33260 does not yet). It is the way into the Habits page from Time now that the old Time page is gone. NO-FRAME.
2. **Day one for Time** (a new couple with no plans, routines or habits): the Day view's empty state (frame 692:42650) with the three starters the old page had (Add a plan, Add a routine, Start a habit). NO-FRAME.
3. **The old Time page's three doors** (Calendar, Routines, Habits) have no replacement row; the Day / Week / Month control is the calendar door, the foot section is the routines door, "Tracker →" is the habits door.
4. **Past-day greying** of plans (entry 54 says "Past plans are greyed") uses the existing grey card colour with the title in graphite; no other change.
5. **Remind Ancy** (a button on the waiting plan sheet) sends one gentle notification through the existing notify path ("Ancy asked about <plan>" in the words the app already uses for asks), at most once an hour per ask. PROPOSED, NO-FRAME for the notification text.
6. **Can't today** on a hand-over ask answers the ask with no, quietly (Ancy sees "Can't today" on her side the way she sees "Keep <day>" on a move). PROPOSED.

## What Phase 17 builds
1. Time opens on the Day view; the old Time page retires; Habits today and the way to Routines (V3.17a).
2. Type sizes: events 14, month dates 16, week-strip dates 17 (V3.17b).
3. The Day view on a later day and a past day (V3.17c).
4. The Week view: arrows on the label row, next week, last week (V3.17d).
5. Routines at the foot of Time: the hairline of today's routines (V3.17e).
6. Habits as the frame shows it (V3.17f).
7. Habits extras and the edit forms: One miss is fine, Stopped, A habit sticks, Edit routine, Edit habit (V3.17g).
8. Asking Ancy: Ask Ancy first, Waiting for Ancy, your own clash, move and hand-over asks, Home's ask card (V3.17h).
9. Empty days, weeks, months, routines, habits, and the Couldn't load line; Ancy's view sub-lines (V3.17i).
10. Hardening and the release `3.1.0-alpha.8` (V3.17j, V3.17k).

## What exists today (read before you plan; checked 9 Dec, before the audit)
- **The Time tab opens the old page.** `lib/v3/shell/v3_shell.dart` (around line 201) returns `V3TimePage` (`lib/v3/time/v3_time_page.dart`, 940 lines: Next up, the day strip, Routines today with the tick, "All routines", the three doors). The Calendar is `lib/v3/time/calendar/` (`v3_calendar_day_page.dart` 1,483 lines, `v3_calendar_week_page.dart`, `v3_calendar_month_page.dart`, `calendar_header.dart` with the Day / Week / Month control and the who pill, `calendar_range_data.dart` with "This week / Next week / Last week" labels, `calendar_timeline.dart`).
- **Built already in Phases 7 to 11 (check each against its frame):** the asks (`lib/v3/time/asks/`: `ask_data.dart`, `ask_writer.dart`, `v3_ask_card.dart`, `v3_clash_card.dart`), the own-clash pop-up (`add_plan/v3_own_clash_popup.dart`), "Ask Ancy" in the add-plan flow and on a clash, a `V3WaitingCard` in `sheets/v3_plan_sheet.dart`, the hand-over sheet (`handover/v3_hand_over_sheet.dart`, has "Take it"), Free together (`free_together.dart`, used by Week and Home), the One miss is fine page (`habits/v3_habit_sheets.dart`, `habit_maths.dart`), Habit sticks (`habits/habit_sticks.dart`, `v3_habit_sticks_page.dart`: a celebration page and a quiet card titled "<Habit> stuck"), a Stopped list at the foot of Habits marked `NO-FRAME` (`habits/v3_habits_page.dart` around line 524), Together cards on Habits (V3.15b), and these empty lines: "Nothing planned yet. The evening is yours." (Day), "Nothing planned in <Month>." and "No plans. A good day to keep free." (Month), "Nothing planned yet." (old Time page).
- **Not in the app yet** (grep `lib/v3`, 9 Dec; check each again before you build it, keep what exists): "HOW IT WENT", "IT STUCK", "Remind Ancy", "Cancel the ask", "Can't today", "Start again", "THE WEEK AHEAD", "THE WEEK GONE", "An empty week", "No routines yet", "No habits yet", "Couldn't load Ancy's plans", "Habits today", an "All routines →" on the Day view.
- **Type sizes to check:** event titles in `calendar_timeline.dart` use `V3Text.cardTitle`; month dates and week-strip dates in the month and day pages use `V3Text.monoCaps` sizes for layout; the frames want 14, 16 and 17. Find the real sizes first.
- **Phase 15 left two things for this phase:** the old Time page shows no view pill (change 39 retired it: it goes away with the page), and `RoutineFilter` may be dead code (V3.15j said so; delete it only if nothing imports it).

---

## V3.17a — Time opens on the Day view

````
Do prompt V3.17a from product/PROMPTS-V3-PHASE17.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · Calendar · 1 Day" 692:33260 (its `Title row` 692:33262, `Week strip` 692:33279, `Routines · door to all routines` 692:33794), "Cove · Time · Empty · an empty day" 692:42650, "Cove · Time · Empty · Routines, empty" 692:42698, "Cove · Time · Empty · Habits, empty" 692:42723. Prototype: `#today`, the Time tab; code in `wave7.js` §7 (the Day view is the Time tab) and `wave10.js` `timeRoutinesDoor()` (`SCREENS.time`). Exported: 39-time-opens-on-calendar/, 62-time-routines-door/.

Step 0. Look first (rule 9): the frames and the folders above. Read first: entries 39, 62 and 72 of the change log; `lib/v3/shell/v3_shell.dart` and `v3_nav_host.dart` (how the Time tab and its back stack work), `lib/v3/time/v3_time_page.dart`, `time_page_data.dart`, `time_page_providers.dart`, `lib/v3/time/calendar/v3_calendar_day_page.dart`, `calendar_header.dart` (the segment control, the who pill and `V3CalendarWhoNotifier`), every place that opens `V3TimePage` or pushes the Routines or Habits page (Home widgets, notifications, `v3_home_actions.dart`, the deep links). Say in 12 to 16 lines your plan, before writing code.

Why (Ancy, entry 39): "why is routine in front?" The Time tab is the calendar's Day view; routines sit in the schedule by time and have their own section at the foot.

1. **The Time tab opens the Day view** (today, with the Day / Week / Month control, the week strip, the who pill from Phase 15, the schedule). The Day view keeps its own back-stack rules: a tab root has no back arrow; the view switch holds inside the Time tab and goes back to Together when you leave it (V3.15b).
2. **The old Time page retires.** `V3TimePage` is no longer reachable. Move anything it still owns that another screen uses (the routine tick and its 5-second Undo, `formatClockWithMinutes`, `formatTimePageDate`) to the files that use them; delete what nothing imports (and `RoutineFilter` if dead); keep tests honest: tests of the old page's data (`time_page_data.dart`) that still describe live behaviour move to the Day view's providers, the rest go with the page. Home's Routines widget, the notifications and every deep link that opened the old page open the Day view, and ones that opened Routines or Habits still open those pages.
3. **"Habits today" and "Tracker →"** (PROPOSED, NO-FRAME): a section above the Routines section (V3.17e) at the foot of the Day view, a header with **Tracker →** on the right (like the prototype's Time), a line "<n> left today" and today's habits as the Day view already lists them, one tap opens the Habits page. It follows the view switch. Do not show it when there are no habits.
4. **Day one for Time** (PROPOSED, NO-FRAME): a couple with no plans, routines or habits sees the empty day (frame 692:42650: its words are in V3.17i) with the three starters the old page had (Add a plan, Add a routine, Start a habit). Build the starters from the nearest existing day-one pattern (`lib/v3/widgets/v3_day_one.dart`); flag it.
5. **Phase 15's leftovers:** the old page's missing pill goes away with it; check the Day view's pill menu against frame 692:36833.
6. Accessibility, 200 percent on 320 x 568, screen reader order: the Day view reads its title, the view, the strip, the schedule, then Habits today and Routines.
7. Tests: the Time tab opens the Day view; each deep link and Home widget lands where it did; the tick and its Undo still work from the Day view's routine rows; the view holds inside Time and resets on leaving; day one; Habits today shows and hides. Goldens: the Time tab (today, Saba's view, Together) and Time day one, at 393 and 320.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): Time opens on the calendar day view.
````

## V3.17b — Type sizes: events 14, month dates 16, week-strip dates 17

````
Do prompt V3.17b from product/PROMPTS-V3-PHASE17.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · Calendar · 1 Day" 692:33260 (the `Week strip` 692:33279), "2 Week" 692:34010, "3 Month" 692:34319, "4 Day · earlier today open" 692:34548, "8 Day · You" 692:35861, "Cove · Calendar · Day · Fri 23 clash" 692:38577. Prototype: `style.css` `.evt` (14), `.evt.ghost` (13), `.cal-n` (16), `.wn` (17); `boot.js` leaves `.evt`, `.cal-n` and `.wn` out of the 13 / 15 / 17 type steps. Exported: 31-calendar-events-14/, 38-month-dates-16/, 75-week-dates-folder-motion/ (the week strip part).

Step 0. Look first (rule 9): the frames and folders. Read first: entries 31, 38 and 75 (week strip only) of the change log; `lib/v3/time/calendar/calendar_timeline.dart` (plan, habit, routine and birthday cards), `calendar_agenda.dart`, `v3_calendar_day_page.dart` (the week strip), `v3_calendar_week_page.dart`, `v3_calendar_month_page.dart`, `lib/v3/theme/v3_type.dart`. Find the real size, weight and font of each item today and list them in 8 lines before writing code.

Why (Ancy): "can the font sizes in the calendar event be 14pt? It's kind of big." / "numbers can be a bit smaller, 16pt is enough." / "can the font sizes be a bit smaller?" (week strip).

1. **Events at 14** on every calendar surface (Day, Week, Month's selected day, You and Ancy views, Ancy asked you, Plans only, the Fri 23 clash): plan titles SemiBold 14 (were 15), habit titles Medium 14 (were 15 to 16), birthday titles SemiBold 14, digits inside titles too ("Cook at home, 2 of 5"). **Routines stay 13** with their times in Space Mono 11. Hour labels and the rest of each page are unchanged. Add the sizes as named styles in `v3_type.dart` if they are not there; do not change `V3Text.cardTitle` for the rest of the app.
2. **Month dates** are Space Mono Cove **16** (were 17 in the build or 20 in the old frame). The selected day's white tile and the burnt today are unchanged. Make sure a 7 x 6 grid still fits 320 wide at 200 percent text (the date may wrap its tile; the tile grows, the date does not clip).
3. **Week-strip dates** are Space Mono Cove **17** (were 22). The day letters (Bold 12) and the dots stay. The white box around the picked day has 7 above and below and radius 12.
4. Accessibility: the sizes follow the text-scale setting as today; nothing becomes smaller than the existing 11 px floor.
5. Tests: a widget test that reads each size from the rendered text (plan, habit, birthday, routine, month date, week-strip date); goldens for Day, Week and Month at 393 and 320, and Day at 200 percent. Expect many existing goldens to change: re-record only those whose diff is a size and say how many.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): calendar type sizes (events 14, month dates 16, week dates 17).
````

## V3.17c — The Day view on a later day and a past day

````
Do prompt V3.17c from product/PROMPTS-V3-PHASE17.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · Time · Day · a later day (Sat 24 Oct)" 692:41536 (`Card · Free together` 692:41579), "Cove · Time · Day · a past day (Mon 19 Oct)" 692:41599 (`Card · How it went` 692:41642), "Cove · Calendar · 1 Day" 692:33260 (today, for comparison), "4 Day · earlier today open" 692:34548. Prototype: `wave9.js` batch 4 (`calDay` wraps: the later-day and past-day cards). Exported: 54-time/.

Step 0. Look first (rule 9): the frames and the folder. Read first: entry 54 of the change log (its "A later day" and "A past day" lines); `lib/v3/time/calendar/v3_calendar_day_page.dart` (the "Rest of today" section around line 889, the free-together figure and strip, the Now line), `calendar_timeline.dart` (the Now line), `calendar_day_data.dart` (what a day knows about itself: free windows, done counts, habits and routines done), `lib/v3/time/free_together.dart`. Say in 12 to 16 lines your plan, before writing code.

Why (Ancy, entry 54): the Day view always showed "now"; a day ahead has no now, and a day behind should say how it went, never a red mark or a score.

1. **A later day** (any day after today): no Now line. A **FREE TOGETHER** card in place of "Rest of today": the free window as the frame shows it ("7 to 10 PM · 3 h"), and, when nothing is planned for both, "Nothing planned for both of you yet. Add a plan to keep it." Use the existing free-together maths for that day (the whole day from the earliest start the page already uses). With the view on one person the card says "free" and not "free together", as today's page does.
2. **A past day** (any day before today): no Now line. A **HOW IT WENT** card: the big figure **6** of 7 done, and the line "Habits 3 of 4 · routines 3 of 3. Gym was the one that slipped." The figure counts plans, habits and routines of the shown person (or both) that were done or kept that day; the line names counts by kind and, when exactly one thing did not get done, its name; two or more: "Two slipped." (PROPOSED words, NO-FRAME, flag); none: "All of it done." (PROPOSED, NO-FRAME). Never red, never a percentage. **Past plans are greyed** (PROPOSED rule 4 above).
3. **Today** keeps its Now line, "Rest of today" and the strip, unchanged; a day with nothing planned in the past says "Nothing was planned." (exists today).
4. The week strip, the who pill and the schedule below behave as today on every day. Moving between days is smooth and the card updates with the day.
5. Follows the view switch: HOW IT WENT in Ancy's view counts Ancy's own habits and routines and the shared plans.
6. Accessibility, 200 percent on 320 x 568, no colour-only meaning; the cards read as one sentence each.
7. Tests: a later day with and without plans; a past day with all done, one slipped, two slipped, none planned; today unchanged; the Now line is absent off today; Saba, Ancy and Together. Goldens: later day and past day in Together, past day in Ancy's view, at 393 and 320.
Compare after (rule 10): each against its frame; list the NO-FRAME words.
tool/check.sh exit 0. Commit: feat(v3): the day view on a later and a past day.
````

## V3.17d — The Week view: arrows, next week, last week

````
Do prompt V3.17d from product/PROMPTS-V3-PHASE17.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · Calendar · 2 Week" 692:34010 (`Label row` 692:34031, `Dates + arrows` 692:34033), "9 Week · You" 692:36331 (`Dates + arrows` 692:36353), "Cove · Time · Week · next week" 692:41660 (`Label row · week` 692:41680, `Dates + arrows` 692:41682, `Card · Free together` 692:41692), "Cove · Time · Week · last week" 692:41749 (`Label row · week` 692:41769, `Dates + arrows` 692:41771), "Cove · Time · Week in Ancy's view" 692:41916. Prototype: `time.js` `wkArrows()`; `wave9.js` `calWeek` wrap; `style.css` `.wk-r`, `.wk-arr`. Exported: 54-time/, 76-week-arrows-ticks-tabs/.

Step 0. Look first (rule 9): the frames and folders. Read first: entries 54 ("Next week / last week") and 76 ("Week") of the change log; `lib/v3/time/calendar/v3_calendar_week_page.dart`, `calendar_range_data.dart` (the week range, `isPastWeek`, `isThisWeek`, `freeFrom`, the labels around line 62), `calendar_header.dart`, `calendar_providers.dart` (how the week moves today). Say in 12 to 16 lines your plan, before writing code.

Why (Ancy, entries 54 and 76): next and last week need their own cards; the "Last week · This week · Next week" links crowded the header ("what is this? crowded. don't add it here") and she asked for arrows on the label row instead.

1. **The header carries no week links.** Title, view switch and the Day / Week / Month control only. The "‹ Last week · This week · Next week ›" row from entry 54's first version is not built.
2. **Arrows on the label row.** ‹ › (16, ink, 16 apart) at the end of the week's label row, after the dates, like the month arrows on Habits: **REST OF THE WEEK · 21 TO 25 OCT ‹ ›** this week; **THE WEEK AHEAD · 26 OCT TO 1 NOV ‹ ›** next week; **THE WEEK GONE · 12 OCT TO 18 OCT ‹ ›** last week. They step one week at a time, in both directions, so from next week ‹ goes back to this week. The tap target is at least 44 square even though the glyph is 16.
3. **Next week:** a **FREE TOGETHER** card ("11 h in 4 evenings" as the frame shows; the figures are real: free time together across the week, and the number of evenings it falls on) and then one row per day with its plan or "Free" / "Nothing planned".
4. **Last week:** a done card (**41** of 46 done: plans, habits and routines done of those that were due that week) and then one row per day, as the frame shows. No red, no score, no percentage.
5. **This week** keeps its bars and "Day by day" (V3.7e), only with the arrows added.
6. Follows the view switch ("Ancy's week" sub-line is V3.17i); a week ahead or behind in Ancy's view counts Ancy's own habits and routines and the shared plans.
7. Accessibility, 200 percent on 320 x 568: the arrows have labels ("Last week", "Next week") and the label row wraps without the arrows leaving the row.
8. Tests: stepping across a month end and a year end; back from next week; next and last week figures from fixtures; the empty next week (words in V3.17i); Saba, Ancy, Together. Goldens: this week, next week, last week, at 393 and 320.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): week arrows, next week and last week.
````

## V3.17e — Routines at the foot of Time: one hairline, one dot each

````
Do prompt V3.17e from product/PROMPTS-V3-PHASE17.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · Calendar · 1 Day" 692:33260 with `Routines · door to all routines` 692:33794, `Timeline · today, swipe sideways (opens at next)` 692:33798 and `Line · hairline ticks (green behind you)` 692:33799; "Cove · Time · Routines" 692:38905; "Cove · Time · Routine sheet · Evening walk (yours)" 692:39034; "Cove · Time · Empty · Routines, empty" 692:42698. Prototype: `wave10.js` `timeRoutinesDoor()` (the simple version of entry 71: `RT_STEP` 128), `style.css` `.rtl-*` and `.rtl-i::before` (the ticks). Exported: 71-routines-simple/ (this is the one to build), 76-week-arrows-ticks-tabs/ (the ticks), 62 and 64 (superseded: do not build their cards, drop lines or two depths).

Step 0. Look first (rule 9): the frames and the folders. Read first: entries 62, 64, 71 and 76 ("Routines line") of the change log, in that order, noting what each replaced; `lib/v3/time/routines/v3_routines_page.dart`, `routines_data.dart`, `lib/v3/time/sheets/v3_routine_sheet.dart`, `lib/v3/time/v3_time_page.dart` (what its "Routines today" strip did, if V3.17a has not yet removed it: read V3.17a's report), the routine tick and its Undo. Say in 12 to 16 lines your plan, before writing code.

Why (Ancy, entries 62 to 76): "in the time open page how to access the routine? edit routine?"; then on the cards and the timeline, "extremely complex, keep it simple"; then "can we add line line thing here?"

1. **The section** at the foot of the Day view, below Habits today (V3.17a): a header **Routines** with **All routines →** on the right (opens the Routines page), and the line **"4 left today · 11 jobs at home"** (14 Medium, graphite, digits mono). Words and counts are real: today's routines not yet done for the shown person (or both), and the household's routine count.
2. **The line.** One 1 px hairline across; each of today's routines is a stop on it, in time order. Each stop is 128 wide: the time above the dot (Space Mono 13, graphite), a 12 px dot, the name below (Urbanist SemiBold 14, up to two lines) and the owner's photo (both for Together). **Done** is a green dot with a white check and the name in graphite. **Next** is a 3 px burnt ring, its time in burnt and "Next" beside the face. **Later** is a white dot with a mid outline. **+ New routine** is the last stop: a dashed circle on the line with the words under it, opening Add a routine.
3. **The ticks** (entry 76): the hairline is a field of 1 px ticks, 11 high, every 6 px; ticks behind the last done routine are `good` (green), ahead are `ghost`. The dots sit on top.
4. **It swipes sideways and opens with the next routine second from the left**, so what is done and what is coming both show. It runs to the phone's edges. Gone: cards, dark time tags, drop lines, the two depths, the Now line and its pill.
5. **Tap a stop** to open the routine's sheet (view first, its pencil opens Edit routine, as V3.14f built it). The tick (a done routine) is made from the sheet and from the Routines page as today; the stop itself does not tick on a tap (the sheet does), so a swipe never ticks by accident.
6. **Empty** (no routines): the words of frame 692:42698 (V3.17i); **day one** is V3.17a's.
7. Follows the view switch; Together shows both photos; Ancy's view shows Ancy's and shared routines.
8. Accessibility, 200 percent on 320 x 568: each stop reads "<time>, <name>, <owner>, done / next / later"; the horizontal list is one scrollable region with a label; no colour-only meaning (done and next also have words).
9. Tests: stops in time order; done, next and later states from an injected clock; the opening scroll position; the ticks split at the last done; + New routine; Saba, Ancy, Together; no routines; 11 routines (scroll). Goldens: the section at the start of the day, mid-day and with all done, at 393 and 320.
Compare after (rule 10): against 692:33794 to 692:33799.
tool/check.sh exit 0. Commit: feat(v3): routines at the foot of time.
````

## V3.17f — Habits as the frame shows it

````
Do prompt V3.17f from product/PROMPTS-V3-PHASE17.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · Time · Habits" 692:39797 (Saba), "Cove · Time · Habits · Ancy (read only)" 692:40878, "Cove · Time · Habits · Together" 692:41137, "Cove · Time · Habit · Morning walk · sheet" 692:40063, "Cove · Time · Habit · Gym · sheet" 692:40494. Prototype: `time.js` Habits (cells with `--k`, `.hb-key`, `.hb-row`, `habCirc()`, `last14()`), `wave7.js` (Saba's sub-line, the Together cards), `style.css` `.hcell`, `.hb-*`. Exported: 73-habits-and-positions/.

Step 0. Look first (rule 9): the frames and the folder, every png. Read first: entries 73 and 74 of the change log; `lib/v3/time/habits/v3_habits_page.dart` (`_Hero`, `_LeftLine`, `_Group`, `_HabitRowView`, `_TogetherBody`), `habits_data.dart`, `habit_maths.dart`, `habit_marks.dart`, `v3_habit_view.dart`. Audit the page against the frame in 14 lines (the month, the key, a row, the streak, the sub-line, the Together cards) and say which differ, before writing code.

Why (Ancy, entry 73): "this screen is not matching with figma design."

1. **The month.** Each past day is `paper` with one `habit/kept` (green) on top, at 0.85 times the share of that day's habits done: a full day 0.85, 2 of 3 is 0.57, 1 of 2 is 0.42, none is plain white. Days ahead are a 1 px `line` outline with no fill and the date in graphite. Today is a 2 px burnt outline over its share so far. **No outlines on past days.** The month title is SemiBold 17; the arrows are 16 with 16 between them.
2. **The key:** "None", five steps (48 by 5, radius 3, at 0, 0.21, 0.42, 0.64, 0.85), "All done". It was a gradient bar.
3. **Each habit row,** 80 high, a hairline between rows (none under a time label): the check (28): done is green with a white check; to do is white with a 1.5 `mid` outline; a weekly target is a 2.5 ring with one segment per time, done ones green and the rest ghost. Then the name (SemiBold 17), how often (Medium, graphite: "3 a week", "Every day · with Ancy"; in Ancy's view "with you"), and the last 14 days as 2 by 12 lines, 3.5 apart: green kept, `line` missed, ghost for today if still open. The streak on the right: the number in Space Mono 22, then "day streak" or "week streak" (12, graphite). Gone: the burnt streak boxes, the 14 squares with "14/14", and "· 2 of 3 this week" in the meta.
4. **Saba's sub-line** reads "4 habits" (the real count). The **Together cards** lose the flame before SABA and ANCY.
5. Ancy's view: read only (the frame), her streak and month are hers.
6. Accessibility, 200 percent on 320 x 568: each row reads its name, how often, today's state and the streak; the month reads as a summary ("12 of 21 days all done") with each day reachable; the 14-day lines have a text equivalent ("Last 14 days: 12 kept, 1 rest day.", which exists).
7. Tests: the share-to-opacity rule (1, 2 of 3, 1 of 2, 0); today's ring; days ahead; each check state; the weekly ring segments; the 14-day line; the sub-line; Together cards; a rest day shows as the Habits frames show it. Goldens: Habits in Saba's view, Ancy's view and Together, at 393 and 320.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): habits as the frame shows it.
````

## V3.17g — Habits extras and the edit forms

````
Do prompt V3.17g from product/PROMPTS-V3-PHASE17.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · Habits · One miss is fine (rest days)" 692:42460, "Cove · Habits · Stopped list at the foot" 692:42561, "Cove · Habits · A habit sticks (quiet card, 7 days)" 692:42580, "Cove · Time · A habit sticks (on the Day view)" 692:42597, "Cove · Time · Celebration · Habit sticks" 692:41515, "Cove · Time · Edit routine (Lyla and Cabo's dinner)" 692:42355, "Cove · Time · Edit habit (Morning walk)" 692:42410, "Cove · Confirm · Stop this habit" 692:41254, "Cove · Confirm · Stop this routine" 692:39582, "Cove · Picker · Pause a habit" 692:45967. Prototype: `wave9.js` batch 4 (`SCREENS.restDays`, the stopped and stick cards, the edit forms). Exported: 54-time/.

Step 0. Look first (rule 9): the frames and the folder. Read first: entry 54 ("Edit routine / Edit habit", "One miss is fine", "Stopped habits", "A habit sticks") of the change log; `lib/v3/time/habits/v3_habit_sheets.dart` (One miss is fine), `habit_maths.dart` (rest days), `habit_sticks.dart` and `v3_habit_sticks_page.dart` (the quiet card, around line 260), `v3_habits_page.dart` (the Stopped list marked NO-FRAME around line 524), `v3_habit_form.dart`, `lib/v3/time/routines/v3_routine_form.dart`, `v3_routine_sheet.dart`. Audit each of the eight items below against its frame, one line each (has it / differs / missing), before writing code.

Why (Ancy, entry 54): the developer batch closed 13 cards on Time.

1. **One miss is fine** (the page behind the Rest days row): "Miss a day and Cove uses a rest day, so the streak stays. Two a month, and they don't carry over." The month: kept days green, the rest day hatched, today ringed; then the **Used** list; "1 left in October. A second miss this month ends the streak." (the October is the real month, the counts are real).
2. **Stopped habits:** a quiet list at the foot of Habits: "Read before bed · Stopped 2 Oct · best 41 days", with **Start again** on each row (it restarts the habit with its old settings and a streak of zero; a toast with Undo). This list is marked NO-FRAME today: the frame 692:42561 now exists, so replace the NO-FRAME with the frame's design and remove the flag.
3. **A habit sticks:** a quiet card after 7 days on Habits and on the Day view, **IT STUCK** (caps label), "Morning walk, 30 days in a row" (the real habit and count: the frame's 30 is its example; use the real streak), "It's part of your day now. Cove stops nudging you about it." and **Nice** (dismisses the card; it does not come back for that habit). The celebration page (692:41515) stays as built; check that the quiet card and the page agree on the day counts and that "stuck" is not the card's title any more.
4. **Edit routine** and **Edit habit** are the forms with the Cancel · Edit … · Save bar (Phase 14, change 44) and the pickers (change 52); Stop this routine ends the form (Phase 14's confirm), and **Delete this habit** has the bin (change 46) with the line "The 23-day streak stays." (the real streak). Check the forms against the two frames; fix what differs.
5. **Pause a habit** keeps its two-week strip preview and Done (change 63 left it); check.
6. Everything above follows the view switch; Ancy's habits are read only in Saba's view of Ancy.
7. Accessibility, 200 percent on 320 x 568, no colour-only meaning (the hatched rest day has a word: "rest day").
8. Tests: the rest-day month (none used, one used, both used); the second miss ends the streak and the page says so; Start again and its Undo; the stick card shows at 7 days, hides after Nice and never returns; Edit routine and Edit habit Save and Cancel; Delete this habit and the streak line. Goldens: One miss is fine, Habits with a Stopped list, the stick card on Habits and on the Day view, Edit routine, Edit habit, at 393 and 320.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): habits rest days, stopped list, sticks and the edit forms.
````

## V3.17h — Asking Ancy: Ask first, Waiting, clashes, asks, Home's card

````
Do prompt V3.17h from product/PROMPTS-V3-PHASE17.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · Time · Add a plan · Ask Ancy first" 692:42114, "Cove · Time · Plan · waiting for Ancy" 692:42161, "Cove · Time · Your own clash (two plans at 8 PM) · pop-up" 692:42189, "Cove · Time · Day · Ancy asks to move a plan" 692:42218, "Cove · Time · Day · Ancy hands over a routine" 692:42274, "Cove · Home · Ancy asked you (top card)" 692:42330, "Cove · Calendar · 11 Ancy asked you" 692:37764, "Cove · Calendar · Add plan · Clash" 692:38855, "Cove · Calendar · Day · Fri 23 clash" 692:38577, "Cove · Time · Can you take this? (hand it over)" 692:39211, "Cove · Picker · Move a plan" 692:46070. Prototype: `wave9.js` batch 4 (`SHEETS.waiting`, `ownClash`, `askCard`). Exported: 54-time/.

Step 0. Look first (rule 9): the frames and the folder. Read first: entry 54 ("Add a plan, Ask Ancy first", "Waiting for Ancy", "Your own clash", "Ask cards", "Home") of the change log; everything in `lib/v3/time/asks/` (`ask_data.dart`, `ask_writer.dart`, `ask_providers.dart`, `v3_ask_card.dart`, `v3_clash_card.dart`), `add_plan/v3_add_plan_flow.dart`, `v3_own_clash_popup.dart`, `sheets/v3_plan_sheet.dart` (`V3WaitingCard`, around line 814), `handover/v3_hand_over_sheet.dart`, `lib/v3/time/move_plan.dart`, `lib/v3/home/v3_home_state_card.dart` (the ask card on Home, around line 231), `lib/v3/time/asks/ask_notifications.dart`. Audit each item below against its frame, one line each, before writing code.

Why (Ancy, entry 54): a plan that needs the other person's yes should say so, and a request should be easy to answer from the page you are on.

1. **Add a plan, Ask Ancy first.** A switch above the button: "It shows as Waiting for Ancy till Ancy says yes." With it on the button reads **Ask Ancy**; off, it saves the plan as today.
2. **Waiting for Ancy.** The plan sheet of a waiting plan shows Time, **Asked "2 min ago"** (the real age), a card "Waiting for Ancy · It goes on both calendars once Ancy says yes." and two buttons: **Remind Ancy** and **Cancel the ask**. Remind Ancy is PROPOSED rule 5 (one notification, at most once an hour per ask; a toast says it was sent); Cancel the ask removes the waiting plan with a toast and Undo. Neither of these two buttons exists yet.
3. **Your own clash.** Two of your own plans at the same time: the pop-up says **CLASH**, "You already have plans at 8 PM" (the real time), shows the two plans side by side with the new one dashed, then **Move one** (opens the Move it to picker, change 52) or **Keep both**. Check the existing pop-up against the frame and fix what differs.
4. **Ask cards on the Day view.** A move: "Move Movie night to Sat, 7 PM?" with **Move it** / **Keep Fri** (the real plan and times); a hand-over: "Take Lyla and Cabo's dinner tonight?" with **Take it** / **Can't today** (PROPOSED rule 6 for Can't today's answer). The card sits above the schedule till you answer.
5. **Home.** The same ask card sits above the widgets on Home till you answer (Ancy's call), then it is gone. Check it matches frame 692:42330; both phones agree on when it goes (the ask is answered on one phone and gone on the other).
6. Everything is real data: asks sync as they do today; no new table, no migration.
7. Accessibility, 200 percent on 320 x 568: the cards read as one sentence with the two actions; the dashed plan reads "new".
8. Tests: Ask Ancy first on and off; a waiting plan's sheet, Remind Ancy once and again inside the hour (the second does nothing and says so), Cancel the ask and its Undo; the own-clash pop-up with Move one and Keep both; a move ask answered yes and no; a hand-over answered Take it and Can't today; Home's card appears and goes on the other phone's answer (two viewer ids). Goldens: Add a plan with the switch, the waiting sheet, the clash pop-up, the move card, the hand-over card, Home's top card, at 393 and 320.
Compare after (rule 10): each against its frame; list the NO-FRAME words (Remind Ancy's notification, Can't today's answer).
tool/check.sh exit 0. Commit: feat(v3): asking Ancy (ask first, waiting, clash, asks).
````

## V3.17i — Empty days, weeks and months; Couldn't load; Ancy's view lines

````
Do prompt V3.17i from product/PROMPTS-V3-PHASE17.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · Time · Empty · an empty day" 692:42650, "an empty week" 692:42666, "an empty month" 692:42682, "Routines, empty" 692:42698, "Habits, empty" 692:42723, "Couldn't load (error line)" 692:42748, "Cove · Time · Day in Ancy's view" 692:41837, "Week in Ancy's view" 692:41916, "Month in Ancy's view" 692:41989. Prototype: `wave9.js` `devEmpty`, `calAny` and `calWeek` wraps. Exported: 54-time/.

Step 0. Look first (rule 9): the frames and the folder. Read first: entry 54 ("Empty and error lines", "Ancy's view") of the change log; the empty strings that exist today in `lib/v3/time/calendar/v3_calendar_day_page.dart` (around line 1267), `v3_calendar_month_page.dart` (lines 171 and 515), `calendar_range_data.dart`, `lib/v3/time/routines/v3_routines_page.dart`, `habits/v3_habits_page.dart` (`_Empty`, `_DayOne`), and the error handling in `calendar_providers.dart`. Say in 12 to 16 lines your plan, before writing code.

Why (Ancy, entry 54): every empty and error state should say something kind and one useful thing.

1. **The six lines**, exactly, in the frames' places (title, then the line):

| Where | Title | Line |
|---|---|---|
| Empty day | Nothing planned | A free day for both of you. Add a plan to keep it that way, or not. |
| Empty week | An empty week | No plans yet for either of you. Routines and habits still show on each day. |
| Empty month | No plans in <Month> yet | Birthdays and bills show up here on their own once they're in. |
| Routines | No routines yet | Add the jobs that come round, like the recycling or the dogs' dinner. Pick who owns each. |
| Habits | No habits yet | Start with one small thing you want to do every day. |
| Couldn't load | Couldn't load Ancy's plans | Yours are here. Pull down to try again. |

   The month is the real month name. "Nothing planned" for the day replaces "Nothing planned yet. The evening is yours." only for a day with nothing in any view; a day that has only routines or habits still shows them. In Ancy's view or Saba's view, the words follow the view ("for both of you" becomes "for you" / "for Ancy"; PROPOSED, flag the two variants). The old strings are removed only when a frame's line replaces them; keep "Nothing was planned." for a past day (V3.17c).
2. **Couldn't load Ancy's plans:** when Ancy's plans cannot be read (her calendar's data failed or is not yet synced), show the line above the schedule with your own plans below it, and **pull down to try again** (a refresh that re-reads her plans; no spinner longer than the refresh itself). The line is a quiet card, never red. This replaces any existing generic error on the calendar.
3. **Ancy's view sub-lines:** the Day, Week and Month sub-line reads **"Ancy's day"**, **"Ancy's week"**, **"Ancy's month"** (Saba's reads "Your day" and so on, as today's page does, if it does; the real name of the partner); in Ancy's view the page shows Ancy's plans and the shared ones, and Ancy's own habits stay with Ancy (a habit of hers shows only in her view).
4. Day one is V3.17a's; check that the empty Routines and Habits lines are what the day-one starters open into.
5. Accessibility, 200 percent on 320 x 568: each line reads as one block (title, then line); the error card has a refresh action for screen readers ("Try again").
6. Tests: each empty state from a fixture; each state in the three views; the month name; the error line with your own plans still shown and the pull-down refresh clearing it; Ancy's view sub-lines; Ancy's habits not showing in Saba's view. Goldens: the six empty states and the three Ancy's-view sub-lines, at 393 and 320.
Compare after (rule 10): each against its frame; list the NO-FRAME variants.
tool/check.sh exit 0. Commit: feat(v3): time empty and error lines and Ancy's view lines.
````

## V3.17j — Phase 17 hardening

````
Do prompt V3.17j from product/PROMPTS-V3-PHASE17.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames: none.

No Figma for this prompt. Do not push, merge, tag, force-push, deploy or install anything. Do not switch branches. Do not apply any migration to the live Supabase project.

1. **Time end to end:** open the Time tab on a fresh day one, on a day with plans, routines and habits, on a later day, on a past day, and in each of Saba's, Ancy's and Together's views; step the Week forward and back across a month and a year end; open every routine and habit from the Day view; make a plan with Ask Ancy first on one phone and answer it on the other (use two viewer ids); skip nothing, break nothing: every deep link (Home widgets, notifications, the Routines page, the Habits page) lands where it did before Phase 17.
2. **The view switch:** each screen changed in this phase in Together, in Saba's view and in Ancy's view: counts add up where they should (HOW IT WENT, the done card on last week, the free-time figures), and Ancy's habits are read only.
3. **Where each frame was matched:** a table in `build/reports/V3.17j_frames.md`: every frame in the Frame map below → built in which prompt, a screenshot at 393 in `build/compare/V3.17j/`, and any difference left.
4. Tone and privacy: grep tests that no new string contains "overdue", "kept" (except the exact allowed string), "fixed costs", "went out", "came in" or "The Nest"; that every new string is from a frame, the change log, or flagged PROPOSED (list them in `build/reports/V3.17j_wording.md`, "Ancy confirms wording"); that no plan name, routine name, habit name or photo reaches a log, analytics event or crash report from anything new (the HOW IT WENT line names a habit: check that it stays on screen only); Remind Ancy's notification carries the plan title only through the existing encrypted notify path.
5. Data safety: a copy of a realistic v22 database upgrades with nothing lost (this phase adds no migration; say so and prove it with the schema version); every figure on Home's Time widgets is identical before and after for the same data, except where the change log says it changes (list each in the report).
6. Performance: the Day view with 30 items plus the Routines line and Habits today, the Week view with 60 items, the Month view with 150 plans, on the V3.1g-fix benchmark; report frame times (desktop, labelled as such, unless a device is safely available; never run flutter drive against Saba's phone without --keep-app-running). The routine line's ticks must be one painted layer, not a widget per tick.
7. Run the whole test suite and fix what is red. Run the v2 tests: with the v3 flag off, v2 is untouched.
tool/check.sh exit 0. Commit: test(v3): phase 17 hardening.
````

## V3.17k — Phase 17 release: 3.1.0-alpha.8

````
Do prompt V3.17k from product/PROMPTS-V3-PHASE17.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames: none.

No Figma for this prompt. Do not push, merge, tag, force-push, deploy or install anything. Do not switch branches.

1. Run the whole test suite and tool/check.sh. Fix what is red. Run the v2 tests with the v3 flag off.
2. A real-data check: open a copy of a v22 database with real v2 and v3 data and confirm nothing is lost; with real data open the Time tab (today, a later day, a past day), Week (this, next, last), Month, Routines, Habits, a plan sheet, a waiting plan, an ask, and Home's Time widgets in Together, in Saba's view and in Ancy's; tick a routine from its sheet and undo it; stop a habit and start it again; confirm the numbers above each list still add up.
3. Release: version `3.1.0-alpha.8+22` in pubspec, `kCoveCurrentAppVersion` set to `3.1.0-alpha.8` and the About display (`v3.1-alpha.8 (22)`) together; tool/check_version.dart must pass (say what the About row reads). Re-record only the golden tests that print the version, as in V3.12r. Schema stays v22 (no migration; say so). Changelog entry "Cove 3.1.0-alpha.8" (Outcome and Under the Hood): Time opens on the calendar's Day view and the old Time page is gone; routines have a hairline at the foot of Time; a later day shows what is free and a past day shows how it went; the Week has arrows and next and last week cards; calendar text is smaller (events 14, month dates 16, week dates 17); Habits matches its design, with rest days, a Stopped list and a quiet "it stuck" card; asking Ancy first, waiting for her answer, and asks from her on the page you are on; kind empty and error lines on every Time page; what still waits for the rest of 3.1 (file sync, Documents, joining and the release).
4. A new product/ROLLOUT_V3_1_ALPHA8.md for Saba: Back up now on both phones; adb install -r (never uninstall; Ancy's phone needs at least 1 GB free outside Cove); the label goes from v3.1-alpha.7 (21) to v3.1-alpha.8 (22); what to try (open Time: it is the Day view; swipe the Routines line; step the Week; open a later and a past day; Habits: the month and the rows; stop a habit and Start again; Add a plan with Ask Ancy first and answer it on Ancy's phone; make two plans at the same time); what still looks the old way (file sync, Documents, joining and sign-up). Any migration or function (expected: none). The Git part: check with git which of alpha.1 to alpha.7 are merged and tagged (alpha.5, alpha.6 and alpha.7 may all be missing: the Phase 14 to 16 reviews were skipped or parked, so say which Git steps were not done and give them first, in order, each tag on its own release commit from `git log --grep "release: v3.1-alpha"`); merge `feature/v3-1` at this commit (fast-forward only), push, and tag alpha.8 on its release commit; say which steps cannot be undone (the push and the tags). Because test/v3/failures/ files are often modified, give the merge without switching branches: `git branch -f main feature/v3-1`, then `git push origin main`, then the tag and its push. Use the branch name the runner worked on.
5. Collect every "Built without a design" section from the Phase 17 reports and every NO-FRAME comment added in Phase 17 into build/reports/V3.17_unframed.md (name, where it opens, built from, screenshot at 393 wide in build/compare/V3.17k/unframed/, what to check). A NO-FRAME screen missing from a report is a bug: add it. Also copy the screenshots and the list into review/unframed-screens/phase17/ with a phase17-list.md (the folder is local to Saba's Mac and is not committed; create it if it does not exist and do not touch its other files). List build/reports/V3.17j_wording.md in the rollout.
6. Build the release APK and print the install commands; do not install.
7. Report the numbers: files added, tests added, goldens added, check.sh result, frame times, APK size change.
tool/check.sh exit 0. Commit: release: v3.1-alpha.8.
````

## What comes next
File sync (Phase 18: papers, Mood photos and voice notes between the phones, new Supabase storage, no design), then Documents, Accounts, Mood, To-do and empty states (19), then joining and the release of 3.1 (20). Documents' folder open-and-close motion (entry 75) and taller folder tabs (entry 76) are built in Phase 19. The Phase 15, 16 and 17 reviews happen together once alpha.8 is on the phones.

## Findings map
| Change | Where it is built |
|---|---|
| 31 Calendar events at 14 | V3.17b |
| 38 Month dates at 16 | V3.17b |
| 39 Time opens on the calendar | V3.17a |
| 54 Time batch: later and past day | V3.17c |
| 54 Next and last week | V3.17d |
| 54 Ancy's view lines, empty and error lines | V3.17i |
| 54 Ask Ancy first, Waiting, your own clash, ask cards, Home card | V3.17h |
| 54 Edit routine, Edit habit, One miss is fine, Stopped habits, A habit sticks | V3.17g |
| 62, 64, 71 Routines at the foot of Time (71 is the one built) | V3.17a (the section's place and Habits today), V3.17e |
| 73 Habits matches Figma | V3.17f |
| 74 Habits opens on your own view | already built in V3.15b |
| 75 Week strip dates at 17 | V3.17b (the Documents folder motion goes to Phase 19) |
| 76 Week arrows and the routines hairline | V3.17d, V3.17e (the taller folder tabs go to Phase 19) |

## Frame map (Saba's file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove 5 Dec" `688:11175`)
Ids found on 9 Dec 2026. Match by name if an id has moved.

| Area | Ids |
|---|---|
| Calendar: 1 Day, 2 Week, 3 Month | 692:33260, 692:34010, 692:34319 |
| Calendar: 4 Day earlier today open, 5 Plan sheet, 6 Routine sheet | 692:34548, 692:35666, 692:35715 |
| Calendar: 8 Day · You, 9 Week · You, 10 Month · You, 7 View menu | 692:35861, 692:36331, 692:36631, 692:36833 |
| Calendar: Add plan 1 What, 2 When once, 3 Pick a day, 4 When repeats, Cancel this plan pop-up | 692:37389, 692:37446, 692:37497, 692:37695, 692:37739 |
| Calendar: 11 Ancy asked you, Day Plans only, Fri 23 clash, Add plan Clash | 692:37764, 692:38322, 692:38577, 692:38855 |
| Day routines door (`Routines · door to all routines`, `Timeline · today, swipe sideways (opens at next)`, `Line · hairline ticks`) | 692:33794, 692:33798, 692:33799 |
| Week label rows (`Dates + arrows`) | 692:34033, 692:36353 |
| Routines: page, Evening walk sheet, hand it over, New routine, Stop this routine, Cook (time bought) | 692:38905, 692:39034, 692:39211, 692:39370, 692:39582, 692:39607 |
| Habits: Saba, Morning walk sheet, Gym sheet, Ancy (read only), Together, Stop this habit | 692:39797, 692:40063, 692:40494, 692:40878, 692:41137, 692:41254 |
| Add habit: Weekdays, Custom days, Times a week; Habit sticks celebration | 692:41279, 692:41365, 692:41441, 692:41515 |
| From the developer · Time: a later day, a past day, next week, last week | 692:41536, 692:41599, 692:41660, 692:41749 |
| From the developer · Time: Day, Week, Month in Ancy's view | 692:41837, 692:41916, 692:41989 |
| From the developer · Time: Ask Ancy first, Plan waiting for Ancy, own clash pop-up | 692:42114, 692:42161, 692:42189 |
| From the developer · Time: Ancy asks to move a plan, hands over a routine, Home Ancy asked you | 692:42218, 692:42274, 692:42330 |
| From the developer · Time: Edit routine, Edit habit | 692:42355, 692:42410 |
| From the developer · Time: One miss is fine, Stopped list, A habit sticks (Habits), A habit sticks (Day) | 692:42460, 692:42561, 692:42580, 692:42597 |
| From the developer · Time: empty day, week, month, Routines, Habits, Couldn't load | 692:42650, 692:42666, 692:42682, 692:42698, 692:42723, 692:42748 |
| Pickers used here: Move a plan, Pause a habit, Remind, Repeats, How long | 692:46070, 692:45967, 692:45757, 692:45799, 692:45641 |
| **Not in the file** | "Habits today" with Tracker → on the Day view (the prototype has it, Figma's Day view does not); Time day one with starters; the HOW IT WENT line when two or more slipped or none did; Remind Ancy's notification and Can't today's answer; "for you" / "for Ancy" variants of the empty lines: build from the change log and flag NO-FRAME |
