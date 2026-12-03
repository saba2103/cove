# Cove v3 — Phase 2 (Add flows, Spends, budgets): prompts for Antigravity

*26 Nov 2026.* Design source: Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove" (`437:33077`), final. Plan: `claude/cove-v3-poa.md` (in the Cove project). Phase 0 and Phase 1 are done and installed as `3.0.0-alpha.1+3`.

**Read first, every prompt.** Rules 1 to 11, "Reference values read from Figma", the decisions list and the "Version" section at the top of `product/PROMPTS-V3-PHASE0-1.md` apply to every prompt here, unchanged. That includes LOOK FIRST (rule 9), COMPARE AFTER (rule 10) and the report file with its four header lines (rule 11). The Phase 2 frame list is at the bottom of this file. The queue runner sends you one prompt at a time; the earlier doc is still the rule book.

## What Phase 2 builds
The + picker and the Add a spend flow, then the whole Spends page, then budgets (one per month, one per category, with history). Spends in Cove are day-to-day spends: bills, EMIs and transfers are not counted in them (the budget card says so).

## Decisions for this phase (Saba, 26 Nov 2026)
- **Data in the frames is placeholder** (rule from Phase 0). Names like "Namdhari's" or "Diwali gifts for Amma, Appa", all amounts and dates are examples.
- **Things that need Income (Phase 3) are hidden until it exists.** The "Money left" row on the add keypad, and any "From your pay" section, do not render in Phase 2. Do not fake them. Test that they are absent.
- **No illustration artwork yet.** The Spot frames (Spends day one, Budget held, Runs out soon) are empty placeholders in Figma. Do not draw art and do not show the dashed placeholder in a release build (the V3.0f guard fails). Leave the illustration slot out of the layout in Phase 2 and list each place where a slot would go. Real artwork is a Phase 9 task.
- **Budget history.** A month's budget never changes after the month ends unless that month is edited. Editing this month does not rewrite last month.
- **Categories (Saba, 26 Nov, after V3.2b).** Keep every category that exists today: the predefined v2 ones and any custom ones found in the expense data (Entertainment, Shopping, General and so on). Add the eight v3 categories (Travel, Groceries, Health, Eating out, Home, Fuel, Gifts, Pets, colours in the Reference values) as new ones where they do not already exist. Nothing is deleted, renamed, merged or remapped, and old spends keep their category. Everywhere a category list appears (Add chips, the Categories tab, the stacked bar, filters, budget setup) show the eight v3 first, in the frame's order, then the others by spend count. A category outside the eight uses the colour it has in v2; if it has none, use the neutral `mid` token, never an invented hue. `v3UnmappedSpendCategoriesProvider` from V3.2b supplies the others. The category list gets reworked and finalised later (Phase 9); build so the list is one source, not hard-coded eight.
- **Add-time notes.** When a spend would take both the category and the month over budget, the category note shows (the handoff checks the month first; Saba chose the category).
- The v3 shell flag from V3.1a still gates everything: with it off, v2 Spends and Add are untouched and their tests and goldens stay green.
- Never apply anything to the live Supabase project. Relay changes are migration files in the repo, applied by Saba.

## Version
Phase 2 ends as `3.0.0-alpha.2+4` (display `v3-alpha.2`), set in V3.2l, with the same three places changed together.

---

## V3.2a — Budgets data: schema v14

````
Do prompt V3.2a from product/PROMPTS-V3-PHASE2.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

No Figma frame for this one (data only). Read how the single monthly budget works today first:
lib/features/expenses/monthly_budget_controller.dart, LocalHomes.monthlyBudget, the secure-storage
fallback, MonthlyBudgetNotifier.updateFromRemote, the outbox event that carries it, and the backup
and restore code. Say in 5 to 10 lines what you found before writing code.

1. Drift schema v14 (additive, with a snapshot in drift_schemas/ and a migration test from v13 and
   from v12). One new table, LocalBudgetMonths: homeId, month ('YYYY-MM'), total (nullable real),
   categoryJson (text, a map of category id to amount), updatedAt, updatedBy. Primary key homeId+month.
