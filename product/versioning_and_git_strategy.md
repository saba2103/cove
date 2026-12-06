# Cove Product Engineering: Versioning Nomenclature, Git Tags & Archive Strategy

This document serves as the permanent reference and decision record for Cove's release nomenclature, semantic versioning standards, Git tagging conventions, and architectural backup/archive branch strategies.

---

## 1. Versioning Nomenclature & Philosophy

### 1.1 Semantic Versioning (SemVer) Structure
Cove follows the industry-standard Semantic Versioning 2.0 specification paired with Flutter's build number scheme:

$$\mathbf{MAJOR.MINOR.PATCH - PHASE.ITERATION + BUILD}$$

$$\text{Example: } \mathbf{1.0.0-alpha.1+1}$$

#### Anatomy Breakdown (`1.0.0-beta.2+15`):
- **`MAJOR` (`1`)**: Incremented when there is a major architectural overhaul, paradigm shift, or breaking data/UI restructuring (e.g. transitioning from the pre-v1 Dashboard era to the v1 Calendar-First Sanctuary).
- **`MINOR` (`0`)**: Incremented when new functional modules or substantial features are introduced in a backwards-compatible manner (e.g. adding the EMI Tracker, Routine System).
- **`PATCH` (`0`)**: Incremented for bug fixes, performance hardening, and polish passes that preserve existing functionality.
- **`PHASE` (`alpha` / `beta` / `rc`)**: Declares the operational readiness and user cohort of the release.
- **`ITERATION` (`1`, `2`, ...)**: Increments sequentially within that phase as fixes and iterations are shipped to that cohort.
- **`+BUILD` (`+1`, `+2`, ...)**: A strictly monotonic positive integer (`versionCode` on Android, `CFBundleVersion` on iOS). App Stores require this number to increase with every uploaded binary, completely independent of the display version.

---

### 1.2 Engineering Format vs. Consumer Display Format

| Context | Format | Example | Where Used |
|---|---|---|---|
| **Build & App Stores** | Full SemVer + Build | `1.0.0-alpha.1+1` | `pubspec.yaml`, Android Gradle, iOS Info.plist, TestFlight, Play Console |
| **In-App Display** | Clean Dropped `.0` | `v1.0-alpha.1 (1)` | About Cove screen, Settings, Profile footer |
| **Changelog & Timeline** | Curated Release Tag | `v1.0-alpha.1`, `v0.6-alpha` | `kChangelogItems`, What's Fresh modal, Release Notes |

> **Cove v3 labels (Saba, 6 Dec 2026; supersede the 24 Nov rule).** `MAJOR.MINOR.PATCH[-stage.N]+BUILD`. **alpha** until launch (builds only Saba and Ancy run), **beta** from launch (first public build `1.0.0-beta.1`), no suffix = stable. Display drops a zero patch and a zero minor: `3.0.0-alpha.9` → `v3-alpha.9`, `3.1.0-alpha.1` → `v3.1-alpha.1`, `1.0.0` → `v1`. The build once called `3.0.0+14` is `3.0.0-alpha.9+14`; 3.1 builds are `3.1.0-alpha.N`, 3.2 builds `3.2.0-alpha.N`. `displayVersion()` in `tool/check_version.dart` is the rule.

> **Design Note (Apple / Spotify convention)**: In human-facing surfaces, trailing zero patches are dropped (e.g., `v1.0` instead of `v1.0.0`) to keep the typography calm, uncluttered, and editorial.

---

### 1.3 The Three Product Lifecycle Phases

```mermaid
flowchart LR
    A["Alpha (-alpha.N)<br/>Founders & Partner"] --> B["Beta (-beta.N)<br/>Waitlist Cohort (10-50)"]
    B --> C["Release Candidate (-rc.N)<br/>Store Review Ready"]
    C --> D["Stable (v1.0.0)<br/>Public App Store Launch"]
```

#### 1. Alpha (`-alpha.N`) — Current Phase
- **Target Audience**: Founders (Saba & partner), plus 1–2 close household testers.
- **Purpose**: Rapid product iteration, live daily dogfooding, database schema migrations, and end-to-end sync stress testing.
- **Guarantees**: Zero-knowledge E2EE works, local SQLite persistence is active, but UI layouts and navigation paradigms may undergo radical shifts.
- **Naming**: `v0.1-alpha` through `v0.6-alpha`, currently **`v1.0-alpha.1`**.

