@testable import FamilySync
import Foundation
import Testing
import UIKit

private let today = day(2026, 12, 10)

@MainActor
private func listAfterAddingWeekly(starting start: CalendarDay = today, context: AppContext) -> TodoListModel {
    let list = TodoListModel(context: context)
    _ = RecurringTemplatesModel(context: context).addRecurring(title: "Trash", rule: .weekly, start: start)
    list.refresh()
    return list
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
    let list = try listAfterAddingWeekly(starting: day(2026, 12, 13), context: makeContext())
    #expect(list.visible.isEmpty)
}

@MainActor
@Test func givenEveningInChicago_whenStartIsTomorrowInUTC_thenNotYetVisible() throws {
    let context = try makeContext(clock: FixedClock(now: Date(timeIntervalSince1970: 1_796_958_000)))
    let list = listAfterAddingWeekly(starting: day(2026, 12, 11), context: context)
    #expect(list.visible.isEmpty)
}

@MainActor
@Test func givenCompletedWeeklyInstance_whenClockAdvancesAWeekAndRefresh_thenNewIncompleteInstance() throws {
    let clock = FixedClock(now: Date(timeIntervalSince1970: 1_796_914_800))
    let list = try listAfterAddingWeekly(context: makeContext(clock: clock))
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
    let list = try listAfterAddingWeekly(context: makeContext())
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
@Test func givenFailingStore_whenAddOneOff_thenNotAddedAndErrorMessageSet() throws {
    let list = try TodoListModel(context: makeContext(store: FailingStore()))
    #expect(!list.addOneOff(title: "Dry cleaning"))
    #expect(list.errorMessage != nil)
}

@MainActor
@Test func givenFailingStore_whenRename_thenNotRenamedAndErrorMessageSet() throws {
    let list = try TodoListModel(context: makeContext(store: FailingStore()))
    #expect(!list.rename(UUID(), to: "Laundry"))
    #expect(list.errorMessage != nil)
}

@MainActor
@Test func givenNoSuchTodo_whenRename_thenNotRenamed() throws {
    let list = try TodoListModel(context: makeContext())
    #expect(!list.rename(UUID(), to: "Laundry"))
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
@Test func givenCompletedWeeklyInstance_whenSignificantTimeChangePostedAWeekLater_thenNewIncompleteInstance() throws {
    let clock = FixedClock(now: Date(timeIntervalSince1970: 1_796_914_800))
    let timeChanges = NotificationCenter()
    let context = try makeContext(clock: clock)
    let list = TodoListModel(context: context, timeChanges: timeChanges)
    _ = RecurringTemplatesModel(context: context).addRecurring(title: "Trash", rule: .weekly, start: today)
    list.refresh()
    try list.toggleCompleted(#require(list.visible.first).id)
    clock.advance(days: 7)
    timeChanges.post(name: UIApplication.significantTimeChangeNotification, object: nil)
    #expect(list.visible.map(\.isCompleted) == [false])
}

@MainActor
@Test func givenWeeklyStartedThreeWeeksAgo_whenFirstRefresh_thenOnlyCurrentPeriodStored() throws {
    let context = try makeContext()
    let list = listAfterAddingWeekly(starting: day(2026, 11, 19), context: context)
    #expect(try context.store.items().map(\.periodIdentifier) == ["2026-12-10"])
    #expect(list.visible.count == 1)
}
