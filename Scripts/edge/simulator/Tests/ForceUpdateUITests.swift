import XCTest

/// Drives the already-installed app on a simulator. min.json is answered by min_json_proxy.py, which reads
/// /tmp/edge/control.json (simulator processes can use the Mac's files). Results go to /tmp/edge/results.txt.
final class ForceUpdateUITests: XCTestCase {
    private let dir = URL(fileURLWithPath: "/tmp/edge")
    private let app = XCUIApplication(bundleIdentifier: "com.edgeitky.vault")
    private let blockedBuild = Int(ProcessInfo.processInfo.environment["APP_BUILD"] ?? "302")! + 1
    private var failed = 0

    func test_forceUpdate() throws {
        continueAfterFailure = true

        serve(["real": true])
        opens("opens with the real min.json", cold: true, fetches: true)
        shot("normal")
        opens("no update screen after switching away and back", cold: false, fetches: true)

        serve(["offline": true])
        opens("opens when the network fails", cold: true, fetches: false)
        opens("network failing, after switching away and back", cold: false, fetches: false)

        serve(["body": "{\"min_build\": \(blockedBuild - 1)}"])
        opens("min_build equal to this build does not block", cold: true, fetches: true)
        serve(["body": "not json"])
        opens("broken file does not block", cold: true, fetches: true)
        serve(["body": "404", "status": 404])
        opens("missing file (404) does not block", cold: true, fetches: true)

        serve(["body": "{\"min_build\": \(blockedBuild)}"])
        blocks("update screen covers the open app", cold: false)
        shot("update-light")
        for delay in [0.0, 1.0, 3.0] {
            serve(["body": "{\"min_build\": \(blockedBuild)}", "delay": delay])
            blocks("blocked cold start, answer after \(delay) s", cold: true)
        }
        readable("light")
        serve(["body": "{\"min_build\": \(blockedBuild)}"])
        for number in 1 ... 3 {
            blocks("blocked cold start, repeat \(number)", cold: true)
        }

        let updateNow = app.buttons["Update now"].firstMatch
        if updateNow.exists { updateNow.tap() }
        sleep(8)
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        let store = XCUIApplication(bundleIdentifier: "com.apple.AppStore")
        shot("after-update-now")
        record("Update now opens the store link", safari.state == .runningForeground || store.state == .runningForeground,
               "app=\(app.state.rawValue) safari=\(safari.state.rawValue) store=\(store.state.rawValue)")
        blocks("still blocked after coming back", cold: false)

        serve(["body": "{\"min_build\": 202}"])
        opens("opens again when min_build goes back down", cold: false, fetches: true)
        XCTAssertEqual(failed, 0)
    }

    /// First launch after a fresh install: welcome screen, sign-in screen, second launch. Sign-ups are off on the
    /// server, so "Create account" must never show.
    func test_firstLaunchOnline() throws {
        firstLaunch("online", control: ["real": true], logInFrom: .portrait)
    }

    /// The same with no network, so the server settings can't have loaded. "Log in" is tapped in landscape here.
    func test_firstLaunchOffline() throws {
        firstLaunch("offline", control: ["offline": true], logInFrom: .landscapeLeft)
    }

