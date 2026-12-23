import Foundation

struct RecurringTemplate: Identifiable, Hashable, Sendable, SyncRecord {
    var id: UUID
    var title: String
    var order: Int
    var recurrenceRule: RecurrenceRule
    var anchorDate: CalendarDay
    var isActive: Bool
    var isDeleted: Bool
    var updatedAt: Date
    var updatedByPeerId: String
    var isReanchored = false
}

extension RecurringTemplate {
    func changingRule(to rule: RecurrenceRule, today: CalendarDay, stamp: EditStamp) -> RecurringTemplate {
        guard rule != recurrenceRule else { return self }
        let newAnchor = nextPeriodStart(today: today)
        return edited(by: stamp) {
            $0.recurrenceRule = rule
            $0.isReanchored = isReanchored || anchorDate <= today
            $0.anchorDate = newAnchor
        }
    }

    func nextOccurrence(today: CalendarDay) -> CalendarDay? {
        guard isActive, !isDeleted else { return nil }
        return nextPeriodStart(today: today)
    }

    private func nextPeriodStart(today: CalendarDay) -> CalendarDay {
        guard anchorDate <= today else { return anchorDate }
        guard let period = currentPeriod(anchor: anchorDate, rule: recurrenceRule, today: today) else {
            preconditionFailure("A template whose anchor has arrived always has a current period")
        }
        return period.end
    }
}

enum TemplateStatus: Equatable {
    case active(next: CalendarDay), paused, startsOn(CalendarDay)
}

extension RecurringTemplate {
    func status(today: CalendarDay) -> TemplateStatus {
        guard isActive else { return .paused }
        guard anchorDate <= today || isReanchored else { return .startsOn(anchorDate) }
        return .active(next: nextPeriodStart(today: today))
    }
}
