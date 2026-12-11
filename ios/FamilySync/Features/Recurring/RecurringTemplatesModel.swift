import Foundation
import Observation

@MainActor
@Observable
final class RecurringTemplatesModel {
    private let context: AppContext
    private(set) var templates: [RecurringTemplate] = []
    var errorMessage: String?

    init(context: AppContext) {
        self.context = context
    }

    func reload() {
        perform {}
    }

    func addRecurring(title: String, rule: RecurrenceRule, start: CalendarDay) -> Bool {
        guard let title = normalizedTitle(title) else { return false }
        perform {
            try context.store.upsert(newTemplate(title: title, rule: rule, start: start))
            try runRollover(context)
        }
        return true
    }

    private func newTemplate(title: String, rule: RecurrenceRule, start: CalendarDay) throws -> RecurringTemplate {
        let stamp = context.stamp
        let lastOrder = try context.store.templates().map(\.order).max() ?? -1
        return RecurringTemplate(
            id: UUID(),
            title: title,
            order: lastOrder + 1,
            recurrenceRule: rule,
            anchorDate: start,
            isActive: true,
            isDeleted: false,
            updatedAt: stamp.now,
            updatedByPeerId: stamp.peerId
        )
    }

    private func perform(_ work: () throws -> Void) {
        do {
            try work()
            templates = try context.store.templates().filter { !$0.isDeleted }.sorted { $0.order < $1.order }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
