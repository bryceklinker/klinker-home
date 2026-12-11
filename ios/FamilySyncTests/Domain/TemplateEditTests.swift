@testable import FamilySync
import Testing

private let monthly = RecurrenceRule(unit: .month, interval: 1)
private let yearly = RecurrenceRule(unit: .year, interval: 1)

@Test func givenStartedWeeklyTemplate_whenRuleChanged_thenReanchoredAtEndOfCurrentPeriodAndStamped() {
    let template = sampleTemplate(anchor: day(2026, 12, 2))
    let edited = template.changingRule(to: monthly, today: day(2026, 12, 10), stamp: stamp)
    #expect(edited.anchorDate == day(2026, 12, 16))
    #expect(edited.recurrenceRule == monthly)
    #expect(edited.updatedAt == stamp.now)
    #expect(edited.updatedByPeerId == "peer-A")
}

@Test func givenRuleChangedMidPeriod_whenDueInstanceSameDay_thenNothingNewIsDue() {
    let edited = sampleTemplate(anchor: day(2026, 12, 2))
        .changingRule(to: monthly, today: day(2026, 12, 10), stamp: stamp)
    #expect(dueInstance(for: edited, today: day(2026, 12, 10), stamp: stamp) == nil)
}

@Test func givenRuleChanged_whenNewAnchorArrives_thenFirstNewPeriodStartsThere() {
    let edited = sampleTemplate(anchor: day(2026, 12, 2))
        .changingRule(to: monthly, today: day(2026, 12, 10), stamp: stamp)
    let instance = dueInstance(for: edited, today: day(2026, 12, 16), stamp: stamp)
    #expect(instance?.periodIdentifier == "2026-12-16")
    #expect(instance?.periodEnd == day(2027, 1, 16))
}

@Test func givenFutureAnchor_whenRuleChanged_thenOnlyRuleChangesAndStamped() {
    let template = sampleTemplate(anchor: day(2026, 12, 20))
    let edited = template.changingRule(to: monthly, today: day(2026, 12, 10), stamp: stamp)
    #expect(edited.anchorDate == day(2026, 12, 20))
    #expect(edited.recurrenceRule == monthly)
    #expect(edited.updatedAt == stamp.now)
    #expect(edited.updatedByPeerId == "peer-A")
}

@Test func givenSecondRuleChangeInSamePeriod_whenChanged_thenAnchorFromFirstChangeKept() {
    let edited = sampleTemplate(anchor: day(2026, 12, 2))
        .changingRule(to: monthly, today: day(2026, 12, 10), stamp: stamp)
        .changingRule(to: yearly, today: day(2026, 12, 11), stamp: stamp)
    #expect(edited.anchorDate == day(2026, 12, 16))
    #expect(edited.recurrenceRule == yearly)
}

@Test func givenActiveStartedTemplate_whenNextOccurrence_thenCurrentPeriodEnd() {
    let template = sampleTemplate(anchor: day(2026, 12, 2))
    #expect(template.nextOccurrence(today: day(2026, 12, 10)) == day(2026, 12, 16))
}

@Test func givenFutureAnchor_whenNextOccurrence_thenAnchor() {
    let template = sampleTemplate(anchor: day(2026, 12, 20))
    #expect(template.nextOccurrence(today: day(2026, 12, 10)) == day(2026, 12, 20))
}

@Test func givenPausedTemplate_whenNextOccurrence_thenNone() {
    let template = sampleTemplate(anchor: day(2026, 12, 2), isActive: false)
    #expect(template.nextOccurrence(today: day(2026, 12, 10)) == nil)
}

@Test func givenDeletedTemplate_whenNextOccurrence_thenNone() {
    let template = sampleTemplate(anchor: day(2026, 12, 2), isDeleted: true)
    #expect(template.nextOccurrence(today: day(2026, 12, 10)) == nil)
}
