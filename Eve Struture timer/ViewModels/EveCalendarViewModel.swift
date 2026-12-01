//
//  EveCalendarViewModel.swift
//  Eve Struture timer
//

import Foundation
import EazyRestClient

/// One connected character who can see a shared EVE calendar event.
struct EveCalendarAttendee: Identifiable, Hashable {
    let characterId: Int
    let characterName: String
    var response: String

    var id: Int { characterId }
}

/// Detail enrichment from the calendar event detail route.
struct EveCalendarDetailEnrichment: Hashable {
    let response: String
    let ownerType: String
    let ownerName: String
    let durationMinutes: Int
    let text: String
}

/// Row model for the EVE character calendar list (deduplicated by `eventId`).
struct EveCalendarListItem: Identifiable, Hashable {
    let eventId: Int
    let title: String
    let eventDate: Date
    let importance: Int
    var attendees: [EveCalendarAttendee]
    var macCalendarEventID: String?
    /// ESI `owner_type` from detail (`character`, `corporation`, `alliance`, …).
    var ownerType: String?
    var ownerName: String?
    /// Duration in minutes from ESI detail.
    var durationMinutes: Int?
    /// Raw ESI `text` (may contain HTML).
    var text: String?

    var id: Int { eventId }

    var isInMacCalendar: Bool { macCalendarEventID != nil }

    var isPast: Bool { eventDate < Date() }

    /// EventKit map key — shared across characters for the same ESI event.
    var eventKitMapKey: String { String(eventId) }

    /// Character used for detail fetch / EventKit add when any attendee works.
    var primaryCharacterId: Int {
        attendees.first?.characterId ?? 0
    }

    var characterNamesLabel: String {
        attendees.map(\.characterName).joined(separator: ", ")
    }

    var endDate: Date? {
        guard let durationMinutes else { return nil }
        return eventDate.addingTimeInterval(TimeInterval(durationMinutes * 60))
    }

    /// Plain-text description for detail UI and search.
    var plainDescription: String {
        guard let text else { return "" }
        return EveCalendarHTML.strip(text).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Localized kind label for the owner type badge, if known.
    var ownerKindLabel: String? {
        Self.ownerKindLabel(for: ownerType)
    }

    var ownerKindSystemImage: String {
        switch ownerType?.lowercased() {
        case "character": "person"
        case "corporation": "building.2"
        case "alliance": "shield"
        default: "globe"
        }
    }

    /// Compact list summary, e.g. "3 characters · 2 accepted".
    var attendeeSummaryLabel: String {
        let count = attendees.count
        let charactersPart = String(
            localized: LocalizedStringResource("Calendar Characters Count \(count)")
        )
        guard count > 0 else { return charactersPart }

        var parts: [String] = [charactersPart]
        let accepted = attendees.filter { $0.response == "accepted" }.count
        let tentative = attendees.filter { $0.response == "tentative" }.count
        let declined = attendees.filter { $0.response == "declined" }.count
        let pending = attendees.filter { $0.response == "not_responded" }.count
        if accepted > 0 {
            parts.append(
                String(localized: LocalizedStringResource("Calendar Accepted Count \(accepted)"))
            )
        }
        if tentative > 0 {
            parts.append(
                String(localized: LocalizedStringResource("Calendar Tentative Count \(tentative)"))
            )
        }
        if declined > 0 {
            parts.append(
                String(localized: LocalizedStringResource("Calendar Declined Count \(declined)"))
            )
        }
        if pending > 0 {
            parts.append(
                String(localized: LocalizedStringResource("Calendar Pending Count \(pending)"))
            )
        }
        return parts.joined(separator: " · ")
    }

    func matches(searchText: String) -> Bool {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }
        if title.localizedCaseInsensitiveContains(query) { return true }
        if attendees.contains(where: { $0.characterName.localizedCaseInsensitiveContains(query) }) {
            return true
        }
        if attendees.contains(where: {
            Self.responseLabel(for: $0.response).localizedCaseInsensitiveContains(query)
        }) {
            return true
        }
        if let ownerKindLabel, ownerKindLabel.localizedCaseInsensitiveContains(query) {
            return true
        }
        if let ownerName, ownerName.localizedCaseInsensitiveContains(query) {
            return true
        }
        if plainDescription.localizedCaseInsensitiveContains(query) {
            return true
        }
        return false
    }

