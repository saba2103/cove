# 01 · Product

## What Cove is

A calm, shared home app for two people. One place for **money** (income, spends, bills, loans, savings) and **time** (plans, routines, habits, to-dos, mood). Both phones see the same home. Built in India: rupees, Indian number grouping (₹3,04,217), EMIs, UPI, SIPs.

Demo couple used everywhere: **Saba** (you, the phone's owner) and **Ancy** (partner), Bengaluru, with pets Lyla, Cabo and Luca.

## Principles the code has to respect

1. **Everything is typed in by hand.** Cove never reads bank data, SMS, email or market prices. Say so on day one.
2. **Ask the least, work out the rest.** Each add form asks only what's needed. Cove works out end dates, EMIs left, paid so far, goal dates, monthly amounts, % changes, the daily amount that keeps a budget, and so on.
3. **Every money commitment says how it goes:** **Auto** (Cove marks it paid or saved on the day, with Undo if it failed) or **By you** (Cove reminds, a person ticks it). States: Auto · By you (empty ring) · Due today (burnt ring) · Missed (dashed burnt ring) · Done (green tick). A missed one moves to the top of its page and Home as one card.
4. **Suggest, never block.** Warnings and pauses, never hard stops. Cove can't know a lender's payoff figure, so people mark loans closed themselves with what they really paid.
5. **Couple first.** Money and time are shared. Mood, the journal line and a paper marked "just me" stay private. One person's view at a time, with a photo switch to see the other's (read-only where it's personal).
6. **One hero per page, never repeat a fact.** Each page has one job. Same data cut differently = tabs, not stacked sections.
7. **Amount rule.** A page's hero number is written in full (₹5,50,000). Everything secondary and every chart label is short: K with one decimal (₹38.4K, ₹19K), L with two (₹1.46L), one decimal from ₹10L (₹23.3L). See `03-rules-and-maths.md`.
8. **One term per thing** (see Glossary). The UI never says "going out", "came in", "kept" or "fixed costs".

## Navigation

- **Tabs:** Home · Money · Time · More. The tab bar is a white pill; the current tab is an ink pill that glides between tabs (0.45s, `cubic-bezier(.22,1,.36,1)`), pages slide 40px and cross-fade. Tapping the current tab scrolls to the top.
- **The orange + (64px, beside the tab bar)** is the one add button on a screen. It opens a picker with four things you add often: **Spend · Saving · Plan · To-do**. Bills, loans, habits and routines are added from the + on their own page.
- **Profile and settings** open from your photo (top of Home, and More). Inside: your profile, The Nest (invite by link or QR), privacy, reminders, categories, month start, your data (export, delete everything).
- **Sheets:** quick sheets slide up over the page (grabber, drag down to close). Add forms are full-height sheets with the primary icon on top; closing one with something typed asks "Discard this?".

## Pages

| Page | Its one job | What's on it (top to bottom) |
|---|---|---|
| **Home** | A loving front door that says one thing that matters now | Both photos + settings · a two-line headline picked by the moment (missed payment, payday, over budget, day one, then morning / afternoon / evening / night) · widgets each person arranges (hold to move, − to remove, Add a widget) · one card on top at a time: missed EMI, missed saving, month-end report, payday "give it a job". |
| **Money** | Where the month's income goes, expenses first | Income hero (full) + Payday in · "where the income went" stepped graph (Bills, Loans, Others, Saved, Left) · Expenses hero with Bills / Loans / Other shares · 2×2 buttons: Budget left, Bills left, Loan-free in, Saved so far. Month pill opens past months. |
| **Income** | Plan the pay | This month (full) + Payday in · Where it came from · On the way (expected money, not counted yet) · Where the pay goes (Bills, Loans, Spend budget, Savings, No job yet) · Give it a job. First question when adding: **How do you get paid?** Fixed salary / It varies (freelance, business, gigs; adds One-time with an Expected date). |
| **Spends** | Live within the month (day-to-day spends only) | Spent card: the month as an arc, ₹ spent / budget, runs-out date, Left · Your pace · Keep to · Who spent (You / partner) · tabs Categories / Daily / All · Biggest spends · Bills section at the end. Search, filter, month picker. |
| Category | One category up close | Spent, its budget, over/under, vs last month, You and partner groups. |
| Spend | One spend | Amount, details, Edit, Delete (with Undo). |
| Month report | Look back once a month | Opens itself once on the 1st. Total vs budget, money in vs out, who spent, where it went, biggest three, budgets over or held, one suggestion. |
| **Bills** | Never miss a bill | ₹ a month · tabs All / Monthly bills / Subscriptions · left this month + the month as a dot calendar · "Still using…?" check on subscriptions · Due · Paid this month · Yearly bills set aside monthly. A bill's sheet: mark paid, remind me tonight, paid from, hand it over. |
| **Loans** | Get loan-free | Left to pay card (full amount, payoff line, Every month · Paid back · Loans) · share of your pay (calm under 40%) · your plan (smallest first) · roll closed EMIs into the next · pay a bit more chips · coming up. All loans (by kind, by who, ends first, biggest), a loan page, Close early, Mark as closed, Loan closed and Loan-free pages. |
| **Savings** | Save from pay, grow for goals | Saved from pay this month · Worth now card (growth line, Today, projection) · emergency fund sized to 3 months of essentials · tabs Goals / Portfolio · Coming up (Auto rows show "Auto", by-you rows a tick) · History. Goal page, a kind page (e.g. Mutual funds: worth now, SIPs, what went in). |
| **Time** | What's happening today, together | Day / Week / Month calendar on top with the person switch · "Ancy asked you" cards · today's schedule (plans, habits, routines) · free time together, with quick things to fill a gap · Routines today. |
| Routines | Set up household jobs, one owner each | All / Yours / Partner's / Together · every day / week / month · hand one over (just tonight or from now on) · time bought ("40h back every month, for ₹16,500"). |
| Habits | Small things, every day | One streak for all (a day counts when every daily habit is kept; weekly-target habits never break it) · month calendar · today by morning / evening / night · 2 rest days a month · habit page, add a habit. |
| **More** | Everything else | Statement check nudge · To-do lists · Mood · Documents · Accounts and cards (2×2 cards) · Profile and settings row. |
| To-do | Simple lists | Lists as chips (General, Groceries, Goa packing…) · one-line to-dos, type and press enter · done drops below. |
| Mood | End of day, for both | Five faces + slider · feelings chips · partner's line · today in a line · three good things · this week for both · Mood insights. Saves as you go. |
| Documents | Papers, safe and findable | Coming up (renewals) · default folders you can rename and reorder · who sees each paper · expiry dates become reminders · Add a paper (photo or file). |
| Accounts and cards | Know what goes out | Keep ₹X in this account by date · accounts with auto-debits · cards with next statement · Statement check ("It matches / Something's off"). Nickname + last 4 only. |
| **Day one** | The empty state of every page | Illustration · headline · one line · "Start here" with 2 or 3 step cards in any order (nothing locks) · one quiet note. |
| **Joining** | Two phones, one home | Welcome (Start our home / I have an invite) · Invite (QR + link, 7 days, single use) · partner's phone (Join / Not now) · "In The Nest, both of you". |
| **Celebrations** | Every goal reached gets a whole page, shown once | Loan closed · Loan-free · Goal reached · Emergency fund full · Budget held · All bills paid · Habit sticks (day 66). Illustration, when, title, one line with real numbers, one "what next" card, who else sees it. |

## Sheets (quick and full-height)

Spends: add a spend (1 How much, 2 Whose / paid with / when / note), **same spend twice**, delete, filter, day, month picker, budget, month report. Income: how do you get paid, add income (Every month / One-time), edit salary, edit a one-time income, payday "give it a job". Bills: add a bill (Monthly bill / Subscription), a bill's sheet, repeats, due day. Loans: add a loan, did you pay it, mark as closed. Savings: add a saving (SIP / One-time), new goal, bring in what you have, update values, did you put it in. Time: plan sheet, add a plan (what, when, pick a day, clash), whose calendar, routine sheet, add a routine, hand over, add a habit, habit picker, to-do list menu, add a to-do. More: add a paper, statement check. Home: add a widget, photos, the + picker.

## Home widgets

Default order: **Spent · Bills · Next plan · Habits (tall) · Photos · Big days · Goals · To-do (wide) · Loan-free · Savings**. Also available: Money left. Widgets are white on grey; Loan-free is the one orange card; Bills turns burnt when one is due. Each person has their own Home order.

## Glossary (one word, one meaning)

- **Spend** = a day-to-day purchase. **Spends** = the page and the total of them.
- **Bill** = something that repeats: monthly bills (rent, cook, house help, utilities, Wi-Fi, insurance…) and **subscriptions** (Netflix, Spotify, iCloud, gym). Bills live under Spends but stay out of the spend budget.
- **Loan** = anything paid back in EMIs. Types: **Bank loan** · **Card EMI** · **Merchant EMI**. Never "EMIs 19"; it's "Loans 19".
- **EMI** = one monthly instalment of a loan. Only used that way (Next EMI, EMIs left).
- **Expenses** = spends + bills + loan EMIs. **Income** = what came in this month. **Saved** = SIPs this month. **Money left** = income − expenses − saved.
- **SIP** = a monthly saving. **One-time** = a single saving. **Put in** = what went in. **Worth now** = its value today (typed in, monthly).
- **Plan** = something at a set time. **Routine** = a household job with an owner. **Habit** = a personal goal you repeat. **Big day** = birthday, anniversary, festival, trip.
- **The Nest** = the couple's shared home in Cove.
