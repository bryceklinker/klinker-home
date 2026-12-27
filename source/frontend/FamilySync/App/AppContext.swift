import Foundation

@MainActor
struct AppContext {
    let store: any TodoStore
    let peerId: String
    let now: () -> Date
    let timeZone: () -> TimeZone
    let ensureVerified: () async -> Bool

    static func live(store: any TodoStore, peerId: String, ensureVerified: @escaping () async -> Bool) -> AppContext {
        AppContext(
            store: store,
            peerId: peerId,
            now: { Date() },
            timeZone: { TimeZone.autoupdatingCurrent },
            ensureVerified: ensureVerified
        )
    }

    var today: CalendarDay {
        CalendarDay(containing: now(), in: timeZone())
    }

    var stamp: EditStamp {
        EditStamp(now: now(), peerId: peerId)
    }
}
