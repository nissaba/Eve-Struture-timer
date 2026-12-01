//
//  CharacterPublicInfoRequest.swift
//  Eve Struture timer
//

import Foundation
import EazyRestClient

/// Public character sheet — used for corporation_id after SSO.
struct CharacterPublicInfoResponse: Decodable, Sendable {
    let corporation_id: Int
    let name: String?
    let alliance_id: Int?
}

struct CharacterPublicInfoRequest: EveESIRequest {
    typealias Response = CharacterPublicInfoResponse

    let characterId: Int
    let accessToken: String

    var resourceName: String { "characters/\(characterId)/" }
    var queryItems: [URLQueryItem]? {
        [URLQueryItem(name: "datasource", value: "tranquility")]
    }
}
