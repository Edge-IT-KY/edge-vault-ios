# Changelog

Every change to Edge IT Vault for iOS gets a version number and an entry here. The Edge IT version is
listed first, followed by the upstream Bitwarden release it is based on. The app's own marketing version
(`MARKETING_VERSION`) stays at (or just above) the upstream number, because the server uses it to check
client compatibility, and must go up after each App Store approval; the App Store build number is major*10000 + minor*100 + patch of the Edge IT version.

## 0.3.17 (2027-01-01), based on upstream v2026.11.0-bwpm

- Wording fix in Account security.

## 0.3.16 (2027-01-01), based on upstream v2026.11.0-bwpm

- Unlock with the device’s own lock.

## 0.3.15 (2026-12-30), based on upstream v2026.11.0-bwpm

- Reliability fixes.

## CI only (2026-12-30, TestFlight emails)

- A TestFlight upload now turns off "notify testers" for its build, so testers are not emailed for every build. No app change.

## 0.3.14 (2026-12-29), based on upstream v2026.11.0-bwpm

- New build number only, for the first upload with Apple-managed signing. No app change.

## CI only (2026-12-29, iPhone signing)

- The TestFlight build now uses Apple-managed (cloud) signing, like Edge IT's other iPhone apps. It no longer creates a distribution certificate for each run and revokes it afterwards, so Apple stops sending "certificate revoked" emails. No app change.

## 0.3.13 (2026-12-29), based on upstream v2026.11.0-bwpm

- California age signal: where Apple says it is required (Civil Code 1798.500-.505), the app asks once at launch for an age range. The range stays on the device, is not sent anywhere and changes nothing yet. Main app only. No Android or extension change.
- App version 2026.11.4 (2026.11.3 is approved, so Apple takes no new builds of it).

## Test builds only (2026-12-29, demo sign-in)

- A test build made by hand has a "Use demo account" button (Docs/TEST-BUILD.md). TestFlight and App Store builds do not contain it, and CI fails if they do. No app change for users.

## CI only (2026-12-27, store screenshots)

- The store screenshots branch is updated only from main. No app change.

## CI only (2026-12-27, force update check)

- The Force update workflow now fails, and leaves the published minimum unchanged, when it cannot read the live build. No app change.

## CI only (2026-12-27, simulator workflows)

- The two simulator workflows are now manual only; removed an old branch trigger and pinned commit. No app change.

## 0.3.12 (2026-12-24), based on upstream v2026.11.0-bwpm

- App version (`MARKETING_VERSION`) raised from 2026.11.2 to 2026.11.3, because Apple takes no more builds for 2026.11.2. No app changes.

## 0.3.11 (2026-12-24), based on upstream v2026.11.0-bwpm

- Passkeys created on iPhone and iPad now carry the Edge IT Vault provider ID.

## 0.3.10 (2026-12-23), based on upstream v2026.11.0-bwpm

- Safari (Mac) build accepts the stored signing key even when it was saved from Windows PowerShell.
- No app changes.

## 0.3.9 (2026-12-23), based on upstream v2026.11.0-bwpm

- Safari (Mac) build reuses the same signing certificates on every run instead of making new ones.
- No app changes. No TestFlight build is made for this version.

## 0.3.8 (2026-12-23), based on upstream v2026.11.0-bwpm

- Safari (Mac) build workflow no longer revokes certificates on its own; pull request runs make no certificates.
- No app changes. No TestFlight build is made for this version.

## 0.3.7 (2026-12-23), based on upstream v2026.11.0-bwpm

- New: the Simulator test also checks the welcome and sign-in screens, in portrait and landscape, and repeats a part once
  when the simulator itself could not start or stop an app.
- New: the "Intel simulator build" workflow builds the app for the simulator on an Intel Mac.
- No app changes. No TestFlight build is made for this version.

## 0.3.6 (2026-12-22), based on upstream v2026.11.0-bwpm

- App Store screenshots: the Send tab is gone from the vault and generator pictures, because the app no longer has it
  (removed in 0.2.0). They are rendered again with the current Edge IT colors.
- App Store "What's New" text for 2026.11.2 (build 305): the update screen and no "Create account". No app changes.

## 0.3.5 (2026-12-22), based on upstream v2026.11.0-bwpm

