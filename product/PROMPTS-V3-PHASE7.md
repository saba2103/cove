# Cove v3 — Phase 7 (Time): prompts for Antigravity

*3 Dec 2026.* Design source: Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove" (`437:33077`), final. Plan: `claude/cove-v3-poa.md` (in the Cove project). Phases 0 to 6 are done; Phase 6 is `3.0.0-alpha.6+8`, schema v19.

**Read first, every prompt.** Rules 1 to 11, "Reference values read from Figma", the decisions list and the "Version" section at the top of `product/PROMPTS-V3-PHASE0-1.md` apply to every prompt here, unchanged. That includes LOOK FIRST (rule 9), COMPARE AFTER (rule 10) and the report file with its four header lines (rule 11). The Phase 2 to 6 decisions (categories, no illustration artwork, hidden-until-its-phase, never apply anything to live Supabase, nickname and last four only, silent celebrations) still hold. The Phase 7 frame list is at the bottom of this file. If the Figma MCP does not answer, use the PNGs in `docs/figma-v3/` and say so in the report. The queue runner sends you one prompt at a time. This phase runs with no review pauses; Saba reviews it once, after the release prompt.

**Screens with no design (Saba's standing request, 3 Dec 2026).** Any screen, sheet, state, confirmation, empty state or wording that you build without a Figma frame must be flagged for his review, every time, not only where a prompt names it. Do three things: (1) put a `// NO-FRAME: <what it is>` comment on the entry widget in code; (2) end that prompt's report (`build/reports/<id>.md`) with a section "Built without a design" listing each one: its name, where it opens from, what existing pattern it was built from, and what to check; (3) if a prompt did not name it but you had to invent it, still list it. Build such screens from the V3.2c sheet pattern and rule 6, plain and undecorated, with no invented content. V3.7n collects every entry into `build/reports/V3.7_unframed.md`, one row per screen with its screenshot, and the tracker's review list uses that file.

## What Phase 7 builds
Time: the Time front page, the Calendar (Day, Week and Month, who is shown, plans, big days and birthdays, "Ancy asked you", clashes), Routines (jobs at home with one owner each, handing one over, the time that paid help buys back), and Habits (the streak, one habit up close, adding one, and "Habit sticks"). It replaces the v2 calendar, routines and habits screens inside the v3 shell, and it switches on every Time part that Phases 1 to 6 hid. Cove still never reads a phone's own calendar and never connects to anyone else's.

## What exists today (read before you plan)
- `LocalCalendarEvents` (title, start, end, all day, recurrence, `owner`), `LocalRoutines` plus `LocalRoutineEvents` (name, days, start and end minutes, owner), `LocalHabits` (cadence, `targetDaysPerWeek`, archived) and `LocalHabitCheckins` (date, member; rows whose member starts with `ack:` are acknowledgements, not check-ins). Schema is v19.
- v2 screens: `lib/features/calendar/`, `lib/features/routines/`, `lib/features/habits/`. `lib/v3/shell/v3_shell.dart` shows the v2 `CalendarScreen` for the Time tab ("v2 in light mode until Phase 7"). The only "Phase 7" comment in `lib/v3` is that one.
- Home already has the "Next plan" and "Habit" widgets, the "Show the streak for" sheet (`lib/v3/home/widgets/habit_streak_sheet.dart`), and the headline engine with a "free together" rule (`lib/v3/home/home_headline.dart`: minutes from now or 06:00 to 23:00 not covered by any event or routine of either person, windows of 30 minutes or more, start rounded up to 5 minutes). Phase 7 makes that one rule live in one shared place.
- `V3FreeStrip`, `V3TimeStrip`, `V3WeekDots`, `V3DayRing` exist in `lib/v3/charts/` (V3.0d). Reuse them; do not draw second copies.
- `HabitStreakCalculator` (`lib/features/habits/`) feeds Home's habit widget today. Keep its public results working until V3.7m moves Home onto the new maths.
- The Add picker's `Plan` tile opens the legacy v2 add flow; `To-do` stays legacy until Phase 8. Bills (Phase 4) have kinds and a bill sheet; the Cook and House help frames are bills.
- Mood and "End of day" belong to Phase 8 (More). To-do lists are v2 until Phase 8.

## Decisions for this phase (proposed by Claude, 3 Dec 2026; Saba confirms or changes any of them)
- **Free together** is the time when neither of you has a plan or a routine that shows on the calendar, counted from now (or 06:00) to the end of the day, in windows of 30 minutes or more (one constant, already agreed in Phase 1; Ancy has not confirmed). A routine owned by one of you blocks that person, so it blocks "together". The end of the day is when "Lights out" starts if you have that routine, otherwise 23:00. The Time front page strip runs 6 AM to 11 PM; the Day page strip runs from now to that end. The frames' numbers ("1h free together, in 3 short gaps", "Free together at 7:30, 8:45 and 9:30") do not add up under any one rule, because frame data is placeholder (decision 11). Do not try to reproduce them; build the rule, show the real value, and list the mismatch in the report.
- **Clash** is two plans that overlap for the same person, or one plan that overlaps another person's plan when it is for both. A routine never causes a clash; it only reduces free time. The card appears on the Day page for the first clash of the selected day.
- **Plans reuse `LocalCalendarEvents`.** New: a big day flag, a reminder (minutes before, or none), and who it is for. A plan that repeats shows as a routine on its days, as the Add plan frame says ("Repeats show as a routine"). A birthday is a big day that repeats every year and takes the whole day; the "Birthdays" chip shows those.
- **Asking.** "Ask Ancy", "Ancy asked you" and "Can you take this?" are one kind of record, an ask, with a status of waiting, accepted or declined. Asking never changes the other person's plan by itself: "I'm in" adds the plan to both calendars, "Not this time" closes the ask and tells the asker plainly and kindly, with no reason demanded. An ask can go stale: it closes by itself when its time has passed, with no alarm.
- **Routines are jobs at home with exactly one owner** (You, Ancy or Together as a pair that both see). Frequency is every day, some days, every week or every month (on a day of the month). Each has a time, a "takes" length, and a reminder that goes to the owner only unless "Both". The v2 routine rows map onto this without losing anything: a routine with all seven days is every day, with some days is some days, with one weekday is every week.
- **Handing a routine over** is an ask with a scope: "Just tonight" (the routine is Ancy's for that one date and returns on its own) or "From now on" (the owner changes once she says yes). Until she answers, the routine stays yours and keeps reminding you.
- **Skip tonight** records a skipped date for the routine; it does not delete anything, and the free time it gives back is stated ("you both get 1h 30 min free tonight").
- **Time bought** belongs to bills. A bill can be marked as one that buys time and carries "about N hours a month", typed by a person. Cove suggests nothing silently: the field starts empty, with the frames' figures (22 hours for a cook, 18 for house help) offered only as a tap-to-use hint when the bill's name matches. The Routines page and the bill sheet sum the typed hours ("40h back every month for ₹16,500 a month"). Say "about" everywhere, because these are estimates.
- **Fill the gaps** offers small jobs that fit the free time: a bill or EMI due soon (2 minutes), a routine job that is due and not yet done (its "takes"), and a to-do with a time estimate (45 minutes; to-dos get that estimate only when Phase 8 builds them, so this source is empty until then). The + puts the job in the first free gap that fits as a plan for the person who tapped, with Undo. It never marks a bill paid.
- **Habits.** Daily, weekdays, weekends and custom-days habits count a day streak; a "times a week" habit counts a week streak (any N days of the week count). The big streak ("17 days in a row, every habit kept") is the run of days on which every habit that was due that day was kept. Best is the longest ever. "Till it sticks" counts days kept (not in a row) towards 66, for day-streak habits only; the Gym frame has none, and neither do week habits. "Habit sticks" shows once, on the day kept reaches 66, silent like every celebration.
- **One miss is fine.** Each person has 2 rest days a month. When a day passes with a miss and a rest day is left, the streak stays and a rest day is used up on its own; it shows as an outlined tile on the month grid and as the single orange tick in a habit's strip. With none left, the streak ends. There is no frame for turning this off; do not add a setting.
- **Who is shown** (Both of you, You, Ancy) is a view choice on this phone, remembered per person, and never synced. The Habits page shows one person's habits at a time (default You).
- **Shared by default.** The frames show no Private option for plans, routines or habits; do not add one. Existing v2 records that were private stay on their owner's phone and count only there, with one plain line saying so where it changes a number.
- **No illustrations (Phase 9).** "Habit sticks" shows an alarm clock illustration; use a v3 line icon and list the place in the report. Every other frame here is drawn in code.
- **Reminders** use the existing pipeline. New wording is flagged "Ancy confirms wording" in the report: "Ancy asked you", "Ancy said yes", "Ancy can't this time", "Evening walk in 10 minutes", the habit reminder ("Morning walk at 7:00"). New notification types need the notify-partner function redeployed; list them and do not deploy.
- **Missing frames.** There is no frame for: editing a plan, a plan's "Move it" picker, the cancel-plan confirmation, editing a routine, "Pause for a few days", the "Stop this habit" confirmation, editing a habit, the "One miss is fine" row's page, "Fill your free time", the Birthdays chip's empty state, "Open the day", Ancy's view of the Habits page, the bill sheet's field for the hours a bill buys, and what "End of day" opens (Mood, Phase 8). Build them from the V3.2c sheet pattern and rule 6, flag each in the report, and do not invent decorative content. Hide the "End of day" row until Phase 8.
- **Version:** Phase 7 ends as `3.0.0-alpha.7+9` (display `v3-alpha.7`), schema v20. Never apply migrations to live Supabase; the v3 flag gates everything; with it off, v2 is untouched.

---

## V3.7a — Time data: schema v20

````
Do prompt V3.7a from product/PROMPTS-V3-PHASE7.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

No Figma for this prompt. Read first: lib/sync/db/app_database.dart (LocalCalendarEvents, LocalRoutines, LocalRoutineEvents, LocalHabits, LocalHabitCheckins, LocalSubscriptions), the V3.5a and V3.6a reports (build/reports/V3.5a.md, V3.6a.md) for the migration, snapshot, outbox, applied-events and backup pattern, and the "What exists today" and "Decisions" sections of this file.

Add schema v20, additive only (nothing dropped, renamed or rewritten):
1. Plans: on LocalCalendarEvents add isBigDay (bool, default false) and reminderMinutes (nullable int; null means no reminder). Existing rows keep their values. Keep recurrence as it is and add what the "Weekly" and "Every day" and "Weekdays" choices and a custom set of weekdays need if the current values cannot say it (check; prefer a daysJson text column over new enum values).
2. LocalTimeAsks (id, homeId, kind: plan | handover, subjectId (plan or routine), fromMember, toMember, scope: tonight | fromNowOn | null, proposedStart, proposedEnd, status: waiting | accepted | declined | closed, createdAt, answeredAt). One table for every ask.
3. Routines: add to LocalRoutineEvents what a v3 routine needs and the v2 rows lack: frequency (daily | days | weekly | monthly), dayOfMonth (nullable), reminderMinutes (nullable), reminderBoth (bool), showOnCalendar (bool, default true), isActive (bool, default true). The owner stays in `owner`; add the values you need only if the current ones cannot say You, Ancy or Together (check what `owner` holds today and write it down). New tables LocalRoutineTicks (routineEventId, date, memberId, doneAt: the "Done for today" circle), LocalRoutineSkips (routineEventId, date) and LocalRoutineOwnerOverrides (routineEventId, date, memberId: "Just tonight"). A one-time backfill maps each existing routine to a frequency from its days (7 days: daily; several: days; one: weekly) and to showOnCalendar true; it is idempotent and tested.
4. Habits: on LocalHabits add whenKind (morning | evening | night | anytime), whenMinutes (nullable), reminderMinutes (nullable; 0 means at the time), withBoth (bool: with Ancy), customDaysJson (nullable), startedOn (text date; backfill from createdAt), pausedUntil (nullable date), stoppedAt (nullable). New table LocalHabitRestDays (habitId nullable, memberId, date, usedAt): a rest day spent. Keep LocalHabitCheckins and its ack: rows exactly as they are.
5. Time bought: on LocalSubscriptions add timeBoughtMinutesPerMonth (nullable int).
6. Every new table and every new column that syncs gets its outbox event kinds, applied-event handling, tombstones and the backup snapshot, the same way V3.5a and V3.6a did. Device-local state (who is shown, which chip is on, whether the earlier-today block is open) is not stored here.
7. The Supabase migration file for the new event kinds (product convention: supabase/migrations/20261204000000_v3_time_events.sql). Write it; do not apply it. Update supabase/README or the migrations list so the unapplied files are listed: budget-month, income, reports, commitments, accounts, savings and this one.
8. The drift schema snapshot drift_schemas/drift_schema_v20.json, and a migration test from every earlier snapshot (v12 onward as in V3.6a) up to v20 that keeps every existing row, runs the two backfills and is idempotent when run twice.
9. A fixture for the rest of the phase, lib/v3/time/time_fixtures.dart (plans, routines with all frequencies, habits of each kind, asks, a rest day, a service bill with time bought), built from the frames' shapes with the placeholder figures labelled as placeholders.
10. Do not build UI or maths here.
Tests: migration from each snapshot, both backfills, outbox and applied-event round trips for each new event kind, backup and restore of the new tables, a v19 database with real v2 plans, routines and habits upgrades without losing a row.
tool/check.sh exit 0. Commit: feat(v3): time data, schema v20.
````

## V3.7b — Time maths

````
Do prompt V3.7b from product/PROMPTS-V3-PHASE7.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

No Figma for this prompt; the frames give the cases. Build pure Dart in lib/v3/time/ (no UI, no database calls inside the maths; providers read data and pass plain values in), all driven by an injected clock:
1. time_occurrences.dart: expand plans (once, every day, weekdays, weekly, custom days, yearly big days) and routines (daily, some days, weekly, monthly by day of month, with skipped dates and owner overrides) into occurrences for a day, a week and a month, for one person, for the other, or for both. A month with 29 to 31 days (a routine "on the 31st" runs on the last day of a short month; say so in a comment and the report).
2. free_together.dart: the "Free together" rule from the Decisions list, as one function used by Home's headline, the Time page, the Day page and the Week page. It returns the windows (start, end, length), the total, the day's end (Lights out start or 23:00), and "tomorrow" figures ("3h 30 min free after 7 PM"). One constant for the 30-minute minimum. Rewire lib/v3/home/home_headline.dart to call it; its existing tests must still pass unchanged except where they encoded a different rule (list those in the report).
3. clashes.dart: detect clashes for a day and for a proposed plan (used by Add plan and the Day page), with who it clashes with and the nearest free windows to move it to ("Fri 23 · 5:30 to 7:30 PM").
4. fill_the_gaps.dart: the candidates from the Decisions list (due bill or EMI, due routine job, to-do with an estimate when one exists) matched to the windows, shortest first, with the "tomorrow" label when they only fit tomorrow.
5. time_bought.dart: sum the typed hours across bills, the money behind them, "about N hours a month", and the "₹16,500 buys you 40 hours" line.
6. habit_maths.dart: day streak and week streak, best, "since", kept this month, kept together with Ancy, the 66-day count, the rest-day rule (2 a month per person, spent automatically, never more than the month allows), the overall "every habit kept" streak, this week's seven dots, the month grid levels (none, some, most, all), "1 left: <habit> at <time> keeps it going". Paused habits do not count as misses while paused. A habit started today starts at 1 only when kept. Keep HabitStreakCalculator working for Home until V3.7m moves it.
Tests (table-driven, at least 80 cases): every rule above; midnight and daylight-saving changes (use an injected zone); a plan crossing midnight; the 31st; leap-year 29 Feb; two people with different routines; a week habit that meets its target on Sunday night; a rest day spent on the last day of the month; a habit created mid-week; paused and resumed; the exact figures the frames show where they follow from a rule (the 66-day count 59 of 66, the 40h and ₹16,500 sum, 21 of 21 and 18 of 21).
tool/check.sh exit 0. Commit: feat(v3): time maths.
````

## V3.7c — The Time page

````
Do prompt V3.7c from product/PROMPTS-V3-PHASE7.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frame, open it through the MCP or the link:
  - Time: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-26276  (PNG docs/figma-v3/486-26276-time-home.png, 393 x 1194)
Prototype: docs/cove-v2-handoff/03-prototype/index.html, the Time tab.

Build the Time front page in lib/v3/time/ and make it the Time tab of the v3 shell (replace the v2 CalendarScreen in lib/v3/shell/v3_shell.dart behind the v3 flag; the shell comment about Phase 7 goes; selectedCalendarDate keeps working for taps that open a day):
1. Header "Time", the date ("Wed 21 Oct") and the profile photo that opens Profile and settings, as on Home.
2. "NEXT UP" with "IN 30 MIN" (burnt), the time in the big mono figure with the small PM, the plan's name, "Both of you · 30 min". With nothing left today: the next plan on a later day, with its day; with no plans at all: one calm line and an Add plan button, no illustration.
3. "Today" with "6 AM to 11 PM", the V3FreeStrip (plans, routines, free together, now) and its legend, and the sentence "Free together at 7:30, 8:45 and 9:30." built from V3.7b (wording for none, one, two, and "and" for the last). "Free together" with no windows says so plainly.
4. "Routines today" with "4 left": a circle that ticks (writes LocalRoutineTicks for the owner's job; an unowned or Ancy's job the tapper may tick for her, attributed to the tapper; Undo for 5 seconds), the name, "6:35 PM · Ancy's" or "Yours" or "Together", the avatar or the pair. "3 done earlier · see all routines →" opens Routines (V3.7i; a stub route until then).
5. The three rows: Calendar ("4 plans today · Riya's birthday Fri"), Routines ("11 jobs at home · one owner each"), Habits ("1 left today · 17-day streak"). Each opens its page (stubs until V3.7d, V3.7i and V3.7k; the stub is the v2 screen inside a plain v3 scaffold, not a dead end).
6. Day one: no plans, routines or habits. The frames have no day-one Time frame; build it from the Money and Savings day-one pattern (line icon, one sentence, three starter cards: Add a plan, Add a routine, Start a habit), flag it for Saba, no illustration.
7. States (rule 5): loading, empty, one item, many, error; a long plan name wraps; text at 200%; screen reader order reads next up, today, routines, the three rows; the strip is read as one sentence.
8. Fixtures and tests: each section from fixtures; the free-together sentence for 0 to 4 windows; the tick and its Undo; day one; the empty next-up; text at 200%. Goldens for the page, day one and 200% at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): the time page.
````

## V3.7d — Calendar: the Day page and who is shown

````
Do prompt V3.7d from product/PROMPTS-V3-PHASE7.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Calendar, 1 Day: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-26393  (PNG docs/figma-v3/486-26393-calendar-1-day.png, 393 x 1596)
  - Calendar, 4 Day, earlier today open: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-27468  (PNG docs/figma-v3/486-27468-calendar-4-day-earlier-today-open.png, 393 x 2268)
  - Calendar, 7 Who menu: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-28780  (PNG docs/figma-v3/486-28780-calendar-7-who-menu.png)
  - Calendar, 8 Day, You: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-28810  (PNG docs/figma-v3/486-28810-calendar-8-day-you.png, 393 x 1633)
  - Calendar, Day, Plans only: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-30704  (PNG docs/figma-v3/486-30704-calendar-day-plans-only.png, 393 x 1627)
Prototype: docs/cove-v2-handoff/03-prototype/index.html, Time then Calendar.

Build the Day page in lib/v3/time/calendar/:
1. Header: the weekday as the title, "21 Oct · today", the who pill ("Both" with two avatars, "You", "Ancy") that opens the who menu ("SHOW" with Both of you, You, Ancy; the ticked one has the grey row). The Day / Week / Month segmented control (Week and Month are V3.7e; stubs that open the v2 views for now). The week strip M to S with the dates, the selected day in a white tile with the burnt date for today, and under each date the dots: black dot a plan, burnt dot a big day, a rupee glyph a payment due, grey dot only in the past. Tapping a date moves the page to that day; swiping the strip moves a week.
2. "All day": a gift row for the big day or birthday ("Riya's birthday is on Friday" before it, "is today" on it), the habit-ring row ("Cook at home, 2 of 5 this week", opens the habit), the spent row ("₹5,631 spent today", opens that day's spends in Money). Rows show only when they have something to say; with You or Ancy selected the spent figure is that person's.
3. "REST OF TODAY" with the window ("6:30 TO 10:30 PM"), the big "1h" free-together figure with "free together, in 3 short gaps" ("free, in 3 short gaps" when one person is shown), "Tomorrow: 3h 30 min free after 7 PM", the V3FreeStrip with its legend and "Fill your free time →" (opens the Fill the gaps list; a missing frame, flag it). With You selected the strip is your own free time and a line shows when the other is free ("Ancy is free 8:45 to 10 PM"). On a past day: "Free together" is replaced by what the day was, never a red or a score.
4. "Schedule" with "3 left today", the chips Plans, Habits, Routine, Birthdays (each a filter that stays on this phone; the chips scroll sideways), and the "Earlier today" row with "3 plans, 2 habits done" that opens and closes the earlier part of the day (closed by default on today, open on other days; frame 4 shows it open).
5. The timeline: hour labels, the burnt "now" line with its time on today, a plan as a tinted rounded card with its name and the avatar or pair, a plan for one person as a grey card, a routine as a hatched card with its time range in mono, a habit as a circle row (green tick when kept, a ring with progress for "3 a week", an empty circle for not yet). Overlapping items sit side by side as frame 4 shows. A tap opens the plan or routine sheet (V3.7f; stubs until then). The "Plans only" state (frame 17) shows only plans and the line "Plans only. Tap Habits or Routine to bring them back."
6. "Fill the gaps" with "2 quick things", each row a duration in mono, the job and a round +; the + follows the Decisions list (puts it in the first free gap that fits, Undo for 5 seconds).
7. The Who menu changes the whole page (and the Week and Month pages): plans, routines, habits, free time. Remembered per person on this phone.
8. States and performance: an empty day, a day with 30 items, a month ahead; swiping a week is smooth (the timeline is lazy). Text at 200% wraps; screen reader order reads the title, the who pill, the strip, all day, free together, then the schedule top to bottom; each card reads its name, time and who.
9. Tests: every section from fixtures; both who states; each chip state; the earlier-today open and closed states; the "now" line moving with the injected clock; a past day; a day with a clash (the card itself is V3.7h; here it only shows the two cards side by side). Goldens for Both, You, Plans only and earlier-today-open at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): calendar day page.
````

## V3.7e — Calendar: Week and Month

````
Do prompt V3.7e from product/PROMPTS-V3-PHASE7.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Calendar, 2 Week: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-26934  (PNG docs/figma-v3/486-26934-calendar-2-week.png, 393 x 1657)
  - Calendar, 3 Month: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-27237  (PNG docs/figma-v3/486-27237-calendar-3-month.png, 393 x 1082)
  - Calendar, 9 Week, You: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-29282  (PNG docs/figma-v3/486-29282-calendar-9-week-you.png, 393 x 1543)
  - Calendar, 10 Month, You: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-29576  (PNG docs/figma-v3/486-29576-calendar-10-month-you.png, 393 x 956)

Build both views in lib/v3/time/calendar/, sharing the header, the segmented control and the who pill from V3.7d (replace its Week and Month stubs):
1. Week: "This week" and "19 to 25 Oct"; "REST OF THE WEEK" with its range, the big "23h" free-together figure, "Most on Sunday: 10h", and the seven day bars (hatched green bars, the current day burnt, past days flat); "Day by day" with "8 plans · ₹53,075 due" (the due figure is what bills and EMIs fall due in the week, from the Money data); then each day as a row: the big date and weekday ("21 TODAY" burnt), the plan cards with their start time in the left column (tinted for both, grey for one person), the small lines under a day ("All habits kept · ₹2,250 spent", "2 of 3 habits · ₹5,631 spent so far", "Due ₹8,874", "Both free after 7 PM", "Both free 5:30 to 7:30 PM"), a gift row for a birthday, the "BIG DAY" label on a big day. A day with nothing shows only its lines. Tapping a day opens it in Day; tapping a plan opens its sheet (V3.7f stub).
2. Month: "October", "2026 · 13 plans · 3 birthdays", the grid (M to S, dates in mono, past dates grey, the selected date in a white tile, the burnt date for today) with the dots and the legend "Plans, Over, Big day, Due" (a grey dot for plans that are over), and under the grid the selected day: "Wed 21 Oct", "Today · 4 plans", its plan cards, the free-together and habits lines, and "Open the day →". Swiping or the arrows change month; a month with nothing says so in one line.
3. With You or Ancy selected both views show that person (frames 9 and 10): their plans only, their own free time, their spend.
4. Performance: a month of 150 plans and a week of 60 items scroll and switch without jank; the free-time maths is computed once per visible day, not per frame.
5. Text at 200%, screen reader order (title, who, range, free figure, days in order; each day row reads its date and everything under it), no colour-only meaning (the dot colours also have words in the semantics).
6. Tests: both views from fixtures for Both, You and Ancy; the week range crossing a month end; Monday as the first day; a leap-year February; the due figure; the empty week and month; moving between the three views keeps the selected day. Goldens for Week, Month, Week You and Month You at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): calendar week and month.
````

