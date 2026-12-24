@testable import FamilySync
import Foundation
import Testing

private let okBody = Data(#"{"relayToken":"relay-abc","expiresAt":"2026-12-23T18:00:00.000Z"}"#.utf8)
private let expiry = Date(timeIntervalSince1970: 1_798_048_800)

private func client(_ stub: HTTPStub) -> AuthAPIClient {
    AuthAPIClient(baseURL: stub.baseURL, session: stub.session)
}

private func signIn(_ stub: HTTPStub) async -> AuthOutcome {
    await client(stub).signIn(identityToken: "apple-jwt", sub: "apple-sub", displayName: "Bryce")
}

private func testRequest(ttlSeconds: Int? = nil) -> TestSignInRequest {
    TestSignInRequest(secret: "s3cret", sub: "test-sub", email: "a@example.com", ttlSeconds: ttlSeconds)
}

private func jsonObject(_ data: Data?) throws -> NSDictionary {
    try #require(JSONSerialization.jsonObject(with: data ?? Data()) as? NSDictionary)
}

@Test func givenIdentityToken_whenSigningIn_thenPostsTokenAsJSONToSignInPath() async throws {
    let stub = try HTTPStub(.status(200, body: okBody))

    _ = await signIn(stub)

    let request = try #require(stub.requests.first)
    #expect(request.method == "POST")
    #expect(request.path == "/auth/sign-in")
    #expect(request.contentType == "application/json")
    #expect(try jsonObject(request.body) == ["identityToken": "apple-jwt"])
}

@Test func givenTestIdentity_whenTestSigningIn_thenPostsIdentityAsJSONToTestSignInPath() async throws {
    let stub = try HTTPStub(.status(200, body: okBody))

    _ = await client(stub).testSignIn(testRequest(ttlSeconds: 5), displayName: nil)

    let request = try #require(stub.requests.first)
    #expect(request.method == "POST")
    #expect(request.path == "/auth/test-sign-in")
    #expect(request.contentType == "application/json")
    let expected: NSDictionary = ["secret": "s3cret", "sub": "test-sub", "email": "a@example.com", "ttlSeconds": 5]
    #expect(try jsonObject(request.body) == expected)
}

@Test func givenNoTTL_whenTestSigningIn_thenOmitsTTLFromBody() async throws {
    let stub = try HTTPStub(.status(200, body: okBody))

    _ = await client(stub).testSignIn(testRequest(), displayName: nil)

    let request = try #require(stub.requests.first)
    #expect(try jsonObject(request.body) == ["secret": "s3cret", "sub": "test-sub", "email": "a@example.com"])
}

@Test(arguments: ["2026-12-23T18:00:00.000Z", "2026-12-23T18:00:00Z"])
func givenOKResponse_whenSigningIn_thenSignedInWithSessionForCallerIdentity(expiresAt: String) async throws {
    let body = Data(#"{"relayToken":"relay-abc","expiresAt":"\#(expiresAt)"}"#.utf8)
    let stub = try HTTPStub(.status(200, body: body))

    let outcome = await signIn(stub)

    let session = AuthSession(sub: "apple-sub", relayToken: "relay-abc", expiresAt: expiry, displayName: "Bryce")
    #expect(outcome == .signedIn(session))
}

@Test func givenOKResponse_whenTestSigningIn_thenSignedInWithSessionForTestIdentity() async throws {
    let stub = try HTTPStub(.status(200, body: okBody))

    let outcome = await client(stub).testSignIn(testRequest(), displayName: "Tester")

    let session = AuthSession(sub: "test-sub", relayToken: "relay-abc", expiresAt: expiry, displayName: "Tester")
    #expect(outcome == .signedIn(session))
}

@Test func givenForbidden_whenSigningIn_thenRejected() async throws {
    let stub = try HTTPStub(.status(403))

    #expect(await signIn(stub) == .rejected)
}

@Test(arguments: [500, 404])
func givenErrorStatus_whenSigningIn_thenUnreachable(status: Int) async throws {
    let stub = try HTTPStub(.status(status))

    #expect(await signIn(stub) == .unreachable)
}

@Test(arguments: [#"not json"#, #"{"relayToken":"relay-abc","expiresAt":"tomorrow"}"#])
func givenUndecodableOKBody_whenSigningIn_thenUnreachable(body: String) async throws {
    let stub = try HTTPStub(.status(200, body: Data(body.utf8)))

    #expect(await signIn(stub) == .unreachable)
}

@Test(arguments: [URLError.Code.notConnectedToInternet, .timedOut])
func givenTransportFailure_whenSigningIn_thenUnreachable(code: URLError.Code) async throws {
    let stub = try HTTPStub(.failure(URLError(code)))

    #expect(await signIn(stub) == .unreachable)
}
