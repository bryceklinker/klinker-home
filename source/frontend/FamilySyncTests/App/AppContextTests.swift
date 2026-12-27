@testable import FamilySync
import Foundation
import Testing

@MainActor
@Test func givenLiveContext_whenTimeZoneRead_thenFollowsTheDeviceZoneAsItChanges() throws {
    let store = try SwiftDataTodoStore.inMemory()
    let context = AppContext.live(store: store, peerId: "peer-test", ensureVerified: { true })
    #expect(context.timeZone() == TimeZone.autoupdatingCurrent)
}
