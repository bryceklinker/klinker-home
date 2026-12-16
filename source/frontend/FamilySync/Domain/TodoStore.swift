import Foundation

@MainActor
protocol TodoStore: AnyObject {
    func items() throws -> [TodoItem]
    func templates() throws -> [RecurringTemplate]
    func item(id: UUID) throws -> TodoItem?
    func upsert(_ item: TodoItem) throws
    func upsert(_ template: RecurringTemplate) throws
}
