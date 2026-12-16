@testable import FamilySync
import Foundation
import Testing

@Test func givenActiveWeeklyTemplate_whenDueInstance_thenCurrentPeriodInstance() throws {
    let template = sampleTemplate(anchor: day(2026, 12, 2))
    let instance = try #require(dueInstance(for: template, today: day(2026, 12, 10), stamp: stamp))
    #expect(instance.id == TodoItem.instanceID(templateId: template.id, periodIdentifier: "2026-12-09"))
    #expect(instance.title == template.title)
    #expect(instance.kind == .recurring)
    #expect(instance.recurringTemplateId == template.id)
    #expect(instance.periodIdentifier == "2026-12-09")
    #expect(instance.periodEnd == day(2026, 12, 16))
    #expect(!instance.isCompleted)
    #expect(!instance.isDeleted)
    #expect(instance.createdAt == stamp.now)
    #expect(instance.updatedAt == stamp.now)
    #expect(instance.updatedByPeerId == stamp.peerId)
}

@Test func givenSameTemplateAndDay_whenDueInstanceWithDifferentStamps_thenSameID() {
    let template = sampleTemplate(anchor: day(2026, 12, 2))
    let otherStamp = EditStamp(now: Date(timeIntervalSince1970: 1_900_000_000), peerId: "peer-B")
    let first = dueInstance(for: template, today: day(2026, 12, 10), stamp: stamp)
    let second = dueInstance(for: template, today: day(2026, 12, 10), stamp: otherStamp)
    #expect(first?.id == second?.id)
    #expect(first != nil)
}

@Test func givenPausedTemplate_whenDueInstance_thenNothing() {
    let template = sampleTemplate(anchor: day(2026, 12, 2), isActive: false)
    #expect(dueInstance(for: template, today: day(2026, 12, 10), stamp: stamp) == nil)
}

@Test func givenDeletedTemplate_whenDueInstance_thenNothing() {
    let template = sampleTemplate(anchor: day(2026, 12, 2), isDeleted: true)
    #expect(dueInstance(for: template, today: day(2026, 12, 10), stamp: stamp) == nil)
}

@Test func givenFutureAnchor_whenDueInstance_thenNothing() {
    let template = sampleTemplate(anchor: day(2026, 12, 20))
    #expect(dueInstance(for: template, today: day(2026, 12, 10), stamp: stamp) == nil)
}
