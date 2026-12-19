@testable import FamilySync
import Testing

private func every(_ interval: Int, _ unit: RecurrenceUnit) -> RecurrenceRule {
    RecurrenceRule(unit: unit, interval: interval)
}

private let rules: [RecurrenceRule?] = [nil, .weekly, every(2, .week), every(1, .month), every(3, .year)]
private let labels = ["One-off", "Weekly", "Every 2 weeks", "Monthly", "Every 3 years"]

@Test(arguments: zip(rules, labels))
func givenRule_whenScheduleLabel_thenHumanReadable(rule: RecurrenceRule?, expected: String) {
    #expect(scheduleLabel(for: rule) == expected)
}
