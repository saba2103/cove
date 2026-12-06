# Home Spent widget: over budget (V3.12f, change 01)

*6 Dec 2026.* Source: change log entry 01 (Ancy, 27 Nov), Figma `Widget/Spent` (State=On budget, State=Over budget), prototype `charts.js` `spentDial()`.

## When the card is over budget
- `V3SpentWidgetData.isOverBudget` = this month's day-to-day spends > the month's budget, computed as `spendAmountInPaise(budget - spent) < 0`, the same expression `computeMonthSpendTotals` uses for Spends. Exactly on budget is not over.
- Day-to-day spends = `isDayToDaySpend` (no transfers, no bill or EMI mirrors), the Spends page's set.
- Boundary: the calendar month of `homeClockNowProvider` (`formatBudgetMonthKey`), because `monthStartsOnProvider` is 1. At 00:00 on the 1st the card is back to normal.

## Colour of the number
| State | Number |
|---|---|
| On pace | ink |
| Ahead of pace, under budget | burnt |
| Over budget | ink (kept black so the card is not too red) |

Before V3.12f the number was burnt only when over budget (`spent_widget.dart`, its test in `v3_home_widgets_test.dart` and the `v3_home_spent_over_budget` golden). Ahead of pace was not shown at all.

## Drawing over budget
- Card white, 1.5 px `spendOver` outline drawn inside (foreground decoration; size unchanged).
- Block = everything spent. Grey width = block × budget ÷ spent (₹52,340 on ₹50,000 over 155 px → 148 grey, 7 red). Grey 1 px hairlines keep the on-budget positions; red 1.5 px lines start 2 px past the budget edge, every 4 px. No tick.
- Label row: warning icon + SPENT and "₹2.3K over", both `overText`. No chip in either state.
- Label row layout: SPENT takes its natural width up to 55 % of the row; the budget text is right-aligned in the rest, pinned to the block's right edge. Both scale down rather than overlap (200 % text, the 134 px card at 320).
- Short forms: from ₹1L the short form is L, so the widest strings are "₹99.9K over" and "₹9.99L over"; "₹999K over" cannot appear.
