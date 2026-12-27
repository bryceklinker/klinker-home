import AuthenticationServices
@testable import FamilySync
import Foundation
import Testing

@Test func givenTheAppleSheetWasCancelled_whenMappingTheError_thenTheOutcomeIsCancelled() {
    #expect(AppleAuthenticator.outcome(for: ASAuthorizationError(.canceled)) == .cancelled)
}

@Test func givenAnyOtherAuthorizationError_whenMappingTheError_thenTheOutcomeIsUnreachable() {
    #expect(AppleAuthenticator.outcome(for: ASAuthorizationError(.failed)) == .unreachable)
}

@Test func givenAFullName_whenFormatting_thenItBecomesTheDisplayName() {
    let name = PersonNameComponents(givenName: "Ada", familyName: "Lovelace")
    #expect(AppleAuthenticator.displayName(of: name) == "Ada Lovelace")
}

@Test func givenAnEmptyName_whenFormatting_thenThereIsNoDisplayName() {
    #expect(AppleAuthenticator.displayName(of: PersonNameComponents()) == nil)
    #expect(AppleAuthenticator.displayName(of: nil) == nil)
}

private let ada = PersonNameComponents(givenName: "Ada", familyName: "Lovelace")

private func withAuthenticator(
    _ response: StubResponse,
    _ test: (AppleAuthenticator) async throws -> Void
) async throws {
    let stub = try HTTPStub(response)
    let store = KeychainSessionStore(service: uniqueKeychainService())
    defer { deleteKeychainItems(service: store.service) }
    let client = AuthAPIClient(baseURL: stub.baseURL, session: stub.session)
    try await test(AppleAuthenticator(client: client, store: store))
}

@Test(arguments: [StubResponse.status(403), .status(500), .failure(URLError(.notConnectedToInternet))])
func givenAFullName_whenTheBackendDoesNotSignIn_thenTheNameIsCaptured(response: StubResponse) async throws {
    try await withAuthenticator(response) { authenticator in
        _ = await authenticator.signIn(identityToken: Data("jwt".utf8), sub: "sub-a", fullName: ada)
        #expect(authenticator.store.capturedName() == CapturedName(sub: "sub-a", displayName: "Ada Lovelace"))
    }
}

@Test func givenACapturedName_whenALaterAuthorizationHasNoName_thenTheCapturedNameIsKept() async throws {
    try await withAuthenticator(.status(403)) { authenticator in
        try authenticator.store.save(CapturedName(sub: "sub-a", displayName: "Ada Lovelace"))
        _ = await authenticator.signIn(identityToken: Data("jwt".utf8), sub: "sub-a", fullName: nil)
        #expect(authenticator.store.capturedName() == CapturedName(sub: "sub-a", displayName: "Ada Lovelace"))
    }
}
