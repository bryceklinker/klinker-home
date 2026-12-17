import Foundation
import Observation
import UIKit

@MainActor
@Observable
final class TodoListModel {
    private let context: AppContext
    private(set) var visible: [TodoItem] = []
    private(set) var templatesByID: [UUID: RecurringTemplate] = [:]
    var errorMessage: String?

    init(context: AppContext, timeChanges: NotificationCenter = .default) {
        self.context = context
        refreshOnSignificantTimeChange(timeChanges)
    }

    func refresh() {
        perform { try runRollover(context) }
    }

    func addOneOff(title: String) -> Bool {
        guard let title = normalizedTitle(title) else { return false }
        return perform { try context.store.upsert(TodoItem.newOneOff(title: title, stamp: context.stamp)) }
    }

    func toggleCompleted(_ id: UUID) {
        edit(id) { $0.isCompleted.toggle() }
    }

    func delete(_ id: UUID) {
        edit(id) { $0.isDeleted = true }
    }

    func rename(_ id: UUID, to title: String) -> Bool {
        guard let title = normalizedTitle(title) else { return false }
        edit(id) { $0.title = title }
        return true
    }

    // Why: the model lives as long as the app, so the observer is never removed; it holds
    // the model weakly. UIKit posts this notification on the main thread (at local midnight
    // among others), so the block runs on the main actor.
    private func refreshOnSignificantTimeChange(_ center: NotificationCenter) {
        let name = UIApplication.significantTimeChangeNotification
        _ = center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    private func edit(_ id: UUID, _ change: (inout TodoItem) -> Void) {
        perform {
            guard let item = try context.store.item(id: id) else { return }
            try context.store.upsert(item.edited(by: context.stamp, change))
        }
    }

    @discardableResult
    private func perform(_ work: () throws -> Void) -> Bool {
        do {
            try work()
            try reload()
            return true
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
