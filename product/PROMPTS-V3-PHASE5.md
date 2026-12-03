# Cove v3 — Phase 5 (Accounts and cards): prompts for Antigravity

*2 Dec 2026.* Design source: Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove" (`437:33077`), final. Plan: `claude/cove-v3-poa.md` (in the Cove project). Phases 0 to 4 are done; Phase 4 is `3.0.0-alpha.4+6`.

**Read first, every prompt.** Rules 1 to 11, "Reference values read from Figma", the decisions list and the "Version" section at the top of `product/PROMPTS-V3-PHASE0-1.md` apply to every prompt here, unchanged. That includes LOOK FIRST (rule 9), COMPARE AFTER (rule 10) and the report file with its four header lines (rule 11). The Phase 2, 3 and 4 decisions (categories, no illustration artwork, hidden-until-its-phase, never apply anything to live Supabase) still hold. The Phase 5 frame list is at the bottom of this file. The queue runner sends you one prompt at a time. This phase runs with no review pauses; Saba reviews it once, after the release prompt.

## What Phase 5 builds
Accounts and cards: the "Accounts and cards" page, a card page, a bank account page, the monthly statement check, and the account and card chips that Phases 2, 3 and 4 left out ("Paid with", "Paid from", "Pays from", "Card", "Goes into", "+ Add account"). Cove still never connects to a bank. It stores a nickname and the last four digits, nothing else.

## What exists today (read before you plan)
There are no accounts or cards. These columns are reserved and unused: `LocalSubscriptions.accountRef` and `LocalIncomes.accountRef` (nullable text). `LocalExpenses` has `paymentMethod` ('upi' | 'card' | 'cash' | 'bank_transfer') and no account link. Phase 2 shows the plain "Card" chip on Add a spend, the edit sheet, the spend detail and the Spends filter ("Any account" label). Phase 3 left out "Goes into" on the income sheets. Phase 4 left out "Paid with" on the bill sheets, "Paid from" and "Card" on the loan sheet and loan pages, "Paid from · Bank ··7781" on the Mark as closed sheet, and the line "Keep it in Bank ··7781 by then." on auto-debit loan pages. The "More" tab is still the v2 Profile screen until Phase 8. Savings and SIPs do not exist until Phase 6.

