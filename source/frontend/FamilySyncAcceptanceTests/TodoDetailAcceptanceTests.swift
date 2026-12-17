import XCTest

final class TodoDetailAcceptanceTests: AcceptanceTestCase {
    func testEditingFromDetail() {
        editOneOffs()
        editRecurring()
        relaunch()
        assertRecurringEditsKept()
    }

    private func editOneOffs() {
        addOneOff("Call plumber")
        row("Call plumber").tap()
        replaceText(in: "detailTitleField", with: "Call the plumber\n")
        relaunch()
        row("Call the plumber").tap()
        replaceText(in: "detailTitleField", with: "Call a plumber")
        goBack()
        row("Call a plumber")

        addOneOff("File old receipts")
        row("File old receipts").tap()
        waitFor("deleteButton").tap()
        row("Call a plumber")
        assertGone("row.File old receipts")
    }

    private func editRecurring() {
        addRecurring("Water the plants")
        row("Water the plants").tap()
        waitFor("changesApplyFootnote")
        XCTAssertEqual(waitFor("nextOccurrence").label, dayText(.day, 7))
        replaceText(in: "templateTitleField", with: "Water the garden\n")
        increment("templateIntervalStepper")
        XCTAssertEqual(waitFor("detailSchedule").label, "Schedule, Every 2 weeks")
        goBack()
        XCTAssertEqual(schedule("Water the plants").label, "Every 2 weeks")
        assertGone("row.Water the garden")
    }

    private func assertRecurringEditsKept() {
        row("Call a plumber")
        assertGone("row.File old receipts")
        row("Water the plants").tap()
        XCTAssertEqual(waitFor("templateTitleField").value as? String, "Water the garden")
        flip("doneToggle")
        goBack()
        XCTAssertEqual(toggle("Water the plants").value as? String, "Done")
        openManage()
        templateRow("Water the garden")
    }
}
