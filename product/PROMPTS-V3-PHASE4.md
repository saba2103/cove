# Cove v3 — Phase 4 (Bills and Loans): prompts for Antigravity

*28 Nov 2026.* Design source: Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove" (`437:33077`), final. Plan: `claude/cove-v3-poa.md` (in the Cove project). Phases 0 to 3 are done; Phase 3 is `3.0.0-alpha.3+5`.

**Read first, every prompt.** Rules 1 to 11, "Reference values read from Figma", the decisions list and the "Version" section at the top of `product/PROMPTS-V3-PHASE0-1.md` apply to every prompt here, unchanged. That includes LOOK FIRST (rule 9), COMPARE AFTER (rule 10) and the report file with its four header lines (rule 11). The Phase 2 and Phase 3 decisions (categories, no illustration artwork, hidden-until-its-phase, never apply anything to live Supabase) still hold. The Phase 4 frame list is at the bottom of this file. The queue runner sends you one prompt at a time.

## What Phase 4 builds
Bills (monthly bills and subscriptions, with yearly ones set aside monthly) and Loans (bank loans, card EMIs and merchant EMIs, with the left-to-pay chart, the plan, the close-early flow and the celebrations). It replaces the "bills" and "loans" data behind the Money overview, Home widgets and the missed-payment card with first-class records and per-month paid and missed history.

## What exists today (read before you plan)
Bills, subscriptions and EMIs all live in v2 as `LocalSubscriptions` (`billingCycle` monthly or annual, `nextBillingDate`, `endDate`, `totalInstallments`, `paidInstallments`, `financedThrough`, `paidBy`, `isPrivate`, `isActive`). v2 "mark paid" (`lib/features/subscriptions/subscription_controller.dart`) advances `nextBillingDate` and bumps `paidInstallments`; there is no per-month paid record. SIPs and savings commitments are also stored there (`isSavingsCommitment`); they are Phase 6 and must never appear as bills or loans. Phase 3 reads bills and EMIs through `MoneyBillsSource` and `MoneyLoansSource` in `lib/v3/money/money_sources.dart`; Home's Bills, Loan-free and missed-payment card read the same data in `lib/v3/home/`. Accounts and cards do not exist until Phase 5.

## Decisions for this phase (proposed by Claude, 28 Nov 2026; Saba confirms or changes any of them)
- **Extend, do not fork.** Keep `LocalSubscriptions` as the single store, add nullable columns (schema v17) and one new table of per-month payment records. v2 keeps working with the flag off, Home and Money keep reading one source, and nothing is copied or deleted. v2's own mark-paid keeps updating `nextBillingDate` and `paidInstallments`; v3's mark-paid updates the same fields and writes a payment record, so the two never disagree.
- **Bill, subscription or loan** is a stored `kind` ('bill' | 'subscription' | 'loan'). Existing rows get a kind by one stated rule: has `totalInstallments` or `endDate` means loan; savings commitments are left alone (Phase 6); the rest are bills, except a category of Streaming, Music, Cloud, Software, Shopping or Fitness means subscription. V3.4a lists how many rows land in each so Saba can fix any in the edit sheet. This is an inferred rule; mark it so.
- **Loan type** ('bank' | 'card_emi' | 'merchant_emi') comes from `financedThrough` where it names a card or merchant, else bank. Also inferred and editable.
- **Payment history is inferred for old rows.** For a loan with `paidInstallments` N, the last N due months are written as paid records with `source = 'inferred'`. The UI shows them like any paid month; the report lists the count. New payments are exact.
- **Hidden until Phase 5 (Accounts and cards):** "Paid with", "Paid from", "Pays from", "Card" account chips and "+ Add account", and any "Keep it in Bank ··7781 by then" line. Store a nullable `accountRef`; do not use it. Card EMIs show the lender text the user typed (for example "Amex card").
- **Hidden until Phase 6:** nothing in Phase 4 depends on savings. SIPs stay out of Bills and Loans.
- **Auto bills and auto-debit loans are marked paid on the due day, with Undo.** There is no server: the app does it on open (and in the existing background wake-up if there is one), backdated to the due date, with a toast the first time. Say plainly in the V3.4b report how this behaves when the phone is not opened for days.
- **"Interest" and "Loan amount"** are optional. The "Costliest first" plan needs a rate on every running loan; until then it shows the frame's line "Least interest. Add each loan's rate to see it." and cannot be chosen.
- **Reminders** use the existing notification pipeline and the handoff list in `04-states-and-reminders.md` ("Day before a by-you bill or EMI", "Due day, still not ticked, 7 PM"). The handoff says Ancy confirms the wording; use it and flag it in the report. Every reminder can be turned off where reminders are turned off today.
- **Privacy:** `isPrivate` keeps its meaning (private to its owner, never synced). New columns and payment records follow the same rule. No full account or loan numbers anywhere; the "Loan account" field stores last four digits only.
- **Celebrations are silent** (decision 3): no sound, no haptic beyond a tap. **No illustration artwork** (Phase 2 rule): the Loan closed page, Loan-free, All bills paid and the Open Loans frames show isometric art; leave each slot out and list each place.
- **Version:** Phase 4 ends as `3.0.0-alpha.4+6` (display `v3-alpha.4`), schema v17.
- The v3 shell flag still gates everything. With it off, v2 is untouched and its tests and goldens stay green.

---

## V3.4a — Commitments data: schema v17

````
Do prompt V3.4a from product/PROMPTS-V3-PHASE4.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

