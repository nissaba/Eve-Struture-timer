//
//  CharacterRoleRequest.swift
//  Eve Struture timer
//
//  Created by Pascale on 2025-08-06.
//

import Foundation
import EazyRestClient

struct CorporationRoleResponse: Decodable {
    let roles: [String]
    let roles_at_base: [String]?
    let roles_at_hq: [String]?
    let roles_at_other: [String]?
    let roles_at_office: [String]?

    /// Corporation-wide roles plus roles granted only at HQ, base, or other.
    var allRoles: Set<String> {
        Set(roles)
            .union(roles_at_hq ?? [])
            .union(roles_at_base ?? [])
            .union(roles_at_other ?? [])
            .union(roles_at_office ?? [])
    }
}

struct CorporationRoleRequest: EveESIRequest {
    typealias Response = CorporationRoleResponse
    
    let characterId: Int
    let accessToken: String
    
    var resourceName: String { "characters/\(characterId)/roles/" }
    var queryItems: [URLQueryItem]? {
        [URLQueryItem(name: "datasource", value: "tranquility")]
    }
}
