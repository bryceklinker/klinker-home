@testable import FamilySync
import Foundation
import Testing

private let storeStamp = EditStamp(now: Date(timeIntervalSince1970: 1000), peerId: "peer-a")
private let templateId = UUID()

private let recurringItem = TodoItem(
    id: TodoItem.instanceID(templateId: templateId, periodIdentifier: "2027-01-31"),
    title: "Pay rent",
    kind: .recurring,
    recurringTemplateId: templateId,
    periodIdentifier: "2027-01-31",
    periodEnd: day(2027, 4, 30),
    isCompleted: false,
    isDeleted: false,
    createdAt: storeStamp.now,
    updatedAt: storeStamp.now,
    updatedByPeerId: storeStamp.peerId
)

private let quarterlyTemplate = RecurringTemplate(
    id: templateId,
    title: "Pay rent",
    order: 2,
    recurrenceRule: RecurrenceRule(unit: .month, interval: 3),
    anchorDate: day(2027, 1, 31),
    isActive: true,
    isDeleted: false,
    updatedAt: storeStamp.now,
    updatedByPeerId: storeStamp.peerId
)

@MainActor
@Test func givenRecurringItem_whenUpsertedThenRead_thenItRoundTrips() throws {
    let store = try SwiftDataTodoStore.inMemory()
    try store.upsert(recurringItem)
    #expect(try store.items() == [recurringItem])
}

@MainActor
@Test func givenStoredItem_whenCompletedAndUpsertedAgain_thenOneCompletedItemRemains() throws {
    let store = try SwiftDataTodoStore.inMemory()
    try store.upsert(recurringItem)
    try store.upsert(recurringItem.edited(by: storeStamp) { $0.isCompleted = true })
    let items = try store.items()
    #expect(items.count == 1)
    #expect(items.first?.isCompleted == true)
}

@MainActor
@Test func givenTemplate_whenUpsertedThenRead_thenRuleAndAnchorRoundTrip() throws {
    let store = try SwiftDataTodoStore.inMemory()
    try store.upsert(quarterlyTemplate)
    #expect(try store.templates() == [quarterlyTemplate])
}

@MainActor
@Test func givenStoredItem_whenReadByID_thenItIsReturned() throws {
    let store = try SwiftDataTodoStore.inMemory()
    try store.upsert(recurringItem)
    #expect(try store.item(id: recurringItem.id) == recurringItem)
}

@MainActor
@Test func givenNoMatchingItem_whenReadByID_thenNil() throws {
    let store = try SwiftDataTodoStore.inMemory()
    try store.upsert(recurringItem)
    #expect(try store.item(id: UUID()) == nil)
}

@MainActor
@Test func givenOnDiskStoreAtURL_whenSecondStoreOpensSameURL_thenItReadsTheItemBack() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("store.sqlite")
    try SwiftDataTodoStore.onDisk(url: url).upsert(recurringItem)
    #expect(try SwiftDataTodoStore.onDisk(url: url).items() == [recurringItem])
}

@MainActor
@Test func givenDeletedItem_whenUpsertedThenRead_thenTombstoneRoundTrips() throws {
    let store = try SwiftDataTodoStore.inMemory()
    let deleted = recurringItem.edited(by: storeStamp) { $0.isDeleted = true }
    try store.upsert(deleted)
    #expect(try store.items() == [deleted])
}

@MainActor
@Test func givenDeletedTemplate_whenUpsertedThenRead_thenTombstoneRoundTrips() throws {
    let store = try SwiftDataTodoStore.inMemory()
    let deleted = quarterlyTemplate.edited(by: storeStamp) { $0.isDeleted = true }
    try store.upsert(deleted)
    #expect(try store.templates() == [deleted])
}

@MainActor
@Test func givenStoredItemAndTemplate_whenUpsertedDeleted_thenTombstonesRoundTrip() throws {
    let store = try SwiftDataTodoStore.inMemory()
    try store.upsert(recurringItem)
    try store.upsert(quarterlyTemplate)
    try store.upsert(recurringItem.edited(by: storeStamp) { $0.isDeleted = true })
    try store.upsert(quarterlyTemplate.edited(by: storeStamp) { $0.isDeleted = true })
    #expect(try store.items().map(\.isDeleted) == [true])
    #expect(try store.templates().map(\.isDeleted) == [true])
}

@MainActor
@Test func givenStoredTemplate_whenRuleAndAnchorChangedAndUpserted_thenFreshStoreReadsThemBack() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("store.sqlite")
    try SwiftDataTodoStore.onDisk(url: url).upsert(quarterlyTemplate)
    try SwiftDataTodoStore.onDisk(url: url).upsert(quarterlyTemplate.edited(by: storeStamp) {
        $0.recurrenceRule = RecurrenceRule(unit: .week, interval: 2)
        $0.anchorDate = day(2027, 2, 14)
    })
    let reread = try #require(SwiftDataTodoStore.onDisk(url: url).templates().first)
    #expect(reread.recurrenceRule.unit == .week)
    #expect(reread.recurrenceRule.interval == 2)
    #expect(reread.anchorDate == day(2027, 2, 14))
}

@MainActor
@Test func givenItemRecordWithUnknownKind_whenItemsRead_thenUnknownKindThrown() throws {
    let record = TodoItemRecord(recurringItem)
    record.kindRaw = "chore"
    let store = try storeHolding(record)
    #expect(throws: RecordMappingError.unknownKind("chore")) { try store.items() }
}

@MainActor
@Test func givenTemplateRecordWithUnknownUnit_whenTemplatesRead_thenUnknownUnitThrown() throws {
    let record = RecurringTemplateRecord(quarterlyTemplate)
    record.unitRaw = "fortnight"
    let store = try storeHolding(record)
    #expect(throws: RecordMappingError.unknownUnit("fortnight")) { try store.templates() }
}

@MainActor
@Test func givenTemplateRecordWithIntervalBelowOne_whenTemplatesRead_thenIntervalBelowOneThrown() throws {
    let record = RecurringTemplateRecord(quarterlyTemplate)
    record.interval = 0
    let store = try storeHolding(record)
    #expect(throws: RecordMappingError.intervalBelowOne(0)) { try store.templates() }
}

@MainActor
@Test func givenReanchoredTemplate_whenUpsertedThenRead_thenReanchoredFlagRoundTrips() throws {
    let store = try SwiftDataTodoStore.inMemory()
    let reanchored = quarterlyTemplate.edited(by: storeStamp) { $0.isReanchored = true }
    try store.upsert(reanchored)
    #expect(try store.templates() == [reanchored])
}