## V3.7f — Plan sheet and routine sheet on the calendar

````
Do prompt V3.7f from product/PROMPTS-V3-PHASE7.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Calendar, 5 Plan sheet: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-28588  (PNG docs/figma-v3/486-28588-calendar-5-plan-sheet.png)
  - Calendar, 6 Routine sheet: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-28637  (PNG docs/figma-v3/486-28637-calendar-6-routine-sheet.png)
  - Time, Routine sheet, Evening walk (yours): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-31426  (PNG docs/figma-v3/486-31426-routine-sheet-evening-walk.png)

Build the two sheets in lib/v3/time/sheets/ with the V3.2c sheet frame:
1. Plan sheet: the "PLAN" tag, the title, the rows Time ("7:00 to 7:30 PM"), Repeats ("Once"), Who (the avatars and "Both of you"), Reminder ("15 min before"), each opening its own small picker; the buttons "Move it" and "Cancel plan" and the line "Cancel it and you both get 1h 30 min free tonight." (the figure from V3.7b; for a plan for one person, "you get"). "Move it" opens the new-time picker (a missing frame, built from the Add plan picker in V3.7g; a stub that edits time until then). "Cancel plan" asks once with the rule 6 confirm and a 5-second Undo. A plan that is for both and edited by one of you says "Ancy will see this change" before it saves, as in the v2 decision log. A big day shows its label.
2. Routine sheet from the calendar: "ROUTINE", the title, "30 min a day · 3h 30 min a week", the rows Time, Repeats (the seven day circles, filled for the days it runs), Who ("You"), Reminder, and "Show on calendar" as a switch; the buttons "Skip tonight" and "Ask Ancy" and "Skip it and you both get 1h 30 min free tonight." "Skip tonight" writes a skipped date with Undo; "Ask Ancy" opens Hand it over (V3.7j; a stub that creates the handover ask with "Just tonight" until then).
3. The routine sheet from the Routines list (frame 21) is a variant: "ROUTINE · YOURS", "Every day · 9:00 PM · 30 min", the owner line "Yours, from noticing to done. Only you get the reminder. Ancy sees it's handled." (the other person's version says whose it is), the day circles, Remind me, then "Done for today" (burnt; ticks) and "Can you take this?" (opens Hand it over) and a text button "Edit routine" (opens the routine form from V3.7i). Build this variant here and use it from V3.7i.
4. Editing a plan or routine from its sheet writes through the same outbox events as adding it and respects who may change it (either of you may change a shared plan; a plan for one person is changed by that person only, and the other sees it read-only).
5. Tests: every row opens its picker; Move it and Cancel with Undo; the free-time sentence for both cases; the shared-change line; the routine variant for yours and for Ancy's; text at 200%; screen reader names and order. Goldens for the three sheets at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): plan and routine sheets.
````

## V3.7g — Add a plan

````
Do prompt V3.7g from product/PROMPTS-V3-PHASE7.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Add plan, 1 What: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-29787  (PNG docs/figma-v3/486-29787-add-plan-1-what.png)
  - Add plan, 2 When, once: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-29844  (PNG docs/figma-v3/486-29844-add-plan-2-when-once.png)
  - Add plan, 3 Pick a day: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-29895  (PNG docs/figma-v3/486-29895-add-plan-3-pick-a-day.png)
  - Add plan, 4 When, repeats: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-30093  (PNG docs/figma-v3/486-30093-add-plan-4-when-repeats.png)
  - Add plan, Clash: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-31241  (PNG docs/figma-v3/486-31241-add-plan-clash.png)

Build the flow in lib/v3/time/add_plan/ on the V3.2c sheet frame and the Add picker pattern:
1. Step 1 of 2, "What's the plan?": NAME with the pencil, WHO (Both of you, You, Ancy; Both is first and selected), REPEATS (Once, Every day, Weekdays, Weekly), the "Big day" switch, the line "Repeats show as a routine. Big days stand out on your month.", Next (burnt). The back chevron closes the sheet on step 1 and goes back on step 2.
2. Step 2 of 2 for Once: "When?", the name and who under it, "YOU'RE BOTH FREE" with up to four suggested windows from V3.7b (frame: "Thu 22 · after 7 PM", "Fri 23 · 5:30 to 7:30 PM", "Sat 24 · 1:30 to 8 PM", "Sun 25 · all day"; radio on the right; with Who set to one person the label is "YOU'RE FREE" or "ANCY'S FREE"), then "Any day, any time" which opens Pick a day, then Time ("4 to 6 PM") and "Remind me" ("1 hour before"; the choices are None, 10 min, 15 min, 30 min, 1 hour, 1 day before), then "Save plan" (burnt).
3. Pick a day (frame 3): the month calendar with a green dot on the days you are both free, "Green dot: you're both free.", Starts and Ends rows with time pickers, and the line when the other person is busy ("Ancy has Gym till 7:30 PM. You can still add it.", burnt), Done. It must work with the keyboard, a screen reader and a 200% font.
4. Step 2 for Every day, Weekdays and Weekly (frame 4): "When?", the name, who and "every week", "On" with the seven day circles (Weekly asks for the day; Weekdays fixes Monday to Friday; Every day fixes all), Time ("10 to 10:45 AM"), Remind me, and the line "45 min a week. Shows as a routine on Sundays." computed from the choices.
5. The clash step (frame 5): when the chosen time overlaps something (V3.7b), Save shows "You're both busy then." (or "You're busy then." / "Ancy is busy then.") with what it overlaps ("Fri 23 at 8 PM is Dinner at Riya and Karan's."), "YOU'RE BOTH FREE" windows nearby with a radio, "Move it to 5:30 PM" (burnt; takes the picked window) and "Add it anyway" (a text button; saves as it is). Nothing blocks saving.
6. Saving writes the plan through the outbox (shared by default), with its big-day flag and reminder, and schedules its reminder through the existing pipeline. A plan for Ancy alone says she will see it; it does not ask her. A plan for both is simply on both calendars (asking is V3.7h and starts from the clash card, not here).
7. Replace the Add picker's Plan route (the legacy v2 event flow) with this flow, behind the v3 flag. The legacy route stays for flag off. Opening Add from the Day page pre-fills the selected day.
8. Tests: every step and every choice; free windows for Both, You and Ancy; the clash step with Move it and Add it anyway; weekly and weekdays; a plan over midnight; an end before the start is refused plainly; a big day; the reminder choices; saved rows and events; 200% text; screen reader order. Goldens for steps 1 and 2 (once and repeats), Pick a day and the clash step at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): add a plan.
````

