# Cove v3 — Phase 6 (Savings): prompts for Antigravity

*2 Dec 2026.* Design source: Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove" (`437:33077`), final. Plan: `claude/cove-v3-poa.md` (in the Cove project). Phases 0 to 5 are done; Phase 5 is `3.0.0-alpha.5+7`, schema v18.

**Read first, every prompt.** Rules 1 to 11, "Reference values read from Figma", the decisions list and the "Version" section at the top of `product/PROMPTS-V3-PHASE0-1.md` apply to every prompt here, unchanged. That includes LOOK FIRST (rule 9), COMPARE AFTER (rule 10) and the report file with its four header lines (rule 11). The Phase 2 to 5 decisions (categories, no illustration artwork, hidden-until-its-phase, never apply anything to live Supabase, nickname and last four only) still hold. The Phase 6 frame list is at the bottom of this file. The queue runner sends you one prompt at a time. This phase runs with no review pauses; Saba reviews it once, after the release prompt.

## What Phase 6 builds
Savings: the Savings page with its Goals and Portfolio tabs, one goal up close, one kind of saving up close, adding a SIP, a one-time saving or a goal, ticking "Did you put it in", updating what things are worth, bringing in what you already have, and the two quiet celebrations. Then it switches on every Savings part that Phases 3, 4 and 5 hid. Cove never connects to a broker, a bank or a market feed. Every worth is typed by a person, with the date it was typed, or worked out from a stated rate.

## What exists today (read before you plan)
There is no Savings screen. Today these exist and are waiting:
- `LocalSubscriptions.isSavingsCommitment` rows (the SIPs and savings commitments). They must never appear as bills, subscriptions or loans, and `resolveEffectiveCommitmentKind` returns null for them. The fixture has three: Emergency SIP, Nifty 50 Mutual Fund, Gold SIP.
- `LocalIncomes.goalRef` (nullable, unused) and `LocalPayAllocations` (v16, `goalRef` nullable, unused) for "Give it a job".
- `lib/v3/money/money_sources.dart`: `MoneySavingsSource` with `ZeroMoneySavingsSource`, and `MoneyGoalSummary` with `v3SavingsGoalsProvider` returning an empty list (in `money_providers.dart`). Everything that checks `v3HasSavingsGoalsProvider` is hidden today.
- `LocalCommitmentPayments` (v17): per-month put in, missed and skipped records keyed by subscription and due date. SIPs reuse it.
- Accounts (Phase 5): `LocalAccounts`, `accountRef` on subscriptions, incomes and expenses; the bank account page leaves SIP rows out on purpose.
- Search the code for the comments that say "Phase 6" (about forty, in lib/v3/money, income, reports, loans, commitments, accounts and shell). Every one of them is yours to handle. The Time tab is still the v2 calendar until Phase 7; the More tab is still v2 until Phase 8.

## Decisions for this phase (proposed by Claude, 2 Dec 2026; Saba confirms or changes any of them)
- **Typed values, dated.** What a saving is worth is typed by a person ("Values from 1 Oct") or worked out from a rate for PPF and fixed deposits ("Cove works them out from the rate"). No market data, no broker links, no price feeds. A worth with no typed value falls back to what was put in and says so.
- **Worth now** for a typed kind is its latest typed value plus what was put in after that date. This is Claude's reading so that a SIP put in today does not leave the total stale until the next typing. The Update values sheet and the kind page both say "was ₹2,42,500 on 1 Oct". Flag it in the report.
- **Saved from pay** is the SIP instalments put in this month divided by this month's regular pay (the handoff rule; frame: ₹19,000, 4% of pay). One-time savings do not count in it. "10% would be ₹51K a month" is 10% of regular pay.
- **Put in** is the sum of what was put in (SIP instalments put in, one-time savings, brought-in amounts) minus what was used (a goal marked used takes its money out). **Grown** is worth now minus put in, and a percentage of put in. Negative growth is shown plainly, in the same quiet red as other "down" numbers, with the frame's gentle line ("Down for now. That's normal for markets."). No alarms.
- **Projection** follows the handoff maths: monthly compounding at 8% a year, `w0·(1+r)^m + sip·((1+r)^m − 1)/r`, `r = 0.08/12`, with `sip` the monthly total of active SIPs that have started. The frame's "₹20.3L by Dec '30" is reproduced when `w0` is ₹6,48,500, `sip` is ₹19,000 and `m` is 50 months from October 2026. Use the December four years on as the horizon and check that figure in a test; if it does not reproduce, stop and say so in the report. The page labels it "At this pace", never a promise.
- **Emergency fund** is a goal of a special kind. "Sized for you" is three months of essentials (bills plus EMIs plus the Groceries budget, as the handoff says), shown as a suggestion with "Raise the goal to ₹8.92L" and "Keep ₹3L". "covers 3 weeks" is the put in on that goal divided by one month of essentials, shown in weeks under two months and in months after that. Nothing is changed unless the person taps.
- **A goal is a name, an amount, an optional month, and who puts in** (Both, You or Ancy). With no month it just counts what goes in. Each goal can have a photo (the frames show "Add a photo"); photos are device-local like Home photos (read `product/HOME_PHOTOS_V3.md`) and never sync.
- **A SIP is a `LocalSubscriptions` row with `isSavingsCommitment`** plus a new detail table (kind, held with, goal, how it goes in, starts on, fund name, folio). Its months use `LocalCommitmentPayments`: Auto-debit SIPs are marked put in on their due day by the same rule Phase 4 uses for auto-debit bills; by-you SIPs wait for a tick. Missing a by-you SIP gives the missed-saving card, never a red "overdue".
- **Skipping a month** moves the goal's finish one month later and writes a skipped record; it never invents a put in. "Put in a different amount" records exactly what was typed.
- **Goal reached** is when put in is at least the amount. It opens the quiet "Goal reached" card; "Mark it used" closes the goal and writes a negative entry for its amount (the amount leaves Savings). "Keep it saved" and "Not yet" leave everything as it is. Celebrations are silent: no sound, no confetti, no haptic fanfare, per the 24 Nov plan.
- **Who put it in** is attributed by the member who ticked or typed each entry, with "Both" split evenly (frame: ₹5,000 each). The page shows the split as You and Ancy with percentages.
- **Savings are shared by default**, like the other records. There is no Private option in the frames; do not add one. Existing SIP commitments that are already private (Phase 4) stay local and are counted only on their owner's phone, with a plain line saying so on the Savings page when that changes a total.
- **Stays out of Bills, Loans and the Bank page's Bills lists.** SIPs and savings commitments do not appear in Bills, Loans, Spends budgets or the loans-share-of-pay line. They do appear in the Bank account page's auto-debit list (as the frame shows) and in Money's "Savings" row and "Where the pay goes".
- **No illustrations (Phase 9).** The frames show a piggy bank, an envelope with notes, a target, a briefcase and a photo placeholder. Use the v3 line icons (`icon2/…`) instead, keep the photo slot as the dashed "Add a photo" tile, and list each place in the report.
- **Missing frames.** There is no frame for editing a goal, editing a SIP, stopping or deleting a saving, closing a goal without using it, the "Put it in" card on a report beyond what the report frame shows, or a "Who put it in" per-person page. Build them from the V3.2c sheet pattern, flag each in the report for Saba, and do not invent decorative content.
- **Reminders** use the existing pipeline and wording from `04-states-and-reminders.md` where it has any (the handoff has "₹5,000 for Goa today", named for the goal), otherwise the voice guide (calm, no "overdue", no red). New wording is flagged "Ancy confirms wording" in the report. Every reminder can be turned off where reminders are turned off today.
- **Version:** Phase 6 ends as `3.0.0-alpha.6+8` (display `v3-alpha.6`), schema v19. Never apply migrations to live Supabase; the v3 flag gates everything; with it off, v2 is untouched.

