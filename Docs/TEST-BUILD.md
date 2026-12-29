# Test build with a demo sign-in

A test build shows **Use demo account** on the sign-in and lock screens. It is the only build compiled
with `DEMO_SIGNIN` and given `UIFileSharingEnabled`. TestFlight and App Store builds have neither, and
`Scripts/edge/check-demo-signin.sh` fails the TestFlight workflow before upload if they do.

No sign-in is in the app, this repo or CI; this repo is public.

## Get it

1. The iPhone must be a registered test device, once: Actions > **Apple certificates** > Run workflow with
   `device_name` and `device_udid` (`pymobiledevice3 usbmux list` shows the UDID).
2. Actions > **Test build** > Run workflow. Download the `edge-it-vault-ios-test-ipa` artifact (kept 3 days).
   Anyone signed in to GitHub can download it. It holds no sign-in, but its profile lists the registered
   devices' UDIDs.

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

## After testing

The workflow keeps the run's distribution certificate, because an ad hoc app stops opening when its
certificate is revoked. Its id is in the run summary. When testing is done, revoke it: **Apple
certificates** > `revoke_cert_ids` (needs Jeff's OK). The team has a small limit of distribution
certificates, so don't let them pile up: a full limit also stops the TestFlight build.
