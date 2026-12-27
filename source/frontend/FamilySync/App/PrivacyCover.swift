import SwiftUI

/// Only a return from the background re-gates, because the Apple sheet and Face ID also make the app inactive.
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
