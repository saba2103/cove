# Cove v3 — Phase 15 (3.1, who pays and the view switch): prompts for Claude Code

*8 Dec 2026.* Fourth phase of Cove 3.1, after Home (Phase 12), the shared basics (Phase 13) and sheets, pop-ups and pickers (Phase 14). Design source: Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove 5 Dec" (`688:11175`). Change log with the specs: `docs/cove-v2-handoff/06-changes-after-handoff/cove-v2-changes-after-handoff.md` (entries 15, 16, 22, 24, 25, 29, 36, 43, 66 (first half) and 74 are this phase). Plan and decisions: `claude/cove-v3-next-update-plan.md` (in the Cove project).

**Read first, every prompt.** Rules 1 to 11, "Reference values read from Figma", the decisions list and the "Version" section at the top of `product/PROMPTS-V3-PHASE0-1.md` apply to every prompt here, unchanged, with the version scheme of "Version labels" in `product/PROMPTS-V3-PHASE12.md` (alpha until launch). That includes: light only, "home" and never "The Nest", the banned words (overdue, kept except the exact allowed string "Every habit kept.", fixed costs, went out, came in), Space Mono Cove for numbers, the short-form amount rules, the five states per page, toasts with Undo, the privacy rules, and never applying a migration to the live Supabase project. Never push, merge, tag, force-push, deploy or install anything. Never switch branches (stay on `feature/v3-1`). Never run flutter run, flutter drive or any install against Saba's phone.

**Never invent copy.** Every word on screen comes from a frame or from the change log. Where a state has no frame and no words, build it with the nearest words the app already uses, mark it `PROPOSED`, and flag it in the report.

