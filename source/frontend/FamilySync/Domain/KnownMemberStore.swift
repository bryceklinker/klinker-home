import Foundation

@MainActor
protocol KnownMemberStore: AnyObject {
    func member(sub: String) throws -> KnownMember?
    func upsert(_ member: KnownMember) throws
}