    static func responseLabel(for raw: String) -> String {
        switch raw {
        case "accepted": String(localized: .calendarResponseAccepted)
        case "declined": String(localized: .calendarResponseDeclined)
        case "tentative": String(localized: .calendarResponseTentative)
        default: String(localized: .calendarResponseNotResponded)
        }
    }

    static func ownerKindLabel(for raw: String?) -> String? {
        switch raw?.lowercased() {
        case "character":
            String(localized: LocalizedStringResource("Calendar Owner Personal"))
        case "corporation":
            String(localized: LocalizedStringResource("Calendar Owner Corporation"))
        case "alliance":
            String(localized: LocalizedStringResource("Calendar Owner Alliance"))
        case "faction":
            String(localized: LocalizedStringResource("Calendar Owner Faction"))
        case "eve_server":
            String(localized: LocalizedStringResource("Calendar Owner EVE"))
        default:
            nil
        }
    }

    mutating func applyEnrichment(_ enrichment: EveCalendarDetailEnrichment) {
        if ownerType == nil {
            ownerType = enrichment.ownerType
            ownerName = enrichment.ownerName
        }
        if durationMinutes == nil {
            durationMinutes = enrichment.durationMinutes
        }
        if text == nil {
            text = enrichment.text
        }
    }
}

enum EveCalendarHTML {
    static func strip(_ string: String) -> String {
        string
            .replacingOccurrences(of: "<br>", with: "\n", options: .caseInsensitive)
            .replacingOccurrences(of: "<br/>", with: "\n", options: .caseInsensitive)
            .replacingOccurrences(of: "<br />", with: "\n", options: .caseInsensitive)
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
    }
}

/// Month/year section for the calendar list (nearest events first within each month).
struct EveCalendarMonthSection: Identifiable, Hashable {
    let year: Int
    let month: Int
    let events: [EveCalendarListItem]

    var id: String { "\(year)-\(month)" }

    var title: String {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = 1
        guard let date = Calendar.current.date(from: components) else {
            return "\(month)/\(year)"
        }
        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.setLocalizedDateFormatFromTemplate("MMMM yyyy")
        return formatter.string(from: date)
    }
}

@MainActor
final class EveCalendarViewModel: ObservableObject {
    @Published private(set) var events: [EveCalendarListItem] = []
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    /// Events grouped by month/year, ordered chronologically (nearest month first).
    func monthSections(matching searchText: String = "") -> [EveCalendarMonthSection] {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered: [EveCalendarListItem]
        if trimmed.isEmpty {
            filtered = events
        } else {
            filtered = events.filter { $0.matches(searchText: trimmed) }
        }

        let calendar = Calendar.current
        let grouped = Dictionary(grouping: filtered) { event -> DateComponents in
            calendar.dateComponents([.year, .month], from: event.eventDate)
        }
        return grouped.keys
            .sorted {
                let lhs = ($0.year ?? 0, $0.month ?? 0)
                let rhs = ($1.year ?? 0, $1.month ?? 0)
                return lhs < rhs
            }
            .compactMap { components in
                guard let year = components.year, let month = components.month,
                      let sectionEvents = grouped[components] else { return nil }
                return EveCalendarMonthSection(
                    year: year,
                    month: month,
                    events: sectionEvents.sorted { $0.eventDate < $1.eventDate }
                )
            }
    }

    private static let mapDefaultsKey = "EveCalendarEventKitMap"
    private static let esiClient = EazyRestClient(baseURL: "https://esi.evetech.net/")

