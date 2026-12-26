@testable import FamilySync
import Foundation
import Testing

private var info: [String: Any] {
    ["FamilySyncAuthBaseURL": "http://localhost:3000"]
}

@Test func givenOnlyTheInfoPlistURL_whenResolving_thenUsesIt() throws {
    let configuration = try AuthConfiguration(info: info, environment: [:])
    #expect(configuration.baseURL == URL(string: "http://localhost:3000"))
}

@Test func givenALaunchEnvironmentURL_whenResolving_thenItOverridesTheInfoPlist() throws {
    let configuration = try AuthConfiguration(
        info: info,
        environment: ["FAMILYSYNC_AUTH_BASE_URL": "http://127.0.0.1:4321"]
    )
    #expect(configuration.baseURL == URL(string: "http://127.0.0.1:4321"))
}

@Test func givenNoURLAnywhere_whenResolving_thenFailsAsUnconfigured() {
    #expect(throws: MissingAuthBaseURL.self) {
        try AuthConfiguration(info: ["FamilySyncAuthBaseURL": ""], environment: ["FAMILYSYNC_AUTH_BASE_URL": ""])
    }
}

@Test func givenNoKeychainOverride_whenResolving_thenUsesTheAppSessionService() throws {
    let configuration = try AuthConfiguration(info: info, environment: [:])
    #expect(configuration.sessionStore.service == KeychainSessionStore().service)
}

@Test func givenAKeychainServiceInTheLaunchEnvironment_whenResolving_thenTheSessionStoreUsesIt() throws {
    let configuration = try AuthConfiguration(info: info, environment: ["FAMILYSYNC_KEYCHAIN_SERVICE": "svc.test"])
    #expect(configuration.sessionStore.service == "svc.test")
}

private func requiredIdentity() -> [String: String] {
    var environment = ["FAMILYSYNC_TEST_AUTH_SECRET": "s3cret", "FAMILYSYNC_TEST_SUB": "sub-1"]
    environment["FAMILYSYNC_TEST_EMAIL"] = "approved@acceptance.test"
    return environment
}

@Test func givenAFullTestIdentity_whenParsing_thenCarriesEveryField() throws {
    var environment = requiredIdentity()
    environment["FAMILYSYNC_TEST_DISPLAY_NAME"] = "Ada Lovelace"
    environment["FAMILYSYNC_TEST_TTL_SECONDS"] = "3"
    let identity = try #require(TestIdentity(environment: environment))
    #expect(identity.request.secret == "s3cret")
    #expect(identity.request.sub == "sub-1")
    #expect(identity.request.email == "approved@acceptance.test")
    #expect(identity.request.ttlSeconds == 3)
    #expect(identity.displayName == "Ada Lovelace")
}

@Test func givenNoOptionalFields_whenParsing_thenNameAndTTLAreAbsent() throws {
    let identity = try #require(TestIdentity(environment: requiredIdentity()))
    #expect(identity.request.ttlSeconds == nil)
    #expect(identity.displayName == nil)
}

@Test func givenNoEmail_whenParsing_thenThereIsNoIdentity() {
    var environment = requiredIdentity()
    environment["FAMILYSYNC_TEST_EMAIL"] = nil
    #expect(TestIdentity(environment: environment) == nil)
}
