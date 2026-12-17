#!/bin/bash
# V3.21m: the web build opens. Builds web like build.sh (release, the web
# address from tool/cove_web_origin.sh, V3.21n), serves build/web the way
# vercel.json does (unknown paths get index.html), loads it in headless Chrome and fails on any console error or
# if the first screen's text is not there within 20 seconds.
#
# Usage: tool/web_smoke.sh [--no-build]
# Needs: flutter, python3, node 22+ (built-in WebSocket), Google Chrome or
# Chromium (set CHROME to override). Nothing is installed.
set -euo pipefail
cd "$(dirname "$0")/.."

FIRST_SCREEN_TEXT="Sign in with Google"
TIMEOUT_SEC=20
PORT="${WEB_SMOKE_PORT:-8790}"

. tool/cove_web_origin.sh
if [[ "${1:-}" != "--no-build" ]]; then
  echo "==> flutter build web --release, COVE_WEB_ORIGIN=${COVE_WEB_ORIGIN:-<none>}"
  flutter build web --release --dart-define=COVE_WEB_ORIGIN="$COVE_WEB_ORIGIN"
fi
# V3.21n: the App Links file is in the build, at the path Android asks for.
if python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert d[0]["target"]["package_name"]=="com.app.cove"' \
    build/web/.well-known/assetlinks.json; then
  echo "ok: build/web/.well-known/assetlinks.json"
else
  echo "FAIL: build/web/.well-known/assetlinks.json missing or wrong"; exit 1
fi

CHROME="${CHROME:-}"
if [[ -z "$CHROME" ]]; then
  for c in "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
           "/Applications/Chromium.app/Contents/MacOS/Chromium" \
           "$(command -v google-chrome || true)" "$(command -v chromium || true)"; do
    if [[ -n "$c" && -x "$c" ]]; then CHROME="$c"; break; fi
  done
fi
if [[ -z "$CHROME" ]]; then
  echo "web_smoke: no headless Chrome found (set CHROME=/path/to/chrome)" >&2
  exit 2
fi

python3 tool/web_serve.py build/web "$PORT" &
SERVER=$!
trap 'kill $SERVER 2>/dev/null || true' EXIT
sleep 1

mkdir -p build/reports
status=0
echo "==> http://127.0.0.1:$PORT/"
node tool/web_smoke.mjs "$CHROME" "http://127.0.0.1:$PORT/" "$TIMEOUT_SEC" \
  "$FIRST_SCREEN_TEXT" build/reports/web_smoke_root.png || status=1
# The same page through the index.html rule (a path that is not a file).
echo "==> http://127.0.0.1:$PORT/join"
node tool/web_smoke.mjs "$CHROME" "http://127.0.0.1:$PORT/join" "$TIMEOUT_SEC" \
  "$FIRST_SCREEN_TEXT" build/reports/web_smoke_join.png || status=1
# V3.21n: the QR's link form shows the V3.21j landing page.
echo "==> http://127.0.0.1:$PORT/join#c=123456"
node tool/web_smoke.mjs "$CHROME" "http://127.0.0.1:$PORT/join#c=123456" "$TIMEOUT_SEC" \
  "Open in Cove" build/reports/web_smoke_join_code.png || status=1
# And the 7-day link's form (a made-up 43-character token).
echo "==> http://127.0.0.1:$PORT/join#<token>"
node tool/web_smoke.mjs "$CHROME" "http://127.0.0.1:$PORT/join#AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" "$TIMEOUT_SEC" \
  "Open in Cove" build/reports/web_smoke_join_token.png || status=1
# The file is served as JSON, not rewritten to index.html.
ctype=$(curl -s -o /dev/null -w '%{http_code} %{content_type}' "http://127.0.0.1:$PORT/.well-known/assetlinks.json")
if [[ "$ctype" == "200 application/json"* ]]; then echo "ok: assetlinks.json served as $ctype"; else echo "FAIL: assetlinks.json served as $ctype"; status=1; fi

if [[ $status -eq 0 ]]; then echo "web_smoke: PASS"; else echo "web_smoke: FAIL"; fi
exit $status
