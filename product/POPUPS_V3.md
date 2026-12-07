# Pop-ups, the one confirm, and "Discard this?" (V3.14a)

*7 Dec 2026. Changes 49, 57 and 59 of the 5 Dec handoff; Figma "Ancy's Cove 5 Dec" (`688:11175`).*

## The rule: pop-up or sheet
- **Pop-up** (`V3Popup`, `lib/v3/widgets/v3_popup.dart`): a quick decision, or a small focused choice that needs no scrolling. Every confirm, Link EMIs, New saving kind, Your own clash, New list, Rename list, the list menu, Add a photo, Pair a device, Export and its three results. The pickers move in V3.14h.
- **Bottom sheet stays** (`V3Sheet`): item views, edit forms, multi-step adds (spend, plan, bill, mood, paper), filters, and the pickers' forms until V3.14h.

## The pop-up
- A card in the middle: 20 from each side (353 wide at 393), radius 24, `V3Colors.bg`, no grabber.
- Inside: 24 above and below, 20 at the sides (Figma `692:19286`; the prototype's `.body` has 20 below, Figma wins for layout).
- Two soft shadows, `V3Shadow.popup`: 0 2 6 at 6% and 0 20 48 at 18%. The dim is `V3Colors.scrim` (ink at 42%).
- It scales in from 96% and fades in over `V3Motion.popup` (260 ms, the sheet's easing). With Reduce Motion it only fades.
- A tap on the dim and Android back both pop with `null`, the same as No. The keyboard lifts the card. A card taller than the screen scrolls inside.
- Accessibility: the card is a dialog (`scopesRoute`, `namesRoute`) named by its question. The dim is not a screen-reader stop (`semanticsDismissible: false`). The first button takes keyboard focus (`V3Button.autofocus`), and Enter or Space presses it.
- **Tracking:** `V3Popup.show` pushes a `V3PopupRoute` whose page sits in the same `V3ModalTracker` the sheet uses. So `V3Sheet.hasOpenModalSheet` is true while a pop-up is open, and the month report's "is anything open" check, the nav and the one-bar guard behave as they do with a sheet. A `PopupRoute` is not a page, so the nav host never draws a bar for it.

## The one confirm
`V3ConfirmPopup` / `V3ConfirmPopup.ask`:
- The question in caps (`V3Text.widgetCaps`, graphite). Then 8, then the thing's name alone (`V3Text.sheetTitle`).
- Optional quiet rows (`V3ConfirmRow`, 17, a hairline under each, only the digits mono). Then the line (Medium 15, graphite, line height 22): 10 under the title, or 12 under the rows.
- 28, then a burnt Yes and a white No side by side (54 high, 10 apart). They stack at large text or under 260 wide.
- `requireTyped`: a "TYPE … TO CONFIRM" field. Yes stays at 40% until the word is typed.
- `undoToast`: shown after Yes. Use it where the thing can come back; give none for a paper or for everything.
- Type snap (deliberate): the frames' Bold 11 caps and Bold 28 title use the handoff's type steps (`widgetCaps` 12 and `sheetTitle` 26), as every v3 sheet already does.

## "Discard this?"
- `V3DiscardPopup.ask`: DISCARD THIS? · Your changes · "What you typed goes. Nothing is saved." · **Discard** / **Keep editing**.
- `V3DiscardGuard` is the one place a form asks. Wrap the form's sheet in it.
  - The form counts as changed after any tap inside it, or when its `isChanged` says so (text that arrives without a tap).
  - The tap that asks to close never counts: the tap mark is committed in a microtask after the tap's own handler runs, and `confirmLeave` drops a pending mark.
  - Close and Cancel call `requestClose`. The dim and Android back reach the guard's `PopScope` through `Navigator.maybePop`.
  - An untouched form closes silently.
- `V3AddSheetFrame` (every multi-step add) uses the guard inside, so its forms need nothing more.

## The new confirms and links (V3.14b)
- **Ink links above Delete** (`V3ConfirmLink` in `lib/v3/widgets/v3_delete_link.dart`): the same row and 48 hit target as `V3DeleteLink`, ink SemiBold, no bin. Edit bill / Edit subscription: **Stop this bill** / **Cancel this subscription**. Edit goal: **Stop the ₹… a month** (only while a put-in runs, the real amount, digits mono) and **Close this goal** (while the goal is open and not reached). Each one opens its confirm and calls the action that already existed: `closeCommitment(early)`, `stopSip`, `closeGoal`. Nothing new happens behind them.
- Edit bill now ends with **Delete this bill** (the frame 692:20082 shows it). It calls `deleteCommitment`, and Undo brings back the bill and its payments.
- **Shared actions:** `confirmAndStopSip` and `confirmAndCloseGoal` (`lib/v3/savings/v3_saving_sheets.dart`) are used by the goal page, Edit SIP and Edit goal. That way every entry point asks and undoes the same way.
- **Delete this … with no frame** (`V3DeleteConfirm` / `V3DeleteKind`, `lib/v3/widgets/v3_delete_confirm.dart`, PROPOSED 2): DELETE THIS LOAN? and so on, the name, "Removes X from Y." (today's wording), **Delete** / **Keep it**. Keys are `v3_delete_<kind>_popup`, `_confirm` and `_keep`. A form keeps its older keys by passing them in. It is wired today to a loan with no payments, a one-time income, a bill or subscription, a goal and a card. A habit and a routine have no Delete link yet (V3.14f). A loan with payments keeps its payments warning.
- **Profile:** Sign out and Leave this Cove are rows in Your data (Profile 692:13181), above **Delete everything**, which now has the bin. Delete everything is a pop-up with the typed word. Its two buttons stack (`V3ConfirmPopup.stackButtons`), because the burnt "Delete everything" would wrap inside a half-width pill. The typed field is now a 48 tap target (16 above and below).
- **Guard:** `test/v3/v3_confirm_guard_test.dart` scans the v3 screens for each destructive action and fails if one runs without a confirm in the same function. Non-destructive cases are allowed by name, with the reason.
- **Where the frames' words are not what the app does**, the frame's shape stays and the line says what really happens (flagged for Saba):
  - Close this goal: the frame's "The goal moves to Closed." is dropped, because Savings has no Closed list.
  - Leave this Cove: leaving removes this phone's key and access, so it is not "each of you keeps a copy".
  - Sign out: "Sign back in with Google." (PROPOSED 3).
  - Delete everything: keeps V3.11j's lines about this phone and the other phone (PROPOSED 3).

