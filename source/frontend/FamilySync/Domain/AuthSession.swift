import Foundation

struct AuthSession: Codable, Equatable, Sendable {
    let sub: String
    let relayToken: String
    let expiresAt: Date
    let displayName: String?

    func isExpired(at now: Date) -> Bool {
        now >= expiresAt
    }

    func inheritingName(from existing: AuthSession?) -> AuthSession {
        guard displayName == nil, let existing, existing.sub == sub else { return self }
        return AuthSession(sub: sub, relayToken: relayToken, expiresAt: expiresAt, displayName: existing.displayName)
    }
}
