# Cove v3 Product & Architectural Decisions (24 Nov 2026)

*Status:* Active (`3.0.0-alpha.1` / `v3-alpha.1` onwards)  
*Design source:* Figma file `mElI3UntWaY9jLoFjymoA8`, page **"Ancy's Cove"** (`437:33077`)  
*Handoff reference:* `docs/cove-v2-handoff/` (`01-spec/`, `02-design/`, `03-prototype/`, `screens/`)  
*Companion records:* [`design_system_v3.md`](./design_system_v3.md), [`HOME_LAYOUTS_V3.md`](./HOME_LAYOUTS_V3.md), [`HOME_PHOTOS_V3.md`](./HOME_PHOTOS_V3.md), [`ENGINEERING_PRACTICES.md`](./ENGINEERING_PRACTICES.md), [`ROLLOUT_V3_ALPHA1.md`](./ROLLOUT_V3_ALPHA1.md)

---

## Decisions Established on 24 Nov 2026 (Saba)

1. **Final Design & Full Rebuild**
   - Figma file `mElI3UntWaY9jLoFjymoA8` (page **"Ancy's Cove"**, `437:33077`) is final and complete.
   - The whole app is rebuilt phase-by-phase to match this design; existing v2 screens stay intact until the phase that replaces them.

2. **Frame Data Is Placeholder (The Real-Data Rule)**
   - Dates (`"14 Oct"`, `"22 Oct"`), amounts (`"₹38,420"`), merchant/item names, and streak counts in Figma and the HTML prototype are **illustrative placeholders**, never product constants.
   - Every v3 surface builds the *kind* of data shown in the frame and renders real values from the household's local Drift records.

3. **Light Only**
   - Cove v3 has **no dark mode**.
   - [`design/tokens.v3.json`](../design/tokens.v3.json) defines single-mode light values only (`#e8e8e8` `bg` canvas, `#f4f4f2` `mist`, `#ffffff` `paper` for floating cards, sheets, chips, and the nav bar), compiled to `const` classes in [`lib/v3/theme/v3_tokens.dart`](../lib/v3/theme/v3_tokens.dart) with zero raw literals allowed anywhere under `lib/v3/**` ([`tool/style_gate.dart`](../tool/style_gate.dart)).
   - Enabling `v3Shell` force-sets `ThemeMode.light` across the entire app.

4. **Vocabulary & Copy Rules**
   - Say **"home"**, never **"The Nest"**.
   - Top-level Add types are **Spend / Saving / Plan / To-do**.
   - Take UI strings verbatim from Figma, the prototype, or `05-copy.md`: sentence case, say each fact once per page, **no long dashes (`—` or `–`)**, and avoid `"going out"`, `"came in"`, `"went out"`, `"kept"`, and `"fixed costs"`.
   - Colour semantics: at most **one `burnt` (`#b3430f`) primary button per screen** (`burnt` is reserved for now / next / today / add / warnings; `good` green `#56933a` is only for done / good, always paired with a tick or words).

5. **Deliberate Exceptions to "No Gamification" (Silent)**
   - The **streak flame**, **rest days**, and **celebration screens** are deliberate product exceptions to Cove's "no gamification" rule.
   - They are **strictly silent**: no sound effects and no haptics beyond a normal tap (`HapticFeedback.selectionClick()`).

6. **Handoff Pack Scope (`24 Nov 2026, evening`) & Data-Layer Invariant**
   - Ancy's `cove-v2-handoff` pack is authoritative for **type steps, copy, rules, maths, and interactive behaviour**, while live Figma (`mElI3UntWaY9jLoFjymoA8`) is authoritative for **layout and colour** whenever a measured value disagrees.
   - The handoff pack's data layer (Google Drive JSON storage, `04-data-move/`, `"v1 files"`, `"never touch v1's files"`) is **rejected and ignored**.
   - Cove keeps its production architecture unchanged: **offline-first Drift SQLite + client-side Libsodium E2EE event sourcing + Supabase blind relay + Argon2id/AES-256-GCM encrypted `.covebackup` snapshots**.
   - Privacy invariants remain absolute: the mood line, journal line, and any paper marked `"just me"` never reach the relay, and full card or bank account numbers are never stored anywhere.

7. **Typography Families & Handoff Type Steps**
   - **Families**: `Urbanist` (`400 / 500 / 600 / 700`, with `fontFamilyFallback: ['SpaceMonoCove']` so `₹` never hits a system font) for all prose and UI labels; Saba's custom OFL family **`SpaceMonoCove`** (`400 / 500 / 600 / 700`, native `₹` across all weights, tabular figures) for every digit, `₹`, and mono caps label. No stock Space Mono is bundled or used.
   - **Snapped scale**: Type steps follow the handoff scale (`13 / 15 / 17` words, `22 / 26 / 32 / 42` display, **`12dp` minimum floor** with caps at `12dp` SemiBold/Bold and `+7%` to `+8%` tracking); hero (`42dp`) and big (`44dp`) mono figures keep their own sizes. Inside a sentence, only the number/time uses `SpaceMonoCove`; trailing punctuation stays `Urbanist`.