## V3.7h — Ancy asked you, clash card and asks

````
Do prompt V3.7h from product/PROMPTS-V3-PHASE7.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Calendar, 11 Ancy asked you: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-30144  (PNG docs/figma-v3/486-30144-calendar-11-ancy-asked-you.png, 393 x 1801)
  - Calendar, Day, Fri 23 clash: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-30961  (PNG docs/figma-v3/486-30961-calendar-day-fri-23-clash.png, 393 x 1145)

Build the asking pipeline and its two cards in lib/v3/time/asks/:
1. The ask records from V3.7a: create, answer (accept, decline), close when stale, with the outbox events and the rule that an ask never changes the other person's calendar until she says yes. Handover asks are created here and answered here; their sheet is V3.7j.
2. The "ANCY ASKED YOU" card at the top of the Day page (frame 11): the asker's avatar and name in caps, the plan's name large, "Thu 22 Oct · 8 PM · You're both free" (the green words are shown only when the free-time maths says so; otherwise "You have Gym then." in the quiet burnt line), "I'm in" (burnt) and "Not this time" (outline). "I'm in" adds the plan to both calendars and closes the ask; "Not this time" closes it and tells the asker "Ancy can't this time". Only one card shows on top; with two asks waiting the second shows after the first is answered. It also shows on the Time page above Next up when waiting.
3. How a plan becomes an ask: the Add plan flow (V3.7g) gets one extra choice on its last step only when the plan is for both and the other person is free or busy: "Ask Ancy" next to Save plan, which creates the plan as an ask instead of adding it to her calendar. In the clash step the "Ask Ancy" action means "ask her to move hers".
4. The clash card (frame 18) on the Day page: "CLASH AT 8 PM", "Ancy has a team dinner then.", "Same time as Riya and Karan's. Ask her to move it, or keep both.", "Ask Ancy" (black) and "Keep both" (outline); the two overlapping plan cards sit side by side with the burnt outline. "Ask Ancy" creates an ask that proposes moving her plan to the nearest free window; "Keep both" remembers the choice for that pair of plans and the card goes away. When the clash is with your own plan the card says "You have two plans at 8 PM." with "Move one" and "Keep both".
5. Notifications through the existing pipeline: "Ancy asked you: Movie night at home", "Ancy said yes to Movie night", "Ancy can't this time". Each opens the Day page at the right day with the card showing. List the new notification types for the notify-partner redeploy; do not deploy.
6. Tapping a plan that has a waiting ask shows "Waiting for Ancy" in its sheet instead of the buttons.
7. Tests: every transition (ask, accept, decline, close when stale, two waiting), both clash cards, "Keep both" remembered and forgotten when either plan moves, the free-time words in the card, notification taps, the sync round trip between two simulated phones, 200% text, screen reader order. Goldens for both cards at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): asks and clashes.
````

