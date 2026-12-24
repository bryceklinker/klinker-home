import XCTest

extension AcceptanceTestCase {
    static let timeout: TimeInterval = 10

    func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    @discardableResult
    func waitFor(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let found = element(identifier)
        XCTAssertTrue(
            found.exists || found.waitForExistence(timeout: Self.timeout),
            "'\(identifier)' never appeared",
            file: file,
            line: line
        )
        return found
    }

    func assertGone(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        let shown = element(identifier)
        XCTAssertTrue(
            !shown.exists || shown.waitForNonExistence(timeout: Self.timeout),
            "'\(identifier)' is still showing",
            file: file,
            line: line
        )
    }

    @discardableResult
    func row(_ title: String) -> XCUIElement {
        waitFor("row.\(title)")
    }

    func toggle(_ title: String) -> XCUIElement {
        waitFor("toggle.\(title)")
    }

    func schedule(_ title: String) -> XCUIElement {
        waitFor("schedule.\(title)")
    }

    @discardableResult
    func templateRow(_ title: String) -> XCUIElement {
        waitFor("templateRow.\(title)")
    }

    func templateStatus(_ title: String) -> XCUIElement {
        waitFor("templateStatus.\(title)")
    }

    func templateSchedule(_ title: String) -> XCUIElement {
        waitFor("templateSchedule.\(title)")
    }

    func addOneOff(_ title: String) {
        waitFor("addTodoButton").tap()
        enterTitle(title)
        waitFor("addButton").tap()
        row(title)
    }

    func addRecurring(_ title: String, unit: String = "Week", interval: Int = 1) {
        waitFor("addTodoButton").tap()
        enterTitle(title)
        waitFor("schedulePicker").buttons["Repeats"].tap()
        fillRepeat(unit: unit, interval: interval)
        waitFor("addButton").tap()
        row(title)
    }

    func fillRepeat(unit: String = "Week", interval: Int = 1, startingInDays: Int = 0) {
        if unit != "Week" { choose(unit, in: waitFor("unitPicker")) }
        for _ in 1 ..< max(interval, 1) {
            increment("intervalStepper")
        }
        if startingInDays > 0 { pickStart(daysFromToday: startingInDays) }
    }

    func increment(_ stepper: String) {
        waitFor(stepper).buttons.matching(NSPredicate(format: "label ENDSWITH[c] 'Increment'")).firstMatch.tap()
    }

    func decrement(_ stepper: String) {
        waitFor(stepper).buttons.matching(NSPredicate(format: "label ENDSWITH[c] 'Decrement'")).firstMatch.tap()
    }

    /// The text the app shows for the local calendar day `value` `component`s from today.
    /// The app stores days as UTC-midnight dates and formats them in UTC, so this does too.
    func dayText(_ component: Calendar.Component = .day, _ value: Int = 0) -> String {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let today = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        guard let day = utc.date(from: today).flatMap({ utc.date(byAdding: component, value: value, to: $0) }) else {
            XCTFail("no date \(value) \(component) from today")
            return ""
        }
        return day.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: .gmt))
    }

    func openManage() {
        waitFor("manageRecurringButton").tap()
    }

    func goBack() {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    func replaceText(in identifier: String, with text: String) {
        let field = waitFor(identifier)
        field.tap()
        let current = field.value as? String ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
        field.typeText(text)
    }

    func flip(_ identifier: String) {
        waitFor(identifier).coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
    }

    func enterTitle(_ title: String) {
        let field = waitFor("titleField")
        field.tap()
        field.typeText(title)
    }

    private func pickStart(daysFromToday days: Int) {
        let start = Calendar.current.date(byAdding: .day, value: days, to: Date()) ?? Date()
        waitFor("startDatePicker").coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        if !Calendar.current.isDate(start, equalTo: Date(), toGranularity: .month) {
            app.buttons["Next Month"].tap()
        }
        let dayLabel = start.formatted(.dateTime.weekday(.wide).month(.wide).day())
        let dayButton = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", dayLabel)).firstMatch
        XCTAssertTrue(dayButton.waitForExistence(timeout: Self.timeout), "no calendar day '\(dayLabel)'")
        dayButton.tap()
        app.navigationBars["New Todo"].tap()
    }

    private func choose(_ option: String, in picker: XCUIElement) {
        let segment = picker.buttons[option]
        guard !segment.exists else { return segment.tap() }
        picker.tap()
        app.buttons.matching(NSPredicate(format: "label == %@", option)).firstMatch.tap()
    }
}
