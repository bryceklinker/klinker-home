import Foundation

struct EditStamp: Sendable {
    let now: Date
    let peerId: String
}

protocol SyncRecord {
    var updatedAt: Date { get set }
    var updatedByPeerId: String { get set }
}

extension SyncRecord {
    func edited(by stamp: EditStamp, _ change: (inout Self) -> Void) -> Self {
        var copy = self
        change(&copy)
        copy.updatedAt = stamp.now
        copy.updatedByPeerId = stamp.peerId
        return copy
    }
}
