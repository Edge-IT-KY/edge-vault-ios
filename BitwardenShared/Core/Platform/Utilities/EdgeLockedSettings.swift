import BitwardenKit

// MARK: - EdgeLockedSettings

/// Edge IT Vault: the settings Edge IT sets for every user and the features it removed, the same
/// in every Edge IT Vault app (Android 0.2.7, extension 0.13.0).
///
/// - The vault locks after 15 minutes.
/// - Copied passwords are cleared from the clipboard after 1 minute.
/// - Send and Export vault are removed. Edge IT shares passwords with the Commander's one-time
///   password links instead.
/// - Signing in with a work account never asks for an organization identifier: the vault server
///   accepts any, so a fixed one is used when the server does not return one.
///
/// The settings screens show a short note instead of the choices.
///
public enum EdgeLockedSettings {
    // MARK: Properties

    /// Whether the Edge IT Vault settings apply. Only the upstream unit tests turn this off
    /// (`BitwardenTestCase.setUp`), so they keep testing upstream behaviour.
    public nonisolated(unsafe) static var isEnabled = true

    /// The vault timeout Edge IT sets.
    public static let sessionTimeout = SessionTimeoutValue.fifteenMinutes

    /// How long copied values stay on the clipboard.
    public static let clearClipboard = ClearClipboardValue.oneMinute

    /// The organization identifier used for work-account sign-in when the server returns none.
    public static let fallbackOrgIdentifier = "edge-it-vault"

    /// The note shown instead of the session timeout choices.
    public static let sessionTimeoutNote =
        "Set by Edge IT: Edge IT Vault locks after 15 minutes. "
            + "Unlock it with your device’s lock or your master password."

    /// The note shown instead of the clear clipboard choices.
    public static let clearClipboardNote =
        "Set by Edge IT: copied passwords are cleared from the clipboard after 1 minute."

    /// The note shown on the work-account sign-in screen instead of the identifier field.
    public static let singleSignOnNote =
        "Edge IT Vault opens your work account sign-in. If the sign-in window closed, tap Log in."
}
