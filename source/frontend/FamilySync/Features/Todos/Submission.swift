import Observation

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
