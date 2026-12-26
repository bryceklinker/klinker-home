@testable import FamilySync
import Foundation
import Testing
import UIKit

private let today = day(2026, 12, 10)

@MainActor
private func listAfterAddingWeekly(starting start: CalendarDay = today, context: AppContext) async -> TodoListModel {
    let list = TodoListModel(context: context)
    _ = await RecurringTemplatesModel(context: context).addRecurring(title: "Trash", rule: .weekly, start: start)
    list.refresh()
    return list
}

@MainActor
@Test func givenTitle_whenAddOneOff_thenVisibleImmediately() async throws {
    let list = try TodoListModel(context: makeContext())
    #expect(await list.addOneOff(title: "  Buy milk "))
    #expect(list.visible.map(\.title) == ["Buy milk"])
    #expect(list.visible.map(\.kind) == [.adhoc])
}

@MainActor
@Test func givenBlankTitle_whenAddOneOff_thenRejected() async throws {
    let list = try TodoListModel(context: makeContext())
    #expect(await !list.addOneOff(title: "   "))
    #expect(list.visible.isEmpty)
}

@MainActor
@Test func givenWeeklyStartingToday_whenAddRecurringThenRefresh_thenOneRecurringInstanceVisible() async throws {
    let context = try makeContext()
    let list = TodoListModel(context: context)
    #expect(await RecurringTemplatesModel(context: context).addRecurring(title: "Trash", rule: .weekly, start: today))
    list.refresh()
    let instance = try #require(list.visible.first)
    #expect(list.visible.count == 1)
    #expect(instance.kind == .recurring)
    #expect(try list.templatesByID[#require(instance.recurringTemplateId)]?.recurrenceRule == .weekly)
}

@MainActor
@Test func givenFutureStart_whenAddRecurringThenRefresh_thenNotVisible() async throws {
    let list = try await listAfterAddingWeekly(starting: day(2026, 12, 13), context: makeContext())
    #expect(list.visible.isEmpty)
}

@MainActor
@Test func givenEveningInChicago_whenStartIsTomorrowInUTC_thenNotYetVisible() async throws {
    let context = try makeContext(clock: FixedClock(now: Date(timeIntervalSince1970: 1_796_958_000)))
    let list = await listAfterAddingWeekly(starting: day(2026, 12, 11), context: context)
    #expect(list.visible.isEmpty)
}

@MainActor
@Test func givenCompletedWeeklyInstance_whenClockAdvancesAWeekAndRefresh_thenNewIncompleteInstance() async throws {
    let clock = FixedClock(now: Date(timeIntervalSince1970: 1_796_914_800))
    let list = try await listAfterAddingWeekly(context: makeContext(clock: clock))
    let first = try #require(list.visible.first)
    await list.setCompleted(first.id, to: true)
    clock.advance(days: 7)
    list.refresh()
    let next = try #require(list.visible.first)
    #expect(list.visible.count == 1)
    #expect(next.id != first.id)
    #expect(!next.isCompleted)
}

@MainActor
@Test func givenCompletedInstance_whenRefreshInSamePeriod_thenStaysCompleted() async throws {
    let list = try await listAfterAddingWeekly(context: makeContext())
    try await list.setCompleted(#require(list.visible.first).id, to: true)
    list.refresh()
    #expect(list.visible.map(\.isCompleted) == [true])
}

@MainActor
@Test func givenOneOff_whenDeleted_thenHidden() async throws {
    let list = try TodoListModel(context: makeContext())
    _ = await list.addOneOff(title: "Dry cleaning")
    try await list.delete(#require(list.visible.first).id)
    #expect(list.visible.isEmpty)
}

@MainActor
@Test func givenOneOff_whenToggled_thenStoredCompletedAndStampedWithPeer() async throws {
    let context = try makeContext()
    let list = TodoListModel(context: context)
    _ = await list.addOneOff(title: "Dry cleaning")
    try await list.setCompleted(#require(list.visible.first).id, to: true)
    let stored = try #require(try context.store.items().first)
    #expect(stored.isCompleted)
    #expect(stored.updatedByPeerId == context.peerId)
}

@MainActor
@Test func givenOneOff_whenRenamed_thenTrimmedTitleShown() async throws {
    let list = try TodoListModel(context: makeContext())
    _ = await list.addOneOff(title: "Dry cleaning")
    #expect(try await list.rename(#require(list.visible.first).id, to: " Laundry "))
    #expect(list.visible.map(\.title) == ["Laundry"])
}

@MainActor
@Test func givenOneOff_whenRenamedBlank_thenRejectedAndUnchanged() async throws {
    let list = try TodoListModel(context: makeContext())
    _ = await list.addOneOff(title: "Dry cleaning")
    #expect(try await !list.rename(#require(list.visible.first).id, to: "  "))
    #expect(list.visible.map(\.title) == ["Dry cleaning"])
}

@MainActor
@Test func givenFailingStore_whenAddOneOff_thenNotAddedAndErrorMessageSet() async throws {
    let list = try TodoListModel(context: makeContext(store: FailingStore()))
    #expect(await !list.addOneOff(title: "Dry cleaning"))
    #expect(list.errorMessage != nil)
}

@MainActor
@Test func givenFailingStore_whenRename_thenNotRenamedAndErrorMessageSet() async throws {
    let list = try TodoListModel(context: makeContext(store: FailingStore()))
    #expect(await !list.rename(UUID(), to: "Laundry"))
    #expect(list.errorMessage != nil)
}

@MainActor
@Test func givenNoSuchTodo_whenRename_thenNotRenamed() async throws {
    let list = try TodoListModel(context: makeContext())
    #expect(await !list.rename(UUID(), to: "Laundry"))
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

@MainActor
@Test func givenStoredItemWithUnknownKind_whenRefreshed_thenErrorMessageSet() throws {
    let record = TodoItemRecord(TodoItem.newOneOff(title: "Buy milk", stamp: stamp))
    record.kindRaw = "chore"
    let list = try TodoListModel(context: makeContext(store: storeHolding(record)))
    list.refresh()
    #expect(list.errorMessage != nil)
}

@MainActor
@Test
func givenCompletedWeeklyInstance_whenSignificantTimeChangePostedAWeekLater_thenNewIncompleteInstance() async throws {
    let clock = FixedClock(now: Date(timeIntervalSince1970: 1_796_914_800))
    let timeChanges = NotificationCenter()
    let context = try makeContext(clock: clock)
    let list = TodoListModel(context: context, timeChanges: timeChanges)
    _ = await RecurringTemplatesModel(context: context).addRecurring(title: "Trash", rule: .weekly, start: today)
    list.refresh()
    try await list.setCompleted(#require(list.visible.first).id, to: true)
    clock.advance(days: 7)
    timeChanges.post(name: UIApplication.significantTimeChangeNotification, object: nil)
    #expect(list.visible.map(\.isCompleted) == [false])
}

@MainActor
@Test func givenWeeklyStartedThreeWeeksAgo_whenFirstRefresh_thenOnlyCurrentPeriodStored() async throws {
    let context = try makeContext()
    let list = await listAfterAddingWeekly(starting: day(2026, 11, 19), context: context)
    #expect(try context.store.items().map(\.periodIdentifier) == ["2026-12-10"])
    #expect(list.visible.count == 1)
}
