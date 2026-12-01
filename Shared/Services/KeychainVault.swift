import Foundation
import Security

// MARK: - Shared Keychain Credential Vault (Explicit Access Group + Verified Atomic Migration)
// - Shared between KIWI and KIWIWidgets via `$(AppIdentifierPrefix)com.kiwi.app.shared`
//   declared in both targets' `keychain-access-groups` entitlements and `KIWIAppIdentifierPrefix` Info.plist key.
// - Separate credential slots for Official Direct API vs Custom Endpoint so switching modes
//   NEVER leaks official API/OAuth tokens to a third-party custom URL (or vice versa).
// - Zero plaintext/Base64 writes to UserDefaults; legacy private-group & UserDefaults entries
//   are migrated into the shared Keychain and ONLY deleted after verified read-back succeeds.

public enum KeychainVault {
    private static let service = "com.kiwi.app.ai-credentials"
    private static let customEndpointAccountPrefix = "custom."
    private static let legacyFallbackPrefix = "kiwi.vault.fallback."

    // Reserved global secret slot keys for Secure Non-LAN Remote Relay
    public static let remoteRelayTokenKey = "kiwi.global.remote_relay_token"
    public static let remoteRelayE2EKey = "kiwi.global.remote_relay_e2e_key"

    /// Resolved TeamID prefix (e.g. `"ABCDE12345."`) injected at build time via `$(AppIdentifierPrefix)`.
    private static var appIdentifierPrefix: String? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "KIWIAppIdentifierPrefix") as? String,
              !raw.isEmpty,
              !raw.contains("$(") else {
            return nil
        }
        return raw.hasSuffix(".") ? raw : (raw + ".")
    }

    /// Explicit shared Keychain access group (`<TeamID>.com.kiwi.app.shared`) when signed with a Team ID.
    public static var sharedAccessGroup: String? {
        guard let prefix = appIdentifierPrefix else { return nil }
        return prefix + "com.kiwi.app.shared"
    }

    /// Legacy main-app private access group (`<TeamID>.com.kiwi.app`) used before shared Keychain entitlement was added.
    private static var legacyPrivateAccessGroup: String? {
        guard let prefix = appIdentifierPrefix else { return nil }
        return prefix + "com.kiwi.app"
    }

    // MARK: - Official Direct API Token Slot

    public static func saveToken(_ token: String, for accountID: UUID) {
        saveSecret(token, forKey: accountID.uuidString)
    }

    public static func loadToken(for accountID: UUID) -> String {
        loadSecret(forKey: accountID.uuidString)
    }

    public static func hasToken(for accountID: UUID) -> Bool {
        !loadToken(for: accountID).isEmpty
    }

    // MARK: - Dedicated Custom Endpoint Token Slot (Isolated from Official Direct API!)

    public static func saveCustomEndpointToken(_ token: String, for accountID: UUID) {
        saveSecret(token, forKey: customEndpointAccountPrefix + accountID.uuidString)
    }

    public static func loadCustomEndpointToken(for accountID: UUID) -> String {
        loadSecret(forKey: customEndpointAccountPrefix + accountID.uuidString)
    }

    // MARK: - Core Secret Storage (Shared Keychain Only)

    @discardableResult
    public static func saveSecret(_ secret: String, forKey key: String) -> Bool {
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            deleteKeychainItem(account: key, accessGroup: sharedAccessGroup)
            if let legacyGroup = legacyPrivateAccessGroup, legacyGroup != sharedAccessGroup {
                deleteKeychainItem(account: key, accessGroup: legacyGroup)
            }
            purgeLegacyFallbackValue(forKey: key)
            return true
        }

        guard let data = trimmed.data(using: .utf8) else { return false }
        let saved = upsertAndVerify(data: data, account: key, accessGroup: sharedAccessGroup)
        if saved {
            // Only remove legacy copies AFTER target shared Keychain write + read-back verification succeeded!
            if let legacyGroup = legacyPrivateAccessGroup, legacyGroup != sharedAccessGroup {
                deleteKeychainItem(account: key, accessGroup: legacyGroup)
            }
            purgeLegacyFallbackValue(forKey: key)
        }
        return saved
    }

    public static func loadSecret(forKey key: String) -> String {
        migrateLegacyValueIfNeeded(forKey: key)
        if let data = readKeychainItem(account: key, accessGroup: sharedAccessGroup),
           let str = String(data: data, encoding: .utf8),
           !str.isEmpty {
            return str
        }
        return ""
    }

    /// Migrates all legacy credentials from both:
    ///   1. Legacy main-app private Keychain access group (`<TeamID>.com.kiwi.app`), and
    ///   2. Legacy Base64 entries in App Group / standard UserDefaults (`kiwi.vault.fallback.*`)
    /// into the explicit shared Keychain group (`<TeamID>.com.kiwi.app.shared`), deleting old copies
    /// ONLY after target write + read-back verification succeeds.
    public static func migrateAllLegacySecrets(knownAccountKeys: [String] = []) {
        var candidateKeys = Set<String>(knownAccountKeys)
        candidateKeys.insert(remoteRelayTokenKey)
        candidateKeys.insert(remoteRelayE2EKey)

        // Collect keys present in legacy UserDefaults suites
        var suites: [UserDefaults] = [UserDefaults.standard]
        if let groupDefaults = UserDefaults(suiteName: KIWIStore.appGroupID) {
            suites.insert(groupDefaults, at: 0)
        }
        for defaults in suites {
            for fullKey in defaults.dictionaryRepresentation().keys where fullKey.hasPrefix(legacyFallbackPrefix) {
                let account = String(fullKey.dropFirst(legacyFallbackPrefix.count))
                if !account.isEmpty {
                    candidateKeys.insert(account)
                }
            }
        }

        // Collect accounts present in legacy private Keychain group
        if let legacyGroup = legacyPrivateAccessGroup, legacyGroup != sharedAccessGroup {
            for acct in listAccounts(inAccessGroup: legacyGroup) {
                candidateKeys.insert(acct)
            }
        }

        for key in candidateKeys {
            migrateLegacyValueIfNeeded(forKey: key)
        }
    }

    private static func migrateLegacyValueIfNeeded(forKey key: String) {
        // 1. Check explicitly if target shared Keychain group ALREADY holds the secret!
        if let existingShared = readKeychainItem(account: key, accessGroup: sharedAccessGroup),
           !existingShared.isEmpty {
            // Target shared group verified present -> safe to clean up stale legacy copies.
            if let legacyGroup = legacyPrivateAccessGroup, legacyGroup != sharedAccessGroup {
                deleteKeychainItem(account: key, accessGroup: legacyGroup)
            }
            purgeLegacyFallbackValue(forKey: key)
            return
        }

        // 2. Try migrating from legacy private Bundle-ID Keychain group first.
        if let legacyGroup = legacyPrivateAccessGroup,
           legacyGroup != sharedAccessGroup,
           let legacyKeychainData = readKeychainItem(account: key, accessGroup: legacyGroup),
           !legacyKeychainData.isEmpty {
            if upsertAndVerify(data: legacyKeychainData, account: key, accessGroup: sharedAccessGroup) {
                deleteKeychainItem(account: key, accessGroup: legacyGroup)
                purgeLegacyFallbackValue(forKey: key)
            }
            return
        }

        // 3. Fall back to migrating from legacy UserDefaults Base64 copy ONLY if still present.
        if let legacyDefaultsData = readLegacyDefaultsData(forKey: key), !legacyDefaultsData.isEmpty {
            // Write to shared Keychain AND verify read-back BEFORE removing UserDefaults copy!
            if upsertAndVerify(data: legacyDefaultsData, account: key, accessGroup: sharedAccessGroup) {
                purgeLegacyFallbackValue(forKey: key)
            }
        }
    }

    private static func readLegacyDefaultsData(forKey key: String) -> Data? {
        let legacyKey = legacyFallbackPrefix + key
        if let groupDefaults = UserDefaults(suiteName: KIWIStore.appGroupID),
           let b64 = groupDefaults.string(forKey: legacyKey),
           let data = Data(base64Encoded: b64),
           !data.isEmpty {
            return data
        }
        if let b64 = UserDefaults.standard.string(forKey: legacyKey),
           let data = Data(base64Encoded: b64),
           !data.isEmpty {
            return data
        }
        return nil
    }

    private static func purgeLegacyFallbackValue(forKey key: String) {
        let legacyKey = legacyFallbackPrefix + key
        UserDefaults(suiteName: KIWIStore.appGroupID)?.removeObject(forKey: legacyKey)
        UserDefaults.standard.removeObject(forKey: legacyKey)
    }

    // MARK: - Native Security Framework Operations (Explicit Access Group + Status Verification)

    private static func baseQuery(account: String, accessGroup: String?) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        if let accessGroup, !accessGroup.isEmpty {
            query[kSecAttrAccessGroup as String] = accessGroup
        }
        return query
    }

    private static func upsertAndVerify(data: Data, account: String, accessGroup: String?) -> Bool {
        if !upsertKeychainItem(data: data, account: account, accessGroup: accessGroup) {
            return false
        }
        guard let verified = readKeychainItem(account: account, accessGroup: accessGroup) else {
            return false
        }
        return verified == data
    }

    @discardableResult
    private static func upsertKeychainItem(data: Data, account: String, accessGroup: String?) -> Bool {
        let query = baseQuery(account: account, accessGroup: accessGroup)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return true
        }
        if updateStatus == errSecItemNotFound {
            var insert = query
            insert[kSecValueData as String] = data
            insert[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            let addStatus = SecItemAdd(insert as CFDictionary, nil)
            if addStatus == errSecSuccess {
                return true
            }
            // Fallback for unsigned simulator environments that return errSecMissingEntitlement (-34018)
            // when an explicit kSecAttrAccessGroup is passed without a provisioning profile.
            if addStatus == errSecMissingEntitlement && accessGroup != nil {
                return upsertKeychainItem(data: data, account: account, accessGroup: nil)
            }
            return false
        }
        if updateStatus == errSecMissingEntitlement && accessGroup != nil {
            return upsertKeychainItem(data: data, account: account, accessGroup: nil)
        }
        return false
    }

    private static func readKeychainItem(account: String, accessGroup: String?) -> Data? {
        var query = baseQuery(account: account, accessGroup: accessGroup)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecMissingEntitlement && accessGroup != nil {
            return readKeychainItem(account: account, accessGroup: nil)
        }
        guard status == errSecSuccess else { return nil }
        return result as? Data
    }

    private static func listAccounts(inAccessGroup accessGroup: String) -> [String] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccessGroup as String: accessGroup,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let rows = result as? [[String: Any]] else { return [] }
        return rows.compactMap { $0[kSecAttrAccount as String] as? String }
    }

    private static func deleteKeychainItem(account: String, accessGroup: String?) {
        let query = baseQuery(account: account, accessGroup: accessGroup)
        let status = SecItemDelete(query as CFDictionary)
        if status == errSecMissingEntitlement && accessGroup != nil {
            _ = SecItemDelete(baseQuery(account: account, accessGroup: nil) as CFDictionary)
        }
    }
}
