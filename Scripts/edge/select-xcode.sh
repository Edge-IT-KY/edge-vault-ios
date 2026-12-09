#!/usr/bin/env bash
# Edge IT Vault: picks the Xcode named in .xcode-version on a GitHub macOS runner, or the newest
# installed Xcode with the same major version, and prints what it chose.
set -euo pipefail
want=$(tr -d ' \n' < .xcode-version)
major=${want%%.*}
echo "Wanted Xcode $want. Installed:"; ls -d /Applications/Xcode*.app || true
pick=""
for c in "/Applications/Xcode_${want}.app" "/Applications/Xcode_${want}.0.app"; do
  [ -d "$c" ] && pick="$c" && break
done
if [ -z "$pick" ]; then
  pick=$(ls -d /Applications/Xcode_${major}*.app 2>/dev/null | grep -v -i beta | sort -V | tail -1 || true)
fi
if [ -z "$pick" ]; then
  echo "::error::No Xcode ${major}.x on this runner (wanted ${want}). Change runs-on or .xcode-version."; exit 1
fi
sudo xcode-select -s "$pick/Contents/Developer"
xcodebuild -version
