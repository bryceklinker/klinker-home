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

    func row(_ title: String) -> XCUIElement {
        waitFor("row.\(title)")
    }

    func toggle(_ title: String) -> XCUIElement {
        waitFor("toggle.\(title)")
    }

    func schedule(_ title: String) -> XCUIElement {
        waitFor("schedule.\(title)")
    }

    func templateRow(_ title: String) -> XCUIElement {
        waitFor("templateRow.\(title)")
    }

    func templateStatus(_ title: String) -> XCUIElement {
        waitFor("templateStatus.\(title)")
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
        if unit != "Week" { choose(unit, in: waitFor("unitPicker")) }
        let increment = waitFor("intervalStepper").buttons
            .matching(NSPredicate(format: "label ENDSWITH[c] 'Increment'")).firstMatch
        for _ in 1 ..< max(interval, 1) {
            increment.tap()
        }
        waitFor("startDatePicker")
        waitFor("addButton").tap()
        row(title)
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

    private func enterTitle(_ title: String) {
        let field = waitFor("titleField")
        field.tap()
        field.typeText(title)
    }

    private func choose(_ option: String, in picker: XCUIElement) {
        let segment = picker.buttons[option]
        guard !segment.exists else { return segment.tap() }
        picker.tap()
        app.buttons.matching(NSPredicate(format: "label == %@", option)).firstMatch.tap()
    }
}
