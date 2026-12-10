import XCTest

final class TodoDetailAcceptanceTests: AcceptanceTestCase {
    func testEditingFromDetail() {
        addOneOff("Call plumber")
        row("Call plumber").tap()
        replaceText(in: "detailTitleField", with: "Call the plumber")
        goBack()
        row("Call the plumber")

        addRecurring("Water the plants")
        row("Water the plants").tap()
        waitFor("changesApplyFootnote")
        XCTAssertFalse(waitFor("nextOccurrence").label.isEmpty, "nextOccurrence has no label")
        replaceText(in: "templateTitleField", with: "Water the garden\n")
        goBack()
        row("Water the plants")
        assertGone("row.Water the garden")

        row("Water the plants").tap()
        flip("doneToggle")
        goBack()
        XCTAssertEqual(toggle("Water the plants").value as? String, "Done")
    }
}
