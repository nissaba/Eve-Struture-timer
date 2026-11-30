//
//  EveESIRequest.swift
//  Eve Struture timer
//
//  Created by Pascale on 2025-03-11.
//

import Foundation
import EazyRestClient

/// Intermediate protocol that extends EazyRestRequest with ESI best practices.
/// Automatically includes User-Agent, Accept, and Content-Type headers on all requests.
/// Conforming types only need to provide `accessToken`, `resourceName`, and `additionalHeaders` if needed.
protocol EveESIRequest: EazyRestRequest {
    var accessToken: String { get }
    /// Additional headers specific to this request. Merged with the base headers.
    var additionalHeaders: [String: String]? { get }
}

extension EveESIRequest {
    var httpMethod: HTTPMethods { .get }
    
    var additionalHeaders: [String: String]? { nil }
    
    var headers: [String: String]? {
        var base: [String: String] = [
            "User-Agent": ApiInfo.userAgent,
            "Authorization": "Bearer \(accessToken)",
            "Accept": "application/json",
            "Content-Type": "application/json",
            "X-Compatibility-Date": ApiInfo.esiCompatibilityDate
        ]
        if let extra = additionalHeaders {
            base.merge(extra) { _, new in new }
        }
        return base
    }
}
