# Invite link next to the code (V3.10h, 5 Dec 2026)

Saba's finding 15 and decision d27: the Invite frame (486:35379) promises a share link that works 7 days and once. Cove now has that link **and** keeps the 6-digit code and the QR exactly as they were (the code is what a laptop or another device uses).

## How it works
- **The link** is `<web origin>/join#<token>`, or `cove://join#<token>` until the web origin is set (`--dart-define=COVE_WEB_ORIGIN=https://...`). The token is 32 random bytes from libsodium, base64url (43 characters). It says nothing about the home or the people. It is in the URL fragment, so a browser never sends it to the web server.
- **The relay** keeps only `sha256(token)` in `public.invite_links` (home, inviter, `expires_at` = +7 days, `open` / `used` / `cancelled`, the code a redeem made). The plain token reaches the relay only as the argument of `lookup_invite_link` and `redeem_invite_link`, which hash it.
- **What a token lets the relay see:** which link row is opened (home id, inviter id, its dates and state) and the signed-in user who opens it, plus the 6-digit code made for it. That is what a code shows today. No key, no payload, nothing that decrypts.
- **Opening it:** Ancy's phone calls `lookup_invite_link` (does not spend it) and shows "Saba invited you". On **Join Saba**, `redeem_invite_link` spends the link and makes an ordinary 10-minute code for Saba's home. From there it is the code flow, unchanged: a fresh key pair, a `pairing_requests` row, the two words on both phones, Saba's **Let them in**, the home key sealed to Ancy's key.
- **Saba sees the request** on Bring Ancy in: the screen watches Saba's link row and, once it is used, the requests on the code it made. If that screen is closed, Saba opens Bring Ancy in to check the words (there is no push for it).
- **One link at a time per home:** making a new link cancels the old one (chosen over keeping several, so a link Saba lost track of stops working the moment a new one is made). **Cancel the link** ends it without a new one. A link is spent when Ancy taps Join, not when Ancy opens it; "Not now" leaves it working.
- **Unknown tokens** count as failed lookups (the same 5 per hour as codes). Saba cannot redeem Saba's own link.

## Delete everything (V3.11j, Saba 5 Dec)
- If this phone has an open link it made, Delete everything cancels it first (the same `cancel_invite_link` call as Cancel the link), then wipes. The sheet adds "Your invite link still works. Cove cancels it first." only when there is one (NO-FRAME, PROPOSED).
- Offline or a failed cancel never blocks the wipe. Afterwards the sheet says "Cove could not cancel your invite link, so it may still work until it expires." (PROPOSED) with Done.
- How "open" is known: Saba's newest link row on the relay (open and not expired). If the relay cannot be asked, the link made in this session decides. A link made in an earlier session on a phone that is now offline cannot be seen, so it is not mentioned and may still work until it expires.

## How the link opens the app (smallest thing that works)
- **Android:** a `cove://join` intent filter in the manifest. Cove reads links through `app_links`, already in the build through `supabase_flutter` (now named directly, same version). No https App Link yet: it needs a domain Saba owns and an `assetlinks.json` with the release key fingerprint. Once the domain is set, add an `autoVerify` intent filter for `https://<host>/join` and the file on the web build.
- **The web build at `/join#token`** shows a landing page: **Open in Cove** (the `cove://` link), **Use Cove here** (the web sign-in), and the line "No Cove on this phone? Get Cove, then open this link again. On a computer, choose Use Cove here, sign in, and type the 6-digit code instead." No store link exists in the repo, so none is shown. The landing page never looks the link up or spends it.
- **A phone without Cove:** with the https form, the landing page; with the `cove://` form, nothing opens (that is why the web origin matters).
- **A laptop:** the landing page; the link is for a phone. On the laptop, Ancy signs in on the web and types the **6-digit code** from Saba's phone.

## States (each has a screen)
Valid (486:35448), used, expired, cancelled, unknown, no connection (Try again), opened on a phone already in a home (the link is not looked up or spent; the home is untouched), opened while signed out (the token waits in memory; after sign-in the join opens). Unframed ones are marked `NO-FRAME` with wording for Ancy.

## Server pieces (not applied, not deployed)
- `supabase/migrations/20261206000000_v3_invite_links.sql`: table `invite_links` (RLS: inviter reads own; writes only through the functions), realtime publication, `create_invite_link`, `cancel_invite_link`, `lookup_invite_link`, `redeem_invite_link`.
- No new Edge Function.

