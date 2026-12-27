@testable import FamilySync
import Foundation
import Testing

private let session = AuthSession(
    sub: "sub-a",
    relayToken: "relay-token-a",
    expiresAt: Date(timeIntervalSince1970: 1_800_000_000),
    displayName: "Bryce"
)

private func withStore(_ body: (KeychainSessionStore) throws -> Void) throws {
    let store = KeychainSessionStore(service: uniqueKeychainService())
    defer { deleteKeychainItems(service: store.service) }
    try body(store)
}

@Test func givenEmptyKeychain_whenLoading_thenNil() throws {
    try withStore { store in
        #expect(store.load() == nil)
    }
}

@Test func givenSavedSession_whenLoading_thenItRoundTrips() throws {
    try withStore { store in
        try store.save(session)
        #expect(store.load() == session)
    }
}

@Test func givenSavedSession_whenSavingAnother_thenLoadReturnsTheNewOne() throws {
    try withStore { store in
        let renewed = AuthSession(
            sub: "sub-a",
            relayToken: "relay-token-b",
            expiresAt: session.expiresAt.addingTimeInterval(3600),
            displayName: nil
        )
        try store.save(session)
        try store.save(renewed)
        #expect(store.load() == renewed)
    }
}

@Test func givenSavedSession_whenCleared_thenLoadReturnsNil() throws {
    try withStore { store in
        try store.save(session)
        try store.clear()
        #expect(store.load() == nil)
    }
}

@Test func givenSavedSession_whenSaved_thenUserDefaultsHoldNoTrace() throws {
    try withStore { store in
        try store.save(session)
        let defaults = UserDefaults.standard.dictionaryRepresentation().values.map { "\($0)" }
        #expect(store.load() == session)
        #expect(!defaults.contains { $0.contains(session.relayToken) })
    }
}

private let capturedName = CapturedName(sub: "sub-a", displayName: "Bryce")

@Test func givenSavedCapturedName_whenLoading_thenItRoundTrips() throws {
    try withStore { store in
        try store.save(capturedName)
        #expect(store.capturedName() == capturedName)
    }
}

@Test func givenSessionAndCapturedName_whenSessionIsCleared_thenCapturedNameRemains() throws {
    try withStore { store in
        try store.save(session)
        try store.save(capturedName)
        try store.clear()
        #expect(store.load() == nil)
        #expect(store.capturedName() == capturedName)
    }
}

@Test func givenCapturedName_whenSavingASession_thenBothAreKept() throws {
    try withStore { store in
        try store.save(capturedName)
        try store.save(session)
        #expect(store.load() == session)
        #expect(store.capturedName() == capturedName)
    }
}
