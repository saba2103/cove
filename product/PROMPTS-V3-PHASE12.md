# Cove v3 — Phase 12 (3.1, Home first): prompts for Antigravity

*6 Dec 2026.* First phase of Cove 3.1. Design source: Figma file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove 5 Dec" (`688:11175`). Change log with the specs: `docs/cove-v2-handoff/06-changes-after-handoff/cove-v2-changes-after-handoff.md` (entries 01, 02, 04, 06, 07, 10, 18, 19, 35 are this phase). Plan and decisions: `claude/cove-v3-next-update-plan.md` (in the Cove project).

**Read first, every prompt.** Rules 1 to 11, "Reference values read from Figma", the decisions list and the "Version" section at the top of `product/PROMPTS-V3-PHASE0-1.md` apply to every prompt here, unchanged, with one exception: the Version section's rule of 24 Nov ("beta.1 at Phase 9, 3.0.0 when everything is done") is **superseded** by "Version labels" below. That includes: light only, "home" and never "The Nest", the banned words (overdue, kept except the exact allowed string "Every habit kept.", fixed costs, went out, came in), Space Mono Cove for numbers, the short-form amount rules, the five states per page, toasts with Undo, the privacy rules, and never applying a migration to the live Supabase project. Never push, merge, tag, force-push, deploy or install anything.

**Never invent copy.** Every word on screen comes from a frame or from the change log. Where a state has no frame and no words, build it with the nearest words the app already uses, mark it `PROPOSED`, and flag it in the report.

**Screens with no design (Saba's standing request, 3 Dec 2026).** Any screen, sheet, state, confirmation, empty state, toast or wording that you build without a Figma frame must be flagged for his review, every time. Put a `// NO-FRAME: <name>` comment at the widget, add a "Built without a design" section to the prompt's report (name, where it opens, what it was built from, what to check), and the release prompt collects them into `build/reports/V3.12_unframed.md` and copies them into `review/unframed-screens/phase12/`. A NO-FRAME screen missing from a report is a bug.

**Where the frames and the prototype are.** The 5 Dec design is a different file page and a newer prototype than the one in `docs/figma-v3/` (that folder holds the 486:… frames of the old page). For this phase:
- Live frames: Figma MCP, file `mElI3UntWaY9jLoFjymoA8`, node ids in the "Frame map" at the bottom of this doc (the `692:…` ids). The change log quotes ids from Ancy's own file (for example `783:6571`, `883:9938`); they do not exist in Saba's file, so match by **frame name**.
- Exported frames for this phase, if present: `docs/figma-v3/5dec/` (PNG, 1x, 393 wide, file name = node id with `-` for `:`, then the frame name). Use them when the MCP is not connected.
- Prototype of 5 Dec: `docs/cove-v2-handoff/03-prototype/index.html` (open it, pick the state in Scenarios, the flow under Try). Its source has the exact numbers and motion: `src/logo.js`, `src/wave4.js` (Day one steps), `src/wave5.js` (Welcome wheel), `src/wave6.js` (widgets, missed stack), `src/wave7.js` (Day one page), `src/charts.js` (Spent), `src/home.js`, `src/boot.js`. **Step 0 of every prompt:** if `docs/cove-v2-handoff/06-changes-after-handoff/` or `src/logo.js` is missing, stop and say "the 5 Dec handoff pack is not in docs/cove-v2-handoff". Do not build from memory.

## Version labels (Saba, 6 Dec 2026; supersedes the 24 Nov rule)
Scheme `MAJOR.MINOR.PATCH[-stage.N]+BUILD`. **alpha** = builds only Saba and Ancy run, every internal build until launch. **beta** starts when the app launches to other people; the first public build is `1.0.0-beta.1`. **No suffix** = stable, later. The current `3.0.0+14` becomes `3.0.0-alpha.9+14` (display `v3-alpha.9`). 3.1 builds are `3.1.0-alpha.N`; large screens (3.2) are `3.2.0-alpha.N`. The earlier `3.0.0-beta.1` to `beta.3` labels were internal builds; they stay in history. Phase 12 ends as `3.1.0-alpha.1+15` (display `v3.1-alpha.1`).

## Decisions for this phase
Decided by Saba on 5 and 6 Dec 2026:
- 3.1 starts with **Home** (this phase), then shared basics, sheets and pickers, who pays, money, time, file sync, documents and the rest, joining and the release of 3.1.
- **Hide the dot indicator in the Home photo carousel** (S1). Swipe, auto play and tap-to-gallery stay.
- The logo is the new loop (04, 07, 10): true circles, the wider cut, white on burnt at launch, ink in the app. Launch motion is **A, draw the loop** (decided). Motion B is not built.
- Welcome is the money, loans and time wheel (02).
- Day one is steps as lines with one clear first step (06, 35), for every tab, because it is one shared component.
- Four more widgets: Mood, Documents, Routines, Free together (18). Missed payments become a stack (19). A Spent widget over budget reads as an error (01).
- Not in this phase: the one orange +, the nav changes beyond the Home tab icon (Phase 13); sign-up and the invite moving to sign-up (change 05, Phase 20); "Skip this month" on a bill (change 21, Phase 16); Mood shared by default (Phase 19).

**PROPOSED by Claude, built as written and flagged; Saba confirms or changes:**
1. The Home day-one "Invite <partner>" step stays, drawn as a line like the others, until Phase 20 moves the invite to sign-up (change 06). So Home day one has three steps, or four while no partner has joined.
2. The missed-payments stack ships with **Mark as paid** and "open the bill where it lives". The bill's **Skip this month** arrives with Phase 16 (change 21). The EMI card keeps Mark it paid and Remind me tonight, and a saving card keeps what it has today.
3. Welcome gets the new look and words, but its buttons keep today's wiring: **Start** opens the create-home flow, **I have an invite** opens the join page. The change-02 wiring ("Start opens Home's day one") needs sign-up (Phase 20).
4. The shared day-one body is restyled for every tab now, so no tab looks half-new. Each tab keeps its own steps and words, except Home's (three steps, "Set a monthly budget"), Income (no partner step) and Mood's first step (35).

## What Phase 12 builds
1. The version label, the new token and icons (V3.12a).
2. No dots on the Home carousel (V3.12b).
3. The loop logo, the app icon, Saba ∞ Ancy in the header and the loop on the Home tab (V3.12c).
4. Launch on burnt, draw the loop (V3.12d), and the flight into Home (V3.12e).
5. A Spent widget over budget as an error (V3.12f).
6. The Welcome wheel (V3.12g).
7. Day one: steps as lines, one clear first step (V3.12h).
8. Four more widgets (V3.12i, V3.12j).
9. Missed payments as a stack (V3.12k).
10. Hardening and the release `3.1.0-alpha.1` (V3.12l, V3.12m).

## What exists today (read before you plan)
- Version `3.0.0+14`, schema v22, HEAD `1df0810d` "release: v3.0.0" on `main`. `kCoveCurrentAppVersion = '3.0.0'` in `lib/features/changelog/changelog_models.dart`; `tool/check_version.dart` checks pubspec, that constant and the About text (`lib/features/home/about_cove_screen.dart`) together, and already turns `3.0.0-beta.3` into `v3-beta.3`.
- Home: `lib/v3/home/v3_home.dart` (the header `_V3HomeHeaderBar`: avatar stack, upper-case names from `header.namesLabel`, settings gear; no bell), `v3_home_grid.dart`, `home_widget_registry.dart` (`HomeWidgetKind`: spent, bills, nextPlan, habit, todo, bigDays, goal, loanFree, savings, moneyLeft, photo; `notInAddAWidget`; `defaultOrder`), `v3_home_edit_sheets.dart` (Edit Home, Add a widget), `v3_home_layout_controller.dart`, `v3_home_state_card.dart` and `widgets/missed_payment_card.dart` (the missed card), `widgets/spent_widget.dart` (draws `data.isOverBudget` as a burnt number and a full block), `widgets/photo_widget.dart` and `photo_carousel.dart` (carousel with dots, V3.11e), `widgets/home_day_one_body.dart`.
- Day one: one shared body, `lib/v3/widgets/v3_day_one.dart` (`V3DayOneBody`, `V3DayOneStep`: icon, title, subtitle, onTap), used by Home, Money, Income, Spends, Bills, Loans, Savings, Time, Routines, Habits, To-do, Mood, Documents and Accounts.
- Nav: `lib/v3/shell/v3_nav.dart` (`V3NavPlace.home` uses `V3IconKey.home`, `assets/v3/icons/home.svg`), `v3_nav_host.dart`.
- Launch: `lib/main.dart` and `lib/features/auth/auth_gate.dart` show the v2 `CoveSplashScreen` (`lib/core/widgets/cove_splash_screen.dart`). The v3 flag is `lib/v3/shell/v3_shell_flag.dart`.
- Welcome: `lib/v3/joining/v3_welcome_screen.dart` ("Welcome to Cove", "Start our home", "I have an invite", plus Restore from backup and Sign out below). Layout helper `v3_join_layout.dart`.
- Free together already has logic: `lib/v3/home/home_headline.dart` (`kFreeTogetherDayStartMinutes`, `kFreeTogetherDayEndMinutes`, `kFreeTogetherMinWindowMinutes`, `FreeWindow`).
- Icons: `assets/v3/icons/` (secondary SVGs) and `assets/v3/icons_primary/` (primary PNGs).

---

## V3.12a — Version label, one token, three icons

````
Do prompt V3.12a from product/PROMPTS-V3-PHASE12.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

No Figma look-up needed for the label. Step 0 (see "Where the frames and the prototype are"): the 5 Dec pack must be in docs/cove-v2-handoff; if not, stop. Read first: pubspec.yaml, tool/check_version.dart, lib/features/changelog/changelog_models.dart and the changelog entries, lib/features/home/about_cove_screen.dart, the "Version" section of product/PROMPTS-V3-PHASE0-1.md, product/versioning_and_git_strategy.md, product/ROLLOUT_V3_0_0.md, lib/v3/theme/v3_tokens.dart and its twin token files (tool/check.sh lists the pair that must stay in sync), the contrast test, and docs/cove-v2-handoff/06-changes-after-handoff/cove-v2-changes-after-handoff.md entry 01 ("New token", "New icon").

1. Relabel the current build. Version `3.0.0-alpha.9+14` in pubspec.yaml, `kCoveCurrentAppVersion = '3.0.0-alpha.9'`, and the About display `v3-alpha.9 (14)` (whatever string tool/check_version.dart expects), all together. The build number stays 14: this is a label change, not a new build. Rename the "Cove 3.0.0" changelog entry to match the new constant (find how entries are keyed); do not change what it says. Do not create or delete any git tag (the wrong v3.0.0 tag was already deleted by Saba on 6 Dec).
2. Teach the version check the scheme. Pull the display rule out of tool/check_version.dart into a function and test it: `3.0.0-alpha.9` -> `v3-alpha.9`, `3.1.0-alpha.1` -> `v3.1-alpha.1`, `3.2.0-alpha.3` -> `v3.2-alpha.3`, `3.0.0-beta.3` -> `v3-beta.3` (history), `1.0.0-beta.1` -> `v1-beta.1`, `1.0.0` -> `v1`, `3.0.0` -> `v3`. Add a short comment at the top of the file with the scheme. The check must still fail when pubspec, the constant and the About text disagree.
3. Supersede the old rule in writing. In the Version section of product/PROMPTS-V3-PHASE0-1.md add, above the 24 Nov text, a short note: "Superseded 6 Dec 2026 by 'Version labels' in product/PROMPTS-V3-PHASE12.md: alpha until launch, 3.1 builds are 3.1.0-alpha.N, the first public build is 1.0.0-beta.1." Do not rewrite the old text. Add one line at the top of product/ROLLOUT_V3_0_0.md saying the build it describes is now labelled 3.0.0-alpha.9 and that its tag step was withdrawn (no v3.0.0 tag exists).
4. One token. `spend/over-text` = #A8322F (CSS `--over-t`, tokens.json `color.overText`), used for text in an error state, 6.6:1 on white. Add it to both token files together and to the contrast test (6.6:1 on white at small sizes). `spend/over` #D44C4C already exists; add a test or a comment-backed guard that it is never used as small text (it is 4.3:1; outline and lines only).
5. Three icons from the 5 Dec pack, into assets/v3/icons/ in the naming the folder already uses, registered in V3IconKey and V3Icons with the same default colour rules as their neighbours: `warning` (a 24-grid circle with "!", 1.5 stroke; source docs/cove-v2-handoff/06-changes-after-handoff/01-spent-over-budget/warning.svg and the pack's icons-secondary-svg), `check` (compare with the existing check.svg: if the new one is the same drawing keep the existing one and say so; if it differs, replace it and update every golden that shows it), and `arrow` (the new Welcome arrow, `icon2/arrow`; find it in the pack's icons-secondary-svg and in Figma by name). If an icon is not in the pack, say so and stop for that icon.
6. Tests: the version function table above; check_version passes and fails correctly; the new token in both files and in the contrast test; each new icon draws at 16, 20 and 24 and takes the default colour; goldens that show the check icon updated and listed.
Compare after (rule 10): nothing visible changes except a check icon if it was replaced.
tool/check.sh exit 0. Commit: chore(v3): label 3.0.0-alpha.9, the alpha display rule, spend/over-text and three icons.
````

## V3.12b — No dots on the Home carousel

````
Do prompt V3.12b from product/PROMPTS-V3-PHASE12.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): the Home frame "Cove · Home" (692:12683) and the photo widget in it; the carousel you built in V3.11e (build/reports/V3.11e.md, build/compare/V3.11e). Read first: lib/v3/home/widgets/photo_widget.dart, photo_carousel.dart, lib/v3/home/v3_home_photos_page.dart, product/HOME_PHOTOS_V3.md, the carousel tests and goldens.

