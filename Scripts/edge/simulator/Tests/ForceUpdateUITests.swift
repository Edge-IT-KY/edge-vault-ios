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
            app.terminate()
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
        for (part, element) in [("title", app.staticTexts["Update needed"].firstMatch), ("message", message)] {
            guard element.exists, let image = element.screenshot().image.cgImage else {
                record("\(part) readable, \(mode)", false, "not on screen")
                continue
            }
            var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
            CGContext(data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8,
                      bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                .draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            func linear(_ value: UInt8) -> Double {
                let c = Double(value) / 255
                return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            let light = stride(from: 0, to: pixels.count, by: 4).map {
                0.2126 * linear(pixels[$0]) + 0.7152 * linear(pixels[$0 + 1]) + 0.0722 * linear(pixels[$0 + 2])
            }
            let background = light[0]
            let contrast = light.map { (max($0, background) + 0.05) / (min($0, background) + 0.05) }.max() ?? 1
            let rightMode = mode.hasPrefix("dark") ? background < 0.2 : background > 0.8
            record("\(part) readable, \(mode)", rightMode && contrast >= 3,
                   String(format: "background %.2f contrast %.1f", background, contrast))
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