    private var eventKitMap: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: Self.mapDefaultsKey) as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: Self.mapDefaultsKey) }
    }

    /// Loads and merges calendar events for every visible connected character.
    /// Shared corp/alliance invites share the same `event_id` and are shown once.
    func refresh(using accountStore: CharacterAccountStore) async {
        let visible = accountStore.visibleCalendarAccounts
        guard !visible.isEmpty else {
            events = []
            errorMessage = nil
            return
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        var byEventId: [Int: EveCalendarListItem] = [:]
        var failures: [String] = []
        var reauthNeeded: [String] = []
        let map = eventKitMap
        let now = Date()

        for account in visible {
            if Task.isCancelled { return }

            guard accountStore.accessToken(for: account.id) != nil else {
                reauthNeeded.append(account.name)
                continue
            }

            do {
                let summaries = try await fetchSummaries(
                    characterId: account.id,
                    accountStore: accountStore
                )
                // Corp/alliance invites often have a stale `event_response` on the list
                // endpoint; detail is short-cached and matches in-game better.
                let detailsByEventId = await fetchDetailEnrichments(
                    for: summaries,
                    characterId: account.id,
                    accountStore: accountStore
                )
                for summary in summaries {
                    guard let date = summary.eventDate, date >= now else { continue }
                    let enrichment = detailsByEventId[summary.event_id]
                    let canonical = enrichment?.response ?? summary.canonicalResponse
                    Log.debug(
                        "Calendar \(account.name) event \(summary.event_id) list=\(summary.event_response ?? "nil") detail=\(enrichment?.response ?? "n/a") owner=\(enrichment?.ownerType ?? "n/a") → \(canonical)"
                    )
                    let attendee = EveCalendarAttendee(
                        characterId: account.id,
                        characterName: account.name,
                        response: canonical
                    )
                    if var existing = byEventId[summary.event_id] {
                        if let idx = existing.attendees.firstIndex(where: { $0.characterId == attendee.characterId }) {
                            existing.attendees[idx].response = attendee.response
                        } else {
                            existing.attendees.append(attendee)
                            existing.attendees.sort {
                                $0.characterName.localizedCaseInsensitiveCompare($1.characterName) == .orderedAscending
                            }
                        }
                        if let enrichment {
                            existing.applyEnrichment(enrichment)
                        }
                        byEventId[summary.event_id] = existing
                    } else {
                        let macId = Self.resolveMacCalendarID(
                            eventId: summary.event_id,
                            characterId: account.id,
                            map: map
                        )
                        byEventId[summary.event_id] = EveCalendarListItem(
                            eventId: summary.event_id,
                            title: summary.title ?? "Event \(summary.event_id)",
                            eventDate: date,
                            importance: summary.importance ?? 0,
                            attendees: [attendee],
                            macCalendarEventID: macId,
                            ownerType: enrichment?.ownerType,
                            ownerName: enrichment?.ownerName,
                            durationMinutes: enrichment?.durationMinutes,
                            text: enrichment?.text
                        )
                    }
                }
            } catch {
                Log.error("Failed to load calendar for \(account.name): \(error)")
                if case EveOAuth2Error.invalidGrant = error {
                    reauthNeeded.append(account.name)
                } else {
                    failures.append(account.name)
                }
            }
        }

        events = byEventId.values.sorted { $0.eventDate < $1.eventDate }
        if !reauthNeeded.isEmpty {
            errorMessage = String(localized: .eveSessionExpiredFor(reauthNeeded.joined(separator: ", ")))
        } else if events.isEmpty, !failures.isEmpty {
            errorMessage = String(localized: .failedToLoadEveCalendarFor(failures.joined(separator: ", ")))
        } else if !failures.isEmpty {
            errorMessage = nil
            Log.warning("Partial calendar load failures: \(failures.joined(separator: ", "))")
        } else {
            errorMessage = nil
        }
    }

    private static func resolveMacCalendarID(
        eventId: Int,
        characterId: Int,
        map: [String: String]
    ) -> String? {
        if let id = map[String(eventId)] { return id }
        // Legacy per-character keys from before deduplication.
        return map["\(characterId)-\(eventId)"]
    }

    /// Resolves per-event responses + owner via the detail route (better for corp invites).
    private func fetchDetailEnrichments(
        for summaries: [EveCalendarEventSummary],
        characterId: Int,
        accountStore: CharacterAccountStore
    ) async -> [Int: EveCalendarDetailEnrichment] {
        let upcoming = summaries.filter { summary in
            guard let date = summary.eventDate else { return false }
            return date >= Date()
        }
        guard !upcoming.isEmpty else { return [:] }

        let token: String
        do {
            token = try await withValidAccessToken(characterId: characterId, accountStore: accountStore) { $0 }
        } catch {
            Log.warning("No token to enrich calendar responses for \(characterId): \(error)")
            return [:]
        }

        return await withTaskGroup(
            of: (Int, EveCalendarDetailEnrichment)?.self,
            returning: [Int: EveCalendarDetailEnrichment].self
        ) { group in
            for summary in upcoming {
                group.addTask {
                    do {
                        let detail = try await Self.esiClient.send(
                            CharacterCalendarDetailRequest(
                                characterId: characterId,
                                eventId: summary.event_id,
                                accessToken: token
                            )
                        )
                        return (
                            summary.event_id,
                            EveCalendarDetailEnrichment(
                                response: detail.canonicalResponse,
                                ownerType: detail.owner_type,
                                ownerName: detail.owner_name,
                                durationMinutes: detail.duration,
                                text: detail.text
                            )
                        )
                    } catch {
                        Log.warning(
                            "Detail response fetch failed for event \(summary.event_id) char \(characterId): \(error)"
                        )
                        return nil
                    }
                }
            }
            var results: [Int: EveCalendarDetailEnrichment] = [:]
            for await item in group {
                if let item {
                    results[item.0] = item.1
                }
            }
            return results
        }
    }

    private func fetchSummaries(
        characterId: Int,
        accountStore: CharacterAccountStore
    ) async throws -> [EveCalendarEventSummary] {
        guard let accessToken = accountStore.accessToken(for: characterId) else {
            throw NSError(
                domain: "EveCalendarViewModel",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Missing access token"]
            )
        }
        let request = CharacterCalendarListRequest(
            characterId: characterId,
            accessToken: accessToken,
            fromEvent: nil
        )
        do {
            return try await Self.esiClient.send(request)
        } catch {
            guard Self.isUnauthorized(error) else { throw error }
            let newToken = try await accountStore.refreshAccessToken(for: characterId)
            let retry = CharacterCalendarListRequest(
                characterId: characterId,
                accessToken: newToken,
                fromEvent: nil
            )
            return try await Self.esiClient.send(retry)
        }
    }

    private static func isUnauthorized(_ error: Error) -> Bool {
        if case EazyRestError.serverError(let code) = error {
            return code == 401
        }
        if case CharacterCalendarRespondError.serverError(let code) = error {
            return code == 401
        }
        return false
    }

    /// Runs an ESI call; on 401 refreshes that character's token once and retries.
    private func withValidAccessToken<T>(
        characterId: Int,
        accountStore: CharacterAccountStore,
        operation: (String) async throws -> T
    ) async throws -> T {
        guard let token = accountStore.accessToken(for: characterId) else {
            throw NSError(
                domain: "EveCalendarViewModel",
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

    func addToMacCalendar(
        item: EveCalendarListItem,
        characterId: Int,
        accountStore: CharacterAccountStore
    ) async throws {
        let detail = try await withValidAccessToken(characterId: characterId, accountStore: accountStore) { token in
            try await Self.esiClient.send(
                CharacterCalendarDetailRequest(
                    characterId: characterId,
                    eventId: item.eventId,
                    accessToken: token
                )
            )
        }
        guard let start = detail.startDate, let end = detail.endDate else {
            throw CalendarError.noDefaultCalendar
        }

        try await CalendarStore.shared.ensureFullAccess()
        let notes = Self.notes(from: detail, characterNames: item.characterNamesLabel)
        let identifier = try CalendarStore.shared.addEvent(
            title: detail.title,
            start: start,
            end: end,
            notes: notes
        )

        var map = eventKitMap
        map[item.eventKitMapKey] = identifier
        for attendee in item.attendees {
            map.removeValue(forKey: "\(attendee.characterId)-\(item.eventId)")
        }
        eventKitMap = map

        if let index = events.firstIndex(where: { $0.id == item.id }) {
            events[index].macCalendarEventID = identifier
        }
    }

    func removeFromMacCalendar(item: EveCalendarListItem) async throws {
        guard let identifier = item.macCalendarEventID else { return }
        try await CalendarStore.shared.ensureFullAccess()
        try CalendarStore.shared.removeEvent(identifier: identifier)

        var map = eventKitMap
        map.removeValue(forKey: item.eventKitMapKey)
        for attendee in item.attendees {
            map.removeValue(forKey: "\(attendee.characterId)-\(item.eventId)")
        }
        eventKitMap = map

        if let index = events.firstIndex(where: { $0.id == item.id }) {
            events[index].macCalendarEventID = nil
        }
    }

    func respond(
        to item: EveCalendarListItem,
        asCharacter characterId: Int,
        with response: EveCalendarInvitationResponse,
        accountStore: CharacterAccountStore
    ) async throws {
        let characterName = item.attendees.first(where: { $0.characterId == characterId })?.characterName
            ?? String(characterId)
        Log.info("Responding \(response.rawValue) to event \(item.eventId) as \(characterName) (\(characterId))")

        try await withValidAccessToken(characterId: characterId, accountStore: accountStore) { token in
            try await CharacterCalendarRespondClient.respond(
                characterId: characterId,
                eventId: item.eventId,
                accessToken: token,
                response: response
            )
        }

        // Optimistic UI — corp/alliance event detail is often cached stale and would
        // otherwise clobber Accept back to Declined within ~1s.
        applyResponse(response.rawValue, eventId: item.eventId, characterId: characterId)

        let confirmed = await confirmResponse(
            eventId: item.eventId,
            characterId: characterId,
            expected: response.rawValue,
            accountStore: accountStore
        )
        if let confirmed {
            applyResponse(confirmed, eventId: item.eventId, characterId: characterId)
            if confirmed != response.rawValue {
                Log.error(
                    "ESI still reports \(confirmed) after PUT \(response.rawValue) for event \(item.eventId) character \(characterId)"
                )
                throw CharacterCalendarRespondError.responseNotApplied(
                    expected: response.rawValue,
                    actual: confirmed
                )
            }
        } else {
            Log.warning(
                "Could not confirm calendar response for event \(item.eventId); keeping \(response.rawValue)"
            )
        }
    }

    /// Polls detail + attendees until ESI reflects the PUT (corp events are slow/cached).
    /// Returns nil if confirmation could not be read (keep optimistic value).
    private func confirmResponse(
        eventId: Int,
        characterId: Int,
        expected: String,
        accountStore: CharacterAccountStore
    ) async -> String? {
        var lastSeen: String?
        for attempt in 1...6 {
            let delayNanoseconds = UInt64(attempt) * 700_000_000 // 0.7s, 1.4s, … ~16s total
            try? await Task.sleep(nanoseconds: delayNanoseconds)

            do {
                let fromDetail = try await withValidAccessToken(
                    characterId: characterId,
                    accountStore: accountStore
                ) { token in
                    try await Self.esiClient.send(
                        CharacterCalendarDetailRequest(
                            characterId: characterId,
                            eventId: eventId,
                            accessToken: token
                        )
                    ).canonicalResponse
                }
                lastSeen = fromDetail
                Log.info(
                    "Confirm detail attempt \(attempt) event \(eventId) char \(characterId): \(fromDetail) (wanted \(expected))"
                )
                if fromDetail == expected { return fromDetail }

                // Attendees list is authoritative per character for corp/alliance invites.
                let attendees = try await withValidAccessToken(
                    characterId: characterId,
                    accountStore: accountStore
                ) { token in
                    try await Self.esiClient.send(
                        CharacterCalendarAttendeesRequest(
                            characterId: characterId,
                            eventId: eventId,
                            accessToken: token
                        )
                    )
                }
                if let mine = attendees.first(where: { $0.character_id == characterId }) {
                    let fromAttendee = mine.canonicalResponse
                    lastSeen = fromAttendee
                    Log.info(
                        "Confirm attendees attempt \(attempt) event \(eventId) char \(characterId): \(fromAttendee) (wanted \(expected))"
                    )
                    if fromAttendee == expected { return fromAttendee }
                }
            } catch {
                Log.warning("Confirm attempt \(attempt) failed for event \(eventId): \(error)")
            }
        }
        return lastSeen
    }

    private func applyResponse(_ response: String, eventId: Int, characterId: Int) {
        let canonical = EveCalendarResponseNormalization.canonical(response)
        guard let index = events.firstIndex(where: { $0.eventId == eventId }),
              let attendeeIndex = events[index].attendees.firstIndex(where: { $0.characterId == characterId })
        else { return }
        var updated = events[index]
        updated.attendees[attendeeIndex].response = canonical
        events[index] = updated
    }

    private static func notes(from detail: EveCalendarEventDetail, characterNames: String) -> String {
        var parts: [String] = []
        parts.append("Characters: \(characterNames)")
        parts.append("Owner: \(detail.owner_name) (\(detail.owner_type))")
        let cleaned = EveCalendarHTML.strip(detail.text)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleaned.isEmpty {
            parts.append(cleaned)
        }
        return parts.joined(separator: "\n\n")
    }
}
