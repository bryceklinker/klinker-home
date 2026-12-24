import Observation

/// Why: a submit now waits on verification, so a second tap would otherwise submit the same form twice.
@MainActor
@Observable
final class Submission {
    private(set) var isInFlight = false

    func run(_ work: () async -> Bool) async -> Bool {
        guard !isInFlight else { return false }
        isInFlight = true
        defer { isInFlight = false }
        return await work()
    }
}
