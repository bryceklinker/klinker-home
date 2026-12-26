@testable import FamilySync
import Testing

@Test func givenADebugBuild_whenTheProcessHasAStoreURL_thenTheLaunchEnvironmentIgnoresIt() {
    #expect(LaunchEnvironment.overrides(in: ["FAMILYSYNC_STORE_URL": "/tmp/elsewhere.store"]).isEmpty)
}
