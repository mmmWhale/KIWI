import Foundation
import Security

// MARK: - Shared Keychain + App Group Credential Vault (Supports Per-Account & Global Remote Relay Secrets)

public enum KeychainVault {
    private static let service = "com.kiwi.app.ai-credentials"
    private static let fallbackPrefix = "kiwi.vault.fallback."

    // Reserved global secret slot keys for Secure Non-LAN Remote Relay
    public static let remoteRelayTokenKey = "kiwi.global.remote_relay_token"
    public static let remoteRelayE2EKey = "kiwi.global.remote_relay_e2e_key"

    public static func saveToken(_ token: String, for accountID: UUID) {
        saveSecret(token, forKey: accountID.uuidString)
    }

    public static func loadToken(for accountID: UUID) -> String {
        loadSecret(forKey: accountID.uuidString)
    }

    public static func hasToken(for accountID: UUID) -> Bool {
        !loadToken(for: accountID).isEmpty
    }

    public static func saveSecret(_ secret: String, forKey key: String) {
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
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

    public static func loadSecret(forKey key: String) -> String {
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
            insert[kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
            _ = SecItemAdd(insert as CFDictionary, nil)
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
        _ = SecItemDelete(query as CFDictionary)
    }
}