#### 2. Beta (`-beta.N`)
- **Target Audience**: Private waitlist (10–50 households / couples).
- **Trigger**: When the core Calendar-First operating system, two-tick sync, offline reliability, and backup mechanisms have completed weeks of error-free daily use without a single desync.
- **Purpose**: Verify device fragmentation across diverse Android/iOS hardware, test edge-case network transitions (airplane mode, spotty cellular, battery saver kills), and validate partner onboarding flows.
- **Naming**: `v1.0.0-beta.1`, `v1.0.0-beta.2`, etc.

#### 3. Release Candidate (`-rc.N`) & Stable (`v1.0.0`)
- **Target Audience**: Public App Store & Google Play Store release.
- **Trigger**: Beta cohort reports zero data loss, crash-free session rate > 99.8%, and partner sync latency is under 1 second.
- **Naming**: `v1.0.0` (Stable public release).

---

### 1.4 App Store Version Independence
- **Starting Version**: There is **no requirement** to launch in the Play Store or App Store at `0.0.1`.
- Production apps can debut publicly on day 1 as **`v1.0.0`** (with build code `+1`).
- All internal engineering prototypes (`v0.1-alpha` through `v0.6-alpha`) and private test builds (`v1.0-alpha.N`) remain internal milestones and git milestones.

---

## 2. Cove's Historical Timeline & Alpha Progression

Every historical milestone in Cove's development was retroactively systematized under the `-alpha` taxonomy to accurately document that each step was tested live by the founders:

```
v0.1-alpha ──> v0.2-alpha ──> v0.3-alpha ──> v0.4-alpha ──> v0.5-alpha ──> v0.6-alpha ──> v1.0-alpha.1 ──> v1.0-alpha.2 ──> v2.0-alpha.1
(Foundation)   (E2EE Sync)    (Modules)      (Rhythms)      (Ergonomics)   (Helicopter)   (Calendar-First)  (Drive Backup)   (Design System)
```

### Milestone Ledger

