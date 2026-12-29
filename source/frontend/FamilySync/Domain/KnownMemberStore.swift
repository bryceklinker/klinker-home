import Foundation

@MainActor
protocol KnownMemberStore: AnyObject {
    func members() throws -> [KnownMember]
    func member(sub: String) throws -> KnownMember?
    func upsert(_ member: KnownMember) throws
    func markSelf(sub: String) throws
}
