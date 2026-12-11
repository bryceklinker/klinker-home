@testable import FamilySync
import Foundation

let stamp = EditStamp(now: Date(timeIntervalSince1970: 1_800_000_000), peerId: "peer-A")

func day(_ year: Int, _ month: Int, _ day: Int) -> CalendarDay {
    CalendarDay(year: year, month: month, day: day)
}

func sampleTemplate(
    anchor: CalendarDay,
    rule: RecurrenceRule = .weekly,
    isActive: Bool = true,
    isDeleted: Bool = false
) -> RecurringTemplate {
    RecurringTemplate(
        id: UUID(),
        title: "Water plants",
        order: 0,
        recurrenceRule: rule,
        anchorDate: anchor,
        isActive: isActive,
        isDeleted: isDeleted,
        updatedAt: Date(timeIntervalSince1970: 1000),
        updatedByPeerId: "peer-creator"
    )
}

final class FixedClock {
    var now: Date

    init(now: Date) {
        self.now = now
    }

    func advance(days: Int) {
        now += TimeInterval(days) * 86400
    }
}
