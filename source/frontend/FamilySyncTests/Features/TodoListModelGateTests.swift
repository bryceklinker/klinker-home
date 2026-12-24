@testable import FamilySync
import Foundation
import Testing

enum ListChange: CaseIterable {
    case add, toggle, delete, rename
}

@MainActor
private final class GatedList {
    let verifier = ScriptedVerifier()
    let store: SwiftDataTodoStore
    let list: TodoListModel
    let item = TodoItem.newOneOff(title: "Dry cleaning", stamp: stamp)

    init() throws {
        let verifier = verifier
        store = try SwiftDataTodoStore.inMemory()
        try store.upsert(item)
        list = try TodoListModel(context: makeContext(store: store) { await verifier.verify() })
        list.refresh()
    }

    func attempt(_ change: ListChange) async -> Bool? {
        switch change {
        case .add: return await list.addOneOff(title: "Buy milk")
        case .delete: return await list.delete(item.id)
        case .rename: return await list.rename(item.id, to: "Laundry")
        case .toggle:
            await list.toggleCompleted(item.id)
            return nil
        }
    }
}

@MainActor
@Test(arguments: ListChange.allCases)
func givenVerificationDeclined_whenListChangeAttempted_thenStoreAndListUnchanged(change: ListChange) async throws {
    let gated = try GatedList()
    gated.verifier.isVerified = false
    #expect(await gated.attempt(change) != true)
    #expect(try gated.store.items() == [gated.item])
    #expect(gated.list.visible == [gated.item])
    #expect(gated.verifier.callCount == 1)
}

@MainActor
@Test(arguments: ListChange.allCases)
func givenVerified_whenListChangeAttempted_thenAppliedAfterOneVerification(change: ListChange) async throws {
    let gated = try GatedList()
    #expect(await gated.attempt(change) != false)
    #expect(try gated.store.items() != [gated.item])
    #expect(gated.verifier.callCount == 1)
}

@MainActor
@Test func givenVerificationDeclinedAndNewTemplate_whenRefreshed_thenRolloverRunsWithoutVerifying() throws {
    let gated = try GatedList()
    gated.verifier.isVerified = false
    try gated.store.upsert(sampleTemplate(anchor: day(2026, 12, 10)))
    gated.list.refresh()
    #expect(gated.list.visible.map(\.title).sorted() == ["Dry cleaning", "Water plants"])
    #expect(gated.verifier.callCount == 0)
}
