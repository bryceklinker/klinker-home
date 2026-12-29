@testable import FamilySync
import Foundation
import SwiftData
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

private let dad = KnownMember(
    sub: "def",
    displayName: "Dad",
    avatarImageData: nil,
    updatedAt: Date(timeIntervalSince1970: 3000),
    isSelf: true,
    isCustomAvatar: false
)

@MainActor
@Test func givenTwoCachedMembers_whenListed_thenBothAreReturned() throws {
    let store = try SwiftDataTodoStore.inMemory()
    try store.upsert(mom)
    try store.upsert(dad)
    #expect(try Set(store.members()) == [mom, dad])
}

@MainActor
@Test func givenEmptyCache_whenListed_thenEmpty() throws {
    #expect(try SwiftDataTodoStore.inMemory().members().isEmpty)
}

@MainActor
@Test func givenMemberSavedTwice_whenListed_thenOneEntryRemains() throws {
    let store = try SwiftDataTodoStore.inMemory()
    try store.upsert(mom)
    try store.upsert(mom)
    #expect(try store.members().count == 1)
}

@MainActor
@Test func givenMemberSavedOnDisk_whenStoreReopened_thenItIsListed() throws {
    try withTemporaryStoreURL { url in
        try SwiftDataTodoStore.onDisk(url: url).upsert(mom)
        #expect(try SwiftDataTodoStore.onDisk(url: url).members() == [mom])
    }
}

@MainActor
@Test func givenStoreWrittenBeforeMembersExisted_whenOpened_thenTodosLoadAndNoMembers() throws {
    try withTemporaryStoreURL { url in
        let stamp = EditStamp(now: Date(timeIntervalSince1970: 1000), peerId: "peer-a")
        let item = TodoItem.newOneOff(title: "Groceries", stamp: stamp)
        try writeTodosOnlyStore(at: url, item: item)
        let store = try SwiftDataTodoStore.onDisk(url: url)
        #expect(try store.items() == [item])
        #expect(try store.members().isEmpty)
    }
}

@MainActor
private func writeTodosOnlyStore(at url: URL, item: TodoItem) throws {
    let container = try ModelContainer(
        for: TodoItemRecord.self, RecurringTemplateRecord.self,
        configurations: ModelConfiguration(url: url)
    )
    container.mainContext.insert(TodoItemRecord(item))
    try container.mainContext.save()
}

private func withTemporaryStoreURL(_ body: (URL) throws -> Void) throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    try body(directory.appendingPathComponent("store.sqlite"))
}
