@testable import FamilySync
import SwiftUI
import Testing

private func cover(after phases: [ScenePhase]) -> PrivacyCover {
    phases.reduce(PrivacyCover.lifted) { $0.moved(to: $1) }
}

@Test func givenActiveApp_whenBackgrounded_thenCoveredWithoutCheckingSession() {
    #expect(cover(after: [.active, .inactive, .background]) == PrivacyCover(isCovered: true, shouldCheckSession: false))
}

@Test func givenBackgroundedApp_whenInactiveOnTheWayBack_thenStillCovered() {
    #expect(cover(after: [.background, .inactive]) == PrivacyCover(isCovered: true, shouldCheckSession: false))
}

@Test func givenBackgroundedApp_whenActiveAgain_thenSessionCheckedAndCoverLifted() {
    #expect(cover(after: [.background, .inactive, .active]) == PrivacyCover(isCovered: false, shouldCheckSession: true))
}

@Test func givenReturnHandled_whenActiveAgainWithoutBackground_thenNoSecondCheck() {
    #expect(cover(after: [.background, .active, .inactive, .active]) == .lifted)
}

@Test func givenActiveApp_whenOnlyInactiveAndBack_thenNeverCoveredAndNoCheck() {
    let phases: [ScenePhase] = [.active, .inactive, .active]
    let covers = phases.indices.map { cover(after: Array(phases[...$0])) }
    #expect(covers == [.lifted, .lifted, .lifted])
}
