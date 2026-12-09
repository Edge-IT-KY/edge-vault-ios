# Edge IT Vault for iOS: signing, TestFlight and the App Store

No keys, passwords or tokens in this file or anywhere in the repo: only secret NAMES.

## Facts

- App: Edge IT Vault, bundle id `com.edgeitky.vault` (permanent once an app record uses it).
  Extensions: `.autofill`, `.find-login-action-extension`, `.share-extension`, `.notification`.
  App group `group.com.edgeitky.vault`. No Apple Watch app.
- Source: fork of bitwarden/ios tag `v2026.11.0-bwpm`. GPL-3.0: the repo must be public before the app is
  released on the App Store (same as Android).
- Server: https://vault.edgeitky.com (Vaultwarden). SSO callback uses the `bitwarden://` URL scheme.

## Version numbers (every change)

In `project-pm.yml` > `settings`:
- `EDGE_VERSION`: our number, X.Y.Z.
- `CURRENT_PROJECT_VERSION` = X*10000 + Y*100 + Z (0.1.0 -> 100). App Store Connect refuses a build number it
  has seen before, so it must always go up.
- `MARKETING_VERSION`: the upstream Bitwarden release (2026.11.0). The server checks it. Change it only when
  merging a newer upstream release.
- Add `## X.Y.Z (date), based on upstream ...` at the top of CHANGELOG.md. `Scripts/edge/check-version.sh`
  fails the build if the numbers don't match or the entry is missing.

## Workflows

- `Build` (`edge-build.yml`): every pull request and main. Simulator build, no signing, no secrets.
- `TestFlight build` (`edge-testflight.yml`): Run workflow (input `upload`, default on) or tag `vX.Y.Z`.
  1. Checks version numbers and secrets.
  2. `Scripts/edge/asc/asc.mjs` (no dependencies) checks the API key, registers the five bundle ids if
     missing, notes the team's development certificates, and stops early if App Store Connect has no app
     record for `com.edgeitky.vault` yet.
  3. xcodegen, then `xcodebuild archive` with automatic signing (`-allowProvisioningUpdates` + API key).
     Xcode registers the app group and capabilities and creates a temporary Apple Development certificate.
  4. `xcodebuild -exportArchive` with `method app-store-connect`, `destination upload`: re-signs with
     Apple's cloud-managed distribution certificate and uploads to App Store Connect.
  5. Deletes the development certificate the run created, and the key file.
  The build shows up in TestFlight after Apple's processing (5-30 minutes).
- Runner: `xcode-27` (GitHub-hosted, macOS 27 with Xcode 27), Xcode from `.xcode-version` or the newest of the same major version
  (`Scripts/edge/select-xcode.sh`).

## Secrets (names only)

`EDGE_APPLE_TEAM_ID`, `EDGE_ASC_KEY_ID`, `EDGE_ASC_ISSUER_ID`, `EDGE_ASC_KEY_P8`.
Set by `Scripts/edge/Set-AppleSecrets.ps1` on Jeff's PC (reads the .p8 from Downloads, asks for the ids with
one * per character typed, pipes values to `gh secret set`). The .p8 itself belongs in the Edge IT vault.
The API key must have the **Admin** role (App Manager cannot register app ids, app groups or use cloud
signing).

## One-time setup (done once per Apple account)

1. Jeff: Apple Developer Program membership (done 2026-12).
2. Jeff: create the App Store Connect API key and run `Set-AppleSecrets.ps1`.
3. Run `TestFlight build` with `upload` off: registers the bundle ids and proves signing works.
4. App Store Connect > Apps > + > New App: platform iOS, name "Edge IT Vault", primary language English (U.S.),
   bundle id `com.edgeitky.vault`, SKU `edge-it-vault-ios`, user access Full.
5. Run `TestFlight build` with `upload` on. Then in App Store Connect > TestFlight answer the export
   compliance question for the build (the app uses standard encryption; Jeff's declaration), add
   internal testers (Edge IT staff with App Store Connect access) and install with the TestFlight app.

## Release to the App Store (only with Jeff's explicit go)

App Store Connect > the app > iOS App > + version (2026.11.0 or the current marketing version) > pick the
TestFlight build > listing text (fastlane/metadata_edge/en-US), screenshots (6.9" iPhone required),
privacy policy URL, App Privacy answers, App Review sign-in (play-review style local demo account; Jeff
types the password) > Add for Review > Submit. Make the repo public first (GPL).

## Pitfalls

- Cloud sessions can't download GitHub artifacts or push tags: start runs from the GitHub UI.
- Each upload needs a new build number; re-running the same version fails at upload with "bundle version
  already used". Bump the version.
- Upstream merges: take only releases Vaultwarden supports, then rerun `Scripts/edge/rebrand_strings.py`
  and `node Scripts/edge/brand/render.js`.
