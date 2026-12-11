@testable import FamilySync
import Foundation
import Testing

private let today = day(2026, 12, 10)

@MainActor
private func makeContext(
    clock: FixedClock = FixedClock(now: Date(timeIntervalSince1970: 1_796_914_800)),
    store: (any TodoStore)? = nil
) throws -> AppContext {
    let chicago = try #require(TimeZone(identifier: "America/Chicago"))
    return try AppContext(
        store: store ?? SwiftDataTodoStore.inMemory(),
        peerId: "peer-test",
        now: { clock.now },
        timeZone: { chicago }
    )
}

@MainActor
private final class FailingStore: TodoStore {
    struct Failure: Error {}

    func items() throws -> [TodoItem] { throw Failure() }
    func templates() throws -> [RecurringTemplate] { throw Failure() }
    func item(id _: UUID) throws -> TodoItem? { throw Failure() }
    func upsert(_: TodoItem) throws { throw Failure() }
    func upsert(_: RecurringTemplate) throws { throw Failure() }
}

@MainActor
@Test func givenTitle_whenAddOneOff_thenVisibleImmediately() throws {
    let list = try TodoListModel(context: makeContext())
    #expect(list.addOneOff(title: "  Buy milk "))
    #expect(list.visible.map(\.title) == ["Buy milk"])
    #expect(list.visible.map(\.kind) == [.adhoc])
}

@MainActor
@Test func givenBlankTitle_whenAddOneOff_thenRejected() throws {
    let list = try TodoListModel(context: makeContext())
    #expect(!list.addOneOff(title: "   "))
    #expect(list.visible.isEmpty)
}

@MainActor
@Test func givenWeeklyStartingToday_whenAddRecurringThenRefresh_thenOneRecurringInstanceVisible() throws {
    let context = try makeContext()
    let list = TodoListModel(context: context)
    #expect(RecurringTemplatesModel(context: context).addRecurring(title: "Trash", rule: .weekly, start: today))
    list.refresh()
    let instance = try #require(list.visible.first)
    #expect(list.visible.count == 1)
    #expect(instance.kind == .recurring)
    #expect(try list.templatesByID[#require(instance.recurringTemplateId)]?.recurrenceRule == .weekly)
}

@MainActor
@Test func givenFutureStart_whenAddRecurringThenRefresh_thenNotVisible() throws {
    let context = try makeContext()
    let list = TodoListModel(context: context)
    _ = RecurringTemplatesModel(context: context).addRecurring(title: "Later", rule: .weekly, start: day(2026, 12, 13))
    list.refresh()
    #expect(list.visible.isEmpty)
}

@MainActor
@Test func givenEveningInChicago_whenStartIsTomorrowInUTC_thenNotYetVisible() throws {
    let context = try makeContext(clock: FixedClock(now: Date(timeIntervalSince1970: 1_796_958_000)))
    let list = TodoListModel(context: context)
    let templates = RecurringTemplatesModel(context: context)
    _ = templates.addRecurring(title: "Tomorrow", rule: .weekly, start: day(2026, 12, 11))
    list.refresh()
    #expect(list.visible.isEmpty)
}

@MainActor
@Test func givenCompletedWeeklyInstance_whenClockAdvancesAWeekAndRefresh_thenNewIncompleteInstance() throws {
    let clock = FixedClock(now: Date(timeIntervalSince1970: 1_796_914_800))
    let context = try makeContext(clock: clock)
    let list = TodoListModel(context: context)
    _ = RecurringTemplatesModel(context: context).addRecurring(title: "Trash", rule: .weekly, start: today)
    list.refresh()
    let first = try #require(list.visible.first)
    list.toggleCompleted(first.id)
    clock.advance(days: 7)
    list.refresh()
    let next = try #require(list.visible.first)
    #expect(list.visible.count == 1)
    #expect(next.id != first.id)
    #expect(!next.isCompleted)
}

@MainActor
@Test func givenCompletedInstance_whenRefreshInSamePeriod_thenStaysCompleted() throws {
    let context = try makeContext()
    let list = TodoListModel(context: context)
    _ = RecurringTemplatesModel(context: context).addRecurring(title: "Trash", rule: .weekly, start: today)
    list.refresh()
    try list.toggleCompleted(#require(list.visible.first).id)
    list.refresh()
    #expect(list.visible.map(\.isCompleted) == [true])
}

@MainActor
@Test func givenOneOff_whenDeleted_thenHidden() throws {
    let list = try TodoListModel(context: makeContext())
    _ = list.addOneOff(title: "Dry cleaning")
    try list.delete(#require(list.visible.first).id)
    #expect(list.visible.isEmpty)
}

@MainActor
@Test func givenOneOff_whenToggled_thenStoredCompletedAndStampedWithPeer() throws {
    let context = try makeContext()
    let list = TodoListModel(context: context)
    _ = list.addOneOff(title: "Dry cleaning")
    try list.toggleCompleted(#require(list.visible.first).id)
    let stored = try #require(try context.store.items().first)
    #expect(stored.isCompleted)
    #expect(stored.updatedByPeerId == context.peerId)
}

@MainActor
@Test func givenOneOff_whenRenamed_thenTrimmedTitleShown() throws {
    let list = try TodoListModel(context: makeContext())
    _ = list.addOneOff(title: "Dry cleaning")
    #expect(try list.rename(#require(list.visible.first).id, to: " Laundry "))
    #expect(list.visible.map(\.title) == ["Laundry"])
}

@MainActor
@Test func givenOneOff_whenRenamedBlank_thenRejectedAndUnchanged() throws {
    let list = try TodoListModel(context: makeContext())
    _ = list.addOneOff(title: "Dry cleaning")
    #expect(try !list.rename(#require(list.visible.first).id, to: "  "))
    #expect(list.visible.map(\.title) == ["Dry cleaning"])
}

@MainActor
@Test func givenFailingStore_whenAddOneOff_thenErrorMessageSet() throws {
    let list = try TodoListModel(context: makeContext(store: FailingStore()))
    _ = list.addOneOff(title: "Dry cleaning")
    #expect(list.errorMessage != nil)
}

@MainActor
@Test func givenTwoRecurringAdded_whenTemplatesListed_thenOrderedByCreation() throws {
    let templates = try RecurringTemplatesModel(context: makeContext())
    _ = templates.addRecurring(title: "First", rule: .weekly, start: today)
    _ = templates.addRecurring(title: "Second", rule: .weekly, start: today)
    #expect(templates.templates.map(\.title) == ["First", "Second"])
    #expect(templates.templates.map(\.order) == [0, 1])
    #expect(templates.templates.map(\.isActive) == [true, true])
}

@MainActor
@Test func givenBlankTitle_whenAddRecurring_thenRejected() throws {
    let templates = try RecurringTemplatesModel(context: makeContext())
    #expect(!templates.addRecurring(title: " ", rule: .weekly, start: today))
    #expect(templates.templates.isEmpty)
}

@MainActor
@Test func givenFailingStore_whenAddRecurring_thenErrorMessageSet() throws {
    let templates = try RecurringTemplatesModel(context: makeContext(store: FailingStore()))
    _ = templates.addRecurring(title: "Trash", rule: .weekly, start: today)
    #expect(templates.errorMessage != nil)
}

@Test func givenFreshDefaults_whenPeerIdentityLoadedTwice_thenSameStoredLowercaseID() throws {
    let suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let first = PeerIdentity.load(from: defaults)
    #expect(PeerIdentity.load(from: defaults) == first)
    #expect(defaults.string(forKey: "peerId") == first)
    #expect(first == first.lowercased())
    #expect(UUID(uuidString: first) != nil)
}
