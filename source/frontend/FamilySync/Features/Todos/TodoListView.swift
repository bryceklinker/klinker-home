import SwiftUI

struct TodoListView: View {
    @Environment(TodoListModel.self) private var model
    @Environment(RecurringTemplatesModel.self) private var templates
    // Why: optional until increment 7 puts AuthModel in the environment; make it required then.
    @Environment(AuthModel.self) private var auth: AuthModel?
    @State private var isAdding = false
    @State private var isManaging = false

    var body: some View {
        @Bindable var model = model
        @Bindable var templates = templates
        NavigationStack {
            list
                .navigationTitle("Family Sync")
                .navigationDestination(for: UUID.self) { TodoDetailView(itemID: $0) }
                .navigationDestination(isPresented: $isManaging) { ManageRecurringView() }
                .onChange(of: isManaging) { if !isManaging { model.refresh() } }
                .toolbar { toolbar }
                .sheet(isPresented: $isAdding) { AddTodoView() }
                .errorAlert($model.errorMessage)
                .errorAlert($templates.errorMessage)
                .errorAlert(verificationError)
        }
    }

    private var verificationError: Binding<String?> {
        Binding(get: { auth?.verificationError }, set: { auth?.verificationError = $0 })
    }

    private var list: some View {
        List(model.visible) { item in
            TodoRowView(item: item)
                .swipeActions {
                    if item.kind == .adhoc {
                        Button("Delete", role: .destructive) { Task { await model.delete(item.id) } }
                    }
                }
        }
        .overlay {
            if model.visible.isEmpty {
                ContentUnavailableView("No todos yet", systemImage: "checklist")
                    .accessibilityIdentifier("emptyState")
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("Manage", systemImage: "repeat") { isManaging = true }
                .accessibilityIdentifier("manageRecurringButton")
        }
        ToolbarItem(placement: .primaryAction) {
            Button("Add", systemImage: "plus") { isAdding = true }
                .accessibilityIdentifier("addTodoButton")
        }
    }
}
