#if os(iOS)
import Foundation
import Security

/// Hands what was shared to the app, which adds it the next time it opens.
///
/// The Share button runs in a process of its own, that can't open the task database. The two share a part of the
/// keychain and not an app group, because every developer account signs for that by itself. An app group has to be
/// registered first, and a build without it would lose what someone saves.
///
/// No item names the group. Adding uses the first one in the entitlements, and the Share button has only the shared one.
/// Reading looks in all groups of the app.
public enum SharedInbox {
    private static let service = "com.displini.app.shared"

    public struct Failure: Error {
        public let status: OSStatus
    }

    public static func add(_ item: SharedItem) throws {
        var new = query
        new[kSecAttrAccount as String] = item.id.uuidString
        new[kSecValueData as String] = try JSONEncoder().encode(item)
        new[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(new as CFDictionary, nil)
        guard status == errSecSuccess else { throw Failure(status: status) }
    }

    /// Oldest first.
    public static func items() -> [SharedItem] {
        var all = query
        all[kSecMatchLimit as String] = kSecMatchLimitAll
        all[kSecReturnData as String] = true
        var found: CFTypeRef?
        guard SecItemCopyMatching(all as CFDictionary, &found) == errSecSuccess, let data = found as? [Data] else { return [] }
        return data
            .compactMap { try? JSONDecoder().decode(SharedItem.self, from: $0) }
            .sorted { $0.createdAt < $1.createdAt }
    }

    public static func remove(_ item: SharedItem) {
        var old = query
        old[kSecAttrAccount as String] = item.id.uuidString
        SecItemDelete(old as CFDictionary)
    }

    public static func removeEverything() {
        SecItemDelete(query as CFDictionary)
    }

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service]
    }
}
#endif
