import XCTest

@MainActor
class AcceptanceTestCase: XCTestCase {
    let app = XCUIApplication()

    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = false
        let storeURL = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("\(UUID().uuidString).store")
        app.launchEnvironment["FAMILYSYNC_STORE_URL"] = storeURL.path
        app.launch()
    }

    override func tearDown() async throws {
        if testRun?.hasSucceeded == false { attachDiagnostics() }
        try await super.tearDown()
    }

    func relaunch() {
        app.terminate()
        app.launch()
    }

    private func attachDiagnostics() {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let elementTree = XCTAttachment(string: app.debugDescription)
        elementTree.lifetime = .keepAlways
        add(elementTree)
    }
}
