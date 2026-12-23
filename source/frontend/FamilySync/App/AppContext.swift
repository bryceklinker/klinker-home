import Foundation

@MainActor
struct AppContext {
    let store: any TodoStore
    let peerId: String
    let now: () -> Date
    let timeZone: () -> TimeZone

    static func live(store: any TodoStore, peerId: String) -> AppContext {
        AppContext(store: store, peerId: peerId, now: { Date() }, timeZone: { TimeZone.autoupdatingCurrent })
    }

    var today: CalendarDay {
        CalendarDay(containing: now(), in: timeZone())
    }

    var stamp: EditStamp {
        EditStamp(now: now(), peerId: peerId)
    }
}
