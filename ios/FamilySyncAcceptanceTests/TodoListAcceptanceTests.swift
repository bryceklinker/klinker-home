import XCTest

final class TodoListAcceptanceTests: AcceptanceTestCase {
    func testAddCompleteAndDeleteTodos() {
        waitFor("emptyState")

        addOneOff("Pick up dry cleaning")
        XCTAssertEqual(schedule("Pick up dry cleaning").label, "One-off")
        addRecurring("Take out the trash")
        XCTAssertEqual(schedule("Take out the trash").label, "Weekly")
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
}
