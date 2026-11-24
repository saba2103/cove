# Components

Figma: Components 23:11, Charts and widgets kit 517:3084, Icons 175:1038. Sizes in points (iOS) / dp (Android), drawn on a 393-wide frame with 20 margins.

## Structure

| Component | Spec |
|---|---|
| **Tab bar** | White pill, 64 tall, radius 32, soft shadow, 20 from the sides and bottom. Icons only, except the current tab: ink pill with white icon + name. The pill glides between tabs (0.45s, `cubic-bezier(.22,1,.36,1)`). |
| **The +** | 64 burnt circle beside the tab bar, white plus 24 at 1.8 stroke. The only orange + on a screen (page-level adds are ink). |
| **Page header** | Title 32 Bold left; on the right a white month pill ("October ⌄") and/or icon buttons (search 22). Personal pages: a profile switch pill (photo 28 + name + ⌄). |
| **Section header** | 1px ink rule, name left (Bold 13 to 17), count or total right. Every group opens with one. |
| **Row** | 56 min height, hairline (line colour) between rows. Left: photo, swatch or icon. Middle: title (SemiBold 17) + meta (15, graphite, "Category · who · paid with"). Right: amount (mono 17). |
| **Card** | White, radius 14, padding 16, no shadow. Only for floating modules (hero cards, nudges, day-one steps). |
| **Chip** | 36 tall, fully round, padding 16, 15 Medium. Off: white + 1px ghost outline. On: white + 1.5 ink outline (filters and picks) or ink fill + white text (list tabs). Outlines drawn inside so on and off are the same size. "+ New" chip is dashed. |
| **Tabs** | White pill track, the active tab is ink with white text, min 56 wide. |
| **Buttons** | 54 tall (44 small), radius 27, 17 SemiBold. Burnt (main action, one per screen), white (the other), ink (Done in pickers). Pairs sit side by side, equal width. |
| **Toast** | Ink pill, radius 22, 15 Medium white, above the tab bar, 3.2s. "Undo" in light orange on the right when the action can be undone. |
| **Quick sheet** | Slides up over a 45% ink dim, grey ground, radius 24 on top, grabber 36×4. Caps label or title, content, one burnt + one white button. Drag down to close. |
| **Full-height sheet** (add forms) | Leaves 54 of the page showing at the top. Top row: primary icon left, step ("New spend · 2/2") right; later steps show a back "1/2". Title 26 to 28 Bold, one line under it. Closing with something typed asks "Discard this?". |
| **Keypad** | 3×4 grid for amounts (1-9, ., 0, delete). The amount shows big in mono with a caret. |
| **Photo / photo pair** | Black-and-white circles. Pair: 28, overlap 6, partner on top with a 2px grey ring. |
| **Caps label** | 12 SemiBold, +7%, graphite, upper case. Burnt flag + label for alerts. |

## States and marks

| Mark | Look |
|---|---|
| Auto | no mark; "Auto" in graphite on the right |
| By you (to do) | 26 to 28 empty circle, 1.5 mid outline |
| Due today | burnt ring |
| Missed | dashed burnt ring; the item moves to the top as one white card |
| Done / paid | status green fill, white tick |
| Habit not due today | ghost outline, no fill |
| Weekly-target habit | ring split into one segment per target, done segments green |

## Money pictures (all labelled, hairline style)

| Chart | Where | Spec |
|---|---|---|
| **Spent arc** | Spends hero card | Shallow arc = the month. Solid ink from the 1st to today (13 ink dot with paper ring, "Today"), dashed after. Burnt dot + "Runs out 27 Oct" where the money runs out; over budget the arc turns burnt from that day. Stats: Left · Your pace · Keep to. |
| **Where the income went** | Money, Income | Stepped hairline bars anchored right, one rule per part (Bills, Loans, Others, Saved, Left), amount left on the rule, name right. 1px lines every 5px show where the bar in front doesn't. |
| **Loans left card** | Loans hero | Payoff line from first EMI to loan-free, solid behind today, dotted after; Every month · Paid back · Loans. |
| **Worth card** | Savings hero | Worth (green) over put in (graphite step line), Today pill, projection to a date. |
| **Bills month** | Bills | The month as dots: paid green, next due burnt, later dues burnt outline, today ink. |
| **Daily calendar** | Spends · Daily | Mon to Sun grid, each day's total in its square; under the day's amount green outline, over red outline + hairlines; today 2px ink. |
| **Habit month** | Habits | Mon to Sun, square cells r8, one green at opacity = share of the day's habits done (×0.85). Today burnt outline, days ahead line outline. |
| **Mood slider** | Mood | 1.2px lines every 5px, coloured by mood zone up to the pick, ghost after, 3px marker; Low · Meh · Okay · Good · Great. |

## Home widgets

Small 171.5 × 164, wide 353, tall (Habits) spans two rows; white, radius 14, padding 14. Each: caps title with a 14 secondary icon, one number (mono), one picture, one line. Loan-free is the one burnt card; Bills turns burnt when one is due. Edit Home: widgets wobble, a black − badge top left, "+ Add a widget" dashed tile.

## Day one, joining, celebrations

- **Day-one step card:** white card, primary icon (or a mist icon box 48 r12), title SemiBold 17, one line, mono step number "01" right. Tapped steps read Done at 55% opacity.
- **Illustrations:** M 140 (day one), L 200 (welcome, joining, celebrations), S 64 (inside nudges). Today each is one primary icon; Ancy's artwork goes into Figma "3 · Illustrations".
- **Celebration page:** back · illustration or your photo · when (green caps) · title Bold 34 · one line with the real numbers · one "what next" card (burnt + quiet button) · who else sees it.
