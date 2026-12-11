# Day one, every tab (V3.12h)

*6 Dec 2026. Changes 06 and 35 of the handoff change log; Figma "2 · Day one, every tab" (692:47975).*

## The pattern
- One shared component, `lib/v3/widgets/v3_day_one.dart`. `V3DayOneBody` = the tab's illustration, headline, one line, then `V3DayOneSteps`. Home and Spends draw their own top and use `V3DayOneSteps` alone.
- `V3DayOneSteps`: START HERE with "Step n of m" (hidden for a single step), the first step not done as the page's one burnt button with its line under it, then THEN and the remaining steps as lines (1 px ink rule on top, a `line` hairline under each row): numbered ring, title, one line, chevron.
- A done step keeps its place: green ring with the check icon and the word "Done". The button moves to the next step not done.
- Every step done while the page is still on day one: "ALL SET" and, if the page passes `onAllSet`, a burnt button to the page (prototype `d1open`). No tab reaches this today (see below).
- Accessibility: the button and each row are buttons named "Step 2 of 3, Set a monthly budget, Cove turns it into a daily amount." (or "..., Done"). Order follows the page. Rows are at least 48 high.
- Type: titles Urbanist SemiBold 17, lines Medium 15 (the handoff's step; the frames say 14), digits Space Mono Cove.

## Can "All set" happen?
Each tab leaves day one when its first record exists, so a done step only shows on tabs that track steps one by one:
- Home: no. A budget counts as a record, and income + partner + plan ends day one, so the last step is never done on the page.
- Money: no. It leaves day one when income, bills and loans all exist, or at the first spend.
- Spends: no. A budget or a spend ends day one.
- Mood: no. "Add today’s mood" opens the check-in, which ends day one.
- Income, Bills, Loans, Savings, Time, Routines, Habits, To-do, Documents, Accounts: no. Their steps are never marked done; the first record ends day one.

## Open (PROPOSED, for Saba)
- Home's "Invite <partner>" line stays until Phase 20 moves the invite to sign-up. With it Home reads "Four steps, in any order." (no frame has words for four).
- Home's budget step can't be seen as "Done" because the exit rule treats a budget as a record. Keep the rule, or drop the budget from it?

## Empty pages built like day one (V3.19i, change 68)
- Routines, Habits and Archived lists use `V3EmptyPage`: illustration, headline, one line, HOW IT SHOWS with a ghost row (dashed `ghost` hairlines, 55 percent, never tappable, hidden from the screen reader), one action. The header sub reads "None yet" and has no + or view pill.
- The other day-one pages (Home, Money, Income, Bills, Loans, Savings, Time, To-do, Mood, Documents, Accounts) keep START HERE / THEN: their frames have no ghost-row words, and copy is never invented.
- A page leaves its empty state at its first record. Archived to-do lists, stopped habits and stopped accounts count as records.
- More's cards say what to add first while their area is empty ("Nothing on the list yet", "Check in tonight", "Add your first paper", "Add a card or an account"), and their count line otherwise.
