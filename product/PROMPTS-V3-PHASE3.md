# Cove v3 — Phase 3 (Income, Money overview, reports): prompts for Antigravity

*27 Nov 2026.* Design source: Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove" (`437:33077`), final. Plan: `claude/cove-v3-poa.md` (in the Cove project). Phases 0 to 2 are done; Phase 2 is `3.0.0-alpha.2+4`.

**Read first, every prompt.** Rules 1 to 11, "Reference values read from Figma", the decisions list and the "Version" section at the top of `product/PROMPTS-V3-PHASE0-1.md` apply to every prompt here, unchanged. That includes LOOK FIRST (rule 9), COMPARE AFTER (rule 10) and the report file with its four header lines (rule 11). The Phase 2 decisions in `product/PROMPTS-V3-PHASE2.md` (categories, budget history, no illustration artwork, never apply anything to live Supabase) still hold. The Phase 3 frame list is at the bottom of this file. The queue runner sends you one prompt at a time.

## What Phase 3 builds
Income (monthly pay per person and one-time money), the Money overview page, the monthly report that opens on the 1st, and the "Give it a job" payday sheet. It also switches on what Phase 2 hid ("Money left" on the Add keypad, "From your pay") and finishes Home's day-one and month-end states.

## What exists today (read before you plan)
Cove has no income data at all. Bills and EMIs live in v2 as `LocalSubscriptions` (`financedThrough`, `totalInstallments`, `paidInstallments`); Home's Bills and Loan-free widgets already read them in `lib/v3/home/v3_home_data.dart`. Savings, SIPs and goals do not exist until Phase 6. Accounts and cards do not exist until Phase 5. Phase 4 will replace the Bills and Loans data later. So Phase 3 reads bills and EMIs from `LocalSubscriptions` through one small interface, and treats savings as zero until Phase 6.

## Decisions for this phase (proposed by Claude, 27 Nov 2026; Saba confirms or changes any of them)
- **Frame data is placeholder.** Amounts, names ("Studio Nine", "Ria's café"), dates and accounts ("Bank ··7781") are examples. Build the kind of data and show the real value.
- **Hidden until the phase that owns it exists** (same approach as Phase 2; test that each is absent, never fake it):
  - "Goes into" account chips and "+ Add account" on the income sheets: Phase 5 (Accounts and cards).
  - "Put some aside? Optional" goal chips on one-time income, the "Give some of it to" goal chips and the "Give ₹X a job" action, the "Put it in" card on a past report, and the raise card "Put half into a SIP": Phase 6 (Savings goals and SIPs).
  - The "Saved" figures: show ₹0 and leave out the "Saved so far" card and the Savings row until Phase 6 gives them data.
  - The Home payday card "Give it a job" and the payday notification appear only when at least one goal exists. Until then the Income page shows "Change budget" only.
- **"Ancy sees: The amount / Only the total"** is a display setting. The income record still syncs to the other phone, because the Money total needs it. It is not a security boundary. V3.3a says this in its report, so Saba can decide whether it needs a stronger design.
- **Months stay calendar months** (1st to last day). A salary day does not move the month. Payday only drives "Payday in" and the nudges.
- **Raises are dated.** A new monthly amount applies from a date; earlier months keep the old amount. The sheet says so ("October stays ₹3.2L. Past months keep their income.").
- **Reports drop "Worth it? Not really"** (poa decision 9), and with it the line "Next month's budget idea uses your answers." The who-spent split stays.
- **The month-end budget suggestion** ("Eating out was nearly twice its budget. Cove suggests ₹6,000") has no rule in the frame. V3.3f looks for one in the handoff. If there is none, use: pick the category with the highest spend-to-budget ratio over 1.25, suggest the average of its budget and its spend rounded to the nearest ₹500 (7,850 and 4,000 give 5,925, which rounds to ₹6,000, matching the frame). Mark this rule as inferred in the report.
- **Illustrations stay out** (Phase 2 rule). The frames show coin, pie and target art on the Income, Money and Home day-one pages and isometric row icons. Leave each slot out, use the v3 line icons in `assets/v3/icons/` for the START HERE rows, and list every place where art would go. Real artwork is Phase 9.
- **Never apply anything to the live Supabase project.** Migration files go in `supabase/migrations/`, applied by Saba.
- **Version:** Phase 3 ends as `3.0.0-alpha.3+5` (display `v3-alpha.3`), schema v16.
- The v3 shell flag still gates everything. With it off, v2 is untouched and its tests and goldens stay green.

