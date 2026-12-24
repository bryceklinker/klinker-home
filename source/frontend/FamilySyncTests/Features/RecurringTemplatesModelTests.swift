@testable import FamilySync
import Foundation
import Observation
import Synchronization
import Testing
import UIKit

private let today = day(2026, 12, 10)

@MainActor
@Test func givenTwoRecurringAdded_whenTemplatesListed_thenOrderedByCreation() async throws {
    let templates = try RecurringTemplatesModel(context: makeContext())
    _ = await templates.addRecurring(title: "First", rule: .weekly, start: today)
    _ = await templates.addRecurring(title: "Second", rule: .weekly, start: today)
    #expect(templates.templates.map(\.title) == ["First", "Second"])
    #expect(templates.templates.map(\.order) == [0, 1])
    #expect(templates.templates.map(\.isActive) == [true, true])
}

@MainActor
@Test func givenBlankTitle_whenAddRecurring_thenRejected() async throws {
    let templates = try RecurringTemplatesModel(context: makeContext())
    #expect(await !templates.addRecurring(title: " ", rule: .weekly, start: today))
    #expect(templates.templates.isEmpty)
}

@MainActor
@Test func givenFailingStore_whenAddRecurring_thenNotAddedAndErrorMessageSet() async throws {
    let templates = try RecurringTemplatesModel(context: makeContext(store: FailingStore()))
    #expect(await !templates.addRecurring(title: "Trash", rule: .weekly, start: today))
    #expect(templates.errorMessage != nil)
}

@MainActor
@Test func givenFailingStore_whenTemplateRenamed_thenNotRenamedAndErrorMessageSet() async throws {
    let templates = try RecurringTemplatesModel(context: makeContext(store: FailingStore()))
    #expect(await !templates.rename(UUID(), to: "Trash"))
    #expect(templates.errorMessage != nil)
}

@MainActor
@Test func givenNoSuchTemplate_whenRenamed_thenNotRenamed() async throws {
    let templates = try RecurringTemplatesModel(context: makeContext())
    #expect(await !templates.rename(UUID(), to: "Trash"))
}

@MainActor
private struct WeeklyPlants {
    let clock = FixedClock(now: Date(timeIntervalSince1970: 1_796_914_800))
    let list: TodoListModel
    let templates: RecurringTemplatesModel
    let templateID: UUID
    let instance: TodoItem

    init(rule: RecurrenceRule = .weekly, start: CalendarDay = today) async throws {
        let context = try makeContext(clock: clock)
        list = TodoListModel(context: context)
        templates = RecurringTemplatesModel(context: context)
        _ = await templates.addRecurring(title: "Water the plants", rule: rule, start: start)
        list.refresh()
        templateID = try #require(templates.templates.first).id
        instance = try #require(list.visible.first)
    }

    func advanceAndRefresh(days: Int) {
        clock.advance(days: days)
        list.refresh()
    }
}

@MainActor
@Test func givenContext_whenTodayRead_thenLocalDayOfTheClock() throws {
    #expect(try RecurringTemplatesModel(context: makeContext()).today == today)
}

@MainActor
@Test func givenWeeklyInstance_whenTemplateRenamed_thenCurrentKeepsTitleAndNextPeriodUsesNewTitle() async throws {
    let plants = try await WeeklyPlants()
    #expect(await plants.templates.rename(plants.templateID, to: " Water the garden "))
    plants.list.refresh()
    #expect(plants.list.visible.map(\.title) == ["Water the plants"])
    #expect(plants.templates.template(id: plants.templateID)?.title == "Water the garden")
    plants.advanceAndRefresh(days: 7)
    #expect(plants.list.visible.map(\.title) == ["Water the garden"])
}

@MainActor
@Test func givenTemplate_whenRenamedBlank_thenRejectedAndUnchanged() async throws {
    let plants = try await WeeklyPlants()
    #expect(await !plants.templates.rename(plants.templateID, to: "  "))
    #expect(plants.templates.template(id: plants.templateID)?.title == "Water the plants")
}

