import SwiftUI

/// Why: only a return from the background re-gates. The Apple sheet and Face ID make the app merely
/// inactive, and cancelling them must leave an open list up (9c). The cover goes up at .background so the
/// app-switcher snapshot holds no family data, and stays through .inactive so the list can't flash before
/// the session check that runs at .active.
struct PrivacyCover: Equatable {
    static let lifted = PrivacyCover(isCovered: false, shouldCheckSession: false)

    let isCovered: Bool
    let shouldCheckSession: Bool

    func moved(to phase: ScenePhase) -> PrivacyCover {
        switch phase {
        case .background: PrivacyCover(isCovered: true, shouldCheckSession: false)
        case .active: PrivacyCover(isCovered: false, shouldCheckSession: isCovered)
        default: PrivacyCover(isCovered: isCovered, shouldCheckSession: false)
        }
    }
}
