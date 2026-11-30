//
//  KeychainTokenStore.swift
//  Eve Struture timer
//

import Foundation
import Security

/// Persists EVE OAuth tokens in the Keychain, keyed by character ID.
/// Tokens never go into SwiftData.
struct KeychainTokenStore {
    private static let legacyAccessKey = "EVEAccessToken"
    private static let legacyRefreshKey = "EVERefreshToken"
    private static let legacyCharacterIDKey = "EVECharacterID"

    private func accessKey(for characterId: Int) -> String { "eve.access.\(characterId)" }
    private func refreshKey(for characterId: Int) -> String { "eve.refresh.\(characterId)" }

    func save(accessToken: String, refreshToken: String?, characterId: Int) {
        save(accessToken, key: accessKey(for: characterId))
        if let refreshToken, !refreshToken.isEmpty {
            save(refreshToken, key: refreshKey(for: characterId))
        }
    }

    func accessToken(for characterId: Int) -> String? {
        retrieve(key: accessKey(for: characterId))
    }

    func refreshToken(for characterId: Int) -> String? {
        retrieve(key: refreshKey(for: characterId))
    }

    func deleteTokens(for characterId: Int) {
        delete(key: accessKey(for: characterId))
        delete(key: refreshKey(for: characterId))
    }

    /// Migrates the old single-account Keychain keys into per-character keys.
    func migrateLegacySingleAccountIfNeeded() -> (characterId: Int, accessToken: String, refreshToken: String?)? {
        guard let access = retrieve(key: Self.legacyAccessKey),
              let idString = retrieve(key: Self.legacyCharacterIDKey),
              let characterId = Int(idString) else {
            return nil
        }
        let refresh = retrieve(key: Self.legacyRefreshKey)
        save(accessToken: access, refreshToken: refresh, characterId: characterId)
        delete(key: Self.legacyAccessKey)
        delete(key: Self.legacyRefreshKey)
        delete(key: Self.legacyCharacterIDKey)
        Log.info("Migrated legacy EVE tokens for character \(characterId)")
        return (characterId, access, refresh)
    }

    private func save(_ value: String, key: String) {
        guard let data = value.data(using: .utf8) else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(query as CFDictionary)
        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key,
            kSecValueData as String: data
        ]
        SecItemAdd(attributes as CFDictionary, nil)
    }

    private func retrieve(key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var dataTypeRef: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &dataTypeRef)
        guard status == errSecSuccess, let data = dataTypeRef as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func delete(key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(query as CFDictionary)
    }
}
