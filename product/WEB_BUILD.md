# The web build (V3.21m, 17 Dec 2026)

## Why it was blank
`sodium` on web needs `sodium.js` on the page. Without it `SodiumInit.init()` waits forever and `main()` never reaches `runApp`. Two web-only throws followed it: `IsolateNameServer` and `Isolate.current` are unimplemented in the browser.

## Rules
- `web/sodium.js` ships in `web/` and `web/index.html` loads it. Upgrading the `sodium` package: run `dart run sodium:update_web --no-edit-index` again.
- Any `IsolateNameServer`, `ReceivePort` registration or `Isolate.current` on the main isolate asks `CoveIsolatePorts.supported` first.
- Startup services are wrapped in `webStartupTimeout` (`lib/v3/launch/web_startup.dart`). On web each has 15 s; when sodium fails the page shows `CoveStartupErrorApp`. The phone path has no timeout.
- The v3 shell flag defaults to on for web (`resolveDefault`), off for a phone release with no stored choice.
- The splash in `web/index.html` is light (`#E8E8E8`, the ink lockup) and leaves on `flutter-first-frame` only.
- `tool/web_smoke.sh` is the check: it must pass before a web deploy. Since V3.21n it also loads `/join#c=123456` and `/join#<token>` (the landing page's "Open in Cove") and checks `/.well-known/assetlinks.json` is in the build and served as `application/json`.

## What the web does not do (existing words, nothing new)
- Documents: the More door reads "Available in the Cove Android app"; the Documents page lock shows the same line; the Home Documents widget is left out.
- Export: no document files (the list only).
- Mood photos and voice notes: nothing is uploaded from web (`v3MoodFileUploadsProvider` is null).
- Background files sync, file transfer line: off.
- Change photo: no "Take photo".
- Backups to Drive: "Available in the Cove Android app".
- Notifications and home-screen widgets: none.

## Deploying (Saba)
From `vercel.json`: Vercel runs `./build.sh` (`flutter build web --release --dart-define=COVE_WEB_ORIGIN=https://covepro.vercel.app`, the address from `tool/cove_web_origin.sh` since V3.21n, Flutter `stable` cloned if missing) and serves `build/web`, every path rewritten to `/index.html`. `git.deploymentEnabled.main = false` only stops automatic deploys from `main`; other branches are not listed, so (Vercel's default) a pushed `feature/v3-1` makes a **preview** deployment on the long, protected address, not on covepro.vercel.app.
Two ways to put this build on covepro.vercel.app:
1. Dashboard: push the branch, open the project › Deployments, find the `feature/v3-1` deployment of this commit, ⋯ › **Promote to Production**.
2. CLI from the repo root: `npm i -g vercel`, `vercel link` (once), then `vercel --prod`. This builds from the local working tree.
Then open https://covepro.vercel.app in a private window: the light splash, then "Sign in with Google".
Not confirmed from the repo: the project name and team, that the Git integration is connected, and that the Vercel build's Flutter `stable` matches the local Flutter. Google sign-in also needs `https://covepro.vercel.app` in Supabase Auth's redirect URLs (Authentication › URL Configuration): the web build redirects to its own origin.