- Removed: "Create account" on the first (welcome) screen and on the sign-in screen, because sign-ups are off on
  vault.edgeitky.com. The welcome screen always showed it, and the sign-in screen showed it until the server settings
  had loaded. Android already hides both. The welcome screen now has only "Log in".
- Changed: the grey message on the "Update needed" screen is darker in light mode, so it is easier to read (contrast
  about 7 to 1, was 3.4 to 1). Dark mode is unchanged.

## 0.3.4 (2026-12-22), based on upstream v2026.11.0-bwpm

- New: **Simulator test** workflow (`edge-simulator-test.yml`, `Scripts/edge/simulator/`). It builds a chosen commit for
  the iPhone simulator and checks that the app opens, copes with a failing network, blocks old builds and shows a
  readable update screen in light and dark mode. No app changes.
- Changed: build 304.

## 0.3.3 (2026-12-22), based on upstream v2026.11.0-bwpm

- App Store listing workflow, `submit`: when Apple's API refuses to resubmit a rejected submission (409), the run
  still fails, but says that nothing was sent and gives the website steps that work (Update Review > Resubmit to App
  Review). The steps are also in `Docs/EDGE-APP-STORE.md`.
- App Store Connect scripts: errors now show every reason Apple gives, including the nested ones. They were cut off
  at 600 characters, which hid why the Safari resubmission was refused.

## 0.3.2 (2026-12-22), based on upstream v2026.11.0-bwpm

- App version (`MARKETING_VERSION`) raised from 2026.11.1 to 2026.11.2. 0.2.2 is live on the App Store as 2026.11.1,
  and App Store Connect closes a version's build train once it is approved, so 0.3.1 could not be uploaded. No other
  app changes since 0.3.1.

## 0.3.1 (2026-12-22), based on upstream v2026.11.0-bwpm

- Fix: the Force update workflow found the Safari Mac app instead of the iPhone app (App Store Connect's bundle id
  filter is a prefix match), so it saw no live version. It now picks the exact bundle id.

## 0.3.0 (2026-12-22), based on upstream v2026.11.0-bwpm

- New: automatic force update. The new **Force update** workflow (every 30 minutes) asks App Store Connect which build
  is really live (READY_FOR_SALE) and publishes it as `min_build` in `min.json` on the branch `app-min`. The app reads
  that file when it opens and when it comes back to the front: a build older than `min_build` shows only an
  "Update now" screen that opens the App Store. A build still in App Review is newer than the live one, so the
  reviewer is never blocked, and any problem reading the file (offline, bad file) means no gate.
  It is **off** until the repository variable `EDGE_FORCE_UPDATE` is `on` (min_build stays 0). Phones with an older
  build than this one update once by hand. Code: `EdgeForceUpdate.swift` (+ tests), `Scripts/edge/asc/live-build.mjs`.

## 0.2.6 (2026-12-21), based on upstream v2026.11.0-bwpm

- App Store listing workflow, `submit`: after a rejection or an Invalid Binary, App Store Connect keeps the old
  review submission open (Unresolved issues) and refuses a new one. Submit now reuses that open submission, adding
  the version only if it is not in it yet, then sends it to App Review again.

## 0.2.5 (2026-12-21), based on upstream v2026.11.0-bwpm

- Safari (Mac) build workflow: no longer revokes its signing certificates after the upload. App Review rejected
  Safari 0.12.5 (build 1205.8) with ITMS-90721 "Certificate Revoked" because the installer certificate that signed
  the .pkg had been revoked. When the team is at Apple's certificate limit, the oldest certificate of that type is
  revoked before a new one is made. No change to the app itself.

## 0.2.4 (2026-12-21), based on upstream v2026.11.0-bwpm

- App Store listing workflow: new "status only" box prints the App Review status and builds without changing
  anything. No change to the app itself.

## 0.2.3 (2026-12-20), based on upstream v2026.11.0-bwpm

- App Store listing workflow: when the last App Store version is already approved, it now creates the next version
  from the newest processed build, and sets What's New from `fastlane/metadata_edge/en-US/release_notes.txt`.
- New "submit" box on the App Store listing workflow (off by default): answers export compliance on the selected
  build with the same answer as the previous build (only if not answered yet) and sends the version to App Review.
  Tick it only after Jeff's go for that release. No change to the app itself.

## 0.2.2 (2026-12-20), based on upstream v2026.11.0-bwpm

