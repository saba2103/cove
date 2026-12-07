# Item sheets: view first, the pencil makes it the form (V3.14c)

*7 Dec 2026. Changes 27 and 44 of the 5 Dec handoff. Frames: Spend `692:16547`, Edit spend `692:16751`, Category `692:16264`, Day sheet `692:15374`, Mood today `692:43826`, Salary view `692:14909`.*

## The rule
An item (a spend, a category, a mood day, and later bills, loans, goals and the rest in V3.14d to f) opens as a **sheet over the page you are on**, never as a pushed page. The page stays drawn behind under the dim (`V3Colors.scrim`) and keeps its scroll position.

## `V3ItemSheet` (`lib/v3/widgets/v3_item_sheet.dart`)
- **Built on `V3Sheet`.** Radius 24 on top, a grabber, and the dialog is named after the item (`semanticLabel`).
- **Short** items (`V3ItemPage.tall == false`) sit at the bottom, as tall as their content. **Tall** items (a category) sit 54 from the top (`V3Size.sheetTopClearance`) and scroll inside.
- **The view** has a top row: a pencil (only when the page has an `edit`) and a close. Both are 40 round `paper` buttons in 48 targets, 8 apart, with 20 glyphs (`V3Size.itemSheetIcon`). The pencil reads "Edit <name>" and the close reads "Close". The view is read only: no chevrons, no Delete, and an empty field reads "Not added" in `midText`.
- **Edit** is the same sheet and the same route. It grows to full height under one bar: **Cancel** (17, ink) · **Edit <thing>** (centred) · **Save** (17, burnt; `midText` while there is nothing to save).
  - The form's big title and bottom Save go. Delete this … stays at the end of the form.
  - Save lands on the view; the form shows "Saved changes".
  - Cancel lands on the view with no toast, since nothing was saved.
  - A changed form asks "Discard this?" (`V3DiscardGuard`) on Cancel, Close, the dim and Android back.
- **Stacking:** `V3ItemSheet.open` swaps a view in place when called inside a sheet. The top row then shows "‹ <previous name>" (spoken "Back to <name>", NO-FRAME). Android back goes back one, closes from the first view, and acts as Cancel in a form.
- **The form contract:** `V3ItemPage.edit` builds the form with a `V3ItemForm`.
  - The form calls `setSave` (null disables Save) and sets `isChanged`.
  - On success it calls `saved()`, or `saved(replaceWith: page)` when the item's id changed.
  - It can call `closeSheet()` (after a delete) and toast through `toastHost` / `pageToastHost`.

## PROPOSED 1: open over where you came from
An item opened from elsewhere opens its sheet over that page: Search, and the card page's spends. Home, notifications, the missed stack and the calendar open the Spends page today, not a spend, so nothing changes there.

## Pilot (V3.14c)
- **Spend:** `V3SpendSheet` replaces `V3SpendDetailPage` and keeps its keys. The pencil key is the old `v3_spend_detail_edit`. Edit embeds `V3EditSpendSheet(form:)`, and Delete is at its end (`V3EditSpendSheet.deleteButtonKey`).
- **Category:** `V3SpendCategorySheet` replaces `V3SpendCategoryDetailPage` (tall, keys kept). It has no pencil yet; Edit category comes in V3.14g, which also restyles the hero card to the frame.
- **Day sheet:** built on the item sheet: a close only, and spends swap in place.
- **Mood day:** `V3MoodDaySheet` opens from the week dots, today included. Only today's own entry has a pencil. The form (NO-FRAME) is the check-in's fields, saved once on Save. Photo and voice stay on the Mood page.

## Bills, subscriptions, income and loans (V3.14d)
*8 Dec 2026. Frames: Bills `692:19967`, Edit bill `692:20082`, Laundry missed `692:20199`, Cook time bought `692:39607`, Edit bill with Buys time `692:33189`, New subscription `692:19681` / `692:19859`, Salary view `692:14909`, Edit salary `692:14232`, Edit one-time `692:14862`, Income `692:14603`, Delete income link `692:14328`, Loans `692:20558`, loan views `692:22609` / `692:22860` / `692:23088` / `692:25270`, Edit loan `692:23352`, Delete loan link `692:23481`, Mark 3 as closed `692:23716`, Did you pay it `692:25218`, Add a loan `692:25646`.*

