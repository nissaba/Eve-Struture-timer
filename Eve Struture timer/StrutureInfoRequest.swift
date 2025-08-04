//
//  StrutureInfoRequest.swift
//  Eve Struture timer
//
//  Created by Pascale on 2025-08-05.
//

import Foundation
import EazyRestClient

struct StrutureInfoRequest: EazyRestRequest {
    typealias Response = StrutureInfoResponse
    
    let corporationId: Int
    let accessToken: String
    let page: Int?
    let datasource: String?
    
    var httpMethod: HTTPMethods { .get }
    var resourceName: String { "corporations/\(corporationId)/structures/" }
    var headers: [String: String]? {
        [
            "Authorization": "Bearer \(accessToken)",
            "Accept": "application/json",
            "Content-Type": "application/json"
        ]
    }
    var queryItems: [URLQueryItem]? {
        var items: [URLQueryItem] = []
        if let page = page {
            items.append(URLQueryItem(name: "page", value: String(page)))
        }
        items.append(URLQueryItem(name: "datasource", value: datasource ?? "tranquility"))
        return items
    }
}

typealias StrutureInfoResponse = [StructureInfo]

struct StructureInfo: Decodable {
    let structure_id: Int64
    let type_id: Int
    let corporation_id: Int?
    let fuel_expires: String?
    let next_reinforce_apply: String?
    let next_reinforce_hour: Int?
    let profile_id: Int?
    let reinforce_hour: Int?
    let reinforce_weekday: Int?
    let services: [Service]?
    let state: String?
    let state_timer_end: String?
    let state_timer_start: String?
    let unanchors_at: String?
}

struct Service: Decodable {
    let name: String?
    let state: String?
}
