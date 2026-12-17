# Android App Links for the QR and the invite link (V3.21j; V3.21n for covepro.vercel.app, for Saba)

**The address for alpha is `https://covepro.vercel.app`** (Saba, 14 Dec 2026). It lives in one place, `tool/cove_web_origin.sh`; a real domain later means changing that line, the APK command below, and rebuilding web and the APK. iOS is not part of this.

A build with no address behaves as alpha.11 and alpha.12: the QR on Invite your partner holds the six digits and the invite link is `cove://join#<token>`.

## 1. The build flag
**The next APK (use this one):**

```
flutter build apk --release --dart-define=COVE_WEB_ORIGIN=https://covepro.vercel.app
```

Without the flag (`flutter build apk --release`) the APK is as alpha.12: six digits in the QR, no https filter.

The web build: `./build.sh` (what Vercel runs) and `tool/web_smoke.sh` read the address from `tool/cove_web_origin.sh` and pass `--dart-define=COVE_WEB_ORIGIN=https://covepro.vercel.app`. `COVE_WEB_ORIGIN=https://other.host ./build.sh` uses another address; `COVE_WEB_ORIGIN= ./build.sh` builds with none.

The same flag does three things:
- the QR becomes `https://covepro.vercel.app/join#c=<code>` and the invite link `https://covepro.vercel.app/join#<token>`;
- Gradle reads it from Flutter's `-Pdart-defines` and merges `android/app/src/appLinks/AndroidManifest.xml`, an `autoVerify` intent filter for `https://covepro.vercel.app/join`;
- without it (or with an `http://` address) the app has no https filter at all.

Check the merge and the hosted file without building an APK: `tool/check_app_links_manifest.sh` (no address, an http address, covepro.vercel.app, another https address, and `web/.well-known/assetlinks.json`).

## 2. The signing fingerprints (on the Mac)
Android checks the file against the SHA-256 of the key that signed the installed app.

**Read on Saba's Mac on 17 Dec 2026 (V3.21n)**, the debug key (`CN=Android Debug`, valid to 2056), which release builds use today:
```
8F:F2:0D:1D:C1:81:6E:9E:50:CE:29:A9:DD:B5:AB:32:9C:21:D7:69:54:3F:FB:83:60:97:7A:C8:60:AF:9B:E4
```
If the APK is built on another Mac, its `~/.android/debug.keystore` differs: read it as below and add its fingerprint to the file.

**Debug** (the key `flutter run` and debug APKs use):
```
keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android | grep SHA256
```

**Release.** `android/app/build.gradle.kts` signs release builds **with the debug key today** (`signingConfig = signingConfigs.getByName("debug")`), so the release fingerprint is the debug one above. If a release keystore is added later:
```
keytool -list -v -keystore /path/to/release.jks -alias <alias> | grep SHA256
```
Or, from any built APK (whatever signed it):
```
"$ANDROID_HOME"/build-tools/<version>/apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk | grep SHA-256
```
(apksigner prints the digest without colons; assetlinks.json wants it upper case with colons, `AB:CD:...`.)

If the app is ever on Google Play with Play App Signing, add Play's fingerprint too (Play Console › Test and release › App integrity).

## 3. The file to host
It is in the repo: `web/.well-known/assetlinks.json`, package `com.app.cove`, the fingerprint above. `flutter build web` copies it to `build/web/.well-known/assetlinks.json`, and Vercel serves it at `https://covepro.vercel.app/.well-known/assetlinks.json`: Vercel answers a real file before the `vercel.json` rewrite to `/index.html`, and a `.json` file goes out as `application/json`. `vercel.json` is unchanged. List every fingerprint that signs a build you install (debug and release, if they differ).

After deploying, check it from the Mac (expect `200` and `application/json`, no `301`/`308`):
```
curl -sI https://covepro.vercel.app/.well-known/assetlinks.json | grep -iE '^HTTP|content-type|location'
```
Google's checker should list `com.app.cove`:
```
curl -s "https://digitalassetlinks.googleapis.com/v1/statements:list?source.web.site=https://covepro.vercel.app&relation=delegate_permission/common.handle_all_urls"
```

## Before the link works end to end (Saba)
1. Deploy the new web build to covepro.vercel.app (`product/WEB_BUILD.md`, "Deploying").
2. Open https://covepro.vercel.app in a private window: it must open with no Vercel login (the short production address is public; the long deployment address is not). `https://covepro.vercel.app/join#c=123456` shows "You have an invite" with Open in Cove.
3. Install an APK built with the flag in section 1 (`adb install -r`), then section 4.

## 4. Test on a phone (USB, after installing the build with the flag)
Ask Android to verify again and read the result:
```
adb shell pm verify-app-links --re-verify com.app.cove
adb shell pm get-app-links com.app.cove
```
`covepro.vercel.app: verified` is the goal. `1024` or `legacy_failure` means the file or a fingerprint is wrong.

Open the QR's form directly (use a real code from Invite your partner, it lives 30 seconds):
```
adb shell am start -a android.intent.action.VIEW -c android.intent.category.BROWSABLE -d "https://covepro.vercel.app/join#c=123456"
```
Cove should open on Join; without verification Android opens the browser, which shows the web page with Open in Cove. The `cove://` form always opens Cove:
```
adb shell am start -a android.intent.action.VIEW -d "cove://join#c=123456"
```

## Privacy
The code and the token ride after `#`, which a browser never sends to the web server; the web page does not send, show or log them. Hosting `assetlinks.json` tells Android only which app may open `/join` links.
