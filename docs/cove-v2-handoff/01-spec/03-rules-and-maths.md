# 03 · Rules and maths

Everything here is worked out on the phone from what people typed. The prototype source shows each one running (`03-prototype/src/`, file names in brackets).

## Numbers on screen (core.js, charts.js)

- **Indian grouping:** 1,234 · 12,345 · 1,23,456 · 12,34,567. Hero numbers are always full.
- **Short form** for everything secondary and every chart label:
  - under ₹1,000: as is (₹842)
  - ₹1,000 to ₹99,999: K with one decimal, `.0` dropped (₹38.4K, ₹19K, ₹1.6K)
  - ₹1,00,000 to ₹9,99,999: L with two decimals, trailing zeros dropped (₹1.46L, ₹5.1L)
  - ₹10,00,000 and up: L with one decimal (₹23.3L)
  - Never mix full and short inside one block.
- **Negative amounts** use a true minus `−` (U+2212), in burnt: "Left −₹2.3K". Phrases that already say it ("₹2,340 over budget") keep the plain number.
- **Fonts:** words in Urbanist, digits and ₹ in Space Mono Cove (`02-design/fonts/`). Inside a sentence only the number is mono; a full stop or comma after it stays Urbanist. Urbanist has no ₹ glyph, so ₹ must always be in the mono font.
- **Percent shares** that sit side by side use largest-remainder rounding so they add to 100.

## Spends (spends.js, wave1.js)

| Value | How |
|---|---|
| Spent | sum of the month's spends |
| Daily amount | `round(budget / days in month)` (₹50,000 / 31 = ₹1,613) |
| Your pace | `round(spent / today's day number)` |
| Left | `budget − spent` |
| Runs out on | if `pace × days in month > budget`: day `floor(budget / pace)` (27 Oct) |
| Ran out on | first day the running total reached the budget |
| Keep to | `floor(left / days still to go)` a day |
| Over by | `spent − budget` |
| Warn at | at 80% spent the runs-out line shows (setting, default 0.8) |
| Category left / over | per category budget, optional |
| Who spent | split by who paid; "for both" spends are shown under who paid |

**While adding a spend** (the line under the amount, first match wins):

1. Crosses the month budget: "This takes October ₹840 over budget." (burnt)
2. Crosses its category budget: "This takes Eating out ₹350 over its ₹4,000 budget." (burnt)
3. Month already over: "October is ₹X over budget after this."
4. **Big spend:** amount ≥ 3 × daily amount: "That’s 4 days of budget. Worth it? Then go ahead."
5. Over today's daily amount: "Over today’s ₹1,613." (grey)

**The same spend twice** (wave4.js): on Save, if a spend with the **same name** (ignore case, extra spaces and the kind of apostrophe) and the **same amount** exists **a day apart or less** (either person), open the "Added already?" sheet: who added it and when, the spend, **Add it again** / **Don't add**. Edits never ask. The window is still Ancy's call.

## Money and income (money.js, wave1.js, spends.js)

| Value | How |
|---|---|
| Income this month | income that has landed (expected money doesn't count until it lands) |
| Regular pay | sum of monthly salaries |
| Payday in | days to the next salary day. Both on the same day: "Payday in". Otherwise "Your pay in" / "Ancy’s pay in". No salary: days to the next expected money ("Expected in"), or "Next money · Add a date". |
| Bills a month | monthly bills + subscriptions (yearly ones as amount / 12) |
| Loans a month | sum of active EMIs |
| Saved | SIPs this month |
| Expenses | spends + bills + loan EMIs |
| Money left | income − bills − EMIs − SIPs − spends |
| Where the pay goes | Bills · Loans · Spend budget · Savings · **No job yet** = regular pay − all four |

## Bills (money.js, wave1.js)

- **Left this month:** unpaid bills due this month; **next bill:** the soonest unpaid one ("Car insurance, tomorrow").
- **Yearly bills set aside:** amount / 12 a month, "Ready by <month>".
- **Still using?** each subscription asks every three months (Keep it / Cancel it).
- **Price went up:** flag when a subscription's amount changes.
- Paid by Auto bills: marked paid on the due day, with Undo.

## Loans (money.js, wave1.js, charts.js)

| Value | How |
|---|---|
| EMIs paid | months from `firstEmiMonth` to now that have passed their due day (plus any marked paid early) |
| EMIs left | `totalEmis − paid` |
| Ends | `firstEmiMonth + totalEmis − 1` |
| Left to pay | `Σ emi × EMIs left` (no interest; Cove can't know the lender's payoff figure) |
| Paid back | `1 − left to pay / Σ emi × totalEmis` |
| Loan-free in | the month after the latest end |
| Share of your pay | `Σ active EMIs / regular pay`. Under 40% "calm", close to it, past it. |
| Your plan | smallest balance first (no rates needed); costliest first needs interest rates |
| Roll closed EMIs | simulate month by month: each loan pays its EMI; any extra (chips: +₹2K, +₹5K, +₹10K) and, when rolling, every closed loan's EMI goes to the smallest balance left. Loan-free month = when all balances hit 0. (`loanPlan()` in wave1.js) |
| Close early | pick loans: "₹12,000 more in hand every month", "₹2,08,000 to close them now"; Mark as closed asks what you really paid |

## Savings and goals (wave1.js, charts.js)

| Value | How |
|---|---|
| Saved from pay | SIPs this month / regular pay ("Saved 4% of pay. 10% would be ₹51K a month.") |
| Worth now | sum of holdings' worth (typed, monthly, "Values from 1 Oct") |
| Grown | worth now − put in, and as % of put in |
| Projection | monthly compounding at 8% a year: `w0·(1+r)^m + sip·((1+r)^m − 1)/r`, `r = 0.08/12` (`projection()` in charts.js) |
| Essentials | bills + EMIs + groceries (prototype uses ₹12,000; use the Groceries budget or the 3-month average) |
| Emergency fund target | 3 × essentials a month |
| Goal progress | put in so far / target; "₹X a month to reach it by <month>" = left / months to go |
| Coming up | SIPs due this month; Auto ones show "Auto", by-you ones a tick |

## Habits (time.js, charts.js)

- **One streak for all:** a day counts when **every daily habit** is kept.
- **Weekly-target habits** (Gym 3 a week) count in weeks and only on days they're done; their rest days are never misses and never break the daily streak.
- **Rest days:** 2 a month. A missed day uses one and the streak holds; with none left, the streak starts again.
- **Left today** counts daily habits only.
- **Till it sticks:** 66 days, then the "Habit sticks" celebration.
- The prototype shows 17 days as a fixed number. Work it out from `HabitCheck`.

## Time (time.js, wave2.js)

- **Free together:** gaps where neither person has a plan or routine, from now to 11 PM; "1h free together, in 3 short gaps". The prototype's free-time numbers are fixed demo values; pick a minimum gap with Ancy (30 minutes is a sensible start). "Fill the gaps" suggests short to-dos that fit.
- **Clash:** two plans for both of you overlapping in time. Shown on the day and while adding a plan ("You're both busy then", with free slots).
- **Time bought:** minutes it would take you × visits a month ÷ 60, asked once per service bill ("About how long would this take you?"). Shown as "40h back every month, for ₹16,500".

## Home headline (home.js)

Pick one, in this order: missed payment · the 1st of the month (payday) · over budget · day one. Then by the clock: morning 5 AM to noon, afternoon noon to 5 PM, evening 5 to 10 PM, night. Two lines, first ink, second graphite, a little playful ("Free at 7:30. / Movie night?").