No Figma frame for the data itself. Read first: lib/features/subscriptions/subscription_controller.dart (add, update, mark paid, pre-close, cancel), commitment_models.dart, commitment_projection_utils.dart, emi_tracker_screen.dart, how v2 mark paid also creates an expense and how Spends excludes it, the subscription outbox events in lib/sync/db/local_state_store_impl.dart (subscription_added, _updated, _cancelled, _reactivated, _deleted), the private-record path, backup and restore, and how V3.3a added its tables. Say in 8 to 12 lines what you found and how the new fields will travel, before writing code. Then open the Bills and Loans add and detail frames only to read the fields (rule 9):
  - New monthly bill: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-16384  (PNG docs/figma-v3/486-16384-bills-add-new-monthly-bill.png)
  - New subscription: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-16481  (PNG docs/figma-v3/486-16481-bills-add-new-subscription.png)
  - New loan: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-23450  (PNG docs/figma-v3/486-23450-loans-add-new-loan-share-of-pay.png)
  - Car loan (auto-debit): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-19272  (PNG docs/figma-v3/486-19272-loans-car-loan-auto-debit.png)
  - iPhone EMI (card EMI): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-19145  (PNG docs/figma-v3/486-19145-loans-iphone-emi-card.png)
Also read the Bills and Loans rows in docs/cove-v2-handoff/01-spec/02-data-model.md and 03-rules-and-maths.md.

