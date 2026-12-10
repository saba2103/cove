#!/usr/bin/env bash
# The Definition of Done, as one command. Nothing merges to the v2 branch red.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "==> flutter analyze"
flutter analyze

echo "==> token contrast gate"
python3 tool/check_contrast.py

echo "==> tokens are in sync with design/tokens.json and design/tokens.v3.json"
dart run tool/gen_tokens.dart >/dev/null
if ! git diff --quiet -- lib/core/theme/cove_tokens.dart lib/v3/theme/v3_tokens.dart; then
  echo "! cove_tokens.dart or v3_tokens.dart is stale or was hand-edited. Commit the regenerated files." >&2
  git --no-pager diff --stat -- lib/core/theme/cove_tokens.dart lib/v3/theme/v3_tokens.dart >&2
  exit 1
fi

echo "==> style ratchet"
dart run tool/style_gate.dart

echo "==> version strings agree"
dart run tool/check_version.dart

echo "==> tests (goldens included)"
# shellcheck disable=SC2046
flutter test $(find test -name '*_test.dart' ! -path 'test/performance/*' | sort)

echo "==> performance benchmarks"
# These assert the worst frame time on a desktop machine, so a busy Mac fails
# them by chance (V3.7a: HEAD failed the same ones under load). A real
# regression fails every run, so the stage passes if any of 3 runs passes.
# Real frame times are judged on a phone (see the release prompts).
perf_ok=0
for attempt in 1 2 3; do
  if flutter test --concurrency=1 test/performance; then
    perf_ok=1
    break
  fi
  echo "performance benchmarks: run $attempt of 3 failed"
done
if [ "$perf_ok" -ne 1 ]; then
  echo "performance benchmarks failed 3 times in a row"
  if [ "${COVE_PERF_ADVISORY:-0}" = "1" ]; then
    # Unattended runs on a busy Mac: say so loudly, but do not block. Run
    # ./tool/check.sh without this variable on a quiet machine before a release.
    echo "WARNING: COVE_PERF_ADVISORY=1, so the performance stage is advisory this run"
  else
    exit 1
  fi
fi

echo "all green"
