//
//  AuthManager.swift
//  Eve Struture timer
//
//  Created by Pascale on 2025-08-03.
//

import Foundation
import Combine
import Security
import EazyRestClient

/// Observable authentication manager for EVE Online OAuth2 login, intended for use with SwiftUI.
/// Manages access and refresh tokens securely using Keychain and provides methods for signing in,
/// refreshing tokens, and logging out.
@MainActor
class AuthManager: ObservableObject {
    /// Indicates whether a login or token refresh process is currently in progress.
    @Published var isLoggingIn: Bool = false
    
    /// The current OAuth2 access token used for authenticated requests.
    @Published var accessToken: String? = nil
    
    /// The current OAuth2 refresh token used to obtain new access tokens.
    @Published var refreshToken: String? = nil

    /// The current character ID of the logged-in user.
    @Published var characterID: Int? = nil
    
    /// The character's name from the EVE SSO verify response.
    @Published var characterName: String? = nil
    
    /// Whether the character has the Station_Manager or Director role to view structures.
    @Published var hasStructureAccess: Bool = false

    /// True while the corporation role check is in flight. Access is unknown until it finishes.
    @Published var isCheckingStructureAccess: Bool = false
    
    /// Controls the display of the missing-role alert from the main window.
    @Published var showRoleAlert: Bool = false
    
    /// The last error encountered during login or token refresh operations.
    @Published var loginError: Error? = nil
    
    static let keychainTokenKey = "EVEAccessToken"
    static let keychainRefreshTokenKey = "EVERefreshToken"
    static let keychainCharacterIDKey = "EVECharacterID"
    
    /// Initializes the AuthManager by loading any stored access and refresh tokens from Keychain.
    ///
    /// - Note: If tokens exist in Keychain, they are loaded into the published properties.
    init() {
        // Load tokens from Keychain if available
        self.accessToken = KeychainHelper.retrieve(key: Self.keychainTokenKey)
        self.refreshToken = KeychainHelper.retrieve(key: Self.keychainRefreshTokenKey)
        if let charIDString = KeychainHelper.retrieve(key: Self.keychainCharacterIDKey), let charID = Int(charIDString) {
            self.characterID = charID
        }
        if let token = accessToken, let charID = characterID {
            checkCorporationRoles(characterID: charID, accessToken: token)
        }
    }
    
