import SwiftUI

struct ManageRecurringView: View {
    @Environment(RecurringTemplatesModel.self) private var model
    @State private var isAdding = false

    var body: some View {
        List {
            ForEach(model.templates) { template in
                NavigationLink {
                    TemplateEditorScreen(templateID: template.id)
                } label: {
                    TemplateRowView(template: template, today: model.today)
                }
                .accessibilityIdentifier("templateRow.\(template.title)")
            }
            .onMove { source, destination in Task { await model.move(fromOffsets: source, toOffset: destination) } }
        }
        .navigationTitle("Recurring Todos")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .sheet(isPresented: $isAdding) { AddTodoView(startsRepeating: true) }
        .onAppear(perform: model.reload)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button("Add", systemImage: "plus") { isAdding = true }
                .accessibilityIdentifier("manageAddButton")
        }
        ToolbarItem(placement: .primaryAction) {
            EditButton()
        }
    }
}

private struct TemplateRowView: View {
    let template: RecurringTemplate
    let today: CalendarDay

    var body: some View {
        VStack(alignment: .leading) {
            Text(template.title)
            Text(scheduleLabel(for: template.recurrenceRule))
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("templateSchedule.\(template.title)")
            Text(statusText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("templateStatus.\(template.title)")
        }
    }

    private var statusText: String {
        switch template.status(today: today) {
        case let .active(next): "Next: \(next.displayText())"
        case .paused: "Paused"
        case let .startsOn(start): "Starts \(start.displayText())"
        }
    }
}

private struct TemplateEditorScreen: View {
    @Environment(RecurringTemplatesModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let templateID: UUID

    var body: some View {
        Form { TemplateEditorSection(templateID: templateID) }
            .navigationTitle("Recurring Todo")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: isRemoved) { if isRemoved { dismiss() } }
    }

    private var isRemoved: Bool {
        model.template(id: templateID) == nil
    }
}
