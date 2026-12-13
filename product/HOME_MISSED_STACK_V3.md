# Home: missed payments as a stack (V3.12k, change 19)

*6 Dec 2026.* Figma `692:12931` "Card · missed payments, stacked (3)" on `692:12915`; prototype `wave6.js` (`missedList`, `homeCard`, `ACT.hstkNext`, `homeStatus`, `SCREENS.bills.after`).

## Decisions
- **One list.** `v3HomeMissedStackProvider` holds every missed by-you bill, EMI and saving. The headline counts the same commitments (same evaluator, viewer rule and inputs) and the same savings, so the card and the headline always agree.
- **One card per commitment, one per SIP.** A bill or EMI that slipped several months is one card for its oldest missed cycle, as before. A saving follows the same rule: `oneMissedSavingPerSip` keeps the oldest missed instalment of each SIP. Without this, a SIP with months of missed instalments would have filled the stack with one card per month.
- **Order:** EMIs, then savings, then bills, each oldest first (the prototype's and Figma's order: Wedding loan, Amma & Appa's gift, Laundry).
- **Savings join the stack.** Before, the missed-saving card only showed once no bill or EMI was missed. Now it peeks under them. The `missedSaving` slot kind remains for a saving alone.
- **Geometry.** Layer 2 sits 9 down at 95% width; layer 3 sits 18 down at 90% width and **70% opacity** (the prototype's `.hstk-b.b2 { opacity:.7 }`; the Figma widths are 335.35 and 317.7 of 353). Each layer is the same height as the top card, so 9 and 18 show below it. The space under the card is 30 (the Figma frame is 194 against a 164 card), or 28 with two cards. It includes the 16 gap, so the tap target on the edge is at least 44.
- **Motion (V3.12o).** Swipe up for the next card, down for the previous; the order loops. The top card follows the finger (one card = 150 px): up, it lifts 150, scales to .97 and fades out while each card behind moves to the slot in front (y, scale, opacity); down, the last card drops in from 70 above at .97 and the others go back a slot. Past one card the finger's travel halves. Release commits past 30% or on a fling above 0.5 px/ms past 5%, otherwise springs back; spring stiffness 520, damping 36, clamped to one card, a commit carries 0.6 of the fling. Tapping the edge and "Show next missed payment" run the same spring as a swipe up. One payment: it nudges 8 px at most and springs back. One `selectionClick` per commit, none on a spring back.
- **Gestures.** The stack claims a vertical drag only when it starts on it, is at least twice as vertical as horizontal, and Home is not already scrolling. A touch during a spring stops it where it is; the finger takes over, or it settles from there. Buttons work while it settles. The stack's recognizer uses the phone's touch slop (`MediaQuery.gestureSettings`), the same as Home's scroll; with the 18 px default Home won every slow drag on Android (V3.21f). A touch while Home is still coasting after a fling is Home's (Flutter ignores pointers on a flinging page).
- **Motion at rest and on clearing.** A card that clears (Mark as paid) rises from 8 down, .96 scale and .4 opacity in 260 ms (`flowOut`). Reduce Motion: no follow and no spring; a swipe past 30% swaps with a 150 ms cross-fade.
- **Cheap.** While moving, the cards behind are real cards scaled (not re-laid out) in `RepaintBoundary`s at the top card's height; only slot transforms and opacity layers change per frame. At rest they are plain peeks and no layer is added.
- **Opening.** Pushed on Home's navigator, so Back returns to Home with the same card on top: Bills (`focusSubscriptionId`), the loan (`V3LoanPage`), the goal (`V3GoalPage`), or Savings when the SIP has no goal.
- **Bill actions.** Mark as paid and Skip this month (change 21, V3.16a) in the same `Wrap`. Skip calls `skipBillMonthWithToast` for the card's due date: "Skipped for <Month>" with Undo, and the card leaves the stack. Spoken as "Skip <bill> for <Month>". EMIs keep Remind me tonight until V3.16b.
- **Remind me tonight** keeps today's behaviour: it schedules and toasts, and the card stays.

## PROPOSED (Saba to confirm)
- Up is next, down is previous (V3.12o).
- "Show previous missed payment" (screen-reader action, NO-FRAME copy, V3.12o).
- "Two payments slipped by. Sort them today." (no frame for two).
- One missed saving per SIP, not one per month (see above).
- The Bills section is still titled "Still to go"; the prompt and the prototype say "Due".
