import SwiftUI

struct TodoRowView: View {
    @Environment(TodoListModel.self) private var model
    let item: TodoItem

    var body: some View {
        HStack {
            Button { Task { await model.setCompleted(item.id, to: !item.isCompleted) } } label: {
                Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(item.title)
            .accessibilityValue(item.isCompleted ? "Done" : "Not done")
            .accessibilityIdentifier("toggle.\(item.title)")
            NavigationLink(value: item.id) {
                VStack(alignment: .leading) {
                    Text(item.title)
                        .strikethrough(item.isCompleted)
                        .foregroundStyle(item.isCompleted ? .secondary : .primary)
                    Text(caption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("schedule.\(item.title)")
                }
            }
            .accessibilityIdentifier("row.\(item.title)")
        }
    }

    private var caption: String {
        guard item.kind == .recurring else { return scheduleLabel(for: nil) }
        let template = item.recurringTemplateId.flatMap { model.templatesByID[$0] }
        return template.map { scheduleLabel(for: $0.recurrenceRule) } ?? "Recurring"
    }
}
