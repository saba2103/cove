# Privacy switches (V3.20g, decision 8)

Figma `692:47146` "Cove · Profile · Privacy (what Ancy sees)", prototype `wave9.js` batch 6.

## The rule
- Four switches on this phone: Your spends, Your savings, Your mood, Your habits. All on by default. A local preference (`SharedPreferences`, `cove_v3_share_<kind>`), never synced.
- **Off stops new entries being sent** (PROPOSED 5). A new entry of yours made while its switch is off is applied locally, marked in `local_unshared_entries` (schema v24, local only, in backups) and never written to the outbox. Its later edits and its delete stay local too, whatever the switch says later. Nothing already shared is recalled, and edits of shared entries keep syncing.
- **Yours** follows Who spent / Who put in: a spend whose `paid_by` is this phone's user; a one-time put-in whose `put_in_by` maps to this phone's user (household words: `you` is the home creator). A spend logged for the partner, a joint put-in (`both`), SIP payments, goal use and bring-ins always sync.
- Never governed (money): income, bills, loans, SIP plans, commitment payments, accounts, budgets, pay allocations, saving goals, kinds and values.

## Where it is enforced
One place: `SyncEngineImpl.dispatchLocalEvent` asks `ShareGate.withhold` inside the write transaction, before the record is applied (so "new" is known). Every spend and put-in write path goes through `coveEmitActionProvider` to this method.

## Totals
Together counts what both phones can see: `v3AllDayToDaySpendsProvider` and `v3FilteredSavingEntriesProvider` (and Home's headline) leave unshared ids out, so the owner's Together equals the partner's. The owner's own view reads the `...WithUnshared` providers. Accounts pages still list every spend on their card (an account is one person's).

## Telling the other phone (PROPOSED 4)
A switch change writes one silent `share_setting_changed` with `{kind, on}` only (no name: written straight to the sync engine, not through `coveEmitActionProvider`). The receiving phone stores it per member (`PartnerShareStates`, newest wins) for V3.20h's notes. Silent in the app and in `notify-partner` (needs a redeploy); never named in a log line; not in Activity. An older phone takes it through its default branch and ignores it.