| Version | Release Date | Key Features & Architectural Milestones |
|---|---|---|
| **`v0.1-alpha`** | Sep 5, 2026 | **Foundation & Design System**: Drift SQLite on-device database, local-first reactive architecture, Bodoni Moda & General Sans typography, obsidian teal & linen oat palette. |
| **`v0.2-alpha`** | Sep 10, 2026 | **Zero-Knowledge Sync & Pairing**: Libsodium `crypto_secretbox_easy` client-side encryption, Supabase realtime outbox, QR home key exchange, two-tick sync. |
| **`v0.3-alpha`** | Sep 16, 2026 | **Shared Household Modules**: Shared lists with cross-partner checkmarks, multi-currency expenses with category tags, recurring subscriptions with monthly amortizations. |
| **`v0.4-alpha`** | Sep 17, 2026 | **Daily Rhythms & Indian Numbering**: Habit tracking with partner cheering, streak calculations, Indian numbering localization (`1,00,00,000`), strict month calendar bucketing. |
| **`v0.5-alpha`** | Sep 17, 2026 | **Domestic Ergonomics & Sync Hardening**: Partner activity attribution, silent background sync, soft-delete tombstone ledger, self-healing symmetric keys. |
| **`v0.6-alpha`** | Sep 17, 2026 | **Commitments Helicopter View & Profile Studio**: 12-month commitment projections, smart decimal rendering, custom avatar presets, user initials badge. |
| **`v1.0-alpha.1`** | Sep 19, 2026 | **Calendar-First Sanctuary Architecture**: Replaced standalone dashboard with calendar agenda hub, Today morning briefing, EMI Tracker with loan foreclosure and multi-select burden simulation, persistent delivery reconciliation, and direct push notification routing. |
| **`v1.0-alpha.2`** | Oct 22, 2026 | **Encrypted Drive Backup**: End-to-end encrypted household snapshot backup (`68d4922`, `6a02109`) with Argon2id passphrase-derived keys (AES-256-GCM envelope), Google Drive `appDataFolder` storage, atomic SQLite + key + preference restore with post-restore Supabase log catch-up, and nightly automatic WorkManager backup schedule. |
| **`v2.0-alpha.1`** | Oct 28, 2026 | **The Design System**: W3C DTCG design token pipeline (`design/tokens.json` → generated `cove_tokens.dart`), WCAG AA contrast across light and dark modes, `PlusJakartaSans` & `LibreBodoni` (native `₹`), paper-and-ink slips (`CoveTicket`, `CoveReceipt`, `CoveVoucher`, `CoveBand`, `CoveHabitCard`, `CoveNote`, `CoveDial`), 17 screens rebuilt on `CovePage`/`CoveSheet`/`CoveDetailSheet`/`CoveFloatingBar` with deterministic `CoveLetterComposer`, one-question-at-a-time `AddFlow` with `LastAddStore`, `CoveShape` 100% squircles with `SquirclePathCache`, `CoveNotificationDescriber` & 60s list coalescing, 4 Android home-screen widgets (`Day Arc`, `Slip`, `Ledger`, `Day Sheet`) with durable `WidgetTickIntentLog` & single-transaction outbox commits, `PendingDeleteService` deferred undo, Drift v12 schema (event/task/routine owners, two-lane `RoutineScreen`, `local_pets` & `local_pet_tags`), and automated quality gates. |
| **`v3-alpha.1`** (`3.0.0-alpha.1+3`, `feature/v3`) | Nov 26, 2026 | **Ancy's Cove (v3 Light-Only Rebuild — Phases 0 & 1: Foundation, Shell & Home)**: Light-only v3 token pipeline (`design/tokens.v3.json` → `lib/v3/theme/v3_tokens.dart`), `Urbanist` + custom `SpaceMonoCove` (native `₹`), WCAG 2.2 AA contrast substitution table (`product/design_system_v3.md`), zero-tolerance `lib/v3/**` style gate, core squircle surfaces + 9 pure charts + 46 `V3Icons` + `V3Illustration`, `V3Shell` + `V3Nav` behind the persisted `v3Shell` (`"Try the new Cove"`) flag, `V3Home` (`composeHomeHeadline`, 7 live widgets, device-local `Photo` widget, pinned `V3MissedPaymentCard` with `9 PM` / `21:00` tonight reminder), Edit Home + Add a widget backed by local-only Drift **schema v13** (`LocalHomeLayouts`, included in encrypted backups), `200%` text reflow, and `< 16ms` profile frame times (`product/V3_DECISIONS.md`, `product/ROLLOUT_V3_ALPHA1.md`). |
| **`v3-alpha.2`** (`3.0.0-alpha.2+4`, `feature/v3`) | Nov 27, 2026 | **Ancy's Cove (Phase 2: Budgets, Add a Spend & Spends)**: Additive Drift **schema v14** (`LocalBudgetMonths`) for per-month and per-category budgets with carry-forward and untouched historical months, encrypted `budget_month_*` relay sync + `.covebackup` support, `V3AddFlow` (`+` picker, `Add again`, two-step `Add a spend` with `V3Keypad`, live budget notes, `When` & `Note` sheets, `"Discard this?"`, and `"Added already?"` same-spend guard), `V3SpendsPage` (`V3ArcGauge.spend`, `Who spent`, `Categories` / `Daily` / lazy `All` tabs, `Category detail`, `Day sheet`, `Spend detail`, single-sheet `Edit spend`, deferred `Delete` with `3.2s` `Undo`, local debounced `Search`, `Filter`, `Month picker`, `Budget setup`, Day-one onboarding, and one-shot `Budget held` celebration), accessibility/contrast/`200%` text-scale/`320–840dp` hardening, and `< 16ms` `400`-spend performance (`product/BUDGETS_V3.md`, `product/SPENDS_V3.md`, `product/ROLLOUT_V3_ALPHA2.md`). |
| **`v3-alpha.3`** (`3.0.0-alpha.3+5`, `feature/v3`) | Nov 28, 2026 | **Ancy's Cove (Phase 3: Income, Money Overview, Monthly Report & Give It a Job)**: Additive Drift **schema v15** (`LocalIncomes`, `LocalIncomeAmounts`, `LocalIncomeReceipts`) & **schema v16** (`LocalMoneyDateMarks`, `LocalPayAllocations`) with encrypted relay sync + `.covebackup` support, `V3IncomePage` + `V3AddIncomeSheet` / `V3EditSalarySheet` (dated raises preserving past months) / `V3EditOneTimeIncomeSheet`, `V3MoneyPage` overview on `V3NavPlace.money` with `V3SplitBars` and Home-synced status cards, unstored `reportFor(month)` + `V3MonthReportSheet` with two-person `"Money date"` (`Mark as seen` + `Undo`) and post-celebration one-shot auto-open, `V3GiveItAJobSheet` & Home payday/month-end/Day-one cards (gated behind `v3HasSavingsGoalsProvider` until Phase 6), live `"Money left"` on the Add keypad & `"FROM YOUR PAY"` in Budget setup, `200%` text-scale / `320–840dp` hardening, and `< 16ms` `400`-spend + `24`-month-income performance (`product/INCOME_V3.md`, `product/ROLLOUT_V3_ALPHA3.md`). |
| **`v3-alpha.4`** (`3.0.0-alpha.4+6`, `feature/v3`) | Dec 1, 2026 | **Ancy's Cove (Phase 4: Bills, Subscriptions & Loans)**: Additive Drift **schema v17** (`20` nullable commitment columns on `LocalSubscriptions` + `LocalCommitmentPayments`, non-destructive `v15`/`v16 -> v17` back-fill with deterministic kind/loan-type inference and `inferred` paid history, leaving savings commitments untouched until Phase 6) with encrypted relay sync + mixed `v16`/`v17` compatibility + `.covebackup` support, `V3BillsPage` + `V3BillSheet` (`Monthly bill` / `Subscription`, day-dot calendar, `"Still using?"`, price-change notice, yearly monthly set-asides), `V3LoansPage` (`V3LoansPayoffCurve`, `Share of your pay`, `Your plan` & rolled-EMI simulation), `V3AllLoansPage`, `V3LoanPage` (auto-debit, by-you, card EMI), `V3LoanSheet`, `V3CloseEarlyPage` + `V3MarkLoansClosedSheet` (`Undo` + same-day `Reopen`), `V3DidYouPaySheet` + calm reminders + app-open auto-marking, silent queued celebrations (`Every bill is paid`, `Loan closed`, `Loan-free`), `200%` text-scale / `320–840dp` hardening, and `< 16ms` `p90` `40`-loan × `60`-month performance (`product/COMMITMENTS_V3.md`, `product/ROLLOUT_V3_ALPHA4.md`). |
| **`v3-alpha.5`** (`3.0.0-alpha.5+7`, `feature/v3`) | Dec 2, 2026 | **Ancy's Cove (Phase 5: Accounts & Cards)**: Additive Drift **schema v18** (`LocalAccounts` with strict 4-digit `last4` `CHECK`, `LocalStatementChecks` with `UNIQUE(account_id, statement_on)`, nullable `LocalExpenses.accountRef`, zero back-fill on existing rows) with encrypted relay sync + mixed `v17`/`v18` compatibility + `reconcileUnprojectedV18AccountEvents` + `.covebackup` `v15`/`v16`/`v17 -> v18` restores, reusable `V3AccountChips` & `V3AccountSheet` (Add/Edit bank & card, stop tracking vs unlinked delete, `"Link N EMIs to <Card>?"` offer), account/card chips across Add/Edit Spend, Spend detail, Search & Filter, Bills, Subscriptions, Loans, Loan detail pages, `Mark as closed`, and Income sheets, `V3AccountsAndCardsPage` (populated & Day one), `V3CardPage` + `V3StatementCheckSheet` (`"It matches"` & `"Something's off"` missing-spend hand-off), `V3BankAccountPage` (`"Keep in here"` + Monday-first dark-day calendar excluding Phase 6 SIPs), 3 calm non-red reminders (`Card statements`, `Card bills due`, `Bank top-ups`), `200%` text-scale / `320–840dp` hardening, and `< 16ms` (`0` frames over `16ms`) performance across `15` accounts, `400` card spends, `40` auto-debits, and `6`-card Add spend (`product/ACCOUNTS_V3.md`, `product/ROLLOUT_V3_ALPHA5.md`). |
| **`v3-alpha.6`** (`3.0.0-alpha.6+8`, `feature/v3`) | Dec 3, 2026 | **Ancy's Cove (Phase 6: Savings)**: additive Drift **schema v19** (saving kinds, goals, SIP details, entries and typed values; no back-fill, folio last four only), the Savings page (Goals and Portfolio tabs, Day one), goal and kind pages, Add SIP / One-time / New goal, Did you put it in, the missed saving, Update values, Bring in what you have, the goal-reached and fund-full celebrations, and Savings switched on in Money, Income, Home, the report, the loan-free card and the bank page (`product/ROLLOUT_V3_ALPHA6.md`). |
| **`v3-alpha.7`** (`3.0.0-alpha.7+9`, `feature/v3`) | Dec 3, 2026 | **Ancy's Cove (Phase 7: Time)**: additive Drift **schema v20** (plan big day, reminder and days; asks; routine frequency, ticks, skips and owner overrides; habit when, reminder, with both, pause and stop; rest days; time bought on bills), the Time page, Calendar Day / Week / Month with who is shown, Add plan, plan and routine sheets, Ancy asked you and clashes, Routines, Hand it over, Time bought, Habits with rest days, Add habit and Habit sticks, and Time switched on in Home, Money and notifications (`product/ROLLOUT_V3_ALPHA7.md`). |

