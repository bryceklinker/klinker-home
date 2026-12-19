import XCTest

final class HarnessSmokeTest: AcceptanceTestCase {
    func testAppLaunches() {
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
    }
}
