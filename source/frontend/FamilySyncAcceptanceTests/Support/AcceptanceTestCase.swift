import XCTest

/// A person the local API knows about: only `approved` is on its allowlist (scripts/verify.sh).
enum Identity: String {
    case approved
    case stranger

    var email: String {
        "\(rawValue)@acceptance.test"
    }
}

struct ElementNeverAppeared: Error, CustomStringConvertible {
    let identifier: String

    var description: String {
        "'\(identifier)' never appeared"
    }
}

struct MissingRunnerEnvironment: Error, CustomStringConvertible {
    let name: String

    var description: String {
        "\(name) is not set; run the UI suites with scripts/verify.sh, which starts the local API"
    }
}

@MainActor
class AcceptanceTestCase: XCTestCase {
    let app = XCUIApplication()

    /// Most journeys are about the list, so they start signed in; sign-in journeys opt out.
    var startsSignedIn: Bool {
        true
    }

    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = false
        try isolate()
        guard startsSignedIn else { return }
        try signIn(as: .approved)
        try require("addTodoButton")
    }

    override func tearDown() async throws {
        if testRun?.hasSucceeded == false { attachDiagnostics() }
        try await super.tearDown()
    }

    /// Launches as `identity` (the app reads it at launch) and taps Sign in with Apple, which a
    /// UITest build answers through the local API's test-auth endpoint instead of Apple's sheet.
    func signIn(as identity: Identity, ttlSeconds: Int? = nil) throws {
        app.launchEnvironment["FAMILYSYNC_TEST_EMAIL"] = identity.email
        app.launchEnvironment["FAMILYSYNC_TEST_TTL_SECONDS"] = ttlSeconds.map(String.init)
        app.launch()
        try require("signInScreen")
        try require("signInButton").tap()
    }

    /// Why: a failed assertion inside the async `setUp` stalls the runner instead of ending the
    /// test (seen with continueAfterFailure = false), so setup steps throw rather than assert.
    @discardableResult
    func require(_ identifier: String) throws -> XCUIElement {
        let found = element(identifier)
        guard found.exists || found.waitForExistence(timeout: Self.timeout) else {
            throw ElementNeverAppeared(identifier: identifier)
        }
        return found
    }

    func relaunch() {
        app.terminate()
        app.launch()
    }

    /// Why: nothing on screen changes when a token expires (criterion 9a), so there is no
    /// element to wait on; this is the one deliberate wait on wall-clock time.
    func waitUntilTokenExpires(ttlSeconds: Int) {
        let expiry = XCTestExpectation(description: "relay token expires")
        _ = XCTWaiter.wait(for: [expiry], timeout: TimeInterval(ttlSeconds + 2))
    }

    /// Why: a fresh store, Keychain service and `sub` per test keep data and sessions from
    /// leaking between tests; a relaunch within one test keeps all three.
    private func isolate() throws {
        let runner = ProcessInfo.processInfo.environment
        for name in ["FAMILYSYNC_AUTH_BASE_URL", "FAMILYSYNC_TEST_AUTH_SECRET"] {
            guard let value = runner[name], !value.isEmpty else { throw MissingRunnerEnvironment(name: name) }
            app.launchEnvironment[name] = value
        }
        let testID = UUID().uuidString
        app.launchEnvironment["FAMILYSYNC_STORE_URL"] = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("\(testID).store").path
        app.launchEnvironment["FAMILYSYNC_KEYCHAIN_SERVICE"] = "com.klinker.familysync.acceptance.\(testID)"
        app.launchEnvironment["FAMILYSYNC_TEST_SUB"] = "acceptance-\(testID)"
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