Change (Saba, 6 Dec, "hide the dot indicator in the carousel in Home"): the small page dots on the Home photo carousel go. Nothing else about the carousel changes.
1. Remove the dots from the Home carousel. Keep: the slide every 5 seconds with the 400 ms slide, swipe left and right, pause on touch and for 8 seconds after a swipe, no auto-advance with Reduce Motion or when Home is not visible or the app is in the background, tap opens the gallery, and one photo = no movement.
2. Keep the screen reader position ("Photo 2 of 5") and the swipe actions, so the position is still available without the dots. Check it with a semantics test.
3. With Reduce Motion on the carousel is swipe only. Before, the dots told you there was more; now nothing does. Do not add a replacement cue. Say in the report that with 12 photos there is no visible position cue, so Saba knows.
4. The gallery page and the viewer are not touched.
5. Update product/HOME_PHOTOS_V3.md (the dots paragraph), the V3.11e "NO-FRAME: dots" flag (find the comment; remove it with the dots), and every golden and test that mentions the dots.
6. Tests: no dots at 2, 5 and 12 photos; swipe, auto play, pause rules and tap-to-gallery still pass; semantics still say "Photo n of m". Goldens: Home with 1, 3 and 12 photos at 393 and 320 wide.
Compare after (rule 10): Home against its frame.
tool/check.sh exit 0. Commit: feat(v3): the Home carousel has no dots.
````

## V3.12c — The loop: logo, app icon, Saba ∞ Ancy, the Home tab

````
Do prompt V3.12c from product/PROMPTS-V3-PHASE12.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): in Figma (file mElI3UntWaY9jLoFjymoA8): "Logo/B · lockup" 692:47342 and the "Logo" frames 692:47341 and 692:47639; "Cove · Home" 692:12683 and its "Names" row 692:12689; "Cove · Home · Day one (Mon 1 Jun)" 692:48018 (a single name); the "Nav" component sets (for example 692:12759: Home selected and not selected, and the other places); the app icons in the logo section. Also the exported PNGs if present, and docs/cove-v2-handoff/06-changes-after-handoff/04-logo/ (cove-lockup.svg, cove-mark.svg, cove-app-icon.svg) and 07-loop-in-app/home-header-and-nav.png. Read first: entries 04 and 07 of the change log; the prototype's src/logo.js (LOGO.lock, LOGO.mark(w, t), LOGO.iconSVG), home.js and boot.js (names row, nav mark); lib/v3/home/v3_home.dart (_V3HomeHeaderBar, v3HomeHeaderProvider, namesLabel, V3AvatarStack), every other place the same names row is drawn (grep namesLabel and the Today header in lib/v3/home/home_today.dart), lib/v3/shell/v3_nav.dart and v3_nav_host.dart (how the Home icon is drawn in the pill), lib/v3/widgets/v3_icons.dart, how the app icon and notification icon are declared (android/app/src/main/AndroidManifest.xml, res/mipmap-*, drawable, web/icons, web/favicon.png, web/manifest.json). Say in 10 to 14 lines what you found and your plan before writing code.

Why (Ancy, 28 Nov): the logo is one loop where the c and o join, on true circles. It replaces the "&" between the names, it is the Home tab icon, it is the launch and the app icon.

1. A shared logo widget, `CoveLogo` (new file under lib/v3/brand/ or lib/v3/widgets/): `CoveLogo.lockup(height, color)` and `CoveLogo.mark(width, color, outline)`. Draw it as vector paths from the 5 Dec SVGs (the wider cut at plus and minus 15.5 degrees, gap 11.9 units; read the numbers from the SVG and from src/logo.js, do not redraw from the screenshots). Construction for your checks: the c and o are true circles, centre-line radius 23.64, one even stroke of 7.24 (outer 54.52), centres 54.83 apart; one S-curve link tangent to both; both ends cut at 60 degrees so the mark is point-symmetric; lockup 206.17 x 54.52, mark 109.35 x 54.52; colour ink #111111 on light, white on burnt #B3430F and on ink. Expose the geometry as a small value class (the c, o, link and v and e paths, the circle centres and radii, the cut angles, the v and e offsets) because V3.12d draws the launch pen along the same centre line.
2. Saba ∞ Ancy. On Home, and wherever the same names row is drawn (list them): between the two names the loop in ink, at cap height (0.72 em), thickened by an outside stroke of 0.017 x font size so its weight matches the letters. Replace whatever sits between the names today (the "&" or a separator). One member only (day one): the name alone, no loop. The row keeps the avatar stack, the settings gear and the existing screen reader label (it reads "Saba and Ancy", never "infinity"; the loop is excluded from semantics). Names that do not fit shorten as they do today.
3. The bell. The 5 Dec Home frame shows a bell with an orange dot beside the gear. It is not part of this phase's changes and Home has no bell today. Do not build it. Say in the report what the frame shows and where the dot would come from, so Saba can ask Ancy.
4. The Home tab. In the bottom bar the Home place draws the loop instead of the house: 21 wide, with a 0.22 outside stroke, in all four nav states (Home selected, and Home not selected while Money, Time or More is). Keep the label "Home", the pill, the indicator, tap targets and the one-bar guard. Only the nav uses the loop; V3IconKey.home stays for the other places that use a house (for example the profile page). Compact icon-only mode shows the loop alone.
5. The app icon: a white loop on burnt #B3430F, the loop 70 percent of the icon's width, centred, drawn from cove-app-icon.svg. Android adaptive icon (background burnt, foreground the white loop inside the safe zone), the legacy mipmaps, a themed monochrome layer (PROPOSED: the loop; flag it), and the web favicon and manifest icons. The notification small icon (white on transparent) is the loop if the app declares its own; if it uses the launcher icon today, say what you did. Generate the PNGs from the SVG with whatever tool is installed (rsvg-convert, inkscape, or a Flutter test canvas), commit the script as tool/gen_app_icon.* and the generated files, and say how to re-run it. App names under the icon and in notifications stay as type ("Cove"). Do not touch iOS if no iOS target exists; say what the same would take.
6. Tests: CoveLogo geometry (circles are circles: width equals height ratio within 0.1 percent of the SVG, both cut ends at the same distance from the link, point-symmetric); the mark at 17 px keeps the cut open (the cut region has background pixels in a render at 17 px); the names row with two members and one, at 320 and 393 wide, at 200 percent text; the nav Home loop in all four states; the screen reader label has no "infinity"; the icon files exist at every density and match the SVG within a tolerance. Goldens: lockup at 44 high and 223 wide; mark at 21 wide with the 0.22 outline in ink and in white on the selected pill; Home header; nav four states; app icon at 120, 40 and 24.
Compare after (rule 10): Home header and nav against 692:12683, the Names row and the Nav sets; the app icon against the logo section.
tool/check.sh exit 0. Commit: feat(v3): the loop logo, Saba and Ancy header, the Home tab and the app icon.
````

## V3.12d — Launch on burnt: draw the loop

````
Do prompt V3.12d from product/PROMPTS-V3-PHASE12.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): Figma "Cove · First open · Launch" 692:47771 (white lockup on burnt, 223 wide, centred); the exported PNG; the prototype (docs/cove-v2-handoff/03-prototype, Try › Open Cove: the logo plays) and its src/logo.js, the DRAW motion (`T` 1400) and `render(t)`: port its numbers, do not re-derive them. Read first: entries 04 ("Launch motion A") and 07 ("Launch on burnt") of the change log, the V3.12c report (CoveLogo and its geometry), lib/main.dart (the 'splash' route and how the app starts), lib/features/auth/auth_gate.dart, lib/core/widgets/cove_splash_screen.dart (the v2 splash, which must not change with the v3 flag off), lib/v3/shell/v3_shell_flag.dart, android/app/src/main/res/ (launch background and styles), the shared Reduce Motion helper. Say in 10 to 14 lines how the app starts today, where the launch screen goes, and your plan, before writing code.

