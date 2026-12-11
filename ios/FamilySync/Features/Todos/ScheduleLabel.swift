import Foundation

func scheduleLabel(for rule: RecurrenceRule?) -> String {
    guard let rule else { return "One-off" }
    guard rule.interval > 1 else { return rule.unit.everyOneLabel }
    return "Every \(rule.interval) \(rule.unit.rawValue)s"
}

private extension RecurrenceUnit {
    var everyOneLabel: String {
        switch self {
        case .day: "Daily"
        case .week: "Weekly"
        case .month: "Monthly"
        case .year: "Yearly"
        }
    }
}

extension CalendarDay {
    var displayText: String {
        date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: Calendar.utc.timeZone))
    }
}
