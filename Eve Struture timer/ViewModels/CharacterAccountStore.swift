//
//  CharacterAccountStore.swift
//  Eve Struture timer
//

import AuthenticationServices
import Foundation
import SwiftData
import EazyRestClient

/// Owns connected EVE characters (SwiftData) and their OAuth tokens (Keychain).
@MainActor
final class CharacterAccountStore: ObservableObject {
    @Published private(set) var accounts: [CharacterAccountSnapshot] = []
    @Published var isLoggingIn = false
    @Published var loginError: Error?
    @Published var showRoleAlert = false
    @Published var isCheckingStructureAccess = false

    private let modelContext: ModelContext
    private let tokenStore = KeychainTokenStore()
    private let oauthClient = EveOAuth2Client()
    /// One in-flight refresh per character — EVE rotates refresh tokens; concurrent refreshes log the character out.
    private var refreshTasks: [Int: Task<String, Error>] = [:]

    private static let ssoClient = EazyRestClient(baseURL: "https://login.eveonline.com/")
    private static let esiClient = EazyRestClient(baseURL: "https://esi.evetech.net/")

    var hasAnyAccount: Bool { !accounts.isEmpty }

    var visibleCalendarAccounts: [CharacterAccountSnapshot] {
        accounts.filter(\.isCalendarVisible)
    }

