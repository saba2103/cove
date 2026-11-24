# Cove v2 · hand-off pack

Cove is a shared home app for a couple: money (spends, bills, loans, savings) and time (plans, routines, habits) in one place both phones see.
v1 is already on Ancy's phone with real data in Google Drive. v2 is a redesign of everything, built on top of that.

**Rule one: v2 is an update, not a fresh start.** Keep the same app, the same Google sign-in and the same Drive data. Back the data up before any v2 build touches the phone (see `04-data-move/`).

## Read these first

1. `00-WHAT-CHANGED-AND-WHY.md`: the ideas behind v2 and every change it brings.
2. `05-build-plan/what-you-need.md`: every account, file, tool and decision needed before building.
3. `CLAUDE.md` (also `AGENTS.md`): the rules for the coding agent. Copy it to the project root.

## What's inside

| Folder | What it is | Read it when |
|---|---|---|
| `01-spec/` | What to build: pages, data, maths, states, copy. `reference/` holds the money research and the full design decisions log | Before planning |
| `02-design/` | Figma map, design tokens (JSON + CSS), fonts, icons, illustrations | Before building any screen |
| `03-prototype/` | The clickable prototype (open `index.html`) and its source | To see how a screen behaves |
| `04-data-move/` | Backing up v1, the v2 data layout on Drive, the v1 to v2 map | Before writing any data code |
| `05-build-plan/` | What you need, release order and rough time, prompts for the coding agent, QA checklist, open questions | To plan the work |
| `screens/` | Every prototype screen and sheet as a PNG, named by page | Quick visual reference |

## Where the truth lives

1. **Figma** is the source for how things look: https://www.figma.com/design/nWcjuUnrpWqYXzPkMZ4VfH/Cove
2. **The prototype** is the source for how things behave and for the maths: https://claude.ai/artifact/4FnzSzmHCCeMbVR5Qg399i (the same build is in `03-prototype/index.html`; it runs offline).
3. **`01-spec/`** explains both in words. If Figma and the prototype disagree, ask Ancy (a few of today's prototype changes are not in Figma yet, see `05-build-plan/open-questions.md`).

## How to start (first week)

1. Read this file, `00-WHAT-CHANGED-AND-WHY.md`, then `01-spec/01-product.md`.
2. Open `03-prototype/index.html` in Chrome. Use the **Try** list and the **Scenarios** (Today, Day one, Missed a payment, Over budget, Month end) in the side panel.
3. Look at v1's Drive files and fill in `04-data-move/v1-to-v2-map.md`.
4. Agree the release order in `05-build-plan/releases.md` with Ancy.
5. Copy this pack into the project at `docs/cove-v2-handoff/` and `CLAUDE.md` to the project root, then work through `05-build-plan/agent-prompts.md`.
6. Build Release 2.0 (foundations and the data move) on a **copy** of the data first.

## Things the prototype fakes (the real app must do them properly)

- **Dates.** The prototype runs on fixed demo days (Wed 21 Oct 2026, Mon 1 Jun for day one, and so on) and stores days as numbers. The real app uses real dates (ISO `YYYY-MM-DD`) and the phone's clock.
- **Two people.** The prototype is one phone pretending to be both. The real app needs two Google accounts, one shared home and sync (see `04-data-move/drive-layout.md`).
- **Some numbers are fixed.** The habit streak (17 days), worth-now values, the time bought hours and the Home headline weather are demo values. `01-spec/03-rules-and-maths.md` says how each is really worked out.
- **No reminders.** Push notifications, reminders and the "opens once on the 1st" report need real scheduling.
- **Photos and files.** Goal photos, receipts and documents are placeholders. Store them in Drive.
- **Fonts.** The prototype uses Space Mono from the web; the app uses **Space Mono Cove**, included in `02-design/fonts/` (`02-design/fonts.md`).

## People

- Design and product: Ancy (Figma, this pack).
- Build: you.
- Decisions still open are listed in `05-build-plan/open-questions.md`. Ancy answers those.

Pack made 24 Nov 2026 from the Figma file and prototype as they were that day.
