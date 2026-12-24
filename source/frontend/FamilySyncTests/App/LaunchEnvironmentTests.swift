@testable import FamilySync
import Foundation
import Testing

@Test func givenADebugBuild_whenTheProcessHasAStoreURL_thenTheLaunchEnvironmentIgnoresIt() {
    setenv("FAMILYSYNC_STORE_URL", "/tmp/elsewhere.store", 1)
    defer { unsetenv("FAMILYSYNC_STORE_URL") }
    #expect(ProcessInfo.processInfo.environment["FAMILYSYNC_STORE_URL"] == "/tmp/elsewhere.store")
    #expect(LaunchEnvironment.current.isEmpty)
}