2. Reading rule, in one pure function: the budget for month M is the row for M; if none, the latest
   row before M (a budget carries forward); if none, the old LocalHomes.monthlyBudget as the total
   with no category amounts. Past months are never changed by editing a later month.
3. Writing: setting a budget for month M writes only M. Keep the old monthlyBudget column and its
   readers working (v2 still reads it): when the v3 flag is on and the total of the current month
   changes, also write it to LocalHomes.monthlyBudget so v2 and the widgets stay right.
4. Sync: it travels like every other record, through the existing outbox, applied-events and
   tombstone patterns, to the other phone. If the relay needs a new event type or a column, add a
   migration file under supabase/migrations/ and the client code, but do not apply it anywhere.
   Both phones on different builds must not crash: an unknown event type is ignored, as today.
5. Backup and restore include the new table. A v14 backup restores on v14; say what happens when a
   v14 backup meets a v13 build (we already know v13 into v12 does not work; do not try to fix that).
6. Privacy: budgets are shared home data, no change to rule 7.
7. Tests: migration up from v13 and v12; the reading rule (own month, carry-forward, legacy
   fallback, past month untouched); outbox round trip; backup round trip; two-device merge where
   both edit the same month (last write wins, as the other records do).
tool/check.sh exit 0. Commit: feat(v3): per-month and per-category budgets (schema v14).
````

## V3.2b — Spend maths and controllers

