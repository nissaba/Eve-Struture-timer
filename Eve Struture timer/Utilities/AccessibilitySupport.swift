//
//  AccessibilitySupport.swift
//  Eve Struture timer
//
//  Shared helpers for VoiceOver / Full Keyboard Access quality.
//

import SwiftUI

enum AccessibilitySupport {
    /// Posts a Spoken Content / VoiceOver announcement for transient confirmations.
    static func announce(_ message: String) {
        guard !message.isEmpty else { return }
        AccessibilityNotification.Announcement(message).post()
    }

    static func announce(localized key: LocalizedStringResource, detail: String? = nil) {
        var message = String(localized: key)
        if let detail, !detail.isEmpty {
            message += ". \(detail)"
        }
        announce(message)
    }
}

extension View {
    /// Softens or removes motion when the user enabled Reduce Motion.
    @ViewBuilder
    func accessibleAnimation<V: Equatable>(
        _ animation: Animation?,
        value: V,
        reduceMotion: Bool
    ) -> some View {
        self.animation(reduceMotion ? nil : animation, value: value)
    }
}
