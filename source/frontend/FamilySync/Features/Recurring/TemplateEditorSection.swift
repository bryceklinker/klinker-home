import SwiftUI

struct TemplateEditorSection: View {
    @Environment(RecurringTemplatesModel.self) private var model
    @Environment(AuthModel.self) private var auth
    @State private var title = ""
    @State private var isConfirmingRemoval = false
    let templateID: UUID

    var body: some View {
        if let template = model.template(id: templateID) {
            editors(template)
            status(template)
        }
    }

    private func editors(_ template: RecurringTemplate) -> some View {
        Section {
            TextField("Title", text: $title)
                .onSubmit(commitTitle)
                .onDisappear(perform: commitTitle)
                .onChange(of: template.title, initial: true) { title = template.title }
                .accessibilityIdentifier("templateTitleField")
            Picker("Repeats every", selection: unitBinding(template.recurrenceRule)) {
                ForEach(RecurrenceUnit.allCases, id: \.self) { Text($0.rawValue.capitalized) }
            }
            Stepper(
                scheduleLabel(for: template.recurrenceRule),
                value: intervalBinding(template.recurrenceRule),
                in: 1 ... 99
            )
            .accessibilityIdentifier("templateIntervalStepper")
        } footer: {
            Text("Changes apply starting next period.")
                .accessibilityIdentifier("changesApplyFootnote")
        }
    }

    private func status(_ template: RecurringTemplate) -> some View {
        Section {
            NextOccurrenceRow(text: nextOccurrenceText(template))
            Toggle("Paused", isOn: Binding(get: { !template.isActive }, set: setPaused))
                .accessibilityIdentifier("pauseToggle")
            Button("Remove from recurring set", role: .destructive) { isConfirmingRemoval = true }
                .accessibilityIdentifier("removeTemplateButton")
                .confirmationDialog("Remove from recurring set?", isPresented: $isConfirmingRemoval) {
                    Button("Remove", role: .destructive) { Task { await model.remove(templateID) } }
                } message: {
                    Text("This period's todo stays until its period ends.")
                }
        }
    }

    private func nextOccurrenceText(_ template: RecurringTemplate) -> String {
        template.nextOccurrence(today: model.today)?.displayText() ?? "Paused"
    }

    private func unitBinding(_ rule: RecurrenceRule) -> Binding<RecurrenceUnit> {
        Binding(get: { rule.unit }, set: { changeRule(unit: $0, interval: rule.interval) })
    }

    private func intervalBinding(_ rule: RecurrenceRule) -> Binding<Int> {
        Binding(get: { rule.interval }, set: { changeRule(unit: rule.unit, interval: $0) })
    }

    private func setPaused(_ isPaused: Bool) {
        Task { await model.setPaused(templateID, isPaused) }
    }

    private func changeRule(unit: RecurrenceUnit, interval: Int) {
        Task { await model.changeRule(templateID, to: RecurrenceRule(unit: unit, interval: interval)) }
    }

    private func commitTitle() {
        guard let current = model.template(id: templateID),
              shouldCommitTitle(title, over: current.title, auth: auth.state) else { return }
        Task { if await !model.rename(templateID, to: title) { title = current.title } }
    }
}

struct NextOccurrenceRow: View {
    let text: String

    var body: some View {
        HStack {
            Text("Next occurrence")
            Spacer()
            Text(text)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("nextOccurrence")
        }
    }
}
