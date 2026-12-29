import Foundation

struct KnownMember: Hashable, Sendable {
    var sub: String
    var displayName: String
    var avatarImageData: Data?
    var updatedAt: Date
    var isSelf: Bool
    var isCustomAvatar: Bool
}
