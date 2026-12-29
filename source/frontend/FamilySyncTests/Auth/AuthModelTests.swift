@testable import FamilySync
import Foundation
import Testing

private let launch = Date(timeIntervalSince1970: 1_800_000_000)

private func session(name: String? = nil, token: String = "token-a", expiresAt: Date = launch + 3600) -> AuthSession {
    AuthSession(sub: "sub-a", relayToken: token, expiresAt: expiresAt, displayName: name)
}

@MainActor
private final class Harness {
    let clock = FixedClock(now: launch)
    let store = KeychainSessionStore(service: uniqueKeychainService())
    let authenticator: ScriptedAuthenticator
    let members: any KnownMemberStore
    let model: AuthModel

    convenience init(
        _ outcomes: AuthOutcome...,
        stored: AuthSession? = nil,
        captured: CapturedName? = nil,
        members: (any KnownMemberStore)? = nil
    ) throws {
        try self.init(outcomes, stored: stored, captured: captured, refusingSaves: false, members: members)
    }

    init(
        _ outcomes: [AuthOutcome],
        stored: AuthSession?,
        captured: CapturedName?,
        refusingSaves: Bool,
        members: (any KnownMemberStore)? = nil
    ) throws {
        let clock = clock
        let refusing = KeychainSessionStore(service: store.service, add: { _ in errSecNotAvailable })
        authenticator = ScriptedAuthenticator(outcomes)
        self.members = try members ?? SwiftDataTodoStore.inMemory()
        model = AuthModel(
            authenticator: authenticator,
            store: refusingSaves ? refusing : store,
            members: self.members,
            now: { clock.now }
        )
        if let stored { try store.save(stored) }
        if let captured { try store.save(captured) }
        model.checkSession()
    }

    deinit {
        deleteKeychainItems(service: store.service)
    }

    func expireToken() {
        clock.advance(days: 1)
    }
}

// MARK: - checkSession

@MainActor @Test func givenSignedInAndSessionRemoved_whenCheckingSession_thenSignedOutWithoutMessage() throws {
    let harness = try Harness(stored: session())
    try harness.store.clear()
    harness.model.checkSession()
    #expect(harness.model.state == .signedOut(message: nil))
}

@MainActor @Test func givenExpiredStoredSession_whenCheckingSession_thenNeedsVerification() throws {
    let harness = try Harness(stored: session(expiresAt: launch))
    #expect(harness.model.state == .needsVerification(message: nil))
}

@MainActor @Test func givenValidStoredSession_whenCheckingSession_thenSignedIn() throws {
    let harness = try Harness(stored: session())
    #expect(harness.model.state == .signedIn)
}

// MARK: - signIn

@MainActor @Test func givenSignedOut_whenSignInSucceeds_thenSessionIsStoredAndSignedIn() async throws {
    let harness = try Harness(.signedIn(session(name: "Bryce")))
    await harness.model.signIn()
    #expect(harness.model.state == .signedIn)
    #expect(harness.store.load() == session(name: "Bryce"))
}

@MainActor @Test func givenExpiredSessionWithName_whenReverifyingWithoutName_thenNameIsKept() async throws {
    let renewed = session(token: "token-b", expiresAt: launch + 7200)
    let harness = try Harness(.signedIn(renewed), stored: session(name: "Bryce", expiresAt: launch))
    await harness.model.signIn()
    #expect(harness.model.state == .signedIn)
    #expect(harness.store.load() == session(name: "Bryce", token: "token-b", expiresAt: launch + 7200))
}

@MainActor @Test func givenNeedsVerification_whenSignInIsRejected_thenSessionIsClearedAndSignedOut() async throws {
    let harness = try Harness(.rejected, stored: session(expiresAt: launch))
    await harness.model.signIn()
    #expect(harness.model.state == .signedOut(message: AuthMessage.rejected))
    #expect(harness.store.load() == nil)
}

@MainActor @Test func givenSignedOut_whenSignInIsUnreachable_thenSignedOutWithUnreachableMessage() async throws {
    let harness = try Harness(.unreachable)
    await harness.model.signIn()
    #expect(harness.model.state == .signedOut(message: AuthMessage.unreachable))
}

@MainActor @Test func givenNeedsVerification_whenSignInIsUnreachable_thenStillNeedsVerification() async throws {
    let harness = try Harness(.unreachable, stored: session(expiresAt: launch))
    await harness.model.signIn()
    #expect(harness.model.state == .needsVerification(message: AuthMessage.unreachable))
    #expect(harness.store.load() == session(expiresAt: launch))
}

@MainActor @Test func givenSignedOutWithMessage_whenSignInIsCancelled_thenSignedOutWithoutMessage() async throws {
    let harness = try Harness(.unreachable, .cancelled)
    await harness.model.signIn()
    await harness.model.signIn()
    #expect(await harness.authenticator.callCount == 2)
    #expect(harness.model.state == .signedOut(message: nil))
}

