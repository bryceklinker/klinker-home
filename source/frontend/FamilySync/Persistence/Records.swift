import Foundation
import SwiftData

enum RecordMappingError: Error, Equatable {
    case unknownKind(String), unknownUnit(String), intervalBelowOne(Int)
}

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
        get throws {
            guard let kind = TodoKind(rawValue: kindRaw) else { throw RecordMappingError.unknownKind(kindRaw) }
            return TodoItem(
                id: id,
                title: title,
                kind: kind,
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
}

@Model
final class RecurringTemplateRecord {
    @Attribute(.unique) var id: UUID
    var title: String
    var order: Int
    var unitRaw: String
    var interval: Int
    var anchorDate: Date
    // Why: the default lets SwiftData migrate stores written before the column existed.
    var isReanchored = false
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
        isReanchored = template.isReanchored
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
        isReanchored = template.isReanchored
        isActive = template.isActive
        tombstoned = template.isDeleted
        updatedAt = template.updatedAt
        updatedByPeerId = template.updatedByPeerId
    }

    var domain: RecurringTemplate {
        get throws {
            try RecurringTemplate(
                id: id,
                title: title,
                order: order,
                recurrenceRule: recurrenceRule,
                anchorDate: CalendarDay(storedDate: anchorDate),
                isActive: isActive,
                isDeleted: tombstoned,
                updatedAt: updatedAt,
                updatedByPeerId: updatedByPeerId,
                isReanchored: isReanchored
            )
        }
    }

    private var recurrenceRule: RecurrenceRule {
        get throws {
            guard let unit = RecurrenceUnit(rawValue: unitRaw) else { throw RecordMappingError.unknownUnit(unitRaw) }
            guard interval >= 1 else { throw RecordMappingError.intervalBelowOne(interval) }
            return RecurrenceRule(unit: unit, interval: interval)
        }
    }
}

@Model
final class KnownMemberRecord {
    @Attribute(.unique) var sub: String
    var displayName: String
    var avatarImageData: Data?
    var updatedAt: Date
    var isSelf: Bool
    var isCustomAvatar: Bool

    init(_ member: KnownMember) {
        sub = member.sub
        displayName = member.displayName
        avatarImageData = member.avatarImageData
        updatedAt = member.updatedAt
        isSelf = member.isSelf
        isCustomAvatar = member.isCustomAvatar
    }

    func update(from member: KnownMember) {
        displayName = member.displayName
        avatarImageData = member.avatarImageData
        updatedAt = member.updatedAt
        isSelf = member.isSelf
        isCustomAvatar = member.isCustomAvatar
    }

    var domain: KnownMember {
        KnownMember(
            sub: sub,
            displayName: displayName,
            avatarImageData: avatarImageData,
            updatedAt: updatedAt,
            isSelf: isSelf,
            isCustomAvatar: isCustomAvatar
        )
    }
}