---

## V3.6a — Savings data: schema v19

````
Do prompt V3.6a from product/PROMPTS-V3-PHASE6.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

No Figma frame for the data itself. Read first: lib/sync/db/app_database.dart (isSavingsCommitment on LocalSubscriptions, LocalIncomes.goalRef, LocalPayAllocations.goalRef, LocalCommitmentPayments), how V3.5a added tables, columns, outbox events, applied-events, tombstones, backup and restore and the v17 to v18 migration tests; lib/v3/commitments (how savings commitments are kept out of bills and loans), lib/v3/money/money_sources.dart, lib/v3/accounts. Say in 10 to 14 lines what you found and how the new records will travel, before writing code. Then open these frames only to read the fields and the numbers (rule 9):
  - Savings, Goals tab: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-24091  (PNG docs/figma-v3/486-24091-savings-goals-tab.png)
  - Savings, Portfolio tab: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-23678  (PNG docs/figma-v3/486-23678-savings-portfolio-tab.png)
  - Goal, on track: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-24469  (PNG docs/figma-v3/486-24469-goal-on-track.png)
  - Add SIP, Add one-time, New goal: node ids 486-25574, 486-25715, 486-25831 (PNGs docs/figma-v3/486-25574-add-sip.png, 486-25715-add-one-time.png, 486-25831-add-new-goal.png)

1. Drift schema v19 (additive, snapshot in drift_schemas/, migration tests from v18 and v17). New tables:
   - LocalSavingKinds: id, homeId, key (the nine built-ins 'mutual_funds', 'indian_stocks', 'international_stocks', 'gold', 'silver', 'crypto', 'fixed_deposit', 'ppf', 'nps' are fixed keys; custom kinds from "+ New" get their own id), name, ratePct (nullable; PPF and fixed deposit use it), createdAt, createdBy, archivedAt.
   - LocalSavingGoals: id, homeId, name, targetAmount, targetMonth ('YYYY-MM', nullable), putInBy ('both' | 'you' | 'ancy'), isEmergencyFund, startedOn, note, reachedOn (nullable), usedOn (nullable), closedAt (nullable), createdAt, createdBy, updatedAt. The photo is device-local only (a path in the local photo store, not a column that syncs).
   - LocalSavingPlans (one row per SIP, keyed to the LocalSubscriptions row that has isSavingsCommitment): subscriptionId, kindKey, heldWith, goalRef (nullable), howItGoesIn ('auto' | 'by_you'), startsOn, fundName, folio (text, last four digits only, enforced in the data layer, same rule as account numbers), whoPutsIn.
   - LocalSavingEntries: id, homeId, kindKey, heldWith, amount (positive for put in, negative for used), onDate, source ('sip' | 'one_time' | 'bring_in' | 'used'), subscriptionRef and dueOn (for a SIP instalment; unique together), accountRef (nullable), goalRef (nullable), putInBy ('you' | 'ancy' | 'both'), maturesOn (nullable), note, createdAt, createdBy.
   - LocalSavingValues (typed worth snapshots): id, homeId, kindKey, worth, asOn, createdAt, createdBy. A rate-based kind (PPF, fixed deposit) does not need one.
   Use the existing LocalIncomes.goalRef and LocalPayAllocations.goalRef. Back-fill nothing. The three existing savings commitments in the fixture get a LocalSavingPlans row only when the person opens or edits them; until then they read as "SIP, kind not set" and still count in "Saved from pay" and "Coming up". Write the reading rule for this and test it.
2. Writing, as pure repository functions with tests: add and edit a goal; close a goal (reachedOn, usedOn, closedAt); add and edit a one-time saving; add, edit, stop and delete a SIP (stopping keeps the history); record a SIP instalment put in, skipped (and catching up), or missed; type values for several kinds in one write; add a custom kind; bring in what you have (one entry and one value per kind, source 'bring_in'); mark a goal used (writes the negative entry). Money is paise-safe like the rest of the app. Reject every amount that is not above zero.
3. Sync like every other record: outbox events for each of the above, applied-events, tombstones, private commitments strictly local. A v18 build must ignore the new events and fields without crashing and must still show and mark its bills, loans and spends; SIP commitments it already knows keep working. Add the event types and a migration file under supabase/migrations/ if the relay needs it (suggested name 20261203000000_v3_savings_events.sql); do not apply it. notify-partner needs a redeploy for any new notification type; list it in the report, do not deploy.
4. Backup and restore include every new table. Say what a v19 backup does on a v18 build.
5. Providers for the later prompts in lib/v3/savings/ (kinds, goals, one goal, SIPs, entries, values, holdings by kind, who put in). Replace ZeroMoneySavingsSource and the empty v3SavingsGoalsProvider with real ones that read these tables; keep the abstract types and keep tests that override them working. Fixtures: the household in the frames (nine kinds, three goals, three SIPs, ten months of entries, the September and October history in the Savings frame), plus none at all, goals only, SIPs only, brought-in only, one goal reached, one fund full.
6. Tests: migrations; each write; the four-digit folio rule; unique SIP instalment per due date; delete and stop rules; the private-commitment rule; outbox round trip; backup round trip; two-device merge; a v18 phone receiving v19 events; providers equal the fixtures.
tool/check.sh exit 0. Commit: feat(v3): savings data (schema v19).
````

