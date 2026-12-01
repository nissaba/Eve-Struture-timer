//
//  StructureReinforcementViewModel.swift
//  Eve Struture timer
//

import Foundation
import EazyRestClient

/// One connected character who can see a corporation structure timer.
struct ESIStructureViewer: Identifiable, Hashable {
    let characterId: Int
    let characterName: String

    var id: Int { characterId }
}

/// Deduplicated ESI structure reinforcement row (not persisted).
struct ESIStructureListItem: Identifiable, Hashable {
    let structureId: Int64
    let name: String
    let systemName: String
    let state: String
    let dueDate: Date
    let isDefence: Bool
    var viewers: [ESIStructureViewer]

    var id: Int64 { structureId }

    var isPastDue: Bool { dueDate < Date() }

    var characterNamesLabel: String {
        viewers.map(\.characterName).joined(separator: ", ")
    }

    func matches(searchText: String) -> Bool {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }
        if name.localizedCaseInsensitiveContains(query) { return true }
        if systemName.localizedCaseInsensitiveContains(query) { return true }
        if state.localizedCaseInsensitiveContains(query) { return true }
        if viewers.contains(where: { $0.characterName.localizedCaseInsensitiveContains(query) }) {
            return true
        }
        let kind = isDefence
            ? String(localized: .defence)
            : String(localized: .offence)
        if kind.localizedCaseInsensitiveContains(query) { return true }
        if String(localized: LocalizedStringResource("ESI")).localizedCaseInsensitiveContains(query) {
            return true
        }
        return false
    }

    static func isDefenceState(_ state: String) -> Bool {
        let lowered = state.lowercased()
        return lowered.contains("reinforce")
            || lowered == "armor_vulnerable"
            || lowered == "hull_vulnerable"
    }
}

/// Manual timer or live ESI structure row for the Renforcements list.
enum ReinforcementListEntry: Identifiable {
    case manual(ReinforcementTimeEvent)
    case esi(ESIStructureListItem)

    var id: String {
        switch self {
        case .manual(let event):
            "manual-\(String(describing: event.persistentModelID))"
        case .esi(let item):
            "esi-\(item.structureId)"
        }
    }

    var dueDate: Date {
        switch self {
        case .manual(let event): event.dueDate
        case .esi(let item): item.dueDate
        }
    }

    func matches(searchText: String) -> Bool {
        switch self {
        case .manual(let event): event.matches(searchText: searchText)
        case .esi(let item): item.matches(searchText: searchText)
        }
    }
}

@MainActor
final class StructureReinforcementViewModel: ObservableObject {
    @Published private(set) var structures: [ESIStructureListItem] = []
    @Published private(set) var isLoading = false
    /// Actionable / empty-state error (reauth or total failure with no cached rows).
    @Published var errorMessage: String?
    /// Non-blocking footnote when some characters failed but others succeeded.
    @Published private(set) var partialFailureMessage: String?

    private static let esiClient = EazyRestClient(baseURL: "https://esi.evetech.net/")
    private var systemNameCache: [Int: String] = [:]

