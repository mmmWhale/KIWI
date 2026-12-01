import Foundation
import Security

// MARK: - Shared Keychain + App Group Credential Vault (Works in Both App & WidgetKit Extension)

public enum KeychainVault {
    private static let service = "com.kiwi.app.ai-credentials"
    private static let fallbackPrefix = "kiwi.vault.fallback."

    public static func saveToken(_ token: String, for accountID: UUID) {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = accountID.uuidString

        // Mirror into App Group UserDefaults so unsigned/personal-team WidgetKit builds can still read in background timelines
        let defaults = UserDefaults(suiteName: KIWIStore.appGroupID) ?? .standard
        if trimmed.isEmpty {
            defaults.removeObject(forKey: fallbackPrefix + key)
            deleteKeychainItem(account: key)
            return
        }

        if let data = trimmed.data(using: .utf8) {
            defaults.set(data.base64EncodedString(), forKey: fallbackPrefix + key)
            upsertKeychainItem(data: data, account: key)
        }
    }

    public static func loadToken(for accountID: UUID) -> String {
        let key = accountID.uuidString
        if let data = readKeychainItem(account: key),
           let str = String(data: data, encoding: .utf8),
           !str.isEmpty {
            return str
        }
        let defaults = UserDefaults(suiteName: KIWIStore.appGroupID) ?? .standard
        if let b64 = defaults.string(forKey: fallbackPrefix + key),
           let data = Data(base64Encoded: b64),
           let str = String(data: data, encoding: .utf8) {
            return str
        }
        return ""
    }

    public static func hasToken(for accountID: UUID) -> Bool {
        !loadToken(for: accountID).isEmpty
    }

    // MARK: - Native Security Framework Operations

    private static func upsertKeychainItem(data: Data, account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var insert = query
            insert[kSecValueData as String] = data
            insert[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            SecItemAdd(insert as CFDictionary, nil)
        }
    }

    private static func readKeychainItem(account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else { return nil }
        return result as? Data
    }

    private static func deleteKeychainItem(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}
