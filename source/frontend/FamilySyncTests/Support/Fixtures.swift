@testable import FamilySync
import Foundation
import SwiftData
import Testing

let stamp = EditStamp(now: Date(timeIntervalSince1970: 1_800_000_000), peerId: "peer-A")

func day(_ year: Int, _ month: Int, _ day: Int) -> CalendarDay {
    CalendarDay(year: year, month: month, day: day)
}

func sampleTemplate(
    anchor: CalendarDay,
    rule: RecurrenceRule = .weekly,
    isActive: Bool = true,
    isDeleted: Bool = false
) -> RecurringTemplate {
    RecurringTemplate(
        id: UUID(),
        title: "Water plants",
        order: 0,
        recurrenceRule: rule,
        anchorDate: anchor,
        isActive: isActive,
        isDeleted: isDeleted,
        updatedAt: Date(timeIntervalSince1970: 1000),
        updatedByPeerId: "peer-creator"
    )
}

final class FixedClock {
    var now: Date

    init(now: Date) {
        self.now = now
    }

    func advance(days: Int) {
        now += TimeInterval(days) * 86400
    }
}

@MainActor
func makeContext(
    clock: FixedClock = FixedClock(now: Date(timeIntervalSince1970: 1_796_914_800)),
    store: (any TodoStore)? = nil,
    zone identifier: String = "America/Chicago",
    ensureVerified: @escaping () async -> Bool = { true }
) throws -> AppContext {
    let zone = try #require(TimeZone(identifier: identifier))
    return try AppContext(
        store: store ?? SwiftDataTodoStore.inMemory(),
        peerId: "peer-test",
        now: { clock.now },
        timeZone: { zone },
        ensureVerified: ensureVerified
    )
}

@MainActor
final class FailingStore: TodoStore, KnownMemberStore {
    struct Failure: Error {}

    func items() throws -> [TodoItem] { throw Failure() }
    func templates() throws -> [RecurringTemplate] { throw Failure() }
    func item(id _: UUID) throws -> TodoItem? { throw Failure() }
    func upsert(_: TodoItem) throws { throw Failure() }
    func upsert(_: RecurringTemplate) throws { throw Failure() }
    func members() throws -> [KnownMember] { throw Failure() }
    func member(sub _: String) throws -> KnownMember? { throw Failure() }
    func upsert(_: KnownMember) throws { throw Failure() }
    func markSelf(sub _: String) throws { throw Failure() }
}

@MainActor
func storeHolding(_ record: any PersistentModel) throws -> SwiftDataTodoStore {
    let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try ModelContainer(
        for: TodoItemRecord.self, RecurringTemplateRecord.self,
        configurations: configuration
    )
    container.mainContext.insert(record)
    try container.mainContext.save()
    return SwiftDataTodoStore(container: container)
}

@MainActor
final class PendingVerifier {
    private var waiters: [CheckedContinuation<Bool, Never>] = []
    private var isApproved = false

    func verify() async -> Bool {
        guard !isApproved else { return true }
        return await withCheckedContinuation { waiters.append($0) }
    }

    /// Bounded so a model that never verifies fails the test instead of hanging it.
    func waitUntilPending(_ count: Int, sourceLocation: SourceLocation = #_sourceLocation) async {
        for _ in 0 ..< 10000 where waiters.count < count {
            await Task.yield()
        }
        guard waiters.count < count else { return }
        Issue.record("expected \(count) pending verifications, saw \(waiters.count)", sourceLocation: sourceLocation)
    }

    func approve(afterPending count: Int, sourceLocation: SourceLocation = #_sourceLocation) async {
        await waitUntilPending(count, sourceLocation: sourceLocation)
        isApproved = true
        waiters.forEach { $0.resume(returning: true) }
        waiters = []
    }
}

func withTemporaryStoreURL(_ body: (URL) throws -> Void) throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    try body(directory.appendingPathComponent("store.sqlite"))
}