---

## V3.3a — Income data: schema v15

````
Do prompt V3.3a from product/PROMPTS-V3-PHASE3.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

No Figma frame (data only). Read first: how LocalBudgetMonths was added in V3.2a (table, DAO, outbox event, applied-events, tombstones, backup, migration test), and the privacy rule 7. Say in 5 to 10 lines what you will copy. Open the add-income frames only to read the fields (rule 9):
  - Add income, every month: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-12310  (PNG docs/figma-v3/486-12310-income-add-every-month.png)
  - Add income, one-time: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-12412  (PNG docs/figma-v3/486-12412-income-add-one-time.png)
  - Edit salary: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-12515  (PNG docs/figma-v3/486-12515-income-edit-salary.png)
  - Edit salary, a raise: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-13026  (PNG docs/figma-v3/486-13026-income-edit-salary-raise.png)
  - Edit a one-time income: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-13195  (PNG docs/figma-v3/486-13195-income-edit-one-time.png)
Also read the Income rows in docs/cove-v2-handoff/01-spec/02-data-model.md and 03-rules-and-maths.md.

1. Drift schema v15 (additive, snapshot in drift_schemas/, migration tests from v14 and v13). Three tables:
   - LocalIncomes: id, homeId, name, kind ('monthly' | 'one_time'), category (text; the six in the frame plus custom ones, one list from one source), source (the "From" text), whoUserId, dayOfMonth (monthly, 1 to 31, "last day" allowed for 29 to 31), markedHow ('auto' | 'manual'), startsOn (date), stoppedOn (nullable), receivedOn (one_time only), visibility ('amount' | 'total'), note (nullable), createdAt, createdBy, updatedAt, updatedBy. Leave two nullable columns for later phases and do not use them yet: accountRef, goalRef.
   - LocalIncomeAmounts: incomeId, effectiveFrom (date), amount (real). A monthly income's amount for a month is the row with the latest effectiveFrom on or before that month's payday; a one-time income has one row. Primary key incomeId+effectiveFrom.
   - LocalIncomeReceipts: incomeId, month ('YYYY-MM'), state ('expected' | 'landed' | 'skipped'), landedOn, amount (what actually landed, may differ), markedBy. Primary key incomeId+month.
2. Reading rules as pure functions with tests: amount of an income for a month; whether a monthly income is active in a month (startsOn, stoppedOn); landed vs expected for a month (auto: lands on its day, so it is landed from that day on; manual: only when ticked; a one-time income with receivedOn in the future is expected).
3. Writing: add, edit (a changed monthly amount writes a new LocalIncomeAmounts row dated from the chosen "New amount from" date and never edits an older row), stop (sets stoppedOn, history stays), delete a one-time income (tombstone), mark landed, undo.
4. Sync like every other record: outbox events, applied-events, tombstones. Add the event types and a migration file under supabase/migrations/ if the relay needs it; do not apply it. An unknown event type on an older build is ignored, as today.
5. Backup and restore include the three tables. Say what a v15 backup does on a v14 build.
6. Privacy: the record syncs in full. "Ancy sees: Only the total" is a display flag read by the UI (V3.3c, V3.3d). Say plainly in the report that it is not a security boundary, and list what a stronger design would cost, so Saba can decide. Do not build the stronger design.
7. Tests: migrations; each reading rule (raise from a date, past month untouched, stopped salary, a salary starting mid-month, day 31 in February, manual vs auto, one-time in future); outbox round trip; backup round trip; two-device merge (last write wins).
tool/check.sh exit 0. Commit: feat(v3): income data (schema v15).
````

## V3.3b — Income and pay-plan maths

