@testable import FamilySync
import Foundation
import Testing

private let mom = KnownMember(
    sub: "abc",
    displayName: "Mom",
    avatarImageData: Data([0xFF, 0xD8, 0xFF, 0xE0]),
    updatedAt: Date(timeIntervalSince1970: 2000),
    isSelf: false,
    isCustomAvatar: false
)

@MainActor
@Test func givenNoCachedMember_whenSavedThenLookedUp_thenEveryFieldRoundTrips() throws {
    let store = try SwiftDataTodoStore.inMemory()
    try store.upsert(mom)
    #expect(try store.member(sub: "abc") == mom)
}

@MainActor
@Test func givenCachedMember_whenSavedWithOlderChangedFields_thenLookupReturnsTheNewValues() throws {
    let store = try SwiftDataTodoStore.inMemory()
    let changed = KnownMember(
        sub: "abc",
        displayName: "Mother",
        avatarImageData: Data([0x01]),
        updatedAt: Date(timeIntervalSince1970: 1000),
        isSelf: true,
        isCustomAvatar: true
    )
    try store.upsert(mom)
    try store.upsert(changed)
    #expect(try store.member(sub: "abc") == changed)
}

@MainActor
@Test func givenMemberWithoutAvatar_whenLookedUp_thenAvatarIsAbsent() throws {
    let store = try SwiftDataTodoStore.inMemory()
    var noAvatar = mom
    noAvatar.avatarImageData = nil
    try store.upsert(noAvatar)
    let found = try #require(try store.member(sub: "abc"))
    #expect(found.avatarImageData == nil)
}

@MainActor
@Test func givenOtherMemberCached_whenUnknownSubLookedUp_thenNil() throws {
    let store = try SwiftDataTodoStore.inMemory()
    try store.upsert(mom)
    #expect(try store.member(sub: "xyz") == nil)
}