**Screens with no design (Saba's standing request, 3 Dec 2026).** Any screen, sheet, pop-up, state, confirmation, empty state, toast or wording that you build without a Figma frame must be flagged for his review, every time: a `// NO-FRAME: <name>` comment at the widget, a "Built without a design" section in the prompt's report (name, where it opens, what it was built from, what to check), and the release prompt collects them into `build/reports/V3.15_unframed.md` and copies them into `review/unframed-screens/phase15/`. A NO-FRAME screen missing from a report is a bug.

**Where the frames and the prototype are.** Frame ids in the change log (for example `1125:13654`) are from Ancy's own file and do not exist in Saba's. **Match by frame name** through the Figma MCP (file `mElI3UntWaY9jLoFjymoA8`), and write the ids you found into the prompt's report so the next prompt does not search again. Exported images for each change are in `docs/cove-v2-handoff/06-changes-after-handoff/<NN-name>/` (use them when the MCP is not connected). The prototype is `docs/cove-v2-handoff/03-prototype/index.html`; its source has the exact numbers: `src/wave6.js` (who pays: `whoPays()`, `paySplit()`, `shareOf()`, `splitPct()`, `whoPaysLoans()`, `whoPutIn()`, `wpiCards()`, `HOLD_WHO`, `MF_FUNDS`; the view: `inView()`, `viewPill()`, `viewSub()`, `viewWho()`, `ACT.vwToggle`, `ACT.vwPick`), `src/wave7.js` (§4 the view on every page, §10 the Who spent filter `S.spWho`), `src/wave10.js` (the `root` / `go` / `back` wraps: Together by default, Habits on your own view, `S._habPrev`), `src/style.css` (`.wp*`, `.row-who`, `.wpi-n`, `.wp-in`, `.vw-*`). **Step 0 of every prompt:** if `docs/cove-v2-handoff/06-changes-after-handoff/` is missing, stop and say "the 5 Dec handoff pack is not in docs/cove-v2-handoff". Do not build from memory.

**Open the frames and the prototype directly.** The ids in each prompt are from Saba's file and are listed in the "Frame map" at the bottom of this doc. Every prompt starts with a "Frames" line: read each node with the Figma MCP (`get_design_context` or `get_screenshot`, file key above) before you plan. If an id does not answer, match by frame name. A frame marked **not in the file** exists only in the exported images and the change log. Take the prototype's numbers from its code, not from a screenshot.

## Version
Phase 14 ended at `3.1.0-alpha.5+19`. Phase 15 ends as `3.1.0-alpha.6+20` (display `v3.1-alpha.6`). Schema stays v22 (no prompt here adds a migration; if one turns out to need it, stop and say so).

## Decisions for this phase
Decided by Saba and Ancy on 4 to 8 Dec 2026:
- **Split is 50-50.** The app's "Custom split" goes (decision 13). Who pays a bill or loan is **You, Ancy or Both**, shown as three photo tiles (15).
- **One view switch** on Money, Income, Bills, Loans, Savings, Time and Calendar, Routines, Habits, To-do and Mood: a photo pill that opens a small menu, **Together** (both of you), **Saba**, **Ancy** (16, 25, 36). The menu is a dropdown under the pill, not a sheet.
- **Together by default** on every tab. A pick holds while you move around inside that tab and goes back to Together when you switch tabs (66). **Habits opens on your own view** (74).
- **Who put it in** and **Who pays the EMIs** are Together-only cards; each holding says who put in what (22, 24, 29). On Spends the **Who spent** cards pick whose spends show (43).
- Saba, 8 Dec: some bills and loans read as "mine" on one phone and "hers" on the other. That is a bug and it is fixed **first** (V3.15a), before anything here is built on it.
- Not in this phase: the which-loan line under Pay a bit more and "0 months sooner" wording (entry 66's second half; it goes with entry 17 in Phase 16), Skip this month (Phase 16), money and time changes, file sync, documents, joining.

**PROPOSED by Claude, built as written and flagged; Saba confirms or changes (tracker p15b):**
1. **"By pay" goes with Custom split** (tracker q01 is still open; this is the answer used until Saba says otherwise). Both means half each, always. A bill or loan already saved with a custom split keeps its two amounts until it is edited; its Edit form shows Both, with a quiet line "Saved with ₹X and ₹Y. Saving makes it half each." (NO-FRAME). Nothing is rewritten in the database by this phase.
2. **The same bill must read the same way on both phones.** The two readings are "You" (the person holding the phone) and "Ancy" (or Saba, the other person's name). V3.15a defines one rule for that and uses it everywhere.
3. **Calendar and Time no longer remember Both / You / Ancy on the phone.** Entry 66 says every tab opens on Together; the old per-phone choice (`v3_calendar_who_` in shared preferences) is left alone on disk and no longer read.
4. **Routines' Yours / Ancy's chips** are replaced by the pill; Time bought shows in Together only (entry 36).
5. **A person's view of a joint item is their half** (a Both bill is half the amount, a joint saving counts half), as entry 16 says. Where the real split is known (a holding's Who put it in, entry 24) the real split is used instead.
6. **Mood in Ancy's view is read only with no Add button;** Habits in Ancy's view is read only (entry 36).

## What Phase 15 builds
1. The mine / hers fix (V3.15a).
2. The view switch: one pill, one menu, one rule; Time, Calendar, Routines and Habits move onto it (V3.15b).
3. Who pays: three photo tiles on bills, subscriptions and loans, 50-50 only, photos on the rows (V3.15c).
4. Money, Income and Bills read the view (V3.15d).
5. Loans and Savings read the view (V3.15e).
6. To-do, Mood and Accounts read the view (V3.15f).
7. Who pays the EMIs and Who put it in (V3.15g).
8. Each holding says who put in what; Bring in asks who (V3.15h).
9. Spends: the Who spent cards pick whose spends show (V3.15i).
10. Hardening and the release `3.1.0-alpha.6` (V3.15j, V3.15k).

## What exists today (read before you plan)
- Who pays is stored as `LocalSubscriptions.who_pays` (`'you' | 'ancy' | 'both'`, schema v17), with `paidBy` (a real user id, or `'split'`, or legacy strings like `'me'`, `'local_user'`, `'partner'`) and `split_json` (`{you, ancy}` amounts). Both travel in the sync payload (`lib/v3/commitments/commitment_data.dart` around line 1433) and the other phone applies them as received (`lib/sync/db/local_state_store_impl.dart` around line 585). `resolveEffectiveWhoPays` (`commitment_data.dart` around line 258) and `inferWhoPaysFromLegacyFields` (`commitment_backfill.dart` around line 501) read them; `v3ViewerCommitmentRoleProvider` (`lib/v3/commitments/commitment_providers.dart` around line 63) says the viewer is `you` when they created the home and `ancy` when they did not.
- The Add and Edit forms write the word "you" for whoever is holding the phone: `lib/v3/bills/v3_bill_sheets.dart` (`_whoPays`, around lines 512 to 700 and 850 to 930), `lib/v3/bills/v3_bill_pickers.dart` (`V3BillWhoPaysSheet`), `lib/v3/loans/v3_loan_sheet.dart` (the chips around line 1890), written by `_resolveLegacyPaidBy` and the add and update methods in `commitment_data.dart` (around lines 1291 and 2240).
- Loans group by who with fixed labels (`groupLoansByWho` in `lib/v3/commitments/loans_maths.dart` around line 917: `viewerLabel: 'You'`, `isViewer: true` for the `you` group).
- The Calendar has a Both / You / Ancy pill and menu (`lib/v3/time/calendar/calendar_header.dart`, `V3CalendarWhoPill` and `_WhoMenu`; state in `calendar_providers.dart`, `V3CalendarWho { both, viewer, partner }`, kept on the phone). Routines have `RoutineWho { you, partner, together }` and chips (`lib/v3/time/routines/`). To-do has `V3TodoWho` (`lib/v3/more/v3_todo_sheets.dart`).
- Spends already shows Who spent cards (`v3ActiveWhoSpentProvider` in `lib/v3/spends/spend_providers.dart`, `computeWhoSpent`). Savings already has a household and a per-goal Who put it in (`v3SavingWhoPutInProvider`, `V3WhoPutInBreakdown`, `lib/v3/savings/`). Money has Who earns, who pays (`lib/v3/money/`).
- Menus and avatars: `lib/v3/widgets/v3_dropdown_menu.dart` (the month menu), `v3_avatar_stack.dart`, `v3_page_header.dart`. Phase 14 made every item a sheet and every picker a pop-up (`V3Popup`, `V3Picker`); "Who" and "Who puts in" are already pickers (V3.14i).
- Tabs and navigation: `lib/v3/shell/v3_nav.dart`, `v3_nav_host.dart`.

---

## V3.15a — Fix: "mine" and "hers" must agree on both phones

````
Do prompt V3.15a from product/PROMPTS-V3-PHASE15.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames: none (this is a bug fix; the words stay as they are).

Step 0 (see "Where the frames and the prototype are"). Read first, all of it, before you write code: `lib/v3/commitments/commitment_data.dart` (`resolveEffectiveWhoPays`, `isCommitmentPayableByRole`, `_resolveLegacyPaidBy`, the add, update and sync-payload methods around lines 1291, 1433, 1614 to 2420), `commitment_backfill.dart` (`inferWhoPaysFromLegacyFields`), `commitment_providers.dart` (`v3ViewerCommitmentRoleProvider`, `v3SafeActiveHomeCreatorIdProvider`), `loans_maths.dart` (`groupLoansByWho` and every `whoPays` use), `bills_maths.dart`, `commitment_due_maths.dart`, `commitment_reminders.dart`, `lib/sync/db/local_state_store_impl.dart` (around line 585), `lib/v3/bills/v3_bill_sheets.dart`, `v3_bill_pickers.dart`, `v3_bill_item_sheet.dart`, `bill_sheet_helpers.dart`, `lib/v3/loans/v3_loan_sheet.dart`, `loan_page_helpers.dart`, `v3_loan_view.dart`, `v3_loan_detail_sheets.dart`, `lib/v3/savings/saving_data.dart` (`whoPutsIn`, `paidBy`) and `v3_did_you_put_it_in_sheet.dart`, and `lib/v3/home/v3_home_missed_stack_data.dart`. List every place that reads or writes `who_pays`, `whoPays`, `paidBy` or `split_json` for a bill, subscription, loan or saving, before writing code.

The bug (Saba, 8 Dec 2026): some bills and loans read as "mine" on one phone and as "hers" on the other, so the same item is not the same on both phones. What was found by reading the code on 8 Dec (verify every point; if you find it is different, say so and fix what is true):
- `who_pays` is stored as the word `you`, `ancy` or `both`, and it syncs unchanged. Nothing swaps the word when the other phone receives it.
- The Add and Edit forms write `you` for whoever is holding the phone. So when Ancy saves a bill as "You", the row says `you`; on Saba's phone `you` also means Saba (the home creator, `v3ViewerCommitmentRoleProvider`), while `paidBy` (a real user id, written correctly) says Ancy. The word and the id disagree.
- Readers differ: some compare the word with the viewer's role (home creator = `you`), some use `paidBy`, some print a fixed "You" for the `you` group (`groupLoansByWho` uses `viewerLabel: 'You'`, `isViewer: true`), so one phone can read "mine" where the other reads "hers", depending on who created or last edited the row.
- `split_json` (`{you, ancy}`) has the same problem. Loan and saving rows (`whoPutsIn`, `paidBy`) may too.

1. **Reproduce first, in a test, before any fix.** Build two viewers over one database state (Saba is the home creator, Ancy is not) and one row each of: a bill Saba saved as You; a bill Ancy saved as You; a bill Saba saved as Ancy; a loan Ancy saved as You; a Both bill; and legacy rows (`paidBy` of `'me'`, `'local_user'`, `'partner'`, `'split'`, no `who_pays` at all). For each, what each viewer's screens say today (the row label, the Who pays row, the Loans groups, the missed stack, the reminder recipient). Put the table in `build/reports/V3.15a_mine_hers.md`, with the ones that are wrong marked.
2. **One rule, in one place.** Add `resolveWhoPaysForViewer(...)` next to `resolveEffectiveWhoPays` that returns the person from the viewer's point of view: `you`, `ancy` (the other person) or `both`. Order: `both` / `'split'` / `'50/50'` → both; a real user id in `paidBy` → you if it is the viewer's id, else ancy; `'partner'`, `'partner_user'` (an unresolved partner) → you if the viewer did not create the row (`createdBy`), else ancy; `'me'`, `'local_user'`, `'user_alex'` (legacy, written by the creator) → you if the viewer created the row, else ancy; only when none of those apply, the stored word read as "you = the home creator". The stored word is never trusted over a real id. It must be pure and tested, and take the ids as arguments.
3. **Every reader uses it.** Replace each reading you listed with the rule: the Bills and Loans rows and groups (the "mine / Ancy's" labels and `isViewer`), the item sheets' Who pays row, the Pays-from filter, the missed stack and Home cards, the reminder recipient, the due maths, savings' Who put it in and "Did you put it in", and anything else you found. A group labelled for the viewer is "You" only on the viewer's phone; the other person's group carries the other person's name (the partner's real name, as the app already reads it).
4. **Every writer stores the person's id, and the screen says "You".** (Saba, 8 Dec: "id is best instead of you for saving, but in the front end it can be you.") The real user id is the single source of truth for who pays: the Add and Edit forms keep showing "You" for the person holding the phone and the other person's name for the other, but what they save is the chosen person's id in `paidBy` (or `'split'` for Both). The `who_pays` word is still written, only so an older build or an old reader stays right: it is derived from that id (home creator = `you`, the other = `ancy`, Both = `both`) and no new code reads it before the id. Never save "you" as if it were a person. Apply it in the add, update and sync-payload paths, and for `split_json` (the `you` amount is the home creator's, the `ancy` amount the other's; PROPOSED, flag it). The same goes for loans, and for savings' `whoPutsIn` / `paidBy` where they have the same shape.
5. **Old rows are right without a migration.** Because the rule prefers a real `paidBy` id, rows already saved wrongly read correctly from now on. Do not rewrite any stored row in this prompt (schema stays v22). Where a row has no real id and no way to tell (a legacy `'me'` with no `createdBy`), keep today's reading and list the count in the report; say how many rows of the realistic fixtures that is.
6. **Tests:** the pure rule over the whole table above, for both viewers (the same row never reads "mine" on both phones, and never "hers" on both, unless it is Both); a writer-and-reader round trip (Ancy saves a bill as You → Saba's phone reads it as Ancy's; Saba saves as Ancy → Ancy's phone reads it as hers, as "You"); the Loans groups on each phone; the missed stack and a reminder go to the right person; the sync payload carries a real id; legacy rows. Goldens only where a label changes (Bills rows and Loans groups on each phone, at 393 and 320).
7. Say plainly in the report whether you found a second cause I did not list.
Compare after (rule 10): n/a (no design change); list every label that changed on screen.
tool/check.sh exit 0. Commit: fix(v3): who pays reads the same on both phones.
````

## V3.15b — The view switch: one pill, one menu, one rule

````
Do prompt V3.15b from product/PROMPTS-V3-PHASE15.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · Money · View switch (menu under the pill)" 692:13784 (the pill and the open menu) and "Cove · Money" 692:13559 with "View switch · Together" 692:13562; "Cove · Calendar · 7 View menu (Together, Saba, Ancy)" 692:36833, "Cove · Calendar · 1 Day" 692:33260, "8 Day · You" 692:35861, "9 Week · You" 692:36331, "10 Month · You" 692:36631; "Cove · Time · Routines" 692:38905; "Cove · Time · Habits" 692:39797, "Habits · Ancy (read only)" 692:40878, "Habits · Together" 692:41137; "Cove · Time · Day in Ancy's view" 692:41837, "Week in Ancy's view" 692:41916, "Month in Ancy's view" 692:41989. Prototype (docs/cove-v2-handoff/03-prototype/index.html): `#today`, Money, then the pill; code in wave6.js (`inView()`, `viewPill()`, `viewSub()`, `viewWho()`, `ACT.vwToggle`, `ACT.vwPick`), wave7.js §4, wave10.js (the `root`, `go` and `back` wraps, `S._habPrev`), style.css `.vw-*`. Exported: 16-view-switch/, 25-view-switch-menu/, 36-view-switch-everywhere/, 66-loans-which-loan-together/, 74-habits-and-positions/ (read the folder 74*).

Step 0. Look first (rule 9): the frames above and every png in the folders listed; the prototype's pill, menu and the Habits wrap. Read first: entries 16, 25, 36, 66 (the "Together by default" half only) and 74 of the change log; `lib/v3/time/calendar/calendar_header.dart` (`V3CalendarWhoPill`, `_WhoMenu`), `calendar_providers.dart` (`V3CalendarWho`, `V3CalendarWhoNotifier`), `calendar_day_data.dart`, `lib/v3/time/routines/routines_data.dart` and `v3_routines_page.dart`, `lib/v3/time/habits/v3_habits_page.dart` and `habits_data.dart`, `lib/v3/time/v3_time_page.dart`, `lib/v3/widgets/v3_dropdown_menu.dart`, `v3_avatar_stack.dart`, `v3_page_header.dart`, `lib/v3/shell/v3_nav.dart` and `v3_nav_host.dart`, V3.15a's `resolveWhoPaysForViewer`. Say in 14 to 18 lines your plan, and which pages already have a who control and what it is called, before writing code.

Why (Ancy, 4 and 5 Dec): "Money, Bills, Loans, Savings should have a toggle on top between individual and partner view"; "why is this a bottom sheet?"; "together should be a default view"; and for Habits, "can it be individual by default?" One switch on every shared page.

1. **The state.** One view, `V3View { together, viewer, partner }`, held per tab: a pick holds while you move around inside that tab (Money to Bills to a bill and so on) and goes back to Together when you switch tabs (66). Read `v3_nav.dart` and say which pages belong to which tab. Held in memory, not on the phone and not synced. **Habits opens on your own view** from anywhere (Time's tracker link, Home, a notification); leaving Habits puts back the view you had before, so Time or Money does not change under you (74); the switch on Habits still offers Together and Ancy.
2. **The pill.** A white pill in the page header, left of the + (on Money, left of the month pill): the person's photo(s) and a down arrow, 40 high, radius 20. Together shows both photos overlapped 6; Saba or Ancy shows one. No name on the pill. Reuse `V3AvatarStack`. Numbers from the prototype's `.vw-*` and the frame. The sub-line names the view where entry 16 says (the pages do that in V3.15d to V3.15f; here provide `viewSub()` as one helper: "Saba's share · …", the name comes from the real names).
3. **The menu.** Tap the pill and a menu drops down under it, right-aligned to the pill: `paper`, radius 20, 6 padding, a soft shadow, 220 wide, **no dim**. Three rows, 48 high: photo(s) 28, **Together · Saba · Ancy** (SemiBold 15, the real names; the viewer's own row says the viewer's name, not "You"), and a check on the one showing; the picked row sits on `mist`. Tap a row and the page switches and the menu closes; tap anywhere else and it closes. It drops in over 180 ms (4 px, fade); Reduce Motion gives a plain fade. Build it on `v3_dropdown_menu.dart` (say what you reused). Screen reader: the pill is a button named "View, Together" and so on; the menu rows are radio buttons.
4. **The share rule, once.** A pure, tested helper (`lib/v3/commitments/view_share.dart` or the nearest home) that says, for a view and an item, whether it shows and how much of it counts: Together = all; a person's view = their own items plus **their half of a joint one** (a Both bill is half the amount; a joint saving counts half), reading who owns an item through V3.15a's rule; where a real split is known (entry 24) it is used instead (V3.15h provides it; leave a hook). A legacy custom split keeps its saved amounts until edited (PROPOSED 1 of the phase). Saba's share + Ancy's share = Together for every total: this is the test every later prompt repeats.
5. **Move the Time pages onto it.** Calendar (Day, Week, Month), Time, Routines and Habits use the shared pill and menu. The old Both / You / Ancy pill, `_WhoMenu` sheet and the per-phone saved choice go (PROPOSED 3: the saved value is left on disk and no longer read). In Calendar the views are Together / Saba / Ancy as before; `V3CalendarWho` becomes a view of `V3View` (keep every key a test uses; say what you renamed). **Routines:** the pill replaces the Yours / Ancy's chips: a person's jobs plus the shared ones; **Time bought** shows in Together only (PROPOSED 4). **Habits:** Saba is the page as it was; Ancy shows her streak, her month and her habits, read only; **Together** shows both streak cards (Saba and Ancy) and today's habits for both, each with a photo per person and a green check when done; Ancy's view has no Add and no marking.
6. **Not here:** Money, Income, Bills, Loans, Savings (V3.15d, V3.15e), To-do, Mood and Accounts (V3.15f). Give each page a one-line TODO-free hook: the pill widget takes the page's view and an optional sub-line, so those prompts only mount it.
7. Accessibility: 200 percent on 320 x 568 (the pill stays 40 high and the menu scrolls if it must), tap targets 44 x 44 (the pill's tap area is larger than it looks), no colour-only meaning (the check, and the sub-line, say whose view it is).
8. Tests: the state (Together by default on every tab, a pick holds inside the tab, switching tab resets, Habits opens on yours and puts back the previous view on leaving); the pill's photos for each view; the menu's rows, check, `mist`, 220 width, dismissal by an outside tap, Reduce Motion; the share rule over bills, loans and savings fixtures (Saba + Ancy = Together); Calendar, Routines and Habits in each view; the old saved choice is ignored. Goldens: the pill in each view, the open menu, Calendar Day in Ancy's view, Routines in Together, Habits in Together and in Ancy's view, at 393 and 320.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): the view switch, Together by default, on Time, Calendar, Routines and Habits.
````

## V3.15c — Who pays: three photo tiles, 50-50 only, photos on the rows

````
Do prompt V3.15c from product/PROMPTS-V3-PHASE15.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · Spends · Add · New monthly bill" 692:19555 (with `Group/WHO PAYS` 692:19633), "Add · 3 New subscription" 692:19681, "Add · 5 New subscription, yearly" 692:19859, "Cove · Spends · Bill · Edit (Cook)" 692:20082 (`Group/WHO PAYS` 692:20156), "Cove · Bills · Edit bill with Buys time (Cook)" 692:33189, "Cove · Spends · Bills" 692:19967 (the `Who pays` photos on each row: 692:20014 to 692:20049), "Cove · Spends · Bill · Laundry (missed, Mon 26 Oct)" 692:20199; Loans: "Cove · Loans · Add · 1 New loan" 692:25650 (`Row/Who pays` 692:25717), "Cove · Loans · Edit loan (Car loan)" 692:23352 (`Row/Who pays` 692:23420), "Cove · Loans · 2 Loan-free" 692:20429 (`Who pays` photos 692:20484 to 692:20497), "Cove · Loans · 10 Loans (all 19)" 692:20558. Prototype: `#today`, Spends › Bills › + (Add a bill), tap a bill › Edit; Loans; code in wave6.js (`whoPays()`, `paySplit()`, `shareOf()`, `splitPct()`, the Add bill override, `itemRow` photos, `freshState`), style.css `.wp*`, `.row-who`. Exported: 15-who-pays/ (figma-who-pays-section.png, prototype-add-bill-by-pay.png, prototype-bills-who-pays-photos.png), 29-loans-who-pays/.

Step 0. Look first (rule 9): the frames above and every png in 15-who-pays/. Read first: entry 15 (and 16's note that a bill's share follows its split) of the change log; `lib/v3/bills/v3_bill_sheets.dart`, `v3_bill_pickers.dart` (`V3BillWhoPaysSheet`), `v3_bill_item_sheet.dart`, `bill_sheet_helpers.dart` (`formatBillWhoPaysValue`), `lib/v3/loans/v3_loan_sheet.dart` (the chips) and `v3_loan_view.dart`, `lib/v3/commitments/commitment_data.dart` (`CommitmentCustomSplit`, `customSplit`), V3.15a's rule and V3.15b's `V3AvatarStack` use. Say in 12 to 16 lines your plan and list every place a custom split or By pay is shown or editable today, before writing code.

Why (Ancy, 4 Dec): "while editing or adding bills, have a section that shows who pays, me or the partner." And the 5 Dec decision: split is 50-50, so Custom split goes.

1. **WHO PAYS** (caps label, Bold 11 graphite) then **three tiles in one row**, each a third of the width, 48 high, radius 24: a photo (28) and the name, **You · Ancy · Both** (the real names; Both shows both photos overlapped 6). The picked tile is `paper` with a 1.5 `ink` edge; the others a 1 px `line` edge with no fill. Where the form had a Who pays row opening a sheet or chips, this replaces it (add and edit, for a bill, a subscription, a yearly bill and a loan). Without a partner, the section is not shown and the bill is yours (as today).
2. **Under the tiles.** You or Ancy: one line, "It's on you. Ancy sees it too." / "It's on Ancy. You see it too." (the names are the real ones; on Ancy's phone it reads from her side). Both: a strip 6 high with 2 between (your half in `ink`, the other's in `mid`), then each amount with a photo, "You ₹750 · ₹750 Ancy" (mono digits), and one line: "Half each, the same for both of you." There is **no switch** and no By pay: Both is half each (PROPOSED 1 of the phase). The two amounts always add up to the bill; with an odd paise, the viewer's half rounds down and the other's takes the rest, in one tested helper.
3. **Custom split goes from the forms.** No Custom split, no By pay, no typed amounts. A row already saved with a custom split keeps both amounts until it is edited: its view shows "Both, ₹X and ₹Y" as today, its Edit form shows Both picked and one quiet line "Saved with ₹X and ₹Y. Saving makes it half each." (NO-FRAME); Save clears `split_json`; opening and cancelling changes nothing. Do not rewrite stored rows.
4. **Photos on the rows.** In the Together view each bill and loan row shows who pays as a photo (20) left of the amount; Both shows both photos overlapped. Not on the yearly set-aside rows. In a person's view the row shows no photo (the page is already one person's). The pill's view comes from V3.15b; until a page mounts the pill (V3.15d, V3.15e), read the current Together default.
5. **Who pays is saved through V3.15a's writer**, so the same row reads the same on both phones. Changing who pays updates the rows and both people's views straight away (the sync payload carries it).
6. Accessibility: the tiles are a radio group named "Who pays"; the photo alone never carries the meaning (the name is there); 200 percent on 320 x 568 (the tile names may wrap to two lines, the row grows); tap targets 44 x 44.
7. Tests: the tiles on every form and each state; Both: the two amounts add up (including odd paise); You and Ancy lines from each phone; a row with a legacy custom split keeps its amounts, shows the quiet line, and Save makes it half each; no By pay or Custom split string anywhere in lib/v3 outside the legacy read (a guard test); photos on the rows in Together only; saved through V3.15a's writer (Ancy saves You → Saba's phone reads Ancy). Goldens: Add bill (You, Ancy, Both), Edit bill, Add loan, Bills rows with photos, Loans rows with photos, at 393 and 320.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): who pays as three photo tiles, half each, photos on the rows.
````

