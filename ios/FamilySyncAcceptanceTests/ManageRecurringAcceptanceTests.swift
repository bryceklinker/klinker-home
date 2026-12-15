import XCTest

final class ManageRecurringAcceptanceTests: AcceptanceTestCase {
    func testManagingTheRecurringSet() {
        addRecurring("Take out the trash")
        addRecurring("Water the plants", unit: "Week", interval: 2)
        XCTAssertEqual(schedule("Take out the trash").label, "Weekly")
        XCTAssertEqual(schedule("Water the plants").label, "Every 2 weeks")
        reorderAcrossRelaunch()
        pauseAndResume("Water the plants")
        renameAndRescheduleFromManage()
        removeFromManage()
    }

    func testAddingFromManageWithAFutureStart() {
        openManage()
        waitFor("manageAddButton").tap()
        enterTitle("Renew passport")
        fillRepeat(unit: "Month", startingInDays: 3)
        waitFor("addButton").tap()
        XCTAssertEqual(templateStatus("Renew passport").label, "Starts \(dayText(.day, 3))")
        XCTAssertEqual(templateSchedule("Renew passport").label, "Monthly")

        waitFor("manageAddButton").tap()
        enterTitle("Pay rent")
        fillRepeat(unit: "Month")
        waitFor("addButton").tap()
        XCTAssertEqual(templateStatus("Pay rent").label, "Next: \(dayText(.month, 1))")

        goBack()
        XCTAssertEqual(schedule("Pay rent").label, "Monthly")
        assertGone("row.Renew passport")
    }

    private func reorderAcrossRelaunch() {
        openManage()
        XCTAssertEqual(templateStatus("Take out the trash").label, "Next: \(dayText(.day, 7))")
        assertAbove("Take out the trash", "Water the plants")
        moveAbove("Water the plants", "Take out the trash")
        assertAbove("Water the plants", "Take out the trash")

        relaunch()
        openManage()
        assertAbove("Water the plants", "Take out the trash")
    }

    private func pauseAndResume(_ title: String) {
        flipPause(title)
        XCTAssertEqual(templateStatus(title).label, "Paused")
        flipPause(title)
        XCTAssertEqual(templateStatus(title).label, "Next: \(dayText(.day, 14))")
    }

    private func renameAndRescheduleFromManage() {
        templateRow("Take out the trash").tap()
        replaceText(in: "templateTitleField", with: "Take out the bins")
        increment("templateIntervalStepper")
        goBack()
        XCTAssertEqual(templateStatus("Take out the bins").label, "Next: \(dayText(.day, 7))")
        goBack()
        XCTAssertEqual(schedule("Take out the trash").label, "Every 2 weeks")
    }

    private func removeFromManage() {
        openManage()
        remove("Take out the bins")
        templateRow("Water the plants")
        assertGone("templateRow.Take out the bins")
        goBack()
        row("Take out the trash").tap()
        XCTAssertEqual(waitFor("nextOccurrence").label, "Removed")
        assertGone("templateTitleField")
        flip("doneToggle")
        goBack()
        XCTAssertEqual(toggle("Take out the trash").value as? String, "Done")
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

    private func flipPause(_ title: String) {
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
        assertGone("removeTemplateButton")
    }
}
