//
//  AccessibilitySupport.swift
//  Eve Struture timer
//
//  Shared helpers for VoiceOver / Full Keyboard Access quality.
//
//  Accessibility Inspector checklist (Phase 3 / ADA):
//  1. VoiceOver — Timers list empty CTA, EventRow actions, form fields, feedback banner.
//  2. VoiceOver — EVE calendar rows, RSVP menu, Mac Calendar toggle, ESI toolbar menu.
//  3. Full Keyboard Access — tab through toolbar, lists, form Save/Cancel, confirmationDialog.
//  4. Dynamic Type / window resize — main window uses contentMinSize; verify no clipped labels.
//  5. Reduce Motion — banner, row selection spring, pull-to-refresh, validation shake all honor it.
//  6. TipKit — CreateTimerTip / ConnectESITip popovers remain readable with VoiceOver.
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
