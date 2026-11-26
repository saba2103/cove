# Cove v3 Design System ("Ancy's Cove")

*Design source:* Figma file `mElI3UntWaY9jLoFjymoA8`, page **"Ancy's Cove"** (`437:33077`).
*Token source of truth:* [`design/tokens.v3.json`](../design/tokens.v3.json) → generated [`lib/v3/theme/v3_tokens.dart`](../lib/v3/theme/v3_tokens.dart) via [`tool/gen_tokens.dart`](../tool/gen_tokens.dart).

---

## 1. Architecture & Non-Negotiable Rules

1. **Light Only**: Cove v3 has no dark mode. Every v3 token in `design/tokens.v3.json` holds a single light value and compiles to `abstract final` `const` classes (`V3Colors`, `V3Radius`, `V3Space`, `V3Size`, `V3Shadow`, `V3Motion`, `V3TypeTokens`).
2. **Zero Literals in `lib/v3/**`**: Enforced from day one by [`tool/style_gate.dart`](../tool/style_gate.dart). No raw `Color(0x...)`, `fontSize:`, or `BorderRadius.circular(...)` is allowed anywhere under `lib/v3/**` (except the generated `lib/v3/theme/v3_tokens.dart`), and `lib/v3/**` paths are forbidden in `tool/style_allowlist.txt`. All rounded corners use `CoveShape` (`100%` squircle smoothing).
3. **Typography Families**: `Urbanist` (`400`/`500`/`600`/`700`) for UI prose and labels; `SpaceMonoCove` (`400`/`500`/`600`/`700`, Saba's custom OFL family with native `₹` across all weights) for every figure and mono caps label.
4. **Raw Figma Values Preserved**: Where a raw Figma colour misses its WCAG 2.2 AA floor, the raw token is kept untouched in `design/tokens.v3.json` for decorative use only, and a nearest hue-preserving passing token is added alongside it and enforced by [`tool/check_contrast.py`](../tool/check_contrast.py).

---

## 2. Component Catalogue (`V3.0b` – `V3.0f`)

Every v3 primitive built across Phase 0, its source file, constructor parameters, and live Figma node in `mElI3UntWaY9jLoFjymoA8`:

| Component | File | Key Parameters | Figma Node(s) |
|---|---|---|---|
| `V3Text` | [`lib/v3/theme/v3_type.dart`](../lib/v3/theme/v3_type.dart) | Static `TextStyle` getters (`pageTitle`, `sheetTitle`, `headline`, `rowTitle`, `cardTitle`, `planTitle`, `pill`, `secondary`, `small`, `widgetCaps`, `tinyCaps`, `monoHero`, `monoWidget`, `monoCard`, `monoBig`, `monoAmount`, `monoRow`, `monoCaps`, `monoSmall`); caller supplies `color` | `486:7974`, `486:11462`, `486:13469`, `486:14073` (snapped to handoff scale `13/15/17` & `22/26/32/42`, `>= 12dp` floor) |
| `CoveAmount` | [`lib/v3/widgets/cove_amount.dart`](../lib/v3/widgets/cove_amount.dart) | `amount`, `style`, `color`, `compact` (`false` full `en-IN` / `true` `K` & `L`), `symbol` (`'₹'`), `textAlign`, `maxLines` (`50%` `₹` when `fontSize >= 40dp`, `U+2212` `−` for negatives) | `486:10582` (hero), `486:11060` (widget), `486:14084` (sheet), `486:7986` (row) |
| `V3Scaffold` | [`lib/v3/widgets/v3_scaffold.dart`](../lib/v3/widgets/v3_scaffold.dart) | `header`, `body` (or `.slivers(bodySlivers: ...)` lazy `CustomScrollView`), `bottomBar`, `controller`, `scrollable`, `hasBottomNav`, `headerGap`, `backgroundColor` (`V3Colors.bg`, `20dp` side margin, `64dp` safe-area header top, `104dp + bottomInset` nav clearance, `CoveMaxWidth` `420dp`) | `486:11462` (`Home`), `486:12083` (`Money`), `486:13798` (`Spends · All`), `486:26276` (`Time`), `486:11950` (`More`) |
| `V3PageHeader` | [`lib/v3/widgets/v3_page_header.dart`](../lib/v3/widgets/v3_page_header.dart) | `title`, `subtitle`, `trailing` | `486:11464` (`Home`), `486:13471` (`Spends`), `486:11953` (`More`) |
| `V3HeaderMonthPill` | [`lib/v3/widgets/v3_page_header.dart`](../lib/v3/widgets/v3_page_header.dart) | `label`, `onTap`, `semanticLabel` (`38dp` `r19` white pill inside `48×48dp` target) | `486:13472` (`Spends` month pill) |
| `V3HeaderIconButton` | [`lib/v3/widgets/v3_page_header.dart`](../lib/v3/widgets/v3_page_header.dart) | `icon`, `semanticLabel`, `onTap`, `filled`, `circleDiameter`, `foregroundColor`; `.add(...)`, `.settings(...)` (`36dp` / `40dp` visual inside `48×48dp` target) | `486:8139` (`Button / Add (small)`), `486:11470` (`Home` settings), `486:13476` (`Spends` search) |
| `V3WidgetCard` | [`lib/v3/widgets/v3_widget_card.dart`](../lib/v3/widgets/v3_widget_card.dart) | `variant` (`paper`, `mist`, `burnt`, `goodTint`), `child`, `padding` (`14dp`), `onTap`, `semanticLabel` (`14dp` squircle) | `486:11478` (`Home` widgets), `486:11123` (`burnt`), `486:10496` (`goodTint` / `mist`) |
| `V3Sheet` & `V3SheetBackdrop` | [`lib/v3/widgets/v3_sheet.dart`](../lib/v3/widgets/v3_sheet.dart) | `capsLabel`, `title`, `topBar`, `child`, `showGrabber`, `onDismiss`, `backgroundColor`; static `V3Sheet.show(...)` (`24dp` top squircle, `36×4dp` grabber, `42%` ink scrim, drag-to-dismiss, `viewInsets.bottom` lift) | `486:11897` / `486:11901` (`Add picker`), `486:14073` / `486:14076` (`Edit spend`) |
| `V3Section` | [`lib/v3/widgets/v3_section.dart`](../lib/v3/widgets/v3_section.dart) | `label`, `readout`, `trailing`, `onReadoutTap`, `strongRule` (`1dp` `ink`), `uppercase`, `showRule` (`44dp` height) | `486:7987` (`Section header` in `Components` `486:7974`), `486:11922` |
| `V3Button` | [`lib/v3/widgets/v3_button.dart`](../lib/v3/widgets/v3_button.dart) | `label`, `onPressed`, `variant` (`primary`, `secondary`, `quiet`), `size` (`regular` `54dp`, `compact` `48dp`, `small` `36dp` in `48dp` target), `outlined`, `leading`, `trailing`, `foregroundColor`, `expand`, `semanticLabel` | `486:14126` (`Save changes`), `486:14144` / `486:14146` (`Delete this spend?`), `486:11710` / `486:11712` (`Missed a payment`), `486:8135` (`See all →`) |
| `V3Chip` | [`lib/v3/widgets/v3_chip.dart`](../lib/v3/widgets/v3_chip.dart) | `label`, `selected`, `onSelected`, `variant` (`choice`, `.solid`), `leading`, `hasLeadingAvatar`, `count`, `semanticLabel` (`36dp` `r18` pill in `48×48dp` target) | `486:14108` (`Category` choice chips), `486:14089` (`Whose` avatar chip), `486:13504` (`Spends` solid sub-tabs) |
| `V3Row` | [`lib/v3/widgets/v3_row.dart`](../lib/v3/widgets/v3_row.dart) | `title`, `titleWidget`, `subLine`, `subLineWidget`, `trailing`, `leadingIcon` (`40dp` `r12` plate), `leading`, `iconPlateColor`, `showTopSeparator`, `topSeparatorColor`, `showSeparator`, `onTap`, `semanticLabel`, `excludeSemanticsWhenLabeled` (`64dp` two-line / `56dp` single-line) | `486:7981` (`Row` in `Components`), `486:11961` (`More` door rows), `486:13519` & `486:13842` (`Spends` rows) |
| `V3AvatarStack` | [`lib/v3/widgets/v3_avatar_stack.dart`](../lib/v3/widgets/v3_avatar_stack.dart) | `people` (`V3AvatarPerson`: `name`, `avatarUrl`, `imageProvider`; `.fromUserProfile`, `.fromPartnerProfile`), `size` (`s20`, `s24`, `s28`, `s32`), `overlap`, `ringColor`, `grayscale`, `onTap`, `semanticLabel` | `486:7976` (`Avatars` in `Components`), `486:11466` (`Home` header), `486:14091` (`Edit spend`) |
| `V3Toast` & `V3ToastHost` | [`lib/v3/widgets/v3_toast.dart`](../lib/v3/widgets/v3_toast.dart) | `V3Toast(message, undoLabel, onUndo, onFocusChanged)`; `V3ToastHost(child, initialToast, autoDismiss, aboveNavBar)` (`42dp` `r22` `ink` pill `100dp` from bottom, `3.2s` default / `20s` accessible / focus-paused) | `486:16377` (`Toast` frame) |
| `V3TickBar` | [`lib/v3/charts/v3_tick_bar.dart`](../lib/v3/charts/v3_tick_bar.dart) | `count`, `filledShare`, `color`, `unfilledColor`, `height`, `gap` (`4dp`), `expand`, `trackColor`, `trackPadding`, `semanticLabel` | `486:11051` (`Widget/Spent`), `486:8074` (`Tick bars` in `Components`), `486:16930` (`Loan`), `486:24198` (`Goal`) |
| `V3SplitBars` | [`lib/v3/charts/v3_split_bars.dart`](../lib/v3/charts/v3_split_bars.dart) | `items` (`V3SplitBarItem`: `label`, `amount`, `barColor`, `amountColor`, `labelColor`), `total`, `compactAmounts`, `semanticLabel` | `486:12096` (`Money` `486:12083`), `486:10496` (`Charts kit`) |
| `V3ArcGauge` | [`lib/v3/charts/v3_arc_gauge.dart`](../lib/v3/charts/v3_arc_gauge.dart) | Goal mode: `progress`, `nextShare`, `center`, `centerSemanticValue`, `leftLabel`, `leftValue`, `rightLabel`, `rightValue`, `fillColor`, `trackColor`; `.spend(...)` mode (`V3.2f`): `daysInMonth`, `currentDay`, `monthShort`, `depletionDay`, `isOverBudget`, `showToday`, `semanticLabel` | `486:11155` (`Widget/Goals` in `486:11462` & `486:10496`), `486:10576` / `486:13483` / `486:14563` (`Chart v3/Spent arc`) |
| `V3TimeStrip` | [`lib/v3/charts/v3_time_strip.dart`](../lib/v3/charts/v3_time_strip.dart) | `pinHour`, `startHour` (`18`), `endHour` (`23`), `ticksPerHour` (`6`), `timeDigitsOverride`, `meridiemOverride`, `semanticLabel` (`20dp` `ink` bubble, `20dp` `burnt` pin, `14dp` `ghost` ticks, `12dp` `SpaceMonoCove` Regular / `Urbanist` Medium `midText` axis labels) | `486:11061` / `486:11480` (`Widget/Next plan` in `486:10496` & `486:11462`) |
| `V3DayRing` | [`lib/v3/charts/v3_day_ring.dart`](../lib/v3/charts/v3_day_ring.dart) | `remainingShare`, `isDone`, `isUrgent`, `doneTone` (`burnt`, `good`), `timeLeftText`, `onTap`, `semanticLabel` | `486:11283` (`To do` `486:11284`, `Running out` `486:11332`, `Done` `486:11381` in `486:10496`) |
| `V3WeekDots` | [`lib/v3/charts/v3_week_dots.dart`](../lib/v3/charts/v3_week_dots.dart) | `states` (`ticked`, `today`, `empty`), `dayLabels`, `dotSize` (`16dp`), `semanticLabel` | `486:11302` / `486:11395` (`Widget/Habits` in `486:10496` & `486:11462`) |
| `V3Candles` | [`lib/v3/charts/v3_candles.dart`](../lib/v3/charts/v3_candles.dart) | `counts`, `paidCount`, `solidCount`, `color` (`.onBurnt` factory), `showCurrentDot`, `semanticLabel` | `486:11123` / `486:11130` (`Widget/Loan-free` in `486:10496` & `486:11462`) |
| `V3FreeStrip` | [`lib/v3/charts/v3_free_strip.dart`](../lib/v3/charts/v3_free_strip.dart) | `slots` (`quiet`, `plan`, `routine`, `freeTogether`), `nowIndex`, `showAxisLabels`, `showLegend`, `semanticLabel` | `486:26294` (`Time` `486:26276`), `486:26489` (`Calendar · Day`) |
| `V3GrowthBars` | [`lib/v3/charts/v3_growth_bars.dart`](../lib/v3/charts/v3_growth_bars.dart) | `pastPutIn`, `pastWorth`, `futureWorth`, `maxBars` (`17`), `projectionSuffix`, `startLabel`, `endLabel`, `semanticLabel` | `486:10801` (`486:10496`), `486:23715` (`Savings · Portfolio` `486:23678`) |
| `V3Nav` & `V3NavBackScope` | [`lib/v3/shell/v3_nav.dart`](../lib/v3/shell/v3_nav.dart) | `V3Nav(selected, onSelect, onAdd, includeMargins)`; `V3NavBackScope(selected, onSelect, child, onShowExitHint)` | `486:7996` (`Active=Home` `486:7997`, `Active=Money` `486:8016`, `Active=Time` `486:8035`, `Active=More` `486:8054`) |
| `V3Shell` & `v3ShellProvider` | [`lib/v3/shell/v3_shell.dart`](../lib/v3/shell/v3_shell.dart), [`v3_shell_flag.dart`](../lib/v3/shell/v3_shell_flag.dart) | `V3Shell(selected, onSelect, onAdd, selectedCalendarDate, onSelectedCalendarDateChanged, v2OverrideChild, onOpenHomeSettings)`; persisted `v3Shell` flag (`off` in release, `on` in debug, forces `ThemeMode.light`) | `486:11462` (`Cove · Home`), `486:7996` (`Nav`) |
| `V3Home` | [`lib/v3/home/v3_home.dart`](../lib/v3/home/v3_home.dart) | `onOpenSettings`, `onEditHome`, `scrollController`, `widgetOrder`, `isEditingOverride` (Normal: `28dp` `V3AvatarStack` + live uppercase household names + settings gear → `V3HomeHeadline` → `V3HomeGrid` → `"Edit Home"` `r19` white pill → `"Two lives. One calm home."` foot line; Edit: `"Edit Home"` + `"Hold and drag to move. Tap − to take one off."` + `"Done"` pill → editable `V3HomeGrid` → dashed `"Add a widget"` tile, hosted inside `V3ToastHost`) | `486:11462` (`Cove · Home`), `486:11595` (`Cove · Home · Edit`), `486:11529` (`Edit Home`), `486:11627` (`Add a widget` tile) |
| `V3HomeLayoutNotifier`, `V3AddWidgetSheet` & `V3EditWidgetActionsSheet` | [`lib/v3/home/v3_home_layout_controller.dart`](../lib/v3/home/v3_home_layout_controller.dart), [`v3_home_edit_sheets.dart`](../lib/v3/home/v3_home_edit_sheets.dart) | Per-person local-only `LocalHomeLayouts` (`schema v13`, included in backups, zero outbox events; see [`HOME_LAYOUTS_V3.md`](./HOME_LAYOUTS_V3.md)); `V3AddWidgetSheet` (`"YOUR HOME"`, `"Add a widget"`, `"Tap one to add it. <Name>’s Home stays as it is."`, live previews, Undo toast); `V3EditWidgetActionsSheet` (`WCAG 2.5.7` `"Move earlier"`, `"Move later"`, `"Remove"` + `CustomSemanticsAction`s, selection-tick haptics) | `486:11595` (`Cove · Home · Edit`), `486:11634` (`Cove · Home · Add a widget`) |
| `HomeWidgetRegistry` & `V3HomeGrid` | [`lib/v3/home/home_widget_registry.dart`](../lib/v3/home/home_widget_registry.dart), [`v3_home_grid.dart`](../lib/v3/home/v3_home_grid.dart) | `HomeWidgetKind` (`spent, bills, nextPlan, habit, todo, bigDays, goal, loanFree, savings, moneyLeft, photo`), default order `Spent, Bills, Next plan, Habit, To-do, Loan-free, Photo...`, `HomeWidgetSize` (`half`, `wide`), `isTall` (`habit` `340dp` two-row span), `isAvailable(V3HomeData)`; `V3HomeGrid` (dense 2-column `(row, col)` packing, `26×26dp` `"−"` remove badges in `48×48dp` targets, `LongPressDraggable` + dashed `burnt` drop indicator, `2.0x` text-scale stack reflow) | `486:11475` (`Widgets` grid), `486:11595` (`Edit`), `486:11634` (`Add a widget`) |
| `V3SpentWidget` | [`lib/v3/home/widgets/spent_widget.dart`](../lib/v3/home/widgets/spent_widget.dart) | `data` (`V3SpentWidgetData`: `spent`, `budget`), `onTap` (`half` `paper` card, `77dp` `mist` `V3TickBar` share track, `SPENT` + `"of ₹50K"` pill hidden when unset, compact `CoveAmount` in `burnt` **only** when `spent > budget` and `ink` otherwise; opens `ExpensesScreen`) | `486:11051`, `486:11478`, `486:11717` |
| `V3BillsWidget` | [`lib/v3/home/widgets/bills_widget.dart`](../lib/v3/home/widgets/bills_widget.dart) | `data` (`V3BillsWidgetData`: `toPay`, `paid`, `allPaid`, `upcoming`, `empty`), `onTap`, `onMarkPaid` (`half` `mist` / `goodTint` card, `"₹X left of ₹Y"`, `44dp` due day + month, caps name, `48×48dp` check circle wired to `SubscriptionController.renewOrPaySubscription` + `3.2s` `V3Toast` Undo; `"All paid!"` + `"Nothing due till <date>"`; opens `SubscriptionsScreen`) | `486:11196` (`486:11197`, `486:11209`, `486:11221`, `486:11243`), `486:11479`, `486:11727` |
| `V3NextPlanWidget` | [`lib/v3/home/widgets/next_plan_widget.dart`](../lib/v3/home/widgets/next_plan_widget.dart) | `data` (`V3NextPlanWidgetData`: `now`, `nextPlan` from calendar events or scheduled routines today), `onTap` (`wide` `paper` card, `"Next plan"`, `20dp` `V3AvatarStack`, `"in N min"` / `"Now"`, `22dp` Bold title, `V3TimeStrip` pin; quiet one-line `"Nothing planned yet."` when empty; opens `CalendarScreen`) | `486:11061`, `486:11480` |
| `V3TodoWidget` | [`lib/v3/home/widgets/todo_widget.dart`](../lib/v3/home/widgets/todo_widget.dart) | `data` (`V3TodoWidgetData`: `openCount`, `items`, `primaryListId`), `onOpenLists`, `onCompleteItem`, `onAddTap` (`wide` `paper` card, `"N OPEN"` / `"ALL DONE"`, up to 2 open items with `22×22dp` squircle checkbox wired to `ListController.toggleItem` + `3.2s` `V3Toast` Undo + `20dp` assignee `V3AvatarStack`, `"Add to the list"` inline row opening `AddFlow`) | `486:11172`, `486:11523` |
| `V3HabitWidget` & `V3HabitStreakSheet` | [`lib/v3/home/widgets/habit_widget.dart`](../lib/v3/home/widgets/habit_widget.dart), [`habit_streak_sheet.dart`](../lib/v3/home/widgets/habit_streak_sheet.dart) | `V3HabitWidget(data, onOpenHabits, onSelectHabit, onToggleToday)` (`half`, `340dp` tall, top habit picker pill defaulting to first due habit, `V3DayRing` with `< 3h` urgent `"or a rest day goes"` + grey `ghost` flame until ticked via `HabitController.toggleCheckin`, `"DAY n"` / `"WEEK n"` from `HabitStreakCalculator`, `V3WeekDots`; opens `HabitsScreen`); `V3HabitStreakSheet.show(...)` (`"SHOW THE STREAK FOR"` `V3Sheet` with real habit names + `mist` check, stored per person) | `486:11283` (`486:11284`, `486:11332`, `486:11381`), `486:11482`, `486:11868` |
| `V3LoanFreeWidget` | [`lib/v3/home/widgets/loan_free_widget.dart`](../lib/v3/home/widgets/loan_free_widget.dart) | `data` (`V3LoanFreeWidgetData`: `remainingAmount`, `totalAmount`, `lastInstalmentMonth`, `candleCounts`, `paidCandleCount`), `onTap` (`half` `burnt` card, `steps` + `LOAN-FREE IN`, `V3Candles.onBurnt`, `"₹X left of ₹Y"`, `"Aug 2029"`; hidden when no active EMIs; opens `EmiTrackerScreen`) | `486:11123`, `486:11525` |
| `V3PhotoWidget` | [`lib/v3/home/widgets/photo_widget.dart`](../lib/v3/home/widgets/photo_widget.dart), [`v3_home_photo_controller.dart`](../lib/v3/home/v3_home_photo_controller.dart) | `state` (`V3HomePhotoState`), `isEditing`, `onPickPhoto`, `onReplacePhoto`, `onRemovePhoto` (`half` card: empty dashed squircle `"Add a photo of the two of you"`, full-bleed B&W photo stored device-locally in `<documents>/v3_home_photos/` per [`HOME_PHOTOS_V3.md`](./HOME_PHOTOS_V3.md), `Replace` + `Remove` with Undo in Edit mode) | `486:11273` (`486:11274`, `486:11275`), `486:11484` |
| `composeHomeHeadline`, `HomeSignals`, `V3HomeHeadline` | [`lib/v3/home/home_headline.dart`](../lib/v3/home/home_headline.dart), [`home_headline_copy.dart`](../lib/v3/home/home_headline_copy.dart), [`v3_home_headline.dart`](../lib/v3/home/v3_home_headline.dart) | `composeHomeHeadline(HomeSignals s, DateTime now)` → `(line1, line2)` (`1` payment slipped → `2` day one → `3` payday / 1st → `4` over budget → `5` clock); `HomeSignals.fromRecords(...)`; `monthStartsOnProvider` (`1`), `homeSignalsProvider`, `homeHeadlineProvider`; `V3HomeHeadline(headline)` (`26dp` SemiBold `ink` + `ghostLarge`, inline `SpaceMonoCove` times) | `486:11536` (`Home · the headline through the day`), `486:11472` |
| `V3Icons`, `V3Icon`, `V3IconTheme` | [`lib/v3/widgets/v3_icons.dart`](../lib/v3/widgets/v3_icons.dart) | `V3Icons.entries` (`46` `V3IconKey` → `V3IconSpec`: `43` SVGs + code-drawn `up`, `down`, `tick`); `V3Icon(icon, size, color, semanticLabel, excludeFromSemantics)`; `V3IconTheme(color, child)` | `486:8639` (`Cove · Icons`), `486:34425` (`Isometric icons (draft for review)`), `486:11868` (`Show the streak for` selected check) |
| `V3PrimaryIcons`, `V3PrimaryIcon` | [`lib/v3/widgets/v3_primary_icons.dart`](../lib/v3/widgets/v3_primary_icons.dart) | `V3PrimaryIconKey` (`spend`, `savings`, `plan`, `todo`, `income`, `budget` in `assets/v3/icons_primary/`); `V3PrimaryIcons.precacheAll()`; `V3PrimaryIcon(icon, size, semanticLabel, excludeFromSemantics)` | `486:8641` (`Primary` isometric icons), `486:11898` (`+` picker tiles), `486:15382` (`Spends` Day one) |
| `V3SpendsPage`, `V3SpendsBudgetCard`, `V3SpendsCategoriesTab`, `V3SpendsDailyTab`, `V3SpendsAllTab`, `V3DaySpendSheet`, `V3BiggestSpendsSection`, `V3SpendsBillsSection`, `V3SpendCategoryDetailPage`, `V3SpendDetailPage` | [`lib/v3/spends/`](../lib/v3/spends/) | `V3SpendsPage(...)` (`V3Scaffold.slivers` header + `V3SpendsBudgetCard` + `Who spent` + `Categories / Daily / All` chips + `V3SpendsCategoriesTab` + `V3SpendsDailyTab` Monday–Sunday month calendar + lazy `V3SpendsAllTab` grouped by day via `V3Row` + `V3BiggestSpendsSection` + `V3SpendsBillsSection` + Day-one `486:15382`); `V3DaySpendSheet.show(...)` (`486:13246` day spends, budget note, day-anchored `Add a spend`); `V3SpendCategoryDetailPage.push(...)`; `V3SpendDetailPage.push(...)` (`486:14023` shell) | `486:13246`, `486:13469`, `486:13618`, `486:13798`, `486:13978`, `486:14023`, `486:14549`, `486:15382`, `486:16228` |
| `V3Keypad`, `V3KeypadAmountReadout` | [`lib/v3/widgets/v3_keypad.dart`](../lib/v3/widgets/v3_keypad.dart) | `V3Keypad(onDigit, onDecimalPoint, onBackspace, onClearAll, showDecimalPoint)` (`50dp` rows `>= 48×48dp` targets, `SpaceMonoCove` `26dp` digits + `backspace` SVG); `V3KeypadAmountReadout(rawAmount, currencySymbol, showCaret, shakeTrigger, debugForceBlink)` (`64dp` `monoAmountInput`, `50%` `₹`, `500ms` blinking `2×44dp` `burnt` caret, `220ms` quiet horizontal shake above `₹1 crore`) | `486:15502`, `486:15876`, `486:15482`, `486:15873` |
| `V3AddFlow`, `V3AddPickerSheet`, `V3AddSheetFrame`, `V3AddSpendStep1Sheet`, `V3AddAgainSpendSheet`, `V3SameSpendSheet` | [`lib/v3/add/`](../lib/v3/add/) | `+` picker (`Spend`, `Saving`, `Plan`, `To-do` + `"Add again"`), shared Add sheet frame (`<` back, type icon, `"New spend · 1/2"`, drag-to-close, `"Discard this?"` guard), Step 1 `"How much?"` (`V3AddSpendStep1Sheet` + `v3SpendCategoriesProvider` chips + live budget/pause notes + debug `"step 2"` stub), prefilled `"Add again"` spend step, and `"Added already?"` same-spend guard | `486:11897`, `486:15469`, `486:14414`, `486:14477`, `486:15924`, `486:15859`, `486:16202` |
| `V3Illustration` | [`lib/v3/widgets/v3_illustration.dart`](../lib/v3/widgets/v3_illustration.dart) | `name`, `size` (`64` / `140` / `200dp`), `width`, `height`, `semanticLabel`, `excludeFromSemantics` (shows `assets/v3/illustrations/<name>.{svg,webp,png}` when bundled, dashed squircle placeholder in non-release, throws `FlutterError` if missing in `kReleaseMode`) | `486:35617` (`Home · Day one`), `486:11744` (`Month end`), handoff `02-design/components.md` (`S 64 · M 140 · L 200`) |
| `V3GalleryScreen` & `V3DebugGallery` | [`lib/v3/gallery/v3_gallery_screen.dart`](../lib/v3/gallery/v3_gallery_screen.dart) | `V3DebugGallery.pushIfDebug(context)` (`kDebugMode`-gated route `/debug/v3-gallery`, reachable from `AboutCoveScreen` version tap in debug; unreachable in release) | Debug review harness across `486:7974`, `486:10496`, `486:8639` |

---

## 3. WCAG 2.2 AA Contrast Substitution Table (from `V3.0a`, for Figma Sync)

Surfaces checked in [`tool/check_contrast.py`](../tool/check_contrast.py):
- **`bg`**: `#e8e8e8` (page canvas — darkest surface, so anything clearing on `bg` also clears with higher contrast on `mist` and `paper`)
- **`mist`**: `#f4f4f2` (soft card / wash surface)
- **`paper`**: `#ffffff` (white card and floating nav surface)

Floors:
- **Small / normal text (`WCAG 1.4.3`)**: `>= 4.5:1`
- **Large text (`WCAG 1.4.3`, `24dp+` regular or `18.66dp+` bold, e.g. `26dp` SemiBold headline line 2)**: `>= 3.0:1`
- **Meaningful non-text marks & interactive boundaries (`WCAG 1.4.11`)**: `>= 3.0:1`

| Raw Token & Figma Value | Intended Role | Failing Pair(s) & Ratio | Passing Token Used | Substitute Value & Ratios (`bg` / `mist` / `paper`) |
|---|---|---|---|---|
| `color.ghost` (`#bebebb`) | Home headline line 2 (`26dp` SemiBold, needs `>= 3.0:1`); decorative faint ticks stay `V3Colors.ghost` | `on bg`: **`1.52:1`**<br>`on mist`: **`1.69:1`**<br>`on paper`: **`1.86:1`** | `V3Colors.ghostLarge` (`color.ghostLarge`) | **`#767672`** (`3.72:1` / `4.14:1` / `4.56:1`) |
| `color.mid` (`#9a9a96`) | Small muted grey copy (needs `>= 4.5:1`); raw `V3Colors.mid` kept for decoration only | `on bg`: **`2.30:1`**<br>`on mist`: **`2.56:1`**<br>`on paper`: **`2.82:1`** | `V3Colors.midText` (`color.midText`) | **`#686865`** (`4.56:1` / `5.08:1` / `5.59:1`) |
| `color.mid` (`#9a9a96`) / `color.line` (`#d0d0cd`) | Meaningful non-text outlines & control borders (checkboxes, empty week dots, outlined buttons — needs `>= 3.0:1`); decorative rules stay `V3Colors.line` | `mid`: **`2.30:1`** / **`2.56:1`** / **`2.82:1`**<br>`line`: **`1.26:1`** / **`1.40:1`** / **`1.55:1`** | `V3Colors.midMark` (`color.midMark`) | **`#848480`** (`3.06:1` / `3.41:1` / `3.75:1`) |
| `status.goodText` (`#3f7a2a`) | Small positive copy directly on `bg` (needs `>= 4.5:1`; raw `#3f7a2a` already passes on `mist` `4.73:1` and `paper` `5.21:1`) | `on bg`: **`4.25:1`** | `V3Colors.goodTextOnBg` (`status.goodTextOnBg`) | **`#3c7428`** (`4.61:1` / `5.12:1` / `5.64:1`) |
| `money.billsFill` (`#6c8f96`) | Meaningful bills mark on `bg` (needs `>= 3.0:1`; raw `#6c8f96` already passes on `mist` `3.17:1` and `paper` `3.50:1`) | `on bg`: **`2.85:1`** | `V3Colors.billsFillMark` (`money.billsFillMark`) | **`#678a90`** (`3.05:1` / `3.40:1` / `3.74:1`) |
| `category.groceries` (`#a98822`) | Groceries chart bar / dot mark on `bg` (needs `>= 3.0:1`; raw `#a98822` passes on `mist` `3.06:1` and `paper` `3.37:1`) | `on bg`: **`2.75:1`** | `V3Colors.categoryGroceriesMark` (`category.groceriesMark`) | **`#a08020`** (`3.06:1` / `3.40:1` / `3.75:1`) |
| `category.health` (`#1db4b3`) | Health chart bar / dot mark (needs `>= 3.0:1`) | `on bg`: **`2.08:1`**<br>`on mist`: **`2.32:1`**<br>`on paper`: **`2.55:1`** | `V3Colors.categoryHealthMark` (`category.healthMark`) | **`#189292`** (`3.08:1` / `3.43:1` / `3.77:1`) |
| `category.eatingOut` (`#cf7786`) | Eating Out chart bar / dot mark on `bg` and `mist` (needs `>= 3.0:1`; raw `#cf7786` passes on `paper` `3.16:1`) | `on bg`: **`2.58:1`**<br>`on mist`: **`2.87:1`** | `V3Colors.categoryEatingOutMark` (`category.eatingOutMark`) | **`#c96576`** (`3.06:1` / `3.40:1` / `3.75:1`) |
| `category.fuel` (`#318dc5`) | Fuel chart bar / dot mark on `bg` (needs `>= 3.0:1`; raw `#318dc5` passes on `mist` `3.32:1` and `paper` `3.65:1`) | `on bg`: **`2.98:1`** | `V3Colors.categoryFuelMark` (`category.fuelMark`) | **`#308bc3`** (`3.06:1` / `3.40:1` / `3.75:1`) |
| `category.pets` (`#a1b866`) | Pets chart bar / dot mark (needs `>= 3.0:1`) | `on bg`: **`1.79:1`**<br>`on mist`: **`1.99:1`**<br>`on paper`: **`2.20:1`** | `V3Colors.categoryPetsMark` (`category.petsMark`) | **`#778c41`** (`3.05:1` / `3.40:1` / `3.74:1`) |
| `savings.ramp4`–`ramp9` (`#6fa84f` → `#cbddb2`) | Sequential tint fills on the Savings worth-now growth bars (`V3GrowthBars`), always accompanied by explicit figures and semantics | `ramp4`: **`2.32:1`** → `ramp9`: **`1.18:1`** on `bg` (`ramp3` `#56933a` at `3.04:1` is at the luminance ceiling `L <= 0.233` for `3:1` on `#e8e8e8`) | `V3Colors.savingsRamp3` (`savings.ramp3`, or `ramp1`–`ramp3` for standalone marks) | **`#56933a`** (`3.04:1` / `3.39:1` / `3.73:1`); `ramp4`–`ramp9` kept as decorative sequential fills (stroke with `savingsRamp3` if a bar outline must stand alone) |
| `spend/under` / `savings.ramp5` (`#8eb759`) | Daily spend calendar under-budget cell & legend outline (`486:13666`, `486:13749`, needs `>= 3.0:1`) | `on bg`: **`1.89:1`**<br>`on mist`: **`2.10:1`**<br>`on paper`: **`2.31:1`** | `V3Colors.good` (`status.good`) | **`#56933a`** (`3.04:1` / `3.39:1` / `3.73:1`) |

### Raw Tokens Passing Without Substitution

- **Normal text (`>= 4.5:1` on `bg` / `mist` / `paper`)**:
  - `color.ink` (`#111111`): `15.41:1` / `17.15:1` / `18.88:1`
  - `color.graphite` (`#5f5f5f`): `5.21:1` / `5.80:1` / `6.39:1`
  - `color.burnt` (`#b3430f`): `4.60:1` / `5.12:1` / `5.64:1`
  - `money.billsText` (`#396d77`): `4.72:1` / `5.26:1` / `5.79:1`
  - `color.paper` (`#ffffff`) on `color.ink` (`#111111`): `18.88:1`
  - `color.paper` (`#ffffff`) on `color.burnt` (`#b3430f`): `5.64:1`
  - `color.toastUndo` (`#f2b68f`) on `color.ink` (`#111111`): `10.75:1`
  - `status.goodText` (`#3f7a2a`) on `color.goodTint` (`#eef4ea`): `4.66:1`
- **Meaningful non-text marks (`>= 3.0:1` on `bg` / `mist` / `paper`)**:
  - `status.good` (`#56933a`): `3.04:1` / `3.39:1` / `3.73:1`
  - `status.spendOver` (`#d44c4c`): `3.44:1` / `3.83:1` / `4.25:1`
  - `category.travel` (`#165695`): `6.12:1` / `6.81:1` / `7.50:1`
  - `category.home` (`#7160ae`): `4.30:1` / `4.78:1` / `5.27:1`
  - `category.gifts` (`#7b3a6a`): `6.45:1` / `7.18:1` / `7.91:1`
  - `savings.ramp1` (`#2f5e1e`): `6.25:1` / `6.96:1` / `7.66:1`
  - `savings.ramp2` (`#3f7a2a`): `4.25:1` / `4.73:1` / `5.21:1`
  - `savings.ramp3` (`#56933a`): `3.04:1` / `3.39:1` / `3.73:1`

---

## 4. Typography (`V3Text` in `lib/v3/theme/v3_type.dart`)

Snapped to the handoff scale (`docs/cove-v2-handoff/02-design/tokens.json` `"type"`):
- **Words (`Urbanist`, `fontFamilyFallback: ['SpaceMonoCove']`)**: `13 / 15 / 17`, display `22 / 26 / 32 / 42`, nothing under `12` (`caps` `12` SemiBold/Bold, `+7%` to `+8%` tracking).
- **Numbers & Mono Caps (`SpaceMonoCove`, `FontFeature.tabularFigures()`)**: explicit weights across `400` / `500` / `600` / `700`; hero (`42`) and big (`44`) mono numbers keep their own sizes.

| `V3Text` Style | Family | Weight | Figma Size | Final Token Size | Tracking | Notes |
|---|---|---|---|---|---|---|
| `pageTitle` | `Urbanist` | `700` (Bold) | `32` | **`32`** | `-0.48dp` (`-1.5%`) | Unchanged (display step) |
| `sheetTitle` | `Urbanist` | `700` (Bold) | `28` | **`26`** | `-0.26dp` (`-1.0%`) | Snapped `28 → 26` (display step; `486:11904` sheet title) |
| `headline` | `Urbanist` | `600` (SemiBold) | `26` | **`26`** | `0` | Unchanged (display step, height `1.18`) |
| `planTitle` | `Urbanist` | `700` (Bold) | `20` | **`22`** | `-0.22dp` (`-1%`) | Snapped `20 → 22` (display step) |
| `rowTitle` | `Urbanist` | `600` (SemiBold) | `17` | **`17`** | `0` | Unchanged (word step `17/20`) |
| `cardTitle` | `Urbanist` | `600` (SemiBold) | `16` | **`17`** | `0` | Snapped `16 → 17` (word step; also `700` in `V3Section`) |
| `pill` | `Urbanist` | `600` (SemiBold) | `15` | **`15`** | `0` | Unchanged (word step `15/18`) |
| `secondary` | `Urbanist` | `500` (Medium) | `14` | **`15`** | `0` | Snapped `14 → 15` (word step; row `Meta` `486:7985`, toast copy `486:16379`) |
| `small` | `Urbanist` | `500` (Medium) | `12` | **`13`** | `0` | Snapped `12 → 13` (handoff `small` word step) |
| `widgetCaps` | `Urbanist` | `700` (Bold) | `11` | **`12`** | `+0.96dp` (`+8%`) | Snapped `11 → 12` (`12dp` floor, uppercase) |
| `tinyCaps` | `Urbanist` | `600` (SemiBold) | `10` (`700`) | **`12`** (`600`) | `+0.84dp` (`+7%`) | Snapped `10 → 12` (`12dp` floor, handoff `capsLabel`) |
| `monoAmountInput` | `SpaceMonoCove` | `400` (Regular) | `64` | **`64`** | `-3.20dp` (`-5%`) | Add-sheet hero keypad amount figure (`50%` `₹`; `486:15482`, `486:15873`) |
| `monoBig` | `SpaceMonoCove` | `500` (Medium) | `44` | **`44`** | `-1.76dp` (`-4%`) | Unchanged (big mono readout keeps its size) |
| `monoHero` | `SpaceMonoCove` | `500` (Medium) | `42` | **`42`** | `-2.52dp` (`-6%`) | Unchanged (hero figure keeps its size) |
| `monoWidget` | `SpaceMonoCove` | `400` (Regular) | `34` | **`32`** | `-1.60dp` (`-5%`) | Snapped `34 → 32` (display step) |
| `monoCard` | `SpaceMonoCove` | `400` (Regular) | `26` | **`26`** | `-1.30dp` (`-5%`) | Unchanged (display step) |
| `monoAmount` | `SpaceMonoCove` | `400` (Regular) | `17` | **`17`** | `-0.34dp` (`-2%`) | Unchanged (word step `17/20`; `Row` trailing `₹0` `486:7986`, spend rows `486:13524`) |
| `monoRow` | `SpaceMonoCove` | `600` (SemiBold) | `15` | **`15`** | `-0.30dp` (`-2%`) | Spends category amounts (`15dp` SemiBold `486:8473`) |
| `monoSmall` | `SpaceMonoCove` | `500` (Medium) | `12–14` | **`13`** | `-0.26dp` (`-2%`) | Snapped `12–14 → 13` (Budget/Left captions, compact pills, bar labels; `400` in `V3Section` readout) |
| `monoCaps` | `SpaceMonoCove` | `700` (Bold) | `10.5` | **`12`** | `+0.84dp` (`+7%`) | Snapped `10.5 → 12` (`12dp` floor, bold mono caps) |

---

## 5. Icons, Illustrations & Debug Gallery (`V3.0f`)

- **`V3Icons` (`lib/v3/widgets/v3_icons.dart`, Figma `486:8639`)**:
  - Typed registry (`V3Icons.entries`) mapping all `46` `V3IconKey` values: `43` cleaned SVGs in `assets/v3/icons/` plus `3` code-drawn `CustomPainter` icons (`up` and `down` green `#56933A` arrows, and `tick` centred checkmark, all at `1.5dp` stroke with round caps/joins).
  - **Semantics**: `V3Icon` requires either a non-empty `semanticLabel` or `excludeFromSemantics: true`.
  - **Colour rules**: Every monochrome SVG resolves a sensible default via `V3IconTheme.of` (`V3Colors.ink` `#111111` by default, or `V3Colors.graphite` `#5F5F5F` for `chevron-up`, `rest`, and `refresh` as drawn in Figma `486:8639`) and applies `BlendMode.srcIn` **except `free` (`#56933A`) and `flag` (`#B3430F`)**, which preserve their baked design colours unless `color:` is passed explicitly. `assets/v3/icons/check.svg` is centred in its `24×24` `viewBox` (`M5.5 12.5L9.5 16.5L18.5 7.5`, `1.5dp` stroke) matching `486:11868` (`Selected` `18×18`).
- **`V3Illustration` (`lib/v3/widgets/v3_illustration.dart`)**:
  - Resolves `assets/v3/illustrations/<name>.{svg,webp,png}` at `V3Size.illustrationSmall` (`64dp`), `V3Size.illustrationMedium` (`140dp`), or `V3Size.illustrationLarge` (`200dp`).
  - When an artwork file has not shipped yet, renders `V3IllustrationPlaceholder` (`14dp` `mist` squircle with `1.5dp` dashed `midMark` border and `SpaceMonoCove` `name` label) in debug/profile builds, and **throws a `FlutterError` in `kReleaseMode`** so a placeholder can never ship in release.
- **`V3GalleryScreen` (`lib/v3/gallery/v3_gallery_screen.dart`)**:
  - Gated behind `kDebugMode` via `V3DebugGallery.pushIfDebug(context)` (opened by tapping `'Cove v3-alpha.1 (3) · Designed for Two'` on `AboutCoveScreen` in debug builds; unreachable no-op in release).

---

## 6. Home State Cards, Empty States & 5 Canonical States (`V3.1f`)

- **Pinned State Card Slot (`lib/v3/home/v3_home_state_card.dart`, `04-states-and-reminders.md`)**:
  - `V3HomeStateCardSlot` sits `20dp` below `V3HomeHeadline` and `16dp` above `V3HomeGrid` in normal mode (`!isEditing`), rendering at most one non-removable card:
    1. **`V3HomeStateCardKind.missedPayment` (`V3MissedPaymentCard`, Figma `486:11689`)**: active whenever `V3.1b` rule 1 applies (`computeV3MissedPaymentCardData` finds at least one active, unfinished commitment whose due date is strictly before today). Shows a `24×24dp` `1.5dp` dashed `V3Colors.burnt` circle, `"Missed ₹<amount> for <name>"` (`" · +<n> more"` when several items slipped, ordered oldest due date first), `"Due <weekday> <day> <month>. Pay it today, then mark it paid."`, `"Mark it paid"` (`markV3CommitmentPaidWithUndo`), and `"Remind me tonight"` (`remindV3MissedPaymentTonight` scheduling one calm `21:00` (`9 PM`, `kMissedPaymentTonightReminderHour`) local notification via `NotificationPipeline.scheduleLocalReminder` and `composeMissedPaymentTonightReminder` in `notification_copy.dart`, using `CoveTokens.light.accentFill` `#A97C4F` with no `"overdue"`, no red, and toast `"Cove reminds you at 9 PM"`).
    2. **`V3HomeStateCardKind.monthReportReady` (`486:11757`) & `V3HomeStateCardKind.paydayGiveItAJob` (`486:11826`)**: reserved slots (`isMonthReportReadyEnabled = false`, `isPaydayGiveItAJobEnabled = false`), tested absent until Phase 3 ships Income and monthly reports.
- **Widget State Refinements (`V3.1f`)**:
  - **`V3LoanFreeWidget` (`486:11525`)**: renders the target month and two-digit year as `"Aug ’29"` (`Urbanist` Medium month + `Urbanist` Bold curly apostrophe + `SpaceMonoCove` Regular two-digit year) while keeping full `"August 2029"` in spoken `Semantics`.
  - **`V3PhotoWidget` Empty State (`486:11275`)**: solid white `paper` `r14` card (`40×40dp` `mist` circle with `22dp` `graphite` camera icon, `"Add a photo of you two"`, `"Pin a favourite to Home."`), keeping `Replace` and `Remove` in Edit mode.
  - **`V3BillsWidget` (`486:11196`, `486:11727`)**: distinguishes `allPaid` (`goodTint` celebration card when current-month bills were paid), `nothingDue` (`mist` card, `"Nothing due in <Month>"`, `"₹0"`, `"Nothing due till <d> <Mon>"` when active bills exist only in later months), and `empty` (`mist` card, `"Bills"`, `"₹0"`, `"Add your bills"` on Day one).
  - **`V3SpentWidget` Day-One State**: empty `77dp` `mist` track (`0` ticks), `"₹0"` in `V3Colors.ink`, and no budget pill when `budget == null`.
  - **Day-One Home (`486:35617` + prototype `#dayone`)**: household header + `"Welcome home, <name>."` / `"Let’s set up money first."` + empty widget grid + `"Edit Home"` pill + Day-one foot line `"Add a few things and Home fills in."` (no illustrations or `START HERE` step cards yet).

---

## 7. Home Accessibility, Responsive Breakpoints & Per-Widget Providers (`V3.1g`)

- **Text at `200%` & Mono Scale Floor (`lib/v3/widgets/v3_mono_floor_box.dart`)**:
  - `V3MonoFloorBox` (`defaultMinScale = 0.65`) scales mono readouts (`CoveAmount`, due dates `"22 Oct"`, `"Aug ’29"`, streak counts) down with `FittedBox` **only down to `minScale`** and then wraps accompanying captions onto a second line without ever truncating a digit.
  - All Home widgets avoid `maxLines: 1` / `TextOverflow.ellipsis` on dynamic labels (`_HabitPickerPill`, bill names, `"LOAN-FREE IN"`, `"Next plan"` empty state, `"TO-DO"` header), verified across `{1.3x, 2.0x}` × `{320dp, 411dp, 840dp}` via Phase 5.2's `RenderParagraph` clip/ellipsis walker.
- **Responsive Grid Breakpoints (`lib/v3/home/v3_home_grid.dart`)**:
  - **`>= 300dp` (including `320dp` Fold cover screen)**: two half columns (`(contentWidth - 12) / 2`; `134dp` each at `320dp`, `170.5dp` each at `393dp`).
  - **`< 300dp` (`V3HomeGrid.singleColumnViewportBreakpoint = 300.0`) or `>= 1.5x` text scale**: collapses cleanly to one full-width column.
  - **`>= 600dp` (including `840dp` tablet/unfolded)**: `V3Scaffold`, `V3Nav`, and `V3Sheet` centre content inside `CoveMaxWidth` (`420dp` max width, `204dp` half columns with `12dp` gap).
- **Screen Reader, Reduce Motion & Bold Text**:
  - **Reading order (`OrdinalSortKey`)**: `0.0` household header → `0.1` Settings → `1.0` `V3HomeHeadline` → `2.0` `V3HomeStateCardSlot` → `3.00 + i * 0.01` visible widgets in **exact user layout order** (even when `Habit` spans two visual rows) → `10.0` `"Edit Home"` → `11.0` foot line → `20.0` `V3Nav`.
  - **Single focus stop per widget**: Every Home widget card exposes **1** focus stop with its primary `onTap` navigation action plus `CustomSemanticsAction`s for inline secondary controls (`Mark <bill> paid`, `Mark/Undo <habit> for today`, `Show the streak for`, `Complete <item>`, `Add to the list`); all decorative/summary charts (`V3TickBar`, `V3TimeStrip`, `V3DayRing`, `V3WeekDots`, `V3Candles`) are excluded from focus and described by their widget's sentence.
  - **`V3Nav` & `V3Shell`**: `V3Nav` exposes `SemanticsFlag.isSelected` and dispatches `SemanticsService.sendAnnouncement('<Place>, selected')` on tab switches; tapping the active `Home` tab scrolls `V3Home` to `0.0` (`jumpTo` when Reduce Motion is enabled).
  - **Bold Text (`V3BoldTextStyle` in `lib/v3/theme/v3_type.dart`)**: `resolveBold(context)` / `withBoldText(boldText)` promotes `Text.rich` child spans and `CustomPainter` `TextPainter`s to `FontWeight.w700` when `MediaQuery.boldTextOf(context)` is `true`.
- **Per-Widget Riverpod Providers (`lib/v3/home/v3_home_data.dart`)**:
  - Live `V3Home` and `V3HomeGrid` watch `v3HomeOrderedKindsProvider` and `v3HomeWidgetAvailableProvider` while each `_LiveHomeWidgetSlot` (wrapped in its own `RepaintBoundary`) subscribes only to its own value-equal provider (`v3SpentWidgetDataProvider`, `v3BillsWidgetDataProvider`, `v3NextPlanWidgetDataProvider`, `v3HabitWidgetDataProvider`, `v3TodoWidgetDataProvider`, `v3LoanFreeWidgetDataProvider`, `v3HomePhotoProvider`), guaranteeing `0` whole-grid or sibling widget rebuilds when a single widget's data updates.
