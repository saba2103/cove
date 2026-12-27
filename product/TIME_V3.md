# Time v3: data (V3.7a, schema v20)

Phase 7 data layer. No UI or maths here; later prompts read these records.

## What the v2 values already say (checked 3 Dec 2026)
- **`owner`** on `LocalCalendarEvents` and `LocalRoutineEvents` holds `'both'` or a member's user id. That already says You, Ancy and Together (`'both'`), so no new owner values were added.
- **Plan `recurrence`** holds `'daily' | 'weekly' | 'biweekly' | 'monthly' | 'yearly'`. "Every day" is `'daily'` and "Weekly" is `'weekly'`. "Weekdays" and a custom set of weekdays could not be said, so a nullable `daysJson` column was added: `'weekly'` plus `[1,2,3,4,5]` is Weekdays, `'weekly'` plus `[2,4]` is Tue and Thu. Null keeps the v2 meaning (the start date's weekday). A v2 phone shows such a plan once a week on its start weekday.
- **Routine days** stay on the parent `LocalRoutines.daysJson`. The v3 routine is the `LocalRoutineEvents` row; give each v3 routine its own parent routine so its days are its own (the fixture does this). A monthly routine's parent has `[]`, so a v2 phone never shows it.
- **Habit `cadence`** keeps its v2 string (`daily@07:00`, `weekly:6`, `custom:1,3,5@08:00`) so v2 screens still read habits. The fixture writes "times a week" as cadence `'times_a_week'` with the count in `targetDaysPerWeek`; V3.7b confirms or changes this.

## Schema v20 (additive only)
| Table | New |
|---|---|
| `LocalCalendarEvents` | `isBigDay` (default false), `reminderMinutes` (null: none), `daysJson` |
| `LocalRoutineEvents` | `frequency` (`daily`/`days`/`weekly`/`monthly`), `dayOfMonth`, `reminderMinutes`, `reminderBoth`, `showOnCalendar` (default true), `isActive` (default true) |
| `LocalHabits` | `whenKind` (`morning`/`evening`/`night`/`anytime`, default anytime), `whenMinutes`, `reminderMinutes` (0: at the time), `withBoth`, `customDaysJson`, `startedOn`, `pausedUntil`, `stoppedAt` |
| `LocalSubscriptions` | `timeBoughtMinutesPerMonth` |
| `LocalTimeAsks` | one row per ask: `kind` plan/handover, `subjectId`, `fromMember`, `toMember`, `scope` tonight/fromNowOn/null, proposed start and end, `status` waiting/accepted/declined/closed, `createdAt`, `answeredAt` |
| `LocalRoutineTicks` | "Done for today": routine, date, member, `doneAt` |
| `LocalRoutineSkips` | "Skip tonight": routine, date, who, when |
| `LocalRoutineOwnerOverrides` | "Just tonight": routine, date, member |
| `LocalHabitRestDays` | a spent rest day: member, date, optional habit, `usedAt` |

The new booleans and `whenKind` are nullable columns with a default (the same pattern as `owner`), so the many places that build these rows by hand keep compiling. Read null as the default.

## Back-fills (once, idempotent)
- Routine frequency from the parent's days: seven days `daily`, one day `weekly`, anything else (including none or an unreadable list) `days`. `showOnCalendar` is true. Only rows with no frequency are touched.
- Habit `startedOn` is the local date of `createdAt`. Only rows with no start date are touched.
- Both run in the v20 migration, after restoring an older backup, and when a v2 phone's new routine or habit arrives.

## Sync
- New kinds: `time_ask_created`, `time_ask_answered`, `time_ask_closed`, `time_ask_deleted`, `routine_tick_set`/`_cleared`, `routine_skip_set`/`_cleared`, `routine_owner_override_set`/`_cleared`, `habit_rest_day_used`/`_cleared`. All silent in the activity feed and in `notify-partner` for now.
- New columns ride on `calendar_event_*`, `routine_event_*`, `habit_*`, `subscription_*` under the keys in `TimePayloadKeys`. A missing key keeps the stored value, so a v2 phone's edit never wipes a v20 field; an explicit null clears it.
- An answered or closed ask never changes again. A clear from a later second beats a set; within one second the later arrival wins. Deleting a routine removes its ticks, skips and overrides and blocks late ones.
- Device-local view state (who is shown, which chip is on, the earlier-today block) is not stored in the database.

# Time v3: maths (V3.7b)
Pure Dart in `lib/v3/time/`; no UI and no database calls. Providers read rows, turn them into plain inputs (`PlanInput.fromRow`, `RoutineInput.fromRows`, `HabitInput.fromRow`, `HabitKeeps.fromCheckins`, `TimeBoughtBill.fromRow`) and pass "now" from the injected clock. Dates are civil dates (UTC midnights); times are wall minutes. `CoveTimeZone` (device, fixed, or a test zone) turns stored instants into wall time.

| File | What it does |
|---|---|
| `time_occurrences.dart` | Plans (once, every day, weekdays, weekly, custom days, every two weeks, monthly, yearly) and routines (daily, some days, weekly, monthly) into occurrences for a day, week or month, for one person or both, with skips and "Just tonight" owners |
| `free_together.dart` | The one free-together rule (below), today and tomorrow, window labels |
| `clashes.dart` | Clashes on a day; a proposed plan's clashes, who is busy, and the nearest free windows |
| `fill_the_gaps.dart` | Candidates and their windows |
| `time_bought.dart` | Hours and money across bills that buy time |
| `habit_maths.dart` | Streaks, rest days, counts, dots, the month grid, "1 left" |
| `time_format.dart` | "7 PM", "5:30 to 7:30 PM", "3h 30 min", "Fri 23" |

## Rules as built
- **Occurrences.** A plan keeps its wall start time every day it repeats and keeps its real length, so a plan across a daylight-saving change ends at the right wall time. A plan or routine crossing midnight shows on both days. A monthly plan or routine on the 29th, 30th or 31st runs on the last day of a shorter month (30 Apr, 28 Feb, 29 Feb in a leap year). A yearly big day on 29 Feb shows on 28 Feb in other years. Unknown `recurrence` values repeat weekly, as v2 does.
- **Free together.** From now (rounded up to the minute) or 06:00 to the day's end, not covered by any plan or routine of the people asked about, in windows of at least `kFreeTogetherMinMinutes` (30). The day ends at the start of the routine titled "Lights out" (matched by title), else 23:00. All-day plans (big days, birthdays) do not block time. A window's shown start rounds up to 5 minutes. Window length is real time. "Tomorrow" is the total from 06:00 and the first start: "3h 30 min free after 7 PM". Labels: "all day" (06:00 to the day's end), "after 7 PM" (to the day's end), else "5:30 to 7:30 PM". Home's Free together widget alone reads today's windows from 06:00 and shows the one containing now, else the next (`V3.21o`, see V3_DECISIONS.md).
- **Home headline** calls the same rule (`computeFreeTogetherWindows` is a thin wrapper) and now ends the day at Lights out.
- **Home headline agrees with the widget (`V3.21y`, Saba 28 Dec, PROPOSED 3, Ancy confirms wording).** When now is inside a window (today's windows counted from 06:00, as the widget reads them), the headline names that window's end, written as the widget writes it: morning "Free together until 7:40 AM.", evening "Free until 5 PM." (24-hour phones "17:00"). Before a window, and after the last one, it is as before ("Free together from 7:10.", "Free at 6:10.", or the next rule). A day with no plans is one window to the day's end ("Free together until 11 PM."). Home's headline slot picks `homeHeadline24HourProvider` when the phone uses the 24-hour clock.
- **Clashes.** Two timed plans that overlap and share a person ('both' includes everyone). Routines and all-day plans never clash. Suggestions for a proposed plan: free windows for its people that fit its length (at least 30 minutes), from today or three days before it to six days after, the nearest four by start, shown in date order. "Move it to" takes the window's start.
- **Fill the gaps.** A bill or EMI unpaid and due within 3 days, overdue included (2 minutes); a routine occurrence today for you whose start has passed and nobody has ticked (its length); a to-do with an estimate. Shortest first; each goes in the first window today that fits, else tomorrow's ("tomorrow"), else is left out.
- **Time bought.** Active, open bills with typed minutes. Money is the bill's amount per month (yearly bills divided by 12). Hours are rounded from the summed minutes.
- **Habits.**
  - "Times a week" is cadence `times_a_week` with the count in `targetDaysPerWeek` (V3.7a's proposal, confirmed). A v2 time in the cadence (`daily@07:00`) is used when `whenMinutes` is empty, so no back-fill is needed.
  - Today never breaks a streak and counts once kept. A habit started today is 1 only when kept.
  - Rest days are per person per date: one covers every day habit that person missed that date, and it counts in the streak. In each month, the first two dates (in date order) among recorded rest days and days with a miss are rest days; the maths returns the ones still to record. A miss on the last day of a month uses that month's. Week habits do not use rest days.
  - Paused days are neither kept nor missed. The schema has only `pausedUntil` (the day it counts again), so a pause runs back to the day after the habit was last kept before then. A `from` can be passed when it is known.
  - Week streak: Monday to Sunday weeks that meet the target. This week counts once met and never breaks it while in progress. The week a habit started in is never a miss. A week with a paused day is never a miss.
  - "Kept this month" and "this week" count past due days that were not paused, plus today once kept. "With Ancy" counts the days both kept it, out of the same days.
  - Till it sticks: due days kept (not in a row), day habits only. "Habit sticks" shows on the day kept reaches 66.
  - Every habit kept: days on which every due day habit of yours was kept, or a rest day; days with none due are skipped. Week habits are left out.
  - Month grid: all, most (at least half), some (less than half), none, rest, no habits, future.

## The Time tab is the Day view (`V3.17a`, change 39, 9 Dec 2026)
- **The Time tab opens on today's Day view** (`V3TimeTab`, `lib/v3/time/v3_time_tab.dart`). Day, Week and Month swap in place inside the tab (`V3TimeTabScope`; `openCalendarView` uses it, and still replaces the route for a Day page pushed elsewhere). A tab root has no back arrow. Leaving the tab drops its state, so Time opens on today's Day again; the view switch goes back to Together through `AppShell` as before (V3.15b).
- **The old Time page is retired** (`v3_time_page.dart` deleted). Its data (`computeTimePage`) stays: Home's Time widgets read it, and `v3TimeIsDayOneProvider` reads its day-one rule. The habit-sticks quiet card moved to the Day view under the strip (today only). `RoutineFilter` is gone; `RoutinesPageData.total` replaces its counts.
- **The routine tick:** the Day view's routine rows open the calendar routine sheet (692:35715: Skip tonight, Ask Ancy, both with a 5-second Undo). "Done for today" stays on the Routines list's sheet. No Day-view tick was invented (Saba to confirm; V3.17e builds the Routines foot). V3.17e: a stop on the Routines line opens the sheet with Done for today.
- **Habits today** (PROPOSED, NO-FRAME): today only, after Fill the gaps. "Habits today" with TRACKER → (opens Habits), "<n> left today" (day habits not yet kept; "All done today" at 0), then each habit of the day in the view, timed or not, as All day draws them. Hidden with no habits. It follows the view switch.
- **Day one** (PROPOSED, NO-FRAME): no plans, no active routines, no habits. The Day view keeps its title, control and strip, then "Nothing planned" with the empty-day line (692:42650) and the shared day-one steps with the old page's three starters (Add a plan, Set up routines, Start a habit).
- Deep links, notifications and Home widgets are unchanged: anything that opened the Time tab now lands on the Day view; Routines and Habits still push their pages.

## The old Time page (`V3.7c`, retired in V3.17a)
- **Next up** is the next timed plan today that has not started, for either of you. With none left today it is the first timed plan in the next 60 days, labelled with its day ("Fri 23") in graphite, not burnt. All-day plans and big days are never Next up; the Calendar row names the next big day within a week.
- **The strip** has one tick per 15 minutes from 6 AM to 11 PM (69 ticks, as the prototype). A tick is a plan if a plan for either of you covers it, a routine if a routine does, free together if it is inside a free window from the shared rule, otherwise quiet. Ticks before now are dimmed by the strip.
- **The sentence** names each window's start: none "No free time together today." (no frame), one "Free together at 8:00.", two "… at 8:00 and 9:30.", more "… at 6:00, 7:30, 8:45 and 9:30.".
- **Routines today** lists today's routines that nobody has ticked, by time (skipped ones are gone; "Just tonight" changes the owner shown). "N done earlier" counts those ticked today.
- **The tick** writes `LocalRoutineTicks` for today with the tapper as the member, whoever owns the job. The row leaves at once; Undo (5 seconds) clears that same tick.
- **The rows:** "N plans today" counts every plan today, all-day ones included; "N jobs at home" counts active routine jobs; Habits shows what is left for you today and your every-habit streak, "All done today" when nothing is left, "Start your first habit" with none.
- **Day one** is no plans, no active routines and no habits.

## The Calendar Day page (`V3.7d`)
- **Who is shown** (Both of you, You, Ancy) and the **chips** are kept on this phone per person (`v3_calendar_who_<id>`, `v3_calendar_show_<id>`), never synced. One person shown means plans and routines that are theirs or for both, their habits, their spends and their free time.
- **Week strip.** A dot for a plan, a burnt dot for a big day, ₹ for an unpaid bill, subscription or EMI due that day (the next due date of each, from the commitments due snapshot). Past days show one grey dot and no ₹.
- **All day.** The first big day from the selected day to six days after ("is today" on it, "is on Friday" before). Weekly habits kept with Ancy, and habits with no time, sit here; every other habit sits on the grid at its time, or at its "when" (morning 7 AM, afternoon 1 PM, evening 6 PM, night 9 PM). Spent shows on past days and today only, when above zero.
- **Rest of today.** The shared free-together rule for the people shown. Figure: "1h", "1h 30", "45 min". "short gaps" when every window is under an hour. The strip has one line per 5 minutes from now to the day's end; hour labels in between, the last with AM or PM. A future day uses its weekday as the label and counts from 6 AM. A past day: "N plans, M habits done", or "Nothing was planned.".
- **Schedule.** On today the grid starts at the hour now is in; "Earlier today" (closed by default) opens the rest from 6 AM or the first item. Other days show the whole day with no fold. "N left today" counts plans and habits from now that are not kept; with only Plans on, "N plans left today". Habits at the same time stack as rows; any other overlapping cards share the width in columns. Below 200dp a card keeps only its name.
- **Fill the gaps** shows on today only. A bill reads "Pay <name>". + writes a plan for the tapper in the window's start for the job's length; Undo deletes it. It never marks a bill paid.
- **Fill your free time** scrolls to Fill the gaps (the prototype's behaviour; there is no list frame).

## Calendar Week and Month (`V3.7e`)
- **One page per view.** Day, Week and Month are three pages; the control swaps the page without a slide and passes the selected day on. Week shows the Monday-to-Sunday week holding it; Month shows its month with it selected. Arrows or a swipe move the selected day by a month (kept, or clamped to the month's last day, so 31 Jan goes to 28 or 29 Feb); a swipe on Week moves it a week.
- **Week free time.** The shared free-together rule per day: from now today, from 6 AM on later days, none on days that are over. "Rest of the week" from today to Sunday; a later week is labelled "The week" and counts all seven days; a week that is over has no free block. The figure is whole hours ("23h"), "45 min" under an hour. Each bar line is 30 minutes; when a day passes 21 lines every bar is scaled so the longest is 21.
- **Day rows.** Plans by start time (all-day plans first, with no time); an all-day big day is a gift row; a timed big day carries "BIG DAY". A card is tinted only for a plan for both of you that is not over. Lines: "Due" with the day's unpaid bills, subscriptions and EMIs (each bill's next due date, as on the Day page); on today the free time left ("free together tonight" from 5 PM, "today" before); on a later day the longest free window ("Both free after 7 PM", "Free all day" for one person); on today and past days "All habits kept" or "2 of 3 habits" (day habits due that day; weekly habits are left out) with what was spent ("so far" on today).
- **Counts.** Week: plan cards in the week, and the due total. Month: plans starting in the month; birthdays are all-day big days that repeat every year and are counted apart.
- **Month grid.** Past dates grey; past days with plans one grey "Over" dot; ahead, a burnt dot for a big day, a black dot for plans, ₹ for a bill due. Each date reads its marks in words.
- **Maths once.** Week, month and the selected day are Riverpod providers keyed by day; scrolling and drawing never recompute them.


## Plan and routine sheets (`V3.7f`)
- **Who may change it.** A plan or routine for both of you: either of you, and every picker says "<partner> will see this change" before Done. One person's: only that person; the other sees the rows without chevrons and no buttons.
- **Edits save on Done** of each picker, as the same outbox kinds as adding, carrying the whole record and its v20 fields, with a "Saved" toast and Undo (writes the old record back).
- **Move it** (until V3.7g's picker) moves the start in 15-minute steps and keeps the length, on the same date. Time on a repeating plan changes every occurrence.
- **Cancel plan** asks once, then hides the plan and deletes it when the 5-second Undo runs out (pending-delete service).
- **Free time back.** The free-together rule for today run without the plan or routine; the line gives the length of the free window that would hold it. It shows only for a plan or routine today that starts from 5 PM and has not ended, and only to someone who may change it. Plans for both and routines count both of you ("you both get"); a plan for one person counts that person ("you get").
- **Skip tonight** records the date tapped as skipped (`routine_skip_set`), with Undo (`routine_skip_cleared`).
- **Ask Ancy / Can you take this?** opens Hand it over (V3.7j). Only on your own routines.
- **List variant** shows Done for today to anyone (a tick is the tapper's, as on the Time page), Can you take this? on your own, Edit routine to whoever may change it (the v2 Routines page until V3.7i passes `onEdit`).
- **Repeats** on a routine edits the parent's weekdays and the frequency (seven days daily, otherwise some days; one day stays weekly if it was). A monthly routine shows "On the 1st" and is edited in the routine form.

## Add a plan (`V3.7g`)
- **Who.** Both of you is first and the default; with no partner only You shows. A plan for both is on both calendars; a plan for Ancy alone says "Ancy will see it." and asks nothing (asking is V3.7h).
- **Suggested windows.** The shared free-together rule for the plan's people, from now, over 14 days: the longest window of each day, the first four days that have one. Picking one takes its start and two hours (the prototype's length), cut to the window's end.
- **Opening day.** From the Day page on another day the plan starts there: that day's window if there is one, otherwise 7 to 9 PM (frame 3). Otherwise the first suggested window, or 7 to 9 PM today.
- **Pick a day.** Green dot: the plan's people have a free window that day. Past days cannot be picked. Moving Starts keeps the length; Ends may pass midnight (up to a day after the start). An end at or before the start disables Done and Save with "Ends before it starts.". The burnt line names the first plan or routine of the plan's people that overlaps.
- **Repeats.** Every day stores `daily`; Weekdays `weekly` with Monday to Friday; Weekly `weekly` with the picked day. The plan starts on the first such day from the opening day. The clash step runs for once plans only.
- **Clash.** V3.7b's `checkProposedPlan` on Save. "Move it to" takes the picked window's start and keeps the plan's length ("Move it to Sat 24" on another day, as the prototype words it). "Add it anyway" saves as it is. Nothing blocks saving.
- **Reminder.** Default 1 hour before (frame 2). Scheduled on the saving phone when the plan includes the viewer and the time is ahead. The other phone schedules nothing yet.

## Asks and clashes (`V3.7h`)
- **One record, three meanings.** `LocalTimeAsks.kind` is `plan` or `handover`. A `plan` ask is a *join* when its plan is the asker's own (owner = `fromMember`) and a *move* when it is the person asked's own (owner = `toMember`). No new values on the wire.
- **Never changes the other calendar first.** "Ask Ancy" in Add plan saves the plan as the asker's own and creates the ask. Only "I'm in", on the phone asked, writes: a join makes the plan a plan for both, a move moves it to the proposed time, a "Just tonight" hand-over writes an owner override for that date, "From now on" changes the routine's owner. Then the ask is answered `accepted`. "Not this time" writes only `declined`; the plan stays the asker's.
- **Stale.** A waiting ask closes when its proposed start has passed. Whichever phone shows the card first sends `time_ask_closed`; a second close or a late answer is ignored (an answered or closed ask never changes again). "From now on" hand-overs have no time and never go stale.
- **One card.** The oldest waiting ask for you shows; the next shows once it is answered. The free words: "You're both free" when neither of you has a plan or routine then (leaving out the plan asked about); "You have <name> then." when you do; nothing when only the asker is busy.
- **Clash card.** The first clash of the day (V3.7b rule) for who is shown. With Ancy's own plan: "<Ancy> has <her plan> then." and "Same time as <your plan>." (the frame's "a team dinner" and "Riya and Karan's" are short forms a person wrote; Cove uses the plans' names). "Ask Ancy" proposes the nearest free time for her plan that clears the clash: in a window before it, the end of the window; after it, the start. Once asked the card says "Asked Ancy to move it." / "Cove tells you when she does." (prototype) and keeps only Keep both. Two of your own plans: "You have two plans at 8 PM.", "Move one" opens the later plan's sheet. Two of Ancy's own plans show no card on your phone.
- **Keep both** is stored on this phone, per person, never synced, as the pair of plan ids with their times; moving either plan makes a new pair, so the choice is forgotten.
- **Notifications.** To the person asked: "Ancy asked you: <plan>, Thu 8 PM" (handoff `04-states-and-reminders.md`; the prompt's shorter form drops the time). To the asker: "Ancy said yes to <plan>", "Ancy can't this time". Closing is silent. Legacy (non data-v1) devices get blind lines "Ancy asked you" / "Ancy answered your ask". Needs the notify-partner redeploy.


## Routines (`V3.7i`)
- **One job, one parent.** A v3 routine is one `LocalRoutineEvents` row under its own `LocalRoutines` parent (the parent holds the weekdays; a monthly job's parent has none, so a v2 phone never shows it). v2 jobs that share a parent ("Weekdays", "Everyday") keep it until their days change in the form; then that job gets a parent of its own and the others keep theirs.
- **Groups.** Every day holds every-day and some-days jobs, Every week the one-weekday jobs, Every month the day-of-month jobs. Sorted by time; monthly by day, then time. The chip counts are by the routine's owner (not tonight's handover) and do not change with the chip.
- **Row status.** Only for today, and only when the job runs today: a skip says "Skipped tonight"; a "Just tonight" owner override says "<Ancy>'s tonight" (or "Yours tonight"); else a waiting handover ask you sent says "Asked Ancy" in burnt.
- **Form.** Defaults (prototype): You, Every day, 9:00 PM, 15 min, Just you 10 min before. Some days keeps at least one day. Every week defaults to Saturday, Every month to the 1st; the 29th to 31st run on the last day of a shorter month (V3.7b rule). Together reminds both of you, so the Remind picker offers no choice for it.
- **Stop, not delete.** "Stop this routine" sets `is_active` false (Undo sets it back); a stopped job leaves the page, the Time page, the calendar and the reminders, and its ticks and history stay.
- **Reminders.** Each phone schedules only the next reminder of each job its person gets, looking 35 days ahead, and refreshes on the Routines page and on app resume. The owner that day gets it (both for Together), and everyone with `reminder_both`. Skipped and already-ticked days are passed over.

## Hand it over and time bought (`V3.7j`)
- **Hand it over** sends one `handover` ask. Just tonight carries the routine's start and end on the day the sheet was opened for (today from the Routines list) and goes stale at that start. From now on carries no time and never goes stale. Nothing changes until she says yes: tonight writes an owner override for that date (it returns by itself the next day), from now on changes `owner`. Reminders follow the owner of each day, so until she answers they stay with you.
- **Time bought is a reading, not an amount.** Bills only (not subscriptions or loans) can carry `time_bought_minutes_per_month`, typed as whole hours. Empty or zero clears it. Active bills with hours count; the block and card sum their monthly cost (cycle-adjusted) and hours. No Money, Bills or bank total reads it.
- **Hints** (22 hours for a name with "cook", 18 for "house help" or "maid") are chips the person taps; the field always starts empty.
- **Card wording.** "back to you both." when the bill is shared (not private and paid by both); otherwise "back to you.". The "With the …" line shows only when other bills buy time too, and names them.
- **Amounts** in the block and card are full (₹9,000, ₹16,500), as the frames show, so the block never mixes full and short.

## Habits (`V3.7k`)
- One person at a time on the Habits page (You by default). The choice is page state on this phone and is never stored or synced.
- A keep is attributed to the person who tapped. A habit "with Ancy" keeps a tick for each of you (the apply step accepts either person's keep); a habit that is yours alone accepts only yours. You never keep for the other person, and their page is read only.
- Month grid levels come from `habitDayLevel`: none is paper; some, most and all step up the savings ramp (5, 6, 8). A past miss with a rest day left shows as a rest day (outlined, with the rest mark), never as some or most. The grid reads "<n> of <m> days all kept" to a screen reader.
- Rest days are worked out from the check-ins every time (`resolveRestDays`); none are written yet, so a late keep from the other phone can never leave a stale rest day behind.
- Pause writes `paused_until` (the day it counts again); the toast and the row say the last paused day ("Paused till Fri 23 Oct"). Stop writes `stopped_at`; Undo clears it. Both go through `habit_updated`, so both phones see them.
- "End of day" stays hidden (`kHabitsShowEndOfDay = false`) until Mood lands in Phase 8.

## Add a habit and habit sticks (`V3.7l`)
- **Start day.** A new day habit starts tomorrow; the line names its first due day ("Starts Fri 23 Oct" for Mon, Wed, Fri on a Wednesday) and its group ("with your morning habits"; Anytime has no group words). A Times a week habit starts this week when enough days are left for its target, otherwise next Monday. "Start a habit" from Habit sticks starts it next Monday. Edit never changes the start.
- **Defaults** follow the frames: a new habit is Weekdays, Morning, 7:00 AM, reminded at the time; picking Times a week (before When is touched) makes it Evening, any time, Off. A tapped day circle makes the habit Custom (all seven is Every day).
- **Reminders need a time.** With "any time" the reminder is Off and the row does not open. Each phone schedules only its own person's reminder: the next due day not kept, or for Times a week any day of a week whose target is not met.
- **Habit sticks** is the 66th kept due day (not in a row) of a day habit. It opens by itself only from the Habits page keep that makes it 66. Otherwise it is the quiet card on Time and Habits while the 66th day is less than 7 days ago and it has not been opened on this phone (so habits past 66 before v3 never bring it up). Opening it marks it seen, per habit and person.
- **"Kept together"** on the sticks page counts the 66 days on which the partner kept the habit too.


## Time across Home, Money and notifications (`V3.7m`)
- **One source.** Home's Next plan, Habit and Big days widgets and the headline's free-together spans read the same rows (`v3TimeSourcesProvider`) and maths as the Time pages (`lib/v3/home/v3_home_time.dart`). Until those rows load, Next plan and Habit fall back to the v2 lists for one frame; nothing else reads v2 on Home.
- **Next plan** is today only: the next timed plan not yet started, else one under way, else today's first all-day plan, for either of you. Routines are not plans here. A tap opens the Day page on today.
- **Habit widget** shows your habits and the ones kept with you, not stopped. Streaks, rest days, pauses and week habits are the Habits page's. The keep writes through `V3HabitWriter.keep`, the same rows as the Habits page; Habit sticks still opens only from the Habits page.
- **Big days widget** (Figma 486:11485) shows the next big day (birthdays included) within a year: "Fri · in 2 days" ("Today", "Tomorrow"), the day in burnt with its month, the name in caps. With none ahead it is hidden. A tap opens the Month view.
- **Home state card.** After a missed payment, a missed saving, the month report and the payday card (rule 5 order), a waiting ask shows as the "ANCY ASKED YOU" card, else today's first clash. One card at a time. There is no statement-check card on Home, so Time comes last.
- **Entry points (v3 flag on).** Plan reminders and a partner's plan notification open the plan sheet; routine reminders open the routine sheet; habit reminders open the habit's page; asks and answers open the Day page. A record that is gone leaves you on the Time tab (plans) or opens Routines / Habits. Widget taps that opened the v2 calendar open the Time tab; the routine widget tap opens Routines. The bill sheet's TIME BOUGHT card opens Routines over the sheet.
- **v2 stays for flag off.** The v2 calendar, routines and habits screens are untouched and still open with the flag off; the v3 shell no longer reaches them.

## v2 habits on v3 (`V3.7n`, decided by Saba on 4 Dec 2026)
- Every v2 `weekly:<days>` habit is read as 1 a week, which is what v2 counted (any tick in the ISO week keeps the streak); it still shows its days ("1 a week, Tue and Thu"). A plain v2 `weekly` (no days) is also 1 a week (`HabitInput.fromRow`). N = `targetDaysPerWeek` applies only to v3 `times_a_week` habits.
- Changed on 4 Dec 2026 (second decision): the first rule read `weekly:<days>` as N = `targetDaysPerWeek`, but the v2 form saved the number of days picked there, so `weekly:2,4` ticked once a week went from 12 weeks to 0 (cases B and B2).
- A tick on a day a custom-days habit is not due counts as kept for that day (`habitDayStatus`), so it adds to the day streak. It does not change "kept in October n of m" or the 66-day count, which stay over due days.
- Rest days stay derived from check-ins (`resolveRestDays`) and are not written to `LocalHabitRestDays`. The table and its sync events exist and are tested, but nothing writes them in real use; both phones derive the same rest days from the same synced check-ins.
- The streak table (`test/v3/v3_streak_table_test.dart`, cases A to D, B2 and six more) is the same or larger for every row.

## A later day and a past day (`V3.17c`, change log 54)
- **Only today has a now.** The Now line, "Rest of today", its strip and Fill the gaps show on today only. Every other day gets one white card under the week strip, then All day and the schedule as before.
- **A later day: FREE TOGETHER** ("FREE" in one person's view). The line is the longest free window of the day, counted from 6 AM to Lights out with the same maths as today ("7 to 10 PM · 3 h"). In Together, with no plan for both of you that day, it adds "Nothing planned for both of you yet. Add a plan to keep it." In one person's view the other person's free line stays under it.
- **A past day: HOW IT WENT.** The figure is what got done out of what was due for the people in the view: plans (a plan on a day gone by happened; plans have no done mark), day habits due that day (kept or not; a times-a-week habit is never due on one day, the `habitsLeftToday` rule) and routines (ticked that day). The line gives each kind that had any ("Plans 1 of 1 · habits 3 of 4 · routines 3 of 3."), then the one that slipped by name, "Two slipped." (counted in words) or "All of it done." Never red, never a percentage. A past day with nothing due shows no card; the schedule says "Nothing was planned."
- **Past plans are grey**: the solo plan grey with the title in graphite, whoever the plan is for.
- PROPOSED, no frame (Saba confirms): "Two slipped.", "All of it done.", "No free time together." / "No free time." on a later day with no free window, and "Plans n of n" leading the line when the day had plans (the frame's line has no plans part).

## The Week view: arrows, next week, last week (`V3.17d`, change log 54 and 76)
- **No week links in the header.** ‹ › sit at the end of the week's label row and step one week either way; the swipe does the same.
- **Words of the label row:** "Rest of the week" (this week, dates from today), "The week ahead" (any later week), "The week gone" (any earlier week). Weeks other than this one name both months in their dates ("12 Oct to 18 Oct"), as the frames do.
- **A week ahead: FREE TOGETHER.** An evening is 5 to 10 PM (`01-spec/03-rules-and-maths.md`). The figure is the free time inside the week's evenings, from the same free-time maths as the Day page (6 AM to Lights out, windows of 30 min or more), in whole hours ("11 h", "45 min" under an hour). An evening counts when it has at least 30 free minutes. The line names them: "Tue, Wed, Thu and Sat evenings are open for both of you."
- **A week gone: HOW THE WEEK WENT.** The Day page's past-day count summed over the seven days: plans (a plan gone by happened), day habits due (kept or not) and routines (ticked). The line gives the counts only, no names. A week gone with nothing due shows no card.
- The rows of a week ahead and gone show plans only (time inside the card); an empty day says "Free" ahead and "Nothing planned" gone.
- PROPOSED, no frame (Saba confirms): in one person's view the line drops "for both of you" ("… evenings are open."); one evening reads "Sat evening is open"; a week ahead with no free evening says "No free time together." / "No free time."; weeks two or more away use "The week ahead" / "The week gone" with the title "Week of 2 Nov".

## Routines at the foot of Time (`V3.17e`, change log 62, 71 and 76)
- **Only today.** The section shows on today's Day view, after Habits today. Other days have none (the schedule still shows their routines).
- **Counts:** "<n> left today" counts today's routines in the view not yet ticked (skipped ones are not today's). "<n> jobs at home" counts every active routine at home, whatever the view. Nothing left reads "All handled today" (the prototype's words).
- **Next** is the first routine not done that starts at or after now (prototype `timeRoutinesDoor`). One not done from earlier in the day stays a white "later" dot.
- **Ticks** are `good` up to the stop after the last done routine and `ghost` from there on (one split, as the prompt asks; the prototype colours each segment after a done stop).
- **Opening:** scrolled so the next routine is second from the left; with none next, + New routine is. Stops widen with the text size (128 at 100%).
- **Tap a stop** opens the routine's own sheet (the Routines list variant, 692:39034, with Done for today and its Undo). This answers V3.17a's open question: the tick from Time is made on that sheet. The stop never ticks.
- **The link** reads "All routines →" in sentence case as Figma 692:33794 draws it (the prototype's `.lab` shows it in caps like TRACKER).

## Habits as the frame shows it (`V3.17f`, change log 73)
- **A day's share** is the person's due day habits done that day, out of those due; a weekly-target habit joins the count only on a day it was done (prototype `time.js`). Paused habits do not count. A day with nothing due has no share: no fill, no outline, the date in graphite.
- **Tint:** `habit/kept` (`savingsRamp5`, #8EB759) over `paper` at 0.85 times the share. The streak itself still counts only "all done" and rest days.
- **A rest day** on the month keeps its share's tint and the small rest mark, with no outline (entry 73: no outlines on past days). The hatched rest day stays on the One miss is fine page (V3.17g).
- **The Habits check** is `V3HabitMarkCircle(segmented: true)`; the calendar's habit circles keep the continuous ring.
- **Arrows:** two 48 targets, glyphs 16 apart; the pair sits 16 into the page margin so the right glyph meets the content edge.


## Rest days, Stopped habits, the stick card and the edit forms (`V3.17g`, change log 54)
- **One miss is fine** (692:42460) is per person: the viewer's, or the partner's in their view (read only). The month is today's month. A day is green ("Done" in the key) when every due day habit was kept, hatched when a rest day covered it, ringed when it is today; days ahead and today still open are plain. Rest days are the existing `resolveRestDays` rule (two a month, first two misses in date order, they don't carry over).
- **Used rows** name the day habits missed that day and the every-habit streak the rest day held ("Gym, missed. The streak stayed at 6."), worked out as the streak up to the day before.
- **The foot line** is "<n> left in <Month>." With none left it adds "A miss this month ends the streak."; after a miss with none left, "A miss ended the streak on <day>." PROPOSED: the frame's "1 left in October. A second miss this month ends the streak." does not add up with two rest days a month, so the second sentence is shown only when it is true. Saba decides: keep, or move to one rest day a month.
- **Stopped habits** (692:42561): yours only, newest stop first, "Stopped 2 Oct · best 41 days" (the habit's best run). **Start again** writes `started_on` = today and clears `stopped_at` (old settings kept; old ticks no longer count, so the streak is 0); the toast "Started again. Day 1 is today" has Undo, which writes both back (`V3HabitWriter.setRun`).
- **The stick card** (692:42580, 692:42597): for 7 days after a habit's 66th kept day, on Habits and under the Day view's strip (yours only, not in the partner's view). It shows the habit's real current streak; **Nice** marks it seen on this phone for good (the same seen key as the celebration page). The card no longer opens the page; the page still opens by itself after the keep that makes 66.
- **Edit habit** puts With under How often (692:42410); Add habit keeps it after Remind me (486:32722). **Edit routine** drops New routine's "Shows on both calendars on the day." and ends on Stop this routine, then Delete this routine (kept from change 34; the frame has no Delete).


## Asking Ancy (`V3.17h`, change log 54)
- **Ask Ancy first** (692:42114) is a switch above the button on a plan for both, off by default (off keeps today's Save plan). On: "It shows as Waiting for Ancy till Ancy says yes." and the one button reads **Ask Ancy** (saves the plan as yours and sends a join ask). Off: the prototype's "Off: it goes on both calendars now." The switch is the app's ink switch, not the frame's green (rule 2: green only for done).
- **Waiting for Ancy** (692:42161): the tag "Plan · waiting for Ancy", Time as "Sat 24 Oct · 11 AM", **Asked** with the ask's real age ("2 min ago"; "Just now", "<n> hours ago" and "<n> days ago" are NO-FRAME), the white card, then **Remind Ancy** and **Cancel the ask** (burnt words, as the prototype).
- **Remind Ancy** (PROPOSED 5) sends the same ask again (`time_ask_created`, same id, same row), so Ancy's phone shows the ask's own notification once more ("Saba asked you: <plan>, Sat 11 AM"). At most once an hour per ask, kept on this phone (`v3_ask_reminded_<id>`, never synced). Toast "Nudged Ancy" (prototype); inside the hour nothing is sent and the toast says "Already nudged Ancy. Try again in an hour" (NO-FRAME). An answered ask never reopens, so a late reminder does nothing.
- **Cancel the ask** asks once (Cancel plan's confirm, V3.14b; every Cancel asks first), then cancels the waiting plan through Cancel plan's pending delete, toast "<plan> cancelled" with Undo. The ask row is left as it is: with its plan gone no card shows on either phone, Undo brings both back as they were, and the ask closes by itself at its time.
- **Your own clash** (692:42189): **Move one** now opens Move it to (52) for the new plan; a way picked moves the draft there and saves it (Save's check runs again), Pick a day and time opens Pick a day, closing stays on When. The dashed plan reads "<plan>, new, <time>".
- **Ask cards** (692:42218, 692:42274): a move reads "Move <plan> to Sat, 7 PM?", why ("It clashes with Ancy's <her own plan> on Fri.", else the free words), **Move it** / **Keep <day the plan is on>**. A hand-over reads "Take <routine> tonight?", "It's at 6:35 PM.", **Take it** / **Can't today**. Can't today (PROPOSED 6) answers no as Not this time does: Ancy's notification is the existing "Saba can't this time". The frame's "Ancy is out till 9." is not something Cove knows, so only the time shows. NO-FRAME: a hand-over for another night ("Take <routine> on Thu 22 Oct?") and from now on ("Take <routine> from now on?"). A join ask keeps 486:30203's card. Toasts are the prototype's (`askAns`), except Keep <day>: the prototype's "Kept on Fri" uses a banned word, so it reads "<plan> stays on Fri. Ancy gets told" (NO-FRAME).
- **Home** (692:42330) shows the same card as its state card till it is answered; it follows the asks table, so an answer on the other phone removes it once that answer syncs. Rule 5 order still puts a missed payment, a missed saving, the month report and payday before it.

## Empty and error lines; Ancy's view lines (`V3.17i`, change log 54)
- **The six lines** (692:42650 to 692:42748) are built once, `V3TimeEmpty` in `lib/v3/time/time_empty.dart`: the title (Bold 16), the line (graphite), one white small button. Title and line read as one block to a screen reader.
- **Empty day**: a today or later day with nothing in the view shows only "Nothing planned" and its line with **Add a plan**: no Schedule heading, no chips, no Free together card (said once). A day with only routines or habits shows them. A past day keeps "Nothing was planned." (V3.17c). Day one (V3.17a) is unchanged.
- **Empty week**: this week and weeks ahead with no plans and no birthdays. This week keeps its free chart and Day by day (routines and habits by day); a week ahead shows the lines in place of the Free together card and the seven "Free" rows. A week gone keeps its rows ("yet" is for later).
- **Empty month**: "No plans in <Month> yet" under the grid (the real month), the legend row keeps only its arrows, and the selected day does not repeat "No plans".
- **View words (PROPOSED)**: "for both of you" becomes "for you" / "for <partner>"; "either of you" the same.
- **Routines, Habits**: a view with none while the home has some shows the frame's lines (the Routines sub reads "None yet"). Ancy's Habits view is read only (change 36), so it has no Add. A home with none keeps its day one (rule 5).
- **Couldn't load <partner>'s plans**: when the plans read fails with a partner in the home, Time's sources go on with your last-read plans instead of failing the page. Day, Week and Month show the quiet white card (graphite mark, never red) under the strip or tabs, and pull down re-reads the plans (`v3PartnerPlansRetryProvider`, at most 5 s); the card's screen-reader action is "Try again". Pull to refresh is only on while it fails. A read failure of routines or habits still shows the old one grey line.
- **Ancy's view sub-lines**: "Ancy's day · 21 Oct", "Ancy's week · 19 to 25 Oct", "Ancy's month · 8 plans" (the frames drop "today" and the year). Your own view and Together keep the date lines; today's page never said "Your day".
- **Ancy's habits** show in her view and Together (change 36), never in yours.
