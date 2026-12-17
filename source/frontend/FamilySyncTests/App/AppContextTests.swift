@testable import FamilySync
import Foundation
import Testing

@MainActor
@Test func givenLiveContext_whenTimeZoneRead_thenFollowsTheDeviceZoneAsItChanges() throws {
    let context = try AppContext.live(store: SwiftDataTodoStore.inMemory(), peerId: "peer-test")
    #expect(context.timeZone() == TimeZone.autoupdatingCurrent)
}
