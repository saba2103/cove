# Cove v3 — Phase 16 (3.1, Money): prompts for Claude Code

*8 Dec 2026.* Fifth phase of Cove 3.1, after Home (Phase 12), the shared basics (Phase 13), sheets, pop-ups and pickers (Phase 14) and who pays and the view switch (Phase 15). Design source: Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove 5 Dec" (`688:11175`). Change log with the specs: `docs/cove-v2-handoff/06-changes-after-handoff/cove-v2-changes-after-handoff.md` (entries 17, 20, 21, 23, 53, 66 (second half), 69 and 77 are this phase). Plan and decisions: `claude/cove-v3-next-update-plan.md` (in the Cove project).

**Read first, every prompt.** Rules 1 to 11, "Reference values read from Figma", the decisions list and the "Version" section at the top of `product/PROMPTS-V3-PHASE0-1.md` apply to every prompt here, unchanged, with the version scheme of "Version labels" in `product/PROMPTS-V3-PHASE12.md` (alpha until launch). That includes: light only, "home" and never "The Nest", the banned words (overdue, kept except the exact allowed string "Every habit kept.", fixed costs, went out, came in), Space Mono Cove for numbers, the short-form amount rules, the five states per page, toasts with Undo, the privacy rules, and never applying a migration to the live Supabase project. Never push, merge, tag, force-push, deploy or install anything. Never switch branches (stay on `feature/v3-1`). Never run flutter run, flutter drive or any install against Saba's phone.

**Never invent copy.** Every word on screen comes from a frame or from the change log. Where a state has no frame and no words, build it with the nearest words the app already uses, mark it `PROPOSED`, and flag it in the report.

