@testable import FamilySync
import Testing

@Test func givenSignedInAndTitleEdited_whenCommitDecided_thenCommits() {
    #expect(shouldCommitTitle("Laundry", over: "Dry cleaning", auth: .signedIn))
}

@Test func givenSignedInAndTitleUnchanged_whenCommitDecided_thenSkips() {
    #expect(!shouldCommitTitle("Dry cleaning", over: "Dry cleaning", auth: .signedIn))
}

@Test(arguments: [AuthState.needsVerification(message: nil), .signedOut(message: nil)])
func givenGateSwappedTheListOut_whenEditedTitleDisappears_thenSkipsWithoutVerifying(auth: AuthState) {
    #expect(!shouldCommitTitle("Laundry", over: "Dry cleaning", auth: auth))
}
