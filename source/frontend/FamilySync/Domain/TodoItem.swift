import Foundation

enum TodoKind: String, Sendable {
    case recurring, adhoc
}

struct TodoItem: Identifiable, Hashable, Sendable, SyncRecord {
    var id: UUID
    var title: String
    var kind: TodoKind
    var recurringTemplateId: UUID?
    var periodIdentifier: String?
    var periodEnd: CalendarDay?
    var isCompleted: Bool
    var isDeleted: Bool
    var createdAt: Date
    var updatedAt: Date
    var updatedByPeerId: String

    // Why: fixed forever — changing it changes every device's instance ids.
    private static let instanceNamespace = UUID(
        uuid: (0x6F, 0x1C, 0x1F, 0x0E, 0x3D, 0x7A, 0x4B, 0x8E, 0x9F, 0x43, 0x2A, 0x5D, 0x8C, 0x7E, 0x1B, 0x90)
    )

    static func newOneOff(title: String, stamp: EditStamp) -> TodoItem {
        TodoItem(
            id: UUID(),
            title: title,
            kind: .adhoc,
            recurringTemplateId: nil,
            periodIdentifier: nil,
            periodEnd: nil,
            isCompleted: false,
            isDeleted: false,
            createdAt: stamp.now,
            updatedAt: stamp.now,
            updatedByPeerId: stamp.peerId
        )
    }

    static func instanceID(templateId: UUID, periodIdentifier: String) -> UUID {
        uuidV5(namespace: instanceNamespace, name: templateId.uuidString.lowercased() + "|" + periodIdentifier)
    }
}