**Screens with no design (Saba's standing request, 3 Dec 2026).** Any screen, sheet, pop-up, state, confirmation, empty state, toast or wording that you build without a Figma frame must be flagged for his review, every time: a `// NO-FRAME: <name>` comment at the widget, a "Built without a design" section in the prompt's report (name, where it opens, what it was built from, what to check), and the release prompt collects them into `build/reports/V3.16_unframed.md` and copies them into `review/unframed-screens/phase16/`. A NO-FRAME screen missing from a report is a bug.

**Where the frames and the prototype are.** Frame ids in the change log (for example `1125:13654`) are from Ancy's own file and do not exist in Saba's. **Match by frame name** through the Figma MCP (file `mElI3UntWaY9jLoFjymoA8`), and write the ids you found into the prompt's report so the next prompt does not search again. Exported images for each change are in `docs/cove-v2-handoff/06-changes-after-handoff/<NN-name>/` (use them when the MCP is not connected). The prototype is `docs/cove-v2-handoff/03-prototype/index.html`; its source has the exact numbers: `src/money.js`, `src/spends.js`, `src/charts.js`, `src/wave1.js`, `wave6.js`, `wave7.js`, `wave9.js`, `wave10.js`, `wave11.js`, `src/style.css`. **Step 0 of every prompt:** if `docs/cove-v2-handoff/06-changes-after-handoff/` is missing, stop and say "the 5 Dec handoff pack is not in docs/cove-v2-handoff". Do not build from memory.

**Open the frames and the prototype directly.** The ids in each prompt are from Saba's file and are listed in the "Frame map" at the bottom of this doc. Every prompt starts with a "Frames" line: read each node with the Figma MCP (`get_design_context` or `get_screenshot`, file key above) before you plan. If the MCP does not answer, use the exported images and say so in the report. A frame marked **not in the file** exists only in the exported images and the change log. Take the prototype's numbers from its code, not from a screenshot.

**This phase runs straight on from Phase 15.** Saba skipped the Phase 15 review; the runner does not pause between V3.15k and V3.16a. Start from the Phase 15 release commit (`release: v3.1-alpha.6`), and read what Phase 15 changed (the view switch, `resolveWhoPaysForViewer`) before building: every figure you touch must follow the view (Together, Saba, Ancy), and every "You" reads through the Phase 15 rule.

## Version
Phase 15 ended at `3.1.0-alpha.6+20`. Phase 16 ends as `3.1.0-alpha.7+21` (display `v3.1-alpha.7`). Schema stays v22 (no prompt here adds a migration; if one turns out to need it, stop and say so).

## Decisions for this phase
Decided by Saba and Ancy on 4 to 8 Dec 2026:
- **Skip this month** (Saba, 8 Dec) on bills and loans: the month does not count now, and the bill or EMI comes back next month. Bills have the frames (entry 21); loans use the same rule (V3.16b).
- **Get loan-free sooner** replaces the Smallest first / Costliest first cards (entry 17): one date, "months sooner", and Pay a bit more says which loan the money goes into (entry 66, second half).
- **New spend asks What was it? first**, then the category from five most-used squares and a More page; Cove guesses the category (entry 20).
- **Not built, by decision 9:** the "Emergency fund (sized for you)" screen (frame `692:33072`, "Sized for you · 6 months", Months covered). The Emergency fund stays an ordinary goal. `Sized for you` strings that already exist in `lib/v3/savings` are left alone.
- Not in this phase: time, file sync, documents, joining, the Phase 15 review.

**PROPOSED by Claude, built as written and flagged; Saba confirms or changes (tracker p16a):**
1. **A skipped bill** is not counted in Left, not in the missed stack or on Home, sends no reminder for that month, and comes back at its next due date. A skipped month shows in a **"Skipped in <Month>"** list at the foot of Bills with Undo (entry 21).
2. **A skipped loan EMI** is not paid: the balance and the paid-EMI count do not change, nothing is counted as missed for the month, the loan-free date moves out by one month, and the EMI comes back at its next due date. A quiet line says so (NO-FRAME). A "Skipped in <Month>" list on Loans with Undo, the same as Bills.
3. **Skip this month on a salary** (frame `692:15076`, "Button/Skip this month" in the Salary view): built as the frame shows it, same rule as bills: that month's pay is not counted and the salary comes back next month.
4. **Cove's category guess** uses, in this order: the category of the last spend with the same name; the category words in the name (`CAT_WORDS` in the prototype); the time of day (entry 20).
5. **The same-spend check** looks six days either side of the date (entry 69).
6. **Search with no results** and **plan over the pay** use the words in their frames; anything the frames do not show is NO-FRAME.

## What Phase 16 builds
1. Bills: Mark as paid and Skip this month, the Skipped list (V3.16a).
2. Loans: Skip this month, the same rule (V3.16b).
3. Loans: Get loan-free sooner, the which-loan line, the zero-months wording (V3.16c).
4. The new spend flow: name first, smart category, More page (V3.16d).
5. Savings: Bring in "Where you stand", Edit SIP and one-time, New saving kind, All history, Goal reached (V3.16e).
6. Income: Unplanned, plan over the pay, expected income, Money on the way (V3.16f).
7. Accounts and cards: add, edit, link EMIs, Stop tracking and the Stopped list (V3.16g).
8. Card tops and the one label style, category budget track, Goal ring, Holding growth line (V3.16h).
9. Interest saved on Close early, the Reports Spent card, search with no results, over-budget spends (V3.16i).
10. Hardening and the release `3.1.0-alpha.7` (V3.16j, V3.16k).

## What exists today (read before you plan)
- **Skip is in the data layer already.** `skipCommitmentMonth` in `lib/v3/commitments/commitment_data.dart` (around line 3178) writes a `'skipped'` row in `LocalCommitmentPayments` and moves `nextBillingDate` on without bumping `paidInstallments`; its result has an undo. `CommitmentMonthPaymentState.skipped` and `isSkipped` exist, and `bills_maths.dart` (around line 616) already counts a skipped month as not unpaid. **Nothing calls it from a bill or a loan**: the bill item sheet (`lib/v3/bills/v3_bill_item_sheet.dart`, around line 534) shows Close where Skip this month goes ("not in Phase 14"). "Skip this month" exists today only for savings (`lib/v3/savings/v3_did_you_put_it_in_sheet.dart`, `v3_savings_page_sections.dart`) and on Home's missed stack (`lib/v3/home/widgets/missed_stack.dart`, around lines 987 and 1096, bills show Mark as paid only).
- **Loans plan:** `lib/v3/loans/v3_loans_page.dart` has the "Your plan" block with the Smallest first / Costliest first cards (around lines 1483 to 1535), the "17 months sooner" and "Pay a bit more" chips come from `lib/v3/commitments/loans_maths.dart`. "Close early" is `lib/v3/loans/v3_close_early_page.dart`; there is no "Interest you skip" with rates yet.
- **New spend:** `lib/v3/add/v3_add_spend_step1_sheet.dart` (573 lines) and `v3_add_spend_step2_sheet.dart` (1004 lines), plus `v3_same_spend_sheet.dart`, `v3_add_again_spend_sheet.dart`, `v3_spend_note_sheet.dart`, `v3_spend_when_picker_sheet.dart`. Today step 1 is amount first.
- **Income:** `lib/v3/income/` (`v3_income_page.dart`, `income_data.dart`, `v3_give_it_a_job_sheet.dart`, `v3_income_sheets.dart`). "No job yet" and "Give it a job" exist (16 files); "Unplanned" is used on Home (`lib/v3/home/v3_home_data.dart`, `home_headline.dart`).
- **Not in the app yet** (grep `lib/v3`, 8 Dec): "OVER BY", "Skip a SIP", "Trim the budget", "Track it again", "INTEREST YOU SKIP", "WHAT WAS IT", "Picked from", "Get loan-free sooner", "Skipped in", "Money on the way", "How do you get paid", "Expected on", "Nothing matches". Check each again before you build it, and keep what already exists.
- **Savings** already has "All history", "Raise the goal", "GOAL REACHED" and the Who put it in views (Phase 15 added per-holding who-put-in and Bring in's who).

---

## V3.16a — Bills: Mark as paid, Skip this month, and the Skipped list

````
Do prompt V3.16a from product/PROMPTS-V3-PHASE16.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · Spends · Bills" 692:19967, "Bill · Edit (Cook)" 692:20082, "Bill · Laundry (missed, Mon 26 Oct)" 692:20199 (`Button/Skip this month` 692:20351, `Top row · edit and close` 692:20353), "Edit bill with Buys time (Cook)" 692:33189, "Bills · Celebration · All bills paid" 692:20402, "Stop this bill" pop-up 692:20359. Prototype: `#today`, Money › Bills, tap a bill; code in `src/money.js` and wave9.js (`ACT.skipBill`, the skipped list). Exported: 21-bill-view-only/.

Step 0. Look first (rule 9): the frames and the folder above. Read first: entry 21 of the change log; `lib/v3/bills/v3_bill_item_sheet.dart` (the Close button around line 534), `v3_bills_page.dart`, `bill_sheet_helpers.dart` (`markBillPaidWithToast`), `lib/v3/commitments/commitment_data.dart` (`skipCommitmentMonth` around line 3178, `CommitmentMutationResult`, undo), `bills_maths.dart` (around lines 616 and 1235: what counts as unpaid and as left), `commitment_reminders.dart`, `lib/v3/home/v3_home_missed_stack_data.dart` and `home/widgets/missed_stack.dart` (around lines 987 and 1096). Say in 12 to 16 lines your plan, before writing code.

Why (Saba, 8 Dec; Ancy's entry 21): a bill sheet is view only, with an Edit pencil top right; it needs Mark as paid and Skip this month, and a month you skip must not count now and must come back next month.

1. **The bill sheet (view only):** the Edit pencil sits top right (Phase 14 already moved it); the bottom pair is **Mark as paid** (burnt, as today) and **Skip this month** (white) where Close is now. Close stays as the sheet's close, and as the only button for a bill that is already paid or skipped. A subscription sheet gets the same pair where it already shows Mark as paid.
2. **Skip this month** calls `skipCommitmentMonth` for that due date (a missed month too: the Laundry frame shows the button on a missed bill). Toast with Undo (words from the frame or the nearest the app uses for savings: "Skipped <name> for <Month>" PROPOSED), and Undo reverses the row and the next due date as the method already says. No confirm pop-up (it is undoable).
3. **A skipped month is not counted.** It is not in Left (Bills' "Left in <Month>" card, Money's Bills left, Home's bills card), not in the missed stack or Home's missed cards, not in the month's "paid" or "still to pay" counts, and it sends no reminder; the next due date moves on as the data method does. Skipped is not "missed" and not "paid": it adds to neither. Check each place that sums bills for the month through `isUnpaid` or `resolution.isSkipped` and fix those that do not.
4. **"Skipped in <Month>"** (entry 21, frame `692:19967`'s foot if present; otherwise NO-FRAME): a list at the foot of the Bills page, one row per skipped bill for the month shown (name, amount, who pays as the page already shows it), each with **Undo**. Hidden when nothing is skipped. It follows the view switch (Phase 15) and the month menu.
5. **Missed stack and Home:** a missed bill gets Mark as paid and **Skip this month** (the stack already has the label for savings; reuse it), with the same rule and toast.
6. **Both phones agree:** a skip made on one phone appears on the other as skipped (the payment row already syncs; add a test that the receiving side shows the same Left and the same Skipped list).
7. Accessibility, 200 percent on 320 x 568, no colour-only meaning: the Skip button's semantic label names the bill and the month.
8. Tests: skip a bill this month → Left drops by its amount, the missed stack and Home no longer show it, the next due date is a month later, no reminder is scheduled for the skipped date; Undo restores all of it; skipping a missed bill; skipping a subscription; the Skipped list shows and hides; a skip in Saba's view and in Together; the legacy bill with no payments rows. Goldens: the bill sheet (due, missed, paid), Bills with a Skipped list, at 393 and 320.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): bills Mark as paid and Skip this month.
````

## V3.16b — Loans: Skip this month

````
Do prompt V3.16b from product/PROMPTS-V3-PHASE16.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Loans · 9 Wedding loan, missed (Mon 26 Oct) · sheet" 692:25270, "Loans · Wedding loan (by you, Wed 21 Oct) · sheet" 692:22609, "iPhone EMI (card EMI) · sheet" 692:22860, "6 Car loan (auto-debit) · sheet" 692:23088, "Loans · 7 Month · missed EMI on top (Mon 26 Oct)" 692:25533, "Loans · 8 Sheet · Did you pay it" 692:25218. None of these carries a Skip this month button (the Skip frames are for bills); build the loan one from V3.16a's bill sheet and flag it NO-FRAME. Prototype: the bill skip in `src/money.js`; there is no loan skip in the prototype.

Step 0. Look first (rule 9): the frames above and V3.16a's report (it has the skip words, toast and list). Read first: `lib/v3/loans/v3_loan_detail_sheets.dart`, `v3_loan_view.dart`, `v3_loans_page.dart`, `loan_page_helpers.dart`, `loan_row_sub_line.dart`, `lib/v3/commitments/loans_maths.dart` (paid EMIs, left to pay, the loan-free date), `commitment_data.dart` (`skipCommitmentMonth`, how an EMI is marked paid and how `paidInstallments` moves), the missed-EMI card on Loans and Home. Say in 12 to 16 lines your plan, before writing code.

Why (Saba, 8 Dec): the same Skip this month for loans: the month does not count now and comes back next time.

1. **The loan sheet** gets **Skip this month** next to Mark as paid, in the same place and the same way as V3.16a's bill sheet (view only; Edit pencil top right). A card EMI gets it too. An auto-debit loan whose EMI the app marks itself does not show it for a month already marked paid.
2. **The rule (PROPOSED, flag it):** a skipped EMI is not paid and not missed for that month. The balance, the paid-EMI count and "left to pay" do not change; the month is out of the month's due and missed totals and the Missed card; the loan-free date (and each loan's last-EMI date) moves out by one month; the EMI comes back at the next due date. Use `skipCommitmentMonth` as it stands: it does not bump `paidInstallments`; check that the loans maths reads that as "one month later", and fix it where it does not.
3. **A quiet line** under the sheet's amount while the month is skipped: "Skipped for <Month>. The last EMI moves out a month." (PROPOSED, NO-FRAME), and a **"Skipped in <Month>"** list at the foot of Loans, the same as the bills list (V3.16a), with Undo. Toast with Undo on skip.
4. **Missed card and Home:** a missed EMI gets Skip this month beside Did you pay it, with the same rule and toast.
5. Cards, charts and totals follow: Loans' Left to pay, the going-down chart and the loan-free label (Money's "Loan-free in") read the moved date; Phase 15's per-person views follow (a person's loan-free date uses their EMIs, skipped ones moved out).
6. Accessibility, 200 percent on 320 x 568, no colour-only meaning.
7. Tests: skip a bank loan EMI → no change to balance or paid count, this month's due and missed totals drop, loan-free date moves out one month, Undo restores; a card EMI; a missed EMI; the last EMI of a loan (skipping it moves the end by a month); two loans, one skipped; a person's view; both phones show the same skipped state. Goldens: the loan sheet (due, skipped), Loans with a Skipped list, at 393 and 320.
Compare after (rule 10): against the nearest frame (the loan sheets above); list the NO-FRAME parts.
tool/check.sh exit 0. Commit: feat(v3): loans Skip this month.
````

## V3.16c — Loans: Get loan-free sooner, the which-loan line

````
Do prompt V3.16c from product/PROMPTS-V3-PHASE16.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · Loans · 2 Loan-free" 692:20429, "Loans · Pay a bit more, +₹5K picked (which loan it goes into)" 692:20528, "Loans · 7 Month · missed EMI on top" 692:25533 (its `Pay a bit more` 692:25595). Prototype: `#today`, Loans; code in `src/charts.js` (`payoffLine2`, the loan-free label), `src/money.js` and wave11.js (the plan block). Exported: 17-get-loan-free-sooner/ and the 66 folder.

Step 0. Look first (rule 9): the frames and the folders above. Read first: entries 17 and 66 (second half) of the change log; `lib/v3/loans/v3_loans_page.dart` (the "Your plan" block around lines 60 to 80 and 1480 to 1540), `lib/v3/commitments/loans_maths.dart` (the plan, snowball and extra-payment maths, `plan.canUseCostliestFirst`), the loan providers. Say in 12 to 16 lines your plan, before writing code.

Why (Ancy, entries 17 and 66): the plan block was two cards (Smallest first, Costliest first) and a "17 months sooner" line; it should say the one thing that matters, the date you are loan-free, and which loan the extra money goes into.

1. **Rename and rebuild the block** as **"Get loan-free sooner"**: the date if each finished EMI rolls into the next loan ("Loan-free by <Mon ’YY>"), the green "N months sooner" than paying each loan alone, and one sub-line. The **Smallest first / Costliest first cards go**. The order is the one the old Smallest first used (least left first); do not delete `canUseCostliestFirst` maths that other code reads, only the cards.
2. **Pay a bit more** is a row of chips: **No extra, +₹2K, +₹5K, +₹10K** (a month), updating the date and the "sooner" line live. The picked chip says which loan the money goes into, in the frame's words: "Put it into <Loan> first, the least left (₹5,200). It ends in 1 month instead of 4, then its EMI rolls into the next." The loan named, the amount left, and the months before and after are real, from the maths.
3. **Zero months sooner:** when an extra does not move the date, say it in the frame's words: "+₹5K a month: the last EMI still lands in <Mon ’YY>." Never "0 months sooner".
4. The missed-EMI page shows the same Pay a bit more under the Missed card (frame 692:25533).
5. Follows the view switch (Phase 15): in a person's view the plan is that person's EMIs; V3.16b's skipped EMIs are read as moved out a month.
6. Accessibility, 200 percent on 320 x 568, no colour-only meaning (the green "sooner" also says the number).
7. Tests: the date with no extra, with each chip; the loan named is the one with least left; the sentence with months before and after; the zero-months case; one loan only (no rolling, say so with the nearest words, NO-FRAME); no loans (the block is gone); a person's view; a skipped EMI. Goldens: Loans with no extra and with +₹5K picked, at 393 and 320.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): Get loan-free sooner and the which-loan line.
````

## V3.16d — New spend: name first, smart category, More page

````
Do prompt V3.16d from product/PROMPTS-V3-PHASE16.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · Add · Spend · 1 How much" 692:18504 (`Categories · your 5 most used, then More` 692:18531, `Chip/More` 692:18549), "2 Whose and how" 692:18587, "2a When picker" 692:18643, "2b Note" 692:18729, "1b More: every category" 692:19155, "Add again (Namdhari’s)" 692:18876, "Same spend · 1 Ready to save" 692:19314, "Same spend · 2 Added already?" 692:19369, "Spends · Same spend · 3 Not added" 692:19395, "takes you over budget" 692:17093, "takes Eating out over its budget" 692:17156, "Confirm · Discard this" pop-up 692:19283, "A big spend, a small pause" 692:18941. Prototype: `#today`, Add › Spend; code in `src/spends.js` (the add sheet, `CAT_WORDS`, the guess, `ACT.spCat`, `spMore`). Exported: 20-new-spend/.

Step 0. Look first (rule 9): the frames and the folder above. Read first: entry 20 and entry 69 (same-spend check) of the change log; `lib/v3/add/v3_add_spend_step1_sheet.dart`, `v3_add_spend_step2_sheet.dart`, `v3_same_spend_sheet.dart`, `v3_add_again_spend_sheet.dart`, `v3_spend_note_sheet.dart`, `v3_spend_when_picker_sheet.dart`, `v3_add_sheet_frame.dart`; the spend data and category providers in `lib/v3/spends/` (most-used categories, category budgets, last spend by name). Say in 12 to 16 lines your plan, before writing code.

Why (Ancy, entry 20): people type what they bought before they know the category; Cove should guess it, and the most used five categories should be one tap.

1. **Step 1 leads with "WHAT WAS IT?"**: a name field first (keyboard up), then the amount, then **CATEGORY**: a 3 x 2 grid of the five most-used categories plus **More**. Numbers use the 50-high keys of the frame.
2. **Cove guesses the category** as the name is typed, in this order (PROPOSED order from entry 20, flagged): the category of the last spend with the same name; the category words in the name (the prototype's `CAT_WORDS`); the time of day (a morning spend leans to the usual morning category). The guess is shown as a picked square; one tap changes it. Nothing is saved without Save spend.
3. **More** opens the "1b More: every category" page: every category two wide, each with its count this month and a **+ New** square at the end that opens the existing New category pop-up. Picking returns to step 1 with the category set.
4. **Step 2 ("Whose and how")** leads with the name as the title; the Note row shows the real note, not a placeholder; the When picker and Note sheet are as the frames show (Phase 14 already made them pop-ups: keep them).
5. **The same-spend check** (entry 69) looks six days either side of the date and the same amount and name; the three Same spend frames show the three outcomes; keep their words.
6. **Over budget:** the two "takes you over budget" frames: check whether they already exist in the app (a pause before saving); if not, build them from the frames. A big spend, a small pause (692:18941) likewise.
7. Add again (Namdhari’s) keeps its frame: name, amount and category pre-filled, one tap to save.
8. Leaving with an amount typed asks "Discard this" (frame 692:19283); it already exists from Phase 14, keep it.
9. Accessibility, 200 percent on 320 x 568, no colour-only meaning: the guessed category is announced ("Category, <name>, suggested").
10. Tests: the order of the five most-used; each step of the guess (previous name, words, time of day, none); More counts; + New; the same-spend window of six days (day 6 matches, day 7 does not); over-budget paths; discard. Goldens: step 1 (empty, typed with a guess), More, step 2, at 393 and 320.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): new spend asks what it was first.
````

## V3.16e — Savings: Bring in, Edit SIP and one-time, New saving kind, All history, Goal reached

````
Do prompt V3.16e from product/PROMPTS-V3-PHASE16.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Savings · Bring in · 3 Where you stand" 692:32263, "Bring in · 1 Pick what you have" 692:32110, "2 One kind (Mutual funds)" 692:32156, "Savings · Edit SIP (Emergency fund)" 692:32904, "Edit one-time saving (Diwali bonus)" 692:32984, "New saving kind · pop-up" 692:33044 (`Button/Add kind` 692:33070), "All history" 692:33117, "After a goal is reached (quiet top card)" 692:33158 (`Card · Goal reached` 692:33167, `Button/Close goal` 692:33179, `Button/Raise the goal` 692:33177), "Celebration · Goal reached" 692:32462, "Savings · Add · SIP" 692:31781, "Add · One-time" 692:31922. Do not build 692:33072 ("Emergency fund (sized for you)"; decision 9). Prototype: Savings in `src/money.js` and wave9.js; Exported: 23-bring-in-where-you-stand/ and the 53 folder.

Step 0. Look first (rule 9): the frames and the folders above. Read first: entries 23 and 53 of the change log; `lib/v3/savings/` (`v3_saving_sheets.dart`, `saving_sheet_helpers.dart`, `v3_savings_page_sections.dart`, `v3_goal_view.dart`, and the Bring in pages from Phase 15). Say in 12 to 16 lines your plan, before writing code, with a table: each frame above → already built / differs / missing.

Why (Ancy, entries 23 and 53): the Savings screens that were never drawn are drawn now; build only what the table says is missing or different.

1. **Bring in › Where you stand** (entry 23): "Now" hero on the left in mono 40, "You put in" on the right in mono 20, the two bottoms aligned (the frame's own measures). Phase 15's who-put-in is kept (the right column follows the person: in Together it reads as the pair's, as Phase 15 built it).
2. **Edit SIP** and **Edit one-time saving**: the frames' fields, goal chips (No goal, a goal, + New goal) and Stop the SIP (its confirm pop-up exists from Phase 14). A stopped SIP reads "SIP · STOPPED" (exists).
3. **New saving kind** pop-up (a custom kind, "Add kind"): build if missing; the new kind shows in the kind chips of Add SIP and Add one-time.
4. **All history**: check against the frame; fix what differs (rows, month grouping, the view switch follows Phase 15).
5. **Goal reached, quiet top card:** after a goal is reached the card says so with **Close goal** and **Raise the goal** (words from the frame); check the celebration frames still match.
6. Everything follows the view switch; Skip this month on a missed saving is unchanged.
7. Accessibility, 200 percent on 320 x 568, no colour-only meaning.
8. Tests: one per screen built or changed; the custom kind persists and reaches the chips; All history grouping; the goal-reached card appears once and goes after Close or Raise. Goldens: each built or changed screen, at 393 and 320.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): savings screens from the Dec frames.
````

## V3.16f — Income: Unplanned, plan over the pay, expected income, Money on the way

````
Do prompt V3.16f from product/PROMPTS-V3-PHASE16.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · Income" 692:14603 (`Card · Unplanned in October` 692:14620, `btn · Change budget` 692:14628), "Income · Salary (view, Edit opens Edit salary)" 692:14909 (`Button/Skip this month` 692:15076, `Button/Edit (pencil)` 692:15079), "Income · Add income · Every month (salary)" 692:14027, "One-time (freelance)" 692:14129, "One-time, expected (it varies)" 692:15084 (`Chip/Expected (picked)` 692:15151, `Group/EXPECTED ON` 692:15154), "How do you get paid? · pop-up" 692:15205, "Money on the way (expected, not counted yet)" 692:15224, "Edit salary (You, Studio Nine)" 692:14232, "Edit salary, a raise" 692:14744, "Edit a one-time income (Logo for Ria’s café)" 692:14862, "Payday, give it a job (Sun 1 Nov)" 692:14346, "Give it a job · plan over the pay" 692:32535 (`Card · Over by ₹12,000` 692:32570, `Button/Skip a SIP` 692:32580, `Button/Trim the budget` 692:32582), "Money" 692:13559. Prototype: `#today`, Money › Income; code in `src/money.js` (income, `payPlan`, `expected`), wave9.js. Exported: 53-developer-batch-3-money/, 69 and 77 folders.

Step 0. Look first (rule 9): the frames and the folders above. Read first: entries 53, 69 and 77 of the change log; `lib/v3/income/` (`v3_income_page.dart`, `v3_income_sheets.dart`, `v3_income_item_sheet.dart`, `income_data.dart`, `v3_give_it_a_job_sheet.dart`, `v3_income_pickers.dart`), `lib/v3/money/` (`money_providers.dart`, the Where the pay goes block), `lib/v3/home/home_headline_copy.dart` ("Plan it"). Say in 12 to 16 lines your plan, before writing code, with the table: each frame → already built / differs / missing.

Why (Ancy, entries 53, 69, 77): income that is expected but not here yet; an Unplanned card that leads Income and is not repeated on Money; and the case where the plan is more than the pay.

1. **The Income page leads with "Unplanned in <Month>"** (frame 692:14603): the amount not yet given a job and **Change budget**; **Money does not repeat that card** (entry 77: Money and Income share one answer, the card lives on Income, Money keeps its row and opens Income). The wording on Home and in Reports: "Unplanned" and "Plan it" as in entry 69 (grep every place the old "No job yet" shows and move it to the frames' words where the frames show Unplanned; keep "Give it a job" where the frames keep it).
2. **How do you get paid?** pop-up (frame 692:15205): Fixed salary / It varies; **One-time, expected** adds the **EXPECTED ON** date group and the Expected chip; the income saves as expected, not counted yet.
3. **Money on the way** (692:15224): the card/section that lists expected income not counted yet, with its date; it joins the month's income on that date or when marked received (the existing mark-received path if there is one; if not, a "Got it" action in the words the app already uses, NO-FRAME).
4. **Plan over the pay** (692:32535): when savings + loans + bills + spend budget > pay, the plan shows the card "Over by ₹12,000" (the amount is real, from the maths) with **Skip a SIP** and **Trim the budget**. Skip a SIP opens a pick of this month's SIPs and skips the one picked for this month only (use the savings put-in skip, as "Skip this month" does today); Trim the budget opens Budget setup. Both toast with Undo.
5. **Skip this month on a salary** (frame 692:15076): built as the frame shows, same rule as V3.16a's bills (PROPOSED, flagged): the month's pay is not counted and the salary comes back next month; a "Skipped in <Month>" row on Income with Undo.
6. **Category chips** on Add income: Salary, Freelance, … as the frames (Salary chip exists; check the rest).
7. Follows the view switch (Phase 15). Accessibility, 200 percent on 320 x 568, no colour-only meaning (Over by also says the amount).
8. Tests: Unplanned amount; expected income not counted until its date or marked received; the Over by case and each action; a skipped salary month; one test per frame built; both views. Goldens: Income (normal, over the pay, with Money on the way), Add income (expected), the pop-up, at 393 and 320.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): income expected, unplanned and plan over the pay.
````

## V3.16g — Accounts and cards: add, edit, link EMIs, Stop tracking, Stopped

````
Do prompt V3.16g from product/PROMPTS-V3-PHASE16.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "More · Add a card" 692:32584 (`Button/Add card` 692:32629), "Link EMIs to this card? · pop-up" 692:32631, "Add an account" 692:32663 (`Chip · Savings` 692:32692, `Chip · Salary` 692:32694, `Button/Add account` 692:32713), "Edit card (HDFC Regalia)" 692:32715 (`Link · Delete this card` 692:32764), "Edit account (SBI ••4410)" 692:32767 (`Link · Stop tracking this account` 692:32823, `Link · Delete this account` 692:32826), "Confirm · Stop tracking this account? · pop-up" 692:32829, "Accounts and cards, with Stopped at the foot" 692:32843, "Stopped account (read only)" 692:32876, "Accounts and cards" 692:44630. Prototype: `#today`, More › Accounts; code in `src/money.js` (accounts, cards, `ACT.stopAcct`). Exported: 53-developer-batch-3-money/, 79-accounts-header/.

Step 0. Look first (rule 9): the frames and the folders above. Read first: entry 53 of the change log; `lib/v3/accounts/` (`account_maths.dart` ("Link 2 EMIs"), `v3_account_pickers.dart`, the Accounts page and its add and edit sheets), `lib/v3/more/`. Say in 10 to 14 lines your plan, before writing code, with the table: each frame → already built / differs / missing.

Why (Ancy, entry 53): the Accounts screens that were not drawn are drawn now.

1. **Add a card / Add an account:** the fields and chips of the frames (an account's kind chips such as Savings and Salary; a card's last four digits, never the full number: no field for it; privacy rules apply). **Link EMIs to this card?** (the pop-up, exists in part: "Link 2 EMIs"): check its words against the frame.
2. **Edit card / Edit account:** the frames' fields; Delete this card / Delete this account (confirm pop-ups exist from Phase 14; keep them).
3. **Stop tracking this account** (accounts only): confirm pop-up (frame 692:32829), then the account moves to a **Stopped** section at the foot of Accounts and cards, and its **Track it again** returns it. A stopped account is **read only** (frame 692:32876): its history stays, nothing new can be added to it, it is not offered in pickers (the Pays-from and Add account chips skip it), and its past spends and bills keep showing it by name.
4. **No data is lost.** Stop tracking is not delete: grep every reader that lists accounts (Add spend, Add bill, Add loan, Income, Savings) and make it skip stopped accounts for new items only; a bill or loan already using a stopped account keeps showing it.
5. Follows the view switch (Phase 15). Accessibility, 200 percent on 320 x 568, no colour-only meaning.
6. Tests: stop and track again; a stopped account is out of every picker and still shown on old items; read only; Link EMIs sets the loans' card; no field accepts more than four digits of a card number. Goldens: each screen built or changed, at 393 and 320.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): accounts and cards screens and Stop tracking.
````

## V3.16h — Card tops, one label style, category budget track, Goal ring, Holding growth

````
Do prompt V3.16h from product/PROMPTS-V3-PHASE16.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): Bills "Cove · Spends · Bills" 692:19967 (`Card · Left in October` 692:19994), Income 692:14603 (`Card · Unplanned in October` 692:14620), Money 692:13559, "Spends · Category · Eating out (over its budget) · sheet" 692:16264 (`Budget track · hairlines (spent, left, over)` 692:16444, `Button/Edit budget` 692:16530), "Spends · Budget setup (October)" 692:16983, Savings "1 Goals tab" 692:28297, "Goal · 1 On track" 692:28704, "Holding · Mutual funds · sheet" 692:30542. Prototype: `src/money.js`, `src/charts.js` (the goal ring, the holding growth line), `src/style.css` (the label classes). Exported: 77-money-polish/.

Step 0. Look first (rule 9): the frames and the folder above. Read first: entry 77 of the change log, all of it; `lib/v3/bills/v3_bills_page.dart`, `lib/v3/income/v3_income_page.dart`, `lib/v3/money/`, `lib/v3/spends/v3_spend_category_sheet.dart`, `lib/v3/savings/v3_goal_view.dart` and `v3_savings_page_sections.dart`, the Holding sheet, and the label text styles in `lib/v3/theme/` (find the small-caps label styles in use). Say in 12 to 16 lines your plan, before writing code, with the table: each point of entry 77 → already built / differs / missing.

Why (Ancy, entry 77): a polish pass on the Money screens so cards and labels read the same everywhere.

1. **Card tops** on Bills and Income as the frames show (the "Left in <Month>" card on Bills, "Unplanned in <Month>" on Income; V3.16f owns Income's content, this prompt owns the card's shape and spacing).
2. **One label style:** all small-caps labels on these pages use the one style, with an **11 px floor** (nothing smaller, at 200 percent text too). Grep `lib/v3` for label styles under 11 and fix those on the Money, Bills, Income, Loans, Savings and Spends pages; list what you changed.
3. **Category budget track and card** (frame 692:16444): the hairline track with spent, left and over; **Edit budget** opens Budget setup; the card's words from the frame.
4. **Goal ring** on the goal sheet and cards as the frame shows (progress, the reached state).
5. **Holding growth line:** the Holding sheet shows the growth line from put-in to worth now (the prototype's `charts.js`); an empty or one-point holding shows no line and says nothing.
6. Follows the view switch. Accessibility, 200 percent on 320 x 568, no colour-only meaning (the over part of the track is also named in words).
7. Tests: the label style has one definition and the floor holds in a test that scans the styles used on these pages; the budget track at under, at and over; the ring at 0, part and 100 percent; the growth line at 0, 1 and many points. Goldens: each changed screen, at 393 and 320.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): money cards, one label style and charts from the Dec frames.
````

## V3.16i — Close early interest, Reports Spent card, search with no results

````
Do prompt V3.16i from product/PROMPTS-V3-PHASE16.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): Loans "11 Close early (3 picked)" 692:23488 (`Card · if you close 3` 692:23497, `Stat/OVER THE NEXT YEAR` 692:23503, `Interest you skip` 692:23509), "12 Sheet · Mark 3 as closed" 692:23716, "13 Loans · after closing 3" 692:23759, "Loan closed (a whole page)" 692:25188 (`card · Put it on the next loan` 692:25199), "Loans · 10 Loans (all 19)" 692:20558; Reports "Spends · October report (opens once, Sun 1 Nov)" 692:17405 (`Card · Spent in October (over budget)` 692:17722), "September report" 692:17816 (`Card · Spent in September` 692:18133); "Spends · Search, no results" 692:32509 (`Button/Clear search and filters` 692:32532), "Search ("auto")" 692:16845, "Filter spends (from search)" 692:16900. Prototype: `src/money.js` (close early, `interestSkipped`), `src/spends.js` (reports, search), `src/charts.js`. Exported: 69-wording-and-reports/, 77-money-polish/, 53 folder.

Step 0. Look first (rule 9): the frames and the folders above. Read first: entries 53, 69 and 77 of the change log; `lib/v3/loans/v3_close_early_page.dart`, `v3_mark_loans_closed_sheet.dart`, `loans_maths.dart` (rates and interest, if stored: say where each loan's rate lives; if a loan has no rate, say what the page shows), the Reports pages and cards in `lib/v3/spends/` (find the October report and the Spent card), `v3_spends_page.dart` (search and filters). Say in 12 to 16 lines your plan, before writing code, with the table: each frame → already built / differs / missing.

Why (Ancy, entries 53, 69, 77): closing early should say how much interest you skip; the reports use the same Spent card as the Spends page; searching for nothing should say so.

1. **Close early:** the picked loans' card says "if you close <N>"; the stat **OVER THE NEXT YEAR** and **Interest you skip** use each loan's own rate (entry 77: "with rates"), computed from the real balance, rate and months left. A loan with no rate stored contributes nothing and the card says so with the app's nearest words (NO-FRAME); never an invented rate. Closing three then offers "Put it on the next loan" (frame 692:25199) which opens Get loan-free sooner's logic (V3.16c) for the date; the loan-free date is **said once** on the page (entry 69), not repeated in two places.
2. **Reports:** the report's spend block uses the **new Spent card** of the Spends page (heading, the spent-vs-budget block, over budget) so a report and the page agree for the same month; the "Spent in <Month>" card as the frames show; the Money date, Over budget and "For <Month>" cards stay as they are.
3. **Search with no results** (frame 692:32509): the empty result says so in the frame's words, with **Clear search and filters**; check the Filter spends sheet's chips against frame 692:16900.
4. Follows the view switch. Accessibility, 200 percent on 320 x 568, no colour-only meaning.
5. Tests: interest skipped for a fixture of three loans with different rates and months left (state the formula in the test); a loan with no rate; the loan-free date appears once; the report's Spent card equals the page's for the same data; search no results and clear. Goldens: Close early (3 picked), the October report top, search with no results, at 393 and 320.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): close early interest, report spent card and empty search.
````

## V3.16j — Phase 16 hardening

````
Do prompt V3.16j from product/PROMPTS-V3-PHASE16.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames: none.

No Figma for this prompt. Do not push, merge, tag, force-push, deploy or install anything. Do not switch branches. Do not apply any migration to the live Supabase project.

1. **Skip, end to end:** a bill, a subscription, a loan EMI, a savings put-in and a salary each skipped for this month and for a past month, then undone: Left, the missed stack, Home, Money, reminders, the loan-free date and every total return exactly to where they were; a skip made on one phone shows on the other (use two viewer ids); a skipped item comes back at its next due date and not before.
2. **The view switch:** each screen changed in this phase in Together, in Saba's view and in Ancy's view: the totals add up (Saba + Ancy = Together) for Bills left, Loans left to pay, Income, Unplanned; the loan-free date is each person's own.
3. **Where each frame was matched:** a table in `build/reports/V3.16j_frames.md`: every frame in the Frame map below → built in which prompt, a screenshot at 393 in `build/compare/V3.16j/`, and any difference left.
4. **Mine / hers again** (Phase 15's fix): open a bill, a loan, a saving and an income saved by each person, and a stopped account, and confirm each reads as the right person on both viewers.
5. Tone and privacy: grep tests that no new string contains "overdue", "kept" (except the exact allowed string), "fixed costs", "went out", "came in" or "The Nest"; that every new string is from a frame, the change log, or flagged PROPOSED (list them in `build/reports/V3.16j_wording.md`, "Ancy confirms wording"); that no name, amount, loan rate, balance, card digit or income reaches a log, analytics event or crash report from anything new; that no field takes a full card number.
6. Data safety: a copy of a realistic v22 database upgrades with nothing lost (this phase adds no migration; say so and prove it with the schema version); every figure on Home, Money, Spends, Bills, Loans, Savings and Accounts in Together is identical before and after for the same data, except where the change log says it changes (Unplanned, the loan-free date, skipped months: list each in the report).
7. Performance: the new spend step 1 with a long history (the category guess must not scan the whole table on each key: index or cache by name), Bills with a Skipped list, Loans with 19 loans and Get loan-free sooner's live chips, on the V3.1g-fix benchmark; report frame times (desktop, labelled as such, unless a device is safely available; never run flutter drive against Saba's phone without --keep-app-running).
8. Run the whole test suite and fix what is red. Run the v2 tests: with the v3 flag off, v2 is untouched.
tool/check.sh exit 0. Commit: test(v3): phase 16 hardening.
````

## V3.16k — Phase 16 release: 3.1.0-alpha.7

````
Do prompt V3.16k from product/PROMPTS-V3-PHASE16.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames: none.

No Figma for this prompt. Do not push, merge, tag, force-push, deploy or install anything. Do not switch branches.

1. Run the whole test suite and tool/check.sh. Fix what is red. Run the v2 tests with the v3 flag off.
2. A real-data check: open a copy of a v22 database with real v2 and v3 data and confirm nothing is lost; with real data open Bills, Loans, Income, Savings, Accounts and Spends in Together, in Saba's view and in Ancy's; skip a bill and a loan EMI and undo both; add a spend with a guessed category; open Get loan-free sooner with each chip; stop tracking an account and track it again; confirm the totals above each list still add up.
3. Release: version `3.1.0-alpha.7+21` in pubspec, `kCoveCurrentAppVersion` set to `3.1.0-alpha.7` and the About display (`v3.1-alpha.7 (21)`) together; tool/check_version.dart must pass (say what the About row reads). Re-record only the golden tests that print the version, as in V3.12r. Schema stays v22 (no migration; say so). Changelog entry "Cove 3.1.0-alpha.7" (Outcome and Under the Hood): Skip this month on bills and loans (and a salary), with a Skipped list and Undo; Get loan-free sooner with the loan the extra money goes into; a new spend that asks what it was first and guesses the category; Bring in, Edit SIP, New saving kind and All history from the new frames; Unplanned, expected income, Money on the way and the plan over the pay; Accounts and cards (add, edit, Stop tracking, Stopped); interest you skip on Close early; one label style on the Money pages; search with no results; what still waits for the rest of 3.1 (time, file sync, documents, joining and the release).
4. A new product/ROLLOUT_V3_1_ALPHA7.md for Saba: Back up now on both phones; adb install -r (never uninstall; Ancy's phone needs at least 1 GB free outside Cove); the label goes from v3.1-alpha.6 (20) to v3.1-alpha.7 (21); what to try (skip a bill and a loan EMI and undo; the Skipped lists; Loans › Get loan-free sooner and the chips; add a spend and type "milk", "petrol", "Toit"; More; Income › Unplanned, add an expected income, Money on the way; make a plan bigger than the pay; Savings › Bring in; More › Accounts › stop tracking an account; Close early with three loans); what still looks the old way (time, file sync, documents, joining and sign-up). Any migration or function (expected: none). The Git part: check with git which of alpha.1 to alpha.6 are merged and tagged (alpha.6 may be missing: the Phase 15 review was skipped, so say if the alpha.6 Git step was not done and give it first); merge `feature/v3-1` at this commit (fast-forward only), push, and tag alpha.7 on its release commit (`git log --grep "release: v3.1-alpha"`); say which steps cannot be undone (the push and the tag). Because test/v3/failures/ files are often modified, give the merge without switching branches: `git branch -f main feature/v3-1`, then `git push origin main`, then the tag and its push. Use the branch name the runner worked on.
5. Collect every "Built without a design" section from the Phase 16 reports and every NO-FRAME comment added in Phase 16 into build/reports/V3.16_unframed.md (name, where it opens, built from, screenshot at 393 wide in build/compare/V3.16k/unframed/, what to check). A NO-FRAME screen missing from a report is a bug: add it. Also copy the screenshots and the list into review/unframed-screens/phase16/ with a phase16-list.md (the folder is local to Saba's Mac and is not committed; create it if it does not exist and do not touch its other files). List build/reports/V3.16j_wording.md in the rollout.
6. Build the release APK and print the install commands; do not install.
7. Report the numbers: files added, tests added, goldens added, check.sh result, frame times, APK size change.
tool/check.sh exit 0. Commit: release: v3.1-alpha.7.
````

## What comes next
Phase 17: Time (calendar, routines, habits changes). Then file sync (18), Documents, Accounts, Mood, To-do and empty states (19), and joining with the release of 3.1 (20). The Phase 15 review and the Phase 16 review happen together once alpha.7 is on the phones.

## Findings map
| Change | Where it is built |
|---|---|
| 17 Get loan-free sooner | V3.16c |
| 20 New spend: name first, smart category, More | V3.16d |
| 21 Bill sheet: Mark as paid, Skip this month, Skipped list | V3.16a (bills), V3.16b (loans, from Saba's 8 Dec request) |
| 23 Bring in, Where you stand | V3.16e |
| 53 Money screens (search, plan over the pay, accounts, Stop tracking, Edit SIP, All history, Goal reached, Buys time) | V3.16e, V3.16f, V3.16g, V3.16i; Emergency fund "sized for you" not built (decision 9) |
| 66 (second half) which-loan line, zero months | V3.16c |
| 69 Unplanned / Plan it, loan-free date once, Reports Spent card, same-spend check | V3.16d, V3.16f, V3.16i |
| 77 Card tops, one label style, category budget track, Goal ring, Holding growth, interest skipped, expected income | V3.16f, V3.16h, V3.16i |
| Saba, 8 Dec: Skip this month for bills and loans | V3.16a, V3.16b |

## Frame map (Saba's file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove 5 Dec" `688:11175`)
| Area | Ids |
|---|---|
| Bills (page, Edit bill, Edit bill with Buys time, Laundry missed with Skip this month, All bills paid, Stop this bill) | 692:19967, 692:20082, 692:33189, 692:20199 (692:20351), 692:20402, 692:20359 |
| Loans (Loan-free, Pay a bit more +₹5K picked, all, missed EMI on top, loan sheets, Did you pay it, Wedding loan missed) | 692:20429, 692:20528, 692:20558, 692:25533, 692:22609, 692:22860, 692:23088, 692:25218, 692:25270 |
| Close early (3 picked, Mark 3 as closed, after closing, Loan closed) | 692:23488, 692:23716, 692:23759, 692:25188 |
| New spend (1 How much, More, 2 Whose and how, When, Note, Add again, Same spend 1 to 3, over budget, Discard) | 692:18504, 692:19155, 692:18587, 692:18643, 692:18729, 692:18876, 692:19314, 692:19369, 692:19395, 692:17093, 692:17156, 692:19283 |
| Spends: category sheet, Budget setup, Search, Search no results, Filter, reports | 692:16264, 692:16983, 692:16845, 692:32509, 692:16900, 692:17405, 692:17816 |
| Income (page, Salary view with Skip this month, Add every month, Add one-time, Add expected, How do you get paid, Money on the way, Edit salary, Edit a one-time, Give it a job, plan over the pay) | 692:14603, 692:14909 (692:15076), 692:14027, 692:14129, 692:15084, 692:15205, 692:15224, 692:14232, 692:14862, 692:14346, 692:32535 |
| Savings (Goals, Portfolio, Goal 1 to 3, Holding, Edit SIP, Edit one-time, New saving kind, All history, Goal reached quiet card, Bring in 1 to 3, Add SIP, Add one-time, New goal, celebrations) | 692:28297, 692:27854, 692:28704, 692:29275, 692:29859, 692:30542, 692:32904, 692:32984, 692:33044, 692:33117, 692:33158, 692:32110, 692:32156, 692:32263, 692:31781, 692:31922, 692:32038, 692:32462, 692:32485 |
| Accounts and cards (Add a card, Link EMIs, Add an account, Edit card, Edit account, Stop tracking, Stopped at the foot, Stopped read only) | 692:32584, 692:32631, 692:32663, 692:32715, 692:32767, 692:32829, 692:32843, 692:32876, 692:44630 |
| Money | 692:13559, 692:13784 |
| **Not built** | Emergency fund (sized for you) 692:33072 (decision 9) |
| **Not in the file** | The loan Skip this month button and its "Skipped for <Month>" line, the Skipped in lists if the Bills frame carries none, the single-loan case of Get loan-free sooner, a loan with no rate on Close early, the mark-received action on Money on the way: build from the change log and flag NO-FRAME |
