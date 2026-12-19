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
        let created = waitFor("createdDate").label
        let createdToday = "Created, \(Date().formatted(date: .numeric, time: .omitted))"
        XCTAssertTrue(created.hasPrefix(createdToday), "'\(created)' doesn't start with '\(createdToday)'")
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
        assertAddSheetStartDateIsADatePicker()
        addRecurring("Water the plants")
        row("Water the plants").tap()
        XCTAssertEqual(waitFor("changesApplyFootnote").label, "Changes apply starting next period.")
        XCTAssertEqual(waitFor("periodRange").label, "This period, \(dayText()) – \(dayText(.day, 6))")
        XCTAssertFalse(app.datePickers.firstMatch.exists, "start date is editable after creation")
        XCTAssertEqual(waitFor("nextOccurrence").label, dayText(.day, 7))
        replaceText(in: "templateTitleField", with: "Water the garden\n")
        decrement("templateIntervalStepper")
        XCTAssertEqual(waitFor("templateIntervalStepper").value as? String, "1", "interval went below 1")
        increment("templateIntervalStepper")
        XCTAssertEqual(waitFor("detailSchedule").label, "Schedule, Every 2 weeks")
        goBack()
        XCTAssertEqual(schedule("Water the plants").label, "Every 2 weeks")
        assertGone("row.Water the garden")
    }

    private func assertAddSheetStartDateIsADatePicker() {
        waitFor("addTodoButton").tap()
        waitFor("schedulePicker").buttons["Repeats"].tap()
        let startPicker = app.datePickers["startDatePicker"]
        XCTAssertTrue(startPicker.waitForExistence(timeout: Self.timeout), "start date isn't a date picker")
        app.buttons["Cancel"].tap()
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
