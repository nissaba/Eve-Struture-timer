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
    let roles_at_base: [String]
    let roles_at_hq: [String]
    let roles_at_other: [String]
    let roles_at_office: [String]
}

struct CorporationRoleRequest: EazyRestRequest {
    typealias Response = CorporationRoleResponse
    
    let characterId: Int
    let accessToken: String
    
    var httpMethod: HTTPMethods { .get }
    var resourceName: String { "characters/\(characterId)/roles/" }
    var headers: [String: String]? {
        var base = [
            "Authorization": "Bearer \(accessToken)",
            "Accept": "application/json",
            "Content-Type": "application/json"
        ]
        return base
    }
    var queryItems: [URLQueryItem]? {
        [URLQueryItem(name: "datasource", value: "tranquility")]
    }
}
