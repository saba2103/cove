# Android App Links for the QR and the invite link (V3.21j, for Saba)

Until both steps below are done, the QR on Invite your partner holds the six digits (as in alpha.11) and the invite link is `cove://join#<token>`. iOS is not part of this.

## What only Saba can do
1. **Pick the web address** (an https host Saba owns, where the web build is served), for example `https://cove.example.app`.
2. **Host one file on it**: `https://<host>/.well-known/assetlinks.json`.

## 1. The build flag
Build with the address (no trailing slash):

```
flutter build apk --release --dart-define=COVE_WEB_ORIGIN=https://<host>
```

The same flag does three things:
- the QR becomes `https://<host>/join#c=<code>` and the invite link `https://<host>/join#<token>`;
- Gradle reads it from Flutter's `-Pdart-defines` and merges `android/app/src/appLinks/AndroidManifest.xml`, an `autoVerify` intent filter for `https://<host>/join`;
- without it (or with an `http://` address) the app has no https filter at all.

Check the merge without building an APK: `tool/check_app_links_manifest.sh`.

The web build needs the same flag (`flutter build web --dart-define=COVE_WEB_ORIGIN=https://<host>`) and must serve `index.html` for `/join` (a single-page rewrite).

## 2. The signing fingerprints (on the Mac)
Android checks the file against the SHA-256 of the key that signed the installed app.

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
`https://<host>/.well-known/assetlinks.json`, served over https with `Content-Type: application/json`, no redirect:

```json
[
  {
    "relation": ["delegate_permission/common.handle_all_urls"],
    "target": {
      "namespace": "android_app",
      "package_name": "com.app.cove",
      "sha256_cert_fingerprints": [
        "AB:CD:...:EF"
      ]
    }
  }
]
```
List every fingerprint that signs a build you install (debug and release, if they differ).

## 4. Test on a phone (USB, after installing the build with the flag)
Ask Android to verify again and read the result:
```
adb shell pm verify-app-links --re-verify com.app.cove
adb shell pm get-app-links com.app.cove
```
`<host>: verified` is the goal. `1024` or `legacy_failure` means the file or a fingerprint is wrong.

Open the QR's form directly (use a real code from Invite your partner, it lives 30 seconds):
```
adb shell am start -a android.intent.action.VIEW -c android.intent.category.BROWSABLE -d "https://<host>/join#c=123456"
```
Cove should open on Join; without verification Android opens the browser, which shows the web page with Open in Cove. The `cove://` form always opens Cove:
```
adb shell am start -a android.intent.action.VIEW -d "cove://join#c=123456"
```

## Privacy
The code and the token ride after `#`, which a browser never sends to the web server; the web page does not send, show or log them. Hosting `assetlinks.json` tells Android only which app may open `/join` links.
