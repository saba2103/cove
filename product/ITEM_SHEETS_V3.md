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
