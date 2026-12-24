import Foundation

struct AuthAPIClient: Sendable {
    private let baseURL: URL
    private let session: URLSession

    init(baseURL: URL, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
    }

    func signIn(identityToken: String, sub: String, displayName: String?) async -> AuthOutcome {
        let identity = Identity(sub: sub, displayName: displayName)
        return await post("auth/sign-in", SignInRequest(identityToken: identityToken), as: identity)
    }

    private func post(_ path: String, _ body: some Encodable, as identity: Identity) async -> AuthOutcome {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode(body)
        guard let (data, response) = try? await session.data(for: request) else { return .unreachable }
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: return identity.session(from: data).map(AuthOutcome.signedIn) ?? .unreachable
        case 403: return .rejected
        default: return .unreachable
        }
    }
}

// Why: DEBUG rather than UITEST_BUILD so the unit tests (built Debug) can cover the request;
// only the UITEST_BUILD TestAuthenticator calls it, and Release compiles none of it.
#if DEBUG
    extension AuthAPIClient {
        func testSignIn(_ request: TestSignInRequest, displayName: String?) async -> AuthOutcome {
            await post("auth/test-sign-in", request, as: Identity(sub: request.sub, displayName: displayName))
        }
    }

    struct TestSignInRequest: Encodable, Sendable {
        let secret: String
        let sub: String
        let email: String
        let ttlSeconds: Int?
    }
#endif

private struct Identity {
    let sub: String
    let displayName: String?

    func session(from data: Data) -> AuthSession? {
        guard let body = try? JSONDecoder().decode(RelayTokenResponse.self, from: data),
              let expiresAt = parsedISO8601(body.expiresAt)
        else { return nil }
        return AuthSession(sub: sub, relayToken: body.relayToken, expiresAt: expiresAt, displayName: displayName)
    }
}

private struct SignInRequest: Encodable {
    let identityToken: String
}

private struct RelayTokenResponse: Decodable {
    let relayToken: String
    let expiresAt: String
}

// Why: the backend writes JS Date.toISOString() (fractional seconds), but a plain ISO date is
// equally valid and Foundation's ISO 8601 parser accepts only one form per configuration.
private func parsedISO8601(_ text: String) -> Date? {
    let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    return (try? fractional.parse(text)) ?? (try? Date.ISO8601FormatStyle().parse(text))
}