Why (Ancy, 28 Nov; decided by Saba: motion A): Cove opens with the logo drawing itself, once.

1. With the v3 flag on, a cold open shows a full-screen launch page: burnt #B3430F, the white lockup 223 wide, centred. With the flag off the v2 splash is untouched.
2. Motion A, "draw the loop", 1.4 s, plays once on a cold open:
   - 0 to 0.95 s: one line draws the mark: in at the c's cut, round the c, across the link, round the o, out at the o's cut. One continuous speed along the whole path, cubic-bezier(.4,0,.2,1). The front is a hard, square edge.
   - 0.70 to 1.20 s: the v slides 62 to the right, out from behind the o, cubic-bezier(.22,1,.36,1).
   - 0.79 to 1.36 s: the e slides 112 to the right, out from behind the o and then the v, same curve.
   - 1.40 s: the lockup rests.
   - How it is built: the pen is a 10.24 wide butt-capped stroke on the logo's centre line, used as a mask over the logo art, so every frame is the real logo (cuts and link included) and the last frame matches the still lockup pixel for pixel. The v and e hide behind the o (its disc plus 1.8, everything left of its centre, and the strip under its lower half), and the e also behind the v's right edge, so they appear from behind and never fade. No fades on the logo; one colour (white on burnt). A saveLayer with a dstIn pen mask is fine if the frame times are fine; any approach that is pixel-equal is.
3. After the lockup rests it holds for 0.36 s. In this prompt the screen then fades to the app over 0.38 s so it works on its own; V3.12e replaces that fade with the flight into Home. Make the hand-off a clear seam (a callback or a small interface) so V3.12e plugs in without rewriting this.
4. It never makes the app slower: the launch runs while the app starts. If the app is ready early, the launch still finishes its motion; if the app is late, the finished lockup holds with no spinner. Say how long a cold open takes before and after on the desktop or emulator figure, labelled as such.
5. Cold open only: never on return from the background, never when the Navigator rebuilds, never twice in one process. Not in tests unless a test turns it on.
6. Reduce Motion: the still lockup on burnt, the same hold, then the fade. TalkBack reads "Cove" once.
7. Android's own start screen: set the launch window background to burnt so there is no white flash before the first frame (windowBackground and, for Android 12 and later, the splash screen background colour and a plain mark icon), say what you set and why, and what you could not check without a device.
8. Web: the same launch plays (PROPOSED; flag it, the web build is polished in 3.2). Motion B (time and money) is not built.
9. Tests, with a fake clock: frames at 0.2, 0.5, 0.95, 1.1 and 1.4 s; the last frame equals the still lockup with zero pixel difference; the v and e draw no pixel outside the o's cover before they have cleared it; one continuous pen speed (the drawn length is proportional to eased time); reduce motion; not on resume; once per process; flag off leaves the v2 splash. Goldens: those frames at 393 wide.
Compare after (rule 10): the final frame against 692:47771.
tool/check.sh exit 0. Commit: feat(v3): launch on burnt, the logo draws itself once.
````

## V3.12e — Launch to Home: the loop lands in Saba ∞ Ancy, the page rises in

````
Do prompt V3.12e from product/PROMPTS-V3-PHASE12.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): the prototype's Try › Open Cove (cold open to Home) and src/logo.js `handoff()`, home.js (the names wrapped in `.hm-n`); the exported frames docs/cove-v2-handoff/06-changes-after-handoff/10-launch-to-home/launch-to-home-frames.png and launch-to-home.mp4; Figma "Cove · First open · Launch" 692:47771 and "Cove · Home" 692:12683 (the header loop is where the flying loop lands). Read first: entry 10 of the change log, the V3.12c and V3.12d reports, lib/v3/home/v3_home.dart, v3_home_grid.dart, the nav (v3_nav.dart) and the hand-off seam from V3.12d. Say in 10 to 14 lines your plan (how the header loop's position is found, how the widgets and nav are held back) before writing code.

Why (Ancy, 28 Nov): the cut from launch to Home was not seamless. The loop moves up into Saba ∞ Ancy and every widget reveals upward, subtle and nice. Nothing plays backwards: the logo does not redo.

Timeline, from the end of motion A plus the 0.36 s hold (this replaces the 0.38 s fade from V3.12d):
- 0 to 0.76 s: the whole lockup lifts off. The loop flies to its place between Saba and Ancy and shrinks to it, ease cubic-bezier(.6,0,.2,1). The v and e fade out in the first 0.26 s as it rises.
- 0.14 to 0.56 s: the loop turns from white to ink and its outline grows to the header's weight (0.017 x font size).
- 0.10 to 0.60 s: the burnt screen fades away.
- 0.50 s on: the page rises in: each Home widget moves up 18 px and fades in over 0.64 s, cubic-bezier(.22,1,.36,1), 70 ms apart, top to bottom. Then the bottom bar rises 14 px.
- 0.76 s: the loop lands on the real one. Saba and Ancy slide 8 px out from it and fade in (0.46 s), then the photos and the settings gear.
1. Home is built under the launch while it plays (so the header loop can be measured), invisible and not tappable until the flight ends. The header's own loop is hidden until the flying one lands, then swapped, with no jump in size, weight, colour or position. Nothing sits under the loop while it flies.
2. Plays only after a cold open, once. A normal visit to Home never animates. If the first page is not Home (a notification or a link opened another page): the burnt fades and that page rises in, no flight. If there is no home yet (first open, Welcome): the burnt fades to Welcome (PROPOSED; flag it).
3. Reduce Motion: the still lockup, then a fade; the page is simply there. A screen reader user hears the page, not the animation, and focus lands on Home's first element when it is ready.
4. A widget that is still loading when it rises shows its normal loading state; the rise does not wait for data.
5. Tests, with a fake clock: at 0.76 s the flying loop's rect equals the header loop's rect within 0.5 px and the colour, size and weight match (compare the last flight frame with the real header: zero pixel difference in the loop region); nothing but the loop is drawn in the loop's path while it flies; widgets rise in order 70 ms apart, the bar after them; interaction is blocked until the end and works after; not on resume, not twice, not on a normal visit to Home; a non-Home first page and the Welcome case; reduce motion; text at 200 percent so the header loop moves and the flight still lands on it. Goldens: frames at 0, 0.3, 0.6 and 0.76 s and the settled Home, at 393 and 320 wide.
Compare after (rule 10): the frames against launch-to-home-frames.png and the final Home against 692:12683.
tool/check.sh exit 0. Commit: feat(v3): the launch lands in the Home header and the page rises in.
````

## V3.12f — A Spent widget over budget reads as an error

````
Do prompt V3.12f from product/PROMPTS-V3-PHASE12.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): Figma "Widget/Spent" 692:12702 on "Cove · Home" 692:12683, the Edit Home and Add a widget frames (692:12819, 692:12858), and the Spent widget's two states by name (a component set "Widget/Spent" with State=On budget and State=Over budget; if the Over budget state is not on the 5 Dec page, find it by name in the file through the MCP, and if it is not there use the change log and the prototype); the exported PNGs; docs/cove-v2-handoff/06-changes-after-handoff/01-spent-over-budget/ (after-over-budget.png, after-far-over-budget.png, after-on-budget.png, before-on-budget.png, state-over-home.png). Read first: entry 01 of the change log (every number below is from it), the prototype's src/charts.js `spentDial()` and style.css `.sph`, lib/v3/home/widgets/spent_widget.dart, the Spent data (where `isOverBudget` comes from), lib/v3/charts/ (the budget track), the V3.12a report (the `spend/over-text` token and the warning icon).

Why (Ancy, 27 Nov): "If it exceeds the budget it should feel like an error." Today the widget shows a full block and a burnt number, which looks almost like being on budget.

