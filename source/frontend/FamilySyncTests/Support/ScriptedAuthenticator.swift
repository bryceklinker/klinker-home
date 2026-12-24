@testable import FamilySync

actor ScriptedAuthenticator: Authenticator {
    private var outcomes: [AuthOutcome]
    private var held: [CheckedContinuation<AuthOutcome, Never>] = []
    private var released: AuthOutcome?
    private(set) var callCount = 0

    init(_ outcomes: [AuthOutcome]) {
        self.outcomes = outcomes
    }

    func authenticate() async -> AuthOutcome {
        callCount += 1
        guard outcomes.isEmpty else { return outcomes.removeFirst() }
        if let released { return released }
        return await withCheckedContinuation { held.append($0) }
    }

    /// Bounded so a model that never calls authenticate fails the test instead of hanging it.
    func waitUntilHeld() async {
        for _ in 0 ..< 10000 where held.isEmpty {
            await Task.yield()
        }
    }

    /// Later calls get the same outcome so a second authenticate fails on callCount instead of hanging.
    func release(with outcome: AuthOutcome) {
        released = outcome
        held.forEach { $0.resume(returning: outcome) }
        held = []
    }
}
