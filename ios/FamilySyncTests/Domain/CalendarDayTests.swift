@testable import FamilySync
import Foundation
import Testing

private func instant(_ iso8601: String) throws -> Date {
    try #require(ISO8601DateFormatter().date(from: iso8601))
}

private func zone(_ identifier: String) throws -> TimeZone {
    try #require(TimeZone(identifier: identifier))
}

@Test func givenSingleDigitMonthAndDay_whenIdentified_thenIdentifierIsZeroPadded() {
    #expect(day(2026, 3, 7).identifier == "2026-03-07")
}

@Test func givenCalendarDay_whenStored_thenDateIsUTCMidnight() throws {
    #expect(try day(2026, 12, 17).date == instant("2026-12-17T00:00:00Z"))
}

@Test func givenStoredDateWithTimeOfDay_whenNormalized_thenDayIsItsUTCDate() throws {
    #expect(try CalendarDay(storedDate: instant("2026-12-17T23:59:59Z")) == day(2026, 12, 17))
}

// 2026-02-28T13:30Z is Mar 1 00:30 in Sydney (AEDT)
@Test func givenInstantJustAfterMidnightInSydney_whenLocalDay_thenDayIsSydneyDate() throws {
    let today = try CalendarDay(containing: instant("2026-02-28T13:30:00Z"), in: zone("Australia/Sydney"))
    #expect(today == day(2026, 3, 1))
}

// 2026-03-01T03:00Z is Feb 28 21:00 in Chicago
@Test func givenEveningInstantInChicago_whenLocalDay_thenDayIsChicagoDate() throws {
    let today = try CalendarDay(containing: instant("2026-03-01T03:00:00Z"), in: zone("America/Chicago"))
    #expect(today == day(2026, 2, 28))
}

@Test func givenIdentifier_whenParsed_thenRoundTrips() throws {
    #expect(CalendarDay(identifier: "2026-03-07") == day(2026, 3, 7))
    #expect(try #require(CalendarDay(identifier: "2026-03-07")).identifier == "2026-03-07")
}

@Test(arguments: ["bad", "2026-02-30", "2026-3-7x", ""])
func givenMalformedIdentifier_whenParsed_thenNil(identifier: String) {
    #expect(CalendarDay(identifier: identifier) == nil)
}

@Test func givenUSLocale_whenDisplayed_thenShowsItsOwnDateInUSStyle() {
    #expect(day(2026, 12, 10).displayText(locale: Locale(identifier: "en_US")) == "Dec 10, 2026")
}

@Test func givenBritishLocale_whenDisplayed_thenShowsItsOwnDateInBritishStyle() {
    #expect(day(2026, 12, 10).displayText(locale: Locale(identifier: "en_GB")) == "10 Dec 2026")
}