@MainActor @Test func givenNeedsVerification_whenSignInIsCancelled_thenStillNeedsVerification() async throws {
    let harness = try Harness(.cancelled, stored: session(expiresAt: launch))
    await harness.model.signIn()
    #expect(harness.model.state == .needsVerification(message: nil))
}

@MainActor
@Test(.timeLimit(.minutes(1)))
func givenSignInInFlight_whenTappedAgain_thenSecondTapIsIgnored() async throws {
    let harness = try Harness()
    let first = Task { await harness.model.signIn() }
    await harness.authenticator.waitUntilHeld()
    #expect(harness.model.isAuthenticating)

    await harness.model.signIn()
    await harness.authenticator.release(with: .signedIn(session()))
    await first.value

    #expect(await harness.authenticator.callCount == 1)
    #expect(!harness.model.isAuthenticating)
    #expect(harness.model.state == .signedIn)
}

private let capturedBryce = CapturedName(sub: "sub-a", displayName: "Bryce")

@MainActor @Test func givenANameCapturedByARejectedSignIn_whenALaterSignInHasNoName_thenTheSessionHasIt() async throws {
    let harness = try Harness(.signedIn(session()), captured: capturedBryce)
    await harness.model.signIn()
    #expect(harness.store.load() == session(name: "Bryce"))
}

@MainActor @Test func givenANameCapturedForAnotherSub_whenSigningInWithoutName_thenTheSessionHasNoName() async throws {
    let harness = try Harness(.signedIn(session()), captured: CapturedName(sub: "sub-b", displayName: "Ada"))
    await harness.model.signIn()
    #expect(harness.store.load() == session())
}

@MainActor @Test func givenSignedOut_whenTheKeychainRefusesTheSession_thenUnreachableAndNothingSaved() async throws {
    let harness = try Harness([.signedIn(session())], stored: nil, captured: nil, refusingSaves: true)
    await harness.model.signIn()
    #expect(harness.model.state == .signedOut(message: AuthMessage.unreachable))
    #expect(harness.store.load() == nil)
}

// MARK: - ensureVerified

@MainActor @Test func givenValidSession_whenEnsuringVerified_thenTrueWithoutAuthenticating() async throws {
    let harness = try Harness(stored: session())
    #expect(await harness.model.ensureVerified())
    #expect(await harness.authenticator.callCount == 0)
}

@MainActor @Test func givenListShownAndTokenExpired_whenVerificationSucceeds_thenTrueAndRenewed() async throws {
    let renewed = session(token: "token-b", expiresAt: launch + 2 * 86400)
    let harness = try Harness(.signedIn(renewed), stored: session(name: "Bryce"))
    harness.expireToken()
    #expect(await harness.model.ensureVerified())
    #expect(harness.model.state == .signedIn)
    #expect(harness.store.load() == session(name: "Bryce", token: "token-b", expiresAt: launch + 2 * 86400))
}

@MainActor @Test func givenListShownAndTokenExpired_whenVerificationIsCancelled_thenFalseAndListStays() async throws {
    let harness = try Harness(.cancelled, stored: session())
    harness.expireToken()
    #expect(await harness.model.ensureVerified() == false)
    #expect(harness.model.state == .signedIn)
    #expect(harness.model.verificationError == nil)
}

@MainActor @Test func givenListShownAndTokenExpired_whenVerificationIsUnreachable_thenFalseWithError() async throws {
    let harness = try Harness(.unreachable, stored: session())
    harness.expireToken()
    #expect(await harness.model.ensureVerified() == false)
    #expect(harness.model.state == .signedIn)
    #expect(harness.model.verificationError == AuthMessage.unreachable)
    #expect(harness.store.load() == session())
}

@MainActor @Test func givenListShownAndTokenExpired_whenVerificationIsRejected_thenFalseAndSignedOut() async throws {
    let harness = try Harness(.rejected, stored: session())
    harness.expireToken()
    #expect(await harness.model.ensureVerified() == false)
    #expect(harness.model.state == .signedOut(message: AuthMessage.rejected))
    #expect(harness.store.load() == nil)
}

@MainActor
@Test(.timeLimit(.minutes(1)))
func givenTokenExpired_whenTwoChangesVerifyAtOnce_thenOneAuthenticationAnswersBoth() async throws {
    let harness = try Harness(stored: session())
    harness.expireToken()
    let first = Task { await harness.model.ensureVerified() }
    await harness.authenticator.waitUntilHeld()
    let second = Task { await harness.model.ensureVerified() }
    await Task.yield()

    await harness.authenticator.release(with: .signedIn(session(expiresAt: launch + 2 * 86400)))

    #expect(await first.value)
    #expect(await second.value)
    #expect(await harness.authenticator.callCount == 1)
}

@MainActor @Test func givenReverifyRejected_whenSigningInLaterWithoutName_thenTheCapturedNameIsKept() async throws {
    let harness = try Harness(.rejected, .signedIn(session()), stored: session(name: "Bryce"), captured: capturedBryce)
    harness.expireToken()
    #expect(await harness.model.ensureVerified() == false)
    #expect(harness.store.capturedName() == capturedBryce)
    await harness.model.signIn()
    #expect(harness.store.load() == session(name: "Bryce"))
}

