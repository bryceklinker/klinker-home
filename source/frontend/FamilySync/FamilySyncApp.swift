import SwiftUI

@main
struct FamilySyncApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var launch = openModels()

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
        TodoListView()
            .environment(models.list)
            .environment(models.templates)
            .onChange(of: scenePhase, initial: true) {
                if scenePhase == .active { models.list.refresh() }
            }
    }
}

private struct AppModels {
    let list: TodoListModel
    let templates: RecurringTemplatesModel
}

@MainActor
private func openModels() -> Result<AppModels, any Error> {
    Result {
        let url = ProcessInfo.processInfo.environment["FAMILYSYNC_STORE_URL"].map(URL.init(fileURLWithPath:))
        let context = try AppContext(
            store: SwiftDataTodoStore.onDisk(url: url),
            peerId: PeerIdentity.load(),
            now: { Date() },
            timeZone: { TimeZone.autoupdatingCurrent }
        )
        return AppModels(list: TodoListModel(context: context), templates: RecurringTemplatesModel(context: context))
    }
}
