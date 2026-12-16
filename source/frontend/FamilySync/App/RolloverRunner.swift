import Foundation

@MainActor
func runRollover(_ context: AppContext) throws {
    let today = context.today
    let stamp = context.stamp
    for template in try context.store.templates() {
        guard let instance = dueInstance(for: template, today: today, stamp: stamp),
              try context.store.item(id: instance.id) == nil
        else { continue }
        try context.store.upsert(instance)
    }
}