    private func firstLaunch(_ network: String, control: [String: Any], logInFrom: UIDeviceOrientation) {
        continueAfterFailure = true
        let device = XCUIDevice.shared
        device.orientation = .portrait
        serve(control)
        app.launch()
        let logIn = app.buttons["Log in"].firstMatch
        record("\(network): welcome screen appears", logIn.waitForExistence(timeout: 60), "texts=\(labels())")
        sleep(5)
        for (name, orientation) in [("portrait", UIDeviceOrientation.portrait), ("landscape", .landscapeLeft)] {
            device.orientation = orientation
            sleep(4)
            let turned = (app.frame.width > app.frame.height) == (name == "landscape")
            note("\(network): app is \(Int(app.frame.width)) x \(Int(app.frame.height)) in \(name), turned=\(turned)")
            noSignUp("\(network): welcome screen, \(name)", seconds: 0)
            record("\(network): Log in usable, \(name)", logIn.exists && logIn.isHittable, "buttons=\(app.buttons.allElementsBoundByIndex.map(\.label))")
            shot("welcome-\(network)-\(name)-1")
            for _ in 1 ... 3 { app.swipeRight() }
            sleep(1)
            var pages = [visibleTitle()]
            for _ in 1 ... 3 {
                app.swipeLeft()
                sleep(2)
                pages.append(visibleTitle())
            }
            shot("welcome-\(network)-\(name)-4")
            record("\(network): all four pages swipe, \(name)", Set(pages).count == 4 && !pages.contains(""), "\(pages)")
        }
        device.orientation = logInFrom
        sleep(3)
        if logIn.exists { logIn.tap() }
        let next = app.buttons["ContinueButton"].firstMatch
        noSignUp("\(network): sign-in screen", seconds: 12)
        record("\(network): Log in opens the sign-in screen", next.exists, "from \(logInFrom == .portrait ? "portrait" : "landscape")")
        device.orientation = .landscapeLeft
        sleep(3)
        shot("sign-in-\(network)-landscape")
        device.orientation = .portrait
        sleep(3)
        shot("sign-in-\(network)-portrait")
        let settings = app.buttons["AppSettingsButton"].firstMatch
        if next.exists, settings.exists {
            record("\(network): App settings sits below Continue", settings.frame.minY >= next.frame.maxY && settings.isHittable,
                   "gap=\(Int(settings.frame.minY - next.frame.maxY)) Continue=\(next.frame) settings=\(settings.frame)")
        } else {
            record("\(network): App settings sits below Continue", false, "not found, texts=\(labels())")
        }

        app.terminate()
        app.launch()
        noSignUp("\(network): second launch", seconds: 15)
        shot("second-launch-\(network)")
        note("\(network): second launch shows \(labels())")
        XCTAssertEqual(failed, 0)
    }