## V3.7i — Routines

````
Do prompt V3.7i from product/PROMPTS-V3-PHASE7.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Routines: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-31291  (PNG docs/figma-v3/486-31291-routines.png, 393 x 1727)
  - New routine: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-31760  (PNG docs/figma-v3/486-31760-new-routine.png, 393 x 965)
  - Routine sheet, Evening walk (yours): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-31426  (PNG docs/figma-v3/486-31426-routine-sheet-evening-walk.png)

Build the Routines page and the routine form in lib/v3/time/routines/ (the Time-bought block and Hand it over are V3.7j):
1. Header: the back chevron, the round + (opens New routine), the title "Routines", "Jobs at home. One owner each, from noticing to done.", the filter chips All 11, Yours 4, Ancy's 4, Together 3 (counts are live; the chips scroll sideways).
2. The three groups "Every day 7", "Every week 2", "Every month 2": each row has the time in mono with AM or PM small under it (for a monthly job the day of the month, "1 ST", "15 TH"), the name, the frequency line ("Every day · 30 min", "Mon, Wed, Fri · 20 min", "Saturdays · 30 min", "On the 1st · 5 min"), and the avatar or pair. A row tap opens the routine sheet variant from V3.7f (frame 21). A group with no rows is left out; an empty page shows one calm line and the New routine button.
3. New routine ("What needs doing?"): NAME with the pencil, WHO OWNS IT (You, Ancy, Together) with "One owner notices it, plans it and sees it through.", HOW OFTEN (Every day, Some days, Every week, Every month), the seven day circles when Some days (and one weekday for Every week, a day number for Every month), Time ("9:00 PM"), Takes ("15 min"), Remind ("Just you, 10 min before", with a choice of Just you or Both), and "Shows on both calendars on the day." (the "show on calendar" switch is on the routine sheet, not here), Save routine (burnt). The same form edits a routine (the "Edit routine" button), with its title "Edit routine" and the rule 6 discard confirm.
4. Ticking: "Done for today" on the sheet and the circles on the Time page write a LocalRoutineTicks row. Skipped dates and handovers show on the row ("Skipped tonight", "Ancy's tonight").
5. Delete or stop a routine: a text button at the bottom of the form with the rule 6 confirm and a 5-second Undo (a missing frame; flag it).
6. Reminders: the owner gets the reminder at the chosen minutes before; "Both" also tells the other person. Reminders respect the existing notification settings.
7. Tests: the grouping and counts for each chip; the three frequencies in the form; the monthly day-of-month rule on short months; a tick, its Undo and the next day resetting; the v2 routines upgrading and appearing; the empty page; text at 200%; screen reader order. Goldens for Routines, New routine and the filled form at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): routines.
````