## Decisions for this phase (proposed by Claude, 2 Dec 2026; Saba confirms or changes any of them)
- **Nickname and last four only.** The last four is exactly four digits and anything longer is rejected, in the sheet and in the data layer. No full numbers, no logins, no statement files, no balances. The page says "Nickname and last 4 only. Cove never connects to your bank."
- **Two kinds: bank account and card.** Fields: kind, nickname ("HDFC Regalia"), last four, whose it is (You or Ancy), and for cards the statement day (1 to 31, "last day" allowed) and an optional payment due day (default: 20 days after the statement day, inferred from the frame's 12 Nov and 2 Dec; mark it so). Accounts and cards are shared by default, as in the frames (the list shows "Ancy's" bank account).
- **Old data is never auto-linked.** Existing spends keep `paymentMethod` and have no account until the user picks one. Existing card EMIs keep the lender text ("Amex card"). When a card is added whose nickname matches a card EMI's lender text, Cove offers once, "Link 2 EMIs to Amex?", and links only on a yes. This matching is inferred; say so.
- **Amounts on card pages come from Cove only.** "So far this cycle" is the card's spends plus its card EMIs inside the statement cycle, nothing else. The page says so: "Amounts so far this cycle, from the spends and EMIs in Cove."
- **Hidden until Phase 6:** the SIP rows in the bank account's auto-debit list (Emergency fund, Goa trip). Savings commitments never count. The page totals therefore differ from the frame wherever the frame includes a SIP; list each case in the report.
- **No illustrations (Phase 9).** The day-one page shows two illustrations (a briefcase and a card with coins). Use the v3 line icons `icon2/card` and `icon2/bank` instead and list each place.
- **Missing frames.** Figma has no frame for the Add or Edit account sheet, the Edit card sheet, or deleting an account. Build them from the V3.2c sheet pattern with the fields above, flag them in the report for Saba, and do not invent decorative content.
- **Reminders** use the existing pipeline and wording from `04-states-and-reminders.md` where it has any, otherwise the voice guide (calm, no "overdue", no red). New wording is flagged "Ancy confirms wording" in the report. Every reminder can be turned off where reminders are turned off today.
- **Version:** Phase 5 ends as `3.0.0-alpha.5+7` (display `v3-alpha.5`), schema v18. Never apply migrations to live Supabase; the v3 flag gates everything; with it off, v2 is untouched.

---

## V3.5a — Accounts data: schema v18 and maths

````
Do prompt V3.5a from product/PROMPTS-V3-PHASE5.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

No Figma frame for the data itself. Read first: lib/sync/db/app_database.dart (the reserved accountRef on LocalSubscriptions and LocalIncomes, LocalExpenses.paymentMethod), how V3.3a (income) and V3.4a (commitments) added tables, columns, outbox events, applied-events, tombstones, backup and restore and the v16 to v17 migration tests; lib/v3/commitments and lib/v3/income for the existing sources. Say in 8 to 12 lines what you found and how the new records will travel, before writing code. Then open these frames only to read the fields and the numbers (rule 9):
  - Accounts and cards: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-33983  (PNG docs/figma-v3/486-33983-more-accounts-and-cards.png)
  - Card, HDFC Regalia: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-34073  (PNG docs/figma-v3/486-34073-more-card-hdfc-regalia.png)
  - Statement check: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-34128  (PNG docs/figma-v3/486-34128-more-statement-check.png)
  - Bank ··7781: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-34200  (PNG docs/figma-v3/486-34200-more-bank-7781.png)

1. Drift schema v18 (additive, snapshot in drift_schemas/, migration tests from v17 and v16). New table LocalAccounts: id, homeId, kind ('bank' | 'card'), nickname, last4 (exactly four digits, enforced in the data layer too), ownerUserId, statementDay (cards, 1 to 31, 0 for last day), dueDay (cards, optional), topUpDay (banks, default 28), createdAt, createdBy, updatedAt, closedAt (nullable, for "stop tracking"). New table LocalStatementChecks: id, accountId, statementOn (date), cycleFrom, cycleTo, coveTotal (the snapshot shown), spendCount, emiCount, result ('matches' | 'off'), checkedAt, checkedBy. Unique on accountId + statementOn. New nullable column LocalExpenses.accountRef. Use the existing reserved accountRef on LocalSubscriptions (bill, subscription, loan, card EMI) and LocalIncomes. Back-fill nothing: every old row keeps accountRef null.
2. Reading rules as pure functions with tests: the cycle a card is in for a date (statement day 12 means 13 Sep to 12 Oct; day 31 in a short month; "last day"); the next statement date and "In 22 days."; the pay-by date; whether a statement is "in" (statement date passed and no check recorded for it); the card's cycle total from its linked spends plus its linked card EMIs due in the cycle, with the counts ("11 spends and 2 EMIs."); a bank account's "Keep in here" amount for a month (the sum of auto bills and auto-debit EMIs linked to it that fall due in the month, savings commitments excluded), the list of those auto-debits in date order, the dark days for the calendar, and "covered" (an income with this account as Goes into lands on or before the first auto-debit). Money in paise-safe types like the rest of the app.
3. Writing: add, edit, stop tracking (sets closedAt; linked records keep their accountRef and show the account as stopped), delete (only when nothing links to it, otherwise offer stop tracking), link and unlink for a spend, a bill, a loan and an income, the "Link N EMIs to <card>?" offer (returns the matching card EMIs by the stated rule, links only when told), record a statement check.
4. Sync like every other record: outbox events for account added, updated, stopped, deleted, and statement checked; applied-events; tombstones. A v17 build must ignore the new events and fields without crashing and must still show and mark its bills, loans and spends. Add the event types and a migration file under supabase/migrations/ if the relay needs it; do not apply it.
5. Backup and restore include the new tables and column. Say what a v18 backup does on a v17 build.
6. Providers for the later prompts in lib/v3/accounts/ (accounts list, one account, a card's cycle, a bank's auto-debits, the chips list with "+ Add account"). Fixtures: the household in the frames (two bank accounts, six cards, nineteen auto-debits, an Ancy's account), plus none, one card only, one bank only, a card with no spends yet ("Nothing yet"), a statement that is in and one that is not.
7. Tests: migrations; each reading rule including 28 and 31 day months and a statement day that has not come yet; the four-digit rule at every layer; link and unlink; stop tracking and delete rules; the EMI link offer; outbox round trip; backup round trip; two-device merge; a v17 phone receiving v18 events.
tool/check.sh exit 0. Commit: feat(v3): accounts data (schema v18).
````

## V3.5b — Account chips and the Add account sheet

````
Do prompt V3.5b from product/PROMPTS-V3-PHASE5.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). There is no Figma frame for the Add account sheet. Read the chips as they appear in these frames, then build the sheet from the V3.2c sheet pattern:
  - New monthly bill (Paid with chips): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-16384  (PNG docs/figma-v3/486-16384-bills-add-new-monthly-bill.png)
  - New loan (Paid from chips): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-23450  (PNG docs/figma-v3/486-23450-loans-add-new-loan-share-of-pay.png)
  - Add income, every month (Goes into chips): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-12310  (PNG docs/figma-v3/486-12310-income-add-every-month.png)
  - Add a spend, whose and how (Paid with chips): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-15535  (PNG docs/figma-v3/486-15535-add-spend-2-whose-and-how.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html, any sheet with account chips.

Build lib/v3/accounts/:
1. One reusable chip row, V3AccountChips, used by every later prompt: a label ("PAID WITH", "PAID FROM", "GOES INTO", "CARD"), chips of the right kind for the place (cards and banks for a spend; banks for an auto-debit and for income; cards for a card EMI), shown as "Bank ··7781" or "HDFC Regalia ··4521" (nickname and last four; if the nickname already ends with the digits, show it once), the selected chip in the on state, and a trailing "+ Add account" chip that opens the sheet below and selects what was just added. With no accounts yet the row shows only "+ Add account". Chips are 36 tall; text at 200% wraps to a new line without overflow; screen reader names read "Bank, ending 7781, selected".
2. The Add account sheet (and Edit, and Stop tracking): "Add account", a segmented "Bank account / Card", Nickname, "Last 4 digits" (numeric, exactly four, anything longer is not accepted and says why), Whose (You / Ancy), for a card the "Statement day" picker (reuse the Due on picker pattern from V3.4h, with "Last day") and an optional "Payment due day", for a bank account "Top up reminder on" (default the 28th). Save writes through V3.5a. Closing with something typed asks "Discard this?" (rule 6). Toast after save, 3.2 s, Undo. Stop tracking and delete follow the V3.5a rules, with the confirm and Undo of rule 6.
3. The EMI link offer from V3.5a, shown as a small sheet after a card is saved: "Link 2 EMIs to Amex?" with the list, "Link them" and "Not now".
4. Entry points: openAddAccount({kind}) and openEditAccount(id). Do not add anything to the + picker.
5. This prompt wires no screen. Add the chip row and the sheets to the dev gallery with all states (none, one bank, many, long nicknames, selected, 200% text).
6. Tests: the chip row for each kind of place, the add flow for both kinds, the four-digit rule, validation, discard, the offer, private text never logged. Goldens for the Add account sheet (bank, card) and the chip row states at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): account chips and the add account sheet.
````

## V3.5c — Account chips in Add a spend and Spends

````
Do prompt V3.5c from product/PROMPTS-V3-PHASE5.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Add a spend, whose and how: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-15535  (PNG docs/figma-v3/486-15535-add-spend-2-whose-and-how.png)
  - Spend up close (Toit): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-14023  (PNG docs/figma-v3/486-14023-spends-spend-toit.png)
  - Edit spend sheet: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-14073  (PNG docs/figma-v3/486-14073-spends-edit-spend-sheet.png)
  - Find a spend: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-14166  (PNG docs/figma-v3/486-14166-spends-search.png)
  - Filter spends: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-14221  (PNG docs/figma-v3/486-14221-spends-filter.png)
  - Same spend twice: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-16147  (PNG docs/figma-v3/486-16147-same-spend-1-ready-to-save.png)

Replace the plain "Card" method with real cards wherever Phase 2 put it. Keep UPI, Cash and Bank transfer exactly as they are.
1. Add a spend step 2: "PAID WITH" shows UPI, one chip per tracked card ("HDFC Regalia ··4521"), Cash, Bank transfer, in the frame's order, plus "+ Add account" (V3.5b). With no cards the plain "Card" chip stays, as today, and picking it saves paymentMethod 'card' with no account. Picking a real card saves paymentMethod 'card' and accountRef. The last-used card is preselected on the next spend only if the user used a card last; nothing else is guessed.
2. Edit spend sheet and Same spend twice: same chips, saving and editing the account, with the old value kept for old spends. A spend whose card was stopped still shows that card's name.
3. Spend up close: the line "Groceries · You · Bank ··7781" style detail and the "Paid with" row show the nickname and last four when linked, the plain method otherwise.
4. Spends search and filter: the "Any account" dropdown label and the PAID WITH options list the tracked cards and accounts as well as the methods; filtering by a card shows exactly its linked spends. Keep the Phase 2 behaviour for spends with no account.
5. The sync event for a spend carries accountRef; a v17 phone ignores it (V3.5a). The "same spend twice" flow copies the account.
6. Spends are never moved to a card automatically. Do not touch old rows.
7. Tests: save, edit, the none-yet case, the last-used rule, filter by card and by method, the stopped-card display, the outbox event, a v17-style receiver. Goldens for the Add a spend step, the edit sheet and the filter at 320/411/840. The v2 add expense tests still pass with the flag off.
tool/check.sh exit 0. Commit: feat(v3): account chips in spends.
````

## V3.5d — Account chips in bills, loans and income

````
Do prompt V3.5d from product/PROMPTS-V3-PHASE5.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - New monthly bill: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-16384  (PNG docs/figma-v3/486-16384-bills-add-new-monthly-bill.png)
  - New subscription: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-16481  (PNG docs/figma-v3/486-16481-bills-add-new-subscription.png)
  - New loan: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-23450  (PNG docs/figma-v3/486-23450-loans-add-new-loan-share-of-pay.png)
  - Car loan (auto-debit): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-19272  (PNG docs/figma-v3/486-19272-loans-car-loan-auto-debit.png)
  - iPhone EMI (card EMI): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-19145  (PNG docs/figma-v3/486-19145-loans-iphone-emi-card.png)
  - Wedding loan (by you): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-18995  (PNG docs/figma-v3/486-18995-loans-wedding-loan-by-you.png)
  - Mark 3 as closed: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-19665  (PNG docs/figma-v3/486-19665-loans-sheet-mark-3-closed.png)
  - Add income, every month: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-12310  (PNG docs/figma-v3/486-12310-income-add-every-month.png)
  - Add income, one-time: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-12412  (PNG docs/figma-v3/486-12412-income-add-one-time.png)
  - Edit salary: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-12515  (PNG docs/figma-v3/486-12515-income-edit-salary.png)

Turn on everything Phases 3 and 4 left out, using V3.5b's chip row. Search the code for the comments that say "Phase 5" and handle every one of them (lib/v3/bills, lib/v3/loans, lib/v3/income, lib/v3/commitments).
1. Bills and subscriptions (add and edit): "PAID WITH" with bank accounts and cards, written to accountRef. For an auto bill the chip means "Pays from" and shows only banks; for an I-pay-it bill it shows cards and banks.
2. Loans (add and edit): "PAID FROM" for a bank loan with auto-debit (banks), nothing extra for a bank loan paid by you except an optional bank, and "CARD" for a card EMI (cards only). Card EMIs show the card on the loan page: "Card · HDFC Regalia ··4521" and the line "On your Amex bill, every 18th. You pay it, then tick." can now name the card's real statement day. The Details rows "Pays from" and "Card" show the account when set and the style text when not.
3. The auto-debit loan page line "Keep it in Bank ··7781 by then." comes back when an account is set and stays out when not. The card EMI line "Pay your Amex bill by then." uses the card's nickname.
4. Mark 3 as closed: "Paid from · Bank ··7781" per loan when the loan has an account; otherwise the row is left out, as in Phase 4. The sheet and the closing logic do not change.
5. Income (every month, one-time, edit, a raise): "GOES INTO" with bank accounts (and "+ Add account"), written to accountRef. Leave out the goal chips and the SIP offer; those are Phase 6.
6. The loan sheet's live cards and the share-of-pay line do not change. Old bills, loans and incomes with no account keep working and show no account text.
7. Tests: each sheet saves, edits and clears the account; the right kinds of chips in each place; the lines that come back and the ones that stay out; the closed sheet row; old rows unchanged; outbox events carry the account; a v17-style receiver. Goldens for the changed sheets and loan pages (three styles) at 320/411/840. The v2 tests still pass with the flag off.
tool/check.sh exit 0. Commit: feat(v3): account chips in bills, loans and income.
````

## V3.5e — Accounts and cards pages

````
Do prompt V3.5e from product/PROMPTS-V3-PHASE5.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Accounts and cards: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-33983  (PNG docs/figma-v3/486-33983-more-accounts-and-cards.png, 393 x 1246)
  - Card, HDFC Regalia: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-34073  (PNG docs/figma-v3/486-34073-more-card-hdfc-regalia.png, 393 x 1122)
  - Bank ··7781: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-34200  (PNG docs/figma-v3/486-34200-more-bank-7781.png, 393 x 2143)
  - Day one: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-36226  (PNG docs/figma-v3/486-36226-accounts-and-cards-day-one.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html, More then Accounts and cards.

Build lib/v3/accounts/ pages from V3.5a's providers:
1. Accounts and cards page: back, "Accounts and cards", the line "Only what Cove needs. Never your bank login.", the round + (opens the Add account sheet). The top block "KEEP IN BANK ··7781" and "FOR NOVEMBER" with the hero amount in full and the line "19 auto-debits. Your salary lands on 1 Nov, so you're covered." (it is for the bank account with the most auto-debits; with no income into it, use a neutral line; with no auto-debits, leave the block out; stop and list any missing wording). "Accounts" with a count, rows "Bank ··7781" ("Yours · 19 auto-debits") and "Bank ··2290" ("Ancy's · 1 auto-debit · ₹16,511"), a bank icon from the v3 icons; "Cards" with a count, rows with the card's owner avatar, nickname, "Statement 12 Nov", the cycle total in mono on the right or "Nothing yet". The two footnotes from the frame. Tapping a row opens its page.
2. Card page: back, "Edit" (white pill, opens V3.5b's edit sheet), the card name, "Your card · statement on the 12th" (or "Ancy's card"), "NEXT STATEMENT" and "PAY BY 2 DEC" with the big mono date and "In 22 days.", the white "STATEMENT CHECK" card when a statement is in (built in V3.5f; here a hidden slot with a stub), "On it so far" with the cycle total and the list: card EMIs ("Fridge EMI", "EMI · 6 left") and spends ("Toit", "Eating out · 20 Oct · You") with amounts, newest first. Footer "Card EMIs are paid with the card bill. Pay the bill, then tick it." Tap a spend opens the spend; tap a card EMI opens the loan page.
3. Bank account page: back, "Edit", "Bank ··7781", "Yours · salary lands here on the 1st" (only when an income goes into it), "KEEP IN HERE" and "BY 1 NOV", the hero amount, "for 19 auto-debits in November", the day-dot calendar (M T W T F S S, black filled dot with the date for a day money leaves, small grey dot for none), "Dark days: money leaves this account.", then "Auto-debits" with the total and rows: day and month on the left, name, "Bill", "Subscription" or the lender for a loan, and the amount in mono. Leave the SIP rows out (Phase 6) and list where the numbers differ from the frame. Footer "Cove can't see the balance. It reminds you to top up on the 28th." with the account's own top-up day.
4. Day one (no accounts): "Accounts and cards", "Know what goes out", "Add the cards with a statement and the account your auto-debits come from.", "START HERE" with the two cards "Add a card — Cove checks each statement with you." (01) and "Add a bank account — So EMIs and bills find money waiting." (02), the footnote. The illustrations stay out; use icon2/card and icon2/bank. Each card opens the Add account sheet for that kind.
5. Entry points: the More tab is still the v2 Profile screen until Phase 8, so add an "Accounts and cards" row to the top of that screen when the v3 flag is on, with the card icon and the subtitle "Which card statements are due, and what should stay in each account?" (the frame's More row wording). Also open the page from the "+ Add account" chip after saving, from the Bills, Loans and Income account rows (tapping a shown account opens its page), and from notifications (V3.5f). The nav stays.
6. A stopped account is listed under the active ones, greyed, with "Stopped" and no totals; its page is read only except "Start tracking again".
7. Performance: 15 accounts and cards, 400 spends and 60 card EMIs scroll without jank (slivers).
8. The five states (rule 5) as fixtures with tests where they change a page. Tests: every section from fixtures, the empty and one-account cases, the "Nothing yet" row, the totals equal V3.5a's maths, the stopped state, entry points, text at 200%, screen reader order. Goldens for the list, a card, a bank account and Day one at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): accounts and cards pages.
````

## V3.5f — Statement check and reminders

````
Do prompt V3.5f from product/PROMPTS-V3-PHASE5.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Card with the Statement check card: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-34073  (PNG docs/figma-v3/486-34073-more-card-hdfc-regalia.png)
  - Statement check (sheet): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-34128  (PNG docs/figma-v3/486-34128-more-statement-check.png)
  - Add a spend (to fix what is missing): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-15469  (PNG docs/figma-v3/486-15469-add-spend-1-how-much.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html, Try: statement check. Also read docs/cove-v2-handoff/01-spec/04-states-and-reminders.md and lib/features/notifications/notification_copy.dart.

1. The Statement check card on a card page: "STATEMENT CHECK", "The 12 Oct statement is in.", "Cove has ₹26,872 for it. Does it match?" and "Check it" (burnt). It shows when the card's last statement date has passed and no check is recorded for it, once a month per card; at most one such card at a time on the page. Hidden otherwise.
2. The sheet: "STATEMENT CHECK", "HDFC Regalia, 12 Oct", "IN COVE" and "13 SEP TO 12 OCT", the hero amount in full, "11 spends and 2 EMIs.", "Open your statement. Same total?", the buttons "It matches" (burnt) and "Something's off" (white), and "Off? Add what Cove is missing. Nothing changes on its own." "It matches" records a check with result 'matches' (through V3.5a) and shows "Saved. Checked · Undo". "Something's off" records 'off', closes the sheet and opens Add a spend with this card preselected and the date set to the last day of the cycle; after the spend is saved, the card page's check card returns with the new total and "Check it" again (the check for that statement is replaced, not duplicated). Nothing changes by itself, as the line says: the check never edits or deletes a spend.
3. A small "Checked" line replaces the card once a check is recorded: "12 Oct statement checked · matched" or "· something was off, fixed" with the date.
4. Reminders through the existing notification pipeline with copy in notification_copy.dart, calm, no "overdue", no red: the day after a card's statement day, "HDFC Regalia's statement is in. Does Cove's ₹26,872 match?" (to the card's owner), the day before the pay-by date, "HDFC Regalia's bill is due tomorrow · ₹26,872" (only when a due day is set or inferred; say which), and the bank top-up reminder on the account's top-up day, "Top up Bank ··7781 for November's 19 auto-debits · ₹1,14,459" (to the account's owner; the amount from V3.5a, SIPs excluded). Tapping each opens the right page. The existing Reminders settings turn each off; add rows there if the settings screen lists reminders one by one. Take wording from 04-states-and-reminders.md where it has any, otherwise the voice guide, and flag all new wording "Ancy confirms wording" in the report. Tests for the copy, who gets it, the gating and "none when the amount is zero".
5. Tests: the card shows and hides correctly around the statement date and after a check; both buttons; the off path returns with the new total and replaces the record; Undo; the "checked" line; the reminders; two-device sync of a check; a v17-style receiver. Goldens for the check sheet, the card with and without the card at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): statement check and account reminders.
````

## V3.5g — Phase 5 hardening and alpha 5 release

````
Do prompt V3.5g from product/PROMPTS-V3-PHASE5.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Compare after (rule 10): a final side-by-side of every frame in the Phase 5 frame list at the bottom of product/PROMPTS-V3-PHASE5.md, and of the screens that gained account chips in V3.5c and V3.5d (Add a spend, edit spend, spend up close, filter, the bill, subscription, loan and income sheets, the three loan page styles, Mark 3 as closed); list what still differs.

1. The five states (rule 5) for Accounts and cards: Today, Day one, Missed a payment, Over budget, Month end, and a statement-in card on a card page. A fixture-driven test per state that opens the page and checks the visible words and numbers.
2. Numbers agree: a card's cycle total on its page equals the sum shown by the Spends filter for that card and cycle; a bank account's "keep in here" equals the sum of the auto-debits listed on its page and the auto bills and loans on the Bills and Loans pages that point at it; the Money, Home, Bills, Loans and Income numbers from Phase 4 do not change. Also across both phones: two in-memory databases exchanging events end to end for add account, link, check, stop, delete.
3. Data safety: the v17 to v18 migration on a copy of a realistic database (hundreds of spends, 22 bills, 19 loans, income); v15, v16 and v17 backups restore on v18; a v18 backup on a v17 build says what happens; a v17 phone and a v18 phone exchanging events do not crash and do not lose a spend, bill, loan or income; no old row gained an account by itself. Confirm in a test that no stored text anywhere has more than four digits of an account or card number. Write nothing to the live Supabase project; list every migration file and say it is not applied.
4. Accessibility like V3.4l: screen reader names and order on every new screen and sheet, the chip rows, text at 200%, tap targets 44 x 44, reduce motion. Add the new screens to the contrast and text-scale tests.
5. Responsive at 320/411/840: no overflow; the bank page's calendar and 25 auto-debits scroll smoothly; long nicknames wrap.
6. Performance on the profile-mode benchmark from V3.1g-fix: the Accounts and cards list with 15 accounts, a card page with 400 spends, the bank page with 40 auto-debits, Add a spend with six cards; report the frame times. If no device is safely available, say so plainly (as in V3.4l), run the desktop figure labelled as such, and never run flutter drive against Saba's phone without --keep-app-running (an uninstall would wipe his data). Fix jank before reporting.
7. Release: version 3.0.0-alpha.5+7 in pubspec, kCoveCurrentAppVersion and the About display together (tool/check_version.dart must pass). Changelog entry (Outcome and Under the Hood): schema v18, accounts and cards, the chips everywhere, the statement check, the reminders; what still looks v2 (Savings, Time, More, Profile); what waits on later phases (SIP rows and goal chips: Phase 6; the More tab: Phase 8; illustrations: Phase 9). A new product/ROLLOUT_V3_ALPHA5.md for Saba: Back up now on both phones, adb install -r, never uninstall, what to try (add a bank account and a card, check the EMI link offer, pick a card on a spend, a bill and a loan, open both pages, run a statement check both ways, see the three new reminders), what still looks v2, and the list of frames that did not exist (the Add and Edit account sheet).
8. Build the release APK and print the install commands; do not install.
9. Report the numbers: files added, tests added, goldens added, check.sh result, frame times.
tool/check.sh exit 0. Commit: release: v3-alpha.5.
````

## What comes next
Phase 6: Savings (about 10 prompts). It starts after alpha.5 has been lived with. Phase 6 adds the SIP rows to the bank account page, the "Goes into" goal chips, "Give it a job" and the savings figures that Phases 3 to 5 left out.

## Phase 5 frame list (Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove")
Exports are in `docs/figma-v3/` (1x, 393 wide). Link: `https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=` plus the node id with a dash.
| Frame | Node | PNG | What it is |
|---|---|---|---|
| Accounts and cards | 486:33983 | `486-33983-more-accounts-and-cards.png` | List: keep in bank, accounts, cards |
| Card, HDFC Regalia | 486:34073 | `486-34073-more-card-hdfc-regalia.png` | Card page with the statement check card |
| Statement check | 486:34128 | `486-34128-more-statement-check.png` | The check sheet over the card page |
| Bank ··7781 | 486:34200 | `486-34200-more-bank-7781.png` | Bank page: keep in here, calendar, auto-debits |
| Accounts and cards, day one | 486:36226 | `486-36226-accounts-and-cards-day-one.png` | Nothing added yet |
Account chips also appear in frames already exported and used in Phases 2 to 4: Add a spend `486-15535-add-spend-2-whose-and-how.png`, Spend up close `486-14023-spends-spend-toit.png`, Edit spend `486-14073-spends-edit-spend-sheet.png`, Search `486-14166-spends-search.png`, Filter `486-14221-spends-filter.png`, Same spend twice `486-16147-same-spend-1-ready-to-save.png`, bill sheets `486-16384-…`, `486-16481-…`, `486-16630-…`, loan sheets `486-21484-…`, `486-23450-…`, loan pages `486-18995-…`, `486-19145-…`, `486-19272-…`, `486-19665-…` (Mark 3 as closed) and income sheets `486-12310-…`, `486-12412-…`, `486-12515-…`. There is no frame for the Add or Edit account sheet.
