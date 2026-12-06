*6 Dec 2026: the build this note describes is now labelled `3.0.0-alpha.9+14` (About `Cove v3-alpha.9 (14)`); its tag step was withdrawn, and no `v3.0.0` tag exists.*

# Cove 3.0.0 (`3.0.0+14`) rollout note for Saba

*Release:* `3.0.0+14` (About shows `Cove v3 (14) · Designed for Two`)
*Database:* schema **v22**, unchanged since beta 2. No migration runs on install.
*APK:* `build/app/outputs/flutter-apk/app-release.apk`
*Do the steps in this order.* Steps marked **CANNOT BE UNDONE** have no way back once done.

---

## 1. Back up now, on both phones

1. Open Cove, then More › your photo › Profile and settings › **Backup and restore**.
2. Check that Google Drive is connected and the recovery passphrase is set.
3. Tap **Back up now** and wait until Last backup shows today.
4. Do the same on Ancy's phone.

## 2. Install in place on both phones. Never uninstall.

> [!CAUTION]
> Never run `adb uninstall com.app.cove`, never uninstall Cove from Settings, and never run `flutter drive` against a phone without `--keep-app-running`. An uninstall wipes the database, the encryption key, paper files, Mood photos and voice notes, and Home photos.

**Ancy's phone needs at least 1 GB free outside Cove** (Settings › Storage) before the install.

```bash
adb devices -l
adb -s <saba_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
adb -s <ancy_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
```

Check afterwards: About reads `Cove v3 (14)` on both; Home, Money, Time and More open; a spend added on one phone shows on the other.

## 3. Supabase: migrations and the function

No prompt has written anything to the live project, so the repo cannot tell which of these you have applied yourself. Tick off what you have done; apply the rest in the Supabase SQL editor, in this order.

| # | File | Needed for | Applied by a prompt |
|---|---|---|---|
| 1 | `supabase/migrations/20261126000000_v3_budget_month_events.sql` | an index and a comment only | no |
| 2 | `supabase/migrations/20261127000000_v3_income_events.sql` | an index and a comment only | no |
| 3 | `supabase/migrations/20261128000000_v3_reports_and_allocations_events.sql` | comment only | no |
| 4 | `supabase/migrations/20261128120000_v3_commitments_events.sql` | comment only | no |
| 5 | `supabase/migrations/20261202000000_v3_accounts_events.sql` | comment only | no |
| 6 | `supabase/migrations/20261203000000_v3_savings_events.sql` | comment only | no |
| 7 | `supabase/migrations/20261204000000_v3_time_events.sql` | comment only | no |
| 8 | `supabase/migrations/20261205000000_v3_more_events.sql` | comment only | no |
| 9 | `supabase/migrations/20261206000000_v3_invite_links.sql` | **the invite link** (create, cancel, look up, redeem). Without it the link fails, and Delete everything says the link "may still work" | no |

Numbers 1 to 8 are not needed for sync to work (`event_type` is plain text). Number 9 is the one that matters. Phase 11 added no migration.

**Function:** `supabase/functions/notify-partner/index.ts`. Its last change is V3.11d (`home_photo_order` made silent). V3.11i and V3.11j changed nothing in it. If you redeployed it after beta 3, it is current; if not:

```bash
supabase functions deploy notify-partner
```

Check afterwards: reorder Home photos on one phone; the other phone gets no push.

## 4. Merge `feature/v3` into `main` and tag `v3.0.0`

`main` is at `84eed235`, the point `feature/v3` started from, so this is a fast-forward.

```bash
cd ~/Documents/Personal/Antigravity/Cove
git switch main
git merge --ff-only feature/v3
git tag -a v3.0.0 -m "Cove 3.0.0"
git log --oneline -1 main      # the release: v3.0.0 commit
git tag --points-at main       # v3.0.0
```

Local only, so it can still be undone (`git switch main && git reset --hard 84eed235 && git tag -d v3.0.0`).

## 5. Force-push the rewritten history — **CANNOT BE UNDONE on GitHub**

On 3 Dec the local history was rewritten (every commit now carries `saba2103 <sabarathinamk@gmail.com>`; 317 commits locally, 238 in the backup). Origin still has the old commits.

> [!CAUTION]
> **Do not `git pull` or `git fetch` + merge from origin before this step.** That would bring the old commits back into your local branches.
> The safety backup `Claude outputs/backup-pre-rewrite-2026-12-03.git` (and `refs-before-remap.tgz`, `commit-map-old-to-new.txt` next to it) stays until the check below passes.

```bash
git push --force --all origin
git push --force --tags origin
```

`--all` pushes every local branch (`main`, `feature/v3`, `feature/drive-backup`, `feature/v1-calendar-first-restructure`, `feature/v2-design-system-revamp`, `archive/00-v0-dashboard`, `archive/01-v1-calendar-first`). A branch that exists only on origin is not touched; delete it there by hand if it holds old commits (`git ls-remote --heads origin` lists them).

Check afterwards (all must hold):

