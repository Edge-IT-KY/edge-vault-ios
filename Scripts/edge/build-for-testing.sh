#!/usr/bin/env bash
# Edge IT Vault: builds what one Password Manager test plan needs, so
# Scripts/edge/run-unit-tests.sh can run that plan without building again.
#
# Usage: Scripts/edge/build-for-testing.sh <test plan>
#
# The standard Mac runner has 7 GB of memory. Building every test bundle in the scheme ran it out of
# memory (the build hung, or the runner lost contact with GitHub), so this builds only the plan's
# targets, for any simulator (none is booted yet; a booted one takes memory from the compiler),
# without the code index, coverage or separate debug symbol files, and with -jobs 2.
# Every 5 minutes it prints how far the build is, so a slow build can be told from a hung one.
set -uo pipefail
PLAN="$1"
mkdir -p build
LOG=build/xcodebuild-test-build.log
: > "$LOG"
(
  while sleep 300; do
    echo "[$(date -u +%H:%M)] compiled $(grep -c '^SwiftCompile\|^CompileSwift' "$LOG") Swift steps;" \
      "swap $(sysctl -n vm.swapusage) ; last: $(tail -1 "$LOG" | cut -c1-200)"
  done
) & HEARTBEAT_PID=$!
xcrun xcodebuild build-for-testing \
  -workspace Bitwarden.xcworkspace \
  -scheme Bitwarden \
  -testPlan "$PLAN" \
  -configuration Debug \
  -destination "generic/platform=iOS Simulator" \
  -derivedDataPath build/DerivedData \
  -jobs 2 \
  -skipPackagePluginValidation -skipMacroValidation \
  -enableCodeCoverage NO \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=YES \
  COMPILER_INDEX_STORE_ENABLE=NO DEBUG_INFORMATION_FORMAT=dwarf \
  CODE_SIGNING_ALLOWED=NO \
  > "$LOG" 2>&1
STATUS=$?
kill "$HEARTBEAT_PID" 2>/dev/null || true
grep -E "error:|\*\* TEST BUILD" "$LOG" | tail -50 || true
tail -5 "$LOG"
exit "$STATUS"
