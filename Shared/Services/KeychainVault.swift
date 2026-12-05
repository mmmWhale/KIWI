import Foundation
import Security

// MARK: - Shared Keychain Credential Vault (Explicit Access Group + Safe Scoped Migration)
// - Shared between KIWI and KIWIWidgets via `$(AppIdentifierPrefix)com.kiwi.app.shared`
//   declared in both targets' `keychain-access-groups` entitlements and `KIWIAppIdentifierPrefix` Info.plist key.
// - Separate credential slots for Official Direct API vs Custom Endpoint so switching modes
//   NEVER leaks official API/OAuth tokens to a third-party custom URL (or vice versa).
// - Zero plaintext/Base64 writes to UserDefaults; legacy private-group & UserDefaults entries
//   are migrated into the shared Keychain and ONLY deleted after verified read-back succeeds.
// - Scoped legacy deletions NEVER drop `kSecAttrAccessGroup` on error (e.g. `errSecMissingEntitlement`),
//   preventing Apple's unscoped `SecItemDelete` from ever touching valid credentials in the shared group.

public enum KeychainVault {
    private static let service = "com.kiwi.app.ai-credentials"
    private static let accessGroupProbeAccount = "kiwi.access_group.probe.v2"
    private static let customEndpointAccountPrefix = "custom."
    private static let relayE2EAccountPrefix = "e2e."
    private static let legacyFallbackPrefix = "kiwi.vault.fallback."

    private static let resolvedGroupLock = NSLock()
    nonisolated(unsafe) private static var hasResolvedSharedGroup = false
    nonisolated(unsafe) private static var cachedSharedAccessGroup: String?
    nonisolated(unsafe) private static var cachedTeamPrefix: String?
    nonisolated(unsafe) private static var unentitledAccessGroups: Set<String> = []

    private static let secretCacheLock = NSLock()
    nonisolated(unsafe) private static var secretMemoryCache: [String: (value: String, cachedAt: Date)] = [:]

    private static func cachedSecretIfValid(forKey key: String) -> String? {
        secretCacheLock.lock()
        defer { secretCacheLock.unlock() }
        guard let entry = secretMemoryCache[key] else { return nil }
        #if KIWI_WIDGET_EXTENSION
        // Short TTL in widget extension so credentials saved in the main app are picked up on next reload
        if Date().timeIntervalSince(entry.cachedAt) > 8.0 {
            return nil
        }
        #endif
        return entry.value
    }

    private static func updateSecretCache(_ value: String, forKey key: String) {
        secretCacheLock.lock()
        secretMemoryCache[key] = (value, Date())
        secretCacheLock.unlock()
    }

    private static func isGroupKnownUnentitled(_ group: String?) -> Bool {
        guard let group, !group.isEmpty else { return false }
        resolvedGroupLock.lock()
        defer { resolvedGroupLock.unlock() }
        return unentitledAccessGroups.contains(group)
    }

    private static func markGroupUnentitled(_ group: String?) {
        guard let group, !group.isEmpty else { return }
        resolvedGroupLock.lock()
        unentitledAccessGroups.insert(group)
        resolvedGroupLock.unlock()
    }

    // Reserved global secret slot keys for Secure Non-LAN Remote Relay
    public static let remoteRelayTokenKey = "kiwi.global.remote_relay_token"
    public static let remoteRelayE2EKey = "kiwi.global.remote_relay_e2e_key"

    private static var baseAppBundleID: String {
        guard let bundleID = Bundle.main.bundleIdentifier, !bundleID.isEmpty else {
            return "com.eat3kiwis.app"
        }
        if bundleID.hasSuffix(".widgets") {
            return String(bundleID.dropLast(".widgets".count))
        }
        return bundleID
    }

