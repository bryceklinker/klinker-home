import SwiftUI

struct AddTodoView: View {
    @Environment(TodoListModel.self) private var list
    @Environment(RecurringTemplatesModel.self) private var templates
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var repeats: Bool
    @State private var unit = RecurrenceUnit.week
    @State private var interval = 1
    @State private var start = Date()
    @State private var submission = Submission()

    init(startsRepeating: Bool = false) {
        _repeats = State(initialValue: startsRepeating)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $title)
                    .accessibilityIdentifier("titleField")
                Picker("Schedule", selection: $repeats) {
                    Text("One-off").tag(false)
                    Text("Repeats").tag(true)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("schedulePicker")
                if repeats { repeatControls }
            }
            .navigationTitle("New Todo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
        }
    }

    @ViewBuilder
    private var repeatControls: some View {
        Picker("Repeats every", selection: $unit) {
            ForEach(RecurrenceUnit.allCases, id: \.self) { Text($0.rawValue.capitalized) }
        }
        .accessibilityIdentifier("unitPicker")
        Stepper(scheduleLabel(for: rule), value: $interval, in: 1 ... 99)
            .accessibilityIdentifier("intervalStepper")
        DatePicker("Starts", selection: $start, displayedComponents: .date)
            .accessibilityIdentifier("startDatePicker")
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button("Add", action: add)
                .disabled(normalizedTitle(title) == nil || submission.isInFlight)
                .accessibilityIdentifier("addButton")
        }
    }

    private var rule: RecurrenceRule {
        RecurrenceRule(unit: unit, interval: interval)
    }

    private func add() {
        Task { if await submission.run(isAdded) { dismiss() } }
    }

    private func isAdded() async -> Bool {
        guard repeats else { return await list.addOneOff(title: title) }
        let isAdded = await templates.addRecurring(title: title, rule: rule, start: templates.startDay(picked: start))
        list.refresh()
        return isAdded
    }
}
