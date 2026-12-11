import SwiftUI

struct TodoListView: View {
    @Environment(TodoListModel.self) private var model
    @Environment(RecurringTemplatesModel.self) private var templates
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
        }
    }

    private var list: some View {
        List(model.visible) { item in
            TodoRowView(item: item)
                .swipeActions {
                    if item.kind == .adhoc {
                        Button("Delete", role: .destructive) { model.delete(item.id) }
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

private extension View {
    func errorAlert(_ message: Binding<String?>) -> some View {
        let isPresented = Binding(get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } })
        return alert("Something went wrong", isPresented: isPresented) {} message: {
            Text(message.wrappedValue ?? "")
        }
    }
}
