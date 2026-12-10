# Cove 3.1.0-alpha.9 (`3.1.0-alpha.9+23`) rollout note for Saba

*Release:* `3.1.0-alpha.9+23`. About reads `Cove v3.1-alpha.9 (23) · Designed for Two`, Profile `v3.1-alpha.9`.
*Database:* schema goes from **v22 to v23**. It adds one local-only table (`local_file_transfers`) and changes nothing else. It runs by itself on the first start.
*Supabase:* one new SQL file, `supabase/migrations/20261210000000_v3_file_sync.sql`. It is **NOT APPLIED**: you run it by hand (A2).
*Branch:* `feature/v3-1`. alpha.9 is Phase 18, file sync (V3.18a to V3.18j), on top of `f5473cd8` (release: v3.1-alpha.8), plus its own release commit.
*APK:* `build/app/outputs/flutter-apk/app-release.apk`
*Do the steps in this order.* Steps marked **CANNOT BE UNDONE** have no way back once done.

---

## A. Before installing: on Supabase, by hand

The app cannot do these steps. Without A2, every upload fails quietly: files stay on the phone, and the file shows "Couldn't send. Try again". Nothing is lost, and the files go once A2 is done.

1. **Check the plan and its Storage limits.** Open Supabase, then the project, then **Settings › Billing**, and note which plan the project is on.
   - **Free:** 1 GB of Storage in total, and 50 MB a file.
   - **Pro:** 100 GB.

   Cove's files are at most 10 MB each (11 MB sealed), and a stored copy is removed once the other phone has it. A home also never holds more than 300 MB waiting, so Free is enough unless the bucket is shared with something else.
2. **Read, then run, the migration.** Open `supabase/migrations/20261210000000_v3_file_sync.sql` and read it. Then paste it into the **SQL editor** and run it.
   - It creates one **private** bucket, `cove-files`: 11 MB a file, `application/octet-stream` only.
   - It adds three rules on `storage.objects` for that bucket only. A signed-in member of the home named in `<home id>/<uuid>` can read, add and remove. There is no update rule, and nothing for anon.
   - **Nothing is deleted.** It is safe to run twice.
   - The rollback block is at its foot, in comments.

   Check afterwards: **Storage** lists `cove-files` as private.
3. **Optional: run the policy checks on a scratch project, never the live one.** The file is `supabase/tests/file_sync_policies_test.sql`. It checks that a member can add, read and remove; that another home, a bad name and anon are refused; and that there is no update. Everything rolls back.
4. **Redeploy `notify-partner`.** It has three new silent kinds: `file_stored`, `file_removed` and `file_received`. Without the redeploy, the old function treats them as unknown and may send a visible push for each file. Use the command from `supabase/README.md`, from the repository root:

   ```bash
   supabase functions download notify-partner --project-ref <your-project-ref>   # backup of what runs now
   supabase functions deploy notify-partner --project-ref <your-project-ref>
   ```

   To roll back, redeploy the downloaded copy. The steps are in `supabase/README.md`, "How to Roll Back".

## B. Back up, then install in place on both phones. Never uninstall.

1. On each phone, open Cove, then More › your photo › Profile and settings › **Backup and restore**. Check that Google Drive is connected, tap **Back up now**, and wait until Last backup shows today.

> [!CAUTION]
> Never run `adb uninstall com.app.cove` and never uninstall Cove from Settings. An uninstall wipes the database, the key, paper files, Mood photos and voice notes. The new file sync does not bring them back, because stored copies are removed once received.

2. **Ancy's phone needs at least 1 GB free outside Cove** (Settings › Storage). Her phone receives your shared papers' files and your shared days' photos and voice notes.
3. Install:

```bash
adb devices -l
adb -s <saba_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
adb -s <ancy_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
```

Then open More › About on each phone. The label goes from `Cove v3.1-alpha.8 (22)` to **`Cove v3.1-alpha.9 (23)`**.

## C. What to try

Do these with both phones signed in and online.

1. **A paper with a photo.** On one phone, add a paper (Both of you) with a photo of a document. Open it on the other phone: the file is there and opens like any other.
2. **A new version.** Add a new version to that paper. The other phone shows the new file as current.
3. **"Just you".** Make the paper "Just you". On the other phone it disappears, files included.
4. **Share it again.** Make it Both of you again. It comes back with its files.
5. **Mood on a shared day.** Save a Mood day shared with Ancy, with a photo and a voice note. On the other phone, open Mood in the partner's view: the photo shows and the voice note plays.
6. **"Just me".** Set that day to "Just me". The photo and voice note go from the other phone. The photo and voice lines now say "It stays on this phone."
7. **Offline.** Put one phone in flight mode and add a file to a shared paper. The file says **Sending**. Turn flight mode off: it goes, the line disappears, and the file arrives on the other phone.
8. **Delete.** Delete a paper. The other phone loses it.

## D. What it means

