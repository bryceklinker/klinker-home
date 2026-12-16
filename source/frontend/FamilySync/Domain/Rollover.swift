import Foundation

func dueInstance(for template: RecurringTemplate, today: CalendarDay, stamp: EditStamp) -> TodoItem? {
    guard template.isActive, !template.isDeleted,
          let period = currentPeriod(anchor: template.anchorDate, rule: template.recurrenceRule, today: today)
    else { return nil }
    return TodoItem(
        id: TodoItem.instanceID(templateId: template.id, periodIdentifier: period.start.identifier),
        title: template.title,
        kind: .recurring,
        recurringTemplateId: template.id,
        periodIdentifier: period.start.identifier,
        periodEnd: period.end,
        isCompleted: false,
        isDeleted: false,
        createdAt: stamp.now,
        updatedAt: stamp.now,
        updatedByPeerId: stamp.peerId
    )
}
