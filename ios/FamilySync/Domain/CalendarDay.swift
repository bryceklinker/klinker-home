import Foundation

extension Calendar {
    static let utc: Calendar = {
        guard let utcZone = TimeZone(identifier: "UTC") else { preconditionFailure("UTC time zone unavailable") }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utcZone
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }()
}

struct CalendarDay: Hashable, Comparable, Sendable {
    let date: Date

    init(year: Int, month: Int, day: Int) {
        guard let date = Calendar.utc.date(from: DateComponents(year: year, month: month, day: day)) else {
            preconditionFailure("UTC Gregorian arithmetic failed")
        }
        self.date = date
    }

    init(containing instant: Date, in timeZone: TimeZone) {
        self.init(Calendar.utc.dateComponents(in: timeZone, from: instant))
    }

    init(storedDate: Date) {
        self.init(Calendar.utc.dateComponents([.year, .month, .day], from: storedDate))
    }

    private init(_ components: DateComponents) {
        guard let year = components.year, let month = components.month, let day = components.day else {
            preconditionFailure("UTC Gregorian arithmetic failed")
        }
        self.init(year: year, month: month, day: day)
    }

    var identifier: String {
        let components = Calendar.utc.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
    }

    static func < (lhs: CalendarDay, rhs: CalendarDay) -> Bool {
        lhs.date < rhs.date
    }
}
