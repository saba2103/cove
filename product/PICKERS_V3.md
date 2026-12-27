# Pickers (V3.14h)

Figma "Pickers (from the developer)" `692:45435`. How long, Remind, Repeats and By when follow change 63, not 61.

## One anatomy: `V3Picker` (`lib/v3/widgets/v3_picker.dart`)

Every picker is a `V3Popup` with the same parts, top to bottom:

- **Label**: caps, graphite.
- **Hero**: the pick, as a word or an amount with a unit.
- **Line**: what the pick means ("Rings at 7:20 PM, on both phones.").
- **Rule**: an ink line.
- **Chooser**: rows, chips or a calendar. Each option carries its own meaning.
- **Foot** (optional).

How a pick works:

- One tap picks and closes. Only Time has Done.
- A pick resolves to `V3Picked<T>`, so a picked null (No reminder, No date) is different from closing.
- Screen readers see a dialog. Rows and chips are buttons in a group, with selected state and their own tap action.

## The six pickers

| Picker | Code | Used by |
|---|---|---|
| Time | `showV3TimePicker`, `pickTimeFor` | Plans, routines, habits, Pick a day |
| Day of the month | `showV3DayOfMonthPicker` | Cards, bills, loans, income, SIPs, savings |
| How long | `showV3TakesPicker` | Routines |
| Remind | `showV3RemindPicker` (minutes), `showV3RemindDaysPicker` (days, NO-FRAME) | Plans, routines, habits; bills, loans, SIPs |
| Repeats | `showV3RepeatsPicker`; bills use `showV3HowOftenPicker` (NO-FRAME) | Plans; bills |
| By when | `showV3ByWhenPicker` | Goals |

The maths lives in `lib/v3/pickers/picker_maths.dart`.

## Decisions

- **The evening before** is stored as minutes before the start: start + 240, so it rings at 8 PM the day before. There is no schema change, and labels read "The evening before" when the minutes match.
- **Last day of the month**:
  - Cards store it as `0` (`kCardStatementLastDay`) and routines store it as `31`.
  - The calendar shows only the real month's days.
  - Short months use their last day for 29, 30 and 31.
- **Time keeps a plan's length.** Changing the start moves the end with it. In Pick a day, an Ends at or before Starts means the next day.
- **Time ruler**:
  - A tick every 15 min. Off-grid times (6:35 PM) are kept until you slide.
  - Grey bands are the plans and routines already on that day.
  - The snap is skipped under Reduce Motion.
  - Screen readers treat it as an adjustable slider.
  - **Names that do not overlap (V3.21x, finding 24, PROPOSED 2, NO-FRAME).** Each band's name gets the room from its left edge to the next band that starts after it, or to the ruler's visible end. It is whole when it fits with 4 px to spare (as before), clipped with "…" from 32 px, and hidden below that; of bands that start together the first keeps the name. Names never paint over each other, and bands and names stop at the ruler's edges.
  - When a name under the marker is clipped or hidden, the line under the ruler names the bands there: "Dentist, 3 to 4 PM", "Dentist and Gym, 3:30 to 4 PM" (the time is where they overlap; 24-hour phones "15:30 to 16:00"). It is one line clipped with "…", in the clash colour, and keeps the grey line's height. Otherwise the line is as before: the clash line on a band, "Grey is something already on that day." off one. Screen readers hear the line when it changes.
  - Two bands that touch have a 1 px paper gap between them.
- **Tap areas**: day cells and the AM/PM halves are 48 tall. Day cells are about 34 wide at 320.
- **Retired choices**:
  - "1 day before" is gone from the minute reminders, but saved values still display.
  - The habit's "Any time" is gone from When.
  - The routine's Both reminder chip is gone.

## Who, fund, goal, pause, move, bring in and Pays from (V3.14i)

Changes 61, 63 and 67. Figma `692:45833` … `692:46103`.

