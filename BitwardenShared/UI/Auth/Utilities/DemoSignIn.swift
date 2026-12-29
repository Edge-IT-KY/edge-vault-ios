// Edge IT: test builds only (Docs/TEST-BUILD.md). The DEMO_SIGNIN condition is set only by the manual
// "Test build" workflow and the Build check; TestFlight and App Store builds compile none of this file.
// No sign-in is in the app or the repo: the tester copies demo-account.json to the device.
#if DEMO_SIGNIN

import BitwardenKit
import BitwardenResources
import Foundation
import Security
import SwiftUI

// MARK: - DemoSignIn

/// The demo account of a test build, kept in the Keychain.
///
@MainActor
enum DemoSignIn {
    // MARK: Types

    /// The content of `demo-account.json`.
    struct Account: Codable {
        let email: String
        let password: String

        /// Whether `other` is this account's email address.
        func matches(_ other: String) -> Bool {
            email.caseInsensitiveCompare(other) == .orderedSame
        }
    }

    // MARK: Properties

    /// Set by the landing screen's button so the login screen it opens finishes the sign-in.
    static var isSignInPending = false

    /// The Keychain query for the stored account.
    private static let query: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword,
        kSecAttrService: "com.edgeitky.vault.demo-signin",
        kSecAttrAccount: "demo-account",
    ]

    // MARK: Methods

    /// The demo account, after first importing a newly copied `demo-account.json`.
    static func account() -> Account? {
        importFile()
        var result: CFTypeRef?
        let search = query.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
        guard SecItemCopyMatching(search as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(Account.self, from: data)
    }

    /// Moves `Documents/demo-account.json` into the Keychain. The file is deleted even if it can't be
    /// used, so a password never stays in the shared folder. Nothing about it is logged.
    private static func importFile() {
        guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        else { return }
        let file = documents.appendingPathComponent("demo-account.json")
        guard let data = try? Data(contentsOf: file) else { return }
        try? FileManager.default.removeItem(at: file)
        guard (try? JSONDecoder().decode(Account.self, from: data)) != nil else { return }
        SecItemDelete(query as CFDictionary)
        let item = query.merging([
            kSecValueData: data,
            kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]) { $1 }
        SecItemAdd(item as CFDictionary, nil)
    }
}

// MARK: - DemoSignInButton

/// "Use demo account". Empty unless the Keychain has the demo account and, when `email` is given, it is
/// that account's.
///
struct DemoSignInButton: View {
    /// The email address of the account on screen, or `nil` to show the button for any.
    let email: String?

    /// What tapping the button does with the demo account.
    let action: @MainActor (DemoSignIn.Account) async -> Void

    /// The demo account, read when the button appears.
    @State private var account: DemoSignIn.Account?

    // Written out because the private property would make the memberwise initializer private.
    init(email: String? = nil, action: @escaping @MainActor (DemoSignIn.Account) async -> Void) {
        self.email = email
        self.action = action
    }

    var body: some View {
        VStack(spacing: 0) {
            if let account, email.map(account.matches) ?? true {
                AsyncButton {
                    await action(account)
                } label: {
                    Text(verbatim: "Use demo account")
                }
                .accessibilityIdentifier("DemoAccountButton")
                .buttonStyle(.secondary())
            }
        }
        .onAppear { account = DemoSignIn.account() }
    }
}

#endif
