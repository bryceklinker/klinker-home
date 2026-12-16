import Foundation

enum RecurrenceUnit: String, CaseIterable, Sendable {
    case day, week, month, year
}

struct RecurrenceRule: Hashable, Sendable {
    let unit: RecurrenceUnit
    let interval: Int

    init(unit: RecurrenceUnit, interval: Int) {
        precondition(interval >= 1, "A recurrence interval must be at least 1")
        self.unit = unit
        self.interval = interval
    }

    static let weekly = RecurrenceRule(unit: .week, interval: 1)
}

struct Period: Hashable, Sendable {
    let start: CalendarDay
    let end: CalendarDay
}

private extension RecurrenceRule {
    var component: Calendar.Component {
        switch unit {
        case .day, .week: .day
        case .month: .month
        case .year: .year
        }
    }

    var componentsPerStep: Int {
        unit == .week ? 7 * interval : interval
    }
}

extension CalendarDay {
    func adding(_ rule: RecurrenceRule, times count: Int) -> CalendarDay {
        let steps = rule.componentsPerStep * count
        guard let date = Calendar.utc.date(byAdding: rule.component, value: steps, to: date) else {
            preconditionFailure("UTC Gregorian arithmetic failed")
        }
        return CalendarDay(storedDate: date)
    }
}

func currentPeriod(anchor: CalendarDay, rule: RecurrenceRule, today: CalendarDay) -> Period? {
    guard today >= anchor else { return nil }
    var index = estimatedIndex(anchor: anchor, rule: rule, today: today)
    while anchor.adding(rule, times: index + 1) <= today { index += 1 }
    while anchor.adding(rule, times: index) > today { index -= 1 }
    return Period(start: anchor.adding(rule, times: index), end: anchor.adding(rule, times: index + 1))
}

private func estimatedIndex(anchor: CalendarDay, rule: RecurrenceRule, today: CalendarDay) -> Int {
    let elapsed = Calendar.utc.dateComponents([rule.component], from: anchor.date, to: today.date)
    guard let units = elapsed.value(for: rule.component) else { preconditionFailure("UTC Gregorian arithmetic failed") }
    return units / rule.componentsPerStep
}