    private static func canAccessExplicitGroup(_ group: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: accessGroupProbeAccount,
            kSecAttrAccessGroup as String: group,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    /// Resolves the REAL `<TeamID>.<bundle>.shared` Keychain access group at runtime!
    /// Works dynamically with `$(AppIdentifierPrefix)com.eat3kiwis.app.shared`,
    /// `$(AppIdentifierPrefix)com.kiwi.app.shared`, or any signed `.shared` Keychain group.
    public static var sharedAccessGroup: String? {
        resolvedGroupLock.lock()
        defer { resolvedGroupLock.unlock() }
        if hasResolvedSharedGroup {
            return cachedSharedAccessGroup
        }
        hasResolvedSharedGroup = true

        if let raw = Bundle.main.object(forInfoDictionaryKey: "KIWIAppIdentifierPrefix") as? String,
           !raw.isEmpty,
           !raw.contains("$(") {
            let prefix = raw.hasSuffix(".") ? raw : (raw + ".")
            cachedTeamPrefix = prefix
            for suffix in ["\(baseAppBundleID).shared", "com.eat3kiwis.app.shared", "com.kiwi.app.shared"] {
                let candidate = prefix + suffix
                if canAccessExplicitGroup(candidate) {
                    cachedSharedAccessGroup = candidate
                    return candidate
                }
            }
        }

        let probeQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: accessGroupProbeAccount,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        var status = SecItemCopyMatching(probeQuery as CFDictionary, &result)
        if status == errSecItemNotFound {
            let addQuery: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: accessGroupProbeAccount,
                kSecValueData as String: Data("probe".utf8),
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
                kSecReturnAttributes as String: true
            ]
            status = SecItemAdd(addQuery as CFDictionary, &result)
            if status == errSecDuplicateItem {
                status = SecItemCopyMatching(probeQuery as CFDictionary, &result)
            }
        }
        if status == errSecSuccess,
           let attrs = result as? [String: Any],
           let group = attrs[kSecAttrAccessGroup as String] as? String,
           !group.isEmpty {
            if let dotIdx = group.firstIndex(of: ".") {
                cachedTeamPrefix = String(group[...dotIdx])
            }
            if group.hasSuffix(".shared") {
                cachedSharedAccessGroup = group
                return group
            }
            if let prefix = cachedTeamPrefix {
                var candidates: [String] = [
                    "\(prefix)\(baseAppBundleID).shared",
                    "\(prefix)com.eat3kiwis.app.shared",
                    "\(prefix)com.kiwi.app.shared"
                ]
                var seen = Set<String>()
                candidates = candidates.filter { seen.insert($0).inserted }
                for candidate in candidates where canAccessExplicitGroup(candidate) {
                    cachedSharedAccessGroup = candidate
                    return candidate
                }
            }
        }

        cachedSharedAccessGroup = nil
        return nil
    }

    /// Resolved TeamID prefix (e.g. `"ZB884VNVZ2."`) derived from the live signed Keychain probe.
    private static var appIdentifierPrefix: String? {
        _ = sharedAccessGroup
        resolvedGroupLock.lock()
        defer { resolvedGroupLock.unlock() }
        return cachedTeamPrefix
    }

