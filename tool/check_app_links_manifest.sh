#!/usr/bin/env bash
# V3.21j, V3.21n: the https App Link filter is in the merged Android manifest
# only when the build sets COVE_WEB_ORIGIN to an https address. Runs Gradle's
# manifest merge with no origin, an http origin, Cove's address (from
# tool/cove_web_origin.sh) and another https origin, then checks
# web/.well-known/assetlinks.json. Slow (Gradle), so it is not part of
# tool/check.sh. Do not run it while an APK build or the test suite is running.
set -euo pipefail
cd "$(dirname "$0")/.."
unset COVE_WEB_ORIGIN
. tool/cove_web_origin.sh
COVE_HOST="${COVE_WEB_ORIGIN_DEFAULT#https://}"
ASSETLINKS="$PWD/web/.well-known/assetlinks.json"
cd android
MERGED=../build/app/intermediates/merged_manifest/debug/processDebugMainManifest/AndroidManifest.xml

merge() {
  if [ -n "$1" ]; then
    ./gradlew -q :app:processDebugMainManifest \
      -Pdart-defines="$(printf 'COVE_WEB_ORIGIN=%s' "$1" | base64)" >/dev/null 2>&1
  else
    ./gradlew -q :app:processDebugMainManifest >/dev/null 2>&1
  fi
}

has_filter_for() {
  grep -q "android:host=\"$1\"" "$MERGED" && grep -q 'android:autoVerify="true"' "$MERGED" && grep -q 'android:pathPrefix="/join"' "$MERGED"
}

fail=0
merge ""
if grep -q 'android:scheme="https"' "$MERGED"; then echo "FAIL: https filter with no origin"; fail=1; else echo "ok: no origin, no https filter"; fi
merge "http://localhost:8080"
if grep -q 'android:scheme="https"' "$MERGED"; then echo "FAIL: https filter with an http origin"; fail=1; else echo "ok: http origin, no https filter"; fi
merge "$COVE_WEB_ORIGIN_DEFAULT"
if has_filter_for "$COVE_HOST"; then echo "ok: $COVE_WEB_ORIGIN_DEFAULT, autoVerify filter for $COVE_HOST/join"; else echo "FAIL: no https filter for $COVE_HOST"; fail=1; fi
merge "https://cove.example.app"
if has_filter_for "cove.example.app" && ! grep -q "android:host=\"$COVE_HOST\"" "$MERGED"; then echo "ok: another https origin, filter for cove.example.app/join only"; else echo "FAIL: wrong https filter for another origin"; fail=1; fi
merge ""
grep -q 'android:scheme="cove"' "$MERGED" && echo "ok: cove://join filter always present" || { echo "FAIL: cove://join filter missing"; fail=1; }

# The hosted file: valid JSON, Cove's package, real fingerprints (no placeholder).
if python3 - "$ASSETLINKS" <<'PY'
import json, re, sys
d = json.load(open(sys.argv[1]))
t = d[0]["target"]
assert d[0]["relation"] == ["delegate_permission/common.handle_all_urls"]
assert t["namespace"] == "android_app" and t["package_name"] == "com.app.cove"
fps = t["sha256_cert_fingerprints"]
assert fps and all(re.fullmatch(r"([0-9A-F]{2}:){31}[0-9A-F]{2}", f) for f in fps), fps
PY
then echo "ok: assetlinks.json has com.app.cove and ${COVE_HOST}'s fingerprint(s)"; else echo "FAIL: web/.well-known/assetlinks.json is invalid or has a placeholder"; fail=1; fi
exit $fail
