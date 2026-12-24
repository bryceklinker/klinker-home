#if UITEST_BUILD
    /// Signs in through the local API's test-auth endpoint as the identity the UI suite launched
    /// the app with, standing in for Apple's sheet, which a UI test can't drive.
    struct TestAuthenticator: Authenticator {
        let client: AuthAPIClient
        let environment: [String: String]

        func authenticate() async -> AuthOutcome {
            guard let identity = TestIdentity(environment: environment) else { return .unreachable }
            return await client.testSignIn(identity.request, displayName: identity.displayName)
        }
    }
#endif
