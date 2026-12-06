# Cove v3 — Phase 0 (Foundation) and Phase 1 (Shell and Home): prompts for Antigravity

*24 Nov 2026.* Design source: Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove" (`437:33077`), final. Link: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=437-33077 (a frame link is the file link plus `?node-id=486-11462`, with a dash for the colon). The Figma MCP is connected in Antigravity; you may open the file yourself whenever a frame, measurement or state is unclear, and you must say which node you looked at. Plan: `claude/cove-v3-poa.md` (in the Cove project). Run one prompt at a time, in order. Each ends with `tool/check.sh` green and a commit.

## Decisions these prompts rely on (Saba, 24 Nov 2026)
- The new design is final and complete. The whole app is rebuilt to match it.
- **The data in the frames is placeholder.** Dates, amounts, names and streaks in Figma are not requirements. Build the *kind* of data; show the real value from the user's records.
- Light only. No dark mode in v3.
- Words: "home", never "The Nest". Add types are Spend / Saving / Plan / To-do.
- Streak flame, rest days and celebration screens are deliberate exceptions to "no gamification". They are silent: no sound, no haptic beyond a normal tap.
- **Handoff pack (24 Nov, evening).** Ancy's `cove-v2-handoff` pack is a reference for look, copy, rules and behaviour. Its data layer (Google Drive, `04-data-move/`, "v1 files") is NOT ours: we keep Drift + Supabase relay + event sourcing. Ignore anything about Drive, the data move, or "never touch v1's files".
- **Type steps follow the handoff** (it says Figma is behind the prototype here): words 13 / 15 / 17, display 22 / 26 / 32 / 42, nothing under 12.
- **Amount short forms follow the handoff rules** (see "Rules for every prompt").
- Each phase is installed on both phones behind a flag, after a fresh Back up now.
- Light greys approved: where the design's grey fails contrast for small text, use the nearest passing substitute token and keep the design value for decoration only (V3.0a step 5).

## Version
*Superseded 6 Dec 2026 by 'Version labels' in product/PROMPTS-V3-PHASE12.md: alpha until launch, 3.1 builds are 3.1.0-alpha.N, the first public build is 1.0.0-beta.1.*

`3.0.0-alpha.1+3` (display `v3-alpha.1`). Phase 0 and Phase 1 together are alpha.1, the first build you install. Then one alpha per phase that ships (alpha.2 after Phase 2, and so on), `beta.1` at Phase 9, `3.0.0` when everything is done. The build number goes up by one on every install. V3.0a changes pubspec, `kCoveCurrentAppVersion` and the About display together, because `tool/check_version.dart` fails if they drift.

## Before you start
Already done (Claude, 24 Nov 2026, untracked files in the working tree; they carry over when V3.0a creates the branch):
1. **Fonts** are in `assets/fonts/`: `Urbanist-Regular/Medium/SemiBold/Bold.ttf` (static cuts of Google's variable font) and `SpaceMonoCove-Regular/Medium/SemiBold/Bold.ttf` (Saba's own family, derived from Space Mono under the OFL: Regular and Bold are the original Space Mono outlines, Medium and SemiBold are interpolated, Light is extrapolated; every weight has the ₹ glyph), plus the two OFL licence texts (`OFL-Urbanist.txt`, `OFL-SpaceMonoCove.txt`). There is NO stock Space Mono in the app: every mono number and caps label uses Space Mono Cove. Space Mono Cove Light (300) and the variable file exist but are not used by the design, so they are not bundled. `pubspec.yaml` is not edited yet; V3.0b does it.
2. **Icons** are in `assets/v3/icons/` as cleaned SVGs (page backgrounds stripped): `alert, arrow-right, backspace, bank, bell, calendar, camera, card, check, chevron-down, chevron-left, chevron-right, chevron-up, clock, close, doc, download, edit, flag, flame, folder, free, gift, handover, home, lock, money, more, note, plus, refresh, repeat, rest, savings, search, settings, shield, smile, steps, tag, tasks, user, wallet`. Notes:
   - Colours are baked in from the design: most are `#111111`, `chevron-up`, `rest` and `refresh` are `#5F5F5F`, `free` is `#56933A`, `flag` is `#B3430F`. Home, money and similar icons are two-tone by shape (a stroked outline plus a small filled detail), both in `#111111`.
   - `up`, `down` (the green arrows) and `tick` are separate vectors in the design and were not exported. V3.0f draws them in code.
Still yours:
2b. **Handoff pack.** Unzip `cove-v2-handoff.zip` into the repo at `docs/cove-v2-handoff/`, then delete its `04-data-move/` folder, its `05-build-plan/` folder and its own `AGENTS.md` / `CLAUDE.md` (they describe the Drive build and would conflict with this repo's AGENTS.md). Keep `01-spec/`, `02-design/`, `03-prototype/`, `screens/`, `README.md`. Do not commit the 18 MB `screens/` folder if the repo size matters; add it to `.gitignore` and keep it local.
2c. **Figma access for Antigravity.** Add the Figma MCP server in Antigravity's MCP settings and sign in with the account that can open file `mElI3UntWaY9jLoFjymoA8` (Figma's "MCP server" help page has the current steps). The exported frames in `docs/figma-v3/` are the fallback if it is not connected, and the prototype opens from `docs/cove-v2-handoff/03-prototype/index.html`. Rules 9 and 10 below make Antigravity look at both before and after it builds.
3. **Phones.** Tap Back up now on both before installing alpha.1 (schema goes to v13).
4. **Branch.** V3.0a creates `feature/v3` from `main`.