## V3.15d — Money, Income and Bills read the view

````
Do prompt V3.15d from product/PROMPTS-V3-PHASE15.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · Money" 692:13559 (`View switch · Together` 692:13562), "Cove · Money · View switch (menu under the pill)" 692:13784, "Cove · Income" 692:14603 (`View switch · Together` 692:14613), "Cove · Income · Money on the way" 692:15224, "Cove · Income · Salary (view, Edit opens Edit salary)" 692:14909, "Cove · Spends · Bills" 692:19967 (`View switch · Together` 692:19977), "Cove · Spends · Bill · Cook (time bought)" 692:39607, "Cove · Bills · Celebration · All bills paid" 692:20402. Prototype: `#today`, Money, Income, Spends › Bills, each with the pill; code in wave6.js (`inView()`, `viewSub()`, the Money override) and wave7.js §4 (Income). Exported: 16-view-switch/ (prototype-bills-saba.png, prototype-headers-together-saba-ancy.png), 36-view-switch-everywhere/ (prototype-income_both.png).

Step 0. Look first (rule 9): the frames and the folders above. Read first: entries 16 and 36 of the change log; V3.15b's pill, menu and share rule (`view_share`), V3.15a's rule; `lib/v3/money/` (the Money page and `money_providers.dart`), `lib/v3/income/` (the Income page, hero, Who earns, who pays), `lib/v3/bills/v3_bills_page.dart` and `lib/v3/commitments/bills_maths.dart`, `bills_celebration_maths.dart`, `commitment_providers.dart` (the Bills overview providers). Say in 12 to 16 lines your plan, and which totals on these pages are per person today, before writing code.

