# 02 · Data model

The types are in `cove-v2.types.ts`. A small example in that shape is in `example-v2.json`. The prototype's demo data (in its own simpler shape) is in `03-prototype/demo-data.json`.

## Rules for every record

- **Ids, not names.** Every record has a stable `id`. Names can change.
- **Money is whole rupees as integers.** ₹2,491 is `2491`. Format only on screen (see `03-rules-and-maths.md`).
- **Real dates.** `YYYY-MM-DD`, `YYYY-MM`, `HH:mm`. The prototype stores day numbers and labels like `"Jul ’29"`; don't copy that.
- **Store what people typed; work out the rest.** EMIs left, end month, paid so far, goal progress, streaks, totals and % are calculated, never stored (except caches).
- **Sync fields on everything:** `createdAt`, `createdBy`, `updatedAt`, `updatedBy`, `deleted`. Two phones write to the same Drive files, so merge by `id`, newest `updatedAt` wins, deletes are soft.
- **Privacy is a field, not a guess.** Mood entries and papers marked "just me" are written to the owner's own Drive space, never the shared folder.

## Entities and where they show up

| Entity | Typed in | Worked out from it | Shown on |
|---|---|---|---|
| Spend | date, name, category, amount, who paid, for whom, paid with, note | totals, pace, runs-out date, category shares, who spent, biggest | Spends, Category, Spend, Home Spent, Money, Month report |
| Category | name, colour, optional budget | left / over per category | Spends, Budget sheet, reports |
| Budget | monthly amount, warn at | daily amount, keep-to, left, over by | Spends, Money, Home |
| Income | monthly salary or one-time (incl. expected) | this month, payday in, where the pay goes, no job yet | Income, Money, Home headline |
| Bill + BillPayment | name, kind, amount, repeats, due day, how, who | ₹ a month, left this month, next bill, set aside for yearly | Bills, Spends (Bills section), Money, Home Bills |
| Loan + LoanPayment | name, type, lender, EMI, total EMIs, first EMI month, due day, how, who | EMIs left, end month, left to pay, paid back %, loan-free date, share of pay, plans | Loans, All loans, Loan, Money, Home Loan-free |
| Holding | kind, where, put in, worth now | grown, growth % | Savings Portfolio, kind page |
| Goal | name, target, by, photo | put in so far, % , monthly needed, reached | Savings Goals, Goal, Home Goals, celebrations |
| SavingPlan + SavingEntry | SIP or one-time, amount, day, goal, kind, how | saved this month, saved from pay %, coming up, history | Savings, Money, Home Savings |
| Account | bank or card, nickname, last 4, statement day | keep ₹X in, next statement, this cycle | Accounts and cards, Statement check |
| Plan | name, date, time, who, kind, repeats, ask | next plan, free time together, clashes, big days | Time, Calendar, Home Next plan / Big days |
| Routine + RoutineDone | name, repeats, days, time, minutes, owner | routines today, time bought | Time, Routines |
| Habit + HabitCheck | name, cadence, part of day, with partner | streaks, month calendar, left today, rest days | Habits, Habit, Home Habits |
| TodoList + Todo | list, text | open count | To-do, Home To-do |
| MoodEntry | level, feelings, line, three good things | mostly, this week, felt most | Mood, Mood insights |
| Folder + Document | name, folder, files, who sees, ends / renews | coming up, reminders | Documents |
| PersonSettings | widget order, reminders | | Home, Profile |

## Changes from the prototype's shape

| Prototype | v2 |
|---|---|
| `spend.day` (number), `time: '9:05 PM'` | `date: '2026-10-01'`, `time: '21:05'` |
| `spend.who: 'You' | 'Ancy'` | `paidBy: personId` |
| `spend.cat: 'Eating out'` | `categoryId` |
| `emis[]` with `left`, `ends: 'Jul ’29'` | `Loan` with `totalEmis` + `firstEmiMonth`; left and end are worked out |
| `subs[]` and `bills[]` in two lists | one `Bill` list with `kind: 'monthly-bill' | 'subscription'` |
| `goals[].saved`, `holdings[].worth` stored | worked out from `SavingEntry` (put in); worth stays typed |
| `income.pending` | `income.expected` |
| `habits[].streak` stored | worked out from `HabitCheck` |
| UI state (tabs, filters, chosen widget) in the same object | keep UI state on the phone only, never in Drive |
