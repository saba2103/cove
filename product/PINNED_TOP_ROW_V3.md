# The pinned top row (V3.21d)

*Decided by Saba, 13 Dec 2026. Built in V3.21d. PROPOSED 1, NO-FRAME: no frame shows a page scrolled; Ancy to look.*

## The decision
While a page scrolls, **only its top row stays put**: the back arrow, the page title and the controls on that row (the view pill, the month pill, "+", search). The sub-line, a text action and everything under the row scroll away under it. Every page with a scrolling body gets it, **except Home**. Bottom sheets, pop-ups and pages that do not scroll are unchanged.

## How it looks
- At the top of a page nothing differs from before (every offset-zero golden is unchanged).
- Once anything is under the row, the row gets the page's own ground (`V3Colors.bg`) behind it and a 1 dp `V3Colors.line` hairline under it. Back at the top the hairline goes.
- The row keeps the height it has at the top. At large text it may be taller, as before; when the controls drop under the title (320 wide, 200 percent) they stay with it, and a short sub-line between the title and the dropped controls stays too.
- On a tab page whose controls are taller than the title (Money, the calendar), the sub-line beside them goes under the row as soon as the page moves.

## How it is built (one mechanism)
- `V3PinnedHeaderSliver` (`lib/v3/widgets/v3_pinned_header.dart`) is the page header's sliver. It scrolls the header as before but draws its `V3Pinned` parts where they sit at offset zero, on top of what slid under, with the ground and hairline. The pinned row is the sliver's `maxScrollObstructionExtent`, so `Scrollable.ensureVisible` and focus reveals land below it.
- `V3Pinned` marks a part. Outside the sliver it is a pass-through. It reports where it is drawn (`getTransformTo`), so menus anchored to a pill, taps and the screen reader find it on screen. A `V3Pinned` inside another is carried by the outer one.
- `V3Scaffold` uses the sliver for every page header (`pinTopRow`, on by default; Home passes false). Its plain (box) form is a `CustomScrollView` with the same layout, the platform's physics (not always-scrollable) and a whole-page cache extent, so the screen reader still has the whole page as with `SingleChildScrollView`.
- The parts are marked once: in `V3PageHeader` (title, controls), `V3BackButton`, `V3SavingBackButton` and `V3DocumentsTopBar`'s trailing. Pages with a bare back (celebrations, joining via `V3JoinLayout`, Profile, habit sticks, the loan's EMIs, the photo pages) pin with no change of their own. Spends search marks its search row.
- While pinned, the header's semantics are tagged `RenderViewport.excludeFromScrolling`, so a screen reader reads Back and the title before the page, as at the top.

## Not changed
Home; the three joining pages that fill the screen with `SliverFillRemaining` (type the code, Invite, About you), where the back sits inside the filled layout; the photo viewer and the paper viewer (they do not scroll).

## For tests
A control half under the pinned row is clipped in the semantics tree, and Flutter's tap-target and contrast guidelines read it at its clipped size. Scrolled a11y screens call `v3A11yClearPinnedRow` (step back until nothing is cut by the row's edge).