## V3.7j — Hand it over and time bought

````
Do prompt V3.7j from product/PROMPTS-V3-PHASE7.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Routines, hand it over: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-31602  (PNG docs/figma-v3/486-31602-routine-hand-it-over.png)
  - Routines (the Time bought block at the foot): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-31291  (PNG docs/figma-v3/486-31291-routines.png)
  - Bill, Cook (time bought): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-31978  (PNG docs/figma-v3/486-31978-bill-cook-time-bought.png)

Build in lib/v3/time/handover/ and lib/v3/time/time_bought/:
1. Hand it over ("HAND IT OVER", "Can you take this?", the routine's name and "Every day · 9:00 PM" with the swap icon and the owner's avatar, "ASK ANCY FOR", the two choices "Just tonight" and "From now on", the line "It comes back to you tomorrow." (it changes to "It becomes Ancy's if she says yes." for From now on), "Ask Ancy" (burnt)). It creates the handover ask from V3.7h. Her side is an "ANCY ASKED YOU" card shaped like frame 11 with the routine's name, when, "I'm in" and "Not this time". Yes: a Just tonight yes writes an owner override for that date; a From now on yes changes the owner and tells the asker. No: the routine stays and the asker is told. Until she answers the routine stays yours and keeps reminding you.
2. The Time bought block on the Routines page: "Time bought" with "Cook and house help", the big green "40h" and "back every month", "for ₹16,500 a month", then one row per bill that buys time ("House help ₹9,000, About 18 hours a month", "Cook ₹7,500, About 22 hours a month"; the rupee figure in mono on the right, a chevron), then the two lines "Paying for time is money well spent. It's yours to rest, or to spend together." and "Tap one to hand it over. Owners get the reminders." A row opens its bill sheet. The block shows only when at least one bill buys time; with none it is left out, with no nudge to buy any.
3. The bill sheet (Phase 4 bill sheet, frame 486:31978): a bill that buys time gets the extra "TIME BOUGHT" card ("About 22 hours a month, back to you both.", "With the house help, ₹16,500 buys you 40 hours.") under "Either of you can take this over. It's all here." The sentence uses the "Both" wording when the bill is shared and "back to you" when it is yours alone. Everything else in the sheet is the existing Phase 4 sheet, unchanged.
4. Marking a bill as buying time and typing its hours: a row in the bill form and in the bill sheet's edit mode ("Buys time", then "About how many hours a month?" with a number field and the hint chips from the Decisions list when the bill's name matches). This is a missing frame; build it from the V3.4d bill form and flag it. Clearing the hours removes the card and the line everywhere.
5. The Bills page and the bank page do not change; Money's totals do not change (time bought is a reading of the same bills, not a new amount). Say so in a test.
6. Privacy: no amounts or hours in logs, crash reports or analytics events.
7. Tests: both handover scopes through yes and no and a stale ask; the owner override returning the next day; the block with 0, 1 and 2 bills and the sum; the bill sheet card for shared and own bills; the hours field and the hint chips; the sync round trip; 200% text; screen reader order. Goldens for Hand it over, the block and the bill sheet at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): hand it over and time bought.
````

