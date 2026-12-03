# Cove `v3-alpha.6` (`3.0.0-alpha.6+8`) rollout note for Saba

*Release:* `3.0.0-alpha.6+8` (About shows `Cove v3-alpha.6 (8)`)
*Database:* schema **v19**. The migration adds five savings tables (kinds, goals, SIP details, entries, typed values) and changes nothing that exists. Your three savings commitments (Emergency SIP, Nifty 50 Mutual Fund, Gold SIP) do not get a kind or a goal by themselves. They read as "SIP, kind not set" until you open and save one.
*APK:* `build/app/outputs/flutter-apk/app-release.apk`

---

## 1. Back up now, on both phones

1. Open Cove, then More (or Profile), then **Backup & restore**.
2. Check that Google Drive is connected and the recovery passphrase is set.
3. Tap **Back up now** and wait until Last backup shows today.
4. Do the same on Ancy's phone.

Backups from v15, v16, v17 and v18 restore on v19. A v19 backup on an older build is refused before anything is touched: "This backup was made by a newer version of Cove. Update the app to restore it."

## 2. Install in place. Never uninstall.

> [!CAUTION]
> Never run `adb uninstall com.app.cove`, never uninstall Cove from Settings, and never run `flutter drive` against a phone without `--keep-app-running`. An uninstall wipes the database, the encryption key and your Home photos.

```bash
adb devices -l
adb -s <saba_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
adb -s <ancy_device_id> install -r build/app/outputs/flutter-apk/app-release.apk
```

If one phone updates before the other, the older phone carries on. It ignores the savings events and keeps every spend, bill, loan, income and SIP. When it updates, it catches up.

"Try the new Cove" stays on across `install -r`.

## 3. What to try together

Savings opens from Money ("Saved so far"), from Home's Savings widget, and from savings notifications. Bring in what you have also opens from + → Saving ("Already investing? Bring it all in →").

1. **Bring in what you have.** Pick the kinds you already hold, type what you put in and what each is worth today, and check "Where you stand".
2. **Add a SIP and a goal.** Use + → Saving → SIP. Choose a kind, held with, the amount, the day, Auto-debit or By you, the account and who puts in. Then make a goal with New goal (name, amount, by when), and link the SIP to it. "Save and set up a SIP for it →" does both at once.
3. **Put one in.** On a by-you SIP's day, tick it in Coming up. "Did you put it in?" offers Yes, Not yet and Skip.
4. **Miss one and skip it.** Let a by-you SIP's day pass. The missed-saving card shows on Savings and Home. Tap "Skip this month": the goal moves one month later and nothing is invented.
5. **Update values.** Tap "Values from …" on Savings and type today's worth for each kind. Worth now is your latest typed value plus anything put in since.
6. **Reach a goal and mark it used.** Fill a small goal. A quiet "Goal reached" card shows (no sound, no confetti). Tap **Mark it used**: the goal closes and its money leaves Savings. Undo puts it back.
7. **Give a payday a job.** On payday (with at least one goal), Income → "Give it a job" now has a Savings line.
8. **Put a report's leftover in.** Open last month's report. If money was left over, "Put it in" adds it to the emergency fund (or the goal you pick).
9. Also new: Money shows "Saved" and "Saved so far". The bank page lists auto-debit SIPs in its auto-debits and "Keep in here" (₹1,14,459 for 19 auto-debits in the fixture). The Edit salary raise card can start a SIP for half the raise. The loan-free card can "Save half".

## 4. Built without a frame (please look at these)

- Edit goal
- Edit SIP
- Stop a SIP
- Delete a saving, a SIP or a goal
- Close a goal without using it ("Close this goal?")

These are built from the usual sheet pattern. The list of new wording for Ancy is in `build/reports/V3.6j.md`.

## 5. Still v2, and what comes later

- **Still v2:** Time (the v2 calendar), More, Profile and Documents.
- **Later:**
  - Phase 7: Time.
  - Phase 8: the More tab.
  - Phase 9: illustrations. Savings uses line icons for now: piggy, envelope, target, briefcase and the photo spot.

## 6. Supabase: nothing applied, one redeploy needed

Nothing was written to the live project. These migration files are in git and are **not applied**:

1. `supabase/migrations/20261126000000_v3_budget_month_events.sql` (budget month)
2. `supabase/migrations/20261127000000_v3_income_events.sql` (income)
3. `supabase/migrations/20261128000000_v3_reports_and_allocations_events.sql` (reports)
4. `supabase/migrations/20261128120000_v3_commitments_events.sql` (commitments)
5. `supabase/migrations/20261202000000_v3_accounts_events.sql` (accounts)
6. `supabase/migrations/20261203000000_v3_savings_events.sql` (savings, new)

The relay works without them, because `event_type` is plain text.

**notify-partner needs a redeploy** (`supabase/functions/notify-partner/index.ts`, changed in V3.6a). It keeps the 13 savings sync events silent and sends "A shared savings goal is ready" when the partner fills a goal. Until it is redeployed, the partner gets no push for a reached goal. Everything else still syncs.

## 7. Back to v2 at any time

More, then toggle **Try the new Cove** off. v2 opens over the same database. The v2 Subscriptions and SIP screens still work with SIPs that have the new detail.