When it shows: this month's day-to-day spends are more than the month's budget. Bills and EMIs do not count, the same as the Spends page. It goes back to normal when a new budget month starts (use the same boundary the widget uses today; say what it is). Being ahead of pace without being over keeps today's look: only the number in burnt.
1. First confirm that `isOverBudget` means exactly "day-to-day spends > budget, bills and EMIs excluded". If it differs, say how, and align it with the Spends page; the two must agree.
2. Over budget draws:
   - Card: white, a 1.5 px outline inside in `spend/over` (#D44C4C), no fill. Draw it inside so the card does not grow.
   - Picture: the block is now everything spent. Lines up to the budget stay grey; the lines after it are red (`spend/over`, 1.5 px, the same 4 px pitch). No tick: the colour change marks where the budget ended. Grey width = block width x budget / spent, red fills the rest. Check: 52,340 on 50,000 over a 155 px block = 148 px grey, the last 7 px red; twice the budget = half the block red.
   - Label row: the warning icon plus SPENT, in `spend/over-text`. Text stays 12 px.
   - Budget text, top right: "₹2.3K over" in `spend/over-text`, no chip, right-aligned in a fixed box pinned to the block's right edge. It never overlaps SPENT, even at "₹47.3K over" on the 171 px card. Amounts follow the short-form rules.
   - Number: what was spent, in ink (kept black so the card is not too red).
   - Screen reader: "Spent ₹52.3K, ₹2.3K over the budget".
3. On budget (unchanged): white card, no outline, grey block with grey lines for the share spent; "of ₹50K" in graphite with **no chip** (the mist chip was removed on 27 Nov, in both states); ahead of pace: the number in burnt, nothing else.
4. The same widget draws in Home, Edit Home and Add a widget; it must look right in all three from one implementation. The Spends page's own over-budget card is not changed here.
5. Today's code makes the number burnt when over budget. After this prompt: over = ink, ahead of pace = burnt. List where the old rule was used.
6. Tests: under budget (identical pixels to today's golden), ahead of pace and under, over by a little (a thin red edge), over by a lot, exactly on budget (not over), the pixel maths above, the 1st of the month back to normal, the label never overlapping at "₹47.3K over" and "₹999K over", the semantics label, text at 200 percent on the 171 px card. Goldens at 171 wide: on budget, ahead of pace, over by a little, over by a lot; Home, Edit Home and Add a widget with the over state at 393 and 320.
Compare after (rule 10): each state against the change-log images and the frames.
tool/check.sh exit 0. Commit: feat(v3): a Spent widget over budget reads as an error.
````

## V3.12g — Welcome: money, loans and time on a wheel

````
Do prompt V3.12g from product/PROMPTS-V3-PHASE12.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): Figma "Cove · First open · Welcome 1" 692:47637, "Welcome 2" 692:47678, "Welcome 3" 692:47720; the exported PNGs; docs/cove-v2-handoff/06-changes-after-handoff/02-welcome/ (welcome-1/2/3.png); the prototype (Scenarios › Day one, or Try › Open Cove for the first time) and src/wave5.js (`FEATS`, `featStyle()` the circle maths, `ACT.featGo`) and style.css `.wel*`. Read first: entry 02 of the change log including "Positioning", lib/v3/joining/v3_welcome_screen.dart, v3_join_layout.dart, v3_join_screen.dart, the V3.12a and V3.12c reports (arrow icon, CoveLogo), the primary icons (assets/v3/icons_primary: find money, loan and plan; the frames call them icon1/spend, icon1/loan, icon1/plan), the Reduce Motion helper. Say in 10 to 14 lines your plan, and how you will keep Restore from backup and Sign out, before writing code.

Why (Ancy, 27 Nov): the old Welcome did not say what Cove is. Cove is a shared diary for a couple. The first screen says that, then shows what it is for, money, loans and time, one at a time.

Layout (393 wide; no bottom bar on this screen):
- Top, all centred: "Welcome to" (20 SemiBold, graphite), the Cove lockup (CoveLogo, 44 high), then "A shared diary for the two of you." (17 Medium, graphite).
- The wheel: three features as white icon tiles on a circular path. The one in focus is 96 x 96 (radius 19), sharp, at the top, its primary icon at 56, with a 0.6 px #C9561F edge drawn inside. The others sit lower on the circle, smaller (80 percent, then 70), tilted along the curve (10 degrees per step), blurred (2.5 px, then 4 px) and lighter (85 percent, then 60). Only the two nearest show on each side. Circle radius 380, 17 degrees between tiles; tile centre = (sin(theta) x 380, (1 - cos(theta)) x 380) from the focus position, theta = steps x 17 degrees. Every tile keeps the same roundness: radius = 19.8 percent of its size. A tight warm glow sits right behind the focused tile: a 109 x 97 ellipse, #FF6924 at 22 percent, Figma layer blur 40 (blur sigma 20 in Flutter), centred on the tile. Spacing: 56 from the promise line to the wheel, 19 from the wheel to the feature title. The three features repeat around the circle so it loops for good; read how the prototype builds the ring (`WHEEL`) and match it.
- It moves by itself: every 2.6 s the wheel turns one step (0.7 s, cubic-bezier(.22,1,.36,1)). A swipe or a tap on a tile turns it too and restarts the timer. Under the wheel the focused feature's title (24 Bold) and one line (17 Medium, graphite, max 264 wide so it breaks into two even lines) cross-fade as it turns.
| Icon | Title | Line |
|---|---|---|
| spend | Money, made clear | Spends, bills and savings, seen by both of you. |
| loan | Loan-free, sooner | Watch every EMI shrink, and see the day you’re free. |
| plan | Time for each other | One shared calendar for plans, chores and habits. |
- Bottom: a burnt button "Start your shared diary"; a secondary "I have an invite"; and a 13 px graphite note on two lines: "Only you two see it." / "Cove never reads your bank, SMS or email."
1. Wiring (PROPOSED, flag it): the buttons keep today's wiring. "Start your shared diary" opens the create-home flow it opens today ("Start our home") and "I have an invite" opens the join page. Change 02 says Start opens Home's day one, which needs the new sign-up (Phase 20). Keep the keys (`v3_welcome_start`, `v3_welcome_invite`, and the others) so the existing tests keep their handles, and say what you renamed.
2. Restore from backup and Sign out stay reachable where they are today, in the place the layout leaves for them (NO-FRAME for their placement; flag it). They must not crowd the button, the note or the wheel at 320 x 568.
3. Motion rules: the timer pauses while the page is not visible, when the app is in the background, while a finger is on the wheel, and while a screen reader is on (a screen reader user turns the wheel by action). Reduce Motion: no automatic turning; swipe and tap still turn it, instantly with a cross-fade only.
4. Accessibility: the wheel is one adjustable control, "Money, made clear, 1 of 3", increment and decrement actions turn it; the tiles themselves are not separate stops; title and line are read as part of the control; the logo reads "Cove". Text at 200 percent on 320 x 568: nothing clipped, the page scrolls, the tiles never overlap the text.
5. The V3Art.welcome picture and any copy this replaces are removed from this screen; keep the art asset if another screen uses it (grep).
6. Tests: the circle maths at the five positions (focus, plus and minus one and two steps: position, size, tilt, blur, opacity); the timer with a fake clock (2.6 s, 0.7 s) and that it loops; swipe and tap turn and restart the timer; pauses (not visible, background, finger down, screen reader); reduce motion; semantics; the copy table exactly; the buttons' wiring; Restore and Sign out still reachable; 320 x 568 and 200 percent. Goldens: the three states at 393, and one at 320 x 568.
Compare after (rule 10): the three states against 692:47637, 692:47678 and 692:47720.
tool/check.sh exit 0. Commit: feat(v3): the Welcome wheel, money, loans and time.
````

## V3.12h — Day one: steps as lines, one clear first step

````
Do prompt V3.12h from product/PROMPTS-V3-PHASE12.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): Figma, section "2 · Day one, every tab" (692:47975), all 13 frames: Home 692:48018, Money 692:48081, Income 692:48135, Bills 692:48182, Loans 692:48240, Savings 692:48298, Time 692:48356, Routines 692:48410, Habits 692:48464, To-do 692:48518, Mood 692:48572, Documents 692:48626, Accounts and cards 692:48680; and Spends day one 692:18413. The exported PNGs; docs/cove-v2-handoff/06-changes-after-handoff/35-day-one-first-step/ (figma-day-one-every-tab.png, prototype-home.png, prototype-money.png, prototype-mood.png) and 06-day-one-lines/home-day-one.png; the prototype (Scenarios › Day one, every tab) with src/wave4.js (`D1`: every tab's steps and words) and src/wave7.js section 3 (`d1Page`). Read first: entries 06 and 35 of the change log, lib/v3/widgets/v3_day_one.dart (`V3DayOneBody`, `V3DayOneStep`), lib/v3/home/widgets/home_day_one_body.dart and how Home decides day one is over, each tab's day-one use (grep V3DayOneBody: Home, Money, Income, Spends, Bills, Loans, Savings, Time, Routines, Habits, To-do, Mood, Documents, Accounts), the Budget sheet (where Spends sets a monthly budget), the V3.12a report (check and arrow icons). Say in 12 to 16 lines your plan, and which tabs change words, before writing code.

Why (Ancy, 28 Nov and 4 Dec): the steps looked like buttons and did not match the style; and what the user should do was not clear. Now: one clear first step in a burnt button, the rest as lines.

Where the two entries differ, the frames and 35 (the later one) win: numbered rings and a chevron, not the 48 px illustration.
1. Restyle the shared body, once, for every tab. Under the headline and one line: a row with the caps label START HERE on the left and "Step 1 of 3" on the right (digits in Space Mono Cove); the first step as a full-width burnt button with the step's title as its label; its one line under it (graphite, Medium 14). Then the caps label THEN and the remaining steps as lines: a 1 px ink rule on top, a hairline (`line`) between rows and under the last; no cards, no fills. Each row: a numbered ring on the left (1 px `line` ring, the step number in mono), the title (Urbanist SemiBold 17), one line (Medium 14, graphite), a chevron on the right. A done step shows a green check in its ring (the check icon) and "Done"; the burnt button moves to the next step. If every step is done and the page is still on day one, show an "All set" label and a burnt button to the page (as the prototype's d1open does); report whether that state can happen on each tab given its exit rule. Keep the tab's illustration and headline as the page has them. Keep each tab's note ("You add everything yourself. Cove never reads your bank, SMS or email." on Home). Keep existing widget keys and add keys for the new parts; `V3DayOneStep.icon` becomes optional or unused, say which.
2. Home steps (copy from the frame and wave4.js `D1.home`): "Add your income" (Salary or freelance. Cove plans around it.), "Set a monthly budget" (new; Cove turns it into a daily amount.; it opens the Budget sheet that Spends uses; done when a budget exists), "Add your first plan" (Dinner, a call, a trip.). The Invite step stays as a line (PROPOSED 1: "Invite <partner>", only while no partner has joined, calling the same `openV3PairingInvite`; flag it; Phase 20 removes it). Today Home hides a step once it is done; now a done step shows as done until Home leaves day one. Keep Home's exit rule (read it and say it) and its illustration and headline "Welcome home, <name>." over "Let’s set up money first.". The line "Three steps, in any order." follows the real number of steps; if no frame has words for four steps, use the nearest and flag it.
3. Income: two steps and no "Ancy adds hers" step (06). Spends: the same rows as the others. Mood: the first step is "Add today's mood" and opens the mood sheet (35). Every other tab keeps its own steps, words and wiring; only the look changes. List every tab and whether its words changed.
4. Accessibility: the button and the rows are real buttons with names ("Step 2 of 3, Set a monthly budget, Cove turns it into a daily amount"); done steps are announced as done; order follows the page; text at 200 percent on 320 x 568 (nothing clipped, the first button stays reachable); tap targets 44 x 44; no colour-only meaning (a done step has a check and a word).
5. Tests: the body with 1, 2, 3 and 4 steps and with some done; the button moves to the next step; every tab's page builds on the new body and its steps still call their sheets and pages; Home's three steps and the invite step rule; the Budget step opens the sheet and becomes done when a budget exists; Income has no partner step; Mood's first step; grep test that no banned word appears; the exit rules unchanged. Goldens: update every day-one golden (list them) at 393, plus Home at 320 x 568 and at 200 percent.
Compare after (rule 10): all 13 frames and Spends day one, side by side; list what still differs.
tool/check.sh exit 0. Commit: feat(v3): day one as lines with one clear first step.
````

## V3.12i — Four more widgets (1 of 2): the registry, Add a widget, Mood and Documents

````
Do prompt V3.12i from product/PROMPTS-V3-PHASE12.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): Figma "Widget/Mood" 692:12910, "Widget/Documents" 692:12911, "Widget/Routines" 692:12912, "Widget/Free together" 692:12913, "Cove · Home · Add a widget" 692:12858 and "Cove · Home · Edit" 692:12819; the exported PNGs; docs/cove-v2-handoff/06-changes-after-handoff/18-more-widgets/ (figma-add-a-widget.png, prototype-add-a-widget.png); the prototype's src/wave6.js (`moodWidget()`, `docsWidget()`, `routinesWidget()`, `freeWidget()`, `W_NAMES`, `W_ALL`) and style.css `.md-*`, `.rt-who`. Read first: entry 18 of the change log, lib/v3/home/home_widget_registry.dart (kinds, sizes, defaultOrder, notInAddAWidget), v3_home_grid.dart, v3_home_edit_sheets.dart (Add a widget), v3_home_layout_controller.dart (how a layout is stored, whether it syncs, what an unknown kind does), product/HOME_LAYOUTS_V3.md, an existing small widget with the same build (widgets/big_days_widget.dart), lib/v3/widgets/v3_widget_card.dart, the Mood page and its data (lib/v3/more/mood/: today's mood, the colours, the per-day sharing rule), the Documents data (lib/v3/documents/: papers, due dates, renewal words). Say in 12 to 16 lines your plan before writing code.