## V3.7k — Habits and one habit up close

````
Do prompt V3.7k from product/PROMPTS-V3-PHASE7.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Habits: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-32157  (PNG docs/figma-v3/486-32157-habits.png, 393 x 1474)
  - Habit, Morning walk: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-32418  (PNG docs/figma-v3/486-32418-habit-morning-walk.png, 393 x 1341)
  - Habit, Gym: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-32590  (PNG docs/figma-v3/486-32590-habit-gym.png, 393 x 1177)

Build the pages in lib/v3/time/habits/ from V3.7b's habit maths:
1. The Habits page: "Habits", "4 habits", the round + (opens Add habit, V3.7l; a stub until then) and the person pill ("You", "Ancy"; the Who choice for this page, one person at a time). "YOUR STREAK" with "YOUR BEST YET" (shown only when the current streak is the best), the big figure and "days in a row", "every habit kept"; the month grid (a tile per day, green by how much was kept, "None … All done" legend, the burnt outline on today, the outlined tile for a used rest day, arrows for the month); "1 left: Read before bed at 10 PM keeps it going."; the "One miss is fine" row ("2 rest days left in October. The streak stays.", opens a plain page that explains the rule in two sentences, a missing frame); "Today" with "Wed 21 Oct" and the groups MORNING, EVENING, NIGHT (and ANYTIME), each habit with its tick or ring (a ring that fills for "3 a week"), its name, "Every day · with Ancy" or "3 a week", the small tick strip, and the streak on the right ("23 day streak", "6 week streak"). Tapping the circle keeps the habit for today and undoes with a second tap in the same day; tapping the row opens the habit page. A habit kept by Ancy shows her tick when you view her.
2. The "End of day" row ("How was today? Three good things") is hidden until Phase 8 (Mood). List it in the report as hidden.
3. One habit, a day habit (frame Morning walk): back, Edit, the title, "DAY STREAK" and "BEST 31 DAYS", "23 days in a row", "Since Tue 29 Sep", the thirty-day tick strip with the used rest day as the one orange tick, "KEPT IN OCTOBER 21 of 21 so far" and "WITH ANCY 18 of 21 days together" (shown only for a habit with Ancy), "Till it sticks" with "7 days to go", the 66-tick strip, "59 of 66 days kept. Habits take about 66 days to feel automatic. One miss won't undo it.", "This week" with "3 of 3 so far" and the seven day circles (today in burnt), the Details rows (How often, When, Remind me, With, Started), and the foot "Pause for a few days" and "Stop this habit" (burnt).
4. One habit, a week habit (frame Gym): "WEEK STREAK", "BEST 9 WEEKS", "6 weeks in a row", "Since Mon 7 Sep", the weekly bars (an orange bar for a missed week), "IN OCTOBER 8 sessions on plan every week", "LAST 10 WEEKS 27 sessions in all", "This week" with "1 more by Sun", the same Details and foot. No "Till it sticks".
5. Edit (the Details rows and the Edit button open the same form as Add habit, V3.7l), Pause (a small sheet: a number of days or a date; while paused the habit is greyed, not a miss, and resumes by itself), Stop (rule 6 confirm; the history stays and the habit moves to a quiet "Stopped" list at the foot of the page). Pause and Stop have no frames: flag them.
6. Moving Home's Habit widget and the "Show the streak for" sheet onto this maths happens in V3.7m; do not change Home here.
7. States and performance: no habits (day one: one calm line, Start a habit); one habit; fifteen habits; a year of check-ins renders without jank. 200% text; screen reader reads the streak as a sentence and the month grid as "17 of 21 days all kept"; no colour-only meaning (a used rest day has a word).
8. Tests: the page for each person; the grid levels; the rest-day tile; both habit pages from fixtures; pause and stop; the hidden End of day row; Undo of a keep; the sync round trip for a keep by each phone. Goldens for Habits, Morning walk and Gym at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): habits.
````

## V3.7l — Add a habit and Habit sticks

