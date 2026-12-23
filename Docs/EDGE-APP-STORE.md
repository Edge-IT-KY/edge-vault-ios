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
  3. xcodegen, then `xcodebuild archive` signed ad hoc (with the app's entitlements). The Apple team has
     no registered iPhones, so Xcode automatic signing can't make development profiles; none are needed.
  4. Makes this run's Apple Distribution certificate (CSR from openssl, `asc.mjs create-dist-cert`) and App
     Store profiles for the five ids (`asc.mjs make-profiles`), imports them into a temporary keychain,
     exports the .ipa with manual signing and uploads it with `xcrun altool --upload-app` and the API key.
     (`xcodebuild -exportArchive` with the API key fails with "Authentication failed"; don't go back to it.)
  5. Always: deletes the profiles, revokes the certificate (`asc.mjs cleanup-signing`), removes the keychain
     and the key file. Uploaded builds are not affected.
  The build shows up in TestFlight after Apple's processing (5-30 minutes).
- Runner: `xcode-27` (GitHub-hosted, macOS 27 with Xcode 27), Xcode from `.xcode-version` or the newest of the same major version
  (`Scripts/edge/select-xcode.sh`).

- `App Store listing` (`edge-app-store-listing.yml`, Linux): Run workflow. `Scripts/edge/asc/listing.mjs`
  sets the listing from `fastlane/metadata_edge` (name, subtitle, description, keywords, promotional text,
  support/marketing/privacy URLs, category, copyright, App Review contact, demo account name, review notes),
  uploads the screenshots from branch `edge-screenshots` (6.9" iPhone `*.png`, 13" iPad `ipad-*.png`),
  selects the newest processed build and prints the builds' state and export compliance. Submits only when `submit` is ticked.
  Input `app: safari` does the same for the Mac app (Edge IT Vault for Safari) from `fastlane/metadata_edge_safari`
  and `fastlane/screenshots_edge_safari`.
- `Store screenshots` (`edge-screenshots.yml`): renders the iPhone and iPad screenshots on simulators and
  force-pushes them to branch `edge-screenshots`.
- `Safari app (Mac App Store)` (`edge-safari-mac.yml`, runner `xcode-27`): the Mac app "Edge IT Vault for Safari"
  (bundle `com.edgeitky.vault-safari`, extension `com.edgeitky.vault-safari.extension`, both registered for macOS by
  `Scripts/edge/asc/mac.mjs`). Code: Edge-IT-KY/edge-vault-extension, `apps/browser/src/safari` (Xcode project
  `desktop.xcodeproj`, scheme `desktop`) wrapping `npm run build:prod:safari` (Manifest V2, same code as Chrome).
  Daily at 6:17 AM ET and by hand; uploads only when App Store Connect has no build of the extension's version yet
  (input `force` uploads anyway). Version = extension version; build = major*10000+minor*100+patch, then `.run number`.
  Signs like TestFlight but for the Mac: this run's Mac App Distribution + Mac Installer Distribution certificates and
  Mac App Store profiles, export to a signed .pkg, `altool -t macos`, then delete the profiles. The certificates are
  kept (a revoked installer certificate gets the build rejected at review, ITMS-90721). Nothing revokes them
  automatically: at the team limit the run fails with a 409 until a person frees a slot (Apple Developer portal >
  Certificates, with Jeff's OK; never one that signed a build still to be reviewed). Pull requests that change it
  build the archive only: no certificates, signing or upload. Needs the macOS app record in App Store Connect once (Apps > + > New App >
  macOS, name "Edge IT Vault for Safari", bundle id `com.edgeitky.vault-safari`, SKU `edge-it-vault-safari`).
- `Apple certificates` (`edge-apple-certs.yml`, Linux): lists certificates; can revoke development
  certificates or certificates named by id (Jeff's yes), or register a test iPhone.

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

1. Run `Store screenshots`, then `App Store listing` (fills in everything the API allows).
2. Jeff in App Store Connect: answer export compliance for the build (TestFlight), type the demo account
   password (App Store > the version > App Review Information; demo user `play-review@edgeitky.com`, a local
   vault login, not SSO), App Privacy answers (Data collection: Email address, Name, User ID and Device ID for App
   Functionality, linked to the user, not used for tracking; everything else Not collected), age rating
   questionnaire, price (Free) and availability, content rights.
3. Make the repo public (GPL), then Add for Review > Submit (Jeff's click).

### Resubmitting after a rejection (or an Invalid Binary)

1. Fix the problem, upload a new build and wait until it is `VALID` (`App Store listing` with `status_only`).
2. With Jeff's go, run `App Store listing` with `submit` ticked. It selects the build, copies the export compliance
   answer and tries to resubmit the open submission (state `UNRESOLVED_ISSUES`).
3. If the run fails with a 409 and "NOT submitted", finish on the website: App Store Connect > the app >
   Distribution > the version > **Update Review** > **Resubmit to App Review**. This happened with Safari 2026.12.2 on
   2026-12-22: the API refused, the website accepted. Apple's reason was cut off in that log; the script now prints it.
4. Check with `status_only`: the submission must say `WAITING_FOR_REVIEW`.

Privacy policy: https://github.com/Edge-IT-KY/edge-vault-extension/blob/main/PRIVACY-IOS.md

## Pitfalls

- Cloud sessions can't download GitHub artifacts or push tags: start runs from the GitHub UI.
- Each upload needs a new build number; re-running the same version fails at upload with "bundle version
  already used". Bump the version.
- Upstream merges: take only releases Vaultwarden supports, then rerun `Scripts/edge/rebrand_strings.py`
  and `node Scripts/edge/brand/render.js`.