    func refresh(using accountStore: CharacterAccountStore) async {
        let visible = accountStore.visibleCalendarAccounts
        guard !visible.isEmpty else {
            structures = []
            errorMessage = nil
            partialFailureMessage = nil
            return
        }

        isLoading = true
        // Keep previous structures until a successful replacement (network resilience).
        errorMessage = nil
        partialFailureMessage = nil
        defer { isLoading = false }

        var byStructureId: [Int64: ESIStructureListItem] = [:]
        var failures: [String] = []
        var reauthNeeded: [String] = []
        var anySuccess = false
        let now = Date()

        for account in visible {
            if Task.isCancelled { return }

            guard accountStore.accessToken(for: account.id) != nil else {
                reauthNeeded.append(account.name)
                continue
            }

            do {
                let corporationId = try await accountStore.ensureCorporationID(for: account.id)
                let page = try await fetchAllStructures(
                    corporationId: corporationId,
                    characterId: account.id,
                    accountStore: accountStore
                )
                anySuccess = true
                if !account.hasStructureAccess {
                    accountStore.setStructureAccess(true, for: account.id)
                }

                let viewer = ESIStructureViewer(
                    characterId: account.id,
                    characterName: account.name
                )

                for info in page {
                    guard let endString = info.state_timer_end,
                          let due = ESIDateParsing.parse(endString),
                          due >= now
                    else { continue }

                    let systemName = await resolveSystemName(
                        systemId: info.system_id,
                        characterId: account.id,
                        accountStore: accountStore
                    )
                    let name = (info.name?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap {
                        $0.isEmpty ? nil : $0
                    } ?? String(
                        localized: LocalizedStringResource(
                            "ESI Structure Fallback Name \(info.structure_id)"
                        )
                    )

                    if var existing = byStructureId[info.structure_id] {
                        if !existing.viewers.contains(where: { $0.characterId == viewer.characterId }) {
                            existing.viewers.append(viewer)
                            existing.viewers.sort {
                                $0.characterName.localizedCaseInsensitiveCompare($1.characterName)
                                    == .orderedAscending
                            }
                        }
                        byStructureId[info.structure_id] = existing
                    } else {
                        byStructureId[info.structure_id] = ESIStructureListItem(
                            structureId: info.structure_id,
                            name: name,
                            systemName: systemName,
                            state: info.state,
                            dueDate: due,
                            isDefence: ESIStructureListItem.isDefenceState(info.state),
                            viewers: [viewer]
                        )
                    }
                }
            } catch {
                Log.error("Failed to load structures for \(account.name): \(error)")
                if case EveOAuth2Error.invalidGrant = error {
                    reauthNeeded.append(account.name)
                } else if Self.isForbidden(error) {
                    accountStore.setStructureAccess(false, for: account.id)
                    Log.info("Structure access denied for \(account.name); skipping silently")
                } else if Self.isNotFound(error) {
                    Log.warning("Structure/corp not found for \(account.name): \(error)")
                    failures.append(account.name)
                } else {
                    failures.append(account.name)
                }
            }
        }

        if anySuccess || !byStructureId.isEmpty {
            structures = byStructureId.values.sorted { $0.dueDate < $1.dueDate }
        }
        // else: keep previous `structures` on total network failure

        if !reauthNeeded.isEmpty {
            errorMessage = String(localized: .eveSessionExpiredFor(reauthNeeded.joined(separator: ", ")))
            partialFailureMessage = nil
        } else if !anySuccess, structures.isEmpty, !failures.isEmpty {
            let names = failures.joined(separator: ", ")
            errorMessage = String(
                localized: LocalizedStringResource("Failed to Load ESI Structures For \(names)")
            )
            partialFailureMessage = nil
        } else if !failures.isEmpty {
            errorMessage = nil
            let names = failures.joined(separator: ", ")
            partialFailureMessage = String(
                localized: LocalizedStringResource("ESI Structures Partial Failure \(names)")
            )
            Log.warning("Partial structure load failures: \(names)")
        } else {
            errorMessage = nil
            partialFailureMessage = nil
        }
    }

    private func fetchAllStructures(
        corporationId: Int,
        characterId: Int,
        accountStore: CharacterAccountStore
    ) async throws -> [StructureInfo] {
        var all: [StructureInfo] = []
        var page = 1
        while true {
            let batch = try await withValidAccessToken(
                characterId: characterId,
                accountStore: accountStore
            ) { token in
                try await Self.esiClient.send(
                    StrutureInfoRequest(
                        corporationId: corporationId,
                        accessToken: token,
                        page: page,
                        datasource: "tranquility"
                    )
                )
            }
            if batch.isEmpty { break }
            all.append(contentsOf: batch)
            if batch.count < 1000 { break }
            page += 1
            if page > 50 { break }
        }
        return all
    }

    private func resolveSystemName(
        systemId: Int,
        characterId: Int,
        accountStore: CharacterAccountStore
    ) async -> String {
        if let cached = systemNameCache[systemId] {
            return cached
        }
        do {
            let response = try await withValidAccessToken(
                characterId: characterId,
                accountStore: accountStore
            ) { token in
                try await Self.esiClient.send(
                    UniverseSystemRequest(systemId: systemId, accessToken: token)
                )
            }
            systemNameCache[systemId] = response.name
            return response.name
        } catch {
            Log.warning("Failed to resolve system \(systemId): \(error)")
            return String(
                localized: LocalizedStringResource("ESI System Fallback Name \(systemId)")
            )
        }
    }

    private func withValidAccessToken<T>(
        characterId: Int,
        accountStore: CharacterAccountStore,
        operation: (String) async throws -> T
    ) async throws -> T {
        guard let token = accountStore.accessToken(for: characterId) else {
            throw NSError(
                domain: "StructureReinforcementViewModel",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Missing access token"]
            )
        }
        do {
            return try await operation(token)
        } catch {
            guard Self.isUnauthorized(error) else { throw error }
            Log.info("Access token expired for \(characterId); refreshing and retrying")
            let newToken = try await accountStore.refreshAccessToken(for: characterId)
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

    private static func isNotFound(_ error: Error) -> Bool {
        if case EazyRestError.serverError(let code) = error {
            return code == 404
        }
        return false
    }
}
