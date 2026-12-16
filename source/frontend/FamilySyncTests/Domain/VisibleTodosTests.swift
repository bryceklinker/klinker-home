@testable import FamilySync
import Foundation
import Testing

private let today = day(2026, 12, 10)

private func oneOff(_ title: String, createdAt seconds: TimeInterval = 1000) -> TodoItem {
    TodoItem.newOneOff(title: title, stamp: EditStamp(now: Date(timeIntervalSince1970: seconds), peerId: "peer-A"))
}

private func recurring(_ title: String, periodEnd: CalendarDay) -> TodoItem {
    var item = oneOff(title)
    item.kind = .recurring
    item.recurringTemplateId = UUID()
    item.periodEnd = periodEnd
    return item
}

@Test func givenDeletedTodo_whenVisibleTodos_thenHidden() {
    var deleted = oneOff("Deleted")
    deleted.isDeleted = true
    let kept = oneOff("Kept")
    #expect(visibleTodos([deleted, kept], today: today) == [kept])
}

@Test func givenRecurringInstances_whenPeriodEndReached_thenHiddenOtherwiseShown() {
    let ended = recurring("Ended", periodEnd: today)
    let current = recurring("Current", periodEnd: day(2026, 12, 11))
    #expect(visibleTodos([ended, current], today: today) == [current])
}

@Test func givenOldOneOff_whenVisibleTodosYearsLater_thenShown() {
    let item = oneOff("Old")
    #expect(visibleTodos([item], today: day(2040, 1, 1)) == [item])
}

/// Visibility depends only on the item: a removed template's instance carries its own `periodEnd`.
@Test func givenInstanceOfRemovedTemplate_whenBeforePeriodEnd_thenStillShown() {
    let instance = recurring("Removed template", periodEnd: day(2026, 12, 16))
    #expect(visibleTodos([instance], today: today) == [instance])
}

@Test func givenMixedTodos_whenVisibleTodos_thenIncompleteFirstThenOldestFirst() {
    var completedOldest = oneOff("Completed oldest", createdAt: 1000)
    completedOldest.isCompleted = true
    let incompleteNewer = oneOff("Incomplete newer", createdAt: 3000)
    let incompleteOlder = oneOff("Incomplete older", createdAt: 2000)
    #expect(visibleTodos([completedOldest, incompleteNewer, incompleteOlder], today: today)
        == [incompleteOlder, incompleteNewer, completedOldest])
}

@Test func givenSameCreatedAt_whenVisibleTodos_thenOrderedByIdString() throws {
    var second = oneOff("Second")
    second.id = try #require(UUID(uuidString: "BBBBBBBB-0000-4000-8000-000000000000"))
    var first = oneOff("First")
    first.id = try #require(UUID(uuidString: "AAAAAAAA-0000-4000-8000-000000000000"))
    #expect(visibleTodos([second, first], today: today) == [first, second])
}
