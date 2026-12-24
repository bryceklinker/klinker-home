import Foundation

enum LaunchEnvironment {
    static var current: [String: String] {
        overrides(in: ProcessInfo.processInfo.environment)
    }

    /// Why: launch-time overrides (store, server, Keychain service, test identity) exist for the
    /// UI suites alone, so Debug and Release builds ignore whatever environment they're given.
    static func overrides(in process: [String: String]) -> [String: String] {
        #if UITEST_BUILD
            process
        #else
            [:]
        #endif
    }
}