8. **Indian Currency & Compact Amount Rules**
   - Implemented in [`cove_currency_formatter.dart`](../lib/core/utils/cove_currency_formatter.dart) (`formatCoveAmount`, `largestRemainderShares`) and [`CoveAmount`](../lib/v3/widgets/cove_amount.dart):
     - **Page hero figure (`compact: false`)**: full Indian grouping (`₹5,50,000`).
     - **Widgets, cards & chart labels (`compact: true`)**: whole numbers below `₹1,000`; `K` with 1 decimal from `₹1,000` (`₹38.4K`, `₹19K`, trailing `.0` dropped); `L` with up to 2 decimals from `₹1,00,000` to `₹9.99L` (`₹1.46L`) and 1 decimal from `₹10L` (`₹23.3L`); round half up. Never mix full and short forms inside one block.
     - **Negatives & shares**: true minus `U+2212` (`−`) in `burnt` (`"Left −₹2.3K"`), except when the surrounding phrase already states it (`"₹2,340 over budget"`); sibling percentages use largest-remainder rounding so they sum to `100`.
     - **Rupee glyph sizing**: `₹` renders at `50%` of digit size when digits are `>= 40dp` and `100%` below `40dp`.

9. **Phased Flagged Rollout, Backups & Versioning**
   - Every v3 phase ships on both founders' phones behind the persisted `v3Shell` flag (`"Try the new Cove"`, default `off` in release, `on` in debug), installed via `adb install -r` (never uninstall) only after taking a fresh **Back Up Now** on both phones.
   - Versioning cadence ([`versioning_and_git_strategy.md`](./versioning_and_git_strategy.md)): Phases 0 + 1 ship together as **`3.0.0-alpha.1+3`** (display **`v3-alpha.1`**), then one `alpha.N` per shipped phase (`alpha.2` after Phase 2, etc.), `beta.1` at Phase 9, and `3.0.0` at completion, incrementing `+BUILD` on every install (`tool/check_version.dart`).

10. **Approved Light-Grey WCAG 2.2 AA Contrast Substitutions**
    - Where a raw Figma colour fails WCAG 2.2 AA (`>= 4.5:1` normal text, `>= 3.0:1` `24dp+`/`18.66dp+ bold` large text and meaningful non-text marks across `bg` `#e8e8e8`, `mist` `#f4f4f2`, and `paper` `#ffffff`), the raw Figma hex is kept untouched in `design/tokens.v3.json` for decoration only, and the nearest hue-preserving passing token (`ghostLarge` `#767672`, `midText` `#686865`, `midMark` `#848480`, `goodTextOnBg` `#3c7428`, `billsFillMark` `#678a90`, `category.{groceries,health,eatingOut,fuel,pets}Mark`, `savingsRamp3` `#56933a`) is enforced by [`tool/check_contrast.py`](../tool/check_contrast.py) and catalogued in [`design_system_v3.md`](./design_system_v3.md) §3 for syncing back to Figma.

---

## Phase 1 Companion Decisions Recorded During `3.0.0-alpha.1`

