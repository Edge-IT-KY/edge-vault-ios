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
        appearance("dark")
        shot("update-dark")
        blocks("blocked cold start in dark mode", cold: true)
        shot("update-dark-cold")
        appearance("light")

        app.buttons["Update now"].firstMatch.tap()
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

    private func start(cold: Bool) {
        if cold {
            app.terminate()
            app.launch()
        } else {
            XCUIDevice.shared.press(.home)
            let left = app.wait(for: .runningBackground, timeout: 10) || app.state == .runningBackgroundSuspended
            note("home pressed: app in background=\(left) state=\(app.state.rawValue)")
            sleep(3)
            app.activate()
        }
    }

    private func opens(_ name: String, cold: Bool, fetches: Bool) {
        let before = fetchCount()
        start(cold: cold)
        sleep(12)
        let texts = labels()
        let update = app.staticTexts["Update needed"].exists
        let fetched = fetchCount() > before
        let ready = app.buttons.count > 0
        record(name, app.state == .runningForeground && ready && !update && (!fetches || fetched),
               "update screen=\(update) fetched=\(fetched) buttons=\(app.buttons.count) texts=\(texts)")
    }

    private func blocks(_ name: String, cold: Bool) {
        start(cold: cold)
        let shown = app.staticTexts["Update needed"].waitForExistence(timeout: 20)
        sleep(1)
        let button = app.buttons["Update now"].firstMatch
        record(name, shown && button.exists && button.isHittable, "shown=\(shown) button usable=\(button.exists && button.isHittable)")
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
        try? data?.write(to: dir.appendingPathComponent("control.json"))
    }

    /// Asks the workflow, which runs on the Mac, to switch the simulator to light or dark mode.
    private func appearance(_ mode: String) {
        try? mode.write(to: dir.appendingPathComponent("appearance"), atomically: true, encoding: .utf8)
        sleep(6)
    }

    private func shot(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("\(name).png"))
    }

    private func record(_ name: String, _ ok: Bool, _ detail: String) {
        if !ok { failed += 1 }
        note("\(ok ? "PASS" : "FAIL") | \(name) | \(detail)")
    }

    private func note(_ text: String) {
        let line = text + "\n"
        let url = dir.appendingPathComponent("results.txt")
        let old = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try? (old + line).write(to: url, atomically: true, encoding: .utf8)
    }
}