Why (Ancy, 4 Dec): more widgets people can add. All four are small (171 x 164), the same build as Big days: title (16 SemiBold), one line (12 Medium), one big thing, a caps label, an icon or photo top right. Each opens its page. They are not on Home by default; they are added from Add a widget.

Part 1 — the registry and the Add a widget sheet.
1. `HomeWidgetKind` gains `mood`, `documents`, `routines` and `freeTogether`, each a small widget with the spec the registry uses for Big days. They are not in `defaultOrder`. A saved layout that holds an unknown kind (an older build reading a newer layout, if layouts ever sync) must not crash and must not lose the other widgets; test it and say what happens.
2. Add a widget lists them two to a row with a gap of 11, Money left last, as in the frame. The old note "More come with Routines, Mood and Documents." is gone. Adding one puts it on Home and Edit Home treats it like the others (move, remove, the badge). Removing it puts it back in the sheet.
3. Each widget opens its page on tap: Mood, Documents, Routines (V3.12j), Time (V3.12j).
4. Each new widget gets a loading, an empty and a no-data state. Where no frame or word exists, use the nearest words the app uses, mark PROPOSED and flag it (NO-FRAME).

Part 2 — Mood.
5. Line: "How was today?" in burnt until you check in, then "Today". Big thing: two faces, 40 px: yours and your partner's, each with a photo (18 px). Not yet = a dashed `ghost` ring; set = the mood colour with a white face. Label (caps): "ANCY: GOOD", or "YOU GOOD · ANCY GOOD" when both are set (use the partner's name; the mood words come from the Mood page). Tap opens Mood.
6. Sharing: today the partner's mood is shown only when she has shared it for that day. Her face follows that rule: shared = her mood; not shared or not yet = the dashed ring. Do not change the sharing rule (Phase 19 makes sharing the default). Where the label has nothing to say (neither set), use the nearest words in the frame and flag them.

Part 3 — Documents.
7. Line: "2 due soon · in 32 days" (the count of papers due soon and the days to the next one). Big thing: the next date, the day in Space Mono Cove 44 and the month ("22" and "Nov"). Label (caps): the paper's name and its verb, "CAR INSURANCE RENEWS", using the same wording the Documents page uses for that paper (renews, ends, expires). Tap opens Documents. "Due soon" uses the app's own rule for papers (read it, say it).
8. Only the date and the paper's name come onto Home. Nothing from inside a paper (no file name, no photo) reaches the widget, a log or an analytics event.

Tests: the registry has the four kinds, none in defaultOrder; Add a widget layout (two to a row, gap 11, Money left last, no old note); add, move and remove each; an unknown kind in a saved layout; Mood faces in each combination (none, mine, hers shared, hers not shared, both) with the label text; Documents with none, one and several due and the day count across a month end; tap targets; semantics ("Mood: you good, Ancy good" style, spelled out); text at 200 percent; no private content in logs. Goldens at 171 wide for each state, and Add a widget at 393 and 320.
Compare after (rule 10): Add a widget and the two widgets against 692:12858, 692:12910 and 692:12911.
tool/check.sh exit 0. Commit: feat(v3): Mood and Documents widgets, and the Add a widget sheet.
````

## V3.12j — Four more widgets (2 of 2): Routines and Free together

````
Do prompt V3.12j from product/PROMPTS-V3-PHASE12.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): Figma "Widget/Routines" 692:12912, "Widget/Free together" 692:12913, "Cove · Home · Add a widget" 692:12858; the exported PNGs; the prototype's src/wave6.js (`routinesWidget()`, `freeWidget()`) and style.css `.rt-who`. Read first: entry 18 of the change log, the V3.12i report (the registry, the widget build you reused), lib/v3/time/routines/ (routines, owners, today's list, the time of each), lib/v3/home/home_headline.dart (`FreeWindow`, `kFreeTogether...`: the free-together logic the Home headline already uses), lib/v3/time/ (the calendar's week). Say in 8 to 12 lines your plan before writing code.

1. Routines. Line: "4 left today" (routines still to do today). Big thing: the next routine's time, "6:35" with "PM" (Space Mono Cove for the digits). Label (caps): the routine's name ("LYLA AND CABO'S DINNER"), and the owner's photo top right. Tap opens Routines. Use the Routines page's own rule for "today" and "left".
2. Free together. Line: "Today · 3 short gaps". Big thing: "1h". Label (caps): "23H THIS WEEK". Tap opens Time. Use the free-together logic Home already has (the same day start and end, the same minimum window); do not write a second one. **The frame does not say what the three numbers count. PROPOSED, flag it for Ancy:** N = the free-together windows left today; the big thing = the length of the next window; the label = the total free-together time this week. "short" is shown, as in the frame, only when every window left today is under 2 hours; otherwise the line is "Today · N gaps". One window: "Today · 1 gap". No windows left: the nearest empty words the app uses. Say exactly what you chose.
3. Loading, empty and no-data states as in V3.12i (PROPOSED words flagged).
4. Privacy: a routine's name and owner appear on Home; nothing else leaves its page.
5. Tests: Routines with none left, one, several, and across midnight (fake clock); the next time in 12-hour form with AM and PM; the owner photo; Free together with no windows, one, several, all under 2 hours and some over, the week total, across a week boundary; both widgets in Edit Home and Add a widget; tap targets; semantics; text at 200 percent. Goldens at 171 wide for each state, and Home with all four new widgets added at 393 and 320.
Compare after (rule 10): the two widgets against 692:12912 and 692:12913, and Add a widget against 692:12858.
tool/check.sh exit 0. Commit: feat(v3): Routines and Free together widgets.
````

## V3.12k — Missed payments as a stack

````
Do prompt V3.12k from product/PROMPTS-V3-PHASE12.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): Figma "Cove · Home · Missed a payment (Mon 26 Oct)" 692:12915 with "Card · missed payments, stacked (3)" 692:12931 and "Missed · Wedding loan" 692:12934; the destination frames "Cove · Spends · Bill · Laundry (missed, Mon 26 Oct)" 692:20199, "Cove · Loans · 7 Month · missed EMI on top (Mon 26 Oct)" 692:25533 (and the sheet 692:25270), "Cove · Savings · 3 Missed saving on top (Mon 26 Oct)" 692:31285 (and the goal sheet 692:29275); the exported PNGs; docs/cove-v2-handoff/06-changes-after-handoff/19-missed-stack/ (figma-missed-stack.png, prototype-missed-stack.png, prototype-opens-the-bill.png); the prototype's src/wave6.js (`missedList()`, `homeCard`, `ACT.hstkNext`, `homeStatus`, `SCREENS.bills.after` focus), money.js `isPaid`, wave1.js (the Bills day label "Missed"), style.css `.hstk*` and `.row.flash`. Read first: entry 19 of the change log, lib/v3/home/v3_home_state_card.dart and widgets/missed_payment_card.dart (the card and its "+3" today), lib/v3/bills/v3_bills_page.dart (the missed slot, the "Due" section and how a bill row is drawn), the Loans and Savings pages' ways of opening one loan or goal, how a missed payment is found (bills, EMIs, savings), the Mark as paid and Remind me tonight actions, the Reduce Motion helper. Say in 12 to 16 lines your plan before writing code.

Why (Ancy, 4 Dec): "instead of +3, can we have it like a stacked card? And when the card is clicked it goes to the bill section where this payment is."

1. The stack. One card on top. For each other missed payment a card peeks out under it: the first 9 px down at 95 percent width, the next 18 px down at 90 percent width and 70 percent (read what the 70 percent applies to in the frame, width or opacity, and say; the prototype shows it). Three layers at most are drawn, however many are missed. All `paper`, radius 14, with a soft shadow so the edges read on the grey. Tap the peeking edge to bring the next card up: the top card drops and fades in 160 ms, the next rises in 260 ms. Each action (Mark as paid and the rest) clears its card and the next rises. A chevron top right says the card opens.
2. The headline counts them: "Three payments slipped by. Sort them today." One: "One EMI slipped by. Sort it today." (or "One saving …", "One bill …"). Two (PROPOSED, flag it): "Two payments slipped by. Sort them today.". Never "overdue".
3. Tap the card to open the payment where it lives: a bill opens Bills, scrolled to it and marked for 2.4 s (a `paper` glow that fades), under "Due" with "20 OCT · MISSED" in burnt (the date is the bill's own due date); an EMI opens its loan; a saving opens its goal. Back returns to Home with the stack as it was.
4. Actions on each card. A bill: **Mark as paid** only (PROPOSED 2: "Skip this month" arrives with Phase 16, change 21; do not build it, and leave room for it in the layout so adding it does not move the card). An EMI keeps Mark it paid and Remind me tonight exactly as today. A saving keeps what it has today. Marking a payment paid updates Home, Bills, Loans, Savings and Money the same way it does today.
5. The same missed list drives Home's card and the stack, so the numbers agree; the Bills, Loans and Savings pages keep their own missed cards as they have today (read how the card on those pages is built; if it is the same widget, the stack must not appear there).
6. Reduce Motion: the next card swaps with a short cross-fade, no slide. Screen reader: the card reads "Missed payment 1 of 3, Wedding loan EMI, ₹25,201", "Show next missed payment" is an action on the stack, the card's own action opens the payment; the peeks are not separate stops. Tap targets 44 x 44, including the peeking edge (its hit area may be larger than what is drawn).
7. Tests: stacks of 1, 2, 3 and 5 missed (three layers drawn at most, the headline for each); the geometry (9 down 95 percent, 18 down 90 percent); tap the edge brings the next one up and the timings with a fake clock; Mark as paid clears and the next rises, and the last one clears the whole card; the tap opens Bills scrolled to the bill, the glow for 2.4 s and the "20 OCT · MISSED" label, the loan, the goal; Back returns with the stack as it was; the numbers agree with Bills, Loans and Savings; reduce motion; semantics; text at 200 percent on 320 x 568; no amounts or names in logs. Goldens: stacks of 1, 3 and 5 at 393 and 320 wide; Bills scrolled to a missed bill with the glow.
Compare after (rule 10): the stack against 692:12931 and the three destinations against their frames.
tool/check.sh exit 0. Commit: feat(v3): missed payments as a stack that opens the payment.
````

## V3.12l — Phase 12 hardening

````
Do prompt V3.12l from product/PROMPTS-V3-PHASE12.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): every screen changed in this phase next to its frame: Home (header, nav, Spent states, the four new widgets, the stack, no dots), the launch and the flight, Welcome 1, 2 and 3, all 13 day-one pages, Add a widget and Edit Home.

