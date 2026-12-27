protocol Authenticator: Sendable {
    func authenticate() async -> AuthOutcome
}