    /// True if any connected character has structure manager access.
    var hasStructureAccess: Bool {
        accounts.contains(where: \.hasStructureAccess)
    }

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
        migrateLegacyIfNeeded()
        reloadAccounts()
        Task { await refreshStructureAccessForAll() }
    }

    // MARK: - Accounts

    func reloadAccounts() {
        let descriptor = FetchDescriptor<CharacterData>(
            sortBy: [SortDescriptor(\.addedAt, order: .forward)]
        )
        let rows = (try? modelContext.fetch(descriptor)) ?? []
        var needsPortraitBackfill = false
        for row in rows where row.portraitURL == nil {
            row.portraitURL = EveImageServer.characterPortraitURL(characterId: row.id)
            needsPortraitBackfill = true
        }
        if needsPortraitBackfill {
            try? modelContext.save()
        }
        accounts = rows.map {
            CharacterAccountSnapshot(
                id: $0.id,
                name: $0.name,
                portraitURL: $0.portraitURL,
                corporationID: $0.corporationID,
                isCalendarVisible: $0.isCalendarVisible,
                hasStructureAccess: $0.hasStructureAccess
            )
        }
    }

    /// Updates cached Station Manager / Director flag (e.g. after a 403 on structures).
    func setStructureAccess(_ hasAccess: Bool, for characterId: Int) {
        guard let character = fetchCharacter(id: characterId) else { return }
        guard character.hasStructureAccess != hasAccess else { return }
        character.hasStructureAccess = hasAccess
        saveContext()
        reloadAccounts()
    }

    /// Returns a persisted corporation id, fetching from ESI when missing.
    func ensureCorporationID(for characterId: Int) async throws -> Int {
        if let existing = fetchCharacter(id: characterId)?.corporationID {
            return existing
        }
        return try await refreshCorporationInfo(for: characterId)
    }

    func accessToken(for characterId: Int) -> String? {
        tokenStore.accessToken(for: characterId)
    }

    func setCalendarVisible(_ visible: Bool, for characterId: Int) {
        guard let character = fetchCharacter(id: characterId) else { return }
        character.isCalendarVisible = visible
        saveContext()
        reloadAccounts()
    }

    func removeAccount(characterId: Int) {
        tokenStore.deleteTokens(for: characterId)
        if let character = fetchCharacter(id: characterId) {
            modelContext.delete(character)
            saveContext()
        }
        reloadAccounts()
        Log.info("Removed EVE account \(characterId)")
    }

    func removeAllAccounts() {
        for account in accounts {
            tokenStore.deleteTokens(for: account.id)
        }
        let descriptor = FetchDescriptor<CharacterData>()
        if let rows = try? modelContext.fetch(descriptor) {
            for row in rows {
                modelContext.delete(row)
            }
            saveContext()
        }
        reloadAccounts()
    }

    // MARK: - SSO

    /// Adds or refreshes a character via EVE SSO.
    func addCharacter() {
        isLoggingIn = true
        loginError = nil
        oauthClient.signIn { [weak self] result in
            guard let self else { return }
            Task { @MainActor in
                self.isLoggingIn = false
                switch result {
                case .success(let tokens):
                    do {
                        try await self.completeSignIn(
                            accessToken: tokens.accessToken,
                            refreshToken: tokens.refreshToken
                        )
                        self.loginError = nil
                        Log.info("Character added/updated via SSO")
                    } catch {
                        self.loginError = error
                        Log.error("Failed to complete SSO: \(error)")
                    }
                case .failure(let error):
                    // User dismissed the SSO sheet — not a sticky menu error.
                    if Self.isUserCancellation(error) {
                        self.loginError = nil
                        Log.info("SSO cancelled by user")
                    } else {
                        self.loginError = error
                        Log.error("Login failed: \(error)")
                    }
                }
            }
        }
    }

    /// Clears a presented SSO error after the UI has shown it (alert / banner).
    func clearLoginError() {
        loginError = nil
    }

    private static func isUserCancellation(_ error: Error) -> Bool {
        if let oauth = error as? EveOAuth2Error,
           case .authenticationFailed(let underlying) = oauth {
            return isUserCancellation(underlying)
        }
        let ns = error as NSError
        return ns.domain == ASWebAuthenticationSessionError.errorDomain
            && ns.code == ASWebAuthenticationSessionError.canceledLogin.rawValue
    }

    func refreshAccessToken(for characterId: Int) async throws -> String {
        if let existing = refreshTasks[characterId] {
            return try await existing.value
        }

        let task = Task<String, Error> { @MainActor in
            defer { self.refreshTasks[characterId] = nil }

            guard let refresh = self.tokenStore.refreshToken(for: characterId) else {
                throw NSError(
                    domain: "CharacterAccountStore",
                    code: -1,
                    userInfo: [NSLocalizedDescriptionKey: "No refresh token available"]
                )
            }

            return try await withCheckedThrowingContinuation { continuation in
                self.oauthClient.refreshAccessToken(refreshToken: refresh) { result in
                    Task { @MainActor in
                        switch result {
                        case .success(let tokens):
                            // Always persist rotated refresh token before returning.
                            self.tokenStore.save(
                                accessToken: tokens.accessToken,
                                refreshToken: tokens.refreshToken ?? refresh,
                                characterId: characterId
                            )
                            continuation.resume(returning: tokens.accessToken)
                        case .failure(let error):
                            if case EveOAuth2Error.invalidGrant = error {
                                // Dead refresh token — clear so UI can ask for re-login.
                                self.tokenStore.deleteTokens(for: characterId)
                                Log.warning("Cleared invalid tokens for character \(characterId)")
                            }
                            continuation.resume(throwing: error)
                        }
                    }
                }
            }
        }

        refreshTasks[characterId] = task
        return try await task.value
    }

    // MARK: - Private

    private func migrateLegacyIfNeeded() {
        guard let legacy = tokenStore.migrateLegacySingleAccountIfNeeded() else { return }
        if fetchCharacter(id: legacy.characterId) == nil {
            let placeholder = CharacterData(
                id: legacy.characterId,
                name: "Character \(legacy.characterId)",
                portraitURL: EveImageServer.characterPortraitURL(characterId: legacy.characterId),
                isCalendarVisible: true
            )
            modelContext.insert(placeholder)
            saveContext()
        }
        Task {
            if let info = try? await verifyCharacter(accessToken: legacy.accessToken) {
                if let character = fetchCharacter(id: info.id) {
                    character.name = info.name
                    character.portraitURL = EveImageServer.characterPortraitURL(characterId: info.id)
                    saveContext()
                    reloadAccounts()
                }
            }
            await refreshStructureAccess(for: legacy.characterId)
        }
    }

    private func completeSignIn(accessToken: String, refreshToken: String?) async throws {
        let info = try await verifyCharacter(accessToken: accessToken)
        tokenStore.save(
            accessToken: accessToken,
            refreshToken: refreshToken,
            characterId: info.id
        )

        let portrait = EveImageServer.characterPortraitURL(characterId: info.id)
        if let existing = fetchCharacter(id: info.id) {
            existing.name = info.name
            existing.portraitURL = portrait
        } else {
            let character = CharacterData(
                id: info.id,
                name: info.name,
                portraitURL: portrait,
                isCalendarVisible: true
            )
            modelContext.insert(character)
        }
        saveContext()
        reloadAccounts()
        await refreshStructureAccess(for: info.id)
    }

    private func verifyCharacter(accessToken: String) async throws -> (id: Int, name: String) {
        let request = SSOVerifyRequest(accessToken: accessToken)
        let response = try await Self.ssoClient.send(request)
        return (response.CharacterID, response.CharacterName)
    }

    private func refreshStructureAccessForAll() async {
        for account in accounts {
            await refreshStructureAccess(for: account.id)
        }
    }

    private func refreshStructureAccess(for characterId: Int) async {
        guard tokenStore.accessToken(for: characterId) != nil else { return }
        isCheckingStructureAccess = true
        defer { isCheckingStructureAccess = false }
        do {
            _ = try await refreshCorporationInfo(for: characterId)
        } catch {
            Log.error("Failed to fetch corporation info for \(characterId): \(error)")
        }
        do {
            let roleResponse = try await withValidAccessToken(characterId: characterId) { token in
                try await Self.esiClient.send(
                    CorporationRoleRequest(characterId: characterId, accessToken: token)
                )
            }
            let required: Set<String> = ["Station_Manager", "Director"]
            let hasAccess = !required.isDisjoint(with: roleResponse.allRoles)
            if let character = fetchCharacter(id: characterId) {
                character.hasStructureAccess = hasAccess
                saveContext()
                reloadAccounts()
            }
        } catch {
            if Self.isForbidden(error) {
                setStructureAccess(false, for: characterId)
                Log.info("No structure roles for \(characterId) (403)")
            } else {
                Log.error("Failed to fetch corporation roles for \(characterId): \(error)")
            }
        }
    }

    @discardableResult
    private func refreshCorporationInfo(for characterId: Int) async throws -> Int {
        let info = try await withValidAccessToken(characterId: characterId) { token in
            try await Self.esiClient.send(
                CharacterPublicInfoRequest(characterId: characterId, accessToken: token)
            )
        }
        if let character = fetchCharacter(id: characterId) {
            character.corporationID = info.corporation_id
            if let name = info.name, !name.isEmpty {
                character.name = name
            }
            character.allianceID = info.alliance_id
            saveContext()
            reloadAccounts()
        }
        return info.corporation_id
    }

    /// Runs an ESI call; on 401 refreshes that character's token once and retries.
    private func withValidAccessToken<T>(
        characterId: Int,
        operation: (String) async throws -> T
    ) async throws -> T {
        guard let token = tokenStore.accessToken(for: characterId) else {
            throw NSError(
                domain: "CharacterAccountStore",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Missing access token"]
            )
        }
        do {
            return try await operation(token)
        } catch {
            guard Self.isUnauthorized(error) else { throw error }
            Log.info("Access token expired for \(characterId); refreshing and retrying")
            let newToken = try await refreshAccessToken(for: characterId)
            return try await operation(newToken)
        }
    }

    private static func isUnauthorized(_ error: Error) -> Bool {
        if case EazyRestError.serverError(let code) = error {
            return code == 401
        }
        return false
    }

    private static func isForbidden(_ error: Error) -> Bool {
        if case EazyRestError.serverError(let code) = error {
            return code == 403
        }
        return false
    }

    private func fetchCharacter(id: Int) -> CharacterData? {
        let characterId = id
        let descriptor = FetchDescriptor<CharacterData>(
            predicate: #Predicate { $0.id == characterId }
        )
        return try? modelContext.fetch(descriptor).first
    }

    private func saveContext() {
        do {
            try modelContext.save()
        } catch {
            Log.error("Failed to save character accounts: \(error)")
        }
    }
}

// MARK: - SSO Verify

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
