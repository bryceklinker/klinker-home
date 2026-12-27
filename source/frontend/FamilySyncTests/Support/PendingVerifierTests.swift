@testable import FamilySync
import Testing

@MainActor
@Test(.timeLimit(.minutes(1)))
func givenNothingVerifies_whenApprovingAfterOnePending_thenItRecordsAnIssueNotAHang() async {
    await withKnownIssue { await PendingVerifier().approve(afterPending: 1) }
}
