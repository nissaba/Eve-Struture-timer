//
//  Secrets.swift
//  Eve Struture timer
//
//  Created by Pascale on 2025-08-03.
//

import Foundation

struct ApiInfo {
    static let eveClientID = "eb7b37bd53f942eda9f37121a6bfebda"
    static let eveCallbackURL = "eveauth-evestructuretimer://callback"
    
    /// User-Agent string following ESI best practices.
    /// Format: AppName/Version (contact email)
    static var userAgent: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        return "EveStructureTimer/\(version) (your-email@example.com)"
    }
}

