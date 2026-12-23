// swiftlint:disable:this file_name
import BitwardenKit
import BitwardenKitMocks
import BitwardenResources
import BitwardenSdk
import SwiftUI
import XCTest

@testable import BitwardenShared
@testable import BitwardenSharedMocks

// MARK: - EdgeStoreScreenshotsTests

/// Edge IT Vault: renders the App Store screenshots from the real views with sample data: 6.9" iPhone
/// (1320 x 2868 px) on an iPhone simulator, 13" iPad (2064 x 2752 px, files named `ipad-*`) on an iPad
/// simulator. Runs only when `EDGE_SCREENSHOTS_DIR` is set (the "Store screenshots"
/// workflow passes `TEST_RUNNER_EDGE_SCREENSHOTS_DIR`), so normal test runs skip it.
///
class EdgeStoreScreenshotsTests: BitwardenTestCase {
    // MARK: Properties

    /// The folder the PNG files are written to.
    var outputDirectory: URL!

    /// True when the tests run on an iPad simulator.
    @MainActor var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// The screen size in points: 13" iPad (rendered at 2x) or 6.9" iPhone (rendered at 3x).
    @MainActor var screenSize: CGSize { isPad ? CGSize(width: 1032, height: 1376) : CGSize(width: 440, height: 956) }

    // MARK: Setup

    override func setUpWithError() throws {
        try super.setUpWithError()
        guard let path = ProcessInfo.processInfo.environment["EDGE_SCREENSHOTS_DIR"], !path.isEmpty else {
            throw XCTSkip("Set EDGE_SCREENSHOTS_DIR to render the App Store screenshots.")
        }
        outputDirectory = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
    }

    // MARK: Screenshots

    /// The vault with sample logins.
    @MainActor
    func test_screenshot_1_vault() throws {
        let processor = MockProcessor<VaultListState, VaultListAction, VaultListEffect>(state: VaultListState())
        processor.state.loadingState = .data(Self.sampleVault)
        let view = VaultListView(
            store: Store(processor: processor),
            timeProvider: MockTimeProvider(.mockTime(Date(year: 2026, month: 12, day: 9))),
        )
        try render(view, title: Localizations.myVault, selectedTab: 0, name: "1-vault")
    }

    /// The password generator.
    @MainActor
    func test_screenshot_2_generator() throws {
        let processor = MockProcessor<GeneratorState, GeneratorAction, GeneratorEffect>(state: GeneratorState())
        processor.state.generatorType = .password
        processor.state.generatedValue = "t7#Qm9v!Lr2zWx4@pKe8"
        let view = GeneratorView(store: Store(processor: processor))
        try render(view, title: Localizations.generator, selectedTab: 1, name: "2-generator")
    }

    /// The sign-in screen.
    @MainActor
    func test_screenshot_3_sign_in() throws {
        let processor = MockProcessor<LandingState, LandingAction, LandingEffect>(state: LandingState())
        processor.state.email = "jordan@yourcompany.com"
        processor.state.isRememberMeOn = true
        // vault.edgeitky.com has sign-ups turned off, so the app hides "Create account".
        processor.state.isCreateAccountButtonHidden = true
        let view = LandingView(store: Store(processor: processor))
        try render(view, title: nil, selectedTab: nil, name: "3-sign-in")
    }

    // MARK: Private

