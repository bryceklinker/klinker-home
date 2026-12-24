import SwiftUI

struct TodoDetailView: View {
    @Environment(TodoListModel.self) private var list
    @Environment(RecurringTemplatesModel.self) private var templates
    @Environment(AuthModel.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    let itemID: UUID

    var body: some View {
        Form {
            if let item {
                switch item.kind {
                case .adhoc: oneOff(item)
                case .recurring: recurring(item)
                }
            }
        }
        .navigationTitle("Details")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: appear)
        .onDisappear(perform: leave)
    }

    private var item: TodoItem? {
        list.visible.first { $0.id == itemID }
    }

    @ViewBuilder
    private func oneOff(_ item: TodoItem) -> some View {
        TextField("Title", text: $title)
            .onSubmit(commitTitle)
            .onDisappear(perform: commitTitle)
            .accessibilityIdentifier("detailTitleField")
        doneToggle(item)
        LabeledContent("Created", value: item.createdAt.formatted())
            .accessibilityIdentifier("createdDate")
        Button("Delete", role: .destructive) {
            Task { if await list.delete(itemID) { dismiss() } }
        }
        .accessibilityIdentifier("deleteButton")
    }

    @ViewBuilder
    private func recurring(_ item: TodoItem) -> some View {
        let template = item.recurringTemplateId.flatMap { list.templatesByID[$0] }
        let editable = item.recurringTemplateId.flatMap(templates.template(id:))
        let schedule = (editable ?? template).map { scheduleLabel(for: $0.recurrenceRule) } ?? "Recurring"
        Section {
            Text(item.title)
            doneToggle(item)
            LabeledContent("Schedule", value: schedule)
                .accessibilityIdentifier("detailSchedule")
            LabeledContent("This period", value: periodText(item))
                .accessibilityIdentifier("periodRange")
            if editable == nil {
                NextOccurrenceRow(text: "Removed")
            }
        }
        if let editable {
            TemplateEditorSection(templateID: editable.id)
        }
    }

    private func doneToggle(_ item: TodoItem) -> some View {
        Toggle("Done", isOn: Binding(get: { item.isCompleted }, set: setCompleted))
            .accessibilityIdentifier("doneToggle")
    }

    private func setCompleted(_ isCompleted: Bool) {
        Task { await list.setCompleted(itemID, to: isCompleted) }
    }

    private func periodText(_ item: TodoItem) -> String {
        guard let start = item.periodIdentifier.flatMap(CalendarDay.init(identifier:)), let end = item.periodEnd else {
            return ""
        }
        let lastDay = end.adding(RecurrenceRule(unit: .day, interval: 1), times: -1)
        return "\(start.displayText()) – \(lastDay.displayText())"
    }

    private func appear() {
        templates.reload()
        title = item?.title ?? ""
    }

    private func commitTitle() {
        guard let item, shouldCommitTitle(title, over: item.title, auth: auth.state) else { return }
        Task { if await !list.rename(itemID, to: title) { title = item.title } }
    }

    private func leave() {
        list.refresh()
    }
}
