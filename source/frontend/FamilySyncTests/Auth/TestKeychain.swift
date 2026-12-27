import Foundation
import Security

func uniqueKeychainService() -> String {
    "com.klinker.familysync.tests.\(UUID().uuidString)"
}

func deleteKeychainItems(service: String) {
    SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary)
}
