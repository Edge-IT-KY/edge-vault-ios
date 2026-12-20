#!/usr/bin/env bash
# Edge IT Vault: builds the Password Manager app and its test bundles for the booted simulator, so
# Scripts/edge/run-unit-tests.sh can run each test plan without building again.
# Needs SIMULATOR_ID (from the boot-simulator action). -jobs 2: with full parallelism the
# standard runner ran out of memory and lost contact with GitHub partway through the build.
# Every 5 minutes it prints how far the build is, so a slow build can be told from a hung one.
set -uo pipefail
mkdir -p build
LOG=build/xcodebuild-test-build.log
: > "$LOG"
(
  while sleep 300; do
    echo "[$(date -u +%H:%M)] compiled $(grep -c '^SwiftCompile\|^CompileSwift' "$LOG") Swift steps;" \
      "free pages $(vm_stat | awk '/Pages free/ {print $3}') ; last: $(tail -1 "$LOG" | cut -c1-200)"
  done
) & HEARTBEAT_PID=$!
xcrun xcodebuild build-for-testing \
  -workspace Bitwarden.xcworkspace \
  -scheme Bitwarden \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  -derivedDataPath build/DerivedData \
  -jobs 2 \
  -skipPackagePluginValidation -skipMacroValidation \
  CODE_SIGNING_ALLOWED=NO \
  > "$LOG" 2>&1
STATUS=$?
kill "$HEARTBEAT_PID" 2>/dev/null || true
grep -E "error:|\*\* TEST BUILD" "$LOG" | tail -50 || true
tail -5 "$LOG"
exit "$STATUS"
