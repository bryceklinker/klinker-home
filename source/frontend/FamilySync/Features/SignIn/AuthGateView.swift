import SwiftUI

struct AuthGateView: View {
    @Environment(AuthModel.self) private var auth

    var body: some View {
        switch auth.state {
        case let .signedOut(message): SignInView(mode: .signIn, message: message)
        case let .needsVerification(message): SignInView(mode: .verify, message: message)
        case .signedIn: TodoListView()
        }
    }
}
