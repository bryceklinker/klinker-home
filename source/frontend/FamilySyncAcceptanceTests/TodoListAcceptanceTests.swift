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
        row("Pick up dry cleaning")
        assertGone("emptyState")

        assertTogglingFlipsDoneBackAndForth("Take out the trash")

        let oneOffDelete = deleteButtonAfterSwipingLeft("Pick up dry cleaning")
        XCTAssertTrue(oneOffDelete.waitForExistence(timeout: Self.timeout), "swiping a one-off revealed no Delete")
        oneOffDelete.tap()
        assertGone("row.Pick up dry cleaning")
        let recurringDelete = deleteButtonAfterSwipingLeft("Take out the trash")
        XCTAssertFalse(recurringDelete.waitForExistence(timeout: 2), "a recurring todo offers swipe-to-delete")

        relaunch()
        XCTAssertEqual(toggle("Take out the trash").value as? String, "Done")
        assertGone("row.Pick up dry cleaning")
    }

    private func assertTogglingFlipsDoneBackAndForth(_ title: String) {
        for expected in ["Done", "Not done", "Done"] {
            toggle(title).tap()
            XCTAssertEqual(toggle(title).value as? String, expected)
        }
    }

    private func deleteButtonAfterSwipingLeft(_ title: String) -> XCUIElement {
        row(title).swipeLeft()
        return app.collectionViews.containing(.any, identifier: "row.\(title)").buttons["Delete"].firstMatch
    }

    private func assertIntervalStepperStartsAtItsMinimumOfOne() {
        waitFor("addTodoButton").tap()
        waitFor("schedulePicker").buttons["Repeats"].tap()
        let stepper = waitFor("intervalStepper")
        XCTAssertEqual(stepper.label, "Weekly")
        decrement("intervalStepper")
        XCTAssertEqual(stepper.value as? String, "1", "interval went below 1")
        app.buttons["Cancel"].tap()
    }
}