@MainActor @Test func givenTokenExpired_whenKeychainRefusesRenewal_thenFalseWithErrorAndListStays() async throws {
    let renewed = session(token: "token-b", expiresAt: launch + 2 * 86400)
    let harness = try Harness([.signedIn(renewed)], stored: session(), captured: nil, refusingSaves: true)
    harness.expireToken()
    #expect(await harness.model.ensureVerified() == false)
    #expect(harness.model.state == .signedIn)
    #expect(harness.model.verificationError == AuthMessage.unreachable)
}

// MARK: - own known-member entry

private let ownBryce = KnownMember(
    sub: "sub-a",
    displayName: "Bryce",
    avatarImageData: nil,
    updatedAt: launch,
    isSelf: true,
    isCustomAvatar: false
)

@MainActor @Test func givenEmptyCache_whenSignInSucceedsWithName_thenOwnEntryIsCached() async throws {
    let harness = try Harness(.signedIn(session(name: "Bryce")))
    await harness.model.signIn()
    #expect(try harness.members.members() == [ownBryce])
}

@MainActor @Test func givenOwnEntryCached_whenSignInSucceedsWithName_thenEntryIsUnchanged() async throws {
    let recovered = KnownMember(
        sub: "sub-a",
        displayName: "B. Klinker",
        avatarImageData: Data([0xFF, 0xD8]),
        updatedAt: launch - 100,
        isSelf: true,
        isCustomAvatar: true
    )
    let members = try SwiftDataTodoStore.inMemory()
    try members.upsert(recovered)
    let harness = try Harness(.signedIn(session(name: "Bryce")), members: members)
    await harness.model.signIn()
    #expect(try members.members() == [recovered])
}

@MainActor @Test(arguments: [launch, launch + 3600])
func givenStoredSessionWithNameAndEmptyCache_whenCheckingSessionAtLaunch_thenOwnEntryIsCached(
    expiresAt: Date
) throws {
    let harness = try Harness(stored: session(name: "Bryce", expiresAt: expiresAt))
    #expect(try harness.members.members() == [ownBryce])
}

@MainActor @Test func givenSessionWithoutName_whenSignInSucceeds_thenNoEntryIsCached() async throws {
    let harness = try Harness(.signedIn(session()), stored: session(expiresAt: launch))
    await harness.model.signIn()
    #expect(try harness.members.members().isEmpty)
}

@MainActor @Test func givenCacheWritesFail_whenSignInSucceedsWithName_thenSignedInAndNameKept() async throws {
    let harness = try Harness(.signedIn(session(name: "Bryce")), members: FailingStore())
    await harness.model.signIn()
    #expect(harness.model.state == .signedIn)
    #expect(harness.store.load()?.displayName == "Bryce")
}

@MainActor
private final class UnreadableMemberStore: KnownMemberStore {
    let written = try? SwiftDataTodoStore.inMemory()

    func members() throws -> [KnownMember] { throw FailingStore.Failure() }
    func member(sub _: String) throws -> KnownMember? { throw FailingStore.Failure() }
    func upsert(_ member: KnownMember) throws { try written?.upsert(member) }
    func markSelf(sub: String) throws { try written?.markSelf(sub: sub) }
}

@MainActor @Test func givenCacheReadsFail_whenSignInSucceedsWithName_thenNothingIsWritten() async throws {
    let members = UnreadableMemberStore()
    let harness = try Harness(.signedIn(session(name: "Bryce")), members: members)
    await harness.model.signIn()
    #expect(try #require(members.written).members().isEmpty)
}

private let otherSelf = KnownMember(
    sub: "sub-b",
    displayName: "Ada",
    avatarImageData: nil,
    updatedAt: launch - 50,
    isSelf: true,
    isCustomAvatar: false
)

@MainActor @Test func givenPeerCopyNotSelfAndAnotherSelf_whenSignInSucceeds_thenOnlySessionSubIsSelf() async throws {
    let peerCopy = KnownMember(
        sub: "sub-a",
        displayName: "B. Klinker",
        avatarImageData: Data([0xFF, 0xD8]),
        updatedAt: launch - 100,
        isSelf: false,
        isCustomAvatar: false
    )
    let members = try SwiftDataTodoStore.inMemory()
    try members.upsert(peerCopy)
    try members.upsert(otherSelf)
    let harness = try Harness(.signedIn(session(name: "Bryce")), members: members)
    await harness.model.signIn()
    var expectedPeerCopy = peerCopy
    expectedPeerCopy.isSelf = true
    var expectedOther = otherSelf
    expectedOther.isSelf = false
    #expect(try Set(members.members()) == [expectedPeerCopy, expectedOther])
}

@MainActor @Test func givenNamelessSessionAndAnotherSelf_whenCheckingSessionAtLaunch_thenNoOtherIsSelf() throws {
    let members = try SwiftDataTodoStore.inMemory()
    try members.upsert(otherSelf)
    _ = try Harness(stored: session(), members: members)
    #expect(try members.members().map(\.isSelf) == [false])
}
