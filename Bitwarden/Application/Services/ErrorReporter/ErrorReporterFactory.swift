import BitwardenKit
import BitwardenShared

/// A factory to create `ErrorReporter` instances.
enum ErrorReporterFactory {
    // MARK: Static Functions

    /// Creates the default error reporter.
    static func makeDefaultErrorReporter() -> ErrorReporter {
        // Edge IT Vault: no Firebase Crashlytics. Errors are only written to the device log.
        OSLogErrorReporter()
    }
}
