import Foundation

struct MissingAuthBaseURL: LocalizedError {
    var errorDescription: String? {
        "no Family Sync server is configured"
    }
}

struct AuthConfiguration {
    let baseURL: URL
    let sessionStore: KeychainSessionStore

    init(info: [String: Any], environment: [String: String]) throws {
        let candidates = [environment["FAMILYSYNC_AUTH_BASE_URL"], info["FamilySyncAuthBaseURL"] as? String]
        guard let baseURL = candidates.compactMap({ $0.flatMap(URL.init(string:)) }).first else {
            throw MissingAuthBaseURL()
        }
        self.baseURL = baseURL
        sessionStore = environment["FAMILYSYNC_KEYCHAIN_SERVICE"].map { KeychainSessionStore(service: $0) }
            ?? KeychainSessionStore()
    }
}

// Why: DEBUG rather than UITEST_BUILD so the unit tests (built Debug) can cover the parsing;
// only the UITEST_BUILD TestAuthenticator reads it, and Release compiles none of it.
#if DEBUG
    struct TestIdentity {
        let request: TestSignInRequest
        let displayName: String?

        init?(environment: [String: String]) {
            guard let secret = environment["FAMILYSYNC_TEST_AUTH_SECRET"],
                  let sub = environment["FAMILYSYNC_TEST_SUB"],
                  let email = environment["FAMILYSYNC_TEST_EMAIL"]
            else { return nil }
            let ttlSeconds = environment["FAMILYSYNC_TEST_TTL_SECONDS"].flatMap { Int($0) }
            request = TestSignInRequest(secret: secret, sub: sub, email: email, ttlSeconds: ttlSeconds)
            displayName = environment["FAMILYSYNC_TEST_DISPLAY_NAME"]
        }
    }
#endif
