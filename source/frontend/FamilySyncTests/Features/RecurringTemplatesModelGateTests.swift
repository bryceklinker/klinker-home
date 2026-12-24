@testable import FamilySync
import Foundation
import Testing

enum TemplateChange: CaseIterable {
    case add, rename, changeRule, pause, remove, move
}

@MainActor
private final class GatedTemplates {
    let verifier = ScriptedVerifier()
    let store: SwiftDataTodoStore
    let templates: RecurringTemplatesModel
    let first = sampleTemplate(anchor: day(2026, 12, 10))
    let second = sampleTemplate(anchor: day(2026, 12, 10)).edited(by: stamp) { $0.order = 1 }

    init() throws {
        let verifier = verifier
        store = try SwiftDataTodoStore.inMemory()
        try store.upsert(first)
        try store.upsert(second)
        templates = try RecurringTemplatesModel(context: makeContext(store: store) { await verifier.verify() })
        templates.reload()
    }

    var seeded: [RecurringTemplate] {
        [first, second]
    }

    func stored() throws -> [RecurringTemplate] {
        try store.templates().sorted { $0.order < $1.order }
    }

    func attempt(_ change: TemplateChange) async -> Bool? {
        switch change {
        case .add: return await templates.addRecurring(title: "Mow", rule: .weekly, start: day(2026, 12, 10))
        case .rename: return await templates.rename(first.id, to: "Feed the cat")
        case .changeRule: await templates.changeRule(first.id, to: RecurrenceRule(unit: .month, interval: 1))
        case .pause: await templates.setPaused(first.id, true)
        case .remove: await templates.remove(first.id)
        case .move: await templates.move(fromOffsets: IndexSet(integer: 1), toOffset: 0)
        }
        return nil
    }
}

@MainActor
@Test(arguments: TemplateChange.allCases)
func givenVerificationDeclined_whenTemplateChangeAttempted_thenStoreAndListUnchanged(
    change: TemplateChange
) async throws {
    let gated = try GatedTemplates()
    gated.verifier.isVerified = false
    #expect(await gated.attempt(change) != true)
    #expect(try gated.stored() == gated.seeded)
    #expect(gated.templates.templates == gated.seeded)
    #expect(gated.verifier.callCount == 1)
}

@MainActor
@Test(arguments: TemplateChange.allCases)
func givenVerified_whenTemplateChangeAttempted_thenAppliedAfterOneVerification(change: TemplateChange) async throws {
    let gated = try GatedTemplates()
    #expect(await gated.attempt(change) != false)
    #expect(try gated.stored() != gated.seeded)
    #expect(gated.verifier.callCount == 1)
}

@MainActor
@Test func givenTemplateRenamedWhileVerifying_whenMoved_thenRenameKept() async throws {
    let store = try SwiftDataTodoStore.inMemory()
    let first = sampleTemplate(anchor: day(2026, 12, 10))
    try store.upsert(first)
    try store.upsert(sampleTemplate(anchor: day(2026, 12, 10)).edited(by: stamp) { $0.order = 1 })
    let renamed = first.edited(by: stamp) { $0.title = "Feed the cat" }
    let context = try makeContext(store: store) { (try? store.upsert(renamed)) != nil }
    let templates = RecurringTemplatesModel(context: context)
    templates.reload()
    await templates.move(fromOffsets: IndexSet(integer: 1), toOffset: 0)
    #expect(templates.templates.map(\.title) == ["Water plants", "Feed the cat"])
}
