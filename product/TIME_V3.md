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
