import SwiftUI

enum SignInMode {
    case signIn
    case verify

    var title: String {
        self == .signIn ? "Family Sync" : "Welcome back"
    }

    var subtitle: String {
        self == .signIn ? "Sign in to see your family's list" : "Verify it's you to see your family's list"
    }

    var screenIdentifier: String {
        self == .signIn ? "signInScreen" : "verifyScreen"
    }
}

struct SignInView: View {
    @Environment(AuthModel.self) private var auth
    let mode: SignInMode
    let message: String?

    var body: some View {
        VStack(spacing: 24) {
            Text(mode.title)
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            Text(mode.subtitle)
                .font(.body)
                .foregroundStyle(.secondary)
            AppleIDButton { Task { await auth.signIn() } }
                .frame(height: 50)
                .disabled(auth.isAuthenticating)
            status
        }
        .multilineTextAlignment(.center)
        .padding()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(mode.screenIdentifier)
        .onChange(of: message, initial: true) { announce(message) }
    }

    @ViewBuilder
    private var status: some View {
        if auth.isAuthenticating {
            ProgressView().accessibilityIdentifier("signingIn")
        }
        if let message {
            Text(message)
                .font(.callout)
                .accessibilityIdentifier("signInMessage")
        }
    }

    private func announce(_ message: String?) {
        guard let message else { return }
        AccessibilityNotification.Announcement(message).post()
    }
}