---

## 3. Git Tags, Archive Branches & Backup Strategy

### 3.1 The Golden Rule: Zero-Destruction Architecture
When undergoing architectural transformations (such as replacing the v0.6 Dashboard with the v1.0 Calendar-First Sanctuary), code must **never be deleted without creating permanent, immutable snapshots**.

---

### 3.2 The Pre-Overhaul Snapshot Artifacts
Before executing the Calendar-First restructure at commit `d708e56`:

1. **Git Tag**:
   ```bash
   git tag -a v0.6-alpha-dashboard -m "Snapshot of v0.6-alpha before calendar-first restructure"
   ```
   - **Purpose**: Creates an immutable point-in-time reference directly in git history. Tags cannot be modified accidentally and can be checked out at any second.

2. **Archive Branch**:
   ```bash
   git branch archive/00-v0-dashboard d708e56
   ```
   - **Purpose**: Preserves the complete, buildable pre-restructure application tree in an isolated named branch.

---

### 3.3 Archive Branch Naming Conventions
For all future major overhauls, archive branches follow a chronological zero-padded numbering pattern:

```
archive/00-v0-dashboard
archive/01-v1-calendar-first
archive/02-v2-...
```

#### Benefits:
- Running `git branch -a` or viewing branches in GitHub/IDE automatically sorts archive snapshots in exact chronological order.
- Provides a clear safety net where legacy UI screens, widgets, and business logic can be referenced or revived without digging through raw commit hashes.

