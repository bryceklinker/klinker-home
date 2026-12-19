import XCTest

final class AppStoreScreenshots: AcceptanceTestCase {
    func testCapturingTheAppStoreScreenshots() {
        seedAFamilyList()
        capture("01-todo-list")
        captureAddingARepeatingTodo()
        row("Water the plants").tap()
        waitFor("nextOccurrence")
        capture("03-recurring-detail")
        goBack()
        openManage()
        waitFor("templateRow.Pay the rent")
        capture("04-manage-recurring")
    }

    private func seedAFamilyList() {
        addRecurring("Take out the trash")
        addOneOff("Pick up the dry cleaning")
        toggle("Take out the trash").tap()
        toggle("Pick up the dry cleaning").tap()
        addOneOff("Book the dentist")
        addRecurring("Water the plants", interval: 2)
        addOneOff("Buy Grandma's birthday card")
        addRecurring("Pay the rent", unit: "Month")
        addOneOff("Sign the field trip form")
    }

    private func captureAddingARepeatingTodo() {
        waitFor("addTodoButton").tap()
        enterTitle("Walk the dog\n")
        waitFor("schedulePicker").buttons["Repeats"].tap()
        fillRepeat(unit: "Day")
        capture("02-add-repeating")
        app.buttons["Cancel"].tap()
    }

    private func capture(_ name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
