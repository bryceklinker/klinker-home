@testable import FamilySync
import Testing

@MainActor
@Test func givenAddInFlight_whenSameAddSubmittedAgain_thenOnlyOneTodoCreated() async throws {
    let verifier = PendingVerifier()
    let list = try TodoListModel(context: makeContext { await verifier.verify() })
    let submission = Submission()
    let first = Task { await submission.run { await list.addOneOff(title: "Buy milk") } }
    let second = Task { await submission.run { await list.addOneOff(title: "Buy milk") } }
    await verifier.approve(afterPending: 1)
    #expect(await first.value)
    #expect(await !second.value)
    #expect(list.visible.map(\.title) == ["Buy milk"])
}

@MainActor
@Test func givenSubmissionRunning_whenRead_thenInFlightUntilItFinishes() async {
    let verifier = PendingVerifier()
    let submission = Submission()
    let running = Task { await submission.run { await verifier.verify() } }
    await Task.yield()
    #expect(submission.isInFlight)
    await verifier.approve(afterPending: 1)
    _ = await running.value
    #expect(!submission.isInFlight)
}
