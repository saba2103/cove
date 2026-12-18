# Cove 3.1.0-alpha.13 (`3.1.0-alpha.13+27`) rollout note for Saba

*Release:* `3.1.0-alpha.13+27`. More › About Cove reads **`Version v3.1-alpha.13 (27)`**, and the old About reads `Cove v3.1-alpha.13 (27) · Designed for Two`.
*Database:* schema **v25** (V3.21q): `local_accounts` gains `account_type`, `account_note` and `is_joint`. The upgrade runs on the phone when Cove opens; it was tested on a copy of the realistic v24 phone (every row and file kept, the same figures as alpha.12).
*Supabase:* **nothing by hand** (A). One dashboard setting is needed for web sign-in (D.4).
*Branch:* `feature/v3-1`. alpha.13 is Phase 21b (V3.21m to V3.21t) on top of `9a4f75d7` (release: v3.1-alpha.12), plus its own release commit.
*APK:* `build/app/outputs/flutter-apk/app-release.apk`, **built with the web address** (B).
*Do the steps in this order.* Steps marked **CANNOT BE UNDONE** have no way back once done.

---

## A. Supabase by hand

**None.** The database change is local (schema v25 on each phone). No Phase 21b prompt wrote SQL, a migration or a function change (`git diff 9a4f75d7 -- supabase/` is empty). The account fields travel inside the encrypted account payload the relay already carries.

## B. The build commands

**Use this one** (it is the APK Claude built for this release):

```bash
flutter build apk --release --dart-define=COVE_WEB_ORIGIN=https://covepro.vercel.app
```

With the address:
- the QR on Invite your partner holds `https://covepro.vercel.app/join#c=<code>`, so any phone camera opens it;
- the 7-day invite link is `https://covepro.vercel.app/join#<token>`;
- the https App Link filter for `covepro.vercel.app/join` is merged into the manifest, so Android can open Cove for those links once it has verified the address (E).

**Without the address** (`flutter build apk --release`) the APK behaves as alpha.12: the QR holds the six digits, a phone camera does nothing with it, the invite link is `cove://join#<token>`, and there is no https filter. Everything else is the same.

The web build: `./build.sh` (what Vercel runs) reads the address from `tool/cove_web_origin.sh` and passes the same flag.

Check the manifest without building: `tool/check_app_links_manifest.sh`.

## C. Back up, then install in place on both phones. Never uninstall.

1. On each phone, open Cove, then More › Profile and settings › More settings › **Backup and restore**. Check that Google Drive is connected, tap **Back up now**, and wait until it says backed up today.

> [!CAUTION]
> Never run `adb uninstall com.app.cove` and never uninstall Cove from Settings. An uninstall wipes the database, the key, document files, Mood photos and voice notes.

2. **Ancy's phone needs at least 1 GB free outside Cove** (Settings › Storage).
3. Install:

```bash
adb devices -l
adb -s <saba_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
adb -s <ancy_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
```

Then open More › About Cove on each phone. The label goes from **`v3.1-alpha.12 (26)`** to **`v3.1-alpha.13 (27)`**.

## D. The web

1. **Deploy** the new web build to covepro.vercel.app (`product/WEB_BUILD.md`, "Deploying", as confirmed in V3.21m). Either:
   - **Dashboard:** push `feature/v3-1` (G), open the Vercel project › Deployments, find the `feature/v3-1` deployment of the release commit, ⋯ › **Promote to Production**; or
   - **CLI** from the repo root: `npm i -g vercel`, `vercel link` (once), then `vercel --prod` (builds from your local working tree with `./build.sh`).
   A push alone makes only a preview on the long, protected address; it does not change covepro.vercel.app.
2. **Check it is public:** open https://covepro.vercel.app in a **private window**. It must open with no Vercel login (the short production address is public; the long deployment address is behind Deployment Protection).
3. **What to expect:** the light splash (the Cove lockup on the light grey canvas), then "Sign in with Google". `https://covepro.vercel.app/join#c=123456` shows the invite landing page with "Open in Cove". The hosted file must answer `200` and `application/json`:
   ```bash
   curl -sI https://covepro.vercel.app/.well-known/assetlinks.json | grep -iE '^HTTP|content-type|location'
   ```
4. **Web sign-in:** add `https://covepro.vercel.app` to Supabase Auth's redirect URLs (dashboard › Authentication › URL Configuration). The web build sends Google sign-in back to its own address. This is a dashboard setting, not a migration; sign-in past Google could not be tested here.
5. What the web cannot do yet (it says "Available in the Cove Android app" or leaves the option out): Documents, Backups, document files in Export, Mood photos and voice notes, notifications and home-screen widgets, the QR camera on Join (the code field shows straight away).

## E. App Links

Follow `product/APP_LINKS_SETUP.md` ("Before the link works end to end" and section 4). After D and C, with the phone on USB:

```bash
adb shell pm verify-app-links --re-verify com.app.cove
adb shell pm get-app-links com.app.cove          # want: covepro.vercel.app: verified
adb shell am start -a android.intent.action.VIEW -c android.intent.category.BROWSABLE -d "https://covepro.vercel.app/join#c=123456"
adb shell am start -a android.intent.action.VIEW -d "cove://join#c=123456"
```

`1024` or `legacy_failure` means the file or the fingerprint is wrong. The file lists the debug key of this Mac (`8F:F2:0D:1D:…:9B:E4`); an APK built on another Mac needs that Mac's fingerprint added.

## F. What to try on two phones

1. **Free together at a few times of day.** With plans on both calendars, look at the widget in the morning, around midday and in the evening: it shows the window you are both free as a range ("1 to 5 PM"), keeps it while it runs, then moves to the next. With no window left it says "0 min". Note that the headline still counts from now ("Free together from 1:00.") while the widget keeps the window's start (V3.21o point 1).
2. **The bell and its dot.** On Ancy's phone add a spend. On yours, the bell in Home's header shows a small dot; tap it: Activity opens and the dot goes. Your own changes never light it.
3. **An account with Type, Note and Joint owner.** Add a bank account on your phone: Type Salary, Whose Joint. Then Edit it and add a Note. On Ancy's phone it shows as "JOINT SALARY ACCOUNT" with both photos, "Saba and Ancy" under NAME, and in both your views. Change the Note on her phone; it changes on yours.
4. **The word Documents, in the singular.** Home's Documents widget with none ("Add a document"), More ("Add your first document"), the add and edit sheets ("Save document", "Edit document"), Privacy ("You pick who sees each document").
5. **The QR from a phone camera.** Invite your partner › show the QR; scan it with another phone's camera: it opens `covepro.vercel.app/join`, then Cove once E says verified (the browser landing page before that).
6. **The web page on a laptop and on a phone.** https://covepro.vercel.app in a laptop browser and in a phone browser: the splash, then Sign in with Google.

## G. For your review

- Screens and words built without a design: `review/unframed-screens/phase21b/phase21b-list.md` (also `build/reports/V3.21b_unframed.md`), 11 items. Item 8: a 40-character Note is cut off in the Edit account field.
- Wording for Ancy to confirm: **`build/reports/V3.21t_wording.md`** (every new Phase 21b string, with the seven PROPOSED choices at the top).
- The singular-to-document list, for Ancy's frames: **`build/reports/V3.21s.md`**.
- The PROPOSED choices 1 to 7 at the top of `product/PROMPTS-V3-PHASE21B.md`.

## H. Still yours

1. **Terms and Privacy policy text**, after the landing page.
2. **Cleanup of what the server keeps after Delete everything** (the home, both member rows, events, deliveries, push tokens, the avatar), before `1.0.0-beta.1`.
3. **The late offline Delete-everything ask** (V3.21k): an ask queued offline and sent after its 7 days reaches the partner as a fresh ask. Only if you want it fixed.
4. The alpha.12 and alpha.13 reviews and Ancy's wording lists.

## I. The Git part

Checked with git on 18 Dec 2026: alpha.1 to alpha.12 are tagged; `v3.1.0-alpha.12` and `origin/feature/v3-1` are at `9a4f75d7`; `main` and `origin/main` are still at `289bd87a` (alpha.11), on purpose. **`main` moves only after your review of alpha.12 and alpha.13 passes**; nothing below touches it.

### 1. Tag alpha.13 on the release commit (local, can be undone)

```bash
cd ~/Documents/Personal/Antigravity/Cove
A13=$(git log --format=%h -1 --grep "release: v3.1-alpha.13$" feature/v3-1)
git log --oneline -1 $A13                          # release: v3.1-alpha.13
git tag -a v3.1.0-alpha.13 -m "Cove 3.1.0-alpha.13" $A13
git tag --points-at $A13                           # v3.1.0-alpha.13
```

Undo: `git tag -d v3.1.0-alpha.13`.

### 2. Push the branch and the tag. CANNOT BE UNDONE.

Once on GitHub, others can see them, and Vercel makes a preview of the branch. A pushed tag can be deleted, but anyone who fetched it keeps it. You do these; Claude did none.

```bash
git push origin feature/v3-1
git push origin v3.1.0-alpha.13
```

Check afterwards:
- `git rev-parse feature/v3-1 origin/feature/v3-1` prints the same hash twice.
- `git ls-remote --tags origin 'v3.1.0-alpha.*'` shows all thirteen tags.

### 3. Later, after both reviews pass

```bash
git merge-base --is-ancestor main feature/v3-1 && echo fast-forward   # must print fast-forward
git branch -f main v3.1.0-alpha.13
git push origin main                               # CANNOT BE UNDONE
```