    /// Legacy main-app private access groups (`<TeamID>.<bundleID>`) used before shared Keychain entitlement was active.
    /// Widget extensions never hold entitlement for the main app's private group, so this is empty in extensions.
    private static var legacyPrivateAccessGroups: [String] {
        #if KIWI_WIDGET_EXTENSION
        return []
        #else
        guard let prefix = appIdentifierPrefix else { return [] }
        let shared = sharedAccessGroup
        let ownPrivate = "\(prefix)\(baseAppBundleID)"
        guard ownPrivate != shared, !isGroupKnownUnentitled(ownPrivate) else { return [] }
        return [ownPrivate]
        #endif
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

    // MARK: - Dedicated Per-Account Gist / Relay E2E Decryption Passphrase Slot

    public static func saveRelayE2EKey(_ passphrase: String, for accountID: UUID) {
        saveSecret(passphrase, forKey: relayE2EAccountPrefix + accountID.uuidString)
    }

    public static func loadRelayE2EKey(for accountID: UUID) -> String {
        loadSecret(forKey: relayE2EAccountPrefix + accountID.uuidString)
    }

    /// Resolves the effective E2E passphrase for an account:
    /// prefers the account's dedicated E2E passphrase when non-empty, otherwise falls back to the global E2E key.
    public static func effectiveRelayE2EKey(for accountID: UUID?) -> String {
        if let accountID {
            let dedicated = loadRelayE2EKey(for: accountID).trimmingCharacters(in: .whitespacesAndNewlines)
            if !dedicated.isEmpty {
                return dedicated
            }
        }
        return loadSecret(forKey: remoteRelayE2EKey).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Core Secret Storage (Shared Keychain Only)

    @discardableResult
    public static func saveSecret(_ secret: String, forKey key: String) -> Bool {
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            // Explicit user clear: delete target shared group (with unsigned-simulator fallback),
            // plus strictly scoped deletion of legacy private groups (never widening legacy delete!).
            deleteKeychainItem(account: key, accessGroup: sharedAccessGroup, allowUnscopedFallback: true)
            for legacyGroup in legacyPrivateAccessGroups {
                deleteKeychainItem(account: key, accessGroup: legacyGroup, allowUnscopedFallback: false)
            }
            purgeLegacyFallbackValue(forKey: key)
            updateSecretCache("", forKey: key)
            return true
        }

        guard let data = trimmed.data(using: .utf8) else { return false }
        let result = upsertAndVerify(
            data: data,
            account: key,
            accessGroup: sharedAccessGroup,
            allowUnscopedFallback: true
        )
        if result.saved {
            updateSecretCache(trimmed, forKey: key)
            // Only remove legacy private Keychain item if the new value is VERIFIED inside the
            // explicit shared access group (NOT an unscoped fallback that might map to the same group!),
            // and NEVER drop `kSecAttrAccessGroup` when deleting the legacy group.
            if result.storedInExplicitGroup {
                for legacyGroup in legacyPrivateAccessGroups {
                    deleteKeychainItem(account: key, accessGroup: legacyGroup, allowUnscopedFallback: false)
                }
            }
            purgeLegacyFallbackValue(forKey: key)
        }
        return result.saved
    }

    public static func loadSecret(forKey key: String) -> String {
        if let cached = cachedSecretIfValid(forKey: key) {
            return cached
        }
        if !didRunLegacyMigrationInProcess && !UserDefaults.standard.bool(forKey: legacyMigrationDoneKey) {
            migrateLegacyValueIfNeeded(forKey: key)
        }
        if let data = readKeychainItem(account: key, accessGroup: sharedAccessGroup, allowUnscopedFallback: true),
           let str = String(data: data, encoding: .utf8),
           !str.isEmpty {
            updateSecretCache(str, forKey: key)
            return str
        }
        // If migration from a legacy private group temporarily failed, still allow read-only fallback
        // from strictly scoped legacy groups without losing the user's credential.
        for legacyGroup in legacyPrivateAccessGroups {
            if let legacyData = readKeychainItem(account: key, accessGroup: legacyGroup, allowUnscopedFallback: false),
               let str = String(data: legacyData, encoding: .utf8),
               !str.isEmpty {
                updateSecretCache(str, forKey: key)
                return str
            }
        }
        updateSecretCache("", forKey: key)
        return ""
    }

    private static let legacyMigrationDoneKey = "kiwi.vault.legacyMigrationDone.v1"
    private static let legacyMigrationLock = NSLock()
    nonisolated(unsafe) private static var didRunLegacyMigrationInProcess = false

    /// Migrates all legacy credentials from both:
    ///   1. Legacy main-app private Keychain access groups (`<TeamID>.<bundleID>`), and
    ///   2. Legacy Base64 entries in App Group / standard UserDefaults (`kiwi.vault.fallback.*`)
    /// into the explicit shared Keychain group (`<TeamID>.<bundleID>.shared`), deleting old copies
    /// ONLY after verified target write + read-back succeeds and NEVER dropping `kSecAttrAccessGroup`.
    /// Reads the App Group plist directly from disk to avoid `cfprefsd` XPC stalls on launch.
    public static func migrateAllLegacySecrets(knownAccountKeys: [String] = []) {
        legacyMigrationLock.lock()
        defer { legacyMigrationLock.unlock() }
        guard !didRunLegacyMigrationInProcess else { return }
        if UserDefaults.standard.bool(forKey: legacyMigrationDoneKey) {
            didRunLegacyMigrationInProcess = true
            return
        }

        var candidateKeys = Set<String>(knownAccountKeys)
        candidateKeys.insert(remoteRelayTokenKey)
        candidateKeys.insert(remoteRelayE2EKey)

        // Inspect standard UserDefaults and the App Group plist file directly on disk (zero cfprefsd XPC!)
        var legacyGroupFallbackValues: [String: String] = [:]
        if let plist = KIWIStore.loadLegacyAppGroupPreferencesPlist() {
            for (fullKey, rawValue) in plist where fullKey.hasPrefix(legacyFallbackPrefix) {
                let account = String(fullKey.dropFirst(legacyFallbackPrefix.count))
                if !account.isEmpty, let str = rawValue as? String, !str.isEmpty {
                    candidateKeys.insert(account)
                    legacyGroupFallbackValues[account] = str
                }
            }
        }
        for fullKey in UserDefaults.standard.dictionaryRepresentation().keys where fullKey.hasPrefix(legacyFallbackPrefix) {
            let account = String(fullKey.dropFirst(legacyFallbackPrefix.count))
            if !account.isEmpty {
                candidateKeys.insert(account)
            }
        }

        // Only open App Group UserDefaults suite if a legacy fallback entry actually exists to purge
        let groupDefaultsToPurge: UserDefaults? = legacyGroupFallbackValues.isEmpty ? nil : KIWIStore.sharedDefaults

        // Collect accounts present in legacy private Keychain groups (main app only)
        for legacyGroup in legacyPrivateAccessGroups {
            for acct in listAccounts(inAccessGroup: legacyGroup) {
                candidateKeys.insert(acct)
            }
        }

        for key in candidateKeys {
            migrateLegacyValueIfNeeded(
                forKey: key,
                groupDefaults: groupDefaultsToPurge,
                legacyGroupBase64: legacyGroupFallbackValues[key]
            )
        }
        didRunLegacyMigrationInProcess = true
        UserDefaults.standard.set(true, forKey: legacyMigrationDoneKey)
    }

    private static func migrateLegacyValueIfNeeded(
        forKey key: String,
        groupDefaults: UserDefaults? = nil,
        legacyGroupBase64: String? = nil
    ) {
        // 1. Check STRICTLY whether the explicit shared Keychain group ALREADY holds the secret
        //    (allowUnscopedFallback: false so a legacy private entry can NEVER masquerade as shared!).
        if let existingShared = readKeychainItem(account: key, accessGroup: sharedAccessGroup, allowUnscopedFallback: false),
           !existingShared.isEmpty {
            // Target shared group verified present -> safe to clean up stale legacy copies strictly by group.
            if sharedAccessGroup != nil {
                for legacyGroup in legacyPrivateAccessGroups {
                    deleteKeychainItem(account: key, accessGroup: legacyGroup, allowUnscopedFallback: false)
                }
            }
            purgeLegacyFallbackValue(forKey: key, groupDefaults: groupDefaults)
            return
        }

        // 2. Try migrating from legacy private Bundle-ID Keychain groups strictly into explicit shared group.
        if let targetShared = sharedAccessGroup {
            for legacyGroup in legacyPrivateAccessGroups {
                if let legacyKeychainData = readKeychainItem(account: key, accessGroup: legacyGroup, allowUnscopedFallback: false),
                   !legacyKeychainData.isEmpty {
                    let result = upsertAndVerify(
                        data: legacyKeychainData,
                        account: key,
                        accessGroup: targetShared,
                        allowUnscopedFallback: false
                    )
                    if result.saved && result.storedInExplicitGroup {
                        deleteKeychainItem(account: key, accessGroup: legacyGroup, allowUnscopedFallback: false)
                        purgeLegacyFallbackValue(forKey: key, groupDefaults: groupDefaults)
                    }
                    return
                }
            }
        }

        // 3. Fall back to migrating from legacy UserDefaults Base64 copy ONLY if still present.
        if let legacyDefaultsData = readLegacyDefaultsData(
            forKey: key,
            groupDefaults: groupDefaults,
            legacyGroupBase64: legacyGroupBase64
        ), !legacyDefaultsData.isEmpty {
            // Write to shared Keychain AND verify read-back BEFORE removing UserDefaults copy!
            let result = upsertAndVerify(
                data: legacyDefaultsData,
                account: key,
                accessGroup: sharedAccessGroup,
                allowUnscopedFallback: true
            )
            if result.saved {
                purgeLegacyFallbackValue(forKey: key, groupDefaults: groupDefaults)
            }
        }
    }

    private static func readLegacyDefaultsData(
        forKey key: String,
        groupDefaults: UserDefaults? = nil,
        legacyGroupBase64: String? = nil
    ) -> Data? {
        let legacyKey = legacyFallbackPrefix + key
        if let b64 = legacyGroupBase64,
           let data = Data(base64Encoded: b64),
           !data.isEmpty {
            return data
        }
        if let groupDefaults,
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

    private static func purgeLegacyFallbackValue(forKey key: String, groupDefaults: UserDefaults? = nil) {
        let legacyKey = legacyFallbackPrefix + key
        groupDefaults?.removeObject(forKey: legacyKey)
        UserDefaults.standard.removeObject(forKey: legacyKey)
    }

    // MARK: - Native Security Framework Operations (Strict Access Group Scoping + Status Verification)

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

    private static func upsertAndVerify(
        data: Data,
        account: String,
        accessGroup: String?,
        allowUnscopedFallback: Bool
    ) -> (saved: Bool, storedInExplicitGroup: Bool) {
        let explicitStatus = upsertKeychainItemStrict(data: data, account: account, accessGroup: accessGroup)
        if explicitStatus == errSecSuccess {
            if let verified = readKeychainItem(account: account, accessGroup: accessGroup, allowUnscopedFallback: false),
               verified == data {
                return (true, accessGroup != nil)
            }
            return (false, false)
        }

        // Fallback ONLY for unsigned simulator builds where the target shared group returns -34018.
        if allowUnscopedFallback && explicitStatus == errSecMissingEntitlement && accessGroup != nil {
            let fallbackStatus = upsertKeychainItemStrict(data: data, account: account, accessGroup: nil)
            if fallbackStatus == errSecSuccess,
               let verified = readKeychainItem(account: account, accessGroup: nil, allowUnscopedFallback: false),
               verified == data {
                return (true, false)
            }
        }
        return (false, false)
    }

    private static func upsertKeychainItemStrict(data: Data, account: String, accessGroup: String?) -> OSStatus {
        let query = baseQuery(account: account, accessGroup: accessGroup)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return errSecSuccess
        }
        if updateStatus == errSecItemNotFound {
            var insert = query
            insert[kSecValueData as String] = data
            insert[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            return SecItemAdd(insert as CFDictionary, nil)
        }
        return updateStatus
    }

    private static func readKeychainItem(
        account: String,
        accessGroup: String?,
        allowUnscopedFallback: Bool
    ) -> Data? {
        if isGroupKnownUnentitled(accessGroup) {
            return allowUnscopedFallback ? readKeychainItem(account: account, accessGroup: nil, allowUnscopedFallback: false) : nil
        }
        var query = baseQuery(account: account, accessGroup: accessGroup)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecMissingEntitlement, let accessGroup, !accessGroup.isEmpty {
            markGroupUnentitled(accessGroup)
            if allowUnscopedFallback {
                return readKeychainItem(account: account, accessGroup: nil, allowUnscopedFallback: false)
            }
            return nil
        }
        guard status == errSecSuccess else { return nil }
        return result as? Data
    }

    private static func listAccounts(inAccessGroup accessGroup: String) -> [String] {
        guard !isGroupKnownUnentitled(accessGroup) else { return [] }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccessGroup as String: accessGroup,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecMissingEntitlement {
            markGroupUnentitled(accessGroup)
            return []
        }
        guard status == errSecSuccess, let rows = result as? [[String: Any]] else { return [] }
        return rows.compactMap { row in
            guard let acct = row[kSecAttrAccount as String] as? String,
                  acct != accessGroupProbeAccount else {
                return nil
            }
            return acct
        }
    }

    private static func deleteKeychainItem(
        account: String,
        accessGroup: String?,
        allowUnscopedFallback: Bool = false
    ) {
        let query = baseQuery(account: account, accessGroup: accessGroup)
        let status = SecItemDelete(query as CFDictionary)
        // CRITICAL SECURITY GUARD:
        // Omitting `kSecAttrAccessGroup` on `SecItemDelete` matches ALL access groups available to
        // the process. Never widen a scoped legacy-group delete on `errSecMissingEntitlement`, or
        // an unentitled cleanup attempt could wipe valid credentials stored in `sharedAccessGroup`.
        if allowUnscopedFallback && status == errSecMissingEntitlement && accessGroup != nil {
            _ = SecItemDelete(baseQuery(account: account, accessGroup: nil) as CFDictionary)
        }
    }
}
