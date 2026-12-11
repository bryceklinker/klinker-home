import Foundation

func visibleTodos(_ items: [TodoItem], today: CalendarDay) -> [TodoItem] {
    items
        .filter { !$0.isDeleted && !hasPeriodEnded($0, today: today) }
        .sorted(by: listOrder)
}

private func hasPeriodEnded(_ item: TodoItem, today: CalendarDay) -> Bool {
    guard item.kind == .recurring, let periodEnd = item.periodEnd else { return false }
    return periodEnd <= today
}

private func listOrder(_ lhs: TodoItem, _ rhs: TodoItem) -> Bool {
    if lhs.isCompleted != rhs.isCompleted { return !lhs.isCompleted }
    if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
    return lhs.id.uuidString < rhs.id.uuidString
}