---

### 3.4 Active Development & Main Branch Flow

```mermaid
gitGraph
    commit id: "c1f45eb (v0.5)"
    commit id: "d708e56 (v0.6)" tag: "v0.6-alpha-dashboard"
    branch archive/00-v0-dashboard
    checkout main
    branch feature/v1-calendar-first-restructure
    commit id: "53e7f79 (v1-arch)"
    commit id: "326992d (emi-overview)"
    commit id: "2934a21 (emi-foreclosure)"
    commit id: "af8f80d (two-tick-sync)"
    commit id: "439bb13 (notif-routing)"
    checkout main
    merge feature/v1-calendar-first-restructure id: "439bb13 (main)"
```

- **`main`**: The single source of truth for production-ready code. Pushing to `origin/main` normally triggers Vercel to build and publish Flutter Web (`./build.sh`); as of `v2.0-alpha.1` (Oct 28, 2026), web deploys on `main` are paused via `"git": { "deploymentEnabled": { "main": false } }` in `vercel.json` until the web redesign pass.
- **`feature/*`**: Dedicated feature branches where extensive development, testing, and multi-device APK builds are validated before merging.
- **Fast-Forward Merges (`--ff-only`)**: When history is linear, fast-forward merges keep the commit graph clean, traceable, and bisectable.

---

### 3.5 Recovery Playbook: How to Access or Restore Archived Code

#### Scenario A: Inspect or run the legacy Dashboard code
```bash
# Checkout the archived dashboard branch in a detached or temporary state
git checkout archive/00-v0-dashboard

# Run tests or launch the legacy app
flutter run
```

#### Scenario B: Extract a single legacy widget or controller into the current branch
```bash
# Checkout just the specific legacy file from the archive tag into your current branch
git checkout v0.6-alpha-dashboard -- lib/features/dashboard/dashboard_screen.dart
```

#### Scenario C: View difference between legacy dashboard and current architecture
```bash
git diff v0.6-alpha-dashboard..main --stat
```

---

## 4. Single Source of Truth Synchronization Checklist

Whenever a new version or phase iteration is declared, the following files **must be updated in lockstep**:

1. **`pubspec.yaml`**:
   - `version: X.Y.Z-phase.N+BUILD` (e.g. `1.0.0-alpha.1+1`)
2. **`lib/features/changelog/changelog_models.dart`**:
   - `kCoveCurrentAppVersion`: Update to the active version string (e.g. `'1.0.0-alpha.1'`).
   - `kChangelogItems`: Add or update the latest item with its human-readable release date, category, outcome statement, and technical highlights.
3. **`lib/features/home/about_cove_screen.dart`**:
   - Ensures UI displays the exact version and build code to users.
4. **Git Tag**:
   - Run `git tag -a vX.Y-phase.N -m "Release description"` and push tags with `git push origin --tags`.