## Invite your partner: one name-free screen (V3.20b, 12 Dec 2026)
- **One screen links a phone** (changes 11, 13, 50, 58, 60). `V3InviteScreen` (692:47890) is what sign-up, Home's day one, Profile's invite row, "Pair a new phone" and (V3.20f) More settings › Pair a device open. It works for the partner's phone or another of your own. The old pop-up with v2's `PairingQrView` is no longer reached from v3; `PairingQrView` stays for the v2 screens.
- **Name-free.** The page never uses the partner's name or a pronoun, before or after a partner joins. Anywhere else, a line about the partner uses the name once known, otherwise "your partner"; never he, she, her or his. `test/v3/v3_invite_your_partner_test.dart` fails if "Nest", "Bring <name> in" or one of those pronouns comes back in a `lib/` string.
- **Before a link is made** the link row shows the address with no token in graphite (`InviteLink.shortHead()`, NO-FRAME). Opening the page does not make a link: a new link ends the old one, so it is made only on Share or Copy, as before.
- **The QR still carries v2's pairing payload** (read by Cove's own scanner). The frame's QR is a `cove.app/join` link that any phone camera opens; changing what the QR holds is part of the 10-second code work (V3.20c) and is Saba's call.
- Sizes are the frame's, kept off the type steps (as the prototype's `.inv`): label 12, title 34/41, line 16/19, way titles 20/24, way lines 14/19, numbers mono 15, code mono 30, link mono 16, copy icon 18. The burnt button uses the app's 54 (the frame says 52), like every other sign-up step.

## The 10-second code (V3.20c, 12 Dec 2026)
- **How a code lives.** While Invite your partner is open and Cove is in front, a new six-digit code is made every 10 seconds with the same CSPRNG generator and stored in the same keyless `pairing_codes` row (`code`, `home_id`, `inviter_id`, `expires_at`, `status`, `created_at`; no key, no payload), with `expires_at` = now + 30 s. Older codes are left to expire; at most 4 are open (in practice 3). Closing the page, leaving the app (paused, hidden) and signing out set every open one to `status = 'expired'`. No migration: the inviter's own RLS update and the table's `expired` status already allow it.
- **The QR is the code** (PROPOSED 3): it holds the six digits on screen, never the home key, and changes with them. Cove's scanner reads it like a typed code; the old v2 payload QR is still read for phones on older builds. The link does not rotate.
- **A code typed late still matches.** The request row carries the code that was used, and both phones derive the two words from `SHA-256(joiner key ‖ that code)`, not from the code on screen now. The rotation pauses while the inviter checks the words; Not them declines and ends that code.
- **Never a code that is not stored.** A code shows only after its insert succeeded. If the next one cannot be stored, the last stays until its 30 seconds end, then the page says No connection and tries every 3 seconds.
- **Typing it** joins at once (the request is made on Join), so the 30 seconds are enough. Five wrong tries in a minute make the page wait a minute; the count is in memory only. The page says "Too many tries. Try again later." and promises no time (V3.21g, Saba 13 Dec 2026): the server's hourly limit can still refuse after the minute. The server's own limit (5 failed lookups an hour per user, `lookup_pairing_code`) is stricter and still applies.
- **Clocks.** `expires_at` is written from the inviter's clock and checked against the server's. A phone clock more than a few seconds off shortens or lengthens the 30 seconds; Android and iOS keep network time, so this is accepted for now.

## The partner's side, and day one without the invite (V3.20d, 12 Dec 2026)
- **Join <name> on Cove.** Every join page on the partner's phone (accept, waiting, No connection) is titled with the inviter's name once the link, the QR or the code is read; "your partner" before that (NO-FRAME). The button says the same.
- **The joiner's About you comes after the join, not before.** A scanned or typed code lives 30 seconds, so a form between reading it and claiming it would let it expire. The join request carries the name the phone has (the Google name, which the page is prefilled with); Continue saves the name and photo through `UserProfileNotifier.saveProfile`, which reaches the other phone as an Edit profile change.
- **Day one has no invite step.** The invite lives in sign-up (after About you) and in Profile › Cove. The partner no longer counts in day one's exit rule: income and a plan end it for one person or two.

## The QR as a link any camera opens (V3.21j, 13 Dec 2026)
- **With a web origin set for the build** (`COVE_WEB_ORIGIN`), the QR on Invite your partner holds `<origin>/join#c=<code>` (PROPOSED 11; `InviteQr.payloadFor`). It changes with the code every 10 seconds. The code rides after `#`, so the web server never sees it. **With no origin, the QR holds the six digits, exactly as in V3.20c.**
- **Cove's scanner** reads the link form, the six digits, the 7-day link (either form) and the v2 payload. The link form is read as its code: the same lookup, Join, the two words and Let them in; the server sees exactly what a typed code shows it.
- **Opened from outside the app**: `cove://join#c=<code>` and (with App Links) `https://<origin>/join#c=<code>` put the code in memory (`pendingInviteCodeProvider`); the router opens Join with it, or "already in a home", or Sign in to join. The code lives 30 seconds, so a sign-in in between usually ends in the expired-code words.
- **The web page at `/join#c=<code>`** is the V3.10h landing page: Open in Cove opens `cove://join#c=<code>`; the "Get Cove" line stays. On a laptop it is the same page; Use Cove here goes to the web sign-in, where the code is typed. It never sends, shows or logs the code.
- **Android App Links**: the https filter (`android/app/src/appLinks/AndroidManifest.xml`) is merged only when the build's origin is https (Gradle reads `-Pdart-defines`). Saba's steps: `product/APP_LINKS_SETUP.md`.

