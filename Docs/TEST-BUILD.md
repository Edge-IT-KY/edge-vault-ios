# Test build with a demo sign-in

A test build shows **Use demo account** on the sign-in and lock screens. It is the only build compiled
with `DEMO_SIGNIN` and given `UIFileSharingEnabled`. TestFlight and App Store builds have neither, and
`Scripts/edge/check-demo-signin.sh` fails the TestFlight workflow before upload if they do.

No sign-in is in the app, this repo or CI; this repo is public.

## Get it

This repo is public, so it has no workflow that publishes a test build: the file would be downloadable
here and lists the registered phones' ids. The Mobile App Development project builds it from a private
repo; ask there for the current `edge-it-vault-ios-test-ipa`. The iPhone must be a registered test device.

It has the store app's bundle id, so it replaces a TestFlight or App Store install on that phone. To go
back, delete it and install from TestFlight again.

## Install and give it the sign-in

Take the account from Edge IT Vault, item "Edge IT Vault (Play review)". Use only that account: it must
belong to no organization and hold no real passwords.

Write `demo-account.json` outside any repo, `{"email": "...", "password": "..."}`, then:

    pymobiledevice3 apps install edge-it-vault-test.ipa
    pymobiledevice3 apps push com.edgeitky.vault demo-account.json Documents/demo-account.json --documents

Delete the local `demo-account.json`. Close and reopen the app: it moves the sign-in to the Keychain and
deletes the copied file. The button then shows. On the lock screen it shows only for the demo account, and
only when the vault unlocks with the master password. It is not in AutoFill or the other extensions.

The Keychain keeps the sign-in after logging out. Deleting the app does not clear it at once; the next
fresh install clears it on first launch, so push the file again.
