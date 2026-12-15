import Foundation
import SwiftData

@MainActor
final class SwiftDataTodoStore: TodoStore {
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
        try ModelContainer(for: TodoItemRecord.self, RecurringTemplateRecord.self, configurations: configuration)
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
        if let record = try itemRecord(id: item.id) {
            record.update(from: item)
        } else {
            context.insert(TodoItemRecord(item))
        }
        try context.save()
    }

    func upsert(_ template: RecurringTemplate) throws {
        if let record = try templateRecord(id: template.id) {
            record.update(from: template)
        } else {
            context.insert(RecurringTemplateRecord(template))
        }
        try context.save()
    }

    private func itemRecord(id: UUID) throws -> TodoItemRecord? {
        try context.fetch(FetchDescriptor<TodoItemRecord>(predicate: #Predicate { $0.id == id })).first
    }

    private func templateRecord(id: UUID) throws -> RecurringTemplateRecord? {
        try context.fetch(FetchDescriptor<RecurringTemplateRecord>(predicate: #Predicate { $0.id == id })).first
    }
}
