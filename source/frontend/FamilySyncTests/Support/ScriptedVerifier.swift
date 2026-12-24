@MainActor
final class ScriptedVerifier {
    var isVerified = true
    private(set) var callCount = 0

    func verify() async -> Bool {
        callCount += 1
        return isVerified
    }
}
