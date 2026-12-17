import XCTest

final class TodoListAcceptanceTests: AcceptanceTestCase {
    func testAddCompleteAndDeleteTodos() {
        waitFor("emptyState")
        XCTAssertEqual(app.staticTexts.matching(identifier: "emptyState").firstMatch.label, "No todos yet")

        addOneOff("Pick up dry cleaning")
        XCTAssertEqual(schedule("Pick up dry cleaning").label, "One-off")
        assertIntervalStepperStartsAtItsMinimumOfOne()
        addRecurring("Take out the trash")
        XCTAssertEqual(schedule("Take out the trash").label, "Weekly")
        assertNoSwipeToDelete("Take out the trash")
        row("Pick up dry cleaning")
        assertGone("emptyState")

        toggle("Take out the trash").tap()
        XCTAssertEqual(toggle("Take out the trash").value as? String, "Done")

        row("Pick up dry cleaning").swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        assertGone("row.Pick up dry cleaning")

        relaunch()
        XCTAssertEqual(toggle("Take out the trash").value as? String, "Done")
        assertGone("row.Pick up dry cleaning")
    }

    private func assertNoSwipeToDelete(_ title: String) {
        let cell = app.cells.containing(.any, identifier: "row.\(title)").firstMatch
        cell.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).press(
            forDuration: 0.05,
            thenDragTo: cell.coordinate(withNormalizedOffset: CGVector(dx: -0.5, dy: 0.5)),
            withVelocity: .fast,
            thenHoldForDuration: 0
        )
        XCTAssertFalse(app.buttons["Delete"].waitForExistence(timeout: 1), "'\(title)' offers swipe-to-delete")
        row(title)
    }

    private func assertIntervalStepperStartsAtItsMinimumOfOne() {
        waitFor("addTodoButton").tap()
        waitFor("schedulePicker").buttons["Repeats"].tap()
        let stepper = waitFor("intervalStepper")
        XCTAssertEqual(stepper.label, "Weekly")
        stepper.buttons.matching(NSPredicate(format: "label ENDSWITH[c] 'Decrement'")).firstMatch.tap()
        XCTAssertEqual(stepper.value as? String, "1", "interval went below 1")
        app.buttons["Cancel"].tap()
    }
}
