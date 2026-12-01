import Foundation
import Security

// MARK: - Shared Keychain Credential Vault (Zero Plaintext/Base64 Copies in UserDefaults)
// Shared between KIWI and KIWIWidgets via `$(AppIdentifierPrefix)com.kiwi.app.shared`
// in both targets' `keychain-access-groups` entitlements.

public enum KeychainVault {
    private static let service = "com.kiwi.app.ai-credentials"
    private static let legacyFallbackPrefix = "kiwi.vault.fallback."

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
        purgeLegacyFallbackValue(forKey: key)
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            deleteKeychainItem(account: key)
            return
        }

        if let data = trimmed.data(using: .utf8) {
            upsertKeychainItem(data: data, account: key)
        }
    }

    public static func loadSecret(forKey key: String) -> String {
        migrateLegacyValueIfNeeded(forKey: key)
        if let data = readKeychainItem(account: key),
           let str = String(data: data, encoding: .utf8),
           !str.isEmpty {
            return str
        }
        return ""
    }

    /// Migrates all legacy Base64 fallback secrets from App Group / standard UserDefaults
    /// into the shared Keychain and permanently deletes the UserDefaults copies.
    public static func migrateAllLegacySecrets() {
        var suites: [UserDefaults] = [UserDefaults.standard]
        if let groupDefaults = UserDefaults(suiteName: KIWIStore.appGroupID) {
            suites.insert(groupDefaults, at: 0)
        }
        for defaults in suites {
            let keys = Array(defaults.dictionaryRepresentation().keys)
            for fullKey in keys where fullKey.hasPrefix(legacyFallbackPrefix) {
                let account = String(fullKey.dropFirst(legacyFallbackPrefix.count))
                if !account.isEmpty,
                   readKeychainItem(account: account) == nil,
                   let b64 = defaults.string(forKey: fullKey),
                   let data = Data(base64Encoded: b64),
                   !data.isEmpty {
                    upsertKeychainItem(data: data, account: account)
                }
                defaults.removeObject(forKey: fullKey)
            }
        }
    }

    private static func migrateLegacyValueIfNeeded(forKey key: String) {
        let legacyKey = legacyFallbackPrefix + key
        var migratedData: Data?

        if let groupDefaults = UserDefaults(suiteName: KIWIStore.appGroupID) {
            if let b64 = groupDefaults.string(forKey: legacyKey),
               let data = Data(base64Encoded: b64),
               !data.isEmpty {
                migratedData = data
            }
            groupDefaults.removeObject(forKey: legacyKey)
        }

        if let b64 = UserDefaults.standard.string(forKey: legacyKey),
           let data = Data(base64Encoded: b64),
           !data.isEmpty,
           migratedData == nil {
            migratedData = data
        }
        UserDefaults.standard.removeObject(forKey: legacyKey)

        if let data = migratedData, readKeychainItem(account: key) == nil {
            upsertKeychainItem(data: data, account: key)
        }
    }

    private static func purgeLegacyFallbackValue(forKey key: String) {
        let legacyKey = legacyFallbackPrefix + key
        UserDefaults(suiteName: KIWIStore.appGroupID)?.removeObject(forKey: legacyKey)
        UserDefaults.standard.removeObject(forKey: legacyKey)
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