| Picker | Code | Used by |
|---|---|---|
| Who | `showV3WhoPicker` | Plans (Who in the plan sheet) |
| Who puts in | `showV3WhoPutsInPicker`, `pickSavingWhoPutsIn` | SIP, one-time saving, goal |
| Which fund | `showV3FundPicker` | SIP fund name |
| Goal | `showV3GoalPicker`, `pickSavingGoal` | SIP, one-time saving, Bring in |
| Pause | `showV3PausePicker` | Habit › Pause |
| Move a plan | `showV3MovePicker`, `movePlanOptions` (`lib/v3/time/move_plan.dart`) | Plan › Move it |
| Add to what's there? | `showV3AddToWhatsTherePicker` | Bring in |
| Pays from | `V3PaysFromRow` (`lib/v3/widgets/v3_pays_from_menu.dart`), a drop-down, not a pop-up | SIP (under Due on), Bring in |

Pickers live in `lib/v3/pickers/v3_choice_pickers.dart`.

Decisions:

- **Who / Who puts in**: 44 face tiles, the pick white with a 1.5 ink outline. Shares are 50-50 only. With no partner, Who puts in is you and no picker opens.
- **Which fund**: only names already in Cove, then "+ New" to type one (NO-FRAME).
- **Goal**: forms keep "+ New goal" as the last row (NO-FRAME). A goal not started reads "Starts …" in graphite, never green.
- **Pause**: previews; only Done keeps it. At large text the four lengths wrap 2 x 2.
- **Move a plan**: Later today is start + 90 min rounded up to the half hour and hidden past midnight. Weekend is the next Saturday (Sunday on a Saturday). Free/busy comes from `checkProposedPlan`. A solo plan reads "Free" (NO-FRAME). None of these leads to Pick a day.
- **Pays from**:
  - Banks only. The kind reads Salary when a salary income lands there, else Savings (PROPOSED: Cove stores no account type, and has no joint accounts yet).
  - HOW IT GOES IN stays under it in the SIP form and Bring in. One-time saving keeps its Paid from chips.
- **Two-word check** (change 67, PROPOSED 4): not built. Invite and join still ask for the two words.

## Day and month only: the birthday (V3.21a)

A birthday is a day and a month, so `V3IncomeDatePickerSheet(dayAndMonth: true)` shows no year anywhere: header "March", no weekday row and no weekday offset (the year is not the person's), days spoken "14 March". The arrows wrap December to January. Tapping the month name opens the twelve months, three across (PROPOSED 5, NO-FRAME; hint "Choose a month", PROPOSED). Picks carry the fixed leap year 2000 (`dayAndMonthYear`) so 29 Feb exists; it is never shown. Only the birthday uses this mode; every other caller keeps its year.

## A mood day: today and the past (V3.21e)

Mood's day control (a calendar button on the Mood page's top row, beside the view pill, and on the right of the add sheet's top row; PROPOSED 6, NO-FRAME) opens `V3IncomeDatePickerSheet` with three opt-in settings, off for every other caller:
- `latestAllowedDate`: today. Later days are drawn dimmed and disabled (the screen reader says "disabled"); the next-month arrow is off in the current month.
- `markedDays` / `markedLabel`: your days with a mood carry a small dot under the number and are spoken "Wed 9 Dec, saved" (PROPOSED).
- `yearOnlyOutsideToday`: the header reads "December" this year and "November 2025" in another; a one-word header shrinks rather than breaks at large text.

The earliest day is the earlier of your first mood entry and the day the home was made (today with neither); the partner's entries do not count. A day with your mood opens its day sheet **with Edit** (a past day opened from the week stays read only, as V3.8e); any other day opens Add for that day ("How was Tue 8 Dec?", PROPOSED). From inside Add, a day with your mood closes Add (asking "Discard this?" first when something is picked) and opens that day. A day's mood is keyed by the day (`moodEntryId(member, date)`), so a second save of a day replaces it on both phones. A past day is shared as its own Just me switch says and starts from Privacy's Your mood as today does. Mood events never notify (`notify-partner` and the phone's pipeline both list `mood_entry_saved` as silent), so a backfilled day sends nothing; Home's Mood widget, the reminder's "checked in today" and the Today card read today's date key only.
