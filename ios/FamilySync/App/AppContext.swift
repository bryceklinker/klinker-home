import Foundation

@MainActor
struct AppContext {
    let store: any TodoStore
    let peerId: String
    let now: () -> Date
    let timeZone: () -> TimeZone

    var today: CalendarDay {
        CalendarDay(containing: now(), in: timeZone())
    }

    var stamp: EditStamp {
        EditStamp(now: now(), peerId: peerId)
    }
}
