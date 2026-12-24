@testable import FamilySync
import Foundation
import Testing

private let expiry = Date(timeIntervalSince1970: 1_800_000_000)

private func session(sub: String = "sub-a", name: String? = nil) -> AuthSession {
    AuthSession(sub: sub, relayToken: "token-\(sub)", expiresAt: expiry, displayName: name)
}

@Test func givenNowBeforeExpiry_whenCheckingExpiry_thenNotExpired() {
    #expect(!session().isExpired(at: expiry.addingTimeInterval(-1)))
}

@Test func givenNowAtExpiry_whenCheckingExpiry_thenExpired() {
    #expect(session().isExpired(at: expiry))
}

@Test func givenNowAfterExpiry_whenCheckingExpiry_thenExpired() {
    #expect(session().isExpired(at: expiry.addingTimeInterval(1)))
}

@Test func givenNewSessionWithName_whenInheritingFromSameSub_thenNewNameWins() {
    let merged = session(name: "Bryce").inheritingName(from: session(name: "Old Name"))
    #expect(merged.displayName == "Bryce")
}

@Test func givenNewSessionWithoutName_whenInheritingFromSameSub_thenKeepsExistingName() {
    let merged = session().inheritingName(from: session(name: "Bryce"))
    #expect(merged == session(name: "Bryce"))
}

@Test func givenNewSessionWithoutName_whenInheritingFromDifferentSub_thenNameStaysNil() {
    let merged = session(sub: "sub-b").inheritingName(from: session(sub: "sub-a", name: "Bryce"))
    #expect(merged.displayName == nil)
}

@Test func givenNoExistingSession_whenInheriting_thenSessionUnchanged() {
    #expect(session(name: "Bryce").inheritingName(from: nil) == session(name: "Bryce"))
}
