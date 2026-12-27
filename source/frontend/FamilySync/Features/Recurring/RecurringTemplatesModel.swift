import Foundation
import Observation

@MainActor
@Observable
final class RecurringTemplatesModel {
    private let context: AppContext
    private(set) var templates: [RecurringTemplate] = []
    private(set) var today: CalendarDay
    var errorMessage: String?

    init(context: AppContext, timeChanges: NotificationCenter = .default) {
        self.context = context
        today = context.today
        onSignificantTimeChange(in: timeChanges) { [weak self] in self?.today = context.today }
    }

    func startDay(picked: Date) -> CalendarDay {
        CalendarDay(containing: picked, in: context.timeZone())
    }

    func template(id: UUID) -> RecurringTemplate? {
        templates.first { $0.id == id }
    }

    func rename(_ id: UUID, to title: String) async -> Bool {
        guard let title = normalizedTitle(title) else { return false }
        return await edit(id) { $0.title = title }
    }

    func changeRule(_ id: UUID, to rule: RecurrenceRule) async {
        await replace(id) { $0.changingRule(to: rule, today: context.today, stamp: context.stamp) }
    }

    func setPaused(_ id: UUID, _ paused: Bool) async {
        await edit(id) { $0.isActive = !paused }
    }

    func remove(_ id: UUID) async {
        await edit(id) { $0.isDeleted = true }
    }

    func move(fromOffsets source: IndexSet, toOffset destination: Int) async {
        await perform {
            var reordered = try storedTemplates()
            reordered.move(fromOffsets: source, toOffset: destination)
            let stamp = context.stamp
            for (order, template) in reordered.enumerated() where template.order != order {
                try context.store.upsert(template.edited(by: stamp) { $0.order = order })
            }
            return true
        }
    }

    func reload() {
        apply { true }
    }

    func addRecurring(title: String, rule: RecurrenceRule, start: CalendarDay) async -> Bool {
        guard let title = normalizedTitle(title) else { return false }
        return await perform {
            try context.store.upsert(newTemplate(title: title, rule: rule, start: start))
            return true
        }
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

    @discardableResult
    private func edit(_ id: UUID, _ change: (inout RecurringTemplate) -> Void) async -> Bool {
        await replace(id) { $0.edited(by: context.stamp, change) }
    }

    @discardableResult
    private func replace(_ id: UUID, _ change: (RecurringTemplate) -> RecurringTemplate) async -> Bool {
        await perform {
            guard let template = try context.store.templates().first(where: { $0.id == id }) else { return false }
            try context.store.upsert(change(template))
            return true
        }
    }

    private func storedTemplates() throws -> [RecurringTemplate] {
        try context.store.templates().filter { !$0.isDeleted }.sorted { $0.order < $1.order }
    }

    @discardableResult
    private func perform(_ work: () throws -> Bool) async -> Bool {
        guard await context.ensureVerified() else { return false }
        return apply(work)
    }

    @discardableResult
    private func apply(_ work: () throws -> Bool) -> Bool {
        do {
            let isDone = try work()
            templates = try storedTemplates()
            return isDone
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