Why (Ancy, 4 Dec): the view switch on Money, Bills and Income, between both of you and one person.

1. **Mount the pill** (V3.15b) in the Money header (left of the month pill), the Income header and the Bills header. Together by default; a pick holds inside the tab (Money to Bills to a bill and so on).
2. **What changes in a person's view** (entry 16): their own bills, subscriptions, income and spends, plus their half of the joint ones (V3.15b's share rule). Totals, the Bills list, the Bills overview and its chart, "left this month", the Income hero, Who earns, who pays, and Money's blocks all follow the view.
3. **Sub-lines say whose it is:** "Saba's share · ₹82,352 a month" (Bills), "Saba's share" (Money). A joint row says its share: "Home · Half of ₹9,000". Money: the spend budget is shared, so the spends block in a person's view reads "Spent ₹21.6K · 56% of ₹38.4K, the ₹50K budget is shared" (take the exact line from the frame and the prototype). Income in a person's view is that person's income only.
4. **The other phone.** The view is only on this phone and never synced; changing it changes nothing in the data.
5. Bills' celebration ("All bills paid") and missed-payment cards count the viewer's bills as they do today (V3.15a), not the view's; say so in the report.
6. Accessibility: the sub-line is read after the title; 200 percent on 320 x 568; no colour-only meaning.
7. Tests: for Money, Income and Bills, every total in Saba's view + Ancy's view = Together (use realistic fixtures with joint bills, a custom-split legacy row, and income for both); the sub-lines; the joint row line; the spends sentence; the view holds between Money, Bills and a bill and resets on switching tab; the pill and the data on the other phone are unaffected. Goldens: Money, Income and Bills in Together, Saba and Ancy, at 393 and 320.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): Money, Income and Bills read the view.
````

