import UIKit

/// Edge IT: automatic force update.
///
/// A small file on the `app-min` branch of this repo (`min.json`, written by the "Force update" workflow once an App
/// Store version is really live) says the oldest build that may still be used. When this build is older, the app
/// shows only an "Update now" screen that opens the App Store. Any problem reading the file (offline, bad JSON,
/// timeout) means no gate, so a broken file can never lock people out. A min of 0 means off.
enum EdgeForceUpdate {
    /// Where the minimum build is published.
    static let minURL = URL(string: "https://raw.githubusercontent.com/Edge-IT-KY/edge-vault-ios/app-min/min.json")!

    /// The App Store page of Edge IT Vault.
    static let storeURL = URL(string: "https://apps.apple.com/app/id6847311915")!

    /// The text color of the "Update needed" message. The system's secondary grey is too faint on white (3.4:1), so
    /// light mode uses a darker grey (7:1, above the 4.5:1 accessibility minimum). Dark mode keeps the system color.
    static let messageColor = UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor.secondaryLabel.resolvedColor(with: traits)
            : UIColor(white: 0.35, alpha: 1)
    }

    /// Whether `build` is older than `minBuild` (a `minBuild` of 0 or less never gates).
    static func isBlocked(build: Int, minBuild: Int) -> Bool {
        minBuild > 0 && build < minBuild
    }

    /// Reads the build number from the app's Info.plist.
    static var currentBuild: Int {
        Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? Int.max
    }

    /// Fetches the minimum build; nil when it can't be read.
    static func fetchMinBuild() async -> Int? {
        var request = URLRequest(url: minURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let minBuild = json["min_build"] as? Int
        else { return nil }
        return minBuild
    }
}

/// Shows the "Update now" screen above everything in the scene when the build is too old.
@MainActor
final class EdgeForceUpdateWindow {
    private var window: UIWindow?

    /// Checks the minimum build and shows or removes the screen.
    func check(in scene: UIWindowScene) async {
        guard let minBuild = await EdgeForceUpdate.fetchMinBuild() else { return }
        if EdgeForceUpdate.isBlocked(build: EdgeForceUpdate.currentBuild, minBuild: minBuild) {
            show(in: scene)
        } else {
            window?.isHidden = true
            window = nil
        }
    }

    private func show(in scene: UIWindowScene) {
        guard window == nil else { return }
        let controller = UIViewController()
        controller.view.backgroundColor = .systemBackground

        let title = UILabel()
        title.text = "Update needed"
        title.font = .preferredFont(forTextStyle: .title1)
        title.textAlignment = .center

        let message = UILabel()
        message.text = "This version of Edge IT Vault is out of date. Update it from the App Store to keep using it. "
            + "Your vault is safe and nothing was lost."
        message.font = .preferredFont(forTextStyle: .body)
        message.textColor = EdgeForceUpdate.messageColor
        message.textAlignment = .center
        message.numberOfLines = 0

        var configuration = UIButton.Configuration.filled()
        configuration.title = "Update now"
        let button = UIButton(configuration: configuration, primaryAction: UIAction { _ in
            UIApplication.shared.open(EdgeForceUpdate.storeURL)
        })

        let stack = UIStackView(arrangedSubviews: [title, message, button])
        stack.axis = .vertical
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        controller.view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: controller.view.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: controller.view.layoutMarginsGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: controller.view.layoutMarginsGuide.trailingAnchor, constant: -16),
        ])

        let newWindow = UIWindow(windowScene: scene)
        newWindow.rootViewController = controller
        newWindow.windowLevel = UIWindow.Level.alert + 2
        newWindow.isHidden = false
        window = newWindow
    }
}
