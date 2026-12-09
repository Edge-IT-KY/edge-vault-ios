#!/usr/bin/env bash
# Edge IT Vault: checks that project-pm.yml's build number matches EDGE_VERSION and that
# CHANGELOG.md has an entry for it. Prints EDGE_VERSION, BUILD_NUMBER, MARKETING_VERSION (and writes
# them to $GITHUB_ENV on CI).
set -euo pipefail
val() { grep -E "^  $1:" project-pm.yml | head -1 | sed -E "s/^  $1: *//; s/ *#.*//" | tr -d '"'; }
EDGE_VERSION=$(val EDGE_VERSION)
BUILD_NUMBER=$(val CURRENT_PROJECT_VERSION)
MARKETING_VERSION=$(val MARKETING_VERSION)
IFS=. read -r MA MI PA <<< "$EDGE_VERSION"
expected=$((MA * 10000 + MI * 100 + PA))
echo "EDGE_VERSION=$EDGE_VERSION BUILD_NUMBER=$BUILD_NUMBER MARKETING_VERSION=$MARKETING_VERSION"
if [ "$BUILD_NUMBER" != "$expected" ]; then
  echo "::error::CURRENT_PROJECT_VERSION is $BUILD_NUMBER but EDGE_VERSION $EDGE_VERSION needs $expected"; exit 1
fi
if ! grep -q "^## $EDGE_VERSION " CHANGELOG.md; then
  echo "::error::CHANGELOG.md has no '## $EDGE_VERSION (...)' entry"; exit 1
fi
if [ -n "${GITHUB_ENV:-}" ]; then
  { echo "EDGE_VERSION=$EDGE_VERSION"; echo "BUILD_NUMBER=$BUILD_NUMBER"; echo "MARKETING_VERSION=$MARKETING_VERSION"; } >> "$GITHUB_ENV"
fi