1. Compare every changed screen with its frame (rule 10). Fix every difference that is not a decision; list the rest in build/reports/V3.12l_compare.md.
2. Accessibility: screen reader names and order on every new or changed element (the names row without "infinity", the nav Home loop, the Welcome wheel, the day-one button and rows, the four widgets, the stack and its actions, the over-budget Spent widget); text at 200 percent and 320 by 568 on every changed screen; tap targets 44 by 44; Reduce Motion on the launch, the flight, the wheel, the stack and the rise; no colour-only meaning (over budget has a warning icon and words; done steps have a check and a word). Add the new screens to the contrast and text-scale tests; the new token pairs are in the contrast test.
3. Tone and privacy: grep tests that no new string contains "overdue", "kept" (except the exact allowed string), "fixed costs", "went out", "came in" or "The Nest"; that every new string is either from a frame, from the change log, or flagged PROPOSED (list them in build/reports/V3.12l_wording.md, "Ancy confirms wording"); that no name, amount, mood, paper, routine or photo reaches a log, analytics event or crash report from any new widget or from the launch.
4. Data safety: a copy of a realistic v22 database upgrades with nothing lost (this phase adds no migration; say so and prove it with the schema version); a saved Home layout from 3.0.0 loads with the same widgets in the same places; every figure on Home, Money, Bills, Loans and Savings is identical before and after for the same data; the missed stack and the pages it opens agree.
5. Performance: Home with all four new widgets and the carousel running, the Welcome wheel, the launch and the flight, the stack with 5 missed, on the V3.1g-fix benchmark; report frame times. If no device is safely available, say so plainly, run the desktop figure labelled as such, and never run flutter drive against Saba's phone without --keep-app-running (an uninstall would wipe his data). Check that the wheel's timer, the carousel's timer and the launch's controllers stop when the page is not visible. The cold-open time before and after (V3.12d) is in the report.
6. Run the whole test suite and fix what is red. Run the v2 tests: with the v3 flag off, v2 is untouched (the v2 splash, the v2 Welcome).
tool/check.sh exit 0. Commit: test(v3): phase 12 hardening.
````

## V3.12m — Phase 12 release: 3.1.0-alpha.1

````
Do prompt V3.12m from product/PROMPTS-V3-PHASE12.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

No Figma for this prompt. Do not push, merge, tag, force-push, deploy or install anything.

