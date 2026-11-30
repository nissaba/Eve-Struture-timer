//
//  FeatureFlags.swift
//  Eve Struture timer
//

import Foundation

/// Dark-launch switches. A flag is on for debug builds and off for Release and App Store builds.
enum FeatureFlags {
    /// EVE Online SSO (menu Eve ESI). Hidden from players until the feature is ready.
    static var eveOnlineSSO: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }
}
