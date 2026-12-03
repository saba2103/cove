# Cove v3: screens and wording built without a design

*3 Dec 2026.* One list for Saba to review. Everything here was built by the agent from an existing pattern (the V3.2c sheet and rule 6) because Figma had no frame for it. Source: the Phase 2 to 6 reports in `build/reports/`. Phase 7 and later add their own entries (`build/reports/V3.7_unframed.md`, collected in V3.7n).

How to read it: **Screen** = what it is. **From** = the pattern it copies. **Check** = what to look at on the phone. Wording marked "Ancy confirms" also needs her yes.

## Phase 2: Spends
| Screen | From | Check |
|---|---|---|
| "Discard this?" quick sheet (V3.2c), buttons "Discard" and "Keep it" | the "Delete this spend?" sheet (486:14128) | Button labels. Reached from every v3 add and edit sheet. |
| Empty search and empty filter result on All spends (V3.2j): "0 spends · ₹0" | the summary line of 486:14201 | No separate empty frame exists. |
| Legacy categories (Entertainment, Shopping, General) mapped to the 8 v3 categories (V3.2b) | decision, not a screen | Confirm the mapping. |

## Phase 3: Income and reports
| Screen | From | Check |
|---|---|---|
| Pay plan overshoot (V3.3d): only the burnt minus amount shows, no line of words | none | Say if you want a sentence there. |
| Month picker row label "Report" (V3.3g) | the prompt | Frame 486:14713 has no label. |
| "FOR NOVEMBER" next-month budget suggestion (V3.3f, V3.3g) | inferred rule: highest spent over budget above 1.25, midpoint rounded to ₹500 | Rule and wording are a guess. |
| Day-one Home artwork slots (V3.3h) | left out until Phase 9 | Line icons only. |

## Phase 4: Bills and loans
The Phase 4 reports state no unframed screens (NOTES: none). Still look at these, which were built to rule 6 and the V3.4d and V3.4h sheet pattern, and check each has a frame:
| Screen | Check |
|---|---|
| Stop bill, Cancel subscription, Delete this loan? confirms (V3.4d, V3.4h) | Wording and buttons. |
| Mark N as closed: payoff amount stays on this phone only (V3.4j) | Decide if it should sync (tracker d04). |

## Phase 5: Accounts and cards
| Screen | From | Check |
|---|---|---|
| Add account and Add card sheets (V3.5b): "Add account", "Only the nickname and last 4 digits." | V3.2c, V3.4d, V3.4h sheets | All wording. Ancy confirms. |
| Edit account, Edit card, "Start tracking again" (V3.5b) | same | Wording. |
| Stop tracking, Delete and "Stop tracking instead?" confirms (V3.5b) | rule 6 | Wording: "Past spends and linked items keep its name." |
| "Link N EMIs to <card>?" offer sheet (V3.5b) | V3.4h pattern | Matching rule (brand and owner) and wording. |
| Statement day picker, 1 to 31 plus Last day (V3.5b) | 486:21617 | Looks. |
| Validation lines and toasts: "Give this account a nickname.", "Enter the last 4 digits.", "Added <name>", "Stopped tracking <name>" (V3.5b) | sheet vocabulary | Wording. |
| Bank hero line with no covering income: "<N> auto-debits. First one on <day> <Mon>." (V3.5e) | none | Tracker d03. |
| Back pill on Accounts day one when opened from More (V3.5e) | none | Frame has no back button. |
| Stopped accounts section and read-only page with "Start tracking again" (V3.5e) | none | Layout and wording. |
| Card pay-by date: 20 days after the statement day when no due day is set (V3.5a, V3.5f) | inferred | Tracker d02. Ancy confirms the 3 new reminders. |

## Phase 6: Savings
| Screen | From | Check |
|---|---|---|
| Edit SIP, Edit saving, Edit goal (V3.6c): "Save changes" | V3.2c, V3.3c, V3.4d, V3.5b sheets | Wording. |
| "+ New saving kind" sheet: "New saving kind", "Fixed yearly rate?" (V3.6c) | same | Wording. |
| Small pickers: Who puts in?, Remind me, By when?, Folio number, Fund name, Worth now, Already saved for it (V3.6c) | same | Wording. |
| Stop this SIP?, Delete this SIP, saving, goal confirms; toasts and validation lines (V3.6c) | rule 6 | Wording. |
| "Close this goal?" ("The money stays in Savings.", "Close the goal", "Keep it") and toast "Goal closed" (V3.6e) | rule 6 | All wording is the agent's. Ancy confirms. |
| Goal Details rows open the whole edit sheet, no small pickers (V3.6e) | none | Behaviour. |
| Emergency fund goal page "SIZED FOR YOU" (V3.6e) | V3.6d meta | No frame. |
| "All history →" is a stub, no frame for the full list (V3.6d) | none | Dead end until built. |
| Bank page has no SIP rows (V3.6d) | none | Needs a decision or a frame. |
| "Who put it in" hidden when there is no partner (V3.6d) | none | Solo layout. |
| "Add to what's there?" sheet, Pays from sheet, Goal sheet, "Add funds one by one" (V3.6g) | V3.2c | Wording. Brought-in entries go to Both, or You if alone. |
| Goal reached and fund full wording for non-gift goals: "You did it", "Done with it?" and the footers "Your goal. You both see this." and "You both see this." (V3.6h) | inferred | Ancy confirms. Whether the top card names its goal. |
| Savings top card showing a reached goal (V3.6h) | the celebration card | No frame. |
| Reminder, settings and toast lines for savings (V3.6f) | none | Listed in `V3.6f.md` and `V3.6j_wording.md`. |
| Line icons standing in for illustrations (V3.6c, V3.6d) | none | Phase 9. |

## What to do with this list
Open each screen on the phone after installing the alpha that has it, tick it off in the tracker, and tell me what to change. The wording needs Ancy's yes in one go: the Phase 6 report `build/reports/V3.6j_wording.md` already collects Phase 6, and the Phase 5 strings are in `V3.5b.md`, `V3.5e.md` and `V3.5f.md`.
