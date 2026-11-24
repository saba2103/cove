# Cove v2 · What changed, and why

**Two lives. One calm home.**

Cove v2 isn't a reskin. It rethinks how a couple sees their money and their time together. This page explains the ideas behind it and every change it brings, so anyone building it (a person or Claude) knows what to protect.

---

## Part 1 · The ideas

### 1. Calm over clutter

Most money apps shout: red numbers, dashboards, ten charts on one screen. Cove does the opposite.

- **Swiss and quiet:** a grey ground, white only for things that float (cards, sheets, the tab bar), and **one orange** reserved for now, next, today and the main button.
- **One hero per page:** one big number, one comparison, one insight. Nothing else competes.
- **Say it once:** if a fact is already on the page, it never appears again in a line, a label or a chart.
- **Hierarchy comes from size and weight, never colour.**

### 2. Couple first

Cove is for two people who share a home, not one person who tracks money.

- **Both phones see the same numbers.** Edits show on both phones.
- **No scorekeeping.** "Who pays" tiles were removed on purpose. Research on newlywed couples shows pooled money keeps relationships stronger, and money fights are the biggest predictor of divorce. Over budget is about the month, never about a person.
- **Some things stay yours:** your mood line, your journal and the papers you mark "just me".
- **One owner per household job**, from noticing to done, so the invisible work is shared fairly.

### 3. Manual on purpose

Cove never reads bank data, SMS or email. People type everything in. It's private, it works with every bank, and typing a spend makes you notice it. UPI and cards take the pain out of paying, so Cove puts a small, kind pause back in.

### 4. Ask the least, work out the rest

Every form asks only what's needed. Cove works out the dates, totals, percentages, the daily amount that keeps a budget, when you'll be loan-free and when a goal is reached.

### 5. Show progress, don't describe it

"Everything is digital, so you need something to see how much your wealth is growing, how much your loan has reduced, how much you've spent." Every question gets one labelled picture: the month as an arc, loans going down to loan-free, worth growing over what you put in, bills as dots on the month. Hairlines, never heavy bars. Every picture is labelled; no decoration.

### 6. Suggest, never block

Cove warns, pauses and suggests. It never stops you. "That's 4 days of budget. Worth it? Then go ahead."

### 7. Good news looks good; bad news is short and kind

People look away from bad news, so bad-news screens stay short and kind or people stop opening the app. Every goal reached gets a whole page to celebrate.

### 8. Built on research, made for India

Each feature comes from money and relationship research (full notes in `01-spec/reference/money-research.md`):

- give every rupee a job;
- pay yourself first;
- small wins in paying off loans;
- reminders that name the goal;
- fresh starts on the 1st;
- a monthly money date;
- the 40% loan limit Indian lenders use;
- an emergency fund sized to real essentials;
- 66 days for a habit to stick;
- time bought by paying for help.

Rupees, Indian grouping (₹3,04,217), EMIs, UPI and SIPs everywhere.

---

## Part 2 · What changed

### Structure

| Earlier Cove drafts | In v2 | Why |
|---|---|---|
| Money, list and calendar menus with dropdowns | **Four tabs: Home · Money · Time · More**, no dropdowns | Four simple doors, each with one job |
| Many add buttons | **One orange +** with the four everyday adds: Spend, Saving, Plan, To-do. Bills, loans and habits are added on their own pages. | One place to add, nothing to hunt for |
| Separate Subs / Loans page; "Bills and subs" | **One word per thing:** Loan (paid back in EMIs), EMI (one instalment), Bill (monthly bills + subscriptions) | "How is a car loan a sub?" One term, one meaning |
| Money left as the headline | **Expenses first**; Money left moved off Home | Most money is already committed. Showing what's "left" read like money to spend |
| Period tracker, Who pays tiles | **Removed** | Out of scope; scorekeeping hurts couples |

### Home

- **Widgets each person arranges.** Defaults: Spent, Bills, Next plan, Habits, Photos, Big days, Goals, To-do, Loan-free, Savings. Hold to move, − to remove, add more.
- **One headline picked by the moment:** a missed payment, payday, over budget or day one. Otherwise by the clock, for example "Free at 7:30. / Movie night?"
- One card on top at a time: missed payment → month report → "give it a job" on payday.
- Both photos at the top; settings from there.

### Money

- **Income is the first hero.** Below it is where the income went: Bills, Loans, Others, Saved, Left in one stepped graph. Then Expenses and their shares, then four buttons: Budget left · Bills left · Loan-free in · Saved so far.
- **One amount rule:** hero numbers in full (₹5,50,000), everything else short (₹38.4K, ₹1.46L).

### Income (new page)

