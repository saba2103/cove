# Cove 3.1.0-alpha.3 (`3.1.0-alpha.3+17`) rollout note for Saba

*Release:* `3.1.0-alpha.3+17`. About reads `Cove v3.1-alpha.3 (17) · Designed for Two`, Profile `v3.1-alpha.3`.
*Database:* schema **v22**, unchanged. alpha.3 adds no migration, so nothing runs on install.
*Branch:* `feature/v3-1`, the same branch as alpha.1 and alpha.2. alpha.3 is one commit on top of `475edc77` (release: v3.1-alpha.2), `1739204d` (the loop is burnt), plus its own release commit.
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

If the install fails with `INSTALL_FAILED_UPDATE_INCOMPATIBLE`, stop. Do not uninstall.

The label changes from **`v3.1-alpha.2`** (About `Cove v3.1-alpha.2 (16)`) to **`v3.1-alpha.3`** (About `Cove v3.1-alpha.3 (17)`). Check this on both phones after the install.

## 3. What to try

The new Cove must be on (Profile and settings › Try the new Cove).

1. **Home.** The loop between Saba and Ancy in the header is burnt orange. The names stay grey.
2. **Cold open.** Swipe Cove away from Recents and open it. The launch loop turns from white to burnt as it flies and lands on the header loop in burnt, with no change of colour when it lands.
3. **The Home tab loop** in the bottom bar is unchanged: ink when another tab is selected (white on the ink pill when Home is selected).

## 4. Migrations and functions

**Expected: none, and there are none.** No database migration (schema stays v22), no Supabase migration, and no change to `supabase/functions/notify-partner`.

## 5. Built without a design, and decisions

- **`build/reports/V3.12t_unframed.md`:** nothing new since V3.12r.
- Decision for you, from V3.12s: the prompt said the names stay ink, but they are graphite in the code and in Figma 692:12689, so they stay graphite. Confirm.
- Still open from alpha.2: up = next / down = previous on the stack, "Show previous missed payment", the plain burnt Android 12+ start screen, Money left in full.

## 6. Git: for you to run

Run these only after you have checked the build on both phones. The branch is **`feature/v3-1`**.

**alpha.1 and alpha.2 are not merged or tagged yet** (checked on 7 Dec: `main` and `origin/main` are at `1df0810d`, release: v3.0.0, and no `v3.1.0-alpha.*` tag exists). Merge once at this commit and tag all three releases.

```bash
cd ~/Documents/Personal/Antigravity/Cove
git switch main
git merge --ff-only feature/v3-1
git log --oneline -1 main                       # release: v3.1-alpha.3
git tag -a v3.1.0-alpha.1 e1b99cef -m "Cove 3.1.0-alpha.1"
git tag -a v3.1.0-alpha.2 475edc77 -m "Cove 3.1.0-alpha.2"
git tag -a v3.1.0-alpha.3 -m "Cove 3.1.0-alpha.3"
git tag --points-at main                        # v3.1.0-alpha.3
```

If a tag already exists, skip that line. The merge and the tags are local and can still be undone:

```bash
git switch main && git reset --hard 1df0810d
git tag -d v3.1.0-alpha.1 v3.1.0-alpha.2 v3.1.0-alpha.3
```

Then push. **CANNOT BE UNDONE:** the push of `main` and the push of the tags. Once on GitHub, others (and Vercel, if you deploy) can see them. A pushed tag can be deleted, but anyone who fetched it keeps it.

```bash
git push origin main
git push origin v3.1.0-alpha.1 v3.1.0-alpha.2 v3.1.0-alpha.3
git push origin feature/v3-1        # optional: keeps the branch on GitHub
```

Check afterwards: `git rev-parse main origin/main` prints the same hash twice, and `git ls-remote --tags origin 'v3.1.0-alpha.*'` shows all three tags.