````
Do prompt V3.7l from product/PROMPTS-V3-PHASE7.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Add habit, Weekdays: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-32722  (PNG docs/figma-v3/486-32722-add-habit-weekdays.png)
  - Add habit, Custom days: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-32808  (PNG docs/figma-v3/486-32808-add-habit-custom-days.png)
  - Add habit, Times a week: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-32884  (PNG docs/figma-v3/486-32884-add-habit-times-a-week.png)
  - Celebration, Habit sticks: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-32958  (PNG docs/figma-v3/486-32958-celebration-habit-sticks.png)

Build in lib/v3/time/habits/:
1. Add habit ("What's the habit?"): NAME with the pencil; HOW OFTEN (Every day, Weekdays, Weekends, Times a week, Custom); for Custom the seven day circles with "Mon, Wed and Fri. Tap a day to change it."; for Times a week the stepper (minus, the number, plus) with "Any 3 days count. The streak is by the week."; When ("Morning, 7:00 AM" or "Evening, any time": a small picker of Morning, Evening, Night, Anytime with an optional time); Remind me ("At 7:00 AM", "Off", or minutes before); WITH (Just you, With Ancy); the line "Starts Fri 23 Oct, with your morning habits." or "Starts this week. 3 to go by Sun 25 Oct."; Save habit (burnt). The same form edits a habit, titled "Edit habit", with the rule 6 discard confirm.
2. Wire the round + on the Habits page, the + picker, Home's day-one starter and "Start a habit" everywhere to this form, behind the v3 flag. The legacy v2 habit form stays for flag off.
3. Saving writes the habit through the outbox (shared by default), schedules its reminder, and a habit "With Ancy" shows on both phones (she sees it and keeps her own tick; her streak is hers, and "kept together" counts days both kept).
4. Habit sticks (the celebration page): it opens the first time a day-streak habit's kept days reach 66, once per habit: the back chevron, a line icon in place of the alarm-clock illustration (Phase 9; list it in the report), "DAY 66 · WED 28 OCT" in green, "Morning walk stuck", "66 days kept. It's part of your day now.", the card "Start the next one on Monday?" with "Mondays make a good fresh start. One small habit at a time.", "Start a habit" (burnt; opens Add habit) and "Not now", and "Ancy walked 58 of them with you." for a habit with Ancy (left out for a habit without her). Silent: no sound, no confetti, no haptic beyond a tap. It never opens by itself over another screen; it shows as the quiet card on top of Time and Habits until opened, then is gone.
5. Tests: every how-often choice and its line; the stepper limits (1 to 7); custom days with none picked is refused plainly; the start line for each; the edit form; the sticks card at day 65, 66 and 67, once only, with and without Ancy; 200% text; screen reader order. Goldens for the three forms and Habit sticks at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): add a habit and habit sticks.
````

## V3.7m — Switch on what Phases 1 to 6 hid

````
Do prompt V3.7m from product/PROMPTS-V3-PHASE7.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link (they are the places that change):
  - Home: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-11462  (PNG docs/figma-v3/486-11462-home.png)
  - Home, day one: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-35617  (PNG docs/figma-v3/486-35617-home-day-one.png)
  - the Time frames from V3.7c to V3.7l, for the links back to them.

Search the whole of lib for the comments and stubs that wait for Time ("Phase 7", "until Phase 7", "v2 calendar", "stub", "TODO(time)", and the stubs you left in V3.7c to V3.7l). Every one is yours. Then:
1. Home: the Next plan widget and the Habit widget read the new maths and data (V3.7b); the "Show the streak for" sheet lists habits with the new streaks; the Home headline's free-together lines use the shared rule (done in V3.7b; check the strings in the report); a waiting ask or a clash shows as one state card on Home in the rule 5 order, after payments, reports and statement checks; the Habit widget's keep writes the same rows as the Habits page.
2. Entry points: a notification tap (plan reminder, ask, answer, routine reminder, habit reminder) opens the right v3 page or sheet; the lock-screen and Android widget taps that opened the v2 calendar open the Time tab; the Home plan rows open the Day page; the Money bills sheet's "Time bought" card opens Routines.
3. Replace the v2 calendar, routines and habits screens with the v3 ones everywhere the v3 shell reaches them. The v2 files stay in the repo for the flag-off app, unchanged; nothing in v2 changes behaviour.
4. Where Money shows a service bill (Bills page row, bill sheet), the "Time bought" card from V3.7j is on; check the Bills frames still match.
5. Everything Phase 8 will build stays hidden and is listed in the report: the "End of day" Mood row, to-do estimates in "Fill the gaps", the Add picker's To-do route (still legacy).
6. A pass over every Time string: none says "overdue", "kept" as a score, "fixed costs", "went out" or "came in"; no streak shaming ("you broke", "lost"); wording flagged "Ancy confirms wording" is listed in one place in the report.
7. Tests: each entry point; Home with and without Time data; flag off still v2; the notification taps; goldens for the Home states that changed at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): switch on time across home, money and notifications.
````

## V3.7n — Hardening and alpha.7 release

````
Do prompt V3.7n from product/PROMPTS-V3-PHASE7.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md. This is the release prompt; the runner waits for Saba's GO after it.

