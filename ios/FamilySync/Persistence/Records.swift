import Foundation
import SwiftData

@Model
final class TodoItemRecord {
    @Attribute(.unique) var id: UUID
    var title: String
    var kindRaw: String
    var recurringTemplateId: UUID?
    var periodIdentifier: String?
    var periodEnd: Date?
    var isCompleted: Bool
    // Why: a stored `isDeleted` collides with PersistentModel.isDeleted and reads back false.
    var tombstoned: Bool
    var createdAt: Date
    var updatedAt: Date
    var updatedByPeerId: String

    init(_ item: TodoItem) {
        id = item.id
        title = item.title
        kindRaw = item.kind.rawValue
        recurringTemplateId = item.recurringTemplateId
        periodIdentifier = item.periodIdentifier
        periodEnd = item.periodEnd?.date
        isCompleted = item.isCompleted
        tombstoned = item.isDeleted
        createdAt = item.createdAt
        updatedAt = item.updatedAt
        updatedByPeerId = item.updatedByPeerId
    }

    func update(from item: TodoItem) {
        title = item.title
        kindRaw = item.kind.rawValue
        recurringTemplateId = item.recurringTemplateId
        periodIdentifier = item.periodIdentifier
        periodEnd = item.periodEnd?.date
        isCompleted = item.isCompleted
        tombstoned = item.isDeleted
        createdAt = item.createdAt
        updatedAt = item.updatedAt
        updatedByPeerId = item.updatedByPeerId
    }

    var domain: TodoItem {
        TodoItem(
            id: id,
            title: title,
            kind: TodoKind(rawValue: kindRaw) ?? .adhoc,
            recurringTemplateId: recurringTemplateId,
            periodIdentifier: periodIdentifier,
            periodEnd: periodEnd.map(CalendarDay.init(storedDate:)),
            isCompleted: isCompleted,
            isDeleted: tombstoned,
            createdAt: createdAt,
            updatedAt: updatedAt,
            updatedByPeerId: updatedByPeerId
        )
    }
}

@Model
final class RecurringTemplateRecord {
    @Attribute(.unique) var id: UUID
    var title: String
    var order: Int
    var unitRaw: String
    var interval: Int
    var anchorDate: Date
    var isActive: Bool
    // Why: a stored `isDeleted` collides with PersistentModel.isDeleted and reads back false.
    var tombstoned: Bool
    var updatedAt: Date
    var updatedByPeerId: String

    init(_ template: RecurringTemplate) {
        id = template.id
        title = template.title
        order = template.order
        unitRaw = template.recurrenceRule.unit.rawValue
        interval = template.recurrenceRule.interval
        anchorDate = template.anchorDate.date
        isActive = template.isActive
        tombstoned = template.isDeleted
        updatedAt = template.updatedAt
        updatedByPeerId = template.updatedByPeerId
    }

    func update(from template: RecurringTemplate) {
        title = template.title
        order = template.order
        unitRaw = template.recurrenceRule.unit.rawValue
        interval = template.recurrenceRule.interval
        anchorDate = template.anchorDate.date
        isActive = template.isActive
        tombstoned = template.isDeleted
        updatedAt = template.updatedAt
        updatedByPeerId = template.updatedByPeerId
    }

    var domain: RecurringTemplate {
        RecurringTemplate(
            id: id,
            title: title,
            order: order,
            recurrenceRule: RecurrenceRule(unit: RecurrenceUnit(rawValue: unitRaw) ?? .week, interval: interval),
            anchorDate: CalendarDay(storedDate: anchorDate),
            isActive: isActive,
            isDeleted: tombstoned,
            updatedAt: updatedAt,
            updatedByPeerId: updatedByPeerId
        )
    }
}
