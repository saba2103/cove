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
- **Tap areas**: day cells and the AM/PM halves are 48 tall. Day cells are about 34 wide at 320.
- **Retired choices**:
  - "1 day before" is gone from the minute reminders, but saved values still display.
  - The habit's "Any time" is gone from When.
  - The routine's Both reminder chip is gone.
