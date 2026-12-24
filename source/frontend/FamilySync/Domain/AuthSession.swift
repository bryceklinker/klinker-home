import Foundation

struct AuthSession: Codable, Equatable, Sendable {
    let sub: String
    let relayToken: String
    let expiresAt: Date
    let displayName: String?
}