````
Do prompt V3.2b from product/PROMPTS-V3-PHASE2.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Pure logic and providers, no screens. Read 01-spec/03-rules-and-maths.md and 04-states-and-reminders.md
in docs/cove-v2-handoff/ first, and the expense code in lib/features/expenses/. Then open these frames
only to read the numbers and words they show (rule 9), and say what each number is computed from:
  - Spends header and budget card (heading over): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-13469  (PNG docs/figma-v3/486-13469-spends-v2-heading-over.png)
  - Spends, over budget: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-14549  (PNG docs/figma-v3/486-14549-spends-v2-over-budget.png)
  - Celebration: budget held: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-15440  (PNG docs/figma-v3/486-15440-spends-celebration-budget-held.png)
  - Add a spend, step 1: How much: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-15469  (PNG docs/figma-v3/486-15469-add-spend-1-how-much.png)
  - Big spend, small pause: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-15924  (PNG docs/figma-v3/486-15924-add-spend-big-spend-small-pause.png)
  - Takes the month over budget: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-14414  (PNG docs/figma-v3/486-14414-add-spend-takes-you-over-budget.png)
  - Takes a category over budget: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-14477  (PNG docs/figma-v3/486-14477-add-spend-takes-category-over-budget.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html#today and #over, the Spends page.

Build a lib/v3/spends/ folder with one pure, well-tested module and Riverpod providers on top:
1. Month totals: spent so far (day-to-day spends only; bills, EMIs and transfers excluded), budget
   (from V3.2a), left, your pace (spent per day so far), keep-to (left divided by days remaining),
   runs-out date (when the current pace passes the budget; null if it will not), over-budget state.
   Use the handoff's rules for rounding and for the first days of a month.
2. Who spent: share per person with largest-remainder rounding so the two sum to 100.
3. Per-category rows: spend count, total, share, left or over against its category budget, sorted by total.
4. Biggest spends (top three by amount, plus "43% of all spends" style share) and the full list for See all.
5. Daily series for the Daily tab, with a day total and the cumulative line.
6. Add-time hints, as pure functions the Add flow calls later: (a) "That's N days of budget" for a big
   spend (take the threshold and wording from the frame and the handoff; if neither gives a threshold,
   stop and list it, do not invent one), (b) "This takes October ₹840 over budget" and "This takes Eating out
   ₹350 over its ₹4,000 budget" with the amounts computed from the live month, (c) "Last time ₹842" for a
   repeated title, (d) same-spend detection: same title (ignoring case and spaces) and same amount today.
   "Money left" is NOT built (Income, Phase 3).
7. Fixtures for the five states (Today, Day one, Missed a payment, Over budget, Month end) as rule 5
   asks, used by tests now and by the screens later.
8. Tests for every function above, including the edge cases: no budget set, budget 0, first day of the
   month, 31-day and 28-day months, a spend dated in another month, deleted spends, transfers, a category
   without a budget, negative left, amounts with paise.
Do not build the amount formatting again: call CoveAmount from V3.0b.
tool/check.sh exit 0. Commit: feat(v3): spend maths and providers.
````

## V3.2c — The + picker and the Add sheet frame

````
Do prompt V3.2c from product/PROMPTS-V3-PHASE2.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - The + picker (Spend / Saving / Plan / To-do, Add again): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-11897  (PNG docs/figma-v3/486-11897-add-picker.png)
  - Add again: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-15859  (PNG docs/figma-v3/486-15859-add-spend-add-again.png)
  - Same spend 2: Added already?: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-16202  (PNG docs/figma-v3/486-16202-same-spend-2-added-already.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html#today, tap the + button; then Try "Add a spend".

The v3 + button currently opens the existing v2 Add flow (V3.1a). Replace that, with the v3Shell flag
on, by a v3 sheet flow. Flag off keeps v2 exactly.
1. The + picker sheet (V3Sheet, radius 24 on top, drag handle): the four types Spend, Saving, Plan,
   To-do as in the frame, and the "Add again" row with the last spends. Only Spend is built in this
   phase. Saving, Plan and To-do open the EXISTING v2 add flows for those types, inside a v3 sheet
   frame, until their phases; say so in the report.
2. The Add sheet frame all four types share: the header with the type icon and "New spend · 1/2",
   the back chevron, drag-down to close, and the "Discard this?" guard from rule 6 (only when
   something is typed). Take the exact copy from the frames and 05-copy.md.
3. "Add again": the list of recent spends to repeat (title, amount, category, who, how), built from
   the user's own records. Tapping one opens the Add a spend sheet filled in on its last step
   ("Add again" frame): title as heading, "Last time ₹842" line, the keypad, "Save spend". The
   amount starts empty. No new data is stored for this.
4. Where the keypad lives: build one V3Keypad widget (digits, point, backspace, as in the frame, 44 x 44
   minimum targets) in lib/v3/widgets/ for the next prompts, with a golden and a test.
5. Tests: open and close, discard guard, drag to close, back, the flag off path, Add again opens
   prefilled, keypad input and backspace. Goldens at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): add picker, add sheet frame and keypad.
````

## V3.2d — Add a spend, step 1: how much

````
Do prompt V3.2d from product/PROMPTS-V3-PHASE2.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Add a spend, step 1: How much: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-15469  (PNG docs/figma-v3/486-15469-add-spend-1-how-much.png)
  - Takes the month over budget: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-14414  (PNG docs/figma-v3/486-14414-add-spend-takes-you-over-budget.png)
  - Takes a category over budget: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-14477  (PNG docs/figma-v3/486-14477-add-spend-takes-category-over-budget.png)
  - Big spend, small pause: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-15924  (PNG docs/figma-v3/486-15924-add-spend-big-spend-small-pause.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html#over, Try "Add a spend" (the over-budget notes show there).

Step 1 of the Spend sheet from V3.2c: "How much?", the big amount, the category chips, the keypad
and Next.
1. The amount reads as you type in Space Mono Cove at the mono big readout size, with Indian grouping,
   the ₹ at the size the frame shows, and a blinking caret as in the frame. Two decimals at most.
   Paise are kept. A leading zero and a second point are ignored. Amounts above ₹1 crore are refused with a
   quiet shake and no copy beyond the frame's.
2. Category chips in one scrolling row with each category's colour dot, the selected one outlined.
   Default selection and ordering as in the handoff (recent first if the handoff says so; otherwise the
   frame's order). A category is required to move on. The chips cover every category (the eight v3 first, then the others, see "Categories" in the decisions above), not only the eight in the frame.
3. The live notes line under the amount, from V3.2b: the "big spend" line, the "takes the month over
   budget" line and the "takes <category> over its budget" line, with the burnt colour the frames use.
   One note at a time; the category note wins if both apply. Nothing shows when no budget is set.
   "Money left" is not built (Income, Phase 3): the row is absent and a test says so.
4. Next is the burnt button, disabled until there is an amount above zero and a category. It
   goes to step 2 (built next; for now push a stub that says "step 2" in debug only, and tell me).
5. Rule 6 behaviour: back goes to the picker, close with an amount typed asks "Discard this?".
6. Tests for each state in the frames (plain, big-spend note, month over, category over, no budget,
   disabled Next) and goldens at 320/411/840. Test the live note updates as the amount changes.
tool/check.sh exit 0. Commit: feat(v3): add a spend, how much.
````

## V3.2e — Add a spend, step 2 and saving

````
Do prompt V3.2e from product/PROMPTS-V3-PHASE2.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Add a spend, step 2: whose and how: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-15535  (PNG docs/figma-v3/486-15535-add-spend-2-whose-and-how.png)
  - When picker: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-15590  (PNG docs/figma-v3/486-15590-add-spend-2a-when-picker.png)
  - Note: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-15713  (PNG docs/figma-v3/486-15713-add-spend-2b-note.png)
  - Same spend 1: ready to save: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-16147  (PNG docs/figma-v3/486-16147-same-spend-1-ready-to-save.png)
  - Same spend 2: Added already?: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-16202  (PNG docs/figma-v3/486-16202-same-spend-2-added-already.png)
  - Same spend 3: Not added (toast on Spends): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-16228  (PNG docs/figma-v3/486-16228-same-spend-3-not-added.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html#today, Try "Add a spend", all the way through.

Step 2 of the Spend sheet and the save.
1. Header line "₹2,491 on Gifts". WHOSE: Both, You, Ancy chips with the avatars and the line under them
   ("Counts as Ancy's." and the "Both" wording from the frame and the handoff). The people are the real
   people of the home; names, avatars and the "You" side come from the profile. Defaults as in the handoff.
2. PAID WITH chips: UPI, Card ··4521, Cash, Bank transfer. Only the methods the app really stores
   (upi, card, cash, bank transfer as the existing paymentMethod values). Cards with a last four do not
   exist until Phase 5: show the plain "Card" chip and say so in the report. The frame's "··4521" is placeholder.
3. When row ("Today, 6:30 PM") opens the When picker (frame s2a) as a sheet: today, yesterday, pick a date,
   time. Past dates are allowed, future dates are not (say what the handoff says).
4. Note row opens the Note sheet (frame s2b). Note is the title of the spend: the existing title field.
   A note is optional; a spend with no note uses its category name as its title, as v2 does.
5. Save spend (burnt): writes the expense through the EXISTING add path (the same outbox event, the
   same activity entry and partner notification as v2; do not fork the write). Then closes the sheet and
   shows the toast with Undo (3.2 s, rule 6). Undo removes it the way v2's undo does.
6. Same-spend guard (frames same1, same2, same3): when Save finds the same title and amount already
   added today, show the "Added already?" sheet with the existing spend, "Add it again" and "Don't add".
   Don't add closes without saving and shows the toast "Not added. The first one stays." on the Spends
   page. Use the detector from V3.2b.
7. After a successful save the "Add again" list from V3.2c includes it.
8. Tests: save writes exactly one expense and one outbox event, same as v2; each payer choice; each
   method; the When picker; the guard both ways; undo; discard. Goldens for step 2, When picker, Note,
   Added already, at 320/411/840. Run the real v2 add tests too: they must still pass with the flag off.
tool/check.sh exit 0. Commit: feat(v3): add a spend, whose and how, and save.
````

## V3.2f — Spends page: header, budget card, who spent

````
Do prompt V3.2f from product/PROMPTS-V3-PHASE2.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Spends header and budget card (heading over): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-13469  (PNG docs/figma-v3/486-13469-spends-v2-heading-over.png)
  - Spends, over budget: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-14549  (PNG docs/figma-v3/486-14549-spends-v2-over-budget.png)
  - Spends, day one: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-15382  (PNG docs/figma-v3/486-15382-spends-day-one.png)
  - Same spend 3: Not added (toast on Spends): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-16228  (PNG docs/figma-v3/486-16228-same-spend-3-not-added.png)
("Same spend 3" shows the whole Spends page with the toast; use it as the reference for the full layout.)
Prototype: docs/cove-v2-handoff/03-prototype/index.html#today and #over, the Money tab, Spends.

The Money tab shows the v2 expenses screen inside the shell today (V3.1a). Build the v3 Spends page
in lib/v3/spends/ and show it as the Money destination when the flag is on. Money overview (Phase 3)
will sit above it later; for now Money opens Spends directly.
1. Header: "Spends" page title, the month pill with a chevron (opens the month picker in V3.2j; for now
   it opens a sheet that says nothing and closes, in debug only), the search button (V3.2j).
2. The budget card ("SPENT IN OCTOBER", "Edit budget", the big spent figure in full with Indian grouping and
   "/ ₹50,000" beside it, the line "Day-to-day spends. Bills and EMIs not included.", the arc gauge from
   V3.0d with the Today marker and the "Runs out 27 Oct" label, then Left / Your pace / Keep to). Use
   the V3.0d gauge; if the frame needs a variant it lacks, add it there and say so.
   Heading-over variant: when spending is ahead of pace, the card heading and gauge change as in frame
   486:13469; when over budget, as in 486:14549. All numbers come from V3.2b.
3. Who spent: two cards (You, Ancy) with avatar, share and the amount, from V3.2b.
4. Tabs "Categories / Daily / All" with the count on the right, as chips (rule: chips 36 tall). Only the
   Categories tab body is built next prompt; here the tabs switch between three stub bodies.
5. "Edit budget" opens the budget setup sheet (V3.2k); for now a stub.
6. Day one (frame 486:15382): no spends yet shows the empty card and an empty body with the frame's
   words and no illustration (leave the slot out, say where it would sit). "Add your first spend" style
   copy from the frame only.
7. Tapping the Money tab while on Spends scrolls to top (rule 6). Pull-to-refresh is not needed.
8. Tests and goldens for Today, Day one, heading over, Over budget at 320/411/840 (fixtures from
   V3.2b). Flag off leaves v2 untouched.
tool/check.sh exit 0. Commit: feat(v3): spends page header and budget card.
````

## V3.2g — Spends: categories, biggest spends, bills block, category detail

````
Do prompt V3.2g from product/PROMPTS-V3-PHASE2.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Same spend 3: Not added (toast on Spends): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-16228  (PNG docs/figma-v3/486-16228-same-spend-3-not-added.png)
  - Category detail (Eating out): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-13978  (PNG docs/figma-v3/486-13978-spends-category-eating-out.png)
  - Spends, over budget: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-14549  (PNG docs/figma-v3/486-14549-spends-v2-over-budget.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html#today, Money, Spends, tap a category.

1. The Categories tab body: the stacked colour bar (the eight category colours), then one row per
   category: colour square, name, "<n> spends", amount right-aligned, the share in percent (largest
   remainder, V3.2b), and the second line "<n> spends · ₹3,370 left of ₹12,000" or "₹350 over ₹4,000"
   in burnt when over. A category with no budget shows only the count. Categories outside the eight appear as rows after the eight, with their own colour (see decisions), and are part of the stacked bar and the shares. Amounts short form as rule 3
   except where the frame shows the full figure (follow the frame, say which).
2. "Biggest spends" block: the top three with the 01 02 03 numbers in Space Mono Cove, title, category dot,
   date and who, the amount, the share line "43% of all spends" and "See all" (opens the All tab filtered
   to nothing, sorted by amount).
3. The Bills block at the foot of the page (frame same3): "Bills ₹1,45,907 a month", "21 of 22 paid",
   "₹3,600 to go", the next bill due with its day and kind, and "All bills" (goes to the existing v2 bills
   screen until Phase 4). Data comes from the existing commitments records; build only what exists, show
   nothing for what does not, and list gaps.
4. Category detail (frame 486:13978): tap a category row, a page or sheet as the frame shows, with its
   spends, its budget line and its small bar. Back and swipe back work.
5. Tests and goldens for Today, Over budget, a category over budget, a category with no budget,
   Day one (the Categories tab is empty) at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): spends categories, biggest spends, bills block.
````

## V3.2h — Spends: Daily and All tabs, the day sheet

````
Do prompt V3.2h from product/PROMPTS-V3-PHASE2.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Daily tab: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-13618  (PNG docs/figma-v3/486-13618-spends-v2-daily-tab.png)
  - Spends tab (All): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-13798  (PNG docs/figma-v3/486-13798-spends-v2-spends-tab.png)
  - Day sheet: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-13246  (PNG docs/figma-v3/486-13246-spends-day-sheet.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html#today, Money, Spends, the Daily and All tabs.

1. Daily tab (frame 486:13618): the daily chart from V3.0d for the month (day bars and the pace line as
   the frame shows) and the list of days with their totals. A day with nothing is quiet. Today is
   marked. Tap a day to open the day sheet.
2. All tab (frame 486:13798; called the Spends tab in the Figma name): every spend of the month as rows
   grouped by day, newest first, using V3Row: title, category dot, who and how, amount. Long lists must
   scroll smoothly (use a lazy list, and check the frame time like V3.1g did).
3. Day sheet (frame 486:13246): that day's spends, the day total, "Add a spend" for that day if the frame
   has it. Rows open the spend detail (V3.2i).
4. Tests and goldens: Today with spends on many days, a month with one spend, Day one, a very long month
   (a few hundred spends: assert the list builds lazily), at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): spends daily and all tabs, day sheet.
````

## V3.2i — Spend detail, edit and delete

````
Do prompt V3.2i from product/PROMPTS-V3-PHASE2.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Spend detail: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-14023  (PNG docs/figma-v3/486-14023-spends-spend-toit.png)
  - Edit spend sheet: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-14073  (PNG docs/figma-v3/486-14073-spends-edit-spend-sheet.png)
  - Delete this spend: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-14128  (PNG docs/figma-v3/486-14128-spends-delete-this-spend.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html#today, Money, Spends, tap a spend, Edit, Delete.

1. Spend detail (frame 486:14023): title, amount, category, who, how, when, the note, who added it, and
   the actions the frame shows (Edit, Delete). Use the v3 row and section pieces.
2. Edit sheet (frame 486:14073, already in the V3.0c components): the same fields as Add, on one sheet,
   saved through the EXISTING edit path (one outbox event, activity entry, partner notification). Because
   the spend is shared, the sheet carries "Ancy will see this change" as in the handoff when the other
   person is affected. Closing with changes asks "Discard this?".
3. Delete (frame 486:14128): the "Delete this spend" confirmation sheet, then the existing delete path
   with a tombstone, and the toast with Undo (3.2 s). Undo restores it exactly (same id, same date).
4. After any edit or delete the Spends page numbers, the budget card and the Add again list update
   straight away with no flicker.
5. Tests: edit each field, delete and undo, tombstone and outbox events identical to v2's, the partner
   sees the change (two-device test with the in-memory relay if one exists), discard guard. Goldens for
   the detail, the Edit sheet and the delete sheet at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): spend detail, edit and delete.
````

## V3.2j — Search, filter, month picker

````
Do prompt V3.2j from product/PROMPTS-V3-PHASE2.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Search: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-14166  (PNG docs/figma-v3/486-14166-spends-search.png)
  - Filter: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-14221  (PNG docs/figma-v3/486-14221-spends-filter.png)
  - Month picker: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-14713  (PNG docs/figma-v3/486-14713-spends-month-picker.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html#today, Money, Spends, the search button and the month pill.

1. Search (frame 486:14166): the search page from the header button, searching title, note, category and
   amount across all months, results as rows, an empty result with the frame's words, back to Spends.
   Debounced, local, no network.
2. Filter (frame 486:14221): the filter sheet (category, who, how, date range, amount range as the frame
   shows) opened from where the frame puts it, applied to the All tab and shown as a removable chip row.
   Clear all. Filters never change the budget card, which always shows the whole month.
3. Month picker (frame 486:14713): the month pill opens the sheet with the months that have spends or a
   budget; choosing one shows that month's Spends with its own budget (V3.2a reading rule, so an old month
   shows the budget it had). The current month cannot be left blank. Future months are not offered.
4. Switching month keeps the tab and scroll top. The Money tab tap returns to the current month.
5. Tests: search matching and ordering, each filter, combinations, month history (an old month keeps its
   old budget after this month's budget changes), empty states. Goldens for each sheet at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): spends search, filter and month picker.
````

## V3.2k — Budget setup, over budget and the celebration

````
Do prompt V3.2k from product/PROMPTS-V3-PHASE2.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Budget setup: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-14304  (PNG docs/figma-v3/486-14304-spends-budget-setup.png)
  - Spends, over budget: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-14549  (PNG docs/figma-v3/486-14549-spends-v2-over-budget.png)
  - Celebration: budget held: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-15440  (PNG docs/figma-v3/486-15440-spends-celebration-budget-held.png)
  - Spends header and budget card (heading over): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-13469  (PNG docs/figma-v3/486-13469-spends-v2-heading-over.png)
  - Spends, day one: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-15382  (PNG docs/figma-v3/486-15382-spends-day-one.png)
Prototype: docs/cove-v2-handoff/03-prototype/index.html#over and #monthend (the budget held celebration).

1. Budget setup sheet (frame 486:14304), opened from "Edit budget": the monthly total and the per-category
   amounts (one line per category that exists, the eight first, then the others), with a running sum and any gap against the total as the frame shows. Saves to the current
   month through V3.2a (this month only; the sheet says what the frame says about future months). A
   budget of zero or empty means "no budget": the card shows spent only and the live notes stay quiet.
   Toast with Undo on save (rule 6). "Discard this?" when closing with changes.
2. First-time setup from Day one: the empty card offers the budget setup as the frame shows. Suggest
   no numbers (never invent), but a "last month's budget" shortcut is allowed when one exists.
3. Over budget (frame 486:14549): the Spends page in the over-budget state, every number from V3.2b:
   minus sign rule 3, "₹2,340 over budget" wording, burnt only where the frame has it. The Home Spent
   widget and the Home headline must agree with this page; add a test that feeds one fixture to both
   and compares the visible numbers.
4. The "Budget held" celebration (frame 486:15440): shown once, at the first open after a month ends where
   the total stayed within budget. Silent: no sound, no haptic beyond a tap (decision 3). Dismiss
   marks it seen (device-local flag, per month). No illustration artwork yet: leave the slot out and
   say so in the report. Month end is the only trigger; do not show it mid-month.
5. Tests: setup save and undo, history (editing this month leaves last month), zero budget, the
   celebration shown once and not again, not shown when the month went over, the Home and Spends numbers
   agree. Goldens for the setup sheet, Over budget and the celebration at 320/411/840.
tool/check.sh exit 0. Commit: feat(v3): budget setup, over budget and budget held.
````

## V3.2l — Phase 2 hardening and alpha 2 release

````
Do prompt V3.2l from product/PROMPTS-V3-PHASE2.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Compare after (rule 10): a final side-by-side of every frame in the Phase 2 frame list below (the table at the bottom of product/PROMPTS-V3-PHASE2.md); list what still differs.

1. The five states (rule 5) end to end for Add and Spends: Today, Day one, Missed a payment, Over budget,
   Month end. A fixture-driven test per state that opens the page and checks the visible words and numbers.
2. Accessibility like V3.1g: screen reader names and order on every new screen and sheet, text at 200%
   (nothing clipped, no overflow), tap targets 44 x 44, reduce motion for the gauge and the celebration.
   Add the new screens to the contrast and the text-scale tests.
3. Responsive at 320/411/840: no overflow anywhere in Phase 2 screens; the keypad stays reachable at 320.
4. Performance: the Spends page with 400 spends, the All tab scroll and the Add sheet open time on the
   profile-mode benchmark from V3.1g-fix; report the frame times. Fix jank before reporting.
5. Release: version 3.0.0-alpha.2+4 in pubspec, kCoveCurrentAppVersion and the About display together
   (tool/check_version.dart must pass). Changelog entry (Outcome and Under the Hood): schema v14, budgets
   per month and per category, the new Add a spend, the new Spends, no illustrations yet, Money left and
   From your pay waiting for Income. Update product/ROLLOUT notes: a new product/ROLLOUT_V3_ALPHA2.md for
   Saba (Back up now on both phones, adb install -r, never uninstall, what to try, what still looks v2).
6. Build the release APK and print the install commands; do not install.
7. Report the numbers: files added, tests added, goldens added, check.sh result, frame times.
tool/check.sh exit 0. Commit: release: v3-alpha.2.
````

## What comes next
Phase 3: Income, Money overview and the reports (about 8 prompts). It starts after alpha.2 has been lived with for a day or two. Phase 3 also adds the "Money left" row to the Add keypad and "From your pay", and completes Day one Home (START HERE cards).

## Phase 2 frame list (Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove")
Exports are in `docs/figma-v3/` (1x, 393 wide). Link: `https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=` plus the node id with a dash.
| Frame | Node | PNG | What it is |
|---|---|---|---|
| The + picker (Spend / Saving / Plan / To | 486:11897 | `486-11897-add-picker.png` | The + picker (Spend / Saving / Plan / To-do, Add again) |
| Add a spend, step 1 | 486:15469 | `486-15469-add-spend-1-how-much.png` | Add a spend, step 1: How much |
| Add a spend, step 2 | 486:15535 | `486-15535-add-spend-2-whose-and-how.png` | Add a spend, step 2: whose and how |
| When picker | 486:15590 | `486-15590-add-spend-2a-when-picker.png` | When picker |
| Note | 486:15713 | `486-15713-add-spend-2b-note.png` | Note |
| Add again | 486:15859 | `486-15859-add-spend-add-again.png` | Add again |
| Big spend, small pause | 486:15924 | `486-15924-add-spend-big-spend-small-pause.png` | Big spend, small pause |
| Same spend 1 | 486:16147 | `486-16147-same-spend-1-ready-to-save.png` | Same spend 1: ready to save |
| Same spend 2 | 486:16202 | `486-16202-same-spend-2-added-already.png` | Same spend 2: Added already? |
| Same spend 3 | 486:16228 | `486-16228-same-spend-3-not-added.png` | Same spend 3: Not added (toast on Spends) |
| Takes the month over budget | 486:14414 | `486-14414-add-spend-takes-you-over-budget.png` | Takes the month over budget |
| Takes a category over budget | 486:14477 | `486-14477-add-spend-takes-category-over-budget.png` | Takes a category over budget |
| Spends, day one | 486:15382 | `486-15382-spends-day-one.png` | Spends, day one |
| Day sheet | 486:13246 | `486-13246-spends-day-sheet.png` | Day sheet |
| Spends header and budget card (heading o | 486:13469 | `486-13469-spends-v2-heading-over.png` | Spends header and budget card (heading over) |
| Daily tab | 486:13618 | `486-13618-spends-v2-daily-tab.png` | Daily tab |
| Spends tab (All) | 486:13798 | `486-13798-spends-v2-spends-tab.png` | Spends tab (All) |
| Category detail (Eating out) | 486:13978 | `486-13978-spends-category-eating-out.png` | Category detail (Eating out) |
| Spend detail | 486:14023 | `486-14023-spends-spend-toit.png` | Spend detail |
| Edit spend sheet | 486:14073 | `486-14073-spends-edit-spend-sheet.png` | Edit spend sheet |
| Delete this spend | 486:14128 | `486-14128-spends-delete-this-spend.png` | Delete this spend |
| Search | 486:14166 | `486-14166-spends-search.png` | Search |
| Filter | 486:14221 | `486-14221-spends-filter.png` | Filter |
| Budget setup | 486:14304 | `486-14304-spends-budget-setup.png` | Budget setup |
| Spends, over budget | 486:14549 | `486-14549-spends-v2-over-budget.png` | Spends, over budget |
| Month picker | 486:14713 | `486-14713-spends-month-picker.png` | Month picker |
| Celebration | 486:15440 | `486-15440-spends-celebration-budget-held.png` | Celebration: budget held |