@MainActor
@Test func givenMonthlyMidPeriod_whenRuleChangedToYearly_thenCurrentInstanceKept() async throws {
    let plants = try await WeeklyPlants(rule: RecurrenceRule(unit: .month, interval: 1), start: day(2026, 12, 1))
    let yearly = RecurrenceRule(unit: .year, interval: 1)
    await plants.templates.changeRule(plants.templateID, to: yearly)
    plants.list.refresh()
    #expect(plants.list.visible == [plants.instance])
    #expect(plants.templates.template(id: plants.templateID)?.recurrenceRule == yearly)
    #expect(plants.templates.template(id: plants.templateID)?.updatedByPeerId == "peer-test")
}

@MainActor
@Test func givenMonthlyMidPeriod_whenRuleChangedToYearly_thenStoreHoldsNewRuleAndReanchoredDate() async throws {
    let store = try SwiftDataTodoStore.inMemory()
    let templates = try RecurringTemplatesModel(context: makeContext(store: store))
    let monthly = RecurrenceRule(unit: .month, interval: 1)
    _ = await templates.addRecurring(title: "Pay rent", rule: monthly, start: day(2026, 12, 1))
    let templateID = try #require(templates.templates.first).id
    await templates.changeRule(templateID, to: RecurrenceRule(unit: .year, interval: 2))
    let stored = try #require(store.templates().first)
    #expect(stored.recurrenceRule == RecurrenceRule(unit: .year, interval: 2))
    #expect(stored.anchorDate == day(2027, 1, 1))
    #expect(stored.updatedByPeerId == "peer-test")
}

@MainActor
@Test func givenWeeklyInstance_whenPaused_thenCurrentStaysAndNoFutureInstances() async throws {
    let plants = try await WeeklyPlants()
    await plants.templates.setPaused(plants.templateID, true)
    plants.list.refresh()
    #expect(plants.list.visible == [plants.instance])
    plants.advanceAndRefresh(days: 7)
    #expect(plants.list.visible.isEmpty)
}

@MainActor
@Test func givenPausedTemplate_whenResumed_thenRolloverRestored() async throws {
    let plants = try await WeeklyPlants()
    await plants.templates.setPaused(plants.templateID, true)
    plants.advanceAndRefresh(days: 7)
    #expect(plants.list.visible.isEmpty)
    await plants.templates.setPaused(plants.templateID, false)
    plants.list.refresh()
    #expect(plants.list.visible.map(\.title) == ["Water the plants"])
    #expect(plants.list.visible.map(\.id) != [plants.instance.id])
}

@MainActor
@Test func givenWeeklyInstance_whenTemplateRemoved_thenTemplateHiddenButInstanceStaysToggleable() async throws {
    let plants = try await WeeklyPlants()
    await plants.templates.remove(plants.templateID)
    #expect(plants.templates.templates.isEmpty)
    #expect(plants.templates.template(id: plants.templateID) == nil)
    plants.list.refresh()
    await plants.list.setCompleted(plants.instance.id, to: true)
    #expect(plants.list.visible.map(\.id) == [plants.instance.id])
    #expect(plants.list.visible.map(\.isCompleted) == [true])
}

@MainActor
@Test func givenThreeTemplates_whenLastMovedToTop_thenReorderedAndPersisted() async throws {
    let store = try SwiftDataTodoStore.inMemory()
    let templates = try RecurringTemplatesModel(context: makeContext(store: store))
    for title in ["A", "B", "C"] {
        _ = await templates.addRecurring(title: title, rule: .weekly, start: today)
    }
    await templates.move(fromOffsets: IndexSet(integer: 2), toOffset: 0)
    #expect(templates.templates.map(\.title) == ["C", "A", "B"])
    #expect(templates.templates.map(\.order) == [0, 1, 2])
    let reread = try RecurringTemplatesModel(context: makeContext(store: store))
    reread.reload()
    #expect(reread.templates.map(\.title) == ["C", "A", "B"])
}