- **Bill and subscription** (`V3BillItem`, `v3_bill_item_sheet.dart`): a short view. It shows the name, the line ("Home · every month on the 7th. Paid by hand, then ticked."), the amount, the split, then the rows October / Paid from / Who pays / Remind me, and the TIME BOUGHT card when one exists.
  - The pencil opens Edit bill or Edit subscription in the same sheet, with the subtitle "Changes count from the next one." The form ends with Stop this bill / Cancel this subscription above Delete this bill.
  - A missed or due month shows "Mark as paid" beside Close in the view, never in the form.
- **Income** (`V3IncomeItem`, `v3_income_item_sheet.dart`): a short view, opened by a tap on an income row. It shows the amount, whose it is and where it is from, then Goes into / Who earns it / Comes in.
  - The pencil opens Edit salary ("Changes count from today. Past months stay.") or Edit income (one-time), with Delete this income at its end.
- **Loan** (`V3LoanItem` / `V3LoanView`, `v3_loan_view.dart`): a tall view for every kind.
  - **View:** header, hero, Next EMI, Paid, Details (read only, "Not added").
  - **Action (stays in the view):** the missed card (Did you pay it? / Remind me tonight), Mark it paid early, All EMIs (page), Close it early (page), Reopen on a closed loan. A linked bank or card in Details still opens its page; it is a page, not an edit.
  - The pencil opens Edit loan (the New loan form, filled in), with "Changes count from the next EMI." and Delete this loan at its end. The pencil hides on a closed loan (`V3ItemPage.editGate`).
  - `V3LoanPage` and its back row are gone. Close early and All loans stay pages.
- **PROPOSED 1 extended:** the missed stack on Home and a bill or loan notification now open the item's sheet over where you are, not the Bills page.
- **`V3ItemPage.leading`**: the item's icon sits left of the top row in a view; the ‹ back row takes its place when stacked.
- **`V3ViewRow`** (`v3_view_row.dart`): the shared read-only row (label left, value right, "Not added" when empty, left-aligned at large text).

## Goals, holdings, savings, cards and accounts (V3.14e)
*8 Dec 2026. Frames: `692:28297`, `692:27854`, `692:28704`, `692:29275`, `692:29859`, `692:30424`, `692:30542`, `692:31175` (goals), `692:32904` Edit SIP, `692:32984` Edit one-time saving, `692:32156`, `692:31640`, `692:31698`, `692:30486`, `692:31273` (holdings), `692:44630`, `692:44807` HDFC Regalia, `692:45081` Bank ••7781, `692:32715` Edit card, `692:32767` Edit account, `692:32764`, `692:32826`, `692:32876` stopped account.*

- **Goal** (`V3GoalItem` / `V3GoalView`, `v3_goal_view.dart`): tall. Every action stays in the view. Details are read only. The pencil opens Edit goal (`V3GoalSheet(form:)`, "What you’ve saved so far stays."), which ends with Stop the ₹… a month, Close this goal and Delete this goal. The pencil hides on a closed goal. Delete still hides on a goal with put-ins (existing rule).
- **Holding** (`V3HoldingItem` / `V3HoldingView`, `v3_holding_view.dart`): tall. Update values and Bring in stay sheets over the view. The pencil opens Edit <kind> (`V3EditHoldingForm`): Held with, Put in so far, Worth today (not for rate kinds), Who put it in (with a partner). Both is half each; Set amounts is not built (decision n13). There is no Delete on a holding.
  - **PROPOSED (no migration):** a holding has no row of its own. Worth today is a typed value as of today, as Update values records it. Put in so far moves the newest brought-in entry by the difference (with none, a raise brings one in) and cannot go below what SIPs and one-time savings put in. Held with and Who put it in go on that entry and the kind's running SIPs.
- **SIP / one-time saving** (`V3SavingItem`, `v3_saving_detail_sheet.dart`): short read-only view. The pencil opens the form it was added with (`V3SavingSheet(form:)`), Delete at its end. A goal's "used" row has no pencil.
- **Card / bank account** (`V3AccountItem`, `v3_account_item_sheet.dart`): tall. The pencil opens Edit card / Edit account (`V3AccountSheet(form:)`). Stop tracking keeps its pop-up. A stopped account has no pencil.
- **Swap and scroll:** a view swapped in starts at its top; ‹ back restores the offset of the view under it.
- **Edit bar at large text:** Cancel and Save sit in equal slots as wide as the wider of the two, and the title wraps between them.
- **Built without a design:** "This goal is gone.", "This saving is gone.", the card or account deleted while open ("Deleted"), and the Edit holding save rules above.