```bash
git fetch origin
# every local branch and tag matches origin
for b in $(git for-each-ref --format='%(refname:short)' refs/heads); do
  [ "$(git rev-parse $b)" = "$(git rev-parse origin/$b)" ] && echo "ok $b" || echo "DIFFERENT $b"
done
git ls-remote --tags origin | grep -c refs/tags     # same count as: git tag | wc -l
# no commit reachable from origin has the old author
git log --remotes=origin --format='%ae' | sort -u   # only sabarathinamk@gmail.com
```

On GitHub, open a commit page of `main`: the author shows the new identity.

## 6. Check the Vercel web build after the push

`vercel.json` turns off auto-deploys from `main`, so trigger it from the Vercel dashboard (Deployments › Redeploy, or a deploy of `main`) or with `vercel --prod` if you use the CLI. The build runs `./build.sh` (`flutter build web --release`) and serves `build/web`.

Check afterwards:
- The build log ends with "Build complete!" and the deploy is Ready.
- The site opens to the sign-in screen; Google sign-in returns to the site (its origin must be in Supabase › Auth › Redirect URLs).
- The web app shows **v2** until "Try the new Cove" is turned on in Profile (release builds start with the v3 flag off; the browser remembers the choice).
- Locally (V3.11k): `./build.sh` exited 0 in 62 s and `build/web` is 55 MB (main.dart.js 8.9 MB, CanvasKit 37 MB). Before V3.11k the web build had failed since 25 Oct (also on `main`, so the last Vercel deploys could not have built); V3.11k fixed it. The scan found no service role key, private key, key material or invite token; the only keys in it are the public Supabase publishable key and the Firebase API key (step 7).

What the web build does not do, so you are not surprised:
- **No notifications.** No push, no local reminders (payday, bills, routines, mood, papers).
- **No papers or their files.** Papers read "Available in the Cove Android app"; Export has no files option.
- **No photos or voice notes on disk.** Home photos, Mood photos and voice notes need the phone's file storage; on the web they do not show or save.
- **No backup and restore.** The row reads "Available in the Cove Android app".
- **No screenshot block, no home-screen widget.** Joining starts on typing the code; "Scan with webcam instead" is offered.
- **Sign-in** returns to the site's address, not the app link. The data lives in this browser only (it is a separate device); clearing site data clears it.
- **Invite link:** the site is where a link opens (`/join#…`) once `COVE_WEB_ORIGIN` is set for the phone builds; the APK in this release has no `COVE_WEB_ORIGIN`, so links fall back to the app scheme.

## 7. Restrict the Firebase keys

`lib/firebase_options.dart` (web, android and ios) and `android/app/google-services.json` all use **one** API key, `AIzaSyAH_…Rh8`. It is public by design, but unrestricted. Restricting that one key to Android apps would break Firebase on the web build, so:

1. Google Cloud console › APIs & Services › Credentials, for the Firebase project in `google-services.json`. Open the key.
2. **API restrictions:** "Restrict key" to the APIs Firebase uses here: Firebase Installations API, Firebase Cloud Messaging API (FCM Registration API). Save. This is safe for both phone and web.
3. **Application restrictions** (stricter, optional): create a second key for the web restricted to "Websites" (your Vercel domain), put it in `firebase_options.dart`'s `web` block (a code change for a later update), and only then restrict this key to "Android apps", package `com.app.cove`, with the SHA-1 of the release keystore (`keytool -list -v -keystore <keystore> -alias <alias>`).

Check afterwards: on both phones, do something the other phone is notified about (a time ask); the push arrives. If not, loosen the restriction again (this step can be undone).

## 8. Optional: ask GitHub Support to purge the old commits

After a force-push, old commits stay reachable on GitHub by hash (and in any fork or pull request) until GitHub runs garbage collection. If you want them gone: GitHub Support › "Remove cached views / sensitive data", naming `saba2103/cove`, and say the history was rewritten and force-pushed on <date>. Attach `commit-map-old-to-new.txt` if they ask which commits.

Check afterwards: an old commit URL (any left-hand hash in `commit-map-old-to-new.txt`) returns 404.

## 9. Delete the backup last — **CANNOT BE UNDONE**

Only after step 5's check passed (and step 8, if you did it):

```bash
cd ~/Documents/Personal/Antigravity/Cove
rm -rf "Claude outputs/backup-pre-rewrite-2026-12-03.git" "Claude outputs/refs-before-remap.tgz"
```

Keep `commit-map-old-to-new.txt` if you want to look up an old hash later.

---

## Decisions still open
- The PROPOSED and NO-FRAME items from V3.11i and V3.11j: `build/reports/V3.11_unframed.md` rows 21 to 25 (also in `review/unframed-screens/phase11/phase11-list.md`).
- Whether Replace on a Home photo keeps its position (built: keeps it).
- The Delete everything result keeps the title "Delete everything?".

## What waits
3.1 and 3.2 are separate updates: trying the invite link with a spare phone, Who pays it on bills, the redrawn artwork, Mood sharing.
