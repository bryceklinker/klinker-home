import Foundation
import SwiftData

@MainActor
final class SwiftDataTodoStore: TodoStore, KnownMemberStore {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init(container: ModelContainer) {
        self.container = container
    }

    static func onDisk(url: URL? = nil) throws -> SwiftDataTodoStore {
        let configuration = url.map { ModelConfiguration(url: $0) } ?? ModelConfiguration()
        return try SwiftDataTodoStore(container: container(configuration))
    }

    static func inMemory() throws -> SwiftDataTodoStore {
        try SwiftDataTodoStore(container: container(ModelConfiguration(isStoredInMemoryOnly: true)))
    }

    private static func container(_ configuration: ModelConfiguration) throws -> ModelContainer {
        try ModelContainer(
            for: TodoItemRecord.self, RecurringTemplateRecord.self, KnownMemberRecord.self,
            configurations: configuration
        )
    }

    func items() throws -> [TodoItem] {
        try context.fetch(FetchDescriptor<TodoItemRecord>()).map { try $0.domain }
    }

    func templates() throws -> [RecurringTemplate] {
        try context.fetch(FetchDescriptor<RecurringTemplateRecord>()).map { try $0.domain }
    }

    func item(id: UUID) throws -> TodoItem? {
        try itemRecord(id: id)?.domain
    }

    func upsert(_ item: TodoItem) throws {
        let record = try itemRecord(id: item.id) ?? TodoItemRecord(item)
        record.update(from: item)
        context.insert(record)
        try context.save()
    }

    func upsert(_ template: RecurringTemplate) throws {
        let record = try templateRecord(id: template.id) ?? RecurringTemplateRecord(template)
        record.update(from: template)
        context.insert(record)
        try context.save()
    }

    func members() throws -> [KnownMember] {
        try context.fetch(FetchDescriptor<KnownMemberRecord>()).map(\.domain)
    }

    func member(sub: String) throws -> KnownMember? {
        try memberRecord(sub: sub)?.domain
    }

    func upsert(_ member: KnownMember) throws {
        let record = try memberRecord(sub: member.sub) ?? KnownMemberRecord(member)
        record.update(from: member)
        context.insert(record)
        try context.save()
    }

    func markSelf(sub: String) throws {
        for record in try context.fetch(FetchDescriptor<KnownMemberRecord>()) { record.isSelf = record.sub == sub }
        try context.save()
    }

    private func itemRecord(id: UUID) throws -> TodoItemRecord? {
        try context.fetch(FetchDescriptor<TodoItemRecord>(predicate: #Predicate { $0.id == id })).first
    }

    private func templateRecord(id: UUID) throws -> RecurringTemplateRecord? {
        try context.fetch(FetchDescriptor<RecurringTemplateRecord>(predicate: #Predicate { $0.id == id })).first
    }

    private func memberRecord(sub: String) throws -> KnownMemberRecord? {
        try context.fetch(FetchDescriptor<KnownMemberRecord>(predicate: #Predicate { $0.sub == sub })).first
    }
}