- **The first start after the update sends what is already shared.** That means the files of every paper already shared with both of you, and the photos and voice notes of every Mood day already shared. This is **PROPOSED 2**. For Mood, it changes what the old words promised ("It stays on this phone."). To turn the Mood part off, set the switch `kUploadExistingMoodFiles` in `lib/v3/more/mood/mood_file_sync.dart` to false. On the realistic test phone, this pass sends 8 paper files and 14 Mood files a person; 14 Mood files on "Just me" days stay.
- **A stored copy is removed once the other phone confirms it has the file (PROPOSED 1).** The store is a hand-over, not a second home for the files, so a reinstalled phone does not get its files back from Cove. The Google Drive backup has them. The switch is `kKeepStoredCopyAfterReceipt` in `lib/v3/more/files/file_sync_service.dart`.
- **A file over 10 MB stays on its phone** and says "Stays on this phone".
- The server sees only sealed bytes under `<home id>/<random id>`, with their size, time and uploader. It never sees a name, a kind, the paper or the day.

## E. What still looks the old way

- Delete everything's confirmation from the other phone (Phase 20).
- Documents, Accounts, Mood, To-do and the empty states (Phase 19).
- Joining and sign-up (Phase 20).

## F. For your review

- Screens and words built without a design: `review/unframed-screens/phase18/phase18-list.md` (also `build/reports/V3.18_unframed.md`), 11 items.
- Wording for Ancy to confirm: `build/reports/V3.18j_wording.md`.
- The PROPOSED choices 1 to 6 at the top of `product/PROMPTS-V3-PHASE18.md` (stored copy removed on receipt, existing files sent, the 300 MB ceiling, the new privacy words, schema v23, transfers on start and once in the background).

## G. The Git part

Checked with git on 11 Dec.
- **alpha.1 to alpha.4 are merged and tagged; alpha.5 to alpha.8 are neither.**
- `main` and `origin/main` are at `810705e7` (release: v3.1-alpha.4).
- Tags `v3.1.0-alpha.1` to `v3.1.0-alpha.4` exist locally and on origin. There is no tag for alpha.5 to alpha.8.
- `526a3721` (alpha.5), `219079e9` (alpha.6), `bcc42f68` (alpha.7) and `f5473cd8` (alpha.8) are not on `main`.
- `origin/feature/v3-1` is at `98d58160` (alpha.3).

**Not done before:** the Git steps of the alpha.6, alpha.7 and alpha.8 notes. The reviews of Phases 14 to 17 were skipped or parked. So alpha.5 to alpha.8 were never tagged, and `main` was never moved past alpha.4. Step 1 below does those first, in order.

`main` is an ancestor of `feature/v3-1`, so the move is a fast-forward. It moves `main` without switching branches, because the working tree often has modified golden failure images.

### 1. Not done before: tag alpha.5 to alpha.8, each on its own release commit

```bash
cd ~/Documents/Personal/Antigravity/Cove
git log --oneline --grep "release: v3.1-alpha" feature/v3-1   # nine release commits, alpha.9 on top
A5=$(git log --format=%h -1 --grep "release: v3.1-alpha.5" feature/v3-1)   # 526a3721
A6=$(git log --format=%h -1 --grep "release: v3.1-alpha.6" feature/v3-1)   # 219079e9
A7=$(git log --format=%h -1 --grep "release: v3.1-alpha.7" feature/v3-1)   # bcc42f68
A8=$(git log --format=%h -1 --grep "release: v3.1-alpha.8" feature/v3-1)   # f5473cd8
git tag -a v3.1.0-alpha.5 -m "Cove 3.1.0-alpha.5" $A5
git tag -a v3.1.0-alpha.6 -m "Cove 3.1.0-alpha.6" $A6
git tag -a v3.1.0-alpha.7 -m "Cove 3.1.0-alpha.7" $A7
git tag -a v3.1.0-alpha.8 -m "Cove 3.1.0-alpha.8" $A8
```

### 2. alpha.9: move main and tag the release commit

```bash
git merge-base --is-ancestor main feature/v3-1 && echo fast-forward   # must print fast-forward
A9=$(git log --format=%h -1 --grep "release: v3.1-alpha.9" feature/v3-1)
git branch -f main feature/v3-1
git log --oneline -1 main                          # release: v3.1-alpha.9
git tag -a v3.1.0-alpha.9 -m "Cove 3.1.0-alpha.9" $A9
git tag --points-at main                           # v3.1.0-alpha.9
```

Everything so far is local and can still be undone:

```bash
git branch -f main 810705e7
git tag -d v3.1.0-alpha.5 v3.1.0-alpha.6 v3.1.0-alpha.7 v3.1.0-alpha.8 v3.1.0-alpha.9
```

### 3. Push. CANNOT BE UNDONE.

The push of `main` and the push of the tags cannot be undone. Once they are on GitHub, others (and Vercel, if you deploy) can see them. A pushed tag can be deleted, but anyone who fetched it keeps it.

```bash
git push origin main
git push origin v3.1.0-alpha.5 v3.1.0-alpha.6 v3.1.0-alpha.7 v3.1.0-alpha.8 v3.1.0-alpha.9
git push origin feature/v3-1        # optional: keeps the branch on GitHub (it is at alpha.3 there)
```

Check afterwards:
- `git rev-parse main origin/main` prints the same hash twice.
- `git ls-remote --tags origin 'v3.1.0-alpha.*'` shows all nine tags.