## V3.15e — Loans and Savings read the view

````
Do prompt V3.15e from product/PROMPTS-V3-PHASE15.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): Loans "Cove · Loans · 2 Loan-free" 692:20429 (`View switch · Together` 692:20439), "Cove · Loans · 10 Loans (all 19)" 692:20558, "10b Loans · You folded" 692:22224, "Cove · Loans · 7 Month · missed EMI on top (Mon 26 Oct)" 692:25533; Savings "Cove · Savings · 1 Goals tab" 692:28297 (`View switch · Together` 692:28308), "Cove · Savings · 2 Portfolio tab" 692:27854 (692:27864), "Cove · Savings · 3 Missed saving on top (Mon 26 Oct)" 692:31285. Prototype: `#today`, Loans and Savings with the pill; code in wave6.js (`inView()`, `viewSub()`, `savingsSeries`) and charts.js (`payoffLine2`, the loan-free label from the data). Exported: 16-view-switch/, 29-loans-who-pays/.

Step 0. Look first (rule 9): the frames and the folders above. Read first: entries 16 and 36 of the change log; V3.15b's pill and share rule; `lib/v3/loans/` (`v3_loans_page.dart`, `v3_all_loans_page.dart`, the overview providers in `lib/v3/commitments/commitment_providers.dart` and `loans_maths.dart`, the payoff and loan-free maths), `lib/v3/savings/` (`v3_savings_page.dart`, `saving_providers.dart`, `saving_maths.dart`, the Goals and Portfolio tabs). Say in 12 to 16 lines your plan, before writing code.

Why (Ancy, 4 Dec): the same switch on Loans and Savings.

1. **Mount the pill** in the Loans and Savings headers (both tabs of Savings share one view).
2. **Loans in a person's view:** their EMIs plus their half of the joint ones; the Left to pay card, the lists, the Loans-by-kind chart, the going-down chart and **loan-free** all follow: loan-free is that person's own date (Ancy: Jun 2028 in the demo), computed from that person's EMIs, not read off the household date. The sub-line: "Saba's share" (Loans), "Saba's share · 2 goals" (Savings). A joint row says "Home · Half of ₹9,000". The "Share of your pay" block is not touched here (V3.15g replaces it).
3. **Savings in a person's view:** their own goals, holdings and put-ins, plus a joint goal's half; the totals (Put in, Worth now, Grown), the Goals and Portfolio tabs and the charts follow. Where the real split of a holding is known (V3.15h) it is used; until then a joint holding counts half each.
4. The two-tab Savings page keeps its tab choice when the view changes; Loans keeps its sort and folded groups (V3.4b state) when the view changes.
5. Accessibility, 200 percent on 320 x 568, no colour-only meaning.
6. Tests: every total in Saba's view + Ancy's view = Together for Loans (left to pay, EMIs a month) and Savings (put in, worth now); loan-free date per person from a fixture with different EMIs; joint rows; the sub-lines; the view holds between Loans, All loans and a loan and between the two Savings tabs. Goldens: Loans and Savings (Goals and Portfolio) in Together, Saba and Ancy, at 393 and 320.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): Loans and Savings read the view.
````

## V3.15f — To-do, Mood and Accounts read the view

````
Do prompt V3.15f from product/PROMPTS-V3-PHASE15.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · More · To-do · General" 692:42849, "To-do · Goa packing" 692:42905; "Cove · More · Mood" 692:43034, "Mood · saved" 692:43242, "Mood · Add today" 692:43455; "Cove · More · Accounts and cards" 692:44630, "Accounts and cards, with Stopped at the foot" 692:32843. Figma's To-do and Mood frames carry the switch from entry 36 (the old frame ids in the change log are 403:3469 and 403:3528 for To-do); if a frame has no pill, build it from entry 36 and the prototype and flag NO-FRAME. Prototype: `#today`, More › To-do, More › Mood, More › Accounts; code in wave7.js §4. Exported: 36-view-switch-everywhere/ (prototype-todo_ancy.png and the others), 79-accounts-header/.

Step 0. Look first (rule 9): the frames and the folders above. Read first: entry 36 and entry 79 (Accounts header) of the change log; V3.15b's pill and share rule; `lib/v3/more/v3_todo_page.dart`, `todo_data.dart`, `todo_providers.dart`, `v3_todo_sheets.dart` (`V3TodoWho`), `lib/v3/more/mood/` (`v3_mood_page.dart`, `mood_providers.dart`, `mood_insights.dart`), `lib/v3/accounts/` (the Accounts page and its existing view pill: "Accounts and cards keeps its view pill until Phase 15", V3.13). Say in 10 to 14 lines your plan, before writing code.

