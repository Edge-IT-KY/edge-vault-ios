import XCTest

@testable import Bitwarden

class EdgeForceUpdateTests: XCTestCase {
    func test_isBlocked_off() {
        XCTAssertFalse(EdgeForceUpdate.isBlocked(build: 100, minBuild: 0))
        XCTAssertFalse(EdgeForceUpdate.isBlocked(build: 100, minBuild: -1))
    }

    func test_isBlocked_olderBuild() {
        XCTAssertTrue(EdgeForceUpdate.isBlocked(build: 206, minBuild: 300))
    }

    func test_isBlocked_sameOrNewerBuild() {
        XCTAssertFalse(EdgeForceUpdate.isBlocked(build: 300, minBuild: 300))
        XCTAssertFalse(EdgeForceUpdate.isBlocked(build: 400, minBuild: 300))
    }

    func test_messageColor_lightMode_isDarkEnough() {
        var white: CGFloat = 1
        var alpha: CGFloat = 0
        let color = EdgeForceUpdate.messageColor.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        XCTAssertTrue(color.getWhite(&white, alpha: &alpha))
        XCTAssertEqual(alpha, 1)
        // 0.46 is the lightest opaque grey that still reaches 4.5:1 on white.
        XCTAssertLessThanOrEqual(white, 0.46)
    }

    func test_messageColor_darkMode_usesSystemColor() {
        let traits = UITraitCollection(userInterfaceStyle: .dark)
        XCTAssertEqual(
            EdgeForceUpdate.messageColor.resolvedColor(with: traits),
            UIColor.secondaryLabel.resolvedColor(with: traits),
        )
    }
}
