@testable import FamilySync
import Foundation
import Testing

private let today = day(2026, 12, 10)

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