````
Do prompt V3.3b from product/PROMPTS-V3-PHASE3.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Pure logic and Riverpod providers in lib/v3/money/, no screens. Read 01-spec/03-rules-and-maths.md ("Money and income" table) and 04-states-and-reminders.md first, and v3_home_data.dart (how Home reads bills and EMIs from LocalSubscriptions). Then open these frames only to read the numbers and say what each is computed from (rule 9):
  - Money overview: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-12083  (PNG docs/figma-v3/486-12083-money.png)
  - Income page: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-12890  (PNG docs/figma-v3/486-12890-income.png)
  - Give it a job: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-12632  (PNG docs/figma-v3/486-12632-income-payday-give-it-a-job.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html, the Money and Income pages.

1. Source interfaces, so Phases 4 to 6 can swap data without touching the maths: MoneyBillsSource (a month's bills total, left, next bill), MoneyLoansSource (EMIs a month, EMIs left, loan-free date), MoneySavingsSource (saved this month, saved so far). Implement the first two from LocalSubscriptions exactly as Home does today (reuse, do not duplicate). Implement the third as a source that returns zero and "no data", with a test that proves Phase 6 can replace it.
2. Income figures for a month: income this month (landed only), regular pay (sum of monthly salaries), the count line ("2 salaries · 1 freelance job"), who earns what (respecting the visibility flag from V3.3a: with 'total' the other person's amount is withheld in the view model, only their share of the total is hidden, never the total).
3. Payday: "Payday in N days" with the handoff's wording rules: both on the same day "Payday in", otherwise "Your pay in" and "<Name>'s pay in"; no salary: "Expected in" the next expected money, else "Next money · Add a date". Handle month ends (a payday on the 31st).
4. Money overview split (actuals, left to right in the frame): Left, Saved, Others (spends so far), Loans, Bills. Left is income landed minus the other four. Expenses = spends + loans + bills (savings are not expenses). Bills, Loans and Other shares of Expenses with largest-remainder rounding to 100. Negative left is allowed and shown as such.
5. Pay plan (the Income page and Give it a job): where the regular pay goes: Bills, Loans, Spend budget (from V3.2a, the current month), Savings, and No job yet = regular pay minus those four (never below zero; if the plan is over the pay, expose the overshoot as its own value). Also "No job yet" as a share of pay ("30% of pay").
6. Money left for the Add keypad: income landed minus bills minus EMIs minus savings minus spends so far, plus a function that returns the "before to after" pair for a pending amount. Remains unused until V3.3h switches it on.
7. Fixtures for the five states (Today, Day one, Missed a payment, Over budget, Month end) as rule 5 asks, and for: no income at all, one salary only, a raise from a date, a one-time income only, income below bills.
8. Tests for every function, including paise, a salary that starts mid-month, a month with no landed income, February, a stopped salary, and the largest-remainder sum.
Do not build amount formatting again: call CoveAmount from V3.0b.
tool/check.sh exit 0. Commit: feat(v3): income and pay-plan maths.
````

## V3.3c — Add and edit income sheets

````
Do prompt V3.3c from product/PROMPTS-V3-PHASE3.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Add income, every month: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-12310  (PNG docs/figma-v3/486-12310-income-add-every-month.png)
  - Add income, one-time: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-12412  (PNG docs/figma-v3/486-12412-income-add-one-time.png)
  - Edit salary: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-12515  (PNG docs/figma-v3/486-12515-income-edit-salary.png)
  - Edit salary, a raise: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-13026  (PNG docs/figma-v3/486-13026-income-edit-salary-raise.png)
  - Edit a one-time income: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-13195  (PNG docs/figma-v3/486-13195-income-edit-one-time.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html, Try the Income add and edit flows.

Build in lib/v3/income/ the sheets (use the V3.2c sheet frame, radius 24 on top, drag handle):
1. New income, with the segmented control "Every month / One-time" at the top right. Title "New income", subtitle "Add it once. Cove does the rest." (one-time: "One-time income", "Freelance, a bonus, rent: add it any day."). Fields as the frame: Name (with pencil), Category chips (Salary, Freelance, Rent received, Bonus, Interest, Gift, "+ New" which adds a custom category in place), From, the amount (every month: "EVERY MONTH"; one-time: "AMOUNT"), "Comes in on" (every month: a day-of-month picker with "1st of every month" wording; one-time: a date picker, "Today, 21 Oct"), "How it's marked" (Auto, on the day / I'll tick it; every month only), "Whose" (You / Ancy, default You), "Starts" (every month only), "Ancy sees" (The amount / Only the total; label uses the other person's name), the helper line under it, and "Note: Add". The primary button "Save income".
2. Leave out, and test that they are absent: "Goes into" and "+ Add account" (Phase 5), "Put some aside? Optional" and its goal chips (Phase 6). Say so in the report.
3. Edit salary: same fields plus "New amount from" (default the next payday, shown as "Sun 1 Nov · next payday") and the line "October stays ₹3.2L. Past months keep their income." built from the real previous amount and month. Buttons "Save changes" and the text button "Stop this salary" (asks "Discard this?"-style confirmation as rule 6 requires, with Undo toast). The raise card ("Your pay goes up ₹20K ... Put half, ₹10K, into a SIP from 1 Nov") is Phase 6: leave it out. The raise itself works (a new LocalIncomeAmounts row).
4. Edit a one-time income: title is its name, subtitle "Freelance from Ria's café. Change it, or delete it if it didn't come in." from real data, fields Amount, "Came in on", buttons "Save changes" and "Delete this income" (Undo toast, tombstone).
5. Validation: amount above zero; name optional (default to the category, e.g. "Salary"); a monthly salary cannot be saved with a day outside 1 to 31. Closing with something typed asks "Discard this?" (rule 6). Toast after save, 3.2 s, Undo.
6. Entry points: a function openAddIncome({kind}) and openEditIncome(id) that V3.3d and V3.3e call. Do not add a new item to the + picker (the poa fixes it at Spend / Saving / Plan / To-do).
7. Tests: save writes the right LocalIncomes and LocalIncomeAmounts rows and one outbox event each; a raise keeps the old amount for old months; stop salary; delete and undo; the hidden sections are absent; closing with text asks to discard. Goldens for both add sheets, the edit salary sheet and the edit one-time sheet at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): add and edit income.
````

## V3.3d — Income page and day one

````
Do prompt V3.3d from product/PROMPTS-V3-PHASE3.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Income: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-12890  (PNG docs/figma-v3/486-12890-income.png)
  - Income, day one: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-35726  (PNG docs/figma-v3/486-35726-income-day-one.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html, Money then Income, and the Day one scenario.

Build lib/v3/income/v3_income_page.dart, reached from the Money overview's Income header (V3.3e) and from the day-one cards. Until V3.3e exists, reach it from a debug-only entry and from the Money tab only when V3.3e is not built yet (do not change what the Money tab opens in this prompt).
1. Header "Income" with the round + button on the right (opens New income from V3.3c). The nav and the orange + button stay as in the shell.
2. "THIS MONTH" block: the hero amount in full (Indian grouping), the count line, and "PAYDAY IN 11 days" on the right, all from V3.3b.
3. "WHERE IT CAME FROM": one row per income this month: title "Salary · You", the second line "1 Oct · Studio Nine · Every month" (date, source, kind) and the amount in mono on the right. Tap opens the edit sheet. A one-time income shows its date and "Freelance · One-time". With the other person's visibility set to 'total' their amount reads as the share-only form V3.3b gives; say how it looks in the report.
4. "WHERE THE PAY GOES" with "₹5.1L salaries a month" and the V3SplitBars from V3.0d: No job yet, Savings, Spend budget, Loans, Bills (pay plan from V3.3b). The line "Give it a job before it blends into the month. Savings first." and two buttons: "Give it a job" (burnt) and "Change budget" (white, opens the budget setup sheet from V3.2k). "Give it a job" appears only when at least one goal exists (Phase 6; decision at the top of this doc); until then "Change budget" is the only button and is the burnt one. Test both.
5. Savings row: leave out until Phase 6 gives it data (the bar row is absent, the staircase closes up). Say so.
6. Day one (no income yet): "Your pay plans the month", "A fixed salary or money that varies. Cove plans around both.", "START HERE" and the three cards: "Add your income" (opens New income, every month), "Ancy adds hers" ("From her phone, once she joins.", not tappable), "Add one-time money" (opens New income, one-time). No illustration artwork: leave the slot out and list it. Use the v3 line icons.
7. The five states (rule 5) as fixtures with tests: Today (two salaries and one freelance), Day one, Missed a payment (no effect here, shows Today), Over budget (the pay plan overshoots the pay: "No job yet" shows the overshoot in burnt, wording from the handoff, stop and list if there is none), Month end (shows the month that just ended, with next payday).
8. Tests: rows from fixtures, tap targets, the gated button both ways, state wording, text at 200%. Goldens for Today and Day one at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): income page.
````

## V3.3e — Money overview

````
Do prompt V3.3e from product/PROMPTS-V3-PHASE3.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Money: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-12083  (PNG docs/figma-v3/486-12083-money.png)
  - Money, day one: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-35677  (PNG docs/figma-v3/486-35677-money-day-one.png)
  - Spends (what the Money tab opens today, for the hand-off between them): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-13469  (PNG docs/figma-v3/486-13469-spends-v2-heading-over.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html, the Money page.

The Money tab opens Spends today (V3.1a, V3.2f). Build the Money overview in lib/v3/money/ and make it the Money destination when the flag is on. Spends stays a page inside Money.
1. Header "Money" with the month pill (reuse the V3.2j month picker; it drives every number here).
2. Income block: "INCOME >" caps label (tap opens the Income page from V3.3d), "PAYDAY IN 11 days" on the right, the hero amount in full, the count line, then the staircase of tick bars (V3SplitBars from V3.0d) with LEFT, SAVED, OTHERS, LOANS, BILLS (actuals from V3.3b). Saved: leave the row out until Phase 6 (the Savings source returns "no data"); the staircase closes up. Say so.
3. Expenses block: "EXPENSES" caps label, the hero amount in full, and the three share rows on the right (BILLS, LOANS, OTHER) with the small bars and percents (largest remainder).
4. Four cards, two by two, white, radius 14: "LEFT TO SPEND" (spend budget left of the budget, "runs out 27 Oct" in burnt when it will, tap opens Spends), "BILLS LEFT" (amount left and the next bill with its day, tap opens the v2 Bills screen until Phase 4), "LOAN-FREE IN" (month and year, "34 EMIs to go", tap opens the v2 EMI tracker until Phase 4), "SAVED SO FAR" with the green up arrow and "+₹19K this month" (Phase 6: leave the card out and let the grid reflow; test the three-card layout). Use the Home widgets' data providers so a number here always equals the same number on Home.
5. Expenses tap also opens Spends. Nothing on this page may use illustration artwork; the day-one slot is left out.
6. Day one (no data): "One look at your month", "Add your pay and what goes out. Cove shows where it all goes.", "START HERE" with "Add your income" (opens New income), "Add your bills" ("Rent, the cook, Wi-Fi, Netflix.", opens the v2 add bill flow until Phase 4) and "Add your loans" ("The EMI and how many are left.", opens the v2 add EMI flow until Phase 4), and the foot line "Skip any step. Nothing locks." Rows hide as their data appears; when all three have data the page shows the normal overview. Careful: "Add your bills" and "Add your loans" must work today against v2 data. If a v2 flow cannot be opened from here, stop and list it.
7. A "Home and Money agree" test like V3.2f's: feed one fixture to the Home widgets and to this page and compare the visible numbers.
8. The five states (rule 5) as fixtures with tests. Goldens for Today, Day one, Over budget and Month end at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): money overview.
````

## V3.3f — Reports data: report maths, Money date, allocations (schema v16)

````
Do prompt V3.3f from product/PROMPTS-V3-PHASE3.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Pure logic, data and providers, no screens. Read first: V3.2b's spend maths, V3.3b's pay-plan maths, 04-states-and-reminders.md ("Month end"), and 01-spec/03-rules-and-maths.md. Open these frames only to read the figures and words and say what each is computed from (rule 9):
  - October report (month went over): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-14738  (PNG docs/figma-v3/486-14738-spends-october-report.png)
  - September report (month held): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-15058  (PNG docs/figma-v3/486-15058-spends-september-report.png)
  - Give it a job: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-12632  (PNG docs/figma-v3/486-12632-income-payday-give-it-a-job.png)

1. Drift schema v16 (additive, snapshot, migration test from v15 and v14). Two tables:
   - LocalMoneyDateMarks: homeId, month ('YYYY-MM'), userId, seenAt. Primary key homeId+month+userId. ("Money date": each person marks the month's report seen.)
   - LocalPayAllocations: id, homeId, month, goalRef (text, nullable until Phase 6 gives goals ids), label, amountPerMonth, status ('active' | 'ended'), createdAt, createdBy. ("Give it a job": a monthly amount set aside from the money that had no job.) Built now, written by V3.3h, read by the pay plan.
   Sync both like every other record (outbox, applied-events, tombstones, migration file not applied), include them in backup and restore. Tests: migrations, round trips, a two-device merge.
2. Report model as one pure function reportFor(month) returning everything the report page shows, computed from V3.2b, V3.3b and the budget months (never stored):
   - Header: month, spent, budget, over or under budget by, difference against the previous month ("₹6,160 more than September"), and the budget-bar split.
   - "What moved": loans left, saved, spent, each with its change since the previous month (arrow and amount; down is good for loans, up is good for saved, direction for spent depends on the budget).
   - Income and expenses: income, expenses (spends, bills and loans), saved, the three-part bar and its percents (largest remainder), "Left ₹1,93,443 · 35%".
   - Who spent: share, amount and count per person.
   - Where it went: category count, the biggest category with its share, count and the two merchants or titles that appear most ("Namdhari's and Blinkit most", from titles; leave the phrase out if no title repeats), then the rest in order of amount (V3.2b's category list, the eight first rule does not reorder a report: reports sort by amount).
   - Biggest spends: top three. No "Worth it?" chips and no "Next month's budget idea uses your answers." line (poa decision 9).
   - Over budget (month went over) or Budgets held (it held): per category, with left or over and the bar.
   - The next-month suggestion (October style, "FOR NOVEMBER") using the rule in the decisions list at the top of this doc. Search the handoff for a rule first; if you find one, use it and say so. If you use the inferred rule, mark it inferred in your report.
   - The left-over card (September style, "₹3,820 left over") is Phase 6 (needs goals): the model returns the amount, the page leaves the card out until goals exist.
   - Money date: who has marked it seen ("You", "Ancy: Not yet").
3. Which month's report opens: a pure function for "the report to open once": the first open on or after the 1st for the month that just ended, per person, until that person marks it seen or dismisses it; past reports stay reachable from the month picker. Dismiss without marking is "Later".
4. Tests for every function, with fixtures for both frames' months, a month with no spends, a first month with no previous month (no comparison lines), a month with no budget set, ties in category totals, two categories over budget, paise, 28 and 31 day months.
tool/check.sh exit 0. Commit: feat(v3): report maths, Money date and allocations (schema v16).
````

## V3.3g — The monthly report and month end

````
Do prompt V3.3g from product/PROMPTS-V3-PHASE3.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - October report: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-14738  (PNG docs/figma-v3/486-14738-spends-october-report.png, 393 x 2733)
  - September report: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-15058  (PNG docs/figma-v3/486-15058-spends-september-report.png)
  - Month picker (the entry for past reports): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-14713  (PNG docs/figma-v3/486-14713-spends-month-picker.png)
  - Budget held (the celebration that can come first): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-15440  (PNG docs/figma-v3/486-15440-spends-celebration-budget-held.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html, the Month end scenario and Try: the month report.

Build lib/v3/reports/v3_month_report_sheet.dart as a tall sheet (drag handle, radius 24), from reportFor() in V3.3f, section by section as in the frame: title "<Month> report" with the date on the right, "SPENT IN OCTOBER" and "BUDGET ₹50,000", the hero spent, the over or under line (burnt "over budget" or green "under budget" with a tick or words), the comparison line and the bar; "What moved" (three columns); "Income and expenses" with the three-part bar; "Who spent" (the V3.2f cards style); "Where it went" (the biggest category block and the rest as coloured bars using category colours from the Reference values, and the neutral mid for others); "Biggest spends" (numbered, no chips, no "Worth it?"); "Over budget" or "Budgets held" lists; the suggestion card "FOR NOVEMBER" with "Set November budget" (opens the budget setup sheet from V3.2k with the suggested amount filled) and "Keep it as is" (dismisses the card for the month); "Money date: Ten minutes, both of you" with You and Ancy avatars and "Not yet" or a tick, and the white button "Mark as seen" (writes LocalMoneyDateMarks, toast, Undo).
1. It opens by itself once, as V3.3f's rule says, over whatever screen is up after the first open on or after the 1st, but never on top of an open sheet or the Add flow, and never at the same moment as the Budget held celebration: if the month held its budget, show the celebration first and the report when it is dismissed. Test the order.
2. Past reports: the month picker from V3.2j gets a "Report" entry for each completed month; it opens the same sheet. Do not change the picker's look beyond that one entry; show the entry text exactly as the picker frame does, or stop and list the missing string.
3. Sections that need later phases are left out and listed: the left-over "Put it in" card (Phase 6). The Illustration slot (Budget held, day one) stays out.
4. Month end state of the Spends page: the "<Month> report is ready" link on Spends from V3.2f's Month end fixture now opens the report.
5. No sound, no haptic beyond a tap (decision 3); reduce motion respected.
6. Tests: every section from fixtures for both frames' months (a month that went over, a month that held), a month with no previous month, the auto-open once and not again, per person (Ancy opening later still sees it), Mark as seen for one person leaves the other "Not yet", Later keeps the card, the celebration-before-report order, text at 200%, screen reader order (title, hero, then sections in order). Goldens at 320/411/840 for both months (the page is tall: golden the full scroll in pieces).
tool/check.sh exit 0. Commit: feat(v3): monthly report and Money date.
````

## V3.3h — Give it a job, Home completion, Money left

````
Do prompt V3.3h from product/PROMPTS-V3-PHASE3.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Give it a job (sheet): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-12632  (PNG docs/figma-v3/486-12632-income-payday-give-it-a-job.png)
  - Home, payday after the report: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-11813  (PNG docs/figma-v3/486-11813-home-payday-after-report.png)
  - Home, month end: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-11744  (PNG docs/figma-v3/486-11744-home-month-end.png)
  - Home, day one: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-35617  (PNG docs/figma-v3/486-35617-home-day-one.png)
  - Add a spend, step 1 (the Money left row): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-15469  (PNG docs/figma-v3/486-15469-add-spend-1-how-much.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html, scenarios Payday and Month end and Day one.

Part 1, the "Give it a job" sheet (lib/v3/income/v3_give_it_a_job_sheet.dart): "PAYDAY · 1 NOV" (real date), title "Give it a job", the subtitle with the real pay that came in, the four numbered rows (Savings, Loans, Bills, Spend budget, each with its amount and a second line from real data such as "19 EMIs", "22 bills", "₹1.6K a day"), "NO JOB YET" with "30% OF PAY", the hero amount, the green tick bar, the goal chips (from the goals provider, empty until Phase 6), "HOW MUCH, EVERY MONTH" chips (₹25K, ₹50K, ₹1L, computed from what is left, never above it), the line "Emergency fund is done in about 2 months." from real data, the burnt button "Give ₹50K a job" (writes a LocalPayAllocations row, toast, Undo) and the quiet "Not now". Savings row: out until Phase 6 gives it data. Everything about the goal chips and the button is built and tested from fixtures but only reachable when the goals provider returns at least one goal. The goals provider is a stub returning empty until Phase 6; say so in the report, and test that the entry points are absent today.
Part 2, Home (rules in V3.1f and 04-states-and-reminders.md, one nudge at a time, order: missed payment, month-end report, payday "Give it a job"):
  a. Switch on the "<Month> report is ready" card (reserved in V3.1f, frame 486:11757 inside the Month end frame): burnt "Open report" opens the sheet from V3.3g, quiet "Later". Gone once marked seen or dismissed.
  b. Switch on the payday card "₹1,55,783 has no plan yet", "Give it a job before it blends into the month. Savings first?" with "Give it a job" and "Later", only when goals exist.
  c. Headline: add the payday and month end lines using real No-job-yet and report data, wording from the handoff and the frames ("Payday! A fresh month." over "Plan it together today.").
  d. Day one Home: add the foot of the frame: "Welcome home, <Name>.", "Let's set up money first.", "Three steps, in any order.", "START HERE" with "Add your income" (opens New income), "Invite Ancy" ("A link or a QR. It's her home too.", opens the existing pairing invite flow), "Add your first plan" ("Dinner, a call, a trip.", opens the existing add-plan flow until Phase 7), and the footnote "You add everything yourself. Cove never reads your bank, SMS or email." Cards drop as each step is done; no illustration artwork (leave the slot out and list it). Use v3 line icons.
Part 3, switch on what Phase 2 hid: the "Money left" row on the Add keypad ("₹2,07,363 → ₹2,06,521", from V3.3b, hidden when there is no income) and any "From your pay" section. Remove their "absent" tests from Phase 2 and replace them with the present-when-income-exists and absent-when-none tests. Check the keypad at 320 wide.
Part 4, notifications through the existing pipeline with copy in notification_copy.dart: the 1st of the month "<Month>'s report is ready. Ten minutes, both of you." (both people), and payday "Payday! Give ₹1.56L a job." (both people, only when goals exist). Calm copy, no red. A test for the copy and for the gate.
Tests: sheet from fixtures, the allocation write and undo, each Home state with its single card, the nudge order, day one cards dropping as steps complete, the keypad both ways, notification copy. Goldens for the sheet, Home payday, Home month end and Home day one at 320/411/840. Run the v2 tests with the flag off.
tool/check.sh exit 0. Commit: feat(v3): give it a job, home states, money left.
````

## V3.3i — Phase 3 hardening and alpha 3 release

````
Do prompt V3.3i from product/PROMPTS-V3-PHASE3.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Compare after (rule 10): a final side-by-side of every frame in the Phase 3 frame list at the bottom of product/PROMPTS-V3-PHASE3.md; list what still differs.

1. The five states (rule 5) end to end for Income, Money and the report: Today, Day one, Missed a payment, Over budget, Month end. A fixture-driven test per state that opens the page and checks the visible words and numbers.
2. Numbers agree: one fixture drives Home, Money, Income, Spends and the report, and a test compares every number that appears on more than one of them (spent, left, budget, income, expenses, bills, loans, payday days).
3. Accessibility like V3.2l: screen reader names and order on every new screen and sheet, text at 200% (nothing clipped, no overflow), tap targets 44 x 44, reduce motion. Add the new screens to the contrast and text-scale tests.
4. Responsive at 320/411/840: no overflow in any Phase 3 screen; the report sheet scrolls to the end at 320; the staircase bars do not collide with their labels at 320.
5. Performance: the Money page with 400 spends and 24 months of income, the report sheet open time with 12 months of history, and the Income page, on the profile-mode benchmark from V3.1g-fix; report the frame times. If no device is attached, say so plainly (as in V3.2l) and run the emulator or desktop figure instead, labelled as such. Fix jank before reporting.
6. Data safety: a v13 and a v14 backup restore on v16; a v16 backup on a v15 build says what happens (as V3.2a did). The two migration files are written and listed in the report, not applied.
7. Release: version 3.0.0-alpha.3+5 in pubspec, kCoveCurrentAppVersion and the About display together (tool/check_version.dart must pass). Changelog entry (Outcome and Under the Hood): schema v15 and v16, income, Money overview, monthly report and Money date, Give it a job and the payday cards when goals exist, Money left on the Add keypad; what still looks v2 (Bills, Loans, Savings, Time, More, Profile); what is waiting on later phases (accounts on income, goals on income and reports, SIP on a raise). A new product/ROLLOUT_V3_ALPHA3.md for Saba: Back up now on both phones, adb install -r, never uninstall, what to try (add a salary for each of you, a raise, a one-time income, open Money, the Income page, open last month's report from the month picker, mark it seen on both phones), what still looks v2.
8. Build the release APK and print the install commands; do not install.
9. Report the numbers: files added, tests added, goldens added, check.sh result, frame times.
tool/check.sh exit 0. Commit: release: v3-alpha.3.
````

## What comes next
Phase 4: Bills and Loans (about 12 prompts). It starts after alpha.3 has been lived with for a day or two. Phase 4 swaps the bills and loans sources from V3.3b to real records and enables the "Add your bills" and "Add your loans" rows to open the v3 flows.

## Phase 3 frame list (Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove")
Exports are in `docs/figma-v3/` (1x, 393 wide). Link: `https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=` plus the node id with a dash.
| Frame | Node | PNG | What it is |
|---|---|---|---|
| Money | 486:12083 | `486-12083-money.png` | Money overview: income, staircase, expenses, four cards |
| Money, day one | 486:35677 | `486-35677-money-day-one.png` | Money overview with nothing added |
| Income | 486:12890 | `486-12890-income.png` | Income page: this month, where it came from, where the pay goes |
| Income, day one | 486:35726 | `486-35726-income-day-one.png` | Income page with nothing added |
| Add income, every month | 486:12310 | `486-12310-income-add-every-month.png` | New monthly income sheet |
| Add income, one-time | 486:12412 | `486-12412-income-add-one-time.png` | New one-time income sheet |
| Edit salary | 486:12515 | `486-12515-income-edit-salary.png` | Edit a monthly income |
| Edit salary, a raise | 486:13026 | `486-13026-income-edit-salary-raise.png` | A raise with the SIP offer (the offer is Phase 6) |
| Edit a one-time income | 486:13195 | `486-13195-income-edit-one-time.png` | Edit or delete a one-time income |
| Payday, give it a job | 486:12632 | `486-12632-income-payday-give-it-a-job.png` | The Give it a job sheet |
| October report | 486:14738 | `486-14738-spends-october-report.png` | Month report, month went over |
| September report | 486:15058 | `486-15058-spends-september-report.png` | Month report, month held, from past months |
| Home, payday after report | 486:11813 | `486-11813-home-payday-after-report.png` | Home on payday (already exported in Phase 1) |
| Home, month end | 486:11744 | `486-11744-home-month-end.png` | Home with the report-ready card (already exported) |
| Home, day one | 486:35617 | `486-35617-home-day-one.png` | Home with START HERE (already exported) |
| Add a spend, step 1 | 486:15469 | `486-15469-add-spend-1-how-much.png` | The keypad with the Money left row (already exported) |