## Reference values read from Figma (use these; measure anything else)
Colours (light): bg `#e8e8e8`, ink `#111111`, graphite `#5f5f5f`, mid `#9a9a96`, ghost `#bebebb`, line `#d0d0cd`, mist `#f4f4f2`, paper `#ffffff`, burnt `#b3430f`, good `#56933a`, good-text `#3f7a2a`. Bills teal fill `#6c8f96`, text `#396d77`. Categories: travel `#165695`, groceries `#a98822`, health `#1db4b3`, eatingOut `#cf7786`, home `#7160ae`, fuel `#318dc5`, gifts `#7b3a6a`, pets `#a1b866`. Savings ramp 1–9: `#2f5e1e #3f7a2a #56933a #6fa84f #8eb759 #a6c77a #b6d093 #bcd39c #cbddb2`.
Type (Urbanist = UI, Space Mono Cove = every number and mono caps; it is Saba's own family, see Before you start): page title Urbanist Bold 32, tracking −0.48 · headline Urbanist SemiBold 26, line height 1.18 · row title SemiBold 17/20 · card title SemiBold 16 · plan title Bold 20, tracking −0.2 · pill and nav label SemiBold 15 · small Medium 12 · widget caps Bold 11, tracking +0.88, upper · tiny caps Bold 10, tracking +0.8, upper · mono hero 42 (₹ at 23), tracking −2.52 · mono widget figure 34/44, tracking −1.7 · mono card figure 26, tracking −1.3 · mono big readout 44, tracking −1.76 · mono caps 10.5, tracking +0.63, upper · mono small 12–14.
Shape: widget card radius 14 · nav bar radius 32, height 64, padding 6, indicator 52 high with radius 26 · add button 64 circle · month pill radius 19 · chips pill · page margin 20 (content 353 at 393 wide) · header top 64 · shadows `0 6 18 rgba(0,0,0,.06)` (bar) and `.08` (add button).
The frames contain one stray DM Sans label ("Day"). Use Urbanist.
**Fonts in Figma vs the build.** Many Figma layers still say stock "Space Mono" (Regular and Bold) where the build uses Space Mono Cove. This is deliberate: Figma was not switched; the build is the source of truth. Always use SpaceMonoCove for every mono text, whatever the Figma layer says. Weights and spacing can differ slightly from stock Space Mono, so a pixel comparison against Figma may show tiny differences; that is expected, not a bug. Medium (500) and SemiBold (600) mono layers are already Space Mono Cove in Figma.

## Rules for every prompt (from the handoff; apply from V3.0b on)
Where to look: Figma (`mElI3UntWaY9jLoFjymoA8`) is the source for layout and colour. `docs/cove-v2-handoff/` is the source for type steps, copy, rules, maths and behaviour: `01-spec/03-rules-and-maths.md`, `01-spec/05-copy.md`, `01-spec/04-states-and-reminders.md`, `02-design/components.md`, `03-prototype/` (behaviour reference, open `index.html` in Chrome), `screens/` (visual reference at 393 wide). If they disagree on a measured value, Figma wins for layout and colour, the handoff wins for type steps, copy and behaviour. List every disagreement in your report; do not silently pick.
1. Never invent copy. Take every string from the screens, Figma or `05-copy.md`. If a string is missing, stop and list it. No long dashes (— or –) in UI copy; sentence case; say each fact once. Avoid the words "going out", "came in", "went out", "kept", "fixed costs".
2. One burnt (primary) button per screen. Burnt is only for now / next / today / add / warnings. Green only for done / good, always with a tick or words. Grey ground; white only for floating things (cards, sheets, nav bar, chips).
3. Amounts (V3.0b builds this; later prompts only call it): the hero number of a page is written in full with Indian grouping (₹5,50,000). Everything else, and every chart label, is short: K with one decimal from ₹1,000 (₹38.4K, ₹19K, a trailing .0 is dropped), L with two decimals from ₹1L to ₹9.99L (₹1.46L), one decimal from ₹10L (₹23.3L). Never mix full and short inside one block. Negatives use a true minus U+2212 in burnt ("Left −₹2.3K"); a phrase that already says it ("₹2,340 over budget") keeps the plain number. Percent shares side by side use largest-remainder rounding so they sum to 100.
4. Fonts: words Urbanist, every digit and every ₹ Space Mono Cove. Inside a sentence only the number is mono; a full stop or comma after it stays Urbanist. ₹ is drawn at half the digit size from 40 up (tracking −4% to −7% on heroes); below 40 it is the same size as the digits.
5. Every page works in five states: Today, Day one, Missed a payment, Over budget, Month end (`04-states-and-reminders.md`). Each page prompt builds the five states as fixtures and tests them.
6. Behaviour: every add, edit and delete shows a toast (3.2 s), delete and Auto marks have Undo; closing an add sheet with something typed asks "Discard this?"; back, swipe back and drag-down-to-close work; tapping the current tab scrolls to top; tap targets at least 44 × 44; chips 36 tall; cards radius 14; sheets radius 24 on top.
7. Privacy: the mood line, the journal line and any paper marked "just me" never reach the relay. No full card or account numbers anywhere.
8. Before you report done, check your work against rules 1 to 7 and list anything that breaks one.
9. LOOK FIRST. Before writing code for a prompt, open the frames it names (see "Frame map"): (a) the exported PNG in `docs/figma-v3/`, (b) the live frame through the Figma MCP (file `mElI3UntWaY9jLoFjymoA8`, link at the top of this doc; if something is not in the PNGs, find it in the file yourself rather than guessing, use get_design_context and get_screenshot on the node id; node ids are 486:..., older notes that say 481:... mean the same frame +33), and (c) the matching page in the prototype: open `docs/cove-v2-handoff/03-prototype/index.html` in a browser, pick the state in the Scenarios panel and the flow under Try, and use it for behaviour, motion and maths. Start your reply to the prompt with 5 to 10 lines saying what you see (layout, sizes, weights, colours, states, interactions), so a mismatch shows up before code does.
10. COMPARE AFTER. When the code runs, render each new screen or component at 393 wide (a golden or a screenshot from the emulator) and put it next to its frame PNG. List every visible difference (spacing, size, weight, alignment, colour, radius, copy, missing state) and fix them all before you commit. If a difference is deliberate (contrast substitution, type snap, Space Mono Cove), say so in the report. Save the side-by-side images in `build/compare/` (not committed).
11. WRITE THE REPORT TO A FILE. Your final report goes to `build/reports/<prompt id>.md` (not committed), for example `build/reports/V3.1h.md`. Its first four lines are exactly these, then a blank line, then the full report:
    `STATUS: green` or `STATUS: red`
    `COMMIT: <short hash, or none>`
    `TESTS: <number of passing tests>`
    `NOTES: <one line: anything Saba must decide or look at, or none>`
    Say STATUS: green only when `tool/check.sh` exited 0 and the commit is made. The queue runner reads these lines. Never push to a remote.

## Frame map (Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove")
Exports are in `docs/figma-v3/` (1x, 393 wide). Node ids are 486:...
| Used by | Node | PNG | What it is |
|---|---|---|---|
| V3.0c, V3.0e | 486:7974 | `486-7974-components.png` | Components: avatars, row, section, the four nav states, tick bars, door rows, see all |
| V3.0c | 486:11897, 486:14073 | `486-11897-add-picker.png`, `486-14073-spends-edit-spend-sheet.png` | sheet, buttons and chips in use |
| V3.0d | 486:10496 | `486-10496-charts-and-widgets-kit.png` | charts and widgets kit (2900 wide; zoom into each cell) |
| V3.1a to V3.1d | 486:11462 | `486-11462-home.png` | Home with every widget |
| V3.1b | 486:11536 | `486-11536-home-headline-through-the-day.png` | the headline in each moment |
| V3.1e | 486:11595, 486:11634 | `486-11595-home-edit.png`, `486-11634-home-add-a-widget.png` | Edit Home, Add a widget |
| V3.1f | 486:11689, 486:11744, 486:11813, 486:35617 | `486-11689-home-missed-a-payment.png`, `486-11744-home-month-end.png`, `486-11813-home-payday-after-report.png`, `486-35617-home-day-one.png` | state cards and empty states |
Frame links: `https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=` plus the node id with a dash (486:11462 becomes 486-11462).
Prototype links: `docs/cove-v2-handoff/03-prototype/index.html` followed by `#today`, `#dayone`, `#missed`, `#over` or `#monthend` opens that day (Today, Day one, Missed a payment, Over budget, Month end). Pages inside a day open with the Try buttons in the left panel (the label is named in each prompt); there are no deeper links. It loads Google Fonts from the web, so it needs a connection.

---

# PHASE 0 — Foundation

## V3.0a — Branch, version, v3 tokens

````
Do prompt V3.0a from product/PROMPTS-V3-PHASE0-1.md.

Context: Cove is being rebuilt to the final v3 design (Figma file mElI3UntWaY9jLoFjymoA8,
page "Ancy's Cove"). v3 is light-only and has its own tokens. v2 screens stay as they are until
their phase; nothing in v2 is deleted yet.

0. The fonts in assets/fonts and the icons in assets/v3/icons are already in the working tree
   (untracked); keep them and commit them with this branch.
1. Create branch feature/v3 from main.
2. Version: set 3.0.0-alpha.1+3 in pubspec.yaml, kCoveCurrentAppVersion and the About display
   in one commit. tool/check_version.dart must pass. Start a "3.0.0-alpha.1" section in
   product/CHANGELOG.md.
3. Add design/tokens.v3.json (same W3C token format as design/tokens.json, light values only,
   no dark). Groups: color (bg, ink, graphite, mid, ghost, line, mist, paper, burnt), status
   (good, goodText), money (billsFill, billsText), category (travel, groceries, health,
   eatingOut, home, fuel, gifts, pets), savings (ramp 1-9), radius, space, size, shadow, motion.
   Values are in the "Reference values read from Figma" section near the top of
   product/PROMPTS-V3-PHASE0-1.md (this same file).
4. Extend tool/gen_tokens.dart to also read tokens.v3.json and emit
   lib/v3/theme/v3_tokens.dart (V3Colors, V3Radius, V3Space, V3Size, V3Shadow, V3Motion as
   const classes, no raw literals elsewhere). tool/check.sh's tokens-in-sync step must cover the
   new file too: regenerate, git diff, fail if stale.
5. Contrast. Extend tool/check_contrast.py with the v3 pairs. Rules: text >= 4.5:1 (>= 3:1 for
   24dp+ regular or 18.66dp+ bold), non-text marks that carry meaning >= 3:1, all on bg, paper
   and mist. Known failures in the design's raw values (on bg #e8e8e8): ghost 1.52, mid 2.30,
   goodText 4.25 for small text. DO NOT change the design's colours silently. For each failing
   pair add the nearest passing token (e.g. ghostLarge for the second headline line, about
   #767672 which gives about 3.7:1 for 26dp text; midText for small grey text), keep the raw
   design token for decoration only, and write a table in product/design_system_v3.md: design
   value, failing pair and ratio, token you used, value. Saba has approved this approach and
   will take the table back to Figma.
6. Update tool/style_gate.dart so lib/v3/** has zero tolerance for raw colour, font and radius
   literals from day one (no allowlist entries ever), and lib/v3/theme/v3_tokens.dart is exempt
   as the generated source.
7. tool/check.sh exit 0. Commit: feat(v3): branch, version 3.0.0-alpha.1, v3 tokens and gates.
````

## V3.0b — Type, amounts, fonts

````
Do prompt V3.0b from product/PROMPTS-V3-PHASE0-1.md.

1. Bundle the fonts already in assets/fonts (Urbanist 400/500/600/700; family "SpaceMonoCove" 400/500/600/700) in
   pubspec.yaml, and register the OFL licence texts with the licence registry if the app has one
   (check how the v2 fonts are credited). Keep the v2 fonts until the v2 screens are retired.
2. lib/v3/theme/v3_type.dart: a V3Text class with one style per entry of the "Type" line in the
   prompt doc (pageTitle, headline, rowTitle, cardTitle, planTitle, pill, small, widgetCaps,
   tinyCaps, monoHero, monoWidget, monoCard, monoBig, monoCaps, monoSmall). Values from tokens
   (add them to design/tokens.v3.json under "type" and regenerate). Colour is applied by the
   caller, never baked in. TYPE STEPS: the Figma sizes in the "Type" line are the starting point, but snap them to the
   handoff scale (docs/cove-v2-handoff/02-design/tokens.json, "type"): words 13 / 15 / 17 and
   display 22 / 26 / 32 / 42; no text under 12 (caps labels 12 SemiBold/Bold, +7% to +8%
   tracking, graphite). Every Figma size under 12 becomes 12; other sizes go to the nearest step.
   Put the final sizes in tokens.v3.json and list every size you changed (Figma value, new value,
   style name) in your report. Hero and big mono numbers keep their own sizes.
   Respect system text scale; set fontFeatures so Space Mono Cove digits are
   tabular.
   Mono weights: the design uses four weights of Space Mono Cove. Regular (400) for most mono
   text, Medium (500) for the Spends hero figure, the Budget/Left captions and ₹50K/₹11K pills,
   the Spending view bar labels and the Time day numbers (including the 85dp day readout),
   SemiBold (600) for the Spends category amounts (15dp), Bold (700) for bold captions and
   figures. Measure each mono style in its frame and set the weight explicitly; do not default
   everything to Regular. Add the weights to the V3Text entries and to tokens.v3.json.
   IMPORTANT: Urbanist has no rupee sign (U+20B9). Any text that can contain a currency amount
   must use Space Mono Cove (which has it), and every Urbanist style must set fontFamilyFallback to
   SpaceMonoCove so a stray ₹ never falls back to a system font with different metrics. Add a test
   that renders ₹ in each style and asserts the glyph resolves to the bundled font (or, if that
   is not testable, a golden that shows it).
3. Amounts. Extend formatCoveAmount() in cove_currency_formatter.dart with a compact mode used
   by widgets: en-IN grouping. Follow rule 3 of "Rules for every prompt" exactly: full (hero) mode
   with Indian grouping; short mode with K from ₹1,000 (one decimal, trailing .0 dropped:
   ₹38.4K, ₹19K, ₹1K), L from ₹1,00,000 (two decimals up to ₹9.99L, one decimal from ₹10L:
   ₹1.46L, ₹23.3L; no trailing zeros), round half up, below ₹1,000 show the whole number. True
   minus U+2212 for negatives (colour is the caller's job). A helper for largest-remainder
   percent shares. Zero handled. A CoveAmount widget renders the rupee sign at 50% of the digit
   size when the digits are 40 or larger (design: 23 on 42, close enough; use 50%) and at the
   same size below 40, always in Space Mono Cove, and takes a style from V3Text.
   The existing full format stays the default everywhere else.
4. Tests: a table-driven test for compact and full formatting (at least 50 cases including
   999, 1,000, 1,049, 1,050, 99,999, 1,00,000, 9,99,999, 10,00,000, 1,00,00,000, 0, negatives, .5 rounding), and a golden for every V3Text
   style on bg at 320 and 411 widths (light only).
5. tool/check.sh exit 0. Commit: feat(v3): type styles, compact amounts.
````

## V3.0c — Core surfaces

````
Do prompt V3.0c from product/PROMPTS-V3-PHASE0-1.md.

Build in lib/v3/widgets/, all token-only, all squircle via CoveShape where a radius is used:
- V3Scaffold: bg canvas, 20 side margin, header slot starting 64 from the top (safe-area aware),
  bottom clearance for the nav, uses CoveMaxWidth for wide screens.
- V3PageHeader: title (V3Text.pageTitle) with optional trailing widget (month pill, avatar, +
  round button, settings icon).
- V3WidgetCard: variants paper (white), mist, burnt (white text), good-tint; radius 14; optional
  tap target with ripple; Semantics button when tappable.
- V3Sheet: bottom sheet, grabber, top radius from tokens, scrim, drag to dismiss, keyboard-aware.
- V3Section: hairline rule + caps label + optional right readout.
- V3Button: primary (burnt fill, white text, pill), secondary (outlined, ink text), quiet (text
  only). Min 48dp height for primary. V3Chip: pill, selected = ink fill.
- V3Row: title, sub-line, trailing; hairline separator; optional leading icon plate (white
  rounded square, 40).
- V3AvatarStack: one or two overlapping photo avatars with initials fallback, sizes 24 and 32,
  and the person's photo if the profile has one (find where the profile photo lives; if the data
  does not have one yet, initials only and say so).
- V3Toast / undo bar restyled: reuse the existing toast logic, new look.
Goldens: each at 320, 411, 840, light only, built from fixtures with the fixed clock.
Add a widget test per interactive piece for tap, semantics and min target size.
tool/check.sh exit 0. Commit: feat(v3): core surfaces.
````

## V3.0c-check — Compare a, b and c with Figma (run after V3.0c, before V3.0d)

````
Do prompt V3.0c-check from product/PROMPTS-V3-PHASE0-1.md.

Why: V3.0a to V3.0c were built from the prompt text without looking at the frames. This prompt
looks, compares and fixes. Follow rules 9 and 10 in "Rules for every prompt" and the Frame map.
Do not add new features.

1. Look. Figma (open each through the MCP or the link):
  - Components: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-7974 (PNG docs/figma-v3/486-7974-components.png)
  - Add picker (sheet, chips, buttons): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-11897 (PNG 486-11897-add-picker.png)
  - Edit spend sheet: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-14073 (PNG 486-14073-spends-edit-spend-sheet.png)
  - Home: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-11462 (PNG 486-11462-home.png)
  Prototype (open docs/cove-v2-handoff/03-prototype/index.html#today in a browser): tap the four tabs (nav glide), tap + (sheet), then Try: "Add a spend and watch the budget move" (chips, buttons, toast) and "Open a category, then a spend". Describe what you see first.
2. Measure from Figma with get_design_context (not from memory or from this doc): button height
   and radius (the handoff says 54 / 44 / radius 27; V3.0c used 48), chip height (36), row height
   (56) and icon plate, section header, card radius (14), sheet top radius (24) and scrim, toast
   position and length, avatar sizes, nav bar and indicator sizes, the type size, weight and
   tracking of every text style in V3.0b. Make a table: item, Figma value, handoff value, what the
   code has. Where Figma and the handoff disagree, Figma wins for layout and colour, the handoff
   wins for type steps and behaviour. Tap targets stay at least 44 x 44 whatever the visual size.
3. Build a temporary debug screen (not committed, or behind kDebugMode and removed at the end of
   this prompt) that shows the V3.0b styles and V3.0c components with the same sample content as
   the Components frame. Render it at 393 wide and put it next to
   docs/figma-v3/486-7974-components.png.
4. Fix every difference in code (never in the Figma export). Update the golden files that change,
   and say which and why. Keep the contrast substitutions from V3.0a and the type snap from
   V3.0b, and list them as deliberate.
5. Report: the table from step 2 (with what you changed), the side-by-side image paths, and
   anything you could not match and why.
tool/check.sh exit 0. Commit: fix(v3): align a-c with Figma.
````

## V3.0d — Charts kit

````
Do prompt V3.0d from product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Charts and widgets kit: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-10496  (PNG docs/figma-v3/486-10496-charts-and-widgets-kit.png)
  - Home, where the charts sit in widgets: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-11462  (PNG docs/figma-v3/486-11462-home.png)
  - Money, for the income split: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-12083  (PNG docs/figma-v3/(no PNG: open it through the Figma MCP))
Prototype (open in a browser; the #name picks the day, Try buttons are in the left panel): docs/cove-v2-handoff/03-prototype/index.html then Try: "Design kit: charts and widgets".

Pure widgets in lib/v3/charts/, no data access, parameters only, each with goldens at 320/411/840
and a semantics label that states the figures in words:
1. V3TickBar: a row of 1dp vertical hairlines, 4dp apart; params: count, filled share, colour,
   height. Used for the spend track, loan progress, income split. Faint (ghost) vs filled (ink).
2. V3SplitBars: the "where the income went" layout: stacked rules with a mono caption and caps
   label each, staircase offsets as in the Money frame (486:12083) and the charts kit (486:10496).
3. V3ArcGauge: half-circle arc with a filled part, label left and right (Goals widget, inside the Home frame 486:11462; the arc is in the charts kit 486:10496).
4. V3TimeStrip: 6 PM to 11 PM ticks with a pin and a black time bubble (Next plan widget).
5. V3DayRing: ring track with time-left arc and a flame glyph; done state (burnt/green) and
   not-yet state (grey).
6. V3WeekDots: M T W T F S S with ticked (green), today (burnt outline), empty (grey outline).
7. V3Candles: the Loan-free staircase: bars for instalments left, faint paid, solid to go, soft
   far future; params: counts per period.
8. V3FreeStrip: 6 AM to 11 PM tick strip with colours for plans, routines, free together, now.
9. V3GrowthBars: the green growth bars on the Savings worth-now card.
Animations: 150-250ms eased fills; all respect Reduce Motion (no animation then).
Do not invent data: every figure comes in as a parameter.
tool/check.sh exit 0. Commit: feat(v3): charts kit.
````

## V3.0e — Nav bar

````
Do prompt V3.0e from product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Components, the four nav states: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-7974  (PNG docs/figma-v3/486-7974-components.png)
  - Nav component frame: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-7996  (PNG docs/figma-v3/(inside the Components PNG))
Prototype (open in a browser; the #name picks the day, Try buttons are in the left panel): docs/cove-v2-handoff/03-prototype/index.html#today, tap Home, Money, Time and More to see the glide (0.45s cubic-bezier(.22,1,.36,1)) and the page slide; tap + for the Add sheet.

Build V3Nav in lib/v3/shell/ from the design (Figma: Nav component frame 486:7996 inside Components 486:7974; the four selected states are the variants Active=Home / Money / Time / More):
- White pill bar (radius 32, height 64, padding 6, shadow from tokens) with four places: Home,
  Money, Time, More. Only the active place shows its label inside a black (ink) pill 52 high
  (radius 26) with white SemiBold 15 text; inactive places are icons only (22dp).
- A separate burnt 64dp circle with a plus icon to the right (gap 12), which opens Add. It is not
  part of the bar. The plus glyph is white on the burnt circle (assets/v3/icons/plus.svg is
  exported in ink; recolour it with the icon filter).
- The indicator glides between places in 450ms with cubic-bezier(.22,1,.36,1) (V3Motion.nav, already set in the tokens by V3.0c-check; the old 200ms value was wrong). Reduce Motion: no animation.
- Accessibility: each place has a Semantics label and "selected" state and a 48dp minimum tap
  target; the add button reads "Add".
- Position: bottom, 20 margin; content never hides behind it (V3Scaffold bottom clearance).
- API: V3Nav(selected, onSelect, onAdd). Android back behaviour stays as in the current shell
  (see test/back_navigation_test.dart).
Icons come from assets/v3/icons via V3Icons (create the class and wire flutter_svg if it is not a
dependency; add it if missing). Goldens for the four selected states at 320/411/840. Widget test
for selection, semantics and target size.
tool/check.sh exit 0. Commit: feat(v3): nav bar.
````

## V3.0f — Icons and the dev gallery

````
Do prompt V3.0f from product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Icons: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-8639  (PNG docs/figma-v3/(no PNG: open it through the Figma MCP))
  - Isometric icons (draft): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-34425  (PNG docs/figma-v3/(no PNG))
Prototype (open in a browser; the #name picks the day, Try buttons are in the left panel): docs/cove-v2-handoff/03-prototype/index.html#today, look at the icons in the tab bar, rows and widgets.

1. V3Icons: a typed map of every SVG in assets/v3/icons, with a required semanticLabel (or
   excludeFromSemantics: true for decorative use). Colour: the exported SVGs have their design
   colours baked in (mostly #111111; chevron-up, rest, refresh #5F5F5F; free #56933A; flag
   #B3430F). Treat every icon as recolourable with a srcIn ColorFilter EXCEPT free and flag,
   which keep their baked colours unless a colour is passed explicitly. Home, money and similar
   icons are two-tone by shape (stroke plus a filled detail) but one colour, so a single srcIn
   filter is correct. Draw `up`, `down` (green arrows) and `tick` in code (they were not
   exported), matching the design's weight (1.5 stroke, round caps).
   A test that every file in the folder has an entry and every entry has either a file or a
   code-drawn painter.
2. Illustration slots: V3Illustration(name) that shows the asset if it exists and otherwise a
   dashed placeholder box labelled with the name (so screens can ship before art does). A test
   that fails if a placeholder is shown in a release build.
3. A debug-only gallery route (not reachable in release) listing every v3 primitive from
   V3.0b-e with realistic fixture data, reachable from the About screen's version tap in debug.
   This is for Saba to review on his phone.
4. product/design_system_v3.md: the component catalogue (name, file, params, Figma node) and the
   contrast substitution table from V3.0a.
tool/check.sh exit 0. Commit: feat(v3): icons, illustrations, gallery, design system doc.
````

## V3.0g — Golden harness and gates

````
Do prompt V3.0g from product/PROMPTS-V3-PHASE0-1.md.

1. test/golden/golden_harness.dart: add a v3 harness: light only, widths 320 / 411 / 840 from
   CoveWidth, fixed clock, text scale 1.0 and 2.0 variants for screens (not for atoms).
2. A single "v3 contact sheet" test that renders every primitive from V3.0b-e into
   build/v3_contact_sheet.png so Saba can eyeball the lot.
3. Confirm tool/check.sh covers: analyze, contrast (including the v3 pairs), tokens in sync
   (both files), style gate (lib/v3 zero tolerance), version, full tests.
4. Document in product/ENGINEERING_PRACTICES.md how a v3 screen is built: fixtures, goldens, the
   no-literals rule, the real-data rule (frame values are placeholder).
tool/check.sh exit 0. Commit: test(v3): golden harness and contact sheet.
````

## V3.0h — Phase 0 review

````
Do prompt V3.0h from product/PROMPTS-V3-PHASE0-1.md.

Report, do not change anything: (1) a table of every file added and its line count; (2) the
contrast substitution table; (3) any design value you could not reproduce and why; (4) anything
in the Figma frames you found inconsistent with the rest (list, do not fix); (5) the contact
sheet path. Then run tool/check.sh and paste the last 15 lines.
````

---

# PHASE 1 — Shell and Home

Shared note for every Phase 1 prompt: the Home frames are 486:11462 (Home), 486:11536 (headline
through the day), 486:11595 (Edit), 486:11634 (Add a widget), 486:11689 (Missed a payment),
486:11744 (Month end), 486:11813 (Payday, after the report), 486:35617 (Day one). Their numbers
are placeholder. Real values come from the user's records.

## V3.1a — The v3 shell behind a flag

````
Do prompt V3.1a from product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Home: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-11462  (PNG docs/figma-v3/486-11462-home.png)
Prototype (open in a browser; the #name picks the day, Try buttons are in the left panel): docs/cove-v2-handoff/03-prototype/index.html#today (tab bar, page slide, Home).

0. Phase 0 leftover. assets/v3/icons/check.svg draws its tick inside the top-left 12 x 12 of a
   24 x 24 canvas, so it renders off-centre and small. Look at the Icons frame (486:8639) and at
   the places that use a check (the "Show the streak for" sheet row, selected rows), then fix the
   SVG so the tick is centred at the size the design uses, update the golden that shows it, and say
   what you changed. In the same step confirm every icon called without a colour gets a sensible
   default from V3IconTheme (ink, or graphite for chevron-up, rest, refresh as drawn in Figma).
1. A persisted flag v3Shell (default off in release builds, on in debug), shown as a row
   "Try the new Cove" at the bottom of the existing Profile screen (v2 style, temporary). Turning
   it on force-sets ThemeMode.light for the whole app and swaps lib/features/app_shell.dart's
   floating bar for V3Nav inside a new lib/v3/shell/v3_shell.dart. Off = v2 exactly as before.
2. Destinations: Home -> the new V3Home (empty page for now, built in V3.1c-f). Money -> the
   existing expenses screen. Time -> the existing calendar screen. More -> the existing profile
   screen. The v3 + button opens the existing Add flow. Those v2 screens appear in light mode
   inside the v3 shell until their phase; that is expected.
3. The settings gear on Home's header opens the existing Profile screen for now.
4. Deep links, notification taps and widget taps still land on the right v2 screen (check
   notification_pipeline and the home_widget callbacks).
5. Tests: flag off leaves every existing test green and every existing golden unchanged. Flag on:
   nav selection, back behaviour, add button.
tool/check.sh exit 0. Commit: feat(v3): shell behind the v3Shell flag.
````

## V3.1b — The Home headline

````
Do prompt V3.1b from product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Home, the headline through the day: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-11536  (PNG docs/figma-v3/486-11536-home-headline-through-the-day.png)
Prototype (open in a browser; the #name picks the day, Try buttons are in the left panel): docs/cove-v2-handoff/03-prototype/index.html#today, then Try: "Home in the morning", "Home in the afternoon", "Home in the evening", "Home at night"; and #dayone, #missed, #over, #monthend for the priority cases.

Pure logic first. lib/v3/home/home_headline.dart:
  HomeHeadline composeHomeHeadline(HomeSignals s, DateTime now)
with HomeHeadline = (line1, line2). Rules from the "Home · the headline through the day" frame,
priority order, first match wins:
  1. A payment slipped (a due commitment/EMI whose date passed and is not marked paid):
     "One EMI slipped by." / "Sort it today."  (use "One payment slipped by." when the item is
     not an EMI; use a count when more than one: "Two EMIs slipped by.")
  2. Day one (no records of any kind yet): "Welcome home, <name>." / "Let’s set up money first."
  3. The 1st of the month: "Payday! A fresh month." / "Plan it together today."
  4. Over budget this month: "<Month> ran over budget." / "Go slow till payday."
  5. By the clock: morning 5-12: "A full day ahead." / "Free together from <time>." ; afternoon
     12-17: spends on track: "Spends are on track." / "Nice. Keep it going." ; spends running
     ahead: "Spends are a bit speedy." / "One less takeaway?" ; evening 17-22: "Free at <time>."
     / "Movie night?" ; night 22-5: "One habit left." / "<habit name>?" and, when every habit is
     done, "All done for today." / "Sleep well, you two."
Day one sits above Payday and the clock rules on purpose: with no records there is nothing to
plan or to go slow on, and the clock rules always match, so anything after them would never run.
(Corrected after V3.1b: the first build had Payday above Day one; V3.1b-fix reorders it.) Wording is verbatim from the frame. Put every string in lib/v3/home/home_headline_copy.dart so
Saba can edit them in one place. Where the frame has no state (for example morning with no free
window), fall back to the next rule and list those gaps in your report.
HomeSignals comes from existing data only: commitments/EMIs paid state (subscriptions), the
monthly budget and spend pace, habits and check-ins, calendar events and routines for both
people today. "Month starts on" is a constant provider defaulting to day 1 for now.
Free together = minutes between now (or 06:00) and 23:00 not covered by any calendar event or
routine of either person; a window counts if it is 30 minutes or longer (the handoff suggests 30; Ancy has not confirmed, so keep it one constant); the time shown is the
window start rounded up to the next 5 minutes. Report this definition back so Saba can confirm.
Tests: table-driven, at least 30 cases covering every rule, the priority order, the boundaries
(04:59, 05:00, 11:59, 12:00, 16:59, 17:00, 21:59, 22:00), the 1st, an over-budget day-one,
zero habits, all habits done, time zones (use the injected clock).
tool/check.sh exit 0. Commit: feat(v3): home headline engine.
````

## V3.1c — Home grid and the first widgets

````
Do prompt V3.1c from product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Home: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-11462  (PNG docs/figma-v3/486-11462-home.png)
  - Home, missed a payment: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-11689  (PNG docs/figma-v3/486-11689-home-missed-a-payment.png)
  - Home, day one: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-35617  (PNG docs/figma-v3/486-35617-home-day-one.png)
Prototype (open in a browser; the #name picks the day, Try buttons are in the left panel): docs/cove-v2-handoff/03-prototype/index.html#today, docs/cove-v2-handoff/03-prototype/index.html#dayone, docs/cove-v2-handoff/03-prototype/index.html#missed.

lib/v3/home/: the page, the grid, the widget registry and four widgets.
1. HomeWidgetKind enum: spent, bills, nextPlan, habit, todo, bigDays, goal, loanFree, savings,
   moneyLeft, photo. A registry maps each kind to: size (half or wide), a builder, and
   isAvailable(data). Kinds whose data does not exist yet (bigDays, goal, savings, moneyLeft)
   report unavailable and are hidden everywhere (grid and the Add a widget sheet) until their phase.
2. The grid: 353dp content width at 393, two half columns with 12 gap, wide widgets span both;
   rows pack top to bottom; the header is avatars + "SABA & ANCY" caps + gear, then the
   headline (V3.1b) in ink with line 2 in the accessible ghost token, then the grid, then an
   "Edit Home" pill, then the foot line "Two lives. One calm home." Read home members and names
   from the profile; never hard-code Saba/Ancy.
3. Widgets, each its own file, each a V3WidgetCard, each with every state in the design:
   - Spent (half): tick track showing share of the monthly budget spent, caps label, "of ₹50K"
     pill showing the real budget (hidden if none), figure via CoveAmount compact. Burnt figure
     only when over budget; ink otherwise. Opens the expenses screen.
   - Bills (half): the next unpaid commitment: name, "₹X left of ₹Y" for the month, due day big
     with month, bill name caps, tap-to-mark-paid check circle using the EXISTING mark-paid flow
     and its undo. All paid: good-tint card, "All paid!", "Nothing due till <date>".
   - Next plan (wide): next calendar event or routine today: title, "in N min", avatars, the
     V3TimeStrip with the pin at the event's time. No plan today: a quiet one-line state.
   - To-do (wide): open count, first two open items with checkbox and assignee avatar, tapping a
     checkbox completes it with the existing undo, "Add to the list" inline row opens Add.
4. All data through existing providers (todayDataProvider and friends). If a provider is missing
   a field, add it additively and say so. No new tables in this prompt.
5. Goldens for every widget in every state at 320/411/840, plus the whole page with realistic
   fixtures and with an empty home. Semantics: each widget reads as one sentence with its figures.
tool/check.sh exit 0. Commit: feat(v3): home grid and first widgets.
````

## V3.1d — More widgets

````
Do prompt V3.1d from product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Home (Habit, Loan-free, Photo, Big days): https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-11462  (PNG docs/figma-v3/486-11462-home.png)
  - Charts and widgets kit: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-10496  (PNG docs/figma-v3/486-10496-charts-and-widgets-kit.png)
Prototype (open in a browser; the #name picks the day, Try buttons are in the left panel): docs/cove-v2-handoff/03-prototype/index.html#today then Try: "Tick tonight's habits", "Open a habit".

0. Carry-over from V3.1c compare: in the Next plan card the V3TimeStrip axis labels (6 PM, 7, 8 ...
   11) render heavier and darker than Figma, and the ticks look longer. Open the strip in 486:10496
   and in Home 486:11462, match label font (mono or Urbanist as drawn), weight, size (12 floor) and
   colour (use the accessible grey token), and tick height. Update the V3TimeStrip goldens that
   change and list them.
1. Habit (half, tall): a chosen habit (dropdown at the top, default the first due habit),
   V3DayRing showing time left today, "DAY n" with the real streak, V3WeekDots for the current
   week, flame glyph grey until the habit is done today. The streak rule stays the existing
   check-in logic; do not change how it is computed.
2. "Show the streak for" sheet (V3Sheet): lists the user's habits, the chosen one has a check.
   The frame shows no names; use the real habit names. The choice is stored per person in
   V3.1e's layout record.
3. Loan-free (half, burnt card): the real last-instalment month from the existing EMI data
   (subscriptions with totalInstallments and paidInstallments), "N EMIs to go" shown on the
   Money screen later; here show "₹X left of ₹Y" from remaining and total instalment amounts,
   V3Candles for instalments left, month and year as "Aug 2029". Hidden when the home has no
   EMIs. Opens the existing EMI tracker.
4. Photo (half): a photo the user picks (image_picker is a dependency), stored in the app's
   documents folder for this device only, not synced and not in the backup yet. Empty state is a
   dashed tile "Add a photo of the two of you". Replace and remove from the Edit mode.
   Record in product/ that photos are device-local for now.
5. Goldens and semantics as before.
tool/check.sh exit 0. Commit: feat(v3): habit, loan-free and photo widgets.
````

## V3.1e — Edit Home, Add a widget, layout storage

````
Do prompt V3.1e from product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Home, edit: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-11595  (PNG docs/figma-v3/486-11595-home-edit.png)
  - Home, add a widget: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-11634  (PNG docs/figma-v3/486-11634-home-add-a-widget.png)
Prototype (open in a browser; the #name picks the day, Try buttons are in the left panel): docs/cove-v2-handoff/03-prototype/index.html#today then Try: "Edit Home: move, take off, add".

Schema v13 (additive only, follow product/ENGINEERING_PRACTICES.md, snapshot into drift_schemas/,
migration test v12 -> v13).
1. Table LocalHomeLayouts: id, homeId, memberId, layoutJson (ordered list of {kind, size,
   options}), updatedAt. One row per person per home. It is LOCAL ONLY: it never enters
   LocalOutboxEvents and is never synced to the partner ("Each of you has your own Home").
   It IS included in the backup and restored from it. Check how backup/ serialises tables and add
   it there with a round-trip test.
2. Default layout when no row exists: Spent, Bills, Next plan, Habit, To-do, Loan-free, then any
   other available kind; kinds with no data are skipped, and appear in the layout once their data
   exists and the person has not removed them.
3. Edit Home (frame 486:11595): "Edit Home" title, "Hold and drag to move. Tap – to take one
   off." text, Done pill; a "−" badge on each widget; drag to reorder with a drop indicator; a
   dashed "Add a widget" tile at the end.
   NON-DRAG ALTERNATIVE (WCAG 2.5.7): tapping a widget body in Edit mode opens a small sheet
   "Move earlier / Move later / Remove"; and each widget exposes the same as Semantics custom
   actions. Haptic: selection tick only.
4. Add a widget sheet (frame 486:11634): "YOUR HOME" caps, "Add a widget", "Tap one to add it.
   <Partner name>'s Home stays as she/he set it." (use the partner's name; avoid pronouns: write
   "<Name>'s Home stays as it is."), a live preview of each available widget not on the Home, and
   the foot line "More come with Routines, Mood and Documents." Tapping one adds it at the end and
   closes the sheet with an undo toast.
5. Tests: layout round trip through backup/restore, default-layout rules, reorder, remove, add,
   undo, the non-drag path, and that no outbox event is ever written for a layout change.
tool/check.sh exit 0. Commit: feat(v3): edit home, add a widget, layout storage (schema v13).
````

## V3.1f — State cards and empty states

````
Do prompt V3.1f from product/PROMPTS-V3-PHASE0-1.md.

LOOK FIRST (rule 9). Figma frames, open each through the MCP or the link:
  - Missed a payment: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-11689  (PNG docs/figma-v3/486-11689-home-missed-a-payment.png)
  - Month end: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-11744  (PNG docs/figma-v3/486-11744-home-month-end.png)
  - Payday, after the report: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-11813  (PNG docs/figma-v3/486-11813-home-payday-after-report.png)
  - Day one: https://www.figma.com/design/mElI3UntWaY9jLoFjymoA8/Cove?node-id=486-35617  (PNG docs/figma-v3/486-35617-home-day-one.png)
Prototype (open in a browser; the #name picks the day, Try buttons are in the left panel): docs/cove-v2-handoff/03-prototype/index.html#missed, docs/cove-v2-handoff/03-prototype/index.html#monthend (the report opens by itself), docs/cove-v2-handoff/03-prototype/index.html#dayone, and Try: "Give your pay a job".

0. Carry-over from V3.1d, where my prompt text overrode the frames. (a) Loan-free shows the month
   and year as "Aug ’29" as in the Home frame 486:11525 (it fits the half card; "Aug 2029" was my
   wording from the kit). (b) The empty Photo widget follows frame 486:11275: its card and its
   words "Add a photo of you two", not my "Add a photo of the two of you" dashed tile. Keep Replace
   and Remove in Edit mode. Update the goldens that change and list them.
1. Missed-payment card (frame 486:11689), pinned above the grid when V3.1b rule 1 applies:
   a white card with a dashed burnt circle, "Missed ₹<amount> for <name>", "Due <weekday> <day>
   <month>. Pay it today, then mark it paid.", buttons "Mark it paid" (primary) and "Remind me
   tonight" (secondary). Mark it paid uses the EXISTING mark-paid flow with its undo. Remind me
   tonight schedules one local notification at 20:00 today through the existing notification
   pipeline with copy in notification_copy.dart (calm: no "overdue", no red). With several missed
   items the card shows the oldest and a count.
2. The Bills widget's all-paid and nothing-due states, and the Spent widget's day-one state
   (empty track, ₹0, no budget pill) as in frames 486:11744 (Month end: all bills paid) and 486:35617 (Day one).
3. Reserve slots (not rendered yet, tested to be absent): the "<Month> report is ready" card and
   the payday "Give it a job" card. They arrive in Phase 3 when Income and reports exist.
4. Day one: a home with no records shows the day-one headline, empty widgets, and nothing else.
   No illustrations yet. Use the day-one copy from frame 486:35617 and the handoff (the
   prototype's Day one Home says "Add a few things and Home fills in." where the populated Home
   shows "Two lives. One calm home."); V3.1c kept the populated foot line on an empty home, so
   switch it here if the frame says so.
5. Goldens for each state at 320/411/840. Notification copy test.
tool/check.sh exit 0. Commit: feat(v3): home state cards and empty states.
````

## V3.1g — Accessibility, responsive, performance

````
Do prompt V3.1g from product/PROMPTS-V3-PHASE0-1.md.

Compare after (rule 10) at 393, 320 and 840 for every Home state, each against its frame: 486:11462, 486:11536, 486:11595, 486:11634, 486:11689, 486:11744, 486:11813, 486:35617 (links in the Frame map).

1. Text at 200%: every Home state reflows without clipping (the repo already has the pattern from
   Phase 5.2; follow it). Mono figures may scale down with FittedBox only down to a floor and then
   wrap the caption, never truncate a number.
2. Narrow: 320dp (Fold folded). Widgets stay two columns down to 320; below 300 they go to one.
   Wide: 840dp uses CoveMaxWidth, centred, same grid.
3. Screen reader: a reading order test for Home (headline, state card, widgets in layout order,
   Edit Home); each widget one focus stop with its action; tick bars and charts excluded from
   focus and described by their widget's sentence; the nav announces the selected place.
4. Reduce Motion and bold text honoured. Contrast gate green.
5. Performance: profile Home on the Pixel 6 profile build; no frame over 16ms while scrolling and
   while the indicator animates; report the numbers. Layout code must not rebuild the whole grid
   when one widget's data changes (per-widget providers).
tool/check.sh exit 0. Commit: feat(v3): home accessibility and responsiveness.
````

## V3.1g-fix — Make the phone benchmark meaningful (run after V3.1g, before V3.1h)

````
Do prompt V3.1g-fix from product/PROMPTS-V3-PHASE0-1.md.

No visual change in this prompt: rules 9 and 10 do not apply. Rule 11 does.

Why: the first run of integration_test/v3_home_perf_test.dart on Saba's phone (Samsung SM-F966B,
Android 17, Adreno GPU, profile build, over wireless adb, `flutter drive --no-dds`) gave:
  home_scroll, 294 frames: total p50 4.59ms, p90 6.23ms, worst 62.73ms (the worst is raster, 62.42ms)
  nav_indicator, 112 frames: total p50 4.64ms, p90 5.33ms, worst 8.03ms
Typical frames are fast. One raster frame took 62ms, which failed the "worst < 16ms" assertion. The
log also shows, at the first frame: "AdrenoVK-0: Shader compilation failed for shaderType: 0" and
"Pipeline create failed".

1. Make the benchmark informative. Before measuring, do a warm-up pass (scroll Home to the bottom
   and back once, glide the nav through all four places once) and discard those frames. While
   measuring, keep every frame's timings with its index. Print: frame count, p50, p90, p99 and worst
   for build, raster and total; the number of frames over 16.7ms and over 8.3ms; and the index and
   phase (scroll or nav) of every frame over 16ms.
2. Assertion: after warm-up, p99 total under 16ms, and frames over 16.7ms under 1 percent. A single
   worst frame prints but does not fail the test.
3. Investigate the 62ms frame. Run the benchmark three times and say whether a slow raster frame
   shows up again, and where (first scroll, same position each time, or random). If it repeats at
   the same place, find what is drawn there (blur, shadow, saveLayer, ColorFilter on SVG icons,
   photo decode, anything new in lib/v3) and fix it if it is ours, without changing how it looks.
   If it only happens in the first run or before warm-up, say so and leave the code alone.
4. Say where the two Adreno lines come from (our code, a plugin, or the engine). Do not suppress them.
5. The phone is connected over wireless adb as 192.168.88.3:39291 (if that id no longer works, run
   `adb devices` and `flutter devices`). The command is: flutter drive --no-dds
   --driver=test_driver/perf_driver.dart --target=integration_test/v3_home_perf_test.dart --profile
   -d <id>. If the phone is not reachable from here, still make the code changes and report the exact
   command for Saba to run. Do not install the app on any other device.
6. Report the three runs side by side in build/reports/V3.1g-fix.md (rule 11).
tool/check.sh exit 0. Commit: fix(v3): home profile benchmark warm-up and janky-frame budget.
````

## V3.1h — Alpha 1 release

````
Do prompt V3.1h from product/PROMPTS-V3-PHASE0-1.md.

Compare after (rule 10): a final side-by-side of every Home frame in the Frame map; list what still differs.

0. Carry-over from V3.1f: "Remind me tonight" on the missed-payment card schedules its notification
   at 9 PM today (21:00), not 20:00. The prototype says 9 PM and Saba confirmed it. Change it in one
   constant, update the notification copy test and any golden or test that names the time, and list
   what changed. Make this its own commit first: fix(v3): remind me tonight at 9 PM. The release
   commit comes after it.
1. Finish the 3.0.0-alpha.1 changelog entry (Outcome and Under the Hood), including: schema v13,
   the v3Shell flag, light-only, device-local photos, the contrast substitution table.
2. product/: record the decisions of 24 Nov 2026 listed at the top of the prompt doc.
3. A rollout note in product/ for Saba: take Back up now on both phones, adb install -r (never
   uninstall), turn on "Try the new Cove", what is new and what still looks v2, how to turn it off.
4. Build the release APK and the commands to install it, but do not install.
5. Report the numbers: files added, tests added, goldens added, check.sh result, Home frame times.
tool/check.sh exit 0. Commit: release: v3-alpha.1.
````

## What comes next
Phase 2: Add flows, Spends, budgets (about 12 prompts). It starts after you have lived with alpha.1 on both phones for a day or two.
