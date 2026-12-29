#!/usr/bin/env bash
# The "Use demo account" button and file sharing belong to test builds only (Docs/TEST-BUILD.md).
#   check-demo-signin.sh present <.app or .ipa>   fails unless it has them all (proves the check can see them)
#   check-demo-signin.sh absent  <.app or .ipa>   fails if it has any of them
set -euo pipefail
want=${1:-}
target=${2:-}
[ "$want" = present ] || [ "$want" = absent ] || { echo "::error::usage: $0 present|absent <.app or .ipa>"; exit 2; }
[ -e "$target" ] || { echo "::error::'$target' is missing"; exit 1; }
if [ -f "$target" ]; then
  dir=$(mktemp -d)
  trap 'rm -rf "$dir"' EXIT
  unzip -q "$target" -d "$dir"
else
  dir=$target
fi
plists=$(find "$dir" -name Info.plist | wc -l)
[ "$plists" -gt 0 ] || { echo "::error::no Info.plist in $target, so this is not an app"; exit 1; }

check() { # <name> <found: yes|no>
  echo "$target: $1 found=$2"
  if [ "$want" = present ] && [ "$2" = no ]; then echo "::error::$target lacks $1"; exit 1; fi
  if [ "$want" = absent ] && [ "$2" = yes ]; then echo "::error::$target contains $1"; exit 1; fi
}
# Strings of more than 15 bytes, so Swift keeps them as plain text in the binary.
for marker in "demo-account.json" "Use demo account" "DemoAccountButton" "com.edgeitky.vault.demo-signin"; do
  if grep -rqaF -- "$marker" "$dir"; then found=yes; else found=no; fi
  check "\"$marker\"" "$found"
done
# Key names are plain text in both XML and binary property lists.
if [ -n "$(find "$dir" -name Info.plist -exec grep -laF UIFileSharingEnabled {} + || true)" ]; then found=yes; else found=no; fi
check UIFileSharingEnabled "$found"