1. Drift schema v17 (additive, snapshot in drift_schemas/, migration tests from v16 and v15). Nullable columns on LocalSubscriptions: kind ('bill' | 'subscription' | 'loan'), loanType ('bank' | 'card_emi' | 'merchant_emi'), lender, dueDay (1 to 31, "last day" allowed), markedHow ('auto' | 'manual'), whoPays ('you' | 'ancy' | 'both'), splitJson (for "Both, ₹750 each" when not equal), remindDaysBefore (0 to 7), firstEmiMonth ('YYYY-MM'), loanAmount, interestRate, interestKind ('rate' | 'no_cost'), boughtFor, loanAccountLast4, orderNumber (text, optional), lastCheckedAt (the "Still using?" check), lastAmount (for price-went-up), accountRef (nullable, unused until Phase 5), closedAt, closedHow ('paid_off' | 'early'). One new table LocalCommitmentPayments: id, subscriptionId, dueOn (date), state ('paid' | 'missed' | 'skipped'), paidOn, amount (what was really paid, may differ), source ('exact' | 'inferred' | 'auto'), markedBy, markedAt. Unique on subscriptionId + dueOn.
2. Back-fill without losing anything: on migration set kind and loanType by the rules in the decisions list at the top of this doc; set dueDay from nextBillingDate; set markedHow = 'manual' unless v2 stored an auto flag; set firstEmiMonth from nextBillingDate and paidInstallments; write inferred paid records for loans. Never change nextBillingDate, paidInstallments, amount or any column v2 reads. Report the counts per kind and per loan type, and any row where a rule had to guess.
3. Reading rules as pure functions with tests: the due date of a bill or EMI for a month (day 31 in February, "last day"); whether a month's payment is paid, due, missed (due date passed, by-you, not marked) or auto (auto and due date passed, so it should be marked); EMIs paid, left and the end month from firstEmiMonth and total; a yearly bill's month (ready-by month).
4. Writing: add, edit (an amount change on a subscription writes lastAmount first), mark paid (writes a payment record, advances nextBillingDate and bumps paidInstallments exactly as v2 does, so v2 stays right), undo mark paid (reverses all three), skip a month, close (paid off or early), delete. v2's mark-paid path must call the same function so both flags give the same result. Say what you changed in v2's file, and keep its tests green.
5. Sync like every other record: outbox events for the new payment record and the new fields, applied-events, tombstones, privacy path for isPrivate. Add the event types and a migration file under supabase/migrations/ if the relay needs it; do not apply it. A v16 build must ignore the new fields and the new event type without crashing, and must still show and mark its bills and EMIs.
6. Backup and restore include the new table and columns. Say what a v17 backup does on a v16 build.
7. Tests: migrations; back-fill on a fixture of 22 bills, 19 loans (16 yours, 3 Ancy's) and 3 savings commitments (left alone); each reading rule; mark paid and undo against v2's expectations; outbox round trip; backup round trip; two-device merge; the private path.
tool/check.sh exit 0. Commit: feat(v3): commitments data (schema v17).
````

## V3.4b — Bills and loans maths

````
Do prompt V3.4b from product/PROMPTS-V3-PHASE4.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Pure logic and Riverpod providers in lib/v3/commitments/, no screens. Read 01-spec/03-rules-and-maths.md (Bills and Loans), lib/v3/money/money_sources.dart and money_maths.dart, and the Home providers in lib/v3/home/v3_home_data.dart. Open these frames only to read the numbers and say what each is computed from (rule 9):
  - Bills: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-16726  (PNG docs/figma-v3/486-16726-bills.png)
  - Loans: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-16857  (PNG docs/figma-v3/486-16857-loans-open-loan-free.png)
  - All loans: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-16944  (PNG docs/figma-v3/486-16944-loans-all-19.png)
  - Close early: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-19439  (PNG docs/figma-v3/486-19439-loans-close-early-3-picked.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html, the Bills and Loans pages, and wave1.js loanPlan() in the handoff.

1. New implementations of MoneyBillsSource and MoneyLoansSource (V3.3b) reading the v17 data, replacing the LocalSubscriptions ones for the v3 flag. Keep the interfaces unchanged. Savings commitments never count as bills or loans. A test proves Home, Money and these sources give the same numbers for one fixture.
2. Bills: bills a month (monthly bills plus subscriptions, yearly ones as amount over 12), left this month (unpaid with a due date this month), the next bill ("Car insurance, tomorrow"), "1 of 22 to go", "21 of 22 paid", paid so far in the month, the day-dot calendar data (paid days, today, the due day, empty days), yearly bills set aside ("₹4,250 a month", per bill "₹1,500 a month", "Ready by Mar", progress), the three counts on the tabs (All, Monthly bills, Subscriptions).
3. "Still using?" for subscriptions every three months from lastCheckedAt (Keep it / Cancel it), at most one card at a time; and price-went-up (amount differs from lastAmount).
4. Loans: EMIs paid and left, ends, left to pay (sum of EMI times EMIs left, no interest), paid back share, loan-free month (the month after the latest end), share of pay (sum of active EMIs over regular pay from V3.3b; calm under 40%, wording from the frame), the left-to-pay curve points (monthly from the earliest first EMI to loan-free, today marked), grouping "By who / Ends first / Biggest", totals per type (Merchant EMIs, Card EMIs, Bank loans) for the stacked bars on All loans.
5. The plan (port loanPlan from the handoff): smallest balance first, and costliest first only when every running loan has a rate; simulate month by month with "roll each closed EMI into the next loan" and the extra chips (No extra, +₹2K, +₹5K, +₹10K); the loan-free month and "17 months sooner". Pure, deterministic, tested against the handoff's numbers.
6. Close early maths: for a picked set, "₹12,000 more in hand every month", "over the next year" (12 times the monthly sum), "to close them now" (sum of left to pay), and the new share of pay.
7. Missed and due: for any bill or EMI: due, due tomorrow, due today, missed (by-you, past due, not marked), the oldest missed first with a count; what auto will mark today. One function the Home card, the Bills page, the Loans page and the reminders all call.
8. Auto marking: a function markDueAutoPayments(now) that writes payment records for every auto bill and auto-debit loan whose due date has passed and has no record, backdated to the due date, returning what it marked so a toast can say so; idempotent; runs on app open from the v3 shell. Say in the report how it behaves when the phone was not opened for days.
9. Fixtures for the five states (Today, Day one, Missed a payment, Over budget, Month end) as rule 5 asks, plus: no bills, no loans, all bills paid, a loan on its last EMI, a loan closed early, Ancy's loans only, a month with a yearly bill due.
10. Tests for every function, including 28 and 31 day months, a loan starting this month, tenure 1, zero regular pay (share of pay shown as unknown, never a division by zero), paise.
Do not build amount formatting again: call CoveAmount from V3.0b.
tool/check.sh exit 0. Commit: feat(v3): bills and loans maths.
````

## V3.4c — Bills page

````
Do prompt V3.4c from product/PROMPTS-V3-PHASE4.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Bills: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-16726  (PNG docs/figma-v3/486-16726-bills.png, 393 x 1934)
  - All bills paid (celebration, built in V3.4k, read it now for the link): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-16830  (PNG docs/figma-v3/486-16830-bills-celebration-all-paid.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html, Money then Bills.

Build lib/v3/bills/v3_bills_page.dart. It is reached from the Money overview "Bills left" card (V3.3e, which opens the v2 Bills screen today; switch it to this page) and from Home's Bills widget (switch it too).
1. Header: back, "Bills", "₹1,45,907 a month", the round + button (opens the add sheet from V3.4d; until it exists, a debug-only stub). Chips "All 22", "Monthly bills 17", "Subscriptions 5" (chips 36 tall, counts in mono).
2. "LEFT IN OCTOBER" with "1 OF 22 TO GO", the hero amount in full in burnt when something is left, the line under it ("Car insurance tomorrow, then October is done."), the day-dot calendar (M T W T F S S rows: black filled dot for a paid day with its date, small grey dot for no bill, burnt outline for today), "21 of 22 paid" and "Car insurance, tomorrow" in burnt on the right. All from V3.4b.
3. The "Still using Cult gym?" card (white, "Keep it" burnt, "Cancel it" quiet) when V3.4b says one is due; at most one nudge at a time (V3.1f rule) and never together with the missed-payment card. "Keep it" writes lastCheckedAt; "Cancel it" opens the existing cancel flow with Undo.
4. "Still to go" list: group header "22 OCT · TOMORROW" (burnt for today and tomorrow), rows with title, second line (category, "by you" when the other person is not the payer), amount in mono. Tap opens the bill's detail sheet (V3.4d).
5. "Paid in October" with the month total, grouped by date with "PAID" in green, a short list and the white button "All 21 paid" that expands the rest. Past months: the page has no month pill in the frame; do not add one.
6. "Yearly, set aside monthly": the title and the line "Cove puts a little aside each month, so the big ones are ready.", rows with the yearly amount, the monthly share, "Ready by Mar" and the progress bar (green = ready on time, grey = still filling; wording from the frame).
7. The five states (rule 5) as fixtures with tests. Day one (no bills): the page shows its empty state from the Money day-one pattern; take the words from the Money day-one frame (https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-35677) and the handoff; stop and list any string that is missing. No illustration artwork.
8. Tests: every section from fixtures, the one-nudge rule, tap targets, text at 200%, screen reader order. Goldens for Today, Day one, Missed a payment and Month end at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): bills page.
````

## V3.4d — Add and edit bills and subscriptions

````
Do prompt V3.4d from product/PROMPTS-V3-PHASE4.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - New monthly bill: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-16384  (PNG docs/figma-v3/486-16384-bills-add-new-monthly-bill.png)
  - New subscription: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-16481  (PNG docs/figma-v3/486-16481-bills-add-new-subscription.png)
  - How often: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-16577  (PNG docs/figma-v3/486-16577-bills-add-how-often.png)
  - New subscription, yearly: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-16630  (PNG docs/figma-v3/486-16630-bills-add-new-subscription-yearly.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html, Try the Bills add and edit flows.

Build in lib/v3/bills/ (use the V3.2c sheet frame):
1. New monthly bill with the segmented control "Monthly bill / Subscription" top right. "New monthly bill", "Add it once. Cove reminds you before it's due." Fields: Name (with pencil), "EVERY MONTH" amount, Category chips (Rent, Home, Internet, Phone, Car, Insurance and "+ New" that adds a custom category in place; the frame's "Lyla & Cabo" is a placeholder category name, do not seed it), "Due on" (day-of-month picker, "5th"), "HOW IT'S PAID" (Autopay / I pay it), "Who pays" (You / Ancy / Both with "Both, ₹750 each" and a custom split), "Remind me" ("2 days before", 0 to 7), the helper line "First due Thu 5 Nov. Paid early? Mark it paid anytime." from real data, "Save bill".
2. New subscription: "New subscription", the amount ("AMOUNT"), categories (Streaming, Music, Cloud, Software, Shopping, Fitness, + New), "Repeats" (Every month / Every year, opens the How often sheet, frame 486:16577), "Due on", Autopay or I pay it, Who pays, Remind me, "Save subscription". A yearly subscription is stored as an annual bill and shows its monthly set-aside (frame 486:16630: read it for the extra line and its words).
3. Leave out, and test that they are absent: "PAID WITH" chips and "+ Add account" (Phase 5). Say so in the report.
4. Edit: tapping a bill or subscription opens the same sheet filled in with "Save changes", "Mark it paid" and "Stop this bill" or "Cancel subscription" (confirm as rule 6, Undo toast). Mark it paid writes the payment record through V3.4a's function and shows "Saved. ₹X left this month · Undo". A price change on edit flags "Price went up" on the Bills page (V3.4b) with the old and new amounts; take the words from the handoff or stop and list.
5. Validation: amount above zero; name optional (default to the category); due day 1 to 31. Closing with something typed asks "Discard this?" (rule 6). Toast after save, 3.2 s, Undo.
6. Entry points: openAddBill({kind}) and openEditBill(id), used by the Bills page, the Money day-one row "Add your bills" and Home's Bills widget empty state. Do not add a new item to the + picker.
7. Tests: save writes one subscription row with the right kind, cycle, dueDay, markedHow, whoPays and one outbox event; yearly; split; mark paid and undo; stop; the hidden section is absent; discard prompt; private bills never reach the outbox. Goldens for both add sheets, How often and the edit sheet at 320/411/840. The v2 add and mark-paid tests must still pass with the flag off.
tool/check.sh exit 0. Commit: feat(v3): add and edit bills and subscriptions.
````

## V3.4e — Loans overview

````
Do prompt V3.4e from product/PROMPTS-V3-PHASE4.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Loans: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-16857  (PNG docs/figma-v3/486-16857-loans-open-loan-free.png)
  - Loans, a month with a missed EMI on top: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-21381  (PNG docs/figma-v3/486-21381-loans-month-missed-emi-on-top.png)
  - Loans, car loan just added: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-21703  (PNG docs/figma-v3/486-21703-loans-car-loan-just-added.png)
  - Loans after closing 3 (the page after a close-early): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-19708  (PNG docs/figma-v3/486-19708-loans-after-closing-3.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html, Money then Loans.

Build lib/v3/loans/v3_loans_page.dart, reached from the Money overview "Loan-free in" card and Home's Loan-free widget (switch both from the v2 EMI tracker). From V3.4b.
1. Header "Loans" with the round + (opens New loan, V3.4h; debug stub until it exists).
2. The white card "LEFT TO PAY": "All loans >" (opens V3.4f), the hero amount in full, the left-to-pay curve (a new pure chart in lib/v3/charts/, golden at 320/411/840: a solid line to today, a dotted line to the loan-free month, a "Today" bubble on a vertical hairline, a green end dot, "Apr '26" and "Loan-free · Aug '29" under it; if the charts kit 486:10496 has a variant, use it; if not, say so), then "Every month", "Paid back" percent and "Loans" count.
3. "Share of your pay": percent right, the bar with the 40% marker and 0% / 40% / 60% ticks, and the calm line. Wording by band from the frame and the handoff; stop and list the missing bands (close to, past).
4. "LOAN-FREE IN": the big mono month and year and "Wedding loan ends last. 34 EMIs to go." from real data.
5. "Your plan": two radio cards, "Smallest first" (with "AC instalment closes first, Dec '26.") and "Costliest first" (disabled with its line until every loan has a rate). The choice is a device-local preference.
6. "ROLL EACH CLOSED EMI INTO THE NEXT LOAN": the plan's loan-free month, "17 months sooner", "Loan-free by then, paying the same ₹1.39L a month." and "PAY A BIT MORE" chips (No extra, +₹2K, +₹5K, +₹10K). These recompute live from V3.4b and change nothing stored.
7. "Coming up": dated groups ("22 OCT · TOMORROW" with the day total), rows with name, "Merchant EMI · Bajaj Finserv" style second line, amount. Tap opens the loan (V3.4g).
8. The missed-EMI card on top when a by-you EMI is missed: "Missed ₹25,201 for Wedding loan", "Due Sun 25 Oct. Pay it today, then mark it paid.", "Mark it paid" (burnt, opens the Did you pay it sheet from V3.4i; until it exists use the V3.4a mark-paid function directly with Undo) and "Remind me tonight" (reuse the Home card's reminder code). One nudge at a time with the Home rule.
9. Day one (no loans): words from the Money day-one frame (https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-35677) and the handoff; stop and list anything missing. No illustration artwork.
10. The five states as fixtures with tests. Tests: every section, the plan controls recompute, the disabled costliest-first, the missed card both ways, the one-nudge rule, text at 200%, screen reader order. Goldens for Today, Missed a payment and Day one at 320/411/840, and for the curve.
tool/check.sh exit 0. Commit: feat(v3): loans overview.
````

## V3.4f — All loans

````
Do prompt V3.4f from product/PROMPTS-V3-PHASE4.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - All loans (all 19): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-16944  (PNG docs/figma-v3/486-16944-loans-all-19.png, 393 x 2771)
  - All loans, you folded a group: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-18610  (PNG docs/figma-v3/486-18610-loans-you-folded.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html, Loans then All loans.

Build lib/v3/loans/v3_all_loans_page.dart:
1. Header: back, "All loans", "EVERY MONTH" with "19 RUNNING", the hero monthly total in full, the line "27% of your pay. Free of them all in Aug 2029." and "₹23.3L left to pay.", then the three stacked tick-bar rows (MERCHANT EMIS · 4, CARD EMIS · 8, BANK LOANS · 7) with the V3SplitBars from V3.0d, amounts short.
2. The card "Want more in hand each month?" with "Close early" (burnt, opens V3.4j).
3. Chips "By who / Ends first / Biggest" (the choice is a device-local preference). By who: groups "You · 16" and "Ancy · 3" with the monthly sum and a fold chevron (the frame 486:18610 shows the folded state; fold state is per session). Each row: name, "Cred · Bank loan" (lender and type), the monthly amount in mono, "34 left", and the progress tick bar (green paid, ghost to go). Ends first and Biggest are flat lists with the same rows; take the sort rules from the handoff.
4. Tap a row opens the loan page (V3.4g). The nav stays.
5. Performance: 40 loans scroll without jank (use slivers).
6. Fixtures: the 19-loan household above, Ancy only, one loan, none (this page is not reachable with none; the Loans overview shows its day one). Tests: grouping and sorting, fold, counts, the sums equal the Loans overview, text at 200%. Goldens for the three sorts and the folded state at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): all loans.
````

## V3.4g — Loan pages

````
Do prompt V3.4g from product/PROMPTS-V3-PHASE4.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Car loan (bank loan, auto-debit): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-19272  (PNG docs/figma-v3/486-19272-loans-car-loan-auto-debit.png)
  - Wedding loan (bank loan, you pay it): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-18995  (PNG docs/figma-v3/486-18995-loans-wedding-loan-by-you.png)
  - iPhone EMI (card EMI): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-19145  (PNG docs/figma-v3/486-19145-loans-iphone-emi-card.png)
  - Wedding loan, missed: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-21219  (PNG docs/figma-v3/486-21219-loans-wedding-loan-missed.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html, Loans then open a loan.

Build lib/v3/loans/v3_loan_page.dart with one layout and three payment styles (bank auto-debit, bank paid by you, card EMI):
1. Header: back, "Edit" (white pill, opens the edit sheet from V3.4h), the loan name, "SBI · Car" (lender and kind), "EVERY MONTH" with "15 OF 60 PAID", the hero EMI in full, the line under it per style ("On the 10th. Cove marks it paid that day." for auto-debit; for paid by you the frame's wording; for a card EMI "On your Amex bill, every 18th. You pay it, then tick."; take each from the frames), the tick-bar from the first EMI month to the last ("AUG 2025" and "JUL 2030"), "LEFT TO PAY" and "Paid so far".
2. "Next EMI": "In 20 days", the date, "Reminder on Sun 8 Nov", the style line (the "Keep it in Bank ··7781 by then" line needs Phase 5 accounts: leave it out; the card EMI line "Pay your Amex bill by then." stays), and the quiet "Paid already? Mark it paid" (opens the Did you pay it sheet, V3.4i).
3. "Paid": newest first, three rows ("10 Oct" and "Paid" in green), and "All 15 EMIs" which opens the full list (a simple page or sheet in the same style).
4. "Details" with "Edit anytime": rows Lender, Pays from, Who pays, Remind me, Loan account (last four), Loan amount, Interest rate (Add when empty); the card EMI variant has Card, Bought for, Interest (No-cost), Order number. "Pays from" and "Card" rows that show an account (Bank ··7781, Amex ··4521) wait for Phase 5: show only the style text ("Auto-debit", "Card bill, by you") and no account. Each row opens a small picker or text sheet and saves; "Close it early" at the foot opens V3.4j with this loan picked.
5. Missed state (frame 486:21219): the missed EMI is on top with the same two buttons as the Loans overview; the paid list shows the missed month in burnt.
6. A loan on its last EMI, a loan closed (reached from the closed section of V3.4j) and a loan with no first EMI are handled; closed loans show "Closed" in green with how (paid off, closed early) and are read only.
7. The five states as fixtures where they change the page (Missed a payment, Month end). Tests: the three styles, each details row saves and syncs, Mark it paid and Undo, text at 200%, screen reader order. Goldens for the three styles and the missed state at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): loan pages.
````

## V3.4h — Add and edit loans

````
Do prompt V3.4h from product/PROMPTS-V3-PHASE4.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - New loan (1): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-21484  (PNG docs/figma-v3/486-21484-loans-add-1-new-loan.png)
  - New loan, share of pay (the longer version with who pays and EMIs already paid): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-23450  (PNG docs/figma-v3/486-23450-loans-add-new-loan-share-of-pay.png)
  - Due on picker: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-21617  (PNG docs/figma-v3/486-21617-loans-add-2-due-on-picker.png)
  - Loans, car loan just added: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-21703  (PNG docs/figma-v3/486-21703-loans-car-loan-just-added.png)
The two New loan frames differ (486:21484 has First EMI and optional fields; 486:23450 has Who pays, Tenure, "EMIs already paid" and the share of pay line). Build one sheet that has every field from both, in the order of 486:23450 for the top and 486:21484 for the optional block, and list the order you chose in the report.
Prototype: docs/cove-v2-handoff/03-prototype/index.html, Try the Add a loan flow.

Build lib/v3/loans/v3_loan_sheet.dart (add and edit):
1. "New loan", "Add it once. Cove tracks every EMI to the last one." Fields: Name; Type chips (Bank loan, Card EMI, Merchant EMI); Lender; "EVERY MONTH" amount; "Due on" (opens the Due on picker, 1st to last day); "HOW IT'S PAID" (Auto-debit / I pay it; Card EMI is always "I pay it" and says so); "WHO PAYS" (You / Ancy / Both); "TENURE" chips (12, 24, 36, 48, 60 months, Other); "EMIS ALREADY PAID" chips (0, 3, 6, 12, 15 and a typed number); "First EMI" (month picker; either typed or derived from EMIs already paid, one wins, say which in the report); the live card "LAST EMI" / "LEFT TO PAY" with "15 paid · 45 left" and "Loan-free in Aug 2030, not Aug 2029." (from V3.4b, shown when the new loan moves the date); "LOANS, SHARE OF YOUR PAY" with "27% → 31%" and the calm line (hidden when there is no regular pay, V3.3b); optional rows Loan amount, Interest rate (a rate or "No-cost"), Loan account (last four digits only; reject more), Bought for and Order number for card EMIs. "Save loan".
2. Leave out, and test that they are absent: "PAID FROM" account chips and "+ Add account" (Phase 5), "Keep ₹18,465 in Bank ··7781 by the 10th" (Phase 5). Say so in the report.
3. Edit loan: same sheet, "Save changes", "Close it early" (V3.4j) and "Delete this loan" (Undo toast, tombstone; deleting a loan with paid history asks first, Discard-style).
4. After Save, the Loans page shows the new loan and a toast ("Saved. Loan-free in Aug 2030" style, take the words from the frame or the handoff; stop and list if none).
5. Entry points: openAddLoan() and openEditLoan(id) for the Loans page +, All loans, the Money day-one row "Add your loans" and the loan page Edit.
6. Validation: amount above zero; tenure 1 to 360; paid not above tenure; due day 1 to 31. Closing with something typed asks "Discard this?". Toast after save with Undo.
7. Tests: save writes one subscription row with kind 'loan', the right type, lender, dueDay, markedHow, whoPays, total, firstEmiMonth and inferred paid records for "EMIs already paid", plus one outbox event; each type; the share-of-pay line both ways; the hidden section is absent; discard; edit and delete with Undo; private loans never reach the outbox. Goldens for the sheet (three types), the Due on picker and the edit sheet at 320/411/840. The v2 add EMI tests still pass with the flag off.
tool/check.sh exit 0. Commit: feat(v3): add and edit loans.
````

## V3.4i — Pay it yourself, missed and reminders

````
Do prompt V3.4i from product/PROMPTS-V3-PHASE4.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Did you pay it (sheet): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-21167  (PNG docs/figma-v3/486-21167-loans-sheet-did-you-pay-it.png)
  - Wedding loan, missed: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-21219  (PNG docs/figma-v3/486-21219-loans-wedding-loan-missed.png)
  - Loans, missed EMI on top: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-21381  (PNG docs/figma-v3/486-21381-loans-month-missed-emi-on-top.png)
  - Home, missed a payment (built in Phase 1): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-11689  (PNG docs/figma-v3/486-11689-home-missed-a-payment.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html, the Missed a payment scenario and Try: mark an EMI paid.

1. The "Did you pay ₹25,201?" sheet: title with the real amount, "Wedding loan · was due Sun 25 Oct", "LAST 6 EMIS" with green ticks for paid months and a dashed burnt circle for this one (month initials in caps), "14 of 48 paid. This one makes it 15." in green, "Yes, I paid it" (burnt), "Not yet" (white), "Not yet keeps it on top and reminds you tonight." and the quiet "Paid a different amount" (opens an amount field; the record keeps the real amount, and the loan's schedule is not changed). "Yes" writes the payment record, advances the loan, shows "Saved. ... · Undo". "Not yet" keeps the missed card and schedules the 20:00 reminder through the existing pipeline.
2. Wire it everywhere an EMI or a bill can be marked: the Loans missed card, the loan page, the Bills page, and Home's missed-payment card (V3.1f, which today calls the v2 flow; switch it to V3.4a's function and this sheet, keep its Undo). With several missed items the card shows the oldest and a count, as before.
3. Missed handling for bills too: a by-you bill past its due day shows on Home and Bills with the same card and wording as the frame ("Missed ₹X for <name>", "Due <weekday> <day> <month>. Pay it today, then mark it paid."). Auto items never show as missed; they are marked on open (V3.4b step 8) with one toast ("Marked 2 as paid · Undo") the first time per day.
4. Reminders through the existing notification pipeline with copy in notification_copy.dart, calm, no "overdue", no red: the day before a by-you bill or EMI ("Car insurance is due tomorrow · ₹3,600"), the due day at 7 PM if not marked ("Did you pay the rent?" with the Mark it paid and Remind me tonight actions the pipeline already supports), who gets it (the payer; both for shared), "Remind me" days before from each record, and the existing Reminders settings turn them off. Take the wording from 04-states-and-reminders.md and flag it as "Ancy confirms wording" in the report. Tests for the copy and the gating.
5. Tests: each path marks exactly once, Undo reverses the record, the paid list and the counts everywhere; "Not yet" schedules once; the different-amount path; the missed card for a bill and an EMI; auto marking on open; reminders per payer. Goldens for the sheet and the two missed pages at 320/411/840. Run the v2 tests with the flag off.
tool/check.sh exit 0. Commit: feat(v3): pay it yourself, missed payments and reminders.
````

## V3.4j — Close early and the celebrations

````
Do prompt V3.4j from product/PROMPTS-V3-PHASE4.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Close early (3 picked): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-19439  (PNG docs/figma-v3/486-19439-loans-close-early-3-picked.png, 393 x 2351)
  - Sheet: Mark 3 as closed: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-19665  (PNG docs/figma-v3/486-19665-loans-sheet-mark-3-closed.png)
  - Loans after closing 3: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-19708  (PNG docs/figma-v3/486-19708-loans-after-closing-3.png)
  - Loan closed (a whole page): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-21137  (PNG docs/figma-v3/486-21137-loans-loan-closed-page.png)
  - Loan-free (celebration): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-23646  (PNG docs/figma-v3/486-23646-loans-celebration-loan-free.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html, Try: close early, and the celebrations list.

1. Close early page (lib/v3/loans/v3_close_early_page.dart): "Close early", "Tick what you could pay off. Cove shows what it frees up.", the white card "IF YOU CLOSE THESE 3" with the green hero "₹12,000" and "more in hand every month", "OVER THE NEXT YEAR" and "TO CLOSE THEM NOW", and the line "That's what's left on them. Your lender's payoff figure is often a little lower."; chips By who / Ends first / Biggest; the list with round tick circles, name, lender and "34 left", the left to pay and "₹25,201 a month" (green when ticked); the burnt button "Mark 3 as closed" and "Do this once you've paid them off. Cove takes them off your loans." Hand-off from All loans ("Close early") and from a loan page (that loan pre-ticked). Everything from V3.4b step 6; live as ticks change.
2. The sheet "Mark 3 as closed": read frame 486:19665 for the fields; it asks what you really paid for each (the handoff: "Mark as closed asks what you really paid"), defaulting to left to pay, and confirms. Closing sets closedAt and closedHow 'early' on each loan, writes no payment records for the skipped months, keeps their history read-only, and is undoable for a short window (Undo toast 3.2 s, then from the closed loan's page "Reopen" within the same day; say what you built). Closing writes through V3.4a's function; v2 sees the loans as inactive.
3. "Loans after closing 3": the Loans overview and All loans update immediately (numbers from V3.4b), with the toast.
4. "Loan closed" page (a whole page, silent): "LOAN CLOSED · DEC '26", "<Name> is done", "12 of 12 EMIs paid. ₹3,974 a month is free now.", the white card "Put it on the next loan?" with "Merchant loan closes 3 months sooner. Same money, one loan fewer." and the buttons "Put it on Merchant loan" (burnt) and "Keep it free" (quiet), then "18 loans left". Shown once when a loan's last EMI is marked paid or when a loan is closed early (one page per close action; closing several together shows one page for the biggest freed EMI, say how you handled it). "Put it on" is a plan setting only in the plan (rolls the freed EMI into the next loan in the Loans overview's plan); it does not change a record. The next-loan suggestion follows the plan choice from V3.4e.
5. "Loan-free" celebration (frame 486:23646, silent) when the last running loan closes: read the frame for its words and the "give the freed ₹ a job" action; the action opens Give it a job when goals exist (Phase 6) and otherwise is left out. Shown once.
6. No illustration artwork on the celebrations (leave the slot out and list each). No sound, no haptic beyond a tap, reduce motion respected.
7. Tests: the live maths as ticks change, the sheet defaults and confirm, closing updates every number on Home, Money, Loans and All loans (one fixture, compare visible numbers), Undo, the once-only celebrations, the several-at-once case, text at 200%. Goldens for Close early, the sheet, Loan closed and Loan-free at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): close loans early and loan celebrations.
````

## V3.4k — All bills paid, Home and Money wiring

````
Do prompt V3.4k from product/PROMPTS-V3-PHASE4.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - All bills paid (celebration): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-16830  (PNG docs/figma-v3/486-16830-bills-celebration-all-paid.png)
  - Home, month end (the Bills widget when all are paid): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-11744  (PNG docs/figma-v3/486-11744-home-month-end.png)
  - Money: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-12083  (PNG docs/figma-v3/486-12083-money.png)
  - Money, day one: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-35677  (PNG docs/figma-v3/486-35677-money-day-one.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html, the Month end scenario and the celebrations list.

1. "All bills paid" celebration (a whole page, silent, shown once): when the month's last bill is marked paid. Read the frame for its words and layout; it leads to the Bills page. No illustration artwork (leave the slot out and list it). Never at the same time as another celebration: queue them, one at a time.
2. Switch Home's Bills widget, Loan-free widget and missed-payment card fully to the v17 data and the V3.4b functions (they read through V3.4b's sources already; remove any v2-only read left in lib/v3/home/). Check every Home state variant of the Bills widget (to pay, paid, all paid, upcoming, none) against its frame. Tap targets open the v3 Bills and Loans pages.
3. Money overview: the "Add your bills" and "Add your loans" day-one rows now open the v3 add sheets (V3.4d, V3.4h); the "Bills left" and "Loan-free in" cards open the v3 pages; remove the "until Phase 4" fallbacks to v2 screens. Month-end Money shows the correct bills and loans numbers.
4. v2 screens stay reachable only with the flag off.
5. A "numbers agree" test: one fixture drives Home, Money, Bills, Loans, All loans, the Income pay plan and the report, and every number that appears on more than one is compared (bills a month, bills left, loans a month, EMIs left, loan-free month, share of pay).
6. Tests: the celebration once and not again, queued behind another, the widget states, the removed v2 reads (a test that the v3 pages do not import the v2 subscription screens), the wiring. Goldens for All bills paid and the Home bills states at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): all bills paid, home and money wiring.
````

## V3.4l — Phase 4 hardening and alpha 4 release

````
Do prompt V3.4l from product/PROMPTS-V3-PHASE4.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Compare after (rule 10): a final side-by-side of every frame in the Phase 4 frame list at the bottom of product/PROMPTS-V3-PHASE4.md; list what still differs.

1. The five states (rule 5) end to end for Bills and Loans: Today, Day one, Missed a payment, Over budget, Month end. A fixture-driven test per state that opens the page and checks the visible words and numbers.
2. Numbers agree across Home, Money, Bills, Loans, All loans, Income and the report (reuse V3.4k's fixture); also across both phones: two in-memory databases exchanging events end to end for add, mark paid, undo, close early, delete.
3. Data safety: the v16 to v17 migration on a copy of a realistic database (hundreds of spends, 22 bills, 19 loans, savings commitments); v15 and v16 backups restore on v17; a v17 backup on a v16 build says what happens; a v16 phone and a v17 phone exchanging events do not crash and do not lose a bill or EMI; the inferred kind and loan-type counts are listed in the report so Saba can spot wrong ones. Write nothing to the live Supabase project; list every migration file and say it is not applied.
4. Accessibility like V3.3i: screen reader names and order on every new screen and sheet, text at 200%, tap targets 44 x 44, reduce motion for the curve and the celebrations. Add the new screens to the contrast and text-scale tests.
5. Responsive at 320/411/840: no overflow in any Phase 4 screen; All loans with 40 loans scrolls smoothly; the curve labels do not collide at 320.
6. Performance: the Loans overview with 40 loans and 60 months of history, All loans scroll, Bills with 60 bills, the close-early page with live ticks, on the profile-mode benchmark from V3.1g-fix; report the frame times. If no device is safely available, say so plainly (as in V3.3i), run the desktop figure labelled as such, and never run flutter drive against Saba's phone without --keep-app-running (an uninstall would wipe his data). Fix jank before reporting.
7. Release: version 3.0.0-alpha.4+6 in pubspec, kCoveCurrentAppVersion and the About display together (tool/check_version.dart must pass). Changelog entry (Outcome and Under the Hood): schema v17, bills, subscriptions and loans, the Loans plan and close early, missed payments and reminders, silent celebrations; what still looks v2 (Savings, Time, More, Profile); what waits on later phases (accounts on bills and loans: Phase 5; goals on loan-free: Phase 6). A new product/ROLLOUT_V3_ALPHA4.md for Saba: Back up now on both phones, adb install -r, never uninstall, what to try (check each old bill and loan got the right kind, add a bill and a loan, mark one paid and undo, miss one on purpose, close one early and undo, open Loans and All loans), what still looks v2.
8. Build the release APK and print the install commands; do not install.
9. Report the numbers: files added, tests added, goldens added, check.sh result, frame times.
tool/check.sh exit 0. Commit: release: v3-alpha.4.
````

## What comes next
Phase 5: Accounts and cards (about 6 prompts). It starts after alpha.4 has been lived with for a day or two. Phase 5 adds the "Paid with", "Paid from" and "Goes into" chips that Phases 3 and 4 left out, and the statement check.

## Phase 4 frame list (Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove")
Exports are in `docs/figma-v3/` (1x, 393 wide). Link: `https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=` plus the node id with a dash.
| Frame | Node | PNG | What it is |
|---|---|---|---|
| New monthly bill | 486:16384 | `486-16384-bills-add-new-monthly-bill.png` | Add a monthly bill sheet |
| New subscription | 486:16481 | `486-16481-bills-add-new-subscription.png` | Add a subscription sheet |
| How often | 486:16577 | `486-16577-bills-add-how-often.png` | Repeats picker (every year) |
| New subscription, yearly | 486:16630 | `486-16630-bills-add-new-subscription-yearly.png` | Yearly subscription sheet |
| Bills | 486:16726 | `486-16726-bills.png` | Bills page |
| All bills paid | 486:16830 | `486-16830-bills-celebration-all-paid.png` | Celebration, silent |
| Loans | 486:16857 | `486-16857-loans-open-loan-free.png` | Loans overview |
| All loans | 486:16944 | `486-16944-loans-all-19.png` | All 19 loans, by who |
| All loans, folded | 486:18610 | `486-18610-loans-you-folded.png` | You group folded |
| Wedding loan | 486:18995 | `486-18995-loans-wedding-loan-by-you.png` | Bank loan paid by you |
| iPhone EMI | 486:19145 | `486-19145-loans-iphone-emi-card.png` | Card EMI |
| Car loan | 486:19272 | `486-19272-loans-car-loan-auto-debit.png` | Bank loan, auto-debit |
| Close early | 486:19439 | `486-19439-loans-close-early-3-picked.png` | Pick loans to close |
| Mark 3 as closed | 486:19665 | `486-19665-loans-sheet-mark-3-closed.png` | Confirm sheet |
| After closing 3 | 486:19708 | `486-19708-loans-after-closing-3.png` | Loans after a close |
| Loan closed | 486:21137 | `486-21137-loans-loan-closed-page.png` | Whole-page celebration |
| Did you pay it | 486:21167 | `486-21167-loans-sheet-did-you-pay-it.png` | Mark an EMI paid sheet |
| Wedding loan, missed | 486:21219 | `486-21219-loans-wedding-loan-missed.png` | Loan page with a missed EMI |
| Month, missed EMI on top | 486:21381 | `486-21381-loans-month-missed-emi-on-top.png` | Loans overview with the missed card |
| New loan | 486:21484 | `486-21484-loans-add-1-new-loan.png` | Add a loan, version 1 |
| Due on picker | 486:21617 | `486-21617-loans-add-2-due-on-picker.png` | Day of month picker |
| Car loan just added | 486:21703 | `486-21703-loans-car-loan-just-added.png` | Loans after adding |
| New loan, share of pay | 486:23450 | `486-23450-loans-add-new-loan-share-of-pay.png` | Add a loan, longer version |
| Loan-free | 486:23646 | `486-23646-loans-celebration-loan-free.png` | Whole-page celebration |
Already exported earlier and used here: Money `486-12083-money.png`, Money day one `486-35677-money-day-one.png`, Home month end `486-11744-home-month-end.png`, Home missed a payment `486-11689-home-missed-a-payment.png`.
