import XCTest

final class LaunchFailureAcceptanceTests: AcceptanceTestCase {
    func testCorruptStoreShowsWhyTheAppCannotStart() throws {
        let corrupt = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("\(UUID().uuidString).store")
        try Data(String(repeating: "not a database ", count: 300).utf8).write(to: corrupt)
        app.terminate()
        app.launchEnvironment["FAMILYSYNC_STORE_URL"] = corrupt.path
        app.launch()
        XCTAssertTrue(waitFor("launchFailure").label.hasPrefix("Family Sync couldn't open its data"))
    }
}
