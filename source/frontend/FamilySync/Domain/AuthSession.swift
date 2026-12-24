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
        guard let existing, let name = existing.displayName else { return self }
        return inheritingName(captured: CapturedName(sub: existing.sub, displayName: name))
    }

    func inheritingName(captured: CapturedName?) -> AuthSession {
        guard displayName == nil, let captured, captured.sub == sub else { return self }
        return AuthSession(sub: sub, relayToken: relayToken, expiresAt: expiresAt, displayName: captured.displayName)
    }
}

struct CapturedName: Codable, Equatable, Sendable {
    let sub: String
    let displayName: String
}
