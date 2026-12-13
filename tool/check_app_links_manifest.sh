#!/usr/bin/env bash
# V3.21j: the https App Link filter is in the merged Android manifest only
# when the build sets COVE_WEB_ORIGIN to an https address. Runs Gradle's
# manifest merge three times (no origin, an http origin, an https origin).
# Slow (Gradle), so it is not part of tool/check.sh. Do not run it while an
# APK build or the test suite is running.
set -euo pipefail
cd "$(dirname "$0")/../android"
MERGED=../build/app/intermediates/merged_manifest/debug/processDebugMainManifest/AndroidManifest.xml

merge() {
  if [ -n "$1" ]; then
    ./gradlew -q :app:processDebugMainManifest \
      -Pdart-defines="$(printf 'COVE_WEB_ORIGIN=%s' "$1" | base64)" >/dev/null 2>&1
  else
    ./gradlew -q :app:processDebugMainManifest >/dev/null 2>&1
  fi
}

fail=0
merge ""
if grep -q 'android:scheme="https"' "$MERGED"; then echo "FAIL: https filter with no origin"; fail=1; else echo "ok: no origin, no https filter"; fi
merge "http://localhost:8080"
if grep -q 'android:scheme="https"' "$MERGED"; then echo "FAIL: https filter with an http origin"; fail=1; else echo "ok: http origin, no https filter"; fi
merge "https://cove.example.app"
if grep -q 'android:host="cove.example.app"' "$MERGED" && grep -q 'android:autoVerify="true"' "$MERGED" && grep -q 'android:pathPrefix="/join"' "$MERGED"; then echo "ok: https origin, autoVerify filter for cove.example.app/join"; else echo "FAIL: no https filter with an https origin"; fail=1; fi
merge ""
grep -q 'android:scheme="cove"' "$MERGED" && echo "ok: cove://join filter always present" || { echo "FAIL: cove://join filter missing"; fail=1; }
exit $fail