    /// Watches the screen for [seconds] so a button that shows only until something loads is seen too.
    private func noSignUp(_ name: String, seconds: TimeInterval) {
        let signUp = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] 'create account' OR label CONTAINS[c] 'new around'")).firstMatch
        let end = Date().addingTimeInterval(seconds)
        var seen = signUp.exists
        while !seen, Date() < end { seen = signUp.exists }
        let ready = app.buttons.count > 0
        record("\(name): no Create account", ready && !seen, "seen=\(seen) buttons=\(app.buttons.count) texts=\(labels())")
    }

    /// The first text that is really on screen; the pages beside it can be in the tree too.
    private func visibleTitle() -> String {
        app.staticTexts.allElementsBoundByIndex.first { $0.isHittable }?.label ?? ""
    }

    /// Switches to dark while the update screen is open. The workflow does the switch; Settings is the control.
    func test_switchToDark() throws {
        continueAfterFailure = true
        serve(["body": "{\"min_build\": \(blockedBuild)}"])
        blocks("blocked before switching to dark", cold: true)
        readable("light")
        try? "dark".write(to: dir.appendingPathComponent("appearance"), atomically: true, encoding: .utf8)
        let title = app.staticTexts["Update needed"].firstMatch
        let began = Date()
        var dark = false
        while !dark, Date().timeIntervalSince(began) < 60 {
            sleep(2)
            dark = (luminance(title)?.first ?? 1) < 0.2
        }
        note("update screen dark=\(dark) after \(Int(Date().timeIntervalSince(began))) s")
        shot("update-switched-to-dark")
        if !dark {
            let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
            settings.launch()
            sleep(4)
            let simulatorIsDark = (luminance(settings)?.first ?? 1) < 0.2
            shot("switch-control-settings")
            settings.terminate()
            app.activate()
            sleep(3)
            if !simulatorIsDark {
                return note("NOT TESTED | switching to dark while open | the simulator itself stayed light")
            }
        }
        readable("dark, switched while open")
        XCTAssertEqual(failed, 0)
    }

    /// Runs on its own after the workflow has put the simulator in dark mode. Settings is the control: it shows
    /// whether the simulator itself is dark.
    func test_darkMode() throws {
        continueAfterFailure = true
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.launch()
        sleep(5)
        shot("dark-control-settings")
        settings.terminate()

        serve(["real": true])
        opens("opens in dark mode", cold: true, fetches: true)
        shot("normal-dark")
        serve(["body": "{\"min_build\": \(blockedBuild)}"])
        blocks("blocked cold start in dark mode", cold: true)
        note("simulator style as the test sees it: \(UITraitCollection.current.userInterfaceStyle.rawValue) (2 = dark)")
        shot("update-dark-cold")
        readable("dark, cold start")
        XCTAssertEqual(failed, 0)
    }

    /// Starts the app, or leaves it and comes back. False when the simulator didn't let the app leave the front
    /// (the foldable's home button can do that), so coming back can't be tested.
    private func start(cold: Bool) -> Bool {
        if cold {
            // Stopping an app that is just starting or already stopped fails on a slow simulator.
            if app.state != .notRunning {
                sleep(2)
                app.terminate()
                _ = app.wait(for: .notRunning, timeout: 20)
            }
            app.launch()
            return true
        } else {
            XCUIDevice.shared.press(.home)
            let left = app.wait(for: .runningBackground, timeout: 10) || app.state == .runningBackgroundSuspended
            note("home pressed: app in background=\(left) state=\(app.state.rawValue)")
            sleep(3)
            app.activate()
            return left
        }
    }

    private func opens(_ name: String, cold: Bool, fetches: Bool) {
        let before = fetchCount()
        guard start(cold: cold) else { return note("NOT TESTED | \(name) | the app did not leave the front") }
        sleep(12)
        let texts = labels()
        let update = app.staticTexts["Update needed"].exists
        let fetched = fetchCount() > before
        let ready = app.buttons.count > 0
        record(name, app.state == .runningForeground && ready && !update && (!fetches || fetched),
               "update screen=\(update) fetched=\(fetched) buttons=\(app.buttons.count) texts=\(texts)")
    }

    private func blocks(_ name: String, cold: Bool) {
        let began = Date()
        guard start(cold: cold) else { return note("NOT TESTED | \(name) | the app did not leave the front") }
        let shown = app.staticTexts["Update needed"].waitForExistence(timeout: 40)
        let seconds = String(format: "%.1f", Date().timeIntervalSince(began))
        sleep(1)
        let button = app.buttons["Update now"].firstMatch
        let usable = button.exists && button.isHittable
        record(name, shown && usable, "shown=\(shown) after \(seconds) s, button usable=\(usable) texts=\(shown ? [] : labels())")
    }

    /// Checks on the screen's pixels that the update text stands out from its background, and that the background
    /// really is light or dark (so a mode that never switched can't pass).
    private func readable(_ mode: String) {
        let message = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'This version of'")).firstMatch
        // 4.5 to 1 is the accessibility minimum for body text, 3 to 1 for a large title.
        for (part, element, least) in [("title", app.staticTexts["Update needed"].firstMatch, 3.0), ("message", message, 4.5)] {
            guard let light = luminance(element) else {
                record("\(part) readable, \(mode)", false, "not on screen")
                continue
            }
            let background = light[0]
            let contrast = light.map { (max($0, background) + 0.05) / (min($0, background) + 0.05) }.max() ?? 1
            let rightMode = mode.hasPrefix("dark") ? background < 0.2 : background > 0.8
            record("\(part) readable, \(mode)", rightMode && contrast >= least,
                   String(format: "background %.2f contrast %.1f", background, contrast))
        }
    }

    /// Relative luminance of every pixel of [element] on screen, top left first.
    private func luminance(_ element: XCUIElement) -> [Double]? {
        guard element.exists, let image = element.screenshot().image.cgImage else { return nil }
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        CGContext(data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8,
                  bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            .draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let linear = (0 ... 255).map { value -> Double in
            let c = Double(value) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return stride(from: 0, to: pixels.count, by: 4).map {
            0.2126 * linear[Int(pixels[$0])] + 0.7152 * linear[Int(pixels[$0 + 1])] + 0.0722 * linear[Int(pixels[$0 + 2])]
        }
    }

    private func labels() -> [String] {
        Array(app.staticTexts.allElementsBoundByIndex.prefix(5).map(\.label))
    }

    private func fetchCount() -> Int {
        let log = (try? String(contentsOf: dir.appendingPathComponent("requests.log"), encoding: .utf8)) ?? ""
        return log.components(separatedBy: " MIN ").count - 1
    }

    private func serve(_ control: [String: Any]) {
        let data = try? JSONSerialization.data(withJSONObject: control)
        try? data?.write(to: dir.appendingPathComponent("control.json"), options: .atomic)
    }

    private func shot(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("\(name).png"))
    }

    private func record(_ name: String, _ ok: Bool, _ detail: String) {
        if !ok { failed += 1 }
        note("\(ok ? "PASS" : "FAIL") | \(name) | \(detail)")
    }

    private func note(_ text: String) {
        let line = "\(text) t=\(Int(Date().timeIntervalSince1970))\n"
        let url = dir.appendingPathComponent("results.txt")
        let old = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try? (old + line).write(to: url, atomically: true, encoding: .utf8)
    }
}
