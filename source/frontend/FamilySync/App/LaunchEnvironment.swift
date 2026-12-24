import Foundation

enum LaunchEnvironment {
    /// Why: launch-time overrides (store, server, Keychain service, test identity) exist for the
    /// UI suites alone, so Debug and Release builds ignore whatever environment they're given.
    static var current: [String: String] {
        #if UITEST_BUILD
            ProcessInfo.processInfo.environment
        #else
            [:]
        #endif
    }
}
