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
}
