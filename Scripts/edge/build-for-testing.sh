#!/usr/bin/env bash
# Edge IT Vault: builds the Password Manager app and its test bundles for the booted simulator, so
# Scripts/edge/run-unit-tests.sh can run each test plan without building again.
# Needs SIMULATOR_ID (from the boot-simulator action). -jobs 2: with full parallelism the
# standard runner ran out of memory and lost contact with GitHub partway through the build.
set -uo pipefail
mkdir -p build
xcrun xcodebuild build-for-testing \
  -workspace Bitwarden.xcworkspace \
  -scheme Bitwarden \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  -derivedDataPath build/DerivedData \
  -jobs 2 \
  -skipPackagePluginValidation -skipMacroValidation \
  CODE_SIGNING_ALLOWED=NO \
  > build/xcodebuild-test-build.log 2>&1
STATUS=$?
grep -E "error:|\*\* TEST BUILD" build/xcodebuild-test-build.log | tail -50 || true
tail -5 build/xcodebuild-test-build.log
exit "$STATUS"
