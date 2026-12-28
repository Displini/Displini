import Foundation
import Security

/// Mail passwords in the keychain. They stay on this device and are only readable while it is unlocked.
enum MailPassword {
    private static let service = "com.displini.app.mail"

    static func save(_ password: String, for account: UUID) -> Bool {
        delete(for: account)
        var item = query(account)
        item[kSecValueData as String] = Data(password.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func read(for account: UUID) -> String? {
        var item = query(account)
        item[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(item as CFDictionary, &result) == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    static func delete(for account: UUID) {
        SecItemDelete(query(account) as CFDictionary)
    }

    private static func query(_ account: UUID) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account.uuidString,
        ]
    }
}