    /// Puts the view in the same containers the app uses (navigation bar, tab bar), lays it out at
    /// the 6.9" iPhone size with a status bar inset, and writes a PNG.
    @MainActor
    private func render(_ view: some View, title: String?, selectedTab: Int?, name: String) throws {
        let hosting = UIHostingController(rootView: view)
        hosting.title = title
        let navigation = UINavigationController(rootViewController: hosting)
        navigation.navigationBar.prefersLargeTitles = title != nil
        navigation.isNavigationBarHidden = title == nil

        let root: UIViewController
        if let selectedTab {
            let tabs = UITabBarController()
            // No Send tab: the app hides it (0.2.0).
            let items: [(String, String)] = [
                (Localizations.vaults, "lock.shield"),
                (Localizations.generator, "arrow.triangle.2.circlepath"),
                (Localizations.settings, "gearshape"),
            ]
            tabs.viewControllers = items.enumerated().map { index, item in
                let controller = index == selectedTab ? navigation : UIViewController()
                controller.tabBarItem = UITabBarItem(title: item.0, image: UIImage(systemName: item.1), tag: index)
                return controller
            }
            tabs.selectedIndex = selectedTab
            root = tabs
        } else {
            root = navigation
        }

        // A window must belong to the host app's scene to be drawn; fall back to a bare window.
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene.map { UIWindow(windowScene: $0) } ?? UIWindow()
        if scene == nil {
            // A bare window has no status bar or home indicator, so leave room for them.
            root.additionalSafeAreaInsets = UIEdgeInsets(top: 62, left: 0, bottom: 34, right: 0)
        }
        window.frame = CGRect(origin: .zero, size: screenSize)
        window.windowLevel = .alert + 1
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = root
        window.makeKeyAndVisible()
        root.view.setNeedsLayout()
        root.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(1.5))

        let format = UIGraphicsImageRendererFormat()
        format.scale = isPad ? 2 : 3
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: screenSize, format: format).image { context in
            UIColor.systemBackground.setFill()
            context.fill(CGRect(origin: .zero, size: screenSize))
            if !window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) {
                window.layer.render(in: context.cgContext)
            }
            drawStatusBar()
        }
        let data = try XCTUnwrap(image.pngData())
        let fileName = isPad ? "ipad-\(name)" : name
        try data.write(to: outputDirectory.appendingPathComponent("\(fileName).png"))
        window.isHidden = true
    }

    /// Draws a simple status bar ("9:41") like Apple's marketing screenshots.
    @MainActor
    private func drawStatusBar() {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 17, weight: .semibold),
            .foregroundColor: UIColor.label,
        ]
        ("9:41" as NSString).draw(at: CGPoint(x: isPad ? 24 : 52, y: isPad ? 8 : 20), withAttributes: attributes)
        let config = UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        var x: CGFloat = screenSize.width - (isPad ? 90 : 110)
        for symbol in ["cellularbars", "wifi", "battery.100percent"] {
            if let image = UIImage(systemName: symbol, withConfiguration: config)?
                .withTintColor(.label, renderingMode: .alwaysOriginal) {
                image.draw(at: CGPoint(x: x, y: isPad ? 10 : 22))
                x += image.size.width + 6
            }
        }
    }

    /// Sample vault: a few logins in Favorites and the item types.
    private static var sampleVault: [VaultListSection] {
        func login(_ id: String, _ name: String, _ username: String, org: String? = nil) -> VaultListItem {
            .fixture(cipherListView: .fixture(
                id: id,
                organizationId: org,
                login: .fixture(username: username),
                name: name,
                subtitle: username,
            ))
        }
        return [
            VaultListSection(
                id: "Favorites",
                items: [
                    login("1", "Work email", "jordan@yourcompany.com"),
                    login("2", "Accounting", "jordan.lee", org: "1"),
                    login("3", "Payroll portal", "jlee@yourcompany.com", org: "1"),
                    login("4", "Office Wi-Fi admin", "admin", org: "1"),
                ],
                name: Localizations.favorites,
            ),
            VaultListSection(
                id: "Types",
                items: [
                    VaultListItem(id: "t1", itemType: .group(.login, 42)),
                    VaultListItem(id: "t2", itemType: .group(.card, 2)),
                    VaultListItem(id: "t3", itemType: .group(.identity, 1)),
                    VaultListItem(id: "t4", itemType: .group(.secureNote, 5)),
                ],
                name: Localizations.types,
            ),
        ]
    }
}
