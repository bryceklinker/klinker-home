enum AuthOutcome: Equatable, Sendable {
    case signedIn(AuthSession)
    case rejected
    case unreachable
    case cancelled
}
