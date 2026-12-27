import Foundation

enum LaunchEnvironment {
    static var current: [String: String] {
        overrides(in: ProcessInfo.processInfo.environment)
    }

    static func overrides(in process: [String: String]) -> [String: String] {
        #if UITEST_BUILD
            process
        #else
            [:]
        #endif
    }
}
