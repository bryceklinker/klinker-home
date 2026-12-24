import Foundation
import Observation

@MainActor
@Observable
final class TodoListModel {
    private let context: AppContext
    private(set) var visible: [TodoItem] = []
    private(set) var templatesByID: [UUID: RecurringTemplate] = [:]
    var errorMessage: String?

    init(context: AppContext, timeChanges: NotificationCenter = .default) {
        self.context = context
        onSignificantTimeChange(in: timeChanges) { [weak self] in self?.refresh() }
    }

    func refresh() {
        apply {
            try runRollover(context)
            return true
        }
    }

    func addOneOff(title: String) async -> Bool {
        guard let title = normalizedTitle(title) else { return false }
        return await perform {
            try context.store.upsert(TodoItem.newOneOff(title: title, stamp: context.stamp))
            return true
        }
    }

    func setCompleted(_ id: UUID, to isCompleted: Bool) async {
        await edit(id) { $0.isCompleted = isCompleted }
    }

    @discardableResult
    func delete(_ id: UUID) async -> Bool {
        await edit(id) { $0.isDeleted = true }
    }

    func rename(_ id: UUID, to title: String) async -> Bool {
        guard let title = normalizedTitle(title) else { return false }
        return await edit(id) { $0.title = title }
    }

    @discardableResult
    private func edit(_ id: UUID, _ change: (inout TodoItem) -> Void) async -> Bool {
        await perform {
            guard let item = try context.store.item(id: id) else { return false }
            try context.store.upsert(item.edited(by: context.stamp, change))
            return true
        }
    }

    private func perform(_ work: () throws -> Bool) async -> Bool {
        guard await context.ensureVerified() else { return false }
        return apply(work)
    }

    @discardableResult
    private func apply(_ work: () throws -> Bool) -> Bool {
        do {
            let isDone = try work()
            try reload()
            return isDone
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    private func reload() throws {
        visible = try visibleTodos(context.store.items(), today: context.today)
        templatesByID = try Dictionary(uniqueKeysWithValues: context.store.templates().map { ($0.id, $0) })
    }
}
