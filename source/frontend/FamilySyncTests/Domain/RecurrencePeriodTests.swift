@testable import FamilySync
import Testing

private let monthly = RecurrenceRule(unit: .month, interval: 1)

@Test func givenTodayBeforeAnchor_whenCurrentPeriod_thenNoPeriod() {
    #expect(currentPeriod(anchor: day(2026, 12, 20), rule: .weekly, today: day(2026, 12, 19)) == nil)
}

@Test func givenWeeklyOnAnchorDay_whenCurrentPeriod_thenPeriodStartsAtAnchor() {
    #expect(currentPeriod(anchor: day(2026, 12, 2), rule: .weekly, today: day(2026, 12, 2))
        == Period(start: day(2026, 12, 2), end: day(2026, 12, 9)))
}

@Test func givenWeeklyOnLastDayOfPeriod_whenCurrentPeriod_thenStillFirstPeriod() {
    #expect(currentPeriod(anchor: day(2026, 12, 2), rule: .weekly, today: day(2026, 12, 8))?.start
        == day(2026, 12, 2))
}

@Test func givenBiWeekly_whenCurrentPeriod_thenPeriodSpansTwoWeeks() {
    let rule = RecurrenceRule(unit: .week, interval: 2)
    #expect(currentPeriod(anchor: day(2026, 12, 2), rule: rule, today: day(2026, 12, 20))
        == Period(start: day(2026, 12, 16), end: day(2026, 12, 30)))
}

@Test func givenEveryThreeDays_whenTodayIsAPeriodStart_thenPeriodStartsToday() {
    let rule = RecurrenceRule(unit: .day, interval: 3)
    #expect(currentPeriod(anchor: day(2026, 12, 1), rule: rule, today: day(2026, 12, 7))?.start == day(2026, 12, 7))
}

@Test func givenMonthly_whenLastDayOfMonth_thenPeriodEndsOnSameDayNextMonth() {
    #expect(currentPeriod(anchor: day(2026, 3, 1), rule: monthly, today: day(2026, 3, 31))
        == Period(start: day(2026, 3, 1), end: day(2026, 4, 1)))
}

@Test(arguments: [
    (day(2027, 2, 27), day(2027, 1, 31), day(2027, 2, 28)),
    (day(2027, 2, 28), day(2027, 2, 28), day(2027, 3, 31)),
    (day(2027, 4, 15), day(2027, 3, 31), day(2027, 4, 30))
])
func givenMonthlyFromJan31_whenCurrentPeriod_thenStartsClampToMonthEnd(
    today: CalendarDay, start: CalendarDay, end: CalendarDay
) {
    #expect(currentPeriod(anchor: day(2027, 1, 31), rule: monthly, today: today)
        == Period(start: start, end: end))
}

@Test func givenYearlyFromLeapDay_whenNonLeapYear_thenPeriodStartsFeb28() {
    let rule = RecurrenceRule(unit: .year, interval: 1)
    #expect(currentPeriod(anchor: day(2028, 2, 29), rule: rule, today: day(2029, 3, 1))
        == Period(start: day(2029, 2, 28), end: day(2030, 2, 28)))
}
