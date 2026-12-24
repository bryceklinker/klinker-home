@testable import FamilySync

actor ScriptedAuthenticator: Authenticator {
    private var outcomes: [AuthOutcome]
    private var held: CheckedContinuation<AuthOutcome, Never>?
    private(set) var callCount = 0

    init(_ outcomes: [AuthOutcome]) {
        self.outcomes = outcomes
    }

    func authenticate() async -> AuthOutcome {
        callCount += 1
        guard outcomes.isEmpty else { return outcomes.removeFirst() }
        return await withCheckedContinuation { held = $0 }
    }

    // Why: bounded so a model that never calls authenticate fails the test instead of hanging it.
    func waitUntilHeld() async {
        for _ in 0 ..< 10000 where held == nil {
            await Task.yield()
        }
    }

    func release(with outcome: AuthOutcome) {
        held?.resume(returning: outcome)
        held = nil
    }
}
