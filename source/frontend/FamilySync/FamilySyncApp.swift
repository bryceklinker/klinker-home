import SwiftUI

@main
struct FamilySyncApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var launch = openModels()
    @State private var hasBeenInBackground = false

    var body: some Scene {
        WindowGroup {
            switch launch {
            case let .success(models): running(models)
            case let .failure(error):
                Text("Family Sync couldn't open its data: \(error.localizedDescription)")
                    .accessibilityIdentifier("launchFailure")
            }
        }
    }

    private func running(_ models: AppModels) -> some View {
        AuthGateView()
            .environment(models.auth)
            .environment(models.list)
            .environment(models.templates)
            .onChange(of: scenePhase, initial: true) { sceneMoved(to: scenePhase, models) }
    }

    /// Why: only a return from the background re-gates. The Apple sheet and Face ID make the app
    /// merely inactive, and cancelling them must leave an open list up (9c). The check waits for
    /// .active so the gate appears once the app is on screen and its button can take a tap.
    private func sceneMoved(to phase: ScenePhase, _ models: AppModels) {
        if phase == .background { hasBeenInBackground = true }
        guard phase == .active else { return }
        models.list.refresh()
        if hasBeenInBackground { models.auth.checkSession() }
        hasBeenInBackground = false
    }
}

private struct AppModels {
    let auth: AuthModel
    let list: TodoListModel
    let templates: RecurringTemplatesModel
}

@MainActor
private func openModels() -> Result<AppModels, any Error> {
    Result {
        let environment = LaunchEnvironment.current
        let auth = try authModel(environment: environment)
        let url = environment["FAMILYSYNC_STORE_URL"].map(URL.init(fileURLWithPath:))
        let context = try AppContext.live(
            store: SwiftDataTodoStore.onDisk(url: url),
            peerId: PeerIdentity.load(),
            ensureVerified: auth.ensureVerified
        )
        return AppModels(
            auth: auth,
            list: TodoListModel(context: context),
            templates: RecurringTemplatesModel(context: context)
        )
    }
}

@MainActor
private func authModel(environment: [String: String]) throws -> AuthModel {
    let configuration = try AuthConfiguration(info: Bundle.main.infoDictionary ?? [:], environment: environment)
    let client = AuthAPIClient(baseURL: configuration.baseURL)
    #if UITEST_BUILD
        let authenticator = TestAuthenticator(client: client, environment: environment)
    #else
        let authenticator = AppleAuthenticator(client: client, store: configuration.sessionStore)
    #endif
    let auth = AuthModel(authenticator: authenticator, store: configuration.sessionStore, now: { Date() })
    auth.checkSession()
    return auth
}
