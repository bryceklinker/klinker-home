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
    private let sub = "acceptance-\(UUID().uuidString)"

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

    /// Waits for the local API to have issued exactly `expected` test sign-ins to this test's
    /// `sub`, since its log line lands after the UI moves on. Re-verification is silent in a
    /// UITest build, so this count is the only place a journey can observe it.
    func assertTestSignIns(
        _ expected: Int,
        _ message: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let deadline = Date().addingTimeInterval(Self.timeout)
        var count = try testSignInCount()
        while count != expected, Date() < deadline {
            _ = XCTWaiter.wait(for: [XCTestExpectation(description: "backend log poll")], timeout: 0.2)
            count = try testSignInCount()
        }
        XCTAssertEqual(count, expected, message, file: file, line: line)
    }

    private func testSignInCount() throws -> Int {
        let name = "FAMILYSYNC_BACKEND_LOG"
        guard let path = ProcessInfo.processInfo.environment[name], !path.isEmpty else {
            throw MissingRunnerEnvironment(name: name)
        }
        let issued = "test-sign-in issued sub=\(sub)"
        return try String(contentsOfFile: path, encoding: .utf8)
            .split(whereSeparator: \.isNewline)
            .count { $0.hasSuffix(issued) }
    }

    /// Why: a fresh store, Keychain service and `sub` per test keep data and sessions from
    /// leaking between tests; a relaunch within one test keeps all three.
    private func isolate() throws {
        let runner = ProcessInfo.processInfo.environment
        for name in ["FAMILYSYNC_AUTH_BASE_URL", "FAMILYSYNC_TEST_AUTH_SECRET"] {
            guard let value = runner[name], !value.isEmpty else { throw MissingRunnerEnvironment(name: name) }
            app.launchEnvironment[name] = value
        }
        app.launchEnvironment["FAMILYSYNC_STORE_URL"] = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("\(sub).store").path
        app.launchEnvironment["FAMILYSYNC_KEYCHAIN_SERVICE"] = "com.klinker.familysync.\(sub)"
        app.launchEnvironment["FAMILYSYNC_TEST_SUB"] = sub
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
