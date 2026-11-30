//
//  CharacterAccountStore.swift
//  Eve Struture timer
//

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
        accounts = rows.map {
            CharacterAccountSnapshot(
                id: $0.id,
                name: $0.name,
                isCalendarVisible: $0.isCalendarVisible,
                hasStructureAccess: $0.hasStructureAccess
            )
        }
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
                    self.loginError = error
                    Log.error("Login failed: \(error)")
                }
            }
        }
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
                isCalendarVisible: true
            )
            modelContext.insert(placeholder)
            saveContext()
        }
        Task {
            if let info = try? await verifyCharacter(accessToken: legacy.accessToken) {
                if let character = fetchCharacter(id: info.id) {
                    character.name = info.name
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

        if let existing = fetchCharacter(id: info.id) {
            existing.name = info.name
        } else {
            let character = CharacterData(
                id: info.id,
                name: info.name,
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
        guard let token = tokenStore.accessToken(for: characterId) else { return }
        isCheckingStructureAccess = true
        defer { isCheckingStructureAccess = false }
        do {
            let roleResponse = try await Self.esiClient.send(
                CorporationRoleRequest(characterId: characterId, accessToken: token)
            )
            let required: Set<String> = ["Station_Manager", "Director"]
            let hasAccess = !required.isDisjoint(with: roleResponse.allRoles)
            if let character = fetchCharacter(id: characterId) {
                character.hasStructureAccess = hasAccess
                saveContext()
                reloadAccounts()
            }
        } catch {
            Log.error("Failed to fetch corporation roles for \(characterId): \(error)")
        }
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
