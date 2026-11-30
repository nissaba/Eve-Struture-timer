//
//  CharacterCalendarRequest.swift
//  Eve Struture timer
//

import Foundation
import EazyRestClient

// MARK: - Response normalization

/// Maps ESI calendar response strings (legacy + current) to canonical lowercase values.
enum EveCalendarResponseNormalization {
    static func canonical(_ raw: String?) -> String {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return "not_responded"
        }
        switch raw.lowercased() {
        case "accepted", "accept":
            return "accepted"
        case "declined", "decline", "rejected":
            return "declined"
        case "tentative":
            return "tentative"
        case "not_responded", "undecided", "none", "no_response", "not responded":
            return "not_responded"
        default:
            Log.warning("Unknown ESI calendar response '\(raw)'; treating as not_responded")
            return "not_responded"
        }
    }
}

// MARK: - List

struct CharacterCalendarListRequest: EveESIRequest {
    typealias Response = [EveCalendarEventSummary]

    let characterId: Int
    let accessToken: String
    let fromEvent: Int?

    var resourceName: String { "characters/\(characterId)/calendar/" }

    var queryItems: [URLQueryItem]? {
        var items = [URLQueryItem(name: "datasource", value: "tranquility")]
        if let fromEvent {
            items.append(URLQueryItem(name: "from_event", value: String(fromEvent)))
        }
        return items
    }
}

struct EveCalendarEventSummary: Decodable, Identifiable, Hashable {
    let event_id: Int
    let event_date: String?
    let title: String?
    let importance: Int?
    let event_response: String?

    var id: Int { event_id }

    var eventDate: Date? {
        guard let event_date else { return nil }
        return ESIDateParsing.parse(event_date)
    }

    var canonicalResponse: String {
        EveCalendarResponseNormalization.canonical(event_response)
    }
}

// MARK: - Detail

struct CharacterCalendarDetailRequest: EveESIRequest {
    typealias Response = EveCalendarEventDetail

    let characterId: Int
    let eventId: Int
    let accessToken: String

    var resourceName: String { "characters/\(characterId)/calendar/\(eventId)/" }

    var queryItems: [URLQueryItem]? {
        [URLQueryItem(name: "datasource", value: "tranquility")]
    }
}

struct EveCalendarEventDetail: Decodable, Hashable {
    let event_id: Int
    let title: String
    let date: String
    let duration: Int
    let importance: Int
    let response: String
    let text: String
    let owner_id: Int
    let owner_name: String
    let owner_type: String

    var canonicalResponse: String {
        EveCalendarResponseNormalization.canonical(response)
    }

    var startDate: Date? {
        ESIDateParsing.parse(date)
    }

    var endDate: Date? {
        guard let start = startDate else { return nil }
        return start.addingTimeInterval(TimeInterval(duration * 60))
    }
}

enum ESIDateParsing {
    private static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func parse(_ string: String) -> Date? {
        isoFractional.date(from: string) ?? iso.date(from: string)
    }
}

// MARK: - Attendees

struct CharacterCalendarAttendeesRequest: EveESIRequest {
    typealias Response = [EveCalendarAttendeeStatus]

    let characterId: Int
    let eventId: Int
    let accessToken: String

    var resourceName: String { "characters/\(characterId)/calendar/\(eventId)/attendees/" }

    var queryItems: [URLQueryItem]? {
        [URLQueryItem(name: "datasource", value: "tranquility")]
    }
}

struct EveCalendarAttendeeStatus: Decodable, Hashable {
    let character_id: Int?
    let event_response: String?

    var canonicalResponse: String {
        EveCalendarResponseNormalization.canonical(event_response)
    }
}

// MARK: - Respond (PUT, 204 empty body)

enum EveCalendarInvitationResponse: String, CaseIterable, Hashable {
    case accepted
    case declined
    case tentative
}

enum CharacterCalendarRespondError: Error, LocalizedError {
    case invalidURL
    case serverError(statusCode: Int)
    case responseNotApplied(expected: String, actual: String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            String(localized: .unknownError)
        case .serverError(let statusCode):
            "ESI error (\(statusCode))"
        case .responseNotApplied(let expected, let actual):
            "ESI kept response as \(actual) (expected \(expected)). Try again in a few seconds."
        }
    }
}

/// Sends an invitation response. Uses URLSession directly because ESI returns 204 with an empty body.
enum CharacterCalendarRespondClient {
    private struct Body: Encodable {
        let response: String
    }

    static func respond(
        characterId: Int,
        eventId: Int,
        accessToken: String,
        response: EveCalendarInvitationResponse
    ) async throws {
        // Unversioned host + compatibility date (modern ESI). `/v3/` alone can mis-route.
        var components = URLComponents(
            string: "https://esi.evetech.net/characters/\(characterId)/calendar/\(eventId)/"
        )
        components?.queryItems = [URLQueryItem(name: "datasource", value: "tranquility")]
        guard let url = components?.url else {
            throw CharacterCalendarRespondError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue(ApiInfo.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(ApiInfo.esiCompatibilityDate, forHTTPHeaderField: "X-Compatibility-Date")
        let body = Body(response: response.rawValue)
        request.httpBody = try JSONEncoder().encode(body)
        Log.info("Calendar respond PUT \(url.absoluteString) body=\(response.rawValue)")

        let (data, httpResponse) = try await URLSession.shared.data(for: request)
        guard let http = httpResponse as? HTTPURLResponse else {
            throw CharacterCalendarRespondError.serverError(statusCode: -1)
        }
        guard (200..<300).contains(http.statusCode) else {
            let errorBody = String(data: data, encoding: .utf8) ?? ""
            Log.error("Calendar respond failed \(http.statusCode) for character \(characterId) event \(eventId): \(errorBody)")
            throw CharacterCalendarRespondError.serverError(statusCode: http.statusCode)
        }
        Log.info("Calendar respond OK for character \(characterId) event \(eventId) → \(response.rawValue)")
    }
}