- CI: new "Unit tests" job in the Build workflow, run by hand only (Actions > Build > Run workflow), because
  GitHub's free Mac runner runs out of memory building the test bundles. It runs the Password Manager tests on an iOS Simulator: the
  Unit test plan (app, shared code, extensions) and then the ViewInspector plan (SwiftUI views), each stopped if it
  hangs and reported as annotations on the pull request (failing tests, or where it stopped). The full Default plan
  in one go took 1 h 45 min and twice hung or lost the runner. Shared-kit and networking tests (no Edge IT changes)
  and the snapshot tests (disabled upstream) are not run.
- Tests: upstream tests that still expected Bitwarden's US cloud as the default server now expect
  vault.edgeitky.com (`EnvironmentServiceTests`, `RegionHelperTests`), and the sign-in screen test checks that the
  hidden "Logging in on" region button is not shown. No change to the app itself.

## 0.2.1 (2026-12-20), based on upstream v2026.11.0-bwpm

- App version (`MARKETING_VERSION`) raised from 2026.11.0 to 2026.11.1. App Store Connect closes a version's build
  train once it is approved, so 0.2.0 could not be uploaded under 2026.11.0. 2026.11.1 matches the Android app's
  version and the vault server accepts it. No app changes.

## 0.2.0 (2026-12-20), based on upstream v2026.11.0-bwpm

Brings the iPhone app in line with the Edge IT Vault extension and Android app.

- New: account recovery auto-enroll. After you unlock with your master password, the app enrolls you in account
  recovery for every organization whose policy turns on automatic enrollment (same as the extension and Android
  0.4.0), so Edge IT can reset a forgotten master password from Commander. It runs in the background and never
  blocks unlocking.
- Locked settings, like Android 0.2.7: the vault locks after 15 minutes and the clipboard is cleared after 1 minute.
  Both pickers show the setting greyed out with a note that Edge IT manages it.
- Removed: Send (tab, share extension) and Export vault. Delete account stays, because Apple requires apps that can
  create accounts to offer deletion in the app.
- Work-account sign-in no longer asks for an organization identifier; it uses the Edge IT one, as on Android.
- Help and feedback, privacy policy, organizations and terms links now go to Edge IT (edgeitky.com, the Edge IT
  Vault privacy policy) instead of Bitwarden pages; related texts name Edge IT Vault and vault.edgeitky.com.
