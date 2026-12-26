import XCTest

final class SignInAcceptanceTests: AcceptanceTestCase {
    private static let rejectedMessage = "Family Sync couldn't sign you in."
    private static let shortTTLSeconds = 3

    override var startsSignedIn: Bool {
        false
    }

    func testWithoutASessionTheSignInScreenHidesTheList() {
        app.launch()
        waitFor("signInScreen")
        waitFor("signInButton")
        assertGone("addTodoButton")
        assertGone("emptyState")
    }

    func testAnApprovedPersonSeesTheList() throws {
        try signIn(as: .approved)
        waitFor("emptyState")
        waitFor("addTodoButton")
        assertGone("signInScreen")
    }

    func testAStrangerIsTurnedAwayWithoutAReason() throws {
        try signIn(as: .stranger)
        XCTAssertEqual(waitFor("signInMessage").label, Self.rejectedMessage)
        waitFor("signInScreen")
        assertGone("addTodoButton")
        assertGone("emptyState")
    }

    func testASignedInPersonStaysSignedInAcrossARelaunch() throws {
        try signIn(as: .approved)
        waitFor("addTodoButton")
        relaunch()
        waitFor("addTodoButton")
        assertGone("signInScreen")
    }

    func testReturningAfterTheTokenExpiresAsksToVerifyBeforeShowingTheList() throws {
        try signIn(as: .approved, ttlSeconds: Self.shortTTLSeconds)
        waitFor("addTodoButton")
        waitUntilTokenExpires(ttlSeconds: Self.shortTTLSeconds)
        XCUIDevice.shared.press(.home)
        app.activate()
        waitFor("verifyScreen")
        assertGone("addTodoButton")
        assertGone("privacyCover")
        waitFor("signInButton").tap()
        waitFor("addTodoButton")
        assertGone("verifyScreen")
    }

    func testAnExpiredTokenLeavesTheListUpAndReverifiesBeforeAChange() throws {
        try signIn(as: .approved, ttlSeconds: Self.shortTTLSeconds)
        waitFor("emptyState")
        try assertTestSignIns(1, "the first sign-in didn't reach the API")
        waitUntilTokenExpires(ttlSeconds: Self.shortTTLSeconds)
        XCTAssertTrue(element("emptyState").exists, "the list was taken away when the token expired")
        XCTAssertFalse(element("verifyScreen").exists, "the verify screen interrupted an open list")
        try assertTestSignIns(1, "the app re-verified while the list sat idle")
        addOneOff("Buy milk")
        assertGone("emptyState")
        try assertTestSignIns(2, "the change was made without re-verifying")
    }

    func testLeavingTheAppCoversTheListUntilItComesBack() throws {
        try signIn(as: .approved)
        waitFor("addTodoButton")
        XCUIDevice.shared.press(.home)
        waitFor("privacyCover")
        app.activate()
        assertGone("privacyCover")
        waitFor("addTodoButton")
    }

    func testAnEditAfterTheTokenExpiresIsSavedAfterReverifying() throws {
        try signIn(as: .approved, ttlSeconds: Self.shortTTLSeconds)
        addOneOff("Call plumber")
        waitUntilTokenExpires(ttlSeconds: Self.shortTTLSeconds)
        let signIns = try testSignInCount()
        row("Call plumber").tap()
        replaceText(in: "detailTitleField", with: "Call the plumber")
        goBack()
        row("Call the plumber")
        try assertTestSignIns(signIns + 1, "the edit was saved without re-verifying")
    }

    func testAnEditLeftOpenWhenTheAppReturnsExpiredIsDropped() throws {
        try signIn(as: .approved, ttlSeconds: Self.shortTTLSeconds)
        addOneOff("Call plumber")
        row("Call plumber").tap()
        replaceText(in: "detailTitleField", with: "Call the plumber")
        waitUntilTokenExpires(ttlSeconds: Self.shortTTLSeconds)
        XCUIDevice.shared.press(.home)
        app.activate()
        waitFor("verifyScreen")
        waitFor("signInButton").tap()
        row("Call plumber")
        assertGone("row.Call the plumber")
    }
}
