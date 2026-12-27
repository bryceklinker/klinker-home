import Foundation
import Security

struct KeychainError: Error {
    let status: OSStatus
}

private enum KeychainAccount: String {
    case session
    case capturedName = "captured-name"
}

struct KeychainSessionStore {
    let service: String
    private let add: @Sendable (CFDictionary) -> OSStatus

    init(service: String = "com.klinker.familysync.session", add: @escaping @Sendable (CFDictionary) -> OSStatus = {
        SecItemAdd($0, nil)
    }) {
        self.service = service
        self.add = add
    }

    func load() -> AuthSession? {
        value(in: .session)
    }

    func save(_ session: AuthSession) throws {
        try save(session, in: .session)
    }

    func clear() throws {
        try delete(.session)
    }

    func capturedName() -> CapturedName? {
        value(in: .capturedName)
    }

    func save(_ name: CapturedName) throws {
        try save(name, in: .capturedName)
    }

    private func query(_ account: KeychainAccount) -> [String: Any] {
        let item: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service]
        return item.merging([kSecAttrAccount as String: account.rawValue]) { $1 }
    }

    private func value<Value: Decodable>(in account: KeychainAccount) -> Value? {
        var result: AnyObject?
        let lookup = query(account).merging([kSecReturnData as String: true]) { $1 }
        guard SecItemCopyMatching(lookup as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    private func save(_ value: some Encodable, in account: KeychainAccount) throws {
        try delete(account)
        var item = query(account)
        item[kSecValueData as String] = try JSONEncoder().encode(value)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        try check(add(item as CFDictionary))
    }

    private func delete(_ account: KeychainAccount) throws {
        let status = SecItemDelete(query(account) as CFDictionary)
        guard status != errSecItemNotFound else { return }
        try check(status)
    }

    private func check(_ status: OSStatus) throws {
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }
}