- New Edge IT colours: buttons, links, switches and highlights use Edge IT royal blue (#0707A8) and the dark mode uses
  Edge IT navy, matching the extension and Android app.
- Repo: Edge IT `CLAUDE.md`, "Back up to R2" and "Secret scan" workflows (as in the other Edge IT repos). The backup
  needs the `CLOUDFLARE_API_TOKEN` repository secret and skips with a warning until it is set.

## 0.1.8 (2026-12-17), based on upstream v2026.11.0-bwpm

- "App Store listing" workflow gets an `app` input: `safari` pushes the Mac App Store listing of Edge IT Vault for
  Safari (`fastlane/metadata_edge_safari`, screenshots `fastlane/screenshots_edge_safari`, 1280x800 Mac set) through
  the same `listing.mjs` (`ASC_PLATFORM=MAC_OS`). The iPhone app is unchanged.

## 0.1.7 (2026-12-17), based on upstream v2026.11.0-bwpm

- New workflow "Safari app (Mac App Store)" (`edge-safari-mac.yml`, helper `Scripts/edge/asc/mac.mjs`): builds Edge IT
  Vault for Safari (the Mac app that carries the Edge IT Vault browser extension, code in Edge-IT-KY/edge-vault-extension
  under `apps/browser/src/safari`), signs it for the Mac App Store with certificates and profiles made for the run and
  deleted afterwards, and uploads it to App Store Connect (bundle `com.edgeitky.vault-safari`). Runs daily and uploads
  only when the extension has a version App Store Connect does not have yet; never submits for review. The iPhone app
  itself is unchanged.

## 0.1.6 (2026-12-16), based on upstream v2026.11.0-bwpm

- New: `listing.mjs status` prints, read-only, each App Store version's review state and the review
  submissions with their items, plus the latest builds. The "App Store listing" workflow runs it on pull
  requests (in place of `builds`), so the review status can be checked through the API without a browser
  sign-in. Apple's API does not return Resolution Center messages; those stay in App Store Connect.

## 0.1.5 (2026-12-15), based on upstream v2026.11.0-bwpm

- New: "App Store listing" workflow (`edge-app-store-listing.yml`, Linux) and `Scripts/edge/asc/listing.mjs`
  put the App Store listing into App Store Connect through the API: name, subtitle, description, keywords,
  promotional text, support, marketing and privacy policy URLs, category (Productivity, Utilities),
  copyright, App Review contact, demo account name and review notes, and the screenshots. It selects the
  newest processed build and prints each build's processing state and export compliance. It never submits
  for review; the demo account password and the App Privacy answers stay with Jeff.
- New listing files in `fastlane/metadata_edge` (privacy_url, marketing_url, promotional_text, copyright,
  categories, review_information).
- Store screenshots now also come in 13" iPad size (2064 x 2752, `ipad-*.png`), which the App Store
  requires because the app runs on iPad.
- `Scripts/edge/asc/lib.mjs`: the API helpers shared by `asc.mjs` and `listing.mjs`.
- Runbook updated with the current signing method and release steps.
- Build number 105.

## 0.1.4 (2026-12-14), based on upstream v2026.11.0-bwpm

- Fixed: the TestFlight build no longer needs a registered test iPhone (the Apple team has none). The
  archive is signed locally (ad hoc, with its entitlements). Each run then makes its own Apple
  Distribution certificate and App Store profiles through the App Store Connect API, exports the .ipa with
  manual signing, uploads it with `altool`, and deletes the certificate and profiles again.
- The app group `group.com.edgeitky.vault` and the app ID capabilities (App Groups on all five ids;
  AutoFill Credential Provider, Push Notifications and NFC Tag Reading on the app; AutoFill on the
  extension) were set up once in the Apple developer portal, since the API can't assign app groups.
- Build number 104.

## 0.1.3 (2026-12-14), based on upstream v2026.11.0-bwpm

- New: the "Apple certificates" workflow can register an iPhone as a test device (`device_name`,
  `device_udid`). Xcode automatic signing can't make development profiles while the Apple team has no
  devices, which is where the TestFlight build stopped after the old certificates were revoked.
- Build number 103.

## 0.1.2 (2026-12-14), based on upstream v2026.11.0-bwpm

- New: "Apple certificates" workflow (Linux, read-only) and `asc.mjs list-certs`, which list the Apple
  team's signing certificates by type, name and expiry. The TestFlight build prints the same list. The
  first TestFlight dry run failed because the team is at Apple's limit of development certificates.
- New: the "Apple certificates" workflow can revoke all development certificates when run by hand with
  `revoke_dev_certs` = yes. Only with Jeff's go.
- Build number 102.

## 0.1.1 (2026-12-09), based on upstream v2026.11.0-bwpm

- New: App Store screenshots made from the real app screens with sample data (vault, password generator,
  sign-in) at the 6.9" iPhone size, by the `EdgeStoreScreenshotsTests` test and the "Store screenshots"
  workflow. The PNGs land on the branch `edge-screenshots`. The test skips itself in normal test runs.
- Fixed: the padlock in the login and launch screen logo showed as a plain blue square, because the image
  was tinted as a template. It now keeps its own colors.
- Build number 101.

## 0.1.0 (2026-12-09), based on upstream v2026.11.0-bwpm

- New: Edge IT Vault branding. App name "Edge IT Vault" on the home screen and in Settings > Passwords >
  AutoFill, the padlock app icon with the Edge IT "E" on navy, and the padlock logo on the login and
  launch screens.
- New: bundle id `com.edgeitky.vault` (app group `group.com.edgeitky.vault`), so it installs next to the
  stock Bitwarden app.
- New: the server is preset to https://vault.edgeitky.com and the region picker ("Logging in on") is
  hidden. A managed app configuration `baseEnvironmentUrl` still overrides it.
- Changed: every "Bitwarden" in the app's text says "Edge IT Vault", in English and all other languages
  (`Scripts/edge/rebrand_strings.py`, same rules as Android). Mentions of Bitwarden's separate
  Authenticator app stay as they are.
- Removed: Firebase Crashlytics (no crash data leaves the phone), the Apple Watch app, iCloud container and
  Bitwarden's associated domains, and Bitwarden's export-compliance code.
- New: GitHub Actions: simulator build on every pull request (`edge-build.yml`) and a signed build that
  uploads to App Store Connect / TestFlight (`edge-testflight.yml`). Upstream workflows removed.
- Build number 100, marketing version 2026.11.0. Not submitted for App Store review.