@MainActor
@Test func givenThreeTemplates_whenLastMovedAboveMiddle_thenOnlyMovedTemplatesStamped() async throws {
    let clock = FixedClock(now: Date(timeIntervalSince1970: 1_796_914_800))
    let templates = try RecurringTemplatesModel(context: makeContext(clock: clock))
    for title in ["A", "B", "C"] {
        _ = await templates.addRecurring(title: title, rule: .weekly, start: today)
    }
    let created = clock.now
    clock.advance(days: 1)
    await templates.move(fromOffsets: IndexSet(integer: 2), toOffset: 1)
    #expect(templates.templates.map(\.title) == ["A", "C", "B"])
    #expect(templates.templates.map(\.updatedAt) == [created, clock.now, clock.now])
}

@MainActor
@Test func givenStoredTemplateWithUnknownUnit_whenReloaded_thenErrorMessageSet() throws {
    let record = RecurringTemplateRecord(sampleTemplate(anchor: today))
    record.unitRaw = "fortnight"
    let templates = try RecurringTemplatesModel(context: makeContext(store: storeHolding(record)))
    templates.reload()
    #expect(templates.errorMessage != nil)
}

// 2026-12-10T11:15Z is Dec 11 00:15 in Auckland (NZDT, UTC+13)
@MainActor
@Test func givenAucklandJustAfterMidnight_whenStartPicked_thenStartIsAucklandDate() throws {
    let templates = try RecurringTemplatesModel(context: makeContext(zone: "Pacific/Auckland"))
    let picked = try #require(ISO8601DateFormatter().date(from: "2026-12-10T11:15:00Z"))
    #expect(templates.startDay(picked: picked) == day(2026, 12, 11))
}

// 2026-12-11T07:45Z is Dec 10 23:45 in Los Angeles (PST, UTC-8)
@MainActor
@Test func givenLosAngelesJustBeforeMidnight_whenStartPicked_thenStartIsLosAngelesDate() throws {
    let templates = try RecurringTemplatesModel(context: makeContext(zone: "America/Los_Angeles"))
    let picked = try #require(ISO8601DateFormatter().date(from: "2026-12-11T07:45:00Z"))
    #expect(templates.startDay(picked: picked) == day(2026, 12, 10))
}

@MainActor
@Test func givenTodayObserved_whenSignificantTimeChangePostedNextDay_thenObserversNotifiedOfTheNewDay() throws {
    let clock = FixedClock(now: Date(timeIntervalSince1970: 1_796_914_800))
    let timeChanges = NotificationCenter()
    let templates = try RecurringTemplatesModel(context: makeContext(clock: clock), timeChanges: timeChanges)
    let isNotified = Mutex(false)
    withObservationTracking { _ = templates.today } onChange: { isNotified.withLock { $0 = true } }
    clock.advance(days: 1)
    timeChanges.post(name: UIApplication.significantTimeChangeNotification, object: nil)
    #expect(isNotified.withLock { $0 })
    #expect(templates.today == day(2026, 12, 11))
}

@MainActor
@Test(arguments: [true, false])
func givenTemplateByAnotherPeer_whenPausedOrRemoved_thenStoredTemplateStampedWithThisPeer(
    isPausing: Bool
) async throws {
    let clock = FixedClock(now: Date(timeIntervalSince1970: 1_796_914_800))
    let store = try SwiftDataTodoStore.inMemory()
    let created = sampleTemplate(anchor: today)
    try store.upsert(created)
    let templates = try RecurringTemplatesModel(context: makeContext(clock: clock, store: store))
    if isPausing { await templates.setPaused(created.id, true) } else { await templates.remove(created.id) }
    let stored = try #require(store.templates().first)
    #expect(isPausing ? !stored.isActive : stored.isDeleted)
    #expect(stored.updatedAt == clock.now)
    #expect(stored.updatedByPeerId == "peer-test")
}
