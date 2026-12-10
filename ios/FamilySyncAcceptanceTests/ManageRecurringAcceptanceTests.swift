import XCTest

final class ManageRecurringAcceptanceTests: AcceptanceTestCase {
    func testManagingTheRecurringSet() {
        addRecurring("Take out the trash")
        addRecurring("Water the plants", unit: "Week", interval: 2)
        XCTAssertEqual(schedule("Take out the trash").label, "Weekly")
        XCTAssertEqual(schedule("Water the plants").label, "Every 2 weeks")

        openManage()
        assertAbove("Take out the trash", "Water the plants")
        moveAbove("Water the plants", "Take out the trash")
        assertAbove("Water the plants", "Take out the trash")

        relaunch()
        openManage()
        assertAbove("Water the plants", "Take out the trash")

        pause("Water the plants")
        XCTAssertEqual(templateStatus("Water the plants").label, "Paused")

        remove("Take out the trash")
        templateRow("Water the plants")
        assertGone("templateRow.Take out the trash")
        goBack()
        row("Take out the trash")
    }

    private func assertAbove(_ upper: String, _ lower: String, line: UInt = #line) {
        XCTAssertLessThan(
            templateRow(upper).frame.minY,
            templateRow(lower).frame.minY,
            "'\(upper)' is not above '\(lower)'",
            line: line
        )
    }

    private func moveAbove(_ moving: String, _ target: String) {
        app.navigationBars.buttons["Edit"].tap()
        let centre = CGVector(dx: 0.5, dy: 0.5)
        let topEdge = CGVector(dx: 0.5, dy: 0)
        reorderHandle(moving).coordinate(withNormalizedOffset: centre).press(
            forDuration: 0.5,
            thenDragTo: reorderHandle(target).coordinate(withNormalizedOffset: topEdge)
        )
        app.navigationBars.buttons["Done"].tap()
    }

    private func reorderHandle(_ title: String) -> XCUIElement {
        let cell = app.cells.containing(.any, identifier: "templateRow.\(title)").firstMatch
        let handle = cell.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Reorder'")).firstMatch
        XCTAssertTrue(handle.waitForExistence(timeout: Self.timeout), "no reorder handle for '\(title)'")
        return handle
    }

    private func pause(_ title: String) {
        templateRow(title).tap()
        flip("pauseToggle")
        goBack()
    }

    private func remove(_ title: String) {
        templateRow(title).tap()
        waitFor("removeTemplateButton").tap()
        let confirm = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH[c] 'Remove' AND identifier != 'removeTemplateButton'")
        ).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: Self.timeout), "no confirmation to remove '\(title)'")
        confirm.tap()
        if !element("removeTemplateButton").waitForNonExistence(timeout: 2) { goBack() }
    }
}
