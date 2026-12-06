# Home: missed payments as a stack (V3.12k, change 19)

*6 Dec 2026.* Figma `692:12931` "Card · missed payments, stacked (3)" on `692:12915`; prototype `wave6.js` (`missedList`, `homeCard`, `ACT.hstkNext`, `homeStatus`, `SCREENS.bills.after`).

## Decisions
- **One list.** `v3HomeMissedStackProvider` holds every missed by-you bill, EMI and saving. The headline counts the same commitments (same evaluator, viewer rule and inputs) and the same savings, so the card and the headline always agree.
- **One card per commitment, one per SIP.** A bill or EMI that slipped several months is one card for its oldest missed cycle, as before. A saving follows the same rule: `oneMissedSavingPerSip` keeps the oldest missed instalment of each SIP. Without this, a SIP with months of missed instalments would have filled the stack with one card per month.
- **Order:** EMIs, then savings, then bills, each oldest first (the prototype's and Figma's order: Wedding loan, Amma & Appa's gift, Laundry).
- **Savings join the stack.** Before, the missed-saving card only showed once no bill or EMI was missed. Now it peeks under them. The `missedSaving` slot kind remains for a saving alone.
- **Geometry.** Layer 2 sits 9 down at 95% width; layer 3 sits 18 down at 90% width and **70% opacity** (the prototype's `.hstk-b.b2 { opacity:.7 }`; the Figma widths are 335.35 and 317.7 of 353). Each layer is the same height as the top card, so 9 and 18 show below it. The space under the card is 30 (the Figma frame is 194 against a 164 card), or 28 with two cards. It includes the 16 gap, so the tap target on the edge is at least 44.
- **Motion.** The top drops 10, scales to .97 and fades in 160 ms (ease-in). The next rises from 8 down, .96 scale and .4 opacity in 260 ms (`flowOut`). Reduce Motion uses a 150 ms cross-fade. A card that clears rises the same way.
- **Opening.** Pushed on Home's navigator, so Back returns to Home with the same card on top: Bills (`focusSubscriptionId`), the loan (`V3LoanPage`), the goal (`V3GoalPage`), or Savings when the SIP has no goal.
- **Bill actions.** Mark as paid only. Skip this month (change 21, Phase 16) goes beside it in the same `Wrap`, so adding it does not move the card at 393.
- **Remind me tonight** keeps today's behaviour: it schedules and toasts, and the card stays.

## PROPOSED (Saba to confirm)
- "Two payments slipped by. Sort them today." (no frame for two).
- One missed saving per SIP, not one per month (see above).
- The Bills section is still titled "Still to go"; the prompt and the prototype say "Due".
