#!/bin/bash
# V3.21m: the web build opens. Builds web like build.sh (release, no
# dart-defines), serves build/web the way vercel.json does (unknown paths get
# index.html), loads it in headless Chrome and fails on any console error or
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

if [[ "${1:-}" != "--no-build" ]]; then
  echo "==> flutter build web --release"
  flutter build web --release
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

if [[ $status -eq 0 ]]; then echo "web_smoke: PASS"; else echo "web_smoke: FAIL"; fi
exit $status
