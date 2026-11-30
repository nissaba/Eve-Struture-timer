//
//  EveCalendarViewModel.swift
//  Eve Struture timer
//

import Foundation
import EazyRestClient

/// Row model for the EVE character calendar list.
struct EveCalendarListItem: Identifiable, Hashable {
    let eventId: Int
    let title: String
    let eventDate: Date
    let importance: Int
    var response: String
    var macCalendarEventID: String?

    var id: Int { eventId }

    var isInMacCalendar: Bool { macCalendarEventID != nil }

    var isPast: Bool { eventDate < Date() }
}

@MainActor
final class EveCalendarViewModel: ObservableObject {
    @Published private(set) var events: [EveCalendarListItem] = []
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    private static let mapDefaultsKey = "EveCalendarEventKitMap"
    private static let esiClient = EazyRestClient(baseURL: "https://esi.evetech.net/latest/")

    private var eventKitMap: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: Self.mapDefaultsKey) as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: Self.mapDefaultsKey) }
    }

    func refresh(characterID: Int?, accessToken: String?) async {
        guard let characterID, let accessToken, !accessToken.isEmpty else {
            events = []
            errorMessage = nil
            return
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        let request = CharacterCalendarListRequest(
            characterId: characterID,
            accessToken: accessToken,
            fromEvent: nil
        )

        do {
            let summaries = try await Self.esiClient.send(request)
            let map = eventKitMap
            events = summaries.compactMap { summary in
                guard let date = summary.eventDate else { return nil }
                let key = String(summary.event_id)
                return EveCalendarListItem(
                    eventId: summary.event_id,
                    title: summary.title ?? "Event \(summary.event_id)",
                    eventDate: date,
                    importance: summary.importance ?? 0,
                    response: summary.event_response ?? "not_responded",
                    macCalendarEventID: map[key]
                )
            }
            .sorted { $0.eventDate < $1.eventDate }
        } catch {
            Log.error("Failed to load EVE calendar: \(error)")
            errorMessage = error.localizedDescription
            events = []
        }
    }

    /// Fetches event detail from ESI, creates a macOS calendar event, and remembers the mapping.
    func addToMacCalendar(item: EveCalendarListItem, characterID: Int, accessToken: String) async throws {
        let detailRequest = CharacterCalendarDetailRequest(
            characterId: characterID,
            eventId: item.eventId,
            accessToken: accessToken
        )
        let detail = try await Self.esiClient.send(detailRequest)
        guard let start = detail.startDate, let end = detail.endDate else {
            throw CalendarError.noDefaultCalendar
        }

        try await CalendarStore.shared.ensureFullAccess()
        let notes = Self.notes(from: detail)
        let identifier = try CalendarStore.shared.addEvent(
            title: detail.title,
            start: start,
            end: end,
            notes: notes
        )

        var map = eventKitMap
        map[String(item.eventId)] = identifier
        eventKitMap = map

        if let index = events.firstIndex(where: { $0.eventId == item.eventId }) {
            events[index].macCalendarEventID = identifier
        }
    }

    func removeFromMacCalendar(item: EveCalendarListItem) async throws {
        guard let identifier = item.macCalendarEventID else { return }
        try await CalendarStore.shared.ensureFullAccess()
        try CalendarStore.shared.removeEvent(identifier: identifier)

        var map = eventKitMap
        map.removeValue(forKey: String(item.eventId))
        eventKitMap = map

        if let index = events.firstIndex(where: { $0.eventId == item.eventId }) {
            events[index].macCalendarEventID = nil
        }
    }

    /// Sets the character's RSVP on an EVE calendar invitation.
    func respond(
        to item: EveCalendarListItem,
        with response: EveCalendarInvitationResponse,
        characterID: Int,
        accessToken: String
    ) async throws {
        try await CharacterCalendarRespondClient.respond(
            characterId: characterID,
            eventId: item.eventId,
            accessToken: accessToken,
            response: response
        )
        if let index = events.firstIndex(where: { $0.eventId == item.eventId }) {
            events[index].response = response.rawValue
        }
        Log.info("Responded \(response.rawValue) to EVE calendar event \(item.eventId)")
    }

    private static func notes(from detail: EveCalendarEventDetail) -> String {
        var parts: [String] = []
        parts.append("Owner: \(detail.owner_name) (\(detail.owner_type))")
        let cleaned = stripHTML(detail.text).trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleaned.isEmpty {
            parts.append(cleaned)
        }
        return parts.joined(separator: "\n\n")
    }

    private static func stripHTML(_ string: String) -> String {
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
