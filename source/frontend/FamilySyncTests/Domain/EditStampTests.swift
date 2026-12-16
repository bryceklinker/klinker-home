@testable import FamilySync
import Foundation
import Testing

private let creation = EditStamp(now: Date(timeIntervalSince1970: 1000), peerId: "peer-a")
private let later = EditStamp(now: Date(timeIntervalSince1970: 2000), peerId: "peer-b")

@Test func givenTitleAndStamp_whenNewOneOff_thenIncompleteAdhocTodoStampedAtCreation() {
    let todo = TodoItem.newOneOff(title: "Buy milk", stamp: creation)
    #expect(todo.title == "Buy milk")
    #expect(todo.kind == .adhoc)
    #expect(!todo.isCompleted)
    #expect(!todo.isDeleted)
    #expect(todo.recurringTemplateId == nil)
    #expect(todo.periodIdentifier == nil)
    #expect(todo.periodEnd == nil)
    #expect(todo.createdAt == creation.now)
    #expect(todo.updatedAt == creation.now)
    #expect(todo.updatedByPeerId == creation.peerId)
}

@Test func givenTwoOneOffsWithSameTitle_whenCreated_thenIdsDiffer() {
    let first = TodoItem.newOneOff(title: "Buy milk", stamp: creation)
    let second = TodoItem.newOneOff(title: "Buy milk", stamp: creation)
    #expect(first.id != second.id)
}

@Test func givenTemplate_whenEditedByLaterStamp_thenChangeAppliedAndStamped() {
    let template = RecurringTemplate(
        id: UUID(),
        title: "Water plants",
        order: 0,
        recurrenceRule: .weekly,
        anchorDate: day(2026, 12, 17),
        isActive: true,
        isDeleted: false,
        updatedAt: creation.now,
        updatedByPeerId: creation.peerId
    )
    let paused = template.edited(by: later) { $0.isActive = false }
    #expect(!paused.isActive)
    #expect(paused.updatedAt == later.now)
    #expect(paused.updatedByPeerId == later.peerId)
}

@Test func givenChangeThatSetsStampFields_whenEdited_thenStampWins() {
    let todo = TodoItem.newOneOff(title: "Buy milk", stamp: creation)
    let edited = todo.edited(by: later) {
        $0.updatedAt = creation.now
        $0.updatedByPeerId = "someone-else"
    }
    #expect(edited.updatedAt == later.now)
    #expect(edited.updatedByPeerId == later.peerId)
}
