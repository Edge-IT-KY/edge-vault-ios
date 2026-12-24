#!/usr/bin/env bash
# Edge IT Vault: runs one Password Manager test plan on the booted simulator and reports the result
# as annotations, so it can be read on the pull request (and through the API) even when the job log
# or the uploaded artifact can't be opened.
#
# Usage: Scripts/edge/run-unit-tests.sh <test plan> <timeout minutes>
# Run after Scripts/edge/build-for-testing.sh (it only runs the already-built tests).
# Needs SIMULATOR_ID (from the boot-simulator action) and gtimeout (brew coreutils).
set -uo pipefail

PLAN="$1"
MINUTES="$2"
LOG="build/xcodebuild-test-${PLAN}.log"
mkdir -p build

python3 Scripts/pyeetd/main.py & PYEETD_PID=$!
# -collect-test-diagnostics never: on Xcode 27 / iOS 27 simulators xcodebuild otherwise hangs for
# 10 minutes after the tests finish. gtimeout stops a hung run so the summary below still runs.
gtimeout --kill-after=60 "${MINUTES}m" xcrun xcodebuild test-without-building \
  -workspace Bitwarden.xcworkspace \
  -scheme Bitwarden \
  -testPlan "$PLAN" \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  -derivedDataPath build/DerivedData \
  -resultBundlePath "build/${PLAN}.xcresult" \
  -test-timeouts-enabled yes \
  -maximum-test-execution-time-allowance 10 \
  -collect-test-diagnostics never \
  > "$LOG" 2>&1
STATUS=$?
kill "$PYEETD_PID" 2>/dev/null || true

echo "--- simulator state after the run:"
xcrun simctl list devices booted || true
echo "--- last 60 lines of the xcodebuild log:"
tail -60 "$LOG" | cut -c1-400

encode() { sed -e 's/%/%25/g' | awk '{printf "%s%%0A", $0}'; }

echo "--- first test suite started:"; grep -m1 "Test Suite .* started at" "$LOG" || true

grep -E "error:|✘|failed \(|\*\* TEST|Executed [0-9]+ tests" "$LOG" | grep -v "warning:" | tail -300 || true

SUMMARY=$(grep -E "\*\* TEST|Executed [0-9]+ tests" "$LOG" | tail -5 | cut -c1-300)
echo "::notice title=${PLAN}: exit ${STATUS}::$(printf '%s' "$SUMMARY" | encode)"

FAILURES=$(grep -E ": error: -\[|✘" "$LOG" | sed -E 's#^[^ ]*/([^/ ]+\.swift:)#\1#' | cut -c1-400 | sort -u | head -150 || true)
if [ -n "$FAILURES" ]; then
  COUNT=$(printf '%s\n' "$FAILURES" | wc -l | tr -d ' ')
  echo "::error title=${PLAN}: ${COUNT} failing test lines::$(printf '%s' "$FAILURES" | encode)"
fi
if [ "$STATUS" = 124 ] || [ "$STATUS" = 137 ]; then
  TAIL=$(grep -E "Test (Case|Suite)|started|passed|failed" "$LOG" | tail -25 | cut -c1-300)
  echo "::error title=${PLAN}: timed out after ${MINUTES} min, last lines::$(printf '%s' "$TAIL" | encode)"
fi
exit "$STATUS"