Why (Ancy, 4 Dec, asked to remember): every shared page has the same view switch.

1. **To-do:** the pill in the header; a person's view shows the to-dos that person added (and the shared ones); Together shows all. Nobody-owned items show in Together and in both views, as today.
2. **Mood:** a person's view shows that person's week and insights; **Ancy's view is read only with no Add button** (and so is Saba's when Ancy looks, on her phone, at his). Together shows the shared week as the page does today. Days marked "Just me" never show in the other person's view (privacy, unchanged).
3. **Accounts and cards:** the page's own view pill is replaced by the shared pill and menu; a person's view shows that person's accounts and cards plus the shared ones. Totals follow.
4. Sub-lines where entry 36 says; take the words from the frames.
5. Accessibility, 200 percent on 320 x 568, no colour-only meaning.
6. Tests: To-do, Mood and Accounts in each view with fixtures for both people; Ancy's Mood has no Add; "Just me" days never cross; totals add up for Accounts; the old Accounts pill is gone; the view holds inside the tab and resets on switching tab. Goldens: each page in Together and in Ancy's view, at 393 and 320.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): To-do, Mood and Accounts read the view.
````

## V3.15g — Who pays the EMIs, and Who put it in

````
Do prompt V3.15g from product/PROMPTS-V3-PHASE15.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Who pays the EMIs · Together only" 692:20507 (on "Cove · Loans · 2 Loan-free" 692:20429; also 692:22688 and 692:25349); "Cove · Loans · Add · New loan, share of pay" 692:27616 (the add sheet keeps what a new EMI does to your pay); Savings "Who put it in · Together only" 692:28678 (on "Cove · Savings · 1 Goals tab" 692:28297) and 692:27903 (on "2 Portfolio tab" 692:27854), the goal sheets 692:29086, 692:29657, 692:30241 and "Row/Who puts in" 692:29262. Prototype: `#today`, Loans (Together) and Savings (Together); code in wave6.js (`whoPaysLoans()`, `whoPutIn()`, `HOLD_WHO`), wave1.js (`loansPage()`), style.css `.wpi-n`. Exported: 22-who-put-it-in/ (figma-savings.png, prototype-who-put-it-in.png), 29-loans-who-pays/ (figma-loans.png, prototype-who-pays-the-emis.png).

Step 0. Look first (rule 9): the frames and the folders above. Read first: entries 22 and 29 of the change log; `lib/v3/loans/v3_loans_page.dart` (the Share of your pay block today) and `loans_maths.dart` (`groupLoansByWho`), `lib/v3/savings/v3_savings_page_sections.dart` and `saving_maths.dart` (`computeWhoPutInBreakdown`, `V3WhoPutInBreakdown`, where a Who put it in already exists), V3.15a's rule, V3.15b's share rule. Say in 12 to 16 lines your plan, and what Who put it in looks like today against the frame, before writing code.

Why (Ancy, 4 Dec): "I didn't understand what Share of your pay is, can we remove it? Also add who pays how much." And Savings' answer to Spends' Who spent.