LOOK FIRST (rule 9): every Phase 7 frame in the list at the bottom of this file, in a contact sheet in build/compare/ (side by side with the built screens, one image per frame group).
1. Compare every Phase 7 screen and sheet against its frame (rule 10) at 393 wide in light mode: positions, spacing, type, colour tokens, icons, strip and dot styles. Fix every difference you can; list the rest with a reason in build/reports/V3.7n_compare.md as in V3.6j.
2. Data safety: a v19 database with real v2 plans, routines and habits upgrades to v20 with every row intact and every streak the same or larger (never smaller; if one gets smaller, stop and report it); DECIDED BY SABA ON 4 DEC 2026 (a first attempt stopped here and reported four cases where a streak got smaller; its other work is in the working tree, uncommitted; run git status first and finish only what remains): (a) read a v2 `weekly:<days>` habit as "times a week" with N = `targetDaysPerWeek`, so it keeps a week streak; (b) for a custom-days habit, a tick on a day it is not due still counts as kept for that day; (c) a plain `weekly` habit with no days is 1 time a week; (d) rest days stay derived from check-ins and are not written to `LocalHabitRestDays` (say so in the report and in product/TIME_V3.md). Change `HabitInput.fromRow` (lib/v3/time/habit_maths.dart) and whatever else is needed, keep the V3.7b tests passing, add table-driven tests for the four cases A to D with the figures the first attempt found (A: weekly:6 ticked on Sundays, was 12 weeks; B: weekly:2,4 ticked Tuesdays only, was 12; C: custom:1,3,5 ticked every day, was 7 days; D: plain weekly, was 11), and re-run the streak table: every streak must now be the same or larger. Then write the remaining item 2 tests (realistic v19 to v20 with the streak table, v15 to v18 backups on v20, two-phone sync of plans, asks, ticks, rest days and a handed-over routine), and carry on to the release commit and the APK. SECOND DECISION BY SABA, 4 DEC 2026 (the second attempt stopped on cases B and B2): rule (a) is changed. Read every v2 `weekly:<days>` row as 1 a week, which is what v2 counted (any tick in the ISO week keeps the streak); the habit still shows its days. N = `targetDaysPerWeek` stays only for v3 `times_a_week` habits. Flip the B and B2 tests in v3_streak_table_test.dart from 'awaits Saba' to the same-or-larger table (both must be 12), note the change in product/TIME_V3.md, add the V3.7n changelog entry, commit `release: v3-alpha.7`, and build the APK. Everything else from the earlier attempts is already in the working tree. backup and restore round trip with the new tables; two simulated phones syncing plans, asks, ticks, rest days and a handed-over routine to the same result; the migration from every snapshot (v12 onward) runs.
3. Never touch live Supabase. List every migration file and say it is not applied: budget-month, income, reports, commitments, accounts, savings and the new time one. List the notify-partner redeploy for the new notification types.
4. Accessibility like V3.6j: screen reader names and order on every new screen and sheet (the strips and the month grid read as sentences), text at 200%, tap targets 44 x 44, reduce motion, no colour-only meaning (clash, big day, rest day, missed week all carry words). Add the new screens to the contrast and text-scale tests.
5. Responsive at 320/411/840: no overflow; a long plan name wraps; a month of 150 plans and a year of habit check-ins scroll smoothly.
6. Performance on the profile-mode benchmark from V3.1g-fix: the Day page with 30 items, the Week page with 60, the Month page with 150 plans, the Habits page with 15 habits and a year of check-ins, the free-time maths for a month. Report the frame times. If no device is safely available, say so plainly (as in V3.6j), run the desktop figure labelled as such, and never run flutter drive against Saba's phone without --keep-app-running (an uninstall would wipe his data). Fix jank before reporting.
7. Privacy and tone: no plan titles, amounts or habit names in logs, crash reports or analytics events; notifications carry names only as the copy defines. A grep test that no new user-facing string contains "overdue", "went out", "came in", "fixed costs", "lost your streak" or "you broke". List every string flagged "Ancy confirms wording" in one place in the report.
8. Release: version 3.0.0-alpha.7+9 in pubspec, kCoveCurrentAppVersion and the About display together (tool/check_version.dart must pass). Changelog entry (Outcome and Under the Hood): schema v20, Time, plans, asks and clashes, routines and hand-overs, time bought, habits and Habit sticks, everything switched on in Home, Money and notifications; what still looks v2 (More, Profile, Documents); what waits on later phases (illustrations: Phase 9; Mood, To-do lists and Documents: Phase 8). A new product/ROLLOUT_V3_ALPHA7.md for Saba: Back up now on both phones, adb install -r, never uninstall, what to try (open Time, add a plan for both, see a clash, ask Ancy, answer an ask, add a routine and hand it over, skip tonight, add a habit, keep one, let a rest day be used, reach day 66 on a fixture habit), what still looks v2, the seven migrations that are still unapplied, the notify-partner redeploy, and the file build/reports/V3.7_unframed.md (every screen built without a design, with its screenshot, for Saba's review), and the list of frames that did not exist (edit plan, move it, cancel plan, edit routine, pause and stop habit, hours a bill buys, Fill your free time, and the others in the Decisions list).
9. Build the release APK and print the install commands; do not install.
10. Collect every "Built without a design" section from the Phase 7 reports and every `NO-FRAME` comment in lib/ into build/reports/V3.7_unframed.md (one row per screen: name, where it opens, built from, screenshot at 393 wide, what to check). A NO-FRAME screen missing from a report is a bug: add it.
11. Report the numbers: files added, tests added, goldens added, check.sh result, frame times.
tool/check.sh exit 0. Commit: release: v3-alpha.7.
````

## What comes next
Phase 8: More (about 12 prompts). It builds the More tab: To-do lists and Add a to-do, Mood and insights, Documents (folders, papers, add), and Accounts and cards as a More page, and it switches on the "End of day" row, the to-do estimates in "Fill the gaps", and the Add picker's To-do route. It starts after alpha.7 has been lived with.

## Phase 7 frame list (Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove")
Exports are in `docs/figma-v3/` (1x, 393 wide). Link: `https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=` plus the node id with a dash.
| Frame | Node | PNG | What it is |
|---|---|---|---|
| Time | 486:26276 | `486-26276-time-home.png` | Next up, Today strip, Routines today, three rows |
| Calendar, 1 Day | 486:26393 | `486-26393-calendar-1-day.png` | Day page, both |
| Calendar, 2 Week | 486:26934 | `486-26934-calendar-2-week.png` | Week page, both |
| Calendar, 3 Month | 486:27237 | `486-27237-calendar-3-month.png` | Month page, both |
| Calendar, 4 Day, earlier today open | 486:27468 | `486-27468-calendar-4-day-earlier-today-open.png` | Day with the earlier part open |
| Calendar, 5 Plan sheet | 486:28588 | `486-28588-calendar-5-plan-sheet.png` | Plan: Move it, Cancel plan |
| Calendar, 6 Routine sheet | 486:28637 | `486-28637-calendar-6-routine-sheet.png` | Routine: Skip tonight, Ask Ancy |
| Calendar, 7 Who menu | 486:28780 | `486-28780-calendar-7-who-menu.png` | Both of you, You, Ancy |
| Calendar, 8 Day, You | 486:28810 | `486-28810-calendar-8-day-you.png` | Day page, you only |
| Calendar, 9 Week, You | 486:29282 | `486-29282-calendar-9-week-you.png` | Week page, you only |
| Calendar, 10 Month, You | 486:29576 | `486-29576-calendar-10-month-you.png` | Month page, you only |
| Add plan, 1 What | 486:29787 | `486-29787-add-plan-1-what.png` | Name, who, repeats, big day |
| Add plan, 2 When, once | 486:29844 | `486-29844-add-plan-2-when-once.png` | Both-free windows, time, reminder |
| Add plan, 3 Pick a day | 486:29895 | `486-29895-add-plan-3-pick-a-day.png` | Month picker with green dots |
| Add plan, 4 When, repeats | 486:30093 | `486-30093-add-plan-4-when-repeats.png` | Days, time, reminder |
| Calendar, 11 Ancy asked you | 486:30144 | `486-30144-calendar-11-ancy-asked-you.png` | The ask card on the Day page |
| Calendar, Day, Plans only | 486:30704 | `486-30704-calendar-day-plans-only.png` | Plans chip only |
| Calendar, Day, Fri 23 clash | 486:30961 | `486-30961-calendar-day-fri-23-clash.png` | The clash card and two plans |
| Add plan, Clash | 486:31241 | `486-31241-add-plan-clash.png` | You're both busy then |
| Routines | 486:31291 | `486-31291-routines.png` | The list and Time bought |
| Routine sheet, Evening walk (yours) | 486:31426 | `486-31426-routine-sheet-evening-walk.png` | Done for today, Can you take this? |
| Can you take this? (hand it over) | 486:31602 | `486-31602-routine-hand-it-over.png` | Just tonight, From now on |
| New routine | 486:31760 | `486-31760-new-routine.png` | What needs doing? |
| Bill, Cook (time bought) | 486:31978 | `486-31978-bill-cook-time-bought.png` | The Time bought card on a bill |
| Habits | 486:32157 | `486-32157-habits.png` | Streak, month, today's habits |
| Habit, Morning walk | 486:32418 | `486-32418-habit-morning-walk.png` | A day habit up close |
| Habit, Gym | 486:32590 | `486-32590-habit-gym.png` | A week habit up close |
| Add habit, Weekdays | 486:32722 | `486-32722-add-habit-weekdays.png` | Weekdays |
| Add habit, Custom days | 486:32808 | `486-32808-add-habit-custom-days.png` | Custom days |
| Add habit, Times a week | 486:32884 | `486-32884-add-habit-times-a-week.png` | Times a week |
| Celebration, Habit sticks | 486:32958 | `486-32958-celebration-habit-sticks.png` | Day 66 |
Frames from earlier phases that V3.7m changes: Home `486-11462`, Home day one `486-35617` (PNG names as in `docs/figma-v3/`).