    private struct KeychainHelper {
        static func save(_ value: String, key: String) {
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
        static func save(_ value: Int, key: String) {
            save(String(value), key: key)
        }
        static func retrieve(key: String) -> String? {
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrAccount as String: key,
                kSecReturnData as String: true,
                kSecMatchLimit as String: kSecMatchLimitOne
            ]
            var dataTypeRef: AnyObject? = nil
            let status = SecItemCopyMatching(query as CFDictionary, &dataTypeRef)
            guard status == errSecSuccess, let data = dataTypeRef as? Data else { return nil }
            return String(data: data, encoding: .utf8)
        }
        static func delete(key: String) {
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrAccount as String: key
            ]
            SecItemDelete(query as CFDictionary)
        }
    }
    
    private let oauthClient = EveOAuth2Client()
    
    /// Initiates the EVE OAuth2 login flow.
    ///
    /// On success, the access and refresh tokens are stored both in memory and in Keychain.
    /// On failure, the `loginError` property is set with the encountered error.
    ///
    /// - Important: Updates `isLoggingIn` to indicate login progress and completion.
    func signIn() {
        isLoggingIn = true
        loginError = nil
        oauthClient.signIn { [weak self] result in
            guard let self = self else { return }
            DispatchQueue.main.async {
                self.isLoggingIn = false
                switch result {
                case .success(let tokens):
                    let (token, refresh) = tokens
                    self.accessToken = token
                    self.refreshToken = refresh
                    Self.KeychainHelper.save(token, key: Self.keychainTokenKey)
                    if let refresh = refresh {
                        Self.KeychainHelper.save(refresh, key: Self.keychainRefreshTokenKey)
                    }
                    self.loginError = nil
                    self.hasStructureAccess = false
                    self.isCheckingStructureAccess = true
                    self.fetchCharacterInfo(accessToken: token) { charID, charName in
                        DispatchQueue.main.async {
                            self.characterID = charID
                            self.characterName = charName
                            if let charID = charID {
                                Self.KeychainHelper.save(charID, key: Self.keychainCharacterIDKey)
                                self.checkCorporationRoles(characterID: charID, accessToken: token)
                            } else {
                                self.isCheckingStructureAccess = false
                            }
                        }
                    }
                    Log.info("Login successful")
                case .failure(let error):
                    self.loginError = error
                    self.accessToken = nil
                    self.refreshToken = nil
                    Log.error("Login failed: \(error)")
                }
            }
        }
    }

    /// Refreshes the access token using the stored refresh token.
    ///
    /// - Parameter completion: Closure called upon completion with a `Result` containing the new access token
    ///                         on success, or an error on failure.
    ///
    /// - Important:
    ///   - If no refresh token is available, the completion is called immediately with an error.
    ///   - On success, updates the access token and possibly the refresh token both in memory and Keychain.
    ///   - On failure, clears tokens and sets `loginError`.
    func refreshAccessToken(completion: @escaping (Result<String, Error>) -> Void) {
        guard let refreshToken = self.refreshToken else {
            let error = NSError(domain: "AuthManager", code: -1, userInfo: [NSLocalizedDescriptionKey: "No refresh token available"])
            self.loginError = error
            completion(.failure(error))
            return
        }
        
        isLoggingIn = true
        oauthClient.refreshAccessToken(refreshToken: refreshToken) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isLoggingIn = false
                switch result {
                case .success(let tokens):
                    let (newAccessToken, newRefreshToken) = tokens
                    self.accessToken = newAccessToken
                    Self.KeychainHelper.save(newAccessToken, key: Self.keychainTokenKey)
                    if let newRefreshToken = newRefreshToken, !newRefreshToken.isEmpty, newRefreshToken != self.refreshToken {
                        self.refreshToken = newRefreshToken
                        Self.KeychainHelper.save(newRefreshToken, key: Self.keychainRefreshTokenKey)
                    }
                    self.loginError = nil
                    self.hasStructureAccess = false
                    self.isCheckingStructureAccess = true
                    self.fetchCharacterInfo(accessToken: newAccessToken) { charID, charName in
                        DispatchQueue.main.async {
                            self.characterID = charID
                            self.characterName = charName
                            if let charID = charID {
                                Self.KeychainHelper.save(charID, key: Self.keychainCharacterIDKey)
                                self.checkCorporationRoles(characterID: charID, accessToken: newAccessToken)
                            } else {
                                self.isCheckingStructureAccess = false
                            }
                        }
                    }
                    completion(.success(newAccessToken))
                case .failure(let error):
                    self.loginError = error
                    self.accessToken = nil
                    self.refreshToken = nil
                    Self.KeychainHelper.delete(key: Self.keychainTokenKey)
                    Self.KeychainHelper.delete(key: Self.keychainRefreshTokenKey)
                    completion(.failure(error))
                }
            }
        }
    }
    
    /// Logs out the user by clearing the access and refresh tokens and any login errors.
    ///
    /// - Important: This removes tokens from both memory and Keychain.
    func logout() {
        accessToken = nil
        refreshToken = nil
        characterID = nil
        characterName = nil
        hasStructureAccess = false
        isCheckingStructureAccess = false
        Self.KeychainHelper.delete(key: Self.keychainTokenKey)
        Self.KeychainHelper.delete(key: Self.keychainRefreshTokenKey)
        Self.KeychainHelper.delete(key: Self.keychainCharacterIDKey)
        loginError = nil
    }
    
    private static let ssoClient = EazyRestClient(baseURL: "https://login.eveonline.com/")
    private static let esiClient = EazyRestClient(baseURL: "https://esi.evetech.net/latest/")
    
    private func fetchCharacterInfo(accessToken: String, completion: @escaping (Int?, String?) -> Void) {
        let request = SSOVerifyRequest(accessToken: accessToken)
        Task {
            do {
                let response = try await Self.ssoClient.send(request)
                completion(response.CharacterID, response.CharacterName)
            } catch {
                Log.error("Failed to verify character: \(error)")
                completion(nil, nil)
            }
        }
    }
    
    private func checkCorporationRoles(characterID: Int, accessToken: String) {
        let request = CorporationRoleRequest(characterId: characterID, accessToken: accessToken)
        isCheckingStructureAccess = true
        Task {
            defer { isCheckingStructureAccess = false }
            do {
                let roleResponse = try await Self.esiClient.send(request)
                // ESI accepts these roles whether they are corporation-wide or granted at HQ, base, or other.
                let requiredRoles: Set<String> = ["Station_Manager", "Director"]
                let grantedRoles = roleResponse.allRoles
                let hasAccess = !requiredRoles.isDisjoint(with: grantedRoles)
                self.hasStructureAccess = hasAccess
                if hasAccess {
                    Log.info("Character has structure access (roles: \(grantedRoles.intersection(requiredRoles)))")
                } else {
                    Log.warning("Character lacks structure access. Roles: \(grantedRoles)")
                }
            } catch {
                Log.error("Failed to fetch corporation roles: \(error)")
                self.hasStructureAccess = false
            }
        }
    }
}

// MARK: - SSO Verify Request
private struct SSOVerifyResponse: Decodable, Sendable {
    let CharacterID: Int
    let CharacterName: String
}

private struct SSOVerifyRequest: EveESIRequest {
    typealias Response = SSOVerifyResponse
    
    let accessToken: String
    
    var resourceName: String { "oauth/verify" }
    var queryItems: [URLQueryItem]? { nil }
}