## V3.6b — Savings maths

````
Do prompt V3.6b from product/PROMPTS-V3-PHASE6.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

No new screens. Read first: docs/cove-v2-handoff/01-spec/03-rules-and-maths.md ("Savings and goals"), lib/v3/savings (V3.6a), lib/v3/money (essentials: bills, EMIs, the Groceries budget), lib/v3/commitments. Open these frames only to read the numbers (rule 9), and write each number you reproduce into a test:
  - Savings, Goals tab: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-24091  (PNG docs/figma-v3/486-24091-savings-goals-tab.png)
  - Savings, Portfolio tab: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-23678  (PNG docs/figma-v3/486-23678-savings-portfolio-tab.png)
  - Goal, on track / missed a month / reached: node ids 486-24469, 486-24632, 486-24808
  - Mutual funds: node id 486-24978
  - Bring in, where you stand: node id 486-26022

Pure functions in lib/v3/savings/ with tests, using the decisions at the top of this file:
1. Put in, used, worth now, grown (amount and percent), per kind and in total. The worth rule: latest typed value plus what was put in after it; no typed value falls back to put in; PPF and fixed deposit worked out from their rate (compound monthly from each entry's date; show the formula in a comment). The portfolio order is by worth, largest first. "9 kinds · worth now" counts kinds with something in them.
2. Saved from pay for a month: SIP instalments put in that month over regular pay, the "4% of pay. 10% would be ₹51K a month." line (10% of regular pay), and the bar with its 0, 10 and 20% marks. Use the Income source's regular pay; with no regular pay, return "no pay set" and the page leaves the bar out.
3. Projection: monthly compounding at 8% a year with the handoff formula and the horizon of the December four years on; return the points for the growth chart (past months from the first entry, then future months) and the end figure ("₹20.3L by Dec '30"). Test that w0 = ₹6,48,500, sip = ₹19,000, m = 50 gives ₹20.3L, and that sip counts only SIPs that have started.
4. Goals: percent there, left to put in, "every month" (the SIP amount for that goal), months left, "Done by <month>" at the current pace, "1 behind" when a due month was missed or skipped, "By May 2027" for a goal with a SIP, "Starts 25 Nov" for one whose first SIP has not come, "No date" for one with none; the catch-up ("Put in ₹8,000 in November to catch up. Done by Jan again."); the new-goal helper ("Put in every month ₹21,429, each ₹10,715, 14 months, from November. Done by Dec 2027."); a goal reached (put in at least the amount) and the date it was reached.
5. The month-by-month strip for a goal: each month is put in, missed (dashed), now, or ahead, and "5 of 9 in" counts; "Put in ₹5,000 a month and it's done by Dec." text from what is left and the months left.
6. Emergency fund: essentials per month (bills plus EMIs plus Groceries budget, or the three-month average of the Groceries spends when no budget), the "Sized for you" amount (three months), "covers 3 weeks" or months, and the raise suggestion. "Raise the goal to" changes the goal amount only when tapped (writes through V3.6a).
7. Who put it in: per person put in and percent (Both splits evenly), for a goal and for all of Savings.
8. Coming up: the SIPs due this month and next with date, goal, kind, "Auto" or "tick", and the month total ("Wed 25 Nov · ₹29,000"); one-time savings with a maturity date inside a month; History grouped by month with month totals (October ₹25,000 in the frame; check the arithmetic against the frame) newest first.
9. The Money-page figures: "Saved" (this month's SIP total), Savings' row in "Where the pay goes", and "Saved so far" (put in); the savings snapshot for Money, replacing ZeroMoneySavingsSource's "no data".
10. Where the frames do not agree with each other (for example ₹6,48,500 and ₹6,63,500 on two frames of the same page), list each case in the report and say which date or state explains it. Do not change the maths to match a frame; list it.
11. Tests for each function with the frame numbers, a 28 and a 31 day month, a year change, no SIPs, no goals, only a one-time saving, a goal with no date, a goal reached, negative growth, and an empty home returning "no data" cleanly.
tool/check.sh exit 0. Commit: feat(v3): savings maths.
````

## V3.6c — Add a saving, add a goal, new kinds

````
Do prompt V3.6c from product/PROMPTS-V3-PHASE6.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Add · SIP: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-25574  (PNG docs/figma-v3/486-25574-add-sip.png, 393 x 1580)
  - Add · One-time: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-25715  (PNG docs/figma-v3/486-25715-add-one-time.png, 393 x 1423)
  - Add · New goal: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-25831  (PNG docs/figma-v3/486-25831-add-new-goal.png, 393 x 1003)
Prototype: docs/cove-v2-handoff/03-prototype/index.html, the + then Savings.

Build lib/v3/savings/ sheets from V3.6a and V3.6b, following the V3.2c sheet pattern and the account chips from V3.5b:
1. One sheet with a "SIP / One-time" switch at the top right. SIP: "New SIP", "Add it once. Cove counts every instalment.", "Already investing? Bring it all in →" (opens V3.6g's flow; a hidden stub until that prompt), CATEGORY chips (the nine kinds, then "+ New"), HELD WITH (typed), EVERY MONTH (amount), "Due on" (reuse the Due on picker, "25th of every month"), HOW IT GOES IN (Auto-debit / By you), PAID FROM (banks and cards from V3.5b, "+ Add account"), "Who puts in" (Both, "₹5,000 each", you, Ancy), "Starts" (date), "Remind me" ("1 day before"), the line "Auto-debit, so Cove marks it saved that day." (changes to "You tick it each month." for By you), GOAL optional chips (No goal, one chip per goal, "+ New goal"), OPTIONAL rows (Fund name, Worth now, Folio number: last four digits only), "Save SIP". One-time: "One-time saving", "Log money you put away. Cove adds it to the total.", CATEGORY, HELD WITH, AMOUNT, "On" (today by default), PAID FROM (UPI, banks and cards), "Who puts in", GOAL optional with "Counts in Savings. Pick a goal to count it there too.", OPTIONAL (Matures on, Note, Worth now), "Save saving".
2. A "New goal" sheet: "Name it and set the amount. Cove works out the rest.", NAME, HOW MUCH, "By when" ("Dec 2027"), the line "No date? Leave it, and Cove just counts what goes in.", "Who puts in", the live card "PUT IN EVERY MONTH" with the total and "EACH" (from V3.6b: "14 months, from November. Done by Dec 2027."), OPTIONAL (Already saved for it, Note), "Save goal", and the quiet link "Save and set up a SIP for it →" (opens the SIP sheet with the goal chosen). "Already saved for it" writes a bring-in style entry against the goal.
3. "+ New" kind: a small sheet with a name and, for rate-based kinds, "Grows at a rate a year" (optional). It appears as a chip immediately and in the Portfolio once it has money.
4. Edit and stop. SIPs, one-time savings and goals open in the same sheets filled in; Save changes; "Stop this SIP" keeps its history (confirm, Undo per rule 6); "Delete" only for a saving with nothing depending on it (confirm and Undo). There is no frame for these; build them from the sheet pattern and flag them in the report. Closing with something typed asks "Discard this?" (rule 6). Toast after save, 3.2 s, Undo.
5. Entry points: openAddSaving({tab, goalId}), openEditSaving(id), openAddGoal(). Add "Savings" to the + picker as the frame's Add flow shows (read the + picker frame from Phase 2; add the row only if the frames list one, otherwise leave the picker alone and say so). The round + on the Savings page (V3.6d) opens this sheet.
6. Illustrations stay out: use v3 line icons for the piggy, envelope and target spots and list them. Amounts use the mono style; the hero amount in the sheets matches the frame.
7. Add the sheets to the dev gallery with all states (empty, filled, with a goal, no accounts, many kinds, long names, 200% text).
8. Tests: both kinds save and edit, the live goal card maths, the auto-debit and by-you lines, the goal chip, the folio four-digit rule, validation (amount above zero, date), the stop and delete rules, discard, private text never logged. Goldens for the SIP, One-time and New goal sheets at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): add a saving and add a goal.
````

## V3.6d — The Savings page

````
Do prompt V3.6d from product/PROMPTS-V3-PHASE6.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Savings, Goals tab: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-24091  (PNG docs/figma-v3/486-24091-savings-goals-tab.png, 393 x 2378)
  - Savings, Portfolio tab: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-23678  (PNG docs/figma-v3/486-23678-savings-portfolio-tab.png, 393 x 2606)
  - Savings, missed saving on top: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-25090  (PNG docs/figma-v3/486-25090-missed-saving-on-top.png, 393 x 2029)
  - Savings, day one: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-35875  (PNG docs/figma-v3/486-35875-savings-day-one.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html, Money then Savings.

Build the page in lib/v3/savings/ from V3.6a and V3.6b:
1. Header: "Savings", "3 goals", the round + (opens V3.6c). Then "SAVED FROM PAY · OCTOBER" with the hero amount in full and the 0 / 10% / 20% bar with "4% of pay. 10% would be ₹51K a month." (left out when there is no regular pay).
2. The "Worth now" white card: "Values from 1 Oct >" (opens the Update values sheet from V3.6f; a stub until then), the hero worth, the growth chart (green bars up to today, dotted green bars ahead, the "Today" marker, "Nov '25" at the start, "At this pace" at the end, the end figure "₹20.3L by Dec '30"), then "Put in ₹6.01L" and "Grown +₹47.5K · 7.9%". Draw the chart with CustomPaint or the existing chart tokens from lib/v3/charts (check what V3.1 shipped); no new charting package. It must be readable with a screen reader as one sentence.
3. The Emergency fund block ("Emergency fund", "Sized for you", "₹1.8L", "covers 3 weeks", the bar with its marks, the line "Three months of rent, bills, EMIs and groceries is ₹8.92L for you two. Your ₹3L goal covers about one.", "Raise the goal to ₹8.92L" burnt, "Keep ₹3L"). It shows only when an emergency fund goal exists. The two buttons write through V3.6b's raise rule only on tap.
4. The tab switch "Goals / Portfolio" with "By what you put in" (Goals) or "9 kinds · worth now" (Portfolio). Goals: the two-up grid of goal cards (photo slot "Add a photo", name, "₹1.8L of ₹3L", the 40-tick progress bar, percent and "By May 2027", "Starts 25 Nov", "1 behind · Done by Feb 2027"), then the dashed "+ New goal". In the missed-saving frame the goal cards use a ring instead of a photo slot; build both exactly as the frames show them: photo slot when no missed saving, ring when the missed-saving card is on top (read the frames, say in the report how you decided, and list it for Saba). Portfolio: the tick strip of kinds, then a row per kind with a coloured square, the name, "Put in ₹2,20,000 · Groww" (or "7.1% a year" for PPF, "7% a year · SBI" for the fixed deposit), the worth in mono and the growth ("+₹22,500 · +10%" green; "−₹3,000 · −6%" red). Tapping a row opens the kind page (V3.6e).
5. "Coming up" (rows with date, goal, kind and "Auto" or a tick circle; the tick opens the Did you put it in sheet from V3.6f, a stub until then; when this month's SIPs are done the frame shows next month's as swipe cards with the month total "Wed 25 Nov · ₹29,000"; build both as the frames show them and say how you decided), then "History" grouped by month with month totals, newest first, "All history →".
6. "Who put it in" (the You and Ancy cards with avatars and percentages) and the "Saved together / Now / Invested" hero exactly as the missed-saving frame shows it, in the state that frame shows. Frames 1 and 2 and frame 3 do not agree on the top of the page; list the differences in the report for Saba rather than guessing which is final.
7. The missed-saving card slot on top ("Missed ₹4,000 for Amma & Appa's gift. Due Sun 25 Oct. Put it in now, or skip this month.", "Put it in", "Skip this month"); it is wired in V3.6f. Only one card shows on top, in the rule 5 order (missed payment, then missed saving, then month-end report, then payday, then statement check).
8. Day one: "Savings", "Watch it grow", "Bring in what you have, then the SIPs that keep it going.", "START HERE" with the three cards "Bring in what you have" (01), "Start a SIP" (02), "Set a goal" (03) and their one-line helpers; each opens its flow. Use v3 line icons, not the illustrations.
9. Entry points: the Money page "Savings" row, the "Saved so far" figure (V3.6i wires Money; here only add the route), Home's Savings and Goal widgets (V3.6i), the bank page SIP rows, a notification tap. The nav stays; Savings lives under the Money tab like the frames' nav pill.
10. States and performance: an empty goals tab; one goal; fifteen goals; 400 history rows, 80 kinds-and-entries scroll without jank (slivers, lazy lists). Text at 200% wraps; screen reader order reads hero, chart, emergency fund, tabs, lists. The five states (rule 5) as fixtures with tests where they change the page.
11. Tests: every section from fixtures; the empty states; totals equal V3.6b's maths; both tab states; the missed-saving layout; the stubs; text at 200%. Goldens for Goals, Portfolio, missed-saving and Day one at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): the savings page.
````

## V3.6e — A goal up close and one kind up close

````
Do prompt V3.6e from product/PROMPTS-V3-PHASE6.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Goal, on track (Wed 21 Oct): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-24469  (PNG docs/figma-v3/486-24469-goal-on-track.png, 393 x 1548)
  - Goal, missed a month (Mon 26 Oct): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-24632  (PNG docs/figma-v3/486-24632-goal-missed-a-month.png, 393 x 1702)
  - Goal, reached (Mon 25 Jan 2027): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-24808  (PNG docs/figma-v3/486-24808-goal-reached.png, 393 x 1500)
  - Holding, Mutual funds: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-24978  (PNG docs/figma-v3/486-24978-holding-mutual-funds.png, 393 x 1297)

Build both pages in lib/v3/savings/ from V3.6a and V3.6b:
1. Goal page: back, "Edit" (white pill, opens V3.6c's edit sheet), the goal name, the sub line ("Gold SIP"), "PUT IN SO FAR" with "69% THERE" and the big mono amount, "Of ₹40,000.", the tick bar with its start and end months, "LEFT TO PUT IN" ("4 more months") and "EVERY MONTH" ("On the 25th, by you"). "Next" with "In 4 days", the date, "Reminder that morning" and "Put it in already? Tick it →" (opens Did you put it in, a stub until V3.6f). "Month by month" with "5 of 9 in", the circles (put in green with a tick, missed dashed red, now black ring, ahead grey), the month labels and the catch-up or finish line. The one-time entries list ("10 Apr · One-time · You · ₹7,500 · Put in") with "All history →". "Details" with "Edit anytime": Goal, Category, Held with, Paid from, Who puts in, Remind me, each opening its edit; "Used the money? Close the goal →".
2. Missed a month: the white card on top "Missed ₹4,000 for October. Due Sun 25 Oct. Put it in now, or skip this month." with "Put it in" and "Skip this month"; the amount line becomes "Of ₹40,000. 1 behind · Done by Feb 2027." in the quiet red, the bar's end moves to Feb 2027, "Next" is next month, and the catch-up line shows. The buttons are wired in V3.6f.
3. Reached: the white card "Bought the gift? Mark it used. Cove closes the goal and takes ₹40,000 out of Savings." with "Mark it used" and "Keep it saved" (wired in V3.6h), "PUT IN" with the green "GOAL REACHED", "You did it. The gift is ready." in green (take the goal-type wording from the frame only for this goal; for other goals use a neutral "You did it."; list the wording in the report), the bar full, "YOU PUT IN" and "ANCY PUT IN" with amounts and percentages, and "Every month in. January needed just ₹500."
4. A goal with no SIP and no date ("Put in so far", "Add a saving", no month strip); an emergency fund goal (the "Sized for you" line from V3.6b); a closed goal (read only, "Used on 25 Jan 2027", "Open it again" is out of scope; say so).
5. Kind page (Mutual funds): back, the kind name, "WORTH NOW" with the hero and "PUT IN ₹2,20,000", the green "+₹22,500 · +10% grew", the white card "Values from 1 Oct. Markets moved since. Update to see today's worth." with "Update" (opens V3.6f's sheet, a stub until then; the card shows only when the typed value is older than a month), "Coming up" with the count of SIPs and rows (name, date, goal, "Auto" or "first one", amount), "History" grouped by month with totals, "All history →". For PPF and fixed deposit the "Values from" card is replaced by "Cove works this out from the 7.1% rate."; for a kind with nothing in it, a calm empty state with "Add a saving".
6. Edit pages and sheets for the Details rows are the V3.6c sheets or small pickers from the V3.2c pattern. There is no frame for them; flag them in the report.
7. "Close the goal" without using it (a goal changed its mind): confirm per rule 6 with Undo; it leaves the money in Savings, unassigned. Flag it in the report; there is no frame.
8. Performance and states: a goal with 60 months, a kind with 300 entries. Text at 200%; screen reader reads the month circles as "May, put in" and so on.
9. Tests: all three goal states from fixtures, the no-SIP goal, the emergency fund goal, the closed goal; kind page for a typed kind, a rate kind, an empty kind; numbers equal V3.6b; Edit round trips. Goldens for the three goal states and the kind page at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): goal and kind pages.
````

## V3.6f — Did you put it in, the missed saving, update values and reminders

````
Do prompt V3.6f from product/PROMPTS-V3-PHASE6.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Sheet, Did you put it in: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-25433  (PNG docs/figma-v3/486-25433-sheet-did-you-put-it-in.png)
  - Savings with the missed saving on top: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-25090  (PNG docs/figma-v3/486-25090-missed-saving-on-top.png)
  - Goal, missed a month: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-24632  (PNG docs/figma-v3/486-24632-goal-missed-a-month.png)
  - Sheet, Update values: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-25491  (PNG docs/figma-v3/486-25491-sheet-update-values.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html, Try: missed saving. Read docs/cove-v2-handoff/01-spec/04-states-and-reminders.md and lib/features/notifications/notification_copy.dart first.

1. The Did you put it in sheet: "Did you put in ₹4,000?", "Amma & Appa's gift · due today, Sun 25 Oct", "THIS GOAL SO FAR" with the month circles and "5 of 5 so far. Done by Jan 2027 if you keep going.", "Yes, I put it in" (burnt), "Not yet" and "Skip this month", the line "Not yet reminds you tomorrow. Skipping moves the goal to Feb 2027.", and "Put in a different amount →" (an amount field, then save). "Yes" writes the instalment as put in by the person who tapped, with Undo; "Not yet" schedules the next day's reminder and writes nothing; "Skip this month" writes the skipped record and moves the goal's finish; all through V3.6a. It opens from "Coming up" ticks, the goal page's "Put it in already? Tick it", the reminder and the missed card.
2. The missed-saving card: shows when a by-you SIP's due date has passed with no put in, no skip and no tick; "Put it in" opens the sheet's amount confirm; "Skip this month" skips. It goes away when acted on, and the next missed one takes its place one at a time. On Savings, the goal page, and Home (V3.6i), always one card on top in the rule 5 order. Auto-debit SIPs are marked put in on their due day by the Phase 4 rule and never produce a missed card. Test the "catch-up" case: a skipped month plus a put in the next month; and a SIP that was missed two months in a row (shows "2 behind" and the catch-up amount).
3. The Update values sheet: "What's it worth today?", "Type what your apps show. Skip any you don't know.", one row per kind that has money and is not rate-based (name, held with, "was ₹2,42,500", a mono field with a pencil, the live "+₹31,000 · +14%"), the line "PPF and the fixed deposit grow on their own. Cove works them out from the rate.", "Remind me" ("1st of every month"), "Save values". Saves one value snapshot per kind that was typed; blank rows are left alone. The page's "Values from 1 Oct" updates to the new date.
4. Reminders through the existing notification pipeline with copy in notification_copy.dart (calm, no "overdue", no red): on the SIP's due day for a by-you SIP, "₹5,000 for Goa today" named for the goal (or the kind when there is no goal; use the handoff wording from 04-states-and-reminders.md); the next day if "Not yet" was tapped; the 1st of the month (or the day the person chose) "What are your savings worth today? Update values when you have a minute."; and when a goal is reached, "Amma & Appa's gift is ready. ₹40,000 put in." (also sent to the partner, since goals are shared; the partner copy says who). The Reminders settings turn each off; add rows there if the screen lists reminders one by one. Auto-debit SIPs get no reminder except the optional "1 day before" the SIP sheet offers. Tap targets: each opens the right page or sheet. notify-partner needs a redeploy for the goal-reached notice; list it in the report, do not deploy. Flag new wording "Ancy confirms wording".
5. Tests: the sheet's every button and its writes; Undo; the missed card on a by-you SIP, none for auto-debit; skip moves the finish; two missed; Update values with blanks; the reminders (who, when, gating, off switch, none when nothing is due); two-device sync of a put in and a skip; a v18-style receiver. Goldens for the sheet, the missed card on Savings, and Update values at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): did you put it in, missed saving, update values.
````

## V3.6g — Bring in what you have

````
Do prompt V3.6g from product/PROMPTS-V3-PHASE6.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Bring in, 1 Pick what you have: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-25903  (PNG docs/figma-v3/486-25903-bring-in-1-pick.png, 393 x 666)
  - Bring in, 2 One kind (Mutual funds): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-25949  (PNG docs/figma-v3/486-25949-bring-in-2-one-kind.png, 393 x 1047)
  - Bring in, 3 Where you stand: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-26022  (PNG docs/figma-v3/486-26022-bring-in-3-where-you-stand.png, 393 x 892)
  - Savings, day one: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-35875  (PNG docs/figma-v3/486-35875-savings-day-one.png)

A three-step sheet in lib/v3/savings/ that writes through V3.6a:
1. Step 1 "What do you already have?", "1 of 3", "Pick all that apply. You'll add each one next, in a minute.", "YOU HAVE" kind chips (multi-select, "+ New"), "Cove never connects to your apps. You type what they show, once. Then Cove keeps count.", "Next · 4 to add" (the number follows the picks; disabled at zero).
2. Step 2, once per picked kind, "2 of 3", back arrow, the kind name, "1 of 4. Add them as one, or fund by fund.", HELD WITH, PUT IN SO FAR, WORTH TODAY, the live chip ("−₹16,000 · −13%" in the quiet red, "Cove works this out") with the gentle line when negative ("Down for now. That's normal for markets. Cove tracks it from today."), "STILL PUTTING IN?" with "Yes, an SIP" / "No, stopped", and when yes the rows "Every month", "Due on" and "Pays from" and "Goal"; a button "Next · Indian stocks" (the next picked kind) and the link "Add funds one by one →" (add another entry for the same kind). PPF and fixed deposit ask for the rate and "Matures on" instead of "Worth today" ("Cove works the worth out from the rate."). "Yes, an SIP" creates a SIP through the V3.6c rules at the end.
3. Step 3 "Here's where you stand", "3 of 3", "You've put away ₹3,20,000. That's the part that's yours to grow.", "YOU PUT IN" and "NOW" with the two big amounts, the tick bar, the one-line result ("−₹35,000 · −11% down, for now" or green "up"), the calm line ("Markets are down right now. You keep putting in ₹14,000 a month, and Cove shows the climb from today."; for a gain a plain equivalent; flag both as new wording), one row per kind, and "Done · go to Savings". Nothing is written until this last button; closing earlier asks "Discard this?" (rule 6). On Done, write one bring-in entry and one value snapshot per kind (and the SIPs), then open Savings. Undo in the toast removes everything this run wrote in one step.
4. Entry points: Savings day one card 01, the "Already investing? Bring it all in →" link in the SIP sheet (replace V3.6c's stub), and a "Bring in what you have" row at the bottom of the Portfolio tab. Can be run again later for a kind that is not yet in. It never duplicates a kind: bringing in a kind that already has money asks "Add to what's there?" and adds an entry, never replaces.
5. The briefcase illustration stays out; use a v3 line icon and list it. Add the flow to the dev gallery with all states.
6. Tests: pick none, one, all nine, a custom kind; the live chips with gain, loss and zero; the rate kinds; the SIP created at the end; discard writes nothing; Undo removes all; bringing in an existing kind; totals match V3.6b; text at 200%; screen reader order. Goldens for the three steps at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): bring in what you have.
````

## V3.6h — Celebrations: goal reached and fund full

````
Do prompt V3.6h from product/PROMPTS-V3-PHASE6.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Celebration, Goal reached: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-26221  (PNG docs/figma-v3/486-26221-celebration-goal-reached.png)
  - Celebration, Emergency fund full: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-26244  (PNG docs/figma-v3/486-26244-celebration-fund-full.png)
  - Goal, reached: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-24808  (PNG docs/figma-v3/486-24808-goal-reached.png)
Read how V3.4i and V3.4k built the loan-free and all-paid celebrations (lib/v3/loans/v3_loan_celebrations.dart and the bills celebration) and reuse their frame: shown once, from the page it belongs to, and silent.

1. Goal reached: the full-page card with the photo slot (dashed, "YOUR PHOTO", the goal name; the photo itself is device-local), "GOAL REACHED · 25 JAN 2027", "The gift is ready", "Amma and Appa's gift: ₹40,000 put in over 10 months.", the white card "Bought it? Mark it used. Cove closes the goal and takes ₹40,000 out of Savings." with "Mark it used" (burnt) and "Not yet", and "Ancy's goal. You both see this." Take "The gift is ready" and "Bought it?" as the wording for a gift-type goal only; for other goals use "You did it" and "Done with it?" and list this in the report as inferred.
2. "Mark it used" writes through V3.6a (the negative entry, usedOn, closedAt), shows "Used. Goal closed · Undo", then returns to Savings. "Not yet" closes the card and leaves everything; it is not shown again for that goal unless the amount is raised (a goal can be reached again only after it is edited).
3. Emergency fund full: the line-icon (no illustration), "EMERGENCY FUND · 25 MAY 2027", "Your emergency fund is full", "₹3,00,000 put away. About a month of rent, bills, EMIs and groceries." (the "About a month" figure from V3.6b), "Go for three months?", "Three months is ₹8.92L for you two. Keep the same ₹15,000 SIP and Cove moves the goal.", "Raise it to ₹8.92L" (changes the goal amount, nothing else, and moves the finish month from V3.6b) and "Keep ₹3L", and "Ancy sees this too." Fires once per fund when put in reaches the amount.
4. Trigger rules: they fire when an instalment, a one-time saving or a typed value crosses the line (put in reaching the goal), never at app start and never twice; offline phones each raise it once and the second one that merges sees it already shown (a shown-on record, written through V3.6a, synced). Both celebrations are silent: no sound, no confetti, no haptic fanfare. With reduce motion on, nothing animates at all.
5. The celebration also appears as the single card on top of Savings and the goal page until acted on (rule 5 order, after the missed-saving card).
6. Tests: each celebration from fixtures; the trigger crossing exactly at the amount, below it, and above it; shown once; the two-device case; Mark it used writes the entry and Savings totals drop by the amount; Undo restores; raise changes the goal and the finish month; text at 200%; screen reader order. Goldens for both celebrations at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): savings celebrations.
````

## V3.6i — Switch on what Phases 3 to 5 hid

````
Do prompt V3.6i from product/PROMPTS-V3-PHASE6.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). These frames were exported in earlier phases; open each through the MCP or the link and compare what the code shows today with what the frame shows:
  - Money: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-12083  (PNG docs/figma-v3/486-12083-money.png)
  - Income: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-12890  (PNG docs/figma-v3/486-12890-income.png)
  - Add income, one-time: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-12412  (PNG docs/figma-v3/486-12412-income-add-one-time.png)
  - Income, payday give it a job: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-12632  (PNG docs/figma-v3/486-12632-income-payday-give-it-a-job.png)
  - Edit salary, a raise: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-13026  (PNG docs/figma-v3/486-13026-income-edit-salary-raise.png)
  - Home: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-11462  (PNG docs/figma-v3/486-11462-home.png)
  - Home, payday after report: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-11813  (PNG docs/figma-v3/486-11813-home-payday-after-report.png)
  - Home, day one and Money, day one: node ids 486-35617 and 486-35677
  - September report and October report: node ids 486-15058 and 486-14738 (the "Put it in" card)
  - Loan-free celebration: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-23646  (PNG docs/figma-v3/486-23646-loans-celebration-loan-free.png)
  - Bank ··7781: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-34200  (PNG docs/figma-v3/486-34200-more-bank-7781.png)

Search the code for every comment that says "Phase 6" (lib/v3/money, income, reports, loans, commitments, accounts, shell) and handle each one. Do these, in this order, with a test for each:
1. Money: replace ZeroMoneySavingsSource wiring so "Saved" (this month's SIPs), the Savings row in "Where the pay goes", and "Saved so far" show real figures; the staircase of bars regains its Savings bar; the page opens Savings on tap. With no savings at all, the page looks as it does today (the "no data" closing-up).
2. Income: the one-time income sheet's "Put some aside? Optional" goal chips (writes LocalIncomes.goalRef and an allocation); the "Give ₹X a job" action and the payday "Give it a job" sheet with its Savings line and the 01..04 numbering when goals exist; the Edit salary raise card "Put half into a SIP" opens the SIP sheet (V3.6c) with half of the raise prefilled and nothing saved until the person saves; the "Change budget" action stays as the other choice. With no goals the pages look as they do today.
3. Reports: the "Put it in" card on a past month's report ("From September ₹3,820 left over. Put it into Emergency fund before it blends in.", "Put it in" / "Not now"): "Put it in" writes a one-time saving of that amount into the emergency fund (or the goal chosen; with several goals show the goal chips first) dated today, with Undo, and the card goes away. It shows once per report. With no goals it stays hidden.
4. Home: the Savings and Goal widgets in the layouts (read lib/v3/home and the widget catalogue; add them to "Add a widget" only if the frames list them), the missed-saving card in the Home top-card order, the payday card "Give it a job" and the payday notification only when at least one goal exists, and tap routes into Savings, a goal, and the Did you put it in sheet. Home day one stays as it is.
5. Loans: the loan-free celebration's "Give it a job" card ("Put half, ₹69,655, into savings...", "Save half" / "Decide on payday") now works when goals exist: "Save half" creates a SIP-prefilled sheet (the SIP sheet with half of the freed EMI) and nothing saves until the person saves; "Decide on payday" sets a payday reminder. With no goals the card stays out. Replace the `hasGoals` check with v3HasSavingsGoalsProvider.
6. Bank account page (lib/v3/accounts): add the SIP rows back to the auto-debit list and the totals (the frame's 19 auto-debits and ₹1,14,459 become reachable: the "keep in here" total includes auto-debit SIPs); the day-dot calendar and the "by" date follow. Savings commitments still never count as bills or loans anywhere else; "Keep in here" on the accounts list and the top-up reminder amount (V3.5f) follow the same total. Update the Phase 5 tests that expected the SIP-free totals and list each changed number in the report.
7. Anything else the "Phase 6" search finds: handle it or say why it stays. Savings commitments (SIPs) must never appear in Bills, Subscriptions or Loans; add a regression test over the three fixture rows (Emergency SIP, Nifty 50 Mutual Fund, Gold SIP).
8. v3 flag off: v2 is untouched; its subscription and SIP screens still work with rows that gained Phase 6 detail tables.
9. Tests for each item above in both states (no goals, goals), numbers equal V3.6b's maths, the Phase 3 and 4 numbers outside Savings do not change, and a before and after list in the report of every figure that moved on Money, Home, Income and the Bank page. Goldens for Money, Income with a job card, Home with a goal widget and the missed card, the report with "Put it in", and the bank page at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): switch on savings across money, income, home and loans.
````

## V3.6j — Phase 6 hardening and alpha 6 release

````
Do prompt V3.6j from product/PROMPTS-V3-PHASE6.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Compare after (rule 10): a final side-by-side of every frame in the Phase 6 frame list at the bottom of product/PROMPTS-V3-PHASE6.md, and of the screens changed in V3.6i (Money, Income, the payday sheet, Edit salary, Home, the report, the loan-free celebration, the bank page); list what still differs.

1. The five states (rule 5) for Savings: Today, Day one, Missed a payment (the missed-saving card), Over budget, Month end, and a goal reached and a fund full. A fixture-driven test per state that opens the page and checks the visible words and numbers.
2. Numbers agree: Savings' put in, worth now and grown equal the sums of the kind rows and of the goal cards where every entry belongs to a goal; "Saved from pay" equals Money's "Saved"; the bank page's auto-debits include the same SIPs that Coming up shows for the month; the Phase 3, 4 and 5 numbers outside Savings do not change, except the ones V3.6i listed. Across both phones: two in-memory databases exchanging events end to end for a goal, a SIP, a put in, a skip, a typed value, a bring in, mark used, and raise.
3. Data safety: the v18 to v19 migration on a copy of a realistic database (hundreds of spends, 22 bills, 19 loans, income, accounts, the three savings commitments); v15 to v18 backups restore on v19; a v19 backup on a v18 build says what happens; a v18 phone and a v19 phone exchanging events do not crash and do not lose a spend, bill, loan, income or SIP; no old SIP gained a kind or a goal by itself; no stored text has more than four digits of a folio or an account number. Write nothing to the live Supabase project; list every migration file and say it is not applied, and list the notify-partner redeploy that is needed.
4. Accessibility like V3.5g: screen reader names and order on every new screen and sheet (the chart read as one sentence, the month circles, the rings), text at 200%, tap targets 44 x 44, reduce motion, no colour-only meaning (gains and losses carry the sign and the words). Add the new screens to the contrast and text-scale tests.
5. Responsive at 320/411/840: no overflow; long goal names wrap; 15 goals and 400 history rows scroll smoothly.
6. Performance on the profile-mode benchmark from V3.1g-fix: the Savings page with 15 goals and 400 entries, the growth chart redraw, a kind page with 300 entries, the Add a saving sheet; report the frame times. If no device is safely available, say so plainly (as in V3.5g), run the desktop figure labelled as such, and never run flutter drive against Saba's phone without --keep-app-running (an uninstall would wipe his data). Fix jank before reporting.
7. Privacy and tone: no savings amounts in logs, crash reports or analytics events; notifications carry the goal name and amount only as the copy defines. A grep test that no new user-facing string contains "overdue", "kept", "fixed costs", "went out" or "came in". List every string flagged "Ancy confirms wording" in one place in the report.
8. Release: version 3.0.0-alpha.6+8 in pubspec, kCoveCurrentAppVersion and the About display together (tool/check_version.dart must pass). Changelog entry (Outcome and Under the Hood): schema v19, Savings, goals, SIPs, bring in what you have, values, the missed saving, the celebrations, everything switched on in Money, Income, Home, the report, the loan-free card and the bank page; what still looks v2 (Time, More, Profile, Documents); what waits on later phases (illustrations: Phase 9; the More tab: Phase 8). A new product/ROLLOUT_V3_ALPHA6.md for Saba: Back up now on both phones, adb install -r, never uninstall, what to try (bring in what you have, add a SIP and a goal, put one in, miss one and skip it, update values, reach a goal and mark it used, give a payday a job, put a report's leftover in), what still looks v2, the five migrations that are still unapplied (budget-month, income, reports, commitments, accounts) plus the new savings one, the notify-partner redeploy, and the list of frames that did not exist (edit goal, edit SIP, stop, delete, close without using).
9. Build the release APK and print the install commands; do not install.
10. Report the numbers: files added, tests added, goldens added, check.sh result, frame times.
tool/check.sh exit 0. Commit: release: v3-alpha.6.
````

## What comes next
Phase 7: Time (about 12 prompts). It replaces the v2 calendar with the v3 Time tab: plans, routines, habits, free together and clashes, and the Time bought line on service bills. It starts after alpha.6 has been lived with.

## Phase 6 frame list (Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove")
Exports are in `docs/figma-v3/` (1x, 393 wide). Link: `https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=` plus the node id with a dash.
| Frame | Node | PNG | What it is |
|---|---|---|---|
| Savings, Portfolio tab | 486:23678 | `486-23678-savings-portfolio-tab.png` | Hero, worth now chart, emergency fund, kinds list |
| Savings, Goals tab | 486:24091 | `486-24091-savings-goals-tab.png` | Same top, goal cards grid |
| Goal, on track | 486:24469 | `486-24469-goal-on-track.png` | A goal up close, 21 Oct |
| Goal, missed a month | 486:24632 | `486-24632-goal-missed-a-month.png` | Missed card on top, 1 behind |
| Goal, reached | 486:24808 | `486-24808-goal-reached.png` | Reached, Mark it used card |
| Holding, Mutual funds | 486:24978 | `486-24978-holding-mutual-funds.png` | One kind: worth, coming up, history |
| Savings, missed saving on top | 486:25090 | `486-25090-missed-saving-on-top.png` | Goals tab with the missed card, saved together |
| Sheet, Did you put it in | 486:25433 | `486-25433-sheet-did-you-put-it-in.png` | Yes / Not yet / Skip |
| Sheet, Update values | 486:25491 | `486-25491-sheet-update-values.png` | Type today's worth per kind |
| Add, SIP | 486:25574 | `486-25574-add-sip.png` | New SIP sheet |
| Add, One-time | 486:25715 | `486-25715-add-one-time.png` | One-time saving sheet |
| Add, New goal | 486:25831 | `486-25831-add-new-goal.png` | New goal sheet |
| Bring in, 1 Pick | 486:25903 | `486-25903-bring-in-1-pick.png` | What do you already have |
| Bring in, 2 One kind | 486:25949 | `486-25949-bring-in-2-one-kind.png` | Mutual funds entry |
| Bring in, 3 Where you stand | 486:26022 | `486-26022-bring-in-3-where-you-stand.png` | Summary |
| Celebration, Goal reached | 486:26221 | `486-26221-celebration-goal-reached.png` | The gift is ready |
| Celebration, Fund full | 486:26244 | `486-26244-celebration-fund-full.png` | Go for three months |
| Savings, day one | 486:35875 | `486-35875-savings-day-one.png` | Start here |
Frames from Phases 3 to 5 that V3.6i switches on: Money `486-12083`, Income `486-12890`, one-time income `486-12412`, payday Give it a job `486-12632`, Edit salary raise `486-13026`, Home `486-11462`, Home payday after report `486-11813`, September report `486-15058`, October report `486-14738`, loan-free celebration `486-23646`, Bank ··7781 `486-34200`, Home day one `486-35617`, Money day one `486-35677` (PNG names as in `docs/figma-v3/`). The "card" components for goals, "Values last updated", and the SIP rows appear inside the frames above; there are no separate frames for them. There is no frame for editing or stopping a goal or SIP.