- **Per-Person Local Home Layouts (`Schema v13`, 26 Nov 2026)**: `LocalHomeLayouts` stores widget order and per-widget options (such as pinned `Habit` streak ID) per member per home on the local device only—never written to `LocalOutboxEvents` or synced over the relay (`"<Name>’s Home stays as it is."`), while included in encrypted `.covebackup` exports and restores ([`HOME_LAYOUTS_V3.md`](./HOME_LAYOUTS_V3.md)).
- **Device-Local Home Photos (`V3.1d`, 25 Nov 2026)**: Couple photos on `V3PhotoWidget` live in `<ApplicationDocumentsDirectory>/v3_home_photos/` on the picking device only, not synced to the relay and not bundled into backups yet ([`HOME_PHOTOS_V3.md`](./HOME_PHOTOS_V3.md)).
- **The Home photo belongs to the home (`V3.10d`, 5 Dec 2026, Saba's finding 8)**: replaces the device-local rule above. Set, changed or removed on either phone, it shows on both; the last change wins. Shrunk to 1,000 px, metadata stripped, sealed at rest with the home file key, sent as numbered `home_photo_set` parts and `home_photo_removed`, never notifies, included in backups. Delete everything wipes only this phone's copy ([`HOME_PHOTOS_V3.md`](./HOME_PHOTOS_V3.md)).
- **`"Remind me tonight"` Scheduled at `9 PM` (`21:00`, confirmed 26 Nov 2026)**: Tapping `"Remind me tonight"` on Home's missed-payment card schedules one calm local notification at **`21:00` (`9:00 PM`)** today (`kMissedPaymentTonightReminderHour = 21`, toast `"Cove reminds you at 9 PM"`), matching the prototype (`ACT.remind`).
- **Invite link next to the code (`V3.10h`, 5 Dec 2026, Saba's finding 15, d27)**: a one-time link (7 days, once; a new link ends the old one; Saba can cancel it) beside the unchanged QR and 10-minute 6-digit code. The relay stores only the token's SHA-256; redeeming makes an ordinary code and the join runs the code flow with the two words and Saba's approval ([`INVITE_LINK_V3.md`](./INVITE_LINK_V3.md)).
- **The Welcome wheel (`V3.12g`, 6 Dec 2026, change 02)**: Welcome leads with what Cove is ("A shared diary for the two of you") and the three things it is for, money, loans and time, on an auto-turning wheel (2.6 s, 0.7 s turn). The wheel is one adjustable control for a screen reader, and it never turns by itself under a screen reader or Reduce Motion. PROPOSED, awaiting Saba: Start keeps today's wiring (home creation, then the invite) until sign-up arrives in Phase 20; Restore and Sign out sit as one quiet row under the note (NO-FRAME). Built from the prompt, the prototype (`wave5.js`) and the pack PNGs, not from the 692:… frames, which show a "Slide to start" control, no "Welcome to" and a burnt logo.
- **The loop between the names is burnt (`V3.12s`, 7 Dec 2026, Saba, item p12g; change log 13)**: only the loop in the Home header's Saba ∞ Ancy is burnt; the names stay graphite, and every other loop (Home tab, app icon, launch lockup, Welcome lockup) keeps its colour. The launch flight lands in burnt so the hand-off has no colour jump.
- **Thicker income graph lines, and "Spends" for "Others" (`V3.13a`, 7 Dec 2026, change log 12 and 26)**: the stepped graph (`V3SplitBars`; Money's "Where the income went", Income's "Where the pay goes", and All loans' "Loans by kind", which share the widget) draws 2 px lines with a 3 px gap, 5 px start to start, snapped to whole pixels; the rule stays 1 px; the last block's lines stop 2 px inside the rule's end; a thin block keeps one line only if 4 px stay clear before the next block, otherwise just its rule. The money-split slice for day-to-day spends is shown as "Spends" (graph, Expenses split, semantics); the enum name `MoneyOverviewSliceKind.others` and the test key `'other'` stay, and its label is display only. The "Others" heading on the Categories page was a different thing (it went with V3.14g's one "Yours" list). Income's graph keeps "Spend budget" (Figma 692:14685), which never said Others.
- **Item sheets everywhere, small choices as pop-ups (`V3.14j`, 8 Dec 2026)**: every item, to-dos included, opens as a sheet over its page. The view is read only, and the pencil turns the same sheet into the form. Delete sits at the end of Edit, asks once and offers Undo. Bottom sheets are kept only for item views, edit forms, multi-step adds and flows, and filters. Every confirm, picker and small choice is a centred `V3Popup`; `test/v3/v3_phase14_hardening_test.dart` keeps an allow list with reasons. Exceptions: a holding has no Delete (it is the sum of its SIPs and savings), a mood day has no Delete (not built), a paper and Delete everything have no Undo, and a plan's Cancel plan stays on the view (frame 692:35666). A Delete or Stop tap does not count as a change to the form.
- **Who pays reads the same on both phones (`V3.15a`, 8 Dec 2026, Saba: "id is best instead of you for saving, but in the front end it can be you")**: the payer's real user id in `paidBy` (or `'split'` for Both) is the single source of truth for who pays a bill, subscription, loan or SIP. `resolveWhoPaysForViewer` (`commitment_data.dart`) is the one rule: both words first, then a real id (you if it is the viewer's), then legacy `'partner'` / `'me'` relative to the row's creator, and only then the stored word, read as "you = the home creator". `resolveEffectiveWhoPays` is the same rule seen from the home creator. Forms still say "You" for the person holding the phone; writers store the chosen person's id and derive the `who_pays` word from it (home creator = `you`), so an older build stays right. Savings' `whoPutsIn` and `putInBy` words have no id and mean the same household reading (home creator = `you`); forms and displays turn them to and from the phone's side. PROPOSED, flagged: `split_json`'s `you` amount is the home creator's and `ancy` the other's. No stored row is rewritten (schema v22); an old row reads right because its id is preferred, and an edit re-derives the word.
- **One view switch, Together by default (`V3.15b`, 8 Dec 2026, change log 16, 25, 36, 66, 74; Phase 15 PROPOSED 3 and 4)**: one `V3View` (Together, the viewer, the partner) held in memory for the tab that is showing; `AppShell` puts it back on Together whenever the selected tab changes, so a pick holds inside a tab (Money to Bills to a bill) and nowhere else. Never saved on the phone and never synced; Calendar's old `v3_calendar_who_<id>` value is left on disk and no longer read. Habits keeps its own pick, starting on your own view, so opening it from anywhere shows yours and leaving it changes nothing behind it. Pages mount `V3ViewPill` in the header's trailing row and name a person's view with `viewSub`. The share rule lives once in `view_share.dart`: Together counts all, a person counts their own plus half of each joint item (a known real split wins, a legacy custom split keeps its saved amounts), and the home creator takes the odd paisa so both phones agree and the two people's totals add up to Together. Routines' Time bought shows in Together only. The old Time page (archived by change 39) has no who control and gets no pill here.
