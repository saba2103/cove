# 04 · States, nudges and reminders

## The five states to test every page in

The prototype's side panel switches between them (Scenarios). Build and test each page in all five.

| State | Demo day | What changes |
|---|---|---|
| **Today** (normal) | Wed 21 Oct | Mid-month, on pace to run out 27 Oct, one bill left, a plan in 30 minutes |
| **Day one** | Mon 1 Jun | Nothing added. Every page shows its day one (illustration, headline, "Start here" steps). Starts on Welcome. |
| **Missed a payment** | Mon 26 Oct | A by-you EMI slipped. One white card on top of Home and Loans: Mark it paid · Remind me tonight. |
| **Over budget** | Fri 30 Oct | Spends past budget: arc turns burnt from the day it ran out, "Over by", "Hold big spends till 1 Nov". Home says it once. |
| **Month end** | Sun 1 Nov | The month report opens by itself once. Home shows the report card, then "₹1,55,783 has no plan yet · Give it a job". |

## One nudge at a time

Home and each page show at most **one** card on top, in this order: missed payment → missed saving → month-end report → payday "give it a job" → statement check (More) → subscription check (Bills). Each has one burnt button and one quiet one (Later / Not now), and goes away when acted on.

## Celebrations (shown once, a whole page)

| Trigger | Page |
|---|---|
| A loan's last EMI marked paid or closed early | Loan closed: roll its EMI to the next loan |
| The last loan closed | Loan-free: give the freed ₹ a job |
| A goal's put in ≥ target | Goal reached: Mark it used |
| Emergency fund ≥ its target | Fund full: go for three months? |
| A month ends at or under budget | Budget held: put the rest in a goal |
| The month's last bill marked paid | All bills paid |
| A habit reaches day 66 | Habit sticks |

## Reminders (push notifications)

The prototype has none yet. This is the proposed list; Ancy confirms the wording before it ships. Every reminder can be turned off in Profile › Reminders.

| When | Says | Who |
|---|---|---|
| Day before a by-you bill or EMI | "Car insurance is due tomorrow · ₹3,600" | owner (both for shared) |
| Due day, still not ticked, 7 PM | "Did you pay the rent?" (Mark it paid / Remind me tonight) | owner |
| SIP day for a by-you saving | "₹5,000 for Goa today" (named for the goal) | owner |
| Budget hits 80% | "October is at 80%. Keep to ₹1,158 a day to last." | both |
| Budget crossed | once that day | both |
| The 1st of the month | "October's report is ready. Ten minutes, both of you." | both |
| Payday | "Payday! Give ₹1.56L a job." | both |
| Paper ends or renews (30 and 7 days before) | "Car insurance renews in 30 days" | who can see it |
| Card statement day | "HDFC Regalia's statement is in. Does it match?" | card owner |
| Routine time | the routine's name | its owner (or the person it was handed to) |
| End of day (set time, default 9:30 PM) | "How was today?" | each person |
| Habit not done, 3 hours left | "Read before bed · 3h left" | habit owner |
| Partner asks | "Ancy asked you: Movie night at home, Thu 8 PM" | the person asked |

## Privacy

- Shared by default: all money, plans, routines, habits' streak counts, to-dos.
- Private by default: mood line and journal, three good things (shared only if the person shares), papers marked "just me".
- On the partner's view, personal pages are read-only ("Not yet" when the partner hasn't checked in).
- Never store full card or account numbers: nickname + last 4.
- "Delete everything" in Your data removes the Nest's Drive folder after a typed confirm.
