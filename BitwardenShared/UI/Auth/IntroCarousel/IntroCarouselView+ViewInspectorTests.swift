// swiftlint:disable:this file_name
import BitwardenKit
import BitwardenKitMocks
import BitwardenResources
import ViewInspector
import XCTest

@testable import BitwardenShared

class IntroCarouselViewTests: BitwardenTestCase {
    // MARK: Properties

    var processor: MockProcessor<IntroCarouselState, IntroCarouselAction, IntroCarouselEffect>!
    var subject: IntroCarouselView!

    // MARK: Setup & Teardown

    override func setUp() {
        super.setUp()

        processor = MockProcessor(state: IntroCarouselState())

        subject = IntroCarouselView(store: Store(processor: processor))
    }

    override func tearDown() {
        super.tearDown()

        processor = nil
        subject = nil
    }

    // MARK: Tests

    /// Edge IT Vault: sign-ups are off on vault.edgeitky.com, so the create account button is not shown.
    @MainActor
    func test_createAccount_notShown() throws {
        XCTAssertThrowsError(try subject.inspect().find(asyncButton: Localizations.createAccount))
        XCTAssertThrowsError(try subject.inspect().find(button: Localizations.createAccount))
    }

    /// Tapping the log in button dispatches the login action.
    @MainActor
    func test_login_tap() throws {
        let button = try subject.inspect().find(button: Localizations.logIn)
        try button.tap()
        XCTAssertEqual(processor.dispatchedActions.last, .logIn)
    }
}
