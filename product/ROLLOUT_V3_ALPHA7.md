# Cove `v3-alpha.7` (`3.0.0-alpha.7+9`) rollout note for Saba

*Release:* `3.0.0-alpha.7+9` (About shows `Cove v3-alpha.7 (9)`)
*Database:* schema **v20**. The migration only adds: new columns on plans, routines, habits and bills, and five new tables (asks, routine ticks, routine skips, "just tonight" owners, rest days). Nothing is dropped or rewritten. Your v2 routines get a frequency from their days (7 days: every day, one day: every week, otherwise some days) and your habits get a start date from when they were made. Every plan, routine, habit and check-in stays, and no streak gets shorter. A v2 weekly habit shows as "1 a week" with its days (for example "1 a week, Tue and Thu"): any tick in the week keeps its streak, as in v2.
*APK:* `build/app/outputs/flutter-apk/app-release.apk`

---

## 1. Back up now, on both phones

1. Open Cove, then More (or Profile), then **Backup & restore**.
2. Check that Google Drive is connected and the recovery passphrase is set.
3. Tap **Back up now** and wait until Last backup shows today.
4. Do the same on Ancy's phone.

Older backups (v15 to v19) restore on v20. A v20 backup on an older build is refused before anything is touched.

## 2. Install in place. Never uninstall.

> [!CAUTION]
> Never run `adb uninstall com.app.cove`, never uninstall Cove from Settings, and never run `flutter drive` against a phone without `--keep-app-running`. An uninstall wipes the database, the encryption key and your Home photos.

```bash
adb devices -l
adb -s <saba_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
adb -s <ancy_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
```

If one phone updates before the other, the older phone carries on: it ignores the new Time events and keeps every plan, routine, habit and check-in. When it updates, it catches up. "Try the new Cove" stays on across `install -r`.

## 3. What to try together

1. **Open Time.** The Time tab shows Next up, today's strip (plans, routines, free together, now), Routines today and the rows into Calendar, Routines and Habits.
2. **Add a plan for both.** + → Plan: name it, keep "Both of you", Next, pick one of "YOU'RE BOTH FREE", set a reminder, Save plan. It shows on both phones.
3. **See a clash.** Add a plan for both at a time Ancy already has a plan. Add plan shows "You're both busy then." with "Move it to …" and "Add it anyway". Add it anyway, then open that day: the clash card sits under the chips with "Ask Ancy" and "Keep both".
4. **Ask Ancy.** On Add plan's last step tap "Ask Ancy" instead of Save plan. Nothing lands on her calendar until she says yes.
5. **Answer an ask.** On Ancy's phone, "ANCY ASKED YOU" (with your name) shows on top of the Day page and the Time page. "I'm in" puts it on both calendars; "Not this time" tells you kindly.
6. **Add a routine and hand it over.** Routines → + → "What needs doing?". Then open it and tap "Can you take this?": try "Just tonight" (it comes back tomorrow) and "From now on" (it becomes Ancy's when she says yes).
7. **Skip tonight.** Open a routine from the calendar and tap "Skip tonight". The line says how much free time it gives back. Undo is there for 5 seconds.
8. **Add a habit.** Habits → + → "What's the habit?": try Weekdays, Custom and Times a week.
9. **Keep one.** Tap its circle on the Habits page or on Home's Habit widget. A second tap the same day undoes it.
10. **Let a rest day be used.** Miss a habit for one day. The next morning the streak is still there, the month grid shows an outlined tile, and "One miss is fine" says one rest day is left.
11. **Day 66 (Habit sticks).** On the phones this needs 66 real kept days, and the release build has no fixture loader. To see it now, look at the golden `test/golden/goldens/v3_habit_sticks.411dp.light.png` and its 393-wide screenshot in `build/reports/V3.7_unframed.md` / `build/compare/V3.7n/`. The tests take a fixture habit through day 65, 66 and 67 (`test/v3/time/v3_add_habit_test.dart`). It opens once, silently, then is gone.
12. Also new: Home's Next plan, Habit and Big days widgets read the Time data; a waiting ask or a clash is the one card on top of Home; a bill can "Buy time" (bill form → Buys time → about how many hours a month), and Routines ends with "Time bought".

## 4. Built without a design (please look at these)

Every screen built without a Figma frame is in **`build/reports/V3.7_unframed.md`**, one row each, with a screenshot at 393 wide and what to check.

These frames did not exist:
- Edit a plan, and a plan's "Move it" picker
- The cancel-plan confirmation
- Edit routine (and stop a routine)
- "Pause for a few days" and the "Stop this habit" confirmation
- Edit habit
- The "One miss is fine" page
- "Fill your free time"
- The Birthdays chip's empty state
- "Open the day"
- Ancy's view of the Habits page
- The bill's field for the hours it buys ("Buys time")
- What "End of day" opens (hidden until Mood, Phase 8)

The new wording for Ancy to confirm is listed in one place in `build/reports/V3.7n.md`.

## 5. Still v2, and what comes later

- **Still v2:** More, Profile and Documents.
- **Later:**
  - Phase 8: More, with Mood (and the "End of day" row), To-do lists (their time estimates in Fill the gaps, and + → To-do) and Documents.
  - Phase 9: illustrations. Habit sticks uses a line icon for the alarm clock for now.

## 6. Supabase: nothing applied, one redeploy needed

Nothing was written to the live project. These migration files are in git and are **not applied**:

1. `supabase/migrations/20261126000000_v3_budget_month_events.sql` (budget month)
2. `supabase/migrations/20261127000000_v3_income_events.sql` (income)
3. `supabase/migrations/20261128000000_v3_reports_and_allocations_events.sql` (reports)
4. `supabase/migrations/20261128120000_v3_commitments_events.sql` (commitments)
5. `supabase/migrations/20261202000000_v3_accounts_events.sql` (accounts)
6. `supabase/migrations/20261203000000_v3_savings_events.sql` (savings)
7. `supabase/migrations/20261204000000_v3_time_events.sql` (time, new)

The relay works without them, because `event_type` is plain text.

**notify-partner needs a redeploy** (`supabase/functions/notify-partner/index.ts`). Phase 7 makes `time_ask_created` ("Ancy asked you: …") and `time_ask_answered` ("Ancy said yes to …" / "Ancy can't this time") push to the partner; the other Time sync events stay silent. The Phase 6 savings change (`saving_goal_reached`) also still waits for this redeploy. Until it is redeployed, the partner gets no push for an ask or an answer; the ask itself still syncs and shows when Cove opens.

## 7. Back to v2 at any time

More, then toggle **Try the new Cove** off. v2 opens over the same database, and the v2 calendar, routines and habits behave as before.
