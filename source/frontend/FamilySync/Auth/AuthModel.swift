import Foundation
import Observation

enum AuthMessage {
    static let rejected = "Family Sync couldn't sign you in."
    static let unreachable = "Couldn't reach Family Sync. Check your connection and try again."
}

enum AuthState: Equatable {
    case signedOut(message: String?)
    case needsVerification(message: String?)
    case signedIn

    func with(message: String?) -> AuthState {
        switch self {
        case .signedOut: .signedOut(message: message)
        case .needsVerification: .needsVerification(message: message)
        case .signedIn: .signedIn
        }
    }
}

@MainActor
@Observable
final class AuthModel {
    private let authenticator: any Authenticator
    private let store: KeychainSessionStore
    private let members: any KnownMemberStore
    private let now: () -> Date
    private(set) var state = AuthState.signedOut(message: nil)
    private(set) var isAuthenticating = false
    var verificationError: String?
    private var inFlightVerification: Task<Bool, Never>?

    init(
        authenticator: any Authenticator,
        store: KeychainSessionStore,
        members: any KnownMemberStore,
        now: @escaping () -> Date
    ) {
        self.authenticator = authenticator
        self.store = store
        self.members = members
        self.now = now
    }

    func checkSession() {
        guard let session = store.load() else { return state = .signedOut(message: nil) }
        adoptAsSelf(session)
        state = session.isExpired(at: now()) ? .needsVerification(message: nil) : .signedIn
    }

    func signIn() async {
        guard !isAuthenticating else { return }
        isAuthenticating = true
        defer { isAuthenticating = false }
        switch await authenticate() {
        case .signedIn: state = .signedIn
        case .rejected: signOutRejected()
        case .unreachable: state = state.with(message: AuthMessage.unreachable)
        case .cancelled: state = state.with(message: nil)
        }
    }

    func ensureVerified() async -> Bool {
        guard !hasValidSession else { return true }
        if let inFlightVerification { return await inFlightVerification.value }
        let started = Task { await verify() }
        inFlightVerification = started
        defer { inFlightVerification = nil }
        return await started.value
    }

    private func verify() async -> Bool {
        switch await authenticate() {
        case .signedIn:
            state = .signedIn
            return true
        case .rejected: signOutRejected()
        case .unreachable: verificationError = AuthMessage.unreachable
        case .cancelled: break
        }
        return false
    }

    private var hasValidSession: Bool {
        store.load().map { !$0.isExpired(at: now()) } ?? false
    }

    private func authenticate() async -> AuthOutcome {
        let outcome = await authenticator.authenticate()
        guard case let .signedIn(session) = outcome else { return outcome }
        return persisted(session.inheritingName(from: store.load()).inheritingName(captured: store.capturedName()))
    }

    /// A session the Keychain refused to hold isn't a sign-in.
    private func persisted(_ session: AuthSession) -> AuthOutcome {
        do {
            try store.save(session)
            adoptAsSelf(session)
            return .signedIn(session)
        } catch {
            return .unreachable
        }
    }

    /// The Keychain keeps the session, so a failed cache write is retried at the next launch.
    private func adoptAsSelf(_ session: AuthSession) {
        cacheOwnName(from: session)
        try? members.markSelf(sub: session.sub)
    }

    private func cacheOwnName(from session: AuthSession) {
        guard let name = session.displayName, isUncached(sub: session.sub) else { return }
        try? members.upsert(KnownMember(
            sub: session.sub,
            displayName: name,
            avatarImageData: nil,
            updatedAt: now(),
            isSelf: true,
            isCustomAvatar: false
        ))
    }

    /// A failed read counts as cached, so an entry that may exist is never overwritten.
    private func isUncached(sub: String) -> Bool {
        do { return try members.member(sub: sub) == nil } catch { return false }
    }

    private func signOutRejected() {
        // A failed Keychain delete must not keep a removed person signed in.
        try? store.clear()
        state = .signedOut(message: AuthMessage.rejected)
    }
}