1. Run the whole test suite and tool/check.sh. Fix what is red.
2. A real-data check: open a copy of a v22 database with real v2 and v3 data and confirm nothing is lost; the new Home draws with real numbers (Spent over and under budget, the missed stack with a bill, an EMI and a saving, Mood, Documents, Routines and Free together widgets), day one shows on a fresh database for every tab, Welcome shows on a fresh install.
3. Release: version `3.1.0-alpha.1+15` in pubspec, `kCoveCurrentAppVersion` set to `3.1.0-alpha.1` and the About display (`v3.1-alpha.1 (15)`) together; tool/check_version.dart must pass (say what the About row reads). Schema stays v22 (this phase adds no migration; say so). Changelog entry "Cove 3.1.0-alpha.1" (Outcome and Under the Hood): the new loop and launch, the Welcome wheel, day one with one clear first step, four more widgets, missed payments as a stack, a Spent widget that reads as an error when you go over, no dots on the photo carousel; what still waits for the rest of 3.1 (the one orange +, shared basics, sheets and pickers, who pays, money, time, file sync, documents, joining and the release).
4. A new product/ROLLOUT_V3_1_ALPHA1.md for Saba: Back up now on both phones; adb install -r (never uninstall; Ancy's phone needs at least 1 GB free outside Cove); the label changes from v3 to v3.1-alpha.1; what to try (close the app and open it cold: the loop draws and flies into the header; open it from the background: nothing replays; swipe the Welcome wheel on a fresh install or a spare profile; add a Mood, Documents, Routines and Free together widget from Add a widget; go over budget on a test spend and look at the Spent widget, then undo it; leave two or three payments missed and open each card from the stack; open day one on a fresh profile and tap the one burnt step; look at the app icon on the launcher and in notifications); what still looks the old way; any migration or function (expected: none). Add a "Git" part for Saba to run himself and say which steps cannot be undone: merge the Phase 12 branch into main after he has checked the build, push, and create the tag `v3.1.0-alpha.1` on the release commit. Use the branch name the runner worked on; do not assume it.
5. Collect every "Built without a design" section from the Phase 12 reports and every NO-FRAME comment added in Phase 12 into build/reports/V3.12_unframed.md (one row per screen or state: name, where it opens, built from, screenshot at 393 wide in build/compare/V3.12m/unframed/, what to check). A NO-FRAME screen missing from a report is a bug: add it. Also copy the screenshots and the list into review/unframed-screens/phase12/ with a phase12-list.md (the folder is local to Saba's Mac and is not committed; do not commit it; create it if it does not exist and do not touch its other files). Also list build/reports/V3.12l_wording.md in the rollout.
6. Build the release APK and print the install commands; do not install.
7. Report the numbers: files added, tests added, goldens added, check.sh result, frame times, cold-open time, APK size change.
tool/check.sh exit 0. Commit: release: v3.1-alpha.1.
````

## V3.12n — Launch: the v and e reveal runs smooth

````
Do prompt V3.12n from product/PROMPTS-V3-PHASE12.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

No Figma for this prompt. Do not install anything on Saba's phone and do not run flutter drive, flutter run or any install against it (an uninstall would wipe his data). Do not change what the launch looks like: the same loop, the same timings (draw 0 to 950 ms, v 700 to 1200 ms, e 790 to 1360 ms), the same flight into Home.

Why (Saba, 7 Dec 2026, after installing 3.1.0-alpha.1 on the Pixel 6): "the splash screen animation of logo is lagging. make it buttery smooth." Then: "the lag is especially when letters v and e reveal." That is the stretch where the pen passes the two letters and, in the code, where the loop's path is at its most complex. Nothing has ever been measured on a phone; the only figure so far (31 microseconds a frame) is from the desktop and says nothing about a Pixel 6.

Read first: lib/v3/launch/v3_launch.dart (`CoveLaunchMotion`, `CoveLaunchPainter`, `V3LaunchGate`), lib/v3/launch/v3_launch_handoff.dart, lib/v3/brand/cove_logo.dart, android/app/src/main/res/drawable/splash_loop.xml and the Android 12 splash theme.

1. Find the cost before changing anything. In `CoveLaunchPainter.paint` count, per frame between 650 and 1400 ms: `saveLayer` calls, `PathMetric.extractPath` calls, `clipPath` calls, the number of path segments extracted and the size of the layer. Write the table in the report. Add a `FrameTiming` logger in `lib/v3/launch/` that is compiled in only for profile mode (`kProfileMode`), logs build and raster time of every launch frame as one line (frame number, ms, no user data), and is a no-op in release. Run the launch under `flutter test` with a fake clock and a `PictureRecorder` to count the paint operations; run it on the desktop in profile mode if a desktop is available and label that figure "desktop, not a phone".
2. Take the work out of the frame. Candidates, in the order to try them; keep the first that gets the v and e stretch as cheap as the rest of the draw, and say which you kept and why:
   a. Precompute once, before the first frame and off the animation: the PathMetrics, and the extracted paths for a fixed number of reveal steps (about 120, interpolated), so paint only draws a ready path.
   b. Replace the per-frame `saveLayer` + `BlendMode.dstIn` pen mask with a reveal that needs no layer: a stroke drawn with a round cap along the extracted path, or the finished loop baked once into a `ui.Image` at the device pixel ratio and revealed with a clip that grows along the path.
   c. Wrap the loop in its own `RepaintBoundary`, so nothing else repaints during the draw, and keep `shouldRepaint` in the launch painter exact (the handoff painter's `shouldRepaint => true` must not repaint while the loop is held still).
   d. Warm up: paint the finished loop once into an offscreen `PictureRecorder` / `ui.Image` while the Android splash is still showing, so the first time the engine meets the v and e curves is not during the animation (path tessellation and shader compile are the usual cause of a hitch at the most complex part of a path).
3. Do not compete with the animation. The app tree behind the launch (Home, providers, the database open, images) must not build or load during the draw. Start the heavy work after the draw ends and before the hold ends, or behind an `await` the controller does not wait for; `coveAppReadyProvider` must still gate the exit exactly as today and the cold-open time (V3.12d) must not get longer: report it before and after. If the controller drives anything else per frame (the burnt background, the flight preparation), say what and move it out of the draw window.
4. The Android 12+ handoff: the system splash (white loop on burnt) to our first frame must not pop, jump or flash. Compare the two at the same size and position (read the splash icon's inset and the launch's loop box) and make them match to the pixel at 393 and 360 wide; if the system splash ends before our first frame, say how long the gap is and close it (a burnt `windowBackground` behind both). Android 11 and below keep the burnt launch screen.
5. Reduce Motion and the cold/warm rules stay exactly as today (no replay from the background, the 1.76 s controller, the hold, the exit). Frame-to-frame the loop must look the same as before: the existing launch goldens at 0, 700, 790, 950, 1200 and 1400 ms must pass unchanged (or, if the reveal method changed, within a tolerance you state and show the diff for).
6. Tests: the precomputed paths match the live `extractPath` at 5 sample times to within 0.5 px; no `saveLayer` is issued during the draw (if option b was kept); the app tree does not build during the draw window (a counter in a test provider); the exit still waits for `coveAppReadyProvider`; the FrameTiming logger is silent in release; goldens as in 5.
7. In the report: the paint-operation table before and after, the desktop figure (labelled), what Saba should look at on his phone (the v and e reveal, the handoff from the system splash, the flight into the header), and say plainly that smoothness on the Pixel 6 is not proven until he has run it. Add a one-line how-to to build a profile APK he can run on his spare profile with `adb install -r` of a build whose applicationId is the same only if that is safe; if you are not sure it is safe, say not to install it.
tool/check.sh exit 0. Commit: perf(v3): launch draw without a layer or a path extraction per frame.
````

## V3.12o — Swipe the missed stack up or down to change the card

````
Do prompt V3.12o from product/PROMPTS-V3-PHASE12.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

No Figma for this prompt; the stack's look stays exactly as V3.12k built it. Look first (rule 9): lib/v3/home/widgets/missed_stack.dart (`V3MissedStack`, the `_drop` 160 ms and `_rise` 260 ms controllers, `_showNext()`, the peeks at 9 px / 95 percent and 18 px / 90 percent with the third at 70 percent opacity), lib/v3/home/v3_home_missed_stack_data.dart, product/HOME_MISSED_STACK_V3.md.

Why (Saba, 7 Dec 2026): "upon swiping the stack up or down it needs to change to the next with good animation, like how cards change." He saw an interactive demo in chat: you drag the top card and it follows your finger, the cards behind slide forward into the peek positions as you drag, and on release the card either commits or springs back. In the demo the cards behind were not drawn as a stack; **in the app they must stay exactly as today** (the two peeks under the top card, 9 px and 18 px, 95 and 90 percent width, `paper`, radius 14, soft shadow). Only the interaction is new.

1. No new package. Build it with a `VerticalDragGestureRecognizer` (via `RawGestureDetector`, so the stack claims a vertical drag that starts on the stack only), one controller for the drag progress `p` in -1..1 and a `SpringSimulation` for the release. Do not add `flutter_card_swiper` or any card library: they discard cards and swipe sideways; this stack loops and keeps fixed peeks.
2. While dragging: the top card follows the finger. Swiping **up** (progress toward +1) lifts the top card away, up about 150 px, scaling to 97 percent and fading out; at the same time every card behind it interpolates from its slot to the slot in front of it (y, scale, opacity), so at the end the next card is exactly where the top card was. Swiping **down** (toward -1) does the reverse: the last card in the pile drops in on top from about 70 px above at 97 percent and the others slide back one slot. Past the end of a drag the finger resistance doubles (rubber band) so it never goes beyond one card.
3. On release: commit when the drag passed 30 percent of 150 px, or the fling velocity is above 0.5 px/ms in the drag direction and the drag passed 5 percent; otherwise spring back. Spring: stiffness 520, damping 36 (snappy, no visible overshoot); a committed card inherits the fling velocity (0.6 of it). The existing `_showNext()` path (tap on the peek edge, the chevron, the screen-reader action) must run the same animation as an up-swipe so there is only one code path for changing the card, and the 160/260 ms timings are replaced by the spring where the swipe is concerned (keep them only for the Reduce Motion fallback and for Mark as paid clearing a card, as built).
4. Up means next, down means previous (PROPOSED, flag it: Saba confirms or reverses it). The order loops in both directions. With one missed payment there is nothing to change: a drag moves the card at most 8 px and it springs back (no commit, no haptic). Two payments: both directions swap them.
5. A light haptic tick on commit only (use the app's existing haptics helper and its setting; read `claude/cove-haptics-and-sound.md` guidance in the repo docs if present; nothing on a spring-back or on a drag that does not commit). Do not fire the haptic more than once per commit.
6. Do not fight the page: Home scrolls vertically. The stack claims the drag only when it starts on the stack; a drag that starts anywhere else scrolls Home as today; a scroll that is already moving is not taken over by the stack. Test both: a drag of 40 px on the stack changes the card and does not scroll Home; a drag of 40 px on the widget above scrolls Home and does not change the card. If a diagonal drag is ambiguous, the stack takes it only when the vertical movement is at least twice the horizontal one.
7. Tapping the card still opens the payment; a drag of more than the touch slop is never a tap. Mark as paid, the chevron, the action buttons keep working while a spring is settling (a new touch during a spring stops it where it is and the finger takes over, with the velocity zeroed).
8. Reduce Motion: no drag-follow animation and no spring; a swipe past the threshold swaps the card with the existing 150 ms cross-fade. Screen reader: the same "Show next missed payment" action, and add "Show previous missed payment" (PROPOSED wording, flag it as NO-FRAME copy); swipe gestures are not required to use the stack (the chevron and the actions cover it). Tap targets stay 44 x 44.
9. Keep it cheap: no `saveLayer` per frame for the cards (opacity on a `RepaintBoundary` child is fine), no rebuild of the Home page during a drag (only the stack's own subtree repaints); report the paint operations during a drag.
10. Tests: stacks of 1, 2, 3 and 5; drag up past 30 percent commits and the next card is on top; drag up less than 30 percent springs back; a fling commits; drag down shows the previous and loops from the first to the last; the slots at p = 0, 0.5 and 1 (y, scale, opacity) for the three layers; no commit and no haptic with one payment; one haptic per commit; the scroll conflict in 6 both ways; tap vs drag; a new touch during a spring; Mark as paid during a spring; reduce motion; semantics with both actions; text at 200 percent on 320 x 568. Goldens: the stack at rest (must equal V3.12k's goldens), mid-drag at p = 0.5 up and down for a stack of 3, at 393 wide.
Compare after (rule 10): the resting stack against the V3.12k goldens and 692:12931.
tool/check.sh exit 0. Commit: feat(v3): swipe the missed stack up or down to change the card.
````

## V3.12p — The Money left widget on Home

````
Do prompt V3.12p from product/PROMPTS-V3-PHASE12.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): Figma "Cove · Home · Add a widget" 692:12858 (the Money left row at the bottom of the list), and search the file `mElI3UntWaY9jLoFjymoA8` for a frame named "Widget/Money left" or any Money left tile (the Home frames 692:12683 and the widget frames 692:12702 to 692:12706 and 692:12910 to 692:12913 are the neighbours). Then lib/v3/home/home_widget_registry.dart (`HomeWidgetKind.moneyLeft`, its spec with `_unavailableUntilFuturePhase`, `addAWidgetOrder`, `defaultOrder`), lib/v3/home/v3_home_data.dart (line about `moneyLeft`), lib/v3/home/v3_home_grid.dart (the `moneyLeft` case), lib/v3/money/money_providers.dart (`v3KeypadMoneyLeftProvider`: current-month Money left = income landed minus bills, EMIs, savings and spends so far, already used by the Add keypad) and the Spent widget (V3.12f) as the nearest design.

Why: the Add a widget frame lists Money left, but the widget was never built (the registry marks it "never available", so it is hidden). Saba noticed on 7 Dec that widgets are missing from Add a widget. This closes the gap.

1. Build the Money left widget. If a Figma frame exists, build from it and compare after (rule 10). If none exists (likely: the frame map has no Money left tile), build it from the Spent widget's size, type, `paper` card, radius and the same two-line structure, mark it `// NO-FRAME: Money left widget`, give it a "Built without a design" section in the report with screenshots at 393 wide, and keep the words minimal: the title "Money left" (as in Add a widget and the Add keypad), the amount in the same style as the Spent amount, and a one-line caption using words the app already has (for example the month name as the Spent widget shows it); do not invent copy; mark anything new `PROPOSED`.
2. Data: the same figure the Add keypad shows, read from `v3KeypadMoneyLeftProvider`, so Home and the keypad agree to the rupee. When Money left is negative it reads as an error the way V3.12f's over-budget Spent does (same colour rule, same words rule; do not invent a new one). No income yet: the widget is not offered in Add a widget and an existing one shows the day-one state the Spent widget uses when there is no data (read how it does it and reuse).
3. Registry: `moneyLeft` becomes available when the Money providers have data; it is in Add a widget in the position the frame shows (last), it is not in the default order, it follows the same add, remove, reorder, long-press edit and Edit Home rules as the other widgets, and the layout migration treats it like the four from V3.12i (no schema change; say so).
4. Tap opens Money (the page the Spent widget opens). Screen reader: "Money left, ₹X" and the sign when negative. No amounts in logs. Tap target 44 x 44, text at 200 percent on 320 x 568, reduce motion has nothing to do (no animation beyond the widgets' own).
5. Tests: available only with income; the figure equals the keypad's across 5 sample months; negative reads as an error; add, remove, reorder and persistence; opens Money; semantics; 200 percent text; the registry's "unavailable" test for moneyLeft is updated, not deleted. Goldens: Home with Money left added (positive, negative, no data), Add a widget showing it, at 393 and 320 wide.
tool/check.sh exit 0. Commit: feat(v3): Money left widget on Home.
````

## V3.12q — Overlapping avatars: the ring goes outside

````
Do prompt V3.12q from product/PROMPTS-V3-PHASE12.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): Figma "Cove · Home" 692:12683 and its Names 692:12689 (the two avatars top left), and the exported PNG of that frame, zoomed in; then lib/v3/widgets/v3_avatar_stack.dart.

Why (Saba, 7 Dec 2026): "wherever multiple avatars appear together, the stroke has to be outside. In the Home header, the light stroke around Ancy is inside, so it feels like mine is bigger than hers. Make this change throughout the app wherever this case appears."

What is wrong, found in the code: `_SingleAvatarCircle` draws the ring as a `CircleBorder` side on a `Container` of the avatar's full diameter. A `ShapeDecoration` pads its child by the border width, so the second person's photo is drawn 2 dp smaller on every side (a 24 dp photo inside the 28 dp circle at the default size) while the first person's photo is the full 28 dp. The ring eats into Ancy's photo.

1. Fix it once, in `V3AvatarStack`: every photo is exactly the nominal diameter (`V3AvatarSize.diameter`), and the ring is drawn **outside** it: the second avatar's ring is an extra `V3Size.avatarRing` (2 dp) band outside the photo's edge, so the two photos are the same size and the ring overlaps the first photo's edge. The ring colour stays as each caller passes it (`V3Colors.bg` by default, `paper` on paper cards). Keep the layout box unchanged (the stack's width and height, the overlap and the tap target must not move; the ring may paint outside the box, as `clipBehavior: Clip.none` already allows), and do not move either photo by even a pixel at 100 percent scale. Check that the paint order puts the ring above the first photo and below nothing else, and that a ring never gets clipped by a parent (ClipRRect, a scroll view's edge, a card's `clipBehavior`): where a parent clips it, give the stack the 2 dp of room it needs and say where.
2. Find every other place where avatars or photos overlap and draw their own ring or border, not through `V3AvatarStack`: search `lib/` for `CircleBorder(`, `BorderSide(` near avatar, `ClipOval` with a border, `Border.all` on a round photo, `avatarRing`, `CoveAvatar`, `CoveActorAvatar`, the Mood widget's `_photoRingSize` (lib/v3/home/widgets/mood_widget.dart), the Home header and the Edit Home / Names overlay (lib/v3/home/v3_home_grid.dart near line 780 and v3_home.dart), the loop "Saba ∞ Ancy" header lockup (V3.12c), the Time tabs' who-chips, the calendar timeline and agenda avatars, the Savings contributor stack (lib/v3/savings/v3_savings_page_sections.dart), the More page row, the routine, plan and hand-over sheets, and the v2 `CoveAvatar` where the v3 flag is on. List every one in the report with a screenshot before and after at 393 wide, and say which ones were already outside (leave those alone).
3. A single avatar with a ring (for example a selected chip) is not this case unless it overlaps another: leave it. Only overlapping or touching avatars change.
4. Sizes: the fix must hold at all five sizes (18, 20, 24, 28, 32) and at 200 percent text and a large display size. At 18 and 20 dp the 2 dp ring must still read; if it does not, say so and show it, do not change the ring width on your own.
5. Tests: for each size, with two people, both photos have exactly the nominal diameter (measure the rendered rects of the two `ClipOval`s) and the ring is outside the second one (a pixel probe at the photo edge and 1 dp beyond it); the stack's layout size and tap target are unchanged from before the change (compare with the numbers of the old widget); the initials fallback follows the same rule; a ring on `paper` and on `bg`; no clipping in the Home header at 393 and 320 wide. Update the existing avatar goldens that change (list each one and why) and add: the Home header, the Mood and Routines and Next plan and To-do widgets, the Savings contributors, the calendar header, at 393 wide.
Compare after (rule 10): the Home header against 692:12689.
tool/check.sh exit 0. Commit: fix(v3): avatar rings outside the photo wherever avatars overlap.
````

## V3.12r — Release: 3.1.0-alpha.2

````
Do prompt V3.12r from product/PROMPTS-V3-PHASE12.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

No Figma for this prompt. Do not push, merge, tag, force-push, deploy or install anything.

1. Run the whole test suite and tool/check.sh. Fix what is red. Run the v2 tests: with the v3 flag off, v2 is untouched.
2. Frame times: Home with the stack swipe running (drag up and down on a stack of 5), Money left added, the launch (V3.12n); report them labelled as desktop unless a device is safely available. The cold-open time before V3.12n (the V3.12m report) and now.
3. Release: version `3.1.0-alpha.2+16` in pubspec, `kCoveCurrentAppVersion` set to `3.1.0-alpha.2` and the About display (`v3.1-alpha.2 (16)`) together; tool/check_version.dart must pass (say what the About row reads). Schema stays v22 (no migration; say so). Changelog entry "Cove 3.1.0-alpha.2" (Outcome and Under the Hood): the launch loop draws smoothly, swipe the missed stack up or down, the Money left widget, avatar rings outside wherever two avatars overlap.
4. A new product/ROLLOUT_V3_1_ALPHA2.md for Saba: Back up now on both phones; adb install -r (never uninstall; Ancy's phone needs at least 1 GB free outside Cove); the label changes from v3.1-alpha.1 to v3.1-alpha.2; what to try (close the app and open it cold and watch the v and e reveal and the handoff from the system splash; swipe the missed stack up and down, flick it, drag it a little and let go, scroll Home with a finger on and off the stack; Add a widget lists Money left and its figure equals the Add keypad's; the Saba and Ancy avatars top left and everywhere two avatars sit together: the light ring is outside and both photos are the same size); what still looks the old way; any migration or function (expected: none). The Git part: alpha.2 builds on the same branch as alpha.1 (`feature/v3-1`); if Saba has not yet merged alpha.1, he merges at this commit and tags `v3.1.0-alpha.2` (and the earlier `v3.1.0-alpha.1` stays on e1b99cef); say which steps cannot be undone (push, tag). Use the branch name the runner worked on.
5. Collect every "Built without a design" section from V3.12n to V3.12q and every NO-FRAME comment added since V3.12m into build/reports/V3.12r_unframed.md (name, where it opens, built from, screenshot at 393 wide in build/compare/V3.12r/unframed/, what to check), and copy them into review/unframed-screens/phase12/ without touching the other files there (the folder is local and not committed).
6. Build the release APK and print the install commands; do not install.
7. Report the numbers: files added, tests added, goldens added, check.sh result, frame times, cold-open time, APK size change.
tool/check.sh exit 0. Commit: release: v3.1-alpha.2.
````

## V3.12s — The loop between Saba and Ancy is burnt

````
Do prompt V3.12s from product/PROMPTS-V3-PHASE12.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

Look first (rule 9): Figma "Cove · Home" 692:12683 and its Names row 692:12689 (the loop is burnt there), and docs/cove-v2-handoff/06-changes-after-handoff/07-loop-in-app/home-header-and-nav.png; the change log entries 07 and 13.

Why (Saba, 7 Dec 2026, after installing 3.1.0-alpha.2): "the logo in the top left, Saba <logo> Ancy in Home, is still grey. That had to be in the orange colour." He decided this on 7 Dec 02:21 IST (item p12g: burnt, as Ancy's design has it). V3.12c built it ink and the change was left for Phase 13; he wants it now.

1. The loop between the names is burnt `V3Colors.burnt` (#B3430F). Change `CovePairNames.loopColor`'s default from `V3Colors.ink` to `V3Colors.burnt` in lib/v3/brand/cove_logo.dart (one switch), and check every place the names row is drawn (lib/v3/home/v3_home.dart, the Today header, anywhere `CovePairNames` or the loop between names is used: grep). The names stay ink; only the loop changes. The loop keeps its outside stroke (0.017 x font size), now in burnt as well, so its weight still matches the letters.
2. The launch flight (V3.12e) lands on this loop and turns "from white to ink" on the way. It must now turn from white to burnt, so the last flight frame still equals the real header loop with zero pixel difference. Update the timeline comment and the flight's end colour (lib/v3/launch/v3_launch_handoff.dart) and the V3.12e test and goldens that compare the two.
3. Not changed: the Home tab loop in the bottom bar (ink on the pill, as V3.12c), the app icon, the launch lockup (white on burnt), the lockup in the app. Only the loop between the names. Say in the report which loops you checked and left alone.
4. Contrast: burnt on the Home background `bg` is 4.60:1 (the token's own note); the loop is a graphic, not text, so 3:1 applies. Say the figure on the header's actual background. Not colour-only meaning: the loop is decoration and stays out of the screen reader label ("Saba and Ancy").
5. Tests: the loop's pixels in the header are burnt (probe at its stroke centre) and the names' pixels are ink; the flight's last frame equals the header loop pixel for pixel; the nav loop is still ink; with one name there is no loop; text at 200 percent still lands the flight on the loop. Update every golden that shows the header (list them) and add Home at 393 and 320.
Compare after (rule 10): the Home header against 692:12689.
tool/check.sh exit 0. Commit: fix(v3): the loop between Saba and Ancy is burnt.
````

## V3.12t — Release: 3.1.0-alpha.3

````
Do prompt V3.12t from product/PROMPTS-V3-PHASE12.md. Follow rules 1 to 11 at the top of product/PROMPTS-V3-PHASE0-1.md.

No Figma for this prompt. Do not push, merge, tag, force-push, deploy or install anything.

1. Run the whole test suite and tool/check.sh. Fix what is red. Run the v2 tests with the v3 flag off.
2. Release: version `3.1.0-alpha.3+17` in pubspec, `kCoveCurrentAppVersion` set to `3.1.0-alpha.3` and the About display (`v3.1-alpha.3 (17)`) together; tool/check_version.dart must pass (say what the About row reads). Re-record only the golden tests that print the version, as in V3.12r. Schema stays v22 (no migration; say so). Changelog entry "Cove 3.1.0-alpha.3" (Outcome and Under the Hood): the loop between Saba and Ancy is burnt. Nothing else changed since alpha.2.
3. A new product/ROLLOUT_V3_1_ALPHA3.md for Saba: Back up now on both phones; adb install -r (never uninstall; Ancy needs at least 1 GB free); the label goes from v3.1-alpha.2 (16) to v3.1-alpha.3 (17); what to try (Home: the loop between Saba and Ancy is burnt; open the app cold: the loop lands on it in burnt; the Home tab loop is still ink); any migration or function (expected: none). The Git part: alpha.1 and alpha.2 are not yet merged or tagged (check with git); merge `feature/v3-1` at this commit (fast-forward only), push, and tag `v3.1.0-alpha.1` on e1b99cef, `v3.1.0-alpha.2` on 475edc77 and `v3.1.0-alpha.3` on this commit; say which steps cannot be undone (the push and the tags). Use the branch name the runner worked on.
4. Add any NO-FRAME item since V3.12r to build/reports/V3.12t_unframed.md (expected: none) and say so.
5. Build the release APK and print the install commands; do not install.
6. Report the numbers: tests, check.sh result, APK size change.
tool/check.sh exit 0. Commit: release: v3.1-alpha.3.
````

## What comes next
Phase 13 (shared basics: the one orange +, the nav, back arrows, the view switch). Then sheets and pickers, who pays, money, time, file sync, documents and the rest, and joining with the release of 3.1.

## Frame map (Saba's file `mElI3UntWaY9jLoFjymoA8`, page "Ancy's Cove 5 Dec" `688:11175`)
Ids found on 6 Dec 2026. Match by name if an id has moved.
| Frame | Node id |
|---|---|
| Cove · Home | 692:12683 (Names 692:12689) |
| Cove · Home · Edit | 692:12819 |
| Cove · Home · Add a widget | 692:12858 |
| Widget/Spent, Bills, Next plan, Habits | 692:12702, 692:12703, 692:12704, 692:12706 |
| Widget/Mood, Documents, Routines, Free together | 692:12910, 692:12911, 692:12912, 692:12913 |
| Cove · Home · Missed a payment (Mon 26 Oct) | 692:12915 (stack card 692:12931, Wedding loan 692:12934) |
| Cove · Home · Ancy asked you (top card), not this phase | 692:42330 |
| Cove · Spends · Bill · Laundry (missed) | 692:20199 |
| Cove · Loans · 7 Month · missed EMI on top | 692:25533 (sheet 692:25270) |
| Cove · Savings · 3 Missed saving on top | 692:31285 (goal sheet 692:29275) |
| Cove · First open · Launch | 692:47771 |
| Cove · First open · Welcome 1, 2, 3 | 692:47637, 692:47678, 692:47720 |
| Logo/B · lockup, Logo | 692:47342, 692:47341 |
| 2 · Day one, every tab | 692:47975 |
| Day one: Home, Money, Income, Bills, Loans, Savings | 692:48018, 692:48081, 692:48135, 692:48182, 692:48240, 692:48298 |
| Day one: Time, Routines, Habits, To-do, Mood, Documents, Accounts and cards | 692:48356, 692:48410, 692:48464, 692:48518, 692:48572, 692:48626, 692:48680 |
| Cove · Spends · Day one | 692:18413 |

## Findings map
| Change | What | Prompt |
|---|---|---|
| version labels | alpha scheme, 3.0.0-alpha.9, 3.1.0-alpha.1 | V3.12a, V3.12m |
| S1 (Saba, 6 Dec) | no dots on the Home carousel | V3.12b |
| 04, 07 | the loop, app icon, Saba ∞ Ancy, Home tab | V3.12c |
| 04 (motion A) | launch on burnt | V3.12d |
| 10 | launch to Home | V3.12e |
| 01 | Spent over budget as an error | V3.12f |
| 02 | Welcome wheel | V3.12g |
| 06, 35 | day one as lines, one clear first step | V3.12h |
| 18 | four more widgets | V3.12i, V3.12j |
| 19 | missed payments as a stack | V3.12k |
| S2 (Saba, 7 Dec) | launch lag at the v and e reveal | V3.12n |
| S3 (Saba, 7 Dec) | swipe the missed stack up or down | V3.12o |
| S4 (Saba, 7 Dec) | Money left widget was never built | V3.12p |
| S5 (Saba, 7 Dec) | avatar ring outside where avatars overlap | V3.12q |
| version | 3.1.0-alpha.2 | V3.12r |
| S6 (Saba, 7 Dec) | the loop between the names is burnt | V3.12s |
| version | 3.1.0-alpha.3 | V3.12t |