- **Comes first on day one.** It unlocks a budget that fits your pay.
- **"How do you get paid?"**
  - Fixed salary: added once, repeats every month.
  - It varies (freelance, business, gigs): money you expect sits in **On the way** and isn't counted until it lands.
- **Give it a job on payday:** savings first, then the rest. When pay goes up, Cove suggests saving half the raise.

### Spends

- **Day-to-day spends only.** Bills and EMIs are shown on their own pages.
- **The month as an arc:**
  - what you've spent of the budget;
  - the day it runs out at this pace;
  - Left · Your pace · Keep to.
- **Tabs:**
  - Categories: each with its budget.
  - Daily: a month calendar, green under the day's amount, red over.
  - All.
- **Warnings while you add:** crossing the budget, crossing a category budget, and a **big-spend pause** ("That's 4 days of budget").
- **The same spend twice:** same name and amount, a day apart, by either of you. Cove asks "Added already?" before adding it again.
- **The month report** opens once on the 1st:
  - what moved;
  - who spent;
  - where it went;
  - the biggest three with "Worth it?";
  - one suggestion.
- **Budget held** gets a celebration.

### Bills

- **Monthly bills and subscriptions in one place**, under Spends, but kept out of the spend budget.
- **The month as dots:** paid green, next due orange.
- **Still using it?** every three months for subscriptions; a flag when a price goes up.
- **Yearly bills set aside monthly**, so they're ready ("Ready by Mar").
- **Paid from, and either of you can take it over.**
- Paying the last bill of the month opens **All bills paid**.

### Loans

- **The page is about getting loan-free:** "Loan-free in Aug 2029".
- **Left to pay card:**
  - the full amount;
  - a line going down to the loan-free date;
  - Every month · Paid back · Loans.
- **Share of your pay:** calm under 40%. It shows again before you add a new loan.
- **Your plan:**
  - smallest first, for quick wins;
  - roll a closed loan's EMI onto the next one;
  - pay a bit more, to see how much sooner you're loan-free.
- **Close early:** pick loans, see what frees up, mark them closed with what you really paid.
- **Loan closed** and **Loan-free** are whole pages.

### Savings

- **Saved from pay** leads: "4% of pay. 10% would be ₹51K."
- **Worth now card:**
  - worth growing over what you put in;
  - where it's heading at this pace.
- **Emergency fund sized for you:** 3 months of your real essentials.
- **Goals with photos**, and reminders that name the goal.
- **Auto saves show "Auto";** only the savings you put in yourself need a tick.
- **Kinds stay simple:** worth now, what's coming, what went in.

### Time

- **Calendar first** (Day · Week · Month), switchable between you two.
- **"Ancy asked you"** cards for plans you decide together.
- **Free time together** tonight, with quick things to fill a gap.
- **Clashes** shown on the day and while adding a plan.

### Routines (new)

- Household jobs with **one owner each**.
- **Hand one over** for tonight, or for good.
- **Time bought:** "40h back every month, for ₹16,500" from the cook and house help.

### Habits

- **One streak for all your daily habits.** Weekly ones never break it.
- **2 rest days a month:** one miss is fine.
- **66 days to stick**, then a celebration.

### More

- **To-do:** simple one-line lists.
- **Mood (moved here):** end of day for both of you, with insights.
- **Documents (new):** folders, who sees each paper, expiry reminders.
- **Accounts and cards (new, small):** keep ₹X in this account, statement check.
- **Profile and settings:** The Nest, privacy, reminders, your data.

### Day one, joining, celebrations

- **Every page has a day one:**
  - an illustration;
  - a headline;
  - two or three steps, in any order;
  - nothing locks.
- **Joining:** start your home, invite your partner by link or QR, "In The Nest, both of you".
- **Celebration pages:**
  - Loan closed;
  - Loan-free;
  - Goal reached;
  - Emergency fund full;
  - Budget held;
  - All bills paid;
  - Habit sticks.

### The design system

- **Tokens:**
  - grey #E8E8E8, paper, mist, line, ghost, mid, graphite, ink;
  - burnt #B3430F as the one orange;
  - green #56933A for done;
  - fixed category colours;
  - mood colours for mood only.
- **Type:** Urbanist for words. Space Mono Cove for every number and every ₹.
- **One chip** (36 tall, round), **one card** (14 corners), **one sheet** (24 corners).
- **A gliding tab bar.**
- **Primary icons:** Ancy's isometric set of 16. They also stand in as illustrations until her artwork is ready.

---

## Part 3 · Carry over from v1 (fill in)

v1 is already in use, so v2 must not take anything away. List what v1 does today and where it lives in v2.

| v1 feature | Where it is in v2 | Done |
|---|---|---|
|  |  |  |
|  |  |  |
