# Edge IT Vault for iOS

The password manager Edge IT provides to its clients, for iPhone and iPad. It connects to Edge IT's own
server, https://vault.edgeitky.com, and works with the Edge IT Vault browser extension and Android app.

This is a fork of the open-source [Bitwarden iOS app](https://github.com/bitwarden/ios) (GPL-3.0). It is
not affiliated with or endorsed by Bitwarden, Inc. The upstream README is in
[Docs/UPSTREAM-README.md](Docs/UPSTREAM-README.md).

- What changed from upstream, version by version: [CHANGELOG.md](CHANGELOG.md)
- How builds are signed and sent to TestFlight / the App Store: [Docs/EDGE-APP-STORE.md](Docs/EDGE-APP-STORE.md)
- Related: [edge-vault-android](https://github.com/Edge-IT-KY/edge-vault-android),
  [edge-vault-extension](https://github.com/Edge-IT-KY/edge-vault-extension)

## Building

Needs a Mac with the Xcode version in `.xcode-version`, plus Homebrew. Then:

```bash
brew install mint
mint bootstrap
mint run xcodegen --spec project-bwk.yml
mint run xcodegen --spec project-pm.yml
open Bitwarden.xcworkspace   # scheme "Bitwarden"
```

CI does the same on GitHub's macOS runners: `.github/workflows/edge-build.yml` (simulator build on every
pull request) and `.github/workflows/edge-testflight.yml` (signed build, uploaded to TestFlight).

## License

GPL-3.0, see [LICENSE.txt](LICENSE.txt). Based on Bitwarden, © Bitwarden Inc.
