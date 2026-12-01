//
//  UniverseSystemRequest.swift
//  Eve Struture timer
//

import Foundation
import EazyRestClient

struct UniverseSystemResponse: Decodable, Sendable {
    let name: String
    let system_id: Int
}

/// Resolves a solar system id to its display name (public ESI).
struct UniverseSystemRequest: EveESIRequest {
    typealias Response = UniverseSystemResponse

    let systemId: Int
    /// Public route; token is still sent for consistent ESI headers.
    let accessToken: String

    var resourceName: String { "universe/systems/\(systemId)/" }
    var queryItems: [URLQueryItem]? {
        [URLQueryItem(name: "datasource", value: "tranquility")]
    }
}