1. **Loans:** under the Left to pay card, **WHO PAYS THE EMIS, A MONTH** (caps), then two white cards side by side (radius 14): photo (28), name, the share on the right (mono 13 graphite), and the amount (mono 22) with "₹19.5L left": **You ₹1,14,100 · 82%, ₹19.5L left** and **Ancy ₹25,210 · 18%, ₹3.81L left**. Together they add up to the month's EMIs and the Left to pay card. **Together view only.** The Share of your pay block is removed from the page; the Add a loan sheet still shows what a new EMI does to your pay. Joint (Both) EMIs count half each (V3.15c). The names and "you" come from V3.15a's rule: Ancy sees herself as You.
2. **Savings:** under the Worth now card, **WHO PUT IT IN**, the same two cards: **You ₹3,25,000 · 54%**, **Ancy ₹2,76,000 · 46%**, adding up to Put in on the card above. Joint holdings count half each (V3.15h replaces that with the real split). **Together view only**; Saba's or Ancy's view is already one person. On the Goals tab and the top of the Portfolio tab (692:28678, 692:27903). If a Who put it in already exists, change it to the frame and remove what the frame removes; say what changed.
3. One card component for both pages (`V3WhoCard` or the nearest name) with the amount, the share and the optional "left" line; tested once.
4. Accessibility: each card reads "Saba, ₹1,14,100, 82 percent, ₹19.5L left"; 200 percent on 320 x 568 (cards stack); no colour-only meaning.
5. Tests: both cards add up to the totals above for fixtures with joint, one-sided and legacy rows; Together only (absent in a person's view); the Share of your pay block is gone and the Add a loan sheet still shows its line; the same page on the other phone shows the names the right way round. Goldens: Loans and Savings (Goals and Portfolio) in Together, at 393 and 320.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): Who pays the EMIs and Who put it in.
````

## V3.15h — Each holding says who put in what, and Bring in asks who

````
Do prompt V3.15h from product/PROMPTS-V3-PHASE15.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · Savings · Holding · Mutual funds · sheet" 692:30542 (`Who put it in · Mutual funds` 692:31081, `Holding/Mutual funds` 692:30807, `Row/Nifty 50 index fund` 692:31141), "Cove · Savings · Edit Mutual funds" 692:31175 (`Group/WHO PUT IT IN` 692:31214), "Cove · Savings · Bring in · 2 One kind (Mutual funds)" 692:32156 (`Group/WHO PUT IT IN` 692:32197), "Bring in · 3 Where you stand" 692:32263, "Bring in · 1 Pick what you have" 692:32110, "Cove · Savings · Sheet · Update values" 692:31698, "Savings · Add · SIP" 692:31781, "Add · One-time" 692:31922, "Add · New goal" 692:32038 (their `Row/Who puts in` rows). Prototype: `#today`, Savings › Portfolio › Mutual funds; Bring in; code in wave6.js (the holding override, `MF_FUNDS`, `wpiCards()`, `bringIn` step 2 override `ACT.biW`, `ACT.biWyou`, holdings `split` / `wsplit`, `inView` using them), style.css `.wp-in`. Exported: 24-who-put-in-each-holding/ (figma-mutual-funds.png, figma-bring-in-mutual-funds.png, prototype-mutual-funds-and-bring-in.png), 23-where-you-stand/.

Step 0. Look first (rule 9): the frames and the folders above. Read first: entry 24 (and 22, 23) of the change log; `lib/v3/savings/` (`v3_saving_kind_page.dart` or the holding sheet from V3.14e, the Bring in flow `saving_bring_in*.dart`, `saving_data.dart`, `saving_models.dart` (`SavingPutInBy`, `whoPutsIn`), `saving_maths.dart`), V3.15g's card, V3.15b's share rule. Say in 14 to 18 lines your plan, and how a holding stores who put in what today (and whether a real split exists in the data or only half each), before writing code. If the real split cannot be stored without a new column, **stop on that part**: build the rest with the data that exists, report what is missing, and do not add a migration.

Why (Ancy, 4 Dec): "when we check mutual funds there should be separation between how much Saba and Ancy have saved separately."

1. **A holding (Mutual funds sheet, V3.14e):** under Worth now and Values from 1 Oct, **Who put it in** (the cards from V3.15g) for this holding, **You ₹1,25,000 · 57%**, **Ancy ₹95,000 · 43%** (adding up to Put in ₹2,20,000). Then, in Together, the **You · 2** "₹1,39,750 now" and **Ancy · 2** "₹1,02,750 now" sections now shown (the funds each of you holds, Liquid fund your half of the Emergency fund SIP and so on, from the frame), then Coming up and History as before. Other holdings say who put it in on their Details row ("Both, ₹5,000 each", "You", "Ancy").
2. **Bring in › one kind:** after Worth today, **WHO PUT IT IN**, You · Ancy · Both (the tiles of V3.15c). Both has **Half each · Set amounts**: Set amounts lets you type yours (an underlined field), Ancy's is the rest, with the strip and both amounts ("You ₹70,000 · ₹50,000 Ancy" of ₹1,20,000) and the line "Type yours. Ancy's is the rest. Cove counts each of you separately from today." This unequal split is for a holding's put-in and is not the removed bill Custom split.
3. **Totals use the real splits.** The Savings home totals (V3.15g) become **You ₹3,40,000 · 57%**, **Ancy ₹2,61,000 · 43%** from the real splits, not half each; in a person's view a joint holding counts that person's part (V3.15b's hook, now filled). Where a holding has no recorded split, it counts half each as before.
4. Saved and read through V3.15a's rule so each phone reads its own side.
5. Accessibility, 200 percent on 320 x 568, no colour-only meaning.
6. Tests: a holding with a real split (cards, sections, totals add up to Put in); one without (half each); Bring in with You, Ancy, Both half each, Both set amounts (typed + rest = total; typing more than the total is refused with the app's usual line); the Savings home totals in Together and in a person's view; the same holding on the other phone. Goldens: Mutual funds sheet, Bring in one kind (each choice) and Edit Mutual funds, at 393 and 320.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): each holding says who put in what.
````

## V3.15i — Spends: the Who spent cards pick whose spends show

````
Do prompt V3.15i from product/PROMPTS-V3-PHASE15.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames (Figma ids, open these first): "Cove · Spends · v2 · Ancy's card picked (her spends below)" 692:16118, next to "Cove · Spends · v2 (heading over, Wed 21 Oct)" 692:15601, "v2 · Daily tab" 692:15754, "v2 · Spends tab" 692:15938, "v2 · over budget (Fri 30 Oct)" 692:17228; the `sec · Who spent` blocks 692:17600 and 692:18011. Prototype: `#today`, Spends, tap Ancy's card; code in wave7.js §10 (`S.spWho`). Exported: 43-spends-who-filter/ (figma-ancy-picked.png, prototype-ancy-picked.png).

Step 0. Look first (rule 9): the frames and 43-spends-who-filter/. Read first: entry 43 of the change log; `lib/v3/spends/v3_spends_page.dart` and its sections (Who spent, Categories, Daily, All, Biggest spends), `spend_providers.dart` (`v3ActiveWhoSpentProvider`, `computeWhoSpent`, the Categories, Daily, All and Biggest providers), `spend_maths.dart`, V3.15a's rule. Say in 10 to 14 lines your plan, before writing code.

Why (Ancy, 5 Dec): "if Ancy's button is clicked the details below will only be for Ancy, same for Saba."

1. Tap a **Who spent** card and it gets a 2 px `ink` outline; the other card fades. A line under the cards says "Showing Ancy's spends below. Tap the card again for both." (the real names).
2. Everything under it (Categories, Daily, All, Biggest spends) shows that person's spends only. **Category rows drop the budget left**, since budgets are shared (the frame shows what stays). The month's hero above and Bills below stay for both.
3. The pick is a filter of this page only: it is not the view switch (the Spends page has none in the frames; if the code has one, say so and leave it), it does not hold between pages, and it clears when you leave Spends or change month (say which; PROPOSED if the frame does not).
4. Tap the picked card again and both show. Your own card works the same way ("Showing your spends below. …").
5. Accessibility: the cards are toggle buttons ("Ancy, ₹…, showing" / "not showing"); the line is announced when it changes; 200 percent on 320 x 568; no colour-only meaning (the outline and the line both say it).
6. Tests: pick each card; the four lists and Biggest spends filter; Category rows drop the budget left; the hero and Bills do not change; tap again clears; the other person's phone is unaffected; spends paid by Both count as theirs by V3.15a's rule (state it). Goldens: Spends with Ancy picked and with Saba picked, at 393 and 320.
Compare after (rule 10): each against its frame.
tool/check.sh exit 0. Commit: feat(v3): the Who spent cards pick whose spends show.
````

## V3.15j — Phase 15 hardening

````
Do prompt V3.15j from product/PROMPTS-V3-PHASE15.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames: every id listed in V3.15a to V3.15i, plus the Frame map at the bottom of this doc.

Look first (rule 9): every screen changed in this phase next to its frame: the pill and menu on every page, the Who pays tiles, the Who pays the EMIs and Who put it in cards, the holding's split, the Spends filter.

1. Compare every changed screen with its frame (rule 10). Fix every difference that is not a decision; list the rest in build/reports/V3.15j_compare.md.
2. **The sum sweep (entries 16 and 36):** one test that walks every page that carries the switch (Money, Income, Bills, Loans, Savings, Time and Calendar, Routines, Habits, To-do, Mood, Accounts) and proves for each total it shows that Saba's view + Ancy's view = Together (where the page counts money or items), that Together is the default on every tab, that a pick holds inside the tab and resets on switching tab (Habits opens on your own view and restores the previous one), and that no page keeps a second, older who control. A guard: no `V3CalendarWho`-style per-page view state or per-phone saved view remains in lib/v3 (allow list with reasons).
3. **The mine / hers sweep (V3.15a):** with Saba as the home creator and Ancy not, the same fixture on both phones: every bill, loan and saving reads as one person's (or Both) on both phones, the Loans groups, the missed stack, the reminder recipient and the Who pays cards agree. Include rows saved by each person, as You, as the other, as Both, and legacy rows. Add the table to build/reports/V3.15j_mine_hers.md.
4. Accessibility: screen reader names and order on the pill, the menu, the tiles, the cards and the Spends toggles; text at 200 percent and 320 by 568 on every changed screen; tap targets 44 by 44; Reduce Motion on the menu; no colour-only meaning. Add the new screens to the contrast and text-scale tests.
5. Tone and privacy: grep tests that no new string contains "overdue", "kept" (except the exact allowed string), "fixed costs", "went out", "came in" or "The Nest"; that every new string is from a frame, the change log, or flagged PROPOSED (list them in build/reports/V3.15j_wording.md, "Ancy confirms wording"); that no name, amount, mood, paper, routine or photo reaches a log, analytics event or crash report from anything new; that "Just me" mood days never cross into the other person's view.
6. Data safety: a copy of a realistic v22 database upgrades with nothing lost (this phase adds no migration; say so and prove it with the schema version); every figure on Home, Money, Spends, Bills, Loans, Savings, Accounts, Time and Documents in Together is identical before and after for the same data, except where the change log says it changes (Share of your pay gone, Who put it in with real splits: list each in the report); a saved custom split keeps its amounts until edited.
7. Performance: switching the view on the longest pages (Bills, Loans, Savings, Calendar Month) with a realistic database, the Who spent filter on a long Spends list, on the V3.1g-fix benchmark; report frame times (desktop, labelled as such, unless a device is safely available; never run flutter drive against Saba's phone without --keep-app-running). A view change must not rebuild what does not depend on it.
8. Run the whole test suite and fix what is red. Run the v2 tests: with the v3 flag off, v2 is untouched.
tool/check.sh exit 0. Commit: test(v3): phase 15 hardening.
````

## V3.15k — Phase 15 release: 3.1.0-alpha.6

````
Do prompt V3.15k from product/PROMPTS-V3-PHASE15.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Frames: none.

No Figma for this prompt. Do not push, merge, tag, force-push, deploy or install anything. Do not switch branches.

1. Run the whole test suite and tool/check.sh. Fix what is red. Run the v2 tests with the v3 flag off.
2. A real-data check: open a copy of a v22 database with real v2 and v3 data and confirm nothing is lost; with real data open each page in Together, in Saba's view and in Ancy's view and check the sums; open a bill, a loan and a saving that were saved by each person and confirm each reads as the right person on both phones' views (use both viewer ids); a bill with a legacy custom split keeps its amounts; Who put it in and Who pays the EMIs add up to the totals above them.
3. Release: version `3.1.0-alpha.6+20` in pubspec, `kCoveCurrentAppVersion` set to `3.1.0-alpha.6` and the About display (`v3.1-alpha.6 (20)`) together; tool/check_version.dart must pass (say what the About row reads). Re-record only the golden tests that print the version, as in V3.12r. Schema stays v22 (no migration; say so). Changelog entry "Cove 3.1.0-alpha.6" (Outcome and Under the Hood): one view switch (Together, Saba, Ancy) on every shared page and Together by default; Who pays as three photo tiles, half each, photos on the rows; Who pays the EMIs and Who put it in; each holding says who put in what; the Who spent cards pick whose spends show; the fix for bills and loans that read as mine on one phone and hers on the other; what still waits for the rest of 3.1 (money changes and Skip this month, time, file sync, documents, joining and the release).
4. A new product/ROLLOUT_V3_1_ALPHA6.md for Saba: Back up now on both phones; adb install -r (never uninstall; Ancy's phone needs at least 1 GB free outside Cove); the label goes from v3.1-alpha.5 (19) to v3.1-alpha.6 (20); what to try (open Money, Bills, Loans, Savings, Time, Routines, Habits, To-do and Mood and use the pill: Together, Saba, Ancy; Habits opens on yours; add a bill and pick You, Ancy and Both; check that a bill Ancy saves as You reads as hers on your phone and as yours on hers, and the same for a loan; look at Who pays the EMIs and Who put it in; open Mutual funds and Bring in and see who put in what; tap Ancy's card on Spends); what still looks the old way (Skip this month, money and time updates, file sync, documents, joining and sign-up). The mine / hers check needs both phones: spell out the three bills to compare. Any migration or function (expected: none). The Git part: check with git which of alpha.1 to alpha.5 are merged and tagged (expected: all five); merge `feature/v3-1` at this commit (fast-forward only), push, and tag alpha.6 on its release commit (`git log --grep "release: v3.1-alpha"`); say which steps cannot be undone (the push and the tag). Because test/v3/failures/ files are often modified, give the merge without switching branches: `git branch -f main feature/v3-1`, then `git push origin main`, then the tag and its push. Use the branch name the runner worked on.
5. Collect every "Built without a design" section from the Phase 15 reports and every NO-FRAME comment added in Phase 15 into build/reports/V3.15_unframed.md (name, where it opens, built from, screenshot at 393 wide in build/compare/V3.15k/unframed/, what to check). A NO-FRAME screen missing from a report is a bug: add it. Also copy the screenshots and the list into review/unframed-screens/phase15/ with a phase15-list.md (the folder is local to Saba's Mac and is not committed; create it if it does not exist and do not touch its other files). List build/reports/V3.15j_wording.md in the rollout.
6. Build the release APK and print the install commands; do not install.
7. Report the numbers: files added, tests added, goldens added, check.sh result, frame times, APK size change.
tool/check.sh exit 0. Commit: release: v3.1-alpha.6.
````

## What comes next
Phase 16: Money, with the bill and loan **Skip this month** (tracker b02), the loan-free-sooner section with the which-loan line (entry 66's second half), the new spend flow, missing screens, Bills and Income cards, interest saved and expected income. Then Time (17), file sync (18), Documents and the rest (19), and joining with the release of 3.1 (20).

## Findings map
| Change | Where it is built |
|---|---|
| 15 Who pays on every bill | V3.15c |
| 16 Together / Saba / Ancy | V3.15b (switch), V3.15d, V3.15e, V3.15f (pages) |
| 22 Who put it in (Savings) | V3.15g |
| 24 Each holding says who put in what | V3.15h |
| 25 The switch is a small menu | V3.15b |
| 29 Who pays the EMIs | V3.15g |
| 36 One switch on every shared page | V3.15b, V3.15d, V3.15e, V3.15f |
| 43 Spends: the Who spent cards pick whose spends show | V3.15i |
| 66 Together by default (first half) | V3.15b; the which-loan line goes to Phase 16 |
| 74 Habits opens on your own view | V3.15b |
| Saba, 8 Dec: mine / hers mismatch | V3.15a, checked again in V3.15j |

## Frame map (Saba's file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove 5 Dec" `688:11175`)
| Area | Ids |
|---|---|
| Money, the view switch menu, Income, Money on the way, Salary view | 692:13559, 692:13784, 692:14603, 692:15224, 692:14909 |
| Bills, Add a bill, Add a subscription (monthly, yearly), Edit bill, Edit bill with Buys time, Bill (Laundry, missed), All bills paid | 692:19967, 692:19555, 692:19681, 692:19859, 692:20082, 692:33189, 692:20199, 692:20402 |
| Loans (Loan-free, all, You folded, missed EMI on top), Add a loan, Edit loan, Who pays the EMIs | 692:20429, 692:20558, 692:22224, 692:25533, 692:25650, 692:23352, 692:20507 |
| Savings (Goals, Portfolio, missed saving), Who put it in, Mutual funds sheet, Edit Mutual funds, Bring in 1 to 3, Add SIP, One-time, New goal, Update values | 692:28297, 692:27854, 692:31285, 692:28678, 692:30542, 692:31175, 692:32110, 692:32156, 692:32263, 692:31781, 692:31922, 692:32038, 692:31698 |
| Spends v2, Ancy's card picked, Daily tab, Spends tab, over budget | 692:15601, 692:16118, 692:15754, 692:15938, 692:17228 |
| Calendar (Day, Week, Month, You, View menu), Time in Ancy's view | 692:33260, 692:34010, 692:34319, 692:35861, 692:36331, 692:36631, 692:36833, 692:41837, 692:41916, 692:41989 |
| Routines, Habits (Saba, Ancy read only, Together) | 692:38905, 692:39797, 692:40878, 692:41137 |
| To-do, Mood, Accounts and cards | 692:42849, 692:42905, 692:43034, 692:43242, 692:43455, 692:44630, 692:32843 |
| **Not in the file** | The pill and menu on To-do, Mood and Accounts (if the frame carries none), the "Saved with ₹X and ₹Y. Saving makes it half each." line, the per-view sub-lines where a page has no frame: build from the change log and flag NO-FRAME |
