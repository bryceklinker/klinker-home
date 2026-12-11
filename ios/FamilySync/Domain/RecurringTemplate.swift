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
}

extension RecurringTemplate {
    func changingRule(to rule: RecurrenceRule, today: CalendarDay, stamp: EditStamp) -> RecurringTemplate {
        let newAnchor = anchorDate > today ? anchorDate : endOfCurrentPeriod(today: today)
        return edited(by: stamp) {
            $0.recurrenceRule = rule
            $0.anchorDate = newAnchor
        }
    }

    func nextOccurrence(today: CalendarDay) -> CalendarDay? {
        guard isActive, !isDeleted else { return nil }
        return anchorDate > today ? anchorDate : endOfCurrentPeriod(today: today)
    }

    private func endOfCurrentPeriod(today: CalendarDay) -> CalendarDay {
        guard let period = currentPeriod(anchor: anchorDate, rule: recurrenceRule, today: today) else {
            preconditionFailure("A template whose anchor has arrived always has a current period")
        }
        return period.end
    }
}
