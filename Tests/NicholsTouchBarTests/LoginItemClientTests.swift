import ComposableArchitecture
import XCTest
@testable import NicholsTouchBar

/// PRD F6.2: launch at login, behind an injectable dependency.
final class LoginItemClientTests: XCTestCase {
    func testStubStartsDisabledAndEnables() {
        let client = LoginItemClient.test(enabled: false)
        XCTAssertFalse(client.isEnabled())
        XCTAssertNil(client.setEnabled(true))
        XCTAssertTrue(client.isEnabled())
    }

    func testStubCanDisable() {
        let client = LoginItemClient.test(enabled: true)
        XCTAssertTrue(client.isEnabled())
        XCTAssertNil(client.setEnabled(false))
        XCTAssertFalse(client.isEnabled())
    }

    /// A failure must be surfaced, not swallowed, and must not change state.
    func testFailureIsReportedAndStateUnchanged() {
        let client = LoginItemClient.test(enabled: false, failure: "Login item was denied.")
        let message = client.setEnabled(true)
        XCTAssertEqual(message, "Login item was denied.")
        XCTAssertFalse(client.isEnabled(), "state must not change when registration fails")
    }

    /// The live client must answer without throwing or hanging.
    func testLiveClientIsQueryable() {
        let client = LoginItemClient.liveValue
        // Only read status; never mutate the real login-item database in a test.
        _ = client.isEnabled()
    }

    func testDependencyCanBeOverridden() async {
        @Dependency(\.loginItem) var loginItem
        let stub = LoginItemClient.test(enabled: true)

        await withDependencies {
            $0.loginItem = stub
        } operation: {
            XCTAssertTrue(loginItem.isEnabled())
        }
    }
}
