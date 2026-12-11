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
