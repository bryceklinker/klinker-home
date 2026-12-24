import AuthenticationServices
import UIKit

struct AppleAuthenticator: Authenticator {
    let client: AuthAPIClient

    func authenticate() async -> AuthOutcome {
        switch await AppleIDAuthorization.request() {
        case let .success(credential): await signIn(with: credential)
        case let .failure(error): Self.outcome(for: error)
        }
    }

    private func signIn(with credential: ASAuthorizationAppleIDCredential) async -> AuthOutcome {
        guard let token = credential.identityToken.flatMap({ String(data: $0, encoding: .utf8) }) else {
            return .unreachable
        }
        let displayName = Self.displayName(of: credential.fullName)
        return await client.signIn(identityToken: token, sub: credential.user, displayName: displayName)
    }

    static func outcome(for error: any Error) -> AuthOutcome {
        (error as? ASAuthorizationError)?.code == .canceled ? .cancelled : .unreachable
    }

    static func displayName(of name: PersonNameComponents?) -> String? {
        guard let formatted = name?.formatted(), !formatted.isEmpty else { return nil }
        return formatted
    }
}

private struct MissingAppleIDCredential: Error {}

/// Bridges one ASAuthorizationController request to async; the continuation resumes exactly once.
@MainActor
private final class AppleIDAuthorization: NSObject {
    private var continuation: CheckedContinuation<Result<ASAuthorizationAppleIDCredential, any Error>, Never>?

    static func request() async -> Result<ASAuthorizationAppleIDCredential, any Error> {
        let authorization = AppleIDAuthorization()
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = authorization
        controller.presentationContextProvider = authorization
        let result = await withCheckedContinuation { continuation in
            authorization.continuation = continuation
            controller.performRequests()
        }
        // Why: the controller holds its delegate weakly, so both must outlive the request.
        withExtendedLifetime((authorization, controller)) {}
        return result
    }

    private func finish(_ result: Result<ASAuthorizationAppleIDCredential, any Error>) {
        continuation?.resume(returning: result)
        continuation = nil
    }
}

extension AppleIDAuthorization: ASAuthorizationControllerDelegate {
    func authorizationController(
        controller _: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        let credential = authorization.credential as? ASAuthorizationAppleIDCredential
        finish(credential.map { .success($0) } ?? .failure(MissingAppleIDCredential()))
    }

    func authorizationController(controller _: ASAuthorizationController, didCompleteWithError error: any Error) {
        finish(.failure(error))
    }
}

extension AppleIDAuthorization: ASAuthorizationControllerPresentationContextProviding {
    func presentationAnchor(for _: ASAuthorizationController) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first else {
            preconditionFailure("Sign in with Apple starts from a tap, so a window scene always exists")
        }
        return scenes.compactMap(\.keyWindow).first ?? UIWindow(windowScene: scene)
    }
}
